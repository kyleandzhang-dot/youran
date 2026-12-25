import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_widgets.dart';

import 'package:youran_ai/features/novel/widgets/novel_quest_brief.dart';

void main() {
  testWidgets('刷新期间恢复原目标不会被旧动画清空', (tester) async {
    Widget hud(String text) => MaterialApp(home: Scaffold(body: NovelGoalHud(text: text)));
    await tester.pumpWidget(hud('找鞋'));
    await tester.pumpWidget(hud(''));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.pumpWidget(hud('找鞋'));
    await tester.pump(const Duration(milliseconds: 220));
    await tester.pumpAndSettle();
    expect(find.textContaining('找鞋'), findsOneWidget);
  });

  testWidgets('主线提示按需展开且不展示判定答案', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: NovelQuestBrief(
      headline: '与石奎议价',
      quest: {
        'title': '午后议价', 'chapter': 2, 'scene': '药铺', 'remaining': 51.0,
        'hint': '看看柜台', 'progress': [{'text': '药价上涨'}],
        'outcomes': [{'text': '隐藏结果'}],
      },
    ))));
    expect(find.textContaining('第 2 章'), findsOneWidget);
    expect(find.textContaining('剩余 51 游戏分钟'), findsOneWidget);
    expect(find.textContaining('药价上涨'), findsOneWidget);
    expect(find.text('看看柜台'), findsNothing);
    await tester.tap(find.text('查看提示'));
    await tester.pumpAndSettle();
    expect(find.text('看看柜台'), findsOneWidget);
    expect(find.textContaining('隐藏结果'), findsNothing);
  });

  testWidgets('Task title remains readable and opens its completion details', (tester) async {
    var opened = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: NovelGoalHud(
      text: '解决今晚的入住问题', onTap: () => opened++,
    ))));
    await tester.tap(find.byType(NovelGoalHud));
    expect(opened, 1);
    expect(find.textContaining('解决今晚的入住问题'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
