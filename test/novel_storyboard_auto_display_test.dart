import 'dart:async';
import 'package:youran_ai/features/novel/novel_text_parser.dart';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:youran_ai/features/novel/novel_stage.dart';
import 'package:youran_ai/features/novel/novel_models.dart';
import 'package:youran_ai/features/novel/novel_backend.dart';
import 'package:youran_ai/features/novel/novel_bgm_service.dart';
import 'package:youran_ai/features/novel/novel_settings_service.dart';
import 'package:youran_ai/features/novel/novel_socket_service.dart';
import 'package:youran_ai/features/novel/novel_game_controller.dart';
import 'package:youran_ai/features/novel/novel_game_page.dart';
import 'package:youran_ai/features/novel/novel_image_provider.dart';
import 'package:youran_ai/features/novel/novel_widgets.dart';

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
  String? get fontFamily => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}


class _OpeningBackend extends _Backend {
  int submissions = 0;
  @override
  Future<JsonMap> createSceneAssetTask({
    required String name, String sceneId = '', String? sessionId,
    String description = '', String styleHint = '',
  }) async {
    submissions++;
    return {'status': 'completed', 'task_id': 'test'};
  }
}

void main() {
  for (final initial in ['missing', 'processing']) {
    test('开场地图 $initial 限流后继续等地图发布且不重复提交', () async {
      final backend = _OpeningBackend();
      var reads = 0;
      JsonMap map(String status) => {
        'current_scene_id': 'street',
        'current_scene': {
          'scene_id': 'street', 'name': '药铺',
          'scene_asset': {
            'status': status,
            if (status == 'ready') 'asset_package': {'floor': {'url': 'test'}},
          },
        },
      };
      final c = NovelGameController(scenarioId:'1', sessionId:'1', backend:backend,
        socket:_Socket(), bgm:_Bgm(), settings:_Settings(), sceneMapLoader: (_) async {
          reads++;
          if (reads == 1) throw const NovelBackendException('请求过快');
          return map(reads == 2 ? 'processing' : 'ready');
        });
      addTearDown(c.dispose);
      c.sceneMap = NovelSceneMapData.fromDynamic(map(initial));
      await c.prepareOpeningMap(active: () => true, interval: Duration.zero);
      expect(c.sceneFloorPublished, isTrue);
      expect(reads, 3);
      expect(backend.submissions, initial == 'missing' ? 1 : 0);
    });
  }

  test('离开开场后不为其他场景提交任务', () async {
    final backend = _OpeningBackend();
    final c = NovelGameController(scenarioId:'1', sessionId:'1', backend:backend,
      socket:_Socket(), bgm:_Bgm(), settings:_Settings(), sceneMapLoader: (_) async => {
        'current_scene_id': 'other',
        'current_scene': {'scene_id': 'other', 'name': '其他'},
      });
    addTearDown(c.dispose);
    c.sceneMap = const NovelSceneMapData(currentSceneId: 'street');
    await c.prepareOpeningMap(active: () => true, interval: Duration.zero);
    expect(backend.submissions, 0);
  });

  test('地图开场按说话人走位 回看不重复走动 跳过交还控制权', () {
    SharedPreferences.setMockInitialValues({});
    final c = NovelGameController(scenarioId:'1', sessionId:'1', backend:_Backend(),
        socket:_Socket(), bgm:_Bgm(), settings:_Settings());
    addTearDown(c.dispose);
    c.sceneMap = const NovelSceneMapData(currentSceneId: 'market');
    c.scenario = const NovelScenario(id:'1', title:'药市', characters:{
      '1': NovelCharacter(id:'1', name:'石奎'),
      '2': NovelCharacter(id:'2', name:'柳七娘', aliases:['七娘']),
    });
    final msg = NovelMessage.fromJson({
      'id':'43','role':'assistant','content':'药市',
      'custom_attributes':{'is_prologue':true,'presentation':'map',
        'sentence_items':[
          for (final name in ['石奎','七娘','石奎'])
            {'type':'dialogue','speakerReason':'prologue','speakerName':name,
             'currentSentence':'「慢着，先看一眼！」'},
        ],
      },
    });
    c.messages=[msg];
    c.sentences=const NovelTextParser().buildSentences(message:msg,isGenerating:false);
    expect(c.currentStage!.speaker,'1');
    expect(c.currentStage!.attentionFor('2'),'1');
    expect(c.currentStage!.actors['1'],StageAction.face);
    c.goNext();
    expect(c.currentStage!.actors['2'],StageAction.approach);
    expect(c.currentStage!.attentionFor('1'),'2');
    expect(stageSubtitle(c.currentSentence!.text),'慢着 先看一眼');
    expect(c.currentSentence!.text,'「慢着，先看一眼！」');
    expect(stageSubtitle('08:30，3.5 枚。'),'08:30 3.5 枚');
    c.goNext();
    final directed = NovelStagePlan.opening(
      scene:'market', turn:'43', lines:c.sentences, people:c.scenario!.characters.values,
      index:2, furthest:2,
      beats:const [{},{},{'speaker':'石奎','movement':'withdraw','address':'柳七娘'}],
    )!;
    expect(directed.actors['1'],StageAction.withdraw);
    expect(directed.attentionFor('1'),'2');
    c.goPrevious();
    expect(c.currentStage!.actors['2'],StageAction.face);
    c.finishPrologue();
    expect(c.currentStage,isNull);
    expect(c.prologueFinished,isTrue);
  });

  test('序章分镜独立分页、对白署名、末镜不发送空请求', () async {
    SharedPreferences.setMockInitialValues({});
    final c = NovelGameController(scenarioId:'1', sessionId:'1', backend:_Backend(),
        socket:_Socket(), bgm:_Bgm(), settings:_Settings());
    final msg = NovelMessage.fromJson({
      'id':'42', 'role':'assistant', 'content':'车站',
      'custom_attributes':{
        'is_prologue':true,
        'sentence_items': [
          for (var i=0; i<8; i++) {
            'type':i==7?'dialogue':'narration', 'speakerReason':'prologue',
            'speakerName':i==7?'站长':'', 'currentSentence':'镜头$i',
            'storySourceStartSegment':i, 'storySourceEndSegment':i,
          },
        ],
        'storyboard':{'sheet_count':2,'shot_count':8,'sheets':[
          for(var page=0;page<2;page++) {
            'sheet_index':page+1,'image_url':'https://test/intro$page.png',
            'storyboard':{'shots':[for(var i=0;i<4;i++) {
              'shot_id':page*4+i+1,'sheet_index':page+1,
              'panel_index':i,'reveal_after_segment':page*4+i,
            }]},
          }
        ]},
      },
    });
    c.messages = [msg];
    c.sentences = const NovelTextParser().buildSentences(message:msg, isGenerating:false);
    expect(c.sentences, hasLength(8));
    expect(c.sentences.last.speakerName,'站长');
    for (var i=1; i<=8; i++) {
      expect(c.currentStoryboardShotId,i);
      expect(c.storyboardImageUrlForShot(i),'https://test/intro${(i-1)~/4}.png');
      c.goNext();
    }
    await c.continueStory();
    expect(c.isGenerating,isFalse);
    c.dispose();
  });
  for (final panelCount in [4, 8]) {
  testWidgets('$panelCount-panel image shows while idle without a reader callback', (tester) async {
    final c=NovelGameController(scenarioId:'1',sessionId:'1',backend:_Backend(),
      socket:_Socket(),bgm:_Bgm(),settings:_Settings());
    c.messages=[const NovelMessage(id:'10',role:NovelMessageRole.assistant,content:'scene')];
    c.sentences=const [NovelSentence(text:'First',storySourceStartSegment:0,storySourceEndSegment:0),
      NovelSentence(text:'Second',storySourceStartSegment:1,storySourceEndSegment:1)];
    await tester.pumpWidget(MaterialApp(home:novelStoryboardStageForTesting(c)));
    await tester.pump();
    expect(tester.binding.hasScheduledFrame,isFalse);
    final url='https://example.test/late-comic-$panelCount.png';
    final ready=Completer<ImageInfo>();
    final key=await NovelImageProvider.network(url).obtainKey(ImageConfiguration.empty);
    PaintingBinding.instance.imageCache.putIfAbsent(key,()=>OneFrameImageStreamCompleter(ready.future));
    c.messages=[NovelMessage(id:'10',role:NovelMessageRole.assistant,content:'scene',customAttributes:{
      'storyboard':{'ready':true,'sheets':[{'sheet_index':1,'image_url':url,'storyboard':{
        'panel_layout':panelCount == 8 ? 'grid_2x4' : 'grid_2x2','panel_count':panelCount,'shots':[
          for(var i=0;i<panelCount;i++){'shot_id':i+1,'panel_index':i,'reveal_after_segment':i}
        ]}}]}})];
    expect(c.isReaderPagePositionCurrent,isFalse);
    c.notifyListeners();
    expect(tester.binding.hasScheduledFrame,isTrue,reason:'a network event must schedule its own frame');
    await tester.pump();
    await tester.runAsync(() async {
      final recorder=ui.PictureRecorder();final canvas=Canvas(recorder);
      canvas.drawColor(Colors.blue,BlendMode.src);
      final image=await recorder.endRecording().toImage(2,panelCount ~/ 2);
      ready.complete(ImageInfo(image:image));
      await Future<void>.delayed(const Duration(milliseconds:10));
    });
    await tester.pump();await tester.pump();
    var background=tester.widget<NovelWorldBackground>(find.byType(NovelWorldBackground));
    expect(background.url,url);
    expect(background.storyboardPanelIndex,0,reason:'first crop must show before any swipe');
    expect(background.storyboardGridRows,panelCount ~/ 2);
    expect(c.isReaderPagePositionCurrent,isFalse);
    await tester.pump(const Duration(seconds:2));
    c.currentSentenceIndex=1;c.notifyListeners();
    expect(tester.binding.hasScheduledFrame,isTrue);
    await tester.pump();await tester.pump();
    background=tester.widget<NovelWorldBackground>(find.byType(NovelWorldBackground));
    expect(background.storyboardPanelIndex,1,reason:'cached-image crop change must rebuild independently');
    expect(c.isReaderPagePositionCurrent,isFalse);
    c.rewindReader();
    await tester.pump();await tester.pump();
    background=tester.widget<NovelWorldBackground>(find.byType(NovelWorldBackground));
    expect(background.url,url);
    expect(background.storyboardPanelIndex,0,reason:'replay resets the cached crop');
    await tester.pumpWidget(const SizedBox());c.dispose();
    PaintingBinding.instance.imageCache.clear();PaintingBinding.instance.imageCache.clearLiveImages();
  });
  }
}
