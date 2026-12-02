import 'clocks.dart';
import 'phase.dart';

class TwineTrade {
  const TwineTrade({
    required this.id,
    required this.orderId,
    required this.phase,
    required this.updatedAt,
    this.holdInvoice,
    this.amountShannons,
    this.fiatAmount,
    this.fiatCurrency,
    this.reference,
    this.payoutFailure,
    this.notice,
    this.releaseFrom,
    this.sellerNostr,
    this.buyerNostr,
    this.lockBy,
    this.holdEndsAt,
    this.payBy,
    this.releaseBy,
    this.invoiceBy,
    this.solver,
    this.solverWindowSecs,
    this.record,
    this.disputeStatus,
    this.disputeBy,
    this.resolution,
    this.sealChallenge,
    this.paymentMethod,
    this.lockShannons,
    this.routingBudgetShannons,
    this.feeShannons,
    this.invoiceShannons,
    this.buyerFeeShannons,
    this.sellerFeeShannons,
    this.coordinator = 0,
  });

  final String id;
  final String orderId;
  final TradePhase phase;
  final DateTime updatedAt;
  final String? holdInvoice;
  final String? amountShannons;
  final String? fiatAmount;
  final String? fiatCurrency;
  final String? reference;
  final String? payoutFailure;
  final String? notice;

  /// Phase to restore when a release is refused.
  final TradePhase? releaseFrom;

  /// Named by the daemon on the hold invoice and again when fiat is due.
  final String? sellerNostr;
  final String? buyerNostr;
  final DateTime? lockBy;
  final DateTime? holdEndsAt;
  final DateTime? payBy;
  final DateTime? releaseBy;

  /// When the buyer must send the payout invoice, before a hold exists.
  final DateTime? invoiceBy;
  final String? solver;

  /// Solver decision time published with fiat-sent, in seconds.
  final int? solverWindowSecs;

  /// Public outcome: `settled`, `fiat-owed`, `buyer-unpaid`, or `unresolved`.
  final String? record;

  /// `initiated` or `in-progress` while open. A later value is how it ended.
  final String? disputeStatus;

  /// `buyer`, `seller`, or `auto`.
  final String? disputeBy;

  /// `seller-release`, `solver-award`, `buyer-unpaid`, or `fiat-owed`.
  final String? resolution;

  /// Challenge from the buyer's disputed reply. It goes inside the sealed chat.
  final String? sealChallenge;

  /// Method label from the post. Public.
  final String? paymentMethod;

  /// Shannons the hold invoice locks, including the routing budget.
  final String? lockShannons;

  /// Shannons inside the lock that cover Fiber routing.
  final String? routingBudgetShannons;

  /// Desk fee inside the lock.
  final String? feeShannons;

  /// Shannons the buyer invoice must name.
  final String? invoiceShannons;

  /// The buyer's half of the desk fee, already taken out of the invoice.
  final String? buyerFeeShannons;

  /// The seller's half of the desk fee, locked on the hold.
  final String? sellerFeeShannons;

  /// Percent frozen when the trade opened.
  final int coordinator;

  TwineTrade copyWith({
    String? orderId,
    TradePhase? phase,
    DateTime? updatedAt,
    String? holdInvoice,
    String? amountShannons,
    String? fiatAmount,
    String? fiatCurrency,
    String? reference,
    String? payoutFailure,
    bool keepPayoutFailure = true,
    String? notice,
    bool keepNotice = true,
    TradePhase? releaseFrom,
    bool keepReleaseFrom = true,
    String? sellerNostr,
    String? buyerNostr,
    DateTime? lockBy,
    DateTime? holdEndsAt,
    DateTime? payBy,
    DateTime? releaseBy,
    DateTime? invoiceBy,
    String? solver,
    bool keepSolver = true,
    int? solverWindowSecs,
    String? record,
    bool keepRecord = true,
    String? disputeStatus,
    bool keepDisputeStatus = true,
    String? disputeBy,
    bool keepDisputeBy = true,
    String? resolution,
    bool keepResolution = true,
    String? sealChallenge,
    bool keepSealChallenge = true,
    String? paymentMethod,
    String? lockShannons,
    String? routingBudgetShannons,
    String? feeShannons,
    String? invoiceShannons,
    String? buyerFeeShannons,
    String? sellerFeeShannons,
    int? coordinator,
    bool keepClocks = true,
  }) {
    return TwineTrade(
      id: id,
      orderId: orderId ?? this.orderId,
      phase: phase ?? this.phase,
      updatedAt: updatedAt ?? this.updatedAt,
      holdInvoice: holdInvoice ?? this.holdInvoice,
      amountShannons: amountShannons ?? this.amountShannons,
      fiatAmount: fiatAmount ?? this.fiatAmount,
      fiatCurrency: fiatCurrency ?? this.fiatCurrency,
      reference: reference ?? this.reference,
      payoutFailure: keepPayoutFailure
          ? (payoutFailure ?? this.payoutFailure)
          : payoutFailure,
      notice: keepNotice ? (notice ?? this.notice) : notice,
      releaseFrom: keepReleaseFrom
          ? (releaseFrom ?? this.releaseFrom)
          : releaseFrom,
      sellerNostr: sellerNostr ?? this.sellerNostr,
      buyerNostr: buyerNostr ?? this.buyerNostr,
      lockBy: lockBy ?? (keepClocks ? this.lockBy : null),
      holdEndsAt: holdEndsAt ?? (keepClocks ? this.holdEndsAt : null),
      payBy: payBy ?? (keepClocks ? this.payBy : null),
      releaseBy: releaseBy ?? (keepClocks ? this.releaseBy : null),
      invoiceBy: invoiceBy ?? (keepClocks ? this.invoiceBy : null),
      solver: keepSolver ? (solver ?? this.solver) : solver,
      solverWindowSecs: solverWindowSecs ?? this.solverWindowSecs,
      record: keepRecord ? (record ?? this.record) : record,
      disputeStatus: keepDisputeStatus
          ? (disputeStatus ?? this.disputeStatus)
          : disputeStatus,
      disputeBy: keepDisputeBy ? (disputeBy ?? this.disputeBy) : disputeBy,
      resolution: keepResolution ? (resolution ?? this.resolution) : resolution,
      sealChallenge: keepSealChallenge
          ? (sealChallenge ?? this.sealChallenge)
          : sealChallenge,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      lockShannons: lockShannons ?? this.lockShannons,
      routingBudgetShannons:
          routingBudgetShannons ?? this.routingBudgetShannons,
      feeShannons: feeShannons ?? this.feeShannons,
      invoiceShannons: invoiceShannons ?? this.invoiceShannons,
      buyerFeeShannons: buyerFeeShannons ?? this.buyerFeeShannons,
      sellerFeeShannons: sellerFeeShannons ?? this.sellerFeeShannons,
      coordinator: coordinator ?? this.coordinator,
    );
  }

