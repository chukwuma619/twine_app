import 'dart:async';

import 'package:flutter/foundation.dart';

import '../constant.dart';
import '../market/book.dart';
import '../market/chat.dart';
import '../market/phase.dart';
import '../market/receipt.dart';
import '../market/role.dart';
import '../nostr/chat.dart';
import '../nostr/ckb_rates.dart';
import '../nostr/envelope.dart';
import '../nostr/evidence.dart';
import '../nostr/keys.dart';
import '../nostr/nip44.dart';
import '../nostr/order.dart';
import '../nostr/reply.dart';
import '../nostr/request.dart';
import '../nostr/twine_nostr.dart';
import '../store/book_store.dart';

const _sealFailure = "This trade's chat could not be sealed for the solver.";

class TwineMarket extends ChangeNotifier {
  TwineMarket({
    required this.nostr,
    required this.store,
    required this.accountPubkey,
    required this.daemonPubkey,
    TwineBook? book,
  }) : book = book ?? TwineBook();

  final TwineNostr nostr;
  final BookStore store;
  final String accountPubkey;
  final String daemonPubkey;
  TwineBook book;

  bool? hubHasSolver;
  CkbRates? ckbRates;

  final Map<String, String> _sealedFor = {};
  final Set<String> _sealing = {};
  final Map<String, Uint8List> _receipts = {};

  bool ready = false;
  bool sending = false;
  DateTime? lastRelayAt;
  bool awaitingPost = false;
  bool awaitingTake = false;
  String? status;

  /// Posts sent from this device, shown until the public order comes back.
  final List<TwineOrder> pending = [];

  StreamSubscription<DaemonReplyEvent>? _replySub;
  StreamSubscription<TwineOrder>? _orderSub;
  StreamSubscription<ChatEvent>? _chatSub;
  StreamSubscription<CkbRates>? _ratesSub;
  Future<void>? _opening;
  int _generation = 0;
  Set<String> _ordersBeforePost = const {};
  Set<String> _tradesBeforeTake = const {};
  bool _stopped = false;

  Future<void> open() {
    final pending = _opening;
    if (pending != null) return pending;
    final future = _open();
    _opening = future;
    return future;
  }

  Future<String?> post(NewOrderDraft draft) async {
    final invalid = draft.validate();
    if (invalid != null) return invalid;
    final before = {for (final order in book.orders) order.orderId};
    final error = await _send(draft.envelope());
    if (error != null) return error;
    _ordersBeforePost = before;
    pending.add(_pendingOrder(draft));
    awaitingPost = true;
    _clearAwaitingPost();
    notifyListeners();
    await _persist();
    return null;
  }

  Future<String?> take(TakeDraft draft) async {
    final order = book.order(draft.orderId);
    final invalid = draft.validate(order: order);
    if (invalid != null) return invalid;
    if (order != null &&
        order.makerNostrPubkey.toLowerCase() == accountPubkey.toLowerCase()) {
      return 'You cannot take your own post.';
    }
    final before = {for (final trade in book.trades) trade.id};
    final error = await _send(draft.envelope());
    if (error != null) return error;
    _tradesBeforeTake = before;
    awaitingTake = !book.trades.any((trade) => !before.contains(trade.id));
    notifyListeners();
    await _persist();
    return null;
  }

  Future<String?> submitPayoutInvoice(String tradeId, String invoice) async {
    final invalid = invoiceError(invoice);
    if (invalid != null) return invalid;
    final error = await _send(
      payoutInvoiceRequest(tradeId: tradeId, invoice: invoice),
    );
    if (error != null) return error;
    await _persist();
    return null;
  }

  Future<String?> fiatSent(String tradeId, String invoice) async {
    final current = book.trade(tradeId);
    final invalid = invoiceError(
      invoice,
      holdInvoice: current?.holdInvoice,
      allowEmpty: current?.phase == TradePhase.waitingFiat,
    );
    if (invalid != null) return invalid;
    final error = await _send(
      fiatSentRequest(tradeId: tradeId, invoice: invoice),
    );
    if (error != null) return error;
    await _persist();
    return null;
  }

  Future<String?> release(String tradeId) async {
    final invalid = book.beginRelease(tradeId);
    if (invalid != null) return invalid;
    notifyListeners();
    final error = await _send(releaseRequest(tradeId));
    if (error != null) {
      book.revertRelease(tradeId);
      notifyListeners();
      await _persist();
      return error;
    }
    await _persist();
    return null;
  }

