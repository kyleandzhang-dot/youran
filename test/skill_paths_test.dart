import 'dart:ui' as ui;
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/vfx/procedural_skill_vfx.dart';
import '../tool/effect_gallery.dart';
import '../tool/effect_samples.dart';
import 'skill_drawing_test.dart' show render;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('paths mirror their live endpoints and have distinct motion', () async {
    expect(SkillPath.values.map((e) => e.name), orderedEquals(pathLabels.keys));
    final traces = <String>{};
    for (final path in SkillPath.values) {
      final d = SkillDrawing.parse(pathEntry(path.name))!;
      expect(d.usesTracks, true);
      expect(d.shots, isNotNull);
      final trace = <Offset>[];
      for (int i = 0; i <= 25; i++) {
        Offset point(bool flipped) => path.sample(
          i / 25,
          Offset(flipped ? 620 : 180, 201),
          Offset(flipped ? 180 : 620, 177),
          const Offset(400, 200),
          .5,
          flipped,
        );
        final p = point(false), q = point(true);
        expect(p.dx + q.dx, closeTo(800, .001));
        expect(p.dy, closeTo(q.dy, .001));
        trace.add(p);
      }
      expect(traces.add(trace.toString()), true, reason: path.name);
      if (path == SkillPath.drain) {
        expect(trace.first.dx, 620);
        expect(trace.last.dx, 180);
      }
      expect(
        await render(d, .33),
        isNot(await render(d, .56)),
        reason: path.name,
      );
    }
  });
  test('each new mark animates and renders a distinct frame pair', () async {
    expect(skillMarkNames, orderedEquals(markLabels.keys));
    final hashes = <int>{};
    for (final id in skillMarkNames) {
      final d = SkillDrawing.parse(previewEntry(id))!;
      final a = Object.hashAll(await render(d, .34)),
          b = Object.hashAll(await render(d, .61));
      expect(a, isNot(b), reason: id);
      expect(hashes.add(Object.hash(a, b)), isTrue, reason: id);
    }
  });
  test(
    'back-end combos play, contacts respect misses, allies and short casts',
    () async {
      for (final spec in motionSamples) {
        final d = SkillDrawing.parse(spec)!;
        expect(d.usesTracks, true, reason: spec['caption']);
        expect(d.shots, isNotNull);
        expect(d.durationMs, spec['duration_ms']);
      }
      expect(SkillDrawing.parse(motionSamples.last)!.playbackMs, 790);
      final d = SkillDrawing.parse(motionSamples[1])!;
      expect(d.shots!.beats, hasLength(2));
      BattlePose pose(bool hit, bool self) => d.shots!.sample(
        .72,
        size: const Size(800, 450),
        caster: const Offset(110, 230),
        target: const Offset(600, 230),
        landed: hit,
        self: self,
        casterHeight: 170,
        targetHeight: 170,
      );
      expect(pose(true, false).recoil.dx, greaterThan(0));
      expect(pose(false, false).recoil, Offset.zero);
      expect(pose(true, true).recoil, Offset.zero);
      final drain = SkillDrawing.parse(motionSamples.first)!;
      expect(
        await render(drain, .5, hit: false),
        isNot(await render(drain, .5)),
      );
    },
  );
  test('invalid cycles, beat times and paths fall back safely', () {
    final spec = pathEntry('swift');
    final plan = spec['timeline'];
    final row = plan['tracks'][0];
    for (final m in [
      {'cycles': 10},
      {'cycles': 1.5},
      {'onHit': 0},
      {'path': 'unknown'},
      {'path': 'swift', 'flight': true},
    ]) {
      row[9] = m;
      expect(SkillDrawing.parse(spec)!.usesTracks, isFalse);
    }
    row[9] = {'path': 'swift'};
    for (final beat in [
      [.5, .4],
      [1.56],
      [.01, .02],
      [2.2],
      [double.nan],
    ]) {
      plan['beats'] = beat;
      expect(SkillDrawing.parse(spec)!.usesTracks, isFalse);
    }
  });
  testWidgets('preview the complete choreography on the stage', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 660));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.runAsync(() => SkillDrawing.prepareTracks());
    const size = Size(400, 220);
    final key = GlobalKey();
    final items = [
      motionSamples[0],
      motionSamples[1],
      motionSamples[2],
      motionSamples[3],
      motionSamples[9],
      motionSamples[14],
      pathEntry('helix'),
      pathEntry('boomerang'),
      pathEntry('vortex'),
    ];
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          key: key,
          child: Wrap(
            children: [
              for (final (i, s) in items.indexed)
                SizedBox.fromSize(
                  size: size,
                  child: ClipRect(
                    child: SkillDrawing.parse(s)!.previewScene(
                      AlwaysStoppedAnimation(
                        [.39, .45, .65, .48, .57, .4, .44, .38, .32][i],
                      ),
                      size,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final out = Platform.environment['HUD_OUTPUT'];
    if (out != null) {
      await tester.runAsync(() async {
        final image =
            await (key.currentContext!.findRenderObject()
                    as RenderRepaintBoundary)
                .toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/motion.png').writeAsBytesSync(data!.buffer.asUint8List());
        image.dispose();
      });
    }
  });
}
