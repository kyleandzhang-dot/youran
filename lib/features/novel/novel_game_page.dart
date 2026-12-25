import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../game_shell.dart';
import '../../api/user_api.dart';
import 'novel_ending_page.dart';
import 'novel_fps.dart';
import 'preview_orientation_stub.dart'
    if (dart.library.js_interop) 'preview_orientation_web.dart';
import 'npc_laboratory.dart';
import 'npc_agenda_panel.dart';
import 'npc_pond_preview.dart';
import 'novel_backend.dart';
import 'novel_game_controller.dart';
import 'novel_scene_proximity.dart';
import 'novel_scene_idle.dart';
import 'novel_image_provider.dart';
import 'novel_shop_view.dart';
import 'novel_display_mode.dart';
import 'http_novel_backend.dart';
import 'novel_models.dart';
import 'widgets/novel_quest_brief.dart';
import 'novel_stage.dart';
import 'novel_sheets.dart';
import 'novel_widgets.dart';
import 'novel_battle_page.dart';

typedef NovelEndingBuilder =
    Widget Function(
      BuildContext context,
      NovelGameController controller,
      NovelEnding ending,
    );

class NovelGamePage extends StatefulWidget {
  const NovelGamePage({
    super.key,
    required this.controller,
    this.fallbackBackgroundAsset = '',
    this.onBack,
    this.endingBuilder,
    this.disposeController = true,
  });

  final NovelGameController controller;
  final String fallbackBackgroundAsset;
  final VoidCallback? onBack;
  @Deprecated('结局页面已统一为 NovelEndingPage，此参数不再生效。')
  final NovelEndingBuilder? endingBuilder;
  final bool disposeController;

  @override
  State<NovelGamePage> createState() => _NovelGamePageState();
}

enum _NovelPrimaryTab { story, characters, team, inventory, journey, world }

