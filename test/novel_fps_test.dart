import 'dart:ui' show FrameTiming;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_fps.dart';

void main() {
  testWidgets('FPS counts rendered frames and ignores pointer input', (
    tester,
  ) async {
    await tester.pumpWidget(
      const Directionality(textDirection: TextDirection.ltr, child: NovelFps()),
    );
    expect(find.text('– FPS'), findsOneWidget);
    final report = tester.binding.platformDispatcher.onReportTimings!;
    FrameTiming frame(int time) => FrameTiming(
      vsyncStart: time,
      buildStart: time,
      buildFinish: time,
      rasterStart: time,
      rasterFinish: time,
      rasterFinishWallTime: time,
    );
    report(List.generate(61, (i) => frame(i * 1000000 ~/ 60)));
    await tester.pump();
    expect(find.text('60 FPS'), findsOneWidget);
    report(List.generate(30, (i) => frame(1000000 + (i + 1) * 1000000 ~/ 30)));
    await tester.pump();
    expect(find.text('30 FPS'), findsOneWidget);
    expect(find.text('30 FPS').hitTestable(), findsNothing);
    await tester.pumpWidget(const SizedBox());
    report([frame(4000000)]);
    expect(tester.takeException(), isNull);
  });
}