  Future<String?> sendSolver(String tradeId, String text) async {
    final trade = book.trade(tradeId);
    if (trade == null) return 'That trade is not on this device yet.';
    if (!disputeIsOpen(trade.disputeStatus)) return 'This dispute is closed.';
    final solver = trade.solver?.trim();
    if (solver == null || solver.isEmpty) {
      return 'No solver is on this dispute yet.';
    }
    final trimmed = text.trim();
    if (trimmed.isEmpty) return 'Write a message.';
    if (trimmed.length > maxChatText) return 'That message is too long.';
    if (!ready) return 'The book is still opening.';
    if (sending) return 'Wait for the current request to finish.';
    if (nostr.account == null) return 'This account is not open yet.';
    sending = true;
    notifyListeners();
    try {
      final event = await nostr.sendSolverChat(
        solverHex: solver,
        body: ChatBody(
          tradeId: tradeId,
          kind: TradeNoteKind.text,
          text: trimmed,
          channel: 'solver',
        ),
      );
      final author = event.author.isEmpty
          ? nostr.account!.publicKey
          : event.author;
      book.addSolverNote(
        event.body.noteFor(id: event.id, author: author, at: event.createdAt),
      );
      sending = false;
      if (!_stopped) notifyListeners();
      await _persist();
      return null;
    } catch (error) {
      sending = false;
      if (!_stopped) notifyListeners();
      return error.toString();
    }
  }

  Future<String?> sendChat(String tradeId, String text) async {
    final trade = book.trade(tradeId);
    if (trade == null) return 'That trade is not on this device yet.';
    if (trade.phase.terminal) return 'This trade is finished.';
    final trimmed = text.trim();
    if (trimmed.isEmpty) return 'Write a message.';
    if (trimmed.length > maxChatText) return 'That message is too long.';
    return _sendChat(
      ChatBody(tradeId: tradeId, kind: TradeNoteKind.text, text: trimmed),
    );
  }

  /// Sends a photo to the trade thread. It does not mark the fiat as sent.
  Future<String?> sendReceipt(String tradeId, ReceiptDraft picture) {
    return _postReceipt(tradeId, picture);
  }

  /// The receipt photo, if this device has already opened it.
  Uint8List? cachedReceipt(String sha256) => _receipts[sha256];

  /// Downloads and decrypts a receipt. Returns null when it cannot be opened.
  Future<Uint8List?> openReceipt(String tradeId, ReceiptFile file) async {
    final cached = _receipts[file.sha256];
    if (cached != null) return cached;
    final trade = book.trade(tradeId);
    final peer = trade == null ? null : counterparty(trade, accountPubkey);
    if (peer == null) return null;
    try {
      final bytes = await nostr.downloadReceipt(
        peer: peer,
        tradeId: tradeId,
        urls: file.urls,
      );
      _rememberReceipt(file.sha256, bytes);
      return bytes;
    } catch (_) {
      return null;
    }
  }

  /// Tells the desk the buyer has sent the fiat. A photo in the chat is separate.
  Future<String?> markPaid(String tradeId, {String invoice = ''}) async {
    final trade = book.trade(tradeId);
    if (trade == null) return 'That trade is not on this device yet.';
    final order = trade.orderId.isEmpty ? null : book.order(trade.orderId);
    if (sideOn(trade, accountPubkey, order) != TradeSide.buyer) {
      return 'The buyer marks the payment as sent.';
    }
    return fiatSent(tradeId, invoice);
  }

  @visibleForTesting
  void applyDaemonReply(TwineEnvelope envelope, DateTime at) {
    _onReply(DaemonReplyEvent(envelope: envelope, createdAt: at));
  }

  Future<String?> dispute(String tradeId, {String? invoice}) async {
    if (hubHasSolver == false) return 'This desk has no solver.';
    final error = await _send(
      disputeRequest(tradeId: tradeId, invoice: invoice),
    );
    if (error != null) return error;
    await _persist();
    return null;
  }

  Future<String?> cancelOrder(String orderId) async {
    final error = await _send(cancelOrderRequest(orderId));
    if (error != null) return error;
    await _persist();
    return null;
  }

  Future<String?> cancelTrade(String tradeId) async {
    final error = await _send(cancelTradeRequest(tradeId));
    if (error != null) return error;
    await _persist();
    return null;
  }

  void stop() {
    _stopped = true;
    _generation++;
    nostr.onSocketsReplaced = null;
    _replySub?.cancel();
    _orderSub?.cancel();
    _chatSub?.cancel();
    _ratesSub?.cancel();
    _replySub = null;
    _orderSub = null;
    _chatSub = null;
    _ratesSub = null;
  }

