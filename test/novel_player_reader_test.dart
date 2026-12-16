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
  int get textSpeedCps => 0;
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
  for (final incremental in [true,false]) {
    test('player input remains first and final save does not lose NPC reply: incremental=$incremental', () async {
      final backend=_Backend(); final controller=make(backend);
      final pending=controller.sendPlayerMessage('门后面有什么？');
      expect(controller.sentences.single.text,'门后面有什么？');
      expect(controller.sentences.single.isProtagonist,isTrue);
      expect(controller.sentences.single.storySourceEndSegment,-1);
      if (incremental) {
        backend.events.add(const NovelStreamEvent(type:NovelStreamEventType.speakerSentence,
          messageId:'10',sentenceItems:[reply],raw:{'sentence_index':0}));
        await Future<void>.delayed(Duration.zero);
        expect(controller.sentences.map((s)=>s.text),['门后面有什么？',reply.text]);
      }
      backend.events.add(const NovelStreamEvent(type:NovelStreamEventType.messageSaved,
          messageId:'10',content:'门已经打开了，跟我来。',sentenceItems:[reply]));
      await backend.events.close(); await pending;
      expect(controller.sentences.map((s)=>s.text),['门后面有什么？',reply.text]);
      expect(controller.currentSentenceIndex,0);
      controller.goNext(); expect(controller.currentSentence?.text,reply.text);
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
    expect(find.text('比想象中空。'),findsOneWidget);
    controller.sentences=const [NovelSentence(text:'她走到窗边。',type:'narration')];
    await tester.pumpWidget(const SizedBox()); await show();
    expect(find.byKey(const ValueKey('novel-tts-speaker')),findsNothing);
    expect(find.text('她走到窗边。'),findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();input.dispose();focus.dispose();await backend.events.close();
  });
  test('restored history shows original input but hides system commands and duplicate model echoes', () async {
    final backend=_Backend(); final controller=make(backend);
    for (final command in [false,true]) {
      controller.messages=[
        NovelMessage(id:'9',role:NovelMessageRole.user,content:command?'（继续剧情）':'门后面有什么？'),
        const NovelMessage(id:'10',role:NovelMessageRole.assistant,content:'门已经打开了，跟我来。',sentenceItems:[reply]),
      ];
      await controller.cancelGeneration();
      expect(controller.sentences.length,command?1:2);
      expect(controller.sentences.last.text,reply.text);
    }
    controller.messages=[
      const NovelMessage(id:'9',role:NovelMessageRole.user,content:'门后面有什么？'),
      const NovelMessage(id:'10',role:NovelMessageRole.assistant,content:'门后面有什么？',sentenceItems:[
        NovelSentence(text:'门后面有什么？',type:'dialogue',isProtagonist:true),reply]),
    ];
    await controller.cancelGeneration();
    expect(controller.sentences.where((s)=>s.text=='门后面有什么？').length,1);
    controller.dispose(); await backend.events.close();
  });
  testWidgets('player dialogue text and bubble are centered with no portrait switch', (tester) async {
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
    expect(find.byType(Image),findsNothing);
    final bubble=find.descendant(of:panel,matching:find.byType(CustomPaint));
    expect(bubble,findsOneWidget);
    final rect=tester.getRect(bubble);
    expect(rect.width, lessThan(300), reason:'A short line must not occupy the full dialogue cap');
    final label=find.descendant(of:panel,matching:find.text('你'));
    expect(label,findsOneWidget);
    expect(tester.getRect(label).right,closeTo(rect.right-4,3));
    expect(find.text('陆昭：'),findsNothing);
    expect(rect.center.dx,closeTo(tester.view.physicalSize.width/tester.view.devicePixelRatio/2,1));
    final texts=tester.widgetList<RichText>(find.descendant(of:panel,matching:find.byType(RichText)));
    expect(texts.any((t)=>t.text.toPlainText()=='门后面有什么？'&&t.textAlign==TextAlign.center),isTrue);
    expect(tester.takeException(),isNull);
    await tester.pumpWidget(const SizedBox()); controller.dispose();text.dispose();focus.dispose();await backend.events.close();
  });
}
