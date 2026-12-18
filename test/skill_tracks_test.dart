import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/vfx/procedural_skill_vfx.dart';
import '../tool/vfx_examples.dart';
import '../tool/vfx_preview.dart' as preview;
import 'skill_drawing_test.dart' show render;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('shader uses validated timelines before named atlases', () async {
    expect(await SkillDrawing.prepareTracks(), isTrue);
    final output = Platform.environment['VFX_PREVIEW'];
    for (final (i, spec) in examples.indexed) {
      final d = SkillDrawing.forSkill('大荒囚天指', spec)!;
      expect(d.usesTracks, isTrue);
      expect(d.atlas, isNull);
      expect(d.durationMs, spec['duration_ms']);
      final t = d.impact + .05;
      final forward = await render(d, t, label: 'track$i');
      expect(forward, isNot(await render(d, t, reverse: true)));
      expect(forward, isNot(await render(d, t, hit: false)));
      if (output != null) {
        final bytes = await render(d, t, size: const Size(960, 540));
        File('$output/skill$i.png').writeAsBytesSync(bytes);
      }
    }
  });
  testWidgets('offline skill selector, pause and mirror', (tester) async {
    preview.main();
    await tester.pump();
    await tester.tap(find.text('冰封千里'));
    await tester.pump();
    await tester.tap(find.text('命中帧'));
    await tester.pump();
    expect(find.text('播放'), findsOneWidget);
    await tester.tap(find.text('切换方向'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  test('bad or unknown tracks retain compatible local fallback', () {
    final spec = examples.first;
    final plan = spec['timeline'] as Map;
    for (final rows in [
      [],
      [
        ["eval", 0, 1, 640, 360, 1, 0, 1],
      ],
      List.filled(11, plan['tracks'][0]),
    ]) {
      final d = SkillDrawing.parse({
        ...spec,
        'timeline': {...plan, 'tracks': rows},
      });
      expect(d?.usesTracks, false);
    }
  });
}
