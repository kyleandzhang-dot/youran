import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/api/api_client.dart';
import 'package:youran_ai/create_world_dialog.dart';
import 'package:youran_ai/dream_guide.dart';
import 'package:youran_ai/dream_theme.dart';

void main() {
  const question = {
    'data': {
      'ready': false,
      'topic': '核心玩法',
      'question': '想在王国里做什么？',
      'options': ['经营旅店', '探索遗迹', '结交伙伴'],
      'multiple': true,
    },
  };
  const submitted = {
    'data': {'task_id': 'task-1'},
  };
  late List<Map<String, dynamic>> tasks;
  late List<String> handoffs;
  setUp(() {
    tasks = [];
    handoffs = [];
    ApiClient.instance.setAccessToken('demo');
    ApiClient.instance.setUserId('user');
  });
  tearDown(() {
    ApiClient.instance.setAccessToken(null);
    ApiClient.instance.setUserId(null);
  });
  Future<void> tap(WidgetTester t, String title, {bool settle = true}) async {
    final target = find.text(title);
    await t.ensureVisible(target);
    await t.pump();
    await t.tap(target);
    if (settle) {
      await t.pumpAndSettle();
    } else {
      await t.pump();
    }
  }

  Future<void> open(WidgetTester t, DreamPost post) async {
    t.view.physicalSize = const Size(375, 667);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<String>(
                context: context,
                builder: (_) => CreateWorldDialog(
                  onTaskSubmitted: handoffs.add,
                  post: post,
                ),
              ),
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tap(t, '打开');
    expect(find.text('电影模式'), findsNothing);
    await t.enterText(find.byType(TextField), '我想去中世纪冒险');
  }

  for (final size in [const Size(320, 568), const Size(812, 375)]) {
    testWidgets('长选项和键盘不会挡住引导操作 $size', (t) async {
      DreamTheme.day.value = size.width < 400;
      addTearDown(() => DreamTheme.day.value = false);
      await open(
        t,
        (path, {required body}) async => {
          'data': {
            'topic': '旅途中希望结识的伙伴',
            'question': '这段旅程中，你最想结识哪一位伙伴？',
            'options': ['一位熟悉各地风土人情、愿意与你一同冒险的旅行家', '独自旅行'],
            'multiple': false,
          },
        },
      );
      t.view.physicalSize = size;
      t.view.viewInsets = const FakeViewPadding(bottom: 188);
      addTearDown(t.view.resetViewInsets);
      await t.pumpAndSettle();
      await tap(t, 'AI 帮我完善');
      await tap(t, '一位熟悉各地风土人情、愿意与你一同冒险的旅行家');
      await t.enterText(find.byType(TextField), '喜欢看海');
      await t.ensureVisible(find.text('下一步'));
      await t.pumpAndSettle();
      expect(
        t.getBottomLeft(find.text('下一步')).dy,
        lessThanOrEqualTo(size.height - 188),
      );
      expect(t.takeException(), isNull);
      expect(handoffs, isEmpty);
    });
  }

  testWidgets('半开放模式随创建请求提交', (t) async {
    await open(t, (path, {required body}) async {
      tasks.add(body);
      return submitted;
    });
    await tap(t, '半开放');
    await tap(t, '直接生成 · 5 积分');
    expect(tasks.single['preferences'], {'叙事模式': '半开放'});
  });

  testWidgets('自由探索模式随创建请求提交', (t) async {
    await open(t, (path, {required body}) async {
      tasks.add(body);
      return submitted;
    });
    await tap(t, '自由探索');
    await tap(t, '直接生成 · 5 积分');
    expect(tasks.single['preferences'], {'叙事模式': '自由探索'});
  });

  testWidgets('Direct creation bypasses the model interview', (t) async {
    await open(t, (path, {required body}) async {
      expect(path, endsWith('/submit'));
      tasks.add(body);
      return submitted;
    });
    await tap(t, '直接生成 · 5 积分');
    expect(tasks.single['mode'], 'novel');
    expect(tasks.single.containsKey('preferences'), isFalse);
    expect(handoffs, ['task-1']);
  });
  testWidgets('Skip uses the current selection and custom text', (t) async {
    await open(t, (path, {required body}) async {
      if (path.endsWith('/guide')) return question;
      tasks.add(body);
      return submitted;
    });
    await tap(t, 'AI 帮我完善');
    await tap(t, '经营旅店');
    await tap(t, '探索遗迹');
    await t.enterText(find.byType(TextField), '不要强制战斗');
    await tap(t, '跳过引导，直接生成 · 5 积分');
    expect(tasks.single['preferences'], {'核心玩法': '经营旅店、探索遗迹、不要强制战斗'});
    expect(handoffs, ['task-1']);
  });
  testWidgets('Review edits override choices, retry reuses request ID', (
    t,
  ) async {
    await open(t, (path, {required body}) async {
      if (path.endsWith('/guide')) {
        if ((body['preferences'] as Map).isEmpty) return question;
        expect(body['preferences'], {'核心玩法': '经营旅店'});
        return {
          'data': {'ready': true},
        };
      }
      tasks.add(body);
      if (tasks.length == 1) throw const ApiException('网络异常');
      return submitted;
    });
    await tap(t, 'AI 帮我完善');
    await tap(t, '经营旅店');
    await tap(t, '下一步');
    expect(tasks, isEmpty);
    expect(find.text('确认梦境设定'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, '经营书店');
    await tap(t, '确认生成 · 5 积分');
    expect(find.text('网络异常'), findsOneWidget);
    await tap(t, '确认生成 · 5 积分');
    expect(tasks.first['preferences'], {'核心玩法': '经营书店'});
    expect(tasks.last['client_request_id'], tasks.first['client_request_id']);
    expect(handoffs, ['task-1']);
  });
  testWidgets('Guide timeout preserves the last response', (t) async {
    await open(t, (path, {required body}) async {
      if (path.endsWith('/guide')) {
        if ((body['preferences'] as Map).isEmpty) return question;
        throw const ApiException('提问超时');
      }
      tasks.add(body);
      return submitted;
    });
    await tap(t, 'AI 帮我完善');
    await tap(t, '结交伙伴');
    await tap(t, '下一步');
    expect(find.text('提问超时'), findsOneWidget);
    await tap(t, '跳过引导，直接生成 · 5 积分');
    expect(tasks.single['preferences'], {'核心玩法': '结交伙伴'});
  });
  testWidgets('Skip while awaiting AI ignores late responses', (t) async {
    final pending = Completer<Map<String, dynamic>>();
    await open(t, (path, {required body}) async {
      if (path.endsWith('/guide')) return pending.future;
      tasks.add(body);
      return submitted;
    });
    await tap(t, 'AI 帮我完善', settle: false);
    await tap(t, '跳过引导，直接生成 · 5 积分');
    pending.complete(question);
    await t.pumpAndSettle();
    expect(handoffs, ['task-1']);
    expect(tasks, hasLength(1));
    expect(t.takeException(), isNull);
  });
}
