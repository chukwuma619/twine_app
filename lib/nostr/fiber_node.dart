import 'dart:convert';

import '../market/amount.dart';

class HubCapacity {
  const HubCapacity({
    required this.maxOutboundShannons,
    required this.totalOutboundShannons,
    required this.maxInboundShannons,
    required this.totalInboundShannons,
    required this.openChannels,
  });

  final BigInt maxOutboundShannons;
  final BigInt totalOutboundShannons;
  final BigInt maxInboundShannons;
  final BigInt totalInboundShannons;
  final int openChannels;

  static HubCapacity? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final map = raw.map((key, item) => MapEntry('$key', item));
    final maxOut = _nonNegativeBigInt(map['max_outbound_shannons']);
    final totalOut = _nonNegativeBigInt(map['total_outbound_shannons']);
    final maxIn = _nonNegativeBigInt(map['max_inbound_shannons']);
    final totalIn = _nonNegativeBigInt(map['total_inbound_shannons']);
    final channels = _nonNegativeInt(map['open_channels']);
    if (maxOut == null ||
        totalOut == null ||
        maxIn == null ||
        totalIn == null ||
        channels == null) {
      return null;
    }
    return HubCapacity(
      maxOutboundShannons: maxOut,
      totalOutboundShannons: totalOut,
      maxInboundShannons: maxIn,
      totalInboundShannons: totalIn,
      openChannels: channels,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is HubCapacity &&
            other.maxOutboundShannons == maxOutboundShannons &&
            other.totalOutboundShannons == totalOutboundShannons &&
            other.maxInboundShannons == maxInboundShannons &&
            other.totalInboundShannons == totalInboundShannons &&
            other.openChannels == openChannels);
  }

  @override
  int get hashCode => Object.hash(
    maxOutboundShannons,
    totalOutboundShannons,
    maxInboundShannons,
    totalInboundShannons,
    openChannels,
  );
}

BigInt? _nonNegativeBigInt(Object? raw) {
  if (raw is int) {
    return raw < 0 ? null : BigInt.from(raw);
  }
  if (raw is String) {
    final trimmed = raw.trim();
    if (!RegExp(r'^\d+$').hasMatch(trimmed)) return null;
    return BigInt.tryParse(trimmed);
  }
  return null;
}

int? _nonNegativeInt(Object? raw) {
  if (raw is int) return raw < 0 ? null : raw;
  if (raw is num && raw == raw.roundToDouble()) {
    final value = raw.toInt();
    return value < 0 ? null : value;
  }
  return null;
}

class FiberAnnouncement {
  const FiberAnnouncement({
    required this.pubkey,
    required this.hasSolverField,
    required this.solverConfigured,
    this.solverWindowSecs,
    this.addresses = const [],
    this.coordinator,
    this.capacity,
  });

  final String pubkey;
  final bool hasSolverField;
  final bool solverConfigured;
  final int? solverWindowSecs;
  final List<String> addresses;

  /// Percent of the trade the hub collects. Null when this announcement does not say.
  final int? coordinator;
  final HubCapacity? capacity;

  static FiberAnnouncement? fromContent(String content) {
    final Object? decoded;
    try {
      decoded = jsonDecode(content);
    } catch (_) {
      return null;
    }
    if (decoded is! Map) return null;
    final map = decoded.map((key, item) => MapEntry('$key', item));
    final pubkey = map['pubkey'];
    if (pubkey is! String || pubkey.trim().isEmpty) return null;
    final rawWindow = map['solver_window_secs'];
    final int? solverWindowSecs;
    if (rawWindow is int) {
      solverWindowSecs = rawWindow;
    } else if (rawWindow is num) {
      solverWindowSecs = rawWindow.toInt();
    } else {
      solverWindowSecs = null;
    }
    final rawAddresses = map['addresses'];
    final addresses = [
      if (rawAddresses is List)
        for (final item in rawAddresses)
          if (item is String && item.trim().isNotEmpty) item.trim(),
    ];
    return FiberAnnouncement(
      pubkey: pubkey.trim(),
      hasSolverField: map.containsKey('solver'),
      solverConfigured: _listsSolver(map['solver']),
      solverWindowSecs: solverWindowSecs,
      addresses: addresses,
      coordinator: coordinatorRate(map['coordinator']),
      capacity: HubCapacity.tryParse(map['capacity']),
    );
  }
}

/// Summary of the hub's announced CKB channel capacity. Null when unannounced.
String? hubCapacitySummary(HubCapacity? capacity) {
  if (capacity == null) return null;
  if (capacity.openChannels == 0) {
    return 'This hub has no open CKB channels right now.';
  }
  final maxOut = shannonsToCkb(capacity.maxOutboundShannons.toString());
  final totalOut = shannonsToCkb(capacity.totalOutboundShannons.toString());
  final unit = capacity.openChannels == 1 ? 'channel' : 'channels';
  return 'Hub capacity: up to $maxOut CKB per payout ($totalOut CKB total outbound across ${capacity.openChannels} $unit).';
}

/// Warning shown to a buyer before taking past the hub's outbound capacity.
String? takeCapacityWarning(HubCapacity? capacity, BigInt? invoiceShannons) {
  if (capacity == null) return null;
  if (capacity.openChannels == 0 ||
      capacity.maxOutboundShannons <= BigInt.zero) {
    return 'This hub reports no outbound CKB capacity right now. Taking may wait in awaiting-route until the hub adds liquidity.';
  }
  if (invoiceShannons != null &&
      invoiceShannons > capacity.maxOutboundShannons) {
    final payoutCkb = shannonsToCkb(invoiceShannons.toString());
    final maxOut = shannonsToCkb(capacity.maxOutboundShannons.toString());
    return 'This payout ($payoutCkb CKB) exceeds the hub\'s largest outbound channel ($maxOut CKB). It may wait in awaiting-route until the hub has enough liquidity.';
  }
  return null;
}

/// Highest coordinator the daemon will publish, as a percent.
const maxCoordinatorPercent = 10;

/// Whole percent from an announcement. Above [maxCoordinatorPercent] is ignored.
int? coordinatorRate(Object? value) {
  final int? percent;
  if (value is int) {
    percent = value;
  } else if (value is num && value == value.roundToDouble()) {
    percent = value.toInt();
  } else {
    return null;
  }
  if (percent < 0 || percent > maxCoordinatorPercent) return null;
  return percent;
}

/// Shown before a trader locks CKB. Null when the hub has not published a coordinator.
String? coordinatorFeeNotice(int? percent) {
  if (percent == null) return null;
  if (percent <= 0) {
    return 'This hub collects 0% on a trade.';
  }
  return 'This hub collects $percent% on a completed trade, split between the buyer and the seller. The buyer invoices the trade minus their half. The seller locks their half on the hold. A trade that does not pay the buyer returns both.';
}

String? openFiberNode(String content) {
  return FiberAnnouncement.fromContent(content)?.pubkey;
}

bool _listsSolver(Object? raw) {
  if (raw is! List) return false;
  for (final item in raw) {
    if (item is! Map) continue;
    final pubkey = item['pubkey'];
    if (pubkey is String && pubkey.trim().isNotEmpty) return true;
  }
  return false;
}
