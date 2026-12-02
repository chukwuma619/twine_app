import 'dart:convert';

class FiberAnnouncement {
  const FiberAnnouncement({
    required this.pubkey,
    required this.hasSolverField,
    required this.solverConfigured,
    this.solverWindowSecs,
    this.addresses = const [],
    this.coordinator,
  });

  final String pubkey;
  final bool hasSolverField;
  final bool solverConfigured;
  final int? solverWindowSecs;
  final List<String> addresses;

  /// Percent of the trade the hub collects. Null when this announcement does not say.
  final int? coordinator;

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
    );
  }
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