class _NovelGamePageState extends State<NovelGamePage>
    with WidgetsBindingObserver {
  static const Duration _sceneArrivalDuration = Duration(milliseconds: 2800);
  static const List<Duration> _sceneRecoveryBackoff = <Duration>[
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
  ];

  // 自动重连没有次数上限：超出列表后固定使用最后一档（8 秒）间隔。
  static Duration _recoveryDelay(int attempt) =>
      attempt < _sceneRecoveryBackoff.length
      ? _sceneRecoveryBackoff[attempt]
      : _sceneRecoveryBackoff.last;

  Timer? _initRetryTimer;
  int _initRetryAttempt = 0;
  static const String _displayModePreferenceKey =
      'novel_display_mode_preference';
  static const bool _showLegacyLocationHud = true;

  final TextEditingController _inputController = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();

  _NovelPrimaryTab _primaryTab = _NovelPrimaryTab.story;
  final Set<_NovelPrimaryTab> _mountedPrimaryTabs = <_NovelPrimaryTab>{
    _NovelPrimaryTab.story,
  };
  String _characterFocusKey = '';
  int _characterFocusRequestId = 0;

  bool _characterOpenedFromAvatar = false;

  // 🌟 摇杆信号与探索状态控制
  final ValueNotifier<Offset> _joystickIntent = ValueNotifier(Offset.zero);
  final ValueNotifier<bool> _joystickActive = ValueNotifier(false);
  bool _joystickTouched = false;
  Timer? _sceneIdleTimer;
  int _arrivalWaitSeconds = 0;
  bool _openingInteraction = false;
  final _sceneIdleGate = NovelSceneIdleGate();
  final _sceneIdleClock = Stopwatch()..start();

  // Walking must not cancel a local decision that is already in flight.
  void _onExplorationMotion() {
    if (!controller.localNpcEnabled) _markScenePlayerActivity();
  }

  void _markScenePlayerActivity() {
    _sceneIdleGate.activity(_sceneIdleClock.elapsed);
    controller.markScenePlayerActivity();
  }

  Timer? _worldClockTimer;
  bool _worldClockWasActive = false;
  int _seenWorldEventNarrationRevision = 0;
  int _seenPlayerNavigationRevision = 0;
  DateTime? _lastWorldClockRequest;

  bool _npcWorldOpen = false;
  bool _manualPause = false;
  bool _drawerOpen = false;
  bool _routeCovered = false;

  bool get _mustLeaveExploration =>
      controller.forcedBattlePending || controller.showEnding ||
      controller.isCinematic || controller.pendingFateRevert ||
      controller.stagingOpening;

  bool get _canEnterExploration =>
      !_mustLeaveExploration && controller.canExploreScene &&
      !controller.isGenerating &&
      (_joystickTouched || (!controller.isReaderRevealing && !controller.hasNext));

  bool get _worldPaused => _inputFocusNode.hasFocus || _worldBlocked;

  bool get _worldBlocked =>
      _manualPause ||
      _drawerOpen ||
      _routeCovered ||
      _npcWorldOpen ||
      _primaryTab != _NovelPrimaryTab.story ||
      controller.waitingForSceneReply ||
      stringValue(controller.sceneMapPayload['shop_mode']).isNotEmpty ||
      WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed;

  void _toggleWorldPause() {
    FocusManager.instance.primaryFocus?.unfocus();
    _sceneIdleGate.activity(_sceneIdleClock.elapsed);
    _joystickActive.value = false;
    _joystickIntent.value = Offset.zero;
    setState(() => _manualPause = !_manualPause);
    _syncOnlineWorldClock();
  }

  void _onWorldFocusChanged() {
    if (!mounted) return;
    setState(() {});
    _syncOnlineWorldClock();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final covered = ModalRoute.isCurrentOf(context) == false;
    if (covered == _routeCovered) return;
    _routeCovered = covered;
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncOnlineWorldClock());
  }

  void _syncOnlineWorldClock() {
    if (!mounted) return;
    controller.stage.setPaused(_worldPaused);
    if (_worldPaused) controller.replyWait.suspend(_sceneIdleClock.elapsed);
    final active = controller.downed
        ? !_manualPause && !_routeCovered && !_battleOpen && !controller.isGenerating &&
            WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed
        : !controller.survivalDead &&
        !_worldPaused &&
        controller.isInitialized &&
        controller.storyStarted &&
        _joystickTouched &&
        _explorationSceneLoaded &&
        controller.canExploreScene &&
        !controller.isGenerating &&
        !controller.isReverting &&
        !controller.isSurvivalActionBusy &&
        !controller.forcedBattlePending &&
        !controller.isCinematic &&
        !controller.showEnding &&
        !controller.pendingFateRevert &&
        !_battleOpen &&
        !_endingOpen;
    final now = DateTime.now();
    final recovering =
        controller.playerScenePose == 'crouch' &&
        (double.tryParse('${controller.survivalState['stamina']}') ?? 100) < (double.tryParse('${controller.survivalState['stamina_cap']}') ?? 100);
    final syncSeconds = recovering || controller.downed ? 1 : 5;
    if (active == _worldClockWasActive &&
        (!active ||
            (_lastWorldClockRequest != null &&
                now.difference(_lastWorldClockRequest!).inSeconds <
                    syncSeconds)))
      return;
    _worldClockWasActive = active;
    _lastWorldClockRequest = now;
    unawaited(controller.syncWorldTick(active: active));
  }

  bool _entryModeHydrated = false;
  bool _explorationSceneLoaded = false;
  bool _openingReleased = false;
  bool _readWithoutMap = false;
  double _streetInset = 0;
  bool _displayReady = false;
  bool _nativeSceneWeatherActive=false;

  bool _fateOpen = false;
  bool _endingOpen = false;
  bool _balanceOpen = false;
  bool _battleOpen = false;
  bool _loadFailureHandled = false;
  Timer? _sceneRecoveryTimer;
  bool _sceneRecoveryInFlight = false;
  bool _sceneRecoveryExhausted = false;
  int _sceneRecoveryAttempt = 0;
  String _sceneRecoveryOriginalError = '';
  bool _isAdmin = false;
  NovelWeatherEffect? _weatherPreviewOverride;
  String? _backgroundPreviewOverride;
  Uint8List? _backgroundPreviewBytes;
  String? _backgroundPreviewFileName;
  int _backgroundPreviewVersion = 0;
  double _backgroundParallaxStrength = 1.5;
  NovelTimePeriod? _timePreviewOverride;
  String _lastWeatherSyncToken = '';
  Timer? _sceneArrivalTimer;
  String _lastSceneArrivalToken = '';
  bool _sceneArrivalHydrated = false;
  bool _sceneArrivalActive = false;
  String? _sceneArrivalPreviewTitle;
  String? _sceneArrivalPreviewSubtitle;
  int _sceneArrivalRunId = 0;
  List<NovelSceneBark> _sceneBarks = const <NovelSceneBark>[];
  NovelSceneBarkActor? _pendingTalkTarget;
  List<NovelSceneBarkActor> _talkTargets = const <NovelSceneBarkActor>[];
  NovelSceneBarkActor? _targetSceneActor;
  NovelSceneBarkActor? _storyTarget;
  String _storyTargetScene = '';
  String _actorInputMode = 'choose';
  bool _pendingItemReference = false;
  bool _itemDragging = false;
  String _sceneBarkRefreshToken = '';
  int _sceneBarkRefreshRequestId = 0;
  Timer? _sceneBarkRefreshTimer;
  bool _lastGeneratingForBarks = false;

  NovelGameController get controller => widget.controller;


  bool get _isNativeMobilePlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> _applyDisplayModeOrientation(bool desktopMode) async {
    if (!_isNativeMobilePlatform) return;
    try {
      await SystemChrome.setPreferredOrientations(
        desktopMode
            ? const <DeviceOrientation>[
                DeviceOrientation.landscapeLeft,
                DeviceOrientation.landscapeRight,
              ]
            : const <DeviceOrientation>[DeviceOrientation.portraitUp],
      );
    } catch (_) {}
  }

  Future<void> _restoreDisplayModePreference() async {
    bool? savedDesktop;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_displayModePreferenceKey)?.trim();
      if (saved == 'desktop') {
        savedDesktop = true;
      } else if (saved == 'mobile') {
        savedDesktop = false;
      }
    } catch (error) {
      debugPrint('读取小说显示模式失败：$error');
    }

    if (!mounted) return;

    final targetDesktop = savedDesktop ?? controller.desktopMode;
    if (controller.desktopMode != targetDesktop) {
      controller.setDisplayMode(
        targetDesktop ? NovelDisplayMode.desktop : NovelDisplayMode.mobile,
      );
    }
    await _applyDisplayModeOrientation(targetDesktop);
    if (mounted) setState(() => _displayReady = true);
  }

  Future<void> _saveDisplayModePreference(bool desktopMode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _displayModePreferenceKey,
        desktopMode ? 'desktop' : 'mobile',
      );
    } catch (error) {
      debugPrint('保存小说显示模式失败：$error');
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _seenWorldEventNarrationRevision = controller.worldEventNarrationRevision;
    _seenPlayerNavigationRevision = controller.playerNavigationRevision;
    controller.addListener(_onControllerChanged);
    novelSceneApproach.addListener(_onApproachChanged);
    controller.scenePositionUpdates.addListener(_onTalkRangeChanged);

    _worldClockTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _syncOnlineWorldClock(),
    );

    _inputFocusNode.addListener(_onWorldFocusChanged);
    _sceneIdleTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final snapshot = controller.sceneSpatialSnapshot;
      final waiting = asJsonMap(controller.sceneMapPayload['arrival_stage'])['waiting'] == true;
      if (!waiting) {
        _arrivalWaitSeconds = 0;
      } else if (!_worldPaused && !controller.isGenerating && !controller.isSceneMapLoading) {
        // Presence can settle after the room. Back off and stop polling after 30s.
        if (const {2, 5, 10, 20, 30}.contains(++_arrivalWaitSeconds)) {
          unawaited(controller.refreshSceneMap(force: true));
        }
      }
      final arrival = controller.readyArrival;
      final readerSettled = controller.usesStoryMap && !controller.hasNext &&
          !controller.isReaderRevealing && !controller.isPrologue && !controller.stage.active;
      final wait = controller.replyWait;
      final waitingOnStage = wait.story && controller.usesStoryMap &&
          controller.onLastReaderPage && !controller.hasNext && !controller.hasNextStoryboardFrame &&
          !controller.isReaderRevealing && !controller.isPrologue;
      final available =
          !_worldPaused &&
          (_joystickTouched || waitingOnStage || (arrival.isNotEmpty && readerSettled)) &&
          _explorationSceneLoaded &&
          controller.canExploreScene &&
          _inputController.text.trim().isEmpty &&
          !controller.isGenerating &&
          !controller.isSceneTalking &&
          !controller.isSceneConversationPlaying &&
          !controller.isSurvivalActionBusy &&
          !controller.forcedBattlePending &&
          !controller.isCinematic &&
          !controller.showEnding &&
          !controller.pendingFateRevert &&
          !_battleOpen &&
          !_endingOpen &&
          snapshot != null &&
          snapshot['scene_id'] == controller.sceneMap.currentSceneId &&
          ModalRoute.of(context)?.isCurrent == true &&
          !_fateOpen && !_balanceOpen &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
      final moving = _joystickActive.value ||
          (snapshot?['player'] is Map && snapshot?['player']['moving'] == true);
      if (moving && _joystickTouched) _openingInteraction = true;
      final opening = controller.isPrologue && !_openingInteraction;
      final ready = available && !moving && !opening;
      if (ready && arrival.isNotEmpty) {
        controller.stageGate.queue(arrival, controller.sceneMap.currentSceneId,
            controller.currentStoryboardTurnId, eventId: arrival);
      }
      final eventId = controller.stageGate.eventId;
      if (controller.stageGate.take(
        controller.sceneMap.currentSceneId, controller.currentStoryboardTurnId,
        ready: ready,
      )) {
        _showMainView(exploring: false);
        unawaited(_continueFromExploration(eventId));
        return;
      }
      if (wait.pending) {
        final story = wait.story;
        final seconds = wait.seconds;
        if (controller.forcedBattlePending || controller.downed || controller.showEnding) {
          wait.cancel();
          return;
        }
        if (wait.take(_sceneIdleClock.elapsed, scene: controller.sceneMap.currentSceneId,
            turn: controller.currentStoryboardTurnId,
            ready: ready && !waiting && arrival.isEmpty &&
                (story ? (_joystickTouched || waitingOnStage) :
                    _joystickTouched && !controller.stage.active))) {
          _sceneIdleGate.activity(_sceneIdleClock.elapsed);
          if (story) {
            _showMainView(exploring: false);
            unawaited(_continueFromExploration('', seconds: seconds, count: wait.unanswered));
          } else {
            unawaited(controller.sendSceneTalk('', event: 'idle', waitId: wait.token,
                channel: wait.channel, targetId: wait.channel == 'private' ? wait.actor : '')
                .catchError((Object _) => <String, dynamic>{}));
          }
        }
        return;
      }
      if (!_sceneIdleGate.takeAttempt(
        _sceneIdleClock.elapsed,
        sceneId: controller.sceneMap.currentSceneId,
        available: available && _joystickTouched && arrival.isEmpty &&
            !waiting && !controller.stage.active && !controller.downed,
        moving: moving,
        local: controller.localNpcEnabled,
      )) {
        return;
      }
      unawaited(
        controller
            .sendSceneTalk('', event: 'idle')
            .catchError((Object _) => <String, dynamic>{}),
      );
    });

    unawaited(_restoreDisplayModePreference());
    unawaited(_loadAdminStatus());
    unawaited(_initializeGame());
  }

  Future<void> _loadAdminStatus() async {
    try {
      final profile = await UserApi.getProfile();
      if (!mounted) return;
      setState(() => _isAdmin = profile.isAdmin);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isAdmin = false);
    }
  }

  void _restoreEntryMode() {
    if (_entryModeHydrated || !controller.isInitialized) return;
    _entryModeHydrated = true;
    if (controller.restoreExplorationEntry())
      setState(() => _joystickTouched = true);
  }

  Future<void> _initializeGame() async {
    await controller.initialize();
    if (!mounted) return;
    _restoreEntryMode();

    _syncSceneArrival();
    _syncSceneRecovery();

    if (!controller.isInitialized) return;

    _scheduleSceneBarkRefresh(force: true);

    await controller.bgm.preloadTypingSfx();
    if (!mounted) return;

    await controller.bgm.preloadWeatherAmbient();
    await _syncActiveWeatherAudio(force: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _markScenePlayerActivity();
    if (mounted) setState(() {});
    if (state != AppLifecycleState.resumed) {
      controller.cancelSleep();
      _worldClockWasActive = false;
      unawaited(controller.syncWorldTick(active: false));
      unawaited(controller.bgm.stop());
      return;
    }
    if (state == AppLifecycleState.resumed &&
        !controller.isInitialized &&
        !controller.isInitializing &&
        !controller.insufficientBalance &&
        controller.lastError.isNotEmpty) {
      _initRetryTimer?.cancel();
      _initRetryTimer = null;
      unawaited(_retryInitializeNow());
      return;
    }
    if (state == AppLifecycleState.resumed && controller.isInitialized) {
      _syncOnlineWorldClock();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !controller.isInitialized) return;
        final route = ModalRoute.of(context);
        if (route == null || !route.isCurrent) return;

        if (_sceneRecoveryInFlight) {
        } else if (_sceneRecoveryOriginalError.isNotEmpty ||
            controller.lastError.trim().isNotEmpty) {
          _sceneRecoveryTimer?.cancel();
          _sceneRecoveryTimer = null;
          _syncSceneRecovery(immediate: true);
        } else {
          unawaited(controller.recoverAfterResume());
        }
        unawaited(
          controller.bgm.init(
            controller.bgm.currentIntensity,
            controller.bgm.currentSceneMode,
          ),
        );
        unawaited(_syncActiveWeatherAudio(force: true));
      });
    }
  }

  bool _continuingFromExploration = false;

  Future<void> _continueFromExploration(String eventId, {int seconds = 0, int count = 0}) async {
    final before = controller.currentStoryboardTurnId;
    _continuingFromExploration = true;
    try {
      if (seconds > 0) {
        await controller.resumeUnansweredStory(seconds, count);
      } else {
        await controller.continueFromExploration(eventId: eventId);
      }
    } finally {
      if (mounted) {
        setState(() => _continuingFromExploration = false);
        if (controller.currentStoryboardTurnId == before && _canEnterExploration) {
          _showMainView(exploring: true);
        }
      }
    }
  }

  void _onControllerChanged() {
    if (!mounted) return;
    if (controller.isPrologue && controller.prologueFinished &&
        controller.canExploreScene && !_openingReleased && !controller.isGenerating) {
      _openingReleased = true;
      _joystickTouched = true;
    }
    if (controller.downed) {
      _manualPause = false;
      _joystickActive.value = false;
      _joystickIntent.value = Offset.zero;
      _inputFocusNode.unfocus();
    }
    if (!_joystickTouched || controller.currentGoalEnded || controller.downed) controller.stageGate.cancel();
    if (_seenPlayerNavigationRevision != controller.playerNavigationRevision) {
      _seenPlayerNavigationRevision = controller.playerNavigationRevision;
      // Only an accepted player entry opens the CG reader; NPC travel does not.
      _showMainView(exploring: false);
    }

    if (_seenWorldEventNarrationRevision !=
        controller.worldEventNarrationRevision) {
      _seenWorldEventNarrationRevision = controller.worldEventNarrationRevision;
      setState(() => _joystickTouched = false);
    }
    _syncOnlineWorldClock();
    if ((_targetSceneActor != null || _pendingTalkTarget != null || novelSceneApproach.value['action_name'] != null) &&
        novelSceneApproach.value['scene_id'] !=
            controller.sceneMap.currentSceneId) {
      _clearTargetSceneActor();
    }
    _restoreEntryMode();

    if (_joystickTouched || _storyTargetScene != controller.sceneMap.currentSceneId) {
      _storyTarget = null;
    }
    final generationNotice = controller.takeGenerationNotice();
    if (generationNotice != null) {
      _lastGeneratingForBarks = controller.isGenerating;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _showGenerationNotice(generationNotice);
      });
      return;
    }

    _syncSceneArrival();
    _syncSceneRecovery();
    _syncSceneBarksAfterControllerChange();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _processOverlayRequests();
      unawaited(_syncActiveWeatherAudio());
    });
  }

  void _showGenerationNotice(JsonMap notice) {
    if (!mounted) return;
    final message = stringValue(notice['message']).trim();
    if (message.isEmpty) return;

    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: notice['kind'] == 'illustration' ? 8 : 3),
          action: notice['kind'] == 'illustration'
              ? SnackBarAction(
                  label: '知道了',
                  onPressed: messenger.hideCurrentSnackBar,
                )
              : null,
        ),
      );
  }

  bool get _sceneRecoveryActive => _sceneRecoveryOriginalError.isNotEmpty;

  String get _sceneRecoveryStatusMessage {
    if (_sceneRecoveryInFlight) {
      return '网络连接异常，正在重新连接（第 $_sceneRecoveryAttempt 次）…';
    }
    if (_sceneRecoveryTimer != null) {
      return '网络连接异常，即将自动重连…';
    }
    return '正在重新连接…';
  }

  void _clearSceneRecoveryState({bool cancelTimer = true}) {
    if (cancelTimer) {
      _sceneRecoveryTimer?.cancel();
      _sceneRecoveryTimer = null;
    }
    _sceneRecoveryExhausted = false;
    _sceneRecoveryAttempt = 0;
    _sceneRecoveryOriginalError = '';
  }

  void _dismissSceneRecoveryStatus() {
    _sceneRecoveryTimer?.cancel();
    if (mounted) {
      setState(() {
        _sceneRecoveryTimer = null;
        _sceneRecoveryExhausted = false;
        _sceneRecoveryAttempt = 0;
        _sceneRecoveryOriginalError = '';
      });
    } else {
      _sceneRecoveryTimer = null;
      _sceneRecoveryExhausted = false;
      _sceneRecoveryAttempt = 0;
      _sceneRecoveryOriginalError = '';
    }
    controller.clearMessages();
  }

  void _syncSceneRecovery({bool immediate = false}) {
    if (!mounted) return;

    final error = controller.lastError.trim();

    if (!controller.isInitialized || controller.isInitializing) {
      if (!_sceneRecoveryInFlight) {
        _clearSceneRecoveryState();
      }
      return;
    }

    if (_sceneRecoveryInFlight) return;

    if (error.isEmpty) {
      if (_sceneRecoveryActive) {
        _clearSceneRecoveryState();
      }
      return;
    }

    if (!_sceneRecoveryActive) {
      _sceneRecoveryOriginalError = error;
      _sceneRecoveryAttempt = 0;
      _sceneRecoveryExhausted = false;
    }

    if (_sceneRecoveryExhausted || _sceneRecoveryTimer != null) return;
    _scheduleSceneRecovery(immediate: immediate);
  }

  void _scheduleSceneRecovery({bool immediate = false}) {
    if (!mounted ||
        !_sceneRecoveryActive ||
        _sceneRecoveryInFlight ||
        _sceneRecoveryTimer != null ||
        _sceneRecoveryExhausted) {
      return;
    }

    final delay = immediate
        ? Duration.zero
        : _recoveryDelay(_sceneRecoveryAttempt);
    _sceneRecoveryTimer = Timer(delay, () {
      _sceneRecoveryTimer = null;
      unawaited(_attemptSceneRecovery());
    });
  }

  Future<void> _attemptSceneRecovery() async {
    if (!mounted ||
        !_sceneRecoveryActive ||
        _sceneRecoveryInFlight ||
        !controller.isInitialized) {
      return;
    }

    setState(() {
      _sceneRecoveryInFlight = true;
      _sceneRecoveryAttempt++;
    });

    controller.clearMessages();

    Object? thrownError;
    StackTrace? thrownStack;
    try {
      await controller.recoverAfterResume();
    } catch (error, stackTrace) {
      thrownError = error;
      thrownStack = stackTrace;
    }

    if (!mounted) return;

    _sceneRecoveryInFlight = false;

    if (!_sceneRecoveryActive) {
      setState(() {});
      return;
    }

    final failed =
        thrownError != null ||
        !controller.isInitialized ||
        controller.lastError.trim().isNotEmpty;

    if (!failed) {
      setState(() {
        _clearSceneRecoveryState();
      });
      return;
    }

    if (thrownError != null) {
      debugPrint('场景自动恢复失败：$thrownError');
      if (kDebugMode && thrownStack != null) {
        debugPrintStack(stackTrace: thrownStack);
      }
    }

    setState(() {
      _scheduleSceneRecovery();
    });
  }

  void _syncSceneArrival() {
    final title = controller.locationTitle.trim();
    final subtitle = controller.locationSubtitle.trim();

    if (!controller.isInitialized || title.isEmpty) return;

    final token = '$title\u0000$subtitle';

    if (!_sceneArrivalHydrated) {
      _sceneArrivalHydrated = true;
      if (controller.storyStarted && controller.lastAssistantMessage != null) {
        _lastSceneArrivalToken = token;
        return;
      }
    }

    if (!controller.storyStarted || controller.hasNext) return;
    if (token == _lastSceneArrivalToken) return;
    _lastSceneArrivalToken = token;

    _startSceneArrival();
  }

  void _startSceneArrival({String? previewTitle, String? previewSubtitle}) {
    _sceneArrivalTimer?.cancel();
    setState(() {
      _sceneArrivalActive = true;
      _sceneArrivalPreviewTitle = previewTitle;
      _sceneArrivalPreviewSubtitle = previewSubtitle;
      _sceneArrivalRunId++;
    });
    _sceneArrivalTimer = Timer(_sceneArrivalDuration, () {
      if (!mounted) return;
      setState(() {
        _sceneArrivalActive = false;
        _sceneArrivalPreviewTitle = null;
        _sceneArrivalPreviewSubtitle = null;
      });
    });
  }

  void _syncSceneBarksAfterControllerChange() {
    final wasGenerating = _lastGeneratingForBarks;
    _lastGeneratingForBarks = controller.isGenerating;

    if (!controller.isInitialized ||
        !controller.storyStarted ||
        controller.isGenerating) {
      return;
    }

    final token = _sceneBarkToken();
    if (token.isEmpty) return;
    if (token != _sceneBarkRefreshToken || wasGenerating) {
      _scheduleSceneBarkRefresh(force: wasGenerating);
    }
  }

  String _sceneBarkToken() {
    final sessionId = controller.sessionId.trim();
    if (sessionId.isEmpty) return '';
    return <String>[
      sessionId,
      controller.locationTitle.trim(),
      controller.locationSubtitle.trim(),
    ].join('\u0001');
  }

  NovelCharacter? _characterForSceneActor(NovelSceneBarkActor actor) {
    final characters = controller.scenario?.characters;
    if (characters == null || characters.isEmpty) return null;

    final actorId = actor.id.trim();
    final actorName = actor.cleanName
        .replaceAll(RegExp(r'\s+'), '')
        .toLowerCase();
    NovelCharacter? nameMatch;

    for (final entry in characters.entries) {
      final character = entry.value;
      if (character.isMain) continue;

      final entryId = entry.key.trim();
      final characterId = character.id.trim();
      if (actorId.isNotEmpty &&
          ((entryId.isNotEmpty && entryId == actorId) ||
              (characterId.isNotEmpty && characterId == actorId))) {
        return character;
      }

      if (actorName.isNotEmpty) {
        final characterName = character.name
            .trim()
            .replaceAll(RegExp(r'\s+'), '')
            .toLowerCase();
        if (characterName == actorName) {
          nameMatch ??= character;
        }
      }
    }

    return nameMatch;
  }

  NovelSceneBarkActor _resolveSceneActorVisuals(NovelSceneBarkActor actor) {
    final character = _characterForSceneActor(actor);
    if (character == null) return actor;

    final gameAvatar = character.avatarUrl.trim();
    final gamePortrait = character.portraitUrl.trim();
    final resolvedAvatar = gameAvatar.isNotEmpty
        ? gameAvatar
        : actor.avatarUrl.trim();
    final resolvedPortrait = gamePortrait.isNotEmpty
        ? gamePortrait
        : actor.portraitUrl.trim();

    if (resolvedAvatar == actor.avatarUrl.trim() &&
        resolvedPortrait == actor.portraitUrl.trim()) {
      return actor;
    }

    return NovelSceneBarkActor(
      id: actor.id,
      name: actor.name,
      kind: actor.kind,
      role: actor.role,
      avatarUrl: resolvedAvatar,
      portraitUrl: resolvedPortrait,
      priority: actor.priority,
      source: actor.source,
      ephemeral: actor.ephemeral,
      sceneBehavior: actor.sceneBehavior,
      poseAssets: resolvedPortrait == actor.portraitUrl.trim()
          ? actor.poseAssets
          : const <String, dynamic>{},
    );
  }

  List<NovelSceneBarkActor> get _resolvedTalkTargets {
    final payload = controller.sceneMapPayload;
    final targets = payload.containsKey('conversation_targets')
        ? NovelSceneBarkActor.talkTargetsFromSceneMap(payload)
        : _talkTargets;
    return targets.map(_resolveSceneActorVisuals).toList(growable: false);
  }

  List<JsonMap> _mapActors(NovelStagePlan? plan) {
    final local = _resolvedTalkTargets;
    final rows = [for (final actor in local) actor.toJson()];
    if (plan == null || !controller.stagingOpening) return rows;
    // Draw the opening cast without adding them to persistent talk targets.
    for (final person in controller.scenario?.characters.values ?? const <NovelCharacter>[]) {
      if (!plan.cast.contains(person.id) || person.portraitUrl.isEmpty ||
          local.any((a) => a.id == person.id || a.name == person.name)) continue;
      rows.add(NovelSceneBarkActor(id: person.id, name: person.name, kind: 'story',
          portraitUrl: person.portraitUrl, source: 'opening').toJson());
    }
    return rows;
  }

  String _targetImageSource(NovelSceneBarkActor? actor) {
    if (actor == null) return '';

    final avatar = actor.avatarUrl.trim();
    final portrait = actor.portraitUrl.trim();
    if (avatar.isEmpty && portrait.isEmpty) return '';
    return 'novel-target\u001F$avatar\u001F$portrait';
  }

  void _scheduleSceneBarkRefresh({bool force = false}) {
    _sceneBarkRefreshTimer?.cancel();
    _sceneBarkRefreshTimer = Timer(
      force ? Duration.zero : const Duration(milliseconds: 280),
      () => unawaited(_refreshSceneBarks(force: force)),
    );
  }

  Future<void> _refreshSceneBarks({bool force = false}) async {
    if (!mounted || !controller.isInitialized || !controller.storyStarted) {
      return;
    }
    final token = _sceneBarkToken();
    if (token.isEmpty) return;
    if (!force &&
        token == _sceneBarkRefreshToken &&
        (_sceneBarks.isNotEmpty || _talkTargets.isNotEmpty)) {
      return;
    }

    final requestId = ++_sceneBarkRefreshRequestId;
    _sceneBarkRefreshToken = token;
    try {
      final payload = await controller.backend.fetchSceneMap(
        controller.sessionId,
      );
      if (!mounted || requestId != _sceneBarkRefreshRequestId) return;
      final nextBarks = NovelSceneBark.listFromSceneMap(payload);
      final nextTargets = NovelSceneBarkActor.talkTargetsFromSceneMap(payload);
      setState(() {
        _sceneBarks = nextBarks;
        _talkTargets = nextTargets;
        if (_targetSceneActor != null &&
            _targetSceneActor!.id != 'self' &&
            !nextTargets.any((actor) => actor.id == _targetSceneActor!.id) &&
            !nextBarks.any(
              (bark) =>
                  bark.clickable && bark.actor.id == _targetSceneActor!.id,
            )) {
          _targetSceneActor = null;
        }
      });
    } catch (error) {
      debugPrint('刷新场景气泡失败：$error');
    }
  }

  void _requestStoryInputFocusAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _primaryTab != _NovelPrimaryTab.story ||
          !controller.storyStarted ||
          controller.isCinematic ||
          _battleOpen ||
          _endingOpen) {
        return;
      }
      _inputFocusNode.requestFocus();
    });
  }

  void _handleSceneBarkTap(NovelSceneBark bark) {
    if (bark.clickable) _addressStoryActor(bark.actor);
  }

  void _addressStoryActor(NovelSceneBarkActor actor) {
    if (actor.cleanName.isEmpty || controller.isGenerating) return;
    _clearTargetSceneActor();
    setState(() {
      _joystickTouched = false;
      _storyTarget = actor;
      _storyTargetScene = controller.sceneMap.currentSceneId;
    });
    _requestStoryInputFocusAfterFrame();
  }

  void _clearStoryTarget() {
    setState(() => _storyTarget = null);
  }

  void _handleTalkTargetTap(NovelSceneBarkActor actor) {
    if (actor.cleanName.isEmpty ||
        controller.isGenerating ||
        controller.isSurvivalActionBusy)
      return;
    _pendingItemReference = false;
    if (controller.playerScenePose == 'crouch') {
      unawaited(
        controller
            .performSurvivalAction('stand')
            .then((_) {
              if (mounted) _handleTalkTargetTap(actor);
            })
            .catchError((Object _) {}),
      );
      return;
    }
    controller.goLatest();
    _inputFocusNode.unfocus();
    setState(() {
      _primaryTab = _NovelPrimaryTab.story;
      _joystickTouched = true;
      _targetSceneActor = null;
      _actorInputMode = 'choose';
      _pendingTalkTarget = _resolveSceneActorVisuals(actor);
    });
    novelSceneApproach.value = {
      'target_id': actor.id,
      'scene_id': controller.sceneMap.currentSceneId,
      'nonce': DateTime.now().microsecondsSinceEpoch,
      'status': 'walking',
    };
  }

  String get _landmarkTarget {
    final state = novelSceneApproach.value;
    if (state['status'] != 'reached_landmark' ||
        state['scene_id'] != controller.sceneMap.currentSceneId) return '';
    return stringValue(state['action_name']).trim();
  }

  void _onApproachChanged() {
    if (!mounted) return;
    final state = novelSceneApproach.value;
    if (state['scenery'] != null && state['status'] != 'walking') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || novelSceneApproach.value['nonce'] != state['nonce']) return;
        novelSceneApproach.value = {};
        if (state['scene_id'] != controller.sceneMap.currentSceneId) return;
        if (state['status'] == 'arrived') {
          unawaited(_sceneryAction(asJsonMap(state['scenery'])));
        } else {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('未能走近，请换个位置再试')));
        }
      });
      return;
    }
    if (_landmarkTarget.isNotEmpty) {
      setState(() {});
      _requestStoryInputFocusAfterFrame();
      return;
    }
    if (_pendingTalkTarget == null) return;
    if (state['status'] == 'arrived' &&
        state['target_id'] == _pendingTalkTarget!.id &&
        state['scene_id'] == controller.sceneMap.currentSceneId) {
      final itemReference = _pendingItemReference;
      setState(() {
        _targetSceneActor = _pendingTalkTarget;
        _pendingTalkTarget = null;
        if (itemReference) _actorInputMode = 'interaction';
        _pendingItemReference = false;
      });
      if (itemReference) {
        novelSceneApproach.value = {
          ...state,
          'status': 'selected',
          'item_mode': true,
        };
      }
    } else if (state['status'] == 'cancelled' || state.isEmpty) {
      final wasItemReference = _pendingItemReference;
      setState(() {
        _pendingTalkTarget = null;
        _pendingItemReference = false;
      });
      if (wasItemReference) controller.referenceInteractionItem(null);
    }
  }

  void _onTalkRangeChanged() {
    if (controller.sceneSpatialSnapshot?['player']?['moving'] == true) {
      if (_landmarkTarget.isNotEmpty) _clearTargetSceneActor();
      _onExplorationMotion();
    }
    if (!mounted ||
        _targetSceneActor == null ||
        _targetSceneActor!.id == 'self')
      return;
    final snapshot = controller.sceneSpatialSnapshot;
    if (snapshot?['scene_id'] != controller.sceneMap.currentSceneId ||
        !novelCanPrivateTalk(snapshot, _targetSceneActor!.id))
      _clearTargetSceneActor();
  }

  Future<void> _chooseChallenge() async {
    final actor = _targetSceneActor;
    if (actor == null || controller.isStartingBattle) return;
    _clearTargetSceneActor();
    await controller.challengeActor(actor.id, actor.name);
  }

  void _walkToLandmark(String id, {String actionName = ''}) {
    if (!controller.canExploreScene || controller.isGenerating || controller.isCinematic ||
        controller.forcedBattlePending || controller.currentStage != null || controller.downed) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('当前暂时无法自由探索')));
      return;
    }
    _clearTargetSceneActor();
    _showMainView(exploring: true);
    novelSceneApproach.value = {
      'scene_id': controller.sceneMap.currentSceneId,
      'landmark_id': id,
      if (actionName.isNotEmpty) 'action_name': actionName,
      'nonce': DateTime.now().microsecondsSinceEpoch,
      'status': 'walking',
    };
  }

  Future<void> _sceneryAction(JsonMap entity) async {
    if (controller.isGenerating || controller.downed || controller.survivalDead) return;
    _clearTargetSceneActor();
    final choice = await showDialog<JsonMap>(
      context: context,
      barrierColor: Colors.transparent,
      useSafeArea: false,
      builder: (_) => NovelSceneryAction(controller: controller, entity: entity),
    );
    if (!mounted || choice == null || controller.sceneMap.currentSceneId != entity['scene_id']) return;
    if (choice['pickup'] == true) {
      (entity['onPickup'] as VoidCallback?)?.call();
    } else if (choice['story'] == true) {
      _handleExplorationEntityTap(asJsonMap(choice['landmark']));
    } else if (choice['foot'] != null) {
      novelSceneApproach.value = {
        'scene_id':entity['scene_id'], 'scenery':{...entity,'frame':null,'draft':choice['draft'],'references':choice['references']}, 'foot':choice['foot'],
        'nonce':DateTime.now().microsecondsSinceEpoch, 'status':'walking',
      };
    }
  }

  Future<void> _wakeSceneActor(String id) async {
    if (controller.isSceneTalking || controller.isGenerating) return;
    _markScenePlayerActivity();
    _clearTargetSceneActor();
    try {
      await controller.sendSceneTalk('醒醒。', channel: 'private', targetId: id);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  void _handleExplorationEntityTap(JsonMap entity) {
    if (entity['kind'] == 'scenery') {
      unawaited(_sceneryAction(entity));
      return;
    }
    if (entity['kind'] == 'landmark_action') {
      _walkToLandmark(stringValue(entity['id']), actionName: stringValue(entity['name']));
      return;
    }
    if (entity['kind'] == 'item_reference') {
      _referenceItemForActor(
        stringValue(entity['item_id']),
        stringValue(entity['target_id']),
      );
      return;
    }
    if (entity['kind'] == 'dismiss_npc') {
      if (novelSceneShowActorActions(novelSceneApproach.value)) _clearTargetSceneActor();
      return;
    }
    if (entity['kind'] == 'npc_action') {
      if (_targetSceneActor?.id != stringValue(entity['character_id'])) return;
      if (entity['action'] == 'wake') {
        unawaited(_wakeSceneActor(_targetSceneActor!.id));
        return;
      }
      if (entity['action'] == 'challenge') {
        unawaited(_chooseChallenge());
        return;
      }
      setState(() => _actorInputMode = stringValue(entity['action']));
      novelSceneApproach.value = {
        ...novelSceneApproach.value,
        'status': 'selected',
      };
      _requestStoryInputFocusAfterFrame();
      return;
    }
    if (entity['kind'] == 'item_drop' || entity['kind'] == 'ground_pickup') {
      unawaited(_performItemAction(entity));
      return;
    }
    if (entity['kind'] == 'player_action') {
      unawaited(_performPlayerAction(stringValue(entity['action'])));
      return;
    }
    if (entity['kind'] != 'scene_character' || controller.isGenerating) return;
    final actorId = stringValue(entity['character_id']);
    final matches = _resolvedTalkTargets.where((actor) => actor.id == actorId);
    if (matches.isEmpty) return;
    _handleTalkTargetTap(matches.first);
  }

  Future<void> _referenceItemForActor(String itemId, String actorId) async {
    final item = controller.inventory.storyItems
        .where((i) => i.id == itemId)
        .firstOrNull;
    if (item == null || controller.isSceneTalking || controller.isGenerating)
      return;
    final scene = controller.sceneMap.currentSceneId;
    final count = item.quantity > 1
        ? await showNovelItemQuantity(context, item, action: '引用') : 1;
    if (!mounted || count == null || controller.sceneMap.currentSceneId != scene) return;
    final player = controller.protagonist;
    final actor = actorId == 'self'
        ? NovelSceneBarkActor(
            id: 'self',
            name: '自己',
            kind: 'player',
            avatarUrl: player?.avatarUrl ?? '',
            portraitUrl: player?.portraitUrl ?? '',
          )
        : _resolvedTalkTargets.where((a) => a.id == actorId).firstOrNull;
    if (actor == null) return;
    _inputFocusNode.unfocus();
    if (actorId != 'self' &&
        !novelCanPrivateTalk(controller.sceneSpatialSnapshot, actorId)) {
      _handleTalkTargetTap(actor);
      _pendingItemReference = true;
      novelSceneApproach.value = {
        ...novelSceneApproach.value,
        'item_mode': true,
      };
      controller.referenceInteractionItem(item, quantity: count);
      return;
    }
    controller.goLatest();
    setState(() {
      _targetSceneActor = actor;
      _pendingTalkTarget = null;
      _pendingItemReference = false;
      _actorInputMode = 'interaction';
    });
    novelSceneApproach.value = {
      'scene_id': controller.sceneMap.currentSceneId,
      'status': 'selected',
      'target_id': actorId,
      'item_mode': true,
    };
    controller.referenceInteractionItem(item, quantity: count);
  }

  Future<void> _offerStoryAction(JsonMap result) async {
    final input = stringValue(result['story_input']).trim();
    if (!mounted || input.isEmpty) return;
    final proceed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('进入剧情处理这个行动？'),
        content: Text('$input\n\n行动尚未执行。进入剧情后可能生成插画。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('继续探索')),
          FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('进入剧情')),
        ],
      ),
    );
    if (!mounted) return;
    if (result.containsKey('landmark_action')) {
      if (proceed != true || _landmarkTarget.isEmpty ||
          novelSceneApproach.value['nonce'] != result['approach_nonce']) {
        if (_inputController.text.isEmpty) {
          _inputController.text = stringValue(result['landmark_action']);
        }
        return;
      }
      _clearTargetSceneActor();
    }
    if (proceed != true) return;
    _showMainView(exploring: false);
    await controller.sendPlayerMessage(input);
  }

  Future<void> _useReferencedItem(String text, String targetId) async {
    try {
      final result = await controller.performSceneInteraction(
        action: targetId != 'self' && text.trim().isEmpty ? 'offer' : 'use',
        targetId: targetId,
        message: text,
        itemId: controller.directInteractionItem?.id ?? '',
      );
      if (!mounted) return;
      if (result['trigger_story'] == true) await _offerStoryAction(result);
      final summary = stringValue(result['summary']);
      if (summary.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
            content: Center(
              child: Text(
                summary,
                style: const TextStyle(
                  color: Colors.white,
                  shadows: [Shadow(color: Colors.black, blurRadius: 5)],
                ),
              ),
            ),
          ),
        );
      }
      if (targetId == 'self') _clearTargetSceneActor();
    } catch (error) {
      if (!mounted) return;
      _inputController.text = text;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  Future<void> _performItemAction(JsonMap entity) async {
    try {
      var quantity = 1;
      if (entity['kind'] == 'item_drop' && stringValue(entity['target_id']).isEmpty) {
        final scene = controller.sceneMap.currentSceneId;
        final item = controller.inventory.storyItems.where((i) => i.id == entity['item_id']).firstOrNull;
        if (item == null) throw const NovelBackendException('物品已不在背包中');
        if (item.quantity > 1) {
          final count = await showNovelItemQuantity(context, item, action: '放下');
          if (!mounted || count == null || scene != controller.sceneMap.currentSceneId) return;
          quantity = count;
        }
      }
      await controller.performSceneInteraction(
        action: entity['kind'] == 'ground_pickup'
            ? 'pickup'
            : (stringValue(entity['target_id']).isEmpty ? 'drop' : 'give'),
        targetId: stringValue(entity['target_id']),
        itemId: stringValue(entity['item_id']),
        groundItemId: stringValue(entity['ground_item_id']),
        dropQuantity: quantity,
        point: asJsonMap(entity['point']),
      );
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  Future<void> _performPlayerAction(String action) async {
    if (controller.isGenerating ||
        controller.isSurvivalActionBusy ||
        _battleOpen ||
        _endingOpen)
      return;
    if (!const {'rest', 'stand', 'sleep'}.contains(action)) return;
    _inputFocusNode.unfocus();
    try {
      await controller.performSurvivalAction(action);
      if (mounted && action == 'sleep' && !controller.survivalDead && !controller.downed) {
        final message = controller.lastSleepCancelled ? '已取消睡眠' : controller.wakeMessage;
        if (message.isNotEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: const Color(0xCC20262D),
            duration: Duration(seconds: controller.lastSleepCancelled ? 2 : 5),
            content: Text(message, textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, height: 1.5)),
          ));
        }
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e is NovelBackendException ? e.message : '操作失败，请重试'),
          ),
        );
    }
  }

  void _clearTargetSceneActor() {
    if (_targetSceneActor == null && _pendingTalkTarget == null &&
        novelSceneApproach.value['action_name'] == null) return;
    setState(() {
      _targetSceneActor = null;
      _pendingTalkTarget = null;
      _pendingItemReference = false;
    });
    controller.referenceInteractionItem(null);
    novelSceneApproach.value = <String, dynamic>{};
  }

  void _sendStoryInput(String text) {
    assert(() {
      debugPrint(
        '[NovelSend] attempt generating=${controller.isGenerating} npcBusy=${controller.isSceneTalking} actionBusy=${controller.isSurvivalActionBusy} battle=${controller.forcedBattlePending} exploring=$_joystickTouched',
      );
      return true;
    }());
    _markScenePlayerActivity();
    if (controller.isSurvivalActionBusy)
      throw const NovelBackendException('正在处理角色动作，请稍后再发送');
    if (controller.isGenerating)
      throw const NovelBackendException('剧情正在生成，请稍后再发送');
    final canQueueSpeech = _joystickTouched && !controller.isCinematic &&
        _landmarkTarget.isEmpty && _actorInputMode != 'interaction' &&
        controller.directInteractionItem == null;
    if (controller.isSceneTalking && (!canQueueSpeech || controller.waitingForSceneReply))
      throw const NovelBackendException('角色正在回应，请稍后再发送');
    if (controller.forcedBattlePending)
      throw const NovelBackendException('请先处理当前战斗');
    if (text.trim().isNotEmpty) _openingInteraction = true;
    final exploring = _joystickTouched && !controller.isCinematic;
    if (exploring && _landmarkTarget.isNotEmpty) {
      unawaited(_offerStoryAction({
        'story_input': '我来到${_landmarkTarget}旁，尝试${text.trim()}',
        'landmark_action': text,
        'approach_nonce': novelSceneApproach.value['nonce'],
      }));
      return;
    }
    final addressed = exploring ? null : _storyTarget;
    final target = !exploring || _actorInputMode == 'choose' ? null : _targetSceneActor;
    if (controller.directInteractionItem != null &&
        target != null &&
        _actorInputMode == 'interaction') {
      unawaited(_useReferencedItem(text, target.id));
      return;
    }
    if (target != null && _actorInputMode == 'interaction') {
      unawaited(
        controller
            .performSceneInteraction(
              targetId: target.id,
              message: text,
              itemId: controller.directInteractionItem?.id ?? '',
            )
            .then(_offerStoryAction)
            .catchError((Object error) {
              if (mounted) {
                _inputController.text = text;
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text('$error')));
              }
            }),
      );
      return;
    }
    unawaited(
      controller
          .sendPlayerInput(
            text,
            exploring: exploring,
            storyTargetName: addressed?.cleanName ?? '',
            targetId: target?.id ?? '',
          )
          .then((result) {
            if (!mounted) return;

            if (addressed != null && addressed == _storyTarget && controller.lastError.isEmpty) {
              _clearStoryTarget();
            }
            if (result['channel'] == 'story' &&
                controller.lastError.isNotEmpty &&
                _inputController.text.isEmpty) {
              _inputController.text = text;
            }
          })
          .catchError((Object error) {
            if (!mounted) return;
            if (_inputController.text.isEmpty) _inputController.text = text;
            if ('$error'.contains('离开范围') || '$error'.contains('走近交谈'))
              _clearTargetSceneActor();
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text('$error')));
          }),
    );
  }

  Future<void> _openStorySettings() => showNovelSettingsSheet(
    context,
    controller,
    immersiveMode: controller.desktopMode,
    onReadingModeChanged: _setReadingMode,
    isAdmin: _isAdmin,
    developerPreview: _isAdmin ? _developerPreviewActions : null,
  );

  Future<void> _processOverlayRequests() async {
    if (!controller.isInitialized || controller.isInitializing || controller.downed || controller.survivalDead) return;

    if (!_battleOpen) {
      final pendingBattleStart = controller.consumePendingBattleStart();
      if (pendingBattleStart != null) {
        _battleOpen = true;
        await _openPendingStoryBattle(pendingBattleStart);
        _battleOpen = false;
        return;
      }

      final battlePayload = controller.consumePendingBattle();
      if (battlePayload != null) {
        _battleOpen = true;
        await _openStoryBattle(battlePayload);
        _battleOpen = false;
        return;
      }
    }
    if (controller.showFateRevert && !_fateOpen) {
      _fateOpen = true;
      await showNovelFateRevertDialog(context, controller);
      controller.showFateRevert = false;
      controller.clearMessages();
      _fateOpen = false;
      return;
    }
    if (controller.showEnding && !_endingOpen) {
      _endingOpen = true;
      controller.showEnding = false;
      controller.clearMessages();
      await showNovelEndingPage(context, controller);
      _endingOpen = false;
      return;
    }
    if (controller.insufficientBalance && !_balanceOpen) {
      _balanceOpen = true;
      await showGeneralDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: '关闭余额提示',
        barrierColor: Colors.black.withOpacity(.80),
        transitionDuration: const Duration(milliseconds: 200),
        pageBuilder: (dialogContext, _, __) {
          return Material(
            color: Colors.transparent,
            child: SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                          decoration: BoxDecoration(
                            color: NovelPalette.panel,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: Colors.white.withOpacity(.08),
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              const Text(
                                '余额不足',
                                style: TextStyle(
                                  color: NovelPalette.text,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 10),
                              const Text(
                                '当前余额不足，无法继续生成剧情。',
                                style: TextStyle(
                                  color: NovelPalette.muted,
                                  fontSize: 11.5,
                                  height: 1.55,
                                ),
                              ),
                              const SizedBox(height: 18),
                              SizedBox(
                                height: 42,
                                child: FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: NovelPalette.accent,
                                    foregroundColor: NovelPalette.accentDark,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                  ),
                                  onPressed: () =>
                                      Navigator.of(dialogContext).pop(),
                                  child: const Text('知道了'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
        transitionBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: ScaleTransition(
              scale: Tween<double>(begin: .97, end: 1).animate(curved),
              child: child,
            ),
          );
        },
      );
      controller.insufficientBalance = false;
      controller.clearMessages();
      _balanceOpen = false;
    }
  }

  @override
  void dispose() {
    _stageScreen.dispose();
    _showFps.dispose();
    _worldClockTimer?.cancel();
    if (_worldClockWasActive)
      unawaited(controller.syncWorldTick(active: false));
    _sceneIdleTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    controller.removeListener(_onControllerChanged);
    novelSceneApproach.removeListener(_onApproachChanged);
    controller.scenePositionUpdates.removeListener(_onTalkRangeChanged);
    _sceneArrivalTimer?.cancel();
    _sceneBarkRefreshTimer?.cancel();
    _sceneRecoveryTimer?.cancel();
    _initRetryTimer?.cancel();
    _inputFocusNode.removeListener(_onWorldFocusChanged);
    _inputController.dispose();
    _inputFocusNode.dispose();

    // 🌟 销毁摇杆控制器
    _joystickIntent.dispose();
    _joystickActive.dispose();

    if (widget.disposeController) controller.dispose();
    super.dispose();
  }

  NovelWeatherEffect get _backendWeatherEffect =>
      novelWeatherEffectFromKey(controller.world.weather);

  NovelTimePeriod get _backendTimePeriod =>
      novelTimePeriodFromKey(controller.effectiveWorldTimePeriodKey);

  NovelWeatherEffect get _activeWeatherEffect =>
      _weatherPreviewOverride ?? _backendWeatherEffect;

  NovelTimePeriod get _activeTimePeriod =>
      _timePreviewOverride ?? _backendTimePeriod;

  String _weatherAudioKey(NovelWeatherEffect effect) {
    return switch (effect) {
      NovelWeatherEffect.rain || NovelWeatherEffect.heavyRain => 'rain',
      NovelWeatherEffect.snow || NovelWeatherEffect.blizzard => 'snow',
      NovelWeatherEffect.thunderstorm => 'thunderstorm',
      _ => 'none',
    };
  }

  Future<void> _syncActiveWeatherAudio({bool force = false}) async {
    if (!controller.isInitialized) return;
    final effect = _activeWeatherEffect;
    final key = _weatherAudioKey(effect);
    final enabled =
        _weatherPreviewOverride != null ||
        controller.settings.weatherEffectsEnabled;
    final token =
        '$key:$enabled:${_weatherPreviewOverride == null ? 'auto' : 'preview'}';
    if (!force && token == _lastWeatherSyncToken) return;
    _lastWeatherSyncToken = token;
    await controller.bgm.setWeatherAmbient(
      key,
      effectsEnabled: enabled,
      force: true,
    );
  }

  final _showFps = ValueNotifier(false);
  final _stageScreen = StageScreen();
  final _sceneTools = NovelSceneDeveloperControls();

  NovelDeveloperPreviewActions get _developerPreviewActions =>
      NovelDeveloperPreviewActions(
        weatherOverride: () => _weatherPreviewOverride,
        timeOverride: () => _timePreviewOverride,
        backgroundPreviewName: () => _backgroundPreviewFileName,
        parallaxStrength: () => _backgroundParallaxStrength,
        setWeatherOverride: _setWeatherPreviewOverride,
        setTimeOverride: _setTimePreviewOverride,
        setParallaxStrength: _setBackgroundParallaxStrength,
        setBackgroundPreview: _setBackgroundPreview,
        clearBackgroundPreview: _clearBackgroundPreview,
        previewSceneArrival: _previewSceneArrival,
        previewStoryBrewing: _previewStoryBrewing,
        previewLoading: _previewLoading,
        previewFailure: _previewFailure,
        previewFateRevert: _previewFateRevert,
        previewBalance: _previewBalance,
        previewDice: _previewDice,
        previewChoices: _previewChoices,
        previewSurroundings: _previewSurroundings,
        previewWorldMap: _previewWorldMap,
        previewExploration: _previewExploration,
        sceneTools: _sceneTools,
        showFps: _showFps,
        previewBattle: _previewBattle,
        previewTimeSkip: _previewTimeSkip,
        previewEndingIntro: _previewEndingIntro,
        previewEnding: _previewEnding,
        previewImageTransition: _previewImageTransition,
        previewAffectionUp: () async =>
            controller.previewDeveloperFeedback('affection_up'),
        previewAffectionDown: () async =>
            controller.previewDeveloperFeedback('affection_down'),
        previewItemObtained: () async =>
            controller.previewDeveloperFeedback('item_obtained'),
        previewScoreGain: () async =>
            controller.previewDeveloperFeedback('score_gain'),
        previewGoalRefresh: () async =>
            controller.previewDeveloperFeedback('goal_refresh'),
        previewGoalSuccess: () async =>
            controller.previewDeveloperFeedback('goal_completed'),
        previewGoalFailure: () async =>
            controller.previewDeveloperFeedback('goal_failed'),
        previewDamageLight: () async =>
            controller.previewDeveloperFeedback('damage_light'),
        previewDamage: () async =>
            controller.previewDeveloperFeedback('damage'),
        previewDamageCritical: () async =>
            controller.previewDeveloperFeedback('damage_critical'),
        testSceneNpcs: controller.backend is! HttpNovelBackend ? null : () => _openNpcTest(true),
        openNpcAgenda: controller.backend is! HttpNovelBackend ? null : () async {
          final backend = controller.backend as HttpNovelBackend;
          final id = controller.sessionId;
          await Navigator.of(context, rootNavigator: true).push<void>(
            MaterialPageRoute(builder: (_) => NpcAgendaPanel(
              load: () => backend.tickWorld(id, active: false, action: 'developer_npc_agenda'),
            )),
          );
        },
        openNpcWorld: controller.backend is! HttpNovelBackend ? null : () => _openNpcTest(false),
        restoreStatus: () async {
          if (controller.isGenerating || controller.isSurvivalActionBusy) {
            throw StateError('请等待当前操作完成');
          }
          await controller.performSurvivalAction('developer_restore');
        },
        previewRecovery: () async =>
            controller.previewDeveloperFeedback('recovery'),
        previewRisk: () async => controller.previewDeveloperFeedback('risk'),
        previewNarrationStyles: _previewNarrationStyles,
        recognizeAndAcquireContent:
            controller.recognizeAndAcquireDeveloperContent,
        testGeneratedOpponent: _previewGeneratedOpponent,
      );

  Future<void> _openNpcTest(bool pond) async {
    if (_npcWorldOpen || !mounted) return;
    _npcWorldOpen = true;
    try {
      _syncOnlineWorldClock();
      final request = (controller.backend as HttpNovelBackend).npcLaboratory;
      await Navigator.of(context, rootNavigator: true).push<void>(
        MaterialPageRoute(builder: (_) => pond
            ? NpcPondPreview(request: request)
            : NpcLaboratory(
                request: request,
                initialModel: controller.settings.npcModel,
                onLocalModel: controller.settings.setNpcModel,
              )),
      );
    } finally {
      _npcWorldOpen = false;
      if (mounted) _syncOnlineWorldClock();
    }
  }

  Future<void> _setWeatherPreviewOverride(NovelWeatherEffect? effect) async {
    if (!mounted) return;
    setState(() => _weatherPreviewOverride = effect);
    _lastWeatherSyncToken = '';
    await _syncActiveWeatherAudio(force: true);
  }

  void _setTimePreviewOverride(NovelTimePeriod? period) {
    if (!mounted) return;
    setState(() => _timePreviewOverride = period);
  }

  void _setBackgroundParallaxStrength(double value) {
    if (!mounted) return;
    setState(() {
      _backgroundParallaxStrength = value.clamp(.15, 2.5).toDouble();
    });
  }

  void _setBackgroundPreview(Uint8List bytes, String fileName) {
    if (!mounted || bytes.isEmpty) return;
    setState(() {
      _backgroundPreviewVersion++;
      _backgroundPreviewBytes = bytes;
      _backgroundPreviewFileName = fileName.trim().isEmpty
          ? '本地背景'
          : fileName.trim();
      _backgroundPreviewOverride = null;
    });
  }

  void _clearBackgroundPreview() {
    if (!mounted) return;
    setState(() {
      _backgroundPreviewBytes = null;
      _backgroundPreviewFileName = null;
      _backgroundPreviewOverride = null;
    });
  }

  Future<void> _setReadingMode(bool immersiveMode) async {
    _inputFocusNode.unfocus();
    FocusManager.instance.primaryFocus?.unfocus();

    setPreviewOrientation(immersiveMode);
    if (controller.desktopMode == immersiveMode) return;

    controller.setDisplayMode(
      immersiveMode ? NovelDisplayMode.desktop : NovelDisplayMode.mobile,
    );
    await Future.wait<void>(<Future<void>>[
      _applyDisplayModeOrientation(immersiveMode),
      _saveDisplayModePreference(immersiveMode),
    ]);

    if (!mounted) return;
  }

  Future<void> _previewSceneArrival() async {
    if (!mounted) return;
    _startSceneArrival(previewTitle: '雾隐长街', previewSubtitle: '夜雨 · 南城旧区');
  }

  Future<void> _previewStoryBrewing() async {
    if (!mounted) return;
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '关闭故事加载预览',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 120),
      pageBuilder: (dialogContext, _, __) {
        return Material(
          color: Colors.transparent,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => Navigator.of(dialogContext).pop(),
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                const NovelBrewingOverlay(),
                SafeArea(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 18),
                      child: Text(
                        '轻触任意位置结束预览',
                        style: TextStyle(
                          color: NovelPalette.text.withOpacity(.46),
                          fontSize: 10.5,
                          letterSpacing: .8,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _previewLoading() async {
    if (!mounted) return;
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierLabel: '关闭载入预览',
      barrierColor: Colors.black,
      transitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (dialogContext, _, __) {
        return Material(
          color: Colors.transparent,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => Navigator.of(dialogContext).pop(),
            child: ColoredBox(
              color: Colors.black.withOpacity(.58),
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xB3FFFFFF),
                      ),
                    ),
                    SizedBox(height: 14),
                    Text(
                      '正在载入梦境…',
                      style: TextStyle(
                        color: NovelPalette.text,
                        letterSpacing: 2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _previewFailure() async {
    if (!mounted) return;
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '关闭失败预览',
      barrierColor: Colors.black.withOpacity(.82),
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (dialogContext, _, __) {
        return Material(
          color: Colors.transparent,
          child: _FatalError(
            message: '开发者预览：模拟场景详情或历史记录请求失败。',
            onRetry: () async => Navigator.of(dialogContext).pop(),
            onBack: () => Navigator.of(dialogContext).pop(),
          ),
        );
      },
    );
  }

  Future<void> _previewFateRevert() async {
    if (!mounted) return;
    await showNovelFateRevertDialog(
      context,
      controller,
      previewOnly: true,
      previewData: const FateRevertData(
        deathCount: 2,
        scoreDeduct: 10,
        totalScore: 90,
        message: '你的意识在黑暗中重新聚拢，命运允许你回到仍可改变的转折点。',
        deathSceneContent: '雨声淹没了最后一句话。',
      ),
    );
  }

  Future<void> _previewBalance() async {
    if (!mounted) return;
    controller.insufficientBalance = true;
    controller.clearMessages();
  }

  Future<void> _previewChoices() async {
    if (!mounted) return;
    const previewChoices = <NovelChoice>[
      NovelChoice(text: '询问她究竟发生了什么', type: 'dialogue'),
      NovelChoice(text: '冒险穿过正在坍塌的回廊', type: 'action', dice: true),
      NovelChoice(text: '迎战挡在前方的对手', type: 'battle'),
    ];

    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '关闭选择框预览',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 120),
      pageBuilder: (dialogContext, _, __) {
        final media = MediaQuery.of(dialogContext);
        final compact = media.size.width <= 600;
        final footerBaseHeight = compact ? 52.0 : 54.0;
        final footerOuterGap = compact ? 4.0 : 6.0;
        const choiceBottomGap = 2.0;
        final bottom =
            media.viewPadding.bottom +
            footerBaseHeight +
            footerOuterGap +
            choiceBottomGap;

        return Material(
          color: Colors.transparent,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(dialogContext).pop(),
                child: const SizedBox.expand(),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: bottom,
                child: NovelChoiceDock(
                  choices: previewChoices,
                  onSelected: (_) {},
                ),
              ),
            ],
          ),
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return FadeTransition(opacity: animation, child: child);
      },
    );
  }

  Future<void> _previewSurroundings() async {
    if (!mounted) return;
    await showNovelSurroundingsDeveloperPreview(
      context,
      controller,
      previewBattleLauncher: _openDeveloperSurroundingsBattle,
    );
  }

  Future<void> _previewWorldMap() async {
    if (!mounted) return;
    await showNovelSceneMapDeveloperPreview(context, controller);
  }

  Future<void> _previewExploration() async {
    if (!mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();

    final initialSceneName = controller.locationTitle.trim().isNotEmpty
        ? controller.locationTitle.trim()
        : '斗破苍穹 乌坦城萧家坊市';

    await Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => NovelExplorationPage(
          dialogueCamera: controller.settings.stageCamera,
          backend: controller.backend,
          controller: controller,
          timePeriod: _timePreviewOverride,
          weatherOverride:_activeWeatherEffect,
          sessionId: controller.sessionId,
          initialSceneName: initialSceneName,
        ),
      ),
    );
  }

  List<YoranBattleSkill> _currentPreviewBattleSkills() {
    final rawSkills = controller.protagonist?.status['skills'];
    final learnedSkills = <YoranBattleSkill>[];
    final seenSkillNames = <String>{'普通攻击'};
    if (rawSkills is List) {
      for (final raw in rawSkills) {
        final skill = YoranBattleSkill.fromState(raw);
        if (skill == null) continue;
        final key = skill.name.replaceAll(RegExp(r'\s+'), '').toLowerCase();
        if (key.isNotEmpty && seenSkillNames.add(key)) {
          learnedSkills.add(skill);
        }
      }
    }
    return learnedSkills.isEmpty
        ? yoranDefaultBattleSkills
        : <YoranBattleSkill>[yoranDefaultBattleSkills.first, ...learnedSkills];
  }

  JsonMap _battleCompanionStateWithPortraitAvatar(JsonMap raw) {
    final normalized = <String, dynamic>{...raw};
    final portrait = stringValue(
      raw['portrait_url'] ??
          raw['portraitUrl'] ??
          raw['portrait'] ??
          raw['tachie'] ??
          raw['image_url'],
    ).trim();

    if (portrait.isNotEmpty) {
      normalized['avatar_url'] = portrait;
      normalized['avatarUrl'] = portrait;
      normalized['avatar'] = portrait;
    }
    return normalized;
  }

  JsonMap _battlePayloadWithPortraitAvatars(JsonMap payload) {
    final normalized = <String, dynamic>{...payload};

    dynamic normalizeList(dynamic value) {
      if (value is! List) return value;
      return value
          .map((item) {
            if (item is Map<String, dynamic>) {
              return _battleCompanionStateWithPortraitAvatar(item);
            }
            if (item is Map) {
              return _battleCompanionStateWithPortraitAvatar(
                item.map<String, dynamic>(
                  (key, value) => MapEntry<String, dynamic>('$key', value),
                ),
              );
            }
            return item;
          })
          .toList(growable: false);
    }

    for (final key in <String>[
      'companions',
      'battle_companions',
      'deployed_companions',
      'allies',
      'party',
    ]) {
      if (normalized.containsKey(key)) {
        normalized[key] = normalizeList(normalized[key]);
      }
    }

    final player = asJsonMap(normalized['player']);
    if (player.isNotEmpty) {
      normalized['player'] = _battleCompanionStateWithPortraitAvatar(player);
    }

    return normalized;
  }

  List<YoranBattleCompanion> _currentBattleCompanions() {
    final result = <YoranBattleCompanion>[];
    final seen = <String>{};
    for (final raw in controller.novelCharacterRoster.values) {
      if (!boolValue(raw['deployed'])) continue;
      final companion = YoranBattleCompanion.fromState(
        _battleCompanionStateWithPortraitAvatar(raw),
      );
      if (companion == null ||
          companion.skills.isEmpty ||
          !seen.add(companion.id)) {
        continue;
      }
      result.add(companion);
      if (result.length >= 3) break;
    }
    return result;
  }

  YoranGeneratedBattleSetup _withLocalCompanionFallback(
    YoranGeneratedBattleSetup setup,
  ) {
    if (setup.companions.isNotEmpty) return setup;
    final companions = _currentBattleCompanions();
    if (companions.isEmpty) return setup;
    return YoranGeneratedBattleSetup(
      battleId: setup.battleId,
      playerName: setup.playerName,
      playerAvatar: setup.playerAvatar,
      playerPortrait: setup.playerPortrait,
      playerSkills: setup.playerSkills,
      companions: companions,
      playerItems: setup.playerItems,
      playerEquipment: setup.playerEquipment,
      enemy: setup.enemy,
      difficultyLabel: setup.difficultyLabel,
      openingEstimate: setup.openingEstimate,
    );
  }

  YoranBattleEnemy _developerSurroundingsEnemy({
    required String name,
    required int quality,
    required bool elite,
    required List<dynamic> equipment,
  }) {
    final normalizedQuality = quality.clamp(1, 6).toInt();
    final equipped = equipment
        .map(YoranBattleEquipment.fromState)
        .whereType<YoranBattleEquipment>()
        .toList(growable: false);

    int slotQuality(String slot) {
      var value = 0;
      for (final item in equipped) {
        if (item.slot == slot) value = math.max(value, item.quality);
      }
      return value.clamp(0, 10).toInt();
    }

    int affixTotal(String key, int cap) {
      var value = 0;
      for (final item in equipped) {
        value += item.affixes[key] ?? 0;
      }
      return value.clamp(0, cap).toInt();
    }

    final upper = slotQuality('upper');
    final face = slotQuality('face');
    final handheld = slotQuality('handheld');
    final lower = slotQuality('lower');
    final playerMaxHp =
        (100 * (1 + upper * .10 + affixTotal('max_hp_percent', 40) / 100))
            .round();
    final playerMaxEnergy =
        (100 * (1 + face * .10 + affixTotal('max_energy_percent', 40) / 100))
            .round();
    final attackMultiplier =
        1 + handheld * .10 + affixTotal('attack_percent', 40) / 100;
    final incomingMultiplier =
        (1 - lower * .05 - affixTotal('defense_percent', 15) / 100)
            .clamp(.35, 1.0)
            .toDouble();

    final ratio = switch (normalizedQuality) {
      1 => .50,
      2 => .70,
      3 => 1.00,
      4 => 1.50,
      5 => 2.00,
      _ => 3.00,
    };
    final playerScaledAttack =
        ratio * attackMultiplier / math.max(.5, incomingMultiplier);
    final attackRatio = ratio * .70 + playerScaledAttack * .30;
    final maxHp = (100 * ratio * .70 + playerMaxHp * ratio * .30)
        .round()
        .clamp(12, 1000)
        .toInt();
    final basicAttackPowerPercent = (65 * attackRatio)
        .round()
        .clamp(35, 220)
        .toInt();
    final difficulty = switch (normalizedQuality) {
      1 => ('轻松', '约为玩家当前战力的50%'),
      2 => ('略弱', '约为玩家当前战力的70%'),
      3 => ('均衡', '约为玩家当前战力的100%'),
      4 => ('危险', '约为玩家当前战力的150%'),
      5 => ('高危', '约为玩家当前战力的200%'),
      _ => ('极危', '约为玩家当前战力的300%'),
    };

    return YoranBattleEnemy(
      name: name.trim().isEmpty ? '测试敌人' : name.trim(),
      maxHp: maxHp,
      currentEnergy: (playerMaxEnergy * ratio).round().clamp(20, 100).toInt(),
      condition: elite ? '高度警戒' : '警戒',
      realm: '探索品质 $normalizedQuality',
      difficultyLabel: difficulty.$1,
      openingEstimate: difficulty.$2,
      basicAttackPowerPercent: basicAttackPowerPercent,
      hitBonus: (4 + normalizedQuality ~/ 2 + (elite ? 1 : 0))
          .clamp(2, 10)
          .toInt(),
      allowInstantDefeat: normalizedQuality >= 6,
      skills: const <YoranBattleSkill>[],
    );
  }

  Future<String?> _openDeveloperSurroundingsBattle({
    required String enemyName,
    required int quality,
    required bool elite,
  }) async {
    if (!mounted) return null;
    FocusManager.instance.primaryFocus?.unfocus();

    final protagonist = controller.protagonist;
    final inventory = _battleInventorySnapshot();
    final enemy = _developerSurroundingsEnemy(
      name: enemyName,
      quality: quality,
      elite: elite,
      equipment: inventory,
    );
    final outcome = await showYoranBattlePage(
      context,
      playerName: protagonist?.name.trim().isNotEmpty == true
          ? protagonist!.name.trim()
          : controller.protagonistName,
      playerAvatar: protagonist?.avatarUrl.trim() ?? '',
      playerPortrait: protagonist?.portraitUrl.trim() ?? '',
      skills: _currentPreviewBattleSkills(),
      companions: _currentBattleCompanions(),
      items: inventory,
      equipment: inventory,
      enemyName: enemy.name,
      enemies: <YoranBattleEnemy>[enemy],
      sceneBackground: controller.currentSceneBackdropUrl.isNotEmpty
          ? controller.currentSceneBackdropUrl
          : controller.world.backgroundUrl.trim(),
      sceneTitle: '探索测试 · 海滩边缘',
      sceneSubtitle: '${elite ? '高级敌人' : '普通敌人'} · 品质 ${quality.clamp(1, 6)}',
      socketService: controller.socket,
    );
    return outcome?.name;
  }

  Future<void> _previewDice() async {
    if (!mounted) return;
    const previewRoll = NovelDiceRoll(
      roll: 18,
      dc: 15,
      skill: '洞察',
      grade: 'success',
      label: '成功',
      effect: 'success',
      narration: '你捕捉到了对方神情里一闪而过的迟疑。',
    );
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierLabel: '关闭判定预览',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 120),
      pageBuilder: (dialogContext, _, __) {
        return Material(
          color: Colors.transparent,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => Navigator.of(dialogContext).pop(),
            child: const NovelDiceOverlay(roll: previewRoll),
          ),
        );
      },
    );
  }

  Future<void> _previewGeneratedOpponent(
    String opponentName,
    String description,
  ) async {
    if (!mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();

    final backend = controller.backend;
    if (backend is! HttpNovelBackend) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('当前后端不支持开发者对手生成接口')));
      return;
    }

    final localPlayer = controller.protagonist;
    final localAvatar = localPlayer?.avatarUrl.trim() ?? '';
    final localPortrait = localPlayer?.portraitUrl.trim() ?? '';
    final localPlayerName = localPlayer?.name.trim().isNotEmpty == true
        ? localPlayer!.name.trim()
        : controller.protagonistName;

    try {
      await controller.refreshNovelCharacterRoster(notify: false);
    } catch (_) {}
    if (!mounted) return;

    await showYoranGeneratedBattlePage(
      context,
      playerName: localPlayerName,
      playerAvatar: localAvatar,
      playerPortrait: localPortrait,
      enemyName: opponentName,
      sceneBackground: controller.currentSceneBackdropUrl.isNotEmpty
          ? controller.currentSceneBackdropUrl
          : controller.world.backgroundUrl.trim(),
      sceneTitle: controller.locationTitle,
      sceneSubtitle: controller.locationSubtitle.trim(),
      socketService: controller.socket,
      setupLoader: () async {
        try {
          final response = await backend.createDeveloperBattleOpponent(
            sessionId: controller.sessionId,
            name: opponentName,
            description: description,
          );
          return _withLocalCompanionFallback(
            YoranGeneratedBattleSetup.fromJson(
              _battlePayloadWithPortraitAvatars(response),
            ),
          );
        } on NovelBackendException catch (error) {
          throw Exception(error.message);
        } on FormatException catch (error) {
          throw Exception(error.message.toString());
        }
      },
      onSettleItems: (consumptions, outcome, rounds, healthPercent) async {
        return backend.settleBattleItems(
          sessionId: controller.sessionId,
          consumptions: consumptions
              .map((item) => item.toJson())
              .toList(growable: false),
          outcome: outcome.name,
        );
      },
      onRetryBattle: () {
        return backend.retryBattleWithCatEyeStone(
          sessionId: controller.sessionId,
        );
      },
    );
  }

  Future<void> _openPendingStoryBattle(NovelPendingBattleStart request) async {
    if (!mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();

    final localPlayer = controller.protagonist;
    final localAvatar = localPlayer?.avatarUrl.trim() ?? '';
    final localPortrait = localPlayer?.portraitUrl.trim() ?? '';
    final localPlayerName = localPlayer?.name.trim().isNotEmpty == true
        ? localPlayer!.name.trim()
        : controller.protagonistName;

    var battleId = '';
    var targetName = request.targetName.trim();
    var battleMode = request.battleMode.trim().isEmpty
        ? 'hostile'
        : request.battleMode.trim().toLowerCase();

    final outcome = await showYoranGeneratedBattlePage(
      context,
      playerName: localPlayerName,
      playerAvatar: localAvatar,
      playerPortrait: localPortrait,
      enemyName: targetName,
      sceneBackground: controller.currentSceneBackdropUrl.isNotEmpty
          ? controller.currentSceneBackdropUrl
          : controller.world.backgroundUrl.trim(),
      sceneTitle: controller.locationTitle,
      sceneSubtitle: controller.locationSubtitle.trim(),
      socketService: controller.socket,
      setupLoader: () async {
        try {
          final response = await request.loadPayload();
          final setup = YoranGeneratedBattleSetup.fromJson(
            _battlePayloadWithPortraitAvatars(response),
          );

          battleId = stringValue(response['battle_id']).trim();
          if (battleId.isEmpty) {
            throw const FormatException('后端没有返回有效的 battle_id');
          }

          final target = asJsonMap(response['target']);
          final design = asJsonMap(response['battle_opponent']);
          final resolvedTargetName = stringValue(
            target['name'],
            setup.enemy.name,
          ).trim();
          if (resolvedTargetName.isNotEmpty) {
            targetName = resolvedTargetName;
          }
          battleMode = stringValue(
            design['battle_mode'],
            battleMode,
          ).trim().toLowerCase();

          return setup;
        } on NovelBackendException catch (error) {
          throw Exception(error.message);
        } on FormatException catch (error) {
          throw Exception(error.message.toString());
        }
      },
      onSettleItems: (consumptions, result, rounds, healthPercent) {
        return controller.settleStoryBattle(
          battleId: battleId,
          outcome: result.name, rounds: rounds, healthPercent: healthPercent,
          consumptions: consumptions
              .map((item) => item.toJson())
              .toList(growable: false),
        );
      },
      onRetryBattle: () {
        return controller.backend.retryBattleWithCatEyeStone(
          sessionId: controller.sessionId,
        );
      },
    );

    if (!mounted) return;
    if (outcome == null) {
      controller.abandonBattleStart(request.optionId);
      return;
    }

    if (request.fromSurroundings) {
      await controller.finishSurroundingsBattle();
      return;
    }

    await controller.continueAfterStoryBattle(
      targetName: targetName,
      battleMode: battleMode,
      outcome: outcome.name,
    );
  }

  Future<void> _openStoryBattle(JsonMap response) async {
    if (!mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      final setup = YoranGeneratedBattleSetup.fromJson(
        _battlePayloadWithPortraitAvatars(response),
      );
      final battleId = stringValue(response['battle_id']).trim();
      final target = asJsonMap(response['target']);
      final design = asJsonMap(response['battle_opponent']);
      final targetName = stringValue(target['name'], setup.enemy.name).trim();
      final battleMode = stringValue(
        design['battle_mode'],
        'hostile',
      ).trim().toLowerCase();
      if (battleId.isEmpty) {
        throw const FormatException('后端没有返回有效的 battle_id');
      }

      final localPlayer = controller.protagonist;
      final localAvatar = localPlayer?.avatarUrl.trim() ?? '';
      final localPortrait = localPlayer?.portraitUrl.trim() ?? '';
      final subtitleParts = <String>[
        if (controller.locationSubtitle.trim().isNotEmpty)
          controller.locationSubtitle.trim(),
        if (setup.difficultyLabel.trim().isNotEmpty)
          setup.difficultyLabel.trim(),
      ];
      final outcome = await showYoranBattlePage(
        context,
        playerBaseHp: setup.playerBaseHp,
        healthPercent: setup.healthPercent,
        playerName: setup.playerName,
        playerAvatar: setup.playerAvatar.trim().isNotEmpty
            ? setup.playerAvatar.trim()
            : localAvatar,
        playerPortrait: setup.playerPortrait.trim().isNotEmpty
            ? setup.playerPortrait.trim()
            : localPortrait,
        skills: setup.playerSkills,
        companions: setup.companions,
        items: setup.playerItems,
        equipment: setup.playerEquipment,
        battleId: battleId,
        onSettleItems: (consumptions, result, rounds, healthPercent) {
          return controller.settleStoryBattle(
            battleId: battleId,
            outcome: result.name, rounds: rounds, healthPercent: healthPercent,
            consumptions: consumptions
                .map((item) => item.toJson())
                .toList(growable: false),
          );
        },
        onRetryBattle: () {
          return controller.backend.retryBattleWithCatEyeStone(
            sessionId: controller.sessionId,
          );
        },
        enemyName: setup.enemy.name,
        enemyPortrait: setup.enemy.portrait,
        enemies: <YoranBattleEnemy>[setup.enemy],
        sceneBackground: controller.currentSceneBackdropUrl.isNotEmpty
            ? controller.currentSceneBackdropUrl
            : controller.world.backgroundUrl.trim(),
        sceneTitle: controller.locationTitle,
        sceneSubtitle: subtitleParts.join(' · '),
        socketService: controller.socket,
      );
      if (!mounted || outcome == null) return;
      await controller.continueAfterStoryBattle(
        targetName: targetName,
        battleMode: battleMode,
        outcome: outcome.name,
      );
    } catch (error) {
      if (!mounted) return;
      final message = error is NovelBackendException
          ? error.message
          : error is FormatException
          ? error.message.toString()
          : '进入战斗失败，请稍后重试。';
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Map<String, dynamic> _battleInventoryState(NovelInventoryItem item) {
    final raw = item.raw.map<String, dynamic>(
      (key, value) => MapEntry<String, dynamic>('$key', value),
    );
    return <String, dynamic>{
      ...raw,
      'id': item.id,
      'name': item.name,
      'type': item.itemType,
      'quantity': item.quantity,
      'description': item.description,
      'equipped': item.isEquipped,
    };
  }

  List<Map<String, dynamic>> _battleInventorySnapshot() {
    final data = controller.inventory;
    final result = <Map<String, dynamic>>[];
    final seen = <String>{};
    for (final item in <NovelInventoryItem>[
      ...data.storyItems,
      ...data.consumables,
    ]) {
      final key = item.id.trim().isNotEmpty
          ? 'id:${item.id.trim()}'
          : '${item.itemType.trim()}:${item.name.trim()}';
      if (seen.add(key)) result.add(_battleInventoryState(item));
    }
    return result;
  }

  Future<void> _previewBattle() async {
    if (!mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();

    try {
      await Future.wait<void>(<Future<void>>[
        controller.refreshCharacterStatus(notify: false),
        controller.refreshNovelCharacterRoster(notify: false),
      ]);
    } catch (_) {}
    if (!mounted) return;

    final protagonist = controller.protagonist;
    final battleSkills = _currentPreviewBattleSkills();
    final battleCompanions = _currentBattleCompanions();
    final battleInventory = _battleInventorySnapshot();

    await showYoranBattlePage(
      context,
      playerName: protagonist?.name.trim().isNotEmpty == true
          ? protagonist!.name.trim()
          : controller.protagonistName,
      playerAvatar: protagonist?.avatarUrl.trim() ?? '',
      playerPortrait: protagonist?.portraitUrl.trim() ?? '',
      skills: battleSkills,
      companions: battleCompanions,
      items: battleInventory,
      equipment: battleInventory,
      enemyName: '赛诺',
      enemyPortrait: 'assets/images/red_wolf.png',
      sceneBackground: controller.currentSceneBackdropUrl.isNotEmpty
          ? controller.currentSceneBackdropUrl
          : controller.world.backgroundUrl.trim(),
      sceneTitle: controller.locationTitle,
      sceneSubtitle: controller.locationSubtitle,
      socketService: controller.socket,
    );
  }

  Future<void> _previewTimeSkip() async {
    if (!mounted) return;
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierLabel: '关闭时间跳转预览',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (dialogContext, _, __) {
        return Material(
          color: Colors.transparent,
          child: NovelTimeSkipOverlay(
            label: '三日后',
            onDismiss: () => Navigator.of(dialogContext).pop(),
          ),
        );
      },
    );
  }

  Future<void> _previewEndingIntro() async {
    if (!mounted) return;
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierLabel: '关闭终章转场预览',
      barrierColor: Colors.black,
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (dialogContext, _, __) {
        return Material(
          color: Colors.black,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => Navigator.of(dialogContext).pop(),
            child: const ColoredBox(
              color: Colors.black,
              child: Center(
                child: Text(
                  '故事走向终章',
                  style: TextStyle(
                    color: NovelPalette.text,
                    fontSize: 18,
                    letterSpacing: 5,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _previewEnding() async {
    if (!mounted) return;
    const previewEnding = NovelEnding(
      title: '风停在黎明之前',
      code: 'ENDING  ·  01',
      text: '漫长的夜终于退去。你回头望向走过的路，那些选择、失去与相逢，都在晨光里有了新的意义。',
      milestones: <String>['第一次并肩走过雨夜', '在最危险的时刻选择相信彼此', '兑现了最初的约定'],
      triggeredEvents: <String>['隐藏线索被完整揭开', '关键角色关系达到最终阶段'],
      affection: 86,
      romance: 72,
    );

    await showNovelEndingPage(
      context,
      controller,
      endingOverride: previewEnding,
    );
  }

  Future<void> _previewImageTransition() async {
    if (!mounted) return;

    final randomTimestamp = DateTime.now().millisecondsSinceEpoch;
    final testUrl = 'https://picsum.photos/1080/1920?random=$randomTimestamp';

    setState(() {
      _backgroundPreviewBytes = null;
      _backgroundPreviewFileName = '背景过渡测试';
      _backgroundPreviewOverride = testUrl;
    });
  }

  Future<void> _previewNarrationStyles() async {
    if (!mounted) return;
    await NovelNarrationStylePreview.show(context);
  }

  /// 初始化失败（断网/超时等）：不返回首页，按退避无限重试 controller.initialize()。
  void _scheduleInitRetry() {
    if (!mounted || _initRetryTimer != null) return;
    final delay = _recoveryDelay(_initRetryAttempt);
    _initRetryAttempt++;
    _initRetryTimer = Timer(delay, () async {
      _initRetryTimer = null;
      if (!mounted) return;
      await _retryInitializeNow();
    });
  }

  Future<void> _retryInitializeNow() async {
    if (!mounted || controller.isInitialized || controller.isInitializing) {
      return;
    }
    controller.clearMessages();
    await controller.initialize();
    if (!mounted) return;
    if (controller.isInitialized) {
      _restoreEntryMode();
      _initRetryAttempt = 0;
      _syncSceneArrival();
      _syncSceneRecovery();
      _scheduleSceneBarkRefresh(force: true);
      unawaited(_syncActiveWeatherAudio(force: true));
    } else {
      setState(() {}); // 仍失败：触发 build，继续排下一次重试
    }
  }

  // 仅用于余额不足这类“重试也没用”的初始化失败，保留原有返回首页行为。
  void _handleLoadFailure(VoidCallback openDrawer) {
    if (_loadFailureHandled) return;
    _loadFailureHandled = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      controller.clearMessages();

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('场景载入异常，已自动为您返回首页'),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
        ),
      );

      final callback = widget.onBack;
      if (callback != null) {
        callback();
      } else {
        openDrawer();
      }
    });
  }

  void _back() {
    final callback = widget.onBack;
    if (callback != null) {
      callback();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _showQuestDetails() async {
    await controller.refreshCurrentGoal();
    if (!mounted) return;
    final contract = controller.currentQuestContract;
    final board = controller.eventBoard;
    final lead = asJsonMap(board['lead']);
    final showLead = lead.isNotEmpty && controller.currentGoal == '自由探索' &&
        stringValue(board['personal']).isEmpty && stringValue(board['focus']).isEmpty;
    final overview = controller.goalHeadline;
    final steps = controller.subtasks
        .where(
          (task) =>
              board.isNotEmpty ||
              task['node_id'] == controller.currentGoalNodeId,
        )
        .toList();
    final history = [
      ...asJsonList(board['history']),
      ...steps.where((s) => s['status'] == 'completed'),
    ];
    steps.removeWhere((s) => s['status'] == 'completed');
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('任务日志', style: Theme.of(context).textTheme.titleLarge),
              if (_joystickTouched && controller.sentences.isNotEmpty &&
                  !_manualPause && !controller.isGenerating && !controller.forcedBattlePending)
                TextButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    _selectPrimaryTab(_NovelPrimaryTab.journey);
                    controller.rewindReader();
                  },
                  icon: const Icon(Icons.history, size: 18),
                  label: const Text('回看剧情'),
                ),
              const SizedBox(height: 16),
              NovelQuestBrief(
                quest: showLead ? lead : contract,
                headline: showLead ? stringValue(lead['goal']) : overview,
                extra: !showLead && controller.readerGoal != overview ? controller.readerGoal : '',
              ),
              if (lead.isNotEmpty && !showLead)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text("主线线索 · ${stringValue(lead['scene'])}"),
                  subtitle: Text(stringValue(lead['goal'])),
                  children: [Text(stringValue(lead['hint']))],
                ),
              if (steps.isNotEmpty) ...[
                const SizedBox(height: 20),
                const Text('生存与可选行动', style: TextStyle(fontWeight: FontWeight.w700)),
                for (final step in steps)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(step['status'] == 'completed'
                        ? Icons.check_circle_outline : Icons.radio_button_unchecked, size: 19),
                    title: Text(stringValue(step['title'])),
                    subtitle: stringValue(step['completion_evidence']).isEmpty
                        ? null : Text(stringValue(step['completion_evidence'])),
                  ),
                if (!_joystickTouched && controller.canExploreScene && !controller.isGenerating &&
                    !controller.hasNext && !controller.isReaderRevealing && !controller.forcedBattlePending &&
                    !controller.showEnding && !controller.isCinematic && !controller.pendingFateRevert &&
                    steps.any((s) => s['status']=='active'))
                  TextButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      _showMainView(exploring: true);
                    },
                    icon: const Icon(Icons.explore_outlined, size: 18),
                    label: const Text('去探索'),
                  ),
              ],
              if (board.isNotEmpty) _EventChoices(controller: controller),
              for (final status in ['completed', 'missed'])
                if (history.any((row) => row['status'] == status))
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text(status == 'completed' ? '已完成' : '已错过'),
                    children: [
                      for (final row in history.where((r) => r['status'] == status))
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(stringValue(row['title'])),
                          subtitle: Text([
                            for (final key in ['scene', 'completion_evidence', 'effect'])
                              if (stringValue(row[key]).isNotEmpty) stringValue(row[key]),
                          ].join(' · ')),
                        ),
                    ],
                  ),
            ],
          ),
        ),
      ),
    );
  }

  void _showMainView({required bool exploring}) {
    if (_manualPause && !exploring && _joystickTouched) return;
    controller.stageGate.cancel();
    if (exploring && controller.currentStage != null) controller.stage.clear();
    FocusManager.instance.primaryFocus?.unfocus();
    _joystickActive.value = false;
    _joystickIntent.value = Offset.zero;
    unawaited(controller.bgm.stopTypingSound());
    setState(() {
      _characterOpenedFromAvatar = false;
      _primaryTab = _NovelPrimaryTab.story;
      _mountedPrimaryTabs.add(_NovelPrimaryTab.story);
      _joystickTouched = exploring;
      if (exploring) _storyTarget = null;
    });
    _syncOnlineWorldClock();
  }

  void _selectPrimaryTab(_NovelPrimaryTab tab) {
    if (tab == _NovelPrimaryTab.journey) {
      _clearTargetSceneActor();
      _showMainView(exploring: false);
      return;
    }
    if (_primaryTab == tab) {
      if (_characterOpenedFromAvatar) {
        setState(() => _characterOpenedFromAvatar = false);
      }
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();

    if (tab != _NovelPrimaryTab.story) {
      unawaited(controller.bgm.stopTypingSound());
    }
    setState(() {
      _characterOpenedFromAvatar = false;
      _primaryTab = tab;
      _mountedPrimaryTabs.add(tab);
    });
    _syncOnlineWorldClock();
  }

  String _characterArchiveKey(NovelCharacter character) =>
      character.id.trim().isNotEmpty
      ? character.id.trim()
      : character.name.trim();

  void _focusCharacterInArchive(NovelCharacter character) {
    final key = _characterArchiveKey(character);
    if (key.isEmpty) return;

    FocusManager.instance.primaryFocus?.unfocus();
    unawaited(controller.bgm.stopTypingSound());

    setState(() {
      _characterFocusKey = key;
      _characterFocusRequestId++;
      _characterOpenedFromAvatar = true;
      _primaryTab = _NovelPrimaryTab.characters;
      _mountedPrimaryTabs.add(_NovelPrimaryTab.characters);
    });
    _syncOnlineWorldClock();
  }

  void _openHostCharacterArchive() {
    final host = controller.protagonist;
    if (host == null) {
      FocusManager.instance.primaryFocus?.unfocus();
      unawaited(controller.bgm.stopTypingSound());
      setState(() {
        _characterOpenedFromAvatar = true;
        _primaryTab = _NovelPrimaryTab.characters;
        _mountedPrimaryTabs.add(_NovelPrimaryTab.characters);
      });
      _syncOnlineWorldClock();
      return;
    }
    _focusCharacterInArchive(host);
  }

  Future<void> _openCurrentSpeakerProfile() async {
    final character = controller.currentSpeakerCharacter;
    if (character == null || !mounted) return;
    _focusCharacterInArchive(character);
  }

  Widget _buildPrimaryArchiveTab(_NovelPrimaryTab tab) {
    return switch (tab) {
      _NovelPrimaryTab.characters => NovelCharactersTab(
        controller: controller,
        focusCharacterKey: _characterFocusKey,
        focusRequestId: _characterFocusRequestId,
        onBackToStory: _characterOpenedFromAvatar
            ? () => _selectPrimaryTab(_NovelPrimaryTab.story)
            : null,
      ),
      _NovelPrimaryTab.team => NovelTeamTab(controller: controller),
      _NovelPrimaryTab.inventory => NovelInventoryTab(controller: controller),
      _NovelPrimaryTab.journey => const SizedBox.shrink(),
      _NovelPrimaryTab.world => NovelWorldMapTab(
        controller: controller,
        onLandmark: _walkToLandmark,
        onMoveStarted: () => _selectPrimaryTab(_NovelPrimaryTab.story),
      ),
      _NovelPrimaryTab.story => const SizedBox.shrink(),
    };
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _onExplorationMotion(),
      onPointerMove: (_) => _onExplorationMotion(),
      onPointerSignal: (_) => _onExplorationMotion(),
      child: GameShell(
        activeScenarioId: controller.scenarioId,
        onDrawerChanged: (open) {
          if (!mounted) return;
          setState(() => _drawerOpen = open);
          _syncOnlineWorldClock();
        },
        resizeToAvoidBottomInset: false,
        backgroundColor: controller.settings.backgroundColor,
        builder: (context, openDrawer) {
          return AnimatedBuilder(
            animation: Listenable.merge(<Listenable>[
              controller,
              controller.settings,
              novelDisplayMode,
            ]),
            builder: (context, _) {
              final canExitStory = _canEnterExploration;

              final isExploring = canExitStory && _joystickTouched;
              final landmark = isExploring ? _landmarkTarget : '';
              final inputActor = isExploring
                  ? (_actorInputMode == 'choose' || _targetSceneActor == null
                      ? null : _resolveSceneActorVisuals(_targetSceneActor!))
                  : _storyTarget;
              final explorationActive =
                  isExploring && _primaryTab == _NovelPrimaryTab.story;
              final freezeScene = _worldPaused || controller.isGenerating || controller.downed;
              final canMove = explorationActive && !freezeScene;
              final pauseable = explorationActive || (controller.usesStoryMap &&
                  _primaryTab == _NovelPrimaryTab.story && !_battleOpen && !_endingOpen);
              final togglePause = pauseable && !controller.isSurvivalActionBusy
                  ? _toggleWorldPause : null;
              final hasBackgroundPreview =
                  (_backgroundPreviewBytes?.isNotEmpty ?? false) ||
                  (_backgroundPreviewOverride?.trim().isNotEmpty ?? false);
              final allowMap = !isExploring && !hasBackgroundPreview && _explorationSceneLoaded &&
                  !controller.isCinematic && !controller.forcedBattlePending && !controller.showEnding;
              final waitingForStage = controller.stagingOpening &&
                  !_explorationSceneLoaded && !_readWithoutMap;
              final stage = allowMap ? controller.currentStage : null;
              final liveStage = controller.stage.active || controller.stagingOpening ? stage : null;
              final illustrated = controller.usesStoryMap && !controller.settings.stageCamera &&
                  controller.storyIllustrationsEnabled && controller.currentStoryboardReadyImageUrl.isNotEmpty;
              final keepMapVisible = !illustrated && (stage != null ||
                  (allowMap && (controller.usesStoryMap || controller.isGenerating)) ||
                  (_continuingFromExploration && controller.isGenerating));
              final screen = keepMapVisible && controller.usesStoryMap &&
                  controller.settings.stageCamera && !controller.isGenerating &&
                  _primaryTab == _NovelPrimaryTab.story
                  ? _stageScreen : null;
              final hasDialogueBackground = !keepMapVisible && (
                  hasBackgroundPreview ||
                  (controller.storyIllustrationsEnabled &&
                      controller.currentStoryboardReadyImageUrl.isNotEmpty));

              // A refresh can temporarily hide controls. Release held input,
              // but keep the user's exploration choice across the same turn.
              if (!canMove && (_joystickActive.value ||
                  _joystickIntent.value != Offset.zero)) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted || (_canEnterExploration && _joystickTouched &&
                      !_worldPaused && !controller.downed)) return;
                  _joystickActive.value = false;
                  _joystickIntent.value = Offset.zero;
                });
              }
              if (_joystickTouched && _mustLeaveExploration) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && _joystickTouched && _mustLeaveExploration) {
                    setState(() => _joystickTouched = false);
                  }
                });
              }
              final loadFailed =
                  !controller.isInitializing &&
                  !controller.isInitialized &&
                  controller.lastError.isNotEmpty;
              final hasRuntimeSceneError =
                  !loadFailed &&
                  (controller.lastError.isNotEmpty || _sceneRecoveryActive);

              if (controller.isInitialized) {
                _loadFailureHandled = false;
              } else if (loadFailed) {
                if (controller.insufficientBalance) {
                  _handleLoadFailure(openDrawer);
                } else {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) _scheduleInitRetry();
                  });
                }
              }

              final rootMedia = MediaQuery.of(context);
              novelDisplayMode.ensureInitialized(
                viewportWidth: rootMedia.size.width,
                nativeMobile: _isNativeMobilePlatform,
              );
              final desktopMode = controller.desktopMode;

              // Don't mount the map at the pre-rotation size during session restoration.
              if (!_displayReady || (!controller.isInitialized && !loadFailed)) {
                return const ColoredBox(
                  color: Color(0xFF090A09),
                  child: Center(
                    child: SizedBox.square(
                      dimension: 24,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white54),
                    ),
                  ),
                );
              }

              // 通过 defaultTargetPlatform 判断是否为真正的桌面系统
              final isDesktopOS =
                  defaultTargetPlatform == TargetPlatform.macOS ||
                  defaultTargetPlatform == TargetPlatform.windows ||
                  defaultTargetPlatform == TargetPlatform.linux;

              final previewingPhoneOnDesktop =
                  !desktopMode && isDesktopOS && rootMedia.size.width > 600;
              const referencePhoneSize = Size(430, 932);
              final previewHeight = previewingPhoneOnDesktop
                  ? math.min(referencePhoneSize.height, rootMedia.size.height)
                  : rootMedia.size.height;
              final previewWidth = previewingPhoneOnDesktop
                  ? math.min(
                      referencePhoneSize.width,
                      previewHeight *
                          referencePhoneSize.width /
                          referencePhoneSize.height,
                    )
                  : rootMedia.size.width;
              final mobilePreviewSize = Size(previewWidth, previewHeight);
              final previewScale = previewingPhoneOnDesktop
                  ? previewHeight / referencePhoneSize.height
                  : 1.0;
              final simulatedPhoneSafeArea = EdgeInsets.only(
                top: 47.0 * previewScale,
                bottom: 34.0 * previewScale,
              );
              final effectiveMedia = previewingPhoneOnDesktop
                  ? rootMedia.copyWith(
                      size: mobilePreviewSize,
                      padding: simulatedPhoneSafeArea,
                      viewPadding: simulatedPhoneSafeArea,
                      viewInsets: EdgeInsets.zero,
                    )
                  : rootMedia.copyWith(size: mobilePreviewSize);
              final gameViewport = NovelViewportMetrics.fromMediaQuery(effectiveMedia);
              final keyboardInset = rootMedia.viewInsets.bottom;
              final keyboardActive = gameViewport.narrowWidth && keyboardInset > 0;

              final showBottomNav =
                  controller.storyStarted &&
                  !controller.isCinematic &&
                  !_endingOpen &&
                  !_battleOpen &&
                  !keyboardActive;

              final gameScaffold = Scaffold(
                resizeToAvoidBottomInset: false,
                backgroundColor: controller.settings.backgroundColor,
                body: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    IgnorePointer(
                      ignoring: _manualPause,
                      child: NovelStageView(
                        screen: screen,
                        child: NovelExplorationPage(
                          stageScreen: screen,
                          dialogueCamera: controller.settings.stageCamera,
                          developerControls: _sceneTools,
                          backend: controller.backend,
                          controller: controller,
                          timePeriod: _timePreviewOverride,
                          showWeather: false,
                          weatherOverride:_activeWeatherEffect,
                          nativeWeatherEnabled:_weatherPreviewOverride!=null||controller.settings.weatherEffectsEnabled,
                          onNativeWeatherChanged:(active){
                            if(mounted && _nativeSceneWeatherActive!=active)setState(()=>_nativeSceneWeatherActive=active);
                          },
                          onStreetInset: (height) {
                            if (mounted && _streetInset != height) setState(() => _streetInset = height);
                          },
                          onSceneLoadedChanged: (loaded) {
                            if (mounted && _explorationSceneLoaded != loaded) {
                              setState(() => _explorationSceneLoaded = loaded);
                            }
                          },
                          keepMapVisible: keepMapVisible || explorationActive,
                          worldPaused: freezeScene,
                          stage: liveStage,
                          sceneCharacters: _mapActors(liveStage),
                          speechEnabled:
                              canMove &&
                              !_inputFocusNode.hasFocus &&
                              !keyboardActive &&
                              !controller.isSceneTalking &&
                              !controller.isSceneConversationPlaying &&
                              !controller.isGenerating &&
                              !controller.forcedBattlePending &&
                              _primaryTab == _NovelPrimaryTab.story,
                          movementEnabled: canMove,
                          textInputFocusNode: _inputFocusNode,
                          // Input pauses the simulation, but the hearing preview needs focus.
                          nearbySpeech: explorationActive && !_worldBlocked &&
                              !controller.isGenerating && !controller.isCinematic &&
                              !controller.forcedBattlePending &&
                              landmark.isEmpty && (_targetSceneActor == null || _actorInputMode == 'choose') &&
                              controller.interactionItem == null && !_battleOpen && !_endingOpen,
                          keyboardMovementEnabled:
                              controller.storyStarted &&
                              canMove &&
                              !_fateOpen &&
                              !_endingOpen &&
                              !_balanceOpen &&
                              !_battleOpen,
                          loadRegions: (scene) => controller.backend.sendSceneTalk({
                            'event': 'plate_regions',
                            'scene_id': scene,
                            'session_id': int.parse(controller.sessionId),
                          }),
                          onCharacterTap: _handleExplorationEntityTap,
                          sessionId: controller.sessionId,
                          initialSceneName: controller.locationTitle.isNotEmpty
                              ? controller.locationTitle
                              : '斗破苍穹 乌坦城萧家坊市',
                          asLayer: true,
                          canExitStory: canMove,
                          joystickIntent: _joystickIntent,
                          joystickActive: _joystickActive,
                          onExitStoryTriggered: () {
                            FocusManager.instance.primaryFocus?.unfocus();
                            if (!_joystickTouched) {
                              setState(() => _joystickTouched = true);
                            }
                          },
                        ),
                      ),
                    ),

                    Positioned.fill(child: ValueListenableBuilder<bool>(
                      valueListenable: novelMapEditorVisible,
                      builder: (_, editing, hud) => Offstage(offstage: editing, child: hud),
                      child: Stack(fit: StackFit.expand, children: [
                    if (!isExploring && !keepMapVisible)
                    IgnorePointer(
                      ignoring: isExploring,
                      child: AnimatedOpacity(
                        opacity: isExploring ? 0.0 : 1.0,
                        duration: const Duration(milliseconds: 400),
                        child: BackdropFilter(
                          // An empty dialogue image reveals the existing movable scene.
                          filter: ImageFilter.blur(
                            sigmaX: hasDialogueBackground ? 12 : 0,
                            sigmaY: hasDialogueBackground ? 12 : 0,
                          ),
                          child: Container(
                            color: Colors.black.withOpacity(
                              hasDialogueBackground ? 0.55 : 0.16,
                            ),
                          ),
                        ),
                      ),
                    ),

                    if (!isExploring && !keepMapVisible && (controller.storyIllustrationsEnabled || hasBackgroundPreview))
                      IgnorePointer(
                        child: RepaintBoundary(
                          child: AnimatedOpacity(
                            opacity: isExploring ? 0.0 : 1.0,
                            duration: const Duration(milliseconds: 300),
                            child: _NovelStoryboardStage(
                              controller: controller,
                              fallbackAsset:
                                  widget.fallbackBackgroundAsset
                                      .trim()
                                      .isNotEmpty
                                  ? widget.fallbackBackgroundAsset.trim()
                                  : 'assets/images/background_home.png',
                              weatherEffect: NovelWeatherEffect.none,
                              timePeriod: _activeTimePeriod,
                              parallaxStrength: _backgroundParallaxStrength,
                              backgroundPreviewBytes: _backgroundPreviewBytes,
                              backgroundPreviewUrl:
                                  _backgroundPreviewOverride ?? '',
                              backgroundPreviewCacheKey:
                                  'developer-background-$_backgroundPreviewVersion',
                            ),
                          ),
                        ),
                      ),

                    // One weather layer above every visual background, below interactive UI.
                    if (!_nativeSceneWeatherActive && (_explorationSceneLoaded ||
                            hasBackgroundPreview ||
                            hasDialogueBackground) &&
                        (_weatherPreviewOverride != null ||
                            controller.settings.weatherEffectsEnabled) &&
                        _activeWeatherEffect != NovelWeatherEffect.none)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: RepaintBoundary(
                            child: NovelWeatherOverlay(
                              key: const ValueKey('novel-scene-weather'),
                              effect: _activeWeatherEffect,
                            ),
                          ),
                        ),
                      ),

                    SafeArea(
                      minimum: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final viewport = NovelViewportMetrics.of(
                            context,
                            desktopMode: desktopMode,
                          );
                          final compact = viewport.compactChrome;
                          final shortWide = viewport.shortWide;
                          final sceneArrivalTitle =
                              _sceneArrivalPreviewTitle ??
                              controller.locationTitle;
                          final sceneArrivalSubtitle =
                              _sceneArrivalPreviewSubtitle ??
                              controller.locationSubtitle;
                          final sceneHudTransitionDuration = _sceneArrivalActive
                              ? const Duration(milliseconds: 180)
                              : const Duration(milliseconds: 620);

                          return Stack(
                            clipBehavior: Clip.none,
                            children: <Widget>[
                              if (controller.storyStarted &&
                                  controller.isCinematic)
                                Positioned.fill(
                                  child: NovelCinematicControls(
                                    controller: controller,
                                    text:
                                        controller
                                            .currentSentence
                                            ?.readerText ??
                                        '',
                                    speakerName: controller.currentSpeakerName,
                                    isGenerating: controller.isGenerating,
                                    isFirst: !controller.hasPrevious,
                                    isLast: !controller.hasNext,
                                    fontFamily: controller.settings.fontFamily,
                                    fontSize: controller.settings.fontSize,
                                    onRevert: () => showNovelRevertDialog(
                                      context,
                                      controller,
                                    ),
                                    onPrevious: controller.goPrevious,
                                    onNext: controller.goNext,
                                    onContinue:
                                        controller.hasNext ||
                                            controller.pendingFateRevert
                                        ? controller.goNext
                                        : controller.continueStory,
                                  ),
                                ),
                              if (waitingForStage && _primaryTab == _NovelPrimaryTab.story)
                                Positioned(
                                  bottom: MediaQuery.paddingOf(context).bottom + 96,
                                  left: 0, right: 0,
                                  child: Center(child: TextButton(
                                    onPressed: () => setState(() => _readWithoutMap = true),
                                    child: const Text('先读文字', style: TextStyle(color: Colors.white70)),
                                  )),
                                ),
                              // Reader gestures stay below the interactive HUD.
                              if (controller.storyStarted && !waitingForStage &&
                                  !controller.isCinematic)
                                Align(
                                  key: const ValueKey<String>(
                                    'novel-story-reader-stage',
                                  ),
                                  alignment: Alignment.bottomCenter,
                                  child: Padding(
                                    padding: EdgeInsets.zero,
                                    child: SizedBox(
                                      width: desktopMode
                                          ? constraints.maxWidth
                                          : math.min(
                                              720.0,
                                              constraints.maxWidth,
                                            ),
                                      child: NovelChoiceDockActionScope(
                                        visible: false,
                                        label: '',
                                        attention: false,
                                        loading: false,
                                        onTap: () {},
                                        child: NovelDialogPanel(
                                          quickItems: isExploring && !_battleOpen && !_endingOpen
                                              ? (
                                                  enabled: canMove,
                                                  onSelected: (item) {
                                                    if (_targetSceneActor != null) {
                                                      setState(() => _actorInputMode = 'interaction');
                                                    }
                                                  },
                                                  onDragging: (value) {
                                                    if (mounted) setState(() => _itemDragging = value);
                                                  },
                                                )
                                              : null,
                                          stageScreen: screen,
                                          illustratedReading: illustrated || !controller.usesStoryMap || controller.currentPortraitUrl.trim().isEmpty,
                                          controller: controller,
                                          isExploring: isExploring,
                                          bottomReservedHeight: isExploring ? _streetInset : 0,
                                          active:
                                              _primaryTab ==
                                                  _NovelPrimaryTab.story &&
                                              !_manualPause &&
                                              !(controller.isPrologue && _worldPaused) &&
                                              !isExploring,
                                          textController: _inputController,
                                          focusNode: _inputFocusNode,
                                          onSend: _sendStoryInput,
                                          onStageFinished: () {
                                            if (_canEnterExploration && !_manualPause) {
                                              _showMainView(exploring: true);
                                            }
                                          },
                                          onContinue: controller.continueStory,
                                          onForceContinue:
                                              controller.forceContinue,
                                          onOpenChoices: () =>
                                              showNovelChoicesSheet(
                                                context,
                                                controller,
                                              ),
                                          onOpenInventory: () =>
                                              _selectPrimaryTab(
                                                _NovelPrimaryTab.inventory,
                                              ),
                                          onOpenCharacters: () =>
                                              _selectPrimaryTab(
                                                _NovelPrimaryTab.characters,
                                              ),
                                          onOpenJourney: () =>
                                              _selectPrimaryTab(
                                                _NovelPrimaryTab.journey,
                                              ),
                                          onRevert: () => showNovelRevertDialog(
                                            context,
                                            controller,
                                          ),
                                          onOpenPortrait:
                                              controller
                                                      .currentSpeakerCharacter ==
                                                  null
                                              ? null
                                              : _openCurrentSpeakerProfile,
                                          targetActorName: landmark.isNotEmpty ? landmark : inputActor?.cleanName ?? '',
                                          targetActorAvatarUrl: _targetImageSource(inputActor),
                                          targetActorMode: landmark.isNotEmpty ? 'landmark' : isExploring ? _actorInputMode : 'story',
                                          onClearTargetActor: isExploring ? _clearTargetSceneActor : _clearStoryTarget,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              Align(
                                alignment: Alignment.topCenter,
                                child: NovelTopHud(
                                  controller: controller,
                                  paused: _manualPause,
                                  onTogglePause: togglePause,
                                  onMenu: widget.onBack ?? openDrawer,
                                  onOpenProfile: _openHostCharacterArchive,
                                  onOpenStore: () =>
                                      showNovelStoreSheet(context, controller),
                                  onOpenSettings: _openStorySettings,
                                ),
                              ),

                              if ((!desktopMode || MediaQuery.orientationOf(context) != Orientation.landscape) &&
                                  controller.storyStarted &&
                                  !controller.isCinematic &&
                                  !keyboardActive &&
                                  !_battleOpen &&
                                  !_endingOpen &&
                                  controller.storyClock.enabled)
                                Positioned(
                                  right: compact ? 10 : 18,
                                  top: shortWide ? 42 : 60,
                                  child: NovelWorldClockControl(
                                    environment: asJsonMap(controller.survivalState['environment']),
                                    clock: controller.storyClock,
                                    compact: compact,
                                    stacked: true,
                                    paused: _manualPause,
                                    onToggle: togglePause,
                                  ),
                                ),

                              if (controller.storyStarted &&
                                  !keyboardActive)
                                Positioned(
                                  left: 0,
                                  top: shortWide ? 48 : 56,
                                  child: AnimatedSlide(
                                    duration: sceneHudTransitionDuration,
                                    curve: Curves.easeOutCubic,
                                    offset: _sceneArrivalActive
                                        ? const Offset(-.04, 0)
                                        : Offset.zero,
                                    child: AnimatedOpacity(
                                      duration: sceneHudTransitionDuration,
                                      curve: Curves.easeOutCubic,
                                      opacity: _sceneArrivalActive ? 0 : 1,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (_showLegacyLocationHud)
                                            NovelLocationHud(
                                              title:
                                                  controller.locationHudTitle,
                                              loading: false,
                                              onTap: null,
                                            ),
                                          if (_showLegacyLocationHud)
                                            const SizedBox(height: 6),
                                          NovelGoalHud(
                                            text: controller.trackedHeadline,
                                            onTap: _showQuestDetails,
                                            feedbackEvent: controller.hudEvent,
                                          ),
                                          if (controller.eventBoard.isNotEmpty || controller.subtasks.isNotEmpty)
                                            TextButton.icon(
                                              onPressed: _showQuestDetails,
                                              style: TextButton.styleFrom(
                                                foregroundColor: Colors.white,
                                                backgroundColor: Colors.black45,
                                                visualDensity: VisualDensity.compact,
                                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                              ),
                                              icon: const Icon(Icons.menu_book_rounded, size: 15),
                                              label: const Text('任务日志', style: TextStyle(fontSize: 12)),
                                            ),
                                          NovelSubtaskHud(
                                            tasks: controller.subtasks,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),

                              if (controller.storyStarted &&
                                  !keyboardActive &&
                                  _sceneArrivalActive)
                                Positioned(
                                  left: compact ? 12 : 16,
                                  right: compact
                                      ? 50
                                      : constraints.maxWidth * .28,
                                  top: shortWide ? 48 : 56,
                                  child: IgnorePointer(
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 620,
                                        ),
                                        child: NovelSceneArrivalTitle(
                                          key: ValueKey<int>(
                                            _sceneArrivalRunId,
                                          ),
                                          title: sceneArrivalTitle,
                                          subtitle: sceneArrivalSubtitle,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              if (_primaryTab == _NovelPrimaryTab.story &&
                                  !isExploring &&
                                  controller.storyStarted &&
                                  !controller.isCinematic &&
                                  !keyboardActive &&
                                  !_battleOpen &&
                                  !_endingOpen &&
                                  !controller.isGenerating &&
                                  _resolvedTalkTargets.isNotEmpty)
                                Positioned(
                                  top: shortWide ? 84 : 104,
                                  bottom: 100,
                                  right: compact ? 52 : 66,
                                  width: shortWide ? 94 : (compact ? 104 : 124),
                                  child: Align(
                                    alignment: Alignment.centerRight,
                                    child: ConstrainedBox(
                                      constraints: BoxConstraints(maxHeight: shortWide ? 142 : 280),
                                      child: NovelTalkTargetBar(
                                        targets: _resolvedTalkTargets,
                                        selectedActorId: _storyTarget?.id ?? '',
                                        onSelected: _addressStoryActor,
                                        onClear: _clearStoryTarget,
                                      ),
                                    ),
                                  ),
                                ),
                              if (_itemDragging)
                                const Positioned.fill(
                                  child: NovelItemDragGuide(),
                                ),
                              if (_primaryTab == _NovelPrimaryTab.story &&
                                  controller.storyStarted &&
                                  !controller.isCinematic &&
                                  !keyboardActive &&
                                  !controller.isGenerating &&
                                  !_sceneArrivalActive &&
                                  !_battleOpen &&
                                  !_endingOpen &&
                                  !_explorationSceneLoaded &&
                                  !_inputFocusNode.hasFocus &&
                                  !controller.isSceneTalking &&
                                  !controller.isSceneConversationPlaying &&
                                  _sceneBarks.isNotEmpty)
                                Positioned.fill(
                                  child: IgnorePointer(
                                    ignoring: isExploring,
                                    child: NovelSceneBarkLayer(
                                      barks: _sceneBarks,
                                      enabled: true,
                                      bottomReserve: 0,
                                      onBarkTap: _handleSceneBarkTap,
                                    ),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ),

                    if (_primaryTab == _NovelPrimaryTab.story &&
                        controller.storyStarted &&
                        !controller.isCinematic)
                      Positioned.fill(
                        child: RepaintBoundary(
                          child: NovelDamageFeedbackOverlay(
                            hp: controller.protagonistHp,
                          ),
                        ),
                      ),

                    if (controller.storyStarted && !controller.isCinematic)
                      for (final tab in const <_NovelPrimaryTab>[
                        _NovelPrimaryTab.characters,
                        _NovelPrimaryTab.team,
                        _NovelPrimaryTab.inventory,
                        _NovelPrimaryTab.world,
                      ])
                        if (_mountedPrimaryTabs.contains(tab))
                          Positioned.fill(
                            key: ValueKey<String>('novel-primary-${tab.name}'),
                            child: Offstage(
                              offstage: _primaryTab != tab,
                              child: TickerMode(
                                enabled: _primaryTab == tab,
                                child: _buildPrimaryArchiveTab(tab),
                              ),
                            ),
                          ),

                    if (showBottomNav)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        width: desktopMode ? 126.0 : 104.0,
                        height: desktopMode ? 520.0 : 432.0,
                        child: IgnorePointer(
                          child: ShaderMask(
                            blendMode: BlendMode.dstIn,
                            shaderCallback: (bounds) => const LinearGradient(
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                              colors: <Color>[
                                Colors.white,
                                Colors.white,
                                Color(0xD9FFFFFF),
                                Color(0x66FFFFFF),
                                Color(0x00FFFFFF),
                              ],
                              stops: <double>[0, .52, .70, .88, 1],
                            ).createShader(bounds),
                            child: const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.centerRight,
                                  end: Alignment.centerLeft,
                                  colors: <Color>[
                                    Color(0x78000000),
                                    Color(0x56000000),
                                    Color(0x30000000),
                                    Color(0x12000000),
                                    Color(0x00000000),
                                  ],
                                  stops: <double>[0, .22, .48, .74, 1],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),

                    if (showBottomNav)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: SafeArea(
                          top: false,
                          child: NovelBottomArchiveBar(
                            desktopMode: desktopMode,
                            selectedIndex: switch (_primaryTab) {
                              _NovelPrimaryTab.characters => 1,
                              _NovelPrimaryTab.team => 2,
                              _NovelPrimaryTab.inventory => 3,
                              _NovelPrimaryTab.journey => 4,
                              _NovelPrimaryTab.world => 5,
                              _ => 0,
                            },
                            onSelected: (index) {
                              if (index == 0) {
                                _showMainView(exploring: true);
                                return;
                              }
                              final tab = switch (index) {
                                1 => _NovelPrimaryTab.characters,
                                2 => _NovelPrimaryTab.team,
                                3 => _NovelPrimaryTab.inventory,
                                4 => _NovelPrimaryTab.journey,
                                5 => _NovelPrimaryTab.world,
                                _ => _NovelPrimaryTab.story,
                              };
                              _selectPrimaryTab(tab);
                            },
                          ),
                        ),
                      ),

                    // 移动输入只属于探索场景，插画剧情页不显示轮盘。
                    if (canMove && !(gameViewport.portraitPhone && keyboardActive))
                      Positioned(
                        left: gameViewport.joystickLeft,
                        bottom: gameViewport.joystickBottom + effectiveMedia.padding.bottom,
                        child: NovelExplorationJoystick(
                          onChanged: (val) {
                            _joystickIntent.value = val;
                            if (val != Offset.zero && !_joystickTouched) {
                              setState(() => _joystickTouched = true);
                              FocusManager.instance.primaryFocus?.unfocus();
                            }
                          },
                          onActiveChanged: (val) {
                            _joystickActive.value = val;
                            if (val && !_joystickTouched) {
                              setState(() => _joystickTouched = true);
                              FocusManager.instance.primaryFocus?.unfocus();
                            }
                          },
                        ),
                      ),

                    if (_primaryTab == _NovelPrimaryTab.story &&
                        controller.showStoryBrewing)
                      const NovelBrewingOverlay(),

                    if (_primaryTab == _NovelPrimaryTab.story &&
                        controller.storyStarted &&
                        controller.hudEvent != null &&
                        controller.hudEvent!.kind != 'affection' &&
                        controller.hudEvent!.kind != 'score' &&
                        !(controller.hudEvent!.kind == 'milestone' &&
                            controller.hudEvent!.title.trim() == '目标更新'))
                      KeyedSubtree(
                        key: ValueKey<int>(controller.hudEvent!.id),
                        child: NovelHudEventOverlay(
                          event: controller.hudEvent!,
                        ),
                      ),

                    if (controller.showDice && controller.diceRoll != null)
                      IgnorePointer(
                        child: NovelDiceOverlay(roll: controller.diceRoll!),
                      ),
                    if (controller.timeSkipLabel.isNotEmpty)
                      NovelTimeSkipOverlay(
                        label: controller.timeSkipLabel,
                        onDismiss: controller.dismissTimeSkip,
                      ),
                    if (controller.showEndingIntro)
                      GestureDetector(
                        onTap: () {
                          controller.showEndingIntro = false;
                          controller.clearMessages();
                        },
                        child: const ColoredBox(
                          color: Colors.black,
                          child: Center(
                            child: Text(
                              '故事走向终章',
                              style: TextStyle(
                                color: NovelPalette.text,
                                fontSize: 18,
                                letterSpacing: 5,
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (!loadFailed || !controller.insufficientBalance)
                      NovelStatusBanner(
                        message: loadFailed
                            ? '网络连接异常，正在自动重连…'
                            : hasRuntimeSceneError
                            ? _sceneRecoveryStatusMessage
                            : controller.infoMessage,
                        isError: loadFailed || hasRuntimeSceneError,
                        onDismiss: hasRuntimeSceneError
                            ? _dismissSceneRecoveryStatus
                            : controller.clearMessages,
                      ),
                    Positioned.fill(
                      child: NovelSleepOverlay(
                        visible: controller.sleepTransitionVisible,
                        opacity: controller.sleepOverlayOpacity,
                        cancellable: controller.sleepCancellable,
                        onCancel: controller.cancelSleep,
                      ),
                    ),
                    if (_manualPause)
                      Positioned.fill(
                        child: NovelPauseOverlay(onResume: _toggleWorldPause),
                      ),
                    if (_isAdmin)
                      Positioned(
                        left: 12 + MediaQuery.paddingOf(context).left,
                        bottom: 8 + MediaQuery.paddingOf(context).bottom,
                        child: ValueListenableBuilder<bool>(
                          valueListenable: _showFps,
                          builder: (_, enabled, _) => enabled
                              ? const NovelFps()
                              : const SizedBox.shrink(),
                        ),
                      ),
                      ]),
                    )),
                  ],
                ),
              );

              final sizedGame = MediaQuery(
                data: effectiveMedia,
                child: controller.survivalDead && !controller.sleepTransitionVisible
                    ? NovelDeathView(
                        canContinue: controller.currentTurn > 0,
                        onContinue: controller.isReverting
                            ? null
                            : () => showNovelRevertDialog(context, controller),
                        secondary: Wrap(alignment: WrapAlignment.center, children: [
                            TextButton(onPressed: _back, child: const Text('返回')),
                            if (kDebugMode)
                              TextButton(onPressed: controller.isSurvivalActionBusy ? null : () async {
                                try {
                                  await controller.performSurvivalAction('developer_restore');
                                } catch (error) {
                                  if (mounted) ScaffoldMessenger.of(this.context).showSnackBar(SnackBar(content: Text('$error')));
                                }
                              }, child: const Text('开发调试 · 恢复状态')),
                        ]),
                      )
                    : controller.downed
                    ? Stack(fit: StackFit.expand, children: [
                        IgnorePointer(child: gameScaffold),
                        BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
                          child: Material(
                            color: const Color(0x9916171b),
                            child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                              const Text('濒死', style: TextStyle(color: Colors.white, fontSize: 26, letterSpacing: 6)),
                              const SizedBox(height: 16),
                              Text("等待救援 · 剩余 ${intValue(asJsonMap(controller.survivalState['downed'])['remaining'])} 游戏分钟",
                                  style: const TextStyle(color: Colors.white70, fontSize: 14)),
                              const SizedBox(height: 12),
                              TextButton(onPressed: _back, child: const Text('返回')),
                            ])),
                          ),
                        ),
                      ])
                    : explorationActive && stringValue(controller.sceneMapPayload['shop_mode']).isNotEmpty
                    ? NovelShopView(
                        key: ValueKey(controller.sceneMap.currentSceneId),
                        game: controller,
                        people: _resolvedTalkTargets,
                        onLeave: () => _showMainView(exploring: false),
                      )
                    : gameScaffold,
              );

              if (previewingPhoneOnDesktop) {
                return ColoredBox(
                  color: controller.settings.backgroundColor,
                  child: Center(
                    child: SizedBox(
                      width: mobilePreviewSize.width,
                      height: mobilePreviewSize.height,
                      child: ClipRect(child: sizedGame),
                    ),
                  ),
                );
              }
              return sizedGame;
            },
          );
        },
      ),
    );
  }
}

class _EventChoices extends StatelessWidget {
  const _EventChoices({required this.controller});
  final NovelGameController controller;

  @override
  Widget build(BuildContext context) {
    final board = controller.eventBoard;
    final personal = stringValue(board['personal']);
    final groups = <String, List<JsonMap>>{};
    for (final item in asJsonList(board['choices'])) {
      final group = switch (item['source']) {
        'story' => '主线',
        'npc' => '角色支线',
        _ => '偶遇',
      };
      (groups[group] ??= []).add(item);
    }
    Future<void> change(String action, String value) async {
      try {
        await controller.chooseEvent(action, value);
        if (context.mounted) Navigator.of(context).pop();
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('保存失败，请重新打开任务查看最新状态')));
        }
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.edit_note),
          title: const Text('我的目标'),
          subtitle: Text(personal.isEmpty ? '记下接下来想做的事' : personal),
          onTap: () async {
            var draft = personal;
            final result = await showDialog<String>(
              context: context,
              builder: (dialog) => AlertDialog(
                title: const Text('我的目标'),
                content: TextFormField(
                  initialValue: personal,
                  autofocus: true,
                  maxLength: 120,
                  maxLines: 3,
                  onChanged: (text) => draft = text,
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialog),
                    child: const Text('取消'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(dialog, draft.trim()),
                    child: const Text('保存'),
                  ),
                ],
              ),
            );
            if (result != null && context.mounted)
              await change('personal', result);
          },
        ),
        const Divider(),
        for (final group in groups.entries) ...[
          const SizedBox(height: 12),
          Text('${group.key} · ${group.value.length}',
              style: const TextStyle(fontWeight: FontWeight.bold)),
          for (final item in group.value)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(stringValue(item['title'])),
                subtitle: Text(
                  [
                    if (item['goal'] != item['title']) stringValue(item['goal']),
                    stringValue(item['scene']),
                    if (item['remaining'] != null) '剩 ${intValue(item['remaining'])} 游戏分钟',
                    if (item['paused'] == true)
                      '暂搁'
                    else if (item['id'] == board['focus'])
                      '追踪中',
                  ].join(' · '),
                ),
                trailing: PopupMenuButton<String>(
                  onSelected: (action) => change(action, stringValue(item['id'])),
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'focus', child: Text('追踪任务')),
                    if (item['paused'] != true)
                      const PopupMenuItem(value: 'pause', child: Text('暂搁')),
                  ],
                ),
              ),
        ],
      ],
    );
  }
}

