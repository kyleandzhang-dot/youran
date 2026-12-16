import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/app_shared.dart';
import 'package:youran_ai/create_world_dialog.dart';
import 'package:youran_ai/features/novel/novel_sheets.dart';
import 'package:youran_ai/game_drawer.dart';
import 'package:youran_ai/game_shell.dart';
import 'package:youran_ai/mine_dialogs.dart';

void main() {
  testWidgets(
    'GameShellPage defaults to Discover and shows split right pane on wide screens',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: GameShellPage(autoOpenDrawer: false),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // No scenarios -> defaults to Discover with left filter/search and right Discover plaza
      expect(find.text('搜索剧本'), findsOneWidget);
      expect(find.text('分类筛选'), findsOneWidget);
      expect(find.text('发现梦境'), findsOneWidget);
      expect(find.text('从左侧选择一个梦境'), findsNothing);
    },
  );

  testWidgets(
    'Left sidebar Discover filter updates DiscoverRightPane via shared controller',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final controller = DiscoverFeedController();
      addTearDown(controller.dispose);
      var module = DrawerModule.discover;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return Row(
                  children: [
                    GameDrawer(
                      presentation: GameDrawerPresentation.sidebar,
                      splitDiscoverMode: true,
                      discoverController: controller,
                      selectedModule: module,
                      onModuleSelected: (next) => setState(() => module = next),
                      games: const <GameData>[],
                      selectedGameIndex: -1,
                      onGameSelected: (_) {},
                      onCreateWorld: () {},
                      isLoggedIn: false,
                      userName: '玩家',
                      userPoints: 0,
                    ),
                    Expanded(
                      child: DiscoverRightPane(
                        controller: controller,
                        isLoggedIn: false,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );
      await tester.pump();

      expect(controller.genderFilter, DiscoverGenderFilter.all);
      expect(find.text('发现梦境'), findsOneWidget);

      await tester.tap(find.text('男主').first);
      await tester.pump();

      expect(controller.genderFilter, DiscoverGenderFilter.male);
      // Both left filter chip and right header pill show '男主' with vector icon
      expect(find.text('男主'), findsNWidgets(2));
      expect(find.byIcon(Icons.male_rounded), findsNWidgets(2));
    },
  );

  testWidgets(
    'WorldsRightPane displays user worlds and launches on tap',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      int? tappedIndex;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WorldsRightPane(
              games: const [
                GameData(
                  title: '星海纪元',
                  category: 'novel',
                  imageUrl: '',
                  id: 's1',
                  mode: 'novel',
                ),
              ],
              selectedGameIndex: -1,
              onGameSelected: (index) => tappedIndex = index,
              onCreateWorld: () {},
              onGoDiscover: () {},
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('我的梦境'), findsOneWidget);
      expect(find.text('星海纪元'), findsOneWidget);
      expect(find.text('进入梦境'), findsOneWidget);

      await tester.tap(find.text('星海纪元'));
      await tester.pump();

      expect(tappedIndex, 0);
    },
  );

  testWidgets(
    'MineDialogs.apiSettingsPending renders dark obsidian modal without overflow',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => MineDialogs.apiSettingsPending(context),
                child: const Text('打开API设置'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开API设置'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));

      expect(find.text('API 设置'), findsOneWidget);
      expect(find.text('默认模型节点与自定义密钥'), findsOneWidget);

      await tester.pumpAndSettle();
    },
  );

  test('debugPartitionParentTerrain subdivides without Lipschitz assertion', () {
    const parent = <Offset>[
      Offset(0, 0),
      Offset(280, 0),
      Offset(300, 220),
      Offset(20, 240),
    ];
    for (final seed in <int>[1, 42, 1024, 99999]) {
      final cells = debugPartitionParentTerrain(parent, 5, seed);
      expect(cells.length, 5);
      for (final cell in cells) {
        expect(cell.length, greaterThanOrEqualTo(3));
      }
    }
  });

  testWidgets(
    'CreateWorldDialog renders pure dark iOS+game modal without overflow',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => CreateWorldDialog.show(context),
                child: const Text('打开创建梦境'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开创建梦境'));
      await tester.pumpAndSettle();

      expect(find.text('创建梦境'), findsOneWidget);
      expect(find.text('AI 帮我完善'), findsOneWidget);
      expect(find.text('直接生成 · 5 积分'), findsOneWidget);
      expect(find.text('电影模式'), findsNothing);
    },
  );
}
