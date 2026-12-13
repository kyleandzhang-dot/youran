import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'app_shared.dart';
import 'app_notice.dart';
import 'api/store_api.dart';
import 'api/api_client.dart';
import 'api/profile_api.dart';
import 'api/notification_api.dart';
import 'discover_detail_sheet.dart';
import 'share_world_page.dart';
import 'mine_dialogs.dart';

// 抽屉与 Novel 页面统一使用当前全局主绿色。
const Color _drawerAccent = Color(0xFF6FD35F);

/// 横屏手机 / 矮窗口使用统一紧凑密度。
/// 只收紧尺寸与间距，不改变模块顺序，避免横屏预览时内容被挤乱。
bool _drawerCompactLandscape(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return size.width > size.height && size.height < 520;
}

/// 抽屉顶部的三个功能模块
enum DrawerModule { world, discover, mine }

/// 同一套导航既可作为剧情中的 Drawer，也可作为大厅中的固定侧栏。
enum GameDrawerPresentation { drawer, sidebar }

class GameDrawer extends StatelessWidget {
  const GameDrawer({
    super.key,
    required this.games,
    required this.selectedGameIndex,
    required this.onGameSelected,
    required this.onCreateWorld,
    required this.isLoggedIn,
    required this.userName,
    this.userAvatarUrl,
    required this.userPoints,
    this.userUid,
    this.onAvatarTap,
    this.onEditAvatar,
    this.onEditName,
    this.onLogout,
    this.checkinStatusLoaded = false,
    this.checkedInToday = false,
    this.onCheckin,
    this.onRefreshProfile,
    this.currentUserId,
    this.onScenarioLaunch,
    this.scenarioShareLinkBuilder,
    this.onOpenPublished,
    this.onOpenFavorites,
    this.onOpenNotifications,
    this.onShareWorld,
    this.onEditWorld,
    this.onRefreshWorld,
    this.onCheckWorldCreationCompleted,
    this.selectedModule = DrawerModule.world,
    this.onModuleSelected,
    this.isCreatingWorld = false,
    this.createWorldProgress = 0.0,
    this.createWorldStep = '',
    this.createWorldError = false,
    this.presentation = GameDrawerPresentation.drawer,
    this.discoverController,
    this.splitDiscoverMode = false,
  });

  final List<GameData> games;
  final int selectedGameIndex;
  final ValueChanged<int> onGameSelected;
  final VoidCallback onCreateWorld;
  final bool isLoggedIn;
  final String userName;
  final String? userAvatarUrl;
  final int userPoints;
  final String? userUid;
  final VoidCallback? onAvatarTap;
  final VoidCallback? onEditAvatar;
  final VoidCallback? onEditName;
  final VoidCallback? onLogout;
  final bool checkinStatusLoaded;
  final bool checkedInToday;
  final VoidCallback? onCheckin;
  final VoidCallback? onRefreshProfile;
  final String? currentUserId;
  final ScenarioLaunchCallback? onScenarioLaunch;
  final String Function(String scenarioId)? scenarioShareLinkBuilder;
  final VoidCallback? onOpenPublished;
  final VoidCallback? onOpenFavorites;
  final VoidCallback? onOpenNotifications;
  final VoidCallback? onShareWorld;

  /// 刷新「世界」列表。
  /// 外层应传入真正重新请求世界列表的 Future 方法。
  final Future<void> Function()? onRefreshWorld;

  /// 创建世界期间，用后端真实状态兜底校验是否已经完成。
  /// 返回 true 表示后端已经完成创建；返回 false 表示仍在生成。
  /// 该回调可选：未提供时，会通过 onRefreshWorld + 世界数量变化做兜底。
  final Future<bool> Function()? onCheckWorldCreationCompleted;

  /// 点击「世界」列表每一项右侧的更多按钮时触发。
  /// 外层用 index 找到真实 scenarioId，再 push ScenarioEditPage。
  /// 之所以不直接读取 game.id，是因为当前 GameData 模型未暴露在此文件中。
  final ValueChanged<int>? onEditWorld;

  final DrawerModule selectedModule;
  final ValueChanged<DrawerModule>? onModuleSelected;

  final bool isCreatingWorld;
  final double createWorldProgress;
  final String createWorldStep;
  final bool createWorldError;

  /// drawer：剧情中由 Scaffold.drawer 弹出。
  /// sidebar：大厅中固定在左侧，不再响应 Navigator.pop() 关闭逻辑。
  final GameDrawerPresentation presentation;

  /// 可选的外部发现页控制器，用于在宽屏分栏模式下让左侧筛选与右侧列表联动。
  final DiscoverFeedController? discoverController;

  /// 为 true 时，左侧「发现」仅保留分类与搜索控件，剧本网格由右侧主区展示。
  final bool splitDiscoverMode;

  bool get _isSidebar => presentation == GameDrawerPresentation.sidebar;

  @override
  Widget build(BuildContext context) {
    final mediaSize = MediaQuery.sizeOf(context);
    final compactLandscape = _drawerCompactLandscape(context);
    // 横屏不要再把抽屉压到 250px 左右：横向空间本来就充足，
    // 优先保证名称、状态和操作文字完整可读，同时最多占到 320px，
    // 给剧情画面保留足够的可见区域。纵向仍沿用紧凑密度。
    final landscapeWidth = (mediaSize.width * .40)
        .clamp(286.0, 320.0)
        .toDouble();
    final width = compactLandscape
        ? landscapeWidth
        : (_isSidebar
            ? 300.0
            : math.min(mediaSize.width * .82, 300.0));

    final content = Container(
      width: width,
      color: const Color.fromARGB(255, 253, 253, 253).withOpacity(0.1),
      child: SafeArea(
        child: Column(
          children: [
                SizedBox(height: compactLandscape ? 6 : 12),
                _DrawerHeader(
                  isLoggedIn: isLoggedIn,
                  isMine: selectedModule == DrawerModule.mine,
                  name: userName,
                  avatarUrl: userAvatarUrl,
                  points: userPoints,
                  uid: userUid,
                  onProfileTap: onAvatarTap,
                  onEditAvatar: onEditAvatar,
                  onEditName: onEditName,
                  checkinStatusLoaded: checkinStatusLoaded,
                  checkedInToday: checkedInToday,
                  onCheckin: onCheckin,
                ),
                SizedBox(height: compactLandscape ? 7 : 14),
                _ModuleTabs(
                  selected: selectedModule,
                  onSelected: onModuleSelected ?? (_) {},
                ),
                SizedBox(height: compactLandscape ? 3 : 6),
                Expanded(
                  child: _buildMainContent(),
                ),
                
                // 根据状态切换底部按钮或进度面板（加入原地过渡动画）
                if (selectedModule == DrawerModule.world)
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      compactLandscape ? 10 : 14,
                      compactLandscape ? 4 : 8,
                      compactLandscape ? 10 : 14,
                      compactLandscape ? 8 : 16,
                    ),
                    child: _CreationProgressSlot(
                      isCreatingWorld: isCreatingWorld,
                      progress: createWorldProgress,
                      step: createWorldStep,
                      hasError: createWorldError,
                      games: games,
                      onCreateWorld: onCreateWorld,
                      onRefreshWorld: onRefreshWorld,
                      onCheckCompleted: onCheckWorldCreationCompleted,
                    ),
                  )
                else if (selectedModule == DrawerModule.discover)
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      compactLandscape ? 10 : 14,
                      compactLandscape ? 4 : 8,
                      compactLandscape ? 10 : 14,
                      compactLandscape ? 8 : 16,
                    ),
                    child: _BottomActionButton(
                      icon: LucideIcons.share,
                      label: '分享世界',
                      // 如果外层没传回调，就默认弹起分享面板
                      onTap: onShareWorld ?? () {
                        ShareWorldPage.show(
                          context,
                          games: games,
                          initialIndex: selectedGameIndex,
                        );
                      },
                    ),
                  ),
          ],
        ),
      ),
    );

    if (_isSidebar) {
      return SizedBox(
        width: width,
        height: double.infinity,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xFF171717).withOpacity(.92),
            border: Border(
              right: BorderSide(
                color: Colors.white.withOpacity(compactLandscape ? .045 : .07),
              ),
            ),
          ),
          child: content,
        ),
      );
    }

    return Drawer(
      width: width,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
          child: content,
        ),
      ),
    );
  }

  Widget _buildMainContent() {
    switch (selectedModule) {
      case DrawerModule.world:
        return _WorldPanel(
          games: games,
          selectedGameIndex: selectedGameIndex,
          onGameSelected: onGameSelected,
          onEditWorld: onEditWorld,
          onRefresh: onRefreshWorld,
          dismissOnReselect: !_isSidebar,
        );
      case DrawerModule.mine:
        return _MinePanel(
          isLoggedIn: isLoggedIn,
          currentUserId: currentUserId,
          onScenarioLaunch: onScenarioLaunch,
          scenarioShareLinkBuilder: scenarioShareLinkBuilder,
          onOpenPublished: onOpenPublished,
          onOpenFavorites: onOpenFavorites,
          onOpenNotifications: onOpenNotifications,
          onLogout: onLogout,
          onRefreshProfile: onRefreshProfile,
        );
      case DrawerModule.discover:
        return _DiscoverPanel(
          isLoggedIn: isLoggedIn,
          currentUserId: currentUserId,
          onScenarioLaunch: onScenarioLaunch,
          scenarioShareLinkBuilder: scenarioShareLinkBuilder,
          controller: discoverController,
          controlsOnly: _isSidebar && splitDiscoverMode,
        );
    }
  }
}


class _WorldPanel extends StatefulWidget {
  const _WorldPanel({
    required this.games,
    required this.selectedGameIndex,
    required this.onGameSelected,
    this.onEditWorld,
    this.onRefresh,
    this.dismissOnReselect = true,
  });

  final List<GameData> games;
  final int selectedGameIndex;
  final ValueChanged<int> onGameSelected;
  final ValueChanged<int>? onEditWorld;
  final Future<void> Function()? onRefresh;
  final bool dismissOnReselect;

  @override
  State<_WorldPanel> createState() => _WorldPanelState();
}

class _WorldPanelState extends State<_WorldPanel> {
  // 世界切换属于导航操作，不能只依赖 selectedGameIndex 做拦截。
  // 用户连续点击时，父层还没来得及更新 selectedGameIndex，旧代码会重复触发
  // onGameSelected，最终造成同一个世界被连续 push 多次。这里先同步上锁，
  // 再执行外层切换；2 秒后仅作为兜底解锁。正常进入新页面时本 State 会销毁。
  // 这段时间同时展示可见的 Loading，避免用户误以为点击没有生效。
  static const Duration _worldLaunchGuardDuration = Duration(seconds: 2);

  bool _worldLaunchLocked = false;
  Timer? _worldLaunchUnlockTimer;

  @override
  void dispose() {
    _worldLaunchUnlockTimer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final callback = widget.onRefresh;
    if (callback == null) return;
    await callback();
  }

