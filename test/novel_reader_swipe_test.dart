import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_backend.dart';
import 'package:youran_ai/features/novel/novel_bgm_service.dart';
import 'package:youran_ai/features/novel/novel_game_controller.dart';
import 'package:youran_ai/features/novel/novel_models.dart';
import 'package:youran_ai/features/novel/novel_settings_service.dart';
import 'package:youran_ai/features/novel/novel_socket_service.dart';
import 'package:youran_ai/features/novel/novel_widgets.dart';

class _Backend implements NovelBackend {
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
  double _fontSize = 13;

  void changeFontSize(double size) {
    _fontSize = size;
    notifyListeners();
  }

  @override
  int get textSpeedCps => 0;
  @override
  bool get typingSoundEnabled => false;
  @override
  double get fontSize => _fontSize;
  @override
  String get fontFamily => '';
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  test('Landscape entry clears the joystick and fits short phones', () {
    for (final size in [const Size(568, 320), const Size(844, 390)]) {
      final viewport = NovelViewportMetrics.fromMediaQuery(MediaQueryData(size: size));
      final bottom = size.height - (size.width == 844 ? 21.0 : 0.0);
      final joystickTop = bottom - viewport.joystickBottom - NovelViewportMetrics.joystickSize;
      final entryBottom = bottom - viewport.landscapeEntryBottom;
      expect(joystickTop - entryBottom, closeTo(12, .01));
      expect(entryBottom - 52, greaterThan(viewport.topHudHeight));
    }
  });

