import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:youran_ai/features/novel/novel_tile_ground.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_scene_npc.dart';
import 'package:youran_ai/features/novel/novel_scene_scale.dart';
import 'package:youran_ai/features/novel/novel_backend.dart';
import 'package:youran_ai/features/novel/novel_sheets.dart';
import 'package:youran_ai/features/novel/novel_stage.dart';
import 'package:youran_ai/features/novel/novel_game_controller.dart';
import 'package:youran_ai/features/novel/novel_models.dart';
import 'package:youran_ai/features/novel/novel_widgets.dart';

class _UnusedBackend implements NovelBackend {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _SceneController extends ChangeNotifier implements NovelGameController {
  @override
  JsonMap npcVitals = {};
  @override
  bool get stagingOpening => false;
  @override
  bool get sceneFloorPublished => sceneMap.currentScene.sceneAsset['status'] == 'ready';
  @override
  JsonMap sceneMapPayload = {};
  @override
  Map<String, String> actorActivities = {};
  @override
  int get protagonistHp => 100;
  @override
  double get survivalMovementMultiplier => 1.0;
  @override
  bool get isSurvivalActionBusy => false;
  @override
  String get playerScenePose => 'stand';
  @override
  JsonMap get playerPoseAssets => {};
  @override
  NovelInventoryData get inventory => const NovelInventoryData();
  @override
  void recordSceneSpatialSnapshot(JsonMap value) {}
  @override
  Future<void> acknowledgeSceneCharacterMotion(JsonMap motion) async {}

  @override
  NovelStoryClock storyClock = const NovelStoryClock(period: 'noon');
  @override
  String get effectiveWorldTimePeriodKey => storyClock.periodKey;

  void setPeriod(String period) {
    storyClock = NovelStoryClock(period: period);
    notifyListeners();
  }

  @override
  NovelSceneMapData get sceneMap => const NovelSceneMapData(
    currentSceneId: 'scene-a',
    currentScene: NovelSceneMapNode(
      sceneId: 'scene-a',
      sceneAsset: {
        'status': 'ready',
        'asset_package': {
          'scene_id': 'scene-a',
          'grid': {'width': 32, 'height': 16},
          'floor': {
            'url': 'assets/images/portrait_male.png',
            'mode': 'side_scroll_backdrop',
          },
          'objects': [],
        },
      },
    ),
  );
  @override
  NovelWorldState get world => const NovelWorldState();
  @override
  NovelCharacter? get protagonist => null;
  @override
  JsonMap get surroundingsData => {};
  @override
  List<NovelSceneMapNode> get currentSceneNavigationTargets => [];
  @override
  bool get canRequestSceneMove => false;
  @override
  Future<void> refreshSceneExplorationState({bool forceMap = false}) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _PickupController extends _SceneController {
  int calls = 0;
  final response = Completer<JsonMap>();
  @override
  Future<JsonMap> performSceneInteraction({
    int dropQuantity = 1,
    String action = 'interact', String targetId = '', String message = '',
    String itemId = '', JsonMap point = const {}, String groundItemId = '',
  }) async {
    expect(action, 'pickup');
    expect(groundItemId, 'drop-1');
    calls++;
    if (calls == 1) return response.future;
    novelSceneGroundItems.value = {'items': []};
    return {'summary': '你捡起了鲜花 ×1', 'ground_items': []};
  }
}

class _RewardController extends _SceneController {
  int claims = 0;

  @override
  NovelSceneMapData get sceneMap => const NovelSceneMapData(
    currentSceneId: 'scene-a',
    currentScene: NovelSceneMapNode(sceneId: 'scene-a', sceneAsset: {
      'status': 'ready',
      'asset_package': {
        'scene_id': 'scene-a',
        // Spawn within pickup range of the seeded flower at (19.53, 12.37).
        'grid': {'width': 32, 'height': 16},
        'player_spawn': {'x': 19, 'y': 12},
        'floor': {'url': 'assets/images/portrait_male.png', 'mode': 'side_scroll_backdrop'},
        'objects': [],
      },
    }),
  );

  @override
  JsonMap get surroundingsData => const {
    'visible': ['flower'],
    'grid_nodes': [{'id': 'flower', 'label': '鲜花', 'collectible': true}],
  };

