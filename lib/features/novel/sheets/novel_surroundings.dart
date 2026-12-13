part of '../novel_sheets.dart';

// 页面入口 / 对外入口：
//   - showNovelSurroundingsDeveloperPreview(...)
//   - NovelSurroundingsTab
// 其余 `_Surround...` 类型均为探索页内部节点、拖拽、合成、拾取与教程实现。

// ============================================================================
// 当前场景“周围”互动页
// 走路探索版：后台沿用事件数据，前台为放大后的不规则地形；角色在局部视野中自由移动并直接发现内容。
// ============================================================================

const Color _themeGreen = Colors.white;

typedef NovelSurroundingsPreviewBattleLauncher = Future<String?> Function({
  required String enemyName,
  required int quality,
  required bool elite,
});

Future<void> showNovelSurroundingsDeveloperPreview(
  BuildContext context,
  NovelGameController controller, {
  NovelSurroundingsPreviewBattleLauncher? previewBattleLauncher,
}) async {
  await Navigator.of(context).push<void>(
    PageRouteBuilder<void>(
      opaque: false, // 允许透视下层路由
      transitionDuration: const Duration(milliseconds: 220),
      reverseTransitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (routeContext, animation, secondaryAnimation) {
        return Material(
          color: Colors.transparent, // 彻底移除不透明底色
          child: NovelSurroundingsTab(
            controller: controller,
            developerPreview: true,
            previewBattleLauncher: previewBattleLauncher,
            onClose: () => Navigator.of(routeContext).maybePop(),
          ),
        );
      },
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        return FadeTransition(opacity: animation, child: child);
      },
    ),
  );
}

class NovelSurroundingsTab extends StatelessWidget {
  const NovelSurroundingsTab({
    super.key,
    required this.controller,
    this.developerPreview = false,
    this.previewBattleLauncher,
    this.onClose,
  });

  final NovelGameController controller;
  final bool developerPreview;
  final NovelSurroundingsPreviewBattleLauncher? previewBattleLauncher;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return _NovelSurroundingsPage(
      controller: controller,
      developerPreview: developerPreview,
      previewBattleLauncher: previewBattleLauncher,
      embedded: false,
      onClose: onClose,
    );
  }
}

/// 剧情主页底部的常驻探索舞台。
///
/// 与完整“周围”页面共用同一套远端探索状态、掉落和战斗入口，
/// 但只渲染走路场景，不显示独立页面标题栏、背包面板或关闭按钮。
class NovelSurroundingsInlineDock extends StatelessWidget {
  const NovelSurroundingsInlineDock({
    super.key,
    required this.controller,
    this.enabled = true,
  });

  final NovelGameController controller;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return _SurroundFogPrototype(
      controller: controller,
      developerPreview: false,
      embedded: true,
      movementEnabled: enabled,
    );
  }
}

/// 剧情页的主舞台：复用探索页的局部视野自由走路舞台。
///
/// 与底部 InlineDock 不同，这里保留探索页的横向世界、镜头跟随与纵深移动，
/// 只是去掉独立探索页的外壳，让对白/旁白由剧情阅读器叠在舞台上。
class NovelStoryWalkStage extends StatelessWidget {
  const NovelStoryWalkStage({
    super.key,
    required this.controller,
    this.enabled = true,
  });

  final NovelGameController controller;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return _SurroundFogPrototype(
      controller: controller,
      developerPreview: false,
      embedded: true,
      storyStage: true,
      movementEnabled: enabled,
    );
  }
}

enum _SurroundNodeType {
  environment,
  container,
  item,
  target,
  product,
  encounter,
}

Color _surroundQualityColor(int quality) {
  final normalized = quality.clamp(1, 10).toInt();
  return Colors.white.withOpacity(.40 + normalized * .055);
}

String _surroundRewardAsset(String itemType) {
  return switch (itemType.trim().toLowerCase()) {
    'health_potion' => 'assets/images/health_potion.png',
    'energy_potion' => 'assets/images/energy_potion.png',
    'score' => 'assets/images/xing.webp',
    'gift' => 'assets/images/gift.webp',
    'lucky_card' => 'assets/images/lucky_card.webp',
    'skill_book' => 'assets/images/skill_book.webp',
    'cat_eye_stone' => 'assets/images/cat_eye_stone.webp',
    'enhance_stone' => 'assets/images/enhance_stone.webp',
    'blind_box' => 'assets/images/blind_box.webp',
    _ => '',
  };
}

class _SurroundNoBlur extends StatelessWidget {
  const _SurroundNoBlur({
    required ImageFilter filter,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

IconData? _surroundRewardFallbackIcon(String itemType) {
  return switch (itemType.trim().toLowerCase()) {
    'score' => Icons.auto_awesome_rounded,
    'gift' => Icons.local_florist_rounded,
    'lucky_card' => Icons.eco_rounded,
    'skill_book' => Icons.menu_book_rounded,
    'cat_eye_stone' => Icons.visibility_rounded,
    'enhance_stone' => Icons.diamond_outlined,
    'blind_box' => Icons.redeem_rounded,
    _ => null,
  };
}

bool _isSurroundSystemRewardType(String itemType) {
  return const <String>{
    'score',
    'gift',
    'lucky_card',
    'skill_book',
    'cat_eye_stone',
    'enhance_stone',
    'blind_box',
  }.contains(itemType.trim().toLowerCase());
}

String _surroundSpecialRewardType(JsonMap reward) => stringValue(
      reward['type'] ?? reward['item_type'],
    ).trim().toLowerCase();

Future<void> _showSurroundBlindBoxScratch(
  BuildContext context,
  NovelGameController controller,
  JsonMap blindBox,
) async {
  if (blindBox.isEmpty || _surroundSpecialRewardType(blindBox) != 'blind_box') {
    return;
  }
  await showGeneralDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: false,
    barrierLabel: '福袋刮奖',
    barrierColor: Colors.black.withOpacity(.52),
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      return _SurroundBlindBoxScratchDialog(
        controller: controller,
        blindBox: blindBox,
      );
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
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
}

class _SurroundBlindBoxScratchDialog extends StatefulWidget {
  const _SurroundBlindBoxScratchDialog({
    required this.controller,
    required this.blindBox,
  });

  final NovelGameController controller;
  final JsonMap blindBox;

  @override
  State<_SurroundBlindBoxScratchDialog> createState() =>
      _SurroundBlindBoxScratchDialogState();
}

class _SurroundBlindBoxScratchDialogState
    extends State<_SurroundBlindBoxScratchDialog> {
  static const int _scratchColumns = 10;
  static const int _scratchRows = 4;
  static const double _revealRatio = .40;

  final Path _scratchPath = Path();
  final Set<int> _scratchedCells = <int>{};
  Offset? _lastScratchPoint;
  int _scratchRevision = 0;
  bool _revealed = false;

  JsonMap get _reveal => asJsonMap(widget.blindBox['reveal']);

  void _scratchAt(Offset point, Size size) {
    if (_revealed || size.width <= 0 || size.height <= 0) return;
    final dx = point.dx.clamp(0.0, size.width - .001).toDouble();
    final dy = point.dy.clamp(0.0, size.height - .001).toDouble();
    final current = Offset(dx, dy);
    final last = _lastScratchPoint;
    if (last != null && (current - last).distanceSquared < 36) return;
    _lastScratchPoint = current;

    final column = (dx / size.width * _scratchColumns).floor();
    final row = (dy / size.height * _scratchRows).floor();
    for (var rowOffset = -1; rowOffset <= 1; rowOffset++) {
      for (var columnOffset = -1; columnOffset <= 1; columnOffset++) {
        final nextRow = row + rowOffset;
        final nextColumn = column + columnOffset;
        if (nextRow < 0 ||
            nextRow >= _scratchRows ||
            nextColumn < 0 ||
            nextColumn >= _scratchColumns) {
          continue;
        }
        _scratchedCells.add(nextRow * _scratchColumns + nextColumn);
      }
    }

    _scratchPath.addOval(Rect.fromCircle(center: current, radius: 24));
    _scratchRevision += 1;
    final ratio = _scratchedCells.length / (_scratchColumns * _scratchRows);
    setState(() {
      if (ratio >= _revealRatio) _revealed = true;
    });
  }

  Widget _fallbackPortrait() {
    return Center(
      child: Icon(
        Icons.auto_awesome_rounded,
        size: 72,
        color: Colors.white.withOpacity(.10),
      ),
    );
  }

  Widget _portraitImage(String source, {required Widget fallback}) {
    final value = source.trim();
    if (value.isEmpty) return fallback;
    if (value.startsWith('assets/')) {
      return Image.asset(
        value,
        fit: BoxFit.contain,
        alignment: Alignment.bottomCenter,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) => fallback,
      );
    }
    return Image.network(
      value,
      fit: BoxFit.contain,
      alignment: Alignment.bottomCenter,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, __, ___) => fallback,
    );
  }

  Widget _portrait() {
    final protagonist = widget.controller.protagonist;
    final portrait = protagonist?.portraitUrl.trim() ?? '';
    final avatar = protagonist?.avatarUrl.trim() ?? '';
    final fallback = _fallbackPortrait();
    final avatarLayer = _portraitImage(avatar, fallback: fallback);
    return _portraitImage(portrait, fallback: avatarLayer);
  }

  Widget _rewardIcon(String rewardType, String assetPath) {
    if (assetPath.isNotEmpty) {
      return Image.asset(
        assetPath,
        width: 48,
        height: 48,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) => _rewardIcon(rewardType, ''),
      );
    }
    final icon = switch (rewardType) {
      'skill_book' => Icons.menu_book_rounded,
      'gift' => Icons.local_florist_rounded,
      'lucky_card' => Icons.eco_rounded,
      'score' => Icons.auto_awesome_rounded,
      _ => Icons.card_giftcard_rounded,
    };
    return Icon(icon, size: 42, color: Colors.white.withOpacity(.92));
  }

