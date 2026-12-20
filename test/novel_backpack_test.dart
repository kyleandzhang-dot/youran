import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/dream_theme.dart';
import 'package:youran_ai/features/novel/novel_game_controller.dart';
import 'package:youran_ai/features/novel/novel_models.dart';
import 'package:youran_ai/features/novel/novel_sheets.dart';

class _Bag extends ChangeNotifier implements NovelGameController {
  @override
  NovelCharacter protagonist = const NovelCharacter(
    id: 'p',
    name: '林川',
    status: {
      'abilities': ['日语会话与读写', '行李打包与体力活'],
      'skills': [
        {'name': '野外观察', 'mastery': '熟练'},
      ],
    },
  );
  @override
  String protagonistCondition = '健康';
  @override
  NovelInventoryData inventory = NovelInventoryData.fromJson({
    'inventory': [
      {
        'id': 't',
        'name': '帆布外套',
        'type': 'armor',
        'quality': 3,
        'enhancement_level': 2,
      },
      {'id': 'r', 'name': '车站的旧钥匙', 'type': 'quest', 'quality': 2},
      {
        'id': 'a',
        'name': '护身符',
        'type': 'accessory',
        'equipped': true,
        'quality': 3,
      },
      {
        'id': 'h',
        'type': 'consumable',
        'effect_type': 'hp',
        'quantity': 3,
        'quality': 2,
      },
      {
        'id': 'b',
        'type': 'consumable',
        'effect_type': 'hp',
        'quantity': 4,
        'quality': 2,
      },
      {'id': 's', 'type': 'consumable', 'effect_type': 'sp', 'quantity': 2},
      {'id': 'j', 'type': 'gift', 'name': '花束', 'quantity': 5},
      {'id': 'f', 'type': 'fate_card', 'name': '命运卡'},
      {'id': 'x', 'type': 'enhance_stone', 'name': '玄石', 'quantity': 8},
      {'id': 'k', 'type': 'blind_box', 'name': '盲盒'},
      {'id': 'l', 'type': 'lucky_card', 'name': '幸运卡'},
      {'id': 'm', 'type': 'revert_card', 'name': '回溯卡'},
    ],
  });
  @override
  NovelScore get score => const NovelScore(total: 31);

  String? wearId;
  @override
  Future<void> refreshInventory({bool notify = true}) async {}
  @override
  Future<void> refreshCharacterStatus({bool notify = true}) async {}
  @override
  Future<void> setEquipped(NovelInventoryItem item, bool equipped) async {
    wearId = equipped ? item.id : null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

void main() {
  for (final size in [
    const Size(1320, 744),
    const Size(320, 640),
    const Size(812, 375),
    const Size(375, 810),
  ]) {
    testWidgets('Inventory categories, details and equipment at $size', (
      tester,
    ) async {
      final bag = _Bag();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      DreamTheme.day.value = size.width > 900 || size.width == 320;
      addTearDown(() {
        tester.view.resetDevicePixelRatio();
        tester.view.resetPhysicalSize();
        DreamTheme.day.value = false;
        bag.dispose();
      });
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f.first);
        await tester.pumpAndSettle();
        await tester.tap(f.first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: NovelInventoryTab(controller: bag)),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('全部'), findsOneWidget);
      expect(find.text('×7'), findsOneWidget);
      await tap(find.text('装备'));
      expect(find.text('×7'), findsNothing);
      await tap(find.text('帆布外套'));
      expect(find.text('基础效果'), findsOneWidget);
      await tap(find.byTooltip('关闭'));
      await tap(find.text('穿戴'));
      expect(bag.wearId, 't');
      await tap(find.text('道具'));
      expect(find.text('×7'), findsOneWidget);
      await tap(find.text('恢复药水 Lv.2'));
      expect(find.textContaining('持有 ×7'), findsOneWidget);
      await tap(find.byTooltip('关闭'));
      await tap(find.text('全部'));
      bag.inventory = const NovelInventoryData();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 400));
      await tester.pumpAndSettle();
      expect(find.text('暂无物品'), findsOneWidget);
      await tap(find.text('装备'));
      await tap(find.text('查看全部'));
      expect(find.text('暂无物品'), findsOneWidget);
    });
  }
}
