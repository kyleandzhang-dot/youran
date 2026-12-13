import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';
import 'package:youran_ai/features/novel/novel_models.dart';
import 'package:youran_ai/features/novel/novel_backend.dart';
import 'package:youran_ai/features/novel/novel_bgm_service.dart';
import 'package:youran_ai/features/novel/novel_settings_service.dart';
import 'package:youran_ai/features/novel/novel_socket_service.dart';
import 'package:youran_ai/features/novel/novel_game_controller.dart';

class _Backend implements NovelBackend {
  @override
  Future<void> close() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}
class _Socket implements NovelSocketService {
  @override
  Future<void> dispose() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}
class _Bgm implements NovelBgmService {
  @override
  Future<void> dispose() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}
class _Settings extends ChangeNotifier implements NovelSettingsService {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('reader clock selects the right image and cell in both directions, including a pending second page', () {
    final sheets = <JsonMap>[
      for (var sheet = 0; sheet < 2; sheet++) {
        'sheet_index': sheet+1, 'image_url': 'https://example.test/sheet${sheet+1}.png',
        'storyboard': {'panel_layout': 'grid_2x2', 'render_shot_ids': [
          for (var cell=0; cell<4; cell++) sheet*4+cell+1,
        ], 'shots': [
          for (var cell=0; cell<4; cell++) {
            'shot_id': sheet*4+cell+1, 'panel_index': cell,
            'source_segment_end': sheet*4+cell, 'reveal_after_segment': sheet*4+cell,
          },
        ]},
      },
    ];
    final payload = <String,dynamic>{'sheet_count':2, 'sheets': sheets};
    final controller = NovelGameController(scenarioId:'1', sessionId:'1', backend:_Backend(),
        socket:_Socket(), bgm:_Bgm(), settings:_Settings());
    addTearDown(controller.dispose);
    controller.messages = [NovelMessage(id:'10', role:NovelMessageRole.assistant,
        content:'story', customAttributes:{'storyboard':payload})];
    controller.sentences = [for (var i=0;i<8;i++) NovelSentence(text:'Moment $i',
        storySourceStartSegment:i, storySourceEndSegment:i)];
    for (final i in [0,1,2,3,4,5,6,7,4,3,0]) {
      controller.currentSentenceIndex=i;
      controller.setReaderPagePosition(i,8,sentenceIndex:i);
      expect(controller.currentStoryboardShotId,i+1);
      expect(controller.currentStoryboardPanelIndex,i%4);
      expect(controller.currentStoryboardDisplayCandidateUrl,'https://example.test/sheet${i~/4+1}.png');
    }
    payload['sheets']=[sheets.first];
    controller.currentSentenceIndex=7;
    controller.setReaderPagePosition(7,8,sentenceIndex:7);
    expect(controller.currentStoryboardShotId,4);
    expect(controller.currentStoryboardPanelIndex,3);
    expect(controller.currentStoryboardDisplayCandidateUrl,'https://example.test/sheet1.png');
    payload['sheets']=sheets;
    expect(controller.currentStoryboardShotId,8);
    expect(controller.currentStoryboardPanelIndex,3);
    expect(controller.currentStoryboardDisplayCandidateUrl,'https://example.test/sheet2.png');
  });
  test('second sheet resolves shots five to eight to its own cells', () {
    final payload = <String, dynamic>{'sheets': [
      for (var sheet = 0; sheet < 2; sheet++) {
        'sheet_index': sheet + 1,
        'storyboard': {'panel_layout': 'grid_2x2', 'panels': [
          for (var cell = 0; cell < 4; cell++) {
            'shot_id': sheet * 4 + cell + 1, 'panel_index': cell,
          },
        ]},
      },
    ]};
    for (var shot = 1; shot <= 8; shot++) {
      expect(novelStoryboardPanelIndexForShot(payload, shot), (shot - 1) % 4);
    }
    expect(novelStoryboardPanelIndexForShot(payload, 0), -1);
    expect(novelStoryboardPanelIndexForShot(payload, 9), -1);
  });
  test('partial sheets do not expose blank cells and legacy images stay whole', () {
    final payload = <String, dynamic>{'mode': 'quad_storyboard_sheet', 'shots': [
      {'shot_id': 1, 'panel_index': 0}, {'shot_id': 2, 'panel_index': 1},
    ]};
    expect(novelStoryboardPanelIndexForShot(payload, 2), 1);
    expect(novelStoryboardPanelIndexForShot(payload, 3), -1);
    expect(novelStoryboardPanelIndexForShot({'mode': 'single_storyboard_image'}, 1), -1);
  });
}
