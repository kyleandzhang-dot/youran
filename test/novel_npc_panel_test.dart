import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_widgets.dart';

void main() {
  testWidgets('sleeping NPC can be inspected without waking', (tester) async {
    final selected = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NovelNpcInspector(
            anchor: const Offset(300, 200),
            player: const Offset(250, 200),
            name: '苏晴',
            role: '同伴',
            activity: '',
            vitals: const {'sleeping': true, 'rest_until': '08:04', 'hp': 35},
            onDismiss: () => selected.add('close'),
            onSelected: selected.add,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final panel = tester.widget<Material>(
      find.byKey(const ValueKey('npc-action-panel')),
    );
    expect(panel.color, Colors.white);
    expect(panel.surfaceTintColor, Colors.white);
    expect(find.byType(Divider), findsNothing);
    expect(find.text('睡眠中'), findsOneWidget);
    expect(find.text('预计 08:04 醒来'), findsOneWidget);
    expect(find.text('健康 35%'), findsOneWidget);
    expect(find.text('行为'), findsOneWidget);
    expect(find.text('私聊'), findsNothing);
    expect(selected, isEmpty);
    await tester.tap(find.text('叫醒'));
    expect(selected, ['wake']);
  });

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
                    'hp': 1,
                    'energy': 0,
                    'thermal_state': '寒冷',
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
      expect(find.text('切磋'), findsNothing);
      expect(find.text('体感 寒冷'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNWidgets(5));
      expect(
        tester
            .widgetList<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .map((bar) => bar.value),
        [.01, .005, 0, .33, 0],
      );
      await tester.tap(find.byTooltip('关闭'));
      await show(10);
      expect(tester.getRect(find.byType(NovelNpcPanel)).left, greaterThan(10));
      await tester.tapAt(const Offset(2, 2));
      expect(selected, ['private', 'interaction', 'close', 'close']);
      expect(tester.takeException(), isNull);
    });
  }
}
