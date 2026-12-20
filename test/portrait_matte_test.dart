import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/portrait_matte.dart';

void main() {
  test(
    'removes internal backing while keeping eye glints and a white shirt',
    () {
      final pixels = Uint8List(40 * 40 * 4);
      for (var y = 2; y < 38; y++) {
        for (var x = 2; x < 38; x++) {
          final white =
              (x == 5 && y == 5) ||
              (x >= 10 && x < 16 && y >= 10 && y < 16) ||
              (x > 20 && y > 15);
          final k = 4 * (y * 40 + x);
          pixels.fillRange(k, k + 3, white ? 255 : 55);
          pixels[k + 3] = 255;
        }
      }
      expect(clearPortraitWhiteIslands(pixels, 40, 40), isTrue);
      expect(pixels[4 * (40 * 5 + 5) + 3], 255);
      expect(pixels[4 * (40 * 12 + 12) + 3], 0);
      expect(pixels[4 * (40 * 23 + 27) + 3], 255);
      expect(clearPortraitWhiteIslands(pixels, 40, 40), isFalse);
    },
  );
}
