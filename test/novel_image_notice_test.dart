import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';
import 'package:youran_ai/features/novel/novel_backend.dart';
import 'package:youran_ai/features/novel/novel_bgm_service.dart';
import 'package:youran_ai/features/novel/novel_game_controller.dart';
import 'package:youran_ai/features/novel/novel_settings_service.dart';
import 'package:youran_ai/features/novel/novel_socket_service.dart';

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
  Future<void> dispose() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}
class _Settings extends ChangeNotifier implements NovelSettingsService {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late NovelGameController controller;
  setUp(() {
    controller = NovelGameController(scenarioId: '1', sessionId: '1',
      backend: _Backend(), socket: _Socket(), bgm: _Bgm(), settings: _Settings());
  });
  tearDown(() => controller.dispose());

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
