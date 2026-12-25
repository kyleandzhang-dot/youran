import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_scene_idle.dart';

void main() {
  test('主线和角色短等待至少20秒，输入时不计时', () {
    for (final id in ['', 'npc']) {
      final wait = NovelReplyWait()..arm('hall', '1', 8, id: id);
      bool tick(int t, {bool typing = false}) => wait.take(
          Duration(seconds: t), scene: 'hall', turn: '1', ready: !typing);
      expect(wait.seconds, 20);
      expect(tick(0), isFalse);
      expect(tick(8), isFalse);
      expect(tick(10, typing: true), isFalse);
      expect(tick(70, typing: true), isFalse);
      expect(tick(80), isFalse);
      expect(tick(89), isFalse);
      expect(tick(90), isTrue);
      expect(tick(91), isFalse);
    }
  });

  test('对话只累计有效时间，恢复后只唤醒一次', () {
    final wait = NovelReplyWait()..arm('hall', '1', 20, id: 'key', speaker: '5');
    bool tick(int t) => wait.take(Duration(seconds: t),
        scene: 'hall', turn: '1', ready: true);
    expect(tick(0), isFalse);
    wait.suspend(const Duration(seconds: 8));
    expect(tick(1808), isFalse);
    expect(tick(1819), isFalse);
    expect(tick(1820), isTrue);
    expect(tick(1821), isFalse);
    expect(wait.actor, '5');
  });

  test('舞台问题被回答、换场或新回合取代后不再触发', () {
    final wait = NovelReplyWait();
    for (final scene in ['hall', 'road']) {
      wait.arm('hall', '1', 3, previous: 1);
      expect(wait.story, isTrue);
      expect(wait.unanswered, 2);
      wait.take(Duration.zero, scene: 'hall', turn: '1', ready: true);
      expect(wait.take(const Duration(seconds: 4), scene: scene,
          turn: scene == 'hall' ? '2' : '1', ready: true), isFalse);
      expect(wait.pending, isFalse);
    }
    wait.arm('hall', '2', 3);
    wait.cancel();
    expect(wait.pending, isFalse);
  });

  test(
    'walking allows local decisions but cloud still needs uninterrupted rest',
    () {
      for (final local in [true, false]) {
        final gate = NovelSceneIdleGate();
        bool tick(int t, {bool moving = true, bool ready = true}) =>
            gate.takeAttempt(
              Duration(seconds: t),
              sceneId: 'beach',
              available: ready,
              moving: moving,
              local: local,
            );
        for (var t = 0; t <= 35; t++) {
          expect(tick(t), local && t > 0 && t % 6 == 0);
        }
        expect(tick(36, ready: false), isFalse);
        expect(tick(41, moving: false), isFalse);
        expect(tick(42, moving: false), local);
        expect(tick(66, moving: false), isTrue);
      }
    },
  );

  test('local agents have a shorter cooldown only with server support', () {
    final gate = NovelSceneIdleGate();
    bool poll(int seconds, bool local) => gate.takeAttempt(
      Duration(seconds: seconds),
      sceneId: 'town',
      available: true,
      local: local,
    );
    expect(poll(0, true), isFalse);
    expect(poll(5, true), isFalse);
    expect(poll(6, true), isTrue);
    expect(poll(20, false), isFalse);
    expect(poll(40, false), isTrue);
  });
  test(
    'waits for thirty uninterrupted idle seconds and throttles quiet attempts',
    () {
      final gate = NovelSceneIdleGate();
      bool poll(int seconds, {bool available = true, String scene = 'cove'}) =>
          gate.takeAttempt(
            Duration(seconds: seconds),
            sceneId: scene,
            available: available,
          );
      expect(poll(0), isFalse);
      expect(poll(29), isFalse);
      expect(poll(30), isTrue);
      expect(poll(31), isFalse);
      expect(poll(60), isTrue);
      gate.activity(const Duration(seconds: 65));
      expect(poll(90), isFalse);
      expect(poll(95), isTrue);
    },
  );

  test('moving, busy state and scene changes restart the idle interval', () {
    final gate = NovelSceneIdleGate();
    bool poll(int seconds, {bool available = true, String scene = 'cove'}) =>
        gate.takeAttempt(
          Duration(seconds: seconds),
          sceneId: scene,
          available: available,
        );
    expect(poll(0), isFalse);
    expect(poll(29, available: false), isFalse);
    expect(poll(58), isFalse);
    expect(poll(59), isTrue);
    expect(poll(90, scene: 'ledge'), isFalse);
    expect(poll(119, scene: 'ledge'), isFalse);
    expect(poll(120, scene: 'ledge'), isTrue);
  });
}