  Map<String, Object?> toJson() {
    return {
      'id': id,
      'order_id': orderId,
      'phase': phase.wire,
      'updated_at': updatedAt.toIso8601String(),
      'hold_invoice': holdInvoice,
      'amount_shannons': amountShannons,
      'fiat_amount': fiatAmount,
      'fiat_currency': fiatCurrency,
      'reference': reference,
      'payout_failure': payoutFailure,
      'notice': notice,
      'release_from': releaseFrom?.wire,
      'seller_nostr': sellerNostr,
      'buyer_nostr': buyerNostr,
      'lock_by': unixJson(lockBy),
      'hold_ends_at': unixJson(holdEndsAt),
      'pay_by': unixJson(payBy),
      'release_by': unixJson(releaseBy),
      'invoice_by': unixJson(invoiceBy),
      'solver': solver,
      'solver_window_secs': solverWindowSecs,
      'record': record,
      'dispute_status': disputeStatus,
      'dispute_by': disputeBy,
      'resolution': resolution,
      'seal_challenge': sealChallenge,
      'payment_method': paymentMethod,
      'lock_shannons': lockShannons,
      'routing_budget_shannons': routingBudgetShannons,
      'fee_shannons': feeShannons,
      'invoice_shannons': invoiceShannons,
      'buyer_fee_shannons': buyerFeeShannons,
      'seller_fee_shannons': sellerFeeShannons,
      'coordinator': coordinator,
    };
  }

  static TwineTrade? fromJson(Object? value) {
    if (value is! Map) return null;
    final map = value.map((key, item) => MapEntry('$key', item));
    final id = _text(map, 'id');
    final orderId = _text(map, 'order_id') ?? '';
    final phase = TradePhase.parse(_text(map, 'phase') ?? '');
    final updatedAt = DateTime.tryParse(_text(map, 'updated_at') ?? '');
    if (id == null || phase == null || updatedAt == null) return null;
    return TwineTrade(
      id: id,
      orderId: orderId,
      phase: phase,
      updatedAt: updatedAt,
      holdInvoice: _optional(map, 'hold_invoice'),
      amountShannons: _optional(map, 'amount_shannons'),
      fiatAmount: _optional(map, 'fiat_amount'),
      fiatCurrency: _optional(map, 'fiat_currency'),
      reference: _optional(map, 'reference'),
      payoutFailure: _optional(map, 'payout_failure'),
      notice: _optional(map, 'notice'),
      releaseFrom: TradePhase.parse(_text(map, 'release_from') ?? ''),
      sellerNostr: _optional(map, 'seller_nostr'),
      buyerNostr: _optional(map, 'buyer_nostr'),
      lockBy: unixSeconds(map['lock_by']),
      holdEndsAt: unixSeconds(map['hold_ends_at']),
      payBy: unixSeconds(map['pay_by']),
      releaseBy: unixSeconds(map['release_by']),
      invoiceBy: unixSeconds(map['invoice_by']),
      solver: _optional(map, 'solver'),
      solverWindowSecs: _whole(map['solver_window_secs']),
      record: _optional(map, 'record'),
      disputeStatus: _optional(map, 'dispute_status'),
      disputeBy: _optional(map, 'dispute_by'),
      resolution: _optional(map, 'resolution'),
      sealChallenge: _optional(map, 'seal_challenge'),
      paymentMethod: _optional(map, 'payment_method'),
      lockShannons: _optional(map, 'lock_shannons'),
      routingBudgetShannons: _optional(map, 'routing_budget_shannons'),
      feeShannons: _optional(map, 'fee_shannons'),
      invoiceShannons: _optional(map, 'invoice_shannons'),
      buyerFeeShannons: _optional(map, 'buyer_fee_shannons'),
      sellerFeeShannons: _optional(map, 'seller_fee_shannons'),
      coordinator: _storedCoordinator(map['coordinator']),
    );
  }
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

int _storedCoordinator(Object? value) {
  if (value is int && value >= 0 && value <= 10) return value;
  if (value is num && value == value.roundToDouble()) {
    final percent = value.toInt();
    if (percent >= 0 && percent <= 10) return percent;
  }
  return 0;
}

String? _optional(Map<String, Object?> map, String key) {
  if (!map.containsKey(key) || map[key] == null) return null;
  return _text(map, key);
}
