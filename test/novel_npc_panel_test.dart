import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_widgets.dart';

void main() {
  for (final size in const [Size(770, 315), Size(320, 640), Size(568, 270)]) {
    testWidgets('NPC inspector stays visible and routes selection at $size', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final selected = <String>[];
      Future<void> show(double x) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MediaQuery(
                data: MediaQueryData(
                  size: size,
                  textScaler: const TextScaler.linear(1.25),
                ),
                child: NovelNpcInspector(
                  anchor: Offset(x, size.height * .65),
                  player: Offset(size.width / 2, size.height * .67),
                  name: '很长很长的角色名字',
                  role: '旅人',
                  activity: '',
                  vitals: const {
                    'rest_until': '12:45',
                    'stamina': 1,
                    'satiety': 0,
                    'hydration': 66,
                    'npc_capacity': 200,
                  },
                  onDismiss: () => selected.add('close'),
                  onSelected: selected.add,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await show(size.width - 12);
      expect(find.text('体力 1%'), findsOneWidget);
      expect(find.text('水分 33%'), findsOneWidget);
      expect(find.text('饱食 0%'), findsOneWidget);
      expect(find.text('休息中'), findsOneWidget);
      expect(find.textContaining('12:45'), findsNothing);
      expect(
        tester.getRect(find.byType(NovelNpcPanel)).right,
        lessThan(size.width),
      );
      await tester.tap(find.text('私聊'));
      await tester.tap(find.text('行为'));
      await tester.tap(find.text('切磋'));
      await tester.tap(find.byTooltip('关闭'));
      await show(10);
      expect(tester.getRect(find.byType(NovelNpcPanel)).left, greaterThan(10));
      await tester.tapAt(const Offset(2, 2));
      expect(selected, ['private', 'interaction', 'challenge', 'close', 'close']);
      expect(tester.takeException(), isNull);
    });
  }
}
