import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_story_lens.dart';

void main() {
  test(
    'scenery softens away from the player while actors stay sharp',
    () async {
      for (final focus in [.34, .68]) {
        final recorder = PictureRecorder();
        final canvas = Canvas(recorder);
        void stripes(Canvas c, double width) {
          final paint = Paint()..color = const Color(0xffffffff);
          for (var x = 0.0; x < width; x += 2) {
            c.drawRect(Rect.fromLTWH(x, 0, 1, 100), paint);
          }
        }

        NovelStoryLens.paintScene(canvas, const Size(100, 100), focus, (c) {
          c.drawColor(const Color(0xff000000), BlendMode.src);
          stripes(c, 100);
        });
        canvas.drawRect(const Rect.fromLTWH(0, 0, 10, 100), Paint());
        stripes(canvas, 10);
        final picture = recorder.endRecording();
        final image = await picture.toImage(100, 100);
        final data = (await image.toByteData())!;
        int contrast(int x, int y) {
          final offset = (100 * y + x) * 4;
          return data.getUint8(offset) - data.getUint8(offset + 4);
        }

        expect(contrast(50, 2), lessThan(100));
        expect(contrast(50, 98), lessThan(180));
        expect(contrast(50, (focus * 100).round()), greaterThan(230));
        expect(contrast(50, 32), focus < .5 ? greaterThan(230) : lessThan(210));
        expect(contrast(4, 2), 255);
        image.dispose();
        picture.dispose();
      }
    },
  );
}
