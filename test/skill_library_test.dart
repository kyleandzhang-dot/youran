import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/vfx/procedural_skill_vfx.dart';
import '../tool/effect_samples.dart';
import '../tool/effect_gallery.dart';
import 'skill_drawing_test.dart' show render;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'all particle emitters respond to density and replay at maximum density',
    () async {
      expect(await SkillDrawing.prepareTracks(), isTrue);
      const size = Size(244, 136);
      final output = Platform.environment['HUD_OUTPUT'];
      final unchanged = <String>[];
      for (int page = 0; page < 2; page++) {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        canvas.drawColor(const Color(0xff081425), BlendMode.src);
        for (int index = 0; index < 55; index++) {
          final id = skillEffectNames[page * 55 + index];
          final spec = isolatedEffect(id);
          final row = spec['timeline']['tracks'][0] as List;
          row.add({'density': .3});
          final low = SkillDrawing.parse(spec)!;
          row.last = {'density': 1.5};
          final high = SkillDrawing.parse(spec)!;
          Future<int> pixels(SkillDrawing d) async =>
              Object.hashAll(await render(d, .45, size: size));
          final sparse = await pixels(low);
          final full = await pixels(high);
          if (sparse == full) unchanged.add(id);
          expect(await pixels(high), full, reason: id);
          canvas.save();
          canvas.translate(index % 5 * size.width, (index ~/ 5) * size.height);
          high.paint(
            canvas,
            size,
            .45,
            const Offset(54, 68),
            const Offset(190, 68),
          );
          canvas.restore();
        }
        final picture = recorder.endRecording();
        if (output != null) {
          final image = await picture.toImage(1220, 1496);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          File(
            '$output/modules-$page.png',
          ).writeAsBytesSync(bytes!.buffer.asUint8List());
          image.dispose();
        }
        picture.dispose();
      }
      expect(unchanged, isEmpty);
    },
  );
  test('Every catalog ID renders distinct animated frames', () async {
    expect(skillEffectNames, orderedEquals(effectLabels.keys));
    expect(skillEffectNames.toSet(), hasLength(110));
    expect(await SkillDrawing.prepareTracks(), isTrue);
    final stationary = <String>[];
    final hashes = <int, String>{};
    for (final id in skillEffectNames) {
      final d = SkillDrawing.parse(isolatedEffect(id))!;
      expect(d.usesTracks, isTrue, reason: id);
      Future<int> frame(double t) async =>
          Object.hashAll(await render(d, t, size: const Size(320, 180)));
      final a = await frame(.34), b = await frame(.61);
      if (a == b) stationary.add(id);
      final hash = Object.hash(a, b);
      expect(hashes[hash], isNull, reason: 'Duplicate $id');
      hashes[hash] = id;
    }
    expect(stationary, isEmpty);
  });
  test(
    'track animation options validated even if provided by a saved game',
    () async {
      final spec = isolatedEffect('arrow');
      final row = spec['timeline']['tracks'][0] as List;
      row.add({
        'flight': true,
        'dx': 10,
        'dy': -20,
        'spin': 45,
        'endScale': 1.5,
        'density': .65,
        'tint': '#FFAACC',
      });
      final d = SkillDrawing.parse(spec)!;
      expect(d.usesTracks, true);
      expect(await render(d, .35), isNot(await render(d, .35, reverse: true)));
      for (final bad in [
        {'density': 0},
        {'flight': 1},
        {'endScale': 8},
        {'tint': null},
        {'spin': double.nan},
        {'unknown': 4},
      ]) {
        row[9] = bad;
        expect(SkillDrawing.parse(spec)!.usesTracks, false);
      }
    },
  );
  test('local backend timelines render on the battle canvas', () async {
    await SkillDrawing.prepareTracks();
    const size = Size(416, 234);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (final (i, s) in effectSamples.indexed) {
      final d = SkillDrawing.parse(s)!;
      expect(d.shots, isNotNull, reason: s['caption']);
      canvas.save();
      canvas.translate(i % 3 * size.width, (i ~/ 3) * size.height);
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = const Color(0xff112340),
      );
      final t =
          d.impact *
          const [
            .64,
            1.09,
            .8,
            .86,
            .81,
            .85,
            .84,
            .86,
            .79,
            1.06,
            1.01,
            .96,
            1.08,
            .92,
            .7,
            .9,
            .99,
            .78,
          ][i];
      d.paint(
        canvas,
        size,
        t,
        d.self ? const Offset(208, 117) : const Offset(73, 117),
        const Offset(208, 117),
      );
      canvas.restore();
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(1248, 1404);
    final out = Platform.environment['HUD_OUTPUT'];
    if (out != null) {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$out/gallery.png').writeAsBytesSync(data!.buffer.asUint8List());
    }
    picture.dispose();
    image.dispose();
  });
  testWidgets('gallery switches between skills and isolated effects', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: EffectGallery()));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(find.text('命中帧'));
    await tester.pump();
    expect(
      tester.widget<Slider>(find.byType(Slider)).value,
      SkillDrawing.parse(effectSamples.first)!.impact,
    );
    await tester.tap(find.text('看战斗分镜'));
    await tester.pump();
    expect(find.byType(ProceduralSkillVfx), findsOneWidget);
    await tester.tap(find.text('单项 · 110'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'prism');
    await tester.pump();
    await tester.tap(find.widgetWithText(ListTile, 'prism'));
    await tester.pump(const Duration(milliseconds: 390));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
