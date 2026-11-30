import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:twine_app/market/chat.dart';
import 'package:twine_app/market/receipt.dart';

void main() {
  test('a small photo is re-encoded as jpeg', () {
    final tiny = img.encodeJpg(img.Image(width: 2, height: 2), quality: 40);
    final picture = compressReceipt(tiny);
    expect(picture, isNotNull);
    expect(picture!.width, 2);
    expect(picture.height, 2);
    expect(picture.bytes.length, lessThanOrEqualTo(maxReceiptBytes));
    expect(img.decodeJpg(picture.bytes), isNotNull);
  });

  test('bytes that are not an image are refused', () {
    expect(compressReceipt(Uint8List.fromList([1, 2, 3, 4])), isNull);
    expect(compressReceipt(Uint8List(0)), isNull);
  });

  test('a wide photo is re-encoded within 1600 px', () {
    final source = img.Image(width: 1800, height: 900);
    for (var y = 0; y < source.height; y += 4) {
      for (var x = 0; x < source.width; x += 4) {
        source.setPixelRgb(x, y, x & 255, y & 255, 40);
      }
    }
    final picture = compressReceipt(img.encodeJpg(source, quality: 90));
    expect(picture, isNotNull);
    expect(picture!.width, 1600);
    expect(picture.bytes.length, lessThanOrEqualTo(maxReceiptBytes));
    expect(img.decodeJpg(picture.bytes)?.width, 1600);
  });

  test('compression can run off the calling isolate', () async {
    final tiny = img.encodeJpg(img.Image(width: 8, height: 6), quality: 40);
    final picture = await compute(compressReceipt, Uint8List.fromList(tiny));
    expect(picture?.width, 8);
    expect(picture?.height, 6);
  });
}
