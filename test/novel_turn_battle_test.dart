import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_battle_page.dart';

void main() {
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
      expect(find.text('普攻'), findsOneWidget);
      expect(tester.widget<FilledButton>(action).onPressed, isNotNull);
      final enemy = find.byKey(const ValueKey('battle-enemy-target'));
      expect(enemy, findsOneWidget);
      await tester.tap(size.width > size.height ? enemy : action);
      // A second input before the first frame must not start another turn.
      await tester.tap(action);
      await tester.pump();
      expect(tester.widget<FilledButton>(action).onPressed, isNull);
      for (int i = 0; i < 80; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (tester.widget<FilledButton>(action).onPressed != null) break;
      }
      expect(tester.widget<FilledButton>(action).onPressed, isNotNull);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('battle-round'))).data,
        '02',
      );
      await tester.tap(find.text('道具'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('使用'), findsOneWidget);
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
    final action = find.byKey(const ValueKey('battle-primary-action'));
    expect(tester.widget<FilledButton>(action).onPressed, isNull);
    for (int i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      if (tester.widget<FilledButton>(action).onPressed != null) break;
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
