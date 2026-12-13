import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_models.dart';

void main() {
  test('potions always retain existing icons even with stale model metadata', () {
    for (final effect in ['hp','sp']) {
      final item=NovelInventoryItem.fromJson({'type':'consumable','effect_type':effect,
        'quality':3,'quantity':2,'visual_model_spec':{'version':'item-mesh-v1','parts':[]}});
      expect(item.hasGeneratedModel,isFalse);
      expect(item.visualAsset,effect=='hp'?'assets/images/health_potion.png':'assets/images/energy_potion.png');
      expect(item.quantity,2);
      expect(item.potionLevel,3);
    }
  });

  test(
    'persisted LLM model overrides prototype and survives ground serialization',
    () {
      final raw = <String, dynamic>{
        'id': 'generated-1',
        'name': '残破竹简签',
        'type': 'quest',
        'quantity': 1,
        'visual_model_spec': {
          'version': 'item-mesh-v1',
          'parts': [
            {'shape': 'box'},
          ],
        },
        'image_url': 'https://image.jmsht.one/item-models/test.png',
      };
      final item = NovelInventoryItem.fromJson(
        jsonDecode(jsonEncode(raw)) as Map<String, dynamic>,
      );
      expect(item.hasGeneratedModel, isTrue);
      expect(item.visualAsset, startsWith('item-model:'));
      expect(item.visualAsset, isNot(contains('https://')));
      expect(item.canReference, isTrue);
    },
  );

  test(
    'model identity survives inventory to ground serialization without changing item',
    () {
      final raw = <String, dynamic>{
        'id': 'bamboo-1',
        'name': '残破竹筒',
        'type': 'quest',
        'quantity': 2,
      };
      final bag = NovelInventoryItem.fromJson(raw);
      final ground = NovelInventoryItem.fromJson(
        jsonDecode(jsonEncode(bag.raw)) as Map<String, dynamic>,
      );
      expect(ground.visualAsset, bag.visualAsset);
      expect(ground.proceduralModelKey, 'broken_bamboo_tube');
      expect(ground.id, 'bamboo-1');
      expect(ground.quantity, 2);
      expect(ground.canReference, isTrue);
      expect(File(ground.visualAsset).existsSync(), isTrue);
    },
  );
  test(
    'current bamboo slip keeps a distinct matching model; other items unaffected',
    () {
      final slip = NovelInventoryItem.fromJson({'name': '残破竹简签'});
      expect(slip.proceduralModelKey, 'broken_bamboo_slip');
      expect(File(slip.visualAsset).existsSync(), isTrue);
      expect(
        NovelInventoryItem.fromJson({'name': '竹林地图'}).proceduralModelKey,
        isEmpty,
      );
      expect(
        NovelInventoryItem.fromJson({
          'name': '石头',
          'image_url': 'https://example.com/stone.webp',
        }).visualAsset,
        'https://example.com/stone.webp',
      );
    },
  );
}
