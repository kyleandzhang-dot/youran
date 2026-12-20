import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'dream_theme.dart';

import 'app_shared.dart';
import 'app_notice.dart';
import 'api/store_api.dart';
import 'api/api_client.dart';
import 'api/mine_api.dart';
import 'api/user_api.dart';
import 'create_world_dialog.dart';
import 'game_drawer.dart';
import 'features/novel/novel_socket_service.dart';
import 'login_sheet.dart';
import 'mine_dialogs.dart';
import 'scenario_edit_page.dart';
import 'services/auth_redirect.dart';
import 'services/session_manager.dart';
import 'share_world_page.dart';

typedef GameShellBodyBuilder = Widget Function(
  BuildContext context,
  VoidCallback openDrawer,
);

/// 全局游戏壳：负责 Drawer、用户资料、世界列表、创建/编辑/分享世界与世界切换。
///
/// 它不是“首页”。真正的游戏页面（Novel / Cinema / RPG / Chat）作为 [builder] 的内容显示。
/// 切换世界使用 pushReplacementNamed，始终只保留当前世界这一层游戏路由。
class GameShell extends StatefulWidget {
  const GameShell({
    super.key,
    required this.builder,
    this.activeScenarioId,
    this.initialSession,
    this.autoOpenDrawer = false,
    this.backgroundColor = const Color(0xFF090A09),
    this.resizeToAvoidBottomInset = true,
    this.onDrawerChanged,
  });

  final GameShellBodyBuilder builder;
  final String? activeScenarioId;
  final UserSession? initialSession;
  final bool autoOpenDrawer;
  final Color backgroundColor;
  final bool resizeToAvoidBottomInset;
  final ValueChanged<bool>? onDrawerChanged;

  /// 强制登出时清掉跨路由的短期身份交接，避免旧 token 被新 Shell 接回。
  static void clearAuthHandoff() => _GameShellState._clearHandoffStatics();

  @override
  State<GameShell> createState() => _GameShellState();
}

class _GameShellState extends State<GameShell> with WidgetsBindingObserver {
  static const int _maxCreationConnectionErrors = 6;
  static const Duration _maxCreationDisconnect =
      Duration(seconds: 45);

  // 世界切换会 pushReplacement 到一套新的 GameShell。切换瞬间如果其他初始化逻辑
  // 短暂清空 ApiClient 的内存身份，新 Shell 不能立刻把它误判成“已退出登录”。
  // 因此在路由替换前保留一个仅存在于当前 Dart isolate 的短期身份交接。
  static const Duration _routeAuthHandoffTtl = Duration(seconds: 15);
  static String _routeAuthToken = '';
  static String _routeAuthUserId = '';
  static DateTime? _routeAuthCapturedAt;

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  UserSession? _session;
  bool _loaded = false;
  bool _autoOpened = false;
  bool _scenarioSwitchInFlight = false;

  /// -1 表示当前没有真正激活的剧情。
  int _selectedGameIndex = -1;
  DrawerModule _selectedModule = DrawerModule.world;
  bool _userPickedModule = false;
  bool _expandedDrawer = false;
  final DiscoverFeedController _discoverController = DiscoverFeedController();

  /// 只有用户点击剧情并且 setActiveScenario 成功后，才允许关闭空 Shell 的左侧抽屉。
  bool _scenarioSelectionCommitted = false;

  bool get _mustKeepDrawerOpen {
    if (_scenarioSelectionCommitted) return false;
    final activeId = widget.activeScenarioId?.trim() ?? '';
    return activeId.isEmpty;
  }

  bool _isLoggedIn = false;
  String _userName = '玩家';
  String _userId = '';
  String _userUid = '';
  int _userPoints = 0;
  String? _userAvatarUrl;

  bool _checkinStatusLoaded = false;
  bool _checkedInToday = false;

  List<GameData> _games = const <GameData>[];

