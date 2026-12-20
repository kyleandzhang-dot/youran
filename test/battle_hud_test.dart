import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_battle_page.dart';
import '../tool/duel_preview.dart';

class _MissRolls implements math.Random {
  @override
  int nextInt(int max) => 0;
  @override
  double nextDouble() => .5;
  @override
  bool nextBool() => false;
}

class _AssistRolls extends _MissRolls {
  _AssistRolls(this.percentile);
  final int percentile;
  @override
  int nextInt(int max) => max == 100 ? percentile : 0;
}

void main() {
  for (final size in [
    const Size(1280, 720),
    const Size(390, 844),
    const Size(844, 390),
  ]) {
    testWidgets('battle interface $size', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final output = Platform.environment['HUD_OUTPUT'];
      final key = GlobalKey();
      final page = (duelPreview() as MaterialApp).home! as YoranBattlePage;
      if (output != null) {
        await tester.runAsync(() async {
          final icons = FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
          await icons.load();
          for (final font in ['MiSans', 'WenJinMinchoP0']) {
            final loader = FontLoader(font == 'MiSans' ? 'NovelMiSans' : font);
            loader.addFont(rootBundle.load('assets/fonts/$font-Regular.ttf'));
            await loader.load();
          }
        });
      }
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(fontFamily: 'NovelMiSans'),
            home: YoranBattlePage(
              random: _MissRolls(),
              playerName: '沈清霜',
              enemyName: '玄甲将',
              playerPortrait: 'assets/images/novel/duel_sword.png',
              enemyPortrait: 'assets/images/novel/duel_mask.png',
              sceneBackground: 'assets/images/novel/duel_court.png',
              skills: page.skills,
              companions: page.companions,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 300));
      if (output != null) {
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 950));
        });
        await tester.pump(const Duration(milliseconds: 100));
      }
      Future<void> capture(String state) async {
        if (output == null) return;
        await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final img = await boundary.toImage();
          final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
          File(
            '$output/$state-${size.width.toInt()}.png',
          ).writeAsBytesSync(bytes!.buffer.asUint8List());
          img.dispose();
        });
      }

      await capture('bottom');
      if (size.width > size.height) {
        await tester.tap(find.byTooltip('羽衣 · 剩余1个限定技'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        final assist = find.text('天羽屠龙舞');
        final drag = await tester.startGesture(tester.getCenter(assist));
        await drag.moveBy(const Offset(0, -22));
        await tester.pump();
        await drag.moveBy(const Offset(0, -6));
        await tester.pump(const Duration(milliseconds: 200));
        await drag.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));
        expect(find.byTooltip('羽衣 · 剩余1个限定技'), findsOneWidget);
        await capture('assist');
        await tester.tap(find.text('行动'));
        await tester.pump();
      }
      await tester.tap(find.text('逃跑'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      final panel = find.byKey(const ValueKey('battle-escape-panel'));
      expect(
        tester.getSize(panel).width,
        lessThanOrEqualTo(size.height < 480 ? 296 : 324),
      );
      expect(find.text('成功率  55%'), findsOneWidget);
      await capture('escape');
      await tester.tap(find.text('继续战斗'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(panel, findsNothing);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('battle-round'))).data,
        '01',
      );
      expect(find.byKey(const ValueKey('battle-enemy-target')), findsOneWidget);

      if (size.width > size.height) {
        final card = find.text('无想一刀');
        final start = tester.getCenter(card);
        final drag = await tester.startGesture(start);
        await drag.moveBy(const Offset(0, -21));
        await tester.pump();
        await drag.moveBy(const Offset(4, -7));
        await tester.pump(const Duration(milliseconds: 170));
        expect(find.text('继续上滑'), findsOneWidget);
        await capture('drag-start');
        await drag.moveBy(const Offset(0, -55));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 160));
        expect(find.text('松手释放'), findsOneWidget);
        await capture('drag-ready');
        await drag.moveBy(const Offset(0, 55));
        await tester.pump();
        expect(find.text('继续上滑'), findsOneWidget);
        final raised = tester.getCenter(card);
        expect(raised.dy, lessThan(start.dy - 20));
        expect(raised.dx, closeTo(start.dx + 4, 4));
        await drag.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 75));
        final returning = tester.getCenter(card);
        expect(returning.dy, greaterThan(raised.dy));
        expect(returning.dy, lessThan(start.dy));
        await tester.pump(const Duration(milliseconds: 420));
        expect(tester.getCenter(card), start);
        expect(find.byKey(const ValueKey('battle-shot-camera')), findsNothing);
      }
      expect(find.byKey(const ValueKey('battle-primary-action')), findsNothing);
      expect(find.textContaining('意图'), findsOneWidget);
      if (size.width == 390) {
        await tester.tap(find.byTooltip('切换技能'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        final selected = find.descendant(
          of: find.byKey(const ValueKey('card_无想一刀')),
          matching: find.text('无想一刀'),
        );
        expect(tester.getCenter(selected).dx, closeTo(size.width / 2, 1));
        expect(find.text('施放'), findsOneWidget);
      } else {
        final card = find.text('破空寒冰砍');
        final firstCard = find.text('普通攻击');
        final before = tester.getCenter(firstCard);
        await tester.tapAt(tester.getCenter(card));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 420));
        expect(find.text('施放'), findsOneWidget);
        expect(find.text('蓄力突进，挥出寒冰斩击。'), findsOneWidget);
        expect(tester.getCenter(firstCard), before);
      }
      await capture('chosen');
      await tester.tap(find.byTooltip('战斗记录'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('战斗记录'), findsOneWidget);
      Navigator.of(tester.element(find.text('战斗记录'))).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      await tester.tap(find.byKey(const ValueKey('battle-primary-action')));
      await tester.pump();
      final backdrop = find.byKey(const ValueKey('battle-skill-backdrop'));
      bool enemyMiss = false, playerMiss = false;
      for (var i = 0; i < 180; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (i == 12) {
          expect(tester.getRect(backdrop), Offset.zero & size);
          expect(tester.widget<ColoredBox>(backdrop).color.a, greaterThan(.05));
        }
        final miss = find.text('MISS');
        if (miss.evaluate().isNotEmpty) {
          if (tester.getCenter(miss).dx > size.width / 2) {
            if (!enemyMiss) await capture('miss');
            enemyMiss = true;
          } else {
            playerMiss = true;
          }
        }
        if (playerMiss && miss.evaluate().isEmpty) break;
      }
      expect(enemyMiss, isTrue);
      expect(playerMiss, isTrue);
      expect(find.text('MISS'), findsNothing);
      expect(backdrop, findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });
  }

  testWidgets('upward card drag casts once and releases the hand', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(duelPreview());
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 240));
    final card = find.text('无想一刀');
    final gesture = await tester.startGesture(tester.getCenter(card));
    await gesture.moveBy(const Offset(0, -25));
    await tester.pump();
    await gesture.moveBy(const Offset(16, -60));
    await tester.pump(const Duration(milliseconds: 170));
    expect(find.text('松手释放'), findsOneWidget);
    await gesture.up();
    await tester.pump();
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(const ValueKey('battle-shot-camera')), findsOneWidget);
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      if (find
          .byKey(const ValueKey('battle-enemy-target'))
          .evaluate()
          .isNotEmpty)
        break;
    }
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('battle-round'))).data,
      '02',
    );
    expect(find.byKey(const ValueKey('battle-enemy-target')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });

  for (final (roll, damage) in [(15, 55), (20, 35)]) {
    testWidgets(
      'assist uses full equipment at roll $roll and returns control',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(844, 390));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final demo = (duelPreview() as MaterialApp).home! as YoranBattlePage;
        await tester.pumpWidget(
          MaterialApp(
            home: YoranBattlePage(
              random: _AssistRolls(roll),
              equipment: demo.equipment,
              companions: demo.companions,
              skills: demo.skills,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
        await tester.pump(const Duration(milliseconds: 250));
        await tester.tap(find.byTooltip('羽衣 · 剩余1个限定技'));
        await tester.pump();
        final drag = await tester.startGesture(
          tester.getCenter(find.text('天羽屠龙舞')),
        );
        await drag.moveBy(const Offset(0, -26));
        await tester.pump();
        await drag.moveTo(const Offset(440, 185));
        await tester.pump(const Duration(milliseconds: 160));
        expect(find.text('松手释放'), findsOneWidget);
        await drag.up();
        await tester.pump();
        var cameraSeen = false;
        for (var i = 0; i < 150; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          cameraSeen |= find
              .byKey(const ValueKey('battle-shot-camera'))
              .evaluate()
              .isNotEmpty;
        }
        expect(cameraSeen, isTrue);
        expect(find.byTooltip('羽衣 · 剩余0个限定技'), findsOneWidget);
        final portrait = find.byKey(const ValueKey('assist-portrait-wing'));
        expect(tester.widget<ClipOval>(portrait).clipBehavior, Clip.antiAlias);
        expect(
          find.descendant(of: portrait, matching: find.byType(ColorFiltered)),
          findsOneWidget,
        );
        expect(find.text('松手释放'), findsNothing);
        expect(
          find.byKey(const ValueKey('battle-enemy-target')),
          findsOneWidget,
        );
        await tester.tap(find.byTooltip('战斗记录'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));
        expect(
          find.textContaining('装备威力×2.30 · 援助暴击20% · 星级+50% · 伤害$damage'),
          findsOneWidget,
        );
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 2));
      },
    );
  }
}
