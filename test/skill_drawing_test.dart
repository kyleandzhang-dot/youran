import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/vfx/procedural_skill_vfx.dart';
import 'package:youran_ai/features/novel/novel_battle_page.dart';

Map<String, dynamic> fixture(String name) =>
    jsonDecode(File('test/fixtures/$name.json').readAsStringSync());

Future<List<int>> render(
  SkillDrawing drawing,
  double t, {
  bool reverse = false,
  bool hit = true,
  String? label,
  Size size = const Size(840, 420),
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final a = Offset(size.width * .18, size.height * .52);
  final b = Offset(size.width * .82, size.height * .52);
  canvas.drawColor(const Color(0xff07192f), BlendMode.src);
  final caster = reverse ? b : a;
  drawing.paint(
    canvas,
    size,
    t,
    caster,
    drawing.self ? caster : (reverse ? a : b),
    hit: hit,
    reverse: reverse,
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(size.width.toInt(), size.height.toInt());
  final bytes = (await image.toByteData(
    format: ui.ImageByteFormat.png,
  ))!.buffer.asUint8List();
  if (label != null && Platform.environment.containsKey('VFX_PREVIEW')) {
    File(
      '${Platform.environment['VFX_PREVIEW']}/$label.png',
    ).writeAsBytesSync(bytes);
  }
  picture.dispose();
  image.dispose();
  return bytes;
}

void main() {
  test('reject invalid or over-budget instructions', () {
    final spec = fixture('iris');
    expect(
      SkillDrawing.parse({...spec, 'engine': 'open_visual_program'}),
      isNull,
    );
    for (final change in [
      {'n': 97},
      {
        'x': ['eval', 1],
      },
      {
        'n': 90,
        'draw': List.filled(12, ['oval', '#FFFFFF', 0, 0, 1, 2]),
      },
      {'x': double.infinity},
    ]) {
      expect(
        SkillDrawing.parse({
          ...spec,
          'program': [
            {...spec['program'][0] as Map, ...change},
          ],
        }),
        isNull,
      );
    }
  });
  test(
    'backend programs draw repeatably and respect direction, misses and self',
    () async {
      final spec = fixture('dragon');
      final skill = YoranBattleSkill(name: '玄冰龙翔', detail: '', vfxSpec: spec);
      expect(skill.hasVfx, isTrue);
      final dragon = skill.drawing!;
      if (Platform.environment.containsKey('VFX_SEQUENCE')) {
        for (var i = 0; i < 75; i++) {
          await render(dragon, i / 75, label: 'frame$i');
        }
      }
      await render(dragon, .60, label: 'contact');
      expect(
        SkillDrawing.parse({
          ...spec,
          'program': [
            {'component': 'eastern_dragon', 'wave': 999, 'element': 'ice'},
          ],
        }),
        isNull,
      );
      final flight = await render(dragon, .48, label: 'flight');
      expect(await render(dragon, .48), flight);
      final fire = SkillDrawing.parse({
        ...spec,
        'program': [
          {'component': 'eastern_dragon', 'element': 'fire'},
        ],
      })!;
      expect(await render(fire, .48, label: 'fire'), isNot(flight));
      expect(
        await render(dragon, .48, reverse: true, label: 'reverse'),
        isNot(flight),
      );
      final impact = await render(dragon, .73, label: 'impact');
      expect(
        impact,
        isNot(await render(dragon, .73, hit: false, label: 'miss')),
      );
      expect(
        await render(
          dragon,
          .48,
          size: const Size(390, 480),
          label: 'portrait',
        ),
        isNotEmpty,
      );
      final lotus = SkillDrawing.parse(fixture('lotus'))!;
      expect(lotus.self, isTrue);
      expect(await render(lotus, .43, label: 'lotus'), isNot(flight));
    },
  );
  test('custom drawing passes through the battle skill decoder', () async {
    final skill = YoranBattleSkill.fromState({
      'name': '星轨之眼',
      'battle_spec': {
        'schema_version': 4,
        'power_percent': 120,
        'target': 'enemy',
      },
      'vfx_spec': fixture('iris'),
    })!;
    final drawing = skill.drawing!;
    expect(
      await render(drawing, .42, label: 'iris'),
      isNot(await render(drawing, 0)),
    );
  });
  testWidgets('preview plays and replays', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: ProceduralSkillVfx(vfxSpec: fixture('dragon'))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ProceduralSkillVfx));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pumpAndSettle();
  });
}
