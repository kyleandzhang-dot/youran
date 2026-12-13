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

void main() {
  for (final size in [
    const Size(1108, 744),
    const Size(375, 740),
    const Size(812, 375),
  ]) {
    testWidgets('Dream editor sections and save at $size', (tester) async {
      DreamTheme.day.value = size.width > 900;
      final api = _EditorApi();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(() {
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
      await tester.enterText(find.byType(TextField).first, '新车站');
      await tester.pumpAndSettle();
      for (final tab in ['角色', '剧情', '配乐', '知识库', '基础']) {
        await tester.tap(find.text(tab).first);
        await tester.pumpAndSettle();
        if (tab == '角色') expect(find.text('夏树'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      expect(find.text('新车站'), findsOneWidget);
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(api.saved?['title'], '新车站');
      expect(api.saved?['system_prompt'], '保留原设定');
      expect(api.saved?['characters'], hasLength(2));
      expect(api.saved?['opening_message'], '你沿着铁轨走去。');
      expect(find.text('已保存'), findsOneWidget);
    });
  }
}
