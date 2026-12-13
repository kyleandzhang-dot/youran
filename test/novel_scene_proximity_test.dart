import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_scene_proximity.dart';
void main() {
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