  void _selectWorld(BuildContext context, int index) {
    // 当前世界仍沿用原逻辑：剧情 Drawer 中只关闭抽屉。
    if (widget.selectedGameIndex == index) {
      if (widget.dismissOnReselect && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
      return;
    }

    // 防重复进入：第一次点击后立刻锁住，后续连续点击全部丢弃。
    if (_worldLaunchLocked) return;
    _worldLaunchUnlockTimer?.cancel();
    setState(() => _worldLaunchLocked = true);

    try {
      widget.onGameSelected(index);
    } catch (error, stackTrace) {
      debugPrint('进入剧情失败：$error\n$stackTrace');
      if (mounted) {
        setState(() => _worldLaunchLocked = false);
        AppNotice.error(context, '进入剧情失败，请重试');
      }
      return;
    }

    // 兜底：如果外层因为异常没有发生页面切换，也不会永久锁死。
    _worldLaunchUnlockTimer = Timer(_worldLaunchGuardDuration, () {
      if (!mounted) return;
      setState(() => _worldLaunchLocked = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.games.isEmpty) {
      return LayoutBuilder(
        builder: (context, constraints) {
          return RefreshIndicator(
            onRefresh: _refresh,
            color: _drawerAccent,
            child: ListView(
              padding: EdgeInsets.symmetric(
                horizontal: _drawerCompactLandscape(context) ? 18 : 28,
              ),
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight,
                  ),
                  child: Center(
                    child: Text(
                      '这里还没有世界\n点击下方「创建世界」，开始你的第一段故事',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.textOnDarkMuted,
                        fontSize: _drawerCompactLandscape(context) ? 11.5 : 13,
                        fontWeight: FontWeight.w500,
                        height: 1.7,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
    }

    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: _refresh,
          color: _drawerAccent,
          child: ListView.separated(
            padding: EdgeInsets.fromLTRB(
              _drawerCompactLandscape(context) ? 10 : 14,
              _drawerCompactLandscape(context) ? 4 : 8,
              _drawerCompactLandscape(context) ? 10 : 14,
              4,
            ),
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            itemCount: widget.games.length,
            separatorBuilder: (_, __) => SizedBox(
              height: _drawerCompactLandscape(context) ? 4 : 8,
            ),
            itemBuilder: (context, index) {
              return _WorldItem(
                game: widget.games[index],
                selected: widget.selectedGameIndex == index,
                onTap: () => _selectWorld(context, index),
                onDetailTap: () {
                  final callback = widget.onEditWorld;
                  if (callback == null) {
                    debugPrint('未配置 onEditWorld：${widget.games[index].title}');
                    return;
                  }

                  // 直接触发跳转，不关闭抽屉
                  callback(index);
                },
              );
            },
          ),
        ),
        if (_worldLaunchLocked) ...[
          ModalBarrier(
            dismissible: false,
            color: Colors.black.withOpacity(0.34),
          ),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              decoration: BoxDecoration(
                color: const Color(0xFF171A1F).withOpacity(0.96),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withOpacity(0.10)),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x66000000),
                    blurRadius: 18,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: _drawerAccent,
                    ),
                  ),
                  SizedBox(width: 12),
                  Text(
                    '正在进入剧情…',
                    style: TextStyle(
                      color: AppColors.textOnDark,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _CreationProgressSlot extends StatefulWidget {
  const _CreationProgressSlot({
    required this.isCreatingWorld,
    required this.progress,
    required this.step,
    required this.hasError,
    required this.games,
    required this.onCreateWorld,
    this.onRefreshWorld,
    this.onCheckCompleted,
  });

  final bool isCreatingWorld;
  final double progress;
  final String step;
  final bool hasError;
  final List<GameData> games;
  final VoidCallback onCreateWorld;
  final Future<void> Function()? onRefreshWorld;
  final Future<bool> Function()? onCheckCompleted;

  @override
  State<_CreationProgressSlot> createState() => _CreationProgressSlotState();
}

class _CreationProgressSlotState extends State<_CreationProgressSlot> {
  // 剧本主体完成后，封面仍可能在 image-service 后台生成。
  // 不要继续把“创建世界”进度条卡住，而是用递增间隔轻量重拉世界列表；
  // 总共只追约 2 分半，拿到真实封面后立即停止。
  static const List<Duration> _coverRefreshSchedule = <Duration>[
    Duration(seconds: 2),
    Duration(seconds: 3),
    Duration(seconds: 5),
    Duration(seconds: 8),
    Duration(seconds: 12),
    Duration(seconds: 18),
    Duration(seconds: 25),
    Duration(seconds: 35),
    Duration(seconds: 45),
  ];

  Timer? _pollTimer;
  Timer? _coverRefreshTimer;
  bool _checking = false;
  bool _resolvedLocally = false;
  bool _coverRefreshActive = false;
  int _coverRefreshIndex = 0;
  late int _worldCountAtStart;
  Map<String, int> _worldBaselineCounts = <String, int>{};

  String _worldIdentity(GameData game) {
    // GameData 当前没有 scenarioId，因此用标题 + 分类做“本轮新增项”识别。
    // 用计数而不是 Set，允许用户存在同名世界。
    return '${game.title.trim()}\u0000${game.category.trim()}';
  }

  Map<String, int> _countWorldIdentities(Iterable<GameData> games) {
    final counts = <String, int>{};
    for (final game in games) {
      final key = _worldIdentity(game);
      counts[key] = (counts[key] ?? 0) + 1;
    }
    return counts;
  }

  void _captureWorldBaseline() {
    _worldCountAtStart = widget.games.length;
    _worldBaselineCounts = _countWorldIdentities(widget.games);
  }

  List<GameData> _newWorldsSinceBaseline() {
    if (widget.games.isEmpty) return const <GameData>[];

    final seen = <String, int>{};
    final added = <GameData>[];
    for (final game in widget.games) {
      final key = _worldIdentity(game);
      final occurrence = (seen[key] ?? 0) + 1;
      seen[key] = occurrence;
      final existedCount = _worldBaselineCounts[key] ?? 0;
      if (occurrence > existedCount) added.add(game);
    }
    return added;
  }

  bool _looksLikePendingGeneratedCover(String rawUrl) {
    final url = rawUrl.trim().toLowerCase();
    if (url.isEmpty) return true;

    // user-service 在真正 Z Image 封面回写前会返回默认封面。
    // 同时兼容其它常见占位命名，避免以后更换默认 CDN 路径时失效。
    return url.contains('/default/cover') ||
        url.contains('default_cover') ||
        url.contains('default-cover') ||
        url.contains('/placeholder') ||
        url.contains('placeholder.');
  }

  bool _newWorldCoverIsReady() {
    final added = _newWorldsSinceBaseline();
    if (added.isEmpty) return false;
    return added.every(
      (game) => !_looksLikePendingGeneratedCover(game.imageUrl),
    );
  }

  @override
  void initState() {
    super.initState();
    _captureWorldBaseline();
    _configurePolling();
  }

  @override
  void didUpdateWidget(covariant _CreationProgressSlot oldWidget) {
    super.didUpdateWidget(oldWidget);

    // 新一轮创建开始：保存创建前的世界快照，用于之后只追踪本轮新增世界的封面。
    if (widget.isCreatingWorld && !oldWidget.isCreatingWorld) {
      _resolvedLocally = false;
      _stopCoverRefresh();
      _captureWorldBaseline();
      _configurePolling();
    }

    // 外层已经收到“剧本主体完成”：创建 UI 立即结束并刷新列表；
    // 封面是后处理，不再阻塞创建完成状态。
    if (!widget.isCreatingWorld && oldWidget.isCreatingWorld) {
      _resolvedLocally = false;
      _pollTimer?.cancel();
      _pollTimer = null;

      if (!widget.hasError) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            unawaited(_refreshAfterExternalCompletion());
          }
        });
      } else {
        _stopCoverRefresh();
      }
    }

    // 即使完成事件丢失，只要刷新后世界数量增加，也判定剧本主体已经落库。
    if (widget.isCreatingWorld &&
        !_resolvedLocally &&
        widget.games.length > _worldCountAtStart) {
      _markResolved();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _startCoverRefreshTracking();
      });
    }

    // 100% 本身就是强完成信号：马上再向后端/列表核对一次。
    if (widget.isCreatingWorld &&
        !widget.hasError &&
        widget.progress >= 100 &&
        oldWidget.progress < 100) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncCreationState());
    }

    if (widget.isCreatingWorld &&
        (oldWidget.onRefreshWorld != widget.onRefreshWorld ||
            oldWidget.onCheckCompleted != widget.onCheckCompleted)) {
      _configurePolling();
    }

    // 父层任何一次世界列表刷新只要已经带回真实封面，立即结束后处理轮询。
    if (_coverRefreshActive && _newWorldCoverIsReady()) {
      _stopCoverRefresh();
    }
  }

  void _configurePolling() {
    _pollTimer?.cancel();
    _pollTimer = null;

    if (!widget.isCreatingWorld || _resolvedLocally) return;
    if (widget.onRefreshWorld == null && widget.onCheckCompleted == null) return;

    WidgetsBinding.instance.addPostFrameCallback((_) => _syncCreationState());
    _pollTimer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => _syncCreationState(),
    );
  }

  Future<void> _refreshAfterExternalCompletion() async {
    final refresh = widget.onRefreshWorld;
    if (refresh == null) return;

    try {
      // 第一次立即刷新负责让新世界本身马上出现在列表。
      await refresh();
    } catch (e) {
      debugPrint('创建世界完成后的最终列表刷新失败：$e');
    } finally {
      if (!mounted || widget.hasError) return;
      // 给父层 setState/rebuild 一个很短的窗口；即使这帧还没更新，
      // 后面的有界追刷也会继续，不会漏掉异步封面。
      await Future<void>.delayed(const Duration(milliseconds: 80));
      if (mounted) _startCoverRefreshTracking();
    }
  }

  void _startCoverRefreshTracking() {
    if (!mounted || widget.hasError || widget.onRefreshWorld == null) return;

    if (_newWorldCoverIsReady()) {
      _stopCoverRefresh();
      return;
    }
    if (_coverRefreshActive) return;

    _coverRefreshActive = true;
    _coverRefreshIndex = 0;
    _scheduleNextCoverRefresh();
  }

  void _scheduleNextCoverRefresh() {
    _coverRefreshTimer?.cancel();
    _coverRefreshTimer = null;

    if (!mounted || !_coverRefreshActive || widget.hasError) {
      _stopCoverRefresh();
      return;
    }
    if (_coverRefreshIndex >= _coverRefreshSchedule.length) {
      debugPrint('新世界封面追刷结束：达到最大等待窗口');
      _stopCoverRefresh();
      return;
    }

    final delay = _coverRefreshSchedule[_coverRefreshIndex++];
    _coverRefreshTimer = Timer(
      delay,
      () => unawaited(_refreshCoverOnce()),
    );
  }

  Future<void> _refreshCoverOnce() async {
    if (!mounted || !_coverRefreshActive || widget.hasError) {
      _stopCoverRefresh();
      return;
    }

    final refresh = widget.onRefreshWorld;
    if (refresh == null) {
      _stopCoverRefresh();
      return;
    }

    try {
      await refresh();
    } catch (e) {
      // 封面只是后处理；临时刷新失败不影响已经成功创建的世界。
      debugPrint('等待新世界封面时刷新失败：$e');
    }

    if (!mounted) return;
    await Future<void>.delayed(const Duration(milliseconds: 80));
    if (!mounted) return;

    if (_newWorldCoverIsReady()) {
      debugPrint('新世界封面已刷新到列表');
      _stopCoverRefresh();
      return;
    }

    _scheduleNextCoverRefresh();
  }

  void _stopCoverRefresh() {
    _coverRefreshTimer?.cancel();
    _coverRefreshTimer = null;
    _coverRefreshActive = false;
    _coverRefreshIndex = 0;
  }

  Future<void> _syncCreationState() async {
    if (!mounted ||
        !widget.isCreatingWorld ||
        widget.hasError ||
        _resolvedLocally ||
        _checking) {
      return;
    }

    _checking = true;
    try {
      final checker = widget.onCheckCompleted;
      if (checker != null) {
        final completed = await checker();
        if (!mounted) return;
        if (completed) {
          _markResolved();
          await widget.onRefreshWorld?.call();
          if (mounted) _startCoverRefreshTracking();
          return;
        }
      }

      // 没有专门状态接口时，至少重拉世界列表。
      // 新世界一旦出现在 games 中，didUpdateWidget 会自动结束进度条。
      await widget.onRefreshWorld?.call();

      // 如果流式进度已经明确到 100%，刷新一次后不再让 UI 永久卡住。
      if (mounted && widget.progress >= 100 && !widget.hasError) {
        _markResolved();
        _startCoverRefreshTracking();
      }
    } catch (e) {
      debugPrint('创建世界状态同步失败：$e');
    } finally {
      _checking = false;
    }
  }

  void _markResolved() {
    if (!mounted || _resolvedLocally) return;
    _pollTimer?.cancel();
    _pollTimer = null;
    setState(() => _resolvedLocally = true);
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _coverRefreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showProgress = widget.isCreatingWorld && !_resolvedLocally;

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        return FadeTransition(
          opacity: animation,
          child: SizeTransition(
            sizeFactor: animation,
            axisAlignment: 1.0,
            child: child,
          ),
        );
      },
      child: showProgress
          ? _CreationProgressPanel(
              key: const ValueKey('progress_panel'),
              progress: widget.progress,
              step: widget.step,
              hasError: widget.hasError,
            )
          : _BottomActionButton(
              key: const ValueKey('create_button'),
              icon: LucideIcons.wandSparkles,
              label: '创建世界',
              onTap: widget.onCreateWorld,
            ),
    );
  }
}

class _CreationProgressPanel extends StatefulWidget {
  const _CreationProgressPanel({
    super.key,
    required this.progress,
    required this.step,
    required this.hasError,
  });

  final double progress;
  final String step;
  final bool hasError;

  @override
  State<_CreationProgressPanel> createState() => _CreationProgressPanelState();
}

