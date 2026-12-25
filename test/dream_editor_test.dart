import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/api/scenario_editor_api.dart';
import 'package:youran_ai/dream_theme.dart';
import 'package:youran_ai/scenario_edit_page.dart';

class _EditorApi extends ScenarioEditorApi {
  Map<String, dynamic>? saved;
  @override
  Future<Map<String, dynamic>> getScenarioDetail(String scenarioId) async => {
    'title': '旧车站',
    'description': '海边的小镇',
    'opening_message': '你沿着铁轨走去。',
    'mode': 'novel',
    'tags': ['romance', '夏天'],
    'characters': [
      {'name': '夏树', 'role': 'player'},
      {'name': '阿宁', 'role': 'npc'},
    ],
    'system_prompt': '保留原设定',
    'key_plot_points': ['寻找钥匙'],
    'lorebook': {
      'enabled': true,
      'entries': [
        {'key': '小镇', 'content': '临海'},
        {'key': '车站', 'content': '终点站'},
      ],
    },
  };
  @override
  Future<Map<String, dynamic>> updateScenario(
    String scenarioId,
    Map<String, dynamic> payload,
  ) async {
    saved = payload;
    return {};
  }
}

class _EventsApi extends _EditorApi {
  @override
  Future<Map<String, dynamic>> getScenarioDetail(String scenarioId) async => {
    ...await super.getScenarioDetail(scenarioId),
    'world_setting': <String, dynamic>{
      'narrative_mode': 'open',
      'key_plot_points': [],
      'scene_skeleton': {
        'major_regions': [
          {
            'parent_scenes': [
              {
                'child_scenes': [
                  {'scene_id': 'station', 'name': '候车厅'},
                ],
              },
            ],
          },
        ],
      },
    },
  };
}

void main() {
  testWidgets('事件编辑保存地点、目标与多条判据', (t) async {
    final api = _EventsApi();
    await t.pumpWidget(
      MaterialApp(
        home: ScenarioEditPage(scenarioId: '1', api: api),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('剧情').first);
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('新增事件'));
    await t.tap(find.text('新增事件'));
    await t.pumpAndSettle();
    Future<void> enter(String label, String value) async {
      final column = find
          .ancestor(
            of: find.textContaining(label),
            matching: find.byType(Column),
          )
          .first;
      final field = find
          .descendant(of: column, matching: find.byType(TextFormField))
          .first;
      await t.ensureVisible(field);
      await t.enterText(field, value);
      await t.pumpAndSettle();
    }

    await enter('可选目标', '联系站长');
    await enter('达成任一结果', '收到回电\n在值班室见到站长');
    await enter('角色站位', '站长=左侧');
    await t.tap(find.text('保存'));
    await t.pumpAndSettle();
    final node = api.saved?['key_plot_points'].single;
    expect(node['scene_id'], 'station');
    expect(node['quest_contract']['objective'], '联系站长');
    expect(node['quest_contract']['outcomes'], hasLength(2));
    expect(node['quest_contract']['rhythm']['staging'], {'站长': 'left'});
  });
  for (final size in [
    const Size(1108, 744),
    const Size(375, 740),
    const Size(812, 375),
    const Size(667, 375),
    const Size(568, 320),
    const Size(844, 390),
  ]) {
    testWidgets('Dream editor sections and save at $size', (tester) async {
      DreamTheme.day.value = size.width > 900;
      final api = _EditorApi();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      final landscape = size.width > size.height && size.height < 500;
      if (landscape && size.width >= 812) {
        tester.view.padding = const FakeViewPadding(
          left: 47,
          right: 47,
          bottom: 21,
        );
      }
      addTearDown(() {
        tester.view.resetPadding();
        tester.view.resetViewInsets();
        tester.view.resetDevicePixelRatio();
        tester.view.resetPhysicalSize();
        DreamTheme.day.value = false;
      });
      await tester.pumpWidget(
        MaterialApp(
          home: ScenarioEditPage(scenarioId: '1', api: api),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('旧车站'), findsOneWidget);
      if (landscape) {
        expect(tester.getCenter(find.text('剧情')).dy, lessThan(48));
        expect(
          tester.getTopLeft(find.text('主题标签')).dx,
          lessThan(tester.getTopLeft(find.text('旧车站')).dx),
        );
      }
      await tester.enterText(find.byType(TextField).first, '新车站');
      await tester.pumpAndSettle();
      for (final tab in ['角色', '剧情', '配乐', '知识库', '基础']) {
        await tester.tap(find.text(tab).first);
        await tester.pumpAndSettle();
        if (tab == '角色') {
          await tester.ensureVisible(find.text('夏树'));
          await tester.tap(find.text('夏树'));
          await tester.pumpAndSettle();
          expect(find.text('主角档案'), findsOneWidget);
          final name = find.widgetWithText(TextField, '夏树');
          await tester.showKeyboard(name);
          tester.view.viewInsets = const FakeViewPadding(bottom: 213);
          await tester.pumpAndSettle();
          expect(tester.testTextInput.hasAnyClients, isTrue);
          tester.view.resetViewInsets();
          await tester.pumpAndSettle();
          await tester.tap(find.text('完成'));
          await tester.pumpAndSettle();
        }
        if (tab == '剧情') {
          expect(find.text('这轮讲什么'), findsOneWidget);
          final goal = find.byType(TextFormField).first;
          if (landscape) {
            expect(
              tester.getTopLeft(find.text('这轮讲什么')).dx,
              greaterThan(tester.getTopRight(find.text('主线大纲')).dx),
            );
            expect(goal.hitTestable(), findsOneWidget);
          }
          await tester.ensureVisible(goal);
          await tester.pumpAndSettle();
          await tester.showKeyboard(goal);
          tester.view.viewInsets = const FakeViewPadding(bottom: 205);
          await tester.pumpAndSettle();
          await tester.enterText(goal, '找到车站的钥匙');
          tester.view.resetViewInsets();
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('更多操作'));
          await tester.pumpAndSettle();
          expect(find.text('重置剧情'), findsOneWidget);
          expect(find.text('删除剧本'), findsOneWidget);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull);
      }
      expect(find.text('新车站'), findsOneWidget);
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(api.saved?['key_plot_points'].first['goal'], '找到车站的钥匙');
      expect(api.saved?['title'], '新车站');
      expect(api.saved?['system_prompt'], '保留原设定');
      expect(api.saved?['characters'], hasLength(2));
      expect(api.saved?['opening_message'], '你沿着铁轨走去。');
      expect(find.text('已保存'), findsOneWidget);
    });
  }
}
