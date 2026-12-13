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
  for (final mode in ['normal', 'target', 'audio', 'exploring', 'inactive']) {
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
      if (!blocked) {
        await tester.dragFrom(const Offset(700, 220), const Offset(240, 0));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        await tester.pump(const Duration(milliseconds: 220));
        expect(controller.currentSentenceIndex, 0);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      controller.tts.dispose();
      controller.dispose();
      text.dispose();
      focus.dispose();
    });
  }
}
