import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_models.dart';
void main() {
  test('Only owned task items can be referenced', () {
    for (final type in ['consumable','weapon','armor','gift','lucky_card','blind_box']) {
      expect(NovelInventoryItem.fromJson({'type':type,'quantity':2}).canReference, false, reason:type);
    }
    expect(NovelInventoryItem.fromJson({'type':'material','quantity':1}).canReference,true);
    expect(NovelInventoryItem.fromJson({'type':'quest','quantity':1}).canReference,true);
    expect(NovelInventoryItem.fromJson({'type':'quest','quantity':0}).canReference,false);
  });
  test('Exploration potions use distinct bundled images and stay ordinary items', () {
    for (final effect in ['hp','sp']) {
      final item=NovelInventoryItem.fromJson({'type':'consumable','effect_type':effect,'quality':3});
      expect(item.isQuestItem,false);expect(item.isStoreItem,false);
      expect(item.canReference,false);expect(File(item.potionAsset).existsSync(),true);
    }
  });
  test('Legacy task aliases and store resources are classified explicitly', () {
    for (final type in ['quest','quest_item','key_item','mission_item','story_item']) {
      expect(NovelInventoryItem.fromJson({'type':type}).isQuestItem,true);
    }
    for (final type in ['gift','blind_box','cat_eye_stone','enhance_stone']) {
      expect(NovelInventoryItem.fromJson({'type':type}).isStoreItem,true);
    }
  });
  test('Potions group by effect and level regardless of historical ID or name', () {
    NovelInventoryItem potion(String id, String effect, int level, int count) =>
        NovelInventoryItem.fromJson({'id':id, 'name':'旧药名$id', 'type':'consumable',
          'effect_type':effect, 'quality':level, 'quantity':count});
    final originals=[potion('a','hp',3,2), potion('b','hp',3,4),
      potion('c','hp',2,1), potion('d','sp',3,5), potion('empty','hp',3,0)];
    final grouped=novelInventoryDisplayItems(originals);
    expect(grouped.length,3);
    expect(grouped[0].inventoryDisplayName,'恢复药水 Lv.3');
    expect(grouped[0].quantity,6);
    expect(grouped[0].raw['quantity'],6);
    expect(grouped[1].inventoryDisplayName,'恢复药水 Lv.2');
    expect(grouped[2].inventoryDisplayName,'精力药水 Lv.3');
    // Rendering must never rewrite identities/counts used for consumption.
    expect(originals[0].id,'a');expect(originals[0].quantity,2);
    expect(originals[0].raw['quantity'],2);expect(originals[1].quantity,4);
  });
  test('Equipment and task items never merge by name or quality', () {
    final originals=[
      NovelInventoryItem.fromJson({'id':'q1','type':'quest','name':'信物','quality':3}),
      NovelInventoryItem.fromJson({'id':'q2','type':'quest','name':'信物','quality':3}),
      NovelInventoryItem.fromJson({'id':'w1','type':'weapon','name':'长剑','quality':3}),
      NovelInventoryItem.fromJson({'id':'w2','type':'weapon','name':'长剑','quality':3})];
    final grouped=novelInventoryDisplayItems(originals);
    expect(grouped.length,4);expect(grouped[0].name,'信物');
  });

}
