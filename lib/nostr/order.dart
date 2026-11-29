import 'dart:convert';

enum PostStatus {
  open,
  canceled;

  String get wire {
    switch (this) {
      case PostStatus.open:
        return 'open';
      case PostStatus.canceled:
        return 'canceled';
    }
  }

  static PostStatus? parse(String value) {
    switch (value) {
      case 'open':
        return PostStatus.open;
      case 'canceled':
        return PostStatus.canceled;
      default:
        return null;
    }
  }
}

class TwineOrder {
  const TwineOrder({
    required this.orderId,
    required this.makerNostrPubkey,
    this.makerFiberPubkey,
    required this.availableCkb,
    required this.fiatCurrency,
    required this.pricePerCkb,
    required this.min,
    required this.max,
    required this.holdHours,
    required this.updatedAt,
    this.status = PostStatus.open,
    this.reservedCkb,
    this.paymentMethod = '',
  });

  final String orderId;
  final String makerNostrPubkey;
  final String? makerFiberPubkey;
  final String availableCkb;
  final String fiatCurrency;
  final String pricePerCkb;
  final String min;
  final String max;
  final int holdHours;
  final DateTime updatedAt;
  final PostStatus status;
  final String? reservedCkb;

  /// How the buyer pays. On the public book. Empty on an older post.
  final String paymentMethod;

  bool get hasReserved {
    final value = double.tryParse(reservedCkb ?? '');
    if (value == null) return false;
    return value > 0;
  }

  TwineOrder copyWith({PostStatus? status, String? reservedCkb}) {
    return TwineOrder(
      orderId: orderId,
      makerNostrPubkey: makerNostrPubkey,
      makerFiberPubkey: makerFiberPubkey,
      availableCkb: availableCkb,
      fiatCurrency: fiatCurrency,
      pricePerCkb: pricePerCkb,
      min: min,
      max: max,
      holdHours: holdHours,
      updatedAt: updatedAt,
      status: status ?? this.status,
      reservedCkb: reservedCkb ?? this.reservedCkb,
      paymentMethod: paymentMethod,
    );
  }

  bool get hasCkb {
    final value = double.tryParse(availableCkb);
    if (value == null) return true;
    return value > 0;
  }

  /// Parses a daemon-signed order after Rust has already checked the event.
  static TwineOrder? fromVerified({
    required String content,
    required String identifier,
    required DateTime updatedAt,
  }) {
    final Object? decoded;
    try {
      decoded = jsonDecode(content);
    } catch (_) {
      return null;
    }
    final order = tryParse(decoded, updatedAt: updatedAt);
    if (order == null || order.orderId != identifier) return null;
    return order;
  }

  static TwineOrder? tryParse(Object? value, {required DateTime updatedAt}) {
    final map = _map(value);
    if (map == null) return null;
    final orderId = _text(map, 'order_id');
    final side = _text(map, 'side');
    final makerNostr = _text(map, 'maker_nostr_pubkey');
    final available = _text(map, 'available_ckb');
    final currency = _text(map, 'fiat_currency');
    final price = _text(map, 'price_per_ckb');
    final min = _text(map, 'min');
    final max = _text(map, 'max');
    final holdHours = _hours(map['hold_hours']);
    final status = map.containsKey('status')
        ? PostStatus.parse(_text(map, 'status') ?? '')
        : PostStatus.open;
    if (side != null && side != 'sell') return null;
    if (orderId == null ||
        makerNostr == null ||
        available == null ||
        currency == null ||
        price == null ||
        min == null ||
        max == null ||
        holdHours == null ||
        status == null) {
      return null;
    }
    return TwineOrder(
      orderId: orderId,
      makerNostrPubkey: makerNostr,
      makerFiberPubkey: _text(map, 'maker_fiber_pubkey'),
      availableCkb: available,
      fiatCurrency: currency,
      pricePerCkb: price,
      min: min,
      max: max,
      holdHours: holdHours,
      updatedAt: updatedAt,
      status: status,
      reservedCkb: _text(map, 'reserved_ckb'),
      paymentMethod: _text(map, 'payment_method') ?? '',
    );
  }

  Map<String, Object?> toJson() {
    return {
      'order_id': orderId,
      'maker_nostr_pubkey': makerNostrPubkey,
      if (makerFiberPubkey != null) 'maker_fiber_pubkey': makerFiberPubkey,
      'available_ckb': availableCkb,
      'fiat_currency': fiatCurrency,
      'price_per_ckb': pricePerCkb,
      'min': min,
      'max': max,
      'hold_hours': holdHours,
      'status': status.wire,
      'updated_at': updatedAt.toIso8601String(),
      'reserved_ckb': reservedCkb,
      if (paymentMethod.isNotEmpty) 'payment_method': paymentMethod,
    };
  }

  static TwineOrder? fromJson(Object? value) {
    final map = _map(value);
    if (map == null) return null;
    final updatedAt = DateTime.tryParse(_text(map, 'updated_at') ?? '');
    if (updatedAt == null) return null;
    return tryParse(value, updatedAt: updatedAt);
  }
}

Map<String, Object?>? _map(Object? value) {
  if (value is! Map) return null;
  return value.map((key, item) => MapEntry('$key', item));
}

String? _text(Map<String, Object?> map, String key) {
  final value = map[key];
  if (value is! String) return null;
  final trimmed = value.trim();
  if (trimmed.isEmpty) return null;
  return trimmed;
}

int? _hours(Object? value) {
  if (value is int && value > 0) return value;
  if (value is num && value > 0 && value == value.roundToDouble()) {
    return value.toInt();
  }
  return null;
}
