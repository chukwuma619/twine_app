import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'chat.dart';

/// A receipt photo after it has been re-encoded. Re-encoding drops EXIF.
class ReceiptDraft {
  const ReceiptDraft({
    required this.bytes,
    required this.width,
    required this.height,
  });

  final Uint8List bytes;
  final int width;
  final int height;
}

/// Shrinks a receipt so the longest edge is at most 1600 px and the JPEG
/// fits in [maxReceiptBytes]. Returns null when the bytes are not an image,
/// or when they are still too large after the last step.
ReceiptDraft? compressReceipt(Uint8List bytes) {
  if (bytes.isEmpty) return null;
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;

  const steps = <(int, int)>[
    (1600, 75),
    (1600, 60),
    (1280, 70),
    (1280, 55),
    (960, 60),
  ];
  for (final (edge, quality) in steps) {
    final fitted = _fit(decoded, edge);
    final encoded = img.encodeJpg(fitted, quality: quality);
    if (encoded.length <= maxReceiptBytes) {
      return ReceiptDraft(
        bytes: encoded,
        width: fitted.width,
        height: fitted.height,
      );
    }
  }
  return null;
}

img.Image _fit(img.Image source, int edge) {
  final longest = source.width > source.height ? source.width : source.height;
  if (longest <= edge) return source;
  if (source.width >= source.height) {
    return img.copyResize(
      source,
      width: edge,
      interpolation: img.Interpolation.average,
    );
  }
  return img.copyResize(
    source,
    height: edge,
    interpolation: img.Interpolation.average,
  );
}
