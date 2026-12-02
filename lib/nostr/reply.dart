import '../constant.dart';
import '../market/clocks.dart';
import '../market/phase.dart';
import 'envelope.dart';

class DaemonReplyEvent {
  const DaemonReplyEvent({required this.envelope, required this.createdAt});

  final TwineEnvelope envelope;
  final DateTime createdAt;
}

enum DaemonReply {
  payInvoice,
  needInvoice,
  needRoute,
  waitingFiat,
  fiatSentOk,
  releaseDue,
  tradeRecord,
  newInvoice,
  disputed,
  refunding,
  releasing,
  settled,
  canceled,
  expired,
  cantDo,
  trades;

  static DaemonReply? parse(String action) {
    switch (action) {
      case replyPayInvoice:
        return DaemonReply.payInvoice;
      case replyNeedInvoice:
        return DaemonReply.needInvoice;
      case replyNeedRoute:
        return DaemonReply.needRoute;
      case replyWaitingFiat:
        return DaemonReply.waitingFiat;
      case replyFiatSentOk:
        return DaemonReply.fiatSentOk;
      case replyReleaseDue:
        return DaemonReply.releaseDue;
      case replyTradeRecord:
        return DaemonReply.tradeRecord;
      case replyNewInvoice:
        return DaemonReply.newInvoice;
      case replyDisputed:
        return DaemonReply.disputed;
      case replyRefunding:
        return DaemonReply.refunding;
      case replyReleasing:
        return DaemonReply.releasing;
      case replySettled:
        return DaemonReply.settled;
      case replyCanceled:
        return DaemonReply.canceled;
      case replyExpired:
        return DaemonReply.expired;
      case replyCantDo:
        return DaemonReply.cantDo;
      case replyTrades:
        return DaemonReply.trades;
      default:
        return null;
    }
  }
}

class PayInvoice {
  const PayInvoice({
    required this.invoice,
    required this.amountShannons,
    required this.orderId,
    this.sellerNostr,
    this.buyerNostr,
    this.lockBy,
    this.holdEndsAt,
    this.lockShannons,
    this.routingBudgetShannons,
    this.feeShannons,
    this.invoiceShannons,
    this.buyerFeeShannons,
    this.sellerFeeShannons,
  });

  final String invoice;
  final String amountShannons;
  final String orderId;
  final String? sellerNostr;
  final String? buyerNostr;
  final DateTime? lockBy;
  final DateTime? holdEndsAt;
  final String? lockShannons;
  final String? routingBudgetShannons;
  final String? feeShannons;
  final String? invoiceShannons;
  final String? buyerFeeShannons;
  final String? sellerFeeShannons;

  static PayInvoice? tryParse(Object? payload) {
    final map = _map(payload);
    if (map == null) return null;
    final invoice = _text(map, 'invoice');
    final amount = _text(map, 'amount_shannons');
    final orderId = _text(map, 'order_id');
    if (invoice == null || amount == null || orderId == null) return null;
    final parties = _parties(map);
    return PayInvoice(
      invoice: invoice,
      amountShannons: amount,
      orderId: orderId,
      sellerNostr: parties?.$1,
      buyerNostr: parties?.$2,
      lockBy: unixSeconds(map['lock_by']),
      holdEndsAt: unixSeconds(map['hold_ends_at']),
      lockShannons: _text(map, 'lock_shannons'),
      routingBudgetShannons: _text(map, 'routing_budget_shannons'),
      feeShannons: _text(map, 'fee_shannons'),
      invoiceShannons: _text(map, 'invoice_shannons'),
      buyerFeeShannons: _text(map, 'buyer_fee_shannons'),
      sellerFeeShannons: _text(map, 'seller_fee_shannons'),
    );
  }
}

class NeedInvoice {
  const NeedInvoice({
    required this.amountShannons,
    required this.fiatAmount,
    required this.fiatCurrency,
    this.sellerNostr,
    this.buyerNostr,
    this.submitBy,
  });

  final String amountShannons;
  final String fiatAmount;
  final String fiatCurrency;
  final String? sellerNostr;
  final String? buyerNostr;
  final DateTime? submitBy;

