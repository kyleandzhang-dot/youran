import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_battle_page.dart';

class _MissRolls implements math.Random {
  @override
  int nextInt(int max) => 0;
  @override
  double nextDouble() => .5;
  @override
  bool nextBool() => false;
}

class _HitRolls extends _MissRolls {
  @override
  int nextInt(int max) => max - 1;
}

void main() {
  for (final size in [
    const Size(1280, 720),
    const Size(390, 844),
    const Size(844, 390),
  ]) {
    testWidgets('victory rewards $size', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final output = Platform.environment['HUD_OUTPUT'];
      final key = GlobalKey();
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

      var settlements = 0;
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(fontFamily: 'NovelMiSans'),
          home: RepaintBoundary(
            key: key,
            child: YoranBattlePage(
              key: const ValueKey('victory-preview'),
              healthPercent: 72,
              random: _HitRolls(),
              playerPortrait: 'assets/images/novel/duel_sword.png',
              sceneBackground: 'assets/images/novel/duel_court.png',
              enemies: const [YoranBattleEnemy(name: '玄甲将', currentHp: 1)],
              onSettleItems: (_, outcome, rounds, healthPercent) async {
                expect(healthPercent, 72);
                settlements++;
                return {
                  'score_reward': {'score': 120},
                  'acquired': [
                    {'name': '强化石', 'quantity': 3},
                  ],
                  'skill_reward': {'name': '玄冰龙翔', 'quality': 5},
                };
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const ValueKey('battle-enemy-target')));
      for (var i = 0; i < 45; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('战斗胜利'), findsOneWidget);
      expect(find.text('继续剧情').hitTestable(), findsOneWidget);
      expect(settlements, 1);
      if (output != null) {
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 700));
        });
        await tester.pump(const Duration(milliseconds: 100));
      }
      await capture('victory');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }
}