  @override
  Future<JsonMap> claimSurroundReward(String nodeId) async {
    claims++;
    expect(nodeId, 'flower');
    return {
      'event': {'kind': 'claim', 'claimed': [nodeId]},
      'reward': {'name': '鲜花', 'quantity': 2},
    };
  }
}

class _RainSceneController extends _SceneController {
  @override
  NovelWorldState get world => const NovelWorldState(weather: 'rain');
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // These tap fixtures use a fixed camera, independent of user defaults.
    tileControls.zoom=48/38;
    tileControls.depth=.41;
    tileControls.speed=1;
    tileControls.relief=1;
  });
  testWidgets('pickup label and icon share the action, errors allow retry', (tester) async {
    final controller = _PickupController();
    final saved = novelSceneGroundItems.value;
    addTearDown(() => novelSceneGroundItems.value = saved);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body:
      NovelExplorationPage(backend: _UnusedBackend(), controller: controller,
        keepMapVisible: true, movementEnabled: true, asLayer: true, canExitStory: true))));
    final canvas = find.byWidgetPredicate((widget) => widget is CustomPaint &&
        widget.painter.runtimeType.toString() == '_SceneAssetPainter');
    for (var i = 0; i < 30 && canvas.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    final dynamic painter = tester.widget<CustomPaint>(canvas).painter;
    final Offset player = painter.player;
    novelSceneGroundItems.value = {'items': [
      {'id': 'drop-1', 'scene_id': 'scene-a', 'x': player.dx / 32,
       'y': player.dy / 16, 'item': {'name': '鲜花'}},
    ]};
    await tester.pump();
    await tester.tap(find.text('拾取'));
    await tester.pump();
    expect(controller.calls, 1);
    await tester.tap(find.text('处理中'), warnIfMissed: false);
    expect(controller.calls, 1);
    controller.response.completeError(const NovelBackendException('请走近后再拾取物品'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.textContaining('请走近后再拾取物品'), findsOneWidget);
    await tester.tapAt(tester.getCenter(find.text('拾取')) - const Offset(0, 32));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(controller.calls, 2);
    expect(find.textContaining('你捡起了鲜花'), findsOneWidget);
    expect(find.text('拾取'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('pickup label uses the reward receipt even with a stale map', (tester) async {
    final controller = _RewardController();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body:
      NovelExplorationPage(backend: _UnusedBackend(), controller: controller,
        keepMapVisible: true, movementEnabled: true, asLayer: true, canExitStory: true))));
    for (var i = 0; i < 30 && find.text('拾取').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.tap(find.text('拾取'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(controller.claims, 1);
    expect(find.textContaining('鲜花 ×2'), findsOneWidget);
    expect(find.text('拾取'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('WASD and arrows move without canvas focus; text input and releasing keys stop movement', (tester) async {
    final controller = _SceneController();
    final focus = FocusNode();
    final text = TextEditingController();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Column(children: [
      TextField(focusNode: focus, controller: text),
      Expanded(child: ListenableBuilder(listenable: focus, builder: (_, __) =>
        NovelExplorationPage(backend: _UnusedBackend(), controller: controller,
          keepMapVisible: true, worldPaused: focus.hasFocus, movementEnabled: !focus.hasFocus,
          asLayer: true, canExitStory: true, nearbySpeech: true, textInputFocusNode: focus))),
    ]))));
    final canvas = find.byWidgetPredicate((widget) => widget is CustomPaint &&
        widget.painter.runtimeType.toString() == '_SceneAssetPainter');
    for (var i = 0; i < 30 && canvas.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    dynamic painter() => tester.widget<CustomPaint>(canvas).painter;
    for (final key in [LogicalKeyboardKey.keyW, LogicalKeyboardKey.keyS,
      LogicalKeyboardKey.keyA, LogicalKeyboardKey.keyD, LogicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.arrowUp, LogicalKeyboardKey.arrowDown]) {
      final Offset before = painter().player;
      await tester.sendKeyDownEvent(key);
      await tester.pump(const Duration(milliseconds: 160));
      final Offset moved = painter().player;
      expect(moved, isNot(before), reason: key.keyLabel);
      await tester.sendKeyUpEvent(key);
      await tester.pump(const Duration(milliseconds: 200));
      expect(painter().player, moved);
      expect(painter().walkStrength, 0);
    }
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyD);
    await tester.pump(const Duration(milliseconds: 80));
    focus.requestFocus();
    await tester.pump();
    final Offset stoppedAtInput = painter().player;
    await tester.pump(const Duration(milliseconds: 200));
    expect(painter().player, stoppedAtInput);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyD);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyW);
    tester.testTextInput.enterText('wasd');
    await tester.pump(const Duration(milliseconds: 160));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyW);
    expect(painter().hearingOutline,hasLength(128));
    final phase = painter().voicePhase;
    await tester.pump(const Duration(milliseconds:120));
    expect(painter().voicePhase, isNot(phase));
    expect(text.text, 'wasd');
    expect(painter().player, stoppedAtInput);
    focus.unfocus();
    await tester.pump();
    await tester.pump(); // Rebuild movement controls after the focus notification.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyA);
    await tester.pump(const Duration(milliseconds: 160));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyA);
    expect(painter().player, isNot(stoppedAtInput));
    expect(painter().hearingOutline,isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    focus.dispose(); text.dispose(); controller.dispose();
  });

  testWidgets('Story locks and modal dialogs block keyboard movement; ready movement exits story', (tester) async {
    final controller = _SceneController();
    var exits = 0;
    Widget page(bool ready) => MaterialApp(home: Scaffold(body: NovelExplorationPage(
      backend: _UnusedBackend(), controller: controller, asLayer: true, canExitStory: ready,
      onExitStoryTriggered: () => exits++,
    )));
    await tester.pumpWidget(page(false));
    final canvas = find.byWidgetPredicate((widget) => widget is CustomPaint &&
        widget.painter.runtimeType.toString() == '_SceneAssetPainter');
    for (var i = 0; i < 30 && canvas.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    dynamic painter() => tester.widget<CustomPaint>(canvas).painter;
    final Offset original = painter().player;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyD);
    await tester.pump(const Duration(milliseconds: 160));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyD);
    expect(painter().player, original);
    expect(exits, 0);
    await tester.pumpWidget(page(true));
    showDialog<void>(context: tester.element(find.byType(NovelExplorationPage)),
      builder: (_) => const AlertDialog(content: Text('设置')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyD);
    await tester.pump(const Duration(milliseconds: 160));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyD);
    expect(painter().player, original);
    Navigator.of(tester.element(find.byType(AlertDialog))).pop();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyD);
    await tester.pump(const Duration(milliseconds: 160));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyD);
    expect(painter().player, isNot(original));
    expect(exits, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('Movement permission hides local joystick and stops held joystick or keyboard immediately', (tester) async {
    final controller = _SceneController();
    final intent = ValueNotifier(const Offset(1, 0));
    final active = ValueNotifier(true);
    Widget page(bool enabled, {bool external = true}) => MaterialApp(home: Scaffold(body: NovelExplorationPage(
      backend: _UnusedBackend(), controller: controller, asLayer: true, canExitStory: true,
      worldPaused: !enabled, keepMapVisible: true, movementEnabled: enabled,
      joystickIntent: external ? intent : null, joystickActive: external ? active : null,
    )));
    await tester.pumpWidget(page(true));
    final canvas = find.byWidgetPredicate((w) => w is CustomPaint && w.painter.runtimeType.toString() == '_SceneAssetPainter');
    for (var i = 0; i < 30 && canvas.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    dynamic painter() => tester.widget<CustomPaint>(canvas).painter;
    await tester.pump(const Duration(milliseconds: 160));
    await tester.pumpWidget(page(false));
    final Offset stopped = painter().player;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyD);
    intent.value = const Offset(0,1);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyD);
    expect(painter().player, stopped);
    expect(painter().walkStrength, 0);
    await tester.pumpWidget(page(false, external: false));
    expect(find.byType(NovelExplorationJoystick), findsNothing);
    await tester.pumpWidget(page(true, external: false));
    expect(find.byType(NovelExplorationJoystick), findsOneWidget);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyA);
    await tester.pump(const Duration(milliseconds: 160));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyA);
    expect(painter().player, isNot(stopped));
    await tester.pumpWidget(const SizedBox.shrink());
    intent.dispose(); active.dispose(); controller.dispose();
  });

  testWidgets('Resting actor faces the player without standing up', (tester) async {
    final controller = _SceneController();
    controller.npcVitals = {'5': {'rest_until': 100, 'activity': '清点药屉存货'}};
    final stage = NovelStagePlan.parse({
      'scene_id': 'scene-a', 'camera': 'medium', 'actors': {'5': 'face'},
    }, '1', 'scene-a')!;
    Widget page(NovelStagePlan? plan) => MaterialApp(home: NovelExplorationPage(
      backend: _UnusedBackend(), controller: controller, asLayer: true,
      canExitStory: plan == null, stage: plan, speechEnabled: false,
      sceneCharacters: const [{'id': '5', 'name': '廖志玲',
        'portrait_url': 'assets/images/portrait_female.png'}],
    ));
    await tester.pumpWidget(page(null));
    final canvas = find.byWidgetPredicate((widget) => widget is CustomPaint &&
        widget.painter.runtimeType.toString() == '_SceneAssetPainter');
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 50));
      if (canvas.evaluate().isNotEmpty &&
          (tester.widget<CustomPaint>(canvas).painter as dynamic).npcs.single.pose == 'crouch') break;
    }
    expect(find.text('清点药屉存货'), findsNothing);
    final dynamic painter = tester.widget<CustomPaint>(canvas).painter;
    final npc = painter.npcs.single;
    final Offset position = npc.position;
    final expected = position.dx > painter.player.dx ? 'W' : 'E';
    npc.facing = expected == 'W' ? 'E' : 'W';
    expect(npc.pose, 'crouch');
    await tester.pumpWidget(page(stage));
    await tester.pump(const Duration(milliseconds: 650));
    expect(npc.facing, expected);
    expect(npc.position, position);
    expect(npc.pose, 'crouch');
    expect(npc.stageMovement, isNotNull);
    await tester.pumpWidget(page(null));
    expect(npc.stageMovement, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('Stage targets another NPC, redirects listeners and keeps the last mark in exploration', (tester) async {
    final controller = _SceneController();
    final stage = NovelStagePlan.parse({
      'scene_id': 'scene-a', 'camera': 'medium', 'cast': ['5','6','7'],
      'actors': {'5': 'approach'}, 'targets': {'5': '7'},
    }, '4', 'scene-a')!;
    Widget page(NovelStagePlan? plan) => MaterialApp(home: NovelExplorationPage(
      backend: _UnusedBackend(), controller: controller, asLayer: true,
      canExitStory: plan == null, stage: plan, speechEnabled: false,
      sceneCharacters: [for(final id in ['5','6','7']) {'id':id,'name':'访客$id',
        'portrait_url': 'assets/images/portrait_female.png'}],
    ));
    await tester.pumpWidget(page(null));
    final canvas = find.byWidgetPredicate((widget) => widget is CustomPaint &&
        widget.painter.runtimeType.toString() == '_SceneAssetPainter');
    for (var i = 0; i < 30 && canvas.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    final dynamic painter = tester.widget<CustomPaint>(canvas).painter;
    final actor = painter.npcs[0], listener = painter.npcs[1], target = painter.npcs[2];
    actor.position = const Offset(3, 8);
    listener.position = const Offset(15, 13);
    target.position = const Offset(25, 8);
    await tester.pumpWidget(page(stage.focus('5')));
    await tester.pump(const Duration(milliseconds: 160));
    expect(actor.position.dx, greaterThan(3));
    expect(actor.stageMovement.target,'7');
    expect(listener.facing,'W');
    final move = actor.stageMovement;
    await tester.pumpWidget(page(stage.focus('7')));
    await tester.pump(const Duration(milliseconds: 80));
    expect(listener.facing,'E');
    expect(actor.stageMovement, same(move));
    final position = actor.position;
    await tester.pumpWidget(page(null));
    await tester.pump(const Duration(milliseconds: 80));
    expect(actor.position,position);
    expect(actor.stageMovement,isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('Stage movement owns the follower until skipped', (tester) async {
    final controller = _SceneController();
    final stage = NovelStagePlan.parse({
      'scene_id': 'scene-a', 'camera': 'medium', 'actors': {'12': 'approach'},
    }, '1', 'scene-a')!;
    Widget page(NovelStagePlan? plan, {bool paused = false}) => MaterialApp(home: NovelExplorationPage(
      backend: _UnusedBackend(), controller: controller, asLayer: true,
      canExitStory: plan == null, stage: plan, worldPaused: paused,
      sceneCharacters: const [{'id': '12', 'name': '小美',
        'portrait_url': 'assets/images/portrait_female.png'}],
    ));
    await tester.pumpWidget(page(null));
    final canvas = find.byWidgetPredicate((widget) => widget is CustomPaint &&
        widget.painter.runtimeType.toString() == '_SceneAssetPainter');
    for (var i = 0; i < 30 && canvas.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    final dynamic painter = tester.widget<CustomPaint>(canvas).painter;
    final npc = painter.npcs.single;
    final Offset player = painter.player;
    npc.position = Offset(player.dx < 16 ? 29 : 3, player.dy);
    final initial = (npc.position - player).distance;
    controller.npcVitals = {'12': {'follow_id': 'player'}};
    await tester.pumpWidget(page(stage));
    await tester.pump(const Duration(milliseconds: 450));
    expect((npc.position - player).distance, lessThan(initial));
    expect(npc.stageMovement, isNotNull);
    expect(npc.target, isNull);
    await tester.pumpWidget(page(null));
    await tester.pump(const Duration(milliseconds: 450));
    expect(npc.stageMovement, isNull);
    expect(npc.followingPath, isTrue);
    await tester.pumpWidget(page(null, paused: true));
    final stopped = npc.position;
    await tester.pump(const Duration(seconds: 10));
    expect(npc.position, stopped);
    await tester.pumpWidget(page(null));
    await tester.pump(const Duration(milliseconds: 200));
    expect(npc.position, isNot(stopped));
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('Following closes distance, dismissal cancels the route', (tester) async {
    final controller = _SceneController();
    Widget page() => MaterialApp(home: Scaffold(body: NovelExplorationPage(
      backend: _UnusedBackend(), controller: controller, asLayer: true, canExitStory: true,
      sceneCharacters: const [{'id': '12', 'name': '小美', 'portrait_url': 'assets/images/portrait_female.png',
        'scene_behavior': {'pose': 'stand', 'scene_id': 'scene-a'}}],
    )));
    await tester.pumpWidget(page());
    final canvas = find.byWidgetPredicate((widget) => widget is CustomPaint &&
        widget.painter.runtimeType.toString() == '_SceneAssetPainter');
    for (var i = 0; i < 30 && canvas.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    dynamic painter() => tester.widget<CustomPaint>(canvas).painter;
    final npc = painter().npcs.single;
    final Offset player=painter().player;
    npc.position=Offset(player.dx<16 ? 29:3,player.dy);
    final initial=(npc.position-player).distance;
    controller.npcVitals={'12':{'follow_id':'player'}};
    await tester.pumpWidget(page());
    await tester.pump(const Duration(milliseconds: 900));
    expect((npc.position-player).distance,lessThan(initial));
    controller.npcVitals={};
    await tester.pumpWidget(page());
    await tester.pump(const Duration(milliseconds: 450));
    final stopped=npc.position;
    await tester.pump(const Duration(milliseconds: 600));
    expect(npc.position,stopped);
    expect(npc.target,isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('NPC posture updates retain identity and anchor; speech pauses with story mode', (tester) async {
    addTearDown(() => novelDevCharacterPosePreview.value = null);
    final controller = _SceneController();
    String? tapped;
    Widget page(String pose, {bool speech = true, bool missing = false}) => MaterialApp(home: Scaffold(body: NovelExplorationPage(
      backend: _UnusedBackend(), controller: controller, asLayer: true, canExitStory: true,
      speechEnabled: speech, onCharacterTap: (value) => tapped = value['character_id'] as String?,
      sceneCharacters: [{'id': '12', 'name': '郑海生', 'portrait_url': 'assets/images/portrait_female.png',
        'scene_behavior': {'pose': pose, 'scene_id': 'scene-a', 'source_turn': 10,
          'lines': [{'text': '脚下湿滑，小心一些。', 'trigger': 'idle'}]},
        if (!missing) 'pose_assets': {'sit': {'url': 'assets/images/portrait_female.png'},
          'crouch': {'url': 'assets/images/portrait_female.png'},
          'sleep': {'url': 'assets/images/portrait_female.png'}}}],
    )));
    await tester.pumpWidget(page('stand'));
    final canvas = find.byWidgetPredicate((widget) => widget is CustomPaint &&
        widget.painter.runtimeType.toString() == '_SceneAssetPainter');
    for (var i = 0; i < 30 && canvas.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    dynamic npc() => (tester.widget<CustomPaint>(canvas).painter as dynamic).npcs.single;
    for (var i = 0; i < 30 && npc().image == null; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    final Offset position = npc().position;
    final original = npc();
    await tester.pump(const Duration(seconds: 5));
    expect(npc().line, '脚下湿滑，小心一些。');
    await tester.pumpWidget(page('sit', speech: false));
    for (var i = 0; i < 30 && npc().poseImage == null; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(identical(npc(), original), isTrue);
    expect(npc().pose, 'sit');
    expect(npc().position, position);
    await tester.pump(const Duration(milliseconds: 400));
    expect(npc().poseTransition, 1);
    expect(npc().line, isNull);
    addTearDown(() => novelSceneConversation.value = {});
    final talk = <String, dynamic>{
      'at': DateTime.now().millisecondsSinceEpoch,
      'scene_id': 'scene-a',
      'replies': [{'id':'12','text':'我在听。','pose':'stand'}],
    };
    novelSceneConversation.value = talk;
    await tester.pump(const Duration(milliseconds: 60));
    expect(npc().queuedReply, isNotNull);
    expect(npc().pose, 'sit');
    novelSceneConversation.value = {...talk, 'at': 1};
    await tester.pump(const Duration(milliseconds: 60));
    expect(npc().queuedReply, isNull);
    expect(npc().pose, 'sit');
    novelSceneConversation.value = {};
    final dynamic painter = tester.widget<CustomPaint>(canvas).painter;
    final Offset foot = painter.metrics.project(position.dx, position.dy, .03);
    final box = tester.renderObject<RenderBox>(canvas);
    // Sitting sprites have a different silhouette from standing sprites.
    final standingSize = Size(npc().image.width.toDouble(), npc().image.height.toDouble());
    final drawSize = novelSceneStandingSize(
      canvasSize: painter.metrics.canvasSize, imageSize: standingSize,
      groundWidth: painter.metrics.groundWidth, sideScroll: painter.metrics.sideScroll,
      stage: const {},
    );
    final poseBounds = novelScenePoseRect(
      ground: foot, standingSize: standingSize,
      spriteSize: Size(npc().poseImage.width.toDouble(), npc().poseImage.height.toDouble()),
      standingDrawWidth: drawSize.width, pose: 'sit',
    );
    await tester.tapAt(box.localToGlobal(poseBounds.center));
    await tester.pump();
    expect(tapped, '12');
    await tester.pumpWidget(page('stand', speech: false));
    novelDevCharacterPosePreview.value = 'crouch';
    for (var i = 0; i < 30 && npc().pose != 'crouch'; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(npc().pose, 'crouch');
    expect(npc().actor['scene_behavior']['pose'], 'stand');
    expect(npc().position, position);
    novelDevCharacterPosePreview.value = null;
    await tester.pump(const Duration(milliseconds: 400));
    expect(npc().pose, 'stand');
    expect(npc().position, position);
    controller.npcVitals = {'12':{'follow_id':'player','rest_until':'11:55'}};
    await tester.pumpWidget(page('stand',speech:false,missing:true));
    await tester.pump(const Duration(milliseconds:500));
    expect(npc().pose,'crouch');
    expect(npc().poseImage,isNull);
    expect(npc().position,position);
    expect(npc().target,isNull);
    expect(find.textContaining('休息'), findsNothing);
    controller.actorActivities = {'12': '正在使用【水】'};
    await tester.pumpWidget(page('stand',speech:false,missing:true));
    expect(find.text('正在使用【水】'), findsOneWidget);
    controller.actorActivities = {};
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyD);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds:50));
      if (i > 2) expect(npc().pose, 'stand');
    }
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyD);
    await tester.pump(const Duration(milliseconds:300));
    expect(npc().pose,'stand');
    for (var i = 0; i < 35; i++) {
      await tester.pump(const Duration(milliseconds:50));
    }
    expect(npc().pose,'crouch');
    // A stale crouch after rest expires must not replay between follow legs.
    controller.npcVitals = {'12':{'follow_id':'player'}};
    await tester.pumpWidget(page('crouch',speech:false,missing:true));
    await tester.pump(const Duration(milliseconds:500));
    expect(npc().pose,'stand');
    controller.npcVitals = {};
    await tester.pumpWidget(page('stand',speech:false,missing:true));
    await tester.pump(const Duration(milliseconds:500));
    expect(npc().pose,'stand');
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('Story time and developer override fade lighting without moving the player', (tester) async {
    final controller = _SceneController();
    Widget page([NovelTimePeriod? override]) => MaterialApp(home: Scaffold(body: NovelExplorationPage(
      backend: _UnusedBackend(), controller: controller, asLayer: true, timePeriod: override,
    )));
    await tester.pumpWidget(page());
    final canvas = find.byWidgetPredicate((widget) => widget is CustomPaint &&
        widget.painter.runtimeType.toString() == '_SceneAssetPainter');
    for (var i = 0; i < 20 && canvas.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    dynamic painter() => tester.widget<CustomPaint>(canvas).painter;
    final Offset position = painter().player;
    expect(painter().nightMix, 0);
    controller.setPeriod('night');
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    expect(painter().nightMix, greaterThan(0));
    expect(painter().nightMix, lessThan(1));
    await tester.pump(const Duration(milliseconds: 2100));
    expect(painter().nightMix, 1);
    expect(painter().player, position);
    await tester.pumpWidget(page(NovelTimePeriod.noon));
    await tester.pump(const Duration(seconds: 3));
    expect(painter().nightMix, 0);
    expect(painter().player, position);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('Weather preview reaches native scene even with Flutter weather disabled', (tester) async {
    final controller = _RainSceneController();
    final loadedStates = <bool>[];
    Widget page(bool showWeather,{NovelWeatherEffect? override,bool enabled=true}) => MaterialApp(home: Scaffold(body: NovelExplorationPage(
      backend: _UnusedBackend(), controller: controller, asLayer: true,
      showWeather: showWeather, weatherOverride:override,nativeWeatherEnabled:enabled, onSceneLoadedChanged: loadedStates.add,
    )));
    await tester.pumpWidget(page(false));
    for (var i = 0; i < 20 && !loadedStates.contains(true); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(loadedStates, contains(true));
    expect(find.byType(NovelWeatherOverlay), findsNothing);
    final native=find.byWidgetPredicate((w)=>w.runtimeType.toString()=='_SceneAssetCanvas');
    dynamic scene()=>tester.widget(native);
    expect(scene().environmentWeather,'rain');
    await tester.pumpWidget(page(false,override:NovelWeatherEffect.snow));
    await tester.pump();
    expect(scene().environmentWeather,'snow');
    expect(find.byType(NovelWeatherOverlay),findsNothing);
    await tester.pumpWidget(page(false,override:NovelWeatherEffect.snow,enabled:false));
    await tester.pump();
    expect(scene().environmentWeather,'none');
    await tester.pumpWidget(page(true));
    await tester.pump();
    expect(find.byType(NovelWeatherOverlay), findsOneWidget);
    final overlay = tester.widget<NovelWeatherOverlay>(find.byType(NovelWeatherOverlay));
    expect(overlay.effect, NovelWeatherEffect.rain);
    expect(find.ancestor(of: find.byType(NovelWeatherOverlay), matching: find.byType(IgnorePointer)), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('Releasing joystick stops position and walking pose immediately', (tester) async {
    final controller = _SceneController();
    final intent = ValueNotifier(Offset.zero);
    final active = ValueNotifier(false);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: NovelExplorationPage(
      backend: _UnusedBackend(), controller: controller, asLayer: true,
      canExitStory: true, joystickIntent: intent, joystickActive: active,
    ))));
    final canvas = find.byWidgetPredicate((widget) => widget is CustomPaint &&
        widget.painter.runtimeType.toString() == '_SceneAssetPainter');
    for (var i = 0; i < 20 && canvas.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    dynamic painter() => tester.widget<CustomPaint>(canvas).painter;
    final Offset initial = painter().player;
    active.value = true;
    intent.value = const Offset(1, 0);
    await tester.pump(const Duration(milliseconds: 160));
    expect(painter().player, isNot(initial));
    final Offset releasedAt = painter().player;
    intent.value = Offset.zero;
    active.value = false;
    await tester.pump();
    expect(painter().walkStrength, 0);
    await tester.pump(const Duration(milliseconds: 400));
    expect(painter().player, releasedAt);
    expect(painter().walkStrength, 0);
    await tester.pumpWidget(const SizedBox.shrink());
    intent.dispose(); active.dispose(); controller.dispose();
  });

  testWidgets(
    'Real scene NPC is painted and its hit target returns the correct character ID',
    (tester) async {
      final controller = _SceneController();
      JsonMap? tapped;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NovelExplorationPage(
              backend: _UnusedBackend(),
              controller: controller,
              asLayer: true,
              canExitStory: true,
              sceneCharacters: const [
                {
                  'id': '12',
                  'name': '郑海生',
                  'portrait_url': 'assets/images/portrait_female.png',
                },
              ],
              onCharacterTap: (entity) => tapped = entity,
            ),
          ),
        ),
      );
      final canvas = find.byWidgetPredicate(
        (widget) =>
            widget is CustomPaint &&
            widget.painter.runtimeType.toString() == '_SceneAssetPainter',
      );
      for (var i = 0; i < 20 && canvas.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(canvas, findsOneWidget);
      final dynamic painter = tester.widget<CustomPaint>(canvas).painter;
      final dynamic npc = (painter.npcs as List).singleWhere(
        (dynamic npc) => npc.id == '12',
      );
      expect(npc.name, '郑海生');
      for (var i = 0; i < 20 && npc.image == null; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(npc.image, isNotNull);
      expect(identical(npc.image, painter.playerImage), isFalse);
      final Offset foot = painter.metrics.project(
        npc.position.dx,
        npc.position.dy,
        .03,
      );
      final box = tester.renderObject<RenderBox>(canvas);
      final tap = box.localToGlobal(foot - const Offset(0, 30));
      expect(
        (Offset.zero & tester.view.physicalSize).contains(tap),
        isTrue,
        reason: 'NPC tap=$tap logical=${npc.position}',
      );
      await tester.tapAt(tap);
      await tester.pump();
      expect(tapped?['kind'], 'scene_character');
      expect(tapped?['character_id'], '12');
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );

  testWidgets('No loaded Floor stays black without synthetic scene NPCs', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NovelExplorationPage(backend: _UnusedBackend(), asLayer: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate(
        (widget) => widget is ColoredBox && widget.color == Colors.black,
      ),
      findsWidgets,
    );
    expect(find.text('药店老板'), findsNothing);
  });

  test('NPC anchors remain stable on reload and list reordering', () {
    const grid = Size(32, 16);
    final first = {
      for (final id in ['12', '5', '91'])
        id: novelSceneNpcAnchor('scene-a', id, grid),
    };
    final reloaded = {
      for (final id in ['91', '12', '5'])
        id: novelSceneNpcAnchor('scene-a', id, grid),
    };
    expect(reloaded, first);
    for (final point in first.values) {
      expect(point.dx, inExclusiveRange(0, grid.width));
      expect(point.dy, inExclusiveRange(0, grid.height));
    }
    expect(first['12'], isNot(first['5']));
    expect(novelSceneNpcAnchor('scene-b', '12', grid), isNot(first['12']));
  });

}
