import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_stage.dart';

void main() {
  const raw = {
    'scene_id': 'street',
    'camera': 'close',
    'actors': {'5': 'approach'},
  };
  test(
    'only consume when safe, once per completion and in the original scene',
    () {
      final gate = NovelStageGate();
      gate.queue('A', 'street', '1');
      expect(gate.take('street', '1', ready: false), isFalse);
      expect(gate.take('street', '1', ready: true), isTrue);
      gate.queue('A', 'street', '1');
      expect(gate.take('street', '1', ready: true), isFalse);
      gate.queue('B', 'street', '1');
      expect(gate.take('store', '1', ready: true), isFalse);
      expect(gate.take('street', '1', ready: true), isFalse);
      gate.queue('C', 'street', '1');
      expect(gate.take('street', '2', ready: true), isFalse);
    },
  );

  test('malformed instructions and scene changes fall back', () {
    expect(NovelStagePlan.parse(raw, '1', 'store'), isNull);
    for (final bad in [
      null,
      [],
      {},
      {'5': 'teleport'},
      {5: 'face'},
    ]) {
      expect(
        NovelStagePlan.parse({...raw, 'actors': bad}, '1', 'street'),
        isNull,
      );
    }
  });

  testWidgets('skip invalidates late replies and cancels timeout, no replay', (
    tester,
  ) async {
    final session = NovelStageSession();
    final epoch = session.epoch;
    final plan = NovelStagePlan.parse(raw, '1', 'street')!;
    var expired = 0;
    session.start(plan, () => expired++);
    expect(session.active, isTrue);
    expect(session.epoch, isNot(epoch));
    expect(session.forTurn('1', 'store'), isNull);
    expect(session.forTurn('2', 'street'), isNull);
    session.clear();
    expect(session.active, isFalse);
    expect(session.forTurn('1', 'street'), isNull);
    await tester.pump(const Duration(minutes: 1));
    expect(expired, 0);
    session.start(plan, () => expired++);
    await tester.pump(const Duration(seconds: 46));
    expect(expired, 1);
    expect(session.active, isFalse);
    expect(session.forTurn('1', 'street'), plan);
  });

  test('verified completion wins over a delayed optional cue', () {
    final gate = NovelStageGate();
    gate.queue('N03', 'street', '1');
    gate.queue('cue:N03:action', 'street', '1', eventId: 'cue:N03:action');
    expect(gate.eventId, isEmpty);
    expect(gate.take('street', '1', ready: true), isTrue);
    gate.queue('cue:N04:action', 'street', '2', eventId: 'cue:N04:action');
    expect(gate.take('street', '2', ready: false), isFalse);
    expect(gate.eventId, 'cue:N04:action');
    expect(gate.take('store', '2', ready: true), isFalse);
    expect(gate.eventId, isEmpty);
    gate.queue('cue:N04:action', 'store', '2', eventId: 'cue:N04:action');
    expect(gate.take('store', '2', ready: true), isTrue);
    gate.queue('cue:N04:action', 'store', '2', eventId: 'cue:N04:action');
    expect(gate.take('store', '2', ready: true), isFalse);
  });

  testWidgets('reader steps are forward-only and scoped to live actors', (
    tester,
  ) async {
    final plan = NovelStagePlan.parse(
      {
        ...raw,
        'replies': ['一起走吧。', '我想先留下。'],
        'beats': [
          {
            ...raw,
            'when': '张三退开两步',
            'camera': 'medium',
            'actors': {'6': 'withdraw'},
          },
          {...raw, 'when': '跨场动作', 'scene_id': 'store'},
        ],
      },
      '42',
      'street',
    )!;
    final stage = NovelStageSession()..start(plan, () {});
    expect(stage.repliesFor('42', 'street'), hasLength(2));
    expect(stage.repliesFor('42', 'city'), isEmpty);
    expect(stage.forTurn('42', 'street', readText: '廖志玲走近。'), plan);
    final beat = stage.forTurn('42', 'street', readText: '张三退开两步。')!;
    expect(beat.movementId, isNot(plan.movementId));
    expect(beat.actors['6'], StageAction.withdraw);
    expect(stage.forTurn('42', 'street', readText: '廖志玲走近。'), beat);
    expect(stage.forTurn('42', 'street', readText: '跨场动作'), beat);
    expect(
      beat.cameraAnchor('6', {
        'scene_id': 'street',
        'player': {'x': .4, 'y': .4},
        'actors': [
          {'id': '6', 'x': .6, 'y': .4},
        ],
      }).dx,
      greaterThan(0),
    );
    stage.clear();
    expect(stage.repliesFor('42', 'street'), isEmpty);
    expect(stage.forTurn('42', 'street'), isNull);
  });

  test('approach respects collision, personal space and pending errands', () {
    const player = Offset(7, 4);
    StageMovement move({
      bool blocked = false,
      bool busy = false,
      StageAction action = StageAction.approach,
    }) => StageMovement(
      '1',
      action,
      const Offset(2, 4),
      player,
      width: 10,
      height: 10,
      canStand: (point) => !blocked || point.dx < 4,
      busy: busy,
    );
    expect(move().path.last.dx, closeTo(5.65, .001));
    expect(move(action: StageAction.withdraw).path.last.dx, closeTo(.5, .001));
    expect(move(busy: true).path, isEmpty);
    expect(move(blocked: true).path, isEmpty);
    expect(
      move(action: StageAction.face).facing(const Offset(2, 4), player),
      'E',
    );
    expect(
      move(action: StageAction.away).facing(const Offset(2, 4), player),
      'W',
    );
  });
}
