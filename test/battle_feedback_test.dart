import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/vfx/procedural_skill_vfx.dart';
import '../tool/effect_gallery.dart';
import '../tool/effect_samples.dart';
import 'skill_drawing_test.dart' show render;

void main() {
  test('all 50 contact marks draw visibly and animate', () async {
    final hashes = <int>{};
    for (final name in battleFeedbackNames.take(50)) {
      final drawing = SkillDrawing.parse(previewEntry(name))!;
      Future<int> frame(double t) async =>
          Object.hashAll(await render(drawing, t, size: const Size(450, 240)));
      final empty = await frame(.12);
      final a = await frame(.287), b = await frame(.64);
      expect(b, isNot(empty), reason: name);
      expect(a, isNot(b), reason: name);
      expect(hashes.add(Object.hash(a, b)), true, reason: name);
    }
  });
  testWidgets('screen feedback changes scenery only when a hit lands', (
    tester,
  ) async {
    const size = Size(360, 210);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const scene = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.blue, Colors.orange, Colors.white, Colors.black],
          stops: [0, .49, .5, 1],
        ),
      ),
      child: Center(
        child: SizedBox(
          width: 61,
          height: 71,
          child: ColoredBox(color: Colors.red),
        ),
      ),
    );
    final key = GlobalKey();
    Future<int> pixels(Widget child) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: RepaintBoundary(key: key, child: child),
        ),
      );
      final hash = await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await boundary.toImage();
        final bytes = await image.toByteData();
        image.dispose();
        return Object.hashAll(bytes!.buffer.asUint8List());
      });
      return hash!;
    }

    final initial = await pixels(scene);
    final missing = <String>[];
    for (final id in battleFeedbackNames.skip(50)) {
      final drawing = SkillDrawing.parse(previewEntry(id))!;
      Widget apply(bool hit) => drawing.feedbackFrame(
        scene,
        1.09,
        size,
        const Offset(84, 105),
        const Offset(192, 105),
        landed: hit,
      );
      expect(apply(false), same(scene));
      if (await pixels(apply(true)) == initial) missing.add(id);
    }
    expect(missing, isEmpty);
  });
  test(
    'wire catalogs match and each transition resolves to a unique motion',
    () {
      expect(battleFeedbackNames, orderedEquals(feedbackLabels.keys));
      expect(battleMoveNames, orderedEquals(moveLabels.keys));
      expect(allLabels.length, 250);
      final poses = <String>{};
      for (final key in moveLabels.keys) {
        final skill = SkillDrawing.parse(previewEntry(key))!;
        final shots = skill.shots!;
        final frames = <double>[];
        for (final sec in [.22, .46, .78, 1.1]) {
          BattlePose pose(bool reverse) => shots.sample(
            sec,
            size: const Size(800, 400),
            caster: Offset(reverse ? 640 : 160, 200),
            target: Offset(reverse ? 160 : 640, 200),
            landed: true,
            self: false,
            casterHeight: 220,
            targetHeight: 220,
          );
          final frame = pose(false);
          expect(pose(true).move.dx, closeTo(-frame.move.dx, .01));
          frames.addAll([
            frame.move.dx,
            frame.move.dy,
            frame.tilt,
            frame.opacity,
          ]);
        }
        expect(poses.add(frames.toString()), true, reason: key);
      }
    },
  );
  testWidgets('scene cues render in the same stage as the inventory preview', (
    tester,
  ) async {
    for (final id in allLabels.keys.take(120)) {
      final skill = SkillDrawing.parse(previewEntry(id))!;
      expect(skill.hasFeedback, isTrue, reason: id);
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: skill.previewScene(
            const AlwaysStoppedAnimation(.5),
            const Size(800, 600),
          ),
        ),
      );
      expect(tester.takeException(), isNull, reason: id);
    }
  });
  testWidgets('feedback frames on the battle scenery', (tester) async {
    const size = Size(460, 246);
    await tester.binding.setSurfaceSize(const Size(1380, 738));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final key = GlobalKey();
    final samples = [
      for (final i in [0, 1, 2, 4, 5, 6, 8, 9, 10]) feedbackSamples[i],
    ];
    Widget card(Map<String, dynamic> data) {
      final skill = SkillDrawing.parse(data)!;
      expect(skill.hasFeedback, isTrue);
      return SizedBox.fromSize(
        size: size,
        child: ClipRect(
          clipBehavior: Clip.antiAliasWithSaveLayer,
          child: skill.previewScene(
            AlwaysStoppedAnimation(skill.impact + .053),
            size,
          ),
        ),
      );
    }

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          key: key,
          child: Wrap(children: samples.map(card).toList()),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final out = Platform.environment['HUD_OUTPUT'];
    if (out != null) {
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await boundary.toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/feedback.png').writeAsBytesSync(data!.buffer.asUint8List());
        image.dispose();
      });
    }
  });
}