  bool _isCreatingWorld = false;
  double _createWorldProgress = 0;
  String _createWorldStep = '';
  bool _createWorldError = false;
  String? _activeCreationTaskId;
  bool _creationPolling = false;
  bool _recoveringCreation = false;
  bool _appInForeground = true;
  int _creationPollEpoch = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    DreamTheme.day.addListener(_appearanceChanged);
    _bootstrap();
  }

  void _appearanceChanged() => setState(() {});

  @override
  void dispose() {
    DreamTheme.day.removeListener(_appearanceChanged);
    _creationPollEpoch++;
    _discoverController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _appInForeground = true;
      if (_isLoggedIn) unawaited(_recoverCreationTask());
      return;
    }

    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _appInForeground = false;
      _creationPollEpoch++;
      _creationPolling = false;
    }
  }

  @override
  void didUpdateWidget(covariant GameShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeScenarioId != widget.activeScenarioId && _loaded) {
      _scenarioSelectionCommitted = false;
      _loadHomeData(focusScenarioId: widget.activeScenarioId);
    }
  }

  bool _routeAuthHandoffIsFresh() {
    final capturedAt = _routeAuthCapturedAt;
    if (capturedAt == null || _routeAuthToken.trim().isEmpty) return false;
    return DateTime.now().difference(capturedAt) <= _routeAuthHandoffTtl;
  }

  void _captureRouteAuthHandoff() {
    final token = ApiClient.instance.accessToken?.trim() ?? '';
    if (token.isEmpty) return;

    _routeAuthToken = token;
    _routeAuthUserId = ApiClient.instance.userId?.trim() ?? _userId.trim();
    _routeAuthCapturedAt = DateTime.now();
  }

  static void _clearHandoffStatics() {
    _routeAuthToken = '';
    _routeAuthUserId = '';
    _routeAuthCapturedAt = null;
  }

  void _clearRouteAuthHandoff() => _clearHandoffStatics();

  bool _restoreRouteAuthHandoffIfNeeded() {
    final currentToken = ApiClient.instance.accessToken?.trim() ?? '';
    if (currentToken.isNotEmpty) {
      _captureRouteAuthHandoff();
      return true;
    }

    if (!_routeAuthHandoffIsFresh()) return false;

    ApiClient.instance.accessToken = _routeAuthToken;
    if (_routeAuthUserId.isNotEmpty) {
      ApiClient.instance.userId = _routeAuthUserId;
    }
    return true;
  }

  Future<void> _bootstrap() async {
    // GameShell 不主动再次 SessionManager.restore()。
    // 世界切换时优先复用 ApiClient；若它正好处于短暂的 token 空窗，
    // 则接回上一条游戏路由留下的短期内存身份，避免误判成登出。
    final restored = widget.initialSession;

    if (restored != null) {
      ApiClient.instance.accessToken = restored.accessToken;
      ApiClient.instance.userId =
          restored.userId.trim().isEmpty ? null : restored.userId.trim();
      _applySession(restored);
      _captureRouteAuthHandoff();
    } else {
      _restoreRouteAuthHandoffIfNeeded();

      final token = ApiClient.instance.accessToken?.trim() ?? '';
      final userId = ApiClient.instance.userId?.trim() ?? '';

      _session = null;
      _isLoggedIn = token.isNotEmpty;
      _userName = '玩家';
      _userId = userId;
      _userUid = userId;
      _userPoints = 0;

      if (_isLoggedIn) {
        _captureRouteAuthHandoff();
      } else {
        _userAvatarUrl = null;
        _checkinStatusLoaded = false;
        _checkedInToday = false;
      }
    }

    if (_isLoggedIn) {
      await _refreshUserData(focusScenarioId: widget.activeScenarioId);
    } else {
      // 避免未登录分支在 initState 同步执行 setState 触发首帧异常。
      await Future<void>.value();
    }

    if (!mounted) return;
    setState(() {
      _loaded = true;
      // 首页未进入剧本且没有任何本地世界时，优先默认落在「发现」页，
      // 让右侧直接展示公开剧本广场，避免打开后右侧空荡或黑屏。
      if (_mustKeepDrawerOpen && !_userPickedModule && _games.isEmpty) {
        _selectedModule = DrawerModule.discover;
      }
    });
    _maybeAutoOpenDrawer();
    if (_isLoggedIn) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_recoverCreationTask());
      });
    }
  }

  void _applySession(UserSession? session) {
    _session = session;
    _isLoggedIn = session != null;
    if (session == null) {
      _userName = '玩家';
      _userId = '';
      _userUid = '';
      _userPoints = 0;
      _userAvatarUrl = null;
      _checkinStatusLoaded = false;
      _checkedInToday = false;
      return;
    }

    _userName = session.username;
    _userId = session.userId;
    _userUid = session.userId;
    _userPoints = session.tokenBalance;

    // Shell 内所有请求与 NovelRuntime 共用同一份身份。
    ApiClient.instance.accessToken = session.accessToken;
    ApiClient.instance.userId =
        session.userId.trim().isEmpty ? null : session.userId.trim();
  }

  void _maybeAutoOpenDrawer() {
    if (!widget.autoOpenDrawer || _autoOpened || !mounted) return;
    _autoOpened = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scaffoldKey.currentState?.openDrawer();
    });
  }

  Future<void> _refreshUserData({String? focusScenarioId}) async {
    if (!_isLoggedIn) return;

    // 新游戏路由创建时不要同时打出多组鉴权请求。切世界本身还会初始化
    // Novel/RPG/Chat runtime；如果 token 刷新采用轮换制，并发 refresh 容易互相覆盖。
    await _loadHomeData(focusScenarioId: focusScenarioId);
    if (!mounted) return;
    await _loadProfile();
    if (!mounted) return;
    await _loadCheckinStatus();
  }

  Future<void> _loadCheckinStatus() async {
    try {
      final status = await MineApi.getCheckinStatus();
      if (!mounted) return;
      setState(() {
        _checkinStatusLoaded = true;
        _checkedInToday = status.checkedInToday;
      });
    } catch (error) {
      debugPrint('GameShell checkin status failed: $error');
    }
  }

  Future<void> _loadProfile() async {
    try {
      final profile = await MineApi.getProfile();
      if (!mounted) return;

      final name = MineApi.profileName(profile);
      final shortId = MineApi.profileShortId(profile);
      final backendUserId =
          (profile['user_id'] ?? profile['id'] ?? '').toString().trim();
      final avatar = MineApi.profileAvatar(profile);
      final balance = MineApi.profileBalance(profile);

      setState(() {
        if (name.isNotEmpty) _userName = name;
        if (backendUserId.isNotEmpty) {
          _userId = backendUserId;
          ApiClient.instance.userId = backendUserId;
        }
        if (shortId.isNotEmpty) _userUid = shortId;
        _userPoints = balance;
        _userAvatarUrl = avatar.isEmpty ? null : avatar;
      });
    } catch (error) {
      debugPrint('GameShell profile failed: $error');
    }
  }

  Future<void> _loadHomeData({String? focusScenarioId}) async {
    try {
      final home = await UserApi.getHomeData();
      if (!mounted) return;

      final games = home.scenarios
          .map(
            (scenario) => GameData(
              title: scenario.title,
              category: scenario.mode,
              imageUrl: scenario.coverUrl,
              id: scenario.id,
              mode: scenario.mode,
            ),
          )
          .toList();

      // 只有“当前路由真的正在展示某个世界”或调用方明确要求 focus 时，
      // 才把世界列表中的某一项标记为已选中。
      // 空 GameShellPage 只是世界选择页，即使后端仍记着 activeScenarioId，
      // 也必须保持 selectedIndex = -1；否则用户点击刚刚取消进入的同一世界时，
      // Drawer 会把它当成“重复点击当前世界”直接 return，表现为完全没反应。
      final focusId = focusScenarioId?.toString().trim() ?? '';
      final routeActiveId = widget.activeScenarioId?.toString().trim() ?? '';
      final targetScenarioId = focusId.isNotEmpty
          ? focusId
          : (routeActiveId.isNotEmpty ? routeActiveId : null);

      var selectedIndex = -1;
      final targetId = targetScenarioId?.toString().trim() ?? '';
      if (games.isNotEmpty && targetId.isNotEmpty) {
        final found = games.indexWhere(
          (game) => game.id.toString() == targetId,
        );
        if (found >= 0) selectedIndex = found;
      }

      setState(() {
        _games = games;
        _selectedGameIndex = selectedIndex;
        if (_mustKeepDrawerOpen && !_userPickedModule) {
          _selectedModule =
              games.isEmpty ? DrawerModule.discover : DrawerModule.world;
        }
      });
    } catch (error) {
      debugPrint('GameShell home data failed: $error');
    }
  }

  /// 统一的 Drawer 世界列表刷新入口。
  /// 手动下拉、删除后的同步、创建完成后的同步都最终走 _loadHomeData。
  Future<void> _refreshDrawerWorlds() async {
    await _loadHomeData(focusScenarioId: widget.activeScenarioId);
  }

  /// 后端写入/删除完成后，HomeData 可能有极短的可见性延迟。
  /// 这里做少量重试，确保 Drawer 最终和后端一致。
  Future<bool> _syncWorldListUntil({
    required String scenarioId,
    required bool shouldExist,
    String? focusScenarioId,
    int maxAttempts = 5,
  }) async {
    final targetId = scenarioId.trim();

    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      await _loadHomeData(focusScenarioId: focusScenarioId);
      if (!mounted) return false;

      if (targetId.isEmpty) return true;

      final exists = _games.any(
        (game) => game.id.toString() == targetId,
      );

      if (exists == shouldExist) return true;

      if (attempt < maxAttempts - 1) {
        await Future<void>.delayed(
          Duration(milliseconds: 250 + attempt * 200),
        );
      }
    }

    return false;
  }

  Future<void> _closeDrawerIfNeeded({bool force = false}) async {
    if (!force && _mustKeepDrawerOpen) return;

    if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
      Navigator.of(context).pop();
      await Future<void>.delayed(const Duration(milliseconds: 110));
    }
  }

  Future<void> _onGameSelected(int index) async {
    if (index < 0 || index >= _games.length || _scenarioSwitchInFlight) return;

    if (_isLoggedIn) {
      _restoreRouteAuthHandoffIfNeeded();
    }

    final token = ApiClient.instance.accessToken?.trim() ?? '';
    if (!_isLoggedIn || token.isEmpty) {
      if (_isLoggedIn) {
        AppNotice.info(context, '登录状态正在同步，请稍后重试');
        return;
      }
      await _closeDrawerIfNeeded();
      if (!mounted) return;
      _openLoginSheet();
      return;
    }

    _scenarioSwitchInFlight = true;
    _captureRouteAuthHandoff();
    final scenario = _games[index];

    if (scenario.mode.trim().toLowerCase() == 'cinema' ||
        scenario.category.trim().toLowerCase() == 'cinema') {
      try {
        await NovelSocketService.retireActiveForRouteReplacement();
        if (!mounted) return;
        setState(() { _selectedGameIndex = index; _scenarioSelectionCommitted = true; });
        await _closeDrawerIfNeeded(force: true);
        if (!mounted) return;
        
        await Navigator.of(context, rootNavigator: true).pushReplacementNamed(
          '/cinema/${scenario.id}',
        );
      } catch (error) {
        debugPrint('GameShell cinema route failed: $error');
        if (mounted) AppNotice.error(context, '进入电影作品失败，请稍后重试');
      } finally {
        if (mounted) _scenarioSwitchInFlight = false;
      }
      return;
    }

    try {
      final result = await UserApi.setActiveScenario(scenario.id.toString());
      if (!mounted) return;

      await NovelSocketService.retireActiveForRouteReplacement();
      if (!mounted) return;

      _restoreRouteAuthHandoffIfNeeded();

      setState(() {
        _selectedGameIndex = index;
        _scenarioSelectionCommitted = true;
      });

      await _closeDrawerIfNeeded(force: true);
      if (!mounted) return;

      await _replaceScenarioRoute(
        ScenarioLaunchInfo(
          mode: scenario.mode,
          scenarioId: result.scenarioId,
          sessionId: result.sessionId,
        ),
      );
    } catch (error) {
      debugPrint('GameShell set active scenario failed: $error');
      if (mounted) AppNotice.error(context, '进入梦境失败，请稍后重试');
    } finally {
      if (mounted) _scenarioSwitchInFlight = false;
    }
  }

  void _onScenarioLaunch(ScenarioLaunchInfo launch) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _replaceScenarioRoute(launch);
    });
  }

  String _routeMode(String mode) {
    switch (mode.trim().toLowerCase()) {
      case 'novel':
        return 'novel';
      case 'cinema':
        return 'cinema';
      case 'group':
        return 'group';
      case 'rpg':
        return 'rpg';
      case 'chat':
      default:
        return 'chat';
    }
  }

  Future<void> _replaceScenarioRoute(ScenarioLaunchInfo launch) async {
    if (!launch.isValid) {
      AppNotice.error(context, '缺少剧本或会话参数，无法进入梦境');
      return;
    }

    _restoreRouteAuthHandoffIfNeeded();
    _captureRouteAuthHandoff();

    final mode = launch.mode.trim().toLowerCase();
    final route = mode == 'online'
        ? '/online/${launch.scenarioId}'
        : '/${_routeMode(mode)}/${launch.scenarioId}';

    final arguments = <String, dynamic>{
      'session_id': launch.sessionId,
      if (mode == 'online') 'mode': 'create',
    };

    try {
      await Navigator.of(context, rootNavigator: true).pushReplacementNamed(
        route,
        arguments: arguments,
      );
    } catch (error) {
      debugPrint('GameShell route failed: route=$route error=$error');
      if (mounted) AppNotice.error(context, '游戏路由尚未配置：$route');
    }
  }

  Future<void> _reenterScenarioAfterReset(String scenarioId) async {
    final targetId = scenarioId.trim();
    if (targetId.isEmpty) return;

    await _syncWorldListUntil(
      scenarioId: targetId,
      shouldExist: true,
      focusScenarioId: targetId,
    );
    if (!mounted) return;

    final targetIndex = _games.indexWhere(
      (game) => game.id.toString() == targetId,
    );

    if (targetIndex < 0) {
      AppNotice.error(context, '梦境已重置，但暂时无法重新载入，请从梦境列表重新进入');
      _scaffoldKey.currentState?.openDrawer();
      return;
    }

    await _onGameSelected(targetIndex);
  }

  Future<void> _onEditWorld(int index) async {
    if (index < 0 || index >= _games.length) return;

    final scenario = _games[index];
    final scenarioId = scenario.id.toString();

    final isCinema = scenario.mode.trim().toLowerCase() == 'cinema' ||
        scenario.category.trim().toLowerCase() == 'cinema';
    if (isCinema) {
      await Navigator.of(context, rootNavigator: true).pushNamed(
        '/cinema/$scenarioId/edit',
      );
      if (!mounted) return;
      await _loadHomeData(focusScenarioId: widget.activeScenarioId);
      return;
    }

    var deleted = false;

    final isDataChanged = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ScenarioEditPage(
          scenarioId: scenarioId,
          onDeleted: () {
            deleted = true;
          },
        ),
      ),
    );

    if (!mounted) return;

    final isCurrentWorld = widget.activeScenarioId?.toString() == scenarioId;

    if (deleted) {
      await _syncWorldListUntil(
        scenarioId: scenarioId,
        shouldExist: false,
      );
      if (!mounted) return;

      if (isCurrentWorld) {
        Navigator.of(context, rootNavigator: true).pushReplacement<void, void>(
          MaterialPageRoute<void>(
            builder: (_) => GameShellPage(
              initialSession: _session,
              autoOpenDrawer: true,
            ),
          ),
        );
      }
      return;
    }

    if (isDataChanged == true && isCurrentWorld) {
      await _reenterScenarioAfterReset(scenarioId);
      return;
    }

    await _loadHomeData(
      focusScenarioId: widget.activeScenarioId,
    );
  }

  Future<void> _onShareWorld() async {
    if (!_isLoggedIn) {
      await _closeDrawerIfNeeded();
      if (mounted) _openLoginSheet();
      return;
    }
    if (_games.isEmpty) {
      AppNotice.info(context, '还没有可以分享的梦境');
      return;
    }

    final safeIndex = _selectedGameIndex.clamp(0, _games.length - 1).toInt();
    await ShareWorldPage.show(
      context,
      games: _games,
      initialIndex: safeIndex,
    );
  }

  Future<void> _onCreateWorld() async {
    var pollingStarted = false;
    final taskId = await CreateWorldDialog.show(
      context,
      onTaskSubmitted: (submittedTaskId) {
        if (!mounted || pollingStarted) return;
        pollingStarted = true;
        unawaited(_startPollingCreation(submittedTaskId));
      },
    );

    if (!mounted || taskId == null || pollingStarted) return;
    if (taskId.startsWith('cinema:')) {
      final workId = taskId.substring('cinema:'.length);
      await Navigator.of(context, rootNavigator: true).pushNamed('/cinema/$workId/edit');
      await _loadHomeData();
      return;
    }
    unawaited(_startPollingCreation(taskId));
  }

  dynamic _unwrapApiData(dynamic response) {
    if (response is Map) {
      if (response.containsKey('data')) {
        return response['data'];
      }
      return response;
    }
    return null;
  }

  Future<void> _recoverCreationTask() async {
    if (!mounted ||
        !_isLoggedIn ||
        !_appInForeground ||
        _recoveringCreation ||
        _creationPolling) {
      return;
    }

    _recoveringCreation = true;
    try {
      final response = await ApiClient.instance.get(
        '/chat/ai/generate-scenario/active',
      );
      if (!mounted || !_appInForeground) return;

      final raw = _unwrapApiData(response);
      if (raw is! Map) {
        debugPrint('[CreationRecovery] /active returned no recoverable task');
        _clearLocalCreationState();
        return;
      }

      final taskId = raw['task_id']?.toString().trim() ?? '';
      if (taskId.isEmpty) {
        _clearLocalCreationState();
        return;
      }

      debugPrint('[CreationRecovery] restoring task=$taskId');
      unawaited(_startPollingCreation(taskId, recovered: true));
    } catch (error) {
      // active 查询失败时不能武断判定任务失败：可能只是手机暂时断网。
      // 真正开始轮询后会有连续失联上限，不会无限等待。
      debugPrint('GameShell restore creation task failed: $error');
    } finally {
      _recoveringCreation = false;
    }
  }

  void _clearLocalCreationState() {
    if (!mounted) return;
    setState(() {
      _isCreatingWorld = false;
      _createWorldProgress = 0;
      _createWorldStep = '';
      _createWorldError = false;
      _activeCreationTaskId = null;
    });
  }

  Future<void> _acknowledgeCreationTask(String taskId) async {
    try {
      await ApiClient.instance.post(
        '/chat/ai/generate-scenario/status/$taskId/acknowledge',
      );
    } catch (error) {
      // 未确认成功时后端会在下次启动继续返回该结果，避免完成通知永久丢失。
      debugPrint('GameShell acknowledge creation task failed: $error');
    }
  }

  Future<void> _showCreationFailure(
    String taskId,
    String message, {
    bool acknowledge = true,
  }) async {
    if (!mounted) return;
    setState(() {
      _createWorldError = true;
      _createWorldStep = message;
      _activeCreationTaskId = null;
    });

    AppNotice.error(context, message);

    // 只有后端已经给出终态时才确认清理。
    // 单纯“客户端暂时连接不上”不能 ack 一个可能仍在运行的任务。
    if (acknowledge) {
      await _acknowledgeCreationTask(taskId);
    }

    await Future<void>.delayed(const Duration(seconds: 3));
    if (mounted) {
      setState(() {
        _isCreatingWorld = false;
        _createWorldError = false;
      });
    }
  }

  Future<void> _startPollingCreation(
    String taskId, {
    bool recovered = false,
  }) async {
    final normalizedTaskId = taskId.trim();
    if (normalizedTaskId.isEmpty || !mounted) return;
    if (_creationPolling && _activeCreationTaskId == normalizedTaskId) return;

    final pollEpoch = ++_creationPollEpoch;
    _creationPolling = true;
    final isSameTask = _activeCreationTaskId == normalizedTaskId;
    _activeCreationTaskId = normalizedTaskId;

    setState(() {
      _isCreatingWorld = true;
      if (!isSameTask) _createWorldProgress = 0;
      _createWorldStep = recovered ? '正在恢复梦境创建进度...' : '任务已提交，正在构筑梦境...';
      _createWorldError = false;
    });

    var currentInterval = 2000;
    var consecutiveErrors = 0;
    var missingTaskErrors = 0;
    DateTime? firstConnectionErrorAt;

    try {
      // 只要 App 在前台且任务未结束就持续查询；进入后台时由 epoch 立即失效。
      while (mounted && _appInForeground && pollEpoch == _creationPollEpoch) {
        try {
          final statusResponse = await ApiClient.instance.get(
            '/chat/ai/generate-scenario/status/$normalizedTaskId',
          );
          if (!mounted || pollEpoch != _creationPollEpoch) return;

          consecutiveErrors = 0;
          missingTaskErrors = 0;
          firstConnectionErrorAt = null;
          final rawStatusData = _unwrapApiData(statusResponse);
          final statusData = rawStatusData is Map
              ? rawStatusData
              : <String, dynamic>{};
          final status = (statusData['status']?.toString() ?? '').toLowerCase();
          final progress = statusData['progress'] as Map?;

          if (progress != null) {
            setState(() {
              _createWorldStep = progress['step']?.toString() ?? _createWorldStep;
              final pct = double.tryParse(progress['percent']?.toString() ?? '');
              if (pct != null) {
                _createWorldProgress = math.max(_createWorldProgress, pct);
              }
            });
          }

          if (status == 'completed') {
            setState(() {
              _createWorldProgress = 100;
              _createWorldStep = '生成完成！';
            });

            final result = statusData['result'] as Map?;
            final createdScenarioId =
                result?['scenario_id']?.toString().trim() ?? '';
            final title = result?['title']?.toString().trim() ?? '';

            var synced = true;
            if (createdScenarioId.isNotEmpty) {
              synced = await _syncWorldListUntil(
                scenarioId: createdScenarioId,
                shouldExist: true,
                focusScenarioId: createdScenarioId,
              );
            } else {
              await _loadHomeData();
            }

            if (!mounted || pollEpoch != _creationPollEpoch) return;
            setState(() {
              _isCreatingWorld = false;
              _activeCreationTaskId = null;
            });

            if (synced) {
              AppNotice.success(
                context,
                title.isEmpty ? '梦境创建完成，已加入梦境列表' : '《$title》创建完成，已加入梦境列表',
              );
            } else {
              AppNotice.info(context, '梦境已生成，列表同步稍有延迟，可下拉刷新');
            }
            await _acknowledgeCreationTask(normalizedTaskId);
            return;
          }

          if (status == 'failed' ||
              status == 'stale' ||
              status == 'superseded' ||
              status == 'cancelled') {
            final resumeRequest = statusData['resume_request'];
            if (status == 'failed' && resumeRequest is Map) {
              final resume = await showDialog<bool>(
                context: context,
                barrierDismissible: false,
                barrierColor: DreamTheme.scrim,
                builder: (dialogContext) => AlertDialog(
                  backgroundColor: DreamTheme.panel,
                  surfaceTintColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(color: DreamTheme.line),
                  ),
                  title: Text('生成暂时中断', style: TextStyle(
                    color: DreamTheme.text, fontWeight: FontWeight.w700, letterSpacing: 1.1, fontSize: 22,
                  )),
                  content: Text('进度已保存，可以从中断处继续。不会重复扣除创建积分。',
                    style: TextStyle(color: DreamTheme.muted, fontSize: 14, height: 1.65)),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext, false),
                      style: TextButton.styleFrom(foregroundColor: DreamTheme.muted),
                      child: const Text('结束本次创建'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(dialogContext, true),
                      style: FilledButton.styleFrom(
                        backgroundColor: DreamTheme.green,
                        foregroundColor: DreamTheme.onGreen,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text('继续生成'),
                    ),
                  ],
                ),
              );
              if (!mounted || pollEpoch != _creationPollEpoch) return;
              if (resume == null) return;
              if (resume) {
                await ApiClient.instance.post(
                  '/chat/ai/generate-scenario/submit',
                  body: Map<String, dynamic>.from(resumeRequest),
                );
                if (!mounted || pollEpoch != _creationPollEpoch) return;
                setState(() {
                  _createWorldStep = '正在恢复已保存的生成阶段...';
                  _createWorldError = false;
                });
                await Future<void>.delayed(const Duration(seconds: 2));
                continue;
              }
              await _acknowledgeCreationTask(normalizedTaskId);
              _clearLocalCreationState();
              return;
            }
            final backendMessage = statusData['error']?.toString().trim();
            var fallbackMessage = '梦境创建失败，请稍后重试';
            if (status == 'stale') {
              fallbackMessage = '上次创建任务已失效，请重新创建';
            } else if (status == 'superseded') {
              fallbackMessage = '上次创建任务已被新的创建请求替代';
            } else if (status == 'cancelled') {
              fallbackMessage = '梦境创建已取消';
            }
            await _showCreationFailure(
              normalizedTaskId,
              backendMessage == null || backendMessage.isEmpty
                  ? fallbackMessage
                  : backendMessage,
            );
            return;
          }

          final suggested = int.tryParse(
            statusData['next_poll_interval']?.toString() ?? '',
          );
          if (suggested != null && suggested > 0) {
            currentInterval = suggested.clamp(1000, 10000).toInt();
          }
        } on ApiException catch (error) {
          consecutiveErrors++;
          firstConnectionErrorAt ??= DateTime.now();
          if (error.statusCode == 404) missingTaskErrors++;

          if (missingTaskErrors >= 3) {
            await _showCreationFailure(
              normalizedTaskId,
              '创建任务记录已失效，请重新创建',
              acknowledge: false,
            );
            return;
          }

          final disconnectedFor =
              DateTime.now().difference(firstConnectionErrorAt!);
          if (consecutiveErrors >= _maxCreationConnectionErrors ||
              disconnectedFor >= _maxCreationDisconnect) {
            await _showCreationFailure(
              normalizedTaskId,
              '暂时无法连接创建服务，已停止等待。重新进入 App 会再次检查仍在运行的任务。',
              acknowledge: false,
            );
            return;
          }

          if (mounted && pollEpoch == _creationPollEpoch) {
            setState(() {
              _createWorldStep = '网络不稳定，正在重新连接...';
              _createWorldError = false;
            });
          }
          currentInterval = math.min(10000, 1500 * (consecutiveErrors + 1));
        } catch (error) {
          consecutiveErrors++;
          firstConnectionErrorAt ??= DateTime.now();
          debugPrint('GameShell creation polling retry: $error');

          final disconnectedFor =
              DateTime.now().difference(firstConnectionErrorAt!);
          if (consecutiveErrors >= _maxCreationConnectionErrors ||
              disconnectedFor >= _maxCreationDisconnect) {
            await _showCreationFailure(
              normalizedTaskId,
              '暂时无法连接创建服务，已停止等待。重新进入 App 会再次检查仍在运行的任务。',
              acknowledge: false,
            );
            return;
          }

          if (mounted && pollEpoch == _creationPollEpoch) {
            setState(() {
              _createWorldStep = '连接暂时中断，正在恢复进度...';
              _createWorldError = false;
            });
          }
          currentInterval = math.min(10000, 1500 * (consecutiveErrors + 1));
        }

        await Future<void>.delayed(Duration(milliseconds: currentInterval));
      }
    } finally {
      if (pollEpoch == _creationPollEpoch) {
        _creationPolling = false;
      }
    }
  }

  void _onAvatarTap() {
    if (!_isLoggedIn) {
      _openLoginSheet();
      return;
    }
    if (_selectedModule != DrawerModule.mine) {
      setState(() => _selectedModule = DrawerModule.mine);
    }
  }

  Future<void> _editUserName() async {
    if (!_isLoggedIn) return;
    final nextName = await MineDialogs.editName(
      context,
      currentName: _userName,
    );
    if (!mounted || nextName == null || nextName.isEmpty) return;
    setState(() => _userName = nextName);
  }

  Future<void> _editUserAvatar() async {
    if (!_isLoggedIn) return;
    final nextAvatar = await MineDialogs.editAvatar(context);
    if (!mounted || nextAvatar == null || nextAvatar.isEmpty) return;
    setState(() => _userAvatarUrl = nextAvatar);
  }

  Future<void> _handleHeaderCheckin() async {
    if (!_isLoggedIn) return;

    try {
      // 抛弃弹窗，直接调用 API 发起签到请求
      final result = await MineApi.dailyCheckin();

      // 强制重新请求一次个人资料，确保点数绝对准确
      await _loadProfile();

      if (!mounted) return;

      // 触发 UI 刷新，将状态变为已签到
      setState(() {
        _checkinStatusLoaded = true;
        _checkedInToday = true;
      });

      AppNotice.success(context, '签到成功  +${result.reward} 积分');
    } catch (e) {
      if (!mounted) return;
      final errorMsg = e.toString().replaceFirst('Exception: ', '').replaceFirst('ApiException: ', '');
      AppNotice.error(context, errorMsg);
    }
  }

  Future<void> _logout() async {
    _creationPollEpoch++;
    _creationPolling = false;
    _activeCreationTaskId = null;
    _clearRouteAuthHandoff();
    await SessionManager.logout();
    ApiClient.instance.accessToken = null;
    ApiClient.instance.userId = null;
    if (!mounted) return;

    // 主动退出：直接回到登录页，不提示“身份已过期”。
    await AuthRedirect.go(message: '', expire: false);
  }

  void _openLoginSheet() {
    LoginSheet.show(
      context,
      onLoginSuccess: (result) async {
        await SessionManager.persist(result);

        ApiClient.instance.accessToken = result.accessToken;
        ApiClient.instance.userId = result.userId;
        _captureRouteAuthHandoff();

        if (!mounted) return;
        setState(() {
          _isLoggedIn = true;
          _userName = result.username;
          _userId = result.userId;
          _userUid = result.shortId.isNotEmpty ? result.shortId : result.userId;
          _userPoints = result.tokenBalance.toInt();
        });
        await _refreshUserData();
        if (mounted) unawaited(_recoverCreationTask());
        if (!mounted) return;
        await _openActiveScenarioAfterLogin();
      },
    );
  }

  Future<void> _openActiveScenarioAfterLogin() async {
    try {
      final home = await UserApi.getHomeData();
      final activeId = home.activeScenarioId?.toString() ?? '';
      if (activeId.isEmpty) {
        _maybeAutoOpenDrawer();
        return;
      }
      final index = _games.indexWhere((game) => game.id.toString() == activeId);
      if (index >= 0) await _onGameSelected(index);
    } catch (error) {
      debugPrint('GameShell open active after login failed: $error');
    }
  }

  Widget _buildHomeRightPane({bool inDrawer = false}) {
    final showDiscover = _selectedModule == DrawerModule.discover ||
        (_selectedModule == DrawerModule.mine && _games.isEmpty);
    if (showDiscover) {
      return DiscoverRightPane(
        controller: _discoverController,
        isLoggedIn: _isLoggedIn,
        currentUserId: _isLoggedIn ? _userId : null,
        onScenarioLaunch: _onScenarioLaunch,
      );
    }

    return WorldsRightPane(
      games: _games,
      selectedGameIndex: _selectedGameIndex,
      onGameSelected: (index) {
        if (inDrawer && index == _selectedGameIndex) {
          _scaffoldKey.currentState?.closeDrawer();
        } else {
          _onGameSelected(index);
        }
      },
      onEditWorld: _onEditWorld,
      onCreateWorld: _onCreateWorld,
      onGoDiscover: () => setState(() {
        _userPickedModule = true;
        _selectedModule = DrawerModule.discover;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final useSplitHomeLayout =
        _mustKeepDrawerOpen && MediaQuery.sizeOf(context).width >= 600;

    // 同一套导航：剧情中走 Scaffold.drawer，没选世界时固定为不透明侧栏。
    final canExpand = !_mustKeepDrawerOpen &&
        MediaQuery.sizeOf(context).width >= 760 &&
        _selectedModule != DrawerModule.mine;
    GameDrawer buildDrawer(GameDrawerPresentation presentation) => GameDrawer(
      presentation: presentation,
      games: _games,
      selectedGameIndex: _selectedGameIndex,
      onGameSelected: _onGameSelected,
      onEditWorld: _onEditWorld,
      onCreateWorld: _onCreateWorld,
      onShareWorld: _onShareWorld,
      onRefreshWorld: _refreshDrawerWorlds,
      isLoggedIn: _isLoggedIn,
      userName: _userName,
      userAvatarUrl: _userAvatarUrl,
      userPoints: _userPoints,
      userUid: _isLoggedIn ? _userUid : null,
      onAvatarTap: _onAvatarTap,
      onEditAvatar: _editUserAvatar,
      onEditName: _editUserName,
      onLogout: _logout,
      checkinStatusLoaded: _checkinStatusLoaded,
      checkedInToday: _checkedInToday,
      onCheckin: _handleHeaderCheckin,
      onRefreshProfile: _loadProfile,
      currentUserId: _isLoggedIn ? _userId : null,
      onScenarioLaunch: _onScenarioLaunch,
      selectedModule: _selectedModule,
      onModuleSelected: (module) => setState(() {
        _userPickedModule = true;
        _selectedModule = module;
      }),
      isCreatingWorld: _isCreatingWorld,
      createWorldProgress: _createWorldProgress,
      createWorldStep: _createWorldStep,
      createWorldError: _createWorldError,
      discoverController: _discoverController,
      splitDiscoverMode: useSplitHomeLayout,
      onTogglePane: canExpand
          ? () => setState(() => _expandedDrawer = !_expandedDrawer)
          : null,
      rightPane: canExpand && _expandedDrawer
          ? _buildHomeRightPane(inDrawer: true)
          : null,
    );

    final pageBody = widget.builder(
      context,
      () => _scaffoldKey.currentState?.openDrawer(),
    );

    // 空 Shell 且没有已激活剧情时，左侧栏直接固定在页面上。
    // 宽屏下右侧直接展示「发现」或「我的世界」内容，不再保留黑屏遮罩。
    if (_loaded && _mustKeepDrawerOpen) {
      return PopScope(
        canPop: false,
        child: Scaffold(
          key: _scaffoldKey,
          resizeToAvoidBottomInset: widget.resizeToAvoidBottomInset,
          backgroundColor: DreamTheme.light ? Colors.white : const Color(0xFF0D100E),
          body: useSplitHomeLayout
              ? Row(
                  children: <Widget>[
                    buildDrawer(GameDrawerPresentation.sidebar),
                    Expanded(child: _buildHomeRightPane()),
                  ],
                )
              : Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    pageBody,
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {},
                      child: ColoredBox(
                        color: Colors.black.withOpacity(.58),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      // 不再外包 SizedBox，宽度和不透明深色底由 sidebar 自己决定
                      child: buildDrawer(GameDrawerPresentation.sidebar),
                    ),
                  ],
                ),
        ),
      );
    }

    return PopScope(
      // 剧情路由永远不允许系统返回键直接 pop。
      // 否则当它已经是根游戏路由时，会暴露下面的空壳/空白页面。
      canPop: false,
      onPopInvoked: (didPop) {
        if (didPop) return;
        final scaffold = _scaffoldKey.currentState;
        if (scaffold == null) return;

        if (scaffold.isDrawerOpen) {
          // 菜单已经打开时，返回键只负责把菜单收起。
          Navigator.of(context).pop();
        } else {
          // 正常剧情中按返回：只打开左侧菜单，不离开当前世界。
          scaffold.openDrawer();
        }
      },
      child: Scaffold(
        key: _scaffoldKey,
        resizeToAvoidBottomInset: widget.resizeToAvoidBottomInset,
        backgroundColor: widget.backgroundColor,
        drawerScrimColor: Colors.black.withOpacity(.78),
        drawer: buildDrawer(GameDrawerPresentation.drawer),
        onDrawerChanged: widget.onDrawerChanged,
        body: pageBody,
      ),
    );
  }
}

