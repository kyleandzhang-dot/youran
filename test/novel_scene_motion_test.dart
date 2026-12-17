import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_scene_motion.dart';
import 'package:youran_ai/features/novel/novel_models.dart';

void main() {
  test('sync only live followers in this scene', () {
    final snapshot = {
      'scene_id': 'street', 'captured_at_ms': 5000,
      'actors': [
        {'id': 5, 'x': .61, 'y': .32, 'name': '小林'},
        {'id': 6, 'x': .21, 'y': .32},
        {'id': 7, 'x': double.nan, 'y': .32},
      ],
    };
    final status = {
      '5': {'follow_id': 'player'},
      '6': {'waiting': true},
      '7': {'follow_id': 'player'},
    };
    expect(novelCompanionSnapshot(snapshot, 'shop', status), isNull);
    expect(novelCompanionSnapshot(snapshot, 'street', status)?['actors'], [
      {'id': '5', 'x': .61, 'y': .32, 'follow_id': 'player'},
    ]);
  });

  test('companions occupy opposite sides behind the leader', () {
    const leader = Offset(6,6), forward=Offset(1,0);
    final left=novelFollowSlot(leader,forward,0);
    final right=novelFollowSlot(leader,forward,1);
    expect(left.dx,lessThan(6));
    expect(left.dy,greaterThan(6));
    expect(right.dy,lessThan(6));
    expect(novelFollowSlot(leader,forward,2).dx,lessThan(left.dx));
  });
  test('Open diagonal route uses one straight segment instead of alternating stairs', () {
    final path=novelSceneFindPath(const Offset(1,1),const Offset(8,8),
      width:10,height:10,canStand:(p)=>p.dx>=0&&p.dy>=0&&p.dx<=10&&p.dy<=10);
    expect(path,[const Offset(8,8)]);
  });
  bool inside(Offset p) =>
      p.dx >= .25 && p.dy >= .25 && p.dx <= 9.75 && p.dy <= 9.75;
  test('NPC routes around a solid wall through the actual opening', () {
    bool free(Offset p) => inside(p) && !(p.dx >= 4 && p.dx <= 6 && p.dy < 7);
    final path = novelSceneFindPath(
      const Offset(2, 2),
      const Offset(8, 2),
      width: 10,
      height: 10,
      canStand: free,
    );
    expect(path, isNotEmpty);
    expect(path.last, const Offset(8, 2));
    expect(path.any((p) => p.dy >= 7), isTrue);
    var previous = const Offset(2, 2);
    for (final next in path) {
      for (var i = 0; i <= 20; i++) {
        expect(free(Offset.lerp(previous, next, i / 20)!), isTrue);
      }
      previous = next;
    }
  });
  test('Unreachable destination never teleports or crosses the wall', () {
    bool free(Offset p) => inside(p) && !(p.dx >= 4 && p.dx <= 6);
    expect(
      novelSceneFindPath(
        const Offset(2, 2),
        const Offset(8, 2),
        width: 10,
        height: 10,
        canStand: free,
      ),
      isEmpty,
    );
  });
  test('Arrival and invalid destination do not restart walking', () {
    expect(
      novelSceneFindPath(
        const Offset(2, 2),
        const Offset(2, 2),
        width: 10,
        height: 10,
        canStand: inside,
      ),
      isEmpty,
    );
    expect(
      novelSceneFindPath(
        const Offset(2, 2),
        const Offset(-1, 2),
        width: 10,
        height: 10,
        canStand: inside,
      ),
      isEmpty,
    );
  });
  test(
    'Chat request carries a position snapshot without embedding it into prose',
    () {
      final request = NovelSendRequest(
        prompt: '苏晚，过来一下',
        sessionId: '1',
        scenarioId: '1',
        sceneSpatialSnapshot: {
          'scene_id': 'cove',
          'player': {'x': .4, 'y': .5},
        },
      ).toJson();
      expect(request['scene_spatial_snapshot']['player']['x'], .4);
      expect(request['message'], '苏晚，过来一下');
      expect(
        const NovelSendRequest(
          prompt: '你好',
          sessionId: '1',
          scenarioId: '1',
        ).toJson().containsKey('scene_spatial_snapshot'),
        isFalse,
      );
    },
  );
}
