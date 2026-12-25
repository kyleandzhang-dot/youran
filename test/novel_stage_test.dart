import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_stage.dart';

void main() {
  test('窄街开场左右错位 后排走近时不能穿过前排', () {
    final street = StreetStage(streetPixels: 640, columns: 32);
    const player = Offset(16.5, 16.5);
    final cast = <Offset>[];
    bool canStand(Offset p) => p.dx > .5 && p.dx < 31.5;
    for (var i = 0; i < 4; i++) {
      final spot = street.slot(i, player, cast, canStand)!;
      for (final other in [player, ...cast]) {
        expect((spot.dx - other.dx).abs(), greaterThanOrEqualTo(street.gap));
      }
      cast.add(spot);
    }
    expect(street.gap, greaterThan(4));
    expect(cast.first.dx, greaterThan(player.dx));
    expect(cast[1].dx, lessThan(player.dx));
    for (final i in [2, 1, 3]) {
      final move = StageMovement(
        'line$i',
        StageAction.approach,
        cast[i],
        player,
        width: 32,
        height: 32,
        busy: false,
        street: street,
        canStand: canStand,
        occupied: [player, ...cast.where((point) => point != cast[i])],
      );
      expect(move.path, isNotEmpty);
      cast[i] = move.path.last;
      for (final other in [
        player,
        ...cast.where((point) => point != cast[i]),
      ]) {
        expect(
          (cast[i].dx - other.dx).abs(),
          greaterThanOrEqualTo(street.gap - .001),
        );
      }
    }
  });

  test('街道边缘和障碍物会改变站位', () {
    final street = StreetStage(streetPixels: 640, columns: 32);
    final point = street.slot(
      1,
      const Offset(1, 16),
      [],
      (p) => p.dx > 0 && p.dy >= 16,
    )!;
    expect(point.dx, greaterThan(1 + street.gap));
    expect(point.dy, greaterThanOrEqualTo(16));
  });

  test(
    'silent cast members stay directed through the reader pause, never the player',
    () {
      final plan = NovelStagePlan.parse(
        {
          'scene_id': 'hall',
          'camera': 'auto',
          'actors': {},
          'cast': ['2', '3', 'player'],
        },
        'turn',
        'hall',
      )!;
      expect(plan.controls('2'), isTrue);
      expect(plan.controls('player'), isFalse);
      expect(plan.controls('4'), isFalse);
      final control = StageControl();
      bool sync(bool directed, bool reading) => control.update(
        directed: directed,
        reading: reading,
        resting: false,
        pending: true,
      );
      expect(sync(false, true), isFalse);
      expect(sync(plan.controls('2'), true), isTrue);
      expect(sync(false, true), isTrue);
      expect(sync(false, false), isFalse);
      expect(sync(false, true), isFalse);
    },
  );

  test(
    'a paused pending task waits for rest to end or the task to disappear',
    () {
      for (final cancelled in [false, true]) {
        final control = StageControl();
        bool sync(bool directed, bool resting, bool pending) => control.update(
          directed: directed,
          reading: false,
          resting: resting,
          pending: pending,
        );
        expect(sync(true, false, true), isTrue);
        expect(sync(false, true, true), isTrue);
        expect(sync(false, cancelled, !cancelled), isFalse);
      }
    },
  );

  test(
    'arrival waits for the current node, rendered room and visible cast',
    () {
      final stage = {
        'scene_id': 'hall',
        'node_id': 'n',
        'actors': {'1': 'host', '2': 'guest'},
        'event_id': 'cue',
      };
      final snapshot = <String, dynamic>{
        'scene_id': 'hall',
        'stage_ready': false,
        'stage_actor_ids': ['1'],
      };
      String check() => readyArrivalEvent(stage, snapshot, 'hall', 'n');
      expect(check(), isEmpty);
      snapshot['stage_ready'] = true;
      expect(check(), isEmpty);
      snapshot['stage_actor_ids'] = ['1', '2'];
      expect(check(), 'cue');
      expect(readyArrivalEvent(stage, snapshot, 'hall', 'next'), isEmpty);
      snapshot['scene_id'] = 'outside';
      expect(check(), isEmpty);
    },
  );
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

  testWidgets('舞台暂停时保留角色控制，恢复后释放', (tester) async {
    final session = NovelStageSession();
    var expired = 0;
    session.start(NovelStagePlan.parse(raw, '1', 'street')!, () => expired++);
    session.setPaused(true);
    await tester.pump(const Duration(minutes: 3));
    expect(session.active, isTrue);
    expect(expired, 0);
    session.setPaused(false);
    await tester.pump(const Duration(seconds: 46));
    expect(expired, 1);
    session.clear();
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
    expect(stage.forTurn('42', 'street'), isNull);
  });

  test('dialogue redirects attention without replaying the movement', () {
    const scene = {
      'scene_id': 'street',
      'camera': 'auto',
      'actors': {},
      'cast': ['5', '6', '7', '8'],
    };
    final plan = NovelStagePlan.parse(scene, '1', 'street')!;
    expect(plan.scale, 1);
    final first = plan.focus('5');
    expect(first.attentionFor('5'), 'player');
    expect(first.attentionFor('6'), '5');
    expect(first.attentionFor('unknown'), isNull);
    expect(plan.focus('unknown').speaker, isEmpty);
    final next = plan.focus('8');
    expect(next.attentionFor('5'), '8');
    expect(next.movementId, first.movementId);
    expect(
      next.cameraAnchor('8', {
        'scene_id': 'street',
        'player': {'x': .3, 'y': .5},
        'actors': [
          {'id': '8', 'x': .8, 'y': .5},
        ],
      }).dx,
      greaterThan(0),
    );
  });

  test(
    'verified ensemble targets survive ordered beats and reject self or missing targets',
    () {
      final frame = {
        ...raw,
        'cast': ['5', '6', '7', '8'],
        'actors': {'5': 'approach', '6': 'face', '7': 'withdraw', '8': 'away'},
        'targets': {'5': '8', '6': '5'},
      };
      final plan = NovelStagePlan.parse(
        {
          ...frame,
          'beats': [
            for (final n in [1, 2, 3, 4]) {...frame, 'when': '第$n步'},
          ],
        },
        '1',
        'street',
      )!;
      expect(plan.actors, hasLength(4));
      expect(plan.beats.last.$2.step, 4);
      expect(plan.beats.last.$2.focus('5').attentionFor('5'), '8');
      for (final target in ['5', 'ghost', 1]) {
        expect(
          NovelStagePlan.parse(
            {
              ...frame,
              'targets': {'5': target},
            },
            '1',
            'street',
          ),
          isNull,
        );
      }
    },
  );

  test('two actors can reserve distinct marks facing the same NPC', () {
    const target = Offset(7, 4);
    StageMovement approach(List<Offset> reserved) => StageMovement(
      '2',
      StageAction.approach,
      const Offset(1, 4),
      target,
      width: 12,
      height: 12,
      canStand: (_) => true,
      busy: false,
      occupied: reserved,
      target: '7',
    );
    final first = approach([]).path.last;
    final second = approach([first]);
    expect(second.target, '7');
    expect((second.path.last - first).distance, greaterThan(1));
    expect((second.path.last - target).distance, closeTo(1.35, .01));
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
