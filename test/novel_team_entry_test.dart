import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_display_mode.dart';
import 'package:youran_ai/features/novel/novel_game_controller.dart';
import 'package:youran_ai/features/novel/novel_models.dart';
import 'package:youran_ai/features/novel/novel_sheets.dart';

class _Roster extends ChangeNotifier implements NovelGameController {
  @override
  Future<Map<String, dynamic>> fetchNovelCharacterChatHistory(
    String characterInstanceId, {
    int offset = 0,
    int limit = 30,
  }) async => {'messages': []};

  final response = Completer<bool>();
  bool owned = false;
  @override
  bool hasLoadedNovelCharacterRoster = false;
  @override
  int get novelCharacterFlowers => 0;
  @override
  NovelScenario get scenario => const NovelScenario(
    id: 'test',
    title: '测试',
    characters: {
      'player': NovelCharacter(id: 'player', name: '主角', isMain: true),
      'npc': NovelCharacter(id: 'npc', name: '林雨'),
    },
  );
  @override
  Future<void> refreshNovelCharacterRoster({bool notify = true}) async {
    owned = await response.future;
    hasLoadedNovelCharacterRoster = true;
    if (notify) notifyListeners();
  }

  @override
  Future<void> refreshCharacterStatus({bool notify = true}) async {}
  @override
  Map<String, dynamic> novelCharacterRosterEntry(String id) => {'owned': owned};
  @override
  bool isNovelCompanionDeployed(String id) => false;
  @override
  List<Map<String, dynamic>> novelCompanionSkills(String id) => [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final size in [
    const Size(320, 640),
    const Size(844, 390),
    const Size(1240, 740),
  ]) {
    testWidgets('Team keeps controls clear of the navigation at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final previous = novelDisplayMode.mode;
      novelDisplayMode.setDesktopMode(size.width > 1000);
      addTearDown(() => novelDisplayMode.setMode(previous));
      final c = _Roster()..response.complete(true);
      addTearDown(c.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: NovelTeamTab(controller: c)),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getTopLeft(find.text('角色')).dx, greaterThanOrEqualTo(16));
      final input = tester.getRect(find.byType(TextField));
      expect(input.right, lessThan(size.width - 48));
      expect(input.bottom, lessThan(size.height));
      expect(find.text('协同出战').hitTestable(), findsOneWidget);
      for (final tab in ['图鉴', '结缘', '角色']) {
        await tester.tap(find.text(tab));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('寻访角色'), tab == '结缘' ? findsOneWidget : findsNothing);
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  for (final owned in [false, true]) {
    testWidgets('Team opens after roster loads, companion owned = $owned', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(740, 360);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final c = _Roster();
      addTearDown(c.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: NovelTeamTab(controller: c)),
        ),
      );
      final summon = find.text('寻访角色');
      expect(summon, findsNothing);
      c.response.complete(owned);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      if (owned) {
        expect(summon, findsNothing);
        expect(find.text('林雨'), findsWidgets);
      } else {
        expect(summon, findsOneWidget);
        await tester.tap(find.text('角色'));
        await tester.pump();
        c.notifyListeners();
        await tester.pump();
        expect(find.text('还没有结缘角色'), findsOneWidget);
        expect(find.byIcon(Icons.arrow_forward), findsNothing);
        expect(summon, findsNothing);
      }
      await tester.pumpWidget(const SizedBox());
    });
  }
}
