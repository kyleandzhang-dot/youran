import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_battle_page.dart';

void main() {
  for (final size in [const Size(390, 844), const Size(568, 320)]) {
    testWidgets('Failed opponent can retry once and leave at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var calls = 0;
      var exited = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  final outcome = await showYoranGeneratedBattlePage(
                    context,
                    enemyName: '劫匪',
                    setupLoader: () async {
                      calls++;
                      throw Exception('对手战力分析失败');
                    },
                  );
                  exited = outcome == null;
                },
                child: const Text('测试战斗'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('测试战斗'));
      await tester.pumpAndSettle();
      expect(calls, 1);
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(calls, 2);
      await tester.tap(find.text('返回'));
      await tester.pumpAndSettle();
      expect(exited, isTrue);
      expect(find.text('测试战斗'), findsOneWidget);
      expect(calls, 2);
    });
  }
}
