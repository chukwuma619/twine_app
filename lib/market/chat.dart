import 'phase.dart';

/// A receipt photo, after it is re-encoded, has to stay small enough to upload.
const maxReceiptBytes = 2 * 1024 * 1024;

/// Blob servers that store opaque ciphertext. Keep this in step with
/// `SERVERS` in `rust/src/blossom.rs`.
const receiptHosts = <String>[
  'cdn.hzrd149.com',
  'nostr.download',
  'blossom-01.uid.ovh',
  'files.sovbit.host',
  'blssm.us',
];

const maxChatText = 1000;

enum TradeNoteKind {
  text,
  paymentDetails,
  paymentProof,
  status;

  String get wire {
    switch (this) {
      case TradeNoteKind.text:
        return 'text';
      case TradeNoteKind.paymentDetails:
        return 'payment-details';
      case TradeNoteKind.paymentProof:
        return 'payment-proof';
      case TradeNoteKind.status:
        return 'status';
    }
  }

  static TradeNoteKind? parse(String value) {
    for (final kind in TradeNoteKind.values) {
      if (kind.wire == value) return kind;
    }
    return null;
  }
}

class TradeNote {
  const TradeNote({
    required this.id,
    required this.tradeId,
    required this.at,
    required this.kind,
    this.author,
    this.text,
    this.amount,
    this.file,
  });

  final String id;
  final String tradeId;
  final DateTime at;
  final TradeNoteKind kind;
  final String? author;
  final String? text;
  final String? amount;

  /// Receipt stored as encrypted blobs. The chat event carries this pointer.
  final ReceiptFile? file;

  /// What the buyer should pay, as the seller wrote it.
  String get detailsText => text?.trim() ?? '';

  Map<String, Object?> toJson() {
    return {
      'id': id,
      'trade_id': tradeId,
      'at': at.toIso8601String(),
      'kind': kind.wire,
      'author': author,
      'text': text,
      'amount': amount,
      'file': file?.toJson(),
    };
  }

  static TradeNote? fromJson(Object? value) {
    if (value is! Map) return null;
    final map = value.map((key, item) => MapEntry('$key', item));
    final id = _text(map, 'id');
    final tradeId = _text(map, 'trade_id');
    final at = DateTime.tryParse(_text(map, 'at') ?? '');
    final kind = TradeNoteKind.parse(_text(map, 'kind') ?? '');
    if (id == null || tradeId == null || at == null || kind == null) {
      return null;
    }
    final file = ReceiptFile.tryParse(map['file']);
    if (kind == TradeNoteKind.paymentProof && file == null) return null;
    return TradeNote(
      id: id,
      tradeId: tradeId,
      at: at,
      kind: kind,
      author: _optional(map, 'author'),
      text: _optional(map, 'text'),
      amount: _optional(map, 'amount'),
      file: file,
    );
  }
}

/// A receipt photo stored on two blob servers. The bytes are not in the chat.
class ReceiptFile {
  const ReceiptFile({
    required this.urls,
    required this.mime,
    required this.bytes,
    required this.width,
    required this.height,
    required this.sha256,
  });

  final List<String> urls;
  final String mime;
  final int bytes;
  final int width;
  final int height;
  final String sha256;

  Map<String, Object?> toJson() {
    return {
      'urls': urls,
      'mime': mime,
      'bytes': bytes,
      'width': width,
      'height': height,
    };
  }

  static ReceiptFile? tryParse(Object? value) {
    if (value is! Map) return null;
    final map = value.map((key, item) => MapEntry('$key', item));
    final urls = map['urls'];
    final mime = map['mime'];
    final bytes = map['bytes'];
    final width = map['width'];
    final height = map['height'];
    if (urls is! List || urls.length < 2 || urls.length > 4) return null;
    if (mime != 'image/jpeg') return null;
    if (bytes is! int || bytes <= 0 || bytes > maxReceiptBytes) return null;
    if (width is! int || width <= 0 || width > 8192) return null;
    if (height is! int || height <= 0 || height > 8192) return null;
    final parsed = <({String url, String host, String hash})>[];
    for (final item in urls) {
      if (item is! String) return null;
      final part = receiptUrl(item);
      if (part == null) return null;
      parsed.add((url: item, host: part.host, hash: part.hash));
    }
    final hash = parsed.first.hash;
    final hosts = parsed.map((part) => part.host).toSet();
    if (hosts.length < 2 || parsed.any((part) => part.hash != hash)) {
      return null;
    }
    return ReceiptFile(
      urls: [for (final part in parsed) part.url],
      mime: mime,
      bytes: bytes,
      width: width,
      height: height,
      sha256: hash,
    );
  }
}

({String host, String hash})? receiptUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.scheme != 'https') return null;
  if (uri.userInfo.isNotEmpty || uri.hasQuery || uri.hasFragment) return null;
  if (uri.port != 443) return null;
  final host = uri.host.toLowerCase();
  if (!receiptHosts.contains(host)) return null;
  if (uri.pathSegments.length != 1) return null;
  final hash = uri.pathSegments.single.toLowerCase();
  if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(hash)) return null;
  return (host: host, hash: hash);
}

String? statusLine(TradePhase phase) {
  switch (phase) {
    case TradePhase.waitingFiat:
      return 'The CKB is locked. The payout route was checked, not reserved.';
    case TradePhase.fiatSent:
      return 'The buyer marked the payment as sent.';
    case TradePhase.disputed:
      return 'A dispute is open.';
    case TradePhase.settled:
      return 'The seller released the CKB.';
    case TradePhase.canceled:
      return 'The trade was canceled.';
    case TradePhase.expired:
      return 'The trade expired.';
    case TradePhase.refunding:
      return 'The CKB is being returned to the seller.';
    case TradePhase.awaitingRoute:
      return 'The CKB is locked. The payout invoice has no route yet, so fiat stays closed.';
    case TradePhase.waitingInvoice:
    case TradePhase.waitingHold:
    case TradePhase.releasing:
    case TradePhase.awaitingInvoice:
      return null;
  }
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
