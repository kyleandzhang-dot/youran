import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_backend.dart';
import 'package:youran_ai/features/novel/novel_models.dart';
import 'package:youran_ai/features/novel/novel_game_controller.dart';
import 'package:youran_ai/features/novel/novel_bgm_service.dart';
import 'package:youran_ai/features/novel/novel_socket_service.dart';
import 'package:youran_ai/features/novel/novel_settings_service.dart';

const current={'enabled':true,'day_index':4,'minute_of_day':687,'time_precision':'clock'};
class _Backend implements NovelBackend {
  @override
  Future<JsonMap> tickWorld(String sessionId,{required bool active,bool moving=false,String action='tick',String? requestId, JsonMap? companions}) async => {'story_clock':current};
  @override
  Future<JsonMap> fetchSceneMap(String sessionId) async => {'story_clock':current};
  @override
  Future<NovelHistoryResult> fetchHistory(String sessionId,{bool force=false}) async => const NovelHistoryResult(
    currentTurn:1,messages:[NovelMessage(id:'54',role:NovelMessageRole.assistant,content:'你站在礁盘边。',
      customAttributes:{'story_clock':{'enabled':true,'day_index':3,'minute_of_day':1137,'time_precision':'clock'}})]);
  @override
  Future<void> cancelActiveStream() async {}
  @override
  Future<void> close() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}
class _DelayedClock extends _Backend {
  final first = Completer<void>();
  final requests = <bool>[];

  @override
  Future<JsonMap> tickWorld(String sessionId, {required bool active,
    bool moving=false, String action='tick', String? requestId, JsonMap? companions}) async {
    requests.add(active);
    if (requests.length == 1) await first.future;
    return {'story_clock': current};
  }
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
class _Controller extends NovelGameController {
  _Controller([_Backend? api]):super(scenarioId:'1',sessionId:'1',backend:api ?? _Backend(),socket:_Socket(),bgm:_Bgm(),settings:_Settings());
  @override
  Future<void> refreshCurrentGoal({bool notify=true}) async {}
  @override
  Future<void> refreshCharacterStatus({bool notify=true}) async {}
  @override
  Future<void> refreshSurroundingsAvailability({bool notify=true}) async {}
  @override
  Future<void> refreshInventory({bool notify=true}) async {}
}
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('rapid resume sends an inactive heartbeat before restarting the clock', () async {
    final api = _DelayedClock();
    final game = _Controller(api);
    final first = game.syncWorldTick(active: true);
    await game.syncWorldTick(active: false);
    await game.syncWorldTick(active: true);
    api.first.complete();
    await first;
    await Future<void>.delayed(Duration.zero);
    expect(api.requests, [true, false, true]);
    game.dispose();
  });
  test('Refreshing real history path never flashes the old date after live world tick', () async {
    final controller=_Controller();
    await controller.syncWorldTick(active:false);
    final displayedDays=<int>[];
    controller.addListener(() => displayedDays.add(controller.storyClock.dayIndex));
    await controller.syncHistory();
    expect(controller.lastError,isEmpty);
    expect(controller.storyClock.dayIndex,4);
    expect(controller.storyClock.minuteOfDay,687);
    expect(displayedDays,isNotEmpty);
    expect(displayedDays.every((day) => day==4),isTrue,reason:'Old history must never flash day 3, even before map refresh');
    controller.dispose();
  });
}
