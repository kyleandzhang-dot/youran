import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/game_drawer.dart';

void main() {
  testWidgets('左侧菜单展开时左边缘固定，右边缘连续移动', (tester) async {
    var expanded = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.centerLeft,
            child: StatefulBuilder(
              builder: (context, update) => GameDrawer(
                games: const [],
                selectedGameIndex: -1,
                onGameSelected: (_) {},
                onCreateWorld: () {},
                isLoggedIn: false,
                userName: '玩家',
                userPoints: 0,
                onTogglePane: () => update(() => expanded = !expanded),
                rightPane: expanded ? const SizedBox.expand() : null,
              ),
            ),
          ),
        ),
      ),
    );
    final drawer = find.byType(GameDrawer);
    final initial = tester.getRect(drawer);
    await tester.tap(find.byTooltip('展开大窗'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 65));
    final moving = tester.getRect(drawer);
    await tester.pump(const Duration(milliseconds: 250));
    final end = tester.getRect(drawer);
    expect(moving.left, initial.left);
    expect(end.left, initial.left);
    expect(moving.right, greaterThan(initial.right));
    expect(moving.right, lessThan(end.right));
    await tester.tap(find.byTooltip('收起大窗'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(tester.getRect(drawer), initial);
  });
}