class _FatalError extends StatelessWidget {
  const _FatalError({
    required this.message,
    required this.onRetry,
    required this.onBack,
  });

  final String message;
  final Future<void> Function() onRetry;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xE8090A09),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Icon(
                  Icons.cloud_off_rounded,
                  color: NovelPalette.danger,
                  size: 40,
                ),
                const SizedBox(height: 18),
                const Text(
                  '梦境暂时无法载入',
                  style: TextStyle(
                    color: NovelPalette.text,
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: NovelPalette.muted,
                    height: 1.6,
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    TextButton(onPressed: onBack, child: const Text('打开菜单')),
                    const SizedBox(width: 10),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: NovelPalette.accent,
                        foregroundColor: NovelPalette.accentDark,
                      ),
                      onPressed: onRetry,
                      child: const Text('重新载入'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

@visibleForTesting
Widget novelStoryboardStageForTesting(NovelGameController controller) =>
    _NovelStoryboardStage(controller: controller, fallbackAsset: '',
      weatherEffect: NovelWeatherEffect.none, timePeriod: NovelTimePeriod.noon,
      parallaxStrength: 0);

class _NovelStoryboardStage extends StatefulWidget {
  const _NovelStoryboardStage({
    required this.controller,
    required this.fallbackAsset,
    required this.weatherEffect,
    required this.timePeriod,
    required this.parallaxStrength,
    this.backgroundPreviewBytes,
    this.backgroundPreviewUrl = '',
    this.backgroundPreviewCacheKey = '',
  });

  final NovelGameController controller;
  final String fallbackAsset;
  final NovelWeatherEffect weatherEffect;
  final NovelTimePeriod timePeriod;
  final double parallaxStrength;
  final Uint8List? backgroundPreviewBytes;
  final String backgroundPreviewUrl;
  final String backgroundPreviewCacheKey;

  @override
  State<_NovelStoryboardStage> createState() => _NovelStoryboardStageState();
}

class _NovelStoryboardStageState extends State<_NovelStoryboardStage> {
  void _onStoryboardChanged() {
    if (!mounted) return;
    _scheduleVisualSync();
  }
  final Set<String> _preloadedUrls = <String>{};
  String _stageSessionKey = '';

  Set<String>? _preloadingUrlsStore;
  String? _displayedStoryboardUrlStore;
  int _displayedStoryboardPanelIndex = -1;
  int? _displayedStoryboardGridRows;
  String? _displayedStoryboardTurnIdStore;
  int? _promoteTokenStore;
  String? _promotingUrlStore;
  Map<String, int>? _promoteFailureCountsStore;

  Map<String, int> get _promoteFailureCounts =>
      _promoteFailureCountsStore ??= <String, int>{};

  Set<String> get _preloadingUrls => _preloadingUrlsStore ??= <String>{};

  String get _displayedStoryboardUrl =>
      _displayedStoryboardUrlStore?.trim() ?? '';
  set _displayedStoryboardUrl(String value) =>
      _displayedStoryboardUrlStore = value;

  String get _displayedStoryboardTurnId =>
      _displayedStoryboardTurnIdStore?.trim() ?? '';
  set _displayedStoryboardTurnId(String value) =>
      _displayedStoryboardTurnIdStore = value;

  int get _promoteToken => _promoteTokenStore ?? 0;
  set _promoteToken(int value) => _promoteTokenStore = value;

  String get _promotingUrl => _promotingUrlStore?.trim() ?? '';
  set _promotingUrl(String value) => _promotingUrlStore = value;

  String get _sessionKey => widget.controller.sessionId.trim();

  @override
  void initState() {
    super.initState();
    _stageSessionKey = _sessionKey;
    _displayedStoryboardTurnId = widget.controller.currentStoryboardTurnId;
    widget.controller.addListener(_onStoryboardChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scheduleVisualSync();
  }

  @override
  void didUpdateWidget(covariant _NovelStoryboardStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    oldWidget.controller.removeListener(_onStoryboardChanged);
    widget.controller.removeListener(_onStoryboardChanged);
    widget.controller.addListener(_onStoryboardChanged);
    if (_stageSessionKey != _sessionKey) {
      _stageSessionKey = _sessionKey;
      _promoteToken += 1;
      _promotingUrl = '';
      _displayedStoryboardUrl = '';
      _displayedStoryboardPanelIndex = -1;
      _displayedStoryboardTurnId = widget.controller.currentStoryboardTurnId;
      _preloadedUrls.clear();
      _preloadingUrls.clear();
      _promoteFailureCounts.clear();
    }
    _scheduleVisualSync();
  }

  bool? _visualSyncScheduledStore;

  void _scheduleVisualSync() {
    if (_visualSyncScheduledStore == true) return;
    _visualSyncScheduledStore = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _visualSyncScheduledStore = false;
      if (!mounted) return;
      _syncVisualState();
    });
    // Network/decode callbacks can arrive while the scheduler is idle.
    // A post-frame callback alone does not request a frame.
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _syncVisualState() {
    final controller = widget.controller;
    final currentTurnId = controller.currentStoryboardTurnId.trim();
    if (_displayedStoryboardTurnId != currentTurnId) {
      _promoteToken += 1;
      _promotingUrl = '';
      _displayedStoryboardUrl = '';
      _displayedStoryboardPanelIndex = -1;
      _displayedStoryboardTurnId = currentTurnId;
      if (mounted) setState(() {});
    }
    // Until this turn has its own image, show the movable scene underneath.
    if (controller.isGenerating) {
      if (_promotingUrl.isNotEmpty) {
        _promoteToken += 1;
        _promotingUrl = '';
      }
      return;
    }
    final currentCandidate = controller.currentStoryboardDisplayCandidateUrl
        .trim();
    final currentReadyImage = controller.currentStoryboardReadyImageUrl.trim();
    final hasTimeline = controller.currentStoryboardShots.isNotEmpty;
    final currentSheetUrls = controller.currentStoryboardSheetUrls;
    final singleReadyCurrentTurn =
        currentSheetUrls.length == 1 && currentReadyImage.isNotEmpty;

    final preferredCandidate = currentCandidate.isNotEmpty
        ? currentCandidate
        : ((!hasTimeline || (!controller.hasNext && singleReadyCurrentTurn))
              ? currentReadyImage
              : '');
    // Rewinding before the first reveal must not keep the final panel on screen.
    if (preferredCandidate.isEmpty && hasTimeline &&
        (_displayedStoryboardUrl.isNotEmpty || _promotingUrl.isNotEmpty)) {
      _promoteToken++;
      _promotingUrl = '';
      setState(() {
        _displayedStoryboardUrl = '';
        _displayedStoryboardPanelIndex = -1;
      });
      return;
    }
    if (preferredCandidate.isNotEmpty &&
        preferredCandidate != _displayedStoryboardUrl) {
      unawaited(_promoteStoryboard(preferredCandidate));
      return;
    }

    if (preferredCandidate.isNotEmpty && preferredCandidate == _displayedStoryboardUrl) {
      final panel = controller.currentStoryboardPanelIndex;
      final rows = controller.currentStoryboardGridRows;
      if (panel != _displayedStoryboardPanelIndex || rows != _displayedStoryboardGridRows) {
        setState(() {
          _displayedStoryboardPanelIndex = panel;
          _displayedStoryboardGridRows = rows;
        });
      }
    }
    _schedulePreload();
  }

  Future<void> _promoteStoryboard(String url) async {
    final clean = url.trim();
    if (clean.isEmpty ||
        clean == _displayedStoryboardUrl ||
        clean == _promotingUrl) {
      return;
    }

    _promotingUrl = clean;
    final token = ++_promoteToken;
    final expectedSession = _sessionKey;
    final expectedTurn = widget.controller.currentStoryboardTurnId.trim();
    final watch = Stopwatch()..start();
    try {
      // 有小图就只等小图：小图到了立即上屏，完整图在后台继续下载，
      // NovelWorldBackground 会在完整图解码后无缝替换。
      var thumbReady = false;
      final thumb = NovelImageProvider.thumb(clean);
      if (thumb != null) {
        Object? thumbError;
        await precacheImage(
          thumb,
          context,
          onError: (error, stack) {
            thumbError = error;
          },
        );
        thumbReady = thumbError == null;
      }
      if (!mounted) {
        if (_promotingUrl == clean) _promotingUrl = '';
        return;
      }
      final full = NovelImageProvider.network(clean);
      if (thumbReady) {
        unawaited(precacheImage(full, context, onError: (error, stack) {}));
      } else {
        Object? loadError;
        await precacheImage(
          full,
          context,
          onError: (error, stack) {
            loadError = error;
          },
        );
        if (loadError != null) throw loadError!;
      }
    } catch (error) {
      if (_promotingUrl == clean) _promotingUrl = '';
      final attempt = (_promoteFailureCounts[clean] ?? 0) + 1;
      _promoteFailureCounts[clean] = attempt;
      debugPrint(
        '[StoryboardStage] preload failed; keep previous. next=$clean attempt=$attempt error=$error',
      );
      if (attempt <= 2) {
        Future<void>.delayed(const Duration(milliseconds: 900), () {
          if (!mounted || _displayedStoryboardUrl == clean) return;
          final current = widget.controller.currentStoryboardDisplayCandidateUrl
              .trim();
          final ready = widget.controller.currentStoryboardReadyImageUrl.trim();
          if (current == clean || ready == clean) _scheduleVisualSync();
        });
      }
      return;
    }
    if (!mounted ||
        token != _promoteToken ||
        expectedSession != _sessionKey ||
        expectedTurn != widget.controller.currentStoryboardTurnId.trim() ||
        widget.controller.isGenerating) {
      if (_promotingUrl == clean) _promotingUrl = '';
      return;
    }

    final latestCandidate = widget.controller.currentStoryboardDisplayCandidateUrl.trim();
    if (latestCandidate.isNotEmpty && latestCandidate != clean) {
      if (_promotingUrl == clean) _promotingUrl = '';
      _scheduleVisualSync();
      return;
    }
    if (_promotingUrl == clean) _promotingUrl = '';
    debugPrint(
      '[NovelImageTiming] storyboard promoted ms=${watch.elapsedMilliseconds}',
    );
    _promoteFailureCounts.remove(clean);
    _preloadedUrls.add(clean);
    _preloadingUrls.remove(clean);
    setState(() {
      _displayedStoryboardUrl = clean;
      _displayedStoryboardPanelIndex = widget.controller.currentStoryboardPanelIndex;
      _displayedStoryboardGridRows = widget.controller.currentStoryboardGridRows;
      _displayedStoryboardTurnId = widget.controller.currentStoryboardTurnId
          .trim();
    });
  }

  void _schedulePreload() {
    final urls = <String>{
      ...widget.controller.currentStoryboardSheetUrls,
      widget.controller.currentStoryboardDisplayCandidateUrl,
    }..removeWhere((url) => url.trim().isEmpty);
    if (urls.isEmpty) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final rawUrl in urls) {
        final url = rawUrl.trim();
        if (url.isEmpty ||
            _preloadedUrls.contains(url) ||
            !_preloadingUrls.add(url)) {
          continue;
        }
        final thumb = NovelImageProvider.thumb(url);
        if (thumb != null) {
          unawaited(precacheImage(thumb, context, onError: (error, stack) {}));
        }
        var failed = false;
        precacheImage(
          NovelImageProvider.network(url),
          context,
          onError: (error, stack) {
            failed = true;
          },
        ).then((_) {
          _preloadingUrls.remove(url);
          if (!mounted || failed) return;
          _preloadedUrls.add(url);
        });
      }
    });
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onStoryboardChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final previewBytes = widget.backgroundPreviewBytes;
    final hasMemoryPreview = previewBytes != null && previewBytes.isNotEmpty;
    final previewUrl = widget.backgroundPreviewUrl.trim();
    final displayedStoryboardUrl = _displayedStoryboardUrl;

    final selectedUrl = previewUrl.isNotEmpty
        ? previewUrl
        : displayedStoryboardUrl;

    if (!hasMemoryPreview && selectedUrl.isEmpty) {
      return const SizedBox.expand();
    }

    final Widget visual = NovelWorldBackground(
      storyLens: true,
      url: hasMemoryPreview ? '' : selectedUrl,
      memoryBytes: hasMemoryPreview ? previewBytes : null,
      memoryCacheKey: hasMemoryPreview ? widget.backgroundPreviewCacheKey : '',
      parallaxStrength: widget.parallaxStrength,
      fallbackAsset: widget.fallbackAsset,
      storyboardMode:
          !hasMemoryPreview &&
          previewUrl.isEmpty &&
          displayedStoryboardUrl.isNotEmpty,
      storyboardPanelIndex: _displayedStoryboardPanelIndex,
      storyboardGridRows: _displayedStoryboardGridRows ?? 2,
      characterPresent: false,
      isGenerating: controller.isGenerating,
      weatherEffect: widget.weatherEffect,
      timePeriod: widget.timePeriod,
    );

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        visual,
        IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  Colors.black.withOpacity(.10),
                  Colors.transparent,
                  Colors.black.withOpacity(.10),
                ],
                stops: const <double>[0, .56, 1],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
