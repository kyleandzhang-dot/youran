import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_scene_lighting.dart';

void main() {
  test('Story time fades across dawn and dusk without depending on real time', () {
    expect(novelSceneNightMix(periodKey: 'noon'), 0);
    expect(novelSceneNightMix(periodKey: 'evening'), .55);
    expect(novelSceneNightMix(periodKey: 'night'), 1);
    expect(novelSceneNightMix(periodKey: 'midnight'), 1);
    expect(novelSceneNightMix(periodKey: 'noon', minuteOfDay: 360), .5);
    expect(novelSceneNightMix(periodKey: 'noon', minuteOfDay: 1110), .5);
    expect(novelSceneNightMix(periodKey: 'night', minuteOfDay: 720), 0);
    expect(novelSceneNightMix(periodKey: '', minuteOfDay: -1), 0);
  });

  test('Night plate blends over the exact same destination; fallback stays visible', () async {
    Future<ui.Image> solid(ui.Color color) async {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawColor(color, ui.BlendMode.src);
      final picture = recorder.endRecording();
      final image = await picture.toImage(8, 4);
      picture.dispose();
      return image;
    }
    final night = await solid(const ui.Color(0xFF0000FF));
    for (final amount in <double>[0, .5, 1]) {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.drawColor(const ui.Color(0xFFFF0000), ui.BlendMode.src);
      paintNovelSceneNight(canvas, const ui.Rect.fromLTWH(2, 1, 4, 2),
          amount: amount, nightImage: night);
      final picture = recorder.endRecording();
      final image = await picture.toImage(8, 4);
      final bytes = (await image.toByteData())!;
      final inside = (1 * 8 + 3) * 4;
      expect(bytes.getUint8(0), 255); // Outside the destination is untouched.
      expect(bytes.getUint8(inside), closeTo(255 * (1 - amount), 1));
      expect(bytes.getUint8(inside + 2), closeTo(255 * amount, 1));
      picture.dispose();
      image.dispose();
    }
    final recorder = ui.PictureRecorder();
    paintNovelSceneNight(ui.Canvas(recorder), const ui.Rect.fromLTWH(0, 0, 8, 4), amount: 1);
    final picture = recorder.endRecording();
    final image = await picture.toImage(8, 4);
    final bytes = (await image.toByteData())!;
    expect(bytes.getUint8(3), greaterThan(0));
    expect(bytes.getUint8(3), lessThan(255));
    image.dispose();
    picture.dispose();
    night.dispose();
  });
}
