part of '../novel_sheets.dart';

// Keep storefront staff independent of the optional background crowd.
const _showPedestrians = bool.fromEnvironment('YORAN_PEDESTRIANS');

bool _isLocalLandmark(JsonMap object) =>
    object['category'] == 'landmark' && object['interactive'] == true &&
    _sceneString(object['id']).isNotEmpty && _sceneString(object['name']).isNotEmpty;

class _SceneGroundLoot {
  const _SceneGroundLoot({required this.node, required this.position});

  final JsonMap node;
  final Offset position;
}

// 交互必须发生在角色真正贴近物体时，避免隔着一大段距离就出现“可以检测”。
// 物品尺寸通常约为 1 格，因此 0.75 格已经足够靠近，同时保留一点操作余量。
const double _sceneObjectInteractionDefaultRadius = .75;
const double _sceneObjectInteractionMaxRadius = .9;

/// 开发者开关：是否在探索场景里显示 NPC（路人游走 + 固定商人）。
/// 在「开发者测试 → 场景 NPC」里打开，仅当前会话有效，不写存档。
final ValueNotifier<bool> novelDevNpcPreviewEnabled = ValueNotifier<bool>(false);

/// Visual preview of existing NPC sprites only; never changes story state or generates media.
final ValueNotifier<String?> novelDevCharacterPosePreview = ValueNotifier<String?>(null);

/// 场景 NPC：先复用主角的立绘与走路动画。
/// - fixed = true：重要商人，固定在可移动区域最上沿，只做呼吸待机；
/// - fixed = false：路人，在可移动区域中部随机游走。
class _SceneNpc {
  _SceneNpc({
    required this.id,
    required this.name,
    required this.fixed,
    required this.position,
    this.facing = 'S',
    this.actor,
  });

  JsonMap? actor;
  dynamic image;
  bool isAvatar = false;
  String loadedPortraitUrl = '';
  String pose = 'stand';
  String poseUrl = '';
  dynamic poseImage;
  String previousPose = 'stand';
  dynamic previousPoseImage;
  double poseTransition = 1;
  bool departing = false;
  double departureOpacity = 1;
  bool fadingAtExit = false;
  int poseLoadVersion = 0;

  final String id;
  final String name;
  final bool fixed;
  Offset position;
  String facing;
  String? dialogueLook;
  bool isSpeaking = false;
  Offset? target;
  final stageControl = StageControl();
  StageMovement? stageMovement;
  String motionKey = '';
  Offset? trackedPlayer;
  double trackDelay = 0;
  int routeRetries = 0;
  double guideWait = 0;
  double routePace = 1;
  NovelReplyCue? queuedReply;
  int replyIndex = -1;
  int? replyStamp;
  bool followingPath = false;
  final followPace = NovelFollowPace();
  _SceneNpc? followLeader;
  int followSlot = 0;
  final List<Offset> motionPath = <Offset>[];
  // 路人专用：dir 为横穿方向（+1 向右 / -1 向左），pauseAtX 为路上随机停步点。
  double dir = 1.0;
  double? pauseAtX;
  double pauseLeft = 0.0;
  double walkPhase = 0.0;
  double walkStrength = 0.0;
  double idlePhase = 0.0;

  // 气泡对白：line 为当前正在说的话；nextSpeakIn 是距离下一次开口的秒数。
  String? line;
  double lineAge = 0.0;
  double lineLeft = 0.0;
  double nextSpeakIn = 2.0 + math.Random().nextDouble() * 5.0;
}

/// NPC 对白提供函数（预留接入点）。
/// 现在返回写死的台词；以后接真实数据时，只需要把
/// [novelNpcLineProvider] 换成你自己的函数：
///   - npcId / npcName：NPC 标识与名字（如 merchant_0 / 药店老板）；
///   - isMerchant：true 为固定商人，false 为游走路人；
///   - sceneId：当前场景 id（可按场景给不同台词）。
/// 返回 null 表示这次不说话。
typedef NovelNpcLineProvider = String? Function({
  required String npcId,
  required String npcName,
  required bool isMerchant,
  required String sceneId,
});

NovelNpcLineProvider novelNpcLineProvider = _defaultNpcLineProvider;

String? _defaultNpcLineProvider({
  required String npcId,
  required String npcName,
  required bool isMerchant,
  required String sceneId,
}) {
  const byNpc = <String, List<String>>{
    'merchant_0': <String>[
      '走过路过，千万不要错过！',
      '回气丹新到货，童叟无欺~',
      '受伤了？来我这儿瞧瞧！',
    ],
    'merchant_1': <String>[
      '新式战袍，量身定做！',
      '这料子可是魔兽皮缝的，结实！',
      '客官，试试这件？',
    ],
    'merchant_2': <String>[
      '接任务啦——报酬丰厚！',
      '黑岩城那边又挂新悬赏了。',
      '想赚灵石？来看看榜单！',
    ],
  };
  const gossip = <String>[
    '听说前两天，萧家后院闹出了动静……',
    '你听说了吗？云岚宗要来人了。',
    '最近坊市的药价又涨了。',
    '唉，今天的生意真难做。',
    '那边新开的铺子，据说不错。',
    '昨晚城外好像有魔兽在嚎……',
    '别挡路啊，我赶着去坊市呢。',
    '听说有人在山脉里捡到了宝贝。',
  ];
  final pool = isMerchant ? (byNpc[npcId] ?? const <String>['欢迎光临！']) : gossip;
  return pool[math.Random().nextInt(pool.length)];
}

class NovelSceneDeveloperControls {
  final _canvas = GlobalKey<_SceneAssetCanvasState>();

  bool get canInspect => _canvas.currentState?._canInspect ?? false;
  bool get canToggleView => _canvas.currentState?._canToggleView ?? false;
  bool get overview => _canvas.currentState?._overview ?? false;

  Future<void> toggleView() async => _canvas.currentState?._toggleView();
  Future<void> openConsole() async {
    await _canvas.currentState?._openConsole();
  }
}

/// 正式自由探索页：
/// - 直接读取 Controller 中由后端生成并登记到 scene-map 的当前场景；
/// - 使用后端生成的 1 张 1536x864 完整横版场景图；
/// - Flutter 以放大的跟随相机显示舞台，不会一次把整张地图缩到屏幕里；
/// - 主角移动时由死区、速度前瞻与双轴阻尼共同驱动平滑相机；
/// - 移动端虚拟摇杆 + 桌面 WASD/方向键连续移动，碰撞行为对齐 HTML；
/// - 主角优先使用当前会话已有 portrait_url，不在本页重复生成角色。
class NovelExplorationPage extends StatefulWidget {
  final NovelSceneDeveloperControls? developerControls;

  const NovelExplorationPage({
    this.developerControls,
    super.key,
    required this.backend,
    this.controller,
    this.sessionId,
    this.replay,
    this.stageScreen,
    this.dialogueCamera = true,
    this.initialSceneName = '斗破苍穹 乌坦城萧家坊市',
    this.onEntityTap,
    this.onCharacterTap,
    this.loadRegions,
    this.keepMapVisible = false,
    this.worldPaused = false,
    this.stage,
    this.sceneCharacters = const <JsonMap>[],
    this.showWeather = true,
    this.weatherOverride,
    this.nativeWeatherEnabled=true,
    this.onNativeWeatherChanged,
    this.onSceneLoadedChanged,
    this.onStreetInset,
    this.asLayer = false, // 👈 优雅的核心：是否作为图层嵌入
    this.canExitStory = false,
    this.onExitStoryTriggered,
    this.joystickIntent,
    this.joystickActive,
    this.timePeriod,
    this.speechEnabled = true,
    this.keyboardMovementEnabled = true,
    this.textInputFocusNode,
    this.nearbySpeech = false,
    this.movementEnabled = true,
  });

  final NovelBackend backend;
  final NovelGameController? controller;
  final String? sessionId;
  final StageScreen? stageScreen;
  final bool dialogueCamera;
  final String initialSceneName;
  final ({JsonMap package, NovelCharacter? player, ValueChanged<JsonMap> snapshot})? replay;
  final ValueChanged<JsonMap>? onEntityTap;
  final ValueChanged<JsonMap>? onCharacterTap;
  final Future<JsonMap> Function(String)? loadRegions;
  final bool keepMapVisible;
  final bool worldPaused;
  final NovelStagePlan? stage;
  final List<JsonMap> sceneCharacters;
  final bool showWeather;
  final NovelWeatherEffect? weatherOverride;
  final bool nativeWeatherEnabled;
  final ValueChanged<bool>? onNativeWeatherChanged;
  final ValueChanged<bool>? onSceneLoadedChanged;
  final ValueChanged<double>? onStreetInset;
  final bool asLayer;
  final bool canExitStory;
  final VoidCallback? onExitStoryTriggered;
  final ValueNotifier<Offset>? joystickIntent;
  final ValueNotifier<bool>? joystickActive;
  final NovelTimePeriod? timePeriod;
  final bool speechEnabled;
  final bool keyboardMovementEnabled;
  final FocusNode? textInputFocusNode;
  final bool nearbySpeech;
  final bool movementEnabled;

  @override
  State<NovelExplorationPage> createState() => _NovelExplorationPageState();
}

class _NovelExplorationPageState extends State<NovelExplorationPage> {
  bool _nativeWeatherActive=false;
  late final TextEditingController _nameController;
  JsonMap? _assetPackage;
  _LoadedSceneImages? _images;
  bool _loading = false;
  String? _error;
  String _statusText = '';
  String? _activeTaskId;
  int _generationSerial = 0;
  bool _showFootprints = false;
  bool _controllerSyncScheduled = false;
  bool _groundLootSyncScheduled = false;
  bool _sceneActionRunning = false;
  final Map<String, _SceneGroundLoot> _groundLoot = <String, _SceneGroundLoot>{};
  final Set<String> _locallyPickedIds = <String>{};
  final List<NovelHudEvent> _pickupNotices = [];
  final List<Timer> _pickupNoticeTimers = <Timer>[];
  int _pickupNoticeSerial = 0;
  String _loadedSceneId = '';
  String _loadedSceneIdentity = '';
  String _loadingSceneIdentity = '';
  String _pendingSceneId = '';
  Future<void> _retryScene() async {
    final controller=widget.controller;
    if(controller==null)return;
    setState((){ _loading=true; _error=null; _statusText='正在重新载入场景…'; });
    try {
      await controller.refreshSceneExplorationState(forceMap:true);
    } catch (_) {
      // The current map can still have a usable local copy.
    }
    if (!mounted || controller != widget.controller) return;
    _openingError = null;
    await _syncAuthoritativeScene(retry: true);
  }
  // 独立跟踪"当前立绘已加载的 URL"：立绘经常比场景资源晚就绪（后端异步生成），
  // 如果只靠 _loadedSceneIdentity 判断要不要重载，场景一旦加载完成就会永久
  // 跳过后续的立绘更新，玩家角色就会一直停留在占位符（小人）状态。
  String _loadedPlayerUrl = '';
  bool _playerPortraitSyncing = false;
  bool? _lastReportedHasScene;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialSceneName);
    widget.controller?.addListener(_handleControllerChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final controller = widget.controller;
      if (widget.replay case final replay?) {
        unawaited(_loadPackage(replay.package, _sceneString(replay.package['scene_id']), 'replay'));
        return;
      }
      if (controller == null) return;
      unawaited(controller.refreshSceneExplorationState(forceMap: true));
      _syncAuthoritativeScene();
    });
  }

  @override
  void didUpdateWidget(covariant NovelExplorationPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_handleControllerChanged);
      widget.controller?.addListener(_handleControllerChanged);
      _openingError = null;
      _openingPending = false;
      _loadedSceneId = '';
      _loadedSceneIdentity = '';
      _groundLoot.clear();
      _locallyPickedIds.clear();
      _pickupNotices.clear();
      _handleControllerChanged();
    }
  }

  @override
  void dispose() {
    final notify=widget.onNativeWeatherChanged;
    WidgetsBinding.instance.addPostFrameCallback((_)=>notify?.call(false));
    _generationSerial++;
    for (final timer in _pickupNoticeTimers) {
      timer.cancel();
    }
    widget.controller?.removeListener(_handleControllerChanged);
    _nameController.dispose();
    _images?.dispose();
    super.dispose();
  }

  void _handleControllerChanged() {
    if (_controllerSyncScheduled || !mounted) return;
    _controllerSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _controllerSyncScheduled = false;
      if (mounted) {
        setState(() {});
        _syncAuthoritativeScene();
      }
    });
    // Controller updates must also render when the scene has no active animation.
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  JsonMap _currentPlayerAsset() {
    final protagonist = widget.replay?.player ?? widget.controller?.protagonist;
    if (protagonist == null) return <String, dynamic>{};
    return <String, dynamic>{
      'portrait_url': protagonist.portraitUrl,
      'avatar_url': protagonist.avatarUrl,
    };
  }

  String _extensionRevision = '';

  bool _openingPending = false;
  String? _openingError;

  Future<void> _waitForOpening(NovelGameController controller, bool retry) async {
    _openingPending = true;
    final sceneId = controller.sceneMap.currentSceneId;
    bool active() => mounted && controller == widget.controller &&
        sceneId == controller.sceneMap.currentSceneId;
    try {
      await controller.prepareOpeningMap(active: active, retry: retry);
      if (active()) await _syncAuthoritativeScene();
    } catch (error) {
      if (!active() || controller.sceneFloorPublished) return;
      debugPrint('[OpeningMap] $error');
      setState(() {
        _loading = false;
        _openingError = error is NovelBackendException ? error.message : '开场地图暂未就绪';
        _error = _openingError;
      });
    } finally {
      if (active()) _openingPending = false;
    }
  }

  Future<void> _prepareMap(String sceneId, String name) async {
    final controller = widget.controller;
    if (controller == null) return;
    bool active() => mounted && controller == widget.controller &&
        controller.sceneMap.currentSceneId == sceneId;
    try {
      var task = await widget.backend.createSceneAssetTask(
        name: name, sceneId: sceneId, sessionId: widget.sessionId,
      );
      final id = _sceneString(task['task_id']);
      final deadline = DateTime.now().add(const Duration(minutes: 10));
      while (active() && !const {'completed', 'ready'}.contains(task['status'])) {
        if (id.isEmpty || DateTime.now().isAfter(deadline) ||
            const {'failed', 'cancelled', 'canceled'}.contains(task['status'])) {
          throw const NovelBackendException('街道扩建失败');
        }
        await Future<void>.delayed(const Duration(seconds: 2));
        if (!active()) return;
        task = await widget.backend.fetchSceneAssetTaskResult(id);
      }
      if (active()) await controller.refreshSceneMap(force: true);
    } catch (_) {
      if (!active()) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
        content: const Text('扩建暂未完成，原街景已保留'),
        action: SnackBarAction(label: '重试', onPressed: () {
          if (active()) unawaited(_prepareMap(sceneId, name));
        }),
      ));
    }
  }

  Future<void> _syncAuthoritativeScene({bool retry = false}) async {
    final controller = widget.controller;
    if (controller == null) return;
    final node = controller.sceneMap.currentScene;
    final asset = node.sceneAsset;
    final package = _sceneMap(asset['asset_package']);
    final status = _sceneString(asset['status']).toLowerCase();
    final sceneIdentity = _sceneString(
      package['scene_id'],
      node.sceneId.isNotEmpty ? node.sceneId : controller.sceneMap.currentSceneId,
    );

    if (_pendingSceneId != sceneIdentity) {
      _pendingSceneId = sceneIdentity;
      _openingPending = false;
      _openingError = null;
      _extensionRevision = '';
      _generationSerial++;
      _loadingSceneIdentity = '';
    }
    if (sceneIdentity.isNotEmpty &&
        _loadedSceneId.isNotEmpty &&
        sceneIdentity != _loadedSceneId &&
        mounted) {
      final previous = _images;
      setState(() {
        _assetPackage = null;
        _images = null;
        _error = null;
        _groundLoot.clear();
        _locallyPickedIds.clear();
        _pickupNotices.clear();
      });
      previous?.dispose();
      _loadedSceneId = '';
      _loadedSceneIdentity = '';
    }

    if (!controller.sceneFloorPublished) {
      if (!mounted) return;
      if (_openingError != null && status != 'processing' && status != 'generating') return;
      // A saved arrival may have committed before the landscape task started.
      final savedPosition = _sceneMap(
        controller.lastAssistantMessage?.customAttributes['player_scene_position'],
      );
      final resumeMissing = status == 'missing' &&
          (controller.usesStoryMap || savedPosition['scene_id'] == sceneIdentity) &&
          !controller.isGenerating && !controller.isSceneMapLoading &&
          !controller.isBackgroundGenerating && sceneIdentity.isNotEmpty &&
          sceneIdentity == controller.sceneMap.currentSceneId;
      if ((controller.stagingOpening || retry || resumeMissing) &&
          controller.isInitialized && !_openingPending && widget.replay == null) {
        unawaited(_waitForOpening(controller, retry));
      }
      final waiting = controller.isBackgroundGenerating ||
          const <String>{'queued', 'pending', 'processing', 'generating'}.contains(status);
      final failed = status == 'failed' && !_openingPending;
      setState(() {
        _loading = !failed;
        _statusText = waiting || _openingPending ? '正在准备地图' : '正在同步场景';
        _error = failed
            ? _sceneString(asset['error'], '当前场景资源生成失败')
            : null;
      });
      return;
    }

    _openingError = null;
    final revision = _sceneString(
      package['asset_revision_id'],
      _sceneString(asset['asset_revision_id'], _sceneString(asset['task_id'])),
    );
    if (asset['extension_available'] == true && revision != _extensionRevision) {
      _extensionRevision = revision;
      unawaited(_prepareMap(sceneIdentity, node.name));
    }
    await _loadPackage(package, sceneIdentity, revision);
  }

  Future<void> _loadPackage(JsonMap package, String sceneIdentity, String revision) async {
    final floor = _sceneMap(package['floor']);
    final lighting = _sceneMap(floor['lighting']);
    final loadIdentity = '$sceneIdentity|$revision|${_sceneString(floor['url'])}|${_sceneString(_sceneMap(lighting['night'])['url'])}|${jsonEncode(floor['stage'])}|${floor['walkability_verified']}';
    if (loadIdentity == _loadedSceneIdentity ||
        loadIdentity == _loadingSceneIdentity) {
      // 场景本身没变，但立绘 URL 可能是刚刚才就绪的（后端异步生成），
      // 单独同步一下，不必把整张场景图重新走一遍。
      unawaited(_syncPlayerPortrait());
      _scheduleUnanchoredGroundLootSync();
      return;
    }

    final serial = ++_generationSerial;
    _loadingSceneIdentity = loadIdentity;
    setState(() {
      _loading = true;
      _error = null;
      _statusText = '正在载入地图';
    });
    try {
      final gender = widget.replay?.player?.gender ?? widget.controller?.protagonist?.gender ?? '';
      final loaded = await _loadSceneImages(package, _currentPlayerAsset(), gender);
      if (!mounted || serial != _generationSerial) {
        loaded.dispose();
        return;
      }
      final previous = _images;
      setState(() {
        _assetPackage = package;
        _images = loaded;
        _loadedSceneId = sceneIdentity;
        _loadedSceneIdentity = loadIdentity;
        _loadedPlayerUrl = _sceneString(
          _currentPlayerAsset()['portrait_url'],
          _sceneString(_currentPlayerAsset()['avatar_url']),
        );
        _loading = false;
        _statusText = '当前场景已载入';
      });
      _loadingSceneIdentity = '';
      debugPrint('[SceneMap] loaded $sceneIdentity');
      previous?.dispose();
      _scheduleUnanchoredGroundLootSync();
      unawaited(_loadNightFloor(loaded, package));
    } catch (error) {
      if (!mounted || serial != _generationSerial) return;
      _loadingSceneIdentity = '';
      setState(() {
        _loading = false;
        _error = error is NovelBackendException ? error.message : '$error';
      });
    }
  }

  Future<void> _loadNightFloor(_LoadedSceneImages loaded, JsonMap package) async {
    final lighting = _sceneMap(_sceneMap(package['floor'])['lighting']);
    final url = _sceneString(_sceneMap(lighting['night'])['url']);
    if (url.isEmpty) return;
    dynamic image;
    try {
      image = await _loadUiImage(url);
      if (!mounted || !identical(_images, loaded) ||
          image.width != loaded.floor.width || image.height != loaded.floor.height) {
        _disposeUiImage(image);
        return;
      }
      setState(() => loaded.nightFloor = image);
    } catch (_) {
      _disposeUiImage(image);
      // Optional night loading must not clear the daytime Floor or stop movement.
    }
  }

  /// 单独把角色立绘补上，不影响场景其余资源（地板/建筑/精灵图）。
  /// 场景经常先于立绘就绪（立绘是后端异步任务），这里在每次 controller
  /// 变化时都会被轻量地检查一次，一旦发现新的 portrait_url 就热替换。
  Future<void> _syncPlayerPortrait() async {
    final images = _images;
    if (images == null || _playerPortraitSyncing) return;
    final playerUrl = _sceneString(
      _currentPlayerAsset()['portrait_url'],
      _sceneString(_currentPlayerAsset()['avatar_url']),
    );
    if (playerUrl.isEmpty || playerUrl == _loadedPlayerUrl) return;

    _playerPortraitSyncing = true;
    try {
      final image = await _loadCharacterUiImage(playerUrl,
          pixel: _sceneString(_currentPlayerAsset()['portrait_url']).isNotEmpty);
      if (!mounted || _images != images) {
        _disposeUiImage(image);
        return;
      }
      final previousPlayer = images.player;
      images.player = image;
      images.isFallbackPlayer = false; // ✨ 真实立绘就绪后，取消默认头像状态
      _loadedPlayerUrl = playerUrl;
      setState(() {});
      _disposeUiImage(previousPlayer);
    } catch (_) {
    } finally {
      _playerPortraitSyncing = false;
    }
  }

  Future<_LoadedSceneImages> _loadSceneImages(
    JsonMap package,
    JsonMap playerAsset,
    String gender, // ✨ 新增参数
  ) async {
    final floor = _sceneMap(package['floor']);
    final sheet = _sceneMap(package['sprite_sheet']);
    final floorUrl = _sceneString(floor['url']);
    final atlasUrl = _sceneString(sheet['url']);
    final sheetMode = _sceneString(sheet['mode']).toLowerCase();
    final objectCount = _sceneList(package['objects']).length;
    final spriteEntries = _sceneList(package['sprites'])
        .map(_sceneMap)
        .where((item) => item.isNotEmpty)
        .toList(growable: false);

    if (floorUrl.isEmpty) {
      throw const NovelBackendException('场景资产缺少 floor.url');
    }

    final spriteUrls = List<String>.filled(objectCount, '');
    for (final sprite in spriteEntries) {
      final index = _sceneInt(sprite['sprite_index'], -1);
      if (index < 0 || index >= spriteUrls.length) continue;
      spriteUrls[index] = _sceneString(sprite['url']);
    }
    final hasIndividualSprites = objectCount > 0 &&
        spriteUrls.length == objectCount &&
        spriteUrls.every((url) => url.isNotEmpty);

    var playerUrl = _sceneString(
      playerAsset['portrait_url'],
      _sceneString(playerAsset['avatar_url']),
    );

    // ✨ 根据性别分配默认头像
    bool isFallbackPlayer = false;
    if (playerUrl.isEmpty) {
      isFallbackPlayer = true;
      playerUrl = gender.trim() == '女'
          ? 'assets/images/female.webp'
          : 'assets/images/male.webp';
    }

    // A missing portrait must never discard an otherwise valid saved Floor.
    Future<dynamic> loadPlayer() async {
      if (playerUrl.isEmpty) return null;
      try {
        return await _loadCharacterUiImage(playerUrl,
            pixel: !isFallbackPlayer && _sceneString(playerAsset['portrait_url']).isNotEmpty);
      } catch (_) {
        return null;
      }
    }

    dynamic floorImage;
    dynamic atlasImage;
    dynamic stripImage;
    dynamic playerImage;
    final spriteImages = <dynamic>[];
    try {
      if (hasIndividualSprites) {
        final values = await Future.wait<dynamic>(<Future<dynamic>>[
          _loadFloor(floorUrl),
          ...spriteUrls.map(_loadUiImage),
          loadPlayer(),
        ]);
        floorImage = values.first;
        if (floorImage != null) await cacheNovelSceneAmbient(floorImage);
        spriteImages.addAll(values.sublist(1, 1 + objectCount));
        playerImage = values.last;

        final spriteRectLists = await Future.wait(
          spriteImages.map((image) => _extractOpaqueSpriteRects(image, 1, 1)),
        );
        final spriteRects = [
          for (final rects in spriteRectLists) rects.first,
        ];
        return _LoadedSceneImages(
          floor: floorImage,
          atlas: null,
          strip: null,
          sprites: spriteImages,
          player: playerImage,
          isFallbackPlayer: isFallbackPlayer, // ✨ 传值
          spriteRects: spriteRects,
        );
      }

      final floorRenderMode = _sceneString(floor['render_mode']).toLowerCase();
      final sourceSheetMode = _sceneString(
        floor['source_sheet_mode'],
        _sceneString(_sceneMap(floor['stage'])['source_sheet_mode']),
      ).toLowerCase();
      final metadataOnlyHotspots =
          floorRenderMode == 'full_scene_plate' ||
          sourceSheetMode == 'full_scene_composite' ||
          sheetMode == 'disabled' ||
          (atlasUrl.isEmpty && !hasIndividualSprites);

      if (metadataOnlyHotspots) {
        final values = await Future.wait<dynamic>(<Future<dynamic>>[
          _loadFloor(floorUrl),
          loadPlayer(),
        ]);
        floorImage = values[0];
        if (floorImage != null) await cacheNovelSceneAmbient(floorImage);
        playerImage = values[1];

        return _LoadedSceneImages(
          floor: floorImage,
          atlas: null,
          strip: null,
          sprites: const <dynamic>[],
          player: playerImage,
          isFallbackPlayer: isFallbackPlayer, // ✨ 传值
          spriteRects: const <Rect>[],
        );
      }

      if (sheetMode == 'strip') {
        final values = await Future.wait<dynamic>(<Future<dynamic>>[
          _loadFloor(floorUrl),
          if (atlasUrl.isNotEmpty)
            _loadPreparedAtlas(atlasUrl, sheet, 1, 1)
          else
            Future<dynamic>.value(null),
          loadPlayer(),
        ]);
        floorImage = values[0];
        if (floorImage != null) await cacheNovelSceneAmbient(floorImage);
        final preparedStrip = values[1] as _PreparedSceneAtlas?;
        stripImage = preparedStrip?.image;
        playerImage = values[2];

        return _LoadedSceneImages(
          floor: floorImage,
          atlas: null,
          strip: stripImage,
          sprites: const <dynamic>[],
          player: playerImage,
          isFallbackPlayer: isFallbackPlayer, // ✨ 传值
          spriteRects: const <Rect>[],
        );
      }

      final cols = _sceneInt(sheet['cols'], 3).clamp(1, 12).toInt();
      final rows = _sceneInt(sheet['rows'], 3).clamp(1, 12).toInt();

      final values = await Future.wait<dynamic>(<Future<dynamic>>[
        _loadFloor(floorUrl),
        if (atlasUrl.isNotEmpty)
          _loadPreparedAtlas(atlasUrl, sheet, cols, rows)
        else
          Future<dynamic>.value(null),
        loadPlayer(),
      ]);
      floorImage = values[0];
        if (floorImage != null) await cacheNovelSceneAmbient(floorImage);
      final preparedAtlas = values[1] as _PreparedSceneAtlas?;
      atlasImage = preparedAtlas?.image;
      playerImage = values[2];

      return _LoadedSceneImages(
        floor: floorImage,
        atlas: atlasImage,
        strip: null,
        sprites: const <dynamic>[],
        player: playerImage,
        isFallbackPlayer: isFallbackPlayer, // ✨ 传值
        spriteRects: preparedAtlas?.spriteRects ?? const <Rect>[],
      );
    } catch (_) {
      _disposeUiImage(floorImage);
      _disposeUiImage(atlasImage);
      _disposeUiImage(stripImage);
      for (final image in spriteImages) {
        _disposeUiImage(image);
      }
      _disposeUiImage(playerImage);
      rethrow;
    }
  }

  Future<void> _generate() async {
    final name = _nameController.text.trim();
    if (name.isEmpty || _loading) return;

    final serial = ++_generationSerial;
    setState(() {
      _loading = true;
      _error = null;
      _statusText = '正在创建场景资产任务…';
      _activeTaskId = null;
    });

    try {
      final sceneId = widget.controller?.sceneMap.currentSceneId.trim() ?? '';
      if (sceneId.isEmpty) {
        throw const NovelBackendException('当前场景还没有后端 scene_id，不能手动生成');
      }
      final created = await widget.backend.createSceneAssetTask(
        name: name,
        sceneId: sceneId,
        sessionId: widget.sessionId,
      );
      if (!mounted || serial != _generationSerial) return;

      final taskId = _sceneString(created['task_id']);
      if (taskId.isEmpty) {
        throw const NovelBackendException('后端没有返回场景资产 task_id');
      }
      final playerAsset = _sceneMap(created['player_asset']);
      _activeTaskId = taskId;

      for (var attempt = 0; attempt < 320; attempt++) {
        if (!mounted || serial != _generationSerial) return;

        final result = await widget.backend.fetchSceneAssetTaskResult(taskId);
        if (!mounted || serial != _generationSerial) return;

        final status = _sceneString(result['status']).toLowerCase();
        final message = _sceneString(result['message'], '场景资产生成中');
        final progress = _sceneInt(result['progress']).clamp(0, 100).toInt();
        setState(() => _statusText = '$message · $progress%');

        if (status == 'failed') {
          throw NovelBackendException(
            _sceneString(result['error'], '场景资产生成失败'),
          );
        }
        if (status == 'cancelled') {
          throw const NovelBackendException('场景资产生成已取消');
        }
        if (status == 'completed') {
          final package = _sceneMap(result['asset_package']);
          if (package.isEmpty) {
            throw const NovelBackendException('场景资产任务完成但 asset_package 为空');
          }

          // Image Service 只有在 Cloudflare Worker 已把 Fal 图片流式落到 R2 后
          // 才会把任务标记 completed；Flutter 这里只消费最终 R2 URL。
          final gender = widget.controller?.protagonist?.gender ?? '';
          final loaded = await _loadSceneImages(package, playerAsset, gender);
          if (!mounted || serial != _generationSerial) {
            loaded.dispose();
            return;
          }

          final previous = _images;
          final objectCount = _sceneList(package['objects']).length;
          setState(() {
            _assetPackage = package;
            _images = loaded;
            _statusText = '生成完成 · $objectCount 个交互热点';
            _error = null;
          });
          previous?.dispose();
          final controller = widget.controller;
          if (controller != null) {
            unawaited(controller.refreshSceneExplorationState(forceMap: true));
          }
          return;
        }

        await Future<void>.delayed(const Duration(milliseconds: 1500));
      }

      throw const NovelBackendException('场景资产生成等待超时，请重试');
    } catch (error) {
      if (!mounted || serial != _generationSerial) return;
      setState(() {
        _error = error is NovelBackendException ? error.message : error.toString();
      });
    } finally {
      if (mounted && serial == _generationSerial) {
        setState(() {
          _loading = false;
          _activeTaskId = null;
        });
      }
    }
  }

  Future<void> _cancelGeneration() async {
    final taskId = _activeTaskId;
    if (!_loading) return;
    _generationSerial++;
    setState(() {
      _loading = false;
      _activeTaskId = null;
      _statusText = '已取消';
      _error = null;
    });
    if (taskId == null || taskId.isEmpty) return;
    try {
      await widget.backend.cancelSceneAssetTask(taskId);
    } catch (_) {
      // 页面已经停止消费结果；后端取消失败不覆盖用户当前页面状态。
    }
  }

  Future<_PreparedSceneAtlas> _loadPreparedAtlas(
    String url,
    JsonMap sheet,
    int cols,
    int rows,
  ) async {
    // The Worker only mirrors the untouched provider atlas into R2.
    // All sampled-key work below is client-only and never uploads a processed file.
    final source = await _loadUiImage(url);
    final keySpec = _SceneSampledKeySpec.fromSheet(sheet);

    if (!keySpec.enabled) {
      final rects = await _extractOpaqueSpriteRects(source, cols, rows);
      return _PreparedSceneAtlas(image: source, spriteRects: rects);
    }

    try {
      final width = source.width as int;
      final height = source.height as int;
      final raw = await source.toByteData(format: ImageByteFormat.rawRgba);
      if (raw == null) {
        throw const NovelBackendException('无法读取摆件图集像素，客户端自动抠底失败');
      }

      final expectedBytes = width * height * 4;
      if (raw.lengthInBytes != expectedBytes) {
        throw NovelBackendException(
          '摆件图集像素格式异常：期望 $expectedBytes 字节，实际 ${raw.lengthInBytes} 字节',
        );
      }

      // Keep this as a byte list. Never reinterpret it as Uint32List and then
      // use byte offsets; that was the source of the previous 4x RangeError.
      final rgba = Uint8List.fromList(
        raw.buffer.asUint8List(raw.offsetInBytes, expectedBytes),
      );

      _applyConnectedKeyFloodFill(
        rgba,
        width,
        height,
        cols,
        rows,
        keySpec,
      );

      final spriteRects = _extractOpaqueRectsFromRgba(
        rgba,
        width,
        height,
        cols,
        rows,
      );

      // PixelFormat.rgba8888 expects premultiplied alpha. The provider atlas is
      // opaque, so its RGB starts effectively straight; after changing alpha we
      // premultiply once before creating the in-memory Flutter image.
      _premultiplyRgbaInPlace(rgba);
      final keyedImage = await _decodePremultipliedRgba(rgba, width, height);
      return _PreparedSceneAtlas(
        image: keyedImage,
        spriteRects: spriteRects,
      );
    } finally {
      source.dispose();
    }
  }

  void _applyConnectedKeyFloodFill(
    Uint8List rgba,
    int imageWidth,
    int imageHeight,
    int cols,
    int rows,
    _SceneSampledKeySpec spec,
  ) {
    final hardTolerance = spec.tolerance.clamp(1.0, 255.0).toDouble();
    final softTolerance = spec.softTolerance
        .clamp(hardTolerance + 1.0, 441.0)
        .toDouble();
    final hardSq = hardTolerance * hardTolerance;
    final softSq = softTolerance * softTolerance;
    final visited = Uint8List(imageWidth * imageHeight);

    double distanceSqAt(int pixelIndex, _SceneRgb key) {
      final p = pixelIndex * 4;
      final dr = rgba[p] - key.r;
      final dg = rgba[p + 1] - key.g;
      final db = rgba[p + 2] - key.b;
      return (dr * dr + dg * dg + db * db).toDouble();
    }

    for (var index = 0; index < cols * rows; index++) {
      final cell = _pixelCell(index, imageWidth, imageHeight, cols, rows);
      final key = spec.adaptiveBorderKey
          ? _estimateDominantBorderKey(rgba, imageWidth, cell, spec.keyColor)
          : _sampleCellKeyColor(rgba, imageWidth, cell);
      final capacity = math.max(1, (cell.right - cell.left) * (cell.bottom - cell.top));
      final queue = Int32List(capacity);
      var head = 0;
      var tail = 0;

      void pushHardBackground(int x, int y) {
        if (x < cell.left || x >= cell.right || y < cell.top || y >= cell.bottom) {
          return;
        }
        final pixelIndex = y * imageWidth + x;
        if (visited[pixelIndex] != 0) return;
        final p = pixelIndex * 4;
        if (rgba[p + 3] == 0) {
          visited[pixelIndex] = 1;
          return;
        }
        if (distanceSqAt(pixelIndex, key) > hardSq) return;
        visited[pixelIndex] = 1;
        if (tail < queue.length) queue[tail++] = pixelIndex;
      }

      void softenNeighbor(int x, int y) {
        if (x < cell.left || x >= cell.right || y < cell.top || y >= cell.bottom) {
          return;
        }
        final pixelIndex = y * imageWidth + x;
        final p = pixelIndex * 4;
        if (rgba[p + 3] == 0) return;
        final distanceSq = distanceSqAt(pixelIndex, key);
        if (distanceSq <= hardSq || distanceSq > softSq) return;
        final distance = math.sqrt(distanceSq);
        final t = ((distance - hardTolerance) / (softTolerance - hardTolerance))
            .clamp(0.0, 1.0)
            .toDouble();
        final nextAlpha = (rgba[p + 3] * t).round().clamp(0, 255).toInt();
        if (nextAlpha < rgba[p + 3]) rgba[p + 3] = nextAlpha;
      }

      // Seed only true background pixels from the outside edge. The generated
      // chroma is not always literal #FF00FF, so the key is learned from the
      // dominant border color first. Soft fringe pixels never become flood-fill
      // traversal nodes, which prevents a pink/red shop detail from opening a path
      // into the building interior.
      for (var x = cell.left; x < cell.right; x++) {
        pushHardBackground(x, cell.top);
        pushHardBackground(x, cell.bottom - 1);
      }
      for (var y = cell.top + 1; y < cell.bottom - 1; y++) {
        pushHardBackground(cell.left, y);
        pushHardBackground(cell.right - 1, y);
      }

      while (head < tail) {
        final pixelIndex = queue[head++];
        final p = pixelIndex * 4;
        rgba[p + 3] = 0;

        final x = pixelIndex % imageWidth;
        final y = pixelIndex ~/ imageWidth;

        // Traverse only hard-key pixels.
        pushHardBackground(x - 1, y);
        pushHardBackground(x + 1, y);
        pushHardBackground(x, y - 1);
        pushHardBackground(x, y + 1);

        // One-pixel soft fringe cleanup, but do not traverse through it.
        softenNeighbor(x - 1, y);
        softenNeighbor(x + 1, y);
        softenNeighbor(x, y - 1);
        softenNeighbor(x, y + 1);
      }

      // Game-asset style edge cleanup: remove the chroma-contaminated outer shell,
      // replace magenta spill with nearby building color, then feather only 2 px.
      // This stays inside the current client-side pipeline; no extra image request.
      _cleanupFloodFilledCellEdge(
        rgba,
        imageWidth,
        cell,
        key,
        softTolerance,
      );
    }

    if (!spec.defringe) return;

    // Clean only the semi-transparent edge created by the flood fill. Solid pixels
    // inside the building are never recolored or removed.
    final source = Uint8List.fromList(rgba);
    const neighbors = <List<int>>[
      <int>[-1, 0],
      <int>[1, 0],
      <int>[0, -1],
      <int>[0, 1],
      <int>[-1, -1],
      <int>[1, -1],
      <int>[-1, 1],
      <int>[1, 1],
    ];

    for (var y = 0; y < imageHeight; y++) {
      for (var x = 0; x < imageWidth; x++) {
        final p = (y * imageWidth + x) * 4;
        final alpha = source[p + 3];
        if (alpha == 0 || alpha >= 250) continue;

        var rr = 0;
        var gg = 0;
        var bb = 0;
        var count = 0;
        for (final delta in neighbors) {
          final nx = x + delta[0];
          final ny = y + delta[1];
          if (nx < 0 || nx >= imageWidth || ny < 0 || ny >= imageHeight) continue;
          final np = (ny * imageWidth + nx) * 4;
          if (source[np + 3] <= 220) continue;
          rr += source[np];
          gg += source[np + 1];
          bb += source[np + 2];
          count++;
        }
        if (count == 0) continue;
        rgba[p] = (rr / count).round().clamp(0, 255).toInt();
        rgba[p + 1] = (gg / count).round().clamp(0, 255).toInt();
        rgba[p + 2] = (bb / count).round().clamp(0, 255).toInt();
      }
    }
  }

  void _cleanupFloodFilledCellEdge(
    Uint8List rgba,
    int imageWidth,
    _ScenePixelCell cell,
    _SceneRgb key,
    double softTolerance,
  ) {
    const transparentCutoff = 8;
    const maxEdgeRadius = 6;
    const referenceRadius = 9;
    const solidReferenceAlpha = 232;

    final cellWidth = math.max(1, cell.right - cell.left);
    final cellHeight = math.max(1, cell.bottom - cell.top);
    final localPixelCount = cellWidth * cellHeight;
    final softSq = softTolerance * softTolerance;

    bool inside(int x, int y) =>
        x >= cell.left && x < cell.right && y >= cell.top && y < cell.bottom;

    int localIndex(int x, int y) =>
        (y - cell.top) * cellWidth + (x - cell.left);

    double keyDistanceSq(Uint8List data, int x, int y) {
      final p = (y * imageWidth + x) * 4;
      final dr = data[p] - key.r;
      final dg = data[p + 1] - key.g;
      final db = data[p + 2] - key.b;
      return (dr * dr + dg * dg + db * db).toDouble();
    }

    // Freeze the flood-filled result before decontamination. The edge-distance map
    // is calculated from this alpha mask so later RGB/alpha changes cannot move the
    // silhouette while we are still processing it.
    final source = Uint8List.fromList(rgba);

    // Build a compact 1..6 px distance-to-transparent field. Cleanup is intentionally
    // stronger on the outer 2 px, then falls off quickly toward the facade interior.
    final edgeDistance = Uint8List(localPixelCount);
    edgeDistance.fillRange(0, edgeDistance.length, 255);
    final queue = Int32List(localPixelCount);
    var head = 0;
    var tail = 0;

    bool isTransparentAt(int x, int y) {
      if (!inside(x, y)) return true;
      final p = (y * imageWidth + x) * 4;
      return source[p + 3] <= transparentCutoff;
    }

    for (var y = cell.top; y < cell.bottom; y++) {
      for (var x = cell.left; x < cell.right; x++) {
        final p = (y * imageWidth + x) * 4;
        if (source[p + 3] <= transparentCutoff) continue;
        if (isTransparentAt(x - 1, y) ||
            isTransparentAt(x + 1, y) ||
            isTransparentAt(x, y - 1) ||
            isTransparentAt(x, y + 1)) {
          final li = localIndex(x, y);
          edgeDistance[li] = 1;
          queue[tail++] = li;
        }
      }
    }

    const neighbor4 = <List<int>>[
      <int>[-1, 0],
      <int>[1, 0],
      <int>[0, -1],
      <int>[0, 1],
    ];

    while (head < tail) {
      final li = queue[head++];
      final distance = edgeDistance[li];
      if (distance >= maxEdgeRadius) continue;
      final lx = li % cellWidth;
      final ly = li ~/ cellWidth;
      final x = cell.left + lx;
      final y = cell.top + ly;
      for (final delta in neighbor4) {
        final nx = x + delta[0];
        final ny = y + delta[1];
        if (!inside(nx, ny)) continue;
        final np = (ny * imageWidth + nx) * 4;
        if (source[np + 3] <= transparentCutoff) continue;
        final nli = localIndex(nx, ny);
        if (edgeDistance[nli] != 255) continue;
        edgeDistance[nli] = distance + 1;
        queue[tail++] = nli;
      }
    }

    // Decontaminate opaque AND semi-transparent edge pixels. For each 1..6 px edge
    // pixel, estimate a nearby clean facade color, then solve the simple compositing
    // model O = a*F + (1-a)*K. If the observed RGB lies close to the line between
    // the learned key color K and local facade color F, it is chroma contamination.
    // This catches the red/magenta outline even when the source pixel alpha is 255.
    for (var y = cell.top; y < cell.bottom; y++) {
      for (var x = cell.left; x < cell.right; x++) {
        final li = localIndex(x, y);
        final edge = edgeDistance[li];
        if (edge == 0 || edge == 255 || edge > maxEdgeRadius) continue;

        final p = (y * imageWidth + x) * 4;
        final alpha = source[p + 3];
        if (alpha <= transparentCutoff) continue;

        var rr = 0.0;
        var gg = 0.0;
        var bb = 0.0;
        var weightSum = 0.0;

        for (var dy = -referenceRadius; dy <= referenceRadius; dy++) {
          for (var dx = -referenceRadius; dx <= referenceRadius; dx++) {
            if (dx == 0 && dy == 0) continue;
            final nx = x + dx;
            final ny = y + dy;
            if (!inside(nx, ny)) continue;
            final nli = localIndex(nx, ny);
            final neighborEdge = edgeDistance[nli];
            // Prefer pixels farther inside the facade than the pixel being cleaned.
            if (neighborEdge != 255 && neighborEdge <= edge + 1) continue;
            final np = (ny * imageWidth + nx) * 4;
            if (source[np + 3] < solidReferenceAlpha) continue;
            if (keyDistanceSq(source, nx, ny) <= softSq) continue;

            final d2 = (dx * dx + dy * dy).toDouble();
            var weight = 1.0 / math.max(1.0, d2);
            if (neighborEdge == 255 || neighborEdge >= maxEdgeRadius) {
              weight *= 1.35;
            }
            rr += source[np] * weight;
            gg += source[np + 1] * weight;
            bb += source[np + 2] * weight;
            weightSum += weight;
          }
        }
        if (weightSum <= 0.0) continue;

        final fr = rr / weightSum;
        final fg = gg / weightSum;
        final fb = bb / weightSum;
        final vr = fr - key.r;
        final vg = fg - key.g;
        final vb = fb - key.b;
        final denom = vr * vr + vg * vg + vb * vb;
        if (denom < 36.0) continue;

        final or = source[p].toDouble();
        final og = source[p + 1].toDouble();
        final ob = source[p + 2].toDouble();
        final wr = or - key.r;
        final wg = og - key.g;
        final wb = ob - key.b;
        final coverage = ((wr * vr + wg * vg + wb * vb) / denom)
            .clamp(0.0, 1.0)
            .toDouble();

        final predR = key.r + vr * coverage;
        final predG = key.g + vg * coverage;
        final predB = key.b + vb * coverage;
        final residual = math.sqrt(
          math.pow(or - predR, 2) +
              math.pow(og - predG, 2) +
              math.pow(ob - predB, 2),
        );

        // True painted red/purple detail generally does not lie on the local
        // key-to-facade mixing line, so a residual gate protects those details.
        final residualLimit = 42.0 + edge * 6.0;
        final keyLike = keyDistanceSq(source, x, y) <= softSq * 2.25;
        final forceOuterEdge = edge <= 2;
        if (!forceOuterEdge && !keyLike &&
            (coverage >= .998 || residual > residualLimit)) {
          continue;
        }
        if (forceOuterEdge) {
          if (!keyLike && residual > residualLimit * 2.20) continue;
        } else if (residual > residualLimit * 1.65) {
          continue;
        }

        final residualConfidence =
            (1.0 - residual / (residualLimit * 1.80)).clamp(0.0, 1.0).toDouble();
        final edgeStrength = edge == 1
            ? 1.0
            : edge == 2
                ? .90
                : edge == 3
                    ? .72
                    : edge == 4
                        ? .50
                        : edge == 5
                            ? .32
                            : .18;
        final contamination =
            ((1.0 - coverage) * residualConfidence * edgeStrength)
                .clamp(0.0, 1.0)
                .toDouble();
        if (contamination < .025 && !keyLike) continue;

        // Reverse the estimated key-color mix. Blend the recovered value toward the
        // local facade reference to avoid noisy overshoot on watercolor/painted art.
        final safeCoverage = coverage.clamp(.16, 1.0).toDouble();
        double recover(double observed, double keyChannel, double localChannel) {
          final unkeyed =
              (observed - (1.0 - safeCoverage) * keyChannel) / safeCoverage;
          final clamped = unkeyed.clamp(0.0, 255.0).toDouble();
          return clamped * .68 + localChannel * .32;
        }

        final recoveredR = recover(or, key.r.toDouble(), fr);
        final recoveredG = recover(og, key.g.toDouble(), fg);
        final recoveredB = recover(ob, key.b.toDouble(), fb);
        final minimumEdgeStrength = edge == 1
            ? .88
            : edge == 2
                ? .68
                : edge == 3
                    ? .38
                    : 0.0;
        final colorStrength = math.max(
          minimumEdgeStrength,
          math.max(
            keyLike ? .78 : 0.0,
            (contamination * 3.4).clamp(0.0, 1.0).toDouble(),
          ),
        );
        rgba[p] = (or + (recoveredR - or) * colorStrength)
            .round()
            .clamp(0, 255)
            .toInt();
        rgba[p + 1] = (og + (recoveredG - og) * colorStrength)
            .round()
            .clamp(0, 255)
            .toInt();
        rgba[p + 2] = (ob + (recoveredB - ob) * colorStrength)
            .round()
            .clamp(0, 255)
            .toInt();

        // Opaque anti-aliased source pixels are common in AI output. Reconstruct a
        // useful coverage alpha instead of leaving the decontaminated pixel fully
        // opaque. The falloff is strongest only on the outer 1-2 px silhouette.
        final alphaFalloff = edge == 1
            ? 1.25
            : edge == 2
                ? .98
                : edge == 3
                    ? .72
                    : edge == 4
                        ? .48
                        : edge == 5
                            ? .28
                            : .14;
        final alphaLoss =
            (contamination * alphaFalloff).clamp(0.0, .92).toDouble();
        final alphaFactor = (1.0 - alphaLoss).clamp(.0, 1.0).toDouble();
        final nextAlpha = (alpha * alphaFactor).round().clamp(0, 255).toInt();
        if (nextAlpha < rgba[p + 3]) rgba[p + 3] = nextAlpha;
      }
    }

    // Stronger selective 2-ring trim. Test key-likeness against the original
    // flood-filled source, before RGB decontamination hides the chroma evidence.
    final decontaminated = Uint8List.fromList(rgba);
    for (var y = cell.top; y < cell.bottom; y++) {
      for (var x = cell.left; x < cell.right; x++) {
        final li = localIndex(x, y);
        final edge = edgeDistance[li];
        if (edge != 1 && edge != 2) continue;
        final p = (y * imageWidth + x) * 4;
        final alpha = decontaminated[p + 3];
        if (alpha <= transparentCutoff) {
          rgba[p + 3] = 0;
          continue;
        }
        final originalDistance = keyDistanceSq(source, x, y);
        final veryKeyLike = originalDistance <=
            (edge == 1 ? softSq * 2.40 : softSq * 1.70);
        if (edge == 1 && veryKeyLike) {
          rgba[p + 3] = 0;
        } else if (edge == 2 && veryKeyLike && alpha < 240) {
          rgba[p + 3] = 0;
        }
      }
    }

    // Strong 3-ring feather. It stays local to the extracted silhouette; there is
    // no global blur, but the visible magenta/red halo is suppressed much harder.
    for (var y = cell.top; y < cell.bottom; y++) {
      for (var x = cell.left; x < cell.right; x++) {
        final edge = edgeDistance[localIndex(x, y)];
        if (edge < 1 || edge > 3) continue;
        final p = (y * imageWidth + x) * 4;
        final alpha = rgba[p + 3];
        if (alpha <= transparentCutoff) {
          rgba[p + 3] = 0;
          continue;
        }
        final cap = edge == 1
            ? 88
            : edge == 2
                ? 168
                : 226;
        if (alpha > cap) rgba[p + 3] = cap;
      }
    }
  }

  _SceneRgb _estimateDominantBorderKey(
    Uint8List rgba,
    int imageWidth,
    _ScenePixelCell cell,
    _SceneRgb hint,
  ) {
    final cellWidth = math.max(1, cell.right - cell.left);
    final cellHeight = math.max(1, cell.bottom - cell.top);
    final band = math.max(4, math.min(18, math.min(cellWidth, cellHeight) ~/ 28));
    final stride = math.max(1, math.min(4, math.min(cellWidth, cellHeight) ~/ 180));
    final counts = <int, int>{};
    final sums = <int, List<int>>{};

    void sample(int x, int y) {
      final p = (y * imageWidth + x) * 4;
      if (rgba[p + 3] == 0) return;
      final r = rgba[p];
      final g = rgba[p + 1];
      final b = rgba[p + 2];

      // Quantize to 16-level RGB bins. Generated chroma backgrounds tend to be
      // locally very consistent even when the model misses the exact requested hex.
      final bucket = ((r >> 4) << 8) | ((g >> 4) << 4) | (b >> 4);
      counts[bucket] = (counts[bucket] ?? 0) + 1;
      final acc = sums.putIfAbsent(bucket, () => <int>[0, 0, 0, 0]);
      acc[0] += r;
      acc[1] += g;
      acc[2] += b;
      acc[3] += 1;
    }

    for (var y = cell.top; y < math.min(cell.bottom, cell.top + band); y += stride) {
      for (var x = cell.left; x < cell.right; x += stride) sample(x, y);
    }
    for (var y = math.max(cell.top, cell.bottom - band); y < cell.bottom; y += stride) {
      for (var x = cell.left; x < cell.right; x += stride) sample(x, y);
    }
    for (var x = cell.left; x < math.min(cell.right, cell.left + band); x += stride) {
      for (var y = cell.top + band; y < cell.bottom - band; y += stride) sample(x, y);
    }
    for (var x = math.max(cell.left, cell.right - band); x < cell.right; x += stride) {
      for (var y = cell.top + band; y < cell.bottom - band; y += stride) sample(x, y);
    }

    if (counts.isEmpty) return hint;

    var bestBucket = counts.keys.first;
    var bestScore = -1.0;
    for (final entry in counts.entries) {
      final acc = sums[entry.key]!;
      final n = math.max(1, acc[3]);
      final r = acc[0] / n;
      final g = acc[1] / n;
      final b = acc[2] / n;
      final hintDistance = math.sqrt(
        math.pow(r - hint.r, 2) + math.pow(g - hint.g, 2) + math.pow(b - hint.b, 2),
      );
      // Dominance matters most, but the requested magenta hint breaks ties away
      // from dark roof/wall colors if a building touches one edge.
      final score = entry.value * 1.0 - hintDistance * .12;
      if (score > bestScore) {
        bestScore = score;
        bestBucket = entry.key;
      }
    }

    final acc = sums[bestBucket]!;
    final n = math.max(1, acc[3]);
    return _SceneRgb(
      (acc[0] / n).round().clamp(0, 255).toInt(),
      (acc[1] / n).round().clamp(0, 255).toInt(),
      (acc[2] / n).round().clamp(0, 255).toInt(),
    );
  }

  _SceneRgb _sampleCellKeyColor(
    Uint8List rgba,
    int imageWidth,
    _ScenePixelCell cell,
  ) {
    final x0 = math.min(cell.right - 1, cell.left + 2);
    final x1 = math.max(cell.left, cell.right - 3);
    final y0 = math.min(cell.bottom - 1, cell.top + 2);
    final y1 = math.max(cell.top, cell.bottom - 3);
    final xm = ((cell.left + cell.right - 1) / 2).floor();
    final ym = ((cell.top + cell.bottom - 1) / 2).floor();
    final points = <List<int>>[
      <int>[x0, y0],
      <int>[x1, y0],
      <int>[x0, y1],
      <int>[x1, y1],
      <int>[xm, y0],
      <int>[xm, y1],
      <int>[x0, ym],
      <int>[x1, ym],
    ];

    var rr = 0;
    var gg = 0;
    var bb = 0;
    var count = 0;
    for (final point in points) {
      final p = (point[1] * imageWidth + point[0]) * 4;
      if (rgba[p + 3] == 0) continue;
      rr += rgba[p];
      gg += rgba[p + 1];
      bb += rgba[p + 2];
      count++;
    }
    if (count == 0) return const _SceneRgb(255, 255, 255);
    return _SceneRgb(
      (rr / count).round().clamp(0, 255).toInt(),
      (gg / count).round().clamp(0, 255).toInt(),
      (bb / count).round().clamp(0, 255).toInt(),
    );
  }

  List<Rect> _extractOpaqueRectsFromRgba(
    Uint8List rgba,
    int imageWidth,
    int imageHeight,
    int cols,
    int rows,
  ) {
    final result = <Rect>[];
    for (var index = 0; index < cols * rows; index++) {
      final cell = _pixelCell(index, imageWidth, imageHeight, cols, rows);
      var minX = cell.right;
      var minY = cell.bottom;
      var maxX = cell.left - 1;
      var maxY = cell.top - 1;

      for (var y = cell.top; y < cell.bottom; y++) {
        for (var x = cell.left; x < cell.right; x++) {
          final alpha = rgba[(y * imageWidth + x) * 4 + 3];
          if (alpha <= 12) continue;
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }

      if (maxX < minX || maxY < minY) {
        result.add(Rect.fromLTRB(
          cell.left.toDouble(),
          cell.top.toDouble(),
          cell.right.toDouble(),
          cell.bottom.toDouble(),
        ));
        continue;
      }

      const padding = 2;
      result.add(Rect.fromLTRB(
        math.max(cell.left, minX - padding).toDouble(),
        math.max(cell.top, minY - padding).toDouble(),
        math.min(cell.right, maxX + padding + 1).toDouble(),
        math.min(cell.bottom, maxY + padding + 1).toDouble(),
      ));
    }
    return result;
  }

  _ScenePixelCell _pixelCell(
    int index,
    int width,
    int height,
    int cols,
    int rows,
  ) {
    final row = index ~/ cols;
    final col = index % cols;
    final left = (col * width / cols).round();
    final right = ((col + 1) * width / cols).round();
    final top = (row * height / rows).round();
    final bottom = ((row + 1) * height / rows).round();
    return _ScenePixelCell(left, top, right, bottom);
  }

  void _premultiplyRgbaInPlace(Uint8List rgba) {
    for (var i = 0; i + 3 < rgba.length; i += 4) {
      final alpha = rgba[i + 3];
      if (alpha == 255) continue;
      if (alpha == 0) {
        rgba[i] = 0;
        rgba[i + 1] = 0;
        rgba[i + 2] = 0;
        continue;
      }
      rgba[i] = ((rgba[i] * alpha + 127) ~/ 255).clamp(0, 255).toInt();
      rgba[i + 1] = ((rgba[i + 1] * alpha + 127) ~/ 255).clamp(0, 255).toInt();
      rgba[i + 2] = ((rgba[i + 2] * alpha + 127) ~/ 255).clamp(0, 255).toInt();
    }
  }

  Future<dynamic> _decodePremultipliedRgba(
    Uint8List rgba,
    int width,
    int height,
  ) async {
    final completer = Completer<dynamic>();
    decodeImageFromPixels(
      rgba,
      width,
      height,
      PixelFormat.rgba8888,
      (image) => completer.complete(image),
      rowBytes: width * 4,
    );
    return completer.future;
  }

  Future<List<Rect>> _extractOpaqueSpriteRects(
    dynamic atlas,
    int cols,
    int rows,
  ) async {
    final width = atlas.width as int;
    final height = atlas.height as int;
    final byteData = await atlas.toByteData(format: ImageByteFormat.rawRgba);
    if (byteData == null) {
      return List<Rect>.generate(
        cols * rows,
        (index) => _atlasCellRect(index, width, height, cols, rows),
        growable: false,
      );
    }

    final expectedBytes = width * height * 4;
    if (byteData.lengthInBytes < expectedBytes) {
      return List<Rect>.generate(
        cols * rows,
        (index) => _atlasCellRect(index, width, height, cols, rows),
        growable: false,
      );
    }

    final rgba = byteData.buffer.asUint8List(
      byteData.offsetInBytes,
      expectedBytes,
    );
    final result = <Rect>[];
    for (var index = 0; index < cols * rows; index++) {
      final cell = _atlasCellRect(index, width, height, cols, rows);
      final left = cell.left.round();
      final top = cell.top.round();
      final right = cell.right.round();
      final bottom = cell.bottom.round();
      var minX = right;
      var minY = bottom;
      var maxX = left - 1;
      var maxY = top - 1;

      for (var y = top; y < bottom; y++) {
        for (var x = left; x < right; x++) {
          final alphaIndex = (y * width + x) * 4 + 3;
          if (rgba[alphaIndex] <= 12) continue;
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }

      if (maxX < minX || maxY < minY) {
        result.add(cell);
        continue;
      }
      const padding = 2;
      result.add(Rect.fromLTRB(
        math.max(left, minX - padding).toDouble(),
        math.max(top, minY - padding).toDouble(),
        math.min(right, maxX + padding + 1).toDouble(),
        math.min(bottom, maxY + padding + 1).toDouble(),
      ));
    }
    return result;
  }

  void _handleEntityTap(JsonMap entity) {
    if (entity['kind'] == 'ground_pickup') {
      unawaited(_pickUpDroppedItem(stringValue(entity['ground_item_id'])));
      return;
    }
    if (const {'scenery','landmark_action','scene_character','player_action','npc_action','dismiss_npc','item_drop','item_reference'}.contains(entity['kind'])) {
      (widget.onCharacterTap ?? widget.onEntityTap)?.call(entity);
      return;
    }
    final callback = widget.onEntityTap;
    if (callback != null) {
      callback(entity);
      return;
    }
    _showEntitySheet(entity);
  }

  Future<void> _showEntitySheet(JsonMap entity) async {
    if (!mounted) return;
    final movement = _sceneString(entity['movement'], 'blocked');
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                _sceneString(entity['name'], '场景对象'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 10),
              Text(
                'sprite ${_sceneInt(entity['sprite_index'])} · '
                '${_sceneInt(entity['width'], 1)}×${_sceneInt(entity['height'], 1)} 格 · '
                '${_sceneString(entity['facing'], 'S')} · $movement',
              ),
              const SizedBox(height: 6),
              Text(
                '坐标 x=${_sceneInt(entity['x'])}, y=${_sceneInt(entity['y'])}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openSceneSettings() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            4,
            18,
            18 + MediaQuery.viewInsetsOf(sheetContext).bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  '探索设置',
                  style: Theme.of(sheetContext).textTheme.titleLarge,
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _nameController,
                  enabled: !_loading,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) {
                    if (_loading) return;
                    Navigator.of(sheetContext).pop();
                    _generate();
                  },
                  decoration: const InputDecoration(
                    labelText: '场景名称',
                    hintText: '例如：萧家卧房 / 魔兽山脉营地 / 乌坦城坊市',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('显示碰撞 / 可移动区域'),
                  subtitle: const Text('调试角色、障碍与底部可移动范围'),
                  value: _showFootprints,
                  onChanged: (value) {
                    setState(() => _showFootprints = value);
                    setSheetState(() {});
                  },
                ),
                const SizedBox(height: 4),
                if (_statusText.isNotEmpty) ...<Widget>[
                  Text(_statusText, style: Theme.of(sheetContext).textTheme.bodySmall),
                  const SizedBox(height: 8),
                ],
                if (_error != null) ...<Widget>[
                  Text(
                    _error!,
                    style: TextStyle(color: Theme.of(sheetContext).colorScheme.error),
                  ),
                  const SizedBox(height: 8),
                ],
                if (_loading)
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      _cancelGeneration();
                    },
                    icon: const Icon(Icons.close_rounded),
                    label: const Text('取消生成'),
                  )
                else
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      _generate();
                    },
                    icon: const Icon(Icons.auto_awesome_rounded),
                    label: Text(_assetPackage == null ? '生成场景' : '重新生成'),
                  ),
              ],
            ),
          ),
        ),
        );
      },
    );
  }

  List<JsonMap> _visibleSceneInteractions() {
    final payload = widget.controller?.surroundingsData ?? const <String, dynamic>{};
    final visible = _sceneList(payload['visible'])
        .map(_sceneString)
        .where((value) => value.isNotEmpty)
        .toSet();
    final consumed = <String>{
      ..._sceneList(payload['consumed']).map(_sceneString),
      ..._sceneList(payload['claimed']).map(_sceneString),
      ..._sceneList(payload['resolved_encounters']).map(_sceneString),
    };
    return _sceneList(payload['grid_nodes'])
        .map(_sceneMap)
        .where((node) {
          final id = _sceneString(node['id']);
          return id.isNotEmpty && visible.contains(id) &&
              !consumed.contains(id) && !_locallyPickedIds.contains(id);
        })
        .toList(growable: false);
  }

  JsonMap _rewardPreview(JsonMap node) {
    final preview = _sceneMap(node['reward_preview']);
    return preview.isNotEmpty ? preview : _sceneMap(node['reward']);
  }

  String _sceneObjectId(JsonMap object) => _sceneString(
        object['id'] ?? object['scene_object_id'] ?? object['object_id'],
      );

  bool _hasSceneObjectAnchor(JsonMap node) {
    final package = _assetPackage;
    if (package == null) return false;
    final objectId = _sceneString(node['scene_object_id']);
    if (objectId.isEmpty) return false;
    return _sceneList(package['objects'])
        .map(_sceneMap)
        .any((object) => _sceneObjectId(object) == objectId);
  }

  int _stableLootHash(String value) {
    // 31 位滚动哈希：Web/移动端结果一致，也不依赖运行时 Random 状态。
    var hash = 0x345678;
    for (final codeUnit in value.codeUnits) {
      hash = (hash * 31 + codeUnit) & 0x7FFFFFFF;
    }
    return hash;
  }

  double _stableLootUnit(String key) =>
      (_stableLootHash(key) % 1000000) / 999999.0;

  Offset _stableLowerLootLanding(
    JsonMap node, {
    Iterable<Offset> occupied = const <Offset>[],
  }) {
    final package = _assetPackage;
    if (package == null) return Offset.zero;
    final grid = _sceneMap(package['grid']);
    final width = _sceneInt(grid['width'], 32).clamp(1, 200).toInt();
    final height = _sceneInt(grid['height'], 32).clamp(1, 200).toInt();
    final payload = widget.controller?.surroundingsData ?? const <String, dynamic>{};
    final sceneIdentity = _sceneString(
      payload['scene_seed'],
      _sceneString(payload['scene_key'], _loadedSceneId),
    );
    final nodeId = _sceneString(node['id'], _sceneString(node['label'], 'loot'));

    // 场景上半部通常是建筑/背景；把奖励限制在下方可移动带，再吸附到可行走点。
    final minX = math.min(width * .12, 2.0).clamp(.35, width * .45).toDouble();
    final maxX = math.max(width - minX, minX + .1);
    final minY = (height * .56).clamp(.35, height * .82).toDouble();
    final maxY = (height * .90).clamp(minY + .1, height - .25).toDouble();
    final occupiedList = occupied.toList(growable: false);

    for (var attempt = 0; attempt < 32; attempt++) {
      final key = '$sceneIdentity|$nodeId|$attempt';
      final candidate = Offset(
        minX + (maxX - minX) * _stableLootUnit('$key|x'),
        minY + (maxY - minY) * _stableLootUnit('$key|y'),
      );
      final landing = _nearestLootLanding(candidate);
      if (landing.dy < minY - .5 || landing.dy > maxY + .5) continue;
      if (occupiedList.any((position) => (position - landing).distance < 1.15)) {
        continue;
      }
      return landing;
    }

    return _nearestLootLanding(Offset(width * .5, height * .74));
  }

  void _scheduleUnanchoredGroundLootSync() {
    if (_groundLootSyncScheduled || !mounted || _assetPackage == null) return;
    _groundLootSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _groundLootSyncScheduled = false;
      if (!mounted || _assetPackage == null) return;

      final additions = <String, _SceneGroundLoot>{};
      final occupied = <Offset>[
        ..._groundLoot.values.map((loot) => loot.position),
      ];
      for (final node in _visibleSceneInteractions()) {
        if (!boolValue(node['collectible']) || _hasSceneObjectAnchor(node)) continue;
        final id = _sceneString(node['id']);
        if (id.isEmpty || _groundLoot.containsKey(id) ||
            _locallyPickedIds.contains(id)) {
          continue;
        }
        final position = _stableLowerLootLanding(node, occupied: occupied);
        additions[id] = _SceneGroundLoot(node: node, position: position);
        occupied.add(position);
      }
      if (additions.isNotEmpty) {
        setState(() => _groundLoot.addAll(additions));
      }
    });
  }

  Map<String, int> _inventoryAmounts() {
    final inventory = widget.controller?.inventory;
    if (inventory == null) return <String, int>{};
    final amounts = <String, int>{};
    for (final item in <NovelInventoryItem>[
      ...inventory.storyItems,
      ...inventory.consumables,
    ]) {
      final name = item.name.trim();
      if (name.isEmpty) continue;
      amounts.update(name, (value) => value + item.quantity,
          ifAbsent: () => item.quantity);
    }
    return amounts;
  }

  void _pickupFeedback(NovelHudEvent event) {
    if (!mounted) return;
    final id = event.id;
    setState(() {
      _pickupNotices.add(event);
      if (_pickupNotices.length > 3) _pickupNotices.removeAt(0);
    });
    late final Timer timer;
    timer = Timer(const Duration(seconds: 3), () {
      _pickupNoticeTimers.remove(timer);
      if (mounted) {
        setState(() => _pickupNotices.removeWhere((notice) => notice.id == id));
      }
    });
    _pickupNoticeTimers.add(timer);
  }

  Offset _nearestLootLanding(Offset point) {
    final package = _assetPackage;
    if (package == null) return point;
    final grid = _sceneMap(package['grid']);
    final gridWidth = _sceneInt(grid['width'], 32).clamp(1, 200).toInt();
    final gridHeight = _sceneInt(grid['height'], 32).clamp(1, 200).toInt();
    final mask = BeachWalkMask.parse(_sceneMap(package['floor'])['street']);
    if (mask != null) return mask.nearest(point, gridWidth, gridHeight);
    final objects = _sceneList(package['objects'])
        .map(_sceneMap)
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
    return _nearestSceneWalkable(
      point,
      gridWidth,
      gridHeight,
      objects,
      .28,
    );
  }

  Offset _groundLootLandingForNode(
    JsonMap node,
    Offset fallback, {
    Iterable<Offset> occupied = const <Offset>[],
  }) {
    if (_assetPackage == null) return fallback;

    final objectId = _sceneString(node['scene_object_id']);
    final objects = _sceneList(_assetPackage?['objects'])
        .map(_sceneMap)
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
    final object = objects
        .where((item) => _sceneObjectId(item) == objectId)
        .firstOrNull;
    if (object != null) {
      final left = _sceneNum(object['x']);
      final top = _sceneNum(object['y']);
      final width = math.max(1.0, _sceneNum(object['width'], 1));
      final height = math.max(1.0, _sceneNum(object['height'], 1));

      // 调查标记和掉落物使用同一个“物体中心 -> 最近可行走点”锚点，
      // 这样调查后不会跳到另一个随机位置，同时仍保证角色能够走到。
      return _nearestLootLanding(
        Offset(left + width / 2, top + height / 2),
      );
    }

    // 没有场景锚点的系统奖励，才在下方可移动区域内稳定随机生成。
    return _stableLowerLootLanding(node, occupied: occupied);
  }

  Future<void> _revealSceneNode(JsonMap node, Offset groundPosition) async {
    final id = _sceneString(node['id']);
    if (id.isEmpty || _sceneActionRunning) return;

    if (boolValue(node['collectible'])) {
      final occupied = _groundLoot.values.map((loot) => loot.position).toList();
      setState(() {
        _groundLoot[id] = _SceneGroundLoot(
          node: node,
          position: _groundLootLandingForNode(
            node,
            groundPosition,
            occupied: occupied,
          ),
        );
      });
      return;
    }

    final beforeCollectibles = _visibleSceneInteractions()
        .where((entry) => boolValue(entry['collectible']))
        .map((entry) => _sceneString(entry['id']))
        .toSet();
    final investigated = await _interactWithSceneNode(node);
    if (!investigated || !mounted) return;
    final revealed = _visibleSceneInteractions()
        .where((entry) => boolValue(entry['collectible']) &&
            !beforeCollectibles.contains(_sceneString(entry['id'])))
        .toList(growable: false);

    if (revealed.isNotEmpty) {
      final occupied = _groundLoot.values.map((loot) => loot.position).toList();
      final additions = <String, _SceneGroundLoot>{};
      for (final entry in revealed) {
        final newId = _sceneString(entry['id']);
        if (newId.isEmpty) continue;
        final position = _groundLootLandingForNode(
          entry,
          groundPosition,
          occupied: occupied,
        );
        additions[newId] = _SceneGroundLoot(node: entry, position: position);
        occupied.add(position);
      }
      setState(() {
        _groundLoot.addAll(additions);
      });
    }
  }

  void _pickupError(Object error) {
    _pickupFeedback(NovelHudEvent(
      id: ++_pickupNoticeSerial, kind: 'pickup_error', tone: 'warning',
      title: error is NovelBackendException ? error.message : '拾取未确认，请稍后重试',
    ));
  }

  Future<void> _pickUpDroppedItem(String id) async {
    final controller = widget.controller;
    if (controller == null || _sceneActionRunning || id.isEmpty) return;
    final origin = _loadedSceneIdentity;
    setState(() => _sceneActionRunning = true);
    try {
      final before = _inventoryAmounts();
      final result = await controller.performSceneInteraction(
        action: 'pickup', groundItemId: id,
      );
      if (!mounted || origin != _loadedSceneIdentity) return;
      final gained = _inventoryGains(before);
      if (gained.isNotEmpty) {
        _pickupFeedback(NovelHudEvent.pickup(++_pickupNoticeSerial, gained));
      } else if (result['ground_items'] is List &&
          !asJsonList(result['ground_items']).any((g) => g['id'] == id)) {
        _pickupFeedback(NovelHudEvent(
          id: ++_pickupNoticeSerial, kind: 'inventory',
          title: stringValue(result['summary'], '拾取成功'),
        ));
      } else {
        _pickupError(const NovelBackendException('拾取尚未确认，请重试'));
      }
    } catch (error) {
      if (mounted && origin == _loadedSceneIdentity) _pickupError(error);
    } finally {
      if (mounted) setState(() => _sceneActionRunning = false);
    }
  }

  List<MapEntry<String, int>> _inventoryGains(Map<String, int> before) => [
    for (final entry in _inventoryAmounts().entries)
      if (entry.value > (before[entry.key] ?? 0))
        MapEntry(entry.key, entry.value - (before[entry.key] ?? 0)),
  ];

  Future<void> _pickUpSceneLoot(JsonMap node) async {
    final controller = widget.controller;
    final id = _sceneString(node['id']);
    if (controller == null || id.isEmpty ||
        !_groundLoot.containsKey(id) || _sceneActionRunning) {
      return;
    }
    final origin = _loadedSceneIdentity;
    setState(() => _sceneActionRunning = true);
    try {
      final before = _inventoryAmounts();
      final result = await controller.claimSurroundReward(id);
      if (!mounted || origin != _loadedSceneIdentity) return;
      final gained = _inventoryGains(before);
      final event = _sceneMap(result['event']);
      final confirmed = [result['claimed'], result['consumed'], event['claimed']]
          .any((ids) => _sceneList(ids).map(_sceneString).contains(id));
      if (!confirmed && gained.isEmpty) {
        _pickupError(const NovelBackendException('拾取尚未确认，请重试'));
        return;
      }
      setState(() {
        _groundLoot.remove(id);
        _locallyPickedIds.add(id);
        _statusText = '';
      });
      if (gained.isEmpty) {
        final claimedReward = _sceneMap(result['reward']);
        final preview = claimedReward.isNotEmpty
            ? claimedReward
            : _rewardPreview(node);
        final itemType = _sceneString(
          preview['item_type'] ?? preview['type'],
        ).toLowerCase();
        final reveal = _sceneMap(preview['reveal']);
        final displayReward = itemType == 'blind_box' && reveal.isNotEmpty
            ? reveal
            : preview;
        final displayName = _sceneString(
          displayReward['name'],
          _sceneString(node['label'], '物品'),
        );
        final displayQuantity = math.max(
          1,
          _sceneInt(
            displayReward['quantity'],
            _sceneInt(displayReward['score'], 1),
          ),
        );
        gained.add(MapEntry(
          itemType == 'blind_box' && reveal.isNotEmpty
              ? '福袋 → $displayName'
              : displayName,
          displayQuantity,
        ));
      }
      _pickupFeedback(NovelHudEvent.pickup(++_pickupNoticeSerial, gained));
    } catch (error) {
      if (mounted && origin == _loadedSceneIdentity) _pickupError(error);
    } finally {
      if (mounted) setState(() => _sceneActionRunning = false);
    }
  }

  ui.Image? _preparedFloor;
  String _preparedFloorUrl = '';

  Future<dynamic> _loadFloor(String url) async {
    if (url == _preparedFloorUrl && _preparedFloor != null) return _preparedFloor!.clone();
    return _loadUiImage(url);
  }

  Future<void> _enterDoor(List<JsonMap> options) async {
    final c = widget.controller;
    final backend = widget.backend;
    if (c == null || backend is! NovelDoorBackend || _sceneActionRunning ||
        options.isEmpty || !c.canRequestSceneMove || c.isSceneTalking) return;
    final source = c.sceneMap.currentSceneId;
    setState(() => _sceneActionRunning = true);
    final nav = Navigator.of(context, rootNavigator: true);
    DialogRoute<void>? loading;
    String? failure;
    try {
      final door = options.length == 1 ? options.first : await showModalBottomSheet<JsonMap>(
        context: context, useRootNavigator: true, useSafeArea: true,
        backgroundColor: const Color(0xf21a252c),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
        builder: (sheet) => SafeArea(child: ListView(shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          children: [
            Center(child: Container(width: 32, height: 3, color: Colors.white30)),
            const Padding(padding: EdgeInsets.fromLTRB(16, 19, 16, 12),
              child: Text('选择入口', style: TextStyle(color: Colors.white70, fontSize: 13, letterSpacing: 2))),
            for (final option in options)
              ListTile(
                leading: const Icon(Icons.meeting_room_outlined, color: Colors.white70),
                title: Text(_sceneString(option['name']), style: const TextStyle(color: Colors.white)),
                trailing: const Icon(Icons.chevron_right, color: Colors.white54),
                onTap: () => Navigator.pop(sheet, option),
              ),
          ])),
      );
      if (!mounted || door == null || c.sceneMap.currentSceneId != source) return;
      final target = _sceneString(door['target']);
      final name = _sceneString(door['name']);
      loading = DialogRoute<void>(
        context: context, barrierDismissible: false, barrierColor: Colors.black54,
        builder: (_) => const PopScope(canPop: false, child: Material(
          type: MaterialType.transparency,
          child: NovelBrewingOverlay(label: '场景加载中'),
        )),
      );
      unawaited(nav.push(loading));
      final service = backend as NovelDoorBackend;
      final prepared = await service.doorMove(c.sessionId, source, door, 'prepare');
      if (!mounted || source != c.sceneMap.currentSceneId) return;
      var floorUrl = _sceneString(prepared['floor_url']);
      if (prepared['ready'] != true) {
        var task = prepared;
        if (_sceneString(task['task_id']).isEmpty) {
          task = await backend.createSceneAssetTask(name: name, sceneId: target, sessionId: c.sessionId);
        }
        final id = _sceneString(task['task_id']);
        final deadline = DateTime.now().add(const Duration(minutes: 5));
        while (task['status'] != 'completed') {
          if (!mounted || source != c.sceneMap.currentSceneId) return;
          if (id.isEmpty || const ['failed','cancelled','canceled'].contains(task['status'])) {
            throw NovelBackendException(_sceneString(task['error'], '场景生成失败，请重试'));
          }
          if (DateTime.now().isAfter(deadline)) throw const NovelBackendException('场景准备超时，请稍后再试');
          await Future<void>.delayed(const Duration(seconds: 1));
          task = await backend.fetchSceneAssetTaskResult(id);
        }
        floorUrl = _sceneString(_sceneMap(_sceneMap(task['asset_package'])['floor'])['url']);
      }
      if (floorUrl.isEmpty) throw const NovelBackendException('缺少场景图片，请稍后重试');
      if (!mounted || source != c.sceneMap.currentSceneId) return;
      _preparedFloorUrl = floorUrl;
      _preparedFloor = await _loadUiImage(floorUrl).timeout(const Duration(seconds: 45)) as ui.Image;
      if (!mounted || source != c.sceneMap.currentSceneId) return;
      final result = await service.doorMove(c.sessionId, source, door, 'commit');
      if (result['scene_id'] != target) throw const NovelBackendException('入口已变化，请重新选择');
      for (var i = 0; mounted && i < 4 && c.sceneMap.currentSceneId != target; i++) {
        await c.refreshSceneMap(force: true);
        if (c.sceneMap.currentSceneId != target) await Future<void>.delayed(const Duration(milliseconds: 400));
      }
      if (!mounted) return;
      if (c.sceneMap.currentSceneId != target) throw const NovelBackendException('位置已更新，请刷新场景');
      await _syncAuthoritativeScene();
      for (var i = 0; mounted && _loadedSceneId != target && _loading && i < 300; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      if (mounted && _loadedSceneId != target) throw NovelBackendException(_error ?? '场景加载超时，请刷新');
      if (mounted) unawaited(c.refreshSceneExplorationState(forceMap: false));
    } catch (e) {
      failure = e is NovelBackendException ? e.message : '$e';
    } finally {
      _preparedFloor?.dispose();
      _preparedFloor = null;
      _preparedFloorUrl = '';
      if (loading != null && loading.isActive) nav.removeRoute(loading);
      if (mounted) {
        setState(() => _sceneActionRunning = false);
        if (failure != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failure)));
      }
    }
  }

  Future<void> _moveThroughScene(NovelSceneMapNode target) async {
    final controller = widget.controller;
    if (controller == null || _sceneActionRunning) return;
    setState(() {
      _sceneActionRunning = true;
      _error = null;
      _statusText = '正在确认前往${target.name}的路线…';
    });
    try {
      final accepted = await controller.requestSceneMove(target);
      if (!mounted) return;
      setState(() {
        _statusText = accepted ? '正在前往${target.name}…' : '';
        _error = accepted ? null : controller.sceneMoveError;
      });
    } finally {
      if (mounted) setState(() => _sceneActionRunning = false);
    }
  }

  Future<bool> _interactWithSceneNode(JsonMap node) async {
    final controller = widget.controller;
    final nodeId = _sceneString(node['id']);
    if (controller == null || nodeId.isEmpty || _sceneActionRunning) return false;
    final label = _sceneString(node['label'], '场景线索');
    setState(() {
      _sceneActionRunning = true;
      _error = null;
      _statusText = '正在处理：$label';
    });
    try {
      final encounter = _sceneMap(node['encounter']);
      if (encounter.isNotEmpty) {
        await controller.startSurroundEncounter(
          nodeId: nodeId,
          targetName: _sceneString(encounter['name'], label),
        );
      } else {
        await controller.investigateSurroundNode(nodeId);
      }
      if (mounted) setState(() => _statusText = '$label：已处理');
      return true;
    } catch (error) {
      if (!mounted) return false;
      setState(() {
        _error = controller.surroundingsError.isNotEmpty
            ? controller.surroundingsError
            : '$error';
      });
      return false;
    } finally {
      if (mounted) setState(() => _sceneActionRunning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final package = _assetPackage;
    final images = _images;
    final node=widget.controller?.sceneMap.currentScene;
    final world=widget.controller?.world;
    final preview=node!=null && node.imageUrl.trim().isNotEmpty ? node.imageUrl.trim()
        : node!=null && node.sceneId.isNotEmpty && world?.currentSceneId==node.sceneId
            ? world!.backgroundUrl.trim() : '';
    final hasScene = package != null && images != null && images.floor != null;
    if (_lastReportedHasScene != hasScene) {
      _lastReportedHasScene = hasScene;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onSceneLoadedChanged?.call(hasScene);
      });
    }

    final weatherKey = widget.controller?.world.weather ?? '';
    final weatherEffect = widget.weatherOverride ?? novelWeatherEffectFromKey(weatherKey);
    final clock = widget.controller?.storyClock;
    final staticLighting = _sceneMap(_sceneMap(package?['floor'])['lighting'])['status'] == 'static';
    final period = widget.timePeriod?.name ?? widget.controller?.effectiveWorldTimePeriodKey ?? 'noon';
    final environmentNightMix = novelSceneNightMix(
      periodKey: period,
      minuteOfDay: widget.timePeriod == null && clock?.timePrecision == 'clock'
          ? clock?.minuteOfDay : null,
    );

    final nightMix=staticLighting?0.0:environmentNightMix;
    Widget content = Stack(
      fit: StackFit.expand,
      children: <Widget>[
        if (!hasScene) const ColoredBox(color: Colors.black),
        if (!hasScene && preview.isNotEmpty && !_loading)
          Image(image:preview.startsWith('assets/')?AssetImage(preview) as ImageProvider:NetworkImage(preview),
            fit:BoxFit.cover,errorBuilder:(_,__,___)=>const ColoredBox(color:Color(0xff182535))),

        // 🌟 关键：用 IgnorePointer 保证底层画布不会吞掉问号的点击
        if (hasScene) Positioned.fill(
          child: IgnorePointer(
            ignoring: false, // 保证底下的移动和画布正常，但允许事件向上冒泡
            child: _SceneAssetCanvas(
              key: widget.developerControls?._canvas,
              assetPackage: package,
              crowdGame: widget.controller,
              replaying: widget.replay != null,
              stageScreen: widget.stageScreen,
              dialogueCamera: widget.dialogueCamera,
              crowdWeather: weatherEffect.name,
              sceneName: widget.controller?.sceneMap.currentScene.name ?? widget.initialSceneName,
              floorImage: images.floor,
              nightFloorImage: images.nightFloor,
              nightMix: nightMix,
              environmentNightMix:environmentNightMix, environmentPeriod:period,
              environmentWeather:widget.nativeWeatherEnabled?weatherEffect.name:'none',
              onNativeEnvironment:(active){
                if(mounted && _nativeWeatherActive!=active){
                  setState(()=>_nativeWeatherActive=active);
                  widget.onNativeWeatherChanged?.call(active);
                }
              },
              speechEnabled: widget.speechEnabled && !_sceneActionRunning,
              renderExploration: widget.movementEnabled || widget.keepMapVisible,
              worldPaused: widget.worldPaused,
              movementEnabled: widget.movementEnabled && (widget.controller?.protagonistHp ?? 100) > 0 && widget.controller?.isSurvivalActionBusy != true,
              movementSpeedMultiplier: widget.controller?.survivalMovementMultiplier ?? 1.0,
              textInputFocusNode: widget.textInputFocusNode,
              nearbySpeech: widget.nearbySpeech,
              keyboardMovementEnabled: widget.movementEnabled && widget.keyboardMovementEnabled && (!widget.asLayer || widget.canExitStory),
              atlasImage: images.atlas,
              stripImage: images.strip,
              spriteImages: images.sprites,
              playerImage: images.player,
              playerPortraitUrl: _sceneString(_currentPlayerAsset()['portrait_url'],
                  images.isFallbackPlayer ? '' : _loadedPlayerUrl),
              actorActivities: widget.controller?.actorActivities ?? const {},
              npcVitals: widget.controller?.npcVitals ?? const {},
              playerPose: widget.controller?.playerScenePose ?? 'stand',
              playerPoseAssets: widget.controller?.playerPoseAssets ?? <String,dynamic>{},
              onPlayerMoveRequested: () {
                final c = widget.controller;
                if (c != null && c.playerScenePose == 'crouch' && !c.isSurvivalActionBusy) {
                  unawaited(c.performSurvivalAction('stand').catchError((Object _) {}));
                }
              },
              isFallbackPlayer: images.isFallbackPlayer,
              spriteRects: images.spriteRects,
              showFootprints: _showFootprints,
              onEntityTap: _handleEntityTap,
              loadRegions: widget.loadRegions,
              stage: widget.stage,
              sceneCharacters: widget.sceneCharacters,
              onSpatialSnapshot: widget.replay?.snapshot ?? widget.controller?.recordSceneSpatialSnapshot,
              onMotionFinished: widget.controller?.acknowledgeSceneCharacterMotion,
              isStoryActive: !widget.canExitStory || widget.stage != null,
              canExitStory: widget.canExitStory,
              onExitStoryTriggered: widget.onExitStoryTriggered ?? () {},
              joystickIntent: widget.joystickIntent,
              joystickActive: widget.joystickActive,
              navigationTargets:
                  widget.controller?.currentSceneNavigationTargets ??
                      const <NovelSceneMapNode>[],
              interactionNodes: _visibleSceneInteractions(),
              groundLoot: _groundLoot,
              navigationEnabled: widget.controller?.canRequestSceneMove == true &&
                  !_sceneActionRunning,
              interactionEnabled: widget.movementEnabled && !_sceneActionRunning,
              doors: _sceneList(widget.controller?.sceneMapPayload['building_entries']).map(_sceneMap).toList(),
              onDoor: _enterDoor,
              onStreetInset: widget.onStreetInset,
              onNavigationTarget: _moveThroughScene,
              onRevealInteraction: _revealSceneNode,
              onPickUpLoot: _pickUpSceneLoot,
            ),
          ),
        ),

        // 【新增】：独立的天气特效层
        // 去掉了不存在的 timePeriod 参数，解决编译报错
        if (!_nativeWeatherActive && widget.showWeather && hasScene && widget.controller != null && weatherEffect != NovelWeatherEffect.none)
          Positioned.fill(
            child: IgnorePointer(
              child: NovelWeatherOverlay(
                effect: weatherEffect,
              ),
            ),
          ),

        if (_pickupNotices.isNotEmpty)
          NovelHudEventOverlay(
            key: ValueKey(_pickupNotices.last.id),
            event: _pickupNotices.last,
          ),
        if (!hasScene && _loading)
          Positioned.fill(child:AbsorbPointer(child:ColoredBox(
            color:const Color(0xff111315),child:NovelBrewingOverlay(label:_statusText)))),
        if (!hasScene && !_loading && _error != null)
          Positioned(
            left: 0,
            right: 0,
            top: widget.asLayer ? MediaQuery.paddingOf(context).top + 115 : 64,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(.55),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (_loading) ...<Widget>[
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Flexible(
                      child: Text(
                        _loading
                            ? (_statusText.isNotEmpty ? _statusText : '正在生成场景…')
                            : _openingError ?? '场景载入失败 请重试',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 12),
                      ),
                    ),
                    if(widget.controller!=null && !_loading)
                      TextButton(onPressed:_retryScene,child:const Text('重新载入')),
                  ],
                ),
              ),
            ),
          ),

        if (!widget.asLayer)
          SafeArea(
            child: Stack(
              children: <Widget>[
                Positioned(
                  left: 12,
                  top: 8,
                  child: _GlassSceneButton(
                    tooltip: '返回',
                    icon: Icons.arrow_back_rounded,
                    onPressed: () => Navigator.maybePop(context),
                  ),
                ),
                Positioned(
                  right: 12,
                  top: 8,
                  child: _GlassSceneButton(
                    tooltip: '探索设置',
                    icon: _loading ? Icons.hourglass_top_rounded : Icons.settings_rounded,
                    onPressed: _openSceneSettings,
                  ),
                ),
              ],
            ),
          ),
      ],
    );

    if (widget.asLayer) return content;

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: content,
    );
  }
}

class _GlassSceneButton extends StatelessWidget {
  const _GlassSceneButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0x990C0E10),
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, color: Colors.white),
      ),
    );
  }
}

class _PreparedSceneAtlas {
  const _PreparedSceneAtlas({
    required this.image,
    required this.spriteRects,
  });

  final dynamic image;
  final List<Rect> spriteRects;
}

class _SceneSampledKeySpec {
  const _SceneSampledKeySpec({
    required this.enabled,
    required this.adaptiveBorderKey,
    required this.keyColor,
    required this.tolerance,
    required this.softTolerance,
    required this.defringe,
  });

  final bool enabled;
  final bool adaptiveBorderKey;
  final _SceneRgb keyColor;
  final double tolerance;
  final double softTolerance;
  final bool defringe;

  factory _SceneSampledKeySpec.fromSheet(JsonMap sheet) {
    final mode = _sceneString(sheet['background_mode']).toLowerCase();
    final sheetMode = _sceneString(sheet['mode']).toLowerCase();
    final keying = _sceneMap(sheet['keying']);
    final keyMode = _sceneString(keying['mode'], 'auto').toLowerCase();
    final newAdaptive =
        mode == 'border_flood_key' && keyMode == 'adaptive_border_flood';
    final legacyFixed = mode == 'fixed_flood_key' && keyMode == 'flood_fill';
    final legacySampled = mode == 'sampled_key';
    // Building strips always use adaptive border learning, including packages
    // generated by the immediately previous fixed-#FF00FF version. This means an
    // already-paid strip does not need to be regenerated just because Krea returned
    // pink instead of the literal requested hex.
    final adaptiveBorderKey = newAdaptive || (sheetMode == 'strip' && legacyFixed);
    final rawTolerance = _sceneNum(
      keying['tolerance'],
      adaptiveBorderKey ? 48 : 52,
    ).clamp(1, 255).toDouble();
    final tolerance = adaptiveBorderKey ? math.max(48.0, rawTolerance) : rawTolerance;
    final rawSoftTolerance = _sceneNum(
      keying['soft_tolerance'],
      adaptiveBorderKey ? 78 : tolerance * 1.35,
    ).clamp(tolerance + 1, 441).toDouble();
    final softTolerance = adaptiveBorderKey
        ? math.max(78.0, rawSoftTolerance)
        : rawSoftTolerance;
    return _SceneSampledKeySpec(
      enabled: adaptiveBorderKey || legacyFixed || legacySampled,
      adaptiveBorderKey: adaptiveBorderKey,
      keyColor: _parseSceneKeyColor(
        _sceneString(
          keying['key_color_hint'],
          _sceneString(keying['key_color'], '#FF00FF'),
        ),
      ),
      tolerance: tolerance,
      softTolerance: softTolerance,
      defringe: keying['defringe'] != false,
    );
  }
}

_SceneRgb _parseSceneKeyColor(String value) {
  final raw = value.trim().replaceFirst('#', '');
  if (RegExp(r'^[0-9A-Fa-f]{6}$').hasMatch(raw)) {
    return _SceneRgb(
      int.parse(raw.substring(0, 2), radix: 16),
      int.parse(raw.substring(2, 4), radix: 16),
      int.parse(raw.substring(4, 6), radix: 16),
    );
  }
  return const _SceneRgb(255, 0, 255);
}

class _ScenePixelCell {
  const _ScenePixelCell(this.left, this.top, this.right, this.bottom);

  final int left;
  final int top;
  final int right;
  final int bottom;
}

class _SceneRgb {
  const _SceneRgb(this.r, this.g, this.b);

  final int r;
  final int g;
  final int b;
}

class _LoadedSceneImages {
  _LoadedSceneImages({
    required this.floor,
    required this.atlas,
    required this.strip,
    required this.sprites,
    required this.player,
    required this.isFallbackPlayer, // ✨ 新增：是否为默认头像标识
    required this.spriteRects,
  });

  final dynamic floor;
  dynamic nightFloor;
  final dynamic atlas;
  final dynamic strip;
  final List<dynamic> sprites;
  dynamic player;
  bool isFallbackPlayer; // ✨ 新增
  final List<Rect> spriteRects;

  void dispose() {
    _disposeUiImage(floor);
    _disposeUiImage(nightFloor);
    _disposeUiImage(atlas);
    _disposeUiImage(strip);
    for (final image in sprites) {
      _disposeUiImage(image);
    }
    _disposeUiImage(player);
  }
}

Future<dynamic> _loadCharacterUiImage(String url, {bool pixel = true}) async {
  var source = await _loadUiImage(url);
  try {
    source = await softenNovelSceneMatte(source);
    source = await trimNovelSceneCharacterPadding(source);
    return pixel ? await finePixelCharacter(source) : source;
  }
  catch (_) { return source; }
}

Future<dynamic> _loadUiImage(String url) async {
  if (url.startsWith(ItemModelRaster.prefix)) {
    final codec = await instantiateImageCodec(await ItemModelRaster.png(url));
    try { return (await codec.getNextFrame()).image; } finally { codec.dispose(); }
  }

  // ✨ 新增：支持读取本地 assets 兜底头像
  if (url.startsWith('assets/')) {
    final completer = Completer<dynamic>();
    final stream = AssetImage(url).resolve(ImageConfiguration.empty);
    late ImageStreamListener listener;
    listener = ImageStreamListener((info, _) {
      stream.removeListener(listener);
      completer.complete(info.image.clone());
    }, onError: (e, s) {
      stream.removeListener(listener);
      completer.completeError(e);
    });
    stream.addListener(listener);
    return completer.future;
  }

  // 原有网络图片逻辑
  final file = await DefaultCacheManager().getSingleFile(url);
  final bytes = await file.readAsBytes();
  if (bytes.isEmpty) {
    throw NovelBackendException('图片为空：$url');
  }
  final codec = await instantiateImageCodec(Uint8List.fromList(bytes));
  try {
    final frame = await codec.getNextFrame();
    return frame.image;
  } finally {
    codec.dispose();
  }
}

// 单个共享的 Random 实例：dust 粒子/掉落物散布不需要每次调用都重新播种一个
// Random（这本身就有开销），尤其是行走时每次踩地都会触发一次，复用同一个
// 生成器更省、也更符合"一次构造多次使用"的惯例。
final math.Random _sceneRandom = math.Random();

void _disposeUiImage(dynamic image) {
  if (image == null) return;
  try {
    image.dispose();
  } catch (_) {}
}

Rect _atlasCellRect(int index, int width, int height, int cols, int rows) {
  final row = index ~/ cols;
  final col = index % cols;
  final x0 = (col * width / cols).round();
  final x1 = ((col + 1) * width / cols).round();
  final y0 = (row * height / rows).round();
  final y1 = ((row + 1) * height / rows).round();
  return Rect.fromLTRB(x0.toDouble(), y0.toDouble(), x1.toDouble(), y1.toDouble());
}

class _SceneAssetCanvas extends StatefulWidget {
  const _SceneAssetCanvas({
    super.key,
    required this.crowdGame,
    required this.replaying,
    this.stageScreen,
    this.dialogueCamera = true,
    required this.crowdWeather,
    required this.assetPackage,
    required this.sceneName,
    required this.floorImage,
    required this.nightFloorImage,
    required this.nightMix,
    required this.actorActivities,
    required this.npcVitals,
    this.environmentNightMix=0, this.environmentPeriod='noon',
    this.environmentWeather="none",
    this.onNativeEnvironment,
    required this.speechEnabled,
    required this.keyboardMovementEnabled,
    this.textInputFocusNode,
    this.nearbySpeech = false,
    required this.movementEnabled,
    required this.renderExploration,
    required this.worldPaused,
    this.movementSpeedMultiplier = 1.0,
    required this.atlasImage,
    required this.stripImage,
    required this.spriteImages,
    required this.playerImage,
    required this.playerPortraitUrl,
    this.playerPose = 'stand',
    this.playerPoseAssets = const <String,dynamic>{},
    this.onPlayerMoveRequested,
    required this.isFallbackPlayer,
    required this.spriteRects,
    required this.showFootprints,
    required this.onEntityTap,
    required this.loadRegions,
    this.stage,
    this.sceneCharacters = const <JsonMap>[],
    required this.isStoryActive,
    required this.canExitStory,
    required this.onExitStoryTriggered,
    required this.navigationTargets,
    required this.interactionNodes,
    required this.groundLoot,
    required this.navigationEnabled,
    required this.interactionEnabled,
    required this.doors,
    required this.onDoor,
    this.onStreetInset,
    required this.onNavigationTarget,
    required this.onRevealInteraction,
    required this.onPickUpLoot,
    this.joystickIntent,
    this.joystickActive,
    this.onSpatialSnapshot,
    this.onMotionFinished,
  });

  final ValueChanged<JsonMap>? onSpatialSnapshot;
  final ValueChanged<JsonMap>? onMotionFinished;
  final JsonMap assetPackage;
  final String sceneName;
  final NovelGameController? crowdGame;
  final bool replaying;
  final StageScreen? stageScreen;
  final bool dialogueCamera;
  final String crowdWeather;
  final dynamic floorImage;
  final dynamic nightFloorImage;
  final double nightMix;
  final Map<String,String> actorActivities;
  final JsonMap npcVitals;
  final double environmentNightMix;
  final String environmentPeriod;
  final String environmentWeather;
  final ValueChanged<bool>? onNativeEnvironment;
  final bool speechEnabled;
  final bool keyboardMovementEnabled;
  final FocusNode? textInputFocusNode;
  final bool nearbySpeech;
  final bool movementEnabled;
  final bool renderExploration;
  final bool worldPaused;
  final double movementSpeedMultiplier;
  final dynamic atlasImage;
  final dynamic stripImage;
  final List<dynamic> spriteImages;
  final dynamic playerImage;
  final String playerPortraitUrl;
  final String playerPose;
  final JsonMap playerPoseAssets;
  final VoidCallback? onPlayerMoveRequested;
  final bool isFallbackPlayer;
  final List<Rect> spriteRects;
  final bool showFootprints;
  final ValueChanged<JsonMap> onEntityTap;
  final Future<JsonMap> Function(String)? loadRegions;
  final NovelStagePlan? stage;
  final List<JsonMap> sceneCharacters;
  final bool isStoryActive;
  final bool canExitStory;
  final VoidCallback onExitStoryTriggered;
  final List<NovelSceneMapNode> navigationTargets;
  final List<JsonMap> interactionNodes;
  final Map<String, _SceneGroundLoot> groundLoot;
  final bool navigationEnabled;
  final bool interactionEnabled;
  final List<JsonMap> doors;
  final ValueChanged<List<JsonMap>> onDoor;
  final ValueChanged<double>? onStreetInset;
  final ValueChanged<NovelSceneMapNode> onNavigationTarget;
  final Future<void> Function(JsonMap, Offset) onRevealInteraction;
  final Future<void> Function(JsonMap) onPickUpLoot;
  final ValueNotifier<Offset>? joystickIntent;
  final ValueNotifier<bool>? joystickActive;

  @override
  State<_SceneAssetCanvas> createState() => _SceneAssetCanvasState();
}

Rect _groundItemRect(_IsoMetrics metrics, JsonMap ground) {
  final foot=metrics.project(doubleValue(ground['x'])*metrics.gridWidth,doubleValue(ground['y'])*metrics.gridHeight);
  final width=(metrics.tileWidth*.78).clamp(23.0,38.0);
  return Rect.fromLTWH(foot.dx-width/2,foot.dy-width,width,width);
}

class _SceneAssetCanvasState extends State<_SceneAssetCanvas> with WidgetsBindingObserver {
  final Map<String,dynamic> _groundItemImages = {};
  final Set<String> _groundImagesLoading = {};
  List<JsonMap> get _paintedGroundItems {
    final visible = widget.interactionNodes.map((n) => stringValue(n['id'])).toSet();
    return [
      ...asJsonList(novelSceneGroundItems.value['items']).where((g) => g['scene_id']==widget.assetPackage['scene_id']),
      for (final entry in widget.groundLoot.entries) if (visible.contains(entry.key))
        {'id':'explore:${entry.key}','x':entry.value.position.dx/_gridWidth,'y':entry.value.position.dy/_gridHeight,
          'item':{..._sceneMap(entry.value.node['reward_preview']),..._sceneMap(entry.value.node['reward']),
            'name':stringValue(entry.value.node['label'],'物品')}},
    ];
  }
  void _syncGroundItemImages() {
    for (final ground in _paintedGroundItems) {
      final item=NovelInventoryItem.fromJson(asJsonMap(ground['item']));
      final source=item.visualAsset;
      if (source.isEmpty || _groundItemImages.containsKey(source) || !_groundImagesLoading.add(source)) continue;
      unawaited(() async {
        try {
          final image=await _loadUiImage(source);
          if (!mounted) { _disposeUiImage(image); return; }
          setState(() => _groundItemImages[source]=image);
        } catch (_) {} finally { _groundImagesLoading.remove(source); }
      }());
    }
  }
  final GlobalKey _itemDropCanvasKey = GlobalKey();
  void _onGroundItemsChanged() { if (mounted) { _syncGroundItemImages(); setState(() {}); } }

  bool _playerActionsVisible = false;
  String _visualPlayerPose = 'stand';
  dynamic _visualPlayerPoseImage;
  String _previousPlayerPose = 'stand';
  dynamic _previousPlayerPoseImage;
  double _playerPoseMix = 1;
  void _syncPlayerVisualPose() {
    final nextPose = widget.playerPose;
    final nextImage = nextPose == 'stand' ? null : _playerPoseImage;
    if (_visualPlayerPose == nextPose && identical(_visualPlayerPoseImage,nextImage)) return;
    if (_playerPoseMix < 1 && nextPose == _previousPlayerPose && identical(nextImage,_previousPlayerPoseImage)) {
      // Reverse an interrupted blend (for example cancelling sleep) without a pop.
      _previousPlayerPose = _visualPlayerPose;
      _previousPlayerPoseImage = _visualPlayerPoseImage;
      _visualPlayerPose = nextPose;
      _visualPlayerPoseImage = nextImage;
      _playerPoseMix = 1-_playerPoseMix;
      return;
    }
    _previousPlayerPose = _visualPlayerPose;
    _previousPlayerPoseImage = _visualPlayerPoseImage;
    _visualPlayerPose = nextPose;
    _visualPlayerPoseImage = nextImage;
    _playerPoseMix = 0;
  }

  final Map<String,dynamic> _playerPoseCache = {};
  final Set<String> _playerPosesLoading = {};
  String _playerPoseUrl(String pose) => novelScenePoseUrl(
    widget.playerPortraitUrl, pose, widget.playerPoseAssets,
  );

  dynamic get _playerPoseImage => _playerPoseCache[_playerPoseUrl(widget.playerPose)];
  void _syncPlayerPoseImages() {
    for (final pose in const ['crouch', 'sleep', 'sit']) {
      final url = _playerPoseUrl(pose);
      if (url.isEmpty || _playerPoseCache.containsKey(url) || !_playerPosesLoading.add(url)) continue;
      unawaited(() async {
        try {
          final image = await _loadCharacterUiImage(url);
          if (!mounted) { _disposeUiImage(image); return; }
          setState(() { _playerPoseCache[url] = image; _syncPlayerVisualPose(); });
        } catch (_) {} finally { _playerPosesLoading.remove(url); }
      }());
    }
  }
  static const double _playerRadius = .28;
  static const double _movementSpeedScale = .70;
  static const double _sceneNpcMoveSpeedPx = 100.0 * _movementSpeedScale;
  static const _movementPace = .85;
  double get _playerSpeedFactor =>
      _movementPace * 1.3 * tileControls.speed * widget.movementSpeedMultiplier.clamp(0.0, 1.0);
  // At the default slider value, aim for 0.44 portrait heights per second.
  static const _defaultTileSpeed = .68;
  static const _walkSpeed = 16.0 / _defaultTileSpeed;
  static const _runSpeed = 31.0 / _defaultTileSpeed;
  double get _maxMoveSpeedPx => widget.playerPose == 'stand'
      ? 165.0 * _movementSpeedScale * _playerSpeedFactor * 1.5
      : 0.0;

  // Camera state lives in projected world coordinates. Keeping it independent
  // from the player lets small movements stay inside the deadzone and lets
  // larger movements be followed with frame-rate-independent damping.
  static const double _cameraSpeed = 6.0;
  static const double _cameraVelocitySmoothing = 8.0;
  static const double _deadzoneX = 24.0;
  static const double _deadzoneY = 16.0;
  static const double _lookaheadSec = .25;

  Offset _player = Offset.zero;
  String _facing = 'S';
  double _walkPhase = 0.0;
  Offset? _searchEffectPosition;
  int _searchEffectSerial = 0;
  final List<_StepDustParticle> _dustParticles = <_StepDustParticle>[];

  NovelSceneWater? _waterEffect;
  String _waterKey = '';
  int _waterEpoch = 0;
  double _waterSeconds = 0;
  bool _waterReducedMotion = false;
  bool _waterPaused = false;

  void _loadWaterEffect() {
    final floor = _sceneMap(widget.assetPackage['floor']);
    final key = jsonEncode(floor);
    if (_waterKey == key) return;
    _waterKey = key;
    final epoch = ++_waterEpoch;
    _waterEffect?.dispose();
    _waterEffect = null;
    _waterSeconds = 0;
    unawaited(NovelSceneWater.load(floor).then((effect) {
      if (!mounted || epoch != _waterEpoch) { effect?.dispose(); return; }
      setState(() => _waterEffect = effect);
    }));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _waterReducedMotion = MediaQuery.disableAnimationsOf(context);
  }

  final Set<LogicalKeyboardKey> _pressedKeys = <LogicalKeyboardKey>{};
  Offset _joystickIntent = Offset.zero;
  bool _joystickActive = false;
  // Input velocity is eased separately from the collision-resolved velocity.
  // This removes the instant 0 -> max speed jump that makes a static portrait
  // look as if it is sliding across the floor.
  Offset _driveVelocityPx = Offset.zero;
  Offset _velocityPx = Offset.zero;
  double _walkStrength = 0.0;
  // Nullable on purpose: newly-added State fields can be undefined after a
  // Flutter Web hot reload. All reads below fall back to a safe idle phase.
  Timer? _idleTimer;
  double? _idlePhase;
  Offset? _cameraWorldPos;
  final _shot = NovelDialogueCamera();
  int? _dismissedShot;
  Size _shotSpan = Size.zero;

  void _frameDialogue(_IsoMetrics metrics, NovelSceneBubblePlayback? turn,
      JsonMap dialogue, bool moving, double dt) {
    final stage = widget.stage;
    final stamp = (dialogue['at'] as num?)?.toInt();
    if (moving || _tileIntent.distance > .01 || _joystickActive) _dismissedShot = stamp;
    final partner = turn?.partnerOf('player') ??
        (dialogue['awaiting_reply'] == true && dialogue['scene_id'] == widget.assetPackage['scene_id']
            ? _sceneString(dialogue['target_id']) : null);
    final speaker = stage?.speaker ?? turn?.speakerId ?? '';
    final ids = stage != null
        ? {'player', ...stage.cast, speaker}
        : <String>{if (partner != null && partner.isNotEmpty && stamp != _dismissedShot) ...['player', partner]};
    final points = <Offset>[
      if (ids.contains('player')) _player,
      for (final npc in _sceneCharacters)
        if (ids.contains(npc.id) && !npc.departing) npc.position,
    ];
    if (points.length >= 2) {
      final projected = points.map((p) => metrics.project(p.dx,p.dy)).toList();
      var box = Rect.fromPoints(projected.first,projected.last);
      for (final p in projected) {
        box = box.expandToInclude(Rect.fromPoints(p,p));
      }
      _shotSpan = box.size;
    }
    for (final npc in _sceneCharacters) {
      npc.isSpeaking = npc.id == speaker || npc.lineLeft > 0;
    }
    // A dedicated stage view already frames the cast. Never stack two zooms.
    final manual = !widget.dialogueCamera ||
        widget.stageScreen != null || _editingThree;
    _shot.advance(points: points, story: stage != null, moving: moving,
        reduceMotion: manual || MediaQuery.disableAnimationsOf(context), dt: dt);
  }

  double _sceneScale(Size viewport, _IsoMetrics metrics) {
    final world = metrics.canvasSize;
    if (metrics.three != null) return viewport.height / world.height;
    final base = math.max(viewport.width / world.width, viewport.height / world.height) *
        novelSceneCameraZoom(_sceneMap(_displayFloor['stage']));
    return base * NovelDialogueCamera.fit(_shot.zoom, _shotSpan * base, viewport);
  }
  Offset _smoothedVelocity = Offset.zero;
  // Timer.periodic(16ms) 驱动移动循环。（曾经试过换成 Ticker 以对齐
  // vsync，但那需要 SingleTickerProviderStateMixin/Ticker，来自
  // scheduler.dart —— 这个 part 文件所在的库没有 import 这个包，
  // 编译会直接报 Type not found。要换回 Ticker 版本的话，去
  // novel_sheets.dart 顶部加一行 `import 'package:flutter/scheduler.dart';`
  // 再切回去即可。）
  Timer? _motionTimer;
  DateTime? _lastMotionAt;

  void _stopMotionLoop() {
    _motionTimer?.cancel();
    _motionTimer = null;
  }

  @override
  void initState() {
    super.initState();
    novelSceneryRevision.addListener(_refreshArt);
    novelSceneGroundItems.addListener(_onGroundItemsChanged);
    FocusManager.instance.addEarlyKeyEventHandler(_handleMovementKey);
    FocusManager.instance.addListener(_checkKeyboardFocus);
    WidgetsBinding.instance.addObserver(this);
    tileControls.addListener(_tileChanged);
    unawaited(tileControls.load());
    unawaited(_sampleGround());
    _resetPlayer();
    _syncPlayerPoseImages();
    _loadWaterEffect();
    _syncSceneCharacters();
    _ensureIdleLoop();
    widget.joystickIntent?.addListener(_onExternalJoystickIntent);
    widget.joystickActive?.addListener(_onExternalJoystickActive);
    NovelSettingsService.characterStyle.addListener(_refreshCharacterStyle);
    NovelSettingsService.sceneEffects.addListener(_refreshCharacterStyle);
    novelDevNpcPreviewEnabled.addListener(_onNpcFlagChanged);
    novelDevCharacterPosePreview.addListener(_onCharacterPosePreviewChanged);
    if (novelDevNpcPreviewEnabled.value) _startNpcs();
  }

  // ---------------------------------------------------------------------
  // 权威场景角色；演示 NPC 另由开发者开关控制。
  // ---------------------------------------------------------------------
  static const double _npcWalkSpeedPx = 62.0 * _movementSpeedScale;
  final List<_SceneNpc> _npcs = <_SceneNpc>[];
  final List<_SceneNpc> _sceneCharacters = <_SceneNpc>[];
  String _sceneCharactersKey = '';
  int _sceneCharactersEpoch = 0;
  final NovelNpcSpeechScheduler _characterSpeech = NovelNpcSpeechScheduler();
  bool _sceneConversationWasActive = false;
  JsonMap? _timedDialogue;
  List<NovelReplyCue> _cues = const [];

  List<NovelReplyCue> _dialogueCues(JsonMap dialogue) {
    if (dialogue['scene_id'] != widget.assetPackage['scene_id']) return const [];
    if (!identical(dialogue, _timedDialogue)) {
      _timedDialogue = dialogue;
      _cues = novelReplyCues(dialogue);
    }
    return _cues;
  }

  bool _finishingSpeech(String id) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return _dialogueCues(novelSceneConversation.value).any((cue) =>
        '${cue.reply['id']}' == id && now >= cue.start && now < cue.release);
  }
  Rect? _visibleSceneRect;

  bool _following(String id) => stringValue(asJsonMap(widget.npcVitals[id])['follow_id']).isNotEmpty;
  double _followRestDelay = 0;
  bool _sleeping(String id) => asJsonMap(widget.npcVitals[id])['sleeping'] == true;

  bool _resting(String id) {
    final vitals = asJsonMap(widget.npcVitals[id]);
    return vitals['rest_until'] != null &&
        (vitals['follow_id'] != 'player' || _followRestDelay <= 0);
  }

  final _visibleRoomActors = <String>{};
  final _roomHeads = ValueNotifier<JsonMap>({});

  JsonMap get _arrival {
    final stage = asJsonMap(widget.crowdGame?.sceneMapPayload['arrival_stage']);
    return stage['scene_id'] == widget.assetPackage['scene_id'] ? stage : const {};
  }

  String _openingFormation = '';
  StreetStage? get _streetStage => _continuousStreet && _sourceFloor['map_layout'] != 'open_25d'
      ? StreetStage(streetPixels: _sceneNum(_sceneMap(_sourceFloor['street'])['width'], 2176),
          columns: _gridWidth)
      : null;

  void _refreshCharacterStyle() {
    if (mounted) setState(() {});
  }

  void _syncSceneCharacters() {
    final sceneId = _sceneString(widget.assetPackage['scene_id']);
    final actors = widget.sceneCharacters.where((actor) =>
        _sceneString(actor['id']).isNotEmpty &&
        _sceneString(actor['name']).isNotEmpty).toList()
      ..sort((a, b) => _sceneString(a['id']).compareTo(_sceneString(b['id'])));
    final stage = widget.stage?.scene == sceneId ? widget.stage : null;
    final key = '$sceneId|${stage?.movementId}|${widget.isStoryActive}|${stage?.cast.join(',')}|${widget.assetPackage['asset_revision_id']}|${_gridWidth}x$_gridHeight|${jsonEncode(actors)}|${actors.map((a) => stringValue(a['id'])).map((id) => (_sleeping(id), _resting(id), _following(id))).join()}|${novelDevCharacterPosePreview.value}';
    if (key == _sceneCharactersKey) return;
    final sameScene = _sceneCharactersKey.startsWith('$sceneId|');
    _sceneCharactersKey = key;
    final epoch = ++_sceneCharactersEpoch;
    final previous = List<_SceneNpc>.of(_sceneCharacters);
    _sceneCharacters.clear();
    final seen = <String>{};
    for (final actor in actors) {
      final id = _sceneString(actor['id']);
      if (!seen.add(id)) continue;
      final zone = asJsonMap(_arrival['actors'])[id];
      final mark = _sceneMap(_sceneMap(actor['scene_behavior'])['scene_mark']);
      final placed = !_following(id) && !_resting(id) && mark['u'] is num && mark['v'] is num;
      final anchor = _following(id) || _resting(id) ? null : stageAnchors[zone];
      final openingIndex = (widget.replaying || widget.crowdGame?.stagingOpening == true) && stage != null
          ? stage.cast.toList().indexOf(id) : -1;
      final desired = placed
          ? Offset(_sceneNum(mark['u'], .5) * _gridWidth + (mark['guest'] == true ? 1.8 : 0),
              _sceneNum(mark['v'], .5) * _gridHeight + (mark['guest'] == true ? 1.8 : .45))
          : openingIndex >= 0 && !_nativeRoom && anchor == null
          ? _player + Offset(
              (openingIndex.isOdd ? -1 : 1) * (openingIndex == 0 ? 1.65 : 3.4),
              -1.2 + (openingIndex % 3) * .75)
          : anchor == null
          ? novelSceneNpcAnchor(sceneId, id, Size(_gridWidth.toDouble(), _gridHeight.toDouble()))
          : Offset(anchor.dx * _gridWidth, anchor.dy * _gridHeight);
      final oldMatches = previous.where((old) => sameScene && old.id == id).toList();
      final npc = oldMatches.isNotEmpty ? oldMatches.first : _SceneNpc(
        id: id, name: _sceneString(actor['name']), fixed: true,
        position: _openCastSlot(desired), actor: actor,
      );
      previous.remove(npc);
      final preview = _sceneMap(actor['scene_behavior'])['preview_token'];
      final summon = preview != null && (oldMatches.isEmpty ||
          _sceneMap(npc.actor?['scene_behavior'])['preview_token'] != preview);
      final previousMark = _sceneMap(_sceneMap(npc.actor?['scene_behavior'])['scene_mark']);
      npc.actor = actor;
      if (_resting(id) && npc.followingPath) {
        npc.target = null;
        npc.motionPath.clear();
        npc.followingPath = false;
        npc.walkStrength = 0;
      }
      if (npc.departing) {
        npc.target = null; npc.motionPath.clear(); npc.motionKey = '';
      }
      npc.departing = false;
      final nextMotion = _sceneMap(_sceneMap(actor['scene_behavior'])['movement']);
      if (nextMotion['status'] != 'pending' || npc.motionKey != "$sceneId|${nextMotion['source_turn']}") {
        npc.fadingAtExit = false;
        npc.departureOpacity = 1;
      }
      final behavior = _sceneMap(actor['scene_behavior']);
      final motion = _sceneMap(behavior['movement']);
      final localMotion = _sceneString(motion['scene_id']) == sceneId &&
          motion['x'] is num && motion['y'] is num;
      final held = npc.stageControl.update(
        directed: stage?.controls(id) == true,
        reading: widget.isStoryActive,
        resting: _resting(id) || const {'sit', 'crouch', 'sleep'}.contains(behavior['pose']),
        pending: localMotion && motion['status'] == 'pending',
      );
      if (held) {
        // Invalidate only an interrupted route. A completed receipt stays consumed.
        if (npc.target != null && !npc.followingPath) npc.motionKey = '';
        npc.target = null;
        npc.motionPath.clear();
        npc.followingPath = false;
        npc.walkStrength = 0;
        npc.line = null;
        npc.lineLeft = 0;
      } else if (localMotion) {
        final motionKey = '$sceneId|${motion['source_turn']}';
        final target = _nearestWalkable(Offset(
          _sceneNum(motion['x'], .5).clamp(0.0, 1.0) * _gridWidth,
          _sceneNum(motion['y'], .5).clamp(0.0, 1.0) * _gridHeight));
        if (npc.motionKey != motionKey) {
          npc.motionKey = motionKey;
          npc.routeRetries = 0;
          npc.followingPath = false;
          npc.motionPath.clear();
          if (_sceneString(motion['status']) != 'pending') {
            if (oldMatches.isEmpty && !(placed && motion['kind'] == 'social' &&
                motion['status'] == 'arrived' && npc.pose == 'stand')) {
              npc.position = behavior['pose'] == 'sleep' ? _sleepSlot(target)
                  : behavior['pose'] == 'sit' ? target : _openCastSlot(target);
            }
            npc.target = null;
          } else {
            if (oldMatches.isEmpty) {
              final origin = _sceneMap(motion['origin']);
              npc.position = _nearestWalkable(Offset(
                _sceneNum(origin['x'], .5) * _gridWidth,
                _sceneNum(origin['y'], .5) * _gridHeight));
            }
            _routeNpc(npc, motion, target);
          }
        }
      } else if (_sceneString(behavior['scene_id']) != sceneId) {
        npc.target = null;
        npc.motionPath.clear();
      }
      if (!held && summon && motion['status'] != 'pending') {
        final angle = (seen.length - 1) * 2.4;
        final radius = 1.25 + (seen.length - 1) * .15;
        npc.position = _openCastSlot(_player + Offset(math.cos(angle), math.sin(angle)) * radius);
        npc.motionPath.clear();
        npc.target = null;
        npc.facing = npc.position.dx > _player.dx ? 'W' : 'E';
      } else if (!held && placed && oldMatches.isNotEmpty && npc.target == null &&
          npc.pose == 'stand' && motion['status'] != 'pending' && mark.entries.any((entry) => previousMark[entry.key] != entry.value)) {
        final destination = _openCastSlot(desired);
        final path = novelSceneFindPath(npc.position, destination,
            width: _gridWidth, height: _gridHeight, canStand: _canStand);
        if (path.isNotEmpty) {
          npc.target = destination;
          npc.motionPath..clear()..addAll(path);
        }
      } else if (!held && oldMatches.isEmpty && sameScene && behavior['returning_home_trip'] == true &&
          npc.target == null && !widget.isStoryActive) {
        final anchor = npc.position;
        final entry = _nearestWalkable(Offset(
          anchor.dx <= _gridWidth / 2 ? _playerRadius : _gridWidth - _playerRadius, anchor.dy));
        final path = novelSceneFindPath(entry, anchor,
            width: _gridWidth, height: _gridHeight, canStand: _canStand);
        if (path.isNotEmpty) {
          npc.position = entry;
          npc.target = anchor;
          npc.motionPath.addAll(path);
        }
      }
      _sceneCharacters.add(npc);
      final portrait = _sceneString(actor['portrait_url'], _sceneString(actor['avatar_url']));
      if (npc.image == null || npc.loadedPortraitUrl != portrait) {
        unawaited(_loadSceneCharacter(npc, epoch));
      } else {
        unawaited(_loadScenePose(npc, epoch));
      }
    }
    final street = _streetStage;
    if (stage != null && (widget.replaying || widget.crowdGame?.stagingOpening == true) &&
        street != null && stage.cast.isNotEmpty) {
      final formation = '$sceneId|${stage.turn}|${stage.cast.join(',')}|${street.gap}';
      if (_openingFormation != formation) {
        final occupied = <Offset>[];
        var index = 0;
        for (final id in stage.cast) {
          final actor = _sceneCharacters.where((npc) => npc.id == id).firstOrNull;
          if (actor == null) continue;
          actor.position = street.slot(index++, _player, occupied, _canStand) ?? actor.position;
          actor.facing = actor.position.dx > _player.dx ? 'W' : 'E';
          actor.stageMovement = null;
          occupied.add(actor.position);
        }
        if (occupied.length == stage.cast.length) _openingFormation = formation;
        debugPrint('[Stage] player=$_player cast=$occupied gap=${street.gap}');
      }
    }
    _directStage(stage);
    for (final npc in previous) {
      npc.stageMovement = null;
      if (sameScene && npc.image != null && !npc.fadingAtExit) {
        if (!npc.departing) {
          npc.followingPath = false;
          npc.departing = true;
          npc.line = null; npc.lineLeft = 0;
          final goLeft = npc.position.dx <= _gridWidth / 2;
          final destination = _nearestWalkable(Offset(
            goLeft ? _playerRadius : _gridWidth - _playerRadius, npc.position.dy));
          npc.motionPath.clear();
          npc.motionPath.addAll(novelSceneFindPath(npc.position, destination,
            canStand: _canStand, width: _gridWidth, height: _gridHeight));
          npc.target = npc.motionPath.isEmpty ? null : destination;
          npc.facing = goLeft ? 'W' : 'E';
        }
        _sceneCharacters.add(npc);
      } else {
        _disposeSceneCharacter(npc);
      }
    }
  }

  // A prone portrait occupies a wider strip than a standing actor.
  Offset _sleepSlot(Offset foot) {
    final others = _sceneCharacters.where((n) =>
        _sceneMap(n.actor?['scene_behavior'])['pose'] == 'sleep');
    final width = _gridWidth * .105;
    final depth = _gridHeight * .031;
    bool clear(Offset p) => others.every((n) =>
        (p.dx - n.position.dx).abs() >= width ||
        (p.dy - n.position.dy).abs() >= depth);
    if (clear(foot)) return foot;
    for (final step in [Offset(0, depth), Offset(0, -depth),
        Offset(width, 0), Offset(-width, 0)]) {
      final candidate = foot + step;
      if (_canStand(candidate) && clear(candidate)) return candidate;
    }
    return foot;
  }

  Offset _openCastSlot(Offset anchor) {
    final center = _nearestWalkable(anchor);
    bool free(Offset point) => _canStand(point) && (point - _player).distance >= 1.35 &&
        _sceneCharacters.every((n) => (point - n.position).distance >= 1.35 &&
            (n.target == null || (point - n.target!).distance >= 1.35));
    if (free(center)) return center;
    for (var i = 1; i <= 32; i++) {
      final point = center + Offset.fromDirection(i * 2.4, 1.4 * math.sqrt(i));
      if (free(point)) return point;
    }
    return center;
  }

  bool get _nativeRoom => _depthRoom && _threeActive && !_threeFailed;

  // Resolve against the complete cast, including actors later in draw order.
  // Reserve destinations in stable ID order so a group can approach together.
  void _directStage(NovelStagePlan? stage) {
    final positions = {for (final n in _sceneCharacters) n.id: n.position};
    final slots = {...positions, 'player': _player};
    for (final npc in _sceneCharacters) {
      final cue = stage?.actors[npc.id];
      final target = stage?.targets[npc.id] ?? 'player';
      final point = target == 'player' ? _player : positions[target];
      final pose = _sceneMap(npc.actor?['scene_behavior'])['pose'];
      final resting = _resting(npc.id) || npc.pose != 'stand' || pose == 'sit' || pose == 'crouch';
      if (stage == null || cue == null || point == null ||
          npc.pose == 'sleep' || pose == 'sleep' ||
          (resting && (cue == StageAction.approach || cue == StageAction.withdraw))) {
        npc.stageMovement = null;
        continue;
      }
      if (npc.stageMovement?.turn != stage.movementId) {
        npc.stageMovement = StageMovement(
          stage.movementId, cue, npc.position, point,
          width: _gridWidth, height: _gridHeight, canStand: _canStand,
          busy: _nativeRoom,
          street: _streetStage,
          target: target,
          occupied: slots.entries.where((e) => e.key != npc.id).map((e) => e.value),
        );
      }
      final end = npc.stageMovement?.path.lastOrNull;
      if (end != null) slots[npc.id] = end;
    }
  }

  void _disposeSceneCharacter(_SceneNpc npc) {
    npc.poseLoadVersion++;
    _disposeUiImage(npc.image);
    _disposeUiImage(npc.poseImage);
    _disposeUiImage(npc.previousPoseImage);
  }

  void _activateScenePose(_SceneNpc npc, String pose, dynamic image, String url) {
    _disposeUiImage(npc.previousPoseImage);
    npc.previousPose = npc.pose;
    npc.previousPoseImage = npc.poseImage;
    npc.pose = pose;
    npc.poseImage = image;
    npc.poseUrl = url;
    npc.poseTransition = 0;
  }

  Future<void> _loadScenePose(_SceneNpc npc, int epoch) async {
    if (!npc.departing && _finishingSpeech(npc.id)) {
      npc.poseLoadVersion++;
      return;
    }
    final state = _sceneMap(npc.actor?['scene_behavior']);
    // Old dialogue or map snapshots may carry a stale pose between follow legs.
    final stored = _sceneString(state['pose'], 'stand');
    final idle = _sleeping(npc.id) || stored == 'sleep' ? 'sleep' : _resting(npc.id) ? 'crouch'
        : _following(npc.id) && (stored == 'crouch' || stored == 'sit') ? 'stand' : stored;
    final wanted = npc.target != null || npc.departing ? 'stand' :
        novelDevCharacterPosePreview.value ?? idle;
    final pose = const {'sit', 'crouch', 'sleep'}.contains(wanted) ? wanted : 'stand';
    final version = ++npc.poseLoadVersion;
    if (pose == 'stand') {
      if (npc.pose != 'stand') setState(() => _activateScenePose(npc, 'stand', null, ''));
      return;
    }
    final assets = _sceneMap(npc.actor?['pose_assets']);
    final url = novelScenePoseUrl(
      _sceneString(npc.actor?['portrait_url']), pose, assets,
    );
    if (npc.pose == pose && npc.poseUrl == url) return;
    void fallback() {
      if ((npc.pose != pose || npc.poseUrl.isNotEmpty) && mounted &&
          epoch == _sceneCharactersEpoch && version == npc.poseLoadVersion) {
        setState(() => _activateScenePose(npc, pose, null, ''));
      }
    }
    if (url.isEmpty) {
      fallback();
      return;
    }
    try {
      final image = await _loadCharacterUiImage(url);
      if (!mounted || epoch != _sceneCharactersEpoch || version != npc.poseLoadVersion) {
        _disposeUiImage(image);
        return;
      }
      setState(() => _activateScenePose(npc, pose, image, url));
    } catch (_) {
      fallback();
    }
  }

  void _onCharacterPosePreviewChanged() {
    if (!mounted) return;
    _syncSceneCharacters();
  }

  Future<void> _loadSceneCharacter(_SceneNpc npc, int epoch) async {
    final actor = npc.actor!;
    final portrait = _sceneString(actor['portrait_url']);
    final avatar = _sceneString(actor['avatar_url']);
    for (final url in <String>{portrait, avatar}..remove('')) {
      try {
        final image = await _loadCharacterUiImage(url, pixel: url == portrait);
        if (!mounted || epoch != _sceneCharactersEpoch) {
          _disposeUiImage(image);
          return;
        }
        setState(() {
          _disposeUiImage(npc.image);
          if (npc.loadedPortraitUrl.isNotEmpty && npc.loadedPortraitUrl != url) {
            _disposeUiImage(npc.poseImage);
            _disposeUiImage(npc.previousPoseImage);
            npc.poseImage = null;
            npc.previousPoseImage = null;
            npc.pose = 'stand';
            npc.previousPose = 'stand';
            npc.poseTransition = 1;
            npc.poseUrl = '';
          }
          npc.image = image;
          npc.loadedPortraitUrl = url;
          npc.isAvatar = portrait.isEmpty || url != portrait;
        });
        unawaited(_loadScenePose(npc, epoch));
        return;
      } catch (_) {
        // Name and click target remain available even without a portrait.
      }
    }
  }
  // 路人走出画面后，隔一段时间会有新的路人从两侧走进来，这里是各自的倒计时。
  final List<double> _pendingWanderers = <double>[];
  int _wandererSerial = 0;
  static const double _npcEdgeMargin = 2.6; // 出入场点离网格边缘的格数（完全在画外）
  static const List<String> _wandererNames = <String>[
    '路人甲', '路人乙', '路人丙', '路人丁', '挑担的汉子', '抱孩子的妇人',
    '少年', '老者', '佣兵', '药铺伙计',
  ];
  Timer? _npcTimer;
  DateTime? _lastNpcAt;

  void _onNpcFlagChanged() {
    if (!mounted) return;
    if (novelDevNpcPreviewEnabled.value) {
      _startNpcs();
      setState(() {});
    } else {
      _stopNpcs();
      setState(() {});
    }
  }

  void _stopNpcs() {
    _npcTimer?.cancel();
    _npcTimer = null;
    _lastNpcAt = null;
    _npcs.clear();
    _pendingWanderers.clear();
  }

  void _startNpcs() {
    _spawnNpcs();
    _npcTimer?.cancel();
    _lastNpcAt = DateTime.now();
    _npcTimer = Timer.periodic(const Duration(milliseconds: 33), (_) => _npcTick());
  }

  Offset _randomWalkablePoint({
    required double minX,
    required double maxX,
    required double minY,
    required double maxY,
  }) {
    for (var i = 0; i < 24; i++) {
      final p = Offset(
        minX + (maxX - minX) * _sceneRandom.nextDouble(),
        minY + (maxY - minY) * _sceneRandom.nextDouble(),
      );
      if (_canStand(p)) return p;
    }
    return _nearestWalkable(Offset((minX + maxX) / 2, (minY + maxY) / 2));
  }

  void _spawnNpcs() {
    _npcs.clear();
    _pendingWanderers.clear();
    final w = _gridWidth.toDouble();

    // 重要商人：固定在可移动区域最上沿，横向均匀排开。
    const merchants = <String>['药店老板', '服装店老板', '赏金老板'];
    for (var i = 0; i < merchants.length; i++) {
      final desired = Offset(w * (i + 1) / (merchants.length + 1), .6);
      _npcs.add(_SceneNpc(
        id: 'merchant_$i',
        name: merchants[i],
        fixed: true,
        position: _nearestWalkable(desired),
      ));
    }

    if (!_showPedestrians) return;
    // 初始路人：已经在街上，朝随机一侧横穿；之后会走出画面并由新路人接替。
    for (var i = 0; i < 4; i++) {
      _npcs.add(_makeWanderer(fromEdge: false));
    }
  }

  /// 生成一个路人。fromEdge=true 时从左/右画外走进来；否则直接出现在街上。
  _SceneNpc _makeWanderer({required bool fromEdge}) {
    final w = _gridWidth.toDouble();
    final h = _gridHeight.toDouble();
    final serial = _wandererSerial++;
    final dir = _sceneRandom.nextBool() ? 1.0 : -1.0;
    final laneY = h * (.30 + _sceneRandom.nextDouble() * .55);

    Offset start;
    if (fromEdge) {
      start = Offset(dir > 0 ? -_npcEdgeMargin : w + _npcEdgeMargin, laneY);
    } else {
      start = _randomWalkablePoint(
        minX: 1.5,
        maxX: w - 1.5,
        minY: h * .30,
        maxY: h * .85,
      );
    }

    final npc = _SceneNpc(
      id: 'wanderer_$serial',
      name: _wandererNames[serial % _wandererNames.length],
      fixed: false,
      position: start,
      facing: dir > 0 ? 'E' : 'W',
    )..dir = dir;

    // 60% 的路人会在街上随机停下一会儿（站住发呆 / 说话），再继续走。
    if (_sceneRandom.nextDouble() < .6) {
      final ahead = fromEdge
          ? 2.5 + _sceneRandom.nextDouble() * (w - 5.0)
          : (dir > 0
              ? start.dx + 1.0 + _sceneRandom.nextDouble() * math.max(1.0, w - start.dx - 3.0)
              : start.dx - 1.0 - _sceneRandom.nextDouble() * math.max(1.0, start.dx - 3.0));
      npc.pauseAtX = ahead.clamp(2.0, w - 2.0).toDouble();
    }
    return npc;
  }

  bool _npcOnScreen(_SceneNpc npc) {
    final w = _gridWidth.toDouble();
    return npc.position.dx > 1.0 && npc.position.dx < w - 1.0;
  }

  void _tickNpcSpeech(_SceneNpc npc, double dt) {
    if (npc.line != null) {
      npc.lineAge += dt;
      npc.lineLeft -= dt;
      // 走出画面就不说了。
      if (npc.lineLeft <= 0 || !_npcOnScreen(npc)) {
        npc.line = null;
        npc.nextSpeakIn = npc.fixed
            ? 3.0 + _sceneRandom.nextDouble() * 5.0
            : 6.0 + _sceneRandom.nextDouble() * 9.0;
      }
      return;
    }
    if (!_npcOnScreen(npc)) return;
    npc.nextSpeakIn -= dt;
    if (npc.nextSpeakIn > 0) return;
    final text = novelNpcLineProvider(
      npcId: npc.id,
      npcName: npc.name,
      isMerchant: npc.fixed,
      sceneId: _sceneString(widget.assetPackage['scene_id']),
    );
    if (text == null || text.trim().isEmpty) {
      npc.nextSpeakIn = 4.0;
      return;
    }
    npc.line = text.trim();
    npc.lineAge = 0.0;
    npc.lineLeft = novelSceneBubblePages(npc.line!).length * novelSceneBubblePageMilliseconds / 1000.0;
  }

  void _npcTick() {
    if (!mounted) {
      _npcTimer?.cancel();
      return;
    }
    if (widget.worldPaused || (_npcs.isEmpty && _pendingWanderers.isEmpty)) return;
    final now = DateTime.now();
    final last = _lastNpcAt ?? now;
    _lastNpcAt = now;
    final dt = math.min(.05, math.max(.001, now.difference(last).inMicroseconds / 1000000));
    final metrics = _sceneMetrics();
    final w = _gridWidth.toDouble();
    final h = _gridHeight.toDouble();
    final exited = <_SceneNpc>[];

    for (final npc in _npcs) {
      _tickNpcSpeech(npc, dt);
      if (npc.fixed) {
        npc.idlePhase = (npc.idlePhase + dt * 2.62) % (math.pi * 2);
        npc.walkStrength = 0.0;
        continue;
      }

      var targetStrength = 0.0;
      if (npc.pauseLeft > 0) {
        npc.pauseLeft -= dt;
      } else {
        // 到了停步点：停一会儿。
        final stopX = npc.pauseAtX;
        if (stopX != null &&
            ((npc.dir > 0 && npc.position.dx >= stopX) ||
                (npc.dir < 0 && npc.position.dx <= stopX))) {
          npc.pauseAtX = null;
          npc.pauseLeft = 1.5 + _sceneRandom.nextDouble() * 3.5;
        } else {
          // 沿逻辑 x 方向直线横穿；画内要避开障碍，画外（出入场段）不检测。
          final stepLogical = npc.dir * _npcWalkSpeedPx * dt / metrics.tileWidth;
          var cand = Offset(npc.position.dx + stepLogical, npc.position.dy);
          final freePass = cand.dx < .3 || cand.dx > w - .3;
          var blocked = false;
          if (!freePass && !_canStand(cand)) {
            // 被挡住：尝试往上/下错开一点继续走。
            blocked = true;
            for (final dy in const <double>[.4, -.4, .8, -.8, 1.2, -1.2]) {
              final y = (npc.position.dy + dy).clamp(h * .26, h * .90).toDouble();
              final alt = Offset(cand.dx, y);
              if (_canStand(alt)) {
                cand = alt;
                blocked = false;
                break;
              }
            }
          }
          if (blocked) {
            npc.pauseLeft = .5 + _sceneRandom.nextDouble() * .6;
          } else {
            final from = metrics.project(npc.position.dx, npc.position.dy);
            final to = metrics.project(cand.dx, cand.dy);
            final actualPx = (to - from).distance;
            npc.position = cand;
            // 脚步频率比主角系数大一档：NPC 速度慢，但步子要迈得勤快。
            npc.walkPhase = (npc.walkPhase + actualPx * .13) % (math.pi * 2);
            targetStrength = .75;
            npc.facing = npc.dir > 0 ? 'E' : 'W';
          }
        }
      }

      // 走出另一侧画外：移除，稍后会有新路人从两侧进来。
      if ((npc.dir > 0 && npc.position.dx > w + _npcEdgeMargin + .5) ||
          (npc.dir < 0 && npc.position.dx < -_npcEdgeMargin - .5)) {
        exited.add(npc);
        continue;
      }

      npc.walkStrength += (targetStrength - npc.walkStrength) *
          (1.0 - math.exp(-12.0 * dt));
      if (npc.walkStrength < .01 && targetStrength == 0.0) {
        npc.walkStrength = 0.0;
        npc.idlePhase = (npc.idlePhase + dt * 2.62) % (math.pi * 2);
      }
    }

    for (final npc in exited) {
      _npcs.remove(npc);
      _pendingWanderers.add(2.0 + _sceneRandom.nextDouble() * 7.0);
    }
    for (var i = _pendingWanderers.length - 1; i >= 0; i--) {
      _pendingWanderers[i] -= dt;
      if (_pendingWanderers[i] <= 0) {
        _pendingWanderers.removeAt(i);
        _npcs.add(_makeWanderer(fromEdge: true));
      }
    }
    setState(() {});
  }

  void _onExternalJoystickIntent() {
    if (widget.joystickIntent != null) {
      _setJoystickIntent(widget.joystickIntent!.value);
    }
  }

  void _onExternalJoystickActive() {
    if (widget.joystickActive != null) {
      _setJoystickActive(widget.joystickActive!.value);
    }
  }

  @override
  void didUpdateWidget(covariant _SceneAssetCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    final clock = widget.crowdGame?.storyClock;
    if (_nextFireEnd != null && clock != null &&
        (clock.dayIndex - 1)*1440 + (clock.minuteOfDay ?? 0) >= _nextFireEnd!) {
      _nextFireEnd = null;
      _refreshArt();
    }
    if(oldWidget.renderExploration!=widget.renderExploration){
      WidgetsBinding.instance.addPostFrameCallback((_){
        if(mounted)widget.onNativeEnvironment?.call(_threeActive&&!_threeFailed&&_threeGround!=null);
      });
    }
    if(oldWidget.assetPackage['scene_id']!=widget.assetPackage['scene_id'])_customThreeSource=null;
    final changedRevision = oldWidget.assetPackage['asset_revision_id'] != widget.assetPackage['asset_revision_id'];
    if (changedRevision && _continuousStreet &&
        oldWidget.assetPackage['scene_id'] == widget.assetPackage['scene_id']) {
      final before = _sceneMap(_sceneMap(oldWidget.assetPackage['floor'])['street']);
      final after = _sceneMap(_sourceFloor['street']);
      final oldWidth = _sceneInt(before['width']);
      final newWidth = _sceneInt(after['width']);
      if (oldWidth > 48 && newWidth > oldWidth) {
        final x = 24 + _player.dx / _gridWidth * (oldWidth - 48);
        // New streets grow after the last shop. Older V2 inserts used the base cut.
        final insertion = _sceneInt(after['cut']) +
            (after['extension_edge'] == 'right'
                ? _sceneList(before['segments']).fold<int>(
                    0, (sum, part) => sum + _sceneInt(_sceneMap(part)['width']))
                : 0);
        final moved = x >= insertion ? x + newWidth - oldWidth : x;
        _player = Offset((moved - 24) / (newWidth - 48) * _gridWidth, _player.dy);
      }
    }
    if (changedRevision || !identical(oldWidget.floorImage, widget.floorImage) ||
        oldWidget.assetPackage['scene_id'] != widget.assetPackage['scene_id']) {
      unawaited(_sampleGround());
    }
    _loadWaterEffect();
    _syncPlayerPoseImages();
    _syncPlayerVisualPose();
    if (!oldWidget.movementEnabled && widget.movementEnabled && widget.playerPose == 'stand') {
      _onExternalJoystickActive();
      _onExternalJoystickIntent();
      if (_keyboardMovementAllowed) {
        _pressedKeys.addAll(HardwareKeyboard.instance.logicalKeysPressed.where(_isMoveKey));
        if (_combinedMoveIntent().distance > .03) _ensureMotionLoop();
      }
    }
    if (!widget.movementEnabled) {
      _editingThree=false;
      _pressedKeys.clear();
      _joystickActive = false;
      _joystickIntent = Offset.zero;
      _stopMotionImmediately(repaint: false);
    }
    if (!widget.keyboardMovementEnabled) _clearKeyboardMovement();
    if (_sceneString(oldWidget.assetPackage['scene_id']) !=
        _sceneString(widget.assetPackage['scene_id'])) {
      _playerActionsVisible = false;
      _resetPlayer();
      if (novelDevNpcPreviewEnabled.value) _spawnNpcs();
    }
    _syncSceneCharacters();
  }

  @override
  void dispose() {
    _roomHeads.dispose();
    _reserveStreetSpace(0);
    _editingThree = false;
    final notify=widget.onNativeEnvironment;
    WidgetsBinding.instance.addPostFrameCallback((_)=>notify?.call(false));
    for (final image in _groundItemImages.values) { _disposeUiImage(image); }
    _groundItemImages.clear();
    novelSceneryRevision.removeListener(_refreshArt);
    novelSceneGroundItems.removeListener(_onGroundItemsChanged);
    ++_waterEpoch;
    _waterEffect?.dispose();
    for (final image in _playerPoseCache.values) { _disposeUiImage(image); }
    _playerPoseCache.clear();
    FocusManager.instance.removeEarlyKeyEventHandler(_handleMovementKey);
    FocusManager.instance.removeListener(_checkKeyboardFocus);
    WidgetsBinding.instance.removeObserver(this);
    _sceneCharactersEpoch++;
    for (final npc in _sceneCharacters) {
      _disposeSceneCharacter(npc);
    }
    _tileSurface?.dispose();
    tileControls.removeListener(_tileChanged);
    NovelSettingsService.characterStyle.removeListener(_refreshCharacterStyle);
    NovelSettingsService.sceneEffects.removeListener(_refreshCharacterStyle);
    novelDevNpcPreviewEnabled.removeListener(_onNpcFlagChanged);
    novelDevCharacterPosePreview.removeListener(_onCharacterPosePreviewChanged);
    _npcTimer?.cancel();
    widget.joystickIntent?.removeListener(_onExternalJoystickIntent);
    widget.joystickActive?.removeListener(_onExternalJoystickActive);
    _idleTimer?.cancel();
    _stopMotionLoop();
    super.dispose();
  }

  @override
  void reassemble() {
    super.reassemble();
    _refreshArt();
    // Re-create the timer after a debug hot reload as well. The nullable phase
    // prevents the old State instance from crashing before a hot restart.
    _ensureIdleLoop();
  }

  DateTime? _lastSpatialSample;

  void _ensureIdleLoop() {
    if (_idleTimer != null) return;
    _idleTimer = Timer.periodic(const Duration(milliseconds: 40), (_) {
      if (!mounted) return;
      if ((_waterEffect != null || _storyEffects.isNotEmpty && !widget.worldPaused) &&
          !_waterReducedMotion && !_waterPaused) _waterSeconds += .04;
      final poseChanged = _playerPoseMix < 1;
      if (poseChanged) _playerPoseMix = math.min(1.0,_playerPoseMix+.04/.65);
      if (widget.worldPaused) {
        // Keep sampling the frozen scene without advancing paths or dialogue.
        final last = _lastSpatialSample;
        if (!widget.replaying && widget.onSpatialSnapshot != null &&
            (last == null || DateTime.now().difference(last).inSeconds >= 1)) {
          _sampleSpatialSnapshot(_sceneMetrics());
        }
        // Native 3D drives its own shader. Only repaint the flat preview here.
        final wave = _showHearing && (!_threeActive || _threeFailed) &&
            !MediaQuery.disableAnimationsOf(context);
        if (poseChanged || wave || (_waterEffect != null && !_waterReducedMotion && !_waterPaused)) {
          setState(() {});
        }
        return;
      }
      _advanceOpponents();
      final approachChanged = !widget.replaying && _tickPlayerApproach(.04);
      final characterChanged = _tickSceneCharacters(.04) || approachChanged || poseChanged;
      // A moving player does not stop the other actors' breathing clock.
      final isIdle = _driveVelocityPx == Offset.zero && _walkStrength <= .01;
      if (!isIdle && !characterChanged && _sceneCharacters.isEmpty) return;
      setState(() {
        _idlePhase = ((_idlePhase ?? 0.0) + math.pi / 30) % (math.pi * 2);
        for (final npc in _sceneCharacters) {
          npc.idlePhase = _idlePhase! + (npc.id.hashCode % 628) / 100;
        }
      });
    });
  }

  Object? _approachNonce;
  Offset? _approachDestination;
  final List<Offset> _approachPath = <Offset>[];

  bool _tickPlayerApproach(double dt) {
    final request = novelSceneApproach.value;
    if (request['status'] != 'walking') {
      _approachPath.clear();
      return false;
    }
    void finish(String status) {
      _approachPath.clear();
      _walkStrength = 0;
      _walkPhase = 0;
      novelSceneApproach.value = {...request, 'status': status};
    }
    if (request['scene_id'] != _sceneString(widget.assetPackage['scene_id']) ||
        _combinedMoveIntent().distance > .03) {
      finish('cancelled'); return true;
    }
    if (request['scenery'] != null) {
      final foot = _sceneMap(request['foot']);
      final end = Offset(_sceneNum(foot['x'])*_gridWidth,_sceneNum(foot['y'])*_gridHeight);
      if (!widget.movementEnabled || widget.isStoryActive || _waterPaused) {
        finish('cancelled');
        return true;
      }
      final scenery = _sceneMap(request['scenery']);
      final pickup = scenery['ground'] != null;
      if (pickup ? _pickupDistance(end)<=_pickupReach : npcPlayerGap(end, _player, _gridWidth, _gridHeight) <= .04) {
        if(pickup) request['scenery']={...scenery,'inReach':true};
        _sampleSpatialSnapshot(_sceneMetrics());
        finish('arrived');
        return true;
      }
      if (_approachNonce != request['nonce'] || _approachPath.isEmpty) {
        _approachNonce = request['nonce'];
        _approachDestination = end;
        _approachPath
          ..clear()
          ..addAll(novelSceneFindPath(_player, end, width: _gridWidth,
              height: _gridHeight, canStand: _canStand));
      }
      return _advanceApproach(dt, finish);
    }
    if (request['landmark_id'] != null) {
      final point = _objects.where(_isLocalLandmark)
          .where((o) => o['id'] == request['landmark_id']).firstOrNull;
      if (point == null || !widget.movementEnabled || widget.isStoryActive || _waterPaused) {
        finish('cancelled');
        return true;
      }
      final end = _landmarkAnchor(point);
      if ((end - _player).distance <= .35) {
        finish('reached_landmark');
        return true;
      }
      if (_approachNonce != request['nonce'] || _approachPath.isEmpty) {
        _approachNonce = request['nonce'];
        _approachDestination = end;
        _approachPath
          ..clear()
          ..addAll(novelSceneFindPath(_player, end, width: _gridWidth,
              height: _gridHeight, canStand: _canStand));
      }
      return _advanceApproach(dt, finish);
    }
    final matches = _sceneCharacters.where((n) => n.id == '${request['target_id']}');
    if (matches.isEmpty) { finish('cancelled'); return true; }
    final npc = matches.first;
    final (scale,forward)=_voiceGeometry(_sceneMetrics());
    final snapshot = <String,dynamic>{'player': {'x':_player.dx/_gridWidth,'y':_player.dy/_gridHeight,
      'voice':[scale.dx,scale.dy,forward.dx,forward.dy]},
      'actors':[{'id':npc.id,'x':npc.position.dx/_gridWidth,'y':npc.position.dy/_gridHeight}],
      'sound_blockers':[for (final o in _objects) if (_sceneString(o['movement'])=='blocked')
        {'x':_sceneNum(o['x'])/_gridWidth,'y':_sceneNum(o['y'])/_gridHeight,
         'w':_sceneNum(o['width'],1)/_gridWidth,'h':_sceneNum(o['height'],1)/_gridHeight}]};
    if (novelCanPrivateTalk(snapshot,npc.id)) {
      finish('arrived'); return true;
    }
    if (!widget.movementEnabled || widget.isStoryActive || _waterPaused) {
      finish('cancelled'); return true;
    }
    if (_approachNonce != request['nonce'] || _approachDestination == null ||
        (_approachDestination!-npc.position).distance > .4 || _approachPath.isEmpty) {
      _approachNonce = request['nonce'];
      _approachDestination = npc.position;
      _approachPath.clear();
      final dx=(_player.dx-npc.position.dx)/_gridWidth;
      final dy=(_player.dy-npc.position.dy)/_gridHeight;
      final length=math.sqrt(dx*dx+dy*dy);
      final bodyDistance=Offset(dx*scale.dx,dy*scale.dy).distance;
      final gap=math.min(.13,bodyDistance>0 ? length/bodyDistance : .13);
      final end = _nearestWalkable(npc.position + Offset(
          (length>.001 ? dx/length : 1)*gap*_gridWidth,
          (length>.001 ? dy/length : 0)*gap*_gridHeight));
      if ((end-_player).distance < .001) { finish('cancelled'); return true; }
      _approachPath.addAll(novelSceneFindPath(_player,end,
        width:_gridWidth,height:_gridHeight,canStand:_canStand));
    }
    return _advanceApproach(dt, finish);
  }

  bool _advanceApproach(double dt, void Function(String) finish) {
    if (_approachPath.isEmpty) { finish('cancelled'); return true; }
    final next = _approachPath.first;
    final delta = next-_player;
    final metrics = _sceneMetrics();
    final pixels = (metrics.project(next.dx,next.dy)-metrics.project(_player.dx,_player.dy)).distance;
    final fraction = pixels <= .01 ? 1.0 : math.min(1.0,_maxMoveSpeedPx*dt/pixels);
    final candidate = _player+delta*fraction;
    if (!_canStand(candidate)) { finish('cancelled'); return true; }
    _renderedCamera=null;
    _tileWarp++;
    _player = candidate;
    final screenDelta=metrics.project(candidate.dx,candidate.dy)-metrics.project((_player-delta*fraction).dx,(_player-delta*fraction).dy);
    if (screenDelta.dx.abs() > math.max(.3,screenDelta.distance*.25)) {
      _facing=screenDelta.dx>=0?'E':'W';
    }
    _walkStrength = .75;
    _walkPhase = (_walkPhase+math.min(pixels,_maxMoveSpeedPx*dt)*.10)%(math.pi*2);
    if (fraction>=1) _approachPath.removeAt(0);
    _updateCamera(dt,metrics);
    return true;
  }

  void _routeNpc(_SceneNpc npc, JsonMap motion, Offset target) {
    final tracking = motion['track'] == 'player';
    npc.followingPath = false;
    npc.motionPath.clear();
    npc.trackedPlayer = tracking ? _player : null;
    npc.trackDelay = .35;
    npc.guideWait = 0;
    npc.routePace = _sceneNum(motion['pace'], 1).clamp(.4, 1.0).toDouble();
    final goal = tracking ? _player : Offset(
      _sceneNum(motion['x'],target.dx/_gridWidth)*_gridWidth,
      _sceneNum(motion['y'],target.dy/_gridHeight)*_gridHeight);
    final occupied = <Offset>[
      _player,
      for (final other in _sceneCharacters)
        if(other != npc && !other.departing) ...[other.position,?other.target],
    ];
    if (_nativeRoom) {
      // The room graph owns furniture collisions and chooses its own free slot.
      npc.target=goal;
      return;
    }
    final near = tracking
        ? npcPlayerGap(npc.position,_player,_gridWidth,_gridHeight)<=.075
        : (npc.position-goal).distance<.1;
    if(!near){
      final slots=npcStandingSlots(goal,width:_gridWidth,height:_gridHeight,
          occupied:occupied,canStand:_canStand,tracking:tracking);
      if(tracking)slots.sort((a,b)=>(npc.position-a).distanceSquared.compareTo((npc.position-b).distanceSquared));
      if(slots.isNotEmpty){
        if ((npc.position-slots.first).distance<.03) {
          npc.target=null;
          _finishSceneMotion(npc,arrived:true);
          return;
        }
        npc.motionPath.addAll(novelSceneFindPath(npc.position,slots.first,
          alternatives:slots.skip(1).toList(),width:_gridWidth,height:_gridHeight,canStand:_canStand));
      }else if(tracking){
        npc.motionPath.addAll(npcApproachPath(npc.position,_player,
          width:_gridWidth,height:_gridHeight,canStand:_canStand));
      }else if((goal.dx-target.dx).abs()<=.06*_gridWidth && (goal.dy-target.dy).abs()<=.06*_gridHeight){
        npc.motionPath.addAll(novelSceneFindPath(npc.position,target,
          width:_gridWidth,height:_gridHeight,canStand:_canStand));
      }
    }
    npc.target = npc.motionPath.lastOrNull;
    if (npc.target == null) _finishSceneMotion(npc, arrived: near ||
        (!tracking && (npc.position-goal).distance<.1));
  }

  void _finishSceneMotion(_SceneNpc npc, {required bool arrived}) {
    if (npc.departing || npc.followingPath || npc.stageControl.held) return;
    final motion = _sceneMap(_sceneMap(npc.actor?['scene_behavior'])['movement']);
    if (motion['source_turn'] == null) return;
    if (arrived && (motion['kind'] == 'departure' || motion['visit'] != null)) {
      arrived = (npc.position.dx / _gridWidth - _sceneNum(motion['x'])).abs() <= .06 &&
          (npc.position.dy / _gridHeight - _sceneNum(motion['y'])).abs() <= .06;
      if (arrived && !npc.fadingAtExit) {
        npc.fadingAtExit = true;
        return;
      }
    }
    widget.onMotionFinished?.call(<String, dynamic>{
      'scene_id': _sceneString(widget.assetPackage['scene_id']),
      'character_id': int.tryParse(npc.id), 'source_turn': motion['source_turn'],
      'x': npc.position.dx / _gridWidth, 'y': npc.position.dy / _gridHeight,
      if (motion['track'] == 'player') ...{
        'player_x': _player.dx / _gridWidth, 'player_y': _player.dy / _gridHeight,
      },
      'arrived': arrived,
    });
  }

  bool get _showHearing => !_editingThree && widget.nearbySpeech &&
      widget.textInputFocusNode?.hasFocus == true;

  List<Offset> _hearingPoints = const [];
  Object? _lastHearingKey;
  List<int> _voiceRays = const [];
  (Offset,Offset) _voiceGeometry(_IsoMetrics metrics) {
    final ground=_threeGround;
    if (_threeActive && !_threeFailed && ground!=null) {
      final yaw=_walkerYaw;
      final forward=yaw==null ? novelFacingVector(_facing) : Offset(math.sin(yaw),math.cos(yaw));
      return (novelHearingScale(ground.width,ground.length,8.90*1.05),forward);
    }
    final image=widget.playerImage;
    final height=image==null || widget.isFallbackPlayer ? 112.0 : novelSceneStandingSize(
        canvasSize:metrics.canvasSize,imageSize:Size(image.width.toDouble(),image.height.toDouble()),
        groundWidth:metrics.groundWidth,sideScroll:metrics.sideScroll,
        stage:_sceneMap(_displayFloor['stage'])).height;
    if (metrics.sideScroll) {
      return (novelHearingScale(metrics.groundWidth,metrics.groundHeight,height),novelFacingVector(_facing));
    }
    final tile=metrics.tileWidth/math.sqrt2;
    final dir=novelFacingVector(_facing);
    return (novelHearingScale(_gridWidth*tile,_gridHeight*tile,height),
        Offset(dir.dx+dir.dy,dir.dy-dir.dx)/math.sqrt2);
  }

  List<Offset> _hearingBoundary(_IsoMetrics metrics) {
    if (!_showHearing) return const [];
    final (scale,forward)=_voiceGeometry(metrics);
    final key=(_player,forward,scale,widget.assetPackage,_gridWidth,_gridHeight,metrics.three != null);
    if (key!=_lastHearingKey) {
      _lastHearingKey=key;
      final obstacles=_objects.where((o)=>_sceneString(o['movement'])=='blocked').take(100);
      _hearingPoints=novelHearingOutline(
        Offset(_player.dx/_gridWidth,_player.dy/_gridHeight),forward,scale,
        [for(final o in obstacles) Rect.fromLTWH(_sceneNum(o['x'])/_gridWidth,
          _sceneNum(o['y'])/_gridHeight,_sceneNum(o['width'],1)/_gridWidth,
          _sceneNum(o['height'],1)/_gridHeight)]);
      final ground=_threeGround;
      if (ground!=null && metrics.three!=null) {
        _voiceRays=[for(final uv in _hearingPoints) ...[
          ((uv.dx-_player.dx/_gridWidth)*ground.width*100).round(),
          ((uv.dy-_player.dy/_gridHeight)*ground.length*100).round(),
        ]];
      }
    }
    return _hearingPoints;
  }

  double _followClock = 0;
  void _updateFollowers(double dt) {
    _followClock -= dt;
    if (widget.isStoryActive || _waterPaused) return;
    final replan = _followClock <= 0;
    if (replan) _followClock = .32;
    final slots = <String,int>{};
    for (final npc in _sceneCharacters) {
      if (npc.departing || npc.stageControl.held) continue;
      if (_finishingSpeech(npc.id)) continue;
      final id = stringValue(asJsonMap(widget.npcVitals[npc.id])['follow_id']);
      if (id.isEmpty && !npc.followingPath) {
        npc.followPace.reset();
        npc.followLeader = null;
        continue;
      }
      final leader = id.isEmpty || id == 'player' ? null :
          _sceneCharacters.where((n)=>n.id==id && !n.departing).firstOrNull;
      final position = id=='player' ? _player : leader?.position;
      final gap = position==null ? 0.0 : (position-npc.position).distance;
      final slot = slots[id] ?? 0;
      slots[id] = slot+1;
      npc.followLeader = leader;
      npc.followSlot = slot;
      final paused = position == null || _resting(npc.id) || npc.pose == 'sleep';
      if (paused) npc.followPace.reset();
      if (paused || !npc.followPace.ready(gap, slot, npc.followingPath, dt)) {
        if (npc.followingPath) {
          npc.target=null;
          npc.motionPath.clear();
          npc.walkStrength=0;
          npc.followingPath=false;
        }
        continue;
      }
      // Never replace an acknowledged server move (pickup, visit, etc.).
      if (npc.followingPath ? !replan : npc.target != null) continue;
      final desired=novelFollowSlot(position,novelFacingVector(leader?.facing ?? _facing),slot);
      final center = _nearestWalkable(desired);
      final destination = npcStandingSlots(center, width:_gridWidth, height:_gridHeight,
          occupied:[_player, for(final other in _sceneCharacters)
            if(other!=npc && !other.departing) other.target ?? other.position],
          canStand:_canStand).firstOrNull ?? center;
      if (npc.target!=null && (npc.target!-destination).distance<.55) continue;
      final path=novelSceneFindPath(npc.position,destination,width:_gridWidth,height:_gridHeight,canStand:_canStand);
      npc.motionPath..clear()..addAll(path);
      if (path.isNotEmpty && !npc.followingPath) npc.poseLoadVersion++;
      npc.followingPath=path.isNotEmpty;
      npc.target=path.isEmpty ? null : destination;
    }
  }

  bool _tickSceneCharacters(double dt) {
    // Local motion leads the world clock snapshot. Don't replay a stale rest
    // between path segments or when the player briefly releases the stick.
    final delaying = _followRestDelay > 0;
    final moving = _driveVelocityPx.distance > .5 || _walkStrength > .03;
    _followRestDelay = moving ? 1.2 : math.max(0.0, _followRestDelay - dt);
    if (delaying != (_followRestDelay > 0) && _sceneCharacters.any((npc) {
      final vitals = asJsonMap(widget.npcVitals[npc.id]);
      return vitals['follow_id'] == 'player' && vitals['rest_until'] != null;
    })) {
      _syncSceneCharacters();
      _followClock = 0;
    }
    if (!_nativeRoom && widget.stage == null) _updateFollowers(dt);
    final stagePoints = <String, Offset>{
      if (widget.stage != null) ...{
        'player': _player,
        for (final n in _sceneCharacters)
          if (!n.departing && n.pose != 'sleep') n.id: n.position,
      },
    };
    var changed = _characterSpeech.active != null;
    final metrics = _sceneMetrics();
    final completedDepartures = <_SceneNpc>[];
    final visible = <String>{};
    final nearby = <String>{};
    final playerPoint = metrics.project(_player.dx, _player.dy, .03);
    for (final npc in _sceneCharacters) {
      if (npc.fadingAtExit) {
        if (npc.departureOpacity > 0) {
          changed = true;
          npc.departureOpacity = math.max(0, npc.departureOpacity - dt / .55);
          if (npc.departureOpacity == 0) _finishSceneMotion(npc, arrived: true);
        }
        continue;
      }
      if (npc.departing) {
        changed = true;
        final point = metrics.project(npc.position.dx, npc.position.dy, .03);
        final offscreen = _visibleSceneRect != null && !_visibleSceneRect!.inflate(60).contains(point);
        if (npc.target == null || offscreen) {
          npc.departureOpacity = math.max(0, npc.departureOpacity - dt / .55);
          if (npc.departureOpacity <= 0) completedDepartures.add(npc);
        }
      }
      final stageMove = npc.stageMovement;
      final speaking = stageMove == null && !npc.departing && _finishingSpeech(npc.id);
      var waitingForPlayer = false;
      if (!speaking && stageMove == null && npc.target != null) {
        final movement = _sceneMap(_sceneMap(npc.actor?['scene_behavior'])['movement']);
        if (movement['track'] == 'player' && !npc.followingPath && !npc.departing &&
            !widget.isStoryActive && !_waterPaused && !npc.stageControl.held) {
          npc.trackDelay -= dt;
          final gap = npcPlayerGap(npc.position, _player, _gridWidth, _gridHeight);
          if (gap <= .065 || (npc.trackDelay <= 0 && (npc.trackedPlayer == null ||
              npcPlayerGap(npc.trackedPlayer!, _player, _gridWidth, _gridHeight) > .015))) {
            _routeNpc(npc, movement, _player);
            changed = true;
            if (npc.target == null) {
              npc.walkStrength = 0;
              continue;
            }
          }
        }
        if (movement['kind'] == 'guide' && !npc.departing && !npc.followingPath &&
            npcPlayerGap(npc.position, _player, _gridWidth, _gridHeight) > .18) {
          npc.guideWait += dt;
          waitingForPlayer = npc.guideWait < 20;
          if (waitingForPlayer) npc.facing = npc.position.dx > _player.dx ? 'W' : 'E';
        }
        final conversationMove = !npc.followingPath &&
            (movement['kind'] == null || movement['kind'] == 'social') && movement['visit'] == null &&
            (npc.motionKey.startsWith('dialogue|') || _sceneInt(movement['source_turn']) < 0);
        final currentGap = (metrics.project(npc.position.dx,npc.position.dy)-playerPoint).distance;
        final destinationGap = (metrics.project(npc.target!.dx,npc.target!.dy)-playerPoint).distance;
        final personalSpace = math.max(48.0, metrics.canvasSize.height *
          novelSceneCharacterHeightRatio(_sceneMap(_displayFloor['stage'])) * .65);
        if (!npc.departing && conversationMove && currentGap <= personalSpace && destinationGap < currentGap) {
          final inRange = movement['track']=='player'
              ? npcPlayerGap(npc.position,_player,_gridWidth,_gridHeight)<=.085
              : (npc.position.dx/_gridWidth-_sceneNum(movement['x'],-2)).abs()<=.06 &&
                (npc.position.dy/_gridHeight-_sceneNum(movement['y'],-2)).abs()<=.06;
          if (inRange || movement['source_turn']==null) {
            _finishSceneMotion(npc,arrived:inRange);
            npc.target=null;npc.motionPath.clear();npc.walkStrength=0;changed=true;
          }
        }
      }
      final path = stageMove?.path ?? npc.motionPath;
      final canWalk = !_nativeRoom && !speaking && !waitingForPlayer && (stageMove != null ? path.isNotEmpty :
          npc.target != null && (!widget.isStoryActive || npc.departing));
      if (canWalk && !_waterPaused) {
        if (npc.pose != 'stand') {
          _activateScenePose(npc, 'stand', null, '');
        }
        if (npc.poseTransition >= 1 && path.isNotEmpty) {
          final next = path.first;
          final delta = next - npc.position;
          final pixels = (metrics.project(next.dx, next.dy) -
              metrics.project(npc.position.dx, npc.position.dy)).distance;
          final leader = npc.followLeader;
          final speed = npc.followingPath
              ? npc.followPace.advance(
                  ((leader?.position ?? _player) - npc.position).distance,
                  npc.followSlot,
                  leader == null ? _driveVelocityPx.distance :
                      (leader.followingPath ? leader.followPace.speed : _sceneNpcMoveSpeedPx),
                  _maxMoveSpeedPx, dt)
              : _sceneNpcMoveSpeedPx * (stageMove == null && !npc.departing ? npc.routePace : 1);
          final fraction = pixels <= .01 ? 1.0 : math.min(1.0, speed * dt / pixels);
          final candidate = npc.position + delta * fraction;
          if (_canStand(candidate)) {
            npc.position = candidate;
            npc.facing = delta.dx.abs() > delta.dy.abs()
                ? (delta.dx >= 0 ? 'E' : 'W') : (delta.dy >= 0 ? 'S' : 'N');
            npc.walkStrength = .75;
            npc.walkPhase = (npc.walkPhase + math.min(pixels, speed * dt) * .10) % (math.pi * 2);
            if (fraction >= 1.0) path.removeAt(0);
          } else if(stageMove==null && !npc.departing && !npc.followingPath && npc.routeRetries<2){
            npc.routeRetries++;
            final motion=_sceneMap(_sceneMap(npc.actor?['scene_behavior'])['movement']);
            _routeNpc(npc,motion,npc.target!);
            changed=true;
            continue;
          } else {
            path.clear();
          }
          changed = true;
        }
        if (stageMove == null && path.isEmpty) {
          final motion = _sceneMap(_sceneMap(npc.actor?['scene_behavior'])['movement']);
          final reached = (npc.position - npc.target!).distance < .1;
          if (!npc.followingPath && motion['track'] == 'player' && reached &&
              npcPlayerGap(npc.position, _player, _gridWidth, _gridHeight) > .075) {
            _routeNpc(npc, motion, _player);
            continue;
          }
          npc.routePace = 1;
          if (npc.followingPath) npc.followPace.reset();
          _finishSceneMotion(npc, arrived: reached);
          npc.target = null;
          npc.followingPath = false;
          npc.walkStrength = 0;
          unawaited(_loadScenePose(npc, _sceneCharactersEpoch));
        }
      } else {
        npc.walkStrength = 0;
      }
      final look = stagePoints[stageMove?.target ?? widget.stage?.attentionFor(npc.id)];
      if (!_nativeRoom && look != null && !npc.departing && npc.pose != 'sleep' &&
          (stageMove != null ? path.isEmpty : !canWalk) &&
          (look.dx - npc.position.dx).abs() > .02) {
        final facing = stageMove?.facing(npc.position, look) ??
            (npc.position.dx > look.dx ? 'W' : 'E');
        if (npc.facing != facing || npc.walkStrength != 0) changed = true;
        npc.facing = facing;
        npc.walkStrength = 0;
      }
      final point = metrics.project(npc.position.dx, npc.position.dy, .03);
      if (_visibleSceneRect == null || _visibleSceneRect!.inflate(80).contains(point)) visible.add(npc.id);
      if ((point - playerPoint).distance < metrics.tileWidth * 3.2) nearby.add(npc.id);
      if (npc.poseTransition < 1) {
        npc.poseTransition = (npc.poseTransition + dt / .32).clamp(0.0, 1.0).toDouble();
        if (npc.poseTransition == 1) {
          _disposeUiImage(npc.previousPoseImage);
          npc.previousPoseImage = null;
          npc.previousPose = npc.pose;
        }
        changed = true;
      }
    }
    final dialogue = novelSceneConversation.value;
    final conversationActive = novelSceneConversationActive(dialogue,DateTime.now().millisecondsSinceEpoch,
        sceneId:_sceneString(widget.assetPackage['scene_id']));
    if (_sceneConversationWasActive != conversationActive) changed = true;
    _sceneConversationWasActive = conversationActive;
    _characterSpeech.tick(dt, enabled: widget.speechEnabled && widget.stage == null && !conversationActive,
      sceneId: _sceneString(widget.assetPackage['scene_id']),
      actors: [for (final npc in _sceneCharacters.where((npc) => !npc.departing && !npc.stageControl.held)) <String, dynamic>{
        ...?npc.actor,
        'scene_behavior': <String, dynamic>{
          ..._sceneMap(npc.actor?['scene_behavior']),
          if (npc.pose == 'sleep') 'pose': 'sleep',
        },
      }],
      visibleIds: visible, nearbyIds: nearby);
    for (final npc in completedDepartures) {
      _sceneCharacters.remove(npc);
      _disposeSceneCharacter(npc);
    }
    final active = _characterSpeech.active;
    final cues = _dialogueCues(dialogue);
    final stamp = (dialogue['at'] as num?)?.toInt();
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final npc in _sceneCharacters) {
      if (npc.departing || npc.stageControl.held) {
        npc.queuedReply = null;
        continue;
      }
      if (npc.replyStamp != stamp) {
        npc.replyStamp = stamp;
        npc.replyIndex = -1;
        npc.queuedReply = null;
      }
      if (conversationActive) {
        npc.queuedReply ??= cues.where((c) => c.index > npc.replyIndex &&
            '${c.reply['id']}' == npc.id).firstOrNull;
      }
      final cue = npc.queuedReply;
      if (cue != null) {
        changed = true;
        npc.line = null; npc.lineAge = 0; npc.lineLeft = 0;
        if (now < cue.release) continue;
        npc.queuedReply = null;
        npc.replyIndex = cue.index;
        final reply = cue.reply;
        final movement = _sceneMap(reply['movement']);
        final moves = reply['approach'] == true || movement.isNotEmpty;
        final requestedPose = _sceneString(reply['pose'], npc.pose);
        final pose = !moves && reply['pose_change'] != true && requestedPose == 'stand'
            ? npc.pose : requestedPose;
        npc.actor = {...?npc.actor, 'scene_behavior': {
          ..._sceneMap(npc.actor?['scene_behavior']), 'pose': pose,
          if (movement.isNotEmpty) 'movement': movement,
        }};
        final receipt = movement['source_turn'];
        final motionKey = receipt == null ? 'dialogue|${npc.replyStamp}|${npc.replyIndex}'
            : "${widget.assetPackage['scene_id']}|$receipt";
        if (moves && npc.motionKey != motionKey) {
          npc.motionKey = motionKey;
          npc.routeRetries = 0;
          npc.followingPath = false;
          final destination = _nearestWalkable(Offset(
            _sceneNum(movement['x'], _player.dx/_gridWidth)*_gridWidth,
            _sceneNum(movement['y'], _player.dy/_gridHeight)*_gridHeight));
          _routeNpc(npc, movement, destination);
        }
        unawaited(_loadScenePose(npc, _sceneCharactersEpoch));
        continue;
      }
      npc.line = active?.actorId == npc.id ? active!.text : null;
      npc.lineAge = active?.actorId == npc.id ? active!.age : 0;
      npc.lineLeft = active?.actorId == npc.id ? active!.remaining : 0;
    }
    for (final npc in _sceneCharacters) {
      npc.dialogueLook = null;
    }
    final turn = conversationActive && widget.stage == null
        ? novelSceneBubblePlayback(dialogue, null, now) : null;
    _frameDialogue(metrics, turn, dialogue, moving, dt);
    if (conversationActive && widget.stage == null) {
      if (turn != null && turn.targetId.isNotEmpty) {
        final positions = <String, Offset>{
          'player': playerPoint,
          for (final npc in _sceneCharacters)
            if (!npc.departing) npc.id: metrics.project(npc.position.dx, npc.position.dy, .03),
        };
        for (final npc in _sceneCharacters) {
          final other = positions[turn.partnerOf(npc.id)];
          final here = positions[npc.id];
          if (other == null || here == null || npc.stageControl.held ||
              npc.pose != 'stand' || npc.walkStrength > .01) continue;
          npc.dialogueLook = turn.partnerOf(npc.id);
          if (_nativeRoom) continue;
          final dx = other.dx - here.dx;
          if (dx.abs() > 1) npc.facing = dx < 0 ? 'W' : 'E';
        }
      }
    }
    _sampleSpatialSnapshot(metrics);
    return changed || active != null || conversationActive;
  }

  void _sampleSpatialSnapshot(_IsoMetrics metrics) {
    _lastSpatialSample = DateTime.now();
    final (voiceScale,voiceForward)=_voiceGeometry(metrics);
    widget.onSpatialSnapshot?.call(<String, dynamic>{
      'scene_id': _sceneString(widget.assetPackage['scene_id']),
      'npc_exits': _npcExits(),
      'stage_ready': !_threeActive || _threeFailed || _threeSceneReady,
      if (_arrival.isNotEmpty) 'stage_actor_ids': [
        for (final npc in _sceneCharacters)
          if (!npc.departing && !npc.fadingAtExit && (_nativeRoom ? _visibleRoomActors.contains(npc.id) : npc.image != null)) npc.id,
      ],
      'captured_at_ms': _lastSpatialSample!.millisecondsSinceEpoch,
      if(_actualSceneLayout.isNotEmpty)'layout':_actualSceneLayout,
      if (_storefrontActors.isNotEmpty) 'storefront_actors': _liveStorefrontActors,
      'player': <String, dynamic>{'x': _player.dx / _gridWidth, 'y': _player.dy / _gridHeight,
        'facing': _facing,
        'voice': [voiceScale.dx,voiceScale.dy,voiceForward.dx,voiceForward.dy],
        'moving': _driveVelocityPx.distance > .5 || _walkStrength > .03},
      'sound_blockers': [for (final object in _objects)
        if (_sceneString(object['movement']) == 'blocked') <String,dynamic>{
          'x': _sceneNum(object['x'])/_gridWidth, 'y': _sceneNum(object['y'])/_gridHeight,
          'w': _sceneNum(object['width'],1)/_gridWidth, 'h': _sceneNum(object['height'],1)/_gridHeight}],
      'actors': [for (final npc in _sceneCharacters.where((npc) => !npc.departing && !npc.fadingAtExit)) <String, dynamic>{
        'id': npc.id, 'name': npc.name, 'x': npc.position.dx / _gridWidth,
        'y': npc.position.dy / _gridHeight, 'pose': npc.pose,
      }],
    });
  }

  JsonMap get _grid => _sceneMap(widget.assetPackage['grid']);

  // _canStand() (collision) runs this list twice per call, and is itself
  // called dozens of times per motion tick (binary search x steps). Without
  // caching, every call rebuilt the whole list via map/where/toList, which
  // showed up as real per-frame cost on scenes with many objects. Cache by
  // identity of the raw 'objects' payload so it's only rebuilt when the
  // asset package actually changes.
  List<JsonMap>? _objectsCache;
  Object? _objectsCacheKey;
  // identical(null, null) 在 Dart 里恒为 true，所以只用 identical 判等无法
  // 区分"从未缓存过"和"缓存的就是 null"这两种情况。加一个独立的 bool 标记
  // 是否已经真正算过一次，避免 rawObjects 恰好是 null 时缓存分支被跳过、
  // _objectsCache 永远未赋值，最终 `_objectsCache!` 断言崩溃。
  bool _hasCachedObjects = false;

  List<JsonMap> get _objects {
    final rawObjects = widget.assetPackage['objects'];
    if (!_hasCachedObjects || !identical(rawObjects, _objectsCacheKey)) {
      _hasCachedObjects = true;
      _objectsCacheKey = rawObjects;
      _objectsCache = _sceneList(rawObjects)
          .map(_sceneMap)
          .where((item) => item.isNotEmpty)
          .toList(growable: false);
    }
    return _objectsCache!;
  }

  int get _gridWidth => _sceneInt(_grid['width'], 32).clamp(1, 200).toInt();
  int get _gridHeight => _sceneInt(_grid['height'], 32).clamp(1, 200).toInt();

  void _resetPlayer() {
    _tileIntent = Offset.zero;
    _shot.mix = 0;
    _shot.zoom = 1;
    _dismissedShot = null;
    _stopMotionLoop();
    _lastMotionAt = null;
    _driveVelocityPx = Offset.zero;
    _velocityPx = Offset.zero;
    _walkStrength = 0.0;
    _idlePhase = 0.0;
    _cameraWorldPos = null;
    _smoothedVelocity = Offset.zero;
    _joystickIntent = Offset.zero;
    _joystickActive = false;
    _pressedKeys.clear();

    final spawn = _sceneMap(widget.assetPackage['player_spawn']);
    final x = _sceneNum(spawn['x'], _gridWidth / 2).floor();
    final y = _sceneNum(spawn['y'], _gridHeight / 2).floor();
    _walkerYaw = null;
    _facing = _normalizeFacing(_sceneString(spawn['facing'], 'S'));
    _renderedCamera=null;
    _tileWarp++;
    _player = _nearestWalkable(Offset(x + .5, y + .5));
    _cameraWorldPos = _sceneMetrics().project(_player.dx, _player.dy);
    _walkPhase = 0.0;
  }

  JsonMap? _contact;
  Object? _walkMaskKey;
  Object? _streetKey;
  BeachWalkMask? _walkMask;
  JsonMap? _preparedStreet;

  BeachWalkMask? get _beach {
    final raw = _sourceFloor['street'];
    if (raw is! Map) return null;
    // Older painted streets can already have a calibrated walk mask in the save.
    if (_sourceFloor['map_layout'] == 'horizontal_street' && raw['walk_mask'] == null) return null;
    final street = _sceneMap(raw);
    final contact = _regionUrl == _sourceFloor['url'] &&
        (_sceneList(street['segments']).isEmpty || street['composite_url'] != null) ? _contact : null;
    final key = contact ?? street['walk_mask'];
    if (!identical(key, _walkMaskKey) || !identical(raw, _streetKey)) {
      _walkMaskKey = key;
      _streetKey = raw;
      final source = contact == null ? street : {...street, ...contact};
      _walkMask = BeachWalkMask.parse(source);
      final spans = _walkMask?.spans;
      _preparedStreet = spans == null ? source : {
        ...source,
        'walk_mask': {..._sceneMap(source['walk_mask']), 'spans': spans},
      };
    }
    return _walkMask;
  }

  JsonMap? get _renderStreet {
    if (_customThreeSource != null || _sourceFloor['street'] is! Map) return null;
    if (_beach == null) {
      final street = _sceneMap(_sourceFloor['street']);
      if (_contact?['patches'] != null && _regionUrl == _sourceFloor['url']) {
        return {...street, 'patches': _contact!['patches']};
      }
      return street;
    }
    return _preparedStreet;
  }

  Offset _nearestWalkable(Offset point) {
    final mask = _beach;
    if (mask != null) return mask.nearest(point, _gridWidth, _gridHeight);
    return _nearestSceneWalkable(
      point,
      _gridWidth,
      _gridHeight,
      _objects,
      _playerRadius,
    );
  }

  bool _canStand(Offset point) =>
      (_beach?.allows(point, _gridWidth, _gridHeight) ?? true) &&
      _canStandInScene(
        point,
        _gridWidth,
        _gridHeight,
        _objects,
        _beach?.fullFrame == true ? 0 : _playerRadius,
      );

  Offset _axisAdvance(Offset start, double targetValue, bool xAxis) {
    final direct = xAxis
        ? Offset(targetValue, start.dy)
        : Offset(start.dx, targetValue);
    if (_canStand(direct)) return direct;
    if (!_canStand(start)) return start;

    final startValue = xAxis ? start.dx : start.dy;
    var lo = 0.0;
    var hi = 1.0;
    var best = start;
    for (var i = 0; i < 18; i++) {
      final t = (lo + hi) / 2;
      final value = startValue + (targetValue - startValue) * t;
      final candidate = xAxis ? Offset(value, start.dy) : Offset(start.dx, value);
      if (_canStand(candidate)) {
        lo = t;
        best = candidate;
      } else {
        hi = t;
      }
    }
    return best;
  }

  Offset _movePlayerTarget(Offset start, Offset target) {
    if (_canStand(target)) return target;

    Offset tryOrder(bool xFirst) {
      var p = start;
      if (xFirst) {
        p = _axisAdvance(p, target.dx, true);
        p = _axisAdvance(p, target.dy, false);
      } else {
        p = _axisAdvance(p, target.dy, false);
        p = _axisAdvance(p, target.dx, true);
      }
      return p;
    }

    final a = tryOrder(true);
    final b = tryOrder(false);
    return (a - target).distanceSquared <= (b - target).distanceSquared ? a : b;
  }

  Offset _normalized(Offset value) {
    final length = value.distance;
    if (length <= .0001) return Offset.zero;
    if (length <= 1) return value;
    return Offset(value.dx / length, value.dy / length);
  }

  bool _isMoveKey(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.keyW ||
      key == LogicalKeyboardKey.keyA ||
      key == LogicalKeyboardKey.keyS ||
      key == LogicalKeyboardKey.keyD ||
      key == LogicalKeyboardKey.arrowUp ||
      key == LogicalKeyboardKey.arrowDown ||
      key == LogicalKeyboardKey.arrowLeft ||
      key == LogicalKeyboardKey.arrowRight;

  Offset _keyboardIntent() {
    var x = 0.0;
    var y = 0.0;
    if (_pressedKeys.contains(LogicalKeyboardKey.keyW) ||
        _pressedKeys.contains(LogicalKeyboardKey.arrowUp)) y -= 1;
    if (_pressedKeys.contains(LogicalKeyboardKey.keyS) ||
        _pressedKeys.contains(LogicalKeyboardKey.arrowDown)) y += 1;
    if (_pressedKeys.contains(LogicalKeyboardKey.keyA) ||
        _pressedKeys.contains(LogicalKeyboardKey.arrowLeft)) x -= 1;
    if (_pressedKeys.contains(LogicalKeyboardKey.keyD) ||
        _pressedKeys.contains(LogicalKeyboardKey.arrowRight)) x += 1;
    return _normalized(Offset(x, y));
  }

  Offset _combinedMoveIntent() {
    final keyboard = _keyboardIntent();
    if (keyboard != Offset.zero) return keyboard;
    if (!_joystickActive) return Offset.zero;
    return _normalized(_joystickIntent);
  }

  void _ensureMotionLoop() {
    if (_motionTimer != null) return;
    _lastMotionAt = DateTime.now();
    _motionTimer = Timer.periodic(const Duration(milliseconds: 16), (_) => _motionTick());
  }

  void _stopMotionImmediately({bool repaint = true}) {
    final needsRepaint = _tileIntent != Offset.zero || _driveVelocityPx != Offset.zero ||
        _velocityPx != Offset.zero ||
        _walkStrength > .001;
    _driveVelocityPx = Offset.zero;
    _velocityPx = Offset.zero;
    _smoothedVelocity = Offset.zero;
    _walkStrength = 0;
    _walkPhase = 0;
    _dustParticles.clear();
    _tileIntent = Offset.zero;
    _stopMotionLoop();
    _lastMotionAt = null;
    if (repaint && needsRepaint && mounted) setState(() {});
  }

  void _setJoystickActive(bool active) {
    _joystickActive = active && widget.movementEnabled;
    active = _joystickActive;
    if (!active) {
      _joystickIntent = Offset.zero;
      if (_keyboardIntent() == Offset.zero) {
        _stopMotionImmediately();
      }
    }
  }

  void _setJoystickIntent(Offset value) {
    if (!widget.movementEnabled || !_joystickActive) {
      _joystickIntent = Offset.zero;
      return;
    }
    _joystickIntent = _normalized(value);
    if (_joystickIntent.distance <= .03) {
      _joystickIntent = Offset.zero;
      if (_keyboardIntent() == Offset.zero) {
        _stopMotionImmediately();
      }
      return;
    }
    if (_playerActionsVisible) setState(() => _playerActionsVisible = false);
    if (widget.playerPose == 'crouch') widget.onPlayerMoveRequested?.call();
    _ensureMotionLoop();
  }

  void _clearKeyboardMovement() {
    if (_pressedKeys.isEmpty) return;
    _pressedKeys.clear();
    if (!_joystickActive || _joystickIntent.distance <= .03) {
      _stopMotionImmediately();
    }
  }

  String? _customThreeSource;
  final _tileFollow = TileFollow();
  double _orbitYaw=.38, _orbitTilt=0, _orbitScale=.75, _pinchStart=1;
  bool get _canInspect => !_continuousStreet && !_depthRoom && !_inside202 && !_editingThree && widget.movementEnabled &&
      _IsoMetrics.forScene(_gridWidth, _gridHeight, _displayFloor).sideScroll;
  bool get _canToggleView => !_depthRoom && !_asagayaPlate && !_editingThree && _threeActive && !_threeFailed &&
      tileControls.freeOrbit && _threeGround != null;

  void _toggleView() {
    if (!_canToggleView) return;
    setState(() {
      _streetExpanded = false;
      _overview = !_overview;
      if (!_overview) _orbitScale = .75;
    });
  }

  Future<void> _openConsole() async {
    if (!_canInspect) return;
    await showTileConsole(
      context,
      editor: _sceneMetrics().three == null ? null : () {
        if (!mounted || _threeGround == null) return;
        _clearKeyboardMovement();
        _stopMotionImmediately();
        setState(() => _editingThree = true);
      },
      retry: !_threeFailed ? null : () {
        if (!mounted) return;
        setState(() {
          _threeFailed = false;
          _threeVersion++;
        });
      },
    );
  }

  bool _overview=false;
  bool _streetExpanded = true;
  bool get _curvedStreet => !_asagayaPlate;
  double _streetScale = 1;
  bool get _landscapePlate {
    if (!_continuousStreet) return false;
    final street = _sceneMap(_sourceFloor['street']);
    if (_sourceFloor['map_layout'] == 'horizontal_street' && street['walk_mask'] == null) return false;
    return street['painted_ground'] == true && _sceneList(street['segments']).isEmpty;
  }

  double get _streetBaseZoom => _curvedStreet ? .56 : _landscapePlate ? .31 : .268;

  Map<String, ({Uint8List day, Uint8List night})> _shopArt = const {};
  double _streetInset = 0;

  bool get _generatedStreet => _sceneMap(_sourceFloor['street'])['version'] == 1 &&
      _sceneList(_sourceFloor['buildings']).isNotEmpty;
  bool get _streetCamera => _generatedStreet || _asagayaPlate;
  bool get _shoppingStreet => _continuousStreet || _generatedStreet || const {'商店街', '商业街'}.contains(
      _sceneString(widget.assetPackage['name'], widget.sceneName).trim());

  bool get _continuousStreet => _sceneMap(_sourceFloor['street'])['version'] == 2;
  bool get _depthRoom => _sceneMap(_sourceFloor['room'])['version'] == 1;
  bool get _asagayaPlate => _continuousStreet || _sourceFloor['street'] == null && _sceneString(widget.assetPackage['scene_id']) == 'scene_b5454e5bbc';

  bool get _streetBoard => (_asagayaPlate && !_editingThree && _customThreeSource == null) ||
      _shoppingStreet && _streetExpanded &&
      !_editingThree && _customThreeSource == null && !_overview &&
      widget.canExitStory && tileControls.freeOrbit &&
      MediaQuery.sizeOf(context).aspectRatio >= 1.4;

  void _reserveStreetSpace(double height) {
    if (_streetInset == height || widget.onStreetInset == null) return;
    _streetInset = height;
    final notify = widget.onStreetInset;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_streetInset == height) notify?.call(height);
    });
  }

  List<StreetDestination> _streetDestinations() {
    final shops = <StreetDestination>[];
    for (final entry in _shopArt.entries) {
      final options = widget.doors.where((door) =>
          door['leaving'] != true && door['building'] == entry.key).toList();
      if (options.isEmpty) continue;
      final open = options.where(_openForBusiness).toList();
      final name = options.length == 1 ? _sceneString(options.first['name']) :
          _sceneString(_tileBuildings.where((b) =>
              b['building_scene_id'] == entry.key).firstOrNull?['name'], '店铺');
      shops.add(StreetDestination(name: name, image: entry.value.day, nightImage: entry.value.night,
        open: open.isNotEmpty,
        onTap: open.isNotEmpty && widget.navigationEnabled && widget.movementEnabled &&
            !widget.worldPaused ? () => widget.onDoor(open) : null));
    }
    return shops;
  }

  double get _fitZoom {
    final ground=_threeGround;
    if(ground==null)return .2;
    final aspect=MediaQuery.sizeOf(context).aspectRatio;
    return math.min(.6,ground.overviewZoom(aspect,_orbitYaw,_tilePitch));
  }
  void _scaleOrbit(double zoom){
    if (_streetBoard && _streetCamera) {
      setState(() => _streetScale = (zoom / _streetBaseZoom).clamp(.8, 1.55).toDouble());
      return;
    }
    final minZoom=_fitZoom;
    setState((){
      _streetExpanded = false;
      _overview=zoom<=minZoom+.00001;
      if(!_overview)_orbitScale=zoom.clamp(minZoom,1.8)/tileControls.zoom;
    });
  }
  double get _tilePitch {
    if (_streetBoard) {
      if (_sourceFloor['map_layout'] == 'open_25d') return math.pi / 6;
      if (_landscapePlate) return 27 * math.pi / 180;
      if (_streetCamera) return _curvedStreet ? .53 : math.pi / 6;
      return .56;
    }
    return tileControls.freeOrbit
        ? (tileControls.depth + _orbitTilt).clamp(.25, 1.43).toDouble()
        : tileControls.depth;
  }
  double get _tileZoom{
    if (_streetBoard && (_threeGround != null || _asagayaPlate)) {
      if (_asagayaPlate) {
        final aspect = MediaQuery.sizeOf(context).aspectRatio;
        // The walkable width covers 90% of the artwork. Keep a unit inside each edge.
        final street = _sceneMap(_sourceFloor['street']);
        final width = street['square'] == true ? 190.0 : _sceneInt(street['width'], 2176) / 4 - 2;
        final verticalFit = _landscapePlate ? 24 / (180 * math.sin(_tilePitch)) : 48 / 180;
        return math.max(_streetBaseZoom * _streetScale, math.max(verticalFit, aspect * 48 / width));
      }
      if (_streetCamera) return _streetBaseZoom * _streetScale;
      return _threeGround!.overviewZoom(MediaQuery.sizeOf(context).aspectRatio, .035, .56)
          .clamp(.12, .35).toDouble();
    }
    if(!tileControls.freeOrbit)return tileControls.zoom;
    return _overview?_fitZoom:(tileControls.zoom*_orbitScale).clamp(_fitZoom,1.8).toDouble();
  }
  List<double>? _renderedCamera;

  bool _threeSceneReady = false;
  String _doorContact = '';
  String _nearbyFacade = '';
  Offset? _facadeAnchor;
  bool _inside202 = false;
  bool _atRoomExit = false;
  bool? _roomLamp;
  bool _roomTorch = false;

  bool get _at202 => _asagayaPlate && _streetBoard && _threeSceneReady &&
      !_threeFailed && _doorContact == 'local-room-202';

  int get _roomMinute => widget.crowdGame?.storyClock.minuteOfDay ??
      (widget.environmentNightMix > .5 ? 1260 : 720);

  bool get _lampOn => _roomLamp ?? (widget.environmentNightMix >= .4 ||
      const {'heavyRain', 'thunderstorm', 'blizzard', 'sandstorm'}
          .contains(widget.environmentWeather));

  // Reuse the same physical scale for WebGL, flat rendering and hit tests.
  JsonMap _poseSpec(String pose, dynamic standing, dynamic sprite) {
    if (pose == 'stand' || standing == null || sprite == null) return const {};
    final base = Size(standing.width.toDouble(), standing.height.toDouble());
    final rect = novelScenePoseRect(ground: Offset.zero, standingSize: base,
        spriteSize: Size(sprite.width.toDouble(), sprite.height.toDouble()),
        standingDrawWidth: base.width, pose: pose);
    return {'pose': pose, 'heightRatio': rect.height / base.height};
  }

  List<JsonMap> _room202People() {
    final people = <String, JsonMap>{};
    final street = {for (final npc in _sceneCharacters)
      if (!npc.departing && npc.actor?['ephemeral'] != true) npc.id: npc};
    bool followsPlayer(String id) {
      final seen = <String>{};
      while (street.containsKey(id) && seen.add(id)) {
        id = stringValue(asJsonMap(widget.npcVitals[id])['follow_id']);
        if (id == 'player') return true;
      }
      return false;
    }

    for (final npc in street.values) {
      final zone = asJsonMap(_arrival['actors'])[npc.id];
      final anchor = stageAnchors[zone];
      if ((npc.isAvatar && anchor == null) || (!_depthRoom && !followsPlayer(npc.id))) continue;
      people[npc.id] = {
        if (anchor != null && !_following(npc.id) && !_resting(npc.id) && npc.pose == 'stand') ...{
          'zone': zone, 'anchor': [anchor.dx, anchor.dy],
          'hold': stringValue(_arrival['event_id']).isNotEmpty,
        },
        'id': npc.id,
        ..._poseSpec(npc.pose, npc.image, npc.poseImage),
        'url': npc.pose != 'stand' && npc.poseImage != null && npc.poseUrl.isNotEmpty ? npc.poseUrl :
            (npc.loadedPortraitUrl.isNotEmpty ? npc.loadedPortraitUrl : _sceneString(npc.actor?['portrait_url'])),
        'name': npc.name,
        'following': followsPlayer(npc.id),
        'controlled': npc.stageControl.held,
        'opacity': npc.departureOpacity,
        if (_nativeRoom && npc.target!=null && !npc.followingPath && !npc.stageControl.held)
          'order': [npc.motionKey,npc.target!.dx/_gridWidth,npc.target!.dy/_gridHeight,
            npc.trackedPlayer!=null],
        'resting': npc.fadingAtExit || _finishingSpeech(npc.id) || _resting(npc.id) || npc.pose != 'stand',
        if (npc.dialogueLook != null) 'look': npc.dialogueLook,
        if (npc.pose != 'sleep' && widget.stage != null) ...{
          'look': npc.stageMovement?.target ?? widget.stage?.attentionFor(npc.id),
          if (npc.stageMovement case final move?) ...{
            'cue': move.turn,
            'action': move.action.name,
          },
        },
      };
    }
    if (_depthRoom) return people.values.toList(growable: false);
    // Atlas regions can contain people from several locations. Only accept
    // people explicitly present in this apartment, never the whole region.
    final map = widget.crowdGame?.sceneMap;
    if (map != null) {
      final nodes = [
        ...map.targets, ...map.majorScenes,
        for (final region in map.worldRegions)
          for (final place in region.places) place.node,
      ];
      for (final node in nodes) {
        if (node.parentSceneId.isNotEmpty && node.parentSceneId != map.currentSceneId) continue;
        for (final person in node.presentCharacters) {
          final location = _sceneString(person['location']).replaceAll(RegExp(r'\s+'), '');
          final id = _sceneString(person['id']);
          if (id.isEmpty || id == 'player' || street.containsKey(id)) continue;
          if (person['scene_id'] != 'local-room-202' &&
              !const {'202公寓', '公寓202', '202室', '202号公寓'}.contains(location)) {
            continue;
          }
          final portrait = _sceneString(person['portrait_url']);
          final stored = _sceneString(_sceneMap(person['scene_behavior'])['pose']);
          final pose = novelDevCharacterPosePreview.value ??
              (_sleeping(id) ? 'sleep' : stored == 'sleep' || !_resting(id) ? stored : 'crouch');
          final resting = const {'sleep', 'sit', 'crouch'}.contains(pose);
          final art = resting
              ? novelScenePoseUrl(portrait, pose, _sceneMap(person['pose_assets']))
              : '';
          people[id] = {
            'id': id,
            'url': art.isEmpty ? portrait : art,
            if (art.isNotEmpty) 'pose': pose,
            'name': _sceneString(person['name']),
            'resting': resting,
          };
        }
      }
    }
    return people.values.toList(growable: false);
  }

  void _toggleRoom202() {
    if (_depthRoom) {
      final exits = widget.doors.where((door) => door['leaving'] == true).toList();
      if (exits.isNotEmpty) widget.onDoor(exits);
      return;
    }
    _clearKeyboardMovement();
    _stopMotionImmediately(repaint: false);
    setState(() {
      _inside202 = !_inside202;
      _atRoomExit = false;
      _roomLamp = null;
      _roomTorch = false;
    });
  }

  String _staffScene = '';
  List<JsonMap> _storefrontActors = const [];
  List<JsonMap> get _liveStorefrontActors {
    if (!_threeActive || !_threeSceneReady || _editingThree || _threeFailed ||
        _staffScene != _crowdIdentity || _storefrontActors.isEmpty) return const [];
    return [
      for (final post in _storefrontActors)
        if (!_sceneCharacters.any((n) => n.id == post['id']) &&
            widget.doors.any((d) => _sceneMap(d['staff'])['id'] == post['id'] && _openForBusiness(d)))
          post,
    ];
  }
  final _staffRolls = <String, double>{};

  JsonMap _businessFor(JsonMap door) {
    if (_crowdKey == _crowdIdentity) {
      final updates = _crowd?['business_updates'];
      if (updates is Map && updates[door['building']] is Map) {
        return _sceneMap(updates[door['building']]);
      }
    }
    return _sceneMap(door['business']);
  }

  bool _openForBusiness(JsonMap door) {
    if (door['leaving'] == true) return true;
    final minute = widget.crowdGame?.storyClock.minuteOfDay;
    final schedule = _businessFor(door);
    if (minute == null || schedule.isEmpty) return true;
    final start = _sceneInt(schedule['start']);
    final end = _sceneInt(schedule['end'], 1440);
    return start < end
        ? minute >= start && minute < end
        : minute >= start || minute < end;
  }

  // Roll once per visit, independent of frame updates and camera changes.
  JsonMap _shopParams() {
    if (_staffScene != _crowdIdentity) {
      _storefrontActors = const [];
      _staffScene = _crowdIdentity;
      _staffRolls.clear();
    }
    final shops = <String, dynamic>{};
    final present = _sceneCharacters.map((npc) => npc.id).toSet();
    final staffByBuilding = {
      for (final door in widget.doors)
        if (door['staff'] is Map)
          _sceneString(door['building']): _sceneMap(door['staff']),
    };
    for (final door in widget.doors) {
      final id = _sceneString(door['building']);
      if (door['leaving'] == true || id.isEmpty || shops.containsKey(id)) continue;
      final schedule = _businessFor(door);
      final open = _openForBusiness(door);
      final roll = _staffRolls.putIfAbsent(id, _sceneRandom.nextDouble);
      final chance = _sceneInt(schedule['chance'], 35).clamp(0, 100);
      final staff = staffByBuilding[id];
      final actorId = _sceneString(staff?['id']);
      final portrait = _sceneString(staff?['portrait_url']);
      final staffed = open && roll * 100 < chance && actorId.isNotEmpty &&
          portrait.isNotEmpty && !present.contains(actorId);
      shops[id] = {
        'closed': !open,
        'retail': schedule.isNotEmpty,
        'call': staffed ? _sceneString(schedule['call']) : '',
        if (staffed && schedule['lines'] is List) 'lines': schedule['lines'],
        if (staffed) 'staff': {'id': actorId, 'url': portrait},
      };
    }
    return shops;
  }

  List<JsonMap> get _doorOptions {
    if (!widget.movementEnabled || _editingThree || _customThreeSource != null) return const [];
    var contact = _doorContact;
    if (!_threeActive || _threeFailed) {
      final building = _nearbyBuilding();
      contact = building == null ? '' : _sceneString(_tileBuildings
          .where((entry) => _sceneString(entry['id']) == _objectId(building))
          .firstOrNull?['building_scene_id']);
    }
    return widget.doors.where((door) => door['leaving'] == true ||
        (contact.isNotEmpty && door['building'] == contact && _openForBusiness(door))).toList();
  }

  JsonMap _actualSceneLayout={};
  Set<String> _nativeNpcIds={};
  Offset _tileIntent = Offset.zero;
  int _tileWarp=0;
  bool _tileRunning=false;
  double? _walkerYaw;
  void _onTileWalk(Offset uv,int warp,List<double> focus,double? walkerYaw) {
    if(!mounted||warp!=_tileWarp||_editingThree||!_threeActive||widget.playerPose!='stand'||!uv.isFinite)return;
    final next=Offset(uv.dx*_gridWidth,uv.dy*_gridHeight);
    final delta=next-_player;
    if(focus.length!=3 || !focus.every((n)=>n.isFinite))return;
    setState((){
      _renderedCamera=focus;
      if (walkerYaw!=null && walkerYaw.isFinite) _walkerYaw=walkerYaw;
      if(delta.distanceSquared<1e-12)return;
      _player=next;
      _facing=delta.dx.abs()>=delta.dy.abs()?(delta.dx<0?'W':'E'):(delta.dy<0?'N':'S');
    });
  }
  ThreeGround? _threeGround;
  bool _threeFailed=false, _editorOpen=false;
  bool get _editingThree => _editorOpen;
  set _editingThree(bool open) {
    if (_editorOpen == open) return;
    _editorOpen = open;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted || !open) novelMapEditorVisible.value = _editorOpen;
    });
  }
  void _exitEditor() {
    if (mounted && _editingThree) setState(() => _editingThree = false);
  }
  int _threeVersion=0;
  String _crowdKey = '';
  JsonMap? _crowd;

  String get _crowdIdentity {
    final game = widget.crowdGame;
    if (game == null || game.sceneMap.currentSceneId.isEmpty) return '';
    return '${game.sessionId}/${game.sceneMap.currentSceneId}';
  }

  Future<void> _requestCrowd() async {
    final game = widget.crowdGame;
    final key = _crowdIdentity;
    if (!mounted || widget.worldPaused || game == null || key.isEmpty || _crowdKey == key) return;
    _crowdKey = key;
    _crowd = null;
    try {
      final result = await game.backend.sendSceneTalk({
        'session_id': int.parse(game.sessionId),
        'scene_id': game.sceneMap.currentSceneId,
        'event': 'crowd',
        'pedestrians': _showPedestrians,
      });
      if (mounted && _crowdIdentity == key && _crowdKey == key) {
        setState(() => _crowd = result);
      }
    } catch (error) {
      debugPrint('Ambient pedestrians unavailable: ${error.runtimeType}');
    }
  }

  JsonMap? _crowdParams() {
    final game = widget.crowdGame;
    if (game == null || _crowdKey != _crowdIdentity ||
        game.forcedBattlePending || game.showEnding) return null;
    return {
      ...?_crowd,
      if (!_showPedestrians) ...{
        'count': 0,
        'types': const [],
      } else if (!_continuousStreet && _asagayaPlate && _streetBoard) ...{
        if (_crowd == null) 'types': [
          for (final color in ['#5b7183', '#b08462', '#4a534c', '#997378'])
            {'weight': 1, 'motion': 'browse', 'color': color, 'lines': <String>[]},
        ],
        if (_crowd == null) 'count': 10,
      },
      'key': _crowdKey,
      'paused': widget.worldPaused,
      'minute': game.storyClock.minuteOfDay,
      'period': widget.environmentPeriod,
      'weather': widget.crowdWeather,
      'quiet': game.isSceneTalking || game.isSceneConversationPlaying ||
          game.isGenerating || !widget.movementEnabled,
    };
  }
  bool get _threeActive=>widget.renderExploration && tileControls.arcade && supportsThreeScene && _sourceFloor['mode']=='side_scroll_backdrop';
  TileGround? _tileGround;
  TileSurface? _tileSurface;
  int _tileEpoch=0;
  List<JsonMap> get _tileBuildings {
    final entries=_sourceFloor['buildings'];
    if(entries is! List)return const [];
    return [for(final raw in entries)
      (() {
        final entry=_sceneMap(raw);
        final item=_objects.where((o)=>_sceneString(o['id'])==_sceneString(entry['id'])).firstOrNull;
        return <String,dynamic>{...entry,'name':_sceneString(item?['display_name'],_sceneString(entry['name'],_sceneString(item?['name'],'店铺')))};
      })()];
  }
  JsonMap get _sourceFloor=>_sceneMap(widget.assetPackage['floor']);
  JsonMap get _displayFloor {
    final floor=tileControls.floor(_sourceFloor, fullFrame: _beach?.fullFrame == true);
    if (!_threeActive || _threeGround==null || _threeFailed) return floor;
    // Tile's realistic walker: shoulder rig at 4.4, hat top at 4.504.
    final ratio=8.90*1.05*math.cos(_tilePitch)*_tileZoom/48*(_asagayaPlate && _streetBoard ? 3.1 : 1);
    return {...floor,'stage':{..._sceneMap(floor['stage']),'character_height_ratio':ratio,'tile_portrait_height':ratio*1.38}};
  }
  double get _groundStart {
    if(_beach?.fullFrame == true || _sourceFloor['projection']=='top_down')return 0;
    final stage=_sceneMap(_sourceFloor['stage']);
    if((stage['source_sheet_mode']??_sourceFloor['source_sheet_mode'])=='stacked_background_ground')return .75;
    return novelSceneWalkRect(_sourceFloor).top.clamp(.35,.90).toDouble();
  }
  void _tileChanged(){
    WidgetsBinding.instance.addPostFrameCallback((_){
      if(mounted)widget.onNativeEnvironment?.call(_threeActive && !_threeFailed && _threeGround!=null);
    });
    setState((){
      if(!tileControls.arcade){_threeGround=null;_editingThree=false;_threeFailed=false;}
      _tileSurface?.dispose();
      _tileSurface=null;
      _cameraWorldPos=null;
    });
  }
  Future<void> _sampleGround() async {
    _shopArt = const {};
    _streetExpanded = true;
    _streetScale = 1;
    if (_shoppingStreet) _overview = false;
    _renderedCamera=null;
    _nativeNpcIds={};
    _threeSceneReady = false;
    unawaited(_loadRegions());
    _visibleRoomActors.clear();
    _doorContact = '';
    _nearbyFacade = '';
    _facadeAnchor = null;
    _inside202 = false;
    _roomLamp = null;
    _roomTorch = false;
    _atRoomExit = false;
    _actualSceneLayout={};
    _roomExit = null;
    _exitSpots = const {};
    _exitLayoutKey = null;
    _storefrontActors=const [];
    _threeVersion++;
    _threeGround=null;
    _threeFailed=_editingThree=false;
    final epoch=++_tileEpoch;
    _tileGround=null;
    _tileSurface?.dispose();
    _tileSurface=null;
    final image=widget.floorImage;
    if(image is! ui.Image || _sourceFloor['mode']!='side_scroll_backdrop')return;
    try{
      final ground=await TileGround.fromImage(image,_groundStart);
      if(!mounted||epoch!=_tileEpoch)return;
      _tileGround=ground;
      _tileChanged();
    }catch(error){debugPrint('Tile ground fallback: $error');}
  }
  _IsoMetrics _sceneMetrics(){
    final floor=_displayFloor;
    final metrics=_IsoMetrics.forScene(_gridWidth,_gridHeight,floor);
    if(_sourceFloor['map_layout'] != 'open_25d' && metrics.sideScroll&&tileControls.arcade&&_sourceFloor['mode']=='side_scroll_backdrop'){
      if(_tileSurface?.rect!=metrics.walkRect){
        _tileSurface?.dispose();
        _tileSurface=TileSurface(metrics.walkRect,_groundStart,_tileGround,tileControls.style,tileControls.relief);
      }
      metrics.surface=_tileSurface;
    }
    return metrics;
  }

  bool _updateCamera(double dt, _IsoMetrics metrics) {
    final playerWorld = metrics.project(_player.dx, _player.dy);
    final current = _cameraWorldPos;
    if (current == null) {
      _cameraWorldPos = playerWorld;
      _smoothedVelocity = Offset.zero;
      return true;
    }

    final velocityFactor = 1.0 - math.exp(-_cameraVelocitySmoothing * dt);
    _smoothedVelocity = Offset(
      _smoothedVelocity.dx +
          (_velocityPx.dx - _smoothedVelocity.dx) * velocityFactor,
      _smoothedVelocity.dy +
          (_velocityPx.dy - _smoothedVelocity.dy) * velocityFactor,
    );

    // Only horizontal lookahead is used. Vertical prediction is deliberately
    // omitted because it makes a 2.5D exploration camera feel much less stable.
    final focus = Offset(
      playerWorld.dx + _smoothedVelocity.dx * _lookaheadSec * (metrics.surface==null?1:2.4),
      playerWorld.dy,
    );
    final diff = focus - current;
    var targetX = current.dx;
    var targetY = current.dy;
    if (diff.dx.abs() > _deadzoneX) {
      targetX += diff.dx - diff.dx.sign * _deadzoneX;
    }
    if (diff.dy.abs() > _deadzoneY) {
      targetY += diff.dy - diff.dy.sign * _deadzoneY;
    }

    final followFactor = 1.0 - math.exp(-_cameraSpeed * dt);
    final next = Offset(
      current.dx + (targetX - current.dx) * followFactor,
      current.dy + (targetY - current.dy) * followFactor,
    );
    _cameraWorldPos = next;
    return (next - current).distanceSquared > .000001;
  }

  bool _cameraIsSettled(_IsoMetrics metrics) {
    final camera = _cameraWorldPos;
    if (camera == null) return true;
    final playerWorld = metrics.project(_player.dx, _player.dy);
    final focus = Offset(
      playerWorld.dx + _smoothedVelocity.dx * _lookaheadSec * (metrics.surface==null?1:2.4),
      playerWorld.dy,
    );
    final diff = focus - camera;
    return _smoothedVelocity.distance < .05 &&
        diff.dx.abs() <= _deadzoneX + .05 &&
        diff.dy.abs() <= _deadzoneY + .05;
  }

  Offset _cameraOffsetFor(
    Size viewport,
    _IsoMetrics metrics,
    double cameraScale,
  ) {
    final world = metrics.canvasSize;
    if(metrics.three!=null)return Offset((viewport.width-world.width*cameraScale)/2,0);
    final normal = _cameraWorldPos ?? metrics.project(_player.dx, _player.dy);
    final camCenter = Offset.lerp(normal, metrics.project(_shot.focus.dx, _shot.focus.dy), _shot.mix)!;
    final scaledWidth = world.width * cameraScale;
    final scaledHeight = world.height * cameraScale;

    double clampAxis(
      double desired,
      double scaledExtent,
      double viewportExtent,
    ) {
      if (scaledExtent <= viewportExtent) {
        return (viewportExtent - scaledExtent) / 2;
      }
      return desired
          .clamp(viewportExtent - scaledExtent, 0.0)
          .toDouble();
    }

    return Offset(
      clampAxis(
        viewport.width * .50 - camCenter.dx * cameraScale,
        scaledWidth,
        viewport.width,
      ),
      clampAxis(
        viewport.height * (.80 - .09 * _shot.mix) - camCenter.dy * cameraScale,
        scaledHeight,
        viewport.height,
      ),
    );
  }

  void _motionTick() {
    if (!mounted) {
      _stopMotionLoop();
      return;
    }
    if (_editingThree || !widget.movementEnabled) { _stopMotionImmediately(); return; }
    if (_pressedKeys.isNotEmpty && !_keyboardMovementAllowed) _clearKeyboardMovement();

    final now = DateTime.now();
    final last = _lastMotionAt ?? now;
    _lastMotionAt = now;
    final ground = _threeActive && !_threeFailed ? _threeGround : null;
    final dt = math.min(ground == null ? .035 : .1, math.max(.001, now.difference(last).inMicroseconds / 1000000));
    final metrics = _sceneMetrics();

    final input = novelMovementInput(
      _keyboardIntent(), _joystickActive ? _joystickIntent : Offset.zero,
      shift: HardwareKeyboard.instance.isShiftPressed,
    );
    final running = input.running;
    final speed = _maxMoveSpeedPx * (running ? _runSpeed / _walkSpeed : 1);
    var intent = input.intent;
    if(metrics.surface!=null&&intent.dy.abs()<intent.dx.abs()*.26)intent=Offset(intent.dx,0);
    final hasInput = intent.distance > .03;
    intent = _normalized(intent);

    if (!hasInput) _joystickIntent = Offset.zero;

    // Smooth acceleration only. Releasing input never produces another movement step.
    if (!hasInput) {
      _stopMotionImmediately();
      return;
    }
    // Both renderers share local movement input. Auto-approach runs separately.
    if (novelSceneShowActorActions(novelSceneApproach.value)) {
      widget.onEntityTap({'kind': 'dismiss_npc'});
    }
    if (ground != null) {
      if(widget.playerPose!='stand'){_stopMotionImmediately();return;}

      if (_tileIntent != intent || running!=_tileRunning) {
        setState((){
          _tileRunning=running;
          _tileIntent=intent;
          _driveVelocityPx=intent*speed;
        });
      }
      return;
    }
    final targetVelocity = intent * speed;
    const velocityResponse = 13.0;
    final velocityFactor = 1.0 - math.exp(-velocityResponse * dt);
    _driveVelocityPx = Offset(
      _driveVelocityPx.dx +
          (targetVelocity.dx - _driveVelocityPx.dx) * velocityFactor,
      _driveVelocityPx.dy +
          (targetVelocity.dy - _driveVelocityPx.dy) * velocityFactor,
    );

    final hasMotion = _driveVelocityPx != Offset.zero;
    if (!hasMotion) {
      final wasMoving = _velocityPx != Offset.zero ||
          _walkPhase != 0 ||
          _walkStrength > .001;
      _velocityPx = Offset.zero;
      final cameraChanged = _updateCamera(dt, metrics);
      final hadDust = _dustParticles.isNotEmpty;
      _dustParticles.removeWhere((particle) => particle.isExpired(now));
      if (wasMoving || cameraChanged || hadDust) {
        setState(() {
          _walkStrength = 0;
          _walkPhase = 0;
        });
      }
      if (_cameraIsSettled(metrics) && _dustParticles.isEmpty) {
        _stopMotionLoop();
        _lastMotionAt = null;
      }
      return;
    }

    var nextPlayer = _player;
    var travelledPx = 0.0;
    final totalDelta = _driveVelocityPx * dt;
    final steps = math.max(1, (totalDelta.distance / 7).ceil());
    final step = Offset(totalDelta.dx / steps, totalDelta.dy / steps);
    for (var i = 0; i < steps; i++) {
      final before = metrics.project(nextPlayer.dx, nextPlayer.dy);
      final logicalTarget = metrics.surface==null?metrics.unproject(before + step):
          nextPlayer+Offset(step.dx/metrics.tileWidth,step.dy/metrics.tileHeight);
      final moved = _movePlayerTarget(nextPlayer, logicalTarget);
      final after = metrics.project(moved.dx, moved.dy);
      final actual = after - before;
      travelledPx += actual.distance;

      nextPlayer = moved;
    }

    final movedDistance = (nextPlayer - _player).distance;
    final projectedDelta = metrics.project(nextPlayer.dx, nextPlayer.dy) -
        metrics.project(_player.dx, _player.dy);
    final actualVelocity = Offset(
      projectedDelta.dx / dt,
      projectedDelta.dy / dt,
    );
    var nextFacing = _facing;
    final motionDirection = _normalized(_driveVelocityPx);
    if (hasMotion) {
      // Choose the dominant axis so a tiny diagonal component does not force
      // the portrait to face east/west during mostly vertical movement.
      if (motionDirection.dx.abs() >= motionDirection.dy.abs()) {
        nextFacing = motionDirection.dx < 0 ? 'W' : 'E';
      } else {
        nextFacing = motionDirection.dy < 0 ? 'N' : 'S';
      }
    }

    // A held key against the boundary has no stride. Sliding retains only
    // the distance travelled along the unblocked axis.
    final nextWalkStrength = movedDistance <= .0001 ? 0.0 :
        (travelledPx / math.max(.001, _maxMoveSpeedPx * dt)).clamp(0.0, 1.0).toDouble();
    final walkStrengthChanged = (nextWalkStrength - _walkStrength).abs() > .001;
    final velocityChanged = (_velocityPx - actualVelocity).distanceSquared > .01;
    if (movedDistance > .0001 || velocityChanged || walkStrengthChanged) {
      setState(() {
        _player = nextPlayer;
        _velocityPx = actualVelocity;
        _walkStrength = nextWalkStrength;
        _updateCamera(dt, metrics);
        _facing = nextFacing;
        
        if (movedDistance > .001 && travelledPx > .05) {
          final oldPhase = _walkPhase;
          _walkPhase = (_walkPhase + travelledPx * .055) % (math.pi * 2);
          
          // 步态越过0点（踩地瞬间）生成粒子
          if ((math.sin(oldPhase) < 0 && math.sin(_walkPhase) >= 0) ||
              (math.sin(oldPhase) > 0 && math.sin(_walkPhase) <= 0)) {
            final footPos = metrics.project(nextPlayer.dx, nextPlayer.dy);
            for (var i = 0; i < 3; i++) {
              final angle = _sceneRandom.nextDouble() * math.pi * 2;
              final speed = 4.0 + _sceneRandom.nextDouble() * 8.0;
              _dustParticles.add(
                _StepDustParticle(
                  position: footPos + Offset((_sceneRandom.nextDouble() - 0.5) * 10, (_sceneRandom.nextDouble() - 0.5) * 4),
                  radius: 2.2 + _sceneRandom.nextDouble() * 2.0,
                  maxAge: Duration(milliseconds: 320 + _sceneRandom.nextInt(160)),
                  createdAt: now,
                  velocity: Offset(math.cos(angle) * speed, math.sin(angle) * speed * 0.4 - 2.0),
                ),
              );
            }
          }
        }
        
        _dustParticles.removeWhere((p) => p.isExpired(now));
      });
    } else {
      _velocityPx = actualVelocity;
      _walkStrength = nextWalkStrength;
      if (_updateCamera(dt, metrics)) setState(() {});
    }
  }

  bool get _keyboardMovementAllowed {
    if (_editingThree) return false;
    if (!mounted || !widget.keyboardMovementEnabled || widget.textInputFocusNode?.hasFocus == true ||
        ModalRoute.of(context)?.isCurrent == false) return false;
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext != null && focusContext.mounted && (focusContext.widget is EditableText ||
        focusContext.findAncestorWidgetOfExactType<EditableText>() != null ||
        focusContext.findAncestorWidgetOfExactType<Drawer>() != null)) return false;
    final scaffold = Scaffold.maybeOf(context);
    return scaffold?.isDrawerOpen != true && scaffold?.isEndDrawerOpen != true;
  }

  void _checkKeyboardFocus() {
    if (mounted && !_keyboardMovementAllowed) _clearKeyboardMovement();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _waterPaused = state != AppLifecycleState.resumed;
    if (_waterPaused) _clearKeyboardMovement();
  }

  KeyEventResult _handleMovementKey(KeyEvent event) {
    // An early handler runs before EditableText/IME. Never consume even a
    // repeat or key-up while the composer owns focus.
    if (!_keyboardMovementAllowed) {
      _clearKeyboardMovement();
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed || keyboard.isMetaPressed || keyboard.isAltPressed) {
      _clearKeyboardMovement();
      return KeyEventResult.ignored;
    }
    if (((_inside202 || _depthRoom) ? _atRoomExit : _at202) && key == LogicalKeyboardKey.keyE &&
        event is KeyDownEvent && widget.navigationEnabled) {
      _toggleRoom202();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyE && event is KeyDownEvent &&
        widget.navigationEnabled && !_inside202 && (!_depthRoom || _threeFailed || !_threeActive) && _doorOptions.isNotEmpty) {
      widget.onDoor(_doorOptions);
      return KeyEventResult.handled;
    }
    if (!_isMoveKey(key)) return KeyEventResult.ignored;

    if (event is KeyUpEvent) {
      if (!_pressedKeys.remove(key)) return KeyEventResult.ignored;
      if (_combinedMoveIntent().distance <= .03) {
        _stopMotionImmediately();
      } else {
        _ensureMotionLoop();
      }
    } else if (event is KeyDownEvent) {
      if (!_keyboardMovementAllowed) {
        _clearKeyboardMovement();
        return KeyEventResult.ignored;
      }
      if (_pressedKeys.isEmpty && widget.canExitStory) widget.onExitStoryTriggered();
      _pressedKeys.add(key);
      if (_playerActionsVisible) setState(() => _playerActionsVisible = false);
      if (widget.playerPose == 'crouch') widget.onPlayerMoveRequested?.call();
      _ensureMotionLoop();
    } else {
      return _pressedKeys.contains(key) ? KeyEventResult.handled : KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  JsonMap? _nearbyBuilding() {
    JsonMap? nearest;
    var bestScore = double.infinity;

    // The building row touches logical y=0. Only reveal a name when the player
    // is genuinely close to the rear edge, not from the middle of the street.
    final openMap = _sourceFloor['map_layout'] == 'open_25d';
    if (!openMap && _player.dy > 7.0) return null;

    for (final object in _objects) {
      if (_sceneString(object['category']).toLowerCase() != 'building') continue;
      if (object['interactive'] == false) continue;
      final buildingId = _tileBuildings.where((b) =>
          _sceneString(b['id']) == _objectId(object)).firstOrNull?['building_scene_id'];
      if (buildingId != null && widget.doors.any((d) =>
          d['building'] == buildingId && !_openForBusiness(d))) continue;

      final x = _sceneNum(object['x']);
      final width = math.max(1.0, _sceneNum(object['width'], 1));
      final radius = _sceneNum(object['interaction_radius_tiles'], 2.0)
          .clamp(.5, 5.0)
          .toDouble();

      // Trigger around the building's horizontal CENTER, not its whole
      // facade width. Otherwise adjacent buildings share no gap and the
      // hint feels like one continuous strip along the whole row.
      final centerX = x + width / 2;
      final horizontalGap = (_player.dx - centerX).abs();
      if (horizontalGap > radius) continue;

      final verticalGap = openMap ? (_player.dy - _sceneNum(object['v']) * _gridHeight).abs() : _player.dy;
      if (openMap && verticalGap > radius) continue;
      final score = verticalGap + horizontalGap * 2.0;
      if (score < bestScore) {
        bestScore = score;
        nearest = object;
      }
    }
    return nearest;
  }

  String _objectId(JsonMap object) => _sceneString(
        object['id'] ?? object['scene_object_id'] ?? object['object_id'],
      );

  double _distanceToObject(JsonMap object) {
    final left = _sceneNum(object['x']);
    final top = _sceneNum(object['y']);
    final right = left + math.max(1.0, _sceneNum(object['width'], 1));
    final bottom = top + math.max(1.0, _sceneNum(object['height'], 1));
    final dx = _player.dx < left
        ? left - _player.dx
        : (_player.dx > right ? _player.dx - right : 0.0);
    final dy = _player.dy < top
        ? top - _player.dy
        : (_player.dy > bottom ? _player.dy - bottom : 0.0);
    return math.sqrt(dx * dx + dy * dy);
  }

  double _sceneObjectInteractionRadius(JsonMap object) {
    return _sceneNum(
      object['interaction_radius_tiles'],
      _sceneObjectInteractionDefaultRadius,
    ).clamp(.45, _sceneObjectInteractionMaxRadius).toDouble();
  }

  Offset? _roomExit;

  // Use the same navigation markers and facade entrances the player sees.
  JsonMap _npcExits() {
    final exits = <String, dynamic>{};
    void put(String id, Offset point) {
      if (id.isEmpty || !point.isFinite) return;
      exits[id] = {'x': point.dx / _gridWidth, 'y': point.dy / _gridHeight};
    }
    for (final target in widget.navigationTargets) {
      if (target.isLocked) continue;
      final id = target.sceneId;
      if (target.triggerType == 'edge') {
        final spot = _exitSpots[id];
        if (spot != null) put(id, spot);
        continue;
      }
      final trigger = target.triggerType == 'zone' ? target.navigationTrigger :
          target.triggerType == 'object' ? _objects.where(
            (o) => _objectId(o) == target.triggerObjectId).firstOrNull : null;
      if (trigger == null) continue;
      put(id, _nearestWalkable(Offset(
        _sceneNum(trigger['x']) + _sceneNum(trigger['width'], 1) / 2,
        _sceneNum(trigger['y']) + _sceneNum(trigger['height'], 1) / 2,
      )));
    }
    final buildings = _sceneList(_actualSceneLayout['buildings']).map(_sceneMap);
    for (final door in widget.doors) {
      final id = _sceneString(door['target']);
      if (door['leaving'] == true) {
        if (_roomExit != null) put(id, _roomExit!);
        continue;
      }
      final facade = _tileBuildings.where((b) => b['building_scene_id'] == door['building']).firstOrNull;
      if (facade == null) continue;
      final building = buildings.where((b) => b['id'] == facade['id']).firstOrNull;
      final entry = _sceneMap(building?['entrance']);
      if (entry['x'] is num && entry['y'] is num) {
        exits[id] = entry;
        exits[_sceneString(door['building'])] = entry;
      }
    }
    return exits;
  }

  Object? _exitLayoutKey;
  Map<String, Offset> _exitSpots = const {};

  NovelSceneMapNode? _nearbyNavigationTarget(Map<String, Offset> markers) {
    if (!widget.movementEnabled || _editingThree || _customThreeSource != null) return null;
    final targets = widget.navigationTargets.where(
      (target) => !target.isLocked && target.sceneId.isNotEmpty,
    );
    final edges = <String, List<NovelSceneMapNode>>{};
    NovelSceneMapNode? nearest;
    var bestDistance = double.infinity;
    for (final target in targets) {
      // Building doors own these destinations. Legacy object/zone navigation
      // must not offer a second entrance for the same building or room.
      if (widget.doors.any((door) =>
          _sceneString(door['building']) == target.sceneId ||
          _sceneString(door['target']) == target.sceneId ||
          (target.triggerObjectId.isNotEmpty &&
           _sceneString(door['building']) == target.triggerObjectId))) continue;
      final trigger = target.navigationTrigger;
      if (target.triggerType == 'edge') {
        (edges[target.triggerSide] ??= []).add(target);
        continue;
      }
      if (target.triggerType == 'object') {
        final object = _objects.where(
          (item) => _objectId(item) == target.triggerObjectId,
        ).firstOrNull;
        if (object == null) continue;
        final distance = _distanceToObject(object);
        final radius = _sceneNum(
          object['interaction_radius_tiles'],
          1.0, // 👈 之前是 1.8，把它改小，比如 1.0 或 0.8
        ).clamp(.5, 5.0).toDouble();
        if (distance <= radius && distance < bestDistance) {
          nearest = target;
          bestDistance = distance;
        }
        continue;
      }
      if (target.triggerType == 'zone') {
        final left = _sceneNum(trigger['x']);
        final top = _sceneNum(trigger['y']);
        final zone = Rect.fromLTWH(
          left,
          top,
          math.max(.5, _sceneNum(trigger['width'], 1)),
          math.max(.5, _sceneNum(trigger['height'], 1)),
        );
        if (zone.inflate(.35).contains(_player)) {
          nearest = target;
          bestDistance = 0;
        }
      }
    }
    if (edges.isEmpty) return nearest;

    final width = _gridWidth.toDouble(), height = _gridHeight.toDouble();
    var bounds = Rect.fromLTWH(0, 0, width, height);
    final ground = _threeGround;
    if (_streetBoard && _beach == null && ground != null && !_threeFailed) {
      // Match the painted street's walk limits in tile/bridge.js and index.html.
      final band = _sceneList(_sceneMap(_sourceFloor['street'])['walk_band_px']);
      double row(double z) => ((.5 + z / ground.length) * height).clamp(0.0, height).toDouble();
      final top = row(band.length == 2 ? _sceneNum(band.first) / 2 - 283 : -20.5);
      final bottom = row(band.length == 2 ? _sceneNum(band.last) / 2 - 283 : 44);
      bounds = Rect.fromLTRB(0, top, width, bottom);
    }
    final sides = <String, List<String>>{};
    for (final entry in edges.entries) {
      entry.value.sort((a, b) {
        final order = _sceneInt(a.navigationTrigger['slot']).compareTo(_sceneInt(b.navigationTrigger['slot']));
        return order != 0 ? order : a.sceneId.compareTo(b.sceneId);
      });
      sides[entry.key] = entry.value.map((e) => e.sceneId).toList();
    }
    final key = (widget.assetPackage['scene_id'], bounds, _beach, _objects, sides.toString());
    if (_exitLayoutKey != key) {
      _exitSpots = sceneExitSpots(bounds: bounds, start: _player, sides: sides, canStand: _canStand);
      _exitLayoutKey = _exitSpots.isEmpty ? null : key;
    }
    markers.addAll(_exitSpots);
    if (nearest != null) return nearest;
    for (final target in edges.values.expand((group) => group)) {
      final spot = markers[target.sceneId];
      if (spot == null) continue;
      final distance = (_player - spot).distance;
      if (distance <= sceneExitReach && distance < bestDistance) {
        nearest = target;
        bestDistance = distance;
      }
    }
    // A narrow or partially loaded floor may have fewer samples than exits.
    if (nearest == null && markers.length < sides.values.expand((ids) => ids).length) {
      final side = nearbySceneEdge(_player, bounds, edges.keys.toSet(), mask: _beach);
      final missing = edges[side]?.where((t) => !markers.containsKey(t.sceneId)).toList();
      if (missing != null && missing.isNotEmpty) {
        final along = side == 'left' || side == 'right'
            ? (_player.dy - bounds.top) / bounds.height : _player.dx / width;
        return missing[(along * missing.length).floor().clamp(0, missing.length - 1)];
      }
    }
    return nearest;
  }

  final _opponents = <String, _FieldOpponent>{};
  int _fieldTicks = 0;

  void _advanceOpponents() {
    if (++_fieldTicks % 3 != 0) return;
    final active = <String>{};
    for (final node in widget.interactionNodes) {
      if (_sceneMap(node['encounter']).isEmpty) continue;
      final key = "${widget.assetPackage['scene_id']}:${node['id']}";
      active.add(key);
      final actor = _opponents.putIfAbsent(key, () {
        final index = active.length;
        final origin = _interactionAnchor(node) ?? Offset(_gridWidth / 2, _gridHeight / 2);
        final home = _nearestWalkable(origin + Offset.fromDirection(index * 2.4, 1.5));
        return _FieldOpponent(node, home, index * 2.4);
      });
      actor.advance(_player, _movePlayerTarget);
    }
    _opponents.removeWhere((key, _) => !active.contains(key));
  }

  Offset _originalLandmarkAnchor(JsonMap object) => Offset(
      _sceneNum(object['u']) * _gridWidth, _sceneNum(object['v'], .5) * _gridHeight);

  Rect? _landmarkBounds(JsonMap object) {
    if (_beach?.fullFrame != true ||
        (_sceneNum(object['v']) - 566 / 768).abs() > .0001) return null;
    final box = landmarkFootprint(_sceneNum(object['u']), _regions);
    if (box == null) return null;
    return Rect.fromLTRB(box.left * _gridWidth, box.top * _gridHeight,
        box.right * _gridWidth, box.bottom * _gridHeight);
  }

  Offset _landmarkAnchor(JsonMap object) {
    final bounds = _landmarkBounds(object);
    if (bounds == null) return _originalLandmarkAnchor(object);
    return _nearestWalkable(bounds.bottomCenter + const Offset(0, .3));
  }

  JsonMap? _nearbySceneInteraction() {
    JsonMap? nearest;
    var bestDistance = double.infinity;
    for (final actor in _opponents.values) {
      final distance = (_player - actor.position).distance;
      if (distance <= 1.65 && distance < bestDistance) {
        nearest = actor.node;
        bestDistance = distance;
      }
    }
    if (nearest != null) return nearest;
    for (final node in widget.interactionNodes) {
      if (_sceneMap(node['encounter']).isNotEmpty) continue;
      if (widget.groundLoot.containsKey(_sceneString(node['id']))) continue;
      final objectId = _sceneString(node['scene_object_id'], _sceneString(node['id']));
      if (objectId.isEmpty) continue;
      final object = _objects.where((item) => _objectId(item) == objectId).firstOrNull;
      if (object == null) continue;
      final anchor = _interactionAnchor(node);
      if (anchor == null) continue;
      // 以调查标记的实际锚点计算距离，不再以整个物体矩形计算。
      // 这样大型建筑/物体不会让玩家隔着很远也触发调查。
      final distance = (_player - anchor).distance;
      final radius = _sceneObjectInteractionRadius(object);
      if (distance <= radius && distance < bestDistance) {
        nearest = node;
        bestDistance = distance;
      }
    }
    return nearest;
  }

  double _pickupDistance(Offset position){
    // Zoom and perspective must never extend the pickup range.
    if (npcPlayerGap(position,_player,_gridWidth,_gridHeight) > .045) return double.infinity;
    final metrics=_sceneMetrics();
    if(metrics.surface!=null)return (metrics.project(_player.dx,_player.dy)-metrics.project(position.dx,position.dy)).distance;
    return novelScenePickupDistance(_player,position,_sourceFloor,_gridWidth,_gridHeight);
  }
  double get _pickupReach => novelScenePickupReach(_displayFloor,_gridWidth);

  _SceneGroundLoot? _nearbyGroundLoot() {
    _SceneGroundLoot? nearest;
    var bestDistance = double.infinity;
    final visibleIds = widget.interactionNodes
        .map((node) => _sceneString(node['id'])).toSet();
    for (final entry in widget.groundLoot.entries) {
      if (!visibleIds.contains(entry.key)) continue;
      final distance = _pickupDistance(entry.value.position);
      if (distance <= _pickupReach && distance < bestDistance) {
        nearest = entry.value;
        bestDistance = distance;
      }
    }
    return nearest;
  }

  JsonMap? _nearbyDroppedItem() {
    JsonMap? nearest;
    var best = _pickupReach;
    for (final ground in asJsonList(novelSceneGroundItems.value['items'])) {
      if (ground['scene_id'] != widget.assetPackage['scene_id']) continue;
      final point = Offset(doubleValue(ground['x'])*_gridWidth,doubleValue(ground['y'])*_gridHeight);
      final distance = _pickupDistance(point);
      if (distance <= best) { best=distance; nearest=ground; }
    }
    return nearest;
  }

  Offset? _interactionAnchor(JsonMap node) {
    final objectId = _sceneString(node['scene_object_id'], _sceneString(node['id']));
    final object = _objects.where((item) => _objectId(item) == objectId).firstOrNull;
    if (object == null) return null;
    if (_isLocalLandmark(object)) return _landmarkAnchor(object);
    final left = _sceneNum(object['x']);
    final top = _sceneNum(object['y']);
    final right = left + math.max(1.0, _sceneNum(object['width'], 1));
    final bottom = top + math.max(1.0, _sceneNum(object['height'], 1));
    
    // 调查标记、触发距离和掉落物共用同一个可达锚点。
    return _nearestWalkable(Offset((left + right) / 2, (top + bottom) / 2));
  }

  void _showSearchEffect(Offset position) {
    final serial = ++_searchEffectSerial;
    setState(() => _searchEffectPosition = position);
    Future<void>.delayed(const Duration(milliseconds: 850), () {
      if (mounted && serial == _searchEffectSerial) {
        setState(() => _searchEffectPosition = null);
      }
    });
  }

  Widget _buildSceneMarkers(_IsoMetrics metrics, NovelSceneMapNode? target, Map<String, Offset> markers) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = Size(constraints.maxWidth, constraints.maxHeight);
        final scale = _sceneScale(viewport, metrics);
        final camera = _cameraOffsetFor(viewport, metrics, scale);
        Offset onScreen(Offset position) {
          final projected = metrics.project(position.dx, position.dy);
          return Offset(projected.dx * scale + camera.dx,
              projected.dy * scale + camera.dy);
        }

        final searchEffect = _searchEffectPosition == null
            ? null : onScreen(_searchEffectPosition!);

        final playerBounds = _playerSpriteBounds(metrics);
        final actionsLeft = (playerBounds.right*scale+camera.dx+8)
            .clamp(8.0,math.max(8.0,viewport.width-86)).toDouble();
        final actionsTop = (playerBounds.center.dy*scale+camera.dy-42)
            .clamp(8.0,math.max(8.0,viewport.height-92)).toDouble();
        final actionTargetId = novelSceneShowActorActions(novelSceneApproach.value)
            ? stringValue(novelSceneApproach.value['target_id']) : '';
        final actionNpcs = _sceneCharacters.where((npc) => npc.id == actionTargetId).toList();
        final badges = <Widget>[];
        final native = _threeActive && !_threeFailed;
        final building = native ? null : _nearbyBuilding();
        var place = native ? _nearbyFacade :
            _sceneString(building?['display_name'], _sceneString(building?['name']));
        final door = native ? _facadeAnchor : null;
        var anchor = door == null ? onScreen(_player) :
            Offset(door.dx * viewport.width, door.dy * viewport.height);
        if (!widget.isStoryActive) {
          for (final entry in markers.entries) {
            final opacity = sceneExitOpacity((_player - entry.value).distance);
            if (opacity == 0) continue;
            final center = onScreen(entry.value);
            if (!center.isFinite || !(Offset.zero & viewport).inflate(28).contains(center)) continue;
            final active = entry.key == target?.sceneId;
            badges.add(Positioned(
              key: ValueKey('scene-exit-${entry.key}'),
              left: center.dx - 24, top: center.dy - 24, width: 48, height: 48,
              child: IgnorePointer(child: TweenAnimationBuilder<double>(
                duration: const Duration(milliseconds: 190),
                curve: Curves.easeOutCubic,
                tween: Tween<double>(end: active ? 1 : 0),
                builder: (_, t, _) => CustomPaint(painter: _ExitBeacon(opacity,t)),
              )),
            ));
          }
        }
        if (target != null && target.name.trim().isNotEmpty) {
          place = target.name.trim();
          anchor = onScreen(markers[target.sceneId] ?? _player);
        }
        if (place.isNotEmpty && anchor.isFinite && !widget.isStoryActive) {
          final width = math.min(184.0, viewport.width);
          final left = (anchor.dx - width / 2).clamp(0.0, viewport.width - width).toDouble();
          final top = math.max(6.0, math.min(anchor.dy - 60, playerBounds.top * scale + camera.dy - 35));
          badges.add(Positioned(
            left: left, top: top, width: width,
            child: IgnorePointer(child: Center(child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0x801b292e),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                child: Text(place, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 12,
                        fontWeight: FontWeight.w600, letterSpacing: .5)),
              ),
            ))),
          ));
        }
        final speaking = novelSceneConversationActive(novelSceneConversation.value,
            DateTime.now().millisecondsSinceEpoch, sceneId: _sceneString(widget.assetPackage['scene_id']));
        String? visibleAction(String id, {bool inspector = false}) {
          if (_sleeping(id)) return '睡眠中';
          final item = widget.actorActivities[id];
          if (item != null || widget.stage != null || !widget.speechEnabled) return item;
          final state = asJsonMap(widget.npcVitals[id]);
          if (state['rest_until'] != null) return '休息中';
          // Short-lived scene focus (checking supplies, observing, etc.) stays in the inspector.
          if (inspector && state['activity_scene'] == widget.assetPackage['scene_id'] &&
              state['scene_activity'] is String) {
            return state['scene_activity'] as String;
          }
          return inspector ? state['activity'] as String? : novelNpcWorkBadge(state);
        }
        void badge(String id, Offset head, {bool talking = false}) {
          final status = visibleAction(id);
          if (status == null || status.isEmpty) return;
          final width = math.min(220.0, 16.0 + status.length * 12);
          final x = head.dx * scale + camera.dx;
          final y = head.dy * scale + camera.dy;
          if (x < 0 || x > viewport.width || y < 0 || y > viewport.height) return;
          final left = (x - width/2).clamp(4.0, math.max(4.0,viewport.width-width-4)).toDouble();
          final top = math.max(4.0, y - (id == 'self' ? 34 : 49) - (speaking || talking ? 68 : 0));
          final rect = Rect.fromLTWH(left,top,width,25);
          badges.add(Positioned.fromRect(rect:rect, child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(color: const Color(0xF5FFFFFF), borderRadius: BorderRadius.circular(16),
                boxShadow: const [BoxShadow(color: Color(0x30000000), blurRadius: 6, offset: Offset(0,2))]),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Center(child: Text(status, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xff253531)))),
              ),
            ),
          )));
        }
        if (widget.actorActivities.containsKey('self')) badge('self',playerBounds.topCenter);
        for (final npc in _sceneCharacters) {
          if (npc.departing || npc.pose == 'sleep' ||
              visibleAction(npc.id) == null) continue;
          final foot = metrics.project(npc.position.dx,npc.position.dy,.03);
          final stage = _sceneMap(_displayFloor['stage']);
          final h = npc.isAvatar ? metrics.tileWidth*.9 :
              metrics.canvasSize.height * _sceneNum(stage['tile_portrait_height'],novelSceneCharacterHeightRatio(stage));
          badge(npc.id, foot - Offset(0,npc.pose == 'crouch' ? h*.65 : h), talking:npc.lineLeft > 0);
        }
        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: <Widget>[
            for (final actor in _opponents.values) actor.sprite(onScreen(actor.position)),
            ...badges,
            if (actionNpcs.isNotEmpty && widget.interactionEnabled)
              Positioned.fill(
                child: NovelNpcInspector(
                  key: ValueKey(actionTargetId),
                  anchor: onScreen(actionNpcs.first.position),
                  player: onScreen(_player),
                  name: actionNpcs.first.name,
                  role: _sceneString(actionNpcs.first.actor?['role']),
                  activity: visibleAction(actionTargetId, inspector: true) ?? '',
                  vitals: {
                    ...asJsonMap(widget.npcVitals[actionTargetId]),
                    if (actionNpcs.first.pose == 'sleep') 'sleeping': true,
                  },
                  onDismiss: () => widget.onEntityTap({'kind': 'dismiss_npc'}),
                  onSelected: (action) => widget.onEntityTap({
                    'kind': 'npc_action', 'action': action, 'character_id': actionTargetId,
                  }),
                ),
              ),

            if (searchEffect != null)
              Positioned(
                left: searchEffect.dx - 17,
                top: searchEffect.dy - 27,
                child: IgnorePointer(
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey<int>(_searchEffectSerial),
                    tween: Tween<double>(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 750),
                    curve: Curves.easeOutCubic,
                    builder: (context, progress, child) => Opacity(
                      opacity: (1 - progress).clamp(0.0, 1.0).toDouble(),
                      child: Transform.translate(
                        offset: Offset(0, -58 * (1 - progress)),
                        child: child,
                      ),
                    ),
                    child: const Icon(
                      Icons.search_rounded,
                      color: Color(0xBFFFFFFF),
                      size: 24,
                    ),
                  ),
                ),
              ),
            if (_playerActionsVisible && widget.canExitStory && widget.movementEnabled)
              Positioned(left:actionsLeft,top:actionsTop,
                child:NovelPlayerActionButtons(resting:widget.playerPose == 'crouch',onSelected:(action) {
                  setState(() => _playerActionsVisible = false);
                  widget.onEntityTap({'kind':'player_action','action':action});
                })),
          ],
        );
      },
    );
  }

  String _regionUrl = '';
  List<JsonMap> _regions = const [];
  List<JsonMap> _movingRegions = const [];
  List<JsonMap> _storyEffects = const [];

  int _scanId = 0;
  int? _nextFireEnd;
  void _refreshArt() {
    if (mounted) unawaited(_loadRegions(refresh: true));
  }

  Future<void> _loadRegions({bool refresh = false}) async {
    final load = widget.loadRegions;
    final url = _sceneString(_sourceFloor['url']);
    if (!refresh && _regionUrl == url) return;
    final scan = ++_scanId;
    if (_regionUrl != url) {
      _regionUrl = url;
      _contact = null;
      _nextFireEnd = null;
      _regions = _movingRegions = _storyEffects = const [];
    }
    if (load == null || url.isEmpty || !_continuousStreet) return;
    final scene = _sceneString(widget.assetPackage['scene_id']);
    for (var attempt = 0; attempt < 48 && mounted && scan == _scanId; attempt++) {
      try {
        final data = await load(scene);
        if (!mounted || scan != _scanId || data['url'] != url) return;
        final effects = asJsonList(data['story_effects']);
        if (_storyEffects.isNotEmpty || effects.isNotEmpty) {
          setState(() => _storyEffects = effects);
        }
        if (data['art_pending'] == true) {
          await Future<void>.delayed(Duration(seconds: attempt < 6 ? 2 : 5));
          continue;
        }
        if (data['pending'] != true) {
          debugPrint('[SceneMap] cached regions: ${asJsonList(data['regions']).length}');
          setState(() {
            _regions = asJsonList(data['regions']);
            _movingRegions = _regions.where((r) => stringValue(r['motion']).isNotEmpty).toList();
            if (data['contact'] is Map && (_contact == null || refresh)) {
              _contact = _sceneMap(data['contact']);
              _nextFireEnd = null;
              for (final patch in asJsonList(_contact?['patches'])) {
                final end = _sceneNum(_sceneMap(patch['fire'])['end']).toInt();
                if (end > 0 && (_nextFireEnd == null || end < _nextFireEnd!)) _nextFireEnd = end;
              }
              final mask = _beach;
              if (mask != null) {
                _player = mask.nearest(_player, _gridWidth, _gridHeight);
                _tileWarp++;
              }
              if (mask != null || _contact?['patches'] != null) {
                _threeVersion++;
              }
            }
          });
          for (final row in effects) {
            final end = _sceneNum(row['end']).toInt();
            if (end > 0 && end < (_nextFireEnd ?? double.infinity)) _nextFireEnd = end;
          }
          if (data['contact_pending'] != true) return;
        }
      } catch (error) {
        if (attempt >= 2) return;
      }
      await Future<void>.delayed(const Duration(seconds: 5));
    }
  }

  void _tapRegion(Offset position, _IsoMetrics metrics) {
    if (!widget.movementEnabled || widget.isStoryActive || widget.replaying ||
        !metrics.sideScroll || _regionUrl != _sourceFloor['url']) return;
    if (_paintedGroundItems.any((g) => _groundItemRect(metrics,g).contains(position))) {
      _inspectPoint(position,metrics);
      return;
    }
    final uv = metrics.three?.inverse(position) ??
        Offset(position.dx/metrics.canvasSize.width,position.dy/metrics.canvasSize.height);
    if (!widget.interactionEnabled) return;
    final region = novelRegionAt(_regions, uv,
        waterRows: _sceneList(_sceneMap(_contact?['motion'])['waterRows']));
    final logical = Offset(uv.dx * _gridWidth, uv.dy * _gridHeight);
    final landmark = _objects.where(_isLocalLandmark).where((object) =>
        _landmarkBounds(object)?.contains(logical) ?? false).firstOrNull;
    if (region == null) {
      if (landmark != null) _inspectPoint(position, metrics);
      return;
    }
    final canvas = _itemDropCanvasKey.currentContext?.findRenderObject();
    if (canvas is! RenderBox || !canvas.hasSize) return;
    final screen = canvas.localToGlobal(position);
    final hit = Rect.fromCenter(center: uv, width: .002, height: .002)
        .intersect(const Rect.fromLTWH(0, 0, 1, 1));
    _sampleSpatialSnapshot(metrics);
    widget.onEntityTap({
      'kind': 'scenery', 'scene_id': widget.assetPackage['scene_id'],
      'screenX': screen.dx, 'screenY': screen.dy, 'region': region,
      if (landmark != null) 'landmark': {...landmark, 'kind': 'landmark_action'},
      'point': {'left': hit.left, 'right': hit.right, 'top': hit.top,
        'bottom': hit.bottom, 'cached': true},
    });
  }

  // An unrecognized detail can still be inspected with a stationary hold.
  void _inspectPoint(Offset position,_IsoMetrics metrics) {
    final canvas=_itemDropCanvasKey.currentContext?.findRenderObject();
    if(canvas is! RenderBox || !canvas.hasSize)return;
    final side=48/metrics.cameraScale;
    final rect=Rect.fromCenter(center:position,width:side,height:side);
    final box=rect.intersect(Offset.zero & canvas.size);
    if(box.isEmpty)return;
    final frame=Rect.fromPoints(canvas.localToGlobal(box.topLeft),canvas.localToGlobal(box.bottomRight));
    final localPosition=box.center,screenPosition=frame.center;
    final logical = metrics.unproject(localPosition);
    // A landmark's one-tile anchor is at its foot, below most of the artwork.
    final object = _hitSceneObject(_objects, logical) ??
        landmarkAtTap(logical, _objects.where(_isLocalLandmark),
            _landmarkAnchor, fullFrame: _beach?.fullFrame == true);
    if (!widget.movementEnabled || widget.isStoryActive || widget.replaying) return;
    for (final ground in _paintedGroundItems.reversed) {
      if (!_groundItemRect(metrics,ground).contains(localPosition)) continue;
      final pos=Offset(doubleValue(ground['x'])*_gridWidth,doubleValue(ground['y'])*_gridHeight);
      widget.onEntityTap({
        'kind':'scenery','scene_id':widget.assetPackage['scene_id'],
        'screenX':screenPosition.dx,'screenY':screenPosition.dy,
        'ground':ground, 'inReach':_pickupDistance(pos)<=_pickupReach,
        'onPickup':(){
          if(!mounted || _pickupDistance(pos)>_pickupReach) return;
          final id=stringValue(ground['id']);
          if(id.startsWith('explore:')){
            final loot=widget.groundLoot[id.substring(8)];
            if(loot!=null) unawaited(widget.onPickUpLoot(loot.node));
          } else {
            widget.onEntityTap({'kind':'ground_pickup','ground_item_id':id});
          }
        },
      });
      return;
    }
    if (metrics.sideScroll && _sceneString(_sourceFloor['url']).isNotEmpty) {
      Offset uv(Offset p)=>metrics.three?.inverse(p) ??
          Offset(p.dx/metrics.canvasSize.width,p.dy/metrics.canvasSize.height);
      final points=[for(final x in [box.left,box.center.dx,box.right])
        for(final y in [box.top,box.center.dy,box.bottom]) uv(Offset(x,y))];
      if(points.any((p)=>!p.isFinite))return;
      final bounds=Rect.fromLTRB(points.map((p)=>p.dx).reduce(math.min),points.map((p)=>p.dy).reduce(math.min),
        points.map((p)=>p.dx).reduce(math.max),points.map((p)=>p.dy).reduce(math.max)).intersect(const Rect.fromLTWH(0,0,1,1));
      if (!bounds.isEmpty) {
        _sampleSpatialSnapshot(metrics);
        widget.onEntityTap({
          'kind':'scenery','scene_id':widget.assetPackage['scene_id'],
          'screenX':screenPosition.dx,'screenY':screenPosition.dy,
          'frame':frame,'point':{'left':bounds.left,'top':bounds.top,'right':bounds.right,'bottom':bounds.bottom},
          if (object != null && _isLocalLandmark(object))
            'landmark':{...object,'kind':'landmark_action'},
        });
        return;
      }
    }
    if (object != null) {
      if (_isLocalLandmark(object) &&
          (!widget.movementEnabled || widget.isStoryActive || widget.replaying)) {
        return;
      }
      widget.onEntityTap({
        ...object,
        'kind': _isLocalLandmark(object) ? 'landmark_action' : 'scene_object',
      });
    }
  }

  Rect _playerSpriteBounds(_IsoMetrics metrics) {
    final foot = metrics.project(_player.dx,_player.dy,.03);
    final image = widget.playerImage;
    final standingSize = image == null ? const Size(56,112) : novelSceneStandingSize(
      canvasSize:metrics.canvasSize,imageSize:Size(image.width.toDouble(),image.height.toDouble()),
      groundWidth:metrics.groundWidth,sideScroll:metrics.sideScroll,
      stage:_sceneMap(_displayFloor['stage']));
    final pose = _playerPoseImage;
    if (pose == null && widget.playerPose == 'crouch') {
      return Rect.fromLTWH(foot.dx-standingSize.width/2,foot.dy-standingSize.height*.65,
          standingSize.width,standingSize.height*.65).inflate(10);
    }
    return pose != null && image != null && widget.playerPose != 'stand'
      ? novelScenePoseRect(ground:foot,standingSize:Size(image.width.toDouble(),image.height.toDouble()),
          spriteSize:Size(pose.width.toDouble(),pose.height.toDouble()),standingDrawWidth:standingSize.width,pose:widget.playerPose).inflate(10)
      : Rect.fromLTWH(foot.dx-standingSize.width/2-8,foot.dy-standingSize.height,standingSize.width+16,standingSize.height+12);
  }

  _SceneNpc? _hitNpcAt(Offset position, _IsoMetrics metrics) {
    final frontToBack = List<_SceneNpc>.of(_sceneCharacters.where((npc) => !npc.departing))
      ..sort((a, b) => b.position.dy.compareTo(a.position.dy));
    for (final npc in frontToBack) {
      final bounds = _actorBounds(npc, metrics);
      if (bounds.contains(position)) return npc;
    }
    return null;
  }

  Rect _actorBounds(_SceneNpc npc, _IsoMetrics metrics) {
      final foot = metrics.project(npc.position.dx, npc.position.dy, .03);
      final width = npc.isAvatar
          ? metrics.tileWidth * .9
          : novelSceneStandingSize(canvasSize: metrics.canvasSize,
              imageSize: npc.image == null ? const Size(1, 2) : Size(npc.image.width.toDouble(), npc.image.height.toDouble()),
              groundWidth: metrics.groundWidth, sideScroll: metrics.sideScroll,
              stage: _sceneMap(_displayFloor['stage'])).width;
      final height = npc.image == null ? 70.0 : npc.isAvatar
          ? width + 12 : width * (npc.image.height as int) / (npc.image.width as int);
      var bounds = Rect.fromLTRB(
        foot.dx - width / 2 - 10, foot.dy - height - 28,
        foot.dx + width / 2 + 10, foot.dy + 12,
      );
      if (npc.pose != 'stand' && npc.poseImage != null && npc.image != null) {
        bounds = novelScenePoseRect(ground: foot,
            standingSize: Size(npc.image.width.toDouble(), npc.image.height.toDouble()),
            spriteSize: Size(npc.poseImage.width.toDouble(), npc.poseImage.height.toDouble()),
            standingDrawWidth: width, pose: npc.pose).inflate(12);
      }
      return bounds;

  }

  bool _canPlacePhysicalItem(Offset global, _IsoMetrics metrics) {
    if (!widget.canExitStory || !widget.interactionEnabled) return false;
    final box=_itemDropCanvasKey.currentContext?.findRenderObject() as RenderBox?;
    if (box==null) return false;
    final local=box.globalToLocal(global);
    if (_playerSpriteBounds(metrics).contains(local) || _hitNpcAt(local,metrics) != null) return true;
    return _canStand(metrics.unproject(local));
  }

  void _acceptPhysicalItem(NovelInventoryItem item, Offset global, _IsoMetrics metrics) {
    if (!_canPlacePhysicalItem(global,metrics)) return;
    final box = _itemDropCanvasKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final local = box.globalToLocal(global);
    final selfTarget = _playerSpriteBounds(metrics).contains(local);
    final npc = selfTarget ? null : _hitNpcAt(local, metrics);
    if (selfTarget || npc != null) {
      widget.onEntityTap({'kind':'item_reference','item_id':item.id,
        'target_id':selfTarget ? 'self' : npc!.id});
      return;
    }
    final logical = metrics.unproject(local);
    widget.onEntityTap({'kind':'item_drop','item_id':item.id,
      'target_id':npc?.id ?? '',
      'point':{'x':logical.dx/_gridWidth,'y':logical.dy/_gridHeight}});
  }

  void _handleCharacterTap(Offset position, _IsoMetrics metrics) {
    if (!widget.canExitStory) return;
    if (_playerSpriteBounds(metrics).contains(position)) {
      if (widget.movementEnabled) setState(() => _playerActionsVisible = !_playerActionsVisible);
      return;
    }
    final npc = _hitNpcAt(position, metrics);
    if (npc != null) {
      widget.onEntityTap({...npc.actor!, 'kind':'scene_character','character_id':npc.id});
    }
    if (_playerActionsVisible) {
      setState(() => _playerActionsVisible = false);
    } else if (npc == null) {
      _tapRegion(position,metrics);
    }
  }

 @override
  Widget build(BuildContext context) {
    _syncGroundItemImages();
    final metrics = _sceneMetrics();
    final useThree=metrics.sideScroll && _threeActive && !_threeFailed;
    final restingArt = widget.playerPose != 'stand' && _playerPoseImage != null;
    final playerArt = restingArt ? _playerPoseUrl(widget.playerPose) : widget.playerPortraitUrl;
    final playerSpec = _poseSpec(widget.playerPose, widget.playerImage, _playerPoseImage);
    if (useThree && !_depthRoom && _threeSceneReady && _crowdIdentity != _crowdKey) {
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_requestCrowd()));
    }
    final orbit=useThree && (tileControls.freeOrbit || _asagayaPlate);
    final board = orbit && _streetBoard;
    final heading = board ? (_streetCamera ? 0.0 : .035) : _orbitYaw;
    final shops = board && !_streetCamera && _threeSceneReady && !widget.isStoryActive &&
        widget.textInputFocusNode?.hasFocus != true ? _streetDestinations() : const <StreetDestination>[];
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final dockHeight = (MediaQuery.sizeOf(context).height * .18).clamp(56.0, 112.0);
    _reserveStreetSpace(shops.isEmpty ? 0 : dockHeight + safeBottom + 4);
    final uv=Offset(_player.dx/_gridWidth,_player.dy/_gridHeight);
    // Interpolate in visible world units so the walker stays in frame at the edges.
    final fullBeach = _beach?.fullFrame == true;
    final overviewMix=board ? 1.0 : orbit&&_threeGround!=null
        ? ((1/_tileZoom-1/.72)/(1/_fitZoom-1/.72)).clamp(0.0,1.0).toDouble():0.0;
    final cinematic = useThree && !board && !orbit && !_nativeRoom && _threeGround != null;
    final zoom = cinematic ? _tileZoom * _shot.zoom : _tileZoom;
    if(useThree && _threeGround!=null){
      final aspect = MediaQuery.sizeOf(context).aspectRatio;
      if(widget.playerPose!='stand')_renderedCamera=null;
      if(_renderedCamera==null)_tileFollow.advance(_threeGround!,uv,48*aspect/tileControls.zoom);
      final ground=_threeGround!;
      final halfWidth = _continuousStreet ? (ground.width + (fullBeach ? 0 : 12)) / 2 : ground.width / 1.8;
      final streetLimit = math.max(0.0, halfWidth - 1 - 24 * aspect / _tileZoom);
      final streetHalfDepth = 24 / (_tileZoom * math.sin(_tilePitch));
      final streetCenter = fullBeach ? 0.0 : -102.0;
      final streetTravel = math.max(0.0, (fullBeach ? 191 : 180) - streetHalfDepth);
      final curved = board && _streetCamera && _curvedStreet;
      final focus=curved ? <double>[
        (uv.dx-.5)*ground.width, 9, (uv.dy-.5)*ground.length-10,
      ] : board && _asagayaPlate ? <double>[
        ((uv.dx-.5)*ground.width).clamp(-streetLimit, streetLimit).toDouble(),
        2.1, ((uv.dy-.5)*ground.length - streetHalfDepth * .44)
            .clamp(streetCenter - streetTravel, streetCenter + streetTravel).toDouble(),
      ] : board ? <double>[0,-4,0] : orbit?[(uv.dx-.5)*ground.width*(1-overviewMix),
        (ground.height(uv)+4.6)*(1-overviewMix)+18*overviewMix,
        (uv.dy-.5)*ground.length*(1-overviewMix)]:_renderedCamera??_tileFollow.target;
      // Keep labels, touch targets and dialogue aligned with the street camera.
      if ((curved || (board && _asagayaPlate)) && _renderedCamera != null) {
        focus[0] = _renderedCamera![0];
      }
      metrics.three=ThreeProjection(ground,uv,metrics.canvasSize,zoom,_tilePitch,
        aspect:aspect,target:focus,yaw:orbit ? heading : 0,curved:curved);
    }
    final hearing = _hearingBoundary(metrics);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final objects = _objects;
    final floorSpec = _displayFloor;
    final doors = _doorOptions;
    final markers = <String, Offset>{};
    final navigationTarget = _nearbyNavigationTarget(markers);
    final nearbyTarget = doors.isEmpty ? navigationTarget : null;

    final nearbyInteraction = _nearbySceneInteraction();
    final nearbyDroppedItem = _nearbyDroppedItem();
    final nearbyLoot = _nearbyGroundLoot();
    final inside = (_depthRoom && useThree) || (_inside202 && board && _asagayaPlate);
    final roomAction = widget.movementEnabled && (inside ? _atRoomExit : _at202);
    final showEntry = roomAction || (!inside && (doors.isNotEmpty || nearbyTarget != null));
    final showPickup = !inside && (nearbyDroppedItem != null || nearbyLoot != null || nearbyInteraction != null);
    final viewport = NovelViewportMetrics.of(context);
    final raisedEntry = viewport.isLandscape && showEntry;
    final preferDropped = nearbyDroppedItem != null && (nearbyLoot == null ||
      _pickupDistance(Offset(doubleValue(nearbyDroppedItem['x'])*_gridWidth,doubleValue(nearbyDroppedItem['y'])*_gridHeight))
        <= _pickupDistance(nearbyLoot.position));
    final encounter = _sceneMap(nearbyInteraction?['encounter']);
    final investigation = _sceneString(nearbyInteraction?['label']).replaceFirst(RegExp(r'^调查\s*'), '');
    final actionLabel = nearbyDroppedItem != null || nearbyLoot != null
        ? '拾取'
        : encounter.isNotEmpty ? "挑战 Lv.${encounter['level']}"
        : '调查$investigation';
    final pickupName = preferDropped ? NovelInventoryItem.fromJson(asJsonMap(nearbyDroppedItem['item'])).groundLabel
        : (nearbyLoot == null ? '' : stringValue(nearbyLoot.node['label']));

    // ==========================================
    // 专属的“圆形、毛玻璃、白边”底层按钮组件
    // ==========================================
    void performNearbyAction() {
      if (preferDropped) {
        widget.onEntityTap({'kind': 'ground_pickup', 'ground_item_id': nearbyDroppedItem['id']});
      } else if (nearbyLoot != null) {
        unawaited(widget.onPickUpLoot(nearbyLoot.node));
      } else if (nearbyInteraction != null) {
        final source = _interactionAnchor(nearbyInteraction) ??
            _nearestWalkable(_player + const Offset(1, 0));
        if (encounter.isEmpty && !boolValue(nearbyInteraction['collectible'])) {
          _showSearchEffect(source);
        }
        widget.onRevealInteraction(nearbyInteraction, source);
      }
    }

    return NovelItemPlacementTarget(
      enabled:!inside && widget.canExitStory && widget.interactionEnabled,
      onInvalid: () => ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('请把物品拖到可行走的地面'), duration: Duration(seconds: 2)),
      ),
      canPlace:(offset) => _canPlacePhysicalItem(offset,metrics),
      onPlaced:(item,offset) => _acceptPhysicalItem(item,offset,metrics),
      child:ColoredBox(
      color: const Color(0xFF111315),
      child: Stack(
        children: <Widget>[
          // ==========================================
          // 1. 底层：游戏主画布 (被你误删的部分找回来了)
          // ==========================================
          if(useThree || (_threeGround!=null && tileControls.arcade && metrics.sideScroll))
            Positioned.fill(child:Offstage(offstage:!useThree,child:IgnorePointer(ignoring:!_editingThree,
              child:ThreeScene(key:ValueKey(_threeVersion),image:widget.floorImage,
                editing:_editingThree,paused:!useThree,
                onEditorExit:_exitEditor,
                onWalk:_onTileWalk,
                onLayout:(value){
                  if (value['roomPeople'] is Map) {
                    if (!mounted || !inside || value['sceneId'] != widget.assetPackage['scene_id']) return;
                    _roomHeads.value = _sceneMap(value['roomHeads']);
                    if (!_nativeRoom) return;
                    final exit = _sceneList(value['roomExit']);
                    if (exit.length == 2) {
                      _roomExit = Offset(_sceneNum(exit[0]) * _gridWidth, _sceneNum(exit[1]) * _gridHeight);
                    }
                    final people = _sceneMap(value['roomPeople']);
                    final receipts = _sceneMap(value['roomReceipts']);
                    _visibleRoomActors.clear();
                    for (final npc in _sceneCharacters) {
                      final point = people[npc.id];
                      if (point is List && point.length == 2 && point.every((v) => v is num && v.isFinite && v >= 0 && v <= 1)) {
                        _visibleRoomActors.add(npc.id);
                        final receipt=receipts[npc.id];
                        if(npc.target!=null && !npc.stageControl.held && receipt is List &&
                            receipt.length==2 && receipt.first==npc.motionKey){
                          npc.position=Offset(_sceneNum(point[0])*_gridWidth,_sceneNum(point[1])*_gridHeight);
                          if(receipt.last==true && npc.trackedPlayer!=null &&
                              npcPlayerGap(npc.position,_player,_gridWidth,_gridHeight)>.085)continue;
                          npc.target=null;
                          npc.walkStrength=0;
                          _finishSceneMotion(npc,arrived:receipt.last==true);
                          unawaited(_loadScenePose(npc,_sceneCharactersEpoch));
                        }
                        npc.position = Offset(point[0] * _gridWidth.toDouble(), point[1] * _gridHeight.toDouble());
                      }
                    }
                    return;
                  }
                  final exitContact = value['room202Exit'];
                  if (exitContact is bool) {
                    if (mounted && inside && _atRoomExit != exitContact) {
                      setState(() => _atRoomExit = exitContact);
                    }
                    return;
                  }
                  if (value['room202Failed'] == true) {
                    if (mounted && _depthRoom) {
                      setState(() { _threeFailed = true; _threeGround = null; });
                      widget.onNativeEnvironment?.call(false);
                    } else if (mounted && _inside202) {
                      _toggleRoom202();
                      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                        const SnackBar(content: Text('公寓加载失败，已返回商店街')),
                      );
                    }
                    return;
                  }
                  if (value['sceneReady'] == true) {
                    if(mounted)setState((){
                      debugPrint('[SceneMap] 3D stage ready, landscapeMotion=${value['landscapeMotion']}, depthWalk=${value['depthWalk']}, fullBeach=${value['fullBeach']}');
                      _threeSceneReady=true;
                      _shopArt = _sceneMap(value['shopArt']).map((id, png) =>
                          MapEntry(id, (day: base64Decode(png['day']), night: base64Decode(png['night']))));
                    });
                    unawaited(_requestCrowd());
                    return;
                  }
                  if (value.containsKey('storefrontActors')) {
                    if (!mounted || value['staffScene'] != _crowdIdentity) return;
                    setState(() => _storefrontActors =
                        _sceneList(value['storefrontActors']).map(_sceneMap).toList());
                    return;
                  }
                  if (value.containsKey('doorContact')) {
                    if (!mounted) return;
                    final contact = _sceneString(value['doorContact']);
                    final name = _sceneString(value['nearbyPlace']);
                    final xy = _sceneList(value['doorAnchor']);
                    final anchor = xy.length == 2 ? Offset(_sceneNum(xy[0]), _sceneNum(xy[1])) : null;
                    if (_doorContact != contact || _nearbyFacade != name || _facadeAnchor != anchor) {
                      setState(() {
                        _doorContact = contact;
                        _nearbyFacade = name;
                        _facadeAnchor = anchor;
                      });
                    }
                  } else {
                    _actualSceneLayout=value;
                  }
                },
                onNpcReady:(ids){if(mounted)setState(()=>_nativeNpcIds=ids);},
                sourceOverride:_customThreeSource,
                buildings:_customThreeSource==null ? _tileBuildings : const [],
                street: _renderStreet,
                onSource:(source){
                  if(source.startsWith('data:image/')&&source.contains(';base64,')){
                    _customThreeSource=source;
                  }
                },
                params:jsonEncode([uv.dx,uv.dy,zoom,_tilePitch,tileControls.style,(tileControls.relief*100).round(),tileControls.highDefinition,_customThreeSource==null && _sourceFloor["repeat_paving"]==true,metrics.three?.target,
                  widget.playerPose=='stand' ? [
                    widget.movementEnabled ? _tileIntent.dx : 0,widget.movementEnabled ? _tileIntent.dy : 0,
                    (_tileRunning ? _runSpeed : _walkSpeed) * _playerSpeedFactor * _tileIntent.distance,
                    fullBeach ? 1.0 : _continuousStreet ? 1 - 48 / _sceneInt(_sceneMap(_sourceFloor['street'])['width'], 2176)
                        : 1.8*(.5-_playerRadius/_gridWidth),fullBeach ? .8 : 1.6*(.5-_playerRadius/_gridHeight),_tileRunning,
                    playerArt,_facing,novelSceneApproach.value['status']=='walking',
                  ] : null,_tileWarp,
                  [for(final npc in _sceneCharacters)
                    if(!npc.isAvatar && npc.loadedPortraitUrl.isNotEmpty &&
                        (npc.pose == 'stand' || npc.poseImage != null && npc.poseUrl.isNotEmpty))
                      {'id':npc.id, ..._poseSpec(npc.pose, npc.image, npc.poseImage),
                        'url':npc.pose == 'stand' ? npc.loadedPortraitUrl : npc.poseUrl,'u':npc.position.dx/_gridWidth,
                        'v':npc.position.dy/_gridHeight,'facing':npc.facing,'opacity':npc.departureOpacity,
                        if (npc.dialogueLook != null) 'speakingPair': true,
                        if (npc.dialogueLook != null) 'look': npc.dialogueLook,
                        if (npc.isSpeaking) 'speaking': true,
                        'stride':reduceMotion || npc.pose != 'stand' ? 0 : npc.walkStrength * math.sin(npc.walkPhase)}],
                  {if (restingArt) 'restingPlayer': {...playerSpec, 'url': playerArt, 'facing': _facing},
                    'characterStyle':NovelSettingsService.characterStyle.value,
                    'sceneEffects':NovelSettingsService.sceneEffects.value,
                    'weather':widget.environmentWeather,'night':widget.environmentNightMix,'period':widget.environmentPeriod,
                    if (_movingRegions.isNotEmpty) 'regions': _movingRegions,
                    if (_movingRegions.isNotEmpty) 'regionKey': _regionUrl,
                    if (cinematic && _shot.mix > 0) 'conversation': [
                      _shot.focus.dx / _gridWidth, _shot.focus.dy / _gridHeight, _shot.mix,
                    ],
                    'reduceMotion':reduceMotion,'paused':widget.worldPaused},orbit?heading:null,overviewMix,widget.sceneName,
                  hearing.isNotEmpty && metrics.three!=null ? [_voiceRays,reduceMotion,novelNearbyVoiceRadius] : null,
                  _crowdParams(),
                  _shopParams(),
                  if (_depthRoom) ...[false, false]
                  else if (_shoppingStreet) board,
                  if (!_depthRoom && _generatedStreet) 'curve'
                  else if (_shoppingStreet && _asagayaPlate) true,
                  if (inside) {
                    if (_depthRoom) 'layout': _sourceFloor['room'],
                    'minute': _roomMinute,
                    'lamp': _lampOn,
                    'torch': _roomTorch,
                    'people': _room202People(),
                    'playerUrl': playerArt, 'playerPose': playerSpec,
                    'pace': _playerSpeedFactor / (1.3 * _defaultTileSpeed),
                    'paused': widget.worldPaused,
                    'story': widget.isStoryActive || widget.stage != null,
                    'speaker': widget.stage?.speaker,
                    'sceneId': widget.assetPackage['scene_id'],
                  },
                ]),
                onGround:(value){if(mounted){setState(()=>_threeGround=value);widget.onNativeEnvironment?.call(true);}},
                onError:(_){if(mounted){setState((){_threeFailed=true;_editingThree=false;_threeGround=null;});widget.onNativeEnvironment?.call(false);}})))),
          if (inside && !_editingThree)
            Positioned.fill(child: IgnorePointer(child: _RoomDialogue(
              heads: _roomHeads, names: {for (final n in _sceneCharacters) n.id: n.name}, sceneId: _sceneString(widget.assetPackage['scene_id']),
            ))),
          if(!_editingThree && !inside)
          Positioned.fill(
            child: Focus(
              canRequestFocus: false,
              skipTraversal: true,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final viewport = Size(
                    constraints.maxWidth,
                    constraints.maxHeight,
                  );
                  final world = metrics.canvasSize;

                  final cameraScale = _sceneScale(viewport, metrics);
                  final cameraOffset =
                      _cameraOffsetFor(viewport, metrics, cameraScale);
                  _visibleSceneRect = Rect.fromLTWH(-cameraOffset.dx / cameraScale,
                      -cameraOffset.dy / cameraScale, viewport.width / cameraScale, viewport.height / cameraScale);

                  metrics.cameraScale = cameraScale;
                  metrics.viewportRect = _visibleSceneRect;
                  if (widget.stageScreen case final screen?) {
                    Rect project(Rect box) => Rect.fromPoints(
                      cameraOffset + box.topLeft * cameraScale,
                      cameraOffset + box.bottomRight * cameraScale,
                    );
                    screen.project({
                      'player': project(_playerSpriteBounds(metrics)),
                      for (final npc in _sceneCharacters)
                        if (!npc.departing && npc.image != null)
                          npc.id: project(_actorBounds(npc, metrics).deflate(npc.pose == 'stand' ? 10 : 0)),
                    });
                  }
                  return Listener(
                    onPointerSignal: orbit ? (event) {
                      if(event is PointerScrollEvent){
                        final scale = math.exp(-event.scrollDelta.dy*.0015);
                        _scaleOrbit(_tileZoom*scale);
                      }
                    } : null,
                    child: ClipRect(
                    child: OverflowBox(
                      alignment: Alignment.topLeft,
                      minWidth: world.width,
                      maxWidth: world.width,
                      minHeight: world.height,
                      maxHeight: world.height,
                      child: Transform.translate(
                        offset: cameraOffset,
                        child: Transform.scale(
                          scale: cameraScale,
                          alignment: Alignment.topLeft,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onDoubleTap:orbit?()=>setState((){
                              if (board && _asagayaPlate) {
                                _streetScale = _streetScale > 1.05 ? 1 : 1.35;
                                return;
                              }
                              _streetExpanded = !board;
                              _orbitYaw=0;_orbitTilt=0;_orbitScale=.75;_overview=false;
                            }):null,
                            onScaleStart:orbit?(_){_pinchStart=_tileZoom;}:null,
                            onScaleUpdate:orbit?(details){
                              if(details.pointerCount>1){
                                _scaleOrbit(_pinchStart*details.scale);
                              }else{
                                if (board && _streetCamera) return;
                                setState((){
                                if (board) {
                                  _orbitYaw = heading;
                                  _orbitTilt = _tilePitch - tileControls.depth;
                                  _streetExpanded = false;
                                }
                                final delta=details.focalPointDelta;
                                _orbitYaw=(_orbitYaw-delta.dx*.008)%(2*math.pi);
                                _orbitTilt=(_tilePitch+delta.dy*.006).clamp(.25,1.43)-tileControls.depth;
                                });
                              }
                            }:null,
                            onTapUp: (details) => _handleCharacterTap(details.localPosition, metrics),
                            onLongPressStart: (details) {
                              if(!widget.movementEnabled || widget.isStoryActive || widget.replaying)return;
                              _inspectPoint(details.localPosition,metrics);
                            },
                            child: SizedBox(
                              key: _itemDropCanvasKey,
                              width: world.width,
                              height: world.height,
                              child: TweenAnimationBuilder<double>(
                                tween: Tween<double>(begin: widget.nightMix, end: widget.nightMix),
                                duration: MediaQuery.disableAnimationsOf(context)
                                    ? Duration.zero : const Duration(milliseconds: 2800),
                                curve: Curves.easeInOut,
                                builder: (context, nightMix, child) => CustomPaint(
                                painter: _SceneAssetPainter(
                                  sceneId:_sceneString(widget.assetPackage['scene_id']),
                                  gridWidth: _gridWidth,
                                  gridHeight: _gridHeight,
                                  objects: objects,
                                  floorImage: widget.floorImage,
                                  threeBackground:useThree,
                                  hearingOutline: useThree ? const [] : hearing,
                                  voicePhase: hearing.isEmpty || useThree || reduceMotion
                                      ? .71 : ((_idleTimer?.tick ?? 0) % 60) / 60,
                                  hearingScale: cameraScale,
                                  nativeNpcIds:useThree?_nativeNpcIds:const {},
                                  nightFloorImage: widget.nightFloorImage,
                                  nightMix: nightMix,
                                  floorSpec: floorSpec,
                                  waterEffect: _waterReducedMotion ? null : _waterEffect,
                                  waterSeconds: _waterSeconds,
                                  storyEffects: _storyEffects,
                                  atlasImage: widget.atlasImage,
                                  stripImage: widget.stripImage,
                                  spriteImages: widget.spriteImages,
                                  playerImage: widget.playerImage,
                                  playerPose: useThree ? widget.playerPose : _visualPlayerPose,
                                  playerPoseImage: _visualPlayerPoseImage,
                                  previousPlayerPose: _previousPlayerPose,
                                  previousPlayerPoseImage: _previousPlayerPoseImage,
                                  playerPoseMix: _playerPoseMix,
                                  isFallbackPlayer: widget.isFallbackPlayer,
                                  spriteRects: widget.spriteRects,
                                  player: _player,
                                  facing: _facing,
                                  metrics: metrics,
                                  showFootprints: widget.showFootprints,
                                  walkPhase: _walkPhase,
                                  walkStrength: _walkStrength,
                                  idlePhase: _idlePhase ?? 0.0,
                                  reduceMotion: reduceMotion,
                                  dustParticles: _dustParticles,
                                  groundItems: _paintedGroundItems,
                                  groundItemImages: Map<String,dynamic>.of(_groundItemImages),
                                  npcs: <_SceneNpc>[..._sceneCharacters, ..._npcs],
                                  storefrontActors: _liveStorefrontActors,

                                ),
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
              ),
            ),
          ),

          // ==========================================
          // 2. 中层：场景里的问号/掉落物标记
          // ==========================================
          if (!_editingThree && !inside)
            Positioned.fill(child: _buildSceneMarkers(metrics, roomAction ? null : nearbyTarget, markers)),
          if (inside)
            Positioned(
              top: MediaQuery.paddingOf(context).top + (viewport.isLandscape ? 10 : 92),
              left: 0, right: 0,
              child: Center(
                child: Material(
                  color: const Color(0xAF172126),
                  borderRadius: BorderRadius.circular(24),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const SizedBox(width: 16),
                    Flexible(child: Text(_depthRoom ? widget.sceneName : '202 公寓',
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14))),
                    IconButton(
                      tooltip: _lampOn ? '关灯' : '开灯',
                      onPressed: () => setState(() => _roomLamp = !_lampOn),
                      icon: Icon(_lampOn ? Icons.lightbulb : Icons.lightbulb_outline,
                        size: 19, color: _lampOn ? const Color(0xFFFFD595) : Colors.white70),
                    ),
                    IconButton(
                      tooltip: '跟随灯',
                      onPressed: () => setState(() => _roomTorch = !_roomTorch),
                      icon: Icon(_roomTorch ? Icons.flashlight_on : Icons.flashlight_off,
                        size: 19, color: _roomTorch ? const Color(0xFFFFD595) : Colors.white70),
                    ),
                  ]),
                ),
              ),
            ),
          if(_threeFailed && _threeActive)
            Positioned(right:18,top:MediaQuery.paddingOf(context).top+154,child:const IgnorePointer(child:Chip(label:Text('三维加载失败 · 平面预览')))),
          if(!_editingThree) ...[
          // ==========================================
          // 3. 上层右下角：交互按钮面板
          // ==========================================
          if (showEntry || showPickup)
            Positioned(
              right: MediaQuery.paddingOf(context).right + 130,
              // SafeArea already adds the bottom inset to the landscape offset.
              bottom: raisedEntry
                  ? viewport.landscapeEntryBottom
                  : MediaQuery.paddingOf(context).bottom + 95,
              child: SafeArea(
                child: Flex(
                  direction: raisedEntry ? Axis.horizontal : Axis.vertical,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    // One stable hand button: collect the nearest item first, then
                    // reveal/investigate when no loose item remains in reach.
                    if (showPickup)
                      Padding(
                        padding: raisedEntry
                            ? const EdgeInsets.only(right: 16)
                            : const EdgeInsets.only(bottom: 16),
                        child: _NearbyActionButton(
                          label: actionLabel,
                          itemName: pickupName,
                          busy: widget.movementEnabled && !widget.interactionEnabled,
                          onPressed: widget.interactionEnabled ? performNearbyAction : null,
                        ),
                      ),

                    if (showEntry)
                      Padding(
                        padding: raisedEntry ? EdgeInsets.zero : const EdgeInsets.only(bottom: 16),
                        child: NovelSceneEntryButton(
                          leaving: inside || (doors.isNotEmpty && doors.first['leaving'] == true),
                          onPressed: roomAction
                              ? (widget.navigationEnabled ? _toggleRoom202 : null)
                              : doors.isNotEmpty
                                  ? (widget.navigationEnabled ? () => widget.onDoor(doors) : null)
                                  : (widget.navigationEnabled ? () => widget.onNavigationTarget(nearbyTarget!) : null),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          
          // ==========================================
          // 4. 上层左下角：移动摇杆
          // ==========================================
          if (widget.movementEnabled && widget.joystickIntent == null)
            AnimatedPositioned(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              left: 84,
              bottom: (widget.isStoryActive && widget.canExitStory)
                  ? MediaQuery.paddingOf(context).bottom + 88
                  : 28 + MediaQuery.paddingOf(context).bottom,
              child: AnimatedOpacity(
                opacity: !widget.isStoryActive ? 1.0 : (widget.canExitStory ? 1.0 : 0.0),
                duration: const Duration(milliseconds: 250),
                child: IgnorePointer(
                  ignoring: widget.isStoryActive && !widget.canExitStory,
                  child: NovelExplorationJoystick(
                    onChanged: _setJoystickIntent,
                    onActiveChanged: (active) {
                      if (active && widget.isStoryActive && widget.canExitStory) {
                        widget.onExitStoryTriggered();
                      }
                      _setJoystickActive(active);
                    },
                  ),
                ),
              ),
            ),
          ],
          if (shops.isNotEmpty)
            Positioned(left: MediaQuery.sizeOf(context).width * .26,
              right: MediaQuery.sizeOf(context).width * .26, bottom: safeBottom + 2,
              height: dockHeight, child: RepaintBoundary(child: StreetBoardDock(destinations: shops, night: widget.environmentNightMix))),
          if(useThree && !_threeSceneReady)
            const Positioned.fill(child:AbsorbPointer(child:ColoredBox(
              color:Color(0xff111315),
              child:NovelBrewingOverlay(label:'场景加载中'),
            ))),
        ],
      ),
    ),
    );
  }
}

class _NearbyActionButton extends StatelessWidget {
  const _NearbyActionButton({
    required this.label, required this.itemName,
    required this.busy, required this.onPressed,
  });

  final String label;
  final String itemName;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: itemName.isEmpty ? label : '$label $itemName',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ClipOval(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
              child: Container(
                width: 52, height: 52, alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle, color: const Color(0x33FFFFFF),
                  border: Border.all(color: Colors.white70, width: 1.2),
                ),
                child: busy
                    ? const SizedBox.square(dimension: 22,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : label.startsWith('调查')
                    ? const Icon(Icons.search_rounded, size: 28, color: Colors.white)
                    : Image.asset('assets/images/icon_investigate.webp',
                        width: 28, height: 28, fit: BoxFit.contain),
              ),
            ),
          ),
          const SizedBox(height: 3),
          SizedBox(
            width: 52, height: 16,
            child: OverflowBox(
              minWidth: 0, maxWidth: 108,
              child: Text(busy ? '处理中' : label,
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xF2FFFFFF), fontSize: 11, fontWeight: FontWeight.w500,
                  shadows: [Shadow(color: Colors.black87, blurRadius: 4)],
                )),
            ),
          ),
        ]),
      ),
    );
  }
}

class NovelSceneEntryButton extends StatelessWidget {
  const NovelSceneEntryButton({super.key, required this.onPressed, this.leaving = false});

  final bool leaving;

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: leaving ? '离开' : '进入场景',
      child: ClipOval(
        child: Material(
          color: const Color(0x55232A2D),
          shape: const CircleBorder(side: BorderSide(color: Colors.white70, width: 1.2)),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed,
            child: SizedBox.square(
              dimension: 52,
              child: Icon(Icons.directions_walk_rounded,
                  color: onPressed == null ? Colors.white38 : Colors.white, size: 26),
            ),
          ),
        ),
      ),
    );
  }
}

class NovelExplorationJoystick extends StatefulWidget {
  const NovelExplorationJoystick({
    super.key,
    required this.onChanged,
    required this.onActiveChanged,
  });

  final ValueChanged<Offset> onChanged;
  final ValueChanged<bool> onActiveChanged;

  @override
  State<NovelExplorationJoystick> createState() => _NovelExplorationJoystickState();
}

class _NovelExplorationJoystickState extends State<NovelExplorationJoystick> {
  // 固定的物理尺寸，彻底杜绝 no size 渲染崩溃
  static const double _size = NovelViewportMetrics.joystickSize;
  // 增加物理行程，走位更细腻
  static const double _travelRadius = 45; 
  Offset _value = Offset.zero;
  int? _activePointer;

  void _activate(int pointer) {
    _activePointer = pointer;
    widget.onActiveChanged(true);
  }

  void _update(Offset localPosition) {
    const center = Offset(_size / 2, _size / 2);
    final delta = localPosition - center;
    final distance = delta.distance;
    final clamped = distance <= _travelRadius || distance == 0
        ? delta
        : Offset(
            delta.dx / distance * _travelRadius,
            delta.dy / distance * _travelRadius,
          );
    final value = Offset(
      clamped.dx / _travelRadius,
      clamped.dy / _travelRadius,
    );
    if (mounted) setState(() => _value = value);
    widget.onChanged(value);
  }

  void _release([int? pointer]) {
    if (pointer != null && _activePointer != null && pointer != _activePointer) return;
    _activePointer = null;
    if (mounted && _value != Offset.zero) {
      setState(() => _value = Offset.zero);
    } else {
      _value = Offset.zero;
    }
    widget.onChanged(Offset.zero);
    widget.onActiveChanged(false);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) => _activate(event.pointer),
      onPointerUp: (event) => _release(event.pointer),
      onPointerCancel: (event) => _release(event.pointer),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (details) => _update(details.localPosition),
        onPanUpdate: (details) => _update(details.localPosition),
        onPanEnd: (_) => _release(),
        onPanCancel: _release,
        // 明确给出正方形尺寸，这是保证不崩溃的关键
        child: CustomPaint(
          size: const Size.square(_size),
          painter: _NovelExplorationJoystickPainter(_value),
        ),
      ),
    );
  }
}

class _ExitBeacon extends CustomPainter {
  final double visibility, focus;
  const _ExitBeacon(this.visibility, this.focus);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final gold = Color.lerp(const Color(0xffe7bd79), const Color(0xffffe9ae), focus)!;
    final ring = Rect.fromCenter(center:center,width:34+10*focus,height:12+4*focus);
    final pen = Paint()..style=PaintingStyle.stroke..strokeCap=StrokeCap.round;
    final arcs=Path();
    for(final a in [.12, math.pi+.12]){
      arcs.addArc(ring,a,math.pi-.24);
    }
    final point=center-Offset(0,10+3*focus);
    final gem=Path()..moveTo(point.dx,point.dy-7)..relativeLineTo(5,6)
      ..relativeLineTo(-5,9)..relativeLineTo(-5,-9)..close();
    canvas.drawPath(arcs,pen..color=const Color(0xff291909).withAlpha((135*visibility).round())..strokeWidth=3);
    canvas.drawPath(arcs,pen..color=gold.withAlpha((230*visibility).round())..strokeWidth=1.2+focus*.5);
    canvas.drawPath(gem,Paint()..color=const Color(0xff322433).withAlpha((205*visibility).round()));
    canvas.drawPath(gem,pen..color=gold.withAlpha((255*visibility).round())..strokeWidth=1.5);
    canvas.drawCircle(point,1.3+focus,Paint()..color=gold.withAlpha((255*visibility).round()));
  }

  @override
  bool shouldRepaint(_ExitBeacon old) => old.focus!=focus || old.visibility!=visibility;
}

class _NovelExplorationJoystickPainter extends CustomPainter {
  const _NovelExplorationJoystickPainter(this.value);

  final Offset value;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final baseRadius = size.width * .43;
    const travel = 45.0; // 与上方的 _travelRadius 保持一致
    final knobCenter = center + Offset(value.dx * travel, value.dy * travel);

    // 1. 极简透明底座
    canvas.drawCircle(
      center,
      baseRadius,
      Paint()..color = Colors.white.withOpacity(0.04),
    );
    canvas.drawCircle(
      center,
      baseRadius,
      Paint()
        ..color = Colors.white.withOpacity(0.12)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    final isActive = value != Offset.zero;
    
    // 2. 摇杆帽子阴影
    canvas.drawCircle(
      knobCenter,
      22,
      Paint()
        ..color = Colors.black.withOpacity(isActive ? 0.20 : 0.08)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    // 3. 摇杆帽子本体
    canvas.drawCircle(
      knobCenter,
      22,
      Paint()..color = Colors.white.withOpacity(isActive ? 0.95 : 0.75),
    );
  }

  @override
  bool shouldRepaint(covariant _NovelExplorationJoystickPainter oldDelegate) =>
      oldDelegate.value != value;
}

class _IsoMetrics {
  double cameraScale = 1;
  Rect? viewportRect;
  ThreeProjection? three;
  TileSurface? surface;
  _IsoMetrics({
    required this.tileWidth,
    required this.tileHeight,
    required this.origin,
    required this.canvasSize,
    required this.groundWidth,
    required this.groundHeight,
    required this.gridWidth,
    required this.gridHeight,
    required this.sideScroll,
    required this.walkRect,
  });

  final double tileWidth;
  final double tileHeight;
  final Offset origin;
  final Size canvasSize;
  final double groundWidth;
  final double groundHeight;
  final int gridWidth;
  final int gridHeight;
  final bool sideScroll;
  final Rect walkRect;

  factory _IsoMetrics.forScene(
    int gridWidth,
    int gridHeight,
    JsonMap floorSpec,
  ) {
    final mode = _sceneString(floorSpec['mode']).toLowerCase();
    if (mode == 'side_scroll_backdrop' || mode == 'indoor_overhead' || mode == 'oblique_scene') {
      final stage = _sceneMap(floorSpec['stage']);
      final designWidth = _sceneNum(stage['design_width'], 1536)
          .clamp(640.0, 4096.0)
          .toDouble();
      final designHeight = _sceneNum(stage['design_height'], 864)
          .clamp(360.0, 2160.0)
          .toDouble();
      final normalizedWalk = novelSceneWalkRect(floorSpec);
      final left = normalizedWalk.left;
      final right = normalizedWalk.right;
      final top = normalizedWalk.top;
      final bottom = normalizedWalk.bottom;
      final walkRect = Rect.fromLTRB(
        designWidth * left,
        designHeight * top,
        designWidth * right,
        designHeight * bottom,
      );
      return _IsoMetrics(
        tileWidth: walkRect.width / math.max(1, gridWidth),
        tileHeight: walkRect.height / math.max(1, gridHeight),
        origin: walkRect.topLeft,
        canvasSize: Size(designWidth, designHeight),
        groundWidth: walkRect.width,
        groundHeight: walkRect.height,
        gridWidth: gridWidth,
        gridHeight: gridHeight,
        sideScroll: true,
        walkRect: walkRect,
      );
    }
    return _IsoMetrics.forGrid(gridWidth, gridHeight);
  }

  factory _IsoMetrics.forGrid(int gridWidth, int gridHeight) {
    const tileWidth = 34.0;
    const tileHeight = 17.0;
    const sideMargin = 150.0;
    const topMargin = 230.0;
    const bottomMargin = 150.0;
    final groundWidth = (gridWidth + gridHeight) * tileWidth / 2;
    final groundHeight = (gridWidth + gridHeight) * tileHeight / 2;
    return _IsoMetrics(
      tileWidth: tileWidth,
      tileHeight: tileHeight,
      origin: Offset(sideMargin + gridHeight * tileWidth / 2, topMargin),
      canvasSize: Size(
        groundWidth + sideMargin * 2,
        groundHeight + topMargin + bottomMargin,
      ),
      groundWidth: groundWidth,
      groundHeight: groundHeight,
      gridWidth: gridWidth,
      gridHeight: gridHeight,
      sideScroll: false,
      walkRect: Rect.zero,
    );
  }

  Offset project(double x, double y, [double z = 0]) {
    if(three!=null)return three!.project(Offset(x/gridWidth,y/gridHeight))-Offset(0,z*tileWidth);
    if (sideScroll) {
      final safeGridWidth = math.max(1, gridWidth).toDouble();
      final safeGridHeight = math.max(1, gridHeight).toDouble();
      return Offset(
        walkRect.left + x / safeGridWidth * walkRect.width,
        (surface?.project(x/safeGridWidth,y/safeGridHeight) ?? (walkRect.top + y / safeGridHeight * walkRect.height)) - z * tileWidth,
      );
    }
    return Offset(
      origin.dx + (x - y) * tileWidth / 2,
      origin.dy + (x + y) * tileHeight / 2 - z * tileHeight,
    );
  }

  Offset unproject(Offset point) {
    if(three!=null){final uv=three!.inverse(point);return Offset(uv.dx*gridWidth,uv.dy*gridHeight);}
    if (sideScroll) {
      final x = (point.dx - walkRect.left) / walkRect.width * gridWidth;
      final y = (surface?.inverse(x/gridWidth,point.dy) ?? ((point.dy - walkRect.top) / walkRect.height)) * gridHeight;
      return Offset(x, y);
    }
    final dx = (point.dx - origin.dx) / (tileWidth / 2);
    final dy = (point.dy - origin.dy) / (tileHeight / 2);
    return Offset((dx + dy) / 2, (dy - dx) / 2);
  }
}
class _RoomDialogue extends StatelessWidget {
  const _RoomDialogue({required this.heads, required this.sceneId, required this.names});
  final Map<String,String> names;
  final ValueNotifier<JsonMap> heads;
  final String sceneId;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<JsonMap>(
    valueListenable: novelSceneConversation,
    builder: (_, dialogue, __) {
      if (dialogue['scene_id'] != sceneId) return const SizedBox.shrink();
      final start = intValue(dialogue['at']);
      final remaining = start + novelSceneDialogueDuration(dialogue) - DateTime.now().millisecondsSinceEpoch;
      if (remaining <= 0) return const SizedBox.shrink();
      return TweenAnimationBuilder<double>(
        key: ObjectKey(dialogue),
        tween: Tween(begin: 0.0, end: 1.0),
        duration: Duration(milliseconds: remaining),
        builder: (_, progress, __) => progress >= 1
            ? const SizedBox.shrink()
            : CustomPaint(painter: _RoomBubblePainter(heads, dialogue, names)),
      );
    },
  );
}

class _RoomBubblePainter extends CustomPainter {
  _RoomBubblePainter(this.heads, this.dialogue, this.names) : super(repaint: heads);
  final ValueNotifier<JsonMap> heads;
  final JsonMap dialogue;
  final Map<String,String> names;

  @override
  void paint(Canvas canvas, Size size) {
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final entry in heads.value.entries) {
      final point = entry.value;
      if (point is! List || point.length != 2) continue;
      final playback = novelSceneBubblePlayback(dialogue, entry.key, now);
      if (playback == null) continue;
      final mine = entry.key == 'player-dialogue';
      final head = Offset(_sceneNum(point[0]) * size.width, _sceneNum(point[1]) * size.height);
      if (head.dx < 0 || head.dx > size.width) continue;
      _SceneAssetPainter.paintBubble(canvas, Offset.zero & size, head,
          head.dy - (mine ? 0 : 20), 1.2,
          playback.text, mine, playback.isPrivate, playback.age,
          label: playback.label(names), typingAge: playback.typingAge);
    }
  }

  @override
  bool shouldRepaint(_RoomBubblePainter oldDelegate) => true;
}

class _SceneAssetPainter extends CustomPainter {
  final List<Offset> hearingOutline;
  final double hearingScale;
  final double voicePhase;
  final bool threeBackground;
  final Set<String> nativeNpcIds;
  _SceneAssetPainter({
    this.threeBackground=false,
    this.hearingOutline=const [],
    this.hearingScale=1,
    this.voicePhase=.71,
    this.nativeNpcIds=const {},
    required this.sceneId,
    required this.gridWidth,
    required this.gridHeight,
    required this.objects,
    required this.floorImage,
    required this.nightFloorImage,
    required this.nightMix,
    required this.floorSpec,
    required this.atlasImage,
    required this.stripImage,
    required this.spriteImages,
    required this.playerImage,
    this.playerPose = 'stand',
    this.playerPoseImage,
    this.previousPlayerPose = 'stand',
    this.previousPlayerPoseImage,
    this.playerPoseMix = 1,
    required this.isFallbackPlayer,
    required this.spriteRects,
    required this.player,
    required this.facing,
    required this.metrics,
    required this.showFootprints,
    required this.walkPhase,
    required this.walkStrength,
    required this.idlePhase,
    required this.reduceMotion,
    required this.dustParticles,
    this.waterEffect,
    this.waterSeconds = 0,
    this.storyEffects = const [],
    this.groundItems = const <JsonMap>[],
    this.groundItemImages = const <String,dynamic>{},
    this.npcs = const <_SceneNpc>[],
    this.storefrontActors = const <JsonMap>[],
  });

  final String sceneId;
  final List<JsonMap> groundItems;
  final Map<String,dynamic> groundItemImages;
  final List<_SceneNpc> npcs;
  final List<JsonMap> storefrontActors;
  final int gridWidth;
  final int gridHeight;
  final List<JsonMap> objects;
  final dynamic floorImage;
  final dynamic nightFloorImage;
  final double nightMix;
  final JsonMap floorSpec;
  final dynamic atlasImage;
  final dynamic stripImage;
  final List<dynamic> spriteImages;
  final dynamic playerImage;
  final String playerPose;
  final dynamic playerPoseImage;
  final String previousPlayerPose;
  final dynamic previousPlayerPoseImage;
  final double playerPoseMix;
  final bool isFallbackPlayer;
  final List<Rect> spriteRects;
  final Offset player;
  final String facing;
  final _IsoMetrics metrics;
  final bool showFootprints;
  final double walkPhase;
  final double walkStrength;
  final double idlePhase;
  final bool reduceMotion;
  final List<_StepDustParticle> dustParticles;
  final NovelSceneWater? waterEffect;
  final double waterSeconds;
  final List<JsonMap> storyEffects;

  @override
  void paint(Canvas canvas, Size size) {
    if (floorImage == null) {
      canvas.drawColor(Colors.black, BlendMode.src);
      return;
    }
    if(!threeBackground){
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF111315));
    final floorMode = _sceneString(floorSpec['mode'], 'material_texture').toLowerCase();
    
    if (floorMode == 'side_scroll_backdrop' || floorMode == 'indoor_overhead' || floorMode == 'oblique_scene') {
      final foot = metrics.project(player.dx, player.dy, .03);
      NovelStoryLens.paintScene(canvas, size, foot.dy / size.height - .08, (canvas) {
        final surface=metrics.surface;
        if(surface!=null){
          try {
          surface.paint(canvas,floorImage,1);
          if(nightFloorImage!=null && nightMix>0){
            surface.paint(canvas,nightFloorImage,nightMix);
          }else{
            paintNovelSceneNight(canvas,Offset.zero & size,amount:nightMix);
          }
          } catch (error) {
            debugPrint('Tile draw fallback: $error');
            canvas.drawImageRect(floorImage,Rect.fromLTWH(0,0,floorImage.width.toDouble(),floorImage.height.toDouble()),Offset.zero & size,Paint());
          }
          _drawMidgroundStrip(canvas,Offset.zero & size);
        }else{
        _drawSideScrollBackdrop(canvas);
        final fullScene = _sceneString(floorSpec['render_mode']) == 'full_scene_plate' ||
            _sceneString(floorSpec['source_sheet_mode']) == 'full_scene_composite';
        paintNovelSceneNight(canvas, Offset.zero & metrics.canvasSize,
            amount: nightMix, nightImage: fullScene ? nightFloorImage : null);
        if (fullScene) {
          waterEffect?.paint(canvas, Offset.zero & metrics.canvasSize,
              day: floorImage, night: nightFloorImage, nightMix: nightMix, seconds: waterSeconds);
        }
        }
      });
    } else if (floorMode == 'room_surface_atlas') {
      _drawRoomSurfaceAtlas(canvas);
    } else if (floorMode == 'room_shell') {
      _drawRoomShell(canvas);
    } else {
      _drawGround(canvas);
    }
    
    } // Native Three.js owns its exposure; do not darken it a second time.
    _drawStoryEffects(canvas);
    if (showFootprints) _drawFootprints(canvas);
    if (hearingOutline.isNotEmpty) _drawVoiceWave(canvas);

    if (nightMix > 0) {
      canvas.saveLayer(Offset.zero & size, Paint()..colorFilter = ColorFilter.mode(
        Color.lerp(Colors.white, const Color(0xFFCBD3E2), nightMix)!, BlendMode.modulate,
      ));
    }
    _drawDepthSortedEntities(canvas);
    if (nightMix > 0) canvas.restore();
    _drawDustParticles(canvas); // 绘制步尘
    _drawNpcBubbles(canvas);
    
  }

  void _drawStoryEffects(Canvas canvas) {
    for (final row in storyEffects) {
      final kind = row['effect'];
      if (kind != 'fire' && kind != 'smoke') continue;
      final x = _sceneNum(row['x']) * gridWidth;
      final y = _sceneNum(row['y']) * gridHeight;
      final foot = metrics.project(x, y);
      final unit = (metrics.project(x + gridWidth / 32, y) - foot).distance;
      if (!unit.isFinite || unit <= 0) continue;
      final time = reduceMotion ? 0.0 : waterSeconds;
      final jade = row['color'] == 'jade';
      final flame = jade ? const Color(0xff29e6a5) : const Color(0xffff7627);
      canvas.save();
      canvas.translate(foot.dx, foot.dy);
      canvas.scale(unit);
      final paint = Paint();
      for (var i = 0; i < 7; i++) {
        final age = (i / 7 + time * .32) % 1;
        final point = Offset(.36 * math.sin(age * 5 + time) + age * .48, -age * 3.4 - .42);
        final radius = .19 + age * .58;
        paint.shader = ui.Gradient.radial(point, radius, [
          const Color(0xff393942).withValues(alpha: .38 * (1-age)), Colors.transparent,
        ]);
        canvas.drawCircle(point, radius, paint);
      }
      if (kind == 'fire') {
        paint.shader = ui.Gradient.radial(Offset.zero, 1.8, [
          flame.withValues(alpha: .54 + .07 * math.sin(time * 8)), flame.withValues(alpha: 0),
        ]);
        canvas.drawCircle(Offset.zero, 1.8, paint);
        for (var i = -2; i <= 2; i++) {
          final x = i * .21;
          final h = 1.5 - i.abs() * .31 + .22 * math.sin(time * 9 + i * 4);
          final tip = x + .15 * math.sin(time * 6 + i);
          final path = Path()..moveTo(x, .04)
            ..cubicTo(x - .45, -.08, x - .12, -h * .6, tip, -h)
            ..cubicTo(x + .04, -h * .44, x + .52, -.16, x, .04);
          paint.shader = ui.Gradient.linear(Offset(x, 0), Offset(tip, -h),
            [const Color(0xfffff4b9), flame, flame.withValues(alpha: .22)],
            const [0.0, .5, 1.0]);
          canvas.drawPath(path, paint);
        }
      }
      canvas.restore();
    }
  }

  void _drawVoiceWave(Canvas canvas) {
    final center=metrics.project(player.dx,player.dy,.015);
    final points=[for(final uv in hearingOutline)
      metrics.project(uv.dx*gridWidth,uv.dy*gridHeight,.015)];
    if (!points.every((p)=>p.isFinite)) return;
    final path=Path()..addPolygon(points,true);
    final scale=1/hearingScale;
    canvas.save();
    canvas.clipPath(path);
    final rings=hearingScale<.55 ? 3 : hearingScale<.8 ? 2 : 1;
    final phase=voicePhase;
    const light=Color(0xFFFFFFFF);
    Path ring(double radius)=>Path()..addPolygon([for(final p in points) center+(p-center)*radius],true);
    void band(double radius,double alpha,double width) {
      canvas.drawPath(ring(radius),Paint()..style=PaintingStyle.stroke..strokeJoin=StrokeJoin.round
        ..color=light.withValues(alpha:alpha)
        ..strokeWidth=width*scale
        ..maskFilter=MaskFilter.blur(BlurStyle.normal,width*.42*scale));
    }
    const pulse=1/novelNearbyVoiceRadius;
    canvas.drawPath(ring(.93*pulse),Paint()..color=light.withValues(alpha:.13));
    band(.90*pulse,.66,7);
    final fade=(phase/.28).clamp(0.0,1.0)*((1-phase)/.18).clamp(0.0,1.0);
    band(phase*pulse,.62*fade,8);
    final rim=ring(.985);
    final stroke=Paint()..style=PaintingStyle.stroke..strokeJoin=StrokeJoin.round;
    canvas.drawPath(rim,stroke..color=const Color(0x69141414)..strokeWidth=4.5*scale);
    canvas.drawPath(rim,stroke..color=light.withAlpha(220)..strokeWidth=2.5*scale);
    for (var i=0; i<rings; i++) {
      final r=(phase+i)/rings;
      final echo=((r-.28)/.22).clamp(0.0,1.0)*((.97-r)/.25).clamp(0.0,1.0);
      if (echo>0) band(r,.36*echo,5);
    }
    canvas.restore();
  }

  /// Compact text-only name for the building nearest to the player.
  Path _groundPath() {
    final w = gridWidth.toDouble();
    final h = gridHeight.toDouble();
    final topLeft = metrics.project(0, 0);
    final topRight = metrics.project(w, 0);
    final bottomRight = metrics.project(w, h);
    final bottomLeft = metrics.project(0, h);
    return Path()
      ..moveTo(topLeft.dx, topLeft.dy)
      ..lineTo(topRight.dx, topRight.dy)
      ..lineTo(bottomRight.dx, bottomRight.dy)
      ..lineTo(bottomLeft.dx, bottomLeft.dy)
      ..close();
  }

  void _drawSideScrollBackdrop(Canvas canvas) {
    final fullRect = Rect.fromLTWH(
      0,
      0,
      metrics.canvasSize.width,
      metrics.canvasSize.height,
    );
    final stage = _sceneMap(floorSpec['stage']);
    final sourceSheetMode = _sceneString(
      stage['source_sheet_mode'],
      _sceneString(floorSpec['source_sheet_mode']),
    ).toLowerCase();
    final usesStackedSourceSheet =
        sourceSheetMode == 'stacked_background_ground';
    final usesFullSceneComposite =
        sourceSheetMode == 'full_scene_composite' ||
        _sceneString(floorSpec['render_mode']).toLowerCase() == 'full_scene_plate';

    if (floorImage == null) {
      canvas.drawRect(fullRect, Paint()..color = const Color(0xFF20262C));
    } else if (usesStackedSourceSheet) {
      // New packages contain one paid source image with two deterministic panels:
      // top 75% = scenic background, bottom 25% = matching ground material.
      // Crop them independently so gameplay geometry never depends on whether the
      // image model happened to draw a straight roadside inside a finished scene.
      final imageWidth = (floorImage.width as int).toDouble();
      final imageHeight = (floorImage.height as int).toDouble();
      final backgroundTop = _sceneNum(
        stage['source_background_top_ratio'],
        0.0,
      ).clamp(0.0, 1.0).toDouble();
      final backgroundBottom = _sceneNum(
        stage['source_background_bottom_ratio'],
        .75,
      ).clamp(backgroundTop, 1.0).toDouble();
      final groundTop = _sceneNum(
        stage['source_ground_top_ratio'],
        .75,
      ).clamp(0.0, 1.0).toDouble();
      final groundBottom = _sceneNum(
        stage['source_ground_bottom_ratio'],
        1.0,
      ).clamp(groundTop, 1.0).toDouble();

      final backgroundSource = Rect.fromLTRB(
        0,
        imageHeight * backgroundTop,
        imageWidth,
        imageHeight * backgroundBottom,
      );
      final groundSource = Rect.fromLTRB(
        0,
        imageHeight * groundTop,
        imageWidth,
        imageHeight * groundBottom,
      );
      final backgroundDest = Rect.fromLTRB(
        fullRect.left,
        fullRect.top,
        fullRect.right,
        metrics.walkRect.top,
      );
      final groundDest = Rect.fromLTRB(
        fullRect.left,
        metrics.walkRect.top,
        fullRect.right,
        metrics.walkRect.bottom,
      );
      final imagePaint = Paint()..filterQuality = FilterQuality.high;
      canvas.drawImageRect(
        floorImage,
        backgroundSource,
        backgroundDest,
        imagePaint,
      );
      canvas.drawImageRect(
        floorImage,
        groundSource,
        groundDest,
        imagePaint,
      );
    } else if (usesFullSceneComposite) {
      // Full-scene mode: the generator already painted background + ground +
      // scene-defining modules into one coherent gameplay plate. Do not cover
      // the lower band with programmatic ground again.
      final sourceRect = Rect.fromLTWH(
        0,
        0,
        (floorImage.width as int).toDouble(),
        (floorImage.height as int).toDouble(),
      );
      canvas.drawImageRect(
        floorImage,
        sourceRect,
        fullRect,
        Paint()..filterQuality = FilterQuality.high,
      );
    } else {
      // Legacy packages were generated as one finished backdrop. Preserve their
      // existing behavior and cover the lower gameplay band programmatically.
      final sourceRect = Rect.fromLTWH(
        0,
        0,
        (floorImage.width as int).toDouble(),
        (floorImage.height as int).toDouble(),
      );
      canvas.drawImageRect(
        floorImage,
        sourceRect,
        fullRect,
        Paint()..filterQuality = FilterQuality.high,
      );
      final groundMaterial = _sceneString(
        floorSpec['ground_material'],
        _sceneString(floorSpec['material'], 'stone paving'),
      );
      _drawProgrammaticGround(canvas, metrics.walkRect, groundMaterial);
    }

    _drawMidgroundStrip(canvas, fullRect);

    if (showFootprints) {
      canvas.drawRect(
        metrics.walkRect,
        Paint()
          ..color = const Color(0x18FFFFFF)
          ..style = PaintingStyle.fill,
      );
      canvas.drawRect(
        metrics.walkRect,
        Paint()
          ..color = const Color(0xAAFFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
    }
  }

  void _drawMidgroundStrip(Canvas canvas, Rect fullRect) {
    if (stripImage == null) return;
    final stage = _sceneMap(floorSpec['stage']);
    final heightRatio = _sceneNum(stage['midground_strip_height_ratio'], 512 / 864)
        .clamp(.10, .80)
        .toDouble();
    final baselineRatio = math.max(
      .75,
      _sceneNum(stage['midground_strip_baseline_ratio'], .75),
    ).clamp(.20, .95).toDouble();
    final destHeight = fullRect.height * heightRatio;
    final seamOverlapPx = (fullRect.height * .0025).clamp(1.0, 3.0).toDouble();
    final baselineY = fullRect.height * baselineRatio;
    final destBottom = (baselineY + seamOverlapPx)
        .clamp(destHeight * .35, fullRect.height)
        .toDouble();
    final dest = Rect.fromLTWH(
      0,
      math.max(0.0, destBottom - destHeight),
      fullRect.width,
      destHeight,
    );

    // LLM strips sometimes carry a 1-3 px dark baseline at the very bottom edge.
    // Trim it away, then sink the strip by a tiny overlap so the module bases blend
    // into the walkable ground instead of reading as a hard black seam.
    final sourceWidth = (stripImage.width as int).toDouble();
    final sourceHeight = (stripImage.height as int).toDouble();
    final sourceTopRatio = _sceneNum(
      stage['midground_strip_source_top_ratio'],
      0.0,
    ).clamp(0.0, .95).toDouble();
    final sourceBottomRatio = _sceneNum(
      stage['midground_strip_source_bottom_ratio'],
      1.0,
    ).clamp(sourceTopRatio + .01, 1.0).toDouble();
    final sourceTop = sourceHeight * sourceTopRatio;
    final sourceBottom = sourceHeight * sourceBottomRatio;
    final activeSourceHeight = math.max(1.0, sourceBottom - sourceTop).toDouble();
    final trimBottomPx = math.min(3.0, activeSourceHeight * .012).toDouble();
    final source = Rect.fromLTWH(
      0,
      sourceTop,
      sourceWidth,
      math.max(1.0, activeSourceHeight - trimBottomPx),
    );

    canvas.drawImageRect(
      stripImage,
      source,
      dest,
      Paint()..filterQuality = FilterQuality.high,
    );
  }

  void _drawProgrammaticGround(Canvas canvas, Rect rect, String material) {
    if (rect.isEmpty) return;
    final lower = material.toLowerCase();

    final isWood = lower.contains('wood') || lower.contains('timber') ||
        lower.contains('plank') || lower.contains('board');
    final isGrass = lower.contains('grass') || lower.contains('moss') ||
        lower.contains('meadow');
    final isSand = lower.contains('sand') || lower.contains('desert') ||
        lower.contains('dune');
    final isSnow = lower.contains('snow') || lower.contains('ice') ||
        lower.contains('frost');
    final isMud = lower.contains('mud') || lower.contains('muddy') ||
        lower.contains('marsh');
    final isDirt = lower.contains('earth') || lower.contains('dirt') ||
        lower.contains('soil') || lower.contains('dust');
    final isBrick = lower.contains('brick') || lower.contains('terracotta') ||
        lower.contains('tile');
    final isAsh = lower.contains('ash') || lower.contains('charcoal') ||
        lower.contains('volcanic');
    final isRock = lower.contains('rock') || lower.contains('slate') ||
        lower.contains('cliff');
    final isWet = lower.contains('wet') || lower.contains('rain') ||
        lower.contains('damp') || lower.contains('puddle');

    Color top;
    Color bottom;
    Color seam;
    if (isWood) {
      top = const Color(0xFF765E47);
      bottom = const Color(0xFF49392E);
      seam = const Color(0x6631231B);
    } else if (isGrass) {
      top = const Color(0xFF657457);
      bottom = const Color(0xFF43503B);
      seam = const Color(0x66374531);
    } else if (isSand) {
      top = const Color(0xFFC7AD7D);
      bottom = const Color(0xFF947B58);
      seam = const Color(0x665D4C37);
    } else if (isSnow) {
      top = const Color(0xFFDDE4E5);
      bottom = const Color(0xFFABB9BE);
      seam = const Color(0x554F626B);
    } else if (isMud) {
      top = const Color(0xFF685541);
      bottom = const Color(0xFF41362D);
      seam = const Color(0x66342822);
    } else if (isDirt) {
      top = const Color(0xFF89735A);
      bottom = const Color(0xFF594A3B);
      seam = const Color(0x6642342A);
    } else if (isBrick) {
      top = const Color(0xFF8C6757);
      bottom = const Color(0xFF624A40);
      seam = const Color(0x66513A32);
    } else if (isAsh) {
      top = const Color(0xFF77736C);
      bottom = const Color(0xFF4C4A46);
      seam = const Color(0x6652524D);
    } else if (isRock) {
      top = const Color(0xFF77736B);
      bottom = const Color(0xFF514F4B);
      seam = const Color(0x66504D48);
    } else if (isWet) {
      top = const Color(0xFF666B69);
      bottom = const Color(0xFF454A48);
      seam = const Color(0x66505351);
    } else {
      // Default stone / paving family. The planner already supplies the ground
      // material phrase, so this fallback is only for older packages.
      top = const Color(0xFF85847C);
      bottom = const Color(0xFF595B57);
      seam = const Color(0x66505250);
    }

    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[top, bottom],
        ).createShader(rect),
    );

    // A straight seam is the gameplay contract. It is always horizontal even if
    // the generated backdrop contains a diagonal road, stairs, or perspective path.
    final seamBand = Rect.fromLTWH(
      rect.left,
      rect.top,
      rect.width,
      math.min(14.0, rect.height * .08),
    );
    canvas.drawRect(
      seamBand,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            seam.withOpacity(.62),
            seam.withOpacity(.08),
          ],
        ).createShader(seamBand),
    );
    canvas.drawLine(
      Offset(rect.left, rect.top),
      Offset(rect.right, rect.top),
      Paint()
        ..color = seam.withOpacity(.78)
        ..strokeWidth = 1.4,
    );

    if (isWood) {
      final line = Paint()
        ..color = seam
        ..strokeWidth = 1.0;
      const rows = 10;
      for (var row = 0; row <= rows; row++) {
        final y = rect.top + rect.height * row / rows;
        canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), line);
      }
      const cols = 18;
      for (var col = 0; col <= cols; col++) {
        final x = rect.left + rect.width * col / cols;
        canvas.drawLine(
          Offset(x, rect.top),
          Offset(x, rect.bottom),
          Paint()
            ..color = seam.withOpacity(.48)
            ..strokeWidth = .7,
        );
      }
      for (var i = 0; i < 32; i++) {
        final fx = ((i * 37) % 101) / 101.0;
        final fy = ((i * 61) % 97) / 97.0;
        final y = rect.top + fy * rect.height;
        final x = rect.left + fx * rect.width;
        canvas.drawLine(
          Offset(x, y),
          Offset(math.min(rect.right, x + 24 + (i % 5) * 6), y),
          Paint()
            ..color = const Color(0x1AFFFFFF)
            ..strokeWidth = .8,
        );
      }
      return;
    }

    if (isBrick) {
      final line = Paint()
        ..color = seam
        ..strokeWidth = .9;
      const rows = 8;
      for (var row = 0; row <= rows; row++) {
        final y = rect.top + rect.height * row / rows;
        canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), line);
        if (row == rows) continue;
        final nextY = rect.top + rect.height * (row + 1) / rows;
        const brickWidth = 104.0;
        final shift = row.isOdd ? brickWidth * .5 : 0.0;
        for (double x = rect.left - shift; x < rect.right; x += brickWidth) {
          canvas.drawLine(Offset(x, y), Offset(x, nextY), line);
        }
      }
      return;
    }

    if (isDirt || isMud || isSand || isGrass || isAsh || isSnow) {
      final speck = Paint()..color = seam.withOpacity(isSnow ? .28 : .52);
      for (var i = 0; i < 118; i++) {
        final fx = ((i * 47) % 131) / 131.0;
        final fy = ((i * 73) % 127) / 127.0;
        final p = Offset(rect.left + fx * rect.width, rect.top + fy * rect.height);
        final radius = isSnow ? .55 + (i % 2) * .35 : .65 + (i % 4) * .28;
        canvas.drawCircle(p, radius, speck);
      }

      if (isGrass) {
        final blade = Paint()
          ..color = const Color(0x4436432E)
          ..strokeWidth = .8;
        for (var i = 0; i < 54; i++) {
          final fx = ((i * 29) % 109) / 109.0;
          final fy = ((i * 67) % 103) / 103.0;
          final x = rect.left + fx * rect.width;
          final y = rect.top + fy * rect.height;
          canvas.drawLine(Offset(x, y), Offset(x + (i.isOdd ? 2 : -2), y - 4), blade);
        }
      }

      if (isMud) {
        final puddle = Paint()..color = const Color(0x223B4442);
        for (var i = 0; i < 7; i++) {
          final cx = rect.left + rect.width * (((i * 31) % 89) / 89.0);
          final cy = rect.top + rect.height * (.28 + (((i * 53) % 61) / 61.0) * .62);
          canvas.drawOval(
            Rect.fromCenter(
              center: Offset(cx, cy),
              width: 42 + (i % 3) * 18,
              height: 7 + (i % 2) * 3,
            ),
            puddle,
          );
        }
      }
      return;
    }

    // Stone / rock / wet paving: straight horizontal rows with staggered joints.
    // The top road edge remains horizontal; only the material pattern changes.
    final line = Paint()
      ..color = seam
      ..strokeWidth = .9;
    const rows = 7;
    for (var row = 0; row <= rows; row++) {
      final y = rect.top + rect.height * row / rows;
      canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), line);
      if (row == rows) continue;
      final nextY = rect.top + rect.height * (row + 1) / rows;
      final cellWidth = isRock ? 142.0 : 116.0 + (row % 3) * 13.0;
      final shift = row.isOdd ? cellWidth * .45 : 0.0;
      for (double x = rect.left - shift; x < rect.right; x += cellWidth) {
        canvas.drawLine(Offset(x, y), Offset(x, nextY), line);
      }
    }

    if (isWet) {
      final sheen = Paint()..color = const Color(0x1FFFFFFF);
      for (var i = 0; i < 10; i++) {
        final x = rect.left + rect.width * (((i * 41) % 97) / 97.0);
        final y = rect.top + rect.height * (.22 + (((i * 59) % 71) / 71.0) * .70);
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(x, y),
            width: 34 + (i % 4) * 16,
            height: 4 + (i % 2) * 2,
          ),
          sheen,
        );
      }
    }
  }

  void _drawPanelToParallelogram(
    Canvas canvas,
    dynamic image,
    Rect source,
    Offset p0,
    Offset p1,
    Offset p3,
  ) {
    if (source.width <= 0 || source.height <= 0) return;
    final a = (p1.dx - p0.dx) / source.width;
    final b = (p1.dy - p0.dy) / source.width;
    final c = (p3.dx - p0.dx) / source.height;
    final d = (p3.dy - p0.dy) / source.height;
    final matrix = Float64List.fromList(<double>[
      a, b, 0, 0,
      c, d, 0, 0,
      0, 0, 1, 0,
      p0.dx, p0.dy, 0, 1,
    ]);
    canvas.save();
    canvas.transform(matrix);
    canvas.drawImageRect(
      image,
      source,
      Rect.fromLTWH(0, 0, source.width, source.height),
      Paint()..filterQuality = FilterQuality.high,
    );
    canvas.restore();
  }

  void _drawRoomSurfaceAtlas(Canvas canvas) {
    final ground = _groundPath();
    if (floorImage == null) {
      canvas.drawPath(ground, Paint()..color = const Color(0xFF4A4740));
      return;
    }

    final surface = _sceneMap(floorSpec['surface_atlas']);
    final cols = _sceneInt(surface['cols'], 3).clamp(1, 8).toInt();
    final rows = _sceneInt(surface['rows'], 1).clamp(1, 8).toInt();
    final floorCell = _sceneInt(surface['floor_cell'], 0).clamp(0, cols * rows - 1).toInt();
    final leftCell = _sceneInt(surface['back_left_wall_cell'], 1).clamp(0, cols * rows - 1).toInt();
    final rightCell = _sceneInt(surface['back_right_wall_cell'], 2).clamp(0, cols * rows - 1).toInt();
    final wallHeight = _sceneNum(surface['wall_height_px'], 190)
        .clamp(80.0, metrics.origin.dy - 12.0)
        .toDouble();

    final imageWidth = (floorImage.width as int);
    final imageHeight = (floorImage.height as int);
    Rect cellRect(int index) => _atlasCellRect(index, imageWidth, imageHeight, cols, rows);

    final top = metrics.project(0, 0);
    final right = metrics.project(gridWidth.toDouble(), 0);
    final left = metrics.project(0, gridHeight.toDouble());
    final topUp = top - Offset(0, wallHeight);
    final rightUp = right - Offset(0, wallHeight);
    final leftUp = left - Offset(0, wallHeight);

    // Geometry is program-owned. The wall base edges are exactly the same two
    // rear edges of the logical 32x32 ground diamond used by collision.
    _drawPanelToParallelogram(
      canvas, floorImage, cellRect(leftCell), topUp, leftUp, top,
    );
    _drawPanelToParallelogram(
      canvas, floorImage, cellRect(rightCell), topUp, rightUp, top,
    );
    _drawPanelToParallelogram(
      canvas, floorImage, cellRect(floorCell), top, right, left,
    );

    // A subtle structural seam makes the generated materials read as one room
    // without changing the collision geometry.
    final seam = Paint()
      ..color = const Color(0x55000000)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawLine(top, left, seam);
    canvas.drawLine(top, right, seam);
    canvas.drawLine(topUp, leftUp, seam);
    canvas.drawLine(topUp, rightUp, seam);
    canvas.drawLine(topUp, top, seam);

    if (showFootprints) {
      canvas.drawPath(
        ground,
        Paint()
          ..color = const Color(0xAAFFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }
  }

  void _drawRoomShell(Canvas canvas) {
    final ground = _groundPath();
    if (floorImage == null) {
      // Keep the logical floor usable even if the room-shell image is absent.
      canvas.drawPath(ground, Paint()..color = const Color(0xFF4A4740));
      return;
    }

    final sourceWidth = (floorImage.width as int).toDouble();
    final sourceHeight = (floorImage.height as int).toDouble();
    final destination = Offset.zero & metrics.canvasSize;

    // Legacy room_shell assets were already rendered in the final 2.5D camera.
    // New assets use room_surface_atlas instead so visual floor edges are owned
    // by the same programmatic geometry as collision.
    canvas.drawImageRect(
      floorImage,
      Rect.fromLTWH(0, 0, sourceWidth, sourceHeight),
      destination,
      Paint()..filterQuality = FilterQuality.high,
    );

    // The collision/debug floor is still the programmatic 32x32 diamond.
    // Show its boundary only in debug mode so the room-shell art stays clean.
    if (showFootprints) {
      canvas.drawPath(
        ground,
        Paint()
          ..color = const Color(0xAAFFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }
  }

  void _drawGround(Canvas canvas) {
    final ground = _groundPath();
    if (floorImage == null) {
      canvas.drawPath(ground, Paint()..color = const Color(0xFF4A4740));
    } else {
      final sourceWidth = (floorImage.width as int).toDouble();
      final sourceHeight = (floorImage.height as int).toDouble();
      final top = metrics.project(0, 0);
      final xEnd = metrics.project(gridWidth.toDouble(), 0);
      final yEnd = metrics.project(0, gridHeight.toDouble());
      final a = (xEnd.dx - top.dx) / sourceWidth;
      final b = (xEnd.dy - top.dx) / sourceWidth;
      final c = (yEnd.dx - top.dx) / sourceHeight;
      final d = (yEnd.dy - top.dy) / sourceHeight;
      final matrix = Float64List.fromList(<double>[
        a, b, 0, 0,
        c, d, 0, 0,
        0, 0, 1, 0,
        top.dx, top.dy, 0, 1,
      ]);
      canvas.save();
      canvas.clipPath(ground);
      canvas.transform(matrix);
      canvas.drawImageRect(
        floorImage,
        Rect.fromLTWH(0, 0, sourceWidth, sourceHeight),
        Rect.fromLTWH(0, 0, sourceWidth, sourceHeight),
        Paint()..filterQuality = FilterQuality.high,
      );
      canvas.restore();
    }
    canvas.drawPath(
      ground,
      Paint()
        ..color = const Color(0xAAFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  void _drawFootprints(Canvas canvas) {
    for (final object in objects) {
      if (_sceneString(object['movement']).toLowerCase() == 'decor') continue;
      final x = _sceneNum(object['x']);
      final y = _sceneNum(object['y']);
      final width = math.max(1.0, _sceneNum(object['width'], 1));
      final height = math.max(1.0, _sceneNum(object['height'], 1));
      final movement = _sceneString(object['movement'], 'blocked');
      final topLeft = metrics.project(x, y);
      final topRight = metrics.project(x + width, y);
      final bottomRight = metrics.project(x + width, y + height);
      final bottomLeft = metrics.project(x, y + height);
      final path = Path()
        ..moveTo(topLeft.dx, topLeft.dy)
        ..lineTo(topRight.dx, topRight.dy)
        ..lineTo(bottomRight.dx, bottomRight.dy)
        ..lineTo(bottomLeft.dx, bottomLeft.dy)
        ..close();
      final color = movement == 'walkable'
          ? const Color(0x4439C779)
          : movement == 'conditional'
              ? const Color(0x44A474D8)
              : const Color(0x44FF665F);
      canvas.drawPath(path, Paint()..color = color);
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withOpacity(.95)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3,
      );
    }

    final p = metrics.project(player.dx, player.dy, .02);
    canvas.drawCircle(
      p,
      metrics.tileWidth * .18,
      Paint()
        ..color = const Color(0xAA66FFAA)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
  }

  void _drawDepthSortedEntities(Canvas canvas) {
    final entries = <Map<String, dynamic>>[];
    for (final object in objects) {
      final x = _sceneNum(object['x']);
      final y = _sceneNum(object['y']);
      final width = math.max(1.0, _sceneNum(object['width'], 1));
      final height = math.max(1.0, _sceneNum(object['height'], 1));
      final isBuilding = _sceneString(object['category']).toLowerCase() == 'building';
      if (isBuilding && stripImage != null) {
        // In strip mode, buildings are rendered once as a continuous keyed band.
        // Keep their footprints interactive, but do not draw duplicate per-object sprites.
        continue;
      }
      final stage = _sceneMap(floorSpec['stage']);
      final buildingBaseline = metrics.canvasSize.height *
          _sceneNum(stage['building_baseline_ratio'], .665).clamp(.50, .82).toDouble();
      entries.add(<String, dynamic>{
        'kind': 'object',
        'object': object,
        // Runtime buildings are a rear visual layer. The logical interaction box may
        // extend above y=0, but depth is pinned to the seam so the player stays in front.
        'depth': isBuilding
            ? buildingBaseline - 1
            : metrics.project(x + width / 2, y + height / 2).dy,
      });
    }
    for (final ground in groundItems) {
      entries.add({'kind':'ground_item','ground':ground,
        'depth':metrics.project(doubleValue(ground['x'])*gridWidth,doubleValue(ground['y'])*gridHeight).dy});
    }
    entries.add(<String, dynamic>{
      'kind': 'player',
      'depth': metrics.project(player.dx, player.dy).dy,
    });
    for (final npc in npcs) {
      entries.add(<String, dynamic>{
        'kind': 'npc',
        'npc': npc,
        'depth': metrics.project(npc.position.dx, npc.position.dy).dy,
      });
    }
    for (final entry in novelSceneDepthOrder(entries)) {
      if (entry['kind'] == 'player') {
        if (!threeBackground || (playerPose != 'stand' && !nativeNpcIds.contains('@player'))) _drawPlayer(canvas);
      } else if (entry['kind'] == 'npc') {
        final npc = entry['npc'] as _SceneNpc;
        _drawNpc(canvas, npc);
      } else if (entry['kind'] == 'ground_item') {
        _drawGroundItem(canvas, _sceneMap(entry['ground']));
      } else {
        _drawObject(canvas, _sceneMap(entry['object']));
      }
    }
  }

  void _drawGroundItem(Canvas canvas, JsonMap ground) {
    final item=NovelInventoryItem.fromJson(asJsonMap(ground['item']));
    final rect = _groundItemRect(metrics,ground);
    final foot = rect.bottomCenter;
    final width = rect.width;
    canvas.drawOval(Rect.fromCenter(center:foot,width:width*.7,height:4),
      Paint()..color=const Color(0x55000000)..maskFilter=const MaskFilter.blur(BlurStyle.normal,2));
    final source=item.visualAsset;
    final image=groundItemImages[source];
    if (image!=null) {
      paintImage(canvas:canvas,rect:rect,image:image,fit:BoxFit.contain,filterQuality:FilterQuality.medium);
    } else {
      final kind=item.itemType;
      final icon=switch(kind) {
        'score' || 'currency' => Icons.star_outline_rounded,
        'gift' => Icons.card_giftcard_rounded,
        'weapon' => Icons.gavel_outlined,
        'armor' => Icons.shield_outlined,
        'accessory' => Icons.diamond_outlined,
        'lucky_card' => Icons.style_outlined,
        'skill_book' => Icons.menu_book_outlined,
        'blind_box' => Icons.inventory_2_outlined,
        'cat_eye_stone' => Icons.visibility_outlined,
        'enhance_stone' => Icons.diamond_outlined,
        _ => null,
      };
      final glyph=icon==null ? '?' : String.fromCharCode(icon.codePoint);
      final base=TextStyle(fontSize:width,fontWeight:icon==null ? FontWeight.w800 : FontWeight.normal,
        fontFamily:icon?.fontFamily,package:icon?.fontPackage,height:1);
      final border=TextPainter(text:TextSpan(text:glyph,style:base.copyWith(
        foreground:Paint()..style=PaintingStyle.stroke..strokeWidth=1.8..color=Colors.white)),textDirection:TextDirection.ltr)..layout();
      final position=rect.center-Offset(border.width/2,border.height/2);
      if (icon==null) border.paint(canvas,position);
      final fill=TextPainter(text:TextSpan(text:glyph,style:base.copyWith(color:icon==null ? const Color(0xFF69A986) : const Color(0xFFE7E4DD))),
        textDirection:TextDirection.ltr)..layout();
      fill.paint(canvas,rect.center-Offset(fill.width/2,fill.height/2));
    }
    final label=TextPainter(text:TextSpan(text:item.groundLabel,
      style:const TextStyle(color:Colors.white,fontSize:12,fontWeight:FontWeight.w600,
        shadows:[Shadow(color:Colors.black87,blurRadius:3,offset:Offset(0,1))])),
      maxLines:1,ellipsis:'…',textDirection:TextDirection.ltr)..layout(maxWidth:90);
    label.paint(canvas,Offset(foot.dx-label.width/2,foot.dy+4));
  }

  void _drawObject(Canvas canvas, JsonMap object) {
    final category = _sceneString(object['category']).toLowerCase();
    final isBuilding = category == 'building';
    if (isBuilding && stripImage != null) return;

    final index = _sceneInt(object['sprite_index'], -1);
    if (index < 0 || index >= spriteRects.length) return;

    dynamic image;
    if (index < spriteImages.length && spriteImages[index] != null) {
      image = spriteImages[index];
    } else if (atlasImage != null) {
      image = atlasImage;
    } else {
      return;
    }

    final source = spriteRects[index];
    if (source.width <= 0 || source.height <= 0) return;

    final x = _sceneNum(object['x']);
    final y = _sceneNum(object['y']);
    final width = math.max(1.0, _sceneNum(object['width'], 1));
    final height = math.max(1.0, _sceneNum(object['height'], 1));
    final stage = _sceneMap(floorSpec['stage']);
    final buildingBaseline = metrics.canvasSize.height *
        _sceneNum(stage['building_baseline_ratio'], .665).clamp(.50, .82).toDouble();
    // Buildings are independent sprites. Their base is pinned slightly BELOW the
    // backdrop/ground seam so they visually sit on the floor without consuming the
    // whole playable area. Their logical box is interaction-only and non-blocking.
    final contact = isBuilding
        ? Offset(metrics.project(x + width / 2, 0).dx, buildingBaseline)
        : metrics.project(x + width / 2, y + height / 2, .02);

    // Visual world scale is independent from collision footprint. A 3x3 atlas
    // generator tends to fill every cell, so cropped pixel bounds are not a
    // reliable measure of real-world size. New packages provide a deterministic
    // visual width from Python; old packages fall back to footprint-derived size.
    final fallbackWidthTiles = isBuilding
        ? width * 1.12
        : ((width + height) * .46).clamp(.80, 5.20).toDouble();
    final visualWidthTiles = _sceneNum(
      object['visual_width_tiles'],
      fallbackWidthTiles,
    ).clamp(.42, isBuilding ? 5.60 : 3.60).toDouble();
    final visualMaxHeightTiles = _sceneNum(
      object['visual_max_height_tiles'],
      isBuilding ? 8.80 : 6.20,
    ).clamp(1.20, isBuilding ? 9.60 : 7.00).toDouble();

    var drawWidth = visualWidthTiles * metrics.tileWidth;
    var drawHeight = drawWidth * source.height / source.width;

    // Tall/narrow Krea crops (umbrella stands, sign poles, IV stands, etc.) can
    // still become visually gigantic. Cap their screen height while preserving
    // aspect ratio, without touching collision or interaction geometry.
    final maxDrawHeight = visualMaxHeightTiles * metrics.tileWidth;
    if (drawHeight > maxDrawHeight && drawHeight > 0) {
      final shrink = maxDrawHeight / drawHeight;
      drawWidth *= shrink;
      drawHeight = maxDrawHeight;
    }

    final destination = Rect.fromLTWH(
      contact.dx - drawWidth * .5,
      contact.dy - drawHeight * (isBuilding ? .98 : .90),
      drawWidth,
      drawHeight,
    );

    // Buildings already form the rear boundary; avoid a floating oval shadow under
    // every facade. Loose objects keep the soft contact shadow.
    final shadowWidth = (drawWidth * .56)
        .clamp(metrics.tileWidth * 1.2, metrics.tileWidth * 6.4)
        .toDouble();
    final shadowHeight = (metrics.tileHeight * (.42 + (width + height) * .025))
        .clamp(metrics.tileHeight * .42, metrics.tileHeight * 1.25)
        .toDouble();
    final shadowRect = Rect.fromCenter(
      center: Offset(contact.dx, contact.dy + metrics.tileHeight * .06),
      width: shadowWidth,
      height: shadowHeight,
    );
    if (!isBuilding) {
      canvas.drawOval(
        shadowRect,
        Paint()
          ..color = const Color(0x46000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0),
      );
    }

    canvas.drawImageRect(image, source, destination,
        Paint()..filterQuality = FilterQuality.high);
  }

  void _drawDustParticles(Canvas canvas) {
    if (dustParticles.isEmpty) return;
    final now = DateTime.now();

    for (final dust in dustParticles) {
      final t = dust.progress(now);
      if (t >= 1.0) continue;

      final ageSec = now.difference(dust.createdAt).inMicroseconds / 1000000.0;
      final currentPos = dust.position + dust.velocity * ageSec;
      
      final currentRadius = dust.radius * (1.0 + t * 0.7);
      final alpha = ((1.0 - t) * 0.45).clamp(0.0, 1.0);

      final paint = Paint()
        ..color = Color.fromRGBO(230, 225, 215, alpha)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6);

      canvas.drawCircle(currentPos, currentRadius, paint);
    }
  }

  void _restBreath(Canvas canvas, Offset foot, String pose, double phase) {
    if (reduceMotion) return;
    final wave = (1 - math.cos(phase)) * .5;
    canvas.translate(foot.dx, foot.dy);
    canvas.scale(1.0, 1.0 + wave * (pose == 'sleep' ? .022 : .032));
    canvas.translate(-foot.dx, -foot.dy);
  }

  // Use the existing portrait until a dedicated pose is available.
  void _paintRestingPortrait(Canvas canvas, dynamic image, Offset ground,
      String pose, String direction, double phase, {bool maskOnly = false}) {
    final size = Size(image.width.toDouble(), image.height.toDouble());
    final body = novelSceneStandingSize(canvasSize: metrics.canvasSize,
        imageSize: size, groundWidth: metrics.groundWidth, sideScroll: metrics.sideScroll,
        stage: _sceneMap(floorSpec['stage']));
    final sleeping = pose == 'sleep';
    final extent = sleeping ? Size(body.height, body.width * .78)
        : Size(body.width, body.height * .65);
    final bounds = Rect.fromLTWH(ground.dx - extent.width / 2,
        ground.dy - extent.height, extent.width, extent.height);
    if (!maskOnly) paintNovelSceneGroundShadow(canvas, ground, extent);
    canvas.save();
    _restBreath(canvas, ground, pose, phase);
    canvas.saveLayer(bounds.inflate(2), _characterAmbientPaint());
    canvas.translate(bounds.center.dx, bounds.center.dy);
    if (direction == 'W') canvas.scale(-1, 1);
    if (sleeping) canvas.rotate(-math.pi / 2);
    final rect = Rect.fromCenter(center: Offset.zero,
        width: sleeping ? extent.height : extent.width,
        height: sleeping ? extent.width : extent.height);
    canvas.drawImageRect(image, Rect.fromLTWH(0, 0, size.width,
        size.height * (sleeping ? 1 : .65)), rect, Paint()..filterQuality = FilterQuality.none);
    if (!sleeping) {
      canvas.drawRect(rect, Paint()..blendMode = BlendMode.dstIn..shader = const LinearGradient(
          begin: Alignment.topCenter, end: Alignment.bottomCenter,
          colors: [Colors.white, Colors.transparent], stops: [.86, 1]).createShader(rect));
    }
    canvas.restore();
    canvas.restore();
  }

  void _drawRestSprite(Canvas canvas, ui.Image standing, ui.Image sprite,
      Offset position, String pose, String direction, double phase, {bool maskOnly = false}) {
    final foot = metrics.project(position.dx, position.dy, .03);
    final size = Size(standing.width.toDouble(), standing.height.toDouble());
    final body = novelSceneStandingSize(canvasSize: metrics.canvasSize,
        imageSize: size, groundWidth: metrics.groundWidth, sideScroll: metrics.sideScroll,
        stage: _sceneMap(floorSpec['stage']));
    final rect = novelScenePoseRect(ground: foot, standingSize: size,
        spriteSize: Size(sprite.width.toDouble(), sprite.height.toDouble()),
        standingDrawWidth: body.width, pose: pose);
    if (!maskOnly) paintNovelSceneGroundShadow(canvas, foot, rect.size);
    canvas.save();
    _restBreath(canvas, foot, pose, phase);
    if (direction == 'W') {
      canvas.translate(foot.dx * 2, 0);
      canvas.scale(-1, 1);
    }
    _paintLitPortrait(canvas, sprite, rect);
    canvas.restore();
  }

  void _paintLitPortrait(Canvas canvas, ui.Image image, Rect destination,
      {double phase = 0, double strength = 0}) {
    canvas.saveLayer(destination.inflate(3), _characterAmbientPaint());
    paintNovelSceneCharacter(canvas, image, destination, phase: phase, strength: strength);
    canvas.drawRect(destination, Paint()
      ..blendMode = BlendMode.srcATop
      ..shader = ui.Gradient.linear(destination.topCenter, destination.bottomCenter,
        const [Color(0x001E241D), Color(0x001E241D), Color(0x201E241D)], [0, .86, 1]));
    canvas.restore();
  }

  void _drawPlayer(Canvas canvas) {
    void draw(String pose,dynamic sprite,double opacity) {
      if (opacity <= 0) return;
      if (opacity < 1) { canvas.saveLayer(null,Paint()..color=Colors.white.withOpacity(opacity)); } else { canvas.save(); }
      if (pose != 'stand' && sprite != null && playerImage != null) {
        _drawRestSprite(canvas, playerImage, sprite, player, pose, facing, idlePhase);
      } else if (pose != 'stand' && playerImage != null) {
        _paintRestingPortrait(canvas, playerImage, metrics.project(player.dx, player.dy, .03), pose, facing, idlePhase);
      } else {
        _drawCharacter(canvas,player:player,facing:facing,walkPhase:walkPhase,
          walkStrength:walkStrength,idlePhase:idlePhase);
      }
      canvas.restore();
    }
    final t = playerPoseMix.clamp(0.0,1.0).toDouble();
    final eased = t*t*(3-2*t);
    if (eased < 1) draw(previousPlayerPose,previousPlayerPoseImage,1-eased);
    draw(playerPose,playerPoseImage,eased);
  }

  /// NPC 先完全复用主角的立绘与走路/待机动画，只是换了位置与状态。
  Paint _characterAmbientPaint() {
    // Very subtle ground bounce; existing nightMix layer supplies night exposure.
    final tint = Color.lerp(novelSceneAmbientTint(floorImage), const Color(0xFFF1F4F9), nightMix * .25)!;
    // Apply gentle contrast in the existing layer, retaining the ambient tint and alpha.
    return Paint()..colorFilter = ColorFilter.matrix(<double>[
      tint.r * 1.07, 0, 0, 0, -8,
      0, tint.g * 1.07, 0, 0, -8,
      0, 0, tint.b * 1.07, 0, -8,
      0, 0, 0, 1, 0,
    ]);
  }

  void _drawNpc(Canvas canvas, _SceneNpc npc, {bool maskOnly = false}) {
    if(nativeNpcIds.contains(npc.id)){
      if(npc.fixed)_drawNpcLabel(canvas,npc);
      return;
    }
    if (npc.departureOpacity < 1) canvas.saveLayer(null, Paint()..color = Colors.white.withOpacity(npc.departureOpacity));
    void draw(String pose, dynamic sprite, double opacity) {
      if (opacity <= 0) return;
      if (opacity < 1) canvas.saveLayer(null, Paint()..color = Colors.white.withOpacity(opacity));
      if (pose != 'stand' && sprite != null && npc.image != null) {
        _drawRestSprite(canvas, npc.image, sprite, npc.position, pose,
            npc.facing, npc.idlePhase, maskOnly: maskOnly);
      } else if (pose != 'stand' && npc.image != null && !npc.isAvatar) {
        _paintRestingPortrait(canvas, npc.image,
            metrics.project(npc.position.dx, npc.position.dy, .03), pose, npc.facing, npc.idlePhase, maskOnly: maskOnly);
      } else {
        _drawCharacter(
      canvas,
      player: npc.position,
      facing: npc.facing,
      walkPhase: npc.walkPhase,
      walkStrength: npc.walkStrength,
      idlePhase: npc.idlePhase,
      maskOnly: maskOnly,
      characterImage: npc.image,
      characterIsAvatar: npc.isAvatar,
      useCharacterImage: npc.actor != null,
        );
      }
      if (opacity < 1) canvas.restore();
    }
    final highlight = !maskOnly && npc.isSpeaking;
    if (highlight) {
      final foot = metrics.project(npc.position.dx, npc.position.dy, .03);
      final extent = math.max(80.0, foot.dy - _npcHeadY(npc));
      canvas.saveLayer(Rect.fromCenter(center: foot - Offset(0, extent * .5),
          width: extent * 3, height: extent * 2), Paint()..colorFilter = const ColorFilter.matrix([
        1.045,0,0,0,4, 0,1.04,0,0,3, 0,0,1.025,0,2, 0,0,0,1,0,
      ]));
    }
    final t = npc.poseTransition;
    if (t < 1) draw(npc.previousPose, npc.previousPoseImage, 1 - t);
    draw(npc.pose, npc.poseImage, t);
    if (highlight) canvas.restore();
    if (!maskOnly && npc.fixed) _drawNpcLabel(canvas, npc);
    if (npc.departureOpacity < 1) canvas.restore();
  }

  /// 商人头顶的名牌（路人不显示，避免画面杂乱）。
  double _npcHeadY(_SceneNpc npc) {
    final playerImage = npc.actor == null ? this.playerImage : npc.image;
    final isFallbackPlayer = npc.actor == null ? this.isFallbackPlayer : npc.isAvatar;
    final p = metrics.project(npc.position.dx, npc.position.dy, .03);
    double headY;
    if (playerImage == null) {
      headY = p.dy - 60;
    } else if (isFallbackPlayer) {
      headY = p.dy - metrics.tileWidth * .9 - 6;
    } else {
      final sw = (playerImage.width as int).toDouble();
      final sh = (playerImage.height as int).toDouble();
      final drawWidth = novelSceneStandingSize(canvasSize: metrics.canvasSize,
          imageSize: Size(sw, sh), groundWidth: metrics.groundWidth,
          sideScroll: metrics.sideScroll, stage: _sceneMap(floorSpec['stage'])).width;
      headY = p.dy - drawWidth * sh / sw * novelSceneCharacterFootAnchor(playerImage);
      if (npc.pose == 'sleep' && npc.poseImage == null) headY = p.dy - drawWidth * .78;
      if (npc.pose == 'crouch' && npc.poseImage == null) headY = p.dy - drawWidth * sh / sw * .65;
      if (npc.pose != 'stand' && npc.poseImage != null) {
        headY = novelScenePoseRect(ground: p, standingSize: Size(sw, sh),
            spriteSize: Size(npc.poseImage.width.toDouble(), npc.poseImage.height.toDouble()),
            standingDrawWidth: drawWidth, pose: npc.pose).top;
      }
    }
    return headY;
  }

  /// 白色气泡 + 向下的小尾巴，画在所有实体之上，避免被建筑/物件遮住。
  void _drawNpcBubbles(Canvas canvas) {
    final dialogue = novelSceneConversation.value;
    final live = novelSceneConversationActive(dialogue,DateTime.now().millisecondsSinceEpoch,
        sceneId:sceneId);
    final playerBubble = _SceneNpc(id: 'player-dialogue', name: '', fixed: false, position: player)
      ..line = live ? dialogue['player_text'] as String? : null
      ..lineAge = 1 ..lineLeft = 2 ..image = playerImage;
    // The native renderer already draws these portraits. Add only the active
    // dialogue anchor, using the same page clock as ordinary scene speakers.
    final staffBubbles = <_SceneNpc>[];
    if (live) {
      for (final post in storefrontActors) {
        final id = _sceneString(post['id']);
        final reply = asJsonList(dialogue['replies']).map(_sceneMap)
            .where((r) => _sceneString(r['id']) == id).firstOrNull;
        if (reply == null) continue;
        staffBubbles.add(_SceneNpc(id: id, name: _sceneString(reply['name']), fixed: false,
            position: Offset(_sceneNum(post['x']) * gridWidth, _sceneNum(post['y']) * gridHeight)));
      }
    }
    for (final npc in [...npcs, ...staffBubbles, playerBubble]) {
      final mine = npc.id == 'player-dialogue';
      final isDialogue = mine ||
        (live && asJsonList(dialogue['replies']).any((r) => '${r['id']}' == npc.id));
      if (!isDialogue && live) continue;
      final playback=isDialogue ? novelSceneBubblePlayback(dialogue,npc.id,
          DateTime.now().millisecondsSinceEpoch) : null;
      if(isDialogue && playback==null) continue;
      final private = playback?.isPrivate ?? false;
      final elapsedMs=(npc.lineAge*1000).floor();
      final pages=novelSceneBubblePages(npc.line ?? '',private:private);
      final page=elapsedMs~/novelSceneBubblePageMilliseconds;
      if(!isDialogue && (page<0 || page>=pages.length))continue;
      final text=playback?.text ?? pages[page];
      if(text.trim().isEmpty)continue;
      final pageAge=playback?.age ?? (elapsedMs%novelSceneBubblePageMilliseconds)/1000.0;
      final p = metrics.project(npc.position.dx, npc.position.dy, .03);
      // The active bubble replaces the standing nameplate.
      final head = staffBubbles.contains(npc)
          ? p.dy - metrics.canvasSize.height * _sceneNum(_sceneMap(floorSpec['stage'])['tile_portrait_height'], .2)
          : _npcHeadY(npc);
      // Convert readable screen pixels back to the scaled scene canvas.
      final zoom = metrics.three?.zoom ?? 1.0;
      final bubbleScale = (1.2 + .12 * (zoom - 1)).clamp(1.16, 1.32) / metrics.cameraScale;
      final view = metrics.viewportRect ?? (Offset.zero & metrics.canvasSize);
      if (p.dx < view.left || p.dx > view.right) continue;
      paintBubble(canvas, view, p, head, bubbleScale, text, mine, private, pageAge,
          label: playback?.label({for (final n in [...npcs, ...staffBubbles]) n.id: n.name}) ?? '',
          typingAge: playback?.typingAge);
    }
  }

  static void paintBubble(Canvas canvas, Rect view, Offset p, double head, double bubbleScale,
      String text, bool mine, bool private, double pageAge,
      {required String label, double? typingAge}) {
      final fadeIn = (pageAge / .18).clamp(0.0, 1.0).toDouble();
      final durationMs = mine ? novelScenePlayerBubbleMilliseconds : novelSceneBubblePageMilliseconds;
      final fadeOut = ((durationMs/1000.0 - pageAge) / .20).clamp(0.0, 1.0).toDouble();
      final alpha = math.min(fadeIn, fadeOut);
      if (alpha <= 0) return;

      final tailTipY = head - 8.0 -
          (1.0 - fadeIn) * 6.0;

      final textWidth = (private ? 168.0 : 136.0) * bubbleScale;
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: private && !mine ? Color.fromRGBO(255, 255, 255, alpha) : Color.fromRGBO(34, 38, 43, alpha),
            fontSize: (private ? 13 : 12) * bubbleScale,
            height: 1.3,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 3,
      )..layout(maxWidth: textWidth);

      final padX = 10.0 * bubbleScale;
      final padY = 7.0 * bubbleScale;
      final tail = 7.0 * bubbleScale;
      final header = TextPainter(
        text: TextSpan(text: label, style: TextStyle(
          color: (private && !mine ? const Color(0xffa5e5d7) : const Color(0xff28665d)).withValues(alpha: alpha),
          fontSize: 10.5 * bubbleScale, fontWeight: FontWeight.w700,
        )),
        textDirection: TextDirection.ltr, maxLines: 1, ellipsis: '…',
      )..layout(maxWidth: textWidth);
      final headerHeight = label.isEmpty ? 0.0 : header.height + 3 * bubbleScale;
      final bw = math.max(tp.width, header.width) + padX * 2;
      final bh = tp.height + padY * 2 + headerHeight;
      final inset = 4 * bubbleScale;
      final bubbleLeft = (p.dx - (mine ? 16 * bubbleScale : bw / 2))
          .clamp(view.left + inset, math.max(view.left + inset, view.right - bw - inset)).toDouble();
      final body = RRect.fromRectAndRadius(
        Rect.fromLTWH(bubbleLeft, math.max(view.top + inset, tailTipY - tail - bh), bw, bh),
        Radius.circular(10 * bubbleScale),
      );
      final anchor = p.dx.clamp(body.left + padX, body.right - padX);
      final tailPath = Path()
        ..moveTo(anchor - 5 * bubbleScale, body.bottom - .5)
        ..lineTo(p.dx, tailTipY)
        ..lineTo(anchor + 5 * bubbleScale, body.bottom - .5)
        ..close();

      final shadow = Paint()
        ..color = Color.fromRGBO(0, 0, 0, .22 * alpha)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.0);
      canvas.drawRRect(body.shift(const Offset(0, 1.5)), shadow);
      final fill = Paint()..color = private && !mine
          ? Color.fromRGBO(22, 22, 24, .98 * alpha)
          : Color.fromRGBO(255, 255, 255, .97 * alpha);
      canvas.drawRRect(body, fill);
      if (tailTipY > body.bottom) canvas.drawPath(tailPath, fill);
      {
        final visible = novelSceneTypewriterText(text, typingAge ?? pageAge, player: mine);
        final originalStyle=(tp.text as TextSpan).style;
        tp.text=TextSpan(style:originalStyle,children:[
          TextSpan(text:visible),
          TextSpan(text:text.substring(visible.length),style:const TextStyle(color:Colors.transparent)),
        ]);
        tp.layout(maxWidth:textWidth);
      }
      final origin = Offset(body.left + padX, body.top + padY);
      header.paint(canvas, origin);
      header.dispose();
      tp.paint(canvas, origin + Offset(0, headerHeight));
      tp.dispose();
  }

  void _drawNpcLabel(Canvas canvas, _SceneNpc npc) {
    final dialogue = novelSceneConversation.value;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (npc.lineLeft > 0 ||
        (dialogue['scene_id'] == sceneId &&
            novelSceneBubblePlayback(dialogue, npc.id, now) != null)) return;
    final p = metrics.project(npc.position.dx, npc.position.dy, .03);
    final headY = _npcHeadY(npc);

    // 只有名字：无边框、无底色，靠描边阴影保证在任何背景上都看得清。
    final tp = TextPainter(
      text: TextSpan(
        text: npc.name,
        style: const TextStyle(
          color: Color(0xFFF6F1E4),
          fontSize: 15,
          fontWeight: FontWeight.w700,
          letterSpacing: .8,
          shadows: <Shadow>[
            Shadow(color: Color(0xCC000000), blurRadius: 3, offset: Offset(0, 1)),
            Shadow(color: Color(0x99000000), blurRadius: 6),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(p.dx - tp.width / 2, headY - 6 - tp.height));
    tp.dispose();
  }

  // 参数名故意与同名字段一致（会遮蔽字段），这样下面整段主角绘制代码
  // 不用改，就能同时给主角和 NPC 复用。
  void _drawCharacter(
    Canvas canvas, {
    required Offset player,
    required String facing,
    required double walkPhase,
    required double walkStrength,
    required double idlePhase,
    dynamic characterImage,
    bool characterIsAvatar = false,
    bool maskOnly = false,
    bool useCharacterImage = false,
  }) {
    final playerImage = useCharacterImage ? characterImage : this.playerImage;
    final isFallbackPlayer = useCharacterImage ? characterIsAvatar : this.isFallbackPlayer;
    final p = metrics.project(player.dx, player.dy, .03);
    
    final cycle = math.sin(walkPhase);
    final isMoving = walkStrength > .01;
    final idleWave = isMoving || reduceMotion ? 0.0 : (1.0 - math.cos(idlePhase)) * .5;
    final bodySize = playerImage != null && !isFallbackPlayer
        ? novelSceneStandingSize(canvasSize: metrics.canvasSize,
            imageSize: Size(playerImage.width.toDouble(), playerImage.height.toDouble()),
            groundWidth: metrics.groundWidth, sideScroll: metrics.sideScroll,
            stage: _sceneMap(floorSpec['stage']))
        : const Size(56, 112);
    final bob = isMoving ? -math.pow(cycle.abs(), 1.55).toDouble() * 2.2 * walkStrength : 0.0;
    final idleUpperLift = idleWave * .4;
    if (!maskOnly) paintNovelSceneGroundShadow(canvas, p, bodySize, lift: isMoving ? cycle.abs() : 0);

    if (playerImage != null) {
      final sourceWidth = (playerImage.width as int).toDouble();
      final sourceHeight = (playerImage.height as int).toDouble();
      final faceSign = facing == 'W' ? -1.0 : 1.0;

      canvas.save();
      canvas.translate(p.dx, p.dy + bob); 

      if (isMoving) {
        canvas.rotate(.008 * walkStrength * faceSign);
      }

      canvas.scale(faceSign, 1.0 + (isMoving ? bob * .012 : 0));

      if (isFallbackPlayer) {
        final radius = metrics.tileWidth * 0.45; 
        final avatarCenter = Offset(
          0,
          -radius - 6 - idleUpperLift * .55,
        );
        
        canvas.save();
        canvas.clipPath(Path()..addOval(Rect.fromCircle(center: avatarCenter, radius: radius)));
        
        final scale = (radius * 2) / math.min(sourceWidth, sourceHeight);
        canvas.drawImageRect(
          playerImage,
          Rect.fromLTWH(0, 0, sourceWidth, sourceHeight),
          Rect.fromLTWH(
            avatarCenter.dx - sourceWidth * scale / 2, 
            avatarCenter.dy - sourceHeight * scale / 2, 
            sourceWidth * scale, 
            sourceHeight * scale
          ),
          Paint()..filterQuality = FilterQuality.high,
        );
        canvas.restore();
        
        canvas.drawCircle(
          avatarCenter,
          radius,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
      } else {
        final standingSize = novelSceneStandingSize(canvasSize: metrics.canvasSize,
            imageSize: Size(sourceWidth, sourceHeight), groundWidth: metrics.groundWidth,
            sideScroll: metrics.sideScroll, stage: _sceneMap(floorSpec['stage']));
        final drawWidth = standingSize.width;
        final drawHeight = standingSize.height;
        final breathingHeight = drawHeight * (1 + idleWave * .028);
        final destination = Rect.fromLTWH(-drawWidth / 2, -breathingHeight * novelSceneCharacterFootAnchor(playerImage),
            drawWidth, breathingHeight);
        _paintLitPortrait(canvas, playerImage, destination,
            phase: walkPhase, strength: isMoving ? walkStrength : 0);

      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _SceneAssetPainter oldDelegate) {
    if (oldDelegate.sceneId != sceneId) return true;
    // dustParticles is the same mutable list instance across frames (the
    // state field is mutated in place, never reassigned), so it can't be
    // compared by value here. While it's non-empty the particles are still
    // animating against wall-clock time in _drawDustParticles, so keep
    // repainting; once it's empty there is nothing left to animate.
    if (dustParticles.isNotEmpty || oldDelegate.dustParticles.isNotEmpty) {
      return true;
    }
    // NPC 列表同样是原地修改的，存在时每次 setState 都要重绘。
    if (storefrontActors.isNotEmpty || oldDelegate.storefrontActors.isNotEmpty) return true;
    if (npcs.isNotEmpty || oldDelegate.npcs.isNotEmpty) return true;
    if (groundItems.isNotEmpty || oldDelegate.groundItems.isNotEmpty) return true;
    return !setEquals(oldDelegate.nativeNpcIds, nativeNpcIds) || oldDelegate.voicePhase!=voicePhase || oldDelegate.hearingOutline!=hearingOutline || oldDelegate.threeBackground!=threeBackground || oldDelegate.metrics.three!=metrics.three || oldDelegate.metrics.surface!=metrics.surface || oldDelegate.playerPoseMix != playerPoseMix ||
        oldDelegate.previousPlayerPose != previousPlayerPose ||
        !identical(oldDelegate.previousPlayerPoseImage,previousPlayerPoseImage) ||
        oldDelegate.playerPose != playerPose ||
        !identical(oldDelegate.playerPoseImage,playerPoseImage) ||
        oldDelegate.storyEffects != storyEffects ||
        oldDelegate.waterSeconds != waterSeconds ||
        !identical(oldDelegate.waterEffect, waterEffect) ||
        oldDelegate.nightMix != nightMix ||
        !identical(oldDelegate.nightFloorImage, nightFloorImage) ||
        oldDelegate.player != player ||
        oldDelegate.facing != facing ||
        oldDelegate.walkPhase != walkPhase ||
        oldDelegate.walkStrength != walkStrength ||
        oldDelegate.idlePhase != idlePhase ||
        oldDelegate.reduceMotion != reduceMotion ||
        oldDelegate.showFootprints != showFootprints ||
        !identical(oldDelegate.objects, objects) ||
        !identical(oldDelegate.floorImage, floorImage) ||
        !identical(oldDelegate.atlasImage, atlasImage) ||
        !identical(oldDelegate.stripImage, stripImage) ||
        !identical(oldDelegate.playerImage, playerImage) ||
        !identical(oldDelegate.spriteImages, spriteImages);
  }
}

bool _canStandInScene(
  Offset point,
  int gridWidth,
  int gridHeight,
  List<JsonMap> objects,
  double radius,
) {
  if (point.dx - radius < 0 ||
      point.dy - radius < 0 ||
      point.dx + radius > gridWidth ||
      point.dy + radius > gridHeight) {
    return false;
  }

  // Buildings are interaction zones only in strip mode; they never block
  // movement. Explicit walkable overlays also do not block the player/loot.
  for (final object in objects) {
    if (_sceneString(object['category']).toLowerCase() == 'building') continue;
    if (_sceneString(object['movement']).toLowerCase() != 'walkable') continue;
    final x = _sceneNum(object['x']);
    final y = _sceneNum(object['y']);
    final width = math.max(1.0, _sceneNum(object['width'], 1));
    final height = math.max(1.0, _sceneNum(object['height'], 1));
    if (point.dx - radius >= x &&
        point.dx + radius <= x + width &&
        point.dy - radius >= y &&
        point.dy + radius <= y + height) {
      return true;
    }
  }

  for (final object in objects) {
    if (_sceneString(object['category']).toLowerCase() == 'building') continue;
    final movement = _sceneString(object['movement'], 'blocked').toLowerCase();
    if (movement == 'walkable') continue;
    if (movement != 'blocked' && movement != 'conditional') continue;
    final x = _sceneNum(object['x']);
    final y = _sceneNum(object['y']);
    final width = math.max(1.0, _sceneNum(object['width'], 1));
    final height = math.max(1.0, _sceneNum(object['height'], 1));
    final closestX = point.dx.clamp(x, x + width).toDouble();
    final closestY = point.dy.clamp(y, y + height).toDouble();
    final dx = point.dx - closestX;
    final dy = point.dy - closestY;
    if (dx * dx + dy * dy < radius * radius) return false;
  }
  return true;
}

Offset _nearestSceneWalkable(
  Offset point,
  int gridWidth,
  int gridHeight,
  List<JsonMap> objects,
  double radius,
) {
  if (_canStandInScene(point, gridWidth, gridHeight, objects, radius)) {
    return point;
  }
  for (var distance = 1;
      distance <= math.max(gridWidth, gridHeight);
      distance++) {
    for (var dy = -distance; dy <= distance; dy++) {
      for (var dx = -distance; dx <= distance; dx++) {
        if (dx.abs() != distance && dy.abs() != distance) continue;
        final candidate = Offset(
          point.dx.floor() + dx + .5,
          point.dy.floor() + dy + .5,
        );
        if (_canStandInScene(
          candidate,
          gridWidth,
          gridHeight,
          objects,
          radius,
        )) {
          return candidate;
        }
      }
    }
  }
  return Offset(gridWidth / 2, gridHeight / 2);
}

JsonMap? _hitSceneObject(List<JsonMap> objects, Offset logical) {
  final sorted = [...objects]
    ..sort((a, b) {
      final ad = _sceneNum(a['x']) + _sceneNum(a['y']);
      final bd = _sceneNum(b['x']) + _sceneNum(b['y']);
      return bd.compareTo(ad);
    });
  for (final object in sorted) {
    if (object['interactive'] == false) continue;
    final x = _sceneNum(object['x']);
    final y = _sceneNum(object['y']);
    final width = math.max(1.0, _sceneNum(object['width'], 1));
    final height = math.max(1.0, _sceneNum(object['height'], 1));
    if (logical.dx >= x &&
        logical.dx < x + width &&
        logical.dy >= y &&
        logical.dy < y + height) {
      return object;
    }
  }
  return null;
}

String _normalizeFacing(String value) {
  final facing = value.trim().toUpperCase();
  return const <String>{'N', 'E', 'S', 'W'}.contains(facing) ? facing : 'S';
}

JsonMap _sceneMap(dynamic value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) {
    return value.map((key, value) => MapEntry(key.toString(), value));
  }
  return <String, dynamic>{};
}

List<dynamic> _sceneList(dynamic value) =>
    value is List ? value : const <dynamic>[];

double _sceneNum(dynamic value, [double fallback = 0]) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? fallback;
}

int _sceneInt(dynamic value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.round();
  return int.tryParse(value?.toString() ?? '') ?? fallback;
}

String _sceneString(dynamic value, [String fallback = '']) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? fallback : text;
}


class _StepDustParticle {
  _StepDustParticle({
    required this.position,
    required this.radius,
    required this.maxAge,
    required this.createdAt,
    required this.velocity,
  });

  final Offset position;
  final double radius;
  final Duration maxAge;
  final DateTime createdAt;
  final Offset velocity;

  double progress(DateTime now) {
    final elapsed = now.difference(createdAt).inMicroseconds;
    final total = maxAge.inMicroseconds;
    return (elapsed / total).clamp(0.0, 1.0);
  }

  bool isExpired(DateTime now) => progress(now) >= 1.0;
}
