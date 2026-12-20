import 'package:flutter/material.dart';
import 'package:youran_ai/features/novel/novel_sheets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_backend.dart';
import 'package:youran_ai/features/novel/novel_bgm_service.dart';
import 'package:youran_ai/features/novel/novel_game_controller.dart';
import 'package:youran_ai/features/novel/novel_models.dart';
import 'package:youran_ai/features/novel/novel_settings_service.dart';
import 'package:youran_ai/features/novel/novel_socket_service.dart';

class _Backend implements NovelBackend {
  @override Future<void> close() async {}
  @override dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}
class _Socket implements NovelSocketService {
  @override Future<void> dispose() async {}
  @override dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}
class _Bgm implements NovelBgmService {
  @override Future<void> dispose() async {}
  @override dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}
class _Settings extends ChangeNotifier implements NovelSettingsService {
  @override dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}
class _EntryController extends NovelGameController {
  _EntryController() : super(scenarioId: '1', sessionId: '1', backend: _Backend(),
      socket: _Socket(), bgm: _Bgm(), settings: _Settings());
  JsonMap package = {};
  @override JsonMap get currentSceneAssetPackage => package;
  bool started = true;
  bool forced = false;
  @override bool get storyStarted => started;
  @override bool get forcedBattlePending => forced;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _EntryController controller;
  setUp(() {
    controller = _EntryController();
    controller.messages = const [NovelMessage(id: '24', role: NovelMessageRole.assistant,
      content: '海风吹过。郑海生站在礁石旁。')];
    controller.sentences = const [NovelSentence(text: '海风吹过。'), NovelSentence(text: '郑海生站在礁石旁。')];
  });
  tearDown(() => controller.dispose());

  testWidgets('Entry only accepts taps inside the visible circle', (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      home: Center(child: NovelSceneEntryButton(onPressed: () => taps++)),
    ));
    final rect = tester.getRect(find.byType(NovelSceneEntryButton));
    expect(rect.size, const Size.square(52));
    await tester.tapAt(rect.topLeft + const Offset(2, 2));
    expect(taps, 0);
    await tester.tapAt(rect.center);
    expect(taps, 1);
    await tester.pumpAndSettle();
  });

  test('Existing saved narrative resumes at the end without replaying reveal', () {
    controller.isReaderRevealing = true;
    expect(controller.restoreExplorationEntry(), isTrue);
    expect(controller.currentSentenceIndex, 1);
    expect(controller.hasNext, isFalse);
    expect(controller.isReaderRevealing, isFalse);
    expect(controller.isEntryHistoryMessage, isTrue);
  });

  test('Constrained and unknown turns keep story mode; landing restores exploration', () {
    for (final mode in ['constrained', 'unknown']) {
      controller.messages = [NovelMessage(id: '30', role: NovelMessageRole.assistant,
        content: '你仍挂在岩壁上。', customAttributes: {'exploration_state': {'mode': mode, 'can_explore': false}})];
      expect(controller.canExploreScene, isFalse);
      expect(controller.restoreExplorationEntry(), isFalse);
    }
    controller.messages = [const NovelMessage(id: '31', role: NovelMessageRole.assistant,
      content: '你已经在平台上站稳。', customAttributes: {'exploration_state': {'mode': 'free', 'can_explore': true}})];
    expect(controller.canExploreScene, isTrue);
    expect(controller.restoreExplorationEntry(), isTrue);
  });

  test('New plates require verified actual footing before opening exploration', () {
    controller.package = {'floor': {'generation_prompt_version':'terrain-top-surface-v3',
      'walkability_verified':false,'has_stable_footing':true}};
    expect(controller.canExploreScene,isFalse);
    controller.package = {'floor': {'generation_prompt_version':'terrain-top-surface-v3',
      'walkability_verified':true,'has_stable_footing':false}};
    expect(controller.canExploreScene,isFalse);
    controller.package = {'floor': {'generation_prompt_version':'terrain-top-surface-v3',
      'walkability_verified':true,'has_stable_footing':true}};
    expect(controller.canExploreScene,isTrue);
  });

  test('A newly reached scene waits for its actual floor before reopening movement', () {
    controller.sceneMap = const NovelSceneMapData(currentSceneId:'new-cove',
      currentScene:NovelSceneMapNode(sceneId:'new-cove'));
    expect(controller.canExploreScene,isFalse);
    expect(controller.restoreExplorationEntry(),isFalse);
    controller.package = {'floor': {'generation_prompt_version':'terrain-top-surface-v3',
      'walkability_verified':true,'has_stable_footing':true}};
    controller.sceneMap = const NovelSceneMapData(currentSceneId:'new-cove',
      currentScene:NovelSceneMapNode(sceneId:'new-cove',sceneAsset:{'status':'ready'}));
    expect(controller.canExploreScene,isTrue);
  });

  test('A new incoming message retains normal story playback', () {
    controller.restoreExplorationEntry();
    controller.messages = [...controller.messages, const NovelMessage(id: '25', role: NovelMessageRole.assistant,
      content: '新的脚步声响起。', status: 'streaming')];
    controller.isGenerating = true;
    expect(controller.isEntryHistoryMessage, isFalse);
    expect(controller.restoreExplorationEntry(), isFalse);
  });

  test('First play, forced combat, cinematics, endings and fate transitions are preserved', () {
    controller.started = false;
    expect(controller.restoreExplorationEntry(), isFalse);
    controller.started = true; controller.forced = true;
    expect(controller.restoreExplorationEntry(), isFalse);
    controller.forced = false; controller.isCinematic = true;
    expect(controller.restoreExplorationEntry(), isFalse);
    controller.isCinematic = false; controller.showEnding = true;
    expect(controller.restoreExplorationEntry(), isFalse);
    controller.showEnding = false; controller.pendingFateRevert = true;
    expect(controller.restoreExplorationEntry(), isFalse);
    expect(controller.currentSentenceIndex, 0);
  });
}
