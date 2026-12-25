import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_game_controller.dart';
import 'package:youran_ai/features/novel/novel_models.dart';
import 'package:youran_ai/features/novel/novel_widgets.dart';

class _Game implements NovelGameController {
  _Game(this.x);
  final double x;
  final requests = <String>[];
  @override
  NovelSceneMapData get sceneMap =>
      const NovelSceneMapData(currentSceneId: 'beach');
  @override
  NovelInventoryData get inventory => NovelInventoryData(storyItems: [
    for (var i = 1; i < 6; i++) NovelInventoryItem(id: 'i$i', name: '工具$i', itemType: 'quest', quantity: 1),
    NovelInventoryItem(id: 'rope', name: '绳子', itemType: 'quest', quantity: 3),
  ]);
  @override
  JsonMap get sceneSpatialSnapshot => {
    'player': {'x': x, 'y': .5},
  };
  @override
  Future<JsonMap> performSceneInteraction({
    int dropQuantity = 1,
    String action = 'interact',
    String targetId = '',
    String message = '',
    String itemId = '',
    JsonMap point = const {},
    String groundItemId = '',
  }) async {
    requests.add(action);
    final target = {
      'name': '椰树',
      'foot': {'x': .5, 'y': .5},
      'status': '原状',
    };
    if (action == 'look') return {'target': target, 'summary': '树干粗壮'};
    expect(point['left'], .2);
    expect(message, '摇树');
    return {
      'target': target,
      'dice': {'label': '成功', 'roll': 14, 'dc': 10},
      'summary': '掉落椰果',
      'success': true, 'spent': 5, 'survival': {'stamina_cap':95},
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('Tool limit appears only on an extra selection and clears on removal', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: NovelSceneryAction(
      controller: _Game(.5), entity: const {'scene_id':'beach','region':{'name':'船板'}},
    ))));
    await tester.tap(find.text('选择工具'));
    await tester.pumpAndSettle();
    final dialog = find.byType(Dialog);
    expect(find.descendant(of: dialog, matching: find.text('选择工具')), findsNothing);
    expect(find.text('徒手'), findsNothing);
    for (var i = 1; i < 6; i++) {
      await tester.tap(find.text('工具$i'));
      await tester.pumpAndSettle();
    }
    expect(find.text('最多可选5个'), findsNothing);
    await tester.ensureVisible(find.text('绳子'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('绳子'));
    await tester.pumpAndSettle();
    expect(find.text('最多可选5个'), findsOneWidget);
    expect(find.byIcon(Icons.add), findsNothing);
    await tester.tap(find.text('工具4'));
    await tester.pumpAndSettle();
    expect(find.text('最多可选5个'), findsNothing);
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(find.text('工具1、工具2、工具3、工具5'), findsOneWidget);
  });
  testWidgets('Tool picker only expands quantity controls for chosen tools', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: NovelSceneryAction(
      controller: _Game(.5), entity: const {'scene_id':'beach','region':{'name':'船板'}},
    ))));
    await tester.tap(find.text('选择工具'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.add), findsNothing);
    await tester.ensureVisible(find.text('绳子'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('绳子'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(find.text('绳子 ×2'), findsOneWidget);
  });
  testWidgets('Investigation names the landmark and only returns a walking target', (tester) async {
    final game = _Game(.5);
    JsonMap? choice;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) =>
      TextButton(onPressed: () async {
        choice = await showDialog<JsonMap>(context: context, builder: (_) =>
          NovelSceneryAction(controller: game, entity: const {
            'scene_id': 'beach', 'region': {'name': '船板'},
            'landmark': {'id': 'boat', 'name': '救生艇'},
          }));
      }, child: const Text('打开'))))));
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.search_rounded), findsOneWidget);
    await tester.tap(find.text('调查救生艇'));
    await tester.pumpAndSettle();
    expect(choice?['story'], isTrue);
    expect(choice?['landmark']['id'], 'boat');
    expect(game.requests, isEmpty);
  });

  testWidgets('cached region opens with name and no inference', (tester) async {
    final game = _Game(.5);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NovelSceneryAction(
            controller: game,
            entity: const {
              'scene_id': 'beach',
              'region': {'name': '海水', 'motion': 'water'},
            },
          ),
        ),
      ),
    );
    expect(find.text('海水'), findsOneWidget);
    expect(find.byIcon(Icons.search_rounded), findsNothing);
    expect(find.text('选择工具'), findsOneWidget);
    expect(find.text('水面 · 随波流动'), findsNothing);
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    await tester.tap(find.text('执行'));
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
      isTrue,
    );
    expect(game.requests, isEmpty);
  });

  test(
    'tap selects cached detail over a larger region and ignores blank sand',
    () {
      final rows = <JsonMap>[
        {
          'name': '海水',
          'box': [0, 765, 1000, 998],
        },
        {
          'name': '浮木',
          'box': [400, 800, 550, 900],
        },
      ];
      expect(novelRegionAt(rows, const Offset(.5, .84))?['name'], '浮木');
      expect(novelRegionAt(rows, const Offset(.8, .9))?['name'], '海水');
      expect(novelRegionAt(rows, const Offset(.5, .6)), isNull);
    },
  );
  testWidgets('landscape placement keeps the target visible', (tester) async {
    await tester.binding.setSurfaceSize(const Size(568, 270));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NovelSceneryAction(
            controller: _Game(.5),
            entity: const {
              'scene_id': 'beach',
              'screenX': 530.0,
              'screenY': 200.0,
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsNothing);
    final surface = find.byKey(const ValueKey('scenery-action-panel'));
    final panel = tester.getRect(surface);

    expect(panel.right, lessThan(530));
    expect(panel.bottom, lessThanOrEqualTo(270));
    expect(panel.top, greaterThanOrEqualTo(0));
    expect(find.text('观察').hitTestable(), findsOneWidget);
  });

  testWidgets('dropped wood uses inventory identity without inference', (
    tester,
  ) async {
    final game = _Game(.5);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NovelSceneryAction(
            controller: game,
            entity: const {
              'scene_id': 'beach',
              'ground': {
                'x': .5,
                'y': .5,
                'item': {'name': '木材'},
              },
              'inReach': true,
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('木材'), findsOneWidget);
    expect(find.text('拾取'), findsOneWidget);
    expect(find.byTooltip('放大重新识别'), findsNothing);
    expect(game.requests, isEmpty);
  });

  test('a water box leaves the dry side of a curved shoreline selectable', () {
    final rows = [{'box': [0, 750, 1000, 1000], 'motion': 'water'}];
    final spans = List.generate(768, (_) => [0, 500, 900, 1536]);
    expect(novelRegionAt(rows, const Offset(.5, .83), waterRows: spans), isNull);
    expect(novelRegionAt(rows, const Offset(.7, .83), waterRows: spans), isNotNull);
  });
  for (final observe in [true, false]) {
    testWidgets(
      observe
          ? 'observe only when requested'
          : 'free action without preliminary inference',
      (tester) async {
        final game = _Game(.5);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: NovelSceneryAction(
                controller: game,
                entity: const {
                  'scene_id': 'beach',
                  'point': {'left': .2, 'right': .5, 'top': .2, 'bottom': .5},
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(game.requests, isEmpty);
        expect(find.byIcon(Icons.close_rounded), findsOneWidget);
        expect(find.byType(ActionChip), findsNothing);
        if (!observe) {
          await tester.enterText(find.byType(TextField), '摇树');
          await tester.pumpAndSettle();
        }
        await tester.tap(find.text(observe ? '观察' : '执行'));
        await tester.pumpAndSettle();
        if (!observe) {
          expect(find.byType(NovelDiceOverlay), findsOneWidget);
          expect(find.textContaining('今日上限 95'), findsOneWidget);
          await tester.pump(const Duration(seconds: 2));
          await tester.pumpAndSettle();
          expect(find.byType(NovelDiceOverlay), findsNothing);
        }
        expect(game.requests, [observe ? 'look' : 'scenery']);
        expect(find.text(observe ? '树干粗壮' : '掉落椰果'), findsOneWidget);
      },
    );
  }
}
