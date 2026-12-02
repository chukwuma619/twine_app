import '../nostr/envelope.dart';
import '../nostr/order.dart';
import '../nostr/reply.dart';
import 'chat.dart';
import 'outcome.dart';
import 'phase.dart';
import 'trade.dart';

/// Newest update first. The same timestamp stays in id order.
int compareTradesByTime(TwineTrade a, TwineTrade b) {
  final time = b.updatedAt.compareTo(a.updatedAt);
  if (time != 0) return time;
  return a.id.compareTo(b.id);
}

List<TwineTrade> _newestFirst(List<TwineTrade>? trades) {
  final next = [...?trades];
  next.sort(compareTradesByTime);
  return next;
}

class TwineBook {
  TwineBook({
    List<TwineOrder>? orders,
    List<TwineTrade>? trades,
    List<TradeNote>? notes,
    List<TradeNote>? solverNotes,
    this.fiberPubkey,
    this.fiberAddr,
    this.notice,
  }) : orders = [...?orders],
       trades = _newestFirst(trades),
       notes = [...?notes],
       solverNotes = [...?solverNotes];

  final List<TwineOrder> orders;
  final List<TwineTrade> trades;
  final List<TradeNote> notes;
  final List<TradeNote> solverNotes;
  String? fiberPubkey;
  String? fiberAddr;
  String? notice;

  TwineOrder? order(String id) {
    for (final item in orders) {
      if (item.orderId == id) return item;
    }
    return null;
  }

  TwineTrade? trade(String id) {
    for (final item in trades) {
      if (item.id == id) return item;
    }
    return null;
  }

  List<TradeNote> thread(String tradeId) {
    final lines = notes.where((item) => item.tradeId == tradeId).toList();
    lines.sort((a, b) => a.at.compareTo(b.at));
    return lines;
  }

  TradeNote? paymentProof(String tradeId) {
    for (final item in thread(tradeId).reversed) {
      if (item.kind == TradeNoteKind.paymentProof) return item;
    }
    return null;
  }

  void addNote(TradeNote note) {
    if (notes.any((item) => item.id == note.id)) return;
    notes.add(note);
    notes.sort((a, b) => a.at.compareTo(b.at));
  }

  List<TradeNote> solverThread(String tradeId) {
    final lines = solverNotes.where((item) => item.tradeId == tradeId).toList();
    lines.sort((a, b) => a.at.compareTo(b.at));
    return lines;
  }

  void addSolverNote(TradeNote note) {
    if (solverNotes.any((item) => item.id == note.id)) return;
    solverNotes.add(note);
    solverNotes.sort((a, b) => a.at.compareTo(b.at));
  }

  TwineTrade? openTradeFor(String orderId) {
    for (final item in trades) {
      if (item.orderId == orderId && !item.phase.terminal) return item;
    }
    return null;
  }

  void applyOrder(TwineOrder incoming) {
    final index = orders.indexWhere((item) => item.orderId == incoming.orderId);
    if (index >= 0) {
      final current = orders[index];
      if (incoming.updatedAt.isBefore(current.updatedAt)) return;
      if (current.status == PostStatus.canceled &&
          incoming.status == PostStatus.open &&
          !incoming.updatedAt.isAfter(current.updatedAt)) {
        return;
      }
      orders[index] = incoming;
    } else {
      orders.add(incoming);
    }
    orders.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }

  void applyReply(TwineEnvelope envelope, DateTime at) {
    final reply = DaemonReply.parse(envelope.action);
    if (reply == null) return;
    switch (reply) {
      case DaemonReply.payInvoice:
        _payInvoice(envelope, at);
      case DaemonReply.needInvoice:
        _needInvoice(envelope, at);
      case DaemonReply.needRoute:
        _needRoute(envelope, at);
      case DaemonReply.waitingFiat:
        _waitingFiat(envelope, at);
      case DaemonReply.fiatSentOk:
        _fiatSent(envelope, at);
      case DaemonReply.releaseDue:
        _releaseDue(envelope, at);
      case DaemonReply.tradeRecord:
        _tradeRecord(envelope, at);
      case DaemonReply.newInvoice:
        _newInvoice(envelope, at);
      case DaemonReply.disputed:
        _disputed(envelope, at);
      case DaemonReply.refunding:
        _move(
          envelope,
          at,
          TradePhase.refunding,
          notice: ReasonPayload.tryParse(envelope.payload)?.reason,
        );
      case DaemonReply.releasing:
        _move(envelope, at, TradePhase.releasing);
      case DaemonReply.settled:
        _move(envelope, at, TradePhase.settled);
      case DaemonReply.canceled:
        _canceled(envelope, at);
      case DaemonReply.expired:
        _move(envelope, at, TradePhase.expired);
      case DaemonReply.cantDo:
        _cantDo(envelope);
      case DaemonReply.trades:
        _trades(envelope, at);
    }
  }

