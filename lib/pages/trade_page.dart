import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../market/amount.dart';
import '../market/chat.dart';
import '../market/clocks.dart';
import '../market/outcome.dart';
import '../market/phase.dart';
import '../market/receipt.dart';
import '../market/role.dart';
import '../market/steps.dart';
import '../market/trade.dart';
import '../nostr/keys.dart';
import '../nostr/order.dart';
import '../session/market.dart';
import '../ui/notice_bar.dart';
import '../ui/twine_tokens.dart';

part 'trade/details.dart';
part 'trade/receipt.dart';
part 'trade/thread.dart';
part 'trade/invoice.dart';
part 'trade/chrome.dart';

enum _Work { paid, invoice, chat, photo, release, dispute, solver, cancel }

class TradePage extends StatefulWidget {
  const TradePage({
    super.key,
    required this.market,
    required this.tradeId,
    this.solverAvailable,
  });

  final TwineMarket market;
  final String tradeId;
  final bool? solverAvailable;

  @override
  State<TradePage> createState() => _TradePageState();
}

class _TradePageState extends State<TradePage> {
  final _invoice = TextEditingController();
  final _chat = TextEditingController();
  final _thread = ScrollController();
  String? _error;
  String? _banner;
  bool _lifting = false;
  bool _nearLimit = false;
  bool _shiftHeld = false;
  _Work? _busy;
  int _pinned = -1;
  double _lastBottomInset = 0;

  @override
  void initState() {
    super.initState();
    _chat.addListener(_onDraft);
    _invoice.addListener(_clearError);
  }

  @override
  void dispose() {
    _chat.removeListener(_onDraft);
    _invoice.removeListener(_clearError);
    _invoice.dispose();
    _chat.dispose();
    _thread.dispose();
    super.dispose();
  }

  void _clearError() {
    if (_error == null || !mounted) return;
    setState(() => _error = null);
  }

  void _onDraft() {
    final near = _chat.text.length >= 800;
    final clearErr = _error != null;
    if (!near && !_nearLimit && !clearErr) return;
    if (!mounted) return;
    setState(() {
      _nearLimit = near;
      _error = null;
    });
  }

