import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_scene_npc.dart';
import 'package:youran_ai/features/novel/novel_widgets.dart';

Map<String, dynamic> actor(String id, {String pose = 'stand', String policy = 'speak',
  String trigger = 'idle', String scene = 'reef'}) => {
  'id': id, 'name': '角色$id', 'kind': 'named',
  'scene_behavior': {'scene_id': scene, 'source_turn': 10, 'pose': pose,
    'speech_policy': policy, 'lines': [{'text': '礁石湿滑，小心脚下。', 'trigger': trigger}]},
  'pose_assets': {'sit': {'url': 'sit.webp'}},
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Actor protocol preserves posture assets and cached speech', () {
    final parsed = NovelSceneBarkActor.talkTargetsFromSceneMap({'conversation_targets': [actor('2')]});
    expect(parsed.single.sceneBehavior['source_turn'], 10);
    expect(parsed.single.toJson()['pose_assets'], {'sit': {'url': 'sit.webp'}});
  });

  test('Only eligible characters speak, once per cached line', () {
    final scheduler = NovelNpcSpeechScheduler();
    final actors = [actor('1', policy: 'silent'), actor('2', pose: 'sleep'), actor('3')];
    void tick(double dt, [bool enabled = true]) => scheduler.tick(dt, enabled: enabled,
      sceneId: 'reef', actors: actors, visibleIds: {'1', '2', '3'}, nearbyIds: {});
    tick(5);
    expect(scheduler.active?.actorId, '3');
    tick(6);
    expect(scheduler.active, isNull);
    tick(60);
    expect(scheduler.active, isNull); // No endless loop of the same line.
  });

  test('Near-player lines require proximity and pause while reading or inputting', () {
    final scheduler = NovelNpcSpeechScheduler();
    final actors = [actor('2', trigger: 'nearby')];
    void tick(double dt, {bool enabled = true, Set<String> nearby = const {}}) => scheduler.tick(dt,
      enabled: enabled, sceneId: 'reef', actors: actors, visibleIds: {'2'}, nearbyIds: nearby);
    tick(5);
    expect(scheduler.active, isNull);
    tick(3, nearby: {'2'});
    expect(scheduler.active?.actorId, '2');
    tick(.04, enabled: false);
    expect(scheduler.active, isNull);
    tick(60, nearby: {'2'});
    expect(scheduler.active, isNull);
  });

  test('Interrupting cached self-talk drops it and never resumes the old line', () {
    final scheduler=NovelNpcSpeechScheduler();
    void tick(double dt,bool enabled) => scheduler.tick(dt,enabled:enabled,sceneId:'reef',
      actors:[actor('2')],visibleIds:{'2'},nearbyIds:{});
    tick(5,true);
    expect(scheduler.active,isNotNull);
    tick(.04,false);
    expect(scheduler.active,isNull);
    tick(60,true);
    expect(scheduler.active,isNull);
  });
  test('Off-screen characters and speech from another scene remain silent', () {
    final scheduler = NovelNpcSpeechScheduler();
    scheduler.tick(10, enabled: true, sceneId: 'reef',
      actors: [actor('1'), actor('2', scene: 'town')], visibleIds: {'2'}, nearbyIds: {'1', '2'});
    expect(scheduler.active, isNull);
  });

  test('All postures keep the same ground anchor with appropriate body height', () {
    for (final pose in ['sit', 'crouch', 'sleep']) {
      final rect = novelScenePoseRect(ground: const Offset(100, 200),
        standingSize: const Size(576, 1024), spriteSize: const Size(500, 160),
        standingDrawWidth: 100, pose: pose);
      expect(rect.bottom, closeTo(200, .00001));
      expect(rect.center.dx, closeTo(100, .00001));
      expect(rect.height, lessThan(100 * 1024 / 576));
    }
  });
}
