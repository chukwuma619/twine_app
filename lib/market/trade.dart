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
    this.paymentDetails,
    this.lockShannons,
    this.routingBudgetShannons,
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

  /// Account from the post. Fixed for this trade.
  final String? paymentDetails;

  /// Shannons the hold invoice locks, including the routing budget.
  final String? lockShannons;

  /// Shannons inside the lock that cover Fiber routing.
  final String? routingBudgetShannons;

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
    int? solverWindowSecs,
    String? record,
    bool keepRecord = true,
    String? paymentDetails,
    String? lockShannons,
    String? routingBudgetShannons,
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
      solver: solver ?? this.solver,
      solverWindowSecs: solverWindowSecs ?? this.solverWindowSecs,
      record: keepRecord ? (record ?? this.record) : record,
      paymentDetails: paymentDetails ?? this.paymentDetails,
      lockShannons: lockShannons ?? this.lockShannons,
      routingBudgetShannons: routingBudgetShannons ?? this.routingBudgetShannons,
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
      'payment_details': paymentDetails,
      'lock_shannons': lockShannons,
      'routing_budget_shannons': routingBudgetShannons,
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
      paymentDetails: _optional(map, 'payment_details'),
      lockShannons: _optional(map, 'lock_shannons'),
      routingBudgetShannons: _optional(map, 'routing_budget_shannons'),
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

String? _optional(Map<String, Object?> map, String key) {
  if (!map.containsKey(key) || map[key] == null) return null;
  return _text(map, key);
}
