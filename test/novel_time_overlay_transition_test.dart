import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_widgets.dart';

void main() {
  testWidgets(
    'time tint and gradient both fade rather than snapping to night',
    (tester) async {
      final period = ValueNotifier(NovelTimePeriod.noon);
      await tester.pumpWidget(
        MaterialApp(
          home: ValueListenableBuilder<NovelTimePeriod>(
            valueListenable: period,
            builder: (_, value, __) => NovelTimeOverlay(period: value),
          ),
        ),
      );
      BoxDecoration decoration() =>
          tester
                  .widget<DecoratedBox>(
                    find.descendant(
                      of: find.byType(NovelTimeOverlay),
                      matching: find.byType(DecoratedBox),
                    ),
                  )
                  .decoration
              as BoxDecoration;
      final day = decoration();
      period.value = NovelTimePeriod.night;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      final middle = decoration();
      await tester.pump(const Duration(seconds: 3));
      final night = decoration();
      expect(middle.color, isNot(day.color));
      expect(middle.color, isNot(night.color));
      expect(
        (middle.gradient as LinearGradient).colors,
        isNot((night.gradient as LinearGradient).colors),
      );
      await tester.pumpWidget(const SizedBox());
      period.dispose();
    },
  );
}
