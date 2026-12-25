import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_scene_character_motion.dart';

void main() {
  testWidgets('细像素立绘保留脚底锚点、比例和透明轮廓', (tester) async {
    await tester.runAsync(() async {
      final r = ui.PictureRecorder();
      ui.Canvas(r).drawRect(const ui.Rect.fromLTWH(0, 0, 108, 220),
          ui.Paint()..color = const ui.Color(0xffca8747));
      final picture = r.endRecording();
      final source = await trimNovelSceneCharacterPadding(await picture.toImage(110, 222));
      picture.dispose();
      final anchor = novelSceneCharacterFootAnchor(source);
      final sprite = await finePixelCharacter(source);
      expect(sprite.height, 168);
      expect(sprite.width, 83);
      expect(novelSceneCharacterFootAnchor(sprite), anchor);
      final bytes = (await sprite.toByteData())!;
      expect(bytes.getUint8(3), 255);
      expect(bytes.getUint8(bytes.lengthInBytes - 1), 0);
      sprite.dispose();
    });
  });

  testWidgets('Matte cleanup preserves opaque skin and the alpha silhouette', (tester) async {
    await tester.runAsync(() async {
      final r = ui.PictureRecorder();
      final c = ui.Canvas(r);
      c.drawRect(const ui.Rect.fromLTWH(3, 4, 1, 24), ui.Paint()..color = const ui.Color(0x80FFFFFF));
      c.drawRect(const ui.Rect.fromLTWH(4, 4, 20, 24), ui.Paint()..color = const ui.Color(0xFFCCAA88));
      final p = r.endRecording();
      final source = await p.toImage(32, 32); p.dispose();
      final cleaned = await softenNovelSceneMatte(source);
      final data = (await cleaned.toByteData())!;
      final center = (16*32+16)*4;
      expect(data.getUint8(center+3), 255);
      expect(data.getUint8(center), 0xCC);
      expect(data.getUint8(center+1), 0xAA);
      expect(data.getUint8(center+2), 0x88);
      expect(data.getUint8((16*32+3)*4+3), closeTo(128, 1));
      expect(data.getUint8(3), 0);
      cleaned.dispose();
    });
  });

  test('Thin portraits retain a substantial height-based ground shadow', () {
    final thin = novelSceneGroundShadowSize(const ui.Size(20, 200));
    final regular = novelSceneGroundShadowSize(const ui.Size(100, 200));
    expect(thin.width, 96);
    expect(thin.height, 20);
    expect(thin, regular);
    expect(thin.width, greaterThan(20 * 4));
  });

  testWidgets(
    'Transparent outer padding is trimmed while body pixels are preserved',
    (tester) async {
      await tester.runAsync(() async {
        final r = ui.PictureRecorder();
        ui.Canvas(r).drawRect(
          const ui.Rect.fromLTWH(20, 30, 40, 80),
          ui.Paint()..color = const ui.Color(0xFFCCAA88),
        );
        final p = r.endRecording();
        final source = await p.toImage(100, 150);
        p.dispose();
        final trimmed = await trimNovelSceneCharacterPadding(source);
        expect(trimmed.width, 44);
        expect(trimmed.height, 84);
        expect(novelSceneCharacterFootAnchor(trimmed), closeTo(82 / 84, 1e-9));
        final data = (await trimmed.toByteData())!;
        expect(data.getUint8((20 * 44 + 20) * 4 + 3), 255);
        expect(data.getUint8((20 * 44 + 20) * 4), 0xCC);
        expect(data.getUint8(3), 0);
        trimmed.dispose();
      });
    },
  );

  testWidgets(
    'Soft baked shadow below boots cannot lift the standing character',
    (tester) async {
      await tester.runAsync(() async {
        final r = ui.PictureRecorder();
        final canvas = ui.Canvas(r);
        canvas.drawRect(
          const ui.Rect.fromLTWH(20, 10, 40, 100),
          ui.Paint()..color = const ui.Color(0xFFCCAA88),
        );
        canvas.drawRect(
          const ui.Rect.fromLTWH(10, 110, 60, 20),
          ui.Paint()..color = const ui.Color(0x32000000),
        );
        final p = r.endRecording();
        final image = await p.toImage(100, 150);
        p.dispose();
        final trimmed = await trimNovelSceneCharacterPadding(image);
        final anchor = novelSceneCharacterFootAnchor(trimmed);
        expect(anchor, closeTo(102 / 124, 1e-9));
        final ground = 200.0;
        final top = ground - trimmed.height * anchor;
        expect(top + 102, closeTo(ground, 1e-9));
        trimmed.dispose();
      });
    },
  );

  testWidgets(
    'Original gait keeps moving portrait visible across all stride phases',
    (tester) async {
      await tester.runAsync(() async {
        final r = ui.PictureRecorder();
        ui.Canvas(r).drawColor(const ui.Color(0xFFBBA080), ui.BlendMode.src);
        final p = r.endRecording();
        final image = await p.toImage(100, 200);
        p.dispose();
        for (final phase in [0.0, 1.57, 3.14, 4.71]) {
          final r = ui.PictureRecorder();
          paintNovelSceneCharacter(
            ui.Canvas(r),
            image,
            const ui.Rect.fromLTWH(10, 10, 100, 200),
            phase: phase,
            strength: 1,
          );
          final p = r.endRecording();
          final frame = await p.toImage(140, 240);
          p.dispose();
          final data = (await frame.toByteData())!;
          var visible = 0;
          for (var i = 3; i < data.lengthInBytes; i += 4) {
            if (data.getUint8(i) > 15) visible++;
          }
          expect(visible, greaterThan(15000));
          expect(data.getUint8((150 * 140 + 35) * 4 + 3), greaterThan(20));
          expect(data.getUint8((80 * 140 + 60) * 4), greaterThan(150));
          frame.dispose();
        }
        image.dispose();
      });
    },
  );

  testWidgets(
    'Whole portrait preserves opaque lower body and contact shadow stays soft',
    (tester) async {
      await tester.runAsync(() async {
        final r = ui.PictureRecorder();
        ui.Canvas(r).drawColor(const ui.Color(0xFFBBA080), ui.BlendMode.src);
        final pic = r.endRecording();
        final image = await pic.toImage(100, 200);
        pic.dispose();
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        paintNovelSceneCharacter(
          canvas,
          image,
          const ui.Rect.fromLTWH(10, 10, 100, 200),
        );
        final framePic = recorder.endRecording();
        final frame = await framePic.toImage(140, 240);
        framePic.dispose();
        final pixels = (await frame.toByteData())!;
        expect(pixels.getUint8((150 * 140 + 60) * 4), closeTo(0xBB, 1));
        for (var y = 125; y < 205; y++) {
          for (var x = 15; x < 105; x++)
            expect(pixels.getUint8((y * 140 + x) * 4 + 3), 255);
        }
        frame.dispose();
        image.dispose();
        final shadowRecorder = ui.PictureRecorder();
        paintNovelSceneGroundShadow(
          ui.Canvas(shadowRecorder),
          const ui.Offset(80, 60),
          const ui.Size(100, 200),
        );
        final shadowPic = shadowRecorder.endRecording();
        final shadow = await shadowPic.toImage(160, 120);
        shadowPic.dispose();
        final data = (await shadow.toByteData())!;
        expect(
          data.getUint8((61 * 160 + 80) * 4 + 3),
          inInclusiveRange(100, 200),
        );
        expect(data.getUint8((20 * 160 + 80) * 4 + 3), 0);
        expect(data.getUint8((64 * 160 + 115) * 4 + 3), greaterThan(15));
        shadow.dispose();
      });
    },
  );
}
