import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_scene_walkability.dart';

void main() {
  test('Ground items and actors occlude each other according to foot depth', () {
    final actor={'kind':'player','depth':100.0};
    final item={'kind':'ground_item','depth':90.0};
    expect(novelSceneDepthOrder([actor,item]).map((e)=>e['kind']),['ground_item','player']);
    item['depth']=110.0;
    expect(novelSceneDepthOrder([actor,item]).map((e)=>e['kind']),['player','ground_item']);
    item['depth']=100.0;
    expect(novelSceneDepthOrder([item,actor]).map((e)=>e['kind']),['ground_item','player']);
  });
  const floor=<String,dynamic>{'mode':'side_scroll_backdrop','stage':{
    'design_width':1536,'design_height':864,
    'walk_band_left':0.0,'walk_band_right':1.0,'walk_band_top':.75,'walk_band_bottom':1.0,
  }};
  test('Visually close feet show pickup despite several compressed vertical grid cells', () {
    final distance=novelScenePickupDistance(const Offset(16,16),const Offset(16,19.2),floor,32,32);
    expect(distance,closeTo(21.6,.001));
    expect(distance,lessThan(novelScenePickupReach(floor,32)));
  });
  test('Far horizontal ground item remains outside reach', () {
    final distance=novelScenePickupDistance(const Offset(16,16),const Offset(21,16),floor,32,32);
    expect(distance,greaterThan(novelScenePickupReach(floor,32)));
  });
  test('Isometric scene measures its projected diamond instead of raw grid distance', () {
    final distance=novelScenePickupDistance(const Offset(1,1),const Offset(2,2),{},32,32);
    expect(distance,17);
    expect(distance,lessThan(novelScenePickupReach({},32)));
  });
}
