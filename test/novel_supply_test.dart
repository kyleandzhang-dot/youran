import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_models.dart';

void main() {
  test('food, drink, tools and materials remain physical items', () {
    for (final kind in ['food', 'drink', 'tool', 'material', 'energy_food']) {
      final item = NovelInventoryItem.fromJson({
        'type': 'quest',
        'world_kind': kind,
        'quantity': 1,
      });
      expect(item.canReference, isTrue);
      expect(item.supplyLabel, isNotEmpty);
    }
    final bar = NovelInventoryItem.fromJson({
      'type': 'quest',
      'world_kind': 'energy_food',
      'survival_effects': {'satiety': 10, 'stamina': 15},
    });
    expect(bar.supplyEffectText, '饱食 +10 · 体力 +15');
  });
  test('medical items retain their names and never stack with potions', () {
    final med = NovelInventoryItem.fromJson({
      'name': '急救包',
      'quantity': 1,
      'type': 'consumable',
      'world_kind': 'medical',
      'effect_type': 'hp',
    });
    final potion = NovelInventoryItem.fromJson({
      'type': 'consumable',
      'effect_type': 'hp',
    });
    expect(med.selfUseLabel, '用药');
    expect(med.inventoryDisplayName, '急救包');
    expect(med.potionEffect, 'hp');
    expect(novelInventoryDisplayItems([med, potion]), hasLength(2));
  });
}