  testWidgets('Portrait controls and story text share a centered layout', (tester) async {
    const size = Size(390, 844);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final portrait = NovelViewportMetrics.fromMediaQuery(const MediaQueryData(size: size));
    expect(portrait.joystickLeft + NovelViewportMetrics.joystickSize / 2, 195);
    final wide = NovelViewportMetrics.fromMediaQuery(const MediaQueryData(size: Size(844, 390)));
    expect(wide.joystickLeft, 84);
    expect(wide.readingInset, 0);
    final controller = NovelGameController(
      scenarioId: '1', sessionId: '1', backend: _Backend(), socket: _Socket(),
      bgm: _Bgm(), settings: _Settings(),
    )..isInitialized = true
     ..sentences = const [NovelSentence(text: '海面很平静。')];
    final input = TextEditingController();
    final focus = FocusNode();
    for (final exploring in [false, true]) {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: SafeArea(
        minimum: const EdgeInsets.fromLTRB(14, 47, 14, 34),
        child: NovelDialogPanel(
          controller: controller, textController: input, focusNode: focus,
          isExploring: exploring, active: !exploring,
          onSend: (_) {}, onContinue: () {}, onForceContinue: () {},
          onOpenChoices: () {}, onOpenInventory: () {}, onOpenCharacters: () {},
          onOpenJourney: () {}, onRevert: () {},
        ),
      ))));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final bar = tester.getRect(find.byType(NovelInputBar));
      expect(bar.center.dx, closeTo(195, .5));
      if (exploring) {
        expect(bar.top, greaterThan(size.height - 34 - portrait.joystickBottom));
      } else {
        final prose = find.text('海面很平静', findRichText: true);
        expect(tester.getBottomLeft(prose.first).dy, lessThan(bar.top - 24));
      }
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 350));
    controller.tts.dispose();
    controller.dispose();
    input.dispose();
    focus.dispose();
  });

  for (final landscape in [false, true]) {
    testWidgets(
      landscape
          ? 'Short landscape limits narration around dialogue to three lines'
          : 'A narrow reader measures four lines with accessibility text scaling',
      (tester) async {
        tester.view.physicalSize =
            landscape ? const Size(820, 410) : const Size(440, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final settings = _Settings();
        final controller = NovelGameController(
          scenarioId: '1',
          sessionId: '1',
          backend: _Backend(),
          socket: _Socket(),
          bgm: _Bgm(),
          settings: settings,
        );
        final opening = List.filled(115, '甲').join();
        final ending = List.filled(23, '乙').join();
        final narration = '[$opening]。\n$ending。';
        controller.sentences = [
          if (landscape)
            NovelSentence(
              type: 'dialogue',
              speakerName: '守卫',
              text: '到了。',
              leadingNarration: narration,
              trailingNarration: '风停了。',
            )
          else
            NovelSentence(text: narration),
          const NovelSentence(text: '下一段。'),
        ];
        final input = TextEditingController();
        final focus = FocusNode();
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: Builder(builder: (context) {
              return MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: const TextScaler.linear(1.5),
                ),
                child: Center(
                  child: SizedBox(
                    width: landscape ? 460 : 286,
                    child: AnimatedBuilder(
                      animation: controller,
                      builder: (context, _) => NovelDialogPanel(
                        controller: controller,
                        textController: input,
                        focusNode: focus,
                        onSend: (_) {},
                        onContinue: () {},
                        onForceContinue: () {},
                        onOpenChoices: () {},
                        onOpenInventory: () {},
                        onOpenCharacters: () {},
                        onOpenJourney: () {},
                        onRevert: () {},
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ));
        await tester.pump();

        final prose = find.byWidgetPredicate((widget) {
          if (widget is! RichText) return false;
          final value = widget.text.toPlainText();
          return value.contains('甲') || value.contains('乙');
        });
        final combined = StringBuffer();
        for (var page = 0; page < 20 && prose.evaluate().isNotEmpty; page++) {
          expect(controller.currentSentenceIndex, 0);
          var lineCount = 0;
          final paragraphs = tester.renderObjectList<RenderParagraph>(prose);
          for (final paragraph in paragraphs) {
            expect(paragraph.textAlign, TextAlign.center);
            combined.write(paragraph.text.toPlainText());
            final painter = TextPainter(
              text: paragraph.text,
              textAlign: paragraph.textAlign,
              textScaler: paragraph.textScaler,
              textDirection: paragraph.textDirection,
            )..layout(maxWidth: paragraph.size.width);
            lineCount += painter.computeLineMetrics().length;
            painter.dispose();
          }
          expect(lineCount, inInclusiveRange(1, landscape ? 3 : 4));
          await tester.tap(prose.last);
          await tester.pumpAndSettle();
        }
        expect(combined.toString().replaceAll(' ', ''), '$opening$ending');
        if (landscape) {
          expect(controller.currentSentenceIndex, 0);
          final speech = find.text('到了', findRichText: true);
          expect(speech, findsOneWidget);
          settings.changeFontSize(18);
          await tester.pumpAndSettle();
          expect(speech, findsOneWidget);
          await tester.tap(speech);
          await tester.pumpAndSettle();
          expect(find.text('风停了', findRichText: true), findsOneWidget);
          _expectCenteredText(tester, '风停了');
        } else {
          expect(controller.currentSentenceIndex, 1);
          _expectCenteredText(tester, '下一段');
        }

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 350));
        controller.tts.dispose();
        controller.dispose();
        input.dispose();
        focus.dispose();
      },
    );
  }

  for (final mode in [
    'normal', 'target', 'audio', 'exploring', 'inactive', 'storyboard', 'unknown',
  ]) {
    testWidgets('Horizontal reading swipe: $mode', (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final settings = _Settings();
      final controller = NovelGameController(
        scenarioId: '1',
        sessionId: '1',
        backend: _Backend(),
        socket: _Socket(),
        bgm: _Bgm(),
        settings: settings,
      );
      controller.sentences = const [
        NovelSentence(text: '海面很平静。'),
        NovelSentence(text: '你走到礁石旁。'),
      ];
      if (mode == 'unknown') {
        controller.sentences = [
          NovelSentence.fromJson({
            'type': 'narration',
            'speakerReason': 'speaker_unresolved_to_narration',
            'currentSentence': '不好意思，这种事我不行。',
          }),
          const NovelSentence(text: '你走到礁石旁。'),
        ];
      }
      if (mode == 'storyboard') {
        const items = [
          NovelSentence(
            text: '他还是客气了。',
            type: 'dialogue',
            speakerName: '老郑',
            storySourceStartSegment: 0,
            storySourceEndSegment: 0,
          ),
          NovelSentence(
            text: '他把瓷杯放回桌上。',
            type: 'dialogue',
            speakerName: '小陈',
            storySourceStartSegment: 1,
            storySourceEndSegment: 1,
          ),
          NovelSentence(
            text: '他又推开了身旁的窗。',
            type: 'dialogue',
            speakerName: '小陈',
            storySourceStartSegment: 2,
            storySourceEndSegment: 2,
            storyDisplaySegment: 2,
          ),
          NovelSentence(
            text: '继续说吧。',
            type: 'dialogue',
            speakerName: '老郑',
            storySourceStartSegment: 3,
            storySourceEndSegment: 3,
          ),
        ];
        final message = NovelMessage(
          id: '10',
          role: NovelMessageRole.assistant,
          content: '他还是客气了。',
          sentenceItems: items,
          customAttributes: {
            'storyboard': {
              'sheets': [
                {
                  'sheet_index': 1,
                  'image_url': 'https://example.test/comic.png',
                  'storyboard': {
                    'panel_layout': 'grid_2x2',
                    'shots': [
                      for (var i = 0; i < 4; i++)
                        {
                          'shot_id': i + 1,
                          'panel_index': i,
                          'reveal_after_segment': i,
                        },
                    ],
                  },
                },
              ],
            },
          },
        );
        controller.messages = [message];
        controller.sentences = controller.parser.buildSentences(
          message: message,
          isGenerating: false,
        );
        expect(controller.sentences.length, 4);
        // Previously composed history can still contain several source beats.
        final parsed = controller.sentences;
        controller.sentences = [
          parsed[0],
          parsed[1].copyWith(
            text: '${parsed[1].text}\n${parsed[2].text}',
            storySourceEndSegment: 2,
            storyDisplaySegment: 2,
          ),
          parsed[3],
        ];
      }
      // Enable the display mode without starting network audio in this gesture test.
      if (mode == 'audio') controller.tts.setEnabled(true);
      final text = TextEditingController();
      final focus = FocusNode();
      var target = mode == 'target' ? '老郑' : '';
      var cleared = 0;
      var settingsOpened = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return Stack(children: [
                  Positioned(top: 0, right: 0, child: IconButton(
                    key: const ValueKey('test-settings'), icon: const Icon(Icons.settings),
                    onPressed: () {
                      settingsOpened++;
                      showDialog<void>(context:context,builder:(dialogContext)=>AlertDialog(
                        title:const Text('设置已打开'), actions:[TextButton(
                          onPressed:()=>Navigator.of(dialogContext).pop(),child:const Text('返回游戏'))]));
                    },
                  )),
                  AnimatedBuilder(
                  animation: controller,
                  builder: (context, _) => NovelDialogPanel(
                    controller: controller,
                    textController: text,
                    focusNode: focus,
                    active: mode != 'inactive' && mode != 'exploring',
                    isExploring: mode == 'exploring',
                    targetActorName: target,
                    onClearTargetActor: () => setState(() {
                      target = '';
                      cleared++;
                    }),
                    onSend: (_) {},
                    onContinue: () {},
                    onForceContinue: () {},
                    onOpenChoices: () {},
                    onOpenInventory: () {},
                    onOpenCharacters: () {},
                    onOpenJourney: () {},
                    onRevert: () {},
                  ),
                ),
                ]);
              },
            ),
          ),
        ),
      );
      await tester.pump();
      if (mode == 'unknown') {
        expect(find.text('???'), findsOneWidget);
        expect(find.byKey(const ValueKey('novel-dialogue-speaker')), findsOneWidget);
      }
      if (mode == 'normal') {
        await tester.tap(find.byKey(const ValueKey('test-settings')));
        await tester.pump();await tester.pump(const Duration(milliseconds:350));
        expect(settingsOpened,1,reason:'Transparent reader header must not block settings behind it');
        expect(find.text('设置已打开'),findsOneWidget);
        expect(controller.currentSentenceIndex,0,reason:'Opening settings must not advance the story');
        await tester.tap(find.text('返回游戏'));
        await tester.pump();await tester.pump(const Duration(milliseconds:350));
      }
      if (mode == 'exploring' || mode == 'target') {
        expect(find.byType(TextField), findsOneWidget,
          reason:'Unread background story pages must not hide scene/private chat');
        expect(tester.widget<TextField>(find.byType(TextField)).enabled,isTrue);
      }
      // Start in empty reading space, away from text and the input field.
      await tester.dragFrom(const Offset(1000, 220), const Offset(-240, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(const Duration(milliseconds: 220));
      final blocked = mode == 'exploring' || mode == 'inactive';
      expect(controller.currentSentenceIndex, blocked ? 0 : 1);
      if (mode == 'target') {
        expect(cleared, 1);
        expect(target, isEmpty);
      }
      if (mode == 'audio') expect(controller.tts.enabled, isTrue);
      if (mode == 'storyboard') {
        expect(controller.currentStoryboardShotId, 2);
        expect(controller.currentStoryboardPanelIndex, 1);
        await tester.dragFrom(const Offset(1000, 220), const Offset(-240, 0));
        await tester.pumpAndSettle();
        expect(controller.currentSentenceIndex, 1);
        expect(controller.currentStoryboardShotId, 3);
        expect(controller.currentStoryboardPanelIndex, 2);
        await tester.dragFrom(const Offset(1000, 220), const Offset(-240, 0));
        await tester.pumpAndSettle();
        expect(controller.currentSentenceIndex, 2);
        expect(controller.currentStoryboardShotId, 4);
        await tester.dragFrom(const Offset(700, 220), const Offset(240, 0));
        await tester.pumpAndSettle();
        expect(controller.currentSentenceIndex, 1);
        expect(controller.currentStoryboardShotId, 3);
        await tester.dragFrom(const Offset(700, 220), const Offset(240, 0));
        await tester.pumpAndSettle();
        expect(controller.currentSentenceIndex, 1);
        expect(controller.currentStoryboardShotId, 2);
      }
      if (!blocked) {
        await tester.dragFrom(const Offset(700, 220), const Offset(240, 0));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        await tester.pump(const Duration(milliseconds: 220));
        expect(controller.currentSentenceIndex, 0);
        if (mode == 'storyboard') expect(controller.currentStoryboardShotId, 1);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      controller.tts.dispose();
      controller.dispose();
      text.dispose();
      focus.dispose();
    });
  }
}

void _expectCenteredText(WidgetTester tester, String text) {
  final paragraph = tester.renderObject<RenderParagraph>(
    find.text(text, findRichText: true),
  );
  final box = paragraph.getBoxesForSelection(
    TextSelection(baseOffset: 0, extentOffset: text.length),
  ).single;
  final center = paragraph.localToGlobal(box.toRect().center);
  final screenWidth =
      tester.view.physicalSize.width / tester.view.devicePixelRatio;
  expect(center.dx, closeTo(screenWidth / 2, 1));
}