  KeyEventResult _onComposerKey(
    FocusNode node,
    KeyEvent event,
    TwineTrade trade,
  ) {
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.shiftLeft ||
        key == LogicalKeyboardKey.shiftRight) {
      _shiftHeld = event is! KeyUpEvent;
      return KeyEventResult.ignored;
    }
    if ((key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter) &&
        event is KeyDownEvent) {
      final shift = _shiftHeld || HardwareKeyboard.instance.isShiftPressed;
      if (!shift) {
        final over = _chat.text.length > maxChatText;
        if (!_blocked && _chat.text.trim().isNotEmpty && !over) {
          _send(trade);
        }
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.market,
      builder: (context, _) {
        final trade = widget.market.book.trade(widget.tradeId);
        if (trade == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Trade')),
            body: const SafeArea(
              child: Padding(
                padding: EdgeInsets.all(TwineTokens.lg),
                child: Text('This trade is no longer on this device.'),
              ),
            ),
          );
        }
        final order = trade.orderId.isEmpty
            ? null
            : widget.market.book.order(trade.orderId);
        final side = sideOn(trade, widget.market.accountPubkey, order);
        final actions = TradeActions.of(
          phase: trade.phase,
          side: side,
          hasHoldInvoice: trade.holdInvoice != null,
          solverAvailable: widget.solverAvailable,
          releaseBy: trade.releaseBy,
          solverWindowSecs: trade.solverWindowSecs,
          record: trade.record,
          disputeOpen: disputeIsOpen(trade.disputeStatus),
        );
        final proof = _peerPhoto(
          widget.market.book.thread(trade.id),
          widget.market.accountPubkey,
        );
        final peer = counterparty(trade, widget.market.accountPubkey);
        final theme = Theme.of(context);
        final stored = trade.notice ?? widget.market.book.notice;
        _liftNotice(stored);
        final notice = _banner ?? stored ?? _error;
        final waitingFiat =
            side == TradeSide.buyer && trade.phase == TradePhase.waitingFiat;
        final outcome = tradeOutcome(trade.phase);
        final compose =
            peer != null &&
            !trade.phase.terminal &&
            trade.phase != TradePhase.refunding;
        final lines = _lines(trade.id);
        final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
        _pin(
          lines.length + (outcome == null ? 0 : 1),
          bottomInset: bottomInset,
        );
        final reading = _reading(
          trade: trade,
          side: side,
          actions: actions,
          proof: proof,
          waitingFiat: waitingFiat,
          paymentMethod: _methodLabel(trade, order),
        );
        final controls = _controls(
          trade: trade,
          actions: actions,
          waitingFiat: waitingFiat,
          side: side,
        );
        return Scaffold(
          resizeToAvoidBottomInset: true,
          appBar: AppBar(
            title: Text(
              tradeTitle(trade.phase, side),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              IconButton(
                tooltip: 'Trade details',
                onPressed: () => _openDetails(
                  trade: trade,
                  side: side,
                  orderCurrency: order?.fiatCurrency,
                ),
                icon: const Icon(Icons.info_outline),
              ),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                if (notice != null)
                  DismissibleNotice(message: notice, onDismiss: _dismissNotice),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final height = constraints.maxHeight;
                      final keyboardOpen = bottomInset > 0;
                      final summaryMax = height * 0.28 < 140
                          ? height * 0.28
                          : 140.0;
                      final infoMax = keyboardOpen
                          ? (height * 0.22 < 120 ? height * 0.22 : 120.0)
                          : (height * 0.36 < 240 ? height * 0.36 : 240.0);
                      final dockCap = keyboardOpen
                          ? (height * 0.22 < 120 ? height * 0.22 : 120.0)
                          : (height * 0.28 < 168 ? height * 0.28 : 168.0);
                      return Column(
                        children: [
                          ConstrainedBox(
                            constraints: BoxConstraints(maxHeight: summaryMax),
                            child: SingleChildScrollView(
                              child: _summary(
                                theme: theme,
                                trade: trade,
                                orderCurrency: order?.fiatCurrency,
                                side: side,
                              ),
                            ),
                          ),
                          if (reading != null && infoMax > 0)
                            _ReadPanel(maxHeight: infoMax, child: reading),
                          Expanded(
                            child: _conversation(
                              theme,
                              lines,
                              peer,
                              outcome: outcome,
                            ),
                          ),
                          if (controls != null && dockCap > 0)
                            ConstrainedBox(
                              constraints: BoxConstraints(maxHeight: dockCap),
                              child: _ActionDock(child: controls),
                            ),
                        ],
                      );
                    },
                  ),
                ),
                if (compose) _composer(trade, separated: controls == null),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _summary({
    required ThemeData theme,
    required TwineTrade trade,
    required TradeSide? side,
    String? orderCurrency,
  }) {
    final scheme = theme.colorScheme;
    final muted = TwineTokens.muted(theme);
    final ckb = trade.amountShannons == null
        ? null
        : '${shannonsToCkb(trade.amountShannons!)} CKB';
    final showPayment = _showPayment(trade);
    final role = switch (side) {
      TradeSide.buyer => 'Buyer',
      TradeSide.seller => 'Seller',
      null => null,
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          TwineTokens.md,
          TwineTokens.sm,
          TwineTokens.md,
          TwineTokens.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (showPayment) ...[
                        Text(
                          _paymentLine(side, trade),
                          style: TwineTokens.price(theme),
                        ),
                        if (ckb != null) ...[
                          const SizedBox(height: TwineTokens.xxs),
                          Text(ckb, style: muted),
                        ],
                      ] else if (ckb != null)
                        Text(ckb, style: TwineTokens.title(theme))
                      else if (orderCurrency != null && ckb == null)
                        Text(
                          orderCurrency,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      if (side == null)
                        Padding(
                          padding: const EdgeInsets.only(top: TwineTokens.xxs),
                          child: Text(
                            'Waiting to learn which side you are on.',
                            style: muted,
                          ),
                        ),
                    ],
                  ),
                ),
                if (role != null) ...[
                  const SizedBox(width: TwineTokens.sm),
                  _RoleMark(label: role),
                ],
              ],
            ),
            if (showPayment) ...[
              const SizedBox(height: TwineTokens.xs),
              _CopyLine(
                label: 'Reference',
                value: trade.reference ?? trade.id,
                onCopy: () => _copy(trade.reference ?? trade.id),
              ),
              if (side == TradeSide.buyer) ...[
                const SizedBox(height: TwineTokens.xxs),
                Text('Put the reference on the payment.', style: muted),
                if (trade.phase == TradePhase.waitingFiat &&
                    widget.solverAvailable == false) ...[
                  const SizedBox(height: TwineTokens.xxs),
                  Text(
                    'No dispute support. This instance has no solver.',
                    style: muted,
                  ),
                ],
              ],
            ],
            _DeadlineTicker(trade: trade, side: side, style: muted),
          ],
        ),
      ),
    );
  }

  Widget _conversation(
    ThemeData theme,
    List<TradeNote> lines,
    String? peer, {
    String? outcome,
  }) {
    if (peer == null) {
      return Column(
        children: [
          if (outcome != null) _SystemLine(text: outcome),
          const Expanded(
            child: _ThreadEmpty(
              icon: Icons.lock_outline,
              message: 'The thread opens once this trade has both keys.',
            ),
          ),
        ],
      );
    }
    final closing = outcome == null ? 0 : 1;
    if (lines.isEmpty && closing == 0) {
      return const _ThreadEmpty(
        icon: Icons.chat_bubble_outline,
        message: 'No messages yet.',
      );
    }
    return ListView.builder(
      controller: _thread,
      padding: const EdgeInsets.fromLTRB(
        TwineTokens.md,
        TwineTokens.sm,
        TwineTokens.md,
        TwineTokens.md,
      ),
      itemCount: lines.length + closing,
      itemBuilder: (context, index) {
        if (index == lines.length) {
          return Padding(
            padding: EdgeInsets.only(top: lines.isEmpty ? 0 : TwineTokens.sm),
            child: _SystemLine(text: outcome!),
          );
        }
        final line = lines[index];
        final previous = index == 0 ? null : lines[index - 1];
        final grouped = previous != null && _sameSpeaker(previous, line);
        return Padding(
          padding: EdgeInsets.only(
            top: grouped ? TwineTokens.xxs : (index == 0 ? 0 : TwineTokens.sm),
          ),
          child: _Bubble(
            line: line,
            mine:
                line.author?.toLowerCase() ==
                widget.market.accountPubkey.toLowerCase(),
            showName: !grouped,
            onOpenReceipt: _openReceipt,
            onCopy: _copy,
            cachedReceipt: widget.market.cachedReceipt,
            loadReceipt: (file) =>
                widget.market.openReceipt(widget.tradeId, file),
          ),
        );
      },
    );
  }

  String _methodLabel(TwineTrade trade, TwineOrder? order) {
    final onTrade = trade.paymentMethod?.trim() ?? '';
    if (onTrade.isNotEmpty) return onTrade;
    return order?.paymentMethod.trim() ?? '';
  }

  Widget? _reading({
    required TwineTrade trade,
    required TradeSide? side,
    required TradeActions actions,
    required TradeNote? proof,
    required bool waitingFiat,
    required String paymentMethod,
  }) {
    final children = <Widget>[];
    final theme = Theme.of(context);
    void add(Widget child, {double gap = TwineTokens.sm}) {
      if (children.isNotEmpty) children.add(SizedBox(height: gap));
      children.add(child);
    }

    if (waitingFiat) {
      add(
        Text(
          paymentMethod.isEmpty
              ? 'Pay the account the seller sends in this chat.'
              : 'Pay by $paymentMethod. The account is in this chat.',
        ),
      );
    } else if (side == TradeSide.seller &&
        trade.phase == TradePhase.waitingFiat) {
      add(
        Text(
          paymentMethod.isEmpty
              ? 'Send the buyer the account in this chat.'
              : 'Send the buyer the account for $paymentMethod in this chat.',
        ),
      );
    } else if (paymentMethod.isNotEmpty) {
      add(Text('Paid by $paymentMethod.'));
    }
    if (trade.payoutFailure != null) {
      add(
        Text(
          trade.payoutFailure!,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.error,
            height: 1.35,
          ),
        ),
      );
      if (side == TradeSide.buyer && _retrySameInvoice(trade.payoutFailure)) {
        add(
          const Text(
            'Paste the same invoice again once the wallet can receive.',
          ),
          gap: TwineTokens.xs,
        );
      }
    }
    if (actions.payHold) {
      final lock = trade.lockShannons;
      final budget = trade.routingBudgetShannons;
      final sellerFee = trade.sellerFeeShannons;
      if (lock != null && lock.isNotEmpty) {
        final routing = budget == null || budget.isEmpty || budget == '0'
            ? ''
            : ' ${shannonsToCkb(budget)} CKB of that is the Fiber routing budget. A direct channel leaves it in the hub channel.';
        final desk = sellerFee == null || sellerFee.isEmpty || sellerFee == '0'
            ? ''
            : ' ${shannonsToCkb(sellerFee)} CKB is your half of the desk fee. The buyer already invoices less by their half. Both stay with the hub only if this trade pays the buyer.';
        add(
          Text('This invoice locks ${shannonsToCkb(lock)} CKB.$routing$desk'),
        );
      }
      add(
        _InvoiceCard(
          invoice: trade.holdInvoice!,
          onCopy: () => _copy(trade.holdInvoice!),
          onShowQr: () => _openInvoice(trade.holdInvoice!),
        ),
      );
    } else if (side == TradeSide.buyer &&
        trade.phase == TradePhase.waitingHold) {
      final receive = trade.invoiceShannons;
      final taken = trade.buyerFeeShannons;
      final feeTaken = taken != null && taken.isNotEmpty && taken != '0';
      add(
        Text(
          feeTaken && receive != null && receive.isNotEmpty
              ? 'You receive ${shannonsToCkb(receive)} CKB. The desk fee is already taken out of the invoice. When the seller locks the CKB, they send the account in this chat.'
              : 'When the seller locks the CKB, they send the account in this chat.',
        ),
      );
    } else if (side == null && trade.phase == TradePhase.waitingHold) {
      add(const Text('Waiting to learn who locks the CKB.'));
    }
    final fiatSent = _fiatSentLine(trade, side);
    if (fiatSent != null) add(Text(fiatSent));
    if (proof != null &&
        side == TradeSide.seller &&
        (trade.phase == TradePhase.waitingFiat ||
            trade.phase == TradePhase.fiatSent ||
            disputeIsOpen(trade.disputeStatus))) {
      add(
        _ReceiptCard(
          proof: proof,
          onOpen: _openReceipt,
          cachedReceipt: widget.market.cachedReceipt,
          loadReceipt: (file) =>
              widget.market.openReceipt(widget.tradeId, file),
        ),
      );
    }
    if (trade.phase == TradePhase.releasing) {
      add(const Text('Sending the CKB to the invoice on file.'));
    }
    if (disputeIsOpen(trade.disputeStatus)) {
      add(Text(_disputeLine(trade)));
      final solver = trade.solver?.trim();
      if (solver != null && solver.isNotEmpty) {
        add(
          _SolverThread(
            notes: widget.market.book.solverThread(trade.id),
            busy: _busy == _Work.solver,
            onSend: (text) => _sendSolver(trade, text),
          ),
        );
      }
    } else if (trade.disputeStatus != null) {
      final closed = _closedDisputeLine(trade);
      if (closed != null) add(Text(closed));
    }
    if (children.isEmpty) return null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  Widget? _controls({
    required TwineTrade trade,
    required TradeActions actions,
    required bool waitingFiat,
    required TradeSide? side,
  }) {
    final children = <Widget>[];
    void add(Widget child, {double gap = TwineTokens.sm}) {
      if (children.isNotEmpty) children.add(SizedBox(height: gap));
      children.add(child);
    }

    if (actions.submitInvoice) {
      add(_invoiceField(trade));
      add(
        _primary(
          trade.phase == TradePhase.awaitingRoute
              ? 'Send the same invoice'
              : 'Submit payout invoice',
          _Work.invoice,
          () => _submitInvoice(trade),
        ),
      );
    }
    if (waitingFiat) {
      add(_primary("I've paid", _Work.paid, () => _paid(trade)));
    } else if (actions.sendFiat && trade.phase != TradePhase.waitingFiat) {
      add(_invoiceField(trade));
      add(_primary('Submit payout invoice', _Work.invoice, () => _fiat(trade)));
    }
    if (actions.release) {
      add(_primary('Release the CKB', _Work.release, () => _release(trade)));
    }
    if (actions.dispute) {
      final late = _releaseMissed(trade) && side == TradeSide.buyer;
      if (late) {
        add(_primary('Open a dispute', _Work.dispute, () => _dispute(trade)));
      } else {
        add(
          _quiet('Dispute', _Work.dispute, () => _dispute(trade)),
          gap: TwineTokens.xs,
        );
      }
    }
    if (actions.cancel) {
      add(
        _quiet('Cancel trade', _Work.cancel, () => _cancel(trade)),
        gap: TwineTokens.xxs,
      );
    }
    if (children.isEmpty) return null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  void _openInvoice(String invoice) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        final theme = Theme.of(context);
        final bottom = MediaQuery.viewPaddingOf(context).bottom;
        final width = MediaQuery.sizeOf(context).width;
        final qr = width < 360 ? 200.0 : 240.0;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            TwineTokens.md,
            0,
            TwineTokens.md,
            TwineTokens.lg + bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Fiber invoice', style: TwineTokens.title(theme)),
                const SizedBox(height: TwineTokens.xs),
                Text(
                  'Scan this in your Fiber wallet, or copy the invoice.',
                  style: TwineTokens.muted(theme),
                ),
                const SizedBox(height: TwineTokens.md),
                Center(
                  child: _InvoiceQr(invoice: invoice, size: qr),
                ),
                const SizedBox(height: TwineTokens.md),
                SelectableText(
                  invoice,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: TwineTokens.md),
                FilledButton(
                  onPressed: () => _copy(invoice),
                  child: const Text('Copy invoice'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _primary(String label, _Work work, VoidCallback onPressed) {
    return FilledButton(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(TwineTokens.control),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(TwineTokens.radiusSm),
        ),
      ),
      onPressed: _blocked ? null : onPressed,
      child: _actionChild(label, work),
    );
  }

  Widget _quiet(String label, _Work work, VoidCallback? onPressed) {
    final theme = Theme.of(context);
    return TextButton(
      style: TextButton.styleFrom(
        foregroundColor: theme.colorScheme.error,
        minimumSize: const Size.fromHeight(40),
      ),
      onPressed: _blocked ? null : onPressed,
      child: _actionChild(label, work),
    );
  }

  Widget _invoiceField(TwineTrade trade) {
    final theme = Theme.of(context);
    return TextField(
      controller: _invoice,
      enabled: !_blocked,
      minLines: 1,
      maxLines: 4,
      autocorrect: false,
      enableSuggestions: false,
      decoration:
          TwineTokens.field(
            theme,
            label: 'Fiber invoice for the CKB',
            helper: _invoiceHelp(trade),
          ).copyWith(
            suffixIcon: IconButton(
              tooltip: 'Paste invoice',
              onPressed: _blocked ? null : _pasteInvoice,
              icon: const Icon(Icons.content_paste, size: TwineTokens.iconSm),
            ),
          ),
    );
  }

  Future<void> _pasteInvoice() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim();
    if (text == null || text.isEmpty || !mounted) return;
    _invoice.text = text;
  }

  Widget _composer(TwineTrade trade, {required bool separated}) {
    final blocked = _blocked;
    final over = _chat.text.length > maxChatText;
    final canSend = !blocked && _chat.text.trim().isNotEmpty && !over;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final radius = BorderRadius.circular(TwineTokens.radiusComposer);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: separated
            ? Border(top: BorderSide(color: scheme.outlineVariant))
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          TwineTokens.sm,
          TwineTokens.xs,
          TwineTokens.sm,
          TwineTokens.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'Attach a photo',
                  onPressed: blocked ? null : () => _attachPhoto(trade),
                  icon: _busy == _Work.photo
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.photo_outlined),
                ),
                const SizedBox(width: TwineTokens.xxs),
                Expanded(
                  child: Focus(
                    onKeyEvent: (node, event) =>
                        _onComposerKey(node, event, trade),
                    child: TextField(
                      controller: _chat,
                      enabled: !blocked,
                      minLines: 1,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.send,
                      onSubmitted: canSend ? (_) => _send(trade) : null,
                      onChanged: (value) {
                        if (_shiftHeld || !value.endsWith('\n')) return;
                        final text = value.substring(0, value.length - 1);
                        _chat.value = TextEditingValue(
                          text: text,
                          selection: TextSelection.collapsed(
                            offset: text.length,
                          ),
                        );
                        if (text.trim().isEmpty || blocked || over) return;
                        _send(trade);
                      },
                      decoration: InputDecoration(
                        hintText: 'Message',
                        isDense: true,
                        filled: true,
                        fillColor: scheme.surfaceContainerHighest,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: TwineTokens.md,
                          vertical: TwineTokens.sm,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: radius,
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: radius,
                          borderSide: BorderSide.none,
                        ),
                        disabledBorder: OutlineInputBorder(
                          borderRadius: radius,
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: radius,
                          borderSide: BorderSide(
                            color: scheme.primary,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: TwineTokens.xs),
                IconButton.filled(
                  tooltip: 'Send message',
                  style: IconButton.styleFrom(
                    minimumSize: const Size(
                      TwineTokens.control,
                      TwineTokens.control,
                    ),
                    fixedSize: const Size(
                      TwineTokens.control,
                      TwineTokens.control,
                    ),
                  ),
                  onPressed: canSend ? () => _send(trade) : null,
                  icon: _busy == _Work.chat
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send),
                ),
              ],
            ),
            if (_nearLimit) ...[
              const SizedBox(height: TwineTokens.xxs),
              Padding(
                padding: const EdgeInsets.only(right: TwineTokens.control),
                child: Text(
                  '${_chat.text.length}/$maxChatText',
                  textAlign: TextAlign.end,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: over ? scheme.error : scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  bool get _blocked => widget.market.sending || _busy != null;

  Widget _actionChild(String label, _Work work) {
    if (_busy != work) return Text(label);
    return const SizedBox(
      height: 18,
      width: 18,
      child: CircularProgressIndicator(strokeWidth: 2),
    );
  }

  void _openDetails({
    required TwineTrade trade,
    required TradeSide? side,
    String? orderCurrency,
  }) {
    final timing = _timing(trade, side, DateTime.now().toUtc());
    final amount = trade.amountShannons == null
        ? null
        : '${shannonsToCkb(trade.amountShannons!)} CKB';
    final reference = trade.reference ?? trade.id;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        final theme = Theme.of(context);
        final bottom = MediaQuery.viewPaddingOf(context).bottom;
        final muted = TwineTokens.muted(theme);
        return Padding(
          padding: EdgeInsets.fromLTRB(
            TwineTokens.md,
            0,
            TwineTokens.md,
            TwineTokens.lg + bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Trade details', style: TwineTokens.title(theme)),
                const SizedBox(height: TwineTokens.md),
                Text(_sideLine(side), style: TwineTokens.body(theme)),
                if (amount != null) ...[
                  const SizedBox(height: TwineTokens.sm),
                  Text(
                    amount,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ] else if (orderCurrency != null) ...[
                  const SizedBox(height: TwineTokens.xs),
                  Text(orderCurrency),
                ],
                const SizedBox(height: TwineTokens.md),
                Text('Steps', style: TwineTokens.section(theme)),
                const SizedBox(height: TwineTokens.xs),
                _PhaseSteps(phase: trade.phase),
                const SizedBox(height: TwineTokens.md),
                Text('Reference', style: TwineTokens.section(theme)),
                const SizedBox(height: TwineTokens.xxs),
                Row(
                  children: [
                    Expanded(child: SelectableText(reference)),
                    IconButton(
                      tooltip: 'Copy reference',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _copy(reference),
                      icon: const Icon(Icons.copy, size: 20),
                    ),
                  ],
                ),
                if (timing.isNotEmpty) ...[
                  const SizedBox(height: TwineTokens.sm),
                  Text('Timing', style: TwineTokens.section(theme)),
                  const SizedBox(height: TwineTokens.xxs),
                  for (final line in timing)
                    Padding(
                      padding: const EdgeInsets.only(bottom: TwineTokens.xxs),
                      child: Text(
                        line,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          height: 1.35,
                        ),
                      ),
                    ),
                ],
                const SizedBox(height: TwineTokens.xs),
                _Parties(
                  me: widget.market.accountPubkey,
                  seller: trade.sellerNostr,
                  buyer: trade.buyerNostr,
                  encode: _npub,
                  onCopy: _copy,
                ),
                const SizedBox(height: TwineTokens.xs),
                Text(
                  'Encrypted to the other trader. The relay can see that these two keys are talking.',
                  style: muted,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _npub(String hex) {
    final key = hex.trim().toLowerCase();
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(key)) return hex;
    try {
      return TwineKeys.encodeNpub(key);
    } catch (_) {
      return hex;
    }
  }

  bool _retrySameInvoice(String? failure) {
    final text = failure?.toLowerCase() ?? '';
    return text.contains('no route');
  }

  String _invoiceAmount(TwineTrade trade) {
    final raw = trade.amountShannons;
    if (raw == null) return 'the locked CKB';
    final principal = BigInt.tryParse(raw);
    if (principal == null) return '${shannonsToCkb(raw)} CKB';
    final invoice = splitDeskFee(principal, trade.coordinator).invoice;
    if (invoice <= BigInt.zero) return '${shannonsToCkb(raw)} CKB';
    return '${shannonsToCkb(invoice.toString())} CKB';
  }

  String _invoiceHelp(TwineTrade trade) {
    if (trade.phase == TradePhase.awaitingRoute) {
      return 'The check found no route. Get inbound on this wallet, then paste the same invoice. Do not send fiat yet.';
    }
    if (trade.phase == TradePhase.awaitingInvoice ||
        disputeIsOpen(trade.disputeStatus)) {
      return 'Paste the same invoice. A new hash cannot settle the hold.';
    }
    final amount = _invoiceAmount(trade);
    return 'Paste the invoice from the wallet that should receive the CKB. Leave it with no expiry, or make it last through the hold. The hold uses this invoice\'s payment hash, and $amount is paid there.';
  }

  List<TradeNote> _lines(String tradeId) {
    return widget.market.book.thread(tradeId);
  }

  void _pin(int count, {double bottomInset = 0}) {
    final initial = _pinned == -1;
    final countChanged = count != _pinned;
    final keyboardOpened = bottomInset > _lastBottomInset;
    _pinned = count;
    _lastBottomInset = bottomInset;
    if (!countChanged && !keyboardOpened) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_thread.hasClients) return;
      final position = _thread.position;
      if (!position.hasContentDimensions) return;
      if (position.maxScrollExtent <= 0) return;
      if (!initial && position.extentAfter > 160 && !keyboardOpened) return;
      _thread.jumpTo(position.maxScrollExtent);
    });
  }

  void _liftNotice(String? stored) {
    if (stored == null || _lifting || stored == _banner) return;
    _lifting = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _lifting = false;
      if (!mounted) return;
      final trade = widget.market.book.trade(widget.tradeId);
      final current = trade?.notice ?? widget.market.book.notice;
      if (current == null) return;
      widget.market.dismissTradeNotice(widget.tradeId);
      setState(() => _banner = current);
    });
  }

  void _dismissNotice() {
    if (!mounted) return;
    setState(() {
      _banner = null;
      _error = null;
    });
  }

  Future<void> _copy(String value) async {
    final clean = value.replaceAll('\u200b', '');
    await Clipboard.setData(ClipboardData(text: clean));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Copied')));
  }

  void _openReceipt(Uint8List bytes) {
    showDialog<void>(
      context: context,
      builder: (context) {
        return Dialog(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: 480,
                    maxWidth: MediaQuery.sizeOf(context).width - 48,
                  ),
                  child: InteractiveViewer(
                    child: Image.memory(bytes, fit: BoxFit.contain),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _run(_Work work, Future<String?> Function() action) async {
    if (_busy != null || widget.market.sending) return;
    _busy = work;
    setState(() {});
    final error = await action();
    if (!mounted) return;
    setState(() {
      _busy = null;
      _error = error;
    });
  }

  Future<void> _paid(TwineTrade trade) async {
    if (_busy != null || widget.market.sending) return;
    final amount = '${trade.fiatAmount ?? ''} ${trade.fiatCurrency ?? ''}'
        .trim();
    final sent = amount.isEmpty ? 'the payment' : amount;
    final confirmed = await _confirm(
      context,
      'Mark the payment as sent?',
      'This tells the seller you sent $sent. Send it only after the money has left your account. The seller releases the CKB after they see it arrive.',
    );
    if (!confirmed || !mounted) return;
    await _run(_Work.paid, () => widget.market.markPaid(trade.id));
  }

  Future<void> _attachPhoto(TwineTrade trade) async {
    if (_busy != null || widget.market.sending) return;
    final picture = await showModalBottomSheet<ReceiptDraft>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => const _PhotoSheet(),
    );
    if (picture == null || !mounted) return;
    await _run(_Work.photo, () => widget.market.sendReceipt(trade.id, picture));
  }

  Future<void> _submitInvoice(TwineTrade trade) async {
    await _run(
      _Work.invoice,
      () => widget.market.submitPayoutInvoice(trade.id, _invoice.text),
    );
    if (!mounted) return;
    if (_error == null) _invoice.clear();
  }

  Future<void> _send(TwineTrade trade) async {
    if (_busy != null || widget.market.sending) return;
    final text = _chat.text;
    await _run(_Work.chat, () => widget.market.sendChat(trade.id, text));
    if (!mounted) return;
    if (_error == null) _chat.clear();
  }

  Future<void> _fiat(TwineTrade trade) async {
    await _run(
      _Work.invoice,
      () => widget.market.fiatSent(trade.id, _invoice.text),
    );
    if (!mounted) return;
    if (_error == null) _invoice.clear();
  }

  Future<void> _dispute(TwineTrade trade) async {
    if (_busy != null || widget.market.sending) return;
    final hours = _solverWindowLabel(trade.solverWindowSecs);
    final side = sideOn(
      trade,
      widget.market.accountPubkey,
      widget.market.book.order(trade.orderId),
    );
    final confirmed = await _confirm(
      context,
      'Open a dispute?',
      _disputeConfirmBody(side: side, hours: hours),
    );
    if (!confirmed || !mounted) return;
    await _run(_Work.dispute, () => widget.market.dispute(trade.id));
  }

  Future<void> _sendSolver(TwineTrade trade, String text) async {
    await _run(_Work.solver, () => widget.market.sendSolver(trade.id, text));
  }

  Future<void> _release(TwineTrade trade) async {
    if (_busy != null || widget.market.sending) return;
    final ckb = trade.amountShannons == null
        ? 'the locked CKB'
        : '${shannonsToCkb(trade.amountShannons!)} CKB';
    final fiat = '${trade.fiatAmount ?? ''} ${trade.fiatCurrency ?? ''}'.trim();
    final reference = trade.reference ?? trade.id;
    final confirmed = await _confirm(
      context,
      'Release the CKB?',
      'Release $ckb for $fiat (reference $reference). This pays the payout invoice on file.',
    );
    if (!confirmed || !mounted) return;
    await _run(_Work.release, () => widget.market.release(trade.id));
  }

  Future<void> _cancel(TwineTrade trade) async {
    if (_busy != null || widget.market.sending) return;
    final confirmed = await _confirm(
      context,
      'Cancel this trade?',
      'This ends the trade before the CKB is locked.',
    );
    if (!confirmed || !mounted) return;
    await _run(_Work.cancel, () => widget.market.cancelTrade(trade.id));
  }
}

String _sideLine(TradeSide? side) {
  switch (side) {
    case TradeSide.buyer:
      return 'You are the buyer.';
    case TradeSide.seller:
      return 'You are the seller.';
    case null:
      return 'Waiting to learn which side you are on.';
  }
}

