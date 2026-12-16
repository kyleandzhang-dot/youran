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

void main() {
  for (final size in [const Size(800, 600), const Size(393, 852)])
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
          await tester.tap(find.text(tab).first);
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
        await tester.tap(find.byTooltip('刷新背包'));
        await tester.pumpAndSettle();
        expect(find.text('旧钥匙'), findsWidgets);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('外套').first);
        await tester.pumpAndSettle();
        final wear = find.widgetWithText(FilledButton, '穿戴');
        await tester.tap(wear);
        await tester.pumpAndSettle();
        expect(c.equipped, isTrue);
        expect(tester.takeException(), isNull);
        expect(find.text('旧钥匙'), findsWidgets);
        c.failRefresh = true;
        await tester.tap(find.byTooltip('刷新背包'));
        await tester.pumpAndSettle();
        expect(find.text('背包暂时无法刷新，已保留现有物品'), findsOneWidget);
        expect(find.text('旧钥匙'), findsWidgets);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        c.dispose();
      },
    );
}
