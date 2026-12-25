import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_scene_npc.dart';

void main() {
  test('only the part of the silhouette behind a prop is outlined', () async {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    paintNovelOccludedRim(
      canvas,
      const Rect.fromLTWH(0, 0, 64, 64),
      (c) => c.drawRect(const Rect.fromLTWH(32, 0, 32, 64), Paint()),
      (c) => c.drawCircle(const Offset(32, 32), 22, Paint()),
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage(64, 64);
    final bytes = (await image.toByteData())!;
    int alpha(int x, int y) => bytes.getUint8(4 * (y * 64 + x) + 3);
    expect(alpha(53, 32), greaterThan(150));
    expect(alpha(10, 32), 0);
    expect(alpha(32, 32), 0);
    expect(alpha(54, 10), 0);
    image.dispose();
    picture.dispose();
  });
}