class _CreationProgressPanelState extends State<_CreationProgressPanel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _glowController;
  late final Animation<double> _glowAnimation;

  @override
  void initState() {
    super.initState();
    _glowController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true); 

    _glowAnimation = Tween<double>(begin: 0.2, end: 0.7).animate(
      CurvedAnimation(parent: _glowController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _glowController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.03),
        border: Border.all(
          color: widget.hasError 
              ? const Color(0xFFE0554A).withOpacity(0.4) 
              : Colors.white.withOpacity(0.08),
          width: 1,
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  widget.step,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: widget.hasError ? const Color(0xFFE0554A) : AppColors.textOnDark,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (!widget.hasError)
                Text(
                  '${widget.progress.round()}%',
                  style: const TextStyle(
                    color: _drawerAccent,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'Courier',
                  ),
                ),
            ],
          ),
          if (!widget.hasError) ...[
            const SizedBox(height: 8),
            ClipRect(
              child: SizedBox(
                height: 2.5, 
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: Colors.white.withOpacity(0.1)),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: AnimatedFractionallySizedBox(
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOutCubic,
                        widthFactor: (widget.progress / 100).clamp(0.0, 1.0),
                        child: AnimatedBuilder(
                          animation: _glowAnimation,
                          builder: (context, child) {
                            return Container(
                              decoration: BoxDecoration(
                                color: _drawerAccent,
                                boxShadow: [
                                  BoxShadow(
                                    color: _drawerAccent.withOpacity(_glowAnimation.value),
                                    blurRadius: 6,
                                    spreadRadius: 0.5,
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ]
        ],
      ),
    );
  }
}

class _DrawerHeader extends StatelessWidget {
  const _DrawerHeader({
    required this.isLoggedIn,
    required this.isMine,
    required this.name,
    required this.avatarUrl,
    required this.points,
    this.uid,
    this.onProfileTap,
    this.onEditAvatar,
    this.onEditName,
    this.checkinStatusLoaded = false,
    this.checkedInToday = false,
    this.onCheckin,
  });

  final bool isLoggedIn;
  final bool isMine;
  final String name;
  final String? avatarUrl;
  final int points;
  final String? uid;
  final VoidCallback? onProfileTap;
  final VoidCallback? onEditAvatar;
  final VoidCallback? onEditName;
  final bool checkinStatusLoaded;
  final bool checkedInToday;
  final VoidCallback? onCheckin;

  @override
  Widget build(BuildContext context) {
    final compactLandscape = _drawerCompactLandscape(context);
    final avatarSize = compactLandscape ? 36.0 : 44.0;
    // 手机端顶部头像行为统一：
    // 已登录时无论当前在“世界 / 发现 / 我的”哪个模块，都直接编辑头像；
    // 未登录时才走登录/资料入口。
    final avatarTap =
        isLoggedIn ? (onEditAvatar ?? onProfileTap) : onProfileTap;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        compactLandscape ? 11 : 16,
        0,
        compactLandscape ? 11 : 16,
        0,
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: avatarTap,
            behavior: HitTestBehavior.opaque,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                ClipOval(
                  child: (isLoggedIn &&
                          avatarUrl != null &&
                          avatarUrl!.isNotEmpty)
                      ? Image.network(
                          CdnUtil.resize(avatarUrl!, width: 128),
                          width: avatarSize,
                          height: avatarSize,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => _fallbackAvatar(compactLandscape),
                        )
                      : _fallbackAvatar(compactLandscape),
                ),
                if (!isLoggedIn)
                  Positioned(
                    right: -1,
                    bottom: -1,
                    child: Container(
                      width: 16,
                      height: 16,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _drawerAccent,
                        border: Border.all(
                          color: const Color.fromARGB(255, 20, 20, 20),
                          width: 1.5,
                        ),
                      ),
                      child: const Icon(
                        Icons.add_rounded,
                        size: 11,
                        color: Color.fromARGB(255, 6, 6, 6),
                      ),
                    ),
                  )
              ],
            ),
          ),
          SizedBox(width: compactLandscape ? 8 : 12),
          Expanded(
            child: GestureDetector(
              onTap: !isLoggedIn
                  ? onProfileTap
                  : isMine
                      ? null
                      : onProfileTap,
              behavior: HitTestBehavior.opaque,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    onTap: isLoggedIn && isMine ? onEditName : null,
                    behavior: HitTestBehavior.opaque,
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            isLoggedIn ? name : '登录 / 注册',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.textOnDark,
                              fontSize: compactLandscape ? 13 : 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: compactLandscape ? 2 : 4),
                  if (isLoggedIn)
                    Row(
                      children: [
                        Text(
                          'UID: ${uid?.isNotEmpty == true ? uid : '--'}',
                          style: TextStyle(
                            color: AppColors.textOnDarkMuted,
                            fontSize: compactLandscape ? 9.5 : 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Icon(
                          LucideIcons.gem,
                          size: 11,
                          color: AppColors.textOnDarkMuted,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '$points',
                          style: TextStyle(
                            color: AppColors.textOnDarkMuted,
                            fontSize: compactLandscape ? 9.5 : 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    )
                  else
                    Text(
                      '登录解锁存档与积分',
                      style: TextStyle(
                        color: AppColors.textOnDarkMuted,
                        fontSize: compactLandscape ? 10 : 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                ],
              ),
            ),
          ),
          
          // 签到按钮仅在登录后显示，未登录时完全隐藏
          if (isLoggedIn) ...[
            SizedBox(width: compactLandscape ? 5 : 8),
            _HeaderCheckinButton(
              loaded: checkinStatusLoaded,
              checked: checkedInToday,
              onTap: onCheckin,
            ),
          ],
        ],
      ),
    );
  }

  Widget _fallbackAvatar(bool compactLandscape) {
    return Container(
      width: compactLandscape ? 36 : 44,
      height: compactLandscape ? 36 : 44,
      color: Colors.white.withOpacity(0.08),
      child: Icon(
        Icons.person_rounded,
        color: AppColors.textOnDarkMuted,
        size: compactLandscape ? 18 : 22,
      ),
    );
  }
}


class _HeaderCheckinButton extends StatelessWidget {
  const _HeaderCheckinButton({
    required this.loaded,
    required this.checked,
    this.onTap,
  });

  final bool loaded;
  final bool checked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final compactLandscape = _drawerCompactLandscape(context);
    final canTap = loaded && !checked && onTap != null;