  Future<void> _open() async {
    final generation = _generation;
    final saved = await store.read(accountPubkey, daemonPubkey);
    if (generation != _generation) return;
    if (saved != null) {
      book = saved;
    }
    _replySub = nostr.replies.listen(_onReply, onError: (_) {});
    _orderSub = nostr.orders.listen(_onOrder, onError: (_) {});
    _chatSub = nostr.chats.listen(_onChat, onError: (_) {});
    _ratesSub = nostr.ckbRates.listen(applyRates, onError: (_) {});
    nostr.onSocketsReplaced = null;
    if (generation != _generation) return;
    ready = true;
    _watchChat();
    unawaited(_catchUp(generation));
    if (!_stopped) notifyListeners();
  }

  Future<void> _catchUp(int generation) async {
    await refreshTrades();
    if (_stopped || generation != _generation) return;
    await _sealOpenDisputes();
  }

  /// Asks the daemon for this account's trades. Returns false when the ask
  /// was not sent.
  Future<bool> refreshTrades() async {
    if (!ready || sending || _stopped) return false;
    try {
      await nostr.send(myTradesRequest());
      return true;
    } catch (_) {
      return false;
    }
  }

  void _onReply(DaemonReplyEvent event) {
    lastRelayAt = DateTime.now();
    book.applyReply(event.envelope, event.createdAt);
    if (event.envelope.action == replyDisputed) {
      unawaited(_sealAssigned(event.envelope.tradeId));
    }
    if (event.envelope.action == replyTrades) {
      unawaited(_sealOpenDisputes());
    }
    if (event.envelope.action == replyCantDo) {
      if (awaitingPost) pending.clear();
      awaitingPost = false;
      awaitingTake = false;
      status = null;
    }
    if (event.envelope.action == replyPayInvoice) _clearAwaitingTake();
    _watchChat();
    notifyListeners();
    unawaited(_persist());
  }

  void _onChat(ChatEvent event) {
    final trade = book.trade(event.body.tradeId);
    if (trade == null) return;
    if (event.body.channel == 'solver') {
      final solver = trade.solver?.trim().toLowerCase();
      if (solver == null || solver != event.author.toLowerCase()) return;
      book.addSolverNote(
        event.body.noteFor(
          id: event.id,
          author: event.author,
          at: event.createdAt,
        ),
      );
      if (_stopped) return;
      notifyListeners();
      unawaited(_persist());
      return;
    }
    final peer = counterparty(trade, accountPubkey);
    if (peer == null || peer.toLowerCase() != event.author.toLowerCase()) {
      return;
    }
    book.addNote(
      event.body.noteFor(
        id: event.id,
        author: event.author,
        at: event.createdAt,
      ),
    );
    if (_stopped) return;
    notifyListeners();
    unawaited(_persist());
  }

  void rewatchChat() {
    if (!ready || _stopped) return;
    _watchChat();
  }

  void _watchChat() {
    final authors = <String>{};
    final trades = <String>[];
    for (final trade in book.trades) {
      final peer = counterparty(trade, accountPubkey);
      if (peer == null) continue;
      authors.add(peer);
      final solver = trade.solver?.trim();
      if (solver != null && solver.isNotEmpty) authors.add(solver);
      trades.add(trade.id);
    }
    nostr.watchTradeChat(
      accountPubkey: accountPubkey,
      authors: authors.toList(),
      tradeIds: trades,
    );
  }

  Future<void> _sealOpenDisputes() async {
    final ids = [
      for (final trade in book.trades)
        if (disputeIsOpen(trade.disputeStatus)) trade.id,
    ];
    for (final id in ids) {
      if (_stopped) return;
      await _sealAssigned(id);
    }
  }

