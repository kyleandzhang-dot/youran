import 'package:youran_ai/features/novel/novel_widgets.dart'
    show NovelBottomArchiveBar;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_sheets.dart';
import 'package:youran_ai/features/novel/novel_game_controller.dart';
import 'package:youran_ai/features/novel/novel_models.dart';

class InventoryController extends ChangeNotifier
    implements NovelGameController {
  @override
  NovelScore get score => const NovelScore(total: 31);
  bool failRefresh = false;
  bool equipped = false;
  @override
  Future<void> setEquipped(NovelInventoryItem item, bool value) async {
    equipped = value;
    notifyListeners();
  }

  @override
  NovelCharacter? get protagonist => null;
  @override
  String get protagonistName => '林远';
  @override
  String get protagonistCondition => '健康';
  @override
  NovelInventoryData get inventory => NovelInventoryData(
    consumables: [
      NovelInventoryItem.fromJson({
        'item_type': 'enhance_stone',
        'name': '玄石',
        'quantity': 9990,
      }),
      NovelInventoryItem.fromJson({
        'item_type': 'fate_card',
        'name': '命运石',
        'quantity': 2,
      }),
    ],
    protagonistState: const {'level': 8},
    currencyName: '日元',
    storyItems: [
      NovelInventoryItem.fromJson({
        'type': 'currency',
        'name': '日元',
        'quantity': 12345,
      }),
      NovelInventoryItem.fromJson({
        'id': 'water',
        'name': '矿泉水',
        'type': 'quest',
        'world_kind': 'drink',
        'quantity': 2,
      }),
      NovelInventoryItem.fromJson({
        'id': 'stone',
        'name': '玄石',
        'type': 'enhance_stone',
        'quantity': 1,
      }),
      NovelInventoryItem.fromJson({
        'id': 'coat',
        'name': '外套',
        'type': 'armor',
        'quantity': 1,
        'equipped': equipped,
      }),
      NovelInventoryItem.fromJson({
        'id': 'key',
        'name': '旧钥匙',
        'type': 'quest',
        'quantity': 1,
        'description': '公寓的备用钥匙',
      }),
    ],
  );
  @override
  Future<void> refreshInventory({bool notify = true}) async {
    if (failRefresh) throw Exception("offline");
  }

  @override
  Future<void> refreshCharacterStatus({bool notify = true}) async {}
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Untrained extends InventoryController {
  @override
  NovelCharacter get protagonist => const NovelCharacter(
    id: 'new',
    name: '陆昭',
    status: {
      'abilities': ['辨草', '采药'],
    },
  );

  @override
  NovelInventoryData get inventory => NovelInventoryData();
}

class _FullBackpack extends InventoryController {
  @override
  NovelInventoryData get inventory => NovelInventoryData(
    storyItems: List.generate(
      30,
      (i) => NovelInventoryItem.fromJson({
        'id': 'key-$i',
        'type': 'quest',
        'name': '钥匙${i.toString().padLeft(2, '0')}',
        'quantity': 1,
      }),
    ),
  );
}

class _DecoratedInventory extends InventoryController {
  @override
  NovelCharacter get protagonist => const NovelCharacter(
    id: 'hero',
    name: '林远\u{1F1E8}\u{1F1F3}',
    status: {
      'level': '斗之气三段（刚完成突破）',
      'identity': '在山里采药的年轻人',
      'skills': [
        {'name': '\u2694\uFE0F剑术', 'description': '熟练度 7\u{1F44D}\u{1F3FD}'},
      ],
      'abilities': ['夜视\u{1F441}\uFE0F'],
    },
  );
  @override
  NovelInventoryData get inventory => NovelInventoryData(
    storyItems: [
      NovelInventoryItem.fromJson({
        'id': 'test',
        'type': 'quest',
        'name': '\u{1F469}\u200D\u{1F4BB}旧钥匙',
        'description': '1\uFE0F\u20E3公寓 103',
      }),
      NovelInventoryItem.fromJson({
        'id': 'other',
        'type': 'quest',
        'name': '\u{1F511}',
      }),
    ],
  );
}

void main() {
  testWidgets('背包无需地图位置就能打开饮用操作', (tester) async {
    final controller = InventoryController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: NovelInventoryTab(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('矿泉水').first);
    await tester.pumpAndSettle();
    expect(find.text('饮用 ×1').hitTestable(), findsOneWidget);
  });

  testWidgets('No placeholder realm or skill section for an untrained player', (
    tester,
  ) async {
    final controller = _Untrained();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: NovelInventoryTab(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('陆昭'), findsOneWidget);
    expect(find.text('技能'), findsNothing);
    expect(find.text('辨草'), findsNothing);
    expect(find.textContaining('Lv.1'), findsNothing);
  });

  testWidgets(
    'Inventory strips emoji clusters without losing ordinary digits',
    (tester) async {
      final controller = _DecoratedInventory();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: NovelInventoryTab(controller: controller)),
        ),
      );
      await tester.pumpAndSettle();
      for (final label in ['林远', '剑术', '斗之气三段', '旧钥匙', '未命名物品']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text('夜视'), findsNothing);
      expect(find.textContaining('采药'), findsNothing);
      expect(find.text('熟练度 7'), findsNothing);
      await tester.ensureVisible(find.text('剑术'));
      await tester.tap(find.text('剑术'));
      await tester.pumpAndSettle();
      expect(find.text('熟练度 7'), findsOneWidget);
      await tester.tap(find.text('剑术'));
      await tester.pumpAndSettle();
      expect(find.text('熟练度 7'), findsNothing);
      await tester.tap(find.text('旧钥匙'));
      await tester.pumpAndSettle();
      expect(find.text('公寓 103'), findsOneWidget);
    },
  );

  testWidgets('Last row scrolls above the floating filters', (tester) async {
    tester.view.physicalSize = const Size(740, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = _FullBackpack();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              NovelInventoryTab(controller: controller),
              Align(
                alignment: Alignment.centerRight,
                child: NovelBottomArchiveBar(
                  selectedIndex: 3,
                  onSelected: (_) {},
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('31'), findsOneWidget);
    final dock = find.byKey(const ValueKey('inventory-filter-全部'));
    final initial = tester.getCenter(dock);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1200));
    await tester.pumpAndSettle();
    expect(tester.getCenter(dock), initial);
    expect(
      tester.getBottomLeft(find.text('钥匙29')).dy,
      lessThan(tester.getTopLeft(dock).dy),
    );
    await tester.tap(find.byKey(const ValueKey('inventory-filter-装备')));
    await tester.pumpAndSettle();
    expect(find.text('暂无装备'), findsOneWidget);
    expect(find.byIcon(Icons.inventory_2_outlined), findsNothing);
  });
  for (final size in [
    const Size(800, 600),
    const Size(393, 852),
    const Size(740, 360),
  ])
    testWidgets(
      'Inventory filters, details, refresh and return stay visible at $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final c = InventoryController();
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: NovelInventoryTab(controller: c)),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('旧钥匙'), findsWidgets);
        expect(find.text('日元：12345'), findsOneWidget);
        expect(find.textContaining('Lv.8'), findsOneWidget);
        expect(find.text('商城道具'), findsNothing);
        expect(find.text('命运石'), findsNothing);
        expect(find.text('玄石'), findsNothing);
        expect(find.text('3 种物品'), findsOneWidget);
        for (final tab in ['任务道具', '装备', '道具', '全部']) {
          final filter = find.byKey(ValueKey('inventory-filter-$tab'));
          expect(tester.getCenter(filter).dy, greaterThan(size.height - 80));
          await tester.tap(filter);
          await tester.pumpAndSettle();
          expect(
            find.text('矿泉水'),
            tab == '全部' || tab == '道具' ? findsOneWidget : findsNothing,
          );
          expect(
            find.text('旧钥匙'),
            tab == '全部' || tab == '任务道具' ? findsOneWidget : findsNothing,
          );
          expect(
            find.text('外套'),
            tab == '全部' || tab == '装备' ? findsOneWidget : findsNothing,
          );
        }
        await tester.tap(find.text('旧钥匙').first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('公寓的备用钥匙'), findsWidgets);
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.drag(find.byType(CustomScrollView), const Offset(0, 400));
        await tester.pumpAndSettle();
        expect(find.text('旧钥匙'), findsWidgets);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('外套').first);
        await tester.pumpAndSettle();
        expect(find.text('玄石 ×9990'), findsOneWidget);
        expect(
          find.widgetWithText(FilledButton, '强化').hitTestable(),
          findsOneWidget,
        );
        final wear = find.widgetWithText(FilledButton, '穿戴');
        await tester.tap(wear);
        await tester.pumpAndSettle();
        expect(c.equipped, isTrue);
        expect(tester.takeException(), isNull);
        expect(find.text('旧钥匙'), findsWidgets);
        expect(find.byTooltip('刷新背包'), findsNothing);
        c.failRefresh = true;
        await tester.drag(find.byType(CustomScrollView), const Offset(0, 400));
        await tester.pumpAndSettle();
        expect(find.text('背包暂时无法刷新，已保留现有物品'), findsOneWidget);
        expect(find.text('旧钥匙'), findsWidgets);
        expect(tester.takeException(), isNull);
        c.failRefresh = false;
        await tester.tap(find.text('重试'));
        await tester.pumpAndSettle();
        expect(find.text('重试'), findsNothing);
        await tester.pumpWidget(const SizedBox());
        c.dispose();
      },
    );
}