    return Material(
      color: checked
          ? Colors.white.withOpacity(0.028)
          : _drawerAccent.withOpacity(0.08),
      borderRadius: BorderRadius.circular(6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: canTap ? onTap : null,
        child: Container(
          height: compactLandscape ? 27 : 31,
          constraints: BoxConstraints(minWidth: compactLandscape ? 44 : 50),
          padding: EdgeInsets.symmetric(horizontal: compactLandscape ? 7 : 9),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border.all(
              color: checked
                  ? Colors.white.withOpacity(0.06)
                  : _drawerAccent.withOpacity(0.18),
            ),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            !loaded
                ? '···'
                : checked
                    ? '已签到'
                    : '签到',
            style: TextStyle(
              color: checked
                  ? AppColors.textOnDarkMuted
                  : _drawerAccent,
              fontSize: compactLandscape ? 9.5 : 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _ModuleTabs extends StatelessWidget {
  const _ModuleTabs({
    required this.selected,
    required this.onSelected,
  });

  final DrawerModule selected;
  final ValueChanged<DrawerModule> onSelected;

  @override
  Widget build(BuildContext context) {
    final compactLandscape = _drawerCompactLandscape(context);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: compactLandscape ? 10 : 14),
      child: Row(
        children: [
          Expanded(child: _tab(context, '世界', LucideIcons.layoutGrid, DrawerModule.world)),
          SizedBox(width: compactLandscape ? 5 : 8),
          Expanded(child: _tab(context, '发现', LucideIcons.compass, DrawerModule.discover)),
          SizedBox(width: compactLandscape ? 5 : 8),
          Expanded(child: _tab(context, '我的', LucideIcons.user, DrawerModule.mine)),
        ],
      ),
    );
  }

  Widget _tab(BuildContext context, String label, IconData icon, DrawerModule module) {
    final isSelected = selected == module;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => onSelected(module),
        child: Container(
          padding: EdgeInsets.symmetric(
            vertical: _drawerCompactLandscape(context) ? 5 : 8,
          ),
          decoration: BoxDecoration(
            border: Border.all(
              color: isSelected
                  ? Colors.white.withOpacity(0.34)
                  : Colors.transparent,
              width: 1,
            ),
          ),
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: _drawerCompactLandscape(context) ? 14 : 16,
                color: isSelected ? Colors.white : AppColors.textOnDarkMuted,
              ),
              SizedBox(height: _drawerCompactLandscape(context) ? 2 : 3),
              Text(
                label,
                style: TextStyle(
                  fontSize: _drawerCompactLandscape(context) ? 10 : 11,
                  fontWeight: FontWeight.w600,
                  color: isSelected ? Colors.white : AppColors.textOnDarkMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}


dynamic _readDiscoverDynamic(dynamic Function() reader) {
  try {
    return reader();
  } catch (_) {
    return null;
  }
}

String _normalizeDiscoverGender(dynamic value) {
  if (value == null) return '';
  final raw = value.toString().trim();
  if (raw.isEmpty) return '';

  final lower = raw.toLowerCase();

  if (raw.contains('女') ||
      lower == 'female' ||
      lower == 'f' ||
      lower == 'woman' ||
      lower == 'girl' ||
      lower.contains('female') ||
      lower.contains('woman')) {
    return '女';
  }

  if (raw.contains('男') ||
      lower == 'male' ||
      lower == 'm' ||
      lower == 'man' ||
      lower == 'boy' ||
      lower.contains('male') ||
      lower.contains('man')) {
    return '男';
  }

  return '';
}

String _discoverGenderFromMap(dynamic value) {
  if (value is String) {
    final source = value.trim();
    if (source.isEmpty) return '';
    try {
      return _discoverGenderFromMap(jsonDecode(source));
    } catch (_) {
      return _normalizeDiscoverGender(source);
    }
  }

  if (value is! Map) return '';

  final map = Map<dynamic, dynamic>.from(value);

  dynamic firstOf(List<String> keys) {
    for (final key in keys) {
      if (map.containsKey(key) && map[key] != null) {
        return map[key];
      }
    }
    return null;
  }

  // 1. 详情/列表直接返回主角性别。
  final direct = _normalizeDiscoverGender(
    firstOf(const <String>[
      'protagonist_gender',
      'protagonistGender',
      'main_character_gender',
      'mainCharacterGender',
      'host_gender',
      'hostGender',
      'player_gender',
      'playerGender',
      'gender',
      'sex',
    ]),
  );
  if (direct.isNotEmpty) return direct;

  // 2. persona 有些接口是 Map，有些是 JSON 字符串。
  final personaGender = _discoverGenderFromMap(map['persona']);
  if (personaGender.isNotEmpty) return personaGender;

  // 3. 明确的 protagonist / host / player 对象。
  for (final key in const <String>[
    'protagonist',
    'main_character',
    'mainCharacter',
    'host',
    'player',
  ]) {
    final nestedGender = _discoverGenderFromMap(map[key]);
    if (nestedGender.isNotEmpty) return nestedGender;
  }

  // 4. 常见包装层。
  for (final key in const <String>[
    'data',
    'scenario',
    'scenario_data',
    'scenarioData',
    'detail',
    'template',
  ]) {
    final nested = map[key];
    if (nested is Map || nested is String) {
      final nestedGender = _discoverGenderFromMap(nested);
      if (nestedGender.isNotEmpty) return nestedGender;
    }
  }

  // 5. 从角色列表里找真正的主角。
  dynamic rawCharacters = firstOf(const <String>[
    'characters',
    'characters_detailed',
    'charactersDetailed',
    'roles',
    'character_list',
    'characterList',
  ]);

  Iterable<dynamic> entries = const <dynamic>[];
  if (rawCharacters is List) {
    entries = rawCharacters;
  } else if (rawCharacters is Map) {
    entries = rawCharacters.values;
  }

  final characterList = entries.whereType<Map>().toList(growable: false);
  final playerCharacterId = (map['player_character_id'] ??
          map['playerCharacterId'] ??
          map['main_character_id'] ??
          map['mainCharacterId'])
      ?.toString();

  String genderOfCharacter(Map raw) {
    final character = Map<dynamic, dynamic>.from(raw);

    final directGender = _normalizeDiscoverGender(
      character['gender'] ?? character['sex'],
    );
    if (directGender.isNotEmpty) return directGender;

    return _discoverGenderFromMap(character['persona']);
  }

  // 明确主角标记优先。
  for (final rawCharacter in characterList) {
    final character = Map<dynamic, dynamic>.from(rawCharacter);

    final isMain = character['is_main'] == true ||
        character['isMain'] == true ||
        character['main'] == true ||
        character['is_main_character'] == true ||
        character['isMainCharacter'] == true;

    final role = (character['role'] ??
            character['type'] ??
            character['identity'] ??
            character['character_type'] ??
            character['characterType'])
        ?.toString()
        .trim()
        .toLowerCase();

    final roleIsMain = role == 'main' ||
        role == 'protagonist' ||
        role == 'host' ||
        role == 'player' ||
        role == '主角';

    if (!isMain && !roleIsMain) continue;

    final gender = genderOfCharacter(character);
    if (gender.isNotEmpty) return gender;
  }

  // 有 player_character_id 时按 ID 精确匹配。
  if (playerCharacterId != null && playerCharacterId.isNotEmpty) {
    for (final rawCharacter in characterList) {
      final character = Map<dynamic, dynamic>.from(rawCharacter);
      final characterId =
          (character['id'] ?? character['character_id'] ?? character['characterId'])
              ?.toString();
      if (characterId != playerCharacterId) continue;

      final gender = genderOfCharacter(character);
      if (gender.isNotEmpty) return gender;
    }
  }

  // 发布模板详情有些版本没有主角标记，但第一个角色就是模板主角。
  // 作为最后兜底，只取第一个能解析出性别的角色。
  for (final rawCharacter in characterList) {
    final gender = genderOfCharacter(rawCharacter);
    if (gender.isNotEmpty) return gender;
  }

  return '';
}

String _discoverGenderOfStoreItem(StoreItem item) {
  final dynamic source = item;

  // 兼容 StoreItem 已经暴露性别字段的版本。
  for (final value in <dynamic>[
    _readDiscoverDynamic(() => source.protagonistGender),
    _readDiscoverDynamic(() => source.protagonist_gender),
    _readDiscoverDynamic(() => source.mainCharacterGender),
    _readDiscoverDynamic(() => source.main_character_gender),
    _readDiscoverDynamic(() => source.hostGender),
    _readDiscoverDynamic(() => source.host_gender),
    _readDiscoverDynamic(() => source.gender),
    _readDiscoverDynamic(() => source.sex),
  ]) {
    final gender = _normalizeDiscoverGender(value);
    if (gender.isNotEmpty) return gender;
  }

  // 兼容 StoreItem 保留原始响应数据的版本。
  for (final raw in <dynamic>[
    _readDiscoverDynamic(() => source.raw),
    _readDiscoverDynamic(() => source.data),
    _readDiscoverDynamic(() => source.scenario),
    _readDiscoverDynamic(() => source.json),
  ]) {
    final gender = _discoverGenderFromMap(raw);
    if (gender.isNotEmpty) return gender;
  }

  return '';
}

// 发现页固定只展示「小说」类型剧本，不再需要分类切换。
const String _kDiscoverFixedMode = 'novel';
const String _kDiscoverFixedSort = 'recommend';

enum DiscoverGenderFilter { all, male, female }

/// 发现页数据与筛选状态控制器：支持单抽屉模式，也支持宽屏分栏（左侧筛选+右侧全屏网格）联动。
class DiscoverFeedController extends ChangeNotifier {
  List<StoreItem> _items = const <StoreItem>[];
  final Map<String, String> _genderById = <String, String>{};
  final Set<String> _genderLoading = <String>{};

  bool _loading = true;
  bool _failed = false;
  bool _hasInitialized = false;
  bool _disposed = false;
  int _loadEpoch = 0;

  DiscoverGenderFilter _genderFilter = DiscoverGenderFilter.all;
  String _searchText = '';
  Timer? _searchDebounce;

  List<StoreItem> get items => _items;
  bool get loading => _loading;
  bool get failed => _failed;
  bool get hasInitialized => _hasInitialized;
  DiscoverGenderFilter get genderFilter => _genderFilter;
  String get searchText => _searchText;

  String genderOf(StoreItem item) =>
      _genderById[item.id] ?? _discoverGenderOfStoreItem(item);

  /// 客户端兜底过滤：在后端尚未支持 gender 参数、或某条剧本性别还没
  /// 从详情接口补齐之前，先在本地按已知性别过滤一遍，避免看到不符的内容。
  List<StoreItem> get filteredItems {
    if (_genderFilter == DiscoverGenderFilter.all) return _items;
    final target = _genderFilter == DiscoverGenderFilter.male ? '男' : '女';
    return _items.where((item) => genderOf(item) == target).toList();
  }

  void _notifySafely() {
    if (!_disposed) notifyListeners();
  }

  Future<void> ensureLoaded() async {
    if (_hasInitialized) return;
    _hasInitialized = true;
    await Future<void>.microtask(() => load(notifyLoading: false));
  }

  Future<void> load({bool notifyLoading = true}) async {
    _hasInitialized = true;
    final epoch = ++_loadEpoch;
    _loading = true;
    _failed = false;
    if (notifyLoading) {
      _notifySafely();
    }

    try {
      final query = _searchText.trim();
      final gender = _genderFilter == DiscoverGenderFilter.all
          ? null
          : (_genderFilter == DiscoverGenderFilter.male ? '男' : '女');
      final items = await StoreApi.getStoreList(
        mode: _kDiscoverFixedMode,
        sort: _kDiscoverFixedSort,
        query: query.isEmpty ? null : query,
        gender: gender,
      );
      if (_disposed || epoch != _loadEpoch) return;

      _items = items;
      _loading = false;
      _notifySafely();

      // 列表先立即显示，性别随后从公开剧本详情补齐。
      // 每批 4 个，避免一次性同时发出二十多个详情请求。
      unawaited(_loadDiscoverGenders(items, epoch));
    } catch (_) {
      if (_disposed || epoch != _loadEpoch) return;
      _failed = true;
      _loading = false;
      _notifySafely();
    }
  }

  Future<void> _loadDiscoverGenders(List<StoreItem> items, int epoch) async {
    const batchSize = 4;

    for (var start = 0; start < items.length; start += batchSize) {
      if (_disposed || epoch != _loadEpoch) return;

      final end = math.min(start + batchSize, items.length);
      final batch = items.sublist(start, end);

      await Future.wait<void>(
        batch.map(_loadDiscoverGender),
      );
    }
  }

  Future<void> _loadDiscoverGender(StoreItem item) async {
    final id = item.id.trim();
    if (id.isEmpty ||
        _genderById.containsKey(id) ||
        !_genderLoading.add(id)) {
      return;
    }

    try {
      // 如果未来 StoreItem 自己带了性别，先直接用，避免额外请求。
      var gender = _discoverGenderOfStoreItem(item);

      if (gender.isEmpty) {
        // 发现页的 item.id 是发布模板 ID，所以应读取 store/scenario/:templateId，
        // 而不是用户自己的 scenario/:scenarioId。
        final detail = await ApiClient.instance.get('/store/scenario/$id');
        gender = _discoverGenderFromMap(detail);
      }

      if (_disposed) return;
      // 空字符串也缓存，避免同一条剧本在当前页面不断重复请求。
      _genderById[id] = gender;
      _notifySafely();
    } catch (e) {
      debugPrint('发现页读取主角性别失败：id=$id error=$e');
      if (!_disposed) {
        _genderById[id] = '';
        _notifySafely();
      }
    } finally {
      _genderLoading.remove(id);
    }
  }

  void setGenderFilter(DiscoverGenderFilter value) {
    if (_genderFilter == value) return;
    _genderFilter = value;
    _notifySafely();
    unawaited(load());
  }

  void setSearchText(String value, {bool immediate = false}) {
    _searchDebounce?.cancel();
    if (immediate) {
      if (_searchText == value && _hasInitialized) return;
      _searchText = value;
      _notifySafely();
      unawaited(load());
      return;
    }

    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      if (_disposed || _searchText == value) return;
      _searchText = value;
      _notifySafely();
      unawaited(load());
    });
  }

  void clearSearch() {
    _searchDebounce?.cancel();
    if (_searchText.isEmpty) return;
    _searchText = '';
    _notifySafely();
    unawaited(load());
  }

  void resetFilters() {
    _searchDebounce?.cancel();
    final changed =
        _genderFilter != DiscoverGenderFilter.all || _searchText.isNotEmpty;
    _genderFilter = DiscoverGenderFilter.all;
    _searchText = '';
    if (changed) {
      _notifySafely();
      unawaited(load());
    }
  }

  void removeItem(String id) {
    _items = _items.where((e) => e.id != id).toList();
    _notifySafely();
  }

  void updateItemLike(String id, bool liked, int likes) {
    final itemIndex = _items.indexWhere((e) => e.id == id);
    if (itemIndex == -1) return;
    final next = [..._items];
    next[itemIndex] = next[itemIndex].copyWith(
      isLiked: liked,
      likes: likes,
    );
    _items = next;
    _notifySafely();
  }

  @override
  void dispose() {
    _disposed = true;
    _searchDebounce?.cancel();
    super.dispose();
  }
}

class _DiscoverPanel extends StatefulWidget {
  const _DiscoverPanel({
    required this.isLoggedIn,
    this.currentUserId,
    this.onScenarioLaunch,
    this.scenarioShareLinkBuilder,
    this.controller,
    this.controlsOnly = false,
  });

  final bool isLoggedIn;
  final String? currentUserId;
  final ScenarioLaunchCallback? onScenarioLaunch;
  final String Function(String scenarioId)? scenarioShareLinkBuilder;
  final DiscoverFeedController? controller;
  final bool controlsOnly;

  @override
  State<_DiscoverPanel> createState() => _DiscoverPanelState();
}

class _DiscoverPanelState extends State<_DiscoverPanel> {
  DiscoverFeedController? _ownedController;
  DiscoverFeedController get _controller =>
      widget.controller ?? _ownedController!;

  bool _searchExpanded = false;
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) {
      _ownedController = DiscoverFeedController();
    }
    _searchController = TextEditingController(text: _controller.searchText);
    _controller.addListener(_syncSearchTextFromController);
    unawaited(_controller.ensureLoaded());
  }

  @override
  void didUpdateWidget(covariant _DiscoverPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_syncSearchTextFromController);
      if (widget.controller == null && _ownedController == null) {
        _ownedController = DiscoverFeedController();
      } else if (widget.controller != null && _ownedController != null) {
        _ownedController?.dispose();
        _ownedController = null;
      }
      _controller.addListener(_syncSearchTextFromController);
      _syncSearchTextFromController();
      unawaited(_controller.ensureLoaded());
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_syncSearchTextFromController);
    _searchController.dispose();
    _ownedController?.dispose();
    super.dispose();
  }

  void _syncSearchTextFromController() {
    final target = _controller.searchText;
    if (_searchController.text != target) {
      _searchController.value = TextEditingValue(
        text: target,
        selection: TextSelection.collapsed(offset: target.length),
      );
    }
  }

  void _toggleSearch() {
    setState(() => _searchExpanded = !_searchExpanded);
    if (!_searchExpanded && _controller.searchText.isNotEmpty) {
      _searchController.clear();
      _controller.clearSearch();
    }
  }

  void _onSearchChanged(String value) {
    _controller.setSearchText(value);
  }

  void _onGenderFilterChanged(DiscoverGenderFilter value) {
    _controller.setGenderFilter(value);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        if (widget.controlsOnly) {
          return _buildSplitControlsSidebar(context);
        }
        return Column(
          children: [
            _buildFilterHeader(),
            Expanded(child: _buildBody()),
          ],
        );
      },
    );
  }

  Widget _buildSplitControlsSidebar(BuildContext context) {
    final compactLandscape = _drawerCompactLandscape(context);
    final filtered = _controller.filteredItems;
    final hasFilter = _controller.genderFilter != DiscoverGenderFilter.all ||
        _controller.searchText.trim().isNotEmpty;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        compactLandscape ? 10 : 14,
        compactLandscape ? 6 : 10,
        compactLandscape ? 10 : 14,
        compactLandscape ? 4 : 8,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '搜索剧本',
            style: TextStyle(
              color: AppColors.textOnDarkMuted,
              fontSize: compactLandscape ? 10 : 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.6,
            ),
          ),
          SizedBox(height: compactLandscape ? 5 : 8),
          _DiscoverSearchField(
            controller: _searchController,
            autofocus: false,
            onChanged: _onSearchChanged,
            onClear: _searchController.text.isEmpty
                ? null
                : () {
                    _searchController.clear();
                    _controller.clearSearch();
                  },
          ),
          SizedBox(height: compactLandscape ? 10 : 16),
          Text(
            '分类筛选',
            style: TextStyle(
              color: AppColors.textOnDarkMuted,
              fontSize: compactLandscape ? 10 : 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.6,
            ),
          ),
          SizedBox(height: compactLandscape ? 5 : 8),
          _DiscoverGenderFilterRow(
            value: _controller.genderFilter,
            onChanged: _onGenderFilterChanged,
          ),
          SizedBox(height: compactLandscape ? 10 : 16),
          Container(
            width: double.infinity,
            padding: EdgeInsets.all(compactLandscape ? 9 : 12),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.035),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white.withOpacity(0.07)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      LucideIcons.compass,
                      size: compactLandscape ? 12 : 14,
                      color: _drawerAccent,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _controller.loading
                            ? '正在探索剧本…'
                            : (_controller.failed
                                ? '加载失败'
                                : '当前展示 ${filtered.length} 个剧本'),
                        style: TextStyle(
                          color: AppColors.textOnDark,
                          fontSize: compactLandscape ? 11 : 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: _controller.load,
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          LucideIcons.refreshCw,
                          size: compactLandscape ? 12 : 13,
                          color: AppColors.textOnDarkMuted,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '右侧全屏浏览公开剧本，点击任意封面即可查看详情并开始体验。',
                  style: TextStyle(
                    color: AppColors.textOnDarkMuted,
                    fontSize: compactLandscape ? 10 : 11,
                    height: 1.45,
                  ),
                ),
                if (hasFilter) ...[
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: () {
                      _searchController.clear();
                      _controller.resetFilters();
                    },
                    child: Text(
                      '重置全部筛选',
                      style: TextStyle(
                        color: _drawerAccent,
                        fontSize: compactLandscape ? 10.5 : 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterHeader() {
    final compactLandscape = _drawerCompactLandscape(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        compactLandscape ? 8 : 14,
        compactLandscape ? 2 : 6,
        compactLandscape ? 8 : 14,
        compactLandscape ? 2 : 4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _DiscoverGenderFilterRow(
                  value: _controller.genderFilter,
                  onChanged: _onGenderFilterChanged,
                ),
              ),
              SizedBox(width: compactLandscape ? 4 : 6),
              _DiscoverIconButton(
                icon: _searchExpanded ? LucideIcons.x : LucideIcons.search,
                active: _searchExpanded,
                onTap: _toggleSearch,
              ),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: _searchExpanded
                ? Padding(
                    padding: EdgeInsets.only(top: compactLandscape ? 4 : 8),
                    child: _DiscoverSearchField(
                      controller: _searchController,
                      onChanged: _onSearchChanged,
                    ),
                  )
                : const SizedBox(width: double.infinity, height: 0),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_controller.loading) {
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2, color: _drawerAccent),
        ),
      );
    }

    if (_controller.failed) {
      return Center(
        child: Text(
          '加载失败，下拉重试',
          style: TextStyle(color: AppColors.textOnDarkMuted, fontSize: 13),
        ),
      );
    }

    final filtered = _controller.filteredItems;

    if (filtered.isEmpty) {
      return Center(
        child: Text(
          _controller.items.isEmpty ? '暂无内容' : '没有符合筛选条件的内容',
          style: TextStyle(color: AppColors.textOnDarkMuted, fontSize: 13),
        ),
      );
    }

    final compactLandscape = _drawerCompactLandscape(context);
    return RefreshIndicator(
      onRefresh: _controller.load,
      color: _drawerAccent,
      child: GridView.builder(
        padding: EdgeInsets.fromLTRB(
          compactLandscape ? 8 : 14,
          compactLandscape ? 2 : 8,
          compactLandscape ? 8 : 14,
          compactLandscape ? 2 : 4,
        ),
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          // 横屏手机高度非常有限：发现页改为 3 列紧凑卡片，
          // 不再让两张大封面占满整屏，优先一次看到更多剧本。
          crossAxisCount: compactLandscape ? 3 : 2,
          mainAxisSpacing: compactLandscape ? 5 : 10,
          crossAxisSpacing: compactLandscape ? 5 : 10,
          childAspectRatio: compactLandscape ? 0.72 : 0.68,
        ),
        itemCount: filtered.length,
        itemBuilder: (context, index) {
          final item = filtered[index];
          return _DiscoverItem(
            id: item.id,
            imageUrl: item.coverUrl,
            title: item.title,
            likes: item.likes,
            isLiked: item.isLiked,
            avatarUrl: item.avatarUrl,
            userName: item.authorName,
            gender: _controller.genderOf(item),
            isLoggedIn: widget.isLoggedIn,
            currentUserId: widget.currentUserId,
            onScenarioLaunch: widget.onScenarioLaunch,
            shareUrl: widget.scenarioShareLinkBuilder?.call(item.id),
            onDeleted: _controller.removeItem,
            onLikeChanged: _controller.updateItemLike,
          );
        },
      ),
    );
  }
}

