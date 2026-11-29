import 'dart:convert';

const ckbRateStaleAfter = Duration(minutes: 15);

class CkbRates {
  CkbRates({required this.publishedAt, required Map<String, String> rates})
    : rates = _kept(rates);

  final DateTime publishedAt;
  final Map<String, String> rates;

  bool isStale([DateTime? now]) {
    final clock = (now ?? DateTime.now()).toUtc();
    return clock.difference(publishedAt.toUtc()) > ckbRateStaleAfter;
  }

  bool isNewerThan(CkbRates? previous) {
    if (previous == null) return true;
    return !publishedAt.isBefore(previous.publishedAt);
  }

  CkbQuote? quote(String currency, {DateTime? now}) {
    final code = _code(currency);
    if (code == null) return null;
    final raw = rates[code];
    if (raw == null) return null;
    final amount = formatRateAmount(raw);
    if (amount == null) return null;
    return CkbQuote(amount: amount, currency: code, stale: isStale(now));
  }

  static CkbRates? tryParse(String content) {
    final decoded = _object(content);
    if (decoded == null) return null;
    final publishedAt = _publishedAt(decoded['published_at']);
    final rawRates = decoded['rates'];
    if (publishedAt == null || rawRates is! Map) return null;
    final rates = <String, String>{};
    for (final entry in rawRates.entries) {
      final code = _code(entry.key.toString());
      final amount = _amount(entry.value);
      if (code == null || amount == null) continue;
      rates[code] = amount;
    }
    if (rates.isEmpty) return null;
    return CkbRates(publishedAt: publishedAt, rates: rates);
  }
}

class CkbQuote {
  const CkbQuote({
    required this.amount,
    required this.currency,
    required this.stale,
  });

  final String amount;
  final String currency;
  final bool stale;

  String get line => stale
      ? 'Market 1 CKB = $amount $currency · outdated'
      : 'Market 1 CKB = $amount $currency';
}

String? formatRateAmount(String raw) {
  final value = double.tryParse(raw.trim());
  if (value == null || value <= 0 || !value.isFinite) return null;
  if (value >= 1) return value.toStringAsFixed(2);
  var text = value.toStringAsFixed(8);
  text = text.replaceFirst(RegExp(r'0+$'), '');
  text = text.replaceFirst(RegExp(r'\.$'), '');
  return text;
}

Map<String, dynamic>? _object(String content) {
  try {
    final decoded = jsonDecode(content);
    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is Map) {
      return decoded.map((key, value) => MapEntry(key.toString(), value));
    }
  } catch (_) {}
  return null;
}

DateTime? _publishedAt(Object? raw) {
  final secs = switch (raw) {
    int value => value,
    _ => null,
  };
  if (secs == null || secs <= 0) return null;
  return DateTime.fromMillisecondsSinceEpoch(secs * 1000, isUtc: true);
}

String? _amount(Object? raw) {
  final text = switch (raw) {
    num value => value.toString(),
    String value => value.trim(),
    _ => null,
  };
  if (text == null || formatRateAmount(text) == null) return null;
  return text;
}

Map<String, String> _kept(Map<String, String> rates) {
  final kept = <String, String>{};
  for (final entry in rates.entries) {
    final code = _code(entry.key);
    if (code == null || formatRateAmount(entry.value) == null) continue;
    kept[code] = entry.value.trim();
  }
  return kept;
}

String? _code(String raw) {
  final code = raw.trim().toUpperCase();
  if (code.length != 3) return null;
  for (final unit in code.codeUnits) {
    if (unit < 0x41 || unit > 0x5a) return null;
  }
  return code;
}
