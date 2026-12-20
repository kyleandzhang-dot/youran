import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_battle_page.dart';

void main() {
  test('Lv.100 battle snapshot keeps both health pools above 1000', () {
    final setup = YoranGeneratedBattleSetup.fromJson({
      'player_snapshot': {'level': 100, 'max_health': 1866},
      'battle_opponent': {
        'opponent': {
          'name': '对手',
          'stats': {'level': 100, 'max_health': 2985},
        },
        'matchup': {'opponent_damage_multiplier': 22.4},
      },
    });
    expect(setup.playerBaseHp, 1866);
    expect(setup.enemy.maxHp, 2985);
    expect(setup.enemy.opponentDamageMultiplier, 22.4);
    expect(setup.difficultyLabel, contains('Lv.100'));
  });

  for (final size in [
    const Size(390, 844),
    const Size(844, 390),
    const Size(360, 640),
    const Size(1280, 800),
  ]) {
    testWidgets('basic attack locks input and yields next round $size', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        const MaterialApp(
          home: YoranBattlePage(playerName: '星野', enemyName: '守门人'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 240));
      final action = find.byKey(const ValueKey('battle-primary-action'));
      expect(find.text('普攻'), findsNothing);
      expect(action, findsNothing);
      final enemy = find.byKey(const ValueKey('battle-enemy-target'));
      expect(enemy, findsOneWidget);
      await tester.tap(enemy);
      // A second input before the first frame must not start another turn.
      await tester.tap(enemy);
      await tester.pump();
      expect(enemy, findsNothing);
      for (int i = 0; i < 80; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (find
            .byKey(const ValueKey('battle-enemy-target'))
            .evaluate()
            .isNotEmpty)
          break;
      }
      expect(find.byKey(const ValueKey('battle-enemy-target')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('battle-round'))).data,
        '02',
      );
      await tester.tap(find.text('道具'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('暂无可用道具'), findsOneWidget);
      expect(enemy, findsNothing);
      await tester.tap(find.text('行动'));
      await tester.pump();
      expect(enemy, findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
    });
  }

  testWidgets('second tap casts the selected defense card', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(
        home: YoranBattlePage(playerName: '星野', enemyName: '守门人'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 240));
    final point = tester.getCenter(find.text('防御').last);
    await tester.tapAt(point);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('施放'), findsOneWidget);
    await tester.tapAt(point);
    await tester.pump();
    final target = find.byKey(const ValueKey('battle-enemy-target'));
    expect(target, findsNothing);
    for (int i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      if (find
          .byKey(const ValueKey('battle-enemy-target'))
          .evaluate()
          .isNotEmpty)
        break;
    }
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('battle-round'))).data,
      '02',
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
  });
}
