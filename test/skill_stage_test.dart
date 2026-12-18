import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_battle_page.dart';
import 'package:youran_ai/vfx/procedural_skill_vfx.dart';
import '../tool/duel_preview.dart';

void main() {
  testWidgets('skill detail uses camera, holds impact and resumes on replay', (
    tester,
  ) async {
    final battle = (duelPreview() as MaterialApp).home! as YoranBattlePage;
    final skill = battle.companions.first.skills.first;
    final d = skill.drawing!;
    expect(d.freezeMs, 180);
    expect(d.playbackMs, 4560);
    final dir = Platform.environment['YOURAN_CAPTURE'];
    if (dir != null) {
      await tester.runAsync(() async {
        expect(await SkillDrawing.prepareTracks(), isTrue);
      });
    }
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox(
              width: 560,
              height: 315,
              child: ProceduralSkillVfx(vfxSpec: skill.vfxSpec),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    double value() =>
        (tester
                    .widget<CustomPaint>(
                      find.byWidgetPredicate(
                        (w) =>
                            w is CustomPaint &&
                            w.painter is SkillDrawingPainter,
                      ),
                    )
                    .painter
                as SkillDrawingPainter)
            .timeline
            .value;
    final camera = find.byKey(const ValueKey('battle-shot-camera'));
    expect(camera, findsOneWidget);
    for (int i = 0; i < 120; i++) {
      if (i > 0) await tester.pump(const Duration(milliseconds: 40));
      if (i == 15) {
        expect(
          tester.widget<Transform>(camera).transform.entry(0, 0),
          closeTo(1.8, .01),
        );
      }
      if (i >= 63 && i <= 67) expect(value(), closeTo(d.impact, 1e-8));
      if (i == 68) expect(value(), greaterThan(d.impact));
      if (dir != null) {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage();
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$dir/$i.png').writeAsBytesSync(data!.buffer.asUint8List());
          image.dispose();
        });
      }
    }
    expect(value(), 1);
    await tester.tap(find.byType(ProceduralSkillVfx));
    await tester.pump();
    expect(value(), 0);
    await tester.pumpWidget(const SizedBox());
  });
}
