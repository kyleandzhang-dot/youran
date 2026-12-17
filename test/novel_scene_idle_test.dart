import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_scene_idle.dart';

void main() {
  test('local agents have a shorter cooldown only with server support', () {
    final gate = NovelSceneIdleGate();
    bool poll(int seconds, bool local) => gate.takeAttempt(
      Duration(seconds: seconds), sceneId: 'town', available: true, local: local);
    expect(poll(0, true), isFalse);
    expect(poll(9, true), isFalse);
    expect(poll(10, true), isTrue);
    expect(poll(20, false), isFalse);
    expect(poll(40, false), isTrue);
  });
  test('waits for thirty uninterrupted idle seconds and throttles quiet attempts', () {
    final gate = NovelSceneIdleGate();
    bool poll(int seconds, {bool available = true, String scene = 'cove'}) =>
        gate.takeAttempt(Duration(seconds: seconds), sceneId: scene, available: available);
    expect(poll(0), isFalse);
    expect(poll(29), isFalse);
    expect(poll(30), isTrue);
    expect(poll(31), isFalse);
    expect(poll(60), isTrue);
    gate.activity(const Duration(seconds: 65));
    expect(poll(90), isFalse);
    expect(poll(95), isTrue);
  });

  test('moving, busy state and scene changes restart the idle interval', () {
    final gate = NovelSceneIdleGate();
    bool poll(int seconds, {bool available = true, String scene = 'cove'}) =>
        gate.takeAttempt(Duration(seconds: seconds), sceneId: scene, available: available);
    expect(poll(0), isFalse);
    expect(poll(29, available: false), isFalse);
    expect(poll(58), isFalse);
    expect(poll(59), isTrue);
    expect(poll(90, scene: 'ledge'), isFalse);
    expect(poll(119, scene: 'ledge'), isFalse);
    expect(poll(120, scene: 'ledge'), isTrue);
  });
}
