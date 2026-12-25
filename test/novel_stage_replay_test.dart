import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_models.dart';
import 'package:youran_ai/features/novel/novel_stage.dart';
import 'package:youran_ai/features/novel/novel_stage_replay.dart';
import 'package:youran_ai/features/novel/novel_widgets.dart';

import 'package:youran_ai/features/novel/novel_settings_service.dart';

void main() {
  const scenario = NovelScenario(
    id: '9',
    title: '药市',
    raw: {
      'world_setting': {'opening_scene_id': 'street'},
    },
    characters: {
      '1': NovelCharacter(id: '1', name: '石奎', portraitUrl: 'one.webp'),
      '2': NovelCharacter(
        id: '2',
        name: '柳七娘',
        aliases: ['七娘'],
        portraitUrl: 'two.webp',
      ),
    },
  );
  const assets = <String, dynamic>{
    'street': {
      'asset_package': {
        'scene_id': 'street',
        'floor': {'url': 'street.webp'},
      },
    },
  };
  const message = NovelMessage(
    id: '152',
    role: NovelMessageRole.assistant,
    content: '',
    customAttributes: {'presentation': 'map', 'is_prologue': true},
    sentenceItems: [
      NovelSentence(text: '街上人来人往。'),
      NovelSentence(type: 'dialogue', text: '慢着！', speakerName: '石奎'),
      NovelSentence(type: 'dialogue', text: '怎么了？', speakerName: '七娘'),
    ],
  );
  test('剧情插画需重新主动开启，关闭后重启仍使用地图演出', () async {
    final original = SharedPreferencesAsyncPlatform.instance;
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = original);
    final settings = NovelSettingsService();
    expect(settings.storyIllustrations, isFalse);
    await settings.load();
    final request = NovelSendRequest(
      prompt: '继续',
      sessionId: '1',
      scenarioId: '9',
      storyIllustrations: settings.storyIllustrations,
    );
    expect(request.toJson()['story_illustrations'], isFalse);
    await settings.setStoryIllustrations(true);
    final reopened = NovelSettingsService();
    await reopened.load();
    expect(reopened.storyIllustrations, isTrue);
    await reopened.setStoryIllustrations(false);
    await settings.load();
    expect(settings.storyIllustrations, isFalse);
  });
  for (final rows in [2, 4]) {
    test('缓存分镜 2x$rows 不依赖地图且不会提前展示下一格', () {
      final replay = StageRecording.read(
        message.copyWith(
          customAttributes: {
            'presentation': 'illustration',
            'storyboard': {
              'sheets': [
                {
                  'image_url': 'sheet.webp',
                  'storyboard': {
                    'panel_layout': 'grid_2x$rows',
                    'shots': [
                      {
                        'shot_id': 1,
                        'panel_index': 0,
                        'reveal_after_segment': 0,
                      },
                      {
                        'shot_id': 2,
                        'panel_index': rows * 2 - 1,
                        'reveal_after_segment': 2,
                      },
                    ],
                  },
                },
              ],
            },
          },
        ),
        scenario,
        const {},
      )!;
      expect(replay.illustrated, true);
      expect(replay.cells.map((c) => c?.panel), [0, 0, rows * 2 - 1]);
      expect(replay.cells.last?.rows, rows);
      expect(replay.portrait(0), isEmpty);
      expect(replay.portrait(1), 'one.webp');
      expect(replay.portrait(2), 'two.webp');
    });
  }
  test('前置旁白分段播放 不会冒充石奎说的话', () {
    final opening = message.copyWith(
      sentenceItems: const [
        NovelSentence(
          type: 'dialogue',
          speakerName: '石奎',
          leadingNarration:
              '辰时,城南药市石记药铺门前,门板斜插一块素木牌,不收山草。门缝里石奎在柜台后一屉一屉点药,小铜秤搁在手边。',
          text: '你,今儿这秤不开,午后看口风再定,先回去。',
        ),
      ],
    );
    final show = StageRecording.read(opening, scenario, assets)!;
    expect(show.lines.length, 3);
    expect(show.lines.first.text, endsWith('不收山草。'));
    expect(show.lines.take(2).every((s) => s.isNarration), isTrue);
    expect(show.lines.last.readerText, opening.sentenceItems.single.text);
    expect(show.frames.last.speaker, '1');
    expect(show.portrait(0), '');
    expect(show.portrait(2), 'one.webp');
  });
  test('看完序章仍可从头回放且保留原文和角色别名', () {
    final show = StageRecording.read(message, scenario, assets)!;
    expect(show.frames.length, 3);
    expect(show.portrait(0), '');
    expect(show.portrait(1), 'one.webp');
    expect(show.portrait(2), 'two.webp');
    expect(show.frames.last.actors['2'], StageAction.approach);
    expect(show.lines.last.text, '怎么了？');
    expect(StageRecording.read(message, scenario, {}), isNull);
  });
  test('后续舞台只使用已保存的指令且不跨图', () {
    final turn = message.copyWith(
      customAttributes: {
        'presentation': 'stage',
        'stage_plan': {
          'scene_id': 'street',
          'cast': ['1', '2'],
          'camera': 'medium',
          'actors': {'1': 'withdraw'},
        },
      },
    );
    final show = StageRecording.read(turn, scenario, assets)!;
    expect(show.frames.first.actors['1'], StageAction.withdraw);
    expect(
      StageRecording.read(turn, scenario, {'hall': assets['street']}),
      isNull,
    );
    expect(
      StageRecording.read(
        turn.copyWith(customAttributes: {'presentation': 'map'}),
        scenario,
        assets,
      ),
      isNull,
    );
  });
  testWidgets('手机插画回放仅在对白左侧显示当前 NPC 的小立绘', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final bust = find.byKey(const ValueKey('novel-speaker-bust'));
    for (final line in [message.sentenceItems[1], message.sentenceItems[0]]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NovelReplayCaption(
              line: line,
              illustrated: true,
              portrait: 'one.webp',
              onTap: () {},
            ),
          ),
        ),
      );
      await tester.pump();
      if (line.isNarration) {
        expect(bust, findsNothing);
      } else {
        expect(tester.getSize(bust).height, lessThan(90));
        expect(
          tester.getRect(bust).right,
          lessThan(
            tester
                .getRect(find.byKey(const ValueKey('novel-dialogue-speaker')))
                .left,
          ),
        );
      }
      expect(tester.takeException(), isNull);
    }
  });
  testWidgets('对白切换立绘 旁白收起立绘', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final show = StageRecording.read(message, scenario, assets)!;
    for (final index in [1, 2, 0]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NovelReplayCaption(
              line: show.lines[index],
              portrait: show.portrait(index),
              onTap: () {},
            ),
          ),
        ),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey('novel-dialogue-speaker')),
        index == 0 ? findsNothing : findsOneWidget,
      );
      for (final i in [1, 2]) {
        expect(
          find.byKey(ValueKey('presence-position||${show.portrait(i)}')),
          i == index ? findsOneWidget : findsNothing,
        );
      }
      expect(tester.takeException(), isNull);
    }
  });
}
