import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_backend.dart';
import 'package:youran_ai/features/novel/novel_bgm_service.dart';
import 'package:youran_ai/features/novel/novel_game_controller.dart';
import 'package:youran_ai/features/novel/novel_models.dart';
import 'package:youran_ai/features/novel/novel_settings_service.dart';
import 'package:youran_ai/features/novel/novel_socket_service.dart';

class _Backend implements NovelBackend {
  JsonMap? contactGoal;
  int sleeps=0;
  int maps=0;
  @override Future<JsonMap> fetchSceneMap(String sessionId) async {
    maps++;
    expect(controller.sleepOverlayOpacity,1);
    return {};
  }
  bool blackAtCommit=false;
  bool requestIdPresent=false;
  late NovelGameController controller;
  @override Future<JsonMap> tickWorld(String sessionId,{required bool active,bool moving=false,String action='tick',String? requestId, JsonMap? companions}) async {
    if(action=='sleep') {
      sleeps++;
      blackAtCommit=controller.sleepOverlayOpacity==1 && !controller.sleepCancellable;
      requestIdPresent=requestId != null;
    }
    return {
      if (contactGoal != null) 'contact_goal': contactGoal,
      if (sleeps>0) 'pending_world_event':{'id':'wake-1','kind':'sleep_completed'},
      if (action=='sleep') 'npc_presence_changed':true,
      if (action=='sleep') 'npc_status':{'5':{'rest_until':'19:30','follow_id':'player'}},
      'story_clock':{'enabled':true,'day_index':1,'minute_of_day':sleeps>0 ? 1140 : 720,'time_precision':'clock'},
      'survival':{'satiety':sleeps>0 ? 70 : 100,'stamina':sleeps>0 ? 100 : 30,'pose':'stand'},
      'player_pose_assets':{'sleep':{'url':'https://example.invalid/sleep.png'}}};
  }
  @override Future<void> close() async {}
  @override dynamic noSuchMethod(Invocation i)=>throw UnimplementedError();
}
class _Socket implements NovelSocketService {
  @override Future<void> dispose() async {}
  @override dynamic noSuchMethod(Invocation i)=>throw UnimplementedError();
}
class _Bgm implements NovelBgmService {
  @override Future<void> dispose() async {}
  @override dynamic noSuchMethod(Invocation i)=>throw UnimplementedError();
}
class _Settings extends ChangeNotifier implements NovelSettingsService {
  @override dynamic noSuchMethod(Invocation i)=>throw UnimplementedError();
}
NovelGameController create(_Backend backend) {
  final c=NovelGameController(scenarioId:'1',sessionId:'1',backend:backend,socket:_Socket(),bgm:_Bgm(),settings:_Settings());
  backend.controller=c;
  c.storyClock=const NovelStoryClock(dayIndex:1,minuteOfDay:720);
  c.survivalState={'satiety':100,'stamina':30,'pose':'stand'};
  c.playerPoseAssets={'sleep':{'url':'https://example.invalid/sleep.png'}};
  return c;
}
void main() {
  test('A missed rendezvous updates only the matching goal without starting a scene', () async {
    final backend = _Backend();
    final c = create(backend);
    c.currentGoalNodeId = 'N03';
    c.currentGoal = '帮廖志玲找水';
    backend.contactGoal = {'node_id': 'N02', 'text': '过期目标'};
    await c.syncWorldTick(active: true);
    expect(c.currentGoal, '帮廖志玲找水');
    backend.contactGoal = {'node_id': 'N03', 'text': '重新联系廖志玲'};
    await c.syncWorldTick(active: true);
    expect(c.currentGoal, '重新联系廖志玲');
    expect(c.isGenerating, isFalse);
    c.dispose();
  });
  for(final ms in [2000,4999]) {
    testWidgets('Cancelling at ${ms}ms never sends a sleep settlement', (tester) async {
      final b=_Backend(); final c=create(b);
      final done=c.performSurvivalAction('sleep');
      await tester.pump(); await tester.pump();
      expect(c.sleepCancellable,true);
      await tester.pump(Duration(milliseconds:ms));
      expect(b.sleeps,0);
      c.cancelSleep();
      await tester.pump(); await tester.pump(const Duration(milliseconds:600));
      await done;
      expect(c.lastSleepCancelled,true);
      expect(c.storyClock.minuteOfDay,720);
      expect(c.survivalState['satiety'],100);
      expect(b.sleeps,0);
      await tester.pump(const Duration(seconds:6));
      expect(b.sleeps,0);
      c.dispose();
    });
  }
  testWidgets('Five complete seconds elapse before a single sleep commit', (tester) async {
    final b=_Backend(); final c=create(b);
    final done=c.performSurvivalAction('sleep');
    await tester.pump(); await tester.pump();
    await tester.pump(const Duration(milliseconds:4999));
    expect(b.sleeps,0); expect(c.sleepCancellable,true);
    await tester.pump(const Duration(milliseconds:1));
    expect(b.sleeps,1); expect(b.blackAtCommit,true); expect(b.requestIdPresent,true);
    c.cancelSleep();
    expect(c.lastSleepCancelled,false);
    await tester.pump(const Duration(milliseconds:200));
    await tester.pump(const Duration(milliseconds:600));
    await done;
    expect(b.maps,1);
    expect(c.worldEventNarrationRevision,0);
    expect(c.npcVitals['5']['rest_until'],'19:30');
    await c.syncWorldTick(active:true);
    await tester.pump();
    expect(c.worldEventNarrationRevision,0);
    expect(c.storyClock.minuteOfDay,1140);
    expect(c.survivalState['satiety'],70);
    expect(c.sleepTransitionVisible,false);
    expect(c.isSurvivalActionBusy,false);
    c.dispose();
  });
  testWidgets('Closing during the fade cannot settle sleep later', (tester) async {
    final b=_Backend();final c=create(b);
    final done=c.performSurvivalAction('sleep');
    await tester.pump();await tester.pump();
    await tester.pump(const Duration(seconds:2));
    c.dispose();await tester.pump();await done;
    await tester.pump(const Duration(seconds:6));
    expect(b.sleeps,0);
  });
}
