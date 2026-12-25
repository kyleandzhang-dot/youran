import 'dart:async';
import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:youran_ai/features/novel/novel_game_controller.dart';
import 'package:youran_ai/features/novel/novel_models.dart';
import 'package:youran_ai/features/novel/novel_socket_service.dart';
import 'package:youran_ai/features/novel/novel_widgets.dart';
import 'package:youran_ai/features/novel/novel_sheets.dart';

class _TalkingController extends ChangeNotifier implements NovelGameController {
  @override
  bool isSceneTalking = false;
  @override
  bool get forcedBattlePending => false;
  @override
  bool get desktopMode => false;
  @override
  NovelInventoryData inventory = const NovelInventoryData();
  @override
  NovelInventoryItem? interactionItem;
  @override
  int interactionQuantity = 1;
  @override
  void referenceInteractionItem(NovelInventoryItem? item, {int quantity = 1}) {
    interactionQuantity = quantity;
    interactionItem = item;
    notifyListeners();
  }
  void talking(bool value) { isSceneTalking = value; notifyListeners(); }
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _SlowInventory extends _TalkingController {
  @override
  final scenePositionUpdates = ValueNotifier<JsonMap>({});
  @override
  NovelSceneMapData get sceneMap => const NovelSceneMapData(currentSceneId: 'beach');
  @override
  void dispose() {
    scenePositionUpdates.dispose();
    super.dispose();
  }
  final pending = Completer<void>();
  @override
  Future<void> refreshInventory({bool notify = true}) => pending.future;
}

class _InputHost extends StatefulWidget {
  const _InputHost();
  @override
  State<_InputHost> createState() => _InputHostState();
}

class _InputHostState extends State<_InputHost> {
  final text = TextEditingController();
  final focus = FocusNode();
  final socket = NovelSocketService(baseUrl: 'http://localhost', path: '/unused',
      tokenProvider: () => null, userIdProvider: () => null);
  bool exploring = true;
  bool enabled = true;
  @override
  void initState() {
    super.initState();
    focus.addListener(_onFocus);
  }
  void _onFocus() {
    if (focus.hasFocus && exploring) setState(() => exploring = false);
  }
  @override
  void dispose() {
    focus.removeListener(_onFocus);
    focus.dispose();
    text.dispose();
    socket.dispose();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) => MaterialApp(home: Scaffold(
    body: Align(alignment: Alignment.bottomCenter, child: AnimatedContainer(
      duration: const Duration(milliseconds: 320), width: exploring ? 224 : 600,
      child: NovelInputBar(controller: text, focusNode: focus, socketService: socket,
        enabled: enabled, isExploring: exploring, luckyCardActive: false, luckyCardCount: 0,
        onToggleLuckyCard: () {}, onSend: (_) {}),
    )),
  ));
}

void main() {
  testWidgets('Ground stack quantity respects balance and cancellation', (tester) async {
    const coins = NovelInventoryItem(id:'coin',name:'银两',itemType:'currency',quantity:80);
    int? selected;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) =>
        TextButton(onPressed: () async {
          selected = await showNovelItemQuantity(context, coins, action: '放下');
        }, child: const Text('放下'))))));
    await tester.tap(find.text('放下'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '81');
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(selected, isNull);
    await tester.tap(find.text('放下'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '30');
    await tester.pump();
    await tester.tap(find.text('确认放下'));
    await tester.pumpAndSettle();
    expect(selected, 30);
  });

  for (final exploring in [false, true])
  testWidgets('Item picker closes during refresh, exploring=$exploring', (tester) async {
    final game = _SlowInventory()..inventory = const NovelInventoryData(storyItems: [
      NovelInventoryItem(id:'water',name:'淡水',itemType:'quest',quantity:1,raw:{'consume_kind':'drink'}),
      NovelInventoryItem(id:'wood',name:'木材',itemType:'quest',quantity:2),
      NovelInventoryItem(id:'coin',name:'银两',itemType:'currency',quantity:80),
    ]);
    final text = TextEditingController();
    final focus = FocusNode();
    final socket = NovelSocketService(baseUrl:'http://localhost',path:'/unused',tokenProvider:()=>null,userIdProvider:()=>null);
    final drops = <String>[];
    final messages = <String>[];
    final space = find.byKey(const ValueKey('exploration-item-space'));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: NovelItemPlacementTarget(
      canPlace: (point) => point == const Offset(400, 300),
      onPlaced: (item, point) => drops.add(item.id),
      child: Align(
      alignment: Alignment.bottomCenter,
      child: SizedBox(width: exploring ? 224 : null, child: NovelInputBar(controller:text,focusNode:focus,socketService:socket,
        gameController:game,enabled:true,isExploring:exploring,luckyCardActive:false,
        luckyCardCount:0,onToggleLuckyCard:(){},onSend:messages.add)),
    )))));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(4, 4));
    await tester.enterText(find.byType(TextField), "草稿");
    await tester.pumpAndSettle();
    expect(focus.hasFocus, isTrue);
    for (final outside in [false, true, false]) {
      await tester.tap(find.byTooltip('引用物品'));
      await tester.pump();
      if (exploring) await tester.pump(const Duration(milliseconds: 200));
      expect(focus.hasFocus, isFalse);
      expect(text.text, "草稿");
      if (exploring) {
        expect(tester.getCenter(find.text('淡水')).dy, tester.getCenter(find.text('木材')).dy);
        final grid = tester.getRect(find.byType(NovelQuickItemBar));
        final bar = tester.getRect(find.byType(NovelInputBar));
        expect(grid.left, greaterThan(bar.right));
        expect(grid.bottom + 8, closeTo(bar.bottom, 1));
        expect(tester.getCenter(find.byIcon(Icons.close)).dx, greaterThan(grid.right));
      }
      expect(find.byIcon(Icons.close),findsOneWidget);
      if (outside) {
        await tester.tapAt(const Offset(12, 12));
      } else {
        final close = tester.getCenter(find.byIcon(Icons.close));
        await mouse.moveTo(close);
        await tester.pump(const Duration(milliseconds: 650));
        await mouse.down(close);
        await mouse.up();
      }
      if (!game.pending.isCompleted) game.pending.complete();
      await tester.pump();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byIcon(Icons.close),findsNothing);
    }
    if (exploring) {
      await tester.tap(find.byTooltip('引用物品'));
      await tester.pumpAndSettle();
      expect(find.text('背包'), findsNothing);
      expect(space, findsOneWidget);
      game.scenePositionUpdates.value = {'scene_id': 'elsewhere', 'player': {'moving': true}};
      await tester.pumpAndSettle();
      expect(space, findsOneWidget);
      game.scenePositionUpdates.value = {'scene_id': 'beach', 'player': {'moving': true}};
      await tester.pumpAndSettle();
      expect(find.text('背包'), findsNothing);
      game.scenePositionUpdates.value = {};
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('引用物品'));
      await tester.pumpAndSettle();
      final cancel = await tester.startGesture(tester.getCenter(find.text('淡水')));
      await cancel.moveBy(const Offset(-40, 0));
      await tester.pump();
      await cancel.moveTo(tester.getCenter(find.byType(NovelItemCancelTarget)));
      await tester.pump();
      expect(find.text('松开取消'), findsOneWidget);
      await cancel.up();
      await tester.pumpAndSettle();
      expect(drops, isEmpty);
      expect(space, findsOneWidget);
      final gesture = await tester.startGesture(tester.getCenter(find.text('淡水')));
      await gesture.moveBy(const Offset(-32, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('淡水').hitTestable(), findsNothing);
      await gesture.moveTo(const Offset(400, 300));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      AnimatedContainer slot(String id) => tester.widget<AnimatedContainer>(
          find.byKey(ValueKey('pocket-item-$id')));
      Color? outline(String id) => ((slot(id).foregroundDecoration as BoxDecoration).border as Border).top.color;
      final base = slot('water').decoration;
      expect(outline('water'), Colors.transparent);
      expect(drops, ['water']);
      expect(space, findsOneWidget);
      await tester.tap(find.text('淡水'));
      await tester.pumpAndSettle();
      expect(game.interactionItem?.id, 'water');
      expect(find.text('饮用'), findsNothing);
      expect(find.text('×1'), findsNothing);
      expect(find.text('80'), findsOneWidget);
      await tester.tap(find.text('银两'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(game.interactionItem?.id, 'water');
      await tester.tap(find.text('木材'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('全部'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认引用'));
      await tester.pumpAndSettle();
      game.talking(false);
      await tester.pumpAndSettle();
      expect(game.interactionItem, isNull);
      expect(slot('water').decoration, base);
      expect(outline('water'), NovelPalette.accent);
      expect(outline('wood'), NovelPalette.accent);
      expect(outline('coin'), Colors.transparent);
      expect(space, findsOneWidget);
      await tester.tapAt(const Offset(12, 12));
      await tester.pumpAndSettle();
      expect(space, findsNothing);
      expect(find.text('淡水'), findsOneWidget);
      expect(find.text('木材 × 2'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '一起用');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(messages, ['一起用 〔淡水〕〔木材 × 2〕']);
    }
    await mouse.removePointer();
    await tester.pumpWidget(const SizedBox());
    text.dispose();
    focus.dispose();
    game.dispose();
    socket.dispose();
  });

  testWidgets('Death screen uses a text-only action in landscape and portrait', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var continued = 0;
    for (final size in [const Size(844,390),const Size(390,844)]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(MaterialApp(home: NovelDeathView(
        scoreDeduct: 10, onContinue: () => continued++,
      )));
      expect(find.text('你死了'), findsOneWidget);
      expect(find.byType(Icon), findsNothing);
      expect(tester.getCenter(find.text('继续睁眼')).dy, greaterThan(size.height * .75));
      await tester.tap(find.text('继续睁眼'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    expect(continued, 2);
  });
  testWidgets('NPC actions stack vertically and keep their routing', (tester) async {
    final selected=<String>[];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SizedBox(width:158,
      child:NovelNpcActionButtons(onSelected:selected.add)))));
    expect(tester.getCenter(find.text('私聊')).dy,lessThan(tester.getCenter(find.text('行为')).dy));
    await tester.tap(find.text('私聊'));
    await tester.tap(find.text('行为'));
    expect(selected,['private','interaction']);
    expect(tester.takeException(),isNull);
  });
  testWidgets('Only focused nearby speech explains the ground wave', (tester) async {
    final text=TextEditingController(), focus=FocusNode();
    final socket=NovelSocketService(baseUrl:'http://localhost',path:'/unused',tokenProvider:()=>null,userIdProvider:()=>null);
    Widget input(String name)=>MaterialApp(home:Scaffold(body:NovelInputBar(
      controller:text,focusNode:focus,socketService:socket,enabled:true,isExploring:true,
      luckyCardActive:false,luckyCardCount:0,onToggleLuckyCard:(){},onSend:(_){},
      targetActorName:name,targetActorMode:'private')));
    await tester.pumpWidget(input(''));
    final hint=find.text('对附近的人说…');
    expect(hint,findsNothing);
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(hint,findsOneWidget);
    await tester.enterText(find.byType(TextField),'你好');
    await tester.pumpAndSettle();
    expect(hint,findsNothing);
    await tester.enterText(find.byType(TextField),'');
    await tester.pumpWidget(input('小美'));
    await tester.pumpAndSettle();
    expect(hint,findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    text.dispose();focus.dispose();socket.dispose();
  });

  testWidgets('External item selection appears in composer and submits explicit or empty purpose', (tester) async {
    const item = NovelInventoryItem(id:'water',name:'淡水',itemType:'quest',quantity:1);
    final game = _TalkingController()..inventory=const NovelInventoryData(storyItems:[item]);
    final text=TextEditingController();final focus=FocusNode();final sent=<String>[];
    final socket=NovelSocketService(baseUrl:'http://localhost',path:'/unused',tokenProvider:()=>null,userIdProvider:()=>null);
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Align(alignment:Alignment.bottomCenter,
      child:NovelInputBar(controller:text,focusNode:focus,socketService:socket,gameController:game,
        targetActorName:'老郑',targetActorMode:'interaction',enabled:true,luckyCardActive:false,luckyCardCount:0,
        onToggleLuckyCard:(){},onSend:sent.add)))));
    game.referenceInteractionItem(item);
    await tester.pump();
    expect(find.text('淡水'),findsOneWidget);
    await tester.tap(find.byType(TextField));
    tester.testTextInput.enterText('来给你喝吧');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(sent,['来给你喝吧']);
    expect(focus.hasFocus,isFalse);
    game.referenceInteractionItem(item);
    await tester.pump();
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(sent,['来给你喝吧',''],reason:'Empty purpose is resolved authoritatively by item metadata');
    await tester.pumpWidget(const SizedBox.shrink());
    text.dispose();focus.dispose();socket.dispose();game.dispose();
  });

  testWidgets('NPC background response keeps typing focused and preserves unsent draft', (tester) async {
    final game = _TalkingController();
    final text = TextEditingController();
    final focus = FocusNode();
    final sent = <String>[];
    final socket = NovelSocketService(baseUrl:'http://localhost',path:'/unused',
      tokenProvider:()=>null,userIdProvider:()=>null);
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Align(alignment:Alignment.bottomCenter,
      child:NovelInputBar(controller:text,focusNode:focus,socketService:socket,gameController:game,
        enabled:true,luckyCardActive:false,luckyCardCount:0,onToggleLuckyCard:(){},onSend:sent.add)))));
    await tester.tap(find.byType(TextField));
    await tester.pump();
    game.talking(true);
    await tester.pump();
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isTrue);
    expect(focus.hasFocus, isTrue);
    tester.testTextInput.enterText('你好，wasd，我想看看潮池');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(text.text,'你好，wasd，我想看看潮池');
    expect(sent,isEmpty);
    expect(focus.hasFocus,isTrue);
    game.talking(false);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(sent,['你好，wasd，我想看看潮池']);
    expect(focus.hasFocus,isFalse);
    await tester.pump(const Duration(milliseconds:400));
    expect(focus.hasFocus,isFalse,reason:'Sending must not schedule automatic refocus');
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(focus.hasFocus,isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    text.dispose();focus.dispose();socket.dispose();game.dispose();
  });

  testWidgets('Rejected submission keeps draft and explains why instead of silently clearing it', (tester) async {
    final text=TextEditingController();final focus=FocusNode();
    final socket=NovelSocketService(baseUrl:'http://localhost',path:'/unused',tokenProvider:()=>null,userIdProvider:()=>null);
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Align(alignment:Alignment.bottomCenter,
      child:NovelInputBar(controller:text,focusNode:focus,socketService:socket,
        enabled:true,luckyCardActive:false,luckyCardCount:0,onToggleLuckyCard:(){},
        onSend:(_){throw StateError('角色正在回应，请稍后再发送');})))));
    await tester.tap(find.byType(TextField));
    tester.testTextInput.enterText('等等，我有话要说');await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);await tester.pump();
    expect(text.text,'等等，我有话要说');
    expect(focus.hasFocus,isTrue);
    expect(find.textContaining('角色正在回应'),findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    text.dispose();focus.dispose();socket.dispose();
  });

  testWidgets('Mouse click on send submits the typed story without needing Enter', (tester) async {
    tester.view.physicalSize=const Size(1200,900);tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
    final text=TextEditingController();final focus=FocusNode();final sent=<String>[];
    final socket=NovelSocketService(baseUrl:'http://localhost',path:'/unused',tokenProvider:()=>null,userIdProvider:()=>null);
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Align(alignment:Alignment.bottomCenter,
      child:SizedBox(width:900,child:NovelInputBar(controller:text,focusNode:focus,socketService:socket,
        enabled:true,luckyCardActive:false,luckyCardCount:0,onToggleLuckyCard:(){},onSend:sent.add))))));
    await tester.tap(find.byType(TextField));
    tester.testTextInput.enterText('我想继续刚才的剧情');await tester.pumpAndSettle();
    final click=await tester.startGesture(tester.getCenter(find.byIcon(Icons.arrow_upward_rounded)),kind:PointerDeviceKind.mouse);
    await tester.pump(const Duration(milliseconds:180));await click.up();await tester.pump();
    expect(sent,['我想继续刚才的剧情']);
    expect(text.text,isEmpty);
    expect(focus.hasFocus,isFalse);
    await tester.pumpWidget(const SizedBox.shrink());text.dispose();focus.dispose();socket.dispose();
  });

  testWidgets('Target mode label and placeholder distinguish interaction and private speech', (tester) async {
    final text=TextEditingController();
    final focus=FocusNode();
    final socket=NovelSocketService(baseUrl:'http://localhost',path:'/unused',
      tokenProvider:()=>null,userIdProvider:()=>null);
    Widget input(String mode) => MaterialApp(home:Scaffold(body:Align(alignment:Alignment.bottomCenter,
      child:NovelInputBar(controller:text,focusNode:focus,socketService:socket,
        enabled:true,luckyCardActive:false,luckyCardCount:0,onToggleLuckyCard:(){},onSend:(_){},
        targetActorName:'郑海生',targetActorMode:mode,
        targetActorPlaceholder:mode=='interaction' ? '对郑海生做什么？' : '对郑海生说…'))));
    await tester.pumpWidget(input('interaction'));
    await tester.pumpAndSettle();
    expect(find.text('行为'),findsOneWidget);
    expect(find.text('对郑海生做什么？'),findsOneWidget);
    await tester.pumpWidget(input('private'));
    await tester.pumpAndSettle();
    expect(find.text('私聊'),findsOneWidget);
    expect(find.text('对郑海生说…'),findsOneWidget);
    expect(find.text('行为'),findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    text.dispose();focus.dispose();socket.dispose();
  });
  testWidgets('First tap opens an input connection through the exploration transition', (tester) async {
    await tester.pumpWidget(const _InputHost());
    final host = tester.state<_InputHostState>(find.byType(_InputHost));
    // Browsers can render a frame between pointer-down and pointer-up.
    // Switching scenes on pointer-down moves the field before its tap completes.
    final gesture = await tester.startGesture(tester.getCenter(find.byType(TextField)));
    await tester.pump();
    expect(host.exploring, isTrue, reason: 'Do not move the input before its tap completes');
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(host.exploring, isFalse);
    expect(host.focus.hasFocus, isTrue);
    expect(tester.testTextInput.hasAnyClients, isTrue);
    tester.testTextInput.enterText('检查礁石');
    await tester.pump();
    expect(host.text.text, '检查礁石');
    expect(host.focus.hasFocus, isTrue);
    await tester.tapAt(const Offset(12, 12));
    await tester.pump();
    expect(host.focus.hasFocus, isFalse);
    expect(tester.testTextInput.hasAnyClients, isFalse);
    expect(host.text.text, '检查礁石');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
