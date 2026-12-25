import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/npc_agenda_panel.dart';

void main() {
  const demo = {
    'mode': 'open',
    'day': 3,
    'time': '10:00',
    'planned': 2,
    'batches': 1,
    'status': '已发布',
    'actors': [
      {
        'id': '1',
        'name': '雅妃',
        'place': '大厅',
        'activity': '等候',
        'planned': true,
        'intent': '寻找药材',
        'concern': '药品还够吗',
        'decision': {'model': '2B', 'action': '清点随身物品', 'ms': 789},
        'notes': [],
        'timeline': [
          {
            'start': '12:00',
            'end': '14:00',
            'place': '拍卖行',
            'activity': '主持拍卖',
            'status': '待执行',
            'peers': [],
          },
        ],
        'logs': [
          {'time': '09:40', 'detail': '到达大厅'},
        ],
        'reflections': [
          {'day': 3, 'text': '缺少货源'},
        ],
      },
      {
        'id': '2',
        'name': '萧战',
        'place': '后山',
        'notes': ['无法赴约 · 商谈'],
        'planned': true,
      },
    ],
  };
  for (final width in [350.0, 920.0]) {
    testWidgets('日程、实际经历、筛选和刷新 $width', (tester) async {
      tester.view.physicalSize = Size(width, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: NpcAgendaPanel(
            load: () async {
              calls++;
              return demo;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('半开放 · 已发布'), findsOneWidget);
      if (width < 760) await tester.tap(find.text('雅妃'));
      await tester.pumpAndSettle();
      expect(find.text('拍卖行 · 主持拍卖'), findsOneWidget);
      expect(find.text('药品还够吗'), findsOneWidget);
      expect(find.text('清点随身物品 · 2B · 789 ms'), findsOneWidget);
      expect(find.text('到达大厅'), findsOneWidget);
      expect(find.text('缺少货源'), findsOneWidget);
      await tester.tap(find.text('异常 1'));
      await tester.pumpAndSettle();
      expect(find.text('雅妃'), findsNothing);
      expect(find.text('萧战'), findsWidgets);
      await tester.enterText(find.byType(TextField), '大厅');
      await tester.pumpAndSettle();
      expect(find.text('没有符合条件的角色。'), findsOneWidget);
      expect(calls, 1);
      await tester.tap(find.byTooltip('刷新存档'));
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('读取失败可重试', (tester) async {
    var retry = false;
    await tester.pumpWidget(
      MaterialApp(
        home: NpcAgendaPanel(
          load: () async {
            if (!retry) throw StateError('network');
            return demo;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    retry = true;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('半开放 · 已发布'), findsOneWidget);
  });
}