  static NeedInvoice? tryParse(Object? payload) {
    final map = _map(payload);
    if (map == null) return null;
    final amount = _text(map, 'amount_shannons');
    final fiatAmount = _text(map, 'fiat_amount');
    final fiatCurrency = _text(map, 'fiat_currency');
    if (amount == null || fiatAmount == null || fiatCurrency == null) {
      return null;
    }
    final parties = _parties(map);
    return NeedInvoice(
      amountShannons: amount,
      fiatAmount: fiatAmount,
      fiatCurrency: fiatCurrency,
      sellerNostr: parties?.$1,
      buyerNostr: parties?.$2,
      submitBy: unixSeconds(map['submit_by']),
    );
  }
}

class WaitingFiat {
  const WaitingFiat({
    required this.fiatAmount,
    required this.fiatCurrency,
    required this.reference,
    this.sellerNostr,
    this.buyerNostr,
    this.payBy,
    this.releaseBy,
    this.paymentMethod = '',
  });

  final String fiatAmount;
  final String fiatCurrency;
  final String reference;
  final String? sellerNostr;
  final String? buyerNostr;
  final DateTime? payBy;
  final DateTime? releaseBy;
  final String paymentMethod;

  static WaitingFiat? tryParse(Object? payload) {
    final map = _map(payload);
    if (map == null) return null;
    final fiatAmount = _text(map, 'fiat_amount');
    final fiatCurrency = _text(map, 'fiat_currency');
    final reference = _text(map, 'reference');
    if (fiatAmount == null || fiatCurrency == null || reference == null) {
      return null;
    }
    final parties = _parties(map);
    return WaitingFiat(
      fiatAmount: fiatAmount,
      fiatCurrency: fiatCurrency,
      reference: reference,
      sellerNostr: parties?.$1,
      buyerNostr: parties?.$2,
      payBy: unixSeconds(map['pay_by']),
      releaseBy: unixSeconds(map['release_by']),
      paymentMethod: _text(map, 'payment_method') ?? '',
    );
  }
}

class FiatSentOk {
  const FiatSentOk({this.releaseBy, this.solverWindowSecs});

  final DateTime? releaseBy;
  final int? solverWindowSecs;

  static FiatSentOk? tryParse(Object? payload) {
    final map = _map(payload);
    if (map == null) return null;
    return FiatSentOk(
      releaseBy: unixSeconds(map['release_by']),
      solverWindowSecs: _whole(map['solver_window_secs']),
    );
  }
}

class ReleaseDue {
  const ReleaseDue({this.releaseBy, this.solverWindowSecs});

  final DateTime? releaseBy;
  final int? solverWindowSecs;

  static ReleaseDue? tryParse(Object? payload) {
    final map = _map(payload);
    if (map == null) return null;
    return ReleaseDue(
      releaseBy: unixSeconds(map['release_by']),
      solverWindowSecs: _whole(map['solver_window_secs']),
    );
  }
}

class Disputed {
  const Disputed({
    this.solver,
    this.namesSolver = false,
    this.status,
    this.by,
    this.question,
    this.sealChallenge,
  });

  final String? solver;

  /// True when the reply included `solver`, including `null` for nobody assigned.
  final bool namesSolver;

  /// `initiated`, `in-progress`, or a closed status.
  final String? status;

  /// `buyer`, `seller`, or `auto`.
  final String? by;

  /// One question for this party. The daemon does not receive the answer.
  final String? question;

  /// Present only on the buyer's copy of a taken dispute.
  final String? sealChallenge;

  static Disputed tryParse(Object? payload) {
    final map = _map(payload);
    if (map == null) return const Disputed();
    return Disputed(
      solver: _text(map, 'solver'),
      namesSolver: map.containsKey('solver'),
      status: _text(map, 'status'),
      by: _text(map, 'by'),
      question: _text(map, 'question'),
      sealChallenge: _text(map, 'seal_challenge'),
    );
  }
}

class TradeSnapshot {
  const TradeSnapshot({
    required this.tradeId,
    required this.orderId,
    required this.phase,
    required this.sellerNostr,
    required this.buyerNostr,
    required this.fiatAmount,
    required this.fiatCurrency,
    required this.amountShannons,
    this.reference,
    this.holdInvoice,
    this.payoutInvoice,
    this.lockBy,
    this.holdEndsAt,
    this.payBy,
    this.releaseBy,
    this.outcome,
    this.paymentMethod = '',
    this.solver,
    this.namesSolver = false,
    this.disputeStatus,
    this.disputeBy,
    this.resolution,
    this.coordinator = 0,
  });