  String? beginRelease(String tradeId) {
    final current = trade(tradeId);
    if (current == null) return 'That trade is not on this device yet.';
    if (current.phase == TradePhase.releasing) return null;
    if (!canEnter(current.phase, TradePhase.releasing)) {
      return 'Release after the buyer has paid.';
    }
    _putTrade(
      current.copyWith(
        phase: TradePhase.releasing,
        releaseFrom: current.phase,
        keepNotice: false,
      ),
    );
    return null;
  }

  void revertRelease(String tradeId) {
    final current = trade(tradeId);
    final prior = current?.releaseFrom;
    if (current == null ||
        current.phase != TradePhase.releasing ||
        prior == null) {
      return;
    }
    _putTrade(current.copyWith(phase: prior, keepReleaseFrom: false));
  }

  void _payInvoice(TwineEnvelope envelope, DateTime at) {
    final pay = PayInvoice.tryParse(envelope.payload);
    if (pay == null) {
      notice = 'The daemon sent a hold invoice this app could not read.';
      return;
    }
    _move(envelope, at, TradePhase.waitingHold, pay: pay);
  }

  void _needInvoice(TwineEnvelope envelope, DateTime at) {
    final need = NeedInvoice.tryParse(envelope.payload);
    if (need == null) {
      notice = 'The daemon asked for an invoice this app could not read.';
      return;
    }
    _move(envelope, at, TradePhase.waitingInvoice, need: need);
  }

  void _needRoute(TwineEnvelope envelope, DateTime at) {
    final reason =
        ReasonPayload.tryParse(envelope.payload)?.reason ??
        'The payout invoice has no route yet.';
    _move(envelope, at, TradePhase.awaitingRoute, payoutFailure: reason);
  }

  void _fiatSent(TwineEnvelope envelope, DateTime at) {
    final ok = FiatSentOk.tryParse(envelope.payload);
    _move(
      envelope,
      at,
      TradePhase.fiatSent,
      releaseBy: ok?.releaseBy,
      solverWindowSecs: ok?.solverWindowSecs,
    );
  }

  void _releaseDue(TwineEnvelope envelope, DateTime at) {
    final due = ReleaseDue.tryParse(envelope.payload);
    final tradeId = envelope.tradeId;
    if (tradeId == null || tradeId.isEmpty) return;
    final current = trade(tradeId);
    if (current == null) return;
    _putTrade(
      current.copyWith(
        releaseBy: due?.releaseBy,
        solverWindowSecs: due?.solverWindowSecs,
      ),
    );
  }

  void _waitingFiat(TwineEnvelope envelope, DateTime at) {
    final fiat = WaitingFiat.tryParse(envelope.payload);
    if (fiat == null) {
      notice = 'The daemon sent a fiat step this app could not read.';
      return;
    }
    _move(envelope, at, TradePhase.waitingFiat, fiat: fiat);
  }

  void _disputed(TwineEnvelope envelope, DateTime at) {
    final disputed = Disputed.tryParse(envelope.payload);
    final tradeId = envelope.tradeId;
    if (tradeId == null || tradeId.isEmpty) return;
    final current = trade(tradeId);
    if (current == null) return;
    final status = disputed.status ?? disputeInitiated;
    final clearedSolver =
        disputed.namesSolver &&
        (disputed.solver == null || disputed.solver!.trim().isEmpty);
    _putTrade(
      current.copyWith(
        updatedAt: _later(current.updatedAt, at),
        solver: disputed.solver,
        keepSolver: !disputed.namesSolver,
        disputeStatus: status,
        disputeBy: disputed.by,
        keepDisputeBy: disputed.by == null,
        sealChallenge: clearedSolver ? null : disputed.sealChallenge,
        keepSealChallenge:
            !clearedSolver &&
            (disputed.sealChallenge == null || disputed.sealChallenge!.isEmpty),
      ),
    );
    if (!disputeIsOpen(status)) return;
    addNote(
      TradeNote(
        id: 'status:$tradeId:dispute',
        tradeId: tradeId,
        at: at,
        kind: TradeNoteKind.status,
        text: 'A dispute is open.',
      ),
    );
    final question = disputed.question?.trim();
    if (question == null || question.isEmpty) return;
    addNote(
      TradeNote(
        id: 'question:$tradeId',
        tradeId: tradeId,
        at: at,
        kind: TradeNoteKind.status,
        text: question,
      ),
    );
  }