  Future<void> _sealAssigned(String? tradeId) async {
    if (tradeId == null || tradeId.isEmpty || _stopped) return;
    final trade = book.trade(tradeId);
    final named = trade?.solver?.trim();
    if (trade == null || named == null || named.isEmpty) {
      _sealedFor.remove(tradeId);
      return;
    }
    final order = trade.orderId.isEmpty ? null : book.order(trade.orderId);
    if (sideOn(trade, accountPubkey, order) != TradeSide.buyer) return;
    final challenge = trade.sealChallenge?.trim();
    if (challenge == null || challenge.isEmpty) return;
    if (counterparty(trade, accountPubkey) == null) return;
    if (_sealedFor[tradeId] == named || _sealing.contains(tradeId)) return;
    _sealing.add(tradeId);
    try {
      final error = await _sendSeal(tradeId, named, challenge);
      if (_stopped) return;
      if (error == null) {
        _sealedFor[tradeId] = named;
        if (book.trade(tradeId)?.notice == _sealFailure) {
          book.replaceNotice(tradeId, null);
          notifyListeners();
          await _persist();
        }
        return;
      }
      if (error == 'The book is still opening.' ||
          error == 'Wait for the current request to finish.') {
        unawaited(
          Future<void>.delayed(
            const Duration(milliseconds: 200),
            () => _sealAssigned(tradeId),
          ),
        );
        return;
      }
      book.replaceNotice(tradeId, _sealFailure);
      notifyListeners();
      await _persist();
    } finally {
      _sealing.remove(tradeId);
    }
  }

  Future<String?> _sendSeal(
    String tradeId,
    String solverPubkey,
    String challenge,
  ) async {
    final solver = TwineKeys.parsePublicKey(solverPubkey);
    if (solver == null) return 'The solver key could not be read.';
    final secret = nostr.account?.privateKey;
    if (secret == null || secret.isEmpty) {
      return 'The account key is not on this device.';
    }
    final trade = book.trade(tradeId);
    final peer = trade == null
        ? null
        : TwineKeys.parsePublicKey(counterparty(trade, accountPubkey) ?? '');
    if (peer == null) return 'The other person is not on this trade yet.';
    final String evidence;
    try {
      evidence = sealTradeChatKey(
        secretKey: secret,
        peerPubkey: peer,
        solverPubkey: solver,
        tradeId: tradeId,
        challenge: challenge,
      );
    } on Nip44Exception catch (error) {
      return "This trade's chat could not be sealed for the solver. ${error.message}";
    }
    return _send(disputeRequest(tradeId: tradeId, solverEvidence: [evidence]));
  }

  Future<String?> _postReceipt(String tradeId, ReceiptDraft picture) async {
    final trade = book.trade(tradeId);
    if (trade == null) return 'That trade is not on this device yet.';
    if (trade.phase.terminal) return 'This trade is finished.';
    final order = trade.orderId.isEmpty ? null : book.order(trade.orderId);
    final side = sideOn(trade, accountPubkey, order);
    if (side != TradeSide.buyer && side != TradeSide.seller) {
      return 'Only the two people on this trade can send a photo.';
    }
    if (picture.bytes.isEmpty ||
        picture.bytes.length > maxReceiptBytes ||
        picture.width <= 0 ||
        picture.height <= 0) {
      return 'That picture is still too large.';
    }
    final early = _chatReady(tradeId);
    if (early != null) return early;
    final peer = counterparty(trade, accountPubkey);
    if (peer == null) return 'The other person is not on this trade yet.';
    sending = true;
    notifyListeners();
    final StoredReceipt stored;
    try {
      stored = await nostr.uploadReceipt(
        peer: peer,
        tradeId: tradeId,
        jpeg: picture.bytes,
      );
    } on TwineRelayException catch (error) {
      sending = false;
      if (!_stopped) notifyListeners();
      return error.message;
    } catch (_) {
      sending = false;
      if (!_stopped) notifyListeners();
      return 'The photo could not be stored.';
    }
    final file = ReceiptFile.tryParse({
      'urls': stored.urls,
      'mime': 'image/jpeg',
      'bytes': picture.bytes.length,
      'width': picture.width,
      'height': picture.height,
    });
    if (file == null || file.sha256 != stored.sha256.toLowerCase()) {
      sending = false;
      if (!_stopped) notifyListeners();
      return 'The photo could not be stored.';
    }
    _rememberReceipt(file.sha256, picture.bytes);
    return _sendChatLocked(
      ChatBody(tradeId: tradeId, kind: TradeNoteKind.paymentProof, file: file),
    );
  }

  void _rememberReceipt(String sha256, Uint8List bytes) {
    if (_receipts.containsKey(sha256)) return;
    if (_receipts.length >= 4) {
      _receipts.remove(_receipts.keys.first);
    }
    _receipts[sha256] = bytes;
  }

  String? _chatReady(String tradeId) {
    final signer = nostr.account;
    final trade = book.trade(tradeId);
    final peer = trade == null ? null : counterparty(trade, accountPubkey);
    if (signer == null || peer == null) {
      return 'The other person is not on this trade yet.';
    }
    if (!ready) return 'The book is still opening.';
    if (sending) return 'Wait for the current request to finish.';
    return null;
  }

