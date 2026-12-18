import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:youran_ai/features/novel/novel_battle_page.dart';
import 'package:youran_ai/vfx/procedural_skill_vfx.dart';
import 'skill_drawing_test.dart' show render;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final a in SkillAtlas.values) {
    test('atlas ${a.name} hits, misses and reverses', () async {
      final skill = YoranBattleSkill(name: a.title, detail: '');
      final d = skill.drawing!;
      expect(d.atlas, a);
      expect(SkillDrawing.forSkill(a.title, {}, self: true), isNull);
      await a.load();
      expect(a.image?.width, 1024);
      final flight = await render(d, .54);
      expect(
        flight,
        isNot(await render(d, .54, reverse: true, label: '${a.name}-reverse')),
      );
      expect(
        await render(d, .72),
        isNot(await render(d, .72, hit: false, label: '${a.name}-miss')),
      );
      await render(
        d,
        .59,
        size: const Size(390, 480),
        label: '${a.name}-phone',
      );
      if (Platform.environment.containsKey('VFX_PREVIEW')) {
        final count = (d.durationMs / 25).round();
        for (int i = 0; i < count; i++) {
          await render(d, i / count, label: '${a.name}$i');
        }
      }
    });
  }
}
