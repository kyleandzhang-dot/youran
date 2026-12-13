import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:youran_ai/api/mine_api.dart';
import 'package:youran_ai/dream_theme.dart';
import 'package:youran_ai/mine_dialogs.dart';
import 'package:youran_ai/game_shell.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    DreamTheme.day.value = false;
  });

  testWidgets('Switch appearance from the drawer and restore the preference', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: GameShellPage(autoOpenDrawer: false)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byTooltip('切换到日间模式'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('切换到夜间模式'), findsOneWidget);
    expect(DreamTheme.page, Colors.white);
    DreamTheme.day.value = false;
    await DreamTheme.restore();
    await tester.pump();
    expect(DreamTheme.light, isTrue);
  });

  for (final day in [false, true]) {
    testWidgets('Announcement accordion and activation dialog, day=$day', (
      tester,
    ) async {
      DreamTheme.day.value = day;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  TextButton(
                    onPressed: () => MineDialogs.announcements(
                      context,
                      load: () async => [
                        const MineAnnouncement(
                          id: '1',
                          title: '更新',
                          content: '第一条内容',
                          createdAt: '2026-12-13T12:00:00Z',
                        ),
                        MineAnnouncement(
                          id: '2',
                          title: '维护',
                          content: '长公告内容。' * 100,
                          createdAt: '2026-12-12',
                        ),
                      ],
                    ),
                    child: const Text('公告'),
                  ),
                  TextButton(
                    onPressed: () => MineDialogs.redeem(context),
                    child: const Text('兑换'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('公告'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Dialog>(find.byType(Dialog)).backgroundColor,
        day ? Colors.white : const Color(0xff191a1a),
      );
      expect(find.text('第一条内容'), findsOneWidget);
      await tester.tap(find.text('维护'));
      await tester.pumpAndSettle();
      expect(find.text('第一条内容'), findsNothing);
      expect(find.text('长公告内容。' * 100), findsOneWidget);
      await tester.tap(find.byTooltip('关闭'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('兑换'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).style?.color,
        day ? const Color(0xff202523) : Colors.white,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
