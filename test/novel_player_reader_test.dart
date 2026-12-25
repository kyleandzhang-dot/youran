import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_backend.dart';
import 'package:youran_ai/features/novel/novel_bgm_service.dart';
import 'package:youran_ai/features/novel/novel_game_controller.dart';
import 'package:youran_ai/features/novel/novel_models.dart';
import 'package:youran_ai/features/novel/novel_settings_service.dart';
import 'package:youran_ai/features/novel/novel_socket_service.dart';
import 'package:youran_ai/features/novel/novel_widgets.dart';
import 'package:youran_ai/features/novel/novel_stage_view.dart';

class _Backend implements NovelBackend {
  final events=StreamController<NovelStreamEvent>.broadcast();
  @override
  Stream<NovelStreamEvent> sendMessageStream(NovelSendRequest request)=>events.stream;
  @override
  Future<void> markMessageRead(String scenarioId,String messageId) async {}
  @override
  Future<void> cancelActiveStream() async {}
  @override
  Future<void> close() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Socket implements NovelSocketService {
  @override
  Future<void> dispose() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Bgm implements NovelBgmService {
  @override
  Future<void> stopTypingSound() async {}
  @override
  Future<void> dispose() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Settings extends ChangeNotifier implements NovelSettingsService {
  @override
  bool storyIllustrations = true;
  @override
  int textSpeedCps = 0;
  @override
  bool get typingSoundEnabled => false;
  @override
  double get fontSize => 13;
  @override
  String get fontFamily => '';
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const reply=NovelSentence(text:'门已经打开了，跟我来。',type:'dialogue',speakerName:'老郑',storySourceStartSegment:0,storySourceEndSegment:0);
  NovelGameController make(_Backend backend)=>NovelGameController(scenarioId:'1',sessionId:'1',
    backend:backend,socket:_Socket(),bgm:_Bgm(),settings:_Settings());
  test('进屋后提示已发现的异地线索 不覆盖主线或激活事件', () async {
    final backend = _Backend();
    final c = make(backend);
    c.currentGoal = '自由探索';
    c.eventBoard = {'choices': [
      {'id':'a','scene':'街口','goal':'找守卫','paused':true},
      {'id':'b','scene':'河边','goal':'询问船夫'},
      {'id':'c','scene':'药铺门前','goal':'问掌柜为何拒收。','remaining':91},
    ]};
    expect(c.readerGoal,'可去药铺门前  问掌柜为何拒收');
    expect(c.currentGoalNodeId,isEmpty);
    c.eventBoard['lead'] = {'scene':'茶棚','goal':'打听封包来历'};
    expect(c.readerGoal, '茶棚  打听封包来历');
    expect(c.currentGoalNodeId,isEmpty);
    c.eventBoard['focus']='b';
    expect(c.readerGoal,'可去河边  询问船夫');
    c.currentGoal='查验药屉';
    expect(c.readerGoal,'查验药屉');
    expect(c.goalHeadline, '查验药屉');
    c.currentGoal = '询问石奎拒收的原因。还可以向附近的其他采药人打听消息。';
    expect(c.goalHeadline, '询问石奎拒收的原因');
    expect(c.readerGoal, contains('其他采药人'));
    c.currentGoalNodeId = 'shop';
    c.eventBoard = {'choices': [{'id': 'shop', 'title': '药铺拒收', 'goal': c.currentGoal}]};
    expect(c.goalHeadline, '药铺拒收');
    c.dispose();await backend.events.close();
  });
  for (final incremental in [true,false]) {
    test('reader starts with NPC reply and keeps user input in history: incremental=$incremental', () async {
      final backend=_Backend(); final controller=make(backend);
      final pending=controller.sendPlayerMessage('门后面有什么？');
      expect(controller.sentences,isEmpty);
      expect(controller.messages.first.content,'门后面有什么？');
      if (incremental) {
        backend.events.add(const NovelStreamEvent(type:NovelStreamEventType.speakerSentence,
          messageId:'10',sentenceItems:[reply],raw:{'sentence_index':0}));
        await Future<void>.delayed(Duration.zero);
        expect(controller.sentences.map((s)=>s.text),[reply.text]);
      }
      backend.events.add(const NovelStreamEvent(type:NovelStreamEventType.messageSaved,
          messageId:'10',content:'门已经打开了，跟我来。',sentenceItems:[reply]));
      await backend.events.close(); await pending;
      expect(controller.sentences.map((s)=>s.text),[reply.text]);
      expect(controller.currentSentenceIndex,0);
      controller.rewindReader(); expect(controller.currentSentence?.text,reply.text);
      controller.dispose();
    });
  }
  test('final Speaker snapshot corrects streamed narration without storyboard metadata', () async {
    final backend=_Backend(); final controller=make(backend);
    final pending=controller.sendPlayerMessage('继续');
    backend.events.add(const NovelStreamEvent(type:NovelStreamEventType.speakerSentence,
      messageId:'10',sentenceItems:[NovelSentence(text:'跟我来。',type:'narration',
        storySourceStartSegment:0,storySourceEndSegment:0)],raw:{'sentence_index':0}));
    await Future<void>.delayed(Duration.zero);
    backend.events.add(const NovelStreamEvent(type:NovelStreamEventType.messageSaved,
      messageId:'10',content:'跟我来。',sentenceItems:[NovelSentence(text:'跟我来。',type:'dialogue',
        speakerName:'老郑',characterId:'6',storySourceStartSegment:0,storySourceEndSegment:0)]));
    await backend.events.close(); await pending;
    expect(controller.sentences.last.isNarration,isFalse);
    expect(controller.sentences.last.speakerName,'老郑');
    controller.dispose();
  });
  testWidgets('地图开场逐字显示并同步到镜头 不重复绘制旧对白', (tester) async {
    final backend = _Backend();
    final controller = make(backend);
    (controller.settings as _Settings).textSpeedCps = 20;
    controller.messages = const [NovelMessage(id: '42', role: NovelMessageRole.assistant,
      content: '开场', customAttributes: {'is_prologue': true, 'presentation': 'map'})];
    controller.sentences = const [reply, NovelSentence(text: '随后门关上了')];
    final screen = StageScreen();
    final input = TextEditingController();
    final focus = FocusNode();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: NovelDialogPanel(
      stageScreen: screen, controller: controller, textController: input, focusNode: focus,
      onSend: (_) {}, onContinue: () {}, onForceContinue: () {}, onOpenChoices: () {},
      onOpenInventory: () {}, onOpenCharacters: () {}, onOpenJourney: () {}, onRevert: () {},
    ))));
    await tester.pump(const Duration(milliseconds: 200));
    expect(screen.line.value?.visible, isEmpty);
    await tester.pump(const Duration(milliseconds: 170));
    expect(screen.line.value?.name, '老郑');
    expect(screen.line.value?.visible, '门');
    expect(find.byKey(const ValueKey('novel-dialogue-speaker')), findsNothing);
    await tester.tapAt(const Offset(330, 260));
    await tester.pump();
    expect(screen.line.value?.visible, '门已经打开了 跟我来');
    expect(controller.currentSentenceIndex, 0);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    screen.dispose();
    input.dispose();
    focus.dispose();
    await backend.events.close();
  });
  testWidgets('spoken dialogue retains speaker bubble while narration stays a subtitle', (tester) async {
    final backend=_Backend(); final controller=make(backend);
    controller.tts.setEnabled(true);
    controller.sentences=const [NovelSentence(text:'比想象中空。',type:'dialogue',speakerName:'廖志玲',characterId:'5')];
    final input=TextEditingController(); final focus=FocusNode();
    Future<void> show() async {
      await tester.pumpWidget(MaterialApp(home:Scaffold(body:NovelDialogPanel(
        controller:controller,textController:input,focusNode:focus,
        onSend:(_){},onContinue:(){},onForceContinue:(){},onOpenChoices:(){},
        onOpenInventory:(){},onOpenCharacters:(){},onOpenJourney:(){},onRevert:(){},onOpenPortrait:(){},
      ))));
      await tester.pump(); await tester.pump(const Duration(seconds:1));
    }
    await show();
    expect(find.byKey(const ValueKey('novel-tts-speaker')),findsOneWidget);
    expect(find.text('廖志玲'),findsOneWidget);
    expect(find.text('比想象中空'),findsOneWidget);
    controller.sentences=const [NovelSentence(text:'她走到窗边。',type:'narration')];
    await tester.pumpWidget(const SizedBox()); await show();
    expect(find.byKey(const ValueKey('novel-tts-speaker')),findsNothing);
    expect(find.text('她走到窗边'),findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();input.dispose();focus.dispose();await backend.events.close();
  });
  test('restored reader omits user input, commands and duplicate model echoes', () async {
    final backend=_Backend(); final controller=make(backend);
    for (final command in [false,true]) {
      controller.messages=[
        NovelMessage(id:'9',role:NovelMessageRole.user,content:command?'（继续剧情）':'门后面有什么？'),
        const NovelMessage(id:'10',role:NovelMessageRole.assistant,content:'门已经打开了，跟我来。',sentenceItems:[reply]),
      ];
      await controller.cancelGeneration();
      expect(controller.sentences.length,1);
      expect(controller.sentences.last.text,reply.text);
    }
    controller.messages=[
      const NovelMessage(id:'9',role:NovelMessageRole.user,content:'门后面有什么？'),
      const NovelMessage(id:'10',role:NovelMessageRole.assistant,content:'门后面有什么？',sentenceItems:[
        NovelSentence(text:'门后面有什么？',type:'dialogue',isProtagonist:true),reply]),
    ];
    await controller.cancelGeneration();
    expect(controller.sentences.single.text,reply.text);
    expect(controller.sentences.single.sourceItemIndices,[1]);
    expect(controller.messages.last.sentenceItems.first.text,'门后面有什么？');
    controller.dispose(); await backend.events.close();
  });
  test('只去掉开头复述 保留旁白 NPC 引用及主角新台词', () async {
    final backend=_Backend(); final controller=make(backend);
    controller.messages=const [
      NovelMessage(id:'9',role:NovelMessageRole.user,content:'走吗'),
      NovelMessage(id:'10',role:NovelMessageRole.assistant,content:'',sentenceItems:[
        NovelSentence(text:'“走吗？”',type:'dialogue',isProtagonist:true,leadingNarration:'风停了。'),
        NovelSentence(text:'走吗？',type:'dialogue',speakerName:'老郑'),
        NovelSentence(text:'我带路。',type:'dialogue',isProtagonist:true),
      ]),
    ];
    await controller.cancelGeneration();
    expect(controller.sentences.map((s)=>s.text),['风停了。','走吗？','我带路。']);
    expect(controller.sentences.first.isNarration,isTrue);
    controller.dispose(); await backend.events.close();
  });
  testWidgets('行动仅在本轮最后一页出现 保留自由输入', (tester) async {
    final backend = _Backend();
    final controller = make(backend);
    controller.sentences = const [NovelSentence(text:'门虚掩着。'),reply];
    controller.choices = [
      for (final text in ['推开门','观察门缝'])
        NovelChoice.fromDynamic({'type':'action','source':'writer','text':text}),
    ];
    final input = TextEditingController();
    final focus = FocusNode();
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:ListenableBuilder(listenable:controller, builder:(_,__)=>NovelDialogPanel(
      controller:controller,textController:input,focusNode:focus,
      onSend:(_){},onContinue:(){},onForceContinue:(){},onOpenChoices:(){},
      onOpenInventory:(){},onOpenCharacters:(){},onOpenJourney:(){},onRevert:(){},onOpenPortrait:(){},
    )))));
    await tester.pumpAndSettle();
    expect(find.byType(NovelChoiceDock),findsNothing);
    await tester.tap(find.text('门虚掩着',findRichText:true));
    await tester.pumpAndSettle();
    expect(controller.currentSentenceIndex,1);
    expect(find.byType(NovelChoiceDock),findsOneWidget);
    expect(find.byType(EditableText),findsWidgets);
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.takeException(),isNull);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();input.dispose();focus.dispose();await backend.events.close();
  });
  testWidgets('耳机旁回放从第一页开始 每页重新打字且不改原文', (tester) async {
    final backend = _Backend();
    final controller = make(backend);
    controller.sentences = const [
      NovelSentence(text: '第一段文字正在出现。'),
      NovelSentence(text: '第二段文字正在出现。'),
    ];
    controller.currentSentenceIndex = 1;
    final input = TextEditingController();
    final focus = FocusNode();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: NovelDialogPanel(
      controller:controller, textController:input, focusNode:focus,
      onSend:(_){},onContinue:(){},onForceContinue:(){},onOpenChoices:(){},
      onOpenInventory:(){},onOpenCharacters:(){},onOpenJourney:(){},onRevert:(){},onOpenPortrait:(){},
    ))));
    await tester.pumpAndSettle();
    final replay = find.byTooltip('从第一页回放');
    expect(tester.getCenter(replay).dx - tester.getCenter(find.byTooltip('开启阅读')).dx,44);
    await tester.tap(replay);
    await tester.pump();
    expect(controller.currentSentenceIndex,0);
    for (final part in ['第一','第二']) {
      for (var i=0;i<4;i++) { await tester.pump(const Duration(milliseconds:40)); }
      expect(find.textContaining(part,findRichText:true),findsOneWidget);
      final complete = find.text('${part}段文字正在出现',findRichText:true);
      expect(complete,findsNothing);
      await tester.pumpAndSettle();
      expect(complete,findsOneWidget);
      if (part=='第一') {
        await tester.tap(complete);
        await tester.pump();
        expect(controller.currentSentenceIndex,1);
      }
    }
    expect(controller.sentences.first.text,'第一段文字正在出现。');
    await tester.pumpWidget(const SizedBox());
    controller.dispose();input.dispose();focus.dispose();await backend.events.close();
  });
  testWidgets('player dialogue and small right portrait are centered together', (tester) async {
    final backend=_Backend(); final controller=make(backend);
    controller.sentences=const [NovelSentence(text:'陆昭：门后面有什么？',type:'dialogue',speakerName:'陆昭：',isProtagonist:true,
      portraitUrl:'https://example.test/player.png')];
    final text=TextEditingController(); final focus=FocusNode();
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:NovelDialogPanel(
      controller:controller,textController:text,focusNode:focus,onSend:(_){},onContinue:(){},onForceContinue:(){},
      onOpenChoices:(){},onOpenInventory:(){},onOpenCharacters:(){},onOpenJourney:(){},onRevert:(){},onOpenPortrait:(){},
    ))));
    await tester.pump(); await tester.pump(const Duration(seconds:1));
    final panel=find.byKey(const ValueKey('novel-illustrated-dialogue'));
    expect(panel,findsOneWidget);
    expect(find.byTooltip('形象'),findsNothing);
    final bust=find.byKey(const ValueKey('novel-speaker-bust'));
    expect(bust,findsOneWidget);
    expect(tester.getSize(bust).height,lessThanOrEqualTo(108));
    final bubble=find.descendant(of:panel,matching:find.byType(CustomPaint));
    expect(bubble,findsOneWidget);
    final rect=tester.getRect(bubble);
    expect(rect.width, lessThan(300), reason:'A short line must not occupy the full dialogue cap');
    final label=find.descendant(of:panel,matching:find.text('你'));
    expect(label,findsOneWidget);
    expect(tester.getRect(label).right,closeTo(rect.right-4,3));
    expect(find.text('陆昭：'),findsNothing);
    expect(controller.sentences.single.text,'陆昭：门后面有什么？');
    expect(tester.getRect(bust).left,greaterThan(rect.right));
    expect(rect.expandToInclude(tester.getRect(bust)).center.dx,closeTo(tester.view.physicalSize.width/tester.view.devicePixelRatio/2,1));
    final texts=tester.widgetList<RichText>(find.descendant(of:panel,matching:find.byType(RichText)));
    expect(texts.any((t)=>t.text.toPlainText()=='门后面有什么'&&t.textAlign==TextAlign.center),isTrue);
    expect(tester.takeException(),isNull);
    await tester.pumpWidget(const SizedBox()); controller.dispose();text.dispose();focus.dispose();await backend.events.close();
  });
}