  void _trades(TwineEnvelope envelope, DateTime at) {
    final reply = TradesReply.tryParse(envelope.payload);
    if (reply == null) {
      notice = 'The daemon sent a trade list this app could not read.';
      return;
    }
    for (final snapshot in reply.trades) {
      _applySnapshot(snapshot, at);
    }
  }

  void _applySnapshot(TradeSnapshot snapshot, DateTime at) {
    final current = trade(snapshot.tradeId);
    final moving = canEnter(current?.phase, snapshot.phase);
    if (current == null && !moving) return;
    final base =
        current ??
        TwineTrade(
          id: snapshot.tradeId,
          orderId: snapshot.orderId,
          phase: snapshot.phase,
          updatedAt: at,
        );
    _putTrade(
      TwineTrade(
        id: snapshot.tradeId,
        orderId: _keep(snapshot.orderId, base.orderId),
        phase: moving ? snapshot.phase : base.phase,
        updatedAt: _later(base.updatedAt, at),
        holdInvoice: snapshot.holdInvoice ?? base.holdInvoice,
        amountShannons: snapshot.amountShannons,
        fiatAmount: snapshot.fiatAmount,
        fiatCurrency: snapshot.fiatCurrency,
        reference: snapshot.reference ?? base.reference,
        sellerNostr: snapshot.sellerNostr,
        buyerNostr: snapshot.buyerNostr,
        payoutFailure: base.payoutFailure,
        notice: base.notice,
        releaseFrom: moving ? null : base.releaseFrom,
        lockBy: snapshot.lockBy ?? base.lockBy,
        holdEndsAt: snapshot.holdEndsAt ?? base.holdEndsAt,
        payBy: snapshot.payBy ?? base.payBy,
        releaseBy: snapshot.releaseBy ?? base.releaseBy,
        solver: snapshot.namesSolver ? snapshot.solver : base.solver,
        solverWindowSecs: base.solverWindowSecs,
        record: snapshot.outcome ?? base.record,
        disputeStatus: snapshot.disputeStatus ?? base.disputeStatus,
        disputeBy: snapshot.disputeBy ?? base.disputeBy,
        resolution: snapshot.resolution ?? base.resolution,
        sealChallenge: base.sealChallenge,
        paymentMethod: snapshot.paymentMethod.isEmpty
            ? base.paymentMethod
            : snapshot.paymentMethod,
        lockShannons: base.lockShannons,
        routingBudgetShannons: base.routingBudgetShannons,
        feeShannons: base.feeShannons,
        invoiceShannons: base.invoiceShannons,
        buyerFeeShannons: base.buyerFeeShannons,
        sellerFeeShannons: base.sellerFeeShannons,
        coordinator: snapshot.coordinator,
      ),
    );
    _rememberStatus(snapshot.tradeId, moving ? snapshot.phase : base.phase, at);
    _rememberRecord(snapshot.tradeId, snapshot.outcome ?? base.record, at);
  }

  void _newInvoice(TwineEnvelope envelope, DateTime at) {
    final reason =
        ReasonPayload.tryParse(envelope.payload)?.reason ??
        'The payout failed.';
    _move(envelope, at, TradePhase.awaitingInvoice, payoutFailure: reason);
  }

  void _canceled(TwineEnvelope envelope, DateTime at) {
    final tradeId = envelope.tradeId;
    if (tradeId != null && tradeId.isNotEmpty) {
      _move(envelope, at, TradePhase.canceled);
      return;
    }
    final orderId = _orderId(envelope.payload);
    if (orderId == null) {
      notice = 'Canceled.';
      return;
    }
    final index = orders.indexWhere((item) => item.orderId == orderId);
    if (index < 0) {
      notice = 'Canceled.';
      return;
    }
    orders[index] = orders[index].copyWith(status: PostStatus.canceled);
    notice = null;
  }

  void replaceNotice(String tradeId, String? notice) {
    final current = trade(tradeId);
    if (current == null || current.notice == notice) return;
    _putTrade(current.copyWith(notice: notice, keepNotice: false));
  }