  Future<String?> _sendChat(ChatBody body) async {
    final early = _chatReady(body.tradeId);
    if (early != null) return early;
    sending = true;
    notifyListeners();
    return _sendChatLocked(body);
  }

  Future<String?> _sendChatLocked(ChatBody body) async {
    final signer = nostr.account;
    final trade = book.trade(body.tradeId);
    final peer = trade == null ? null : counterparty(trade, accountPubkey);
    if (signer == null || peer == null) {
      sending = false;
      if (!_stopped) notifyListeners();
      return 'The other person is not on this trade yet.';
    }
    try {
      final event = await nostr.sendChat(peer: peer, body: body);
      final author = event.author.isEmpty ? signer.publicKey : event.author;
      book.addNote(
        body.noteFor(id: event.id, author: author, at: event.createdAt),
      );
      sending = false;
      if (!_stopped) notifyListeners();
      await _persist();
      return null;
    } on TwineRelayException catch (error) {
      sending = false;
      if (!_stopped) notifyListeners();
      return error.message;
    } catch (_) {
      sending = false;
      if (!_stopped) notifyListeners();
      return 'Could not reach the relays.';
    }
  }

  void applyRates(CkbRates next) {
    if (_stopped || !next.isNewerThan(ckbRates)) return;
    ckbRates = next;
    notifyListeners();
  }

  void _onOrder(TwineOrder order) {
    final known = book.order(order.orderId) != null;
    book.applyOrder(order);
    if (!known &&
        order.makerNostrPubkey.toLowerCase() == accountPubkey.toLowerCase()) {
      pending.clear();
    }
    _clearAwaitingPost();
    notifyListeners();
    unawaited(_persist());
  }

  void _clearAwaitingPost() {
    if (!awaitingPost) return;
    for (final order in book.orders) {
      if (order.makerNostrPubkey.toLowerCase() == accountPubkey.toLowerCase() &&
          !_ordersBeforePost.contains(order.orderId)) {
        awaitingPost = false;
        status = 'Your post is on the book.';
        return;
      }
    }
  }

  void _clearAwaitingTake() {
    if (!awaitingTake) return;
    for (final trade in book.trades) {
      if (!_tradesBeforeTake.contains(trade.id)) {
        awaitingTake = false;
        status = 'The hold invoice is in Trades.';
        return;
      }
    }
  }

  TwineOrder _pendingOrder(NewOrderDraft draft) {
    return TwineOrder(
      orderId: 'local-${pending.length}',
      makerNostrPubkey: accountPubkey,
      availableCkb: draft.availableCkb.trim(),
      fiatCurrency: draft.fiatCurrency.trim(),
      pricePerCkb: draft.pricePerCkb.trim(),
      min: draft.min.trim(),
      max: draft.max.trim(),
      paymentMethod: draft.paymentMethod.trim(),
      holdHours: 48,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  void _refreshOrders() {
    unawaited(nostr.resync());
  }

  /// Drops a one-shot daemon refusal after the screen has shown it.
  void dismissNotice() {
    if (book.notice == null) return;
    book.notice = null;
    if (!_stopped) notifyListeners();
    unawaited(_persist());
  }

  /// Drops the refusal stored on one trade, and the copy on the book.
  void dismissTradeNotice(String tradeId) {
    final hadTrade = book.trade(tradeId)?.notice != null;
    final hadBook = book.notice != null;
    if (!hadTrade && !hadBook) return;
    book.clearRefusal(tradeId);
    if (!_stopped) notifyListeners();
    unawaited(_persist());
  }

  Future<String?> _send(TwineEnvelope envelope) async {
    if (!ready) return 'The book is still opening.';
    if (sending) return 'Wait for the current request to finish.';
    book.notice = null;
    status = null;
    sending = true;
    notifyListeners();
    try {
      await nostr.send(envelope);
      _refreshOrders();
      sending = false;
      if (!_stopped) notifyListeners();
      return null;
    } on TwineRelayException catch (error) {
      sending = false;
      if (!_stopped) notifyListeners();
      return error.message;
    } on StateError {
      sending = false;
      if (!_stopped) notifyListeners();
      return 'Sign in and choose a daemon first.';
    } catch (_) {
      sending = false;
      if (!_stopped) notifyListeners();
      return 'Could not reach the relays.';
    }
  }

  Future<void> _persist() async {
    try {
      await store.write(accountPubkey, daemonPubkey, book);
    } catch (_) {
      book.notice ??= 'Could not save this book on the device.';
      if (!_stopped) notifyListeners();
    }
  }
}
