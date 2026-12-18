import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/vfx/procedural_skill_vfx.dart';
import '../tool/duel_preview.dart';

void main() {
  testWidgets('companion camera completes before control returns', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(duelPreview());
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 240));
    await tester.tap(find.byTooltip('羽衣 · 剩余1个限定技'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tapAt(tester.getCenter(find.text('天羽屠龙舞').last));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final action = find.byKey(const ValueKey('battle-primary-action'));
    await tester.tap(action);
    await tester.pump();
    final camera = find.byKey(const ValueKey('battle-shot-camera'));
    Future<void> advance(int frames) async {
      for (int i = 0; i < frames; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    await advance(34);
    expect(
      tester.widget<Transform>(camera).transform.entry(0, 0),
      greaterThan(1.1),
    );
    final effect = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is SkillDrawingPainter,
    );
    int heldFrames = 0;
    for (int i = 0; i < 50; i++) {
      await advance(1);
      final painter =
          tester.widget<CustomPaint>(effect).painter as SkillDrawingPainter;
      if (painter.timeline.value == painter.drawing.impact) heldFrames++;
    }
    expect(heldFrames, greaterThanOrEqualTo(3));
    expect(camera, findsOneWidget);
    expect(find.byKey(const ValueKey('battle-enemy-target')), findsNothing);
    await advance(40);
    expect(camera, findsNothing);
    expect(find.byKey(const ValueKey('battle-enemy-target')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });
  for (final name in ['无想一刀', '破空寒冰砍']) {
    testWidgets('$name zooms, restores the stage and yields the turn', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(duelPreview());
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 240));
      final action = find.byKey(const ValueKey('battle-primary-action'));
      if (find.text(name).evaluate().isEmpty) {
        await tester.drag(find.text('防御'), const Offset(-180, 0));
        await tester.pump(const Duration(milliseconds: 300));
      }
      final card = find.text(name).last;
      await tester.ensureVisible(card);
      await tester.pump();
      await tester.tapAt(tester.getCenter(card));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(action);
      await tester.pump();
      final camera = find.byKey(const ValueKey('battle-shot-camera'));
      for (int i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(
        tester.widget<Transform>(camera).transform.entry(0, 0),
        greaterThan(1.3),
      );
      expect(find.byKey(const ValueKey('battle-enemy-target')), findsNothing);
      for (int i = 0; i < 120; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (find
            .byKey(const ValueKey('battle-enemy-target'))
            .evaluate()
            .isNotEmpty)
          break;
      }
      expect(camera, findsNothing);
      expect(find.byKey(const ValueKey('battle-enemy-target')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('battle-round'))).data,
        '02',
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });
  }
}
