import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_backend.dart';
import 'package:youran_ai/features/novel/novel_bgm_service.dart';
import 'package:youran_ai/features/novel/novel_game_controller.dart';
import 'package:youran_ai/features/novel/novel_models.dart';
import 'package:youran_ai/features/novel/novel_settings_service.dart';
import 'package:youran_ai/features/novel/novel_socket_service.dart';
import 'package:youran_ai/features/novel/novel_stage.dart';

class _Backend implements NovelBackend {
  final response=Completer<JsonMap>();
  int calls=0;
  JsonMap last={};
  @override
  Future<JsonMap> sendSceneTalk(JsonMap request) { last=request; calls++; return response.future; }
  @override
  Future<NovelInventoryData> fetchInventory(String sessionId) async => const NovelInventoryData();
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
  String get npcModel => '2B';
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _InputController extends NovelGameController {
  _InputController():super(scenarioId:'1',sessionId:'1',backend:_Backend(),
    socket:_Socket(),bgm:_Bgm(),settings:_Settings());
  final storyInputs=<String>[];
  final conversations=<JsonMap>[];
  @override
  Future<void> sendPlayerMessage(String value) async {storyInputs.add(value);}
  @override
  Future<JsonMap> sendSceneTalk(String text,{String channel='nearby',String targetId='',String event='speech'}) async {
    final result=<String,dynamic>{'message':text,'channel':channel,'target_id':targetId};
    conversations.add(result);return result;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('temporary shortcut switch ignores historic and live suggested choices', () {
    final controller=_InputController();
    controller.choices=[NovelChoice.fromDynamic({'text':'跟随陆秉进入侧房'})];
    expect(controller.choices,isEmpty);
    expect(NovelGameController.quickChoicesEnabled,isFalse);
    controller.dispose();
  });

  test('Story composer always advances narrative, including the final reader page', () async {
    final controller=_InputController();
    controller.sentences=const [NovelSentence(text:'上一段'),NovelSentence(text:'当前剧情')];
    for (final index in [0,1]) {
      controller.currentSentenceIndex=index;
      await controller.sendPlayerInput('我继续追问条件',exploring:false);
    }
    expect(controller.storyInputs,['我继续追问条件','我继续追问条件']);
    expect(controller.conversations,isEmpty,reason:'Story input must not become an invisible exploration bubble');
    expect(controller.currentSentenceIndex,1);
    controller.dispose();
  });
  test('Exploration uses nearby speech and an explicit target uses private speech', () async {
    final controller=_InputController();
    await controller.sendPlayerInput('大家好',exploring:true);
    await controller.sendPlayerInput('我有话对你说',exploring:false,targetId:'6');
    expect(controller.conversations.map((r)=>r['channel']),['nearby','private']);
    expect(controller.conversations.last['target_id'],'6');
    expect(controller.storyInputs,isEmpty);
    controller.dispose();
  });

  test('Self drink and NPC eat use real item names in activity labels', () async {
    final backend = _Backend();
    final controller = NovelGameController(scenarioId:'1',sessionId:'1',backend:backend,
      socket:_Socket(),bgm:_Bgm(),settings:_Settings());
    final water=NovelInventoryItem.fromJson({'id':'water','type':'quest','world_kind':'drink','name':'矿泉水'});
    expect(water.selfUseLabel,'饮用');
    backend.response.complete({'usage_mode':'drink','used_item_name':'矿泉水',
      'npc_status':{'5':{'last_use':{'minute':32,'actions':[{'kind':'eat','name':'饭团'}]}}}});
    await controller.useOwnSupply(water);
    expect(backend.last['target_id'],'self');
    expect(controller.actorActivities['self'],'正在使用 [矿泉水]');
    expect(controller.actorActivities['5'],'正在使用 [饭团]');
    controller.dispose();
  });
  test('Nearby and private offers send inventory identity, plain speech does not', () async {
    final backend = _Backend();
    final controller = NovelGameController(scenarioId:'1',sessionId:'1',backend:backend,
      socket:_Socket(),bgm:_Bgm(),settings:_Settings());
    backend.response.complete({'replies':[]});
    for (final target in ['', '5']) {
      controller.referenceInteractionItem(const NovelInventoryItem(
          id:'water-id', name:'矿泉水', quantity:1, itemType:'quest'));
      await controller.sendPlayerInput('来给你', exploring:true, targetId:target);
      expect(backend.last['action'], 'offer');
      expect(backend.last['item_id'], 'water-id');
      expect(backend.last['target_id'], target);
      expect(controller.interactionItem, isNull);
    }
    await controller.sendPlayerInput('拿走吧', exploring:true);
    expect(backend.last['event'], 'speech');
    controller.dispose();
    novelSceneConversation.value={};
  });
  test('Stage blocks idle decisions and discards a reply even after skip', () async {
    novelSceneConversation.value = {};
    final backend = _Backend();
    final controller = NovelGameController(scenarioId: '1', sessionId: '1',
        backend: backend, socket: _Socket(), bgm: _Bgm(), settings: _Settings());
    final request = controller.sendSceneTalk('', event: 'idle');
    controller.stage.start(NovelStagePlan.parse({
      'scene_id': 'street', 'camera': 'medium', 'actors': {'2': 'face'},
    }, '1', 'street')!, () {});
    controller.stage.clear();
    backend.response.complete({'replies': [{'id': '2', 'text': '迟到的回复'}]});
    await request;
    expect(novelSceneConversation.value, isEmpty);
    controller.stage.start(NovelStagePlan.parse({
      'scene_id': 'street', 'camera': 'medium', 'actors': {'2': 'face'},
    }, '2', 'street')!, () {});
    await controller.sendSceneTalk('', event: 'idle');
    expect(backend.calls, 1);
    controller.dispose();
  });
  test('Idle reply arriving after player activity never replaces the conversation', () async {
    novelSceneConversation.value={};
    final backend=_Backend();
    final controller=NovelGameController(scenarioId:'1',sessionId:'1',backend:backend,
      socket:_Socket(),bgm:_Bgm(),settings:_Settings());
    final request=controller.sendSceneTalk('',event:'idle');
    controller.markScenePlayerActivity();
    backend.response.complete({'replies':[{'id':'2','text':'我饿了。'}],'channel':'nearby'});
    await request;
    expect(novelSceneConversation.value,isEmpty);
    expect(controller.isSceneTalking,isFalse);
    controller.dispose();
  });
  test('Idle requests cannot interrupt an exchange still displaying its pages', () async {
    final backend=_Backend();
    final controller=NovelGameController(scenarioId:'1',sessionId:'1',backend:backend,
      socket:_Socket(),bgm:_Bgm(),settings:_Settings());
    novelSceneConversation.value={'scene_id':'','at':DateTime.now().millisecondsSinceEpoch,
      'replies':[{'id':'2','text':List.filled(40,'还有很多话要说。').join()}]};
    final result=await controller.sendSceneTalk('',event:'idle');
    expect(result,isEmpty);
    expect(backend.calls,0);
    controller.dispose();novelSceneConversation.value={};
  });
  test('Item interaction shows player words then the actual NPC response', () async {
    final backend=_Backend();
    final controller=NovelGameController(scenarioId:'1',sessionId:'1',backend:backend,
      socket:_Socket(),bgm:_Bgm(),settings:_Settings());
    final pending=controller.performSceneInteraction(action:'use',targetId:'2',itemId:'rope',message:'给你看看');
    expect(novelSceneConversation.value['player_text'],'给你看看');
    expect(novelSceneConversation.value['awaiting_reply'],isTrue);
    backend.response.complete({'channel':'interaction','replies':[{'id':'2','name':'老郑','text':'绳结还结实。'}],
      'trigger_story':false,'summary':'你把绳子展示给了老郑'});
    await pending;
    expect(novelSceneConversation.value['awaiting_reply'],isFalse);
    expect((novelSceneConversation.value['replies'] as List).single['text'],'绳结还结实。');
    expect(controller.isSceneTalking,isFalse);
    controller.dispose();
    novelSceneConversation.value={};
  });
}
