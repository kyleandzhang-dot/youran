import "package:flutter/material.dart";
import "package:youran_ai/features/novel/novel_shop_view.dart";
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_backend.dart';
import 'package:youran_ai/features/novel/novel_bgm_service.dart';
import 'package:youran_ai/features/novel/novel_game_controller.dart';
import 'package:youran_ai/features/novel/novel_models.dart';
import 'package:youran_ai/features/novel/novel_settings_service.dart';
import 'package:youran_ai/features/novel/novel_socket_service.dart';

class _Backend implements NovelBackend {
  final response = Completer<JsonMap>();
  int calls = 0;
  JsonMap last = {};
  @override
  Future<JsonMap> sendSceneTalk(JsonMap request) {
    if (request["event"] == "shop_status") return response.future;
    if (request['event'] == 'shop_pay') {
      return Future.value({
        'name': '高桥优奈', 'currency': '日元', 'balance': 260,
        'paid': true, 'line': '您的矿泉水，请拿好。',
        'receipt': {'name': '矿泉水', 'count': 2, 'total': 240},
      });
    }
    calls++;
    last = request;
    return response.future;
  }

  @override
  Future<NovelInventoryData> fetchInventory(String sessionId) async =>
      const NovelInventoryData(
        storyItems: [
          NovelInventoryItem(
            id: '1',
            name: '水瓶',
            quantity: 3,
            itemType: 'quest',
          ),
        ],
      );
  @override
  Future<void> close() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Socket implements NovelSocketService {
  @override
  Future<void> dispose() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Bgm implements NovelBgmService {
  @override
  Future<void> dispose() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Settings extends ChangeNotifier implements NovelSettingsService {
  @override
  int get textSpeedCps => 36;
  @override
  String? get fontFamily => null;
  @override
  double get fontSize => 13;
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  testWidgets(
    'Fixed shop shows dialogue and explicit payment before deduction',
    (tester) async {
      tester.view.physicalSize = const Size(844, 390);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final backend = _Backend();
      final game = NovelGameController(
        scenarioId: '1',
        sessionId: '1',
        backend: backend,
        socket: _Socket(),
        bgm: _Bgm(),
        settings: _Settings(),
      );
      backend.response.complete({
        'currency': '日元',
        'balance': 500,
        'name': '高桥优奈',
        'line': '欢迎光临',
        'order': {'id': 'a', 'name': '矿泉水', 'total': 240, 'count': 2},
      });
      await tester.pumpWidget(
        MaterialApp(
          home: NovelShopView(game: game, onLeave: () {}, people: const []),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('剧情'), findsNothing);
      expect(find.byTooltip('引用物品'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('novel-illustrated-dialogue')),
        findsOneWidget,
      );
      expect(find.text('高桥优奈'), findsOneWidget);
      expect(find.text('欢迎光临', findRichText: true), findsOneWidget);
      expect(find.text('日元 500'), findsNothing);
      expect(find.text('离开'), findsNothing);
      expect(find.byIcon(Icons.arrow_back_ios_new_rounded), findsOneWidget);
      expect(find.byTooltip('查看商品'), findsNothing);
      expect(find.text('付款 · 240 日元'), findsNothing);
      await tester.enterText(find.byType(TextField), '我要两瓶矿泉水');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('我要两瓶矿泉水'), findsOneWidget);
      await tester.tap(find.text('付款 · 240 日元'));
      await tester.pumpAndSettle();
      expect(find.text('确认支付'), findsOneWidget);
      expect(backend.calls, 2);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(backend.calls, 2);
      tester.view.physicalSize = const Size(375, 812);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('引用物品'));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('日元')).dy,
        lessThan(tester.getTopLeft(find.text('水瓶')).dy),
      );
      expect(find.text('持有 500'), findsOneWidget);
      expect(find.text('引用日元'), findsNothing);
      await tester.tap(find.text('日元'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '123');
      await tester.pumpAndSettle();
      await tester.tap(find.text('继续'));
      await tester.pumpAndSettle();
      expect(find.text('123 日元'), findsOneWidget);
      expect(tester.testTextInput.isVisible, isFalse);
      await tester.tap(find.byTooltip('引用物品'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('水瓶'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      await tester.tap(find.text('继续'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(find.text('水瓶 × 2'), findsOneWidget);
      expect(tester.testTextInput.isVisible, isFalse);
      expect(backend.calls, 2);
      (await backend.response.future)['balance'] = 0;
      await tester.enterText(find.byType(TextField), '够吗');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(backend.last['event'], 'shop_chat');
      expect(backend.last['message'], '够吗 〔水瓶 × 2〕〔123 日元〕');
      expect(find.text('123 日元'), findsNothing);
      tester.view.viewInsets = const FakeViewPadding();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('引用物品'));
      await tester.pumpAndSettle();
      expect(find.text('日元'), findsNothing);
      expect(find.text('水瓶'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(844, 390);
      tester.view.viewInsets = const FakeViewPadding(bottom: 215);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      tester.view.viewInsets = const FakeViewPadding();
      await tester.pumpAndSettle();
      (await backend.response.future)['balance'] = 500;
      await tester.enterText(find.byType(TextField), '我要两瓶矿泉水');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      await tester.tap(find.text('付款 · 240 日元'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认支付'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pump();
      expect(find.textContaining('矿泉水 ×2'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('您的矿泉水，请拿好。', findRichText: true), findsOneWidget);
      expect(find.textContaining('获得物品'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      game.dispose();
    },
  );
}
