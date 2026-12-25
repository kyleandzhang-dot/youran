import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_models.dart';
import 'package:youran_ai/features/novel/novel_widgets.dart';
void main() {
  testWidgets('Weather and air temperature stay beside story time', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: NovelWorldClockControl(
      clock: NovelStoryClock(timeDescription:'12:00'), paused:false, onToggle:null,
      environment:{'weather':'clear','ambient_c':33}, stacked:true,
    ))));
    expect(find.textContaining('晴 33°C'),findsOneWidget);
    expect(find.textContaining('12:00'),findsOneWidget);
  });

  test('Inventory restores server survival values', () {
    final data=NovelInventoryData.fromJson({'survival':{'hunger':24,'body_temperature_c':36.2}});
    expect(data.survivalState['hunger'],24);
    expect(data.survivalState['body_temperature_c'],36.2);
  });
  testWidgets('Survival HUD shows readable values in a compact row', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(width:150,child: NovelSurvivalIndicators(
        state:{'hunger':24,'thermal_state':'炎热'})),
    ))));
    await tester.pumpAndSettle();
    expect(find.text('饱食 76%'),findsOneWidget);
    expect(find.text('炎热 水分消耗 +30%'),findsOneWidget);
    expect(find.text('体力 100%'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
  testWidgets('Before server response HUD shows placeholders', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: NovelSurvivalIndicators(state:{})));
    await tester.pumpAndSettle();
    expect(find.text('饱食 —'),findsOneWidget);
    expect(find.textContaining('体温'),findsNothing);
    expect(find.text('体力 —'),findsOneWidget);
    expect(find.text('水分 —'),findsOneWidget);
    expect(find.text('37.0°C'),findsNothing);
    expect(tester.takeException(),isNull);
  });
  testWidgets('Full satiety is 100 percent, empty is 0 percent', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: NovelSurvivalIndicators(
      state:{'satiety':100,'body_temperature_c':37})));
    expect(find.text('饱食 100%'),findsOneWidget);
    expect(find.byType(Image),findsNothing);
    await tester.pumpWidget(const MaterialApp(home: NovelSurvivalIndicators(
      state:{'satiety':0,'body_temperature_c':37})));
    expect(find.text('饱食 0%'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });

  testWidgets('Zero stamina is visible in the short landscape layout', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(width:100,height:33,child: NovelSurvivalIndicators(
        compact:true, state:{'satiety':50,'stamina':0,'hydration':25,'body_temperature_c':37})),
    ))));
    expect(find.text('体力 0%'),findsOneWidget);
    expect(find.text('水分 25%'),findsOneWidget);
    expect(find.text('饱食 50%'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });

}