/// 发现页右上角的搜索开关按钮。
class _DiscoverIconButton extends StatelessWidget {
  const _DiscoverIconButton({
    required this.icon,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final compactLandscape = _drawerCompactLandscape(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          width: compactLandscape ? 26 : 30,
          height: compactLandscape ? 26 : 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active
                ? _drawerAccent.withOpacity(0.18)
                : Colors.white.withOpacity(0.06),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: active
                  ? _drawerAccent.withOpacity(0.5)
                  : Colors.white.withOpacity(0.08),
            ),
          ),
          child: Icon(
            icon,
            size: compactLandscape ? 13 : 15,
            color: active ? _drawerAccent : AppColors.textOnDarkMuted,
          ),
        ),
      ),
    );
  }
}

/// 展开态的搜索输入框，风格与抽屉整体保持一致。
class _DiscoverSearchField extends StatelessWidget {
  const _DiscoverSearchField({
    required this.controller,
    required this.onChanged,
    this.autofocus = true,
    this.onClear,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final bool autofocus;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final compactLandscape = _drawerCompactLandscape(context);
    return Container(
      height: compactLandscape ? 30 : 34,
      padding: EdgeInsets.symmetric(horizontal: compactLandscape ? 8 : 10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Row(
        children: [
          Icon(
            LucideIcons.search,
            size: compactLandscape ? 12 : 14,
            color: AppColors.textOnDarkMuted,
          ),
          SizedBox(width: compactLandscape ? 5 : 6),
          Expanded(
            child: TextField(
              controller: controller,
              autofocus: autofocus,
              onChanged: onChanged,
              onSubmitted: onChanged,
              style: TextStyle(
                color: AppColors.textOnDark,
                fontSize: compactLandscape ? 10.8 : 12.5,
              ),
              cursorColor: _drawerAccent,
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: '搜索标题、作者、标签',
                hintStyle: TextStyle(
                  color: AppColors.textOnDarkMuted.withOpacity(0.7),
                  fontSize: compactLandscape ? 10.8 : 12.5,
                ),
              ),
            ),
          ),
          if (onClear != null)
            GestureDetector(
              onTap: onClear,
              child: Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Icon(
                  LucideIcons.x,
                  size: compactLandscape ? 12 : 13,
                  color: AppColors.textOnDarkMuted,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 主角性别筛选（客户端过滤，配色与卡片上的男/女主徽章保持一致）。
class _DiscoverGenderFilterRow extends StatelessWidget {
  const _DiscoverGenderFilterRow({
    required this.value,
    required this.onChanged,
  });

  final DiscoverGenderFilter value;
  final ValueChanged<DiscoverGenderFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final compactLandscape = _drawerCompactLandscape(context);
    Widget chip(
      String label,
      DiscoverGenderFilter target,
      Color accent, {
      IconData? icon,
    }) {
      final active = value == target;
      return Padding(
        padding: EdgeInsets.only(right: compactLandscape ? 4 : 6),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () =>
                onChanged(active ? DiscoverGenderFilter.all : target),
            borderRadius: BorderRadius.circular(999),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              height: compactLandscape ? 22 : 26,
              padding: EdgeInsets.symmetric(
                horizontal: compactLandscape ? 8 : 10,
              ),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: active
                    ? accent.withOpacity(0.16)
                    : Colors.white.withOpacity(0.05),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: active
                      ? accent.withOpacity(0.55)
                      : Colors.white.withOpacity(0.08),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(
                      icon,
                      size: compactLandscape ? 11.5 : 13,
                      color: active ? accent : AppColors.textOnDarkMuted,
                    ),
                    SizedBox(width: compactLandscape ? 2 : 3),
                  ],
                  Text(
                    label,
                    style: TextStyle(
                      color: active ? accent : AppColors.textOnDarkMuted,
                      fontSize: compactLandscape ? 9.5 : 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        chip('全部', DiscoverGenderFilter.all, _drawerAccent),
        chip(
          '男主',
          DiscoverGenderFilter.male,
          const Color(0xFF72AFFF),
          icon: Icons.male_rounded,
        ),
        chip(
          '女主',
          DiscoverGenderFilter.female,
          const Color(0xFFF28DB5),
          icon: Icons.female_rounded,
        ),
      ],
    );
  }
}

class _DiscoverItem extends StatelessWidget {
  const _DiscoverItem({
    required this.id,
    required this.imageUrl,
    required this.title,
    required this.likes,
    required this.avatarUrl,
    required this.userName,
    required this.gender,
    required this.isLoggedIn,
    this.currentUserId,
    this.onScenarioLaunch,
    this.shareUrl,
    this.onDeleted,
    this.onLikeChanged,
    this.isLiked = false,
  });

  final String id;
  final String imageUrl;
  final String title;
  final int likes;
  final bool isLiked;
  final String avatarUrl;
  final String userName;
  final String gender;
  final bool isLoggedIn;
  final String? currentUserId;
  final ScenarioLaunchCallback? onScenarioLaunch;
  final String? shareUrl;
  final ScenarioDeletedCallback? onDeleted;
  final ScenarioLikeChangedCallback? onLikeChanged;

  void _showDetail(BuildContext context) {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.black.withOpacity(0.6),
      transitionDuration: const Duration(milliseconds: 240),
      pageBuilder: (context, animation, secondaryAnimation) {
        return Center(
          child: DiscoverDetailWindow(
            id: id,
            title: title,
            imageUrl: imageUrl,
            userName: userName,
            avatarUrl: avatarUrl,
            likes: likes,
            isLiked: isLiked,
            isLoggedIn: isLoggedIn,
            currentUserId: currentUserId,
            shareUrl: shareUrl,
            onLaunch: onScenarioLaunch,
            onDeleted: onDeleted,
            onLikeChanged: onLikeChanged,
          ),
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.95, end: 1.0).animate(
              CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
            ),
            child: child,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final compactLandscape = _drawerCompactLandscape(context);
    final radius = compactLandscape ? 6.0 : 8.0;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(radius),
        onTap: () => _showDetail(context),
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(color: Colors.white.withOpacity(0.08)),
            borderRadius: BorderRadius.circular(radius),
            color: Colors.white.withOpacity(0.02),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(radius),
                      ),
                      child: Image.network(
                        CdnUtil.resize(imageUrl, width: compactLandscape ? 220 : 300),
                        width: double.infinity,
                        height: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          color: Colors.white.withOpacity(0.06),
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.image_outlined,
                            color: AppColors.textOnDarkMuted,
                          ),
                        ),
                      ),
                    ),
                    // 👇 把这段加回来
                    if (gender == '男' || gender == '女')
                      Positioned(
                        right: compactLandscape ? 4 : 6,
                        bottom: compactLandscape ? 4 : 6,
                        child: _DiscoverGenderBadge(gender: gender),
                      ),
                    // 👆 恢复结束
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  compactLandscape ? 5 : 8,
                  compactLandscape ? 5 : 8,
                  compactLandscape ? 5 : 8,
                  compactLandscape ? 5 : 8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textOnDark,
                        fontSize: compactLandscape ? 10.5 : 12.5,
                        fontWeight: FontWeight.w600,
                        height: 1.1,
                      ),
                    ),
                    SizedBox(height: compactLandscape ? 3 : 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              ClipOval(
                                child: Image.network(
                                  CdnUtil.resize(avatarUrl, width: 64),
                                  width: compactLandscape ? 11 : 14,
                                  height: compactLandscape ? 11 : 14,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Icon(
                                    Icons.person,
                                    size: compactLandscape ? 11 : 14,
                                    color: Colors.white.withOpacity(0.2),
                                  ),
                                ),
                              ),
                              SizedBox(width: compactLandscape ? 3 : 4),
                              Expanded(
                                child: Text(
                                  userName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: AppColors.textOnDarkMuted,
                                    fontSize: compactLandscape ? 8.6 : 10,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(width: compactLandscape ? 2 : 4),
                        Row(
                          children: [
                            Icon(
                              LucideIcons.heart,
                              size: compactLandscape ? 9 : 11,
                              color: isLiked ? const Color(0xFFE0554A) : AppColors.textOnDarkMuted,
                            ),
                            SizedBox(width: compactLandscape ? 2 : 3),
                            Text(
                              '$likes',
                              style: TextStyle(
                                color: AppColors.textOnDarkMuted,
                                fontSize: compactLandscape ? 8.6 : 10,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}




enum _MineSection { published, favorites, notifications }

class _MinePanel extends StatefulWidget {
  const _MinePanel({
    required this.isLoggedIn,
    this.currentUserId,
    this.onScenarioLaunch,
    this.scenarioShareLinkBuilder,
    this.onOpenPublished,
    this.onOpenFavorites,
    this.onOpenNotifications,
    this.onLogout,
    this.onRefreshProfile,
  });

  final bool isLoggedIn;
  final String? currentUserId;
  final ScenarioLaunchCallback? onScenarioLaunch;
  final String Function(String scenarioId)? scenarioShareLinkBuilder;
  final VoidCallback? onOpenPublished;
  final VoidCallback? onOpenFavorites;
  final VoidCallback? onOpenNotifications;
  final VoidCallback? onLogout;
  final VoidCallback? onRefreshProfile;
  @override
  State<_MinePanel> createState() => _MinePanelState();
}

class _MinePanelState extends State<_MinePanel> {
  UserProfile? _profile;
  List<StoreItem> _publishedItems = const [];
  List<AppNotification> _notifications = const [];

  _MineSection? _expandedSection;

  bool _loading = false;
  String? _error;
  String? _removingItemId;

  bool _notificationsLoaded = false;
  bool _notificationsLoading = false;
  bool _markingAll = false;
  String? _notificationsError;

  List<StoreItem> _favoriteItems = const [];
  bool _favoritesLoaded = false;
  bool _favoritesLoading = false;
  String? _favoritesError;


  int get _unreadCount => _notificationsLoaded
      ? _notifications.where((item) => !item.isRead).length
      : (_profile?.unreadNotifications ?? 0);

  bool get _hasUnread => _unreadCount > 0;

  @override
  void initState() {
    super.initState();
    if (widget.isLoggedIn) _loadData();
  }

  @override
  void didUpdateWidget(covariant _MinePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isLoggedIn && !oldWidget.isLoggedIn) {
      _loadData();
    } else if (!widget.isLoggedIn && oldWidget.isLoggedIn) {
      setState(() {
        _profile = null;
        _publishedItems = const [];
        _notifications = const [];
        _notificationsLoaded = false;
        _favoriteItems = const [];
        _favoritesLoaded = false;
        _expandedSection = null;
        _error = null;
        _notificationsError = null;
        _favoritesError = null;
      });
    }
  }

  Future<void> _loadData() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });

    UserProfile? profile;
    List<StoreItem>? published;
    List<StoreItem>? favorites; // 👈 新增：定义收藏列表变量
    Object? profileError;
    Object? publishedError;

    try {
      profile = await ProfileApi.getUserProfile();
    } catch (e) {
      profileError = e;
    }

    try {
      published = await StoreApi.getMyPublishedScripts();
    } catch (e) {
      publishedError = e;
    }

    // 👈 新增：一开始就顺便加载收藏列表
    try {
      favorites = await StoreApi.getMyCollectedScenarios();
    } catch (e) {
      // 失败了就不管，稍后点开时还会重试
    }

    if (!mounted) return;
    setState(() {
      if (profile != null) _profile = profile;
      if (published != null) _publishedItems = published;
      // 👈 新增：如果拿到了收藏，就存进状态，并标记为已加载
      if (favorites != null) {
        _favoriteItems = favorites;
        _favoritesLoaded = true; 
      }
      
      _loading = false;
      if (profileError != null && publishedError != null) {
        _error = '个人信息加载失败';
      }
    });
  }

  Future<void> _refreshAll() async {
    await _loadData();
    if (_notificationsLoaded || _expandedSection == _MineSection.notifications) {
      await _loadNotifications();
    }
    if (_favoritesLoaded || _expandedSection == _MineSection.favorites) {
      await _loadFavorites();
    }
  }

  void _toggleSection(_MineSection section) {
    final willOpen = _expandedSection != section;
    setState(() {
      _expandedSection = willOpen ? section : null;
    });

    if (willOpen && section == _MineSection.notifications && !_notificationsLoaded) {
      _loadNotifications();
    }
    if (willOpen && section == _MineSection.favorites && !_favoritesLoaded) {
      _loadFavorites();
    }
  }

  Future<void> _loadFavorites() async {
    if (_favoritesLoading) return;
    setState(() {
      _favoritesLoading = true;
      _favoritesError = null;
    });

    try {
      final items = await StoreApi.getMyCollectedScenarios();
      if (!mounted) return;
      setState(() {
        _favoriteItems = items;
        _favoritesLoaded = true;
        _favoritesLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _favoritesLoading = false;
        _favoritesError = '收藏列表加载失败';
      });
    }
  }

  Future<void> _loadNotifications() async {
    if (_notificationsLoading) return;
    setState(() {
      _notificationsLoading = true;
      _notificationsError = null;
    });

    try {
      final page = await NotificationApi.getNotifications();
      if (!mounted) return;
      setState(() {
        _notifications = page.items;
        _notificationsLoaded = true;
        _notificationsLoading = false;
        if (_profile != null) {
          _profile = _profile!.copyWith(unreadNotifications: page.unreadCount);
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _notificationsLoading = false;
        _notificationsError = '通知加载失败';
      });
    }
  }

  Future<void> _markAllRead() async {
    if (_markingAll || !_hasUnread) return;
    setState(() => _markingAll = true);
    try {
      await NotificationApi.markAllRead();
      if (!mounted) return;
      setState(() {
        _notifications = _notifications
            .map((item) => item.copyWith(isRead: true))
            .toList();
        _markingAll = false;
        if (_profile != null) {
          _profile = _profile!.copyWith(unreadNotifications: 0);
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _markingAll = false);
      AppNotice.error(context, '全部已读失败');
    }
  }

  Future<void> _openNotificationItem(AppNotification item) async {
    var nextItem = item;
    if (!item.isRead) {
      try {
        await NotificationApi.markRead(item.id);
        if (!mounted) return;
        final index = _notifications.indexWhere((e) => e.id == item.id);
        if (index >= 0) {
          setState(() {
            final next = [..._notifications];
            next[index] = next[index].copyWith(isRead: true);
            _notifications = next;
            nextItem = next[index];
            if (_profile != null) {
              _profile = _profile!.copyWith(unreadNotifications: _unreadCount);
            }
          });
        }
      } catch (_) {
        // fail silently
      }
    }
    if (!mounted) return;
    _openNotificationTarget(nextItem);
  }

  Widget _publishedCoverFallback({double size = 50}) {
    return Container(
      width: size,
      height: size,
      color: Colors.white.withOpacity(0.055),
      alignment: Alignment.center,
      child: Icon(
        Icons.image_outlined,
        color: AppColors.textOnDarkMuted,
        size: 18,
      ),
    );
  }

  String _publishedStatusText(String? status) {
    switch (status) {
      case 'active':
        return '已发布';
      case 'pending':
        return '审核中';
      case 'offline':
        return '已下架';
      default:
        return '作品详情';
    }
  }

  void _openScenarioDetail(StoreItem item) {
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.black.withOpacity(0.6),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        return Center(
          child: DiscoverDetailWindow(
            id: item.id,
            title: item.title,
            imageUrl: item.coverUrl,
            userName: item.authorName,
            avatarUrl: item.avatarUrl,
            likes: item.likes,
            isLiked: item.isLiked,
            isLoggedIn: widget.isLoggedIn,
            currentUserId: widget.currentUserId ?? _profile?.userId,
            shareUrl: widget.scenarioShareLinkBuilder?.call(item.id),
            onLaunch: widget.onScenarioLaunch,
            onDeleted: (id) {
              if (!mounted) return;
              setState(() {
                _publishedItems = _publishedItems.where((e) => e.id != id).toList();
              });
            },
            onLikeChanged: (id, liked, likes) {
              final index = _publishedItems.indexWhere((e) => e.id == id);
              if (index == -1 || !mounted) return;
              setState(() {
                final next = [..._publishedItems];
                next[index] = next[index].copyWith(
                  isLiked: liked,
                  likes: likes,
                );
                _publishedItems = next;
              });
            },
          ),
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1).animate(
              CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
            ),
            child: child,
          ),
        );
      },
    );
  }

  Future<void> _deletePublishedItem(StoreItem item) async {
    // 防止重复点击
    if (_removingItemId == item.id) return; 

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF161616),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: const Text(
          '移除作品', 
          style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)
        ),
        content: const Text(
          '移除后，该作品将从发现页面下架，不会删掉你的本地世界。确定继续吗？',
          style: TextStyle(color: Colors.white70, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消', style: TextStyle(color: Colors.white54)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('移除', style: TextStyle(color: _drawerAccent, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    // 👈 弹窗确认后，立刻进入加载状态
    setState(() => _removingItemId = item.id);

    try {
      await StoreApi.deletePublishedScenario(item.id);
      if (!mounted) return;
      setState(() {
        _publishedItems = _publishedItems.where((e) => e.id != item.id).toList();
      });
      AppNotice.success(context, '已从发现页移除'); // 文案也顺便改成移除
    } catch (_) {
      if (!mounted) return;
      AppNotice.error(context, '移除失败');
    } finally {
      // 👈 无论成功还是失败，最后都清空加载状态
      if (mounted) {
        setState(() => _removingItemId = null);
      }
    }
  }

  Future<void> _unfavoriteItem(StoreItem item) async {
    final previous = _favoriteItems;
    setState(() {
      _favoriteItems = _favoriteItems.where((e) => e.id != item.id).toList();
    });
    try {
      await StoreApi.uncollectScenario(item.id);
    } catch (_) {
      if (!mounted) return;
      setState(() => _favoriteItems = previous);
      AppNotice.error(context, '取消收藏失败');
    }
  }

  void _openNotificationTarget(AppNotification item) {
    final templateId = item.templateId?.trim();
    if (templateId == null || templateId.isEmpty) {
      AppNotice.info(context, '这条通知没有关联作品，无法跳转');
      return;
    }

    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.black.withOpacity(0.6),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        return Center(
          child: DiscoverDetailWindow(
            id: templateId,
            title: item.templateTitle?.trim().isNotEmpty == true
                ? item.templateTitle!
                : '作品详情',
            imageUrl: item.coverUrl ?? '',
            userName: '',
            avatarUrl: '',
            likes: 0,
            isLoggedIn: widget.isLoggedIn,
            currentUserId: widget.currentUserId ?? _profile?.userId,
            shareUrl: widget.scenarioShareLinkBuilder?.call(templateId),
            onLaunch: widget.onScenarioLaunch,
            initialCommentId: item.locateCommentId,
          ),
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1).animate(
              CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
            ),
            child: child,
          ),
        );
      },
    );
  }

  String _formatTime(String value) {
    if (value.trim().isEmpty) return '';
    final parsed = DateTime.tryParse(value)?.toLocal();
    if (parsed == null) return value;
    final now = DateTime.now();
    final diff = now.difference(parsed);
    if (!diff.isNegative && diff.inMinutes < 1) return '刚刚';
    if (!diff.isNegative && diff.inHours < 1) return '${diff.inMinutes}分钟前';
    if (!diff.isNegative && diff.inDays < 1) return '${diff.inHours}小时前';
    if (!diff.isNegative && diff.inDays < 7) return '${diff.inDays}天前';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(parsed.month)}-${two(parsed.day)}';
  }

  String _actionText(AppNotification item) {
    final provided = item.raw['action_text'] ?? item.raw['message'];
    if (provided != null && provided.toString().trim().isNotEmpty) {
      return provided.toString();
    }
    switch (item.type.toLowerCase()) {
      case 'reply':
      case 'comment_reply':
      case 'reply_comment':
        return '回复了你的评论';
      case 'comment':
      case 'scenario_comment':
        return '评论了你的作品';
      case 'comment_like':
      case 'like_comment':
        return '赞了你的评论';
      case 'scenario_like':
      case 'like_scenario':
        return '赞了你的作品';
      default:
        return '与你互动';
    }
  }

  Widget _sectionAnimation({
    required _MineSection section,
    required Widget child,
  }) {
    final expanded = _expandedSection == section;
    return ClipRect(
      child: AnimatedSize(
        duration: const Duration(milliseconds: 230),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: expanded ? child : const SizedBox(width: double.infinity),
      ),
    );
  }

  Widget _buildPublishedInline() {
    if (_loading && _publishedItems.isEmpty) {
      return const _MineInlineLoading();
    }
    if (_publishedItems.isEmpty) {
      return const _MineInlineEmpty(text: '还没有发布作品');
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 2, 2, 8),
      child: Column(
        children: [
          for (int i = 0; i < _publishedItems.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: 58,
                color: Colors.white.withOpacity(0.045),
              ),
            _buildPublishedRow(_publishedItems[i]),
          ],
        ],
      ),
    );
  }

  Widget _buildPublishedRow(StoreItem item) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _openScenarioDetail(item),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: item.coverUrl.isNotEmpty
                    ? Image.network(
                        CdnUtil.resize(item.coverUrl, width: 120),
                        width: 48,
                        height: 48,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            _publishedCoverFallback(size: 48),
                      )
                    : _publishedCoverFallback(size: 48),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textOnDark,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text(
                          _publishedStatusText(item.status),
                          style: TextStyle(
                            color: AppColors.textOnDarkMuted,
                            fontSize: 10.5,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Icon(
                          LucideIcons.heart,
                          size: 11.5,
                          color: item.isLiked
                              ? const Color(0xFFE0554A)
                              : AppColors.textOnDarkMuted,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '${item.likes}',
                          style: TextStyle(
                            color: AppColors.textOnDarkMuted,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              // 将原本的 chevronRight 替换为了直接的删除按钮
              // 替换掉原本刺眼的红色 delete_outline_rounded
              // 👈 替换原本的 IconButton
              _removingItemId == item.id
                  ? const Padding(
                      padding: EdgeInsets.only(right: 10, left: 10),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _drawerAccent, // 绿色的加载圈，呼应整体风格
                        ),
                      ),
                    )
                  : IconButton(
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                      icon: Icon(
                        LucideIcons.trash2, // 或者你后来换成的 visibility_off_outlined
                        size: 16,
                        color: AppColors.textOnDarkMuted.withOpacity(0.7),
                      ),
                      onPressed: () => _deletePublishedItem(item),
                    ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFavoritesInline() {
    if (_favoritesLoading && _favoriteItems.isEmpty) {
      return const _MineInlineLoading();
    }
    if (_favoritesError != null && _favoriteItems.isEmpty) {
      return _MineInlineEmpty(text: _favoritesError!);
    }
    if (_favoriteItems.isEmpty) {
      return const _MineInlineEmpty(text: '还没有收藏的作品');
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 2, 2, 8),
      child: Column(
        children: [
          for (int i = 0; i < _favoriteItems.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: 58,
                color: Colors.white.withOpacity(0.045),
              ),
            _buildFavoriteRow(_favoriteItems[i]),
          ],
        ],
      ),
    );
  }

  Widget _buildFavoriteRow(StoreItem item) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _openScenarioDetail(item),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: item.coverUrl.isNotEmpty
                    ? Image.network(
                        CdnUtil.resize(item.coverUrl, width: 120),
                        width: 48,
                        height: 48,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            _publishedCoverFallback(size: 48),
                      )
                    : _publishedCoverFallback(size: 48),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textOnDark,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text(
                          item.authorName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.textOnDarkMuted,
                            fontSize: 10.5,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Icon(
                          LucideIcons.heart,
                          size: 11.5,
                          color: item.isLiked
                              ? const Color(0xFFE0554A)
                              : AppColors.textOnDarkMuted,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '${item.likes}',
                          style: TextStyle(
                            color: AppColors.textOnDarkMuted,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
             // 在 _buildFavoriteRow 方法中找到以下代码并替换：
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                  icon: const Icon(
                    Icons.star_rounded, // 替换为圆角星星图标
                    size: 19, // 星星图标在视觉上偏小，建议从 17 稍微调大到 19
                    color: Colors.amber, // 替换为琥珀黄色 (或者用 const Color(0xFFFFD700))
                  ),
                  onPressed: () => _unfavoriteItem(item),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNotificationsInline() {
    if (_notificationsLoading && !_notificationsLoaded) {
      return const _MineInlineLoading();
    }
    if (_notificationsError != null && !_notificationsLoaded) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(44, 4, 8, 12),
        child: GestureDetector(
          onTap: _loadNotifications,
          child: Text(
            '$_notificationsError，点击重试',
            style: TextStyle(
              color: AppColors.textOnDarkMuted,
              fontSize: 11.5,
            ),
          ),
        ),
      );
    }
    if (_notifications.isEmpty) {
      return const _MineInlineEmpty(text: '暂无新通知');
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 2, 8),
      child: Column(
        children: [
          if (_hasUnread)
            Padding(
              padding: const EdgeInsets.fromLTRB(44, 0, 4, 2),
              child: Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _markingAll ? null : _markAllRead,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    _markingAll ? '处理中…' : '全标已读',
                    style: const TextStyle(
                      color: _drawerAccent,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          for (int i = 0; i < _notifications.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: 52,
                color: Colors.white.withOpacity(0.045),
              ),
            _buildNotificationRow(_notifications[i]),
          ],
        ],
      ),
    );
  }

  Widget _buildNotificationRow(AppNotification item) {
    final avatarUrl = item.actor.avatarUrl;
    final coverUrl = item.coverUrl ?? '';
    return Material(
      color: item.isRead ? Colors.transparent : Colors.white.withOpacity(0.018),
      child: InkWell(
        onTap: () => _openNotificationItem(item),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  ClipOval(
                    child: SizedBox(
                      width: 38,
                      height: 38,
                      child: avatarUrl.isEmpty
                          ? _notificationAvatarFallback()
                          : Image.network(
                              CdnUtil.resize(avatarUrl, width: 100), 
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) =>
                                  _notificationAvatarFallback(),
                            ),
                    ),
                  ),
                  if (!item.isRead)
                    Positioned(
                      right: -1,
                      top: -1,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: Color(0xFFE0554A),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.actor.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textOnDark,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          _formatTime(item.createdAt),
                          style: TextStyle(
                            color: AppColors.textOnDarkMuted.withOpacity(0.7),
                            fontSize: 9.5,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _actionText(item),
                      style: TextStyle(
                        color: AppColors.textOnDarkMuted,
                        fontSize: 11,
                      ),
                    ),
                    if ((item.content ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        item.content!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textOnDark,
                          fontSize: 11.5,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (coverUrl.isNotEmpty && (item.templateId ?? '').isNotEmpty) ...[
                const SizedBox(width: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: Image.network(
                    CdnUtil.resize(coverUrl, width: 100),
                    width: 42,
                    height: 42,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      width: 42,
                      height: 42,
                      color: Colors.white.withOpacity(0.05),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _notificationAvatarFallback() {
    return Container(
      color: Colors.white.withOpacity(0.055),
      alignment: Alignment.center,
      child: Icon(
        Icons.person_rounded,
        size: 18,
        color: AppColors.textOnDarkMuted,
      ),
    );
  }



  Future<void> _openRedeem() async {
    final success = await MineDialogs.redeem(context);
    if (!mounted || !success) return;

    // 顶部白色轻提示，替代原来的底部黑色 SnackBar。
    AppNotice.success(context, '兑换成功');

    await _loadData();

    // 刷新个人资料，确保兑换后的余额/积分立即更新。
    widget.onRefreshProfile?.call();
  }

  Future<void> _openFeedback() async {
    final success = await MineDialogs.feedback(context);
    if (!mounted || !success) return;
    AppNotice.success(context, '反馈已提交');
  }

  Future<void> _logout() async {
    final confirmed = await MineDialogs.confirmLogout(context);
    if (!mounted || !confirmed) return;
    widget.onLogout?.call();
  }

  Widget _buildPrimarySection() {
    return Column(
      children: [
        _MineListItem(
          icon: Icons.public_rounded, // 替换为圆润的地球/网络图标
          iconColor: const Color(0xFF64D2FF), // 保持清爽通透的冰蓝色
          title: '发布的世界',
          trailingText: _loading && _publishedItems.isEmpty
              ? '…'
              : _publishedItems.length.toString(),
          expanded: _expandedSection == _MineSection.published,
          onTap: () => _toggleSection(_MineSection.published),
        ),
        _sectionAnimation(
          section: _MineSection.published,
          child: _buildPublishedInline(),
        ),
        const SizedBox(height: 4),
        // 在 _buildPrimarySection 方法中找到对应代码并替换：
        _MineListItem(
          icon: Icons.star_rounded,// 从 LucideIcons.bookmark 改为 star
          iconColor: Colors.amber,
          title: '收藏的世界',
          trailingText: _loading && _favoriteItems.isEmpty
              ? '…'
              : _favoriteItems.length.toString(),
          expanded: _expandedSection == _MineSection.favorites,
          onTap: () => _toggleSection(_MineSection.favorites),
        ),
        _sectionAnimation(
          section: _MineSection.favorites,
          child: _buildFavoritesInline(),
        ),
        const SizedBox(height: 4),
        _MineListItem(
          icon: Icons.notifications_rounded, // 换成实心小铃铛
          iconColor: const Color(0xFFB388FF), // 柔和的淡紫色 (如果你想用全局绿，可以写 _drawerAccent)
          title: '消息通知',
          badgeCount: _unreadCount,
          expanded: _expandedSection == _MineSection.notifications,
          onTap: () => _toggleSection(_MineSection.notifications),
        ),
        _sectionAnimation(
          section: _MineSection.notifications,
          child: _buildNotificationsInline(),
        ),
      ],
    );
  }

  Widget _buildBottomTools() {
    Widget pair(_MineQuickAction left, _MineQuickAction right) {
      return Row(
        children: [
          Expanded(child: left),
          const SizedBox(width: 8),
          Expanded(child: right),
        ],
      );
    }

    return Column(
      children: [
        pair(
          _MineQuickAction(
            icon: LucideIcons.megaphone,
            title: '公告',
            onTap: () => MineDialogs.announcements(context),
          ),
          _MineQuickAction(
            icon: LucideIcons.ticketCheck,
            title: '兑换码',
            onTap: _openRedeem,
          ),
        ),
        const SizedBox(height: 8),
        pair(
          _MineQuickAction(
            icon: LucideIcons.braces,
            title: 'API 设置',
            onTap: () => MineDialogs.apiSettingsPending(context),
          ),
          _MineQuickAction(
            icon: LucideIcons.circleHelp,
            title: '帮助反馈',
            onTap: _openFeedback,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isLoggedIn) {
      return Center(
        child: Text(
          '请先登录',
          style: TextStyle(
            color: AppColors.textOnDarkMuted,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refreshAll,
            color: _drawerAccent,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              children: [
                if (_loading && _profile == null && _publishedItems.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: LinearProgressIndicator(
                      minHeight: 1.5,
                      color: _drawerAccent,
                      backgroundColor: Colors.transparent,
                    ),
                  ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: GestureDetector(
                      onTap: _loadData,
                      child: Text(
                        '$_error，点击重试',
                        style: TextStyle(
                          color: AppColors.textOnDarkMuted,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ),

                _buildPrimarySection(),

              ],
            ),
          ),
        ),

        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
          child: _buildBottomTools(),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
          child: _MineLogoutButton(onTap: _logout),
        ),
      ],
    );
  }

}

class _MineInlineLoading extends StatelessWidget {
  const _MineInlineLoading();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(44, 10, 8, 14),
      child: Align(
        alignment: Alignment.centerLeft,
        child: SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(
            strokeWidth: 1.6,
            color: AppColors.textOnDarkMuted,
          ),
        ),
      ),
    );
  }
}

class _MineInlineEmpty extends StatelessWidget {
  const _MineInlineEmpty({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(44, 8, 8, 14),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          style: TextStyle(
            color: AppColors.textOnDarkMuted,
            fontSize: 11.5,
          ),
        ),
      ),
    );
  }
}

class _MineListItem extends StatelessWidget {
  const _MineListItem({
    required this.icon,
    required this.title,
    this.iconColor,
    this.trailingText,
    this.badgeCount = 0,
    this.expanded = false,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final Color? iconColor;
  final String? trailingText;
  final int badgeCount;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final compactLandscape = _drawerCompactLandscape(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: EdgeInsets.symmetric(
            horizontal: compactLandscape ? 6 : 8,
            vertical: compactLandscape ? 8 : 13,
          ),
          color: expanded ? Colors.white.withOpacity(0.025) : Colors.transparent,
          child: Row(
            children: [
              Icon(
                icon,
                size: compactLandscape ? 16 : 18,
                color: iconColor ?? AppColors.textOnDarkMuted,
              ),
              SizedBox(width: compactLandscape ? 8 : 12),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: AppColors.textOnDark,
                    fontSize: compactLandscape ? 12 : 13.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              if (trailingText != null)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    trailingText!,
                    style: TextStyle(
                      color: AppColors.textOnDarkMuted,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              if (badgeCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  margin: const EdgeInsets.only(right: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE0554A),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    badgeCount > 99 ? '99+' : '$badgeCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      height: 1.1,
                    ),
                  ),
                ),
              AnimatedRotation(
                turns: expanded ? 0.25 : 0,
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                child: Icon(
                  LucideIcons.chevronRight,
                  size: 16,
                  color: AppColors.textOnDarkMuted.withOpacity(0.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}


class _MineQuickAction extends StatelessWidget {
  const _MineQuickAction({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.highlighted = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool highlighted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final compactLandscape = _drawerCompactLandscape(context);
    return Material(
      color: Colors.white.withOpacity(0.018),
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: compactLandscape ? 38 : 48,
          padding: EdgeInsets.symmetric(horizontal: compactLandscape ? 7 : 10),
          decoration: BoxDecoration(
            border: Border.all(
              color: highlighted
                  ? _drawerAccent.withOpacity(0.20)
                  : Colors.white.withOpacity(0.055),
            ),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: compactLandscape ? 14 : 16,
                color: highlighted
                    ? _drawerAccent
                    : AppColors.textOnDarkMuted,
              ),
              SizedBox(width: compactLandscape ? 6 : 8),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textOnDark,
                        fontSize: compactLandscape ? 10.5 : 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: TextStyle(
                          color: highlighted
                              ? _drawerAccent
                              : AppColors.textOnDarkMuted,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MineLogoutButton extends StatelessWidget {
  const _MineLogoutButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final compactLandscape = _drawerCompactLandscape(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: SizedBox(
          height: compactLandscape ? 34 : 42,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                LucideIcons.logOut,
                size: compactLandscape ? 13.5 : 15,
                color: const Color(0xFFE7685E).withOpacity(0.86),
              ),
              SizedBox(width: compactLandscape ? 5 : 7),
              Text(
                '退出登录',
                style: TextStyle(
                  color: const Color(0xFFE7685E).withOpacity(0.90),
                  fontSize: compactLandscape ? 10.8 : 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WorldItem extends StatelessWidget {
  const _WorldItem({
    required this.game,
    required this.selected,
    required this.onTap,
    required this.onDetailTap,
  });

  final GameData game;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onDetailTap;

  @override
  Widget build(BuildContext context) {
    final compactLandscape = _drawerCompactLandscape(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            vertical: compactLandscape ? 2 : 4,
            horizontal: 2,
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: Image.network(
                  CdnUtil.resize(game.imageUrl, width: 150), 
                  width: compactLandscape ? 42 : 52,
                  height: compactLandscape ? 42 : 52,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    width: compactLandscape ? 42 : 52,
                    height: compactLandscape ? 42 : 52,
                    color: Colors.white.withOpacity(0.06),
                    child: Icon(
                      Icons.image_outlined,
                      size: compactLandscape ? 17 : 20,
                      color: AppColors.textOnDarkMuted,
                    ),
                  ),
                ),
              ),
              SizedBox(width: compactLandscape ? 4 : 5),
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: double.infinity,
                  padding: EdgeInsets.symmetric(
                    horizontal: compactLandscape ? 7 : 10,
                    vertical: compactLandscape ? 4 : 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.transparent,
                    border: Border.all(
                      color: selected ? Colors.white.withOpacity(0.35) : Colors.transparent,
                      width: 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              game.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.textOnDark,
                                fontSize: compactLandscape ? 12.5 : 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            SizedBox(height: compactLandscape ? 2 : 3),
                            Text(
                              game.category,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.textOnDarkMuted,
                                fontSize: compactLandscape ? 10 : 11.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      GestureDetector(
                        onTap: onDetailTap,
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          padding: const EdgeInsets.only(left: 10, right: 4, top: 4, bottom: 4),
                          child: Icon(
                            LucideIcons.moreHorizontal,
                            size: compactLandscape ? 14 : 16,
                            color: AppColors.textOnDarkMuted.withOpacity(0.6),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}


class _DiscoverGenderBadge extends StatelessWidget {
  const _DiscoverGenderBadge({required this.gender});

  final String gender;

  @override
  Widget build(BuildContext context) {
    final isFemale = gender == '女';
    final compactLandscape = _drawerCompactLandscape(context);
    final accent = isFemale
        ? const Color(0xFFF28DB5)
        : const Color(0xFF72AFFF);

    return Container(
      width: compactLandscape ? 19 : 23,
      height: compactLandscape ? 19 : 23,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.56),
        shape: BoxShape.circle,
        border: Border.all(color: accent.withOpacity(0.50)),
      ),
      child: Icon(
        isFemale ? Icons.female_rounded : Icons.male_rounded,
        size: compactLandscape ? 12 : 14,
        color: accent,
      ),
    );
  }
}
class _BottomActionButton extends StatelessWidget {
  const _BottomActionButton({
    super.key, // <--- 补充这一行
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final compactLandscape = _drawerCompactLandscape(context);
    return Material(
      color: _drawerAccent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: compactLandscape ? 40 : 52,
          alignment: Alignment.center,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: compactLandscape ? 15.5 : 18,
                color: const Color.fromARGB(255, 6, 6, 6),
              ),
              SizedBox(width: compactLandscape ? 6 : 8),
              Text(
                label,
                style: TextStyle(
                  color: const Color.fromARGB(255, 12, 12, 12),
                  fontSize: compactLandscape ? 12.5 : 14,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 首页右侧主区域共享的深邃微光背景，避免未选剧本时右侧呈现死黑一片。
class _HomeRightBackdrop extends StatelessWidget {
  const _HomeRightBackdrop({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF131715),
                Color(0xFF0D100E),
                Color(0xFF090B0A),
              ],
            ),
          ),
        ),
        Positioned(
          top: -120,
          right: -90,
          child: IgnorePointer(
            child: Container(
              width: 360,
              height: 360,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    _drawerAccent.withOpacity(0.085),
                    _drawerAccent.withOpacity(0.0),
                  ],
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// 首页分栏模式下右侧全屏展示的「发现」剧本广场。
class DiscoverRightPane extends StatefulWidget {
  const DiscoverRightPane({
    super.key,
    required this.controller,
    required this.isLoggedIn,
    this.currentUserId,
    this.onScenarioLaunch,
    this.scenarioShareLinkBuilder,
  });

  final DiscoverFeedController controller;
  final bool isLoggedIn;
  final String? currentUserId;
  final ScenarioLaunchCallback? onScenarioLaunch;
  final String Function(String scenarioId)? scenarioShareLinkBuilder;

  @override
  State<DiscoverRightPane> createState() => _DiscoverRightPaneState();
}

class _DiscoverRightPaneState extends State<DiscoverRightPane> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.controller.ensureLoaded());
  }

  @override
  void didUpdateWidget(covariant DiscoverRightPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      unawaited(widget.controller.ensureLoaded());
    }
  }

  String _filterLabel(DiscoverGenderFilter filter) {
    switch (filter) {
      case DiscoverGenderFilter.all:
        return '全部';
      case DiscoverGenderFilter.male:
        return '男主';
      case DiscoverGenderFilter.female:
        return '女主';
    }
  }

  IconData? _filterIcon(DiscoverGenderFilter filter) {
    switch (filter) {
      case DiscoverGenderFilter.all:
        return null;
      case DiscoverGenderFilter.male:
        return Icons.male_rounded;
      case DiscoverGenderFilter.female:
        return Icons.female_rounded;
    }
  }

  Color _filterAccent(DiscoverGenderFilter filter) {
    switch (filter) {
      case DiscoverGenderFilter.all:
        return _drawerAccent;
      case DiscoverGenderFilter.male:
        return const Color(0xFF72AFFF);
      case DiscoverGenderFilter.female:
        return const Color(0xFFF28DB5);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _HomeRightBackdrop(
      child: SafeArea(
        left: false,
        child: ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final filtered = widget.controller.filteredItems;
            final searchQuery = widget.controller.searchText.trim();
            final genderFilter = widget.controller.genderFilter;
            final hasFilter =
                genderFilter != DiscoverGenderFilter.all || searchQuery.isNotEmpty;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 10,
                          runSpacing: 6,
                          children: [
                            const Text(
                              '发现世界',
                              style: TextStyle(
                                color: AppColors.textOnDark,
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.4,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: _filterAccent(genderFilter).withOpacity(0.14),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: _filterAccent(genderFilter).withOpacity(0.35),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (_filterIcon(genderFilter) != null) ...[
                                    Icon(
                                      _filterIcon(genderFilter),
                                      size: 13,
                                      color: _filterAccent(genderFilter),
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  Text(
                                    _filterLabel(genderFilter),
                                    style: TextStyle(
                                      color: _filterAccent(genderFilter),
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (searchQuery.isNotEmpty)
                              GestureDetector(
                                onTap: widget.controller.clearSearch,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withOpacity(0.06),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: Colors.white.withOpacity(0.12),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        '搜索：$searchQuery',
                                        style: const TextStyle(
                                          color: AppColors.textOnDark,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      Icon(
                                        LucideIcons.x,
                                        size: 12,
                                        color: AppColors.textOnDarkMuted,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (!widget.controller.loading && !widget.controller.failed)
                        Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: Text(
                            '共 ${filtered.length} 个剧本',
                            style: TextStyle(
                              color: AppColors.textOnDarkMuted,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      _DiscoverIconButton(
                        icon: LucideIcons.refreshCw,
                        onTap: widget.controller.load,
                      ),
                    ],
                  ),
                ),
                Divider(
                  height: 1,
                  color: Colors.white.withOpacity(0.06),
                ),
                Expanded(
                  child: _buildBody(filtered, hasFilter),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildBody(List<StoreItem> filtered, bool hasFilter) {
    if (widget.controller.loading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: _drawerAccent,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '正在加载发现剧本…',
              style: TextStyle(
                color: AppColors.textOnDarkMuted,
                fontSize: 13,
              ),
            ),
          ],
        ),
      );
    }

    if (widget.controller.failed) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              LucideIcons.wifiOff,
              size: 28,
              color: AppColors.textOnDarkMuted,
            ),
            const SizedBox(height: 12),
            Text(
              '加载失败，请重试',
              style: TextStyle(
                color: AppColors.textOnDarkMuted,
                fontSize: 13.5,
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: widget.controller.load,
              icon: const Icon(LucideIcons.refreshCw, size: 14),
              label: const Text('重新加载'),
              style: OutlinedButton.styleFrom(
                foregroundColor: _drawerAccent,
                side: BorderSide(color: _drawerAccent.withOpacity(0.45)),
              ),
            ),
          ],
        ),
      );
    }

    if (filtered.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              LucideIcons.compass,
              size: 32,
              color: Colors.white.withOpacity(0.25),
            ),
            const SizedBox(height: 12),
            Text(
              widget.controller.items.isEmpty
                  ? '暂时还没有公开剧本'
                  : '没有符合筛选条件的剧本',
              style: TextStyle(
                color: AppColors.textOnDarkMuted,
                fontSize: 13.5,
              ),
            ),
            if (hasFilter) ...[
              const SizedBox(height: 14),
              OutlinedButton(
                onPressed: widget.controller.resetFilters,
                style: OutlinedButton.styleFrom(
                  foregroundColor: _drawerAccent,
                  side: BorderSide(color: _drawerAccent.withOpacity(0.45)),
                ),
                child: const Text('重置筛选'),
              ),
            ],
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final crossAxisCount = width >= 1120
            ? 5
            : (width >= 820 ? 4 : (width >= 520 ? 3 : 2));

        return RefreshIndicator(
          onRefresh: widget.controller.load,
          color: _drawerAccent,
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              mainAxisSpacing: 16,
              crossAxisSpacing: 16,
              childAspectRatio: 0.72,
            ),
            itemCount: filtered.length,
            itemBuilder: (context, index) {
              final item = filtered[index];
              return _DiscoverItem(
                id: item.id,
                imageUrl: item.coverUrl,
                title: item.title,
                likes: item.likes,
                isLiked: item.isLiked,
                avatarUrl: item.avatarUrl,
                userName: item.authorName,
                gender: widget.controller.genderOf(item),
                isLoggedIn: widget.isLoggedIn,
                currentUserId: widget.currentUserId,
                onScenarioLaunch: widget.onScenarioLaunch,
                shareUrl: widget.scenarioShareLinkBuilder?.call(item.id),
                onDeleted: widget.controller.removeItem,
                onLikeChanged: widget.controller.updateItemLike,
              );
            },
          ),
        );
      },
    );
  }
}

/// 首页分栏模式下右侧展示的「我的世界」大屏面板，避免有剧本但未进入时右侧黑屏。
class WorldsRightPane extends StatelessWidget {
  const WorldsRightPane({
    super.key,
    required this.games,
    required this.selectedGameIndex,
    required this.onGameSelected,
    required this.onCreateWorld,
    required this.onGoDiscover,
    this.onEditWorld,
  });

  final List<GameData> games;
  final int selectedGameIndex;
  final ValueChanged<int> onGameSelected;
  final VoidCallback onCreateWorld;
  final VoidCallback onGoDiscover;
  final ValueChanged<int>? onEditWorld;

  @override
  Widget build(BuildContext context) {
    return _HomeRightBackdrop(
      child: SafeArea(
        left: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 14),
              child: Row(
                children: [
                  Expanded(
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 10,
                      runSpacing: 6,
                      children: [
                        const Text(
                          '我的世界',
                          style: TextStyle(
                            color: AppColors.textOnDark,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                          ),
                        ),
                        Text(
                          '共 ${games.length} 个世界',
                          style: TextStyle(
                            color: AppColors.textOnDarkMuted,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: onGoDiscover,
                    icon: const Icon(LucideIcons.compass, size: 14),
                    label: const Text('去发现'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textOnDark,
                      side: BorderSide(color: Colors.white.withOpacity(0.14)),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    onPressed: onCreateWorld,
                    icon: const Icon(LucideIcons.wandSparkles, size: 15),
                    label: const Text('创建世界'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _drawerAccent,
                      foregroundColor: const Color(0xFF0A0D0A),
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      textStyle: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
            Divider(
              height: 1,
              color: Colors.white.withOpacity(0.06),
            ),
            Expanded(
              child: games.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.sparkles,
                              size: 34,
                              color: _drawerAccent.withOpacity(0.75),
                            ),
                            const SizedBox(height: 14),
                            const Text(
                              '还没有创建或加入的世界',
                              style: TextStyle(
                                color: AppColors.textOnDark,
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '你可以先去「发现」浏览公开剧本，或直接创建一个属于自己的新世界。',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: AppColors.textOnDarkMuted,
                                fontSize: 13,
                                height: 1.5,
                              ),
                            ),
                            const SizedBox(height: 20),
                            Wrap(
                              spacing: 12,
                              runSpacing: 10,
                              alignment: WrapAlignment.center,
                              children: [
                                ElevatedButton.icon(
                                  onPressed: onGoDiscover,
                                  icon: const Icon(LucideIcons.compass, size: 15),
                                  label: const Text('浏览发现剧本'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: _drawerAccent,
                                    foregroundColor: const Color(0xFF0A0D0A),
                                    elevation: 0,
                                  ),
                                ),
                                OutlinedButton.icon(
                                  onPressed: onCreateWorld,
                                  icon: const Icon(LucideIcons.wandSparkles, size: 15),
                                  label: const Text('创建世界'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.textOnDark,
                                    side: BorderSide(
                                      color: Colors.white.withOpacity(0.18),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final width = constraints.maxWidth;
                        final crossAxisCount = width >= 1040
                            ? 4
                            : (width >= 720 ? 3 : 2);

                        return GridView.builder(
                          padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
                          physics: const BouncingScrollPhysics(),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: crossAxisCount,
                            mainAxisSpacing: 16,
                            crossAxisSpacing: 16,
                            childAspectRatio: 0.78,
                          ),
                          itemCount: games.length,
                          itemBuilder: (context, index) {
                            final game = games[index];
                            final selected = selectedGameIndex == index;
                            return _WorldShowcaseCard(
                              game: game,
                              selected: selected,
                              onTap: () => onGameSelected(index),
                              onEditTap: onEditWorld == null
                                  ? null
                                  : () => onEditWorld!(index),
                            );
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WorldShowcaseCard extends StatelessWidget {
  const _WorldShowcaseCard({
    required this.game,
    required this.selected,
    required this.onTap,
    this.onEditTap,
  });

  final GameData game;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onEditTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.03),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? _drawerAccent.withOpacity(0.65)
                  : Colors.white.withOpacity(0.08),
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(11),
                      ),
                      child: Image.network(
                        CdnUtil.resize(game.imageUrl, width: 420),
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          color: Colors.white.withOpacity(0.05),
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.image_outlined,
                            size: 28,
                            color: AppColors.textOnDarkMuted,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 10,
                      top: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.58),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.14),
                          ),
                        ),
                        child: Text(
                          game.category.isEmpty ? game.mode : game.category,
                          style: const TextStyle(
                            color: AppColors.textOnDark,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    if (onEditTap != null)
                      Positioned(
                        right: 8,
                        top: 8,
                        child: Material(
                          color: Colors.black.withOpacity(0.55),
                          shape: const CircleBorder(),
                          child: InkWell(
                            onTap: onEditTap,
                            customBorder: const CircleBorder(),
                            child: const Padding(
                              padding: EdgeInsets.all(7),
                              child: Icon(
                                LucideIcons.moreHorizontal,
                                size: 15,
                                color: AppColors.textOnDark,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      game.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textOnDark,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      height: 32,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _drawerAccent.withOpacity(0.14),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: _drawerAccent.withOpacity(0.35),
                        ),
                      ),
                      child: const Text(
                        '进入世界',
                        style: TextStyle(
                          color: _drawerAccent,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}