  /// Drops a refusal after the screen has shown it, so it does not stay in the chat.
  void clearRefusal(String tradeId) {
    notice = null;
    final current = trade(tradeId);
    if (current == null || current.notice == null) return;
    _putTrade(current.copyWith(notice: null, keepNotice: false));
  }

  void _cantDo(TwineEnvelope envelope) {
    final reason =
        ReasonPayload.tryParse(envelope.payload)?.reason ??
        'The daemon refused that.';
    notice = reason;
    final tradeId = envelope.tradeId;
    if (tradeId == null || tradeId.isEmpty) return;
    final current = trade(tradeId);
    if (current == null) return;
    final prior = current.releaseFrom;
    _putTrade(
      current.copyWith(
        phase: prior ?? current.phase,
        notice: reason,
        keepReleaseFrom: false,
      ),
    );
  }

  void _move(
    TwineEnvelope envelope,
    DateTime at,
    TradePhase phase, {
    PayInvoice? pay,
    NeedInvoice? need,
    WaitingFiat? fiat,
    String? payoutFailure,
    String? solver,
    bool replaceSolver = false,
    String? notice,
    DateTime? releaseBy,
    int? solverWindowSecs,
  }) {
    final tradeId = envelope.tradeId;
    if (tradeId == null || tradeId.isEmpty) {
      notice = 'The daemon reply was missing a trade.';
      return;
    }
    final current = trade(tradeId);
    final moving = canEnter(current?.phase, phase);
    if (current == null && !moving) return;
    final base =
        current ??
        TwineTrade(
          id: tradeId,
          orderId: pay?.orderId ?? '',
          phase: phase,
          updatedAt: at,
        );
    final clearFailure =
        moving &&
        payoutFailure == null &&
        (phase == TradePhase.settled ||
            phase == TradePhase.canceled ||
            phase == TradePhase.expired ||
            phase == TradePhase.refunding);
    _putTrade(
      TwineTrade(
        id: base.id,
        orderId: _keep(pay?.orderId, base.orderId),
        phase: moving ? phase : base.phase,
        updatedAt: _later(base.updatedAt, at),
        holdInvoice: pay?.invoice ?? base.holdInvoice,
        amountShannons:
            pay?.amountShannons ?? need?.amountShannons ?? base.amountShannons,
        fiatAmount: fiat?.fiatAmount ?? need?.fiatAmount ?? base.fiatAmount,
        fiatCurrency:
            fiat?.fiatCurrency ?? need?.fiatCurrency ?? base.fiatCurrency,
        reference: fiat?.reference ?? base.reference,
        sellerNostr:
            pay?.sellerNostr ??
            fiat?.sellerNostr ??
            need?.sellerNostr ??
            base.sellerNostr,
        buyerNostr:
            pay?.buyerNostr ??
            fiat?.buyerNostr ??
            need?.buyerNostr ??
            base.buyerNostr,
        payoutFailure:
            payoutFailure ?? (clearFailure ? null : base.payoutFailure),
        notice: notice ?? (moving ? null : base.notice),
        releaseFrom: moving ? null : base.releaseFrom,
        lockBy: pay?.lockBy ?? base.lockBy,
        holdEndsAt: pay?.holdEndsAt ?? base.holdEndsAt,
        payBy: fiat?.payBy ?? base.payBy,
        releaseBy: releaseBy ?? fiat?.releaseBy ?? base.releaseBy,
        solverWindowSecs: solverWindowSecs ?? base.solverWindowSecs,
        invoiceBy: need?.submitBy ?? base.invoiceBy,
        solver: replaceSolver ? solver : (solver ?? base.solver),
        record: base.record,
        disputeStatus: base.disputeStatus,
        disputeBy: base.disputeBy,
        resolution: base.resolution,
        sealChallenge: base.sealChallenge,
        paymentMethod: (fiat?.paymentMethod.isNotEmpty ?? false)
            ? fiat!.paymentMethod
            : base.paymentMethod,
        lockShannons: pay?.lockShannons ?? base.lockShannons,
        routingBudgetShannons:
            pay?.routingBudgetShannons ?? base.routingBudgetShannons,
        feeShannons: pay?.feeShannons ?? base.feeShannons,
        invoiceShannons: pay?.invoiceShannons ?? base.invoiceShannons,
        buyerFeeShannons: pay?.buyerFeeShannons ?? base.buyerFeeShannons,
        sellerFeeShannons: pay?.sellerFeeShannons ?? base.sellerFeeShannons,
        coordinator: base.coordinator,
      ),
    );
    if (!moving) return;
    _rememberStatus(tradeId, phase, at);
  }