  Widget _rewardPanel() {
    final reveal = _reveal;
    final rewardType = _surroundSpecialRewardType(reveal);
    final name = stringValue(reveal['name'], '神秘奖励');
    final amount = intValue(reveal['score'] ?? reveal['quantity'], 1);
    final asset = stringValue(
      reveal['image_asset'],
      _surroundRewardAsset(rewardType),
    ).trim();
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(.18),
        border: Border.all(color: Colors.white.withOpacity(.18), width: .8),
      ),
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _rewardIcon(rewardType, asset),
            const SizedBox(width: 12),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    letterSpacing: .2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '×$amount',
                  style: TextStyle(
                    color: Colors.white.withOpacity(.68),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final cardWidth = math.min(354.0, media.size.width - 32);
    final cardHeight = math.min(238.0, media.size.height - 72);
    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        child: Center(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _revealed ? () => Navigator.of(context).pop() : null,
            child: SizedBox(
              width: cardWidth,
              height: cardHeight,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xCC0B0F12),
                  border: Border.all(
                    color: Colors.white.withOpacity(.20),
                    width: .8,
                  ),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: Colors.black.withOpacity(.34),
                      blurRadius: 14,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: ClipRect(
                  child: Stack(
                    children: <Widget>[
                      Positioned(
                        right: -5,
                        bottom: -8,
                        width: cardWidth * .31,
                        height: cardHeight * .78,
                        child: IgnorePointer(
                          child: Opacity(opacity: .44, child: _portrait()),
                        ),
                      ),
                      Positioned.fill(
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.centerLeft,
                                end: Alignment.centerRight,
                                colors: <Color>[
                                  Colors.black.withOpacity(.18),
                                  Colors.black.withOpacity(.08),
                                  Colors.transparent,
                                ],
                                stops: const <double>[0, .66, 1],
                              ),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                SizedBox(
                                  width: 28,
                                  height: 28,
                                  child: Image.asset(
                                    'assets/images/blind_box.webp',
                                    fit: BoxFit.contain,
                                    filterQuality: FilterQuality.medium,
                                    errorBuilder: (_, __, ___) => const Icon(
                                      Icons.redeem_rounded,
                                      color: Colors.white,
                                      size: 21,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 9),
                                const Text(
                                  '福袋',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: .3,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(right: cardWidth * .22),
                                child: LayoutBuilder(
                                  builder: (context, constraints) {
                                    final scratchSize = constraints.biggest;
                                    return Stack(
                                      fit: StackFit.expand,
                                      children: <Widget>[
                                        _rewardPanel(),
                                        if (!_revealed)
                                          GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onPanStart: (details) => _scratchAt(
                                              details.localPosition,
                                              scratchSize,
                                            ),
                                            onPanUpdate: (details) => _scratchAt(
                                              details.localPosition,
                                              scratchSize,
                                            ),
                                            child: CustomPaint(
                                              painter: _SurroundScratchMaskPainter(
                                                scratchPath: _scratchPath,
                                                revision: _scratchRevision,
                                              ),
                                              isComplex: false,
                                              willChange: true,
                                              child: Center(
                                                child: IgnorePointer(
                                                  child: Text(
                                                    '刮开',
                                                    style: TextStyle(
                                                      color: Colors.white.withOpacity(.78),
                                                      fontSize: 12.5,
                                                      fontWeight: FontWeight.w700,
                                                      letterSpacing: 1.2,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    );
                                  },
                                ),
                              ),
                            ),
                            const SizedBox(height: 9),
                            Text(
                              _revealed ? '轻触收下' : '刮开 40% 自动揭晓',
                              style: TextStyle(
                                color: Colors.white.withOpacity(.42),
                                fontSize: 9.8,
                                fontWeight: FontWeight.w600,
                                letterSpacing: .35,
                              ),
                            ),
                          ],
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
    );
  }
}

class _SurroundScratchMaskPainter extends CustomPainter {
  const _SurroundScratchMaskPainter({
    required this.scratchPath,
    required this.revision,
  });

  final Path scratchPath;
  final int revision;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.saveLayer(bounds, Paint());

    canvas.drawRect(
      bounds,
      Paint()
        ..color = const Color(0xFF74787B)
        ..style = PaintingStyle.fill,
    );
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Colors.white.withOpacity(.20),
            Colors.white.withOpacity(.025),
            Colors.white.withOpacity(.12),
          ],
        ).createShader(bounds),
    );
    canvas.drawPath(
      scratchPath,
      Paint()
        ..blendMode = BlendMode.clear
        ..style = PaintingStyle.fill,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SurroundScratchMaskPainter oldDelegate) =>
      oldDelegate.revision != revision;
}

class _SurroundNodeDef {
  const _SurroundNodeDef({
    required this.id,
    required this.label,
    required this.type,
    required this.position,
    this.text = '',
    this.children = const <String>[],
    this.collectible = false,
    this.enemyCount = 0,
    this.eliteCount = 0,
    this.quality = 1,
  });

  final String id;
  final String label;
  final _SurroundNodeType type;
  final Offset position;
  final String text;
  final List<String> children;
  final bool collectible;
  final int enemyCount;
  final int eliteCount;
  final int quality;
}

class _SurroundRecipe {
  const _SurroundRecipe({
    required this.a,
    required this.b,
    required this.result,
    required this.label,
    required this.text,
    this.consume = const <String>[],
    this.keep = const <String>[],
    this.resultType = _SurroundNodeType.product,
    this.resultCollectible = false,
  });

  final String a;
  final String b;
  final String result;
  final String label;
  final String text;
  final List<String> consume;
  final List<String> keep;
  final _SurroundNodeType resultType;
  final bool resultCollectible;
}

class _SurroundPreset {
  const _SurroundPreset({
    required this.rootId,
    required this.defs,
    required this.initialVisible,
    required this.recipes,
    required this.defaultGoal,
  });

  final String rootId;
  final Map<String, _SurroundNodeDef> defs;
  final Set<String> initialVisible;
  final List<_SurroundRecipe> recipes;
  final String defaultGoal;
}

class _SurroundInfo {
  const _SurroundInfo({
    required this.text,
    this.title = '',
    this.consume = const <String>[],
    this.keep = const <String>[],
    this.created = const <String>[],
    this.gain = const <String>[],
  });

  final String text;
  final String title;
  final List<String> consume;
  final List<String> keep;
  final List<String> created;
  final List<String> gain;
}

class _NovelSurroundingsPage extends StatefulWidget {
  const _NovelSurroundingsPage({
    required this.controller,
    this.embedded = false,
    this.developerPreview = false,
    this.previewBattleLauncher,
    this.onClose,
  });

  final NovelGameController controller;
  final bool embedded;
  final bool developerPreview;
  final NovelSurroundingsPreviewBattleLauncher? previewBattleLauncher;
  final VoidCallback? onClose;

  @override
  State<_NovelSurroundingsPage> createState() => _NovelSurroundingsPageState();
}

class _NovelSurroundingsPageState extends State<_NovelSurroundingsPage> {
  late _SurroundPreset _preset;
  final Map<String, Offset> _customPositions = <String, Offset>{};
  final Set<String> _visible = <String>{};
  final Set<String> _discovered = <String>{};
  final Set<String> _revealing = <String>{};
  final Set<String> _collected = <String>{};
  final Set<String> _consumed = <String>{};
  final Set<String> _collecting = <String>{};

  String _sceneKey = '';
  String _payloadSignature = '';
  String _activeId = '';
  String? _draggingId;
  String? _mergeTargetId;
  bool _expanding = false;
  OverlayEntry? _collectedToastEntry;
  _SurroundInfo _info = const _SurroundInfo(
    title: '操作提示',
    text: '点击带“+”的节点继续探索；拖动物品进行组合，最终物品点击即可拾取。',
  );

  @override
  void initState() {
    super.initState();
    if (widget.developerPreview) {
      _sceneKey = 'developer-surroundings-preview';
      _preset = _developerPreviewPreset();
      _visible.addAll(_preset.initialVisible);
      _discovered.addAll(_preset.initialVisible);
      _activeId = _preset.rootId;
      _info = const _SurroundInfo(
        title: '完整交互预览',
        text: '先拖动材料完成两段组合，再点击最终成品放入背包。',
      );
      return;
    }
    _sceneKey = _currentSceneKey();
    _preset = _emptyPreset(widget.controller.locationTitle.trim());
    _syncFromController(notify: false);
    widget.controller.addListener(_handleControllerChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // This page is bound to the current scene, not merely to whether some cached payload exists.
      // Refresh once on entry so data from an earlier scene cannot suppress the current payload.
      unawaited(widget.controller.loadSurroundings(force: true));
    });
  }

  @override
  void dispose() {
    _collectedToastEntry?.remove();
    _collectedToastEntry = null;
    if (!widget.developerPreview) {
      widget.controller.removeListener(_handleControllerChanged);
    }
    super.dispose();
  }

  String _currentSceneKey() {
    final dataKey = stringValue(
      widget.controller.surroundingsData['scene_key'] ??
          widget.controller.surroundingsAvailability['scene_key'],
    ).trim();
    if (dataKey.isNotEmpty) return dataKey;
    return '${widget.controller.locationTitle.trim()}\u0000${widget.controller.locationSubtitle.trim()}';
  }

  void _handleControllerChanged() {
    if (!mounted) return;
    _syncFromController();
  }

  _SurroundPreset _emptyPreset(String sceneTitle) {
    return _SurroundPreset(
      rootId: '',
      defs: const <String, _SurroundNodeDef>{},
      initialVisible: const <String>{},
      recipes: const <_SurroundRecipe>[],
      defaultGoal: sceneTitle.isEmpty ? '调查当前场景' : '调查$sceneTitle',
    );
  }

  _SurroundPreset _developerPreviewPreset() {
    return const _SurroundPreset(
      rootId: 'preview_scene',
      defs: <String, _SurroundNodeDef>{
        'preview_scene': _SurroundNodeDef(
          id: 'preview_scene',
          label: '海滩边缘',
          type: _SurroundNodeType.environment,
          position: Offset(.50, .50),
          text: '潮水退去后，海滩边缘留下了几处值得翻看的角落。',
          children: <String>[
            'preview_drift_pile',
            'preview_rock_side',
          ],
        ),
        'preview_drift_pile': _SurroundNodeDef(
          id: 'preview_drift_pile',
          label: '漂流物堆',
          type: _SurroundNodeType.container,
          position: Offset(.34, .34),
          text: '这里缠着几件被海水冲上岸的材料。',
          children: <String>[
            'preview_branch',
            'preview_vine',
          ],
        ),
        'preview_rock_side': _SurroundNodeDef(
          id: 'preview_rock_side',
          label: '礁石边缘',
          type: _SurroundNodeType.container,
          position: Offset(.70, .34),
          text: '礁石边缘夹着一些可以利用的碎片。',
          children: <String>[
            'preview_stone',
          ],
        ),
        'preview_branch': _SurroundNodeDef(
          id: 'preview_branch',
          label: '干燥长枝',
          type: _SurroundNodeType.item,
          position: Offset(.22, .72),
          text: '一根足够结实的长枝，可以继续加工。',
        ),
        'preview_stone': _SurroundNodeDef(
          id: 'preview_stone',
          label: '尖锐石片',
          type: _SurroundNodeType.item,
          position: Offset(.76, .70),
          text: '边缘锋利，可以削尖木材。',
        ),
        'preview_vine': _SurroundNodeDef(
          id: 'preview_vine',
          label: '柔韧藤条',
          type: _SurroundNodeType.item,
          position: Offset(.40, .78),
          text: '足够结实，可以用来捆扎。',
        ),
        'preview_sharp_branch': _SurroundNodeDef(
          id: 'preview_sharp_branch',
          label: '削好的长棍',
          type: _SurroundNodeType.product,
          position: Offset(.56, .62),
          text: '长枝已经削尖，可以继续和藤条组合。',
        ),
        'preview_product': _SurroundNodeDef(
          id: 'preview_product',
          label: '简易椰钩',
          type: _SurroundNodeType.product,
          position: Offset(.64, .78),
          text: '已经制作完成，可以拾取。',
          collectible: true,
        ),
      },
      initialVisible: <String>{
        'preview_scene',
        'preview_drift_pile',
        'preview_rock_side',
      },
      recipes: <_SurroundRecipe>[
        _SurroundRecipe(
          a: 'preview_branch',
          b: 'preview_stone',
          result: 'preview_sharp_branch',
          label: '削好的长棍',
          text: '石片削去了长枝多余的部分，得到一根尖锐而结实的长棍。',
          consume: <String>['preview_branch', 'preview_stone'],
          resultType: _SurroundNodeType.product,
        ),
        _SurroundRecipe(
          a: 'preview_sharp_branch',
          b: 'preview_vine',
          result: 'preview_product',
          label: '简易椰钩',
          text: '藤条把削好的长棍固定成了简易椰钩。',
          consume: <String>['preview_sharp_branch', 'preview_vine'],
          resultType: _SurroundNodeType.product,
          resultCollectible: true,
        ),
      ],
      defaultGoal: '先点击“漂流物堆”和“礁石边缘”展开材料，再拖动完成两段合成，最后拾取成品。',
    );
  }

  String _signatureOf(JsonMap payload) {
    return <String>[
      stringValue(payload['scene_key']),
      stringValue(payload['status']),
      (payload['visible'] is List ? payload['visible'] as List : const <dynamic>[]).join(','),
      (payload['discovered'] is List ? payload['discovered'] as List : const <dynamic>[]).join(','),
      (payload['claimed'] is List ? payload['claimed'] as List : const <dynamic>[]).join(','),
      stringValue(asJsonMap(payload['event'])['text']),
    ].join('|');
  }

  _SurroundNodeType _nodeTypeOf(dynamic value) {
    return switch (stringValue(value).trim().toLowerCase()) {
      'container' => _SurroundNodeType.container,
      'item' => _SurroundNodeType.item,
      'target' => _SurroundNodeType.target,
      'product' => _SurroundNodeType.product,
      'encounter' => _SurroundNodeType.encounter,
      _ => _SurroundNodeType.environment,
    };
  }

  Offset _defaultNodePosition(int index) {
    const positions = <Offset>[
      Offset(.50, .50),
      Offset(.68, .30),
      Offset(.32, .30),
      Offset(.32, .70),
      Offset(.68, .70),
      Offset(.16, .17),
      Offset(.36, .14),
      Offset(.64, .14),
      Offset(.84, .18),
      Offset(.15, .83),
      Offset(.36, .86),
      Offset(.64, .86),
      Offset(.85, .82),
      Offset(.50, .20),
    ];
    return positions[index % positions.length];
  }

  List<Offset> _rootBranchPositions(int count) {
    if (count <= 0) return const <Offset>[];
    if (count == 1) return const <Offset>[Offset(.50, .34)];
    if (count == 2) {
      return const <Offset>[Offset(.40, .38), Offset(.60, .38)];
    }
    if (count == 3) {
      return const <Offset>[
        Offset(.50, .33),
        Offset(.38, .60),
        Offset(.62, .60),
      ];
    }
    if (count == 4) {
      return const <Offset>[
        Offset(.61, .38),
        Offset(.39, .38),
        Offset(.39, .62),
        Offset(.61, .62),
      ];
    }
    return List<Offset>.generate(count, (index) {
      final angle = -math.pi / 2 + math.pi * 2 * index / count;
      return Offset(
        .5 + math.cos(angle) * .19,
        .5 + math.sin(angle) * .17,
      );
    });
  }

  List<Offset> _branchChildPositions(Offset branch, int count) {
    if (count <= 0) return const <Offset>[];
    final outwardAngle = math.atan2(branch.dy - .5, branch.dx - .5);
    final spread = count == 1
        ? 0.0
        : math.min(math.pi * .24, math.pi * .10 * (count - 1));
    return List<Offset>.generate(count, (index) {
      final progress = count == 1 ? 0.0 : index / (count - 1) - .5;
      final angle = outwardAngle + spread * progress;
      const distance = .16;
      return Offset(
        (branch.dx + math.cos(angle) * distance).clamp(.10, .90).toDouble(),
        (branch.dy + math.sin(angle) * distance).clamp(.12, .90).toDouble(),
      );
    });
  }

  int _stableNodeHash(String value) {
    var hash = 0;
    for (final unit in value.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return hash;
  }

  Map<String, Offset> _graphNodePositions(
    String rootId,
    Map<String, _SurroundNodeDef> defs,
    int sceneSeed,
  ) {
    final result = <String, Offset>{};
    final root = defs[rootId];
    if (root != null) {
      result[rootId] = const Offset(.5, .5);
      final branchIds = root.children;
      final branchPositions = _rootBranchPositions(branchIds.length);
      for (var index = 0; index < branchIds.length; index++) {
        final positionIndex = branchPositions.isEmpty
            ? 0
            : (index + sceneSeed.abs()) % branchPositions.length;
        result[branchIds[index]] = branchPositions[positionIndex];
      }

      final visited = <String>{};

      void layoutDeeperChildren(String parentId, int depth) {
        if (!visited.add(parentId)) return;
        final parentDef = defs[parentId];
        final parentPosition = result[parentId];
        if (parentDef == null || parentPosition == null) return;
        final children = parentDef.children;
        if (children.isEmpty) return;
        final outwardAngle = math.atan2(
          parentPosition.dy - .5,
          parentPosition.dx - .5,
        );
        final spread = children.length <= 1
            ? 0.0
            : math.min(math.pi * .32, math.pi * .10 * (children.length - 1));
        for (var index = 0; index < children.length; index++) {
          final childId = children[index];
          if (!result.containsKey(childId)) {
            final progress = children.length == 1
                ? 0.0
                : index / (children.length - 1) - .5;
            final angle = outwardAngle + spread * progress;
            final distance = math.max(.08, .11 - depth * .008);
            result[childId] = Offset(
              (parentPosition.dx + math.cos(angle) * distance)
                  .clamp(.08, .92)
                  .toDouble(),
              (parentPosition.dy + math.sin(angle) * distance)
                  .clamp(.09, .91)
                  .toDouble(),
            );
          }
          layoutDeeperChildren(childId, depth + 1);
        }
      }

      for (var branchIndex = 0; branchIndex < branchIds.length; branchIndex++) {
        final branchId = branchIds[branchIndex];
        final branchDef = defs[branchId];
        final branchPosition = result[branchId];
        if (branchDef == null || branchPosition == null) continue;
        final childPositions = _branchChildPositions(
          branchPosition,
          branchDef.children.length,
        );
        for (var childIndex = 0;
            childIndex < branchDef.children.length;
            childIndex++) {
          result[branchDef.children[childIndex]] = childPositions[childIndex];
        }
        for (final childId in branchDef.children) {
          layoutDeeperChildren(childId, 1);
        }
      }
    }

    final occupied = result.values.toList();
    final orphanIds = defs.keys.where((id) => !result.containsKey(id)).toList()
      ..sort();
    for (final id in orphanIds) {
      final seed = _stableNodeHash('$sceneSeed:$id');
      var angle = math.pi * 2 * (seed % 360) / 360;
      var candidate = const Offset(.5, .2);
      for (var attempt = 0; attempt < 10; attempt++) {
        candidate = Offset(
          (.5 + math.cos(angle) * .36).clamp(.08, .92).toDouble(),
          (.5 + math.sin(angle) * .34).clamp(.09, .91).toDouble(),
        );
        if (occupied.every((other) => (other - candidate).distance >= .105)) {
          break;
        }
        angle += math.pi * .61803398875;
      }
      result[id] = candidate;
      occupied.add(candidate);
    }
    return result;
  }

  _SurroundPreset _presetFromPayload(JsonMap payload) {
    final nodeMaps = (payload['nodes'] is List ? payload['nodes'] as List : const <dynamic>[])
        .map(asJsonMap)
        .where((node) => stringValue(node['id']).trim().isNotEmpty)
        .toList();
    final parsedDefs = <String, _SurroundNodeDef>{};
    for (var index = 0; index < nodeMaps.length; index++) {
      final node = nodeMaps[index];
      final id = stringValue(node['id']).trim();
      final children = (node['children'] is List ? node['children'] as List : const <dynamic>[])
          .map(stringValue)
          .where((child) => child.trim().isNotEmpty)
          .toList();
      final encounter = asJsonMap(node['encounter']);
      parsedDefs[id] = _SurroundNodeDef(
        id: id,
        label: stringValue(node['label'], id),
        type: _nodeTypeOf(node['type']),
        position: _defaultNodePosition(index),
        text: stringValue(node['text']),
        children: children,
        collectible: boolValue(node['collectible']),
        enemyCount: intValue(encounter['enemy_count']),
        eliteCount: intValue(encounter['elite_count']),
        quality: intValue(encounter['quality'], 1),
      );
    }
    final rootId = stringValue(payload['root_id']).trim();
    final sceneSeed = intValue(payload['scene_seed']);
    final layoutPositions = _graphNodePositions(
      rootId,
      parsedDefs,
      sceneSeed,
    );
    final defs = <String, _SurroundNodeDef>{
      for (final entry in parsedDefs.entries)
        entry.key: _SurroundNodeDef(
          id: entry.value.id,
          label: entry.value.label,
          type: entry.value.type,
          position: layoutPositions[entry.key] ?? entry.value.position,
          text: entry.value.text,
          children: entry.value.children,
          collectible: entry.value.collectible,
          enemyCount: entry.value.enemyCount,
          eliteCount: entry.value.eliteCount,
          quality: entry.value.quality,
        ),
    };
    final recipes = <_SurroundRecipe>[];
    for (final raw in payload['recipes'] is List ? payload['recipes'] as List : const <dynamic>[]) {
      final recipe = asJsonMap(raw);
      final a = stringValue(recipe['a']).trim();
      final b = stringValue(recipe['b']).trim();
      final result = stringValue(recipe['result']).trim();
      if (a.isEmpty || b.isEmpty || result.isEmpty) continue;
      final resultDef = defs[result];
      recipes.add(_SurroundRecipe(
        a: a,
        b: b,
        result: result,
        label: stringValue(recipe['label'], resultDef?.label ?? result),
        text: stringValue(recipe['text'], '组合成功。'),
        consume: (recipe['consume'] is List ? recipe['consume'] as List : <dynamic>[a, b])
            .map(stringValue)
            .where((id) => id.trim().isNotEmpty)
            .toList(),
        resultType: resultDef?.type ?? _SurroundNodeType.product,
        resultCollectible: resultDef?.collectible ?? false,
      ));
    }
    final initial = (payload['initial_visible'] is List
            ? payload['initial_visible'] as List
            : const <dynamic>[])
        .map(stringValue)
        .where((id) => id.trim().isNotEmpty)
        .toSet();
    return _SurroundPreset(
      rootId: rootId,
      defs: defs,
      initialVisible: initial,
      recipes: recipes,
      defaultGoal: stringValue(payload['goal'], '调查当前场景'),
    );
  }

  void _syncFromController({bool notify = true}) {
    final payload = widget.controller.surroundingsData;
    final nextSceneKey = _currentSceneKey();
    final nextSignature = payload.isEmpty ? '' : _signatureOf(payload);

    void apply() {
      if (nextSceneKey != _sceneKey) {
        _sceneKey = nextSceneKey;
        _payloadSignature = '';
        _preset = _emptyPreset(widget.controller.locationTitle.trim());
        _visible.clear();
        _discovered.clear();
        _collected.clear();
        _consumed.clear();
        _collecting.clear();
        _customPositions.clear();
        _activeId = '';
      }
      if (payload.isEmpty || nextSignature == _payloadSignature) return;
      _payloadSignature = nextSignature;
      final previousVisible = Set<String>.of(_visible);
      _preset = _presetFromPayload(payload);
      _visible
        ..clear()
        ..addAll((payload['visible'] is List ? payload['visible'] as List : const <dynamic>[])
            .map(stringValue));
      _discovered
        ..clear()
        ..addAll((payload['discovered'] is List ? payload['discovered'] as List : const <dynamic>[])
            .map(stringValue));
      _collected
        ..clear()
        ..addAll((payload['claimed'] is List ? payload['claimed'] as List : const <dynamic>[])
            .map(stringValue));

      final event = asJsonMap(payload['event']);
      final eventConsumed = (event['consumed'] is List
              ? event['consumed'] as List
              : const <dynamic>[])
          .map(stringValue)
          .where((id) => id.trim().isNotEmpty)
          .toSet();
      _consumed.addAll(eventConsumed);

      _visible.removeAll(_consumed);
      _customPositions.removeWhere((id, _) => !_visible.contains(id));
      _revealing.removeAll(_consumed);
      _collecting.removeAll(_consumed);
      if (_activeId.isEmpty || !_visible.contains(_activeId)) {
        _activeId = _preset.rootId;
      }
      _draggingId = null;
      _mergeTargetId = null;
      final added = _visible.difference(previousVisible);
      _revealing.addAll(added);

      final eventText = stringValue(event['text']).trim();
      if (eventText.isNotEmpty) {
        _info = _SurroundInfo(
          title: stringValue(event['title']),
          text: eventText,
          consume: (event['consumed'] is List ? event['consumed'] as List : const <dynamic>[])
              .map(stringValue)
              .toList(),
          created: (event['created'] is List ? event['created'] as List : const <dynamic>[])
              .map(stringValue)
              .toList(),
          gain: (event['claimed'] is List ? event['claimed'] as List : const <dynamic>[])
              .map(stringValue)
              .toList(),
        );
      } else if (previousVisible.isEmpty) {
        _info = _SurroundInfo(
          title: '当前调查',
          text: _preset.defaultGoal,
        );
      }
    }

    if (notify) {
      setState(apply);
    } else {
      apply();
    }
    if (_revealing.isNotEmpty) {
      Future<void>.delayed(const Duration(milliseconds: 140), () {
        if (!mounted) return;
        setState(_revealing.clear);
      });
    }
  }

  Map<String, _SurroundNodeDef> get _allDefs => _preset.defs;

  _SurroundNodeDef? _defOf(String id) => _preset.defs[id];

  Offset _positionOf(String id) =>
      _customPositions[id] ?? _defOf(id)?.position ?? const Offset(.5, .5);

  String? _parentOf(String id) {
    for (final entry in _allDefs.entries) {
      if (entry.value.children.contains(id)) return entry.key;
    }
    return null;
  }

  bool _isExplorable(String id) {
    final def = _defOf(id);
    if (def == null || def.children.isEmpty) return false;
    return def.children.any(
      (child) => !_discovered.contains(child) && !_consumed.contains(child),
    );
  }

  bool _isExhausted(String id) {
    final def = _defOf(id);
    if (def == null || def.children.isEmpty) return false;
    return def.children.every(_discovered.contains);
  }

  bool _isDraggable(String id) {
    final def = _defOf(id);
    if (def == null || def.collectible) return false;
    final type = def.type;
    return type == _SurroundNodeType.item || type == _SurroundNodeType.product;
  }

  _SurroundRecipe? _recipeFor(String a, String b) {
    for (final recipe in _preset.recipes) {
      if ((recipe.a == a && recipe.b == b) ||
          (recipe.a == b && recipe.b == a)) {
        return recipe;
      }
    }
    return null;
  }

  String _labelOf(String id) => _defOf(id)?.label ?? id;

  void _resetLayout() {
    setState(() {
      _customPositions.clear();
      _draggingId = null;
      _mergeTargetId = null;
    });
  }

  Future<void> _selectNode(String id) async {
    if (_expanding || _draggingId != null || _collecting.contains(id)) return;
    final def = _defOf(id);
    if (def == null) return;

    if (def.collectible) {
      await _collectNode(id, def);
      return;
    }

    if (def.type == _SurroundNodeType.encounter) {
      widget.onClose?.call();
      await Future<void>.delayed(Duration.zero);
      await widget.controller.startSurroundEncounter(
        nodeId: id,
        targetName: def.label,
      );
      return;
    }

    final hidden = def.children
        .where((child) =>
            !_discovered.contains(child) && !_consumed.contains(child))
        .toList();
    if (hidden.isEmpty) {
      setState(() {
        _activeId = id;
        _info = _SurroundInfo(
          title: def.label,
          text: def.text.isEmpty
              ? (_isExhausted(id) ? '这里已经搜索过，没有更多内容了。' : '暂时没有更多发现。')
              : def.text,
        );
      });
      return;
    }

    setState(() {
      _activeId = id;
      _expanding = true;
      _info = _SurroundInfo(
        title: def.label,
        text: '正在查看周围…',
      );
    });

    if (widget.developerPreview) {
      setState(() {
        _expanding = false;
        _visible.addAll(hidden);
        _discovered.addAll(hidden);
        _revealing.addAll(hidden);
        _info = _SurroundInfo(
          title: def.label,
          text: hidden.length == 1
              ? '你发现了「${_labelOf(hidden.first)}」。'
              : '你发现了${hidden.map(_labelOf).join('、')}。',
        );
      });
      Future<void>.delayed(const Duration(milliseconds: 140), () {
        if (!mounted) return;
        setState(() => _revealing.removeAll(hidden));
      });
      return;
    }

    try {
      await widget.controller.investigateSurroundNode(id);
      if (!mounted) return;
      setState(() => _expanding = false);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _expanding = false;
        _info = _SurroundInfo(
          title: def.label,
          text: widget.controller.surroundingsError.isEmpty
              ? '调查失败，请重试。'
              : widget.controller.surroundingsError,
        );
      });
    }
  }

  Future<void> _collectNode(String id, _SurroundNodeDef def) async {
    setState(() {
      _collecting.add(id);
      _activeId = id;
      _info = _SurroundInfo(
        title: def.label,
        text: '正在拾取…',
      );
    });
    if (widget.developerPreview) {
      await Future<void>.delayed(const Duration(milliseconds: 520));
      if (!mounted) return;
      setState(() {
        _collecting.remove(id);
        _collected.add(id);
        _visible.remove(id);
        _customPositions.remove(id);
        _activeId = _preset.rootId;
        _info = _SurroundInfo(
          title: '拾取完成',
          text: '已拾取「${def.label}」。（开发者预览，不写入存档）',
          gain: <String>[id],
        );
      });
      _showCollectedToast(def.label);
      return;
    }
    try {
      final payload = await widget.controller.claimSurroundReward(id);
      if (!mounted) return;
      final reward = asJsonMap(payload['reward']);
      final rewardName = stringValue(reward['name'], def.label);
      final rewardType = stringValue(
        reward['type'] ?? reward['item_type'],
      ).trim().toLowerCase();
      final isScore = rewardType == 'score';
      final isBlindBox = rewardType == 'blind_box';
      final isSystemReward = _isSurroundSystemRewardType(rewardType);
      final rewardAmount = intValue(
        reward['score'] ?? reward['quantity'],
        1,
      );
      final rewardAsset = stringValue(
        reward['image_asset'],
        _surroundRewardAsset(rewardType),
      ).trim();

      setState(() {
        _collecting.remove(id);
        _info = _SurroundInfo(
          title: isBlindBox
              ? '发现福袋'
              : isSystemReward
                  ? '拾取奖励'
                  : '已放入背包',
          text: isBlindBox
              ? '拾取「福袋」，刮开查看奖励。'
              : isScore
                  ? '拾取星块 ×$rewardAmount。'
                  : isSystemReward
                      ? '拾取$rewardName${rewardAmount > 1 ? ' ×$rewardAmount' : ''}。'
                      : '「$rewardName」已放入背包。',
          gain: <String>[id],
        );
      });
      _showCollectedToast(
        rewardName,
        assetPath: rewardAsset,
        rewardType: rewardType,
        scoreAmount: isScore ? rewardAmount : 0,
        quantity: rewardAmount,
      );
      if (isBlindBox) {
        await _showSurroundBlindBoxScratch(context, widget.controller, reward);
        if (!mounted) return;
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _collecting.remove(id);
        _info = _SurroundInfo(
          title: def.label,
          text: widget.controller.surroundingsError.isEmpty
              ? '领取失败，请重试。'
              : widget.controller.surroundingsError,
        );
      });
    }
  }

  void _showCollectedToast(
    String rewardName, {
    String assetPath = '',
    List<String> assetPaths = const <String>[],
    String rewardType = '',
    List<String> rewardTypes = const <String>[],
    int scoreAmount = 0,
    int quantity = 1,
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    _collectedToastEntry?.remove();

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (overlayContext) {
        final media = MediaQuery.of(overlayContext);
        return Positioned(
          top: media.padding.top + media.size.height * .33,
          left: 24,
          right: 24,
          child: _SurroundPickupRewardToast(
            assetPath: assetPath,
            assetPaths: assetPaths,
            rewardType: rewardType,
            rewardTypes: rewardTypes,
            text: scoreAmount > 0
                ? '获得星块 ×$scoreAmount'
                : '获得$rewardName${quantity > 1 ? ' ×$quantity' : ''}',
            onCompleted: () {
              if (_collectedToastEntry != entry) return;
              entry.remove();
              _collectedToastEntry = null;
            },
          ),
        );
      },
    );

    _collectedToastEntry = entry;
    overlay.insert(entry);
  }

  void _beginDrag(String id) {
    if (!_isDraggable(id)) return;
    setState(() {
      _draggingId = id;
      _mergeTargetId = null;
      _activeId = id;
    });
  }

  void _updateDrag(String id, DragUpdateDetails details, Size size) {
    if (_draggingId != id || size.width <= 0 || size.height <= 0) return;
    final current = _positionOf(id);
    final next = Offset(
      (current.dx + details.delta.dx / size.width).clamp(.055, .945).toDouble(),
      (current.dy + details.delta.dy / size.height).clamp(.075, .925).toDouble(),
    );

    String? nearest;
    var nearestDistance = double.infinity;
    for (final other in _visible) {
      if (other == id || _recipeFor(id, other) == null) continue;
      final distance = (_positionOf(other) - next).distance;
      if (distance < .13 && distance < nearestDistance) {
        nearest = other;
        nearestDistance = distance;
      }
    }

    setState(() {
      _customPositions[id] = next;
      _mergeTargetId = nearest;
    });
  }

  void _finishDrag(String id) {
    if (_draggingId != id) return;
    final target = _mergeTargetId;
    if (target != null && _recipeFor(id, target) != null) {
      unawaited(_performMerge(id, target));
      return;
    }

    setState(() {
      _draggingId = null;
      _mergeTargetId = null;
      _customPositions[id] = _avoidOverlap(id, _positionOf(id));
    });
  }

  Offset _avoidOverlap(String id, Offset start) {
    var result = start;
    for (var pass = 0; pass < 5; pass++) {
      var moved = false;
      for (final other in _visible) {
        if (other == id) continue;
        final op = _positionOf(other);
        final delta = result - op;
        final distance = delta.distance;
        if (distance >= .115) continue;
        final direction = distance < .002
            ? const Offset(1, 0)
            : delta / distance;
        result += direction * (.115 - distance + .008);
        result = Offset(
          result.dx.clamp(.055, .945).toDouble(),
          result.dy.clamp(.075, .925).toDouble(),
        );
        moved = true;
      }
      if (!moved) break;
    }
    return result;
  }

  Future<void> _performMerge(String a, String b) async {
    final recipe = _recipeFor(a, b);
    if (recipe == null) return;
    final pa = _positionOf(a);
    final pb = _positionOf(b);
    final resultPosition = Offset(
      ((pa.dx + pb.dx) / 2).clamp(.08, .92).toDouble(),
      ((pa.dy + pb.dy) / 2).clamp(.10, .90).toDouble(),
    );

    setState(() {
      _draggingId = null;
      _mergeTargetId = null;
      _info = _SurroundInfo(
        title: '正在组合',
        text: '正在确认这两个物品能否产生作用…',
      );
    });
    if (widget.developerPreview) {
      setState(() {
        _consumed.addAll(recipe.consume);
        for (final id in recipe.consume) {
          _visible.remove(id);
          _customPositions.remove(id);
          _revealing.remove(id);
          _collecting.remove(id);
        }
        _visible.add(recipe.result);
        _discovered.add(recipe.result);
        _customPositions[recipe.result] = resultPosition;
        _revealing.add(recipe.result);
        _activeId = recipe.result;
        _info = _SurroundInfo(
          title: '组合成功',
          text: recipe.text,
          consume: recipe.consume,
          keep: recipe.keep,
          created: <String>[recipe.result],
        );
      });
      Future<void>.delayed(const Duration(milliseconds: 150), () {
        if (!mounted) return;
        setState(() => _revealing.remove(recipe.result));
      });
      return;
    }

    try {
      await widget.controller.combineSurroundNodes(a, b);
      if (!mounted) return;
      setState(() {
        _consumed.addAll(recipe.consume);
        _visible.removeAll(recipe.consume);
        for (final id in recipe.consume) {
          _customPositions.remove(id);
          _revealing.remove(id);
          _collecting.remove(id);
        }
        _customPositions[recipe.result] = resultPosition;
        _activeId = recipe.result;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _info = _SurroundInfo(
          title: '组合失败',
          text: widget.controller.surroundingsError.isEmpty
              ? '组合没有成功，请重试。'
              : widget.controller.surroundingsError,
        );
      });
    }
  }

  Future<void> _showTutorial() async {
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black.withOpacity(.45),
      builder: (dialogContext) {
        final screenHeight = MediaQuery.sizeOf(dialogContext).height;
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 380,
              maxHeight: math.min(650.0, screenHeight * .82),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: _SurroundNoBlur(
                filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(.075),
                    border: Border.all(
                      color: Colors.white.withOpacity(.15),
                      width: 1,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 15, 12, 11),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  const Text(
                                    '玩法教程',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: .25,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '探索 · 组合 · 获得',
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(0.5),
                                      fontSize: 9.8,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: .35,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: () => Navigator.of(dialogContext).pop(),
                                borderRadius: BorderRadius.circular(20),
                                child: Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: Colors.black.withOpacity(.15),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 17,
                                    color: Colors.white.withOpacity(0.6),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(height: 1, color: Colors.white.withOpacity(0.1)),
                      Flexible(
                        child: SingleChildScrollView(
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                          child: const Column(
                            children: <Widget>[
                              _SurroundTutorialStep(
                                number: '01',
                                icon: Icons.touch_app_outlined,
                                title: '点击探索',
                                text: '看到带“+”的节点就可以点开，新的物品和可互动位置会逐步出现。',
                                visual: _SurroundTutorialVisual.explore,
                              ),
                              _SurroundTutorialStep(
                                number: '02',
                                icon: Icons.open_with_rounded,
                                title: '拖动组合',
                                text: '拖动物品靠近另一个节点；出现绿色高亮时，松手即可尝试组合。',
                                visual: _SurroundTutorialVisual.merge,
                              ),
                              _SurroundTutorialStep(
                                number: '03',
                                icon: Icons.inventory_2_outlined,
                                title: '拾取成品',
                                text: '可获得的最终成品会变成绿色。点击它，物品就会进入你的背包。',
                                visual: _SurroundTutorialVisual.collect,
                              ),
                              _SurroundTutorialStep(
                                number: '04',
                                icon: Icons.center_focus_weak_rounded,
                                title: '整理画布',
                                text: '节点拖乱了就点右下角归位。它只整理位置，不会清除探索或组合进度。',
                                visual: _SurroundTutorialVisual.arrange,
                                last: true,
                              ),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                        child: SizedBox(
                          width: double.infinity,
                          height: 38,
                          child: Material(
                            color: Colors.white.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(6),
                            child: InkWell(
                              onTap: () => Navigator.of(dialogContext).pop(),
                              borderRadius: BorderRadius.circular(6),
                              child: const Center(
                                child: Text(
                                  '知道了',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: .2,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildRemoteState() {
    final loading = widget.controller.isSurroundingsLoading;
    final error = widget.controller.surroundingsError.trim();
    final available = boolValue(
      widget.controller.surroundingsData['available'] ??
          widget.controller.surroundingsAvailability['available'],
    );
    final reason = stringValue(
      widget.controller.surroundingsData['reason'] ??
          widget.controller.surroundingsAvailability['reason'],
    ).trim();
    final text = loading
        ? '正在观察当前场景…'
        : error.isNotEmpty
            ? error
            : available
                ? '调查内容正在准备。'
                : (reason.isEmpty ? '当前位置暂时没有可调查内容。' : reason);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 310),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (loading)
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: _themeGreen,
                  ),
                )
              else
                Icon(
                  available ? Icons.radar_rounded : Icons.visibility_off_outlined,
                  size: 25,
                  color: Colors.white.withOpacity(0.4),
                ),
              const SizedBox(height: 14),
              Text(
                text,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withOpacity(0.65),
                  fontSize: 14,
                  height: 1.55,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (!loading && error.isNotEmpty) ...<Widget>[
                const SizedBox(height: 14),
                TextButton(
                  onPressed: () => unawaited(
                    widget.controller.loadSurroundings(force: true),
                  ),
                  child: const Text('重新调查', style: TextStyle(color: Colors.white)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final sceneTitle = widget.developerPreview
            ? '海滩边缘'
            : widget.controller.locationTitle.trim().isEmpty
                ? '当前场景'
                : widget.controller.locationTitle.trim();
        final title = sceneTitle;
        final closeAction = widget.onClose ??
            (widget.embedded ? null : () => Navigator.of(context).maybePop());

        final useFogGrid = widget.developerPreview ||
            widget.controller.surroundingsData.isEmpty ||
            boolValue(widget.controller.surroundingsData['grid_mode']);
        
        if (useFogGrid) {
          return _SurroundFogPrototype(
            controller: widget.controller,
            developerPreview: widget.developerPreview,
            previewBattleLauncher: widget.previewBattleLauncher,
            onClose: closeAction,
          );
        }

        // 与世界地图同款的深空滤镜和渐变光效
        return Material(
          color: widget.embedded ? Colors.transparent : Colors.black.withOpacity(0.34),
          child: ClipRect(
            child: _SurroundNoBlur(
              filter: ImageFilter.blur(sigmaX: 3, sigmaY: 3),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (!widget.embedded)
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment(0, -.08),
                          radius: 1.08,
                          colors: <Color>[
                            Color(0x16FFFFFF),
                            Color(0x0FFFFFFF),
                            Color(0x05000000),
                          ],
                          stops: <double>[0, .58, 1],
                        ),
                      ),
                    ),
                  SafeArea(
                    child: LayoutBuilder(
                      builder: (context, viewport) {
                        final compact = viewport.maxWidth < 620;
                        final horizontalInset = compact ? 12.0 : 28.0;
                        final verticalInset = compact ? 14.0 : 28.0;
                        final maxWindowWidth = math.max(0.0, viewport.maxWidth - horizontalInset * 2);
                        final maxWindowHeight = math.max(0.0, viewport.maxHeight - verticalInset * 2);
                        final windowWidth = math.min(760.0, maxWindowWidth);
                        final windowHeight = math.min(
                          compact ? 680.0 : 720.0,
                          maxWindowHeight * (compact ? .94 : .86),
                        );

                        return Center(
                          child: SizedBox(
                            width: windowWidth,
                            height: windowHeight,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: _SurroundNoBlur(
                                filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: Colors.black.withOpacity(0.14),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: Colors.white.withOpacity(0.08),
                                      width: 0.5,
                                    ),
                                    boxShadow: <BoxShadow>[
                                      BoxShadow(
                                        color: Colors.black.withOpacity(0.12),
                                        blurRadius: 18,
                                        offset: const Offset(0, 8),
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    children: <Widget>[
                                      _SurroundingsHeader(
                                        title: title,
                                        onClose: closeAction,
                                      ),
                                      Expanded(
                                        child: _allDefs.isEmpty
                                            ? _buildRemoteState()
                                            : Padding(
                                                padding: EdgeInsets.fromLTRB(
                                                  compact ? 8 : 14,
                                                  compact ? 6 : 10,
                                                  compact ? 8 : 14,
                                                  0,
                                                ),
                                                child: Column(
                                                  children: <Widget>[
                                                    Expanded(
                                                      child: _SurroundStage(
                                                        defs: _allDefs,
                                                        visible: _visible,
                                                        positions: <String, Offset>{
                                                          for (final id in _visible)
                                                            id: _positionOf(id),
                                                        },
                                                        parentOf: _parentOf,
                                                        isExplorable: _isExplorable,
                                                        isExhausted: _isExhausted,
                                                        isDraggable: _isDraggable,
                                                        activeId: _activeId,
                                                        draggingId: _draggingId,
                                                        mergeTargetId: _mergeTargetId,
                                                        revealing: _revealing,
                                                        collecting: _collecting,
                                                        onResetLayout: _resetLayout,
                                                        onTutorial: _showTutorial,
                                                        onTap: _selectNode,
                                                        onDragStart: _beginDrag,
                                                        onDragUpdate: _updateDrag,
                                                        onDragEnd: _finishDrag,
                                                      ),
                                                    ),
                                                    SizedBox(
                                                      height: compact ? 106 : 102,
                                                      child: _SurroundInfoPanel(
                                                        info: _info,
                                                        labelOf: _labelOf,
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
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

enum _FogTileKind {
  empty,
  genericItem,
  normalEnemy,
  eliteEnemy,
  branch,
  stone,
  vine,
  coconutTree,
  bottle,
  scavenge,
  cache,
  hazard,
}

class _FogDrop {
  const _FogDrop({
    required this.name,
    required this.amount,
    required this.quality,
  });

  final String name;
  final int amount;
  final int quality;
}

class _FogTileDef {
  const _FogTileDef({
    required this.kind,
    required this.label,
    required this.text,
    this.quality = 1,
    this.energyBonus = 0,
    this.rare = false,
    this.nodeId = '',
    this.collectible = false,
    this.rewardType = '',
    this.rewardAsset = '',
    this.previewRewardType = '',
    this.previewRewardAmount = 1,
    this.previewRewardAsset = '',
  });

  final _FogTileKind kind;
  final String label;
  final String text;
  final int quality;
  final int energyBonus;
  final bool rare;
  final String nodeId;
  final bool collectible;

  // 地面显示使用的奖励类型 / 图片。真实探索来自 reward_preview；开发者预览直接写入。
  final String rewardType;
  final String rewardAsset;

  // 只用于 developerPreview 的本地奖励演示，不参与真实探索数据。
  final String previewRewardType;
  final int previewRewardAmount;
  final String previewRewardAsset;
}

class _SurroundFogPrototype extends StatefulWidget {
  const _SurroundFogPrototype({
    required this.controller,
    required this.developerPreview,
    this.previewBattleLauncher,
    this.onClose,
    this.embedded = false,
    this.storyStage = false,
    this.movementEnabled = true,
  });

  final NovelGameController controller;
  final bool developerPreview;
  final NovelSurroundingsPreviewBattleLauncher? previewBattleLauncher;
  final VoidCallback? onClose;
  final bool embedded;
  final bool storyStage;
  final bool movementEnabled;

  @override
  State<_SurroundFogPrototype> createState() => _SurroundFogPrototypeState();
}

class _SurroundFogPrototypeState extends State<_SurroundFogPrototype>
    with SingleTickerProviderStateMixin {
  static const int _columns = 6;
  static const int _rows = 6;
  static const int _startIndex = 20;
  static const Color _dangerRed = Colors.white;
  static const Color _rareGold = Colors.white;

  Map<int, _FogTileDef> _tiles = <int, _FogTileDef>{};
  final Map<int, List<_FogDrop>> _lootByTile = <int, List<_FogDrop>>{};
  final Set<int> _revealed = <int>{};
  final Set<int> _searched = <int>{};
  final Map<String, int> _bag = <String, int>{};
  final Map<String, int> _bagQuality = <String, int>{};
  OverlayEntry? _rewardToastEntry;
  int? _scoreOverride;

  int _seed = 0;
  int _coconutBaseReward = 1;
  String _message = '';
  bool _completed = false;
  bool _developerBattleOpening = false;
  String _remoteSceneKey = '';

  // 探索背景与剧情 Storyboard 完全分槽。只缓存 /surroundings 返回的
  // scene_image_url（后端 SceneAnchor），绝不回退到 world.backgroundUrl。
  String _remoteSceneImageUrl = '';
  String _remoteSceneImageStatus = '';
  Timer? _sceneImageRefreshTimer;
  int _sceneImageRefreshAttempts = 0;

  // 走路探索：后台仍使用 6×6 数据坐标，前台完全隐藏网格并以黑暗场景自由移动。
  late final AnimationController _walkTicker;
  Duration _walkLastElapsed = Duration.zero;
  Offset _walkInput = Offset.zero;
  Offset? _walkJoystickCenter;
  Offset _walkJoystickKnobOffset = Offset.zero;
  double _playerWorldX = 0;
  double _playerDepth = .74;
  double _walkWorldWidth = 900;
  double _walkWorldHeight = 760;
  double _walkViewportWidth = 390;
  double _walkViewportHeight = 420;
  List<_WalkTerrainBlob> _walkTerrain = const <_WalkTerrainBlob>[];
  Path? _walkTerrainLandPath;
  List<Path> _walkTerrainContourPaths = const <Path>[];
  final Map<int, Offset> _walkTilePointCache = <int, Offset>{};
  Duration _walkLastDiscoveryCheck = Duration.zero;
  bool _didPrecacheWalkAssets = false;
  int _walkTerrainSeed = -1;
  double _walkTerrainWidth = 0;
  double _walkTerrainHeight = 0;
  bool _walkLayoutReady = false;
  bool _playerFacingLeft = false;
  bool _playerMoving = false;
  Uint8List? _previewBackgroundBytes;
  Uint8List? _previewPortraitBytes;
  final Set<int> _walkSensed = <int>{};

  // 手机端：场景本身用拖动手势驱动浮动摇杆，而可拾取物也要接收点击。
  // 用原始 Pointer 记录当前物品触摸，避免轻微手抖让父级 Pan 手势抢走 onTap。
  int? _walkObjectPointerId;
  int? _walkObjectPointerIndex;
  Offset? _walkObjectPointerStart;
  bool _walkObjectPointerMoved = false;

  // 地图背景只在真正识别为拖动后才显示浮动摇杆。
  // 物品触摸会额外屏蔽当前 pointer sequence，避免拾取点击把摇杆中心搬到物品位置。
  Offset? _walkJoystickPendingCenter;
  bool _walkSuppressJoystickForObjectGesture = false;

  bool get _remote => !widget.developerPreview;

  @override
  void initState() {
    super.initState();
    _walkTicker = AnimationController(
      vsync: this,
      duration: const Duration(hours: 1),
    )
      ..addListener(_tickWalk)
      ..repeat();
    if (_remote) {
      widget.controller.addListener(_handleRemoteChanged);
      _syncRemote();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        // Exploration is a scene-bound surface. Always refresh once on entry so stale
        // surroundingsData from a previous scene/app version cannot suppress the current
        // SceneAnchor payload. Controller-side force still deduplicates/serializes requests.
        unawaited(widget.controller.loadSurroundings(force: true));
      });
    } else {
      _startNewRun();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didPrecacheWalkAssets) return;
    _didPrecacheWalkAssets = true;
    for (final asset in const <String>[
      'assets/images/xing.webp',
      'assets/images/gift.webp',
      'assets/images/lucky_card.webp',
      'assets/images/skill_book.webp',
      'assets/images/cat_eye_stone.webp',
      'assets/images/enhance_stone.webp',
      'assets/images/blind_box.webp',
    ]) {
      unawaited(
        precacheImage(
          AssetImage(asset),
          context,
          onError: (_, __) {},
        ),
      );
    }
  }

  @override
  void dispose() {
    _rewardToastEntry?.remove();
    _rewardToastEntry = null;
    _sceneImageRefreshTimer?.cancel();
    _sceneImageRefreshTimer = null;
    _walkTicker
      ..removeListener(_tickWalk)
      ..dispose();
    if (_remote) widget.controller.removeListener(_handleRemoteChanged);
    super.dispose();
  }

  void _handleRemoteChanged() {
    if (!mounted) return;
    setState(_syncRemote);
  }

  void _syncSceneImageRefresh() {
    _sceneImageRefreshTimer?.cancel();
    _sceneImageRefreshTimer = null;

    if (!_remote) return;

    final waitingForAnchor = _remoteSceneImageStatus == 'generating' ||
        _remoteSceneImageStatus == 'missing';
    if (!waitingForAnchor) {
      if (_remoteSceneImageStatus == 'ready') {
        _sceneImageRefreshAttempts = 0;
      }
      return;
    }
    if (_sceneImageRefreshAttempts >= 10) return;

    // SceneAnchor runs independently from Storyboard. Poll only while the pure scene asset is
    // pending. On same-scene regeneration we may keep the previous pure scene image until the
    // replacement is ready, but we never substitute a storyboard frame.
    _sceneImageRefreshTimer = Timer(const Duration(milliseconds: 1400), () {
      if (!mounted) return;
      _sceneImageRefreshAttempts += 1;
      unawaited(widget.controller.loadSurroundings(force: true));
    });
  }

  void _syncRemote() {
    final payload = widget.controller.surroundingsData;
    final availability = widget.controller.surroundingsAvailability;
    final availabilitySceneKey = stringValue(availability['scene_key']).trim();
    final payloadSceneKey = stringValue(payload['scene_key']).trim();
    final payloadMatchesAvailability = availabilitySceneKey.isEmpty ||
        payloadSceneKey.isEmpty ||
        availabilitySceneKey == payloadSceneKey;

    // Availability is only a lightweight bootstrap. Once the full payload for the SAME
    // scene arrives, it is newer and must win. The scene-key guard above already prevents a
    // stale previous-scene payload from leaking into the new scene.
    final visualPayload = <String, dynamic>{
      ...availability,
      if (payloadMatchesAvailability) ...payload,
    };

    final nextSceneKey = stringValue(visualPayload['scene_key']).trim();
    final sceneChanged = nextSceneKey.isNotEmpty && nextSceneKey != _remoteSceneKey;
    if (sceneChanged) {
      _remoteSceneImageUrl = '';
      _remoteSceneImageStatus = '';
      _sceneImageRefreshAttempts = 0;
      _sceneImageRefreshTimer?.cancel();
      _sceneImageRefreshTimer = null;
    }
    if (nextSceneKey.isNotEmpty) {
      _remoteSceneKey = nextSceneKey;
    }

    final hasSceneImageField = visualPayload.containsKey('scene_image_url');
    final incomingSceneImageUrl =
        stringValue(visualPayload['scene_image_url']).trim();
    final incomingSceneImageStatus =
        stringValue(visualPayload['scene_image_status']).trim().toLowerCase();
    if (incomingSceneImageUrl.isNotEmpty) {
      _remoteSceneImageUrl = incomingSceneImageUrl;
    } else if (hasSceneImageField && sceneChanged) {
      // A real scene switch must never leak the previous location into exploration.
      _remoteSceneImageUrl = '';
    }
    if (incomingSceneImageStatus.isNotEmpty) {
      _remoteSceneImageStatus = incomingSceneImageStatus;
    }
    _syncSceneImageRefresh();

    if (payload.isEmpty) {
      _message = widget.controller.isSurroundingsLoading
          ? '正在生成当前场景的探索内容…'
          : '当前探索内容尚未载入。';
      return;
    }

    final incomingSeed = intValue(payload['scene_seed']);

    // 同一个场景内保持走路地图的 seed 稳定。
    // 部分状态刷新可能暂时缺少 scene_seed，或返回不同 seed；如果每次都覆盖，
    // 地形和物体位置会整张重排，随后角色会像“从另一侧穿过去”一样瞬移。
    if (sceneChanged || _seed == 0) {
      _seed = incomingSeed;
    }
    _tiles = _generateRemoteMap(payload);
    _revealed
      ..clear()
      ..addAll((payload['grid_revealed'] is List
              ? payload['grid_revealed'] as List
              : const <dynamic>[20])
          .map(intValue));
    // 自由走路不在本地预扣体力；真正的格子 reveal 仍由后端 grid_energy 权威校验。
    _completed = stringValue(payload['status']) == 'exhausted';
    if (sceneChanged) {
      _bag.clear();
      _bagQuality.clear();
      _walkLayoutReady = false;
      _playerWorldX = 0;
      _walkInput = Offset.zero;
      _walkJoystickCenter = null;
      _walkJoystickKnobOffset = Offset.zero;
      _walkSensed.clear();
    }
    _searched.clear();
    final resolved = (payload['resolved_encounters'] is List
            ? payload['resolved_encounters'] as List
            : const <dynamic>[])
        .map(stringValue)
        .toSet();
    final claimed = (payload['claimed'] is List
            ? payload['claimed'] as List
            : const <dynamic>[])
        .map(stringValue)
        .toSet();
    final consumed = (payload['consumed'] is List
            ? payload['consumed'] as List
            : const <dynamic>[])
        .map(stringValue)
        .toSet();
    for (final entry in _tiles.entries) {
      if (resolved.contains(entry.value.nodeId) ||
          claimed.contains(entry.value.nodeId) ||
          consumed.contains(entry.value.nodeId)) {
        _searched.add(entry.key);
      }
    }
    final eventText = stringValue(asJsonMap(payload['event'])['text']).trim();
    _message = eventText.isNotEmpty
        ? eventText
        : stringValue(payload['goal'], '在场景中自由走动，靠近后直接发现周围内容。');
  }

  Map<int, _FogTileDef> _generateRemoteMap(JsonMap payload) {
    final layout = payload['grid_layout'] is List
        ? payload['grid_layout'] as List
        : const <dynamic>[];
    final nodeMap = <String, JsonMap>{};
    for (final raw in payload['grid_nodes'] is List
        ? payload['grid_nodes'] as List
        : const <dynamic>[]) {
      final node = asJsonMap(raw);
      final id = stringValue(node['id']).trim();
      if (id.isNotEmpty) nodeMap[id] = node;
    }
    final result = <int, _FogTileDef>{};
    for (var index = 0; index < math.min(36, layout.length); index++) {
      final id = stringValue(layout[index]).trim();
      final node = nodeMap[id];
      if (id.isEmpty || node == null) continue;
      final encounter = asJsonMap(node['encounter']);
      final reward = asJsonMap(node['reward_preview']);
      final tier = stringValue(encounter['tier']).trim();
      final nodeType = stringValue(node['type']).trim();
      final kind = encounter.isNotEmpty
          ? (tier == 'elite'
              ? _FogTileKind.eliteEnemy
              : _FogTileKind.normalEnemy)
          : nodeType == 'container'
              ? _FogTileKind.scavenge
              : _FogTileKind.genericItem;
      final rewardType = stringValue(reward['item_type']).trim().toLowerCase();
      result[index] = _FogTileDef(
        kind: kind,
        label: encounter.isNotEmpty
            ? stringValue(encounter['name'], stringValue(node['label'], id))
            : stringValue(node['label'], id),
        text: stringValue(node['text']),
        quality: intValue(encounter['quality'] ?? reward['quality'], 1),
        rare: tier == 'elite' || nodeType == 'product',
        nodeId: id,
        collectible: boolValue(node['collectible']),
        rewardType: rewardType,
        rewardAsset: _surroundRewardAsset(rewardType),
      );
    }
    return result;
  }

  int _newSeed() {
    final now = DateTime.now().microsecondsSinceEpoch;
    return (now ^ identityHashCode(this) ^ math.Random().nextInt(0x3fffffff)) &
        0x7fffffff;
  }

  void _startNewRun({int? seed}) {
    _seed = seed ?? _newSeed();
    _lootByTile.clear();
    _tiles = _generateMap(_seed);
    _revealed
      ..clear()
      ..add(_startIndex);
    _searched.clear();
    _bag.clear();
    _bagQuality.clear();
    _completed = false;
    _walkLayoutReady = false;
    _playerWorldX = 0;
    _walkInput = Offset.zero;
    _walkJoystickCenter = null;
    _walkJoystickKnobOffset = Offset.zero;
    _walkSensed.clear();
    _coconutBaseReward = 1 + math.Random(_seed ^ 0x5F3759DF).nextInt(2);
    _message = '自由探索。走近后会直接看见物品、搜刮点、危险或敌人。';
  }

  int _quality(math.Random random, {int min = 1, int max = 6}) {
    return min + random.nextInt(max - min + 1);
  }

  List<_FogDrop> _makeScavengeLoot(math.Random random, {bool rare = false}) {
    final normalPool = <String>[
      '木枝',
      '石片',
      '藤条',
      '布条',
      '生锈铁片',
      '贝壳碎片',
      '干粮碎包',
    ];
    final rarePool = <String>[
      '旧银币',
      '防水火柴',
      '密封干粮',
      '海蓝饰片',
      '旧式指南针',
    ];

    final count = rare ? 1 + random.nextInt(2) : 1 + random.nextInt(3);
    final drops = <_FogDrop>[];
    for (var i = 0; i < count; i++) {
      final pool = rare && i == 0 ? rarePool : normalPool;
      final name = pool[random.nextInt(pool.length)];
      drops.add(
        _FogDrop(
          name: name,
          amount: name == '旧银币' ? 1 + random.nextInt(2) : 1,
          quality: rare && i == 0
              ? _quality(random, min: 6, max: 9)
              : _quality(random, min: 1, max: rare ? 7 : 5),
        ),
      );
    }
    return drops;
  }

  Map<int, _FogTileDef> _generateMap(int seed) {
    final random = math.Random(seed);
    final used = <int>{_startIndex};
    final result = <int, _FogTileDef>{};
    final all = List<int>.generate(_rows * _columns, (index) => index)
      ..remove(_startIndex);

    int pick(
      bool Function(int index) test, {
      List<int> avoid = const <int>[],
      int minDistanceFromAvoid = 0,
    }) {
      final candidates = all.where((index) {
        if (used.contains(index) || !test(index)) return false;
        if (minDistanceFromAvoid > 0 &&
            avoid.any(
              (other) => _gridDistance(index, other) < minDistanceFromAvoid,
            )) {
          return false;
        }
        return true;
      }).toList()
        ..shuffle(random);
      if (candidates.isEmpty) {
        final fallback = all.where((index) => !used.contains(index)).toList()
          ..shuffle(random);
        final chosen = fallback.first;
        used.add(chosen);
        return chosen;
      }
      final chosen = candidates.first;
      used.add(chosen);
      return chosen;
    }

    final tree = pick((index) => _gridDistance(index, _startIndex) >= 3);
    final branch = pick((index) => _gridDistance(index, _startIndex) <= 2);
    final stone = pick(
      (index) => _gridDistance(index, _startIndex) <= 3,
      avoid: <int>[branch],
      minDistanceFromAvoid: 2,
    );
    final vine = pick(
      (index) => _gridDistance(index, _startIndex) >= 2 &&
          _gridDistance(index, _startIndex) <= 3,
      avoid: <int>[branch, stone],
      minDistanceFromAvoid: 2,
    );
    final scavengeA = pick(
      (index) => _gridDistance(index, _startIndex) >= 1 &&
          _gridDistance(index, _startIndex) <= 3,
      avoid: <int>[branch, stone, vine],
      minDistanceFromAvoid: 1,
    );
    final scavengeB = pick(
      (index) => _gridDistance(index, _startIndex) >= 2,
      avoid: <int>[scavengeA, tree],
      minDistanceFromAvoid: 2,
    );
    final cache = pick(
      (index) => _gridDistance(index, _startIndex) >= 3,
      avoid: <int>[tree, scavengeB],
      minDistanceFromAvoid: 2,
    );
    final bottle = pick(
      (index) => _gridDistance(index, _startIndex) >= 2,
      avoid: <int>[cache],
      minDistanceFromAvoid: 2,
    );
    final extraBranch = pick(
      (index) => _gridDistance(index, _startIndex) >= 2,
      avoid: <int>[branch],
      minDistanceFromAvoid: 2,
    );

    result[branch] = _FogTileDef(
      kind: _FogTileKind.branch,
      label: '干燥长枝',
      text: '一根晒得很干的长枝，长度刚好可以加工成工具。',
      quality: _quality(random, min: 2, max: 5),
    );
    result[stone] = _FogTileDef(
      kind: _FogTileKind.stone,
      label: '尖锐石片',
      text: '边缘很锋利，也许能拿来加工木材。',
      quality: _quality(random, min: 2, max: 5),
    );
    result[vine] = _FogTileDef(
      kind: _FogTileKind.vine,
      label: '柔韧藤条',
      text: '被海风吹干的藤条依然很结实，适合捆扎。',
      quality: _quality(random, min: 2, max: 5),
    );
    result[tree] = const _FogTileDef(
      kind: _FogTileKind.coconutTree,
      label: '低矮椰树',
      text: '树冠上挂着成熟椰子，但徒手够不到。',
    );
    result[bottle] = _FogTileDef(
      kind: _FogTileKind.bottle,
      label: '漂流瓶',
      text: '瓶口被蜡封住了，里面似乎塞着一张纸。',
      quality: _quality(random, min: 3, max: 6),
    );
    result[extraBranch] = _FogTileDef(
      kind: _FogTileKind.branch,
      label: '短木枝',
      text: '一截干木枝，可以作为备用材料。',
      quality: _quality(random, min: 1, max: 4),
    );

    final normalScavengeLabels = <String>[
      '漂流物堆',
      '破布包',
      '潮线杂物',
      '搁浅木箱',
    ]..shuffle(random);
    result[scavengeA] = _FogTileDef(
      kind: _FogTileKind.scavenge,
      label: normalScavengeLabels[0],
      text: '这里堆着一些被潮水留下的东西，也许能翻出可用物资。',
    );
    result[scavengeB] = _FogTileDef(
      kind: _FogTileKind.scavenge,
      label: normalScavengeLabels[1],
      text: '表面看起来很普通，但里面可能混着还能利用的东西。',
    );
    _lootByTile[scavengeA] = _makeScavengeLoot(random);
    _lootByTile[scavengeB] = _makeScavengeLoot(random);

    final rareLabels = <String>[
      '半埋木匣',
      '破损补给箱',
      '冲上海滩的密封包',
      '贝壳堆下的暗匣',
    ]..shuffle(random);
    result[cache] = _FogTileDef(
      kind: _FogTileKind.cache,
      label: rareLabels.first,
      text: '这处搜刮点保存得异常完整，里面很可能有更好的东西。',
      energyBonus: 2 + random.nextInt(2),
      rare: true,
    );
    _lootByTile[cache] = _makeScavengeLoot(random, rare: true);

    final hazardA = pick(
      (index) => _gridDistance(index, _startIndex) >= 2,
      avoid: <int>[branch, stone, vine],
      minDistanceFromAvoid: 1,
    );
    final hazardB = pick(
      (index) => _gridDistance(index, _startIndex) >= 3,
      avoid: <int>[hazardA, tree],
      minDistanceFromAvoid: 2,
    );
    result[hazardA] = const _FogTileDef(
      kind: _FogTileKind.hazard,
      label: '礁石缝',
      text: '脚下一滑，尖锐礁石逼得你绕路。',
    );
    result[hazardB] = const _FogTileDef(
      kind: _FogTileKind.hazard,
      label: '寄居蟹群',
      text: '你惊动了一群寄居蟹，只能退开重新找路。',
    );

    final normalEnemyA = pick(
      (index) => _gridDistance(index, _startIndex) >= 2,
      avoid: <int>[hazardA, hazardB],
      minDistanceFromAvoid: 1,
    );
    final normalEnemyB = pick(
      (index) => _gridDistance(index, _startIndex) >= 2,
      avoid: <int>[normalEnemyA],
      minDistanceFromAvoid: 2,
    );
    final eliteEnemy = pick(
      (index) => _gridDistance(index, _startIndex) >= 3,
      avoid: <int>[normalEnemyA, normalEnemyB],
      minDistanceFromAvoid: 2,
    );
    result[normalEnemyA] = const _FogTileDef(
      kind: _FogTileKind.normalEnemy,
      label: '流浪鬣狗',
      text: '开发者预览普通敌人。',
      quality: 2,
    );
    result[normalEnemyB] = const _FogTileDef(
      kind: _FogTileKind.normalEnemy,
      label: '流浪鬣狗',
      text: '开发者预览普通敌人。',
      quality: 1,
    );
    result[eliteEnemy] = const _FogTileDef(
      kind: _FogTileKind.eliteEnemy,
      label: '巨型潮蜥',
      text: '开发者预览高级敌人。',
      quality: 5,
      rare: true,
    );

    // 开发者专用：固定放入稀有探索奖励，方便不等随机概率就直接检查正式 UI。
    final previewSkillBook = pick(
      (index) => _gridDistance(index, _startIndex) <= 3,
      avoid: <int>[branch, stone, vine],
      minDistanceFromAvoid: 1,
    );
    final previewGift = pick(
      (index) => _gridDistance(index, _startIndex) <= 3,
      avoid: <int>[previewSkillBook],
      minDistanceFromAvoid: 1,
    );
    final previewLuckyCard = pick(
      (index) => _gridDistance(index, _startIndex) >= 2,
      avoid: <int>[previewGift],
      minDistanceFromAvoid: 1,
    );
    final previewBlindBox = pick(
      (index) => _gridDistance(index, _startIndex) >= 2,
      avoid: <int>[previewSkillBook, previewLuckyCard],
      minDistanceFromAvoid: 1,
    );
    final previewScore = pick(
      (index) => _gridDistance(index, _startIndex) >= 1,
      avoid: <int>[previewBlindBox],
      minDistanceFromAvoid: 1,
    );

    result[previewSkillBook] = const _FogTileDef(
      kind: _FogTileKind.genericItem,
      label: '技能书',
      text: '开发者奖励测试：技能书 ×1。',
      rare: true,
      rewardType: 'skill_book',
      rewardAsset: 'assets/images/skill_book.webp',
      previewRewardType: 'skill_book',
      previewRewardAmount: 1,
      previewRewardAsset: 'assets/images/skill_book.webp',
    );
    result[previewGift] = const _FogTileDef(
      kind: _FogTileKind.genericItem,
      label: '鲜花',
      text: '开发者奖励测试：鲜花 ×1。',
      rare: true,
      rewardType: 'gift',
      rewardAsset: 'assets/images/gift.webp',
      previewRewardType: 'gift',
      previewRewardAmount: 1,
      previewRewardAsset: 'assets/images/gift.webp',
    );
    result[previewLuckyCard] = const _FogTileDef(
      kind: _FogTileKind.genericItem,
      label: '幸运草',
      text: '开发者奖励测试：幸运草 ×1。',
      rare: true,
      rewardType: 'lucky_card',
      rewardAsset: 'assets/images/lucky_card.webp',
      previewRewardType: 'lucky_card',
      previewRewardAmount: 1,
      previewRewardAsset: 'assets/images/lucky_card.webp',
    );
    result[previewBlindBox] = const _FogTileDef(
      kind: _FogTileKind.genericItem,
      label: '福袋',
      text: '开发者奖励测试：触发正式福袋刮刮卡。',
      rare: true,
      rewardType: 'blind_box',
      rewardAsset: 'assets/images/blind_box.webp',
      previewRewardType: 'blind_box',
      previewRewardAmount: 1,
      previewRewardAsset: 'assets/images/blind_box.webp',
    );
    result[previewScore] = const _FogTileDef(
      kind: _FogTileKind.genericItem,
      label: '星块 ×8',
      text: '开发者奖励测试：星块 ×8。',
      rare: true,
      rewardType: 'score',
      rewardAsset: 'assets/images/xing.webp',
      previewRewardType: 'score',
      previewRewardAmount: 8,
      previewRewardAsset: 'assets/images/xing.webp',
    );

    return result;
  }

  _FogTileDef _tileAt(int index) {
    return _tiles[index] ??
        const _FogTileDef(
          kind: _FogTileKind.empty,
          label: '空地',
          text: '这里暂时没有发现可以带走的东西。',
        );
  }

  int _rowOf(int index) => index ~/ _columns;
  int _columnOf(int index) => index % _columns;

  int _gridDistance(int a, int b) {
    return math.max(
      (_rowOf(a) - _rowOf(b)).abs(),
      (_columnOf(a) - _columnOf(b)).abs(),
    );
  }

  Iterable<int> _neighbors(int index) sync* {
    final row = _rowOf(index);
    final col = _columnOf(index);
    for (var dr = -1; dr <= 1; dr++) {
      for (var dc = -1; dc <= 1; dc++) {
        if (dr == 0 && dc == 0) continue;
        final nr = row + dr;
        final nc = col + dc;
        if (nr < 0 || nr >= _rows || nc < 0 || nc >= _columns) continue;
        yield nr * _columns + nc;
      }
    }
  }

  bool _isFrontier(int index) {
    if (_revealed.contains(index)) return false;
    return _neighbors(index).any(_revealed.contains);
  }

  bool _isInteresting(_FogTileKind kind) {
    return kind == _FogTileKind.genericItem ||
        kind == _FogTileKind.branch ||
        kind == _FogTileKind.stone ||
        kind == _FogTileKind.vine ||
        kind == _FogTileKind.coconutTree ||
        kind == _FogTileKind.bottle ||
        kind == _FogTileKind.scavenge ||
        kind == _FogTileKind.cache;
  }

  int _nearbyInterest(int index) {
    return _neighbors(index)
        .where((other) =>
            !_revealed.contains(other) && _isInteresting(_tileAt(other).kind))
        .length;
  }

  int _nearbyDanger(int index) {
    return _neighbors(index)
        .where((other) =>
            !_revealed.contains(other) &&
            (_tileAt(other).kind == _FogTileKind.hazard ||
                _tileAt(other).kind == _FogTileKind.normalEnemy ||
                _tileAt(other).kind == _FogTileKind.eliteEnemy))
        .length;
  }

  bool get _hasHook => (_bag['简易椰钩'] ?? 0) > 0;
  int get _hookQuality => _bagQuality['简易椰钩'] ?? 1;
  int get _foundCount => _searched.length;
  bool get _canCraftSharpStick => (_bag['木枝'] ?? 0) > 0 && (_bag['石片'] ?? 0) > 0;
  bool get _canCraftHook => (_bag['削尖长棍'] ?? 0) > 0 && (_bag['藤条'] ?? 0) > 0;

  List<JsonMap> get _remoteRecipes => (widget.controller.surroundingsData['recipes']
              is List
          ? widget.controller.surroundingsData['recipes'] as List
          : const <dynamic>[])
      .map(asJsonMap)
      .where((recipe) => recipe.isNotEmpty)
      .toList();

  Set<String> get _remoteVisible =>
      (widget.controller.surroundingsData['visible'] is List
              ? widget.controller.surroundingsData['visible'] as List
              : const <dynamic>[])
          .map(stringValue)
          .where((id) => id.isNotEmpty)
          .toSet();

  JsonMap? get _availableRemoteRecipe {
    if (!_remote) return null;
    final visible = _remoteVisible;
    for (final recipe in _remoteRecipes) {
      final a = stringValue(recipe['a']).trim();
      final b = stringValue(recipe['b']).trim();
      final result = stringValue(recipe['result']).trim();
      if (a.isNotEmpty && b.isNotEmpty && result.isNotEmpty &&
          visible.contains(a) && visible.contains(b) &&
          !visible.contains(result)) {
        return recipe;
      }
    }
    return null;
  }

  bool _isRemoteRecipeInput(String nodeId) {
    if (!_remote || nodeId.isEmpty) return false;
    return _remoteRecipes.any((recipe) =>
        stringValue(recipe['a']) == nodeId ||
        stringValue(recipe['b']) == nodeId);
  }

  String _remoteNodeLabel(String nodeId) {
    for (final tile in _tiles.values) {
      if (tile.nodeId == nodeId) return tile.label;
    }
    return nodeId;
  }

  String? get _availableCraftResult {
    if (_remote) {
      final recipe = _availableRemoteRecipe;
      if (recipe == null) return null;
      return _remoteNodeLabel(stringValue(recipe['result']));
    }
    if (!_hasHook && _canCraftHook) return '简易椰钩';
    if (!_hasHook && _canCraftSharpStick) return '削尖长棍';
    return null;
  }

  List<String> get _availableCraftInputs {
    if (_remote) {
      final recipe = _availableRemoteRecipe;
      if (recipe == null) return const <String>[];
      return <String>[
        _remoteNodeLabel(stringValue(recipe['a'])),
        _remoteNodeLabel(stringValue(recipe['b'])),
      ];
    }
    return switch (_availableCraftResult) {
      '简易椰钩' => const <String>['削尖长棍', '藤条'],
      '削尖长棍' => const <String>['木枝', '石片'],
      _ => const <String>[],
    };
  }

  String get _availableCraftSummary {
    final result = _availableCraftResult;
    final inputs = _availableCraftInputs;
    if (result == null || inputs.length != 2) return '';
    return '${inputs[0]} + ${inputs[1]} → $result';
  }

  void _craftAvailableRecipe() {
    if (_remote) {
      final recipe = _availableRemoteRecipe;
      if (recipe != null) unawaited(_combineRemoteRecipe(recipe));
      return;
    }
    final result = _availableCraftResult;
    if (result == null) return;
    setState(() {
      if (result == '削尖长棍') {
        final resultQuality = _craftedQuality('木枝', '石片', bonus: 1);
        if (_consumeItem('木枝') && _consumeItem('石片')) {
          _addItem('削尖长棍', quality: resultQuality);
          _message = _canCraftHook
              ? '制作完成：获得「削尖长棍」· ${_qualityLabel(resultQuality)}。✦ 已可继续制作「简易椰钩」。'
              : '制作完成：获得「削尖长棍」· ${_qualityLabel(resultQuality)}。搜到藤条后会自动提示下一步制作。';
        }
        return;
      }
      if (result == '简易椰钩') {
        final resultQuality = _craftedQuality('削尖长棍', '藤条', bonus: 1);
        if (_consumeItem('削尖长棍') && _consumeItem('藤条')) {
          _addItem('简易椰钩', quality: resultQuality);
          _message = '制作完成：获得「简易椰钩」· ${_qualityLabel(resultQuality)}！靠近椰子树后即可直接互动。';
        }
      }
    });
  }

  String _craftHintAfterPickup() {
    final summary = _availableCraftSummary;
    return summary.isEmpty ? '' : ' ✦ 已发现可制作：$summary。';
  }

  void _reset() {
    if (_remote) {
      unawaited(widget.controller.loadSurroundings(force: true));
      return;
    }
    setState(() => _startNewRun());
  }

  void _tapTile(int index) {
    if (_developerBattleOpening) return;
    if (_remote) {
      unawaited(_tapRemoteTile(index));
      return;
    }
    if (!_revealed.contains(index)) {
      setState(() {
        _revealed.add(index);
        _walkSensed.add(index);
      });
    }
    _interactWithRevealed(index);
  }

  JsonMap _developerBlindBoxReveal(int tileIndex) {
    // 每次重置开发者探索都会换 seed，因此福袋结果会在五档奖池间轮换，
    // 方便连续测试星块 / 幸运草 / 鲜花 / 技能书 / 幸运草×2 的展示。
    final pick = ((_seed ^ (tileIndex * 97)) & 0x7fffffff) % 5;
    return switch (pick) {
      0 => <String, dynamic>{
          'name': '星块',
          'item_type': 'score',
          'type': 'score',
          'score': 8,
          'quantity': 8,
          'image_asset': 'assets/images/xing.webp',
        },
      1 => <String, dynamic>{
          'name': '幸运草',
          'item_type': 'lucky_card',
          'type': 'lucky_card',
          'quantity': 1,
          'image_asset': 'assets/images/lucky_card.webp',
        },
      2 => <String, dynamic>{
          'name': '鲜花',
          'item_type': 'gift',
          'type': 'gift',
          'quantity': 1,
          'image_asset': 'assets/images/gift.webp',
        },
      3 => <String, dynamic>{
          'name': '技能书',
          'item_type': 'skill_book',
          'type': 'skill_book',
          'quantity': 1,
          'image_asset': 'assets/images/skill_book.webp',
        },
      _ => <String, dynamic>{
          'name': '幸运草',
          'item_type': 'lucky_card',
          'type': 'lucky_card',
          'quantity': 2,
          'image_asset': 'assets/images/lucky_card.webp',
        },
    };
  }

  Future<void> _previewDeveloperSpecialReward(
    int index,
    _FogTileDef tile,
  ) async {
    final rewardType = tile.previewRewardType.trim().toLowerCase();
    if (rewardType.isEmpty || _searched.contains(index)) return;
    final amount = math.max(1, tile.previewRewardAmount);

    if (rewardType == 'blind_box') {
      final reveal = _developerBlindBoxReveal(index);
      setState(() {
        _searched.add(index);
        _message = '开发者预览：发现「福袋」！刮开约 40% 查看奖励。（不写入存档）';
      });
      _showRemoteRewardToast(
        text: '发现 福袋 ×1',
        rewardType: 'blind_box',
      );
      await _showSurroundBlindBoxScratch(
        context,
        widget.controller,
        <String, dynamic>{
          'name': '福袋',
          'item_type': 'blind_box',
          'type': 'blind_box',
          'quantity': 1,
          'reveal': reveal,
        },
      );
      if (!mounted) return;
      final revealName = stringValue(reveal['name'], '神秘奖励');
      final revealAmount = intValue(reveal['score'] ?? reveal['quantity'], 1);
      setState(() {
        _message = '福袋刮奖预览：$revealName ×$revealAmount。（开发者预览，不写入存档）';
      });
      return;
    }

    setState(() {
      _searched.add(index);
      _message = '开发者奖励预览：${tile.label}${amount > 1 ? ' ×$amount' : ''}。（不写入存档）';
    });
    _showRemoteRewardToast(
      text: rewardType == 'score'
          ? '获得 星块 ×$amount'
          : '获得 ${tile.label}${amount > 1 ? ' ×$amount' : ''}',
      assetPath: tile.previewRewardAsset,
      rewardType: rewardType,
    );
  }

  Future<void> _openDeveloperBattle(int index, _FogTileDef tile) async {
    final launcher = widget.previewBattleLauncher;
    if (launcher == null || _developerBattleOpening) {
      if (launcher == null) {
        setState(() => _message = '当前开发者入口尚未接入战斗页面。');
      }
      return;
    }

    setState(() {
      _developerBattleOpening = true;
      _message = '正在进入与「${tile.label}」的战斗…';
    });
    try {
      final outcome = await launcher(
        enemyName: tile.label,
        quality: tile.quality,
        elite: tile.kind == _FogTileKind.eliteEnemy,
      );
      if (!mounted) return;
      setState(() {
        switch (outcome) {
          case 'victory':
            _searched.add(index);
            _message = '战斗胜利：「${tile.label}」已处理。本次测试不产生掉落。';
            break;
          case 'defeat':
            _message = '战斗失败。「${tile.label}」仍可再次挑战。';
            break;
          case 'escaped':
            _message = '已从测试战斗中逃跑。「${tile.label}」仍可再次挑战。';
            break;
          default:
            _message = '已退出测试战斗。「${tile.label}」仍可再次挑战。';
        }
      });
    } finally {
      if (mounted) setState(() => _developerBattleOpening = false);
    }
  }

  Future<void> _combineRemoteRecipe(JsonMap recipe) async {
    if (widget.controller.isSurroundingsActionRunning) return;
    final a = stringValue(recipe['a']).trim();
    final b = stringValue(recipe['b']).trim();
    if (a.isEmpty || b.isEmpty) return;
    setState(() => _message = '正在组合「${_remoteNodeLabel(a)}」与「${_remoteNodeLabel(b)}」…');
    try {
      final payload = await widget.controller.combineSurroundNodes(a, b);
      if (!mounted) return;
      final event = asJsonMap(payload['event']);
      setState(() {
        _message = stringValue(event['text'], '组合成功，新的物品格已经出现。');
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _message = widget.controller.surroundingsError.trim().isEmpty
            ? '组合失败，请重试。'
            : widget.controller.surroundingsError.trim();
      });
    }
  }

  bool _remoteNodeIsVisible(String nodeId) {
    final cleanNodeId = nodeId.trim();
    if (cleanNodeId.isEmpty) return false;
    final rawVisible = widget.controller.surroundingsData['visible'];
    if (rawVisible is! List) return false;
    return rawVisible.any(
      (value) => stringValue(value).trim() == cleanNodeId,
    );
  }

  Future<void> _revealRemotePathTo(int targetIndex) async {
    if (_revealed.contains(targetIndex)) return;

    final revealed = Set<int>.of(_revealed);
    if (revealed.isEmpty) revealed.add(_startIndex);

    var current = revealed.reduce((best, candidate) {
      final bestDistance = _gridDistance(best, targetIndex);
      final candidateDistance = _gridDistance(candidate, targetIndex);
      return candidateDistance < bestDistance ? candidate : best;
    });

    final newlyRevealed = <int>[];
    while (current != targetIndex) {
      final currentRow = _rowOf(current);
      final currentColumn = _columnOf(current);
      final targetRow = _rowOf(targetIndex);
      final targetColumn = _columnOf(targetIndex);
      final rowStep = targetRow == currentRow
          ? 0
          : targetRow > currentRow
              ? 1
              : -1;
      final columnStep = targetColumn == currentColumn
          ? 0
          : targetColumn > currentColumn
              ? 1
              : -1;
      final nextIndex =
          (currentRow + rowStep) * _columns + currentColumn + columnStep;

      if (!revealed.contains(nextIndex)) {
        await widget.controller.investigateSurroundNode('grid_$nextIndex');
        if (!mounted) return;
        revealed.add(nextIndex);
        newlyRevealed.add(nextIndex);
      }
      current = nextIndex;
    }

    if (newlyRevealed.isNotEmpty && mounted) {
      setState(() {
        _revealed.addAll(newlyRevealed);
        _walkSensed.addAll(newlyRevealed);
      });
    }
  }

  Future<void> _tapRemoteTile(int index) async {
    if (widget.controller.isSurroundingsActionRunning) return;

    if (index == _startIndex) {
      setState(() => _message = '这里是探索起点。继续向场景深处走动。');
      return;
    }

    var tile = _tileAt(index);

    // `visible` 是后端对节点“当前可交互”的权威状态；`grid_revealed` 只是
    // 格子揭露进度。已经 visible 的奖励/遭遇直接进入对应动作，避免在真正
    // claim / encounter 前重复 investigate。尚未 visible 的目标则把玩家实际
    // 已走过的探索进度按连续格子路径同步给后端，满足其 frontier 校验。
    final nodeAlreadyVisible = _remoteNodeIsVisible(tile.nodeId);
    if (!_revealed.contains(index)) {
      if (nodeAlreadyVisible) {
        setState(() {
          _revealed.add(index);
          _walkSensed.add(index);
        });
      } else {
        try {
          await _revealRemotePathTo(index);
          if (!mounted) return;
          // reveal 会刷新 surroundingsData；重新读取，避免继续使用旧 tile。
          tile = _tileAt(index);
        } catch (_) {
          if (!mounted) return;
          setState(() {
            _message = widget.controller.surroundingsError.trim().isEmpty
                ? '这里暂时无法处理，请重试。'
                : widget.controller.surroundingsError.trim();
          });
          return;
        }
      }
    }

    if (tile.nodeId.isEmpty) {
      setState(() => _message = '这里暂时没有发现可以带走的东西。');
      return;
    }
    if (_searched.contains(index)) {
      setState(() => _message = '「${tile.label}」已经处理过了。');
      return;
    }
    if (tile.kind == _FogTileKind.normalEnemy ||
        tile.kind == _FogTileKind.eliteEnemy) {
      widget.onClose?.call();
      await Future<void>.delayed(Duration.zero);
      await widget.controller.startSurroundEncounter(
        nodeId: tile.nodeId,
        targetName: tile.label,
      );
      return;
    }
    if (_isRemoteRecipeInput(tile.nodeId)) {
      setState(() {
        _searched.add(index);
        _message = _availableRemoteRecipe == null
            ? '已收集「${tile.label}」。继续寻找与其匹配的材料。'
            : '已收集「${tile.label}」。材料已经凑齐，可以制作。';
      });
      _showRemoteRewardToast(text: '收集 ${tile.label}');
      return;
    }
    if (!tile.collectible) {
      setState(() => _message = tile.text.isEmpty ? '这里没有更多发现。' : tile.text);
      return;
    }
    try {
      final payload = await widget.controller.claimSurroundReward(tile.nodeId);
      if (!mounted) return;
      final reward = asJsonMap(payload['reward']);
      final name = stringValue(reward['name'], tile.label);
      final rewardType = stringValue(
        reward['type'] ?? reward['item_type'],
      ).trim().toLowerCase();
      final isScore = rewardType == 'score';
      final isBlindBox = rewardType == 'blind_box';
      final isSystemReward = _isSurroundSystemRewardType(rewardType);
      final quantity = intValue(
        reward['score'] ?? reward['quantity'],
        1,
      );
      final quality = intValue(reward['quality'], tile.quality).clamp(1, 10).toInt();
      final rewardAsset = stringValue(
        reward['image_asset'],
        _surroundRewardAsset(rewardType),
      ).trim();
      final newScore = intValue(reward['new_score'], -1);
      final reveal = isBlindBox ? asJsonMap(reward['reveal']) : <String, dynamic>{};
      final revealScore = _surroundSpecialRewardType(reveal) == 'score'
          ? intValue(reveal['new_score'], -1)
          : -1;

      setState(() {
        if (isScore && newScore >= 0) _scoreOverride = newScore;
        if (revealScore >= 0) _scoreOverride = revealScore;
        if (!isSystemReward) {
          _addItem(name, amount: quantity, quality: quality);
        }
        _message = isBlindBox
            ? '拾取「福袋」，刮开查看奖励。'
            : isScore
                ? '拾取星块 ×$quantity。'
                : isSystemReward
                    ? '拾取$name${quantity > 1 ? ' ×$quantity' : ''}。'
                    : '获得「$name${quantity > 1 ? ' ×$quantity' : ''}」· ${_qualityLabel(quality)}。';
      });
      _showRemoteRewardToast(
        text: isScore
            ? '获得星块 ×$quantity'
            : '获得$name${quantity > 1 ? ' ×$quantity' : ''}',
        assetPath: rewardAsset,
        rewardType: rewardType,
      );
      if (isBlindBox) {
        await _showSurroundBlindBoxScratch(context, widget.controller, reward);
        if (!mounted) return;
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _message = widget.controller.surroundingsError.trim().isEmpty
            ? '领取失败，请重试。'
            : widget.controller.surroundingsError.trim();
      });
    }
  }

  void _showRemoteRewardToast({
    required String text,
    String assetPath = '',
    List<String> assetPaths = const <String>[],
    String rewardType = '',
    List<String> rewardTypes = const <String>[],
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    _rewardToastEntry?.remove();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (overlayContext) {
        final media = MediaQuery.of(overlayContext);
        return Positioned(
          top: media.padding.top + media.size.height * .33,
          left: 24,
          right: 24,
          child: _SurroundPickupRewardToast(
            text: text,
            assetPath: assetPath,
            assetPaths: assetPaths,
            rewardType: rewardType,
            rewardTypes: rewardTypes,
            onCompleted: () {
              if (_rewardToastEntry != entry) return;
              entry.remove();
              _rewardToastEntry = null;
            },
          ),
        );
      },
    );
    _rewardToastEntry = entry;
    overlay.insert(entry);
  }

  void _revealTile(int index) {
    if (_revealed.contains(index)) return;
    final tile = _tileAt(index);
    final text = _walkRevealText(tile);
    setState(() {
      _revealed.add(index);
      _walkSensed.add(index);
      if (tile.kind == _FogTileKind.hazard) {
        _searched.add(index);
      }
      _message = text;
    });
    _showRemoteRewardToast(text: text);
  }

  int _cascadeReveal(int origin) {
    final queue = <int>[origin];
    final visited = <int>{origin};
    var opened = 0;

    while (queue.isNotEmpty) {
      final current = queue.removeLast();
      for (final next in _neighbors(current)) {
        if (visited.contains(next) || _revealed.contains(next)) continue;
        visited.add(next);
        final tile = _tileAt(next);
        if (tile.kind == _FogTileKind.hazard ||
            tile.kind == _FogTileKind.normalEnemy ||
            tile.kind == _FogTileKind.eliteEnemy) continue;

        _revealed.add(next);
        opened += 1;
        if (tile.kind == _FogTileKind.empty &&
            _nearbyInterest(next) == 0 &&
            _nearbyDanger(next) == 0) {
          queue.add(next);
        }
      }
    }
    return opened;
  }

  void _interactWithRevealed(int index) {
    if (index == _startIndex) {
      setState(() => _message = '这里是探索起点。继续移动会直接发现周围内容，也可以随时返回。');
      return;
    }

    final tile = _tileAt(index);
    if (_searched.contains(index)) {
      setState(() => _message = '「${tile.label}」已经处理过了。');
      return;
    }
    if (tile.previewRewardType.isNotEmpty) {
      unawaited(_previewDeveloperSpecialReward(index, tile));
      return;
    }

    switch (tile.kind) {
      case _FogTileKind.empty:
        final clue = _nearbyInterest(index);
        final danger = _nearbyDanger(index);
        setState(() {
          _message = danger > 0
              ? '周围还有 $clue 处未探索内容，同时有 $danger 处隐藏危险。'
              : clue > 0
                  ? '周围还有 $clue 处未探索内容。'
                  : '这里没有更多发现。';
        });
        break;
      case _FogTileKind.hazard:
        setState(() => _message = '这里的危险已经避开了。');
        break;
      case _FogTileKind.coconutTree:
        if (!_hasHook) {
          setState(() => _message = '椰子还在高处。需要一件能勾住树冠的长柄工具。');
          return;
        }
        final qualityBonus = _hookQuality >= 6 ? 1 : 0;
        final reward = _coconutBaseReward + qualityBonus;
        setState(() {
          _searched.add(index);
          _addItem(
            '椰子',
            amount: reward,
            quality: math.max(2, math.min(7, _hookQuality)),
          );
          _completed = true;
          final bonusText = <String>[
            if (qualityBonus > 0) '高品质工具 +1',
          ];
          _message = bonusText.isEmpty
              ? '椰钩勾住果柄——获得「椰子 ×$reward」！现在可以返回。'
              : '椰钩勾住果柄——获得「椰子 ×$reward」！${bonusText.join('、')}。可以现在返回，也可以继续寻找稀有搜刮点。';
        });
        _showRemoteRewardToast(text: '获得 椰子 ×$reward');
        break;
      case _FogTileKind.branch:
        _collect(index, '木枝', quality: tile.quality);
        break;
      case _FogTileKind.stone:
        _collect(index, '石片', quality: tile.quality);
        break;
      case _FogTileKind.vine:
        _collect(index, '藤条', quality: tile.quality);
        break;
      case _FogTileKind.bottle:
        _collect(index, '漂流瓶', quality: tile.quality);
        break;
      case _FogTileKind.scavenge:
      case _FogTileKind.cache:
        _lootScavengePoint(index, tile);
        break;
      case _FogTileKind.genericItem:
        _collect(index, tile.label, quality: tile.quality);
        break;
      case _FogTileKind.normalEnemy:
      case _FogTileKind.eliteEnemy:
        unawaited(_openDeveloperBattle(index, tile));
        break;
    }
  }

  void _lootScavengePoint(int index, _FogTileDef tile) {
    final drops = _lootByTile[index] ?? const <_FogDrop>[];
    setState(() {
      _searched.add(index);
      for (final drop in drops) {
        _addItem(drop.name, amount: drop.amount, quality: drop.quality);
      }
      final summary = drops.isEmpty
          ? '没有找到可用物品'
          : drops
              .map(
                (drop) =>
                    '${drop.name}${drop.amount > 1 ? ' ×${drop.amount}' : ''} · ${_qualityLabel(drop.quality)}',
              )
              .join('、');
      final craftHint = _craftHintAfterPickup();
      _message = tile.rare
          ? '稀有搜刮：$summary。$craftHint'
          : '搜刮完成：$summary。$craftHint';
    });
    final total = drops.fold<int>(0, (sum, drop) => sum + drop.amount);
    _showRemoteRewardToast(
      text: total > 0 ? '搜刮完成 · 获得 $total 件物资' : '这里没有找到可用物品',
    );
  }

  void _collect(int index, String itemName, {required int quality}) {
    setState(() {
      _searched.add(index);
      _addItem(itemName, quality: quality);
      final craftHint = _craftHintAfterPickup();
      _message = craftHint.isEmpty
          ? '获得「$itemName」· ${_qualityLabel(quality)}。'
          : '获得「$itemName」· ${_qualityLabel(quality)}。$craftHint';
    });
    _showRemoteRewardToast(text: '获得 $itemName');
  }

  void _addItem(String name, {int amount = 1, int quality = 1}) {
    _bag[name] = (_bag[name] ?? 0) + amount;
    final currentQuality = _bagQuality[name] ?? 0;
    if (quality > currentQuality) _bagQuality[name] = quality;
  }

  bool _consumeItem(String name, {int amount = 1}) {
    final current = _bag[name] ?? 0;
    if (current < amount) return false;
    final next = current - amount;
    if (next <= 0) {
      _bag.remove(name);
      _bagQuality.remove(name);
    } else {
      _bag[name] = next;
    }
    return true;
  }

  int _craftedQuality(String a, String b, {int bonus = 0}) {
    final qa = _bagQuality[a] ?? 1;
    final qb = _bagQuality[b] ?? 1;
    return math.min(10, math.max(1, ((qa + qb) / 2).round() + bonus));
  }

  String _qualityLabel(int quality) {
    if (quality <= 2) return '普通';
    if (quality <= 4) return '良好';
    if (quality <= 6) return '精良';
    if (quality <= 8) return '稀有';
    if (quality == 9) return '史诗';
    return '传说';
  }

  Color _qualityColor(int quality) {
    final normalized = quality.clamp(1, 10).toInt();
    return Colors.white.withOpacity(.42 + normalized * .05);
  }

  Future<void> _pickWalkPreviewImage({required bool portrait}) async {
    // 开发者完整预览可上传背景/立绘；正文底部嵌入版至少允许临时上传背景图测试效果。
    if (!widget.developerPreview && !widget.embedded) return;
    try {
      // 与项目现有角色立绘上传逻辑保持一致。
      final result = await FilePicker.pickFiles(
        type: FileType.image,
        allowMultiple: false,
        withData: true,
      );
      final file = result?.files.single;
      if (!mounted || file == null || file.bytes == null) return;
      final bytes = file.bytes!;
      if (bytes.isEmpty) {
        setState(() => _message = '图片读取失败，请换一张 PNG / JPG / WEBP 再试。');
        return;
      }
      setState(() {
        if (portrait) {
          _previewPortraitBytes = bytes;
          _message = '主角立绘已载入。现在可以直接在场景里走动测试比例与待机效果。';
        } else {
          _previewBackgroundBytes = bytes;
          _message = '场景背景已载入。走动时镜头会跟随主角横向移动。';
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _message = '选择图片失败，请重试。');
    }
  }

  double _walkPlayerBaseHeight(double viewportHeight) {
    // 局部镜头探索：角色在屏幕里更大，让视角真正贴近人物。
    return widget.storyStage
        ? (viewportHeight * .245).clamp(88.0, 126.0).toDouble()
        : widget.embedded
            ? (viewportHeight * .23).clamp(82.0, 118.0).toDouble()
            : (viewportHeight * .255).clamp(94.0, 138.0).toDouble();
  }

  double _walkPlayerBaseWidth(double viewportHeight) {
    final height = _walkPlayerBaseHeight(viewportHeight);
    return widget.storyStage
        ? height * .55
        : widget.embedded
            ? height * .62
            : height * .58;
  }

  double _walkDepthScale(double depth) {
    // 只保留很轻的纵深缩放，避免人物走到上方突然缩得太小。
    return .98 + ((depth - .18) / .66).clamp(0.0, 1.0) * .08;
  }

  double _walkMinDepth(double worldHeight) {
    if (worldHeight <= 0) return .5;
    final visualHeight = _walkPlayerBaseHeight(_walkViewportHeight) * 1.06;
    return ((visualHeight + 8.0) / worldHeight).clamp(0.0, .88).toDouble();
  }

  double _walkMaxDepth(double worldHeight) {
    if (worldHeight <= 0) return .5;
    return ((worldHeight - 8.0) / worldHeight).clamp(.12, 1.0).toDouble();
  }

  double _walkHorizontalMargin(double viewportHeight) {
    return _walkPlayerBaseWidth(viewportHeight) * 1.06 / 2 + 8.0;
  }

  void _ensureWalkTerrain(double worldWidth, double worldHeight) {
    if (_walkTerrainSeed == _seed &&
        (_walkTerrainWidth - worldWidth).abs() < .5 &&
        (_walkTerrainHeight - worldHeight).abs() < .5 &&
        _walkTerrain.isNotEmpty) {
      return;
    }

    final random = math.Random((_seed ^ 0x61C88647) & 0x7fffffff);
    final phase = random.nextDouble() * math.pi * 2;
    final main = <_WalkTerrainBlob>[];
    const mainCount = 8;

    for (var i = 0; i < mainCount; i++) {
      final t = i / (mainCount - 1);
      final xWave = math.sin(phase + t * math.pi * 2.15) * .15;
      final xJitter = (random.nextDouble() - .5) * .08;
      final yJitter = (random.nextDouble() - .5) * .035;
      final center = Offset(
        worldWidth * (.50 + xWave + xJitter).clamp(.20, .80),
        worldHeight * (.82 - t * .64 + yJitter).clamp(.14, .86),
      );
      final blob = _WalkTerrainBlob(
        center: center,
        radiusX: worldWidth * (.175 + random.nextDouble() * .035),
        radiusY: worldHeight * (.105 + random.nextDouble() * .028),
        rotation: (random.nextDouble() - .5) * .42,
        seed: random.nextInt(0x7fffffff),
      );
      main.add(blob);
    }

    final blobs = <_WalkTerrainBlob>[...main];
    for (final i in <int>[2, 4, 6]) {
      final source = main[i];
      final direction = random.nextBool() ? 1.0 : -1.0;
      blobs.add(
        _WalkTerrainBlob(
          center: Offset(
            (source.center.dx + direction * worldWidth * (.12 + random.nextDouble() * .05))
                .clamp(worldWidth * .11, worldWidth * .89),
            (source.center.dy + (random.nextDouble() - .5) * worldHeight * .055)
                .clamp(worldHeight * .10, worldHeight * .90),
          ),
          radiusX: worldWidth * (.115 + random.nextDouble() * .03),
          radiusY: worldHeight * (.075 + random.nextDouble() * .022),
          rotation: (random.nextDouble() - .5) * .55,
          seed: random.nextInt(0x7fffffff),
        ),
      );
    }

    _walkTerrain = blobs;
    _walkTerrainSeed = _seed;
    _walkTerrainWidth = worldWidth;
    _walkTerrainHeight = worldHeight;
    _walkTilePointCache.clear();

    Path? landPath;
    final contourPaths = <Path>[];
    for (final blob in blobs) {
      final blobPath = _walkTerrainBlobPath(blob);
      landPath = landPath == null
          ? blobPath
          : Path.combine(PathOperation.union, landPath, blobPath);
      contourPaths
        ..add(_walkTerrainBlobPath(blob, scale: .72))
        ..add(_walkTerrainBlobPath(blob, scale: .48));
    }
    // 地形几何只在地图生成/尺寸变化时计算一次。移动镜头时 Painter 直接复用，
    // 避免 Chrome 每帧反复 Path.combine + Random + 三角函数。
    _walkTerrainLandPath = landPath;
    _walkTerrainContourPaths = List<Path>.unmodifiable(contourPaths);
  }

  bool _walkPointInsideTerrain(Offset point, {double inset = .90}) {
    for (final blob in _walkTerrain) {
      final dx = point.dx - blob.center.dx;
      final dy = point.dy - blob.center.dy;
      final cosA = math.cos(-blob.rotation);
      final sinA = math.sin(-blob.rotation);
      final localX = dx * cosA - dy * sinA;
      final localY = dx * sinA + dy * cosA;
      final rx = math.max(1.0, blob.radiusX * inset);
      final ry = math.max(1.0, blob.radiusY * inset);
      final value = (localX * localX) / (rx * rx) +
          (localY * localY) / (ry * ry);
      if (value <= 1.0) return true;
    }
    return false;
  }

  void _ensureWalkLayout(
    double worldWidth,
    double worldHeight,
    double viewportWidth,
    double viewportHeight,
  ) {
    final oldWidth = _walkWorldWidth;
    final oldHeight = _walkWorldHeight;
    _walkWorldWidth = worldWidth;
    _walkWorldHeight = worldHeight;
    _walkViewportWidth = viewportWidth;
    _walkViewportHeight = viewportHeight;
    _ensureWalkTerrain(worldWidth, worldHeight);

    final minDepth = _walkMinDepth(worldHeight);
    final maxDepth = math.max(minDepth, _walkMaxDepth(worldHeight));
    final horizontalMargin = _walkHorizontalMargin(viewportHeight);
    final maxX = math.max(horizontalMargin, worldWidth - horizontalMargin);

    if (!_walkLayoutReady) {
      final start = _walkTilePoint(_startIndex, worldWidth, worldHeight);
      _playerWorldX = start.dx.clamp(horizontalMargin, maxX).toDouble();
      _playerDepth = (start.dy / worldHeight).clamp(minDepth, maxDepth).toDouble();
      _walkLayoutReady = true;
      return;
    }

    if (oldWidth > 0 && oldHeight > 0 &&
        ((oldWidth - worldWidth).abs() > .5 || (oldHeight - worldHeight).abs() > .5)) {
      _playerWorldX = (_playerWorldX * worldWidth / oldWidth)
          .clamp(horizontalMargin, maxX)
          .toDouble();
      _playerDepth = (_playerDepth * oldHeight / worldHeight)
          .clamp(minDepth, maxDepth)
          .toDouble();
    } else {
      _playerWorldX = _playerWorldX.clamp(horizontalMargin, maxX).toDouble();
      _playerDepth = _playerDepth.clamp(minDepth, maxDepth).toDouble();
    }

    final current = Offset(_playerWorldX, _playerDepth * worldHeight);
    if (!_walkPointInsideTerrain(current)) {
      // 尺寸变化后当前位置偶尔会刚好落到新地形边界之外。
      // 旧逻辑会直接吸到“最近地形块中心”，位移可能非常大，看起来像横向穿越。
      // 现在只投影回最近的合法边缘，保留玩家原来的大致位置。
      final corrected = _nearestWalkablePoint(
        current,
        horizontalMargin: horizontalMargin,
        maxX: maxX,
        minY: minDepth * worldHeight,
        maxY: maxDepth * worldHeight,
      );
      _playerWorldX = corrected.dx;
      _playerDepth = (corrected.dy / worldHeight)
          .clamp(minDepth, maxDepth)
          .toDouble();
    }
  }

  Offset _nearestWalkablePoint(
    Offset point, {
    required double horizontalMargin,
    required double maxX,
    required double minY,
    required double maxY,
  }) {
    if (_walkTerrain.isEmpty) {
      return Offset(
        point.dx.clamp(horizontalMargin, maxX).toDouble(),
        point.dy.clamp(minY, maxY).toDouble(),
      );
    }

    Offset? best;
    var bestDistance = double.infinity;

    for (final blob in _walkTerrain) {
      final dx = point.dx - blob.center.dx;
      final dy = point.dy - blob.center.dy;
      final cosA = math.cos(-blob.rotation);
      final sinA = math.sin(-blob.rotation);
      final localX = dx * cosA - dy * sinA;
      final localY = dx * sinA + dy * cosA;
      final rx = math.max(1.0, blob.radiusX * .88);
      final ry = math.max(1.0, blob.radiusY * .88);
      final normalized = math.sqrt(
        (localX * localX) / (rx * rx) +
            (localY * localY) / (ry * ry),
      );

      final scale = normalized <= 1.0 ? 1.0 : .985 / normalized;
      final projectedX = localX * scale;
      final projectedY = localY * scale;
      final cosBack = math.cos(blob.rotation);
      final sinBack = math.sin(blob.rotation);
      final candidate = Offset(
        (blob.center.dx + projectedX * cosBack - projectedY * sinBack)
            .clamp(horizontalMargin, maxX)
            .toDouble(),
        (blob.center.dy + projectedX * sinBack + projectedY * cosBack)
            .clamp(minY, maxY)
            .toDouble(),
      );
      final distance = (candidate - point).distanceSquared;
      if (distance < bestDistance) {
        bestDistance = distance;
        best = candidate;
      }
    }

    return best ?? point;
  }

  Offset _walkTilePoint(int index, double worldWidth, double worldHeight) {
    _ensureWalkTerrain(worldWidth, worldHeight);
    if (_walkTerrain.isEmpty) return Offset(worldWidth * .5, worldHeight * .5);
    final cached = _walkTilePointCache[index];
    if (cached != null) return cached;

    final Offset result;
    if (index == _startIndex) {
      result = _walkTerrain.first.center;
    } else {
      final random =
          math.Random((_seed ^ ((index + 1) * 0x45D9F3B)) & 0x7fffffff);
      final firstUsable = math.min(1, _walkTerrain.length - 1);
      final usableCount = math.max(1, _walkTerrain.length - firstUsable);
      final blobIndex =
          firstUsable + ((index * 5 + random.nextInt(usableCount)) % usableCount);
      final blob = _walkTerrain[blobIndex];
      final angle = random.nextDouble() * math.pi * 2;
      final radial = math.sqrt(random.nextDouble()) * .56;
      final localX = math.cos(angle) * blob.radiusX * radial;
      final localY = math.sin(angle) * blob.radiusY * radial;
      final cosA = math.cos(blob.rotation);
      final sinA = math.sin(blob.rotation);
      final rotated = Offset(
        localX * cosA - localY * sinA,
        localX * sinA + localY * cosA,
      );
      result = blob.center + rotated;
    }
    _walkTilePointCache[index] = result;
    return result;
  }

  double _walkDistanceSquaredToIndex(int index) {
    final point = _walkTilePoint(index, _walkWorldWidth, _walkWorldHeight);
    final playerY = _walkWorldHeight * _playerDepth;
    final dx = point.dx - _playerWorldX;
    final dy = (point.dy - playerY) * 1.18;
    return dx * dx + dy * dy;
  }

  // 黑暗探索：只给角色脚边一小圈可辨认空间，避免远处背景提前看清。
  double get _walkVisionRadius =>
      (math.min(_walkViewportWidth, _walkViewportHeight) * .23)
          .clamp(76.0, 108.0)
          .toDouble();

  // 物品 / 敌人 / 搜刮点只有贴得很近才进入可见范围。
  double get _walkInteractRadius =>
      (_walkVisionRadius * .48).clamp(34.0, 46.0).toDouble();

  double get _walkObjectRevealRadius =>
      (_walkInteractRadius * 1.22).clamp(42.0, 56.0).toDouble();

  // 感知和实际显示使用同一近距离阈值，避免先弹“发现”却还看不到目标。
  double get _walkSenseRadius => _walkObjectRevealRadius;

  double get _walkJoystickSize =>
      widget.storyStage ? 72.0 : (widget.embedded ? 64.0 : 86.0);

  double get _walkJoystickTravel => _walkJoystickSize * .31;

  bool get _walkObjectPointerActive => _walkObjectPointerId != null;

  void _beginWalkObjectPointer(int index, PointerDownEvent event) {
    // 触摸从物品上开始时，这一整次 pointer sequence 都优先解释为“点击物品”。
    // Listener 与父级 PanGestureRecognizer 会同时看到同一个 pointer；因此这里不仅
    // 结束当前摇杆，还持续屏蔽到 PointerUp/Cancel 后的下一帧，覆盖手势竞技场的
    // 延迟回调窗口，避免拾取时摇杆瞬间跳到物品位置。
    _walkSuppressJoystickForObjectGesture = true;
    _walkJoystickPendingCenter = null;
    _endFloatingWalkJoystick();
    _walkObjectPointerId = event.pointer;
    _walkObjectPointerIndex = index;
    _walkObjectPointerStart = event.position;
    _walkObjectPointerMoved = false;
  }

  void _releaseWalkObjectJoystickBlockAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _walkObjectPointerActive) return;
      _walkSuppressJoystickForObjectGesture = false;
    });
  }

  void _updateWalkObjectPointer(PointerMoveEvent event) {
    if (event.pointer != _walkObjectPointerId) return;
    final start = _walkObjectPointerStart;
    if (start == null) return;

    // 物品点击优先：手机上手指按下/抬起会有自然位移，适当放宽容差。
    // 只有明显拖动才取消本次拾取，避免用户明明点中物品却被当成摇杆手势。
    if ((event.position - start).distanceSquared > 34 * 34) {
      _walkObjectPointerMoved = true;
    }
  }

  void _finishWalkObjectPointer(int index, PointerUpEvent event) {
    if (event.pointer != _walkObjectPointerId) return;
    final shouldTap = !_walkObjectPointerMoved &&
        _walkObjectPointerIndex == index &&
        _walkDistanceSquaredToIndex(index) <=
            _walkInteractRadius * _walkInteractRadius;

    _walkObjectPointerId = null;
    _walkObjectPointerIndex = null;
    _walkObjectPointerStart = null;
    _walkObjectPointerMoved = false;
    _releaseWalkObjectJoystickBlockAfterFrame();

    if (shouldTap) _tapTile(index);
  }

  void _cancelWalkObjectPointer(PointerCancelEvent event) {
    if (event.pointer != _walkObjectPointerId) return;
    _walkObjectPointerId = null;
    _walkObjectPointerIndex = null;
    _walkObjectPointerStart = null;
    _walkObjectPointerMoved = false;
    _releaseWalkObjectJoystickBlockAfterFrame();
  }

  void _armFloatingWalkJoystick(DragDownDetails details) {
    if (!widget.movementEnabled ||
        _walkObjectPointerActive ||
        _walkSuppressJoystickForObjectGesture) {
      _walkJoystickPendingCenter = null;
      return;
    }
    // PointerDown 只记录潜在中心，不显示摇杆。普通点击因此不会让摇杆跳位。
    _walkJoystickPendingCenter = details.localPosition;
  }

  void _beginFloatingWalkJoystick(DragStartDetails details) {
    if (!widget.movementEnabled ||
        _walkObjectPointerActive ||
        _walkSuppressJoystickForObjectGesture) {
      _walkJoystickPendingCenter = null;
      return;
    }
    final center = _walkJoystickPendingCenter ?? details.localPosition;
    _walkJoystickPendingCenter = null;
    setState(() {
      _walkJoystickCenter = center;
      _walkJoystickKnobOffset = Offset.zero;
      _walkInput = Offset.zero;
    });
  }

  void _updateFloatingWalkJoystick(DragUpdateDetails details) {
    if (!widget.movementEnabled ||
        _walkObjectPointerActive ||
        _walkSuppressJoystickForObjectGesture ||
        _walkJoystickCenter == null) {
      return;
    }

    // 一次触摸周期内，摇杆底座永远固定在第一次按下的位置。
    // 手指拖多远都只移动摇杆帽；松手后整个摇杆消失，下一次按下再重新定中心。
    final center = _walkJoystickCenter!;
    final delta = details.localPosition - center;
    final travel = _walkJoystickTravel;
    final distance = delta.distance;
    final knob = distance > travel && distance > 0
        ? delta / distance * travel
        : delta;
    final input = travel <= 0 ? Offset.zero : knob / travel;

    setState(() {
      _walkJoystickKnobOffset = knob;
      _walkInput = input;
    });
  }

  void _endFloatingWalkJoystick() {
    _walkJoystickPendingCenter = null;
    if (_walkJoystickCenter == null && _walkInput == Offset.zero) return;
    setState(() {
      _walkJoystickCenter = null;
      _walkJoystickKnobOffset = Offset.zero;
      _walkInput = Offset.zero;
      _playerMoving = false;
    });
  }

  void _tickWalk() {
    if (!mounted || !_walkLayoutReady) return;
    if (!widget.movementEnabled) {
      if (_walkInput != Offset.zero || _walkJoystickCenter != null || _playerMoving) {
        setState(() {
          _walkInput = Offset.zero;
          _walkJoystickCenter = null;
          _walkJoystickKnobOffset = Offset.zero;
          _playerMoving = false;
        });
      }
      return;
    }
    final elapsed = _walkTicker.lastElapsedDuration ?? Duration.zero;
    if (_walkLastElapsed == Duration.zero) {
      _walkLastElapsed = elapsed;
      return;
    }
    final rawDt = (elapsed - _walkLastElapsed).inMicroseconds / 1000000.0;
    _walkLastElapsed = elapsed;
    if (rawDt <= 0) return;
    final dt = rawDt.clamp(0.0, .05).toDouble();

    final input = _walkInput;
    final moving = input.distanceSquared > .002;
    if (!moving) {
      if (_playerMoving) setState(() => _playerMoving = false);
      return;
    }

    const speed = 132.0;
    final horizontalMargin = _walkHorizontalMargin(_walkViewportHeight);
    final maxX = math.max(horizontalMargin, _walkWorldWidth - horizontalMargin);
    final minDepth = _walkMinDepth(_walkWorldHeight);
    final maxDepth = math.max(minDepth, _walkMaxDepth(_walkWorldHeight));
    final currentY = _walkWorldHeight * _playerDepth;
    final candidateX = (_playerWorldX + input.dx * speed * dt)
        .clamp(horizontalMargin, maxX)
        .toDouble();
    final candidateY = (currentY + input.dy * speed * dt)
        .clamp(minDepth * _walkWorldHeight, maxDepth * _walkWorldHeight)
        .toDouble();

    var nextX = _playerWorldX;
    var nextY = currentY;
    final fullCandidate = Offset(candidateX, candidateY);
    if (_walkPointInsideTerrain(fullCandidate)) {
      nextX = candidateX;
      nextY = candidateY;
    } else {
      // 撞到不规则地形边缘时沿边滑动，不会突然卡死或走进黑色虚空。
      final xOnly = Offset(candidateX, currentY);
      final yOnly = Offset(_playerWorldX, candidateY);
      if (_walkPointInsideTerrain(xOnly)) nextX = candidateX;
      if (_walkPointInsideTerrain(yOnly)) nextY = candidateY;
    }

    final facingLeft = input.dx < -.05
        ? true
        : input.dx > .05
            ? false
            : _playerFacingLeft;

    setState(() {
      _playerWorldX = nextX;
      _playerDepth = (nextY / _walkWorldHeight).clamp(minDepth, maxDepth).toDouble();
      _playerFacingLeft = facingLeft;
      _playerMoving = moving;
    });
    // 角色移动仍按动画帧更新，但附近目标发现不需要 60fps 扫描 36 个格子。
    // 80ms 一次在视觉上仍然即时，同时显著减少距离计算和 rebuild 压力。
    if (_walkLastDiscoveryCheck == Duration.zero ||
        elapsed - _walkLastDiscoveryCheck >= const Duration(milliseconds: 80)) {
      _walkLastDiscoveryCheck = elapsed;
      _discoverByWalking();
    }
  }

  void _discoverByWalking() {
    final newlySensed = <int>[];
    for (final index in _tiles.keys) {
      if (index == _startIndex ||
          _searched.contains(index) ||
          _walkSensed.contains(index)) {
        continue;
      }
      final tile = _tileAt(index);
      if (tile.kind == _FogTileKind.empty) continue;
      if (_walkDistanceSquaredToIndex(index) <= _walkSenseRadius * _walkSenseRadius) {
        newlySensed.add(index);
      }
    }
    if (newlySensed.isEmpty) return;
    setState(() {
      _walkSensed.addAll(newlySensed);
      // 开发者预览没有远端“调查”状态，进入视野就直接视为已经发现。
      if (!_remote) _revealed.addAll(newlySensed);
      final first = _tileAt(newlySensed.first);
      _message = newlySensed.length == 1
          ? '发现「${first.label}」。'
          : '前方出现了新的探索目标。';
    });
  }

  String _walkTileRewardAsset(_FogTileDef tile) {
    final explicit = tile.rewardAsset.trim().isNotEmpty
        ? tile.rewardAsset.trim()
        : tile.previewRewardAsset.trim();
    if (explicit.isNotEmpty) return explicit;

    final rewardType = tile.rewardType.trim().isNotEmpty
        ? tile.rewardType.trim().toLowerCase()
        : tile.previewRewardType.trim().toLowerCase();
    if (rewardType.isEmpty) return '';
    return _surroundRewardAsset(rewardType);
  }

  IconData _walkTileIcon(_FogTileKind kind) {
    return switch (kind) {
      _FogTileKind.normalEnemy => Icons.warning_amber_rounded,
      _FogTileKind.eliteEnemy => Icons.local_fire_department_outlined,
      _FogTileKind.coconutTree => Icons.park_outlined,
      _FogTileKind.scavenge => Icons.search_rounded,
      _FogTileKind.cache => Icons.inventory_2_outlined,
      _FogTileKind.bottle => Icons.local_drink_outlined,
      _FogTileKind.branch => Icons.horizontal_rule_rounded,
      _FogTileKind.stone => Icons.landscape_outlined,
      _FogTileKind.vine => Icons.grass_rounded,
      _FogTileKind.genericItem => Icons.diamond_outlined,
      _ => Icons.circle_outlined,
    };
  }

  Color _walkTileColor(_FogTileDef tile) {
    // 危险、稀有、普通都只用白色，通过透明度和图标区分。
    if (tile.kind == _FogTileKind.normalEnemy ||
        tile.kind == _FogTileKind.eliteEnemy) {
      return Colors.white.withOpacity(.90);
    }
    if (tile.rare || tile.kind == _FogTileKind.cache) {
      return Colors.white.withOpacity(.82);
    }
    return Colors.white.withOpacity(.72);
  }

  String _walkRevealText(_FogTileDef tile) {
    if (tile.kind == _FogTileKind.normalEnemy ||
        tile.kind == _FogTileKind.eliteEnemy) {
      return '遭遇「${tile.label}」！';
    }
    if (tile.kind == _FogTileKind.scavenge ||
        tile.kind == _FogTileKind.cache) {
      return '发现「${tile.label}」。';
    }
    if (tile.kind == _FogTileKind.hazard) {
      return tile.text.isEmpty ? '前方出现危险。' : tile.text;
    }
    if (tile.kind == _FogTileKind.empty) return '这里没有更多发现。';
    return '发现「${tile.label}」。';
  }

  String _walkActionLabel(_FogTileDef tile) {
    if (_isRemoteRecipeInput(tile.nodeId)) return '收集';
    if (tile.kind == _FogTileKind.normalEnemy ||
        tile.kind == _FogTileKind.eliteEnemy) {
      return '交战';
    }
    if (tile.kind == _FogTileKind.scavenge ||
        tile.kind == _FogTileKind.cache) {
      return '搜刮';
    }
    if (tile.kind == _FogTileKind.genericItem ||
        tile.kind == _FogTileKind.branch ||
        tile.kind == _FogTileKind.stone ||
        tile.kind == _FogTileKind.vine ||
        tile.kind == _FogTileKind.bottle ||
        tile.collectible) {
      return '拾取';
    }
    return '互动';
  }

  bool _walkDirectPickup(_FogTileDef tile) {
    // 所有真正的物品都直接点击物品本体拾取/收集，不再要求命中额外操作按钮。
    // 搜刮点、敌人、场景机关仍保留动作提示，避免把不同交互都伪装成拾取。
    if (_isRemoteRecipeInput(tile.nodeId)) return true;
    return tile.kind == _FogTileKind.genericItem ||
        tile.kind == _FogTileKind.branch ||
        tile.kind == _FogTileKind.stone ||
        tile.kind == _FogTileKind.vine ||
        tile.kind == _FogTileKind.bottle ||
        tile.collectible;
  }

  Widget _buildWalkObject(int index, double cameraX, double cameraY) {
    final tile = _tileAt(index);
    if (tile.kind == _FogTileKind.empty ||
        index == _startIndex ||
        _searched.contains(index)) {
      return const SizedBox.shrink();
    }

    final known = _revealed.contains(index) || _walkSensed.contains(index);
    if (!known) return const SizedBox.shrink();

    final distanceSquared = _walkDistanceSquaredToIndex(index);
    // 即使以前发现过，走远后也立刻重新藏进黑暗里；必须再次靠近才显示。
    if (distanceSquared > _walkObjectRevealRadius * _walkObjectRevealRadius) {
      return const SizedBox.shrink();
    }

    final point = _walkTilePoint(index, _walkWorldWidth, _walkWorldHeight);
    final near = distanceSquared <= _walkInteractRadius * _walkInteractRadius;
    final directPickup = _walkDirectPickup(tile);

    // 可拾取物品给更大的透明命中区；物品图标本身始终钉在世界坐标中心。
    // 这样不会再因为“拾取/收集”提示出现，把图标从真实物品位置挤开。
    final width = (_walkViewportWidth * (directPickup ? .27 : .24))
        .clamp(directPickup ? 88.0 : 78.0, directPickup ? 124.0 : 116.0)
        .toDouble();
    final height = directPickup
        ? (_walkViewportHeight * .14).clamp(84.0, 98.0).toDouble()
        : (_walkViewportHeight * .17).clamp(106.0, 124.0).toDouble();
    final opacity = near ? 1.0 : .52;
    final enemy = tile.kind == _FogTileKind.normalEnemy ||
        tile.kind == _FogTileKind.eliteEnemy;
    final iconSize = near ? (enemy ? 40.0 : 36.0) : (enemy ? 34.0 : 30.0);
    final rewardAsset = enemy ? '' : _walkTileRewardAsset(tile);
    final labelTop = height / 2 + iconSize / 2 + 4;
    final showActionHint = near && !directPickup;

    final icon = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: iconSize,
      height: iconSize,
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(enemy ? .76 : .62),
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.white.withOpacity(
            near ? (enemy ? .95 : .84) : (enemy ? .58 : .34),
          ),
          width: near ? (enemy ? 1.5 : 1.1) : .8,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withOpacity(.52),
            blurRadius: 6,
            spreadRadius: 0,
          ),
        ],
      ),
      child: rewardAsset.isNotEmpty
          ? Padding(
              padding: EdgeInsets.all(near ? 4.5 : 4),
              child: Image.asset(
                rewardAsset,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, __, ___) => Icon(
                  _walkTileIcon(tile.kind),
                  size: near ? 20 : 17,
                  color: _walkTileColor(tile),
                ),
              ),
            )
          : Icon(
              _walkTileIcon(tile.kind),
              size: near ? 20 : 17,
              color: _walkTileColor(tile),
            ),
    );

    return Positioned(
      left: point.dx - cameraX - width / 2,
      top: point.dy - cameraY - height / 2,
      width: width,
      height: height,
      child: IgnorePointer(
        ignoring: !near,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 180),
          opacity: opacity,
          child: Semantics(
            button: true,
            label: tile.label,
            hint: directPickup
                ? '点击物品直接拾取'
                : '点击${_walkActionLabel(tile)}',
            child: Listener(
              // 整个透明区域都属于这个物品；不需要精确点中图标或提示文字。
              behavior: HitTestBehavior.opaque,
              onPointerDown: (event) => _beginWalkObjectPointer(index, event),
              onPointerMove: _updateWalkObjectPointer,
              onPointerUp: (event) => _finishWalkObjectPointer(index, event),
              onPointerCancel: _cancelWalkObjectPointer,
              child: Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  Positioned(
                    left: (width - iconSize) / 2,
                    top: (height - iconSize) / 2,
                    child: icon,
                  ),
                  Positioned(
                    left: 4,
                    right: 4,
                    top: labelTop,
                    child: IgnorePointer(
                      child: Text(
                        tile.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withOpacity(near ? .92 : .66),
                          fontSize: near ? 9.2 : 8.3,
                          fontWeight: FontWeight.w700,
                          shadows: const <Shadow>[
                            Shadow(color: Colors.black, blurRadius: 6),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (showActionHint)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: labelTop + 16,
                      child: IgnorePointer(
                        // 这里只是动作提示，不再承担点击入口；真正命中由整个对象区域处理。
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(.72),
                              border: Border.all(
                                color: Colors.white.withOpacity(.28),
                                width: .7,
                              ),
                            ),
                            child: Text(
                              _walkActionLabel(tile),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9.2,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _walkSceneImagePlaceholder() {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            Color(0xFF20252A),
            Color(0xFF111519),
            Color(0xFF080A0D),
          ],
        ),
      ),
    );
  }

  Widget _walkImageSource(
    String source, {
    required BoxFit fit,
    Alignment alignment = Alignment.center,
    Widget? fallback,
    FilterQuality filterQuality = FilterQuality.high,
  }) {
    final value = source.trim();
    if (value.isEmpty) return fallback ?? const SizedBox.shrink();
    if (value.startsWith('assets/')) {
      return Image.asset(
        value,
        fit: fit,
        alignment: alignment,
        filterQuality: filterQuality,
        errorBuilder: (_, __, ___) => fallback ?? const SizedBox.shrink(),
      );
    }
    return Image.network(
      value,
      fit: fit,
      alignment: alignment,
      filterQuality: filterQuality,
      errorBuilder: (_, __, ___) => fallback ?? const SizedBox.shrink(),
    );
  }

  Widget _walkPlayerFallback() {
    final protagonist = widget.controller.protagonist;
    final isFemale = protagonist?.gender.trim() == '女';
    final localAsset = isFemale
        ? 'assets/images/female.webp'
        : 'assets/images/male.webp';

    // 没有用户立绘/头像时直接使用项目本地男女主角资源。
    // 不再显示黑色“主角”占位块；本地资源本身加载失败时宁可留空。
    return Image.asset(
      localAsset,
      fit: BoxFit.contain,
      alignment: Alignment.bottomCenter,
      filterQuality: FilterQuality.high,
      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
    );
  }

  Widget _buildWalkPlayer(double cameraX, double cameraY) {
    final playerY = _walkWorldHeight * _playerDepth;
    final depthScale = _walkDepthScale(_playerDepth);
    final portraitBytes = _previewPortraitBytes;
    final protagonist = widget.controller.protagonist;

    // 立绘优先级：开发预览手动立绘 > protagonist.portraitUrl > avatarUrl > 本地男女资源。
    // portrait / avatar 加载失败时也继续回退本地资源，不再显示“主角”占位块。
    final protagonistPortrait = protagonist?.portraitUrl.trim() ?? '';
    final protagonistAvatar = protagonist?.avatarUrl.trim() ?? '';
    final playerHeight = _walkPlayerBaseHeight(_walkViewportHeight);
    final playerWidth = _walkPlayerBaseWidth(_walkViewportHeight);

    final avatarFallback = protagonistAvatar.isNotEmpty
        ? _walkImageSource(
            protagonistAvatar,
            fit: BoxFit.contain,
            alignment: Alignment.bottomCenter,
            fallback: _walkPlayerFallback(),
          )
        : _walkPlayerFallback();
    final bestPortrait = protagonistPortrait.isNotEmpty
        ? _walkImageSource(
            protagonistPortrait,
            fit: BoxFit.contain,
            alignment: Alignment.bottomCenter,
            fallback: avatarFallback,
          )
        : avatarFallback;
    final playerVisual = portraitBytes != null
        ? Image.memory(
            portraitBytes,
            fit: BoxFit.contain,
            alignment: Alignment.bottomCenter,
            filterQuality: FilterQuality.high,
            errorBuilder: (_, __, ___) => bestPortrait,
          )
        : bestPortrait;

    return Positioned(
      left: _playerWorldX - cameraX - playerWidth / 2,
      top: playerY - cameraY - playerHeight,
      width: playerWidth,
      height: playerHeight,
      child: IgnorePointer(
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 160),
          opacity: 1.0,
          child: AnimatedBuilder(
            animation: _walkTicker,
            builder: (context, child) {
              final seconds = (_walkTicker.lastElapsedDuration?.inMilliseconds ?? 0) / 1000.0;
              final bob = _playerMoving
                  ? math.sin(seconds * 7.2) * 1.5
                  : math.sin(seconds * 2.2) * 1.0;
              final breath = _playerMoving ? 1.0 : 1.0 + math.sin(seconds * 2.2) * .008;
              return Transform.translate(
                offset: Offset(0, bob),
                child: Transform.scale(
                  scaleX: (_playerFacingLeft ? -1.0 : 1.0) * depthScale,
                  scaleY: depthScale * breath,
                  alignment: Alignment.bottomCenter,
                  child: child,
                ),
              );
            },
            child: playerVisual,
          ),
        ),
      ),
    );
  }

  Widget _buildWalkJoystick() {
    final size = _walkJoystickSize;
    final knobSize = size * .42;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(.24),
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.white.withOpacity(.22),
                width: .8,
              ),
            ),
          ),
          Transform.translate(
            offset: _walkJoystickKnobOffset,
            child: Container(
              width: knobSize,
              height: knobSize,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(.14),
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withOpacity(.48),
                  width: .9,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWalkStage() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportWidth = math.max(1.0, constraints.maxWidth);
        final viewportHeight = math.max(170.0, constraints.maxHeight);

        // 真正的局部镜头：世界明显大于屏幕，玩家永远只能看到其中一小块。
        final zoom = widget.storyStage
            ? 1.82
            : widget.embedded
                ? 1.74
                : 1.90;
        final worldWidth = math.max(viewportWidth * zoom, viewportWidth + 260.0);
        final worldHeight = math.max(viewportHeight * zoom, viewportHeight + 320.0);
        _ensureWalkLayout(
          worldWidth,
          worldHeight,
          viewportWidth,
          viewportHeight,
        );

        final playerWorldY = _walkWorldHeight * _playerDepth;
        final cameraX = (_playerWorldX - viewportWidth * .50)
            .clamp(0.0, math.max(0.0, worldWidth - viewportWidth))
            .toDouble();
        final cameraY = (playerWorldY - viewportHeight * .58)
            .clamp(0.0, math.max(0.0, worldHeight - viewportHeight))
            .toDouble();
        final visionCenter = Offset(
          _playerWorldX - cameraX,
          playerWorldY - cameraY - _walkPlayerBaseHeight(viewportHeight) * .30,
        );

        // 命中优先级：普通交互先画，可拾取物品最后画；同类里离玩家更近的最后画。
        // Stack 的后绘制元素优先命中，因此物品与其他 UI/对象重叠时，点击优先落到物品。
        final walkObjectIndices = _tiles.keys.toList(growable: true)
          ..sort((a, b) {
            final aPickup = _walkDirectPickup(_tileAt(a));
            final bPickup = _walkDirectPickup(_tileAt(b));
            if (aPickup != bPickup) return aPickup ? 1 : -1;
            final aDistance = _walkDistanceSquaredToIndex(a);
            final bDistance = _walkDistanceSquaredToIndex(b);
            return bDistance.compareTo(aDistance);
          });

        return ClipRect(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanDown: _armFloatingWalkJoystick,
            onPanStart: _beginFloatingWalkJoystick,
            onPanUpdate: _updateFloatingWalkJoystick,
            onPanEnd: (_) => _endFloatingWalkJoystick(),
            onPanCancel: _endFloatingWalkJoystick,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                // 背景跟随世界一起放大/移动，形成真正的“镜头在地图里走”而不是人物贴在静态图上。
                Positioned(
                  left: -cameraX,
                  top: -cameraY,
                  width: worldWidth,
                  height: worldHeight,
                  child: RepaintBoundary(
                    child: _previewBackgroundBytes != null
                        ? Image.memory(
                            _previewBackgroundBytes!,
                            fit: BoxFit.cover,
                            alignment: Alignment.center,
                            filterQuality: FilterQuality.medium,
                          )
                        : _remoteSceneImageUrl.trim().isNotEmpty
                            ? _walkImageSource(
                                _remoteSceneImageUrl.trim(),
                                fit: BoxFit.cover,
                                alignment: Alignment.center,
                                filterQuality: FilterQuality.medium,
                                fallback: _walkSceneImagePlaceholder(),
                              )
                            : _walkSceneImagePlaceholder(),
                  ),
                ),
                // 全屏 BackdropFilter 在 Web/Chrome 上代价很高，且镜头移动时会持续重算。
                // 这里改为纯暗色压层；迷雾和地形黑幕仍保留原来的氛围与视野效果。
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(widget.storyStage ? .32 : .28),
                      ),
                    ),
                  ),
                ),
                // 地形是世界坐标中的静态缓存层；镜头移动只改变 Positioned 偏移，
                // RepaintBoundary 内的地图 Path 不需要跟着角色每帧重新绘制。
                Positioned(
                  left: -cameraX,
                  top: -cameraY,
                  width: worldWidth,
                  height: worldHeight,
                  child: IgnorePointer(
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: _WalkTerrainPainter(
                          landPath: _walkTerrainLandPath,
                          contourPaths: _walkTerrainContourPaths,
                        ),
                      ),
                    ),
                  ),
                ),
                // 小范围视野：中心只是“少遮一点”，不是人物周围发白光。
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _WalkDarknessPainter(
                        player: visionCenter,
                        visionRadius: _walkVisionRadius,
                      ),
                    ),
                  ),
                ),
                // 墙体边缘必须画在黑暗遮罩之上，否则原来的边线会被黑幕再次压暗。
                // 只在角色附近裁出一小圈灰色边界：靠墙时可辨认，离开后自然消失。
                Positioned(
                  left: -cameraX,
                  top: -cameraY,
                  width: worldWidth,
                  height: worldHeight,
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _WalkNearbyWallOutlinePainter(
                        landPath: _walkTerrainLandPath,
                        player: Offset(_playerWorldX, playerWorldY),
                        radius: _walkVisionRadius * 1.05,
                      ),
                    ),
                  ),
                ),
                ...walkObjectIndices.map(
                  (index) => _buildWalkObject(index, cameraX, cameraY),
                ),
                _buildWalkPlayer(cameraX, cameraY),
                if (_walkJoystickCenter != null && widget.movementEnabled)
                  Positioned(
                    left: _walkJoystickCenter!.dx - _walkJoystickSize / 2,
                    top: _walkJoystickCenter!.dy - _walkJoystickSize / 2,
                    child: IgnorePointer(
                      child: _buildWalkJoystick(),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _walkInlineBackgroundButton() {
    final replaced = _previewBackgroundBytes != null;
    return Tooltip(
      message: replaced ? '重新选择探索背景图' : '上传探索背景图',
      child: Material(
        color: Colors.black.withOpacity(.42),
        shape: RoundedRectangleBorder(
          side: BorderSide(
            color: Colors.white.withOpacity(replaced ? .22 : .12),
            width: .7,
          ),
          borderRadius: BorderRadius.zero,
        ),
        child: InkWell(
          onTap: () => unawaited(_pickWalkPreviewImage(portrait: false)),
          borderRadius: BorderRadius.zero,
          child: SizedBox(
            height: 30,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    replaced ? Icons.image_rounded : Icons.add_photo_alternate_outlined,
                    size: 14,
                    color: Colors.white.withOpacity(.82),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    replaced ? '更换背景' : '上传背景',
                    style: TextStyle(
                      color: Colors.white.withOpacity(.82),
                      fontSize: 9.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _backButton() {
    return Tooltip(
      message: '返回',
      child: Material(
        color: Colors.black.withOpacity(.42),
        shape: const CircleBorder(),
        child: InkWell(
          onTap: () {
            final onClose = widget.onClose;
            if (onClose != null) {
              onClose();
            } else {
              Navigator.of(context).maybePop();
            }
          },
          customBorder: const CircleBorder(),
          child: const SizedBox(
            width: 50,
            height: 50,
            child: Center(
              child: Icon(
                Icons.chevron_left_rounded,
                size: 38,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _inventoryChip(String item, int count) {
    final important = item == '简易椰钩' || item == '椰子' || item == '新鲜椰肉';
    final quality = _bagQuality[item] ?? 1;
    final qualityColor = _qualityColor(quality);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: important
            ? _themeGreen.withOpacity(.055)
            : Colors.white.withOpacity(.040),
        border: Border.all(
          color: quality >= 9
              ? _rareGold.withOpacity(.44)
              : important
                  ? _themeGreen.withOpacity(.38)
                  : Colors.white.withOpacity(.09),
          width: .7,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                item,
                style: TextStyle(
                  color: Colors.white.withOpacity(.88),
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (count > 1) ...<Widget>[
                const SizedBox(width: 5),
                Text(
                  '×$count',
                  style: TextStyle(
                    color: Colors.white.withOpacity(.40),
                    fontSize: 8.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 2),
          Text(
            _qualityLabel(quality),
            style: TextStyle(
              color: qualityColor,
              fontSize: 6.9,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget? _buildContextActionBar() {
    final craftResult = _availableCraftResult;
    if (craftResult != null) {
      final summary = _availableCraftSummary;
      return AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
        decoration: BoxDecoration(
          color: _themeGreen.withOpacity(.045),
          border: Border(
            left: BorderSide(
              color: _themeGreen.withOpacity(.55),
              width: 2,
            ),
          ),
        ),
        child: Row(
          children: <Widget>[
            Icon(
              Icons.auto_fix_high_rounded,
              size: 14,
              color: _themeGreen.withOpacity(.88),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '可制作',
                    style: TextStyle(
                      color: Colors.white.withOpacity(.88),
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    summary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withOpacity(.40),
                      fontSize: 8,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: _craftAvailableRecipe,
                borderRadius: BorderRadius.zero,
                child: Container(
                  height: 30,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  color: _themeGreen.withOpacity(.88),
                  child: const Text(
                    '制作',
                    style: TextStyle(
                      color: Color(0xFF000000),
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return null;
  }

  Widget _floatingCraftButton() {
    final result = _availableCraftResult;
    if (result == null) return const SizedBox.shrink();
    return Material(
      color: Colors.black.withOpacity(.58),
      shape: RoundedRectangleBorder(
        side: BorderSide(color: Colors.white.withOpacity(.34), width: .8),
        borderRadius: BorderRadius.zero,
      ),
      child: InkWell(
        onTap: _craftAvailableRecipe,
        borderRadius: BorderRadius.zero,
        child: const SizedBox(
          height: 34,
          width: 58,
          child: Center(
            child: Text(
              '制作',
              style: TextStyle(
                color: Colors.white,
                fontSize: 9.2,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMapPanel() => _buildWalkStage();

  Widget _buildMessagePanel() {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: double.infinity,
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _completed
            ? _themeGreen.withOpacity(.055)
            : Colors.white.withOpacity(.032),
        border: Border.all(
          color: _completed
              ? _themeGreen.withOpacity(.30)
              : Colors.white.withOpacity(.075),
          width: .7,
        ),
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          _message,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white.withOpacity(.73),
            fontSize: 9.6,
            height: 1.42,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildBagPanel({bool fill = false}) {
    final body = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(.022),
        border: Border.all(color: Colors.white.withOpacity(.065), width: .7),
      ),
      child: _bag.isEmpty
          ? Center(
              child: Text(
                '还没有搜刮到物品',
                style: TextStyle(
                  color: Colors.white.withOpacity(.24),
                  fontSize: 9,
                ),
              ),
            )
          : SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Wrap(
                spacing: 7,
                runSpacing: 7,
                children: _bag.entries
                    .map((entry) => _inventoryChip(entry.key, entry.value))
                    .toList(),
              ),
            ),
    );

    final action = _buildContextActionBar();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              '探索收获',
              style: TextStyle(
                color: Colors.white.withOpacity(.84),
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            const Spacer(),
            Text(
              '${_bag.values.fold<int>(0, (sum, value) => sum + value)} 件',
              style: TextStyle(
                color: Colors.white.withOpacity(.26),
                fontSize: 8.2,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 48,
          child: action ??
              Container(
                width: double.infinity,
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(.014),
                  border: Border.all(
                    color: Colors.white.withOpacity(.035),
                    width: .7,
                  ),
                ),
                child: Text(
                  '继续探索，关键操作会在这里出现。',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withOpacity(.20),
                    fontSize: 8,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
        ),
        const SizedBox(height: 8),
        if (fill) Expanded(child: body) else SizedBox(height: 82, child: body),
      ],
    );
  }

  Widget _buildWideBody() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1040),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 18),
          child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(child: _buildMapPanel()),
              ],
            ),
          ),
          const SizedBox(width: 24),
          SizedBox(
            width: 276,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _buildMessagePanel(),
                const SizedBox(height: 14),
                Expanded(child: _buildBagPanel(fill: true)),
                const SizedBox(height: 10),
                Text(
                  _remote
                      ? '提示 · 靠近危险点可进入战斗，材料齐全后自动出现制作入口'
                      : '提示 · 微红代表危险，材料齐全后自动出现制作入口',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withOpacity(.22),
                    fontSize: 7.9,
                    fontWeight: FontWeight.w600,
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

  Widget _buildCompactBody() {
    final action = _buildContextActionBar();
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(child: _buildMapPanel()),
          const SizedBox(height: 7),
          _buildMessagePanel(),
          if (action != null) ...<Widget>[
            const SizedBox(height: 7),
            SizedBox(height: 48, child: action),
          ],
          const SizedBox(height: 7),
          Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(.022),
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: Colors.white.withOpacity(.055), width: .6),
            ),
            child: Text(
              _bag.isEmpty
                  ? '探索收获 · 暂无'
                  : '探索收获 · ${_bag.values.fold<int>(0, (sum, value) => sum + value)} 件',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withOpacity(.46),
                fontSize: 8.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.embedded) {
      return Material(
        color: Colors.transparent,
        child: _buildWalkStage(),
      );
    }

    return Material(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          _buildWalkStage(),
          SafeArea(
            child: Stack(
              children: <Widget>[
                Positioned(
                  left: 10,
                  top: 10,
                  child: _backButton(),
                ),
                if (_availableCraftResult != null)
                  Positioned(
                    right: 10,
                    top: 52,
                    child: _floatingCraftButton(),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}


class _WalkTerrainBlob {
  const _WalkTerrainBlob({
    required this.center,
    required this.radiusX,
    required this.radiusY,
    required this.rotation,
    required this.seed,
  });

  final Offset center;
  final double radiusX;
  final double radiusY;
  final double rotation;
  final int seed;
}

Path _walkTerrainBlobPath(_WalkTerrainBlob blob, {double scale = 1.0}) {
  const pointCount = 22;
  final random = math.Random(blob.seed);
  final points = <Offset>[];
  final cosA = math.cos(blob.rotation);
  final sinA = math.sin(blob.rotation);

  for (var i = 0; i < pointCount; i++) {
    final angle = i / pointCount * math.pi * 2;
    final wave = math.sin(angle * 3 + blob.seed * .0001) * .055 +
        math.sin(angle * 5 + blob.seed * .00003) * .035;
    final noise = (random.nextDouble() - .5) * .11;
    final radius = (1.0 + wave + noise).clamp(.80, 1.16).toDouble();
    final localX = math.cos(angle) * blob.radiusX * scale * radius;
    final localY = math.sin(angle) * blob.radiusY * scale * radius;
    points.add(
      blob.center +
          Offset(
            localX * cosA - localY * sinA,
            localX * sinA + localY * cosA,
          ),
    );
  }

  if (points.isEmpty) return Path();
  Offset midpoint(Offset a, Offset b) => Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
  final path = Path();
  final firstMid = midpoint(points.last, points.first);
  path.moveTo(firstMid.dx, firstMid.dy);
  for (var i = 0; i < points.length; i++) {
    final current = points[i];
    final next = points[(i + 1) % points.length];
    final mid = midpoint(current, next);
    path.quadraticBezierTo(current.dx, current.dy, mid.dx, mid.dy);
  }
  path.close();
  return path;
}

class _WalkTerrainPainter extends CustomPainter {
  const _WalkTerrainPainter({
    required this.landPath,
    required this.contourPaths,
  });

  final Path? landPath;
  final List<Path> contourPaths;

  @override
  void paint(Canvas canvas, Size size) {
    final land = landPath;
    if (size.isEmpty || land == null) return;

    final outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addPath(land, Offset.zero);
    canvas.drawPath(
      outside,
      Paint()
        ..color = Colors.black.withOpacity(.84)
        ..style = PaintingStyle.fill,
    );

    canvas.drawPath(
      land,
      Paint()
        ..color = Colors.white.withOpacity(.026)
        ..style = PaintingStyle.fill,
    );

    // 双层地图边界：外层暗线负责和背景分层，内层细亮线负责可读性。
    // 不使用发光/blur，避免“科幻 HUD”感，同时保持 Web 端轻量。
    canvas.drawPath(
      land,
      Paint()
        ..color = Colors.black.withOpacity(.58)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      land,
      Paint()
        ..color = Colors.white.withOpacity(.20)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25
        ..strokeJoin = StrokeJoin.round,
    );

    // 等高线也已经在地图生成时预计算；这里只绘制缓存 Path。
    for (var i = 0; i < contourPaths.length; i++) {
      canvas.drawPath(
        contourPaths[i],
        Paint()
          ..color = Colors.white.withOpacity(i.isEven ? .034 : .022)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .7,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WalkTerrainPainter oldDelegate) {
    return !identical(oldDelegate.landPath, landPath) ||
        !identical(oldDelegate.contourPaths, contourPaths);
  }
}

class _WalkNearbyWallOutlinePainter extends CustomPainter {
  const _WalkNearbyWallOutlinePainter({
    required this.landPath,
    required this.player,
    required this.radius,
  });

  final Path? landPath;
  final Offset player;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final land = landPath;
    if (land == null || size.isEmpty || radius <= 0) return;

    // 只保留角色附近的墙边，避免整张地图都变成明显的描边地图。
    canvas.save();
    canvas.clipPath(
      Path()..addOval(Rect.fromCircle(center: player, radius: radius)),
    );

    // 一层较宽、极淡的灰线托底，再叠一层细线。
    // 不使用 blur / glow，保持“墙的轮廓”而不是角色发光。
    canvas.drawPath(
      land,
      Paint()
        ..color = const Color(0xFF8B9096).withOpacity(.20)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      land,
      Paint()
        ..color = const Color(0xFFC1C4C8).withOpacity(.30)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.05
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _WalkNearbyWallOutlinePainter oldDelegate) {
    return !identical(oldDelegate.landPath, landPath) ||
        oldDelegate.player != player ||
        oldDelegate.radius != radius;
  }
}

class _WalkDarknessPainter extends CustomPainter {
  const _WalkDarknessPainter({
    required this.player,
    required this.visionRadius,
  });

  final Offset player;
  final double visionRadius;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || visionRadius <= 0) return;
    final shader = const RadialGradient(
      colors: <Color>[
        // 三段渐变足够保持黑暗探索氛围，也减少移动时的 shader 插值负担。
        Color(0x56000000),
        Color(0xD8000000),
        Color(0xFA000000),
      ],
      stops: <double>[0, .66, 1],
    ).createShader(
      Rect.fromCircle(center: player, radius: visionRadius),
    );
    canvas.drawRect(
      Offset.zero & size,
      Paint()..shader = shader,
    );
  }

  @override
  bool shouldRepaint(covariant _WalkDarknessPainter oldDelegate) {
    return oldDelegate.player != player ||
        oldDelegate.visionRadius != visionRadius;
  }
}

// 独立的格状组件，加入 Q 弹逻辑
class _FogTileWidget extends StatefulWidget {
  const _FogTileWidget({
    required this.index,
    required this.tile,
    required this.revealed,
    required this.searched,
    required this.frontier,
    required this.hasHook,
    required this.remote,
    required this.isRemoteRecipeInput,
    required this.nearbyInterest,
    required this.nearbyDanger,
    required this.isStartIndex,
    required this.onTap,
  });

  final int index;
  final _FogTileDef tile;
  final bool revealed;
  final bool searched;
  final bool frontier;
  final bool hasHook;
  final bool remote;
  final bool isRemoteRecipeInput;
  final int nearbyInterest;
  final int nearbyDanger;
  final bool isStartIndex;
  final VoidCallback onTap;

  @override
  State<_FogTileWidget> createState() => _FogTileWidgetState();
}

class _FogTileWidgetState extends State<_FogTileWidget> {
  bool _isPressed = false;

  Color _tileBorderColor() {
    if (!widget.revealed) {
      return widget.frontier
          ? Colors.white.withOpacity(.25)
          : Colors.white.withOpacity(.055);
    }
    if (widget.searched) return Colors.white.withOpacity(.055);
    if (widget.tile.kind == _FogTileKind.hazard ||
        widget.tile.kind == _FogTileKind.normalEnemy ||
        widget.tile.kind == _FogTileKind.eliteEnemy) {
      return const Color(0xFFFFFFFF).withOpacity(.46);
    }
    if (widget.tile.kind == _FogTileKind.cache) {
      return const Color(0xFFFFFFFF).withOpacity(.62);
    }
    if (widget.tile.kind == _FogTileKind.coconutTree && widget.hasHook) {
      return _themeGreen.withOpacity(.86);
    }
    if (widget.tile.kind == _FogTileKind.scavenge ||
        widget.tile.kind == _FogTileKind.genericItem ||
        widget.tile.kind == _FogTileKind.branch ||
        widget.tile.kind == _FogTileKind.stone ||
        widget.tile.kind == _FogTileKind.vine ||
        widget.tile.kind == _FogTileKind.bottle) {
      return _themeGreen.withOpacity(.40);
    }
    return Colors.white.withOpacity(.10);
  }

  IconData _tileIcon() {
    switch (widget.tile.kind) {
      case _FogTileKind.genericItem:
        return Icons.category_outlined;
      case _FogTileKind.normalEnemy:
        return Icons.pets_outlined;
      case _FogTileKind.eliteEnemy:
        return Icons.local_fire_department_outlined;
      case _FogTileKind.branch:
        return Icons.park_outlined;
      case _FogTileKind.stone:
        return Icons.landscape_outlined;
      case _FogTileKind.vine:
        return Icons.link_rounded;
      case _FogTileKind.coconutTree:
        return Icons.park_rounded;
      case _FogTileKind.bottle:
        return Icons.local_drink_outlined;
      case _FogTileKind.scavenge:
        return Icons.inventory_2_outlined;
      case _FogTileKind.cache:
        return Icons.star_border_rounded;
      case _FogTileKind.hazard:
        return Icons.warning_amber_rounded;
      case _FogTileKind.empty:
        return Icons.circle_outlined;
    }
  }

  Color _qualityColor(int quality) {
    if (quality >= 9) return const Color(0xFFFFFFFF).withOpacity(.96);
    if (quality >= 7) return const Color(0xFFFFFFFF).withOpacity(.94);
    if (quality >= 5) return const Color(0xFFFFFFFF).withOpacity(.92);
    if (quality >= 3) return _themeGreen.withOpacity(.90);
    return Colors.white.withOpacity(.50);
  }

  @override
  Widget build(BuildContext context) {
    Color background = Colors.white.withOpacity(.014);
    if (!widget.revealed && widget.frontier) background = Colors.white.withOpacity(.052);
    if (widget.revealed) background = Colors.white.withOpacity(.046);
    if (widget.searched) background = Colors.white.withOpacity(.020);
    final isEnemy = widget.tile.kind == _FogTileKind.normalEnemy || widget.tile.kind == _FogTileKind.eliteEnemy;
    
    if (widget.revealed && (widget.tile.kind == _FogTileKind.hazard || isEnemy)) {
      background = const Color(0xFFFFFFFF).withOpacity(.045);
    }
    if (widget.revealed && widget.tile.kind == _FogTileKind.cache && !widget.searched) {
      background = const Color(0xFFFFFFFF).withOpacity(.045);
    }
    if (widget.revealed && widget.tile.kind == _FogTileKind.coconutTree && widget.hasHook && !widget.searched) {
      background = _themeGreen.withOpacity(.075);
    }

    Widget content;
    if (!widget.revealed) {
      content = Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Container(
            width: widget.frontier ? 5 : 3,
            height: widget.frontier ? 5 : 3,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(widget.frontier ? .72 : .12),
              shape: BoxShape.circle,
            ),
          ),
          if (widget.frontier) ...<Widget>[
            const SizedBox(height: 5),
            Text(
              '探索',
              style: TextStyle(
                color: Colors.white.withOpacity(.42),
                fontSize: 7.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      );
    } else if (widget.isStartIndex) {
      content = Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Text(
            '起点',
            style: TextStyle(
              color: Colors.white.withOpacity(.92),
              fontSize: 10,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '海滩',
            style: TextStyle(
              color: Colors.white.withOpacity(.36),
              fontSize: 7.5,
            ),
          ),
        ],
      );
    } else if (widget.tile.kind == _FogTileKind.empty) {
      content = Center(
        child: widget.nearbyInterest == 0 && widget.nearbyDanger == 0
            ? Text(
                '·',
                style: TextStyle(
                  color: Colors.white.withOpacity(.20),
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              )
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (widget.nearbyInterest > 0) ...<Widget>[
                      Icon(
                        Icons.diamond_outlined,
                        size: 10,
                        color: Colors.white.withOpacity(.68),
                      ),
                      const SizedBox(width: 2),
                      Text(
                        '${widget.nearbyInterest}',
                        style: TextStyle(
                          color: Colors.white.withOpacity(.78),
                          fontSize: 8.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                    if (widget.nearbyInterest > 0 && widget.nearbyDanger > 0)
                      const SizedBox(width: 6),
                    if (widget.nearbyDanger > 0) ...<Widget>[
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 10,
                        color: const Color(0xFFFFFFFF).withOpacity(.78),
                      ),
                      const SizedBox(width: 1),
                      Text(
                        '${widget.nearbyDanger}',
                        style: TextStyle(
                          color: const Color(0xFFFFFFFF).withOpacity(.82),
                          fontSize: 8.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
      );
    } else {
      final actionable = !widget.searched &&
          widget.tile.kind != _FogTileKind.hazard &&
          (widget.tile.kind != _FogTileKind.coconutTree || widget.hasHook);
      final isHazard = widget.tile.kind == _FogTileKind.hazard;
      final isDanger = isHazard || isEnemy;
      final isRare = widget.tile.kind == _FogTileKind.cache ||
          widget.tile.kind == _FogTileKind.eliteEnemy ||
          widget.tile.rare;
      final iconColor = isDanger
          ? const Color(0xFFFFFFFF).withOpacity(.88)
          : isRare
              ? const Color(0xFFFFFFFF).withOpacity(.92)
              : actionable && widget.remote
                  ? _qualityColor(widget.tile.quality)
                  : actionable
                      ? _themeGreen.withOpacity(.86)
                      : Colors.white.withOpacity(.44);
                      
      late final String statusText;
      if (widget.searched) {
        statusText = '已处理';
      } else if (isHazard) {
        statusText = '危险';
      } else if (widget.tile.kind == _FogTileKind.eliteEnemy) {
        statusText = '高级 · Q${widget.tile.quality}';
      } else if (widget.tile.kind == _FogTileKind.normalEnemy) {
        statusText = '普通 · Q${widget.tile.quality}';
      } else if (widget.tile.kind == _FogTileKind.coconutTree && !widget.hasHook) {
        statusText = '需工具';
      } else if (widget.tile.kind == _FogTileKind.scavenge ||
          widget.tile.kind == _FogTileKind.cache) {
        statusText = '搜刮';
      } else if (widget.remote && widget.isRemoteRecipeInput) {
        statusText = '合成材料 · Q${widget.tile.quality}';
      } else if (actionable) {
        statusText = '拾取 · Q${widget.tile.quality}';
      } else {
        statusText = '';
      }

      content = Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(3, 4, 3, 3),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(_tileIcon(), size: 12.5, color: iconColor),
                const SizedBox(height: 2),
                Text(
                  widget.tile.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: isDanger && !widget.searched
                        ? const Color(0xFFFFFFFF).withOpacity(.88)
                        : Colors.white.withOpacity(widget.searched ? .28 : .90),
                    fontSize: 7.8,
                    height: 1.0,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (statusText.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    statusText,
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: isDanger
                          ? const Color(0xFFFFFFFF).withOpacity(.66)
                          : isRare
                              ? const Color(0xFFFFFFFF).withOpacity(.86)
                              : actionable
                                  ? _themeGreen.withOpacity(.80)
                                  : Colors.white.withOpacity(.32),
                      fontSize: 6.4,
                      height: 1.0,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (widget.tile.rare && !widget.searched)
            Positioned(
              top: 2,
              right: 2,
              child: Icon(
                Icons.star_rounded,
                size: 7,
                color: const Color(0xFFFFFFFF).withOpacity(.92),
              ),
            ),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.all(2.0),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _isPressed = true),
        onTapUp: (_) => setState(() => _isPressed = false),
        onTapCancel: () => setState(() => _isPressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _isPressed ? 0.88 : 1.0,
          duration: Duration(milliseconds: _isPressed ? 150 : 600),
          curve: _isPressed ? Curves.easeOutCubic : Curves.elasticOut,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 170),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              color: background,
              border: Border.all(
                color: _tileBorderColor(),
                width: widget.frontier ||
                        widget.tile.kind == _FogTileKind.cache ||
                        widget.tile.kind == _FogTileKind.hazard ||
                        isEnemy ||
                        (widget.tile.kind == _FogTileKind.coconutTree && widget.hasHook)
                    ? .9
                    : .6,
              ),
              boxShadow: widget.revealed &&
                      !widget.searched &&
                      (widget.tile.kind == _FogTileKind.cache ||
                          widget.tile.kind == _FogTileKind.eliteEnemy ||
                          (widget.tile.kind == _FogTileKind.coconutTree && widget.hasHook))
                  ? <BoxShadow>[
                      BoxShadow(
                        color: widget.tile.kind == _FogTileKind.cache
                            ? const Color(0xFFFFFFFF).withOpacity(.08)
                            : _themeGreen.withOpacity(.09),
                        blurRadius: 10,
                      ),
                    ]
                  : const <BoxShadow>[],
            ),
            child: content,
          ),
        ),
      ),
    );
  }
}


class _SurroundPickupRewardToast extends StatefulWidget {
  const _SurroundPickupRewardToast({
    required this.text,
    required this.onCompleted,
    this.assetPath = '',
    this.assetPaths = const <String>[],
    this.rewardType = '',
    this.rewardTypes = const <String>[],
  });

  final String text;
  final VoidCallback onCompleted;
  final String assetPath;
  final List<String> assetPaths;
  final String rewardType;
  final List<String> rewardTypes;

  @override
  State<_SurroundPickupRewardToast> createState() =>
      _SurroundPickupRewardToastState();
}

class _SurroundPickupRewardToastState extends State<_SurroundPickupRewardToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<double> _offsetY;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1750),
    );

    _opacity = TweenSequence<double>(<TweenSequenceItem<double>>[
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 0, end: 1)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 18,
      ),
      TweenSequenceItem<double>(
        tween: ConstantTween<double>(1),
        weight: 57,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 1, end: 0)
            .chain(CurveTween(curve: Curves.easeInCubic)),
        weight: 25,
      ),
    ]).animate(_controller);

    _offsetY = TweenSequence<double>(<TweenSequenceItem<double>>[
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 30, end: 0)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 34,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 0, end: -7)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 41,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: -7, end: -22)
            .chain(CurveTween(curve: Curves.easeInCubic)),
        weight: 25,
      ),
    ]).animate(_controller);

    _scale = TweenSequence<double>(<TweenSequenceItem<double>>[
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: .96, end: 1)
            .chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 28,
      ),
      TweenSequenceItem<double>(
        tween: ConstantTween<double>(1),
        weight: 72,
      ),
    ]).animate(_controller);

    _controller.forward().whenComplete(widget.onCompleted);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _rewardVisual(String assetPath, String rewardType) {
    final type = rewardType.trim().toLowerCase();
    final fallbackIcon = _surroundRewardFallbackIcon(type);
    final fallback = fallbackIcon == null
        ? const SizedBox.shrink()
        : Icon(
            fallbackIcon,
            size: 34,
            color: Colors.white.withOpacity(.94),
          );
    if (assetPath.trim().isEmpty) return fallback;
    return Image.asset(
      assetPath.trim(),
      width: 38,
      height: 38,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => fallback,
    );
  }

  @override
  Widget build(BuildContext context) {
    final primaryType = widget.rewardType.trim().toLowerCase();
    final visualCount = math.max(widget.assetPaths.length, widget.rewardTypes.length);
    final hasVisuals = widget.assetPath.isNotEmpty ||
        widget.assetPaths.any((path) => path.trim().isNotEmpty) ||
        _surroundRewardFallbackIcon(primaryType) != null ||
        widget.rewardTypes.any(
          (type) => _surroundRewardFallbackIcon(type) != null,
        );
    return IgnorePointer(
      child: Material(
        type: MaterialType.transparency,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            return Opacity(
              opacity: _opacity.value.clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset(0, _offsetY.value),
                child: Transform.scale(
                  scale: _scale.value,
                  child: child,
                ),
              ),
            );
          },
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (hasVisuals) ...<Widget>[
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (widget.assetPath.isNotEmpty || primaryType.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(right: 3),
                          child: _rewardVisual(widget.assetPath, primaryType),
                        ),
                      for (var index = 0; index < visualCount; index++)
                        Padding(
                          padding: const EdgeInsets.only(right: 3),
                          child: _rewardVisual(
                            index < widget.assetPaths.length
                                ? widget.assetPaths[index]
                                : '',
                            index < widget.rewardTypes.length
                                ? widget.rewardTypes[index]
                                : '',
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    widget.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      inherit: false,
                      color: Colors.white,
                      fontSize: 15,
                      height: 1.15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: .16,
                      decoration: TextDecoration.none,
                      decorationColor: Colors.transparent,
                      shadows: <Shadow>[
                        Shadow(
                          color: Color(0xB3000000),
                          blurRadius: 8,
                          offset: Offset(0, 2),
                        ),
                        Shadow(
                          color: Color(0x52000000),
                          blurRadius: 16,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SurroundingsHeader extends StatelessWidget {
  const _SurroundingsHeader({
    required this.title,
    this.onClose,
  });

  final String title;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 620;

    return SizedBox(
      height: compact ? 52 : 56,
      child: Padding(
        padding: EdgeInsets.only(
          left: compact ? 15 : 18,
          right: compact ? 9 : 11,
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withOpacity(0.94),
                  fontSize: compact ? 15.5 : 16.5,
                  height: 1.05,
                  fontWeight: FontWeight.w700,
                  letterSpacing: .08,
                ),
              ),
            ),
            if (onClose != null)
              Tooltip(
                message: '关闭',
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(21),
                  child: _SurroundNoBlur(
                    filter: ImageFilter.blur(sigmaX: 2, sigmaY: 2),
                    child: Container(
                      color: Colors.black.withOpacity(0.15),
                      child: IconButton(
                        onPressed: onClose,
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 19,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

enum _SurroundTutorialVisual { explore, merge, collect, arrange }

class _SurroundTutorialStep extends StatelessWidget {
  const _SurroundTutorialStep({
    required this.number,
    required this.icon,
    required this.title,
    required this.text,
    required this.visual,
    this.last = false,
  });

  final String number;
  final IconData icon;
  final String title;
  final String text;
  final _SurroundTutorialVisual visual;
  final bool last;

  Widget _node(
    String label, {
    bool green = false,
    bool mergeReady = false,
    bool plus = false,
    double width = 82,
  }) {
    final bgColor = green
        ? _themeGreen.withOpacity(0.15)
        : mergeReady
            ? _themeGreen.withOpacity(0.1)
            : Colors.white.withOpacity(0.055);
    final borderColor = green
        ? _themeGreen.withOpacity(0.9)
        : mergeReady
            ? _themeGreen.withOpacity(0.5)
            : Colors.white.withOpacity(0.12);
    final textColor = green ? _themeGreen : Colors.white.withOpacity(0.85);

    return ClipRRect(
      borderRadius: BorderRadius.zero,
      child: _SurroundNoBlur(
        filter: ImageFilter.blur(sigmaX: 2, sigmaY: 2),
        child: Container(
          width: width,
          height: 30,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 7),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.zero,
            border: Border.all(
              color: borderColor,
              width: mergeReady ? 1.25 : 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: textColor,
                    fontSize: 9.4,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (plus) ...<Widget>[
                const SizedBox(width: 4),
                const Text(
                  '+',
                  style: TextStyle(
                    color: _themeGreen,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _visual() {
    switch (visual) {
      case _SurroundTutorialVisual.explore:
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            _node('环境细节', plus: true, width: 92),
            const SizedBox(width: 10),
            Icon(Icons.touch_app_outlined, size: 18, color: Colors.white.withOpacity(0.3)),
          ],
        );
      case _SurroundTutorialVisual.merge:
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            _node('长条材料', width: 76),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 7),
              child: Icon(Icons.arrow_forward_rounded, size: 16, color: Colors.white.withOpacity(0.3)),
            ),
            _node('锋利碎片', mergeReady: true, width: 76),
          ],
        );
      case _SurroundTutorialVisual.collect:
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            _node('尖木棍', green: true, width: 82),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Icon(Icons.arrow_forward_rounded, size: 16, color: Colors.white.withOpacity(0.3)),
            ),
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(.1),
                borderRadius: BorderRadius.zero,
                border: Border.all(color: Colors.white.withOpacity(.15)),
              ),
              child: Icon(Icons.inventory_2_outlined, size: 16, color: Colors.white.withOpacity(0.7)),
            ),
          ],
        );
      case _SurroundTutorialVisual.arrange:
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Transform.translate(offset: const Offset(0, 5), child: _node('物品 A', width: 64)),
            const SizedBox(width: 6),
            const Icon(Icons.center_focus_weak_rounded, size: 19, color: _themeGreen),
            const SizedBox(width: 6),
            Transform.translate(offset: const Offset(0, -5), child: _node('物品 B', width: 64)),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.04), // 极轻微的提亮
          borderRadius: BorderRadius.zero,
          border: Border.all(color: Colors.white.withOpacity(0.08)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                SizedBox(
                  width: 25,
                  child: Text(
                    number,
                    style: const TextStyle(
                      color: _themeGreen,
                      fontSize: 9.4,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .3,
                    ),
                  ),
                ),
                Icon(icon, size: 14, color: Colors.white.withOpacity(0.5)),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.4,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 9),
            Container(
              width: double.infinity,
              height: 54,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.035),
                borderRadius: BorderRadius.zero,
              ),
              child: _visual(),
            ),
            const SizedBox(height: 8),
            Text(
              text,
              style: TextStyle(
                color: Colors.white.withOpacity(0.6),
                fontSize: 10.2,
                height: 1.45,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SurroundStage extends StatefulWidget {
  const _SurroundStage({
    required this.defs,
    required this.visible,
    required this.positions,
    required this.parentOf,
    required this.isExplorable,
    required this.isExhausted,
    required this.isDraggable,
    required this.activeId,
    required this.draggingId,
    required this.mergeTargetId,
    required this.revealing,
    required this.collecting,
    required this.onResetLayout,
    required this.onTutorial,
    required this.onTap,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
  });

  final Map<String, _SurroundNodeDef> defs;
  final Set<String> visible;
  final Map<String, Offset> positions;
  final String? Function(String id) parentOf;
  final bool Function(String id) isExplorable;
  final bool Function(String id) isExhausted;
  final bool Function(String id) isDraggable;
  final String activeId;
  final String? draggingId;
  final String? mergeTargetId;
  final Set<String> revealing;
  final Set<String> collecting;
  final VoidCallback onResetLayout;
  final VoidCallback onTutorial;
  final Future<void> Function(String id) onTap;
  final void Function(String id) onDragStart;
  final void Function(String id, DragUpdateDetails details, Size size)
      onDragUpdate;
  final void Function(String id) onDragEnd;

  @override
  State<_SurroundStage> createState() => _SurroundStageState();
}

class _SurroundStageState extends State<_SurroundStage> {
  final TransformationController _viewController = TransformationController();

  Size _lastViewportSize = Size.zero;
  Size _lastCanvasSize = Size.zero;
  bool _didInitialFit = false;
  bool _fitScheduled = false;
  bool _userTransformed = false;
  bool _needsRefit = true;
  bool _nodePointerActive = false;

  @override
  void didUpdateWidget(covariant _SurroundStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final visibleChanged = widget.visible.length != oldWidget.visible.length ||
        !widget.visible.containsAll(oldWidget.visible) ||
        !oldWidget.visible.containsAll(widget.visible);
    if (visibleChanged && !_userTransformed) {
      _needsRefit = true;
    }
  }

  @override
  void dispose() {
    _viewController.dispose();
    super.dispose();
  }

  Size _canvasSizeFor(Size viewportSize) {
    return Size(
      math.max(viewportSize.width * 1.34, 760.0),
      math.max(viewportSize.height * 1.28, 520.0),
    );
  }

  Rect _visibleBounds(Size canvasSize) {
    if (widget.visible.isEmpty) {
      return Offset.zero & canvasSize;
    }

    double minX = double.infinity;
    double minY = double.infinity;
    double maxX = -double.infinity;
    double maxY = -double.infinity;

    for (final id in widget.visible) {
      final def = widget.defs[id];
      if (def == null) continue;
      final p = widget.positions[id] ?? def.position;
      final center = Offset(p.dx * canvasSize.width, p.dy * canvasSize.height);
      final emphasized =
          def.collectible || def.type == _SurroundNodeType.encounter;
      final halfWidth = emphasized ? 78.0 : 70.0;
      final halfHeight = emphasized ? 30.0 : 24.0;
      minX = math.min(minX, center.dx - halfWidth);
      minY = math.min(minY, center.dy - halfHeight);
      maxX = math.max(maxX, center.dx + halfWidth);
      maxY = math.max(maxY, center.dy + halfHeight);
    }

    if (!minX.isFinite || !minY.isFinite || !maxX.isFinite || !maxY.isFinite) {
      return Offset.zero & canvasSize;
    }

    const padding = 54.0;
    return Rect.fromLTRB(
      (minX - padding).clamp(0.0, canvasSize.width),
      (minY - padding).clamp(0.0, canvasSize.height),
      (maxX + padding).clamp(0.0, canvasSize.width),
      (maxY + padding).clamp(0.0, canvasSize.height),
    );
  }

  void _scheduleFit(Size viewportSize, Size canvasSize, {bool force = false}) {
    _lastViewportSize = viewportSize;
    _lastCanvasSize = canvasSize;

    if (!force && _didInitialFit && !_needsRefit) return;
    if (_fitScheduled) return;
    _fitScheduled = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _fitScheduled = false;
      if (!mounted) return;
      if (!force && _userTransformed) return;
      _fitToVisible(viewportSize, canvasSize);
    });
  }

  void _fitToVisible(Size viewportSize, Size canvasSize) {
    if (viewportSize.width <= 0 || viewportSize.height <= 0) return;

    final bounds = _visibleBounds(canvasSize);
    final safeWidth = math.max(bounds.width, 1.0);
    final safeHeight = math.max(bounds.height, 1.0);

    final scale = math.min(
      viewportSize.width / safeWidth,
      viewportSize.height / safeHeight,
    ).clamp(0.38, 1.12).toDouble();

    final tx = viewportSize.width / 2 - bounds.center.dx * scale;
    final ty = viewportSize.height / 2 - bounds.center.dy * scale;

    _viewController.value = Matrix4.identity()
      ..translate(tx, ty)
      ..scale(scale);

    _didInitialFit = true;
    _needsRefit = false;
  }

  void _resetLayoutAndView() {
    widget.onResetLayout();
    _userTransformed = false;
    _needsRefit = true;
    if (_lastViewportSize != Size.zero && _lastCanvasSize != Size.zero) {
      _scheduleFit(_lastViewportSize, _lastCanvasSize, force: true);
    }
  }

  void _setNodePointerActive(bool active) {
    if (_nodePointerActive == active || !mounted) return;
    setState(() => _nodePointerActive = active);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportSize = Size(constraints.maxWidth, constraints.maxHeight);
        final canvasSize = _canvasSizeFor(viewportSize);

        final sizeChanged = viewportSize != _lastViewportSize ||
            canvasSize != _lastCanvasSize;
        _lastViewportSize = viewportSize;
        _lastCanvasSize = canvasSize;
        if (!_didInitialFit || _needsRefit || (sizeChanged && !_userTransformed)) {
          _scheduleFit(viewportSize, canvasSize);
        }

        return ClipRect(
          child: Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.hardEdge,
            children: <Widget>[
              InteractiveViewer(
                transformationController: _viewController,
                constrained: false,
                boundaryMargin: const EdgeInsets.all(260),
                minScale: .38,
                maxScale: 2.4,
                panEnabled: !_nodePointerActive,
                scaleEnabled: true,
                trackpadScrollCausesScale: true,
                clipBehavior: Clip.none,
                onInteractionStart: (_) {
                  _userTransformed = true;
                },
                child: SizedBox(
                  width: canvasSize.width,
                  height: canvasSize.height,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _SurroundLinePainter(
                            positions: widget.positions,
                            visible: widget.visible,
                            parentOf: widget.parentOf,
                          ),
                        ),
                      ),
                      for (final id in widget.visible)
                        if (widget.defs[id] != null)
                          _positionedNode(
                            context,
                            canvasSize,
                            id,
                            widget.defs[id]!,
                          ),
                      if (widget.draggingId != null &&
                          widget.mergeTargetId != null)
                        _mergeHint(
                          canvasSize,
                          widget.draggingId!,
                          widget.mergeTargetId!,
                        ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 10,
                bottom: 12,
                child: IgnorePointer(
                  child: Text(
                    '拖动画布 · 双指 / 滚轮缩放',
                    style: TextStyle(
                      color: Colors.white.withOpacity(.30),
                      fontSize: 8.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 8,
                bottom: 10,
                child: _SurroundStageStatus(
                  onResetLayout: _resetLayoutAndView,
                  onTutorial: widget.onTutorial,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _positionedNode(
    BuildContext context,
    Size size,
    String id,
    _SurroundNodeDef def,
  ) {
    final p = widget.positions[id] ?? def.position;
    final compact = size.width < 560;
    final width = math
        .min(compact ? 112.0 : 132.0, math.max(88.0, size.width * .19))
        .toDouble();
    final height = def.collectible || def.type == _SurroundNodeType.encounter
        ? (compact ? 43.0 : 46.0)
        : (compact ? 34.0 : 37.0);
    final center = Offset(p.dx * size.width, p.dy * size.height);
    final left = (center.dx - width / 2)
        .clamp(2.0, math.max(2.0, size.width - width - 2));
    final top = (center.dy - height / 2)
        .clamp(2.0, math.max(2.0, size.height - height - 2));
    final mergeReady = id == widget.mergeTargetId ||
        (id == widget.draggingId && widget.mergeTargetId != null);

    return Positioned(
      left: left.toDouble(),
      top: top.toDouble(),
      width: width,
      height: height,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 120),
        opacity: widget.revealing.contains(id) ? .72 : 1,
        curve: Curves.easeOut,
        child: AnimatedScale(
          duration: const Duration(milliseconds: 120),
          scale: widget.revealing.contains(id)
              ? .985
              : (id == widget.draggingId ? 1.015 : 1),
          curve: Curves.easeOut,
          child: _SurroundNodeButton(
            def: def,
            active: widget.activeId == id,
            explorable: widget.isExplorable(id),
            exhausted: widget.isExhausted(id),
            draggable: widget.isDraggable(id),
            dragging: widget.draggingId == id,
            mergeReady: mergeReady,
            collecting: widget.collecting.contains(id),
            onTap: () => widget.onTap(id),
            onPointerDown: () => _setNodePointerActive(true),
            onPointerUp: () => _setNodePointerActive(false),
            onPanStart:
                widget.isDraggable(id) ? (_) => widget.onDragStart(id) : null,
            onPanUpdate: widget.isDraggable(id)
                ? (details) => widget.onDragUpdate(id, details, size)
                : null,
            onPanEnd:
                widget.isDraggable(id) ? (_) => widget.onDragEnd(id) : null,
            onPanCancel:
                widget.isDraggable(id) ? () => widget.onDragEnd(id) : null,
          ),
        ),
      ),
    );
  }

  Widget _mergeHint(Size size, String a, String b) {
    final pa = widget.positions[a];
    final pb = widget.positions[b];
    if (pa == null || pb == null) return const SizedBox.shrink();
    final midpoint = Offset(
      (pa.dx + pb.dx) * size.width / 2,
      (pa.dy + pb.dy) * size.height / 2,
    );
    const width = 70.0;
    const height = 23.0;
    return Positioned(
      left: (midpoint.dx - width / 2)
          .clamp(4.0, math.max(4.0, size.width - width - 4))
          .toDouble(),
      top: (midpoint.dy - 34)
          .clamp(4.0, math.max(4.0, size.height - height - 4))
          .toDouble(),
      width: width,
      height: height,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: _themeGreen.withOpacity(0.16),
            borderRadius: BorderRadius.zero,
            border: Border.all(color: _themeGreen.withOpacity(0.45)),
          ),
          child: const Center(
            child: Text(
              '松开组合',
              style: TextStyle(
                color: _themeGreen,
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SurroundStageStatus extends StatelessWidget {
  const _SurroundStageStatus({
    required this.onResetLayout,
    required this.onTutorial,
  });

  final VoidCallback onResetLayout;
  final VoidCallback onTutorial;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 1, bottom: 1),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Tooltip(
            message: '归位节点',
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onResetLayout,
                borderRadius: BorderRadius.zero,
                child: SizedBox(
                  width: 34,
                  height: 34,
                  child: Icon(
                    Icons.center_focus_weak_rounded,
                    size: 16,
                    color: Colors.white.withOpacity(0.58),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 2),
          Tooltip(
            message: '玩法教程',
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onTutorial,
                borderRadius: BorderRadius.zero,
                child: SizedBox(
                  width: 34,
                  height: 34,
                  child: Icon(
                    Icons.help_outline_rounded,
                    size: 16,
                    color: Colors.white.withOpacity(0.58),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SurroundNodeButton extends StatefulWidget {
  const _SurroundNodeButton({
    required this.def,
    required this.active,
    required this.explorable,
    required this.exhausted,
    required this.draggable,
    required this.dragging,
    required this.mergeReady,
    required this.collecting,
    required this.onTap,
    this.onPointerDown,
    this.onPointerUp,
    this.onPanStart,
    this.onPanUpdate,
    this.onPanEnd,
    this.onPanCancel,
  });

  final _SurroundNodeDef def;
  final bool active;
  final bool explorable;
  final bool exhausted;
  final bool draggable;
  final bool dragging;
  final bool mergeReady;
  final bool collecting;
  final VoidCallback onTap;
  final VoidCallback? onPointerDown;
  final VoidCallback? onPointerUp;
  final GestureDragStartCallback? onPanStart;
  final GestureDragUpdateCallback? onPanUpdate;
  final GestureDragEndCallback? onPanEnd;
  final VoidCallback? onPanCancel;

  @override
  State<_SurroundNodeButton> createState() => _SurroundNodeButtonState();
}

class _SurroundNodeButtonState extends State<_SurroundNodeButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  bool _isPressed = false; // 触控 Q弹 核心状态

  bool get _shouldPulse =>
      widget.def.collectible ||
      widget.def.type == _SurroundNodeType.encounter ||
      widget.mergeReady;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1050),
    );
    _syncPulse();
  }

  @override
  void didUpdateWidget(covariant _SurroundNodeButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.def.collectible != widget.def.collectible ||
        oldWidget.def.type != widget.def.type ||
        oldWidget.mergeReady != widget.mergeReady) {
      _syncPulse();
    }
  }

  void _syncPulse() {
    if (_shouldPulse) {
      if (!_pulseController.isAnimating) {
        _pulseController.repeat(reverse: true);
      }
    } else {
      _pulseController.stop();
      _pulseController.value = 0;
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final def = widget.def;
    final collectible = def.collectible;
    final encounter = def.type == _SurroundNodeType.encounter;
    final encounterQualityColor = _surroundQualityColor(def.quality);

    final pulse = Curves.easeInOut.transform(_pulseController.value);

    Color bgColor = Colors.white.withOpacity(0.055);
    Color borderColor = Colors.white.withOpacity(0.08);
    Color textColor = Colors.white.withOpacity(0.85);
    List<BoxShadow> glow = const <BoxShadow>[];

    if (widget.exhausted) {
      bgColor = Colors.white.withOpacity(0.025);
      textColor = Colors.white.withOpacity(0.3);
      borderColor = Colors.transparent;
    }

    if (widget.active && !collectible && !widget.mergeReady) {
      bgColor = Colors.white.withOpacity(0.1);
      borderColor = const Color(0xFFFFFFFF).withOpacity(0.8);
      textColor = Colors.white;
    }

    if (widget.mergeReady && !collectible) {
      bgColor = const Color(0xFFFFFFFF).withOpacity(0.08 + 0.05 * pulse);
      borderColor = const Color(0xFFFFFFFF).withOpacity(0.4 + 0.2 * pulse);
    }

    if (collectible) {
      bgColor = Colors.white.withOpacity(0.075);
      textColor = Colors.white.withOpacity(0.94);
      borderColor = const Color(0xFFFFFFFF).withOpacity(0.88);
      glow = [
        BoxShadow(
          color: const Color(0xFFFFFFFF).withOpacity(0.10 + 0.08 * pulse),
          blurRadius: 14,
          spreadRadius: 0.6,
        ),
      ];
    }

    if (encounter) {
      bgColor = const Color(0xFFFFFFFF).withOpacity(0.10 + 0.03 * pulse);
      borderColor = encounterQualityColor.withOpacity(0.72 + 0.16 * pulse);
      textColor = Colors.white;
      glow = <BoxShadow>[
        BoxShadow(
          color: encounterQualityColor.withOpacity(0.08 + 0.06 * pulse),
          blurRadius: 15,
        ),
      ];
    }

    final selectedScale = widget.active && !collectible && !widget.mergeReady ? 1.022 : 1.0;
    final pulseScale = collectible || encounter
        ? 1 + .009 * pulse
        : widget.mergeReady
            ? 1 + .013 * pulse
            : 1.0;

    // 加入按下时的缩小倍率
    final targetScale = pulseScale * selectedScale * (_isPressed ? 0.88 : 1.0);

    return Semantics(
      button: true,
      label: def.label,
      hint: collectible
          ? '点击拾取并放入背包'
          : encounter
              ? '点击进入战斗'
              : null,
      child: MouseRegion(
        cursor: widget.draggable
            ? SystemMouseCursors.grab
            : SystemMouseCursors.click,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (_) {
            setState(() => _isPressed = true);
            widget.onPointerDown?.call();
          },
          onPointerUp: (_) {
            setState(() => _isPressed = false);
            widget.onPointerUp?.call();
          },
          onPointerCancel: (_) {
            setState(() => _isPressed = false);
            widget.onPointerUp?.call();
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.dragging ? null : widget.onTap,
            // 修复点：直接使用父级传下来的参数，无需再次判断
            onPanStart: widget.onPanStart,
            onPanUpdate: widget.onPanUpdate,
            onPanEnd: widget.onPanEnd,
            onPanCancel: widget.onPanCancel,
            child: AnimatedScale(
              scale: targetScale,
              duration: Duration(milliseconds: _isPressed ? 150 : 600),
              curve: _isPressed ? Curves.easeOutCubic : Curves.elasticOut,
              child: ClipRect(
                child: Container(
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.zero,
                    border: Border.all(
                      color: borderColor,
                      width: 0.8,
                    ),
                    boxShadow: glow,
                  ),
                  padding: EdgeInsets.symmetric(
                    horizontal: collectible ? 7 : 10,
                    vertical: collectible ? 4 : 0,
                  ),
                  child: collectible
                        ? Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Container(
                                    width: 18,
                                    height: 18,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFFFFF).withOpacity(0.14),
                                      border: Border.all(
                                        color: const Color(0xFFFFFFFF).withOpacity(0.34),
                                        width: .7,
                                      ),
                                    ),
                                    child: widget.collecting
                                        ? const SizedBox(
                                            width: 10,
                                            height: 10,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 1.4,
                                              color: Color(0xFFFFFFFF),
                                            ),
                                          )
                                        : const Icon(
                                            Icons.inventory_2_outlined,
                                            size: 11.5,
                                            color: Color(0xFFFFFFFF),
                                          ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      def.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: textColor,
                                        fontSize: 10.6,
                                        height: 1.05,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: .12,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFFFFF).withOpacity(0.10 + 0.04 * pulse),
                                      border: Border.all(
                                        color: const Color(0xFFFFFFFF).withOpacity(0.34 + 0.12 * pulse),
                                        width: .7,
                                      ),
                                    ),
                                    child: const Text(
                                      '可拾取',
                                      style: TextStyle(
                                        color: Color(0xFFFFFFFF),
                                        fontSize: 7.8,
                                        height: 1,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: .1,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  widget.collecting
                                      ? '正在放入背包…'
                                      : '点击后放入背包',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(.62),
                                    fontSize: 8.3,
                                    height: 1,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              if (encounter) ...<Widget>[
                                const Icon(
                                  Icons.warning_amber_rounded,
                                  size: 13,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 4),
                              ],
                              Flexible(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      def.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: textColor,
                                        fontSize: 10.8,
                                        height: 1.1,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: .2,
                                      ),
                                    ),
                                    if (encounter)
                                      Text(
                                        '等级 ${def.quality} · ${def.eliteCount > 0 ? '精英敌人' : '普通敌人'}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: encounterQualityColor.withOpacity(.92),
                                          fontSize: 7.8,
                                          height: 1.2,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              if (widget.explorable) ...<Widget>[
                                const SizedBox(width: 4),
                                const Text(
                                  '+',
                                  style: TextStyle(
                                    color: Color(0xFFFFFFFF),
                                    fontSize: 13,
                                    height: 1.1,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ],
                          ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SurroundLinePainter extends CustomPainter {
  const _SurroundLinePainter({
    required this.positions,
    required this.visible,
    required this.parentOf,
  });

  final Map<String, Offset> positions;
  final Set<String> visible;
  final String? Function(String id) parentOf;

  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = Colors.white.withOpacity(.11)
      ..strokeWidth = .8
      ..strokeCap = StrokeCap.round;

    Offset px(Offset p) => Offset(p.dx * size.width, p.dy * size.height);

    for (final id in visible) {
      final parent = parentOf(id);
      if (parent == null || !visible.contains(parent)) continue;

      final a = positions[parent];
      final b = positions[id];
      if (a == null || b == null) continue;

      canvas.drawLine(px(a), px(b), linePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _SurroundLinePainter oldDelegate) {
    return oldDelegate.positions != positions ||
        oldDelegate.visible != visible ||
        oldDelegate.parentOf != parentOf;
  }
}

class _SurroundInfoPanel extends StatelessWidget {
  const _SurroundInfoPanel({
    required this.info,
    required this.labelOf,
  });

  final _SurroundInfo info;
  final String Function(String id) labelOf;

  String get _statusTitle {
    if (info.gain.isNotEmpty) return '获得物品';
    if (info.created.isNotEmpty) return '组合成功';
    if (info.title.trim().isNotEmpty) return info.title.trim();
    if (info.text.contains('正在')) return '探索中';
    if (info.text.contains('发现')) return '发现';
    if (info.text.contains('没有更多') || info.text.contains('搜索过')) {
      return '已查看';
    }
    return '提示';
  }

  @override
  Widget build(BuildContext context) {
    final hasResult = info.consume.isNotEmpty ||
        info.keep.isNotEmpty ||
        info.created.isNotEmpty ||
        info.gain.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 4),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.045),
          border: Border.all(
            color: Colors.white.withOpacity(0.06),
            width: .8,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.max,
          children: <Widget>[
            Text(
              _statusTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withOpacity(0.95),
                fontSize: 11.8,
                height: 1.05,
                fontWeight: FontWeight.w700,
                letterSpacing: .08,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              info.text,
              maxLines: hasResult ? 1 : 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withOpacity(0.65),
                fontSize: 11,
                height: 1.22,
                fontWeight: FontWeight.w500,
              ),
            ),
            if (hasResult) ...<Widget>[
              const Spacer(),
              SizedBox(
                height: 21,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  children: <Widget>[
                    if (info.consume.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: _SurroundResultChip(
                          label: '消耗',
                          value: info.consume.map(labelOf).join('、'),
                        ),
                      ),
                    if (info.keep.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: _SurroundResultChip(
                          label: '保留',
                          value: info.keep.map(labelOf).join('、'),
                        ),
                      ),
                    if (info.created.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: _SurroundResultChip(
                          label: '生成',
                          value: info.created.map(labelOf).join('、'),
                        ),
                      ),
                    if (info.gain.isNotEmpty)
                      _SurroundResultChip(
                        label: '获得',
                        value: info.gain.map(labelOf).join('、'),
                        accent: true,
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SurroundResultChip extends StatelessWidget {
  const _SurroundResultChip({
    required this.label,
    required this.value,
    this.accent = false,
  });

  final String label;
  final String value;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    if (accent) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: RichText(
          text: TextSpan(
            style: const TextStyle(fontSize: 10, height: 1.15),
            children: <InlineSpan>[
              const TextSpan(
                text: '获得 · ',
                style: TextStyle(
                  color: _themeGreen,
                  fontWeight: FontWeight.w700,
                ),
              ),
              TextSpan(
                text: value,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(fontSize: 10, height: 1.15),
          children: <InlineSpan>[
            TextSpan(
              text: '$label · ',
              style: TextStyle(
                color: Colors.white.withOpacity(0.5),
                fontWeight: FontWeight.w600,
              ),
            ),
            TextSpan(
              text: value,
              style: TextStyle(
                color: Colors.white.withOpacity(0.85),
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
