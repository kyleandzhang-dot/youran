import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_scene_proximity.dart';
void main() {
  test('nearby outline reaches farther ahead and clips at walls and ground edges', () {
    const player = Offset(.5,.5);
    const east = Offset(1,0);
    for(final width in [230.4,460.8]) {
      const body=8.9*1.05;
      final scale=novelHearingScale(width,230.4,body);
      final ring = novelHearingOutline(player,east,scale,[]);
      expect((ring.first.dx-.5)*width,closeTo(5.32875*body,1e-8));
      expect((.5-ring[64].dx)*width,closeTo(1.65375*body,1e-8));
      expect((ring[32].dy-.5)*230.4,closeTo(3.12375*body,1e-8));
      final diagonal = novelHearingOutline(player,Offset.fromDirection(.7853981633974483),scale,[]);
      expect((diagonal[16].dx-.5)*width,closeTo(5.32875*body*.70710678,1e-6));
    }
    const scale=Offset(10,8);
    final wall=novelHearingOutline(player,east,scale,[const Rect.fromLTWH(.59,.4,.01,.2)]);
    expect(wall.first.dx,closeTo(.59,1e-8));
    expect(novelHearingOutline(const Offset(.5,.05),const Offset(0,-1),scale,[])[96].dy,closeTo(0,1e-8));
  });
  test('Item approach skips the private or action choice buttons', () {
    expect(novelSceneShowActorActions({'status':'arrived','target_id':'2'}),isTrue);
    expect(novelSceneShowActorActions({'status':'arrived','target_id':'2','item_mode':true}),isFalse);
    expect(novelSceneShowActorActions({'status':'selected','target_id':'2','item_mode':true}),isFalse);
  });
  Map<String,dynamic> snapshot(double x) => {'player':{'x':.5,'y':.5},
    'actors':[{'id':'1','x':x,'y':.5}]};
  test('Private target appears only after approaching and leaves when out of range', () {
    expect(novelCanPrivateTalk(snapshot(.8),'1'),false);
    expect(novelCanPrivateTalk(snapshot(.55),'1'),true);
    expect(novelCanPrivateTalk(snapshot(.7),'1'),false);
  });
  test('Private distance is capped in character heights on large maps', () {
    final s=snapshot(.57);
    s['player']=<String,dynamic>{...s['player'],'voice':[20,10,1,0]};
    expect(novelCanPrivateTalk(s,'1'),false);
    s['actors'][0]['x']=.56;
    expect(novelCanPrivateTalk(s,'1'),true);
  });
  test('Missing target and different room cancel private targeting', () {
    expect(novelCanPrivateTalk(snapshot(.55),'missing'),false);
    final s=snapshot(.55);(s['actors'] as List).first['room_id']='other';
    expect(novelCanPrivateTalk(s,'1'),false);
  });
  test('Distance alone never permits talking through a solid obstacle', () {
    final s=snapshot(.56)..['sound_blockers']=[{'x':.52,'y':.49,'w':.01,'h':.02}];
    expect(novelCanPrivateTalk(s,'1'),false);
  });
}
