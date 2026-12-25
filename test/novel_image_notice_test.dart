import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';
import 'package:youran_ai/features/novel/novel_backend.dart';
import 'package:youran_ai/features/novel/novel_models.dart';
import 'package:youran_ai/features/novel/novel_bgm_service.dart';
import 'package:youran_ai/features/novel/novel_game_controller.dart';
import 'package:youran_ai/features/novel/novel_settings_service.dart';
import 'package:youran_ai/features/novel/novel_socket_service.dart';

class _Backend implements NovelBackend {
  final steps = [10, 10, 65, 85, 100];

  @override
  Future<JsonMap> createImageTask({
    required String description,
    String referenceUrl = '',
    JsonMap referenceFeatures = const {},
    required String style,
    bool removeBackground = true,
    bool autoCropAvatar = true,
  }) async => {'task_id': 'demo', 'progress': 0};

  @override
  Future<JsonMap> fetchImageTaskResult(String taskId) async {
    final value = steps.removeAt(0);
    return {
      'status': value == 100 ? 'completed' : 'processing',
      'progress': value,
      if (value == 100) 'portrait_url': 'stand.webp',
    };
  }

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
  Future<void> dispose() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}
class _Settings extends ChangeNotifier implements NovelSettingsService {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  test('portrait meter uses reported milestones without simulated progress', () {
    for (final step in {0: '等待生成', 10: '生成立绘', 65: '处理姿势与背景',
      80: '保存立绘', 85: '保存立绘', 100: '生成完成'}.entries) {
      expect(portraitTaskProgress({'progress': step.key}),
          (label: step.value, percent: step.key));
    }
  });
  test('portrait policy errors hide provider details only for moderation', () {
    expect(portraitFailureMessage('fal 422 content_policy_violation'), '审核未通过');
    expect(portraitFailureMessage('fal 审核未通过 request_id=12'), '审核未通过');
    expect(portraitFailureMessage('连接超时'), '连接超时');
  });
  TestWidgetsFlutterBinding.ensureInitialized();
  late NovelGameController controller;
  setUp(() {
    controller = NovelGameController(scenarioId: '1', sessionId: '1',
      backend: _Backend(), socket: _Socket(), bgm: _Bgm(), settings: _Settings());
  });
  tearDown(() => controller.dispose());

  test('portrait polling emits each stage once and returns the preview', () async {
    final events = <PortraitProgress>[];
    final result = await controller.generatePortrait(
      character: const NovelCharacter(id: '1', name: '小葵'),
      style: '3d',
      onProgress: events.add,
    );
    expect(events.map((e) => e.percent), [null, 0, 10, 65, 85, 100]);
    expect(result.portraitUrl, 'stand.webp');
  });

  test('Local reference excludes saved appearance and typed instructions', () {
    const actor = NovelCharacter(
      id: '1', name: '小葵',
      status: {'appearance': '细框眼镜', 'identity': '剑客'},
      persona: {'appearance': '短发', 'personality': '沉稳'},
    );
    final brief = controller.buildCharacterVisualBrief(
      actor, userDirection: '换红裙', poseOnly: true,
    );
    expect(brief, contains('剑客'));
    expect(brief, contains('沉稳'));
    expect(brief, isNot(matches(RegExp('细框眼镜|短发|红裙'))));
  });

  test('Portrait edits take priority without changing the character', () {
    const actor = NovelCharacter(
      id: '1',
      name: '小葵',
      status: {'appearance': '短发，细框眼镜'},
      persona: {'appearance': '旧造型', 'background': '工作时带着三支笔'},
    );
    final edited = controller.buildCharacterVisualBrief(
      actor,
      userDirection: '  长发，去掉眼镜  ',
    );
    expect(edited, startsWith('【本次立绘外观】长发，去掉眼镜\n'));
    expect(edited, contains('【基础外貌】短发，细框眼镜'));
    expect(edited, isNot(contains('旧造型')));
    expect(edited, isNot(contains('三支笔')));
    final original = controller.buildCharacterVisualBrief(actor, userDirection: ' ');
    expect(original, isNot(contains('本次立绘外观')));
    expect(original, contains('短发，细框眼镜'));
  });

  test('Illustration balance notice does not interrupt narrative or trigger recovery', () {
    controller.isGenerating = true;
    controller.handleStoryboardFailure({
      'session_id': 1, 'turn_id': 10, 'bundle_id': 'bundle',
      'code': 'IMAGE_INSUFFICIENT_BALANCE',
      'message': '生图要求余额至少 50 tokens，单张费用 10 tokens，当前余额 32。剧情可继续。',
    });
    final notice = controller.takeGenerationNotice()!;
    expect(notice['kind'], 'illustration');
    expect(notice['message'], contains('50 tokens'));
    expect(controller.lastError, isEmpty);
    expect(controller.insufficientBalance, isFalse);
    expect(controller.isGenerating, isTrue);
    expect(controller.takeGenerationNotice(), isNull);
  });

  test('Repeated failures for one turn only notify once; new turns can notify', () {
    final event = {'session_id': 1, 'turn_id': 10, 'bundle_id': 'bundle'};
    controller.handleStoryboardFailure(event);
    expect(controller.takeGenerationNotice(), isNotNull);
    controller.handleStoryboardFailure(event);
    expect(controller.takeGenerationNotice(), isNull);
    controller.handleStoryboardFailure({...event, 'turn_id': 11});
    expect(controller.takeGenerationNotice()!['message'], contains('插画'));
  });

  test('Another session never shows an illustration error', () {
    controller.handleStoryboardFailure({'session_id': 2, 'turn_id': 10});
    expect(controller.takeGenerationNotice(), isNull);
  });
}
