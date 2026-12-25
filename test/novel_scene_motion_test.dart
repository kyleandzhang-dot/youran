import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_scene_motion.dart';
import 'package:youran_ai/features/novel/novel_models.dart';

void main() {
  test('agenda and inventory checks stay off nameplates', () {
    expect(novelNpcWorkBadge({'activity':'清点药草'}),isNull);
    expect(novelNpcWorkBadge({'scene_activity':'清点随身物品'}),isNull);
    String? badge(String status,String name) =>
        novelNpcWorkBadge({'task':{'status':status,'name':name}});
    expect(badge('working','清点药材'),isNull);
    expect(badge('paused','砍树'),isNull);
    expect(badge('working','砍树'),'砍树中');
  });
  test('same destination reserves separate reachable slots within receipt bounds', () {
    const goal = Offset(16,16);
    final taken = <Offset>[];
    for(var i=0;i<5;i++){
      final slots=npcStandingSlots(goal,width:32,height:32,occupied:taken,canStand:(_)=>true);
      final slot=slots.first;
      expect(taken.every((p)=>(p-slot).distance>=1.55),isTrue);
      expect((slot-goal).distance/32,lessThan(.06));
      taken.add(slot);
    }
  });
  test('routing accepts a reachable alternative but will not cross a wall',(){
    bool free(Offset p)=>p.dx<4||p.dx>5;
    final path=novelSceneFindPath(const Offset(1,1),const Offset(6,1),
        alternatives:const [Offset(3,1)],width:8,height:8,canStand:free);
    expect(path.last,const Offset(3,1));
    expect(npcStandingSlots(const Offset(5.1,2),width:32,height:32,occupied:[],
        canStand:free).every((p)=>p.dx>5),isTrue);
  });
  test('companions ignore little turns, stagger starts and stop with space', () {
    final pace = NovelFollowPace();
    expect(pace.ready(2.6, 0, false, 1), isFalse);
    expect(pace.ready(3, 0, false, .2), isFalse);
    expect(pace.ready(3, 0, false, .14), isTrue);
    expect(NovelFollowPace().ready(3, 1, false, .34), isFalse);
    expect(pace.ready(2.5, 0, true, .01), isTrue);
    expect(pace.ready(1.8, 0, true, .01), isFalse);
    expect(pace.ready(1.9, 0, false, 1), isFalse);
  });

  test('follow speed eases in, slows nearby and caps long chases', () {
    final pace = NovelFollowPace();
    final first = pace.advance(10, 0, 320, 160, .016);
    expect(first, inExclusiveRange(0, 20));
    final far = pace.advance(10, 0, 320, 160, 2);
    expect(far, inInclusiveRange(180, 184));
    final near = pace.advance(2, 0, 80, 160, 1);
    expect(near, lessThan(40));
    pace.reset();
    expect(pace.speed, 0);
  });

  test('contact spans keep their exact shore and obstacle edges', () {
    final rows = List.generate(768, (y) => y < 500 ? [50, 400, 600, 900] : <int>[]);
    final mask = BeachWalkMask.parse({
      'width': 1536, 'painted_ground': true, 'baseline': 526,
      'walk_mask': {'version': 2, 'width': 1536, 'height': 768,
        'contact': true, 'spans': rows},
    })!;
    expect(mask.spans, rows);
    expect(mask.allows(const Offset(399, 499), 1536, 768), isTrue);
    expect(mask.allows(const Offset(400, 499), 1536, 768), isFalse);
    expect(mask.allows(const Offset(399, 500), 1536, 768), isFalse);
  });

  test('legacy landmarks follow visible objects without matching on their names', () {
    const regions = [
      {'motion': 'water', 'box': [400, 410, 600, 730]},
      {'name': '绳索', 'box': [488, 475, 565, 615]},
      {'name': '充气船', 'box': [408, 455, 590, 585]},
    ];
    expect(landmarkFootprint(.498, regions)?.bottom, .585);
    expect(landmarkFootprint(.81, regions), isNull);
  });
  test('taps can hit the closest landmark artwork above its foot', () {
    const points = [Offset(10, 20), Offset(14, 20)];
    Offset? near(double x,double y) => landmarkAtTap(
        Offset(x,y), points, (p) => p, fullFrame: true);
    expect(near(11.8,20), points.first);
    expect(near(12.2,20), points.last);
    expect(near(10,15), points.first);
    expect(near(10,25), isNull);
    expect(near(5,20), isNull);
  });
  test('full-frame beach retains each pixel up to the water edge', () {
    final rows = List.generate(768, (i) => i == 400 ? [0,720,820,1536] : [0,1536]);
    final mask = BeachWalkMask.parse({'width':1536,'painted_ground':true,'baseline':526,
      'walk_mask':{'version':2, 'width':1536, 'height':768, 'spans':rows}})!;
    expect(mask.allows(const Offset(1535.5,767.5),1536,768),isTrue);
    expect(mask.allows(const Offset(800,400),1536,768),isFalse);
    expect(mask.allows(const Offset(820,400),1536,768),isTrue);
    expect(mask.allows(mask.nearest(const Offset(800,400),1536,768),1536,768),isTrue);
  });
  test('shore mask routes around a prop and excludes water', () {
    final rows = List.generate(112, (j) => j >= 60
        ? '0' * 248
        : j < 49 ? '1' * 100 + '0' * 48 + '1' * 100 : '1' * 248);
    final street = {'width':1536,'painted_ground':true,'baseline':526,
      'walk_mask':{'version':1,'rows':rows}};
    final mask = BeachWalkMask.parse(street)!;
    bool canStand(Offset p) => mask.allows(p,32,32);
    expect(canStand(const Offset(16,9)),isFalse);
    expect(canStand(const Offset(16,16)),isTrue);
    expect(canStand(const Offset(16,20)),isFalse);
    expect(canStand(mask.nearest(const Offset(16,20),32,32)),isTrue);
    final route = novelSceneFindPath(const Offset(10,10),const Offset(23,10),
        width:32,height:32,canStand:canStand);
    expect(route, isNotEmpty);
    expect(route.every(canStand), isTrue);
    expect(BeachWalkMask.parse({...street, 'segments':[{}]}),isNull);
  });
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