  final String tradeId;
  final String orderId;
  final TradePhase phase;
  final String sellerNostr;
  final String buyerNostr;
  final String fiatAmount;
  final String fiatCurrency;
  final String amountShannons;
  final String? reference;
  final String? holdInvoice;
  final String? payoutInvoice;
  final DateTime? lockBy;
  final DateTime? holdEndsAt;
  final DateTime? payBy;
  final DateTime? releaseBy;
  final String? outcome;
  final String paymentMethod;
  final String? solver;

  /// True when the snapshot included `solver`, including `null`.
  final bool namesSolver;
  final String? disputeStatus;
  final String? disputeBy;
  final String? resolution;

  /// Percent frozen when the trade opened. Missing means 0.
  final int coordinator;

  static TradeSnapshot? tryParse(Object? value) {
    final map = _map(value);
    if (map == null) return null;
    final tradeId = _text(map, 'trade_id');
    final orderId = _text(map, 'order_id');
    final phase = TradePhase.parse(_text(map, 'state') ?? '');
    final seller = _text(map, 'seller_nostr');
    final buyer = _text(map, 'buyer_nostr');
    final fiatAmount = _text(map, 'fiat_amount');
    final fiatCurrency = _text(map, 'fiat_currency');
    final amount = _text(map, 'amount_shannons');
    if (tradeId == null ||
        orderId == null ||
        phase == null ||
        seller == null ||
        buyer == null ||
        fiatAmount == null ||
        fiatCurrency == null ||
        amount == null) {
      return null;
    }
    return TradeSnapshot(
      tradeId: tradeId,
      orderId: orderId,
      phase: phase,
      sellerNostr: seller,
      buyerNostr: buyer,
      fiatAmount: fiatAmount,
      fiatCurrency: fiatCurrency,
      amountShannons: amount,
      reference: _text(map, 'reference'),
      holdInvoice: _text(map, 'hold_invoice'),
      payoutInvoice: _text(map, 'payout_invoice'),
      lockBy: unixSeconds(map['lock_by']),
      holdEndsAt: unixSeconds(map['hold_ends_at']),
      payBy: unixSeconds(map['pay_by']),
      releaseBy: unixSeconds(map['release_by']),
      outcome: _text(map, 'outcome'),
      paymentMethod: _text(map, 'payment_method') ?? '',
      solver: _text(map, 'solver'),
      namesSolver: map.containsKey('solver'),
      disputeStatus: _text(map, 'dispute_status'),
      disputeBy: _text(map, 'dispute_by'),
      resolution: _text(map, 'resolution'),
      coordinator: _storedPercent(map['coordinator']),
    );
  }
}

class TradesReply {
  const TradesReply(this.trades);

  final List<TradeSnapshot> trades;

  static TradesReply? tryParse(Object? payload) {
    final map = _map(payload);
    if (map == null) return null;
    final raw = map['trades'];
    if (raw is! List) return null;
    final trades = <TradeSnapshot>[];
    for (final item in raw) {
      final snapshot = TradeSnapshot.tryParse(item);
      if (snapshot == null) return null;
      trades.add(snapshot);
    }
    return TradesReply(trades);
  }
}

class ReasonPayload {
  const ReasonPayload(this.reason);

  final String reason;

  static ReasonPayload? tryParse(Object? payload) {
    final map = _map(payload);
    if (map == null) return null;
    final reason = _text(map, 'reason');
    if (reason == null) return null;
    return ReasonPayload(reason);
  }
}

Map<String, Object?>? _map(Object? value) {
  if (value is! Map) return null;
  return value.map((key, item) => MapEntry('$key', item));
}

(String, String)? _parties(Map<String, Object?> map) {
  final seller = _text(map, 'seller_nostr');
  final buyer = _text(map, 'buyer_nostr');
  if (seller == null || buyer == null) return null;
  return (seller, buyer);
}

int _storedPercent(Object? value) {
  final whole = _whole(value);
  if (whole == null || whole < 0 || whole > 10) return 0;
  return whole;
}

int? _whole(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return null;
}

String? _text(Map<String, Object?> map, String key) {
  final value = map[key];
  if (value is! String) return null;
  final trimmed = value.trim();
  if (trimmed.isEmpty) return null;
  return trimmed;
}
