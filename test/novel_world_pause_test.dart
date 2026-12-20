import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_models.dart';
import 'package:youran_ai/features/novel/novel_widgets.dart';

void main() {
  testWidgets('暂停遮罩拦截场景触摸，点击中央播放键恢复', (tester) async {
    var resumes = 0;
    var moves = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => moves++),
        NovelPauseOverlay(onResume: () => resumes++),
      ],
    ))));
    await tester.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(find.text('继续游戏'), findsOneWidget);
    await tester.tapAt(const Offset(30, 30));
    expect(moves, 0);
    expect(resumes, 0);
    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    expect(resumes, 1);
  });
  for (final stacked in [true, false]) {
    testWidgets('clock and glyph share the pause target, stacked=$stacked', (
      tester,
    ) async {
      var paused = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: StatefulBuilder(
              builder: (context, update) => NovelWorldClockControl(
                clock: const NovelStoryClock(
                  dayIndex: 21,
                  timeDescription: '14:22',
                ),
                stacked: stacked,
                compact: true,
                paused: paused,
                onToggle: () => update(() => paused = !paused),
              ),
            ),
          ),
        ),
      );
      final time = find.textContaining('14:22');
      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
      expect(
        tester.getSize(find.byType(GestureDetector).last).height,
        greaterThanOrEqualTo(44),
      );
      await tester.tap(time);
      await tester.pumpAndSettle();
      expect(paused, isTrue);
      expect(find.bySemanticsLabel(RegExp('继续探索')), findsOneWidget);
      final resume = find.byIcon(Icons.play_arrow_rounded);
      expect(tester.widget<Icon>(resume).color, const Color(0xFFFFDB94));
      await tester.tap(resume);
      await tester.pumpAndSettle();
      expect(paused, isFalse);
      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
    });
  }
}