  void _tradeRecord(TwineEnvelope envelope, DateTime at) {
    final outcome = _payloadText(envelope.payload, 'outcome');
    final tradeId = envelope.tradeId;
    if (outcome == null || tradeId == null || tradeId.isEmpty) return;
    if (recordLine(outcome) == null) return;
    final current = trade(tradeId);
    if (current == null || current.record != null) return;
    final resolution = _payloadText(envelope.payload, 'resolution');
    _putTrade(current.copyWith(record: outcome, resolution: resolution));
    _rememberRecord(tradeId, outcome, at);
  }

  void _rememberRecord(String tradeId, String? outcome, DateTime at) {
    final line = recordLine(outcome);
    if (line == null) return;
    final id = 'record:$tradeId';
    if (notes.any((item) => item.id == id)) return;
    addNote(
      TradeNote(
        id: id,
        tradeId: tradeId,
        at: at,
        kind: TradeNoteKind.status,
        text: line,
      ),
    );
  }

  void _rememberStatus(String tradeId, TradePhase phase, DateTime at) {
    final line = statusLine(phase);
    if (line == null) return;
    addNote(
      TradeNote(
        id: 'status:$tradeId:${phase.wire}',
        tradeId: tradeId,
        at: at,
        kind: TradeNoteKind.status,
        text: line,
      ),
    );
  }

  void _putTrade(TwineTrade next) {
    final index = trades.indexWhere((item) => item.id == next.id);
    if (index >= 0) {
      trades[index] = next;
    } else {
      trades.add(next);
    }
    trades.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }

  Map<String, Object?> toJson() {
    return {
      'fiber_pubkey': fiberPubkey,
      'fiber_addr': fiberAddr,
      'notice': notice,
      'orders': [for (final item in orders) item.toJson()],
      'trades': [for (final item in trades) item.toJson()],
      'notes': [for (final item in notes) item.toJson()],
      'solver_notes': [for (final item in solverNotes) item.toJson()],
    };
  }

  static TwineBook? fromJson(Object? value) {
    if (value is! Map) return null;
    final map = value.map((key, item) => MapEntry('$key', item));
    final orders = <TwineOrder>[];
    final trades = <TwineTrade>[];
    final notes = <TradeNote>[];
    final solverNotes = <TradeNote>[];
    final rawOrders = map['orders'];
    final rawTrades = map['trades'];
    final rawNotes = map['notes'];
    final rawSolverNotes = map['solver_notes'];
    if (rawOrders is List) {
      for (final item in rawOrders) {
        final order = TwineOrder.fromJson(item);
        if (order != null) orders.add(order);
      }
    }
    if (rawTrades is List) {
      for (final item in rawTrades) {
        final trade = TwineTrade.fromJson(item);
        if (trade != null) trades.add(trade);
      }
    }
    if (rawNotes is List) {
      for (final item in rawNotes) {
        final note = TradeNote.fromJson(item);
        if (note != null) notes.add(note);
      }
    }
    if (rawSolverNotes is List) {
      for (final item in rawSolverNotes) {
        final note = TradeNote.fromJson(item);
        if (note != null) solverNotes.add(note);
      }
    }
    final fiber = map['fiber_pubkey'];
    final notice = map['notice'];
    return TwineBook(
      orders: orders,
      trades: trades,
      notes: notes,
      solverNotes: solverNotes,
      fiberPubkey: fiber is String && fiber.trim().isNotEmpty
          ? fiber.trim()
          : null,
      fiberAddr:
          map['fiber_addr'] is String &&
              (map['fiber_addr'] as String).trim().isNotEmpty
          ? (map['fiber_addr'] as String).trim()
          : null,
      notice: notice is String && notice.trim().isNotEmpty
          ? notice.trim()
          : null,
    );
  }
}

String? _orderId(Object? payload) {
  return _payloadText(payload, 'order_id');
}

String? _payloadText(Object? payload, String key) {
  if (payload is! Map) return null;
  final value = payload[key];
  if (value is! String) return null;
  final trimmed = value.trim();
  if (trimmed.isEmpty) return null;
  return trimmed;
}

String _keep(String? incoming, String current) {
  if (incoming == null || incoming.isEmpty) return current;
  return incoming;
}

DateTime _later(DateTime current, DateTime at) {
  if (at.isAfter(current)) return at;
  return current;
}
