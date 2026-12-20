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
  void referenceInteractionItem(NovelInventoryItem? item) {
    interactionItem = item;
    notifyListeners();
  }
  void talking(bool value) { isSceneTalking = value; notifyListeners(); }
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _SlowInventory extends _TalkingController {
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
  testWidgets('Story item picker closes cleanly while refreshing and on outside taps', (tester) async {
    final game = _SlowInventory();
    final text = TextEditingController();
    final focus = FocusNode();
    final socket = NovelSocketService(baseUrl:'http://localhost',path:'/unused',tokenProvider:()=>null,userIdProvider:()=>null);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Align(
      alignment: Alignment.bottomCenter,
      child: NovelInputBar(controller:text,focusNode:focus,socketService:socket,
        gameController:game,enabled:true,isExploring:false,luckyCardActive:false,
        luckyCardCount:0,onToggleLuckyCard:(){},onSend:(_){}),
    ))));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(4, 4));
    await tester.enterText(find.byType(TextField), "草稿");
    await tester.pumpAndSettle();
    expect(focus.hasFocus, isTrue);
    for (final outside in [false, true, false]) {
      await tester.tap(find.byTooltip('引用物品'));
      await tester.pump();
      expect(focus.hasFocus, isFalse);
      expect(text.text, "草稿");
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
