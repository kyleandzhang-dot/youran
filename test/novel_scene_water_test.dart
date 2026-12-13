import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_scene_water.dart';

void main() {
  test(
    'Water regions reject invalid coordinates and preserve rock exclusions',
    () {
      expect(
        NovelWaterRegion.fromJson({
          'enabled': true,
          'regions': [
            [
              [0, 0],
              [1, 0],
              [double.nan, 1],
            ],
          ],
        }),
        isNull,
      );
      final region = NovelWaterRegion.fromJson({
        'enabled': true,
        'regions': [
          [
            [0, 0],
            [1, 0],
            [1, 1],
            [0, 1],
          ],
        ],
        'exclusions': [
          [
            [.4, .4],
            [.6, .4],
            [.6, .6],
            [.4, .6],
          ],
        ],
      })!;
      final path = region.path(const ui.Size(100, 100));
      expect(path.contains(const ui.Offset(20, 20)), isTrue);
      expect(path.contains(const ui.Offset(50, 50)), isFalse);
    },
  );

  testWidgets('Calibrated reef mask excludes sky and foreground rocks', (
    tester,
  ) async {
    final data = jsonDecode(
      await rootBundle.loadString('assets/effects/scene_water_profiles.json'),
    );
    final region = NovelWaterRegion.fromJson(
      Map<String, dynamic>.from(data['profiles'][0]),
    )!;
    final path = region.path(const ui.Size(1536, 864));
    expect(path.contains(const ui.Offset(400, 200)), isTrue);
    expect(path.contains(const ui.Offset(650, 380)), isTrue);
    expect(path.contains(const ui.Offset(400, 100)), isFalse);
    expect(path.contains(const ui.Offset(1040, 435)), isFalse);
    expect(path.contains(const ui.Offset(500, 700)), isFalse);
  });

  testWidgets('Surf advances, retreats and excludes foreground rocks', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final effect = await NovelSceneWater.load({
        'mode': 'side_scroll_backdrop',
        'render_mode': 'full_scene_plate',
        'url': 'surf-test',
        'water_effect': {
          'source_url': 'surf-test',
          'enabled': true,
          'regions': [
            [
              [.1, .1],
              [.9, .1],
              [.9, .4],
              [.1, .4],
            ],
          ],
          'exclusions': [
            [
              [.45, .55],
              [.55, .55],
              [.55, .75],
              [.45, .75],
            ],
          ],
          'surf_regions': [
            {
              'polygon': [
                [.2, .4],
                [.8, .4],
                [.8, .8],
                [.2, .8],
              ],
              'from': [.3, .4],
              'to': [.3, .8],
            },
          ],
        },
      });
      expect(effect, isNotNull);
      final r = ui.PictureRecorder();
      ui.Canvas(r).drawColor(const ui.Color(0xFF78949C), ui.BlendMode.src);
      final pic = r.endRecording();
      final day = await pic.toImage(256, 128);
      pic.dispose();
      Future<int> alpha(double t, int x, int y) async {
        final r = ui.PictureRecorder();
        effect!.paint(
          ui.Canvas(r),
          const ui.Rect.fromLTWH(0, 0, 256, 128),
          day: day,
          nightMix: 0,
          seconds: t,
        );
        final pic = r.endRecording();
        final image = await pic.toImage(256, 128);
        pic.dispose();
        final bytes = (await image.toByteData())!;
        final a = bytes.getUint8((y * 256 + x) * 4 + 3);
        image.dispose();
        return a;
      }

      expect(await alpha(0, 80, 87), lessThan(8));
      expect(await alpha(2.5, 80, 87), greaterThan(100));
      expect(await alpha(5.99, 80, 87), lessThan(8));
      expect(await alpha(2.5, 128, 80), 0);
      expect(await alpha(2.5, 240, 110), 0);
      day.dispose();
      effect!.dispose();
    });
  });

  testWidgets(
    'GPU water changes over time only inside mask and respects night lighting',
    (tester) async {
      await tester.runAsync(() async {
        final effect = await NovelSceneWater.load({
          'mode': 'side_scroll_backdrop',
          'render_mode': 'full_scene_plate',
          'url': 'test-plate',
          'water_effect': {
            'enabled': true,
            'source_url': 'test-plate',
            'regions': [
              [
                [.1, .2],
                [.9, .2],
                [.9, .9],
                [.1, .9],
              ],
            ],
            'exclusions': [
              [
                [.45, .4],
                [.55, .4],
                [.55, .6],
                [.45, .6],
              ],
            ],
          },
        });
        expect(effect, isNotNull);
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        for (var x = 0; x < 256; x++) {
          canvas.drawRect(
            ui.Rect.fromLTWH(x.toDouble(), 0, 1, 128),
            ui.Paint()
              ..color = ui.Color.fromARGB(
                255,
                30 + x % 80,
                80 + x % 120,
                120 + x % 100,
              ),
          );
        }
        final picture = recorder.endRecording();
        final day = await picture.toImage(256, 128);
        picture.dispose();
        Future<ui.Image> render(double seconds, double nightMix) async {
          final recorder = ui.PictureRecorder();
          effect!.paint(
            ui.Canvas(recorder),
            const ui.Rect.fromLTWH(0, 0, 256, 128),
            day: day,
            nightMix: nightMix,
            seconds: seconds,
          );
          final pic = recorder.endRecording();
          try {
            return await pic.toImage(256, 128);
          } finally {
            pic.dispose();
          }
        }

        final first = await render(0, 0);
        final second = await render(2, 0);
        final night = await render(2, 1);
        final a = (await first.toByteData())!;
        final b = (await second.toByteData())!;
        final n = (await night.toByteData())!;
        int index(int x, int y) => (y * 256 + x) * 4;
        expect(a.getUint8(index(10, 10) + 3), 0);
        expect(a.getUint8(index(128, 64) + 3), 0);
        expect(a.getUint8(index(80, 60) + 3), 255);
        var changed = 0;
        for (var i = 0; i < a.lengthInBytes; i += 4) {
          if (a.getUint8(i) != b.getUint8(i)) changed++;
          expect(a.getUint8(i + 3), b.getUint8(i + 3));
        }
        expect(changed, greaterThan(500));
        expect(
          n.getUint8(index(80, 60) + 1),
          lessThan(b.getUint8(index(80, 60) + 1)),
        );
        first.dispose();
        second.dispose();
        night.dispose();
        day.dispose();
        effect!.dispose();
      });
    },
  );
}