/// 只有“没有可直接进入的激活世界”时才会出现。
/// 它不是首页，只是 GameShell 的空壳，并默认打开 Drawer 让玩家选择世界。
class GameShellPage extends StatelessWidget {
  const GameShellPage({
    super.key,
    this.initialSession,
    this.autoOpenDrawer = true,
  });

  final UserSession? initialSession;
  final bool autoOpenDrawer;

  @override
  Widget build(BuildContext context) {
    return GameShell(
      initialSession: initialSession,
      autoOpenDrawer: autoOpenDrawer,
      builder: (context, openDrawer) {
        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (DreamTheme.light)
              const ColoredBox(color: Colors.white)
            else
              const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[
                    Color(0xFF171918),
                    Color(0xFF0D0F0E),
                    Color(0xFF080908),
                  ],
                ),
              ),
            ),
            SafeArea(
              child: Stack(
                children: <Widget>[
                  Positioned(
                    left: 14,
                    top: 10,
                    child: IconButton(
                      tooltip: '菜单',
                      onPressed: openDrawer,
                      icon: const Icon(Icons.menu_rounded),
                      color: DreamTheme.ink.withOpacity(.86),
                    ),
                  ),
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 36),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            Icons.explore_outlined,
                            size: 30,
                            color: DreamTheme.ink.withOpacity(.30),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            '从左侧选择一个梦境',
                            style: TextStyle(
                              color: DreamTheme.ink.withOpacity(.58),
                              fontSize: 13,
                              letterSpacing: 1.1,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
