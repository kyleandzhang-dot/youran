part of '../novel_sheets.dart';

// ============================================================================
// 连续缩放世界地图
// 正式入口：showNovelSceneMapSheet(...)
// 开发者入口：showNovelSceneMapDeveloperPreview(...)
// Tab入口：NovelWorldMapTab(...)
// ============================================================================

const List<_WorldMapPreviewScene> _developerWorldMapScenes =
    <_WorldMapPreviewScene>[
      _WorldMapPreviewScene(
        id: 'preview-yunlan',
        name: '云岚宗',
        imageUrl: 'assets/images/world_map/yunlan_sect_tile.webp',
      ),
      _WorldMapPreviewScene(
        id: 'preview-school',
        name: '日本校园',
        imageUrl: 'assets/images/world_map/japanese_school_tile.webp',
      ),
      _WorldMapPreviewScene(
        id: 'preview-island',
        name: '海滩海岸',
        imageUrl: 'assets/images/world_map/island_beach_tile.webp',
      ),
      _WorldMapPreviewScene(
        id: 'preview-castle',
        name: '剑与魔法城堡',
        imageUrl: 'assets/images/world_map/fantasy_castle_tile.webp',
      ),
    ];

const _mapBackground = BoxDecoration(
  gradient: RadialGradient(
    center: Alignment(0, -.18),
    radius: 1.05,
    colors: <Color>[Color(0xFF223c51), Color(0xFF162b40), Color(0xFF0c192b)],
    stops: <double>[0, .52, 1],
  ),
);

class NovelWorldMapTab extends StatelessWidget {
  const NovelWorldMapTab({
    super.key,
    required this.controller,
    this.onMoveStarted,
  });

  final NovelGameController controller;
  final VoidCallback? onMoveStarted;

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(controller.refreshSceneMap(force: false));
    });
    return _NovelWorldMapPage(
      controller: controller,
      developerPreview: false,
      embedded: true,
      onMoveStarted: onMoveStarted,
    );
  }
}

Future<void> showNovelSceneMapSheet(
  BuildContext context,
  NovelGameController controller,
) async {
  await _runNovelPageOnce('world-region-map:${controller.sessionId}', () async {
    unawaited(controller.refreshSceneMap(force: true));
    await _pushWorldMapPage(
      context,
      controller: controller,
      developerPreview: false,
    );
  });
}

Future<void> showNovelSceneMapDeveloperPreview(
  BuildContext context,
  NovelGameController controller,
) async {
  await _pushWorldMapPage(
    context,
    controller: controller,
    developerPreview: true,
  );
}

Future<void> _pushWorldMapPage(
  BuildContext context, {
  required NovelGameController controller,
  required bool developerPreview,
}) {
  return Navigator.of(context).push<void>(
    PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.black.withValues(alpha: .75), // 加深遮罩以凸显板块
      transitionDuration: const Duration(milliseconds: 260),
      reverseTransitionDuration: const Duration(milliseconds: 210),
      pageBuilder: (context, animation, secondaryAnimation) =>
          _NovelWorldMapPage(
            controller: controller,
            developerPreview: developerPreview,
            embedded: false,
          ),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: .95, end: 1).animate(curved),
            child: child,
          ),
        );
      },
    ),
  );
}

class _WorldMapPreviewScene {
  const _WorldMapPreviewScene({
    required this.id,
    required this.name,
    required this.imageUrl,
  });

  final String id;
  final String name;
  final String imageUrl;
}

class _WorldMapEntry {
  const _WorldMapEntry({
    required this.id,
    required this.name,
    required this.imageUrl,
    required this.unlocked,
    this.current = false,
    this.node,
    this.children = const <_WorldMapEntry>[],
    this.routes = const <NovelSceneMapNode>[],
    this.people = const <JsonMap>[],
  });

  final String id;
  final String name;
  final String imageUrl;
  final bool unlocked;
  final bool current;
  final NovelSceneMapNode? node;
  final List<_WorldMapEntry> children;
  final List<NovelSceneMapNode> routes;
  final List<JsonMap> people;

  bool get showsImage => imageUrl.trim().isNotEmpty;
}

// ----------------------------------------------------------------------------
// Region spacing is schematic: the server supplies ordered places, not GPS.
class _AtlasGeometry {
  _AtlasGeometry(this.entries, double ratio, int seed) {
    final count = entries.length;
    final columns = (math.sqrt(count * ratio * .8)).round().clamp(1, count);
    final rows = (count / columns).ceil();
    final largest = entries.map((e) => e.children.length).reduce(math.max);
    slots = math.max(3, math.sqrt(largest).ceil());
    step = Size(
      slots * 226.0 + 140,
      math.max(490.0, (largest / slots).ceil() * 196.0 + 130),
    );
    size = Size(step.width * columns, step.height * rows);
    final rng = math.Random(seed);
    for (int i = 0; i < count; i++) {
      final row = i ~/ columns;
      final remaining = math.min(columns, count - row * columns);
      centers.add(
        Offset(
          (i % columns +
                  .5 +
                  (columns - remaining) / 2 +
                  (rng.nextDouble() - .5) * .13) *
              step.width,
          (row + .5 + (rng.nextDouble() - .5) * .14) * step.height,
        ),
      );
    }
  }
  final List<_WorldMapEntry> entries;
  final centers = <Offset>[];
  late final int slots;
  late final Size step, size;
  Offset place(int i, int j) {
    final count = entries[i].children.length;
    final row = j ~/ slots;
    final cols = math.min(slots, count - row * slots);
    final phase = i * 31 + j * 13.7;
    return centers[i] +
        Offset(
          (j % slots - (cols - 1) / 2) * 226 + math.sin(phase) * 13,
          (row - ((count / slots).ceil() - 1) / 2) * 196 + math.cos(phase) * 16,
        );
  }
}

class _AtlasGround extends CustomPainter {
  const _AtlasGround(this.seed);
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    // Reuse the same sampled terrain throughout pan and zoom. Limit the mesh
    // to 16-bit indices even when a story grows to hundreds of locations.
    final step = math.max(4.0, size.longestSide / 212);
    final cols = (size.width / step).ceil() + 1;
    final rows = (size.height / step).ceil() + 1;
    final random = math.Random(seed);
    final noise = List.generate(65536, (_) => random.nextDouble() - .5);
    double sample(double x, double y) {
      final i = x.floor(), j = y.floor();
      double at(int a, int b) => noise[(a & 255) + ((b & 255) << 8)];
      double smooth(double t) => t * t * (3 - 2 * t);
      final u = smooth(x - i), v = smooth(y - j);
      return (at(i, j) * (1 - u) + at(i + 1, j) * u) * (1 - v) +
          (at(i, j + 1) * (1 - u) + at(i + 1, j + 1) * u) * v;
    }

    final positions = Float32List(cols * rows * 2);
    final colors = Int32List(cols * rows);
    final elevation = Float32List(cols * rows);
    final indices = Uint16List((cols - 1) * (rows - 1) * 6);
    var index = 0;
    for (var j = 0; j < rows; j++) {
      for (var i = 0; i < cols; i++) {
        final n = j * cols + i;
        final u = i / (cols - 1), v = j / (rows - 1);
        final x = u * size.width, y = v * size.height;
        positions[n * 2] = x;
        positions[n * 2 + 1] = y;
        final edge = math.sqrt(math.pow(2 * u - 1, 2) + math.pow(2 * v - 1, 2));
        final a = x / 164 + sample(x / 237, y / 237) * .8;
        final b = y / 164 + sample(y / 209, x / 209) * .8;
        double height = .54 - .63 * edge * edge;
        for (var f = 1; f <= 16; f *= 2) {
          height += sample(a * f, b * f) * .76 / f;
        }
        elevation[n] = height;
        if (i == 0 || j == 0) continue;
        indices[index++] = n - cols - 1;
        indices[index++] = n - cols;
        indices[index++] = n;
        indices[index++] = n - cols - 1;
        indices[index++] = n;
        indices[index++] = n - 1;
      }
    }
    const palette = [
      Color(0xff203d53),
      Color(0xff37677a),
      Color(0xff86a59d),
      Color(0xff426b69),
      Color(0xff36565c),
      Color(0xff586e78),
      Color(0xffa6b5b8),
    ];
    const levels = [-.25, -.035, 0.0, .06, .3, .55, .87];
    for (var n = 0; n < colors.length; n++) {
      final h = elevation[n];
      var k = 1;
      while (k < levels.length - 1 && h > levels[k]) {
        k++;
      }
      final t = ((h - levels[k - 1]) / (levels[k] - levels[k - 1])).clamp(
        0.0,
        1.0,
      );
      final base = Color.lerp(palette[k - 1], palette[k], t)!;
      final slope = (n >= cols && n % cols != 0)
          ? (2 * h - elevation[n - 1] - elevation[n - cols]) / step
          : 0.0;
      final shade = h > 0 ? (slope * 11).clamp(-.32, .29) : 0.0;
      final color = Color.lerp(
        base,
        shade > 0 ? const Color(0xffe2ebdc) : const Color(0xff061628),
        shade.abs(),
      )!;
      final edge = math.min(
        math.min(positions[n * 2], size.width - positions[n * 2]),
        math.min(positions[n * 2 + 1], size.height - positions[n * 2 + 1]),
      );
      colors[n] = color
          .withValues(alpha: (edge / 70).clamp(0.0, 1.0))
          .toARGB32();
    }
    final terrain = ui.Vertices.raw(
      ui.VertexMode.triangles,
      positions,
      colors: colors,
      indices: indices,
    );
    canvas.drawVertices(terrain, BlendMode.src, Paint());
    terrain.dispose();

    // Intersect each triangle with the waterline and evenly spaced elevations.
    final coast = Path(), contours = Path();
    for (var i = 0; i < indices.length; i += 3) {
      final a = indices[i], b = indices[i + 1], c = indices[i + 2];
      final lo = math.min(elevation[a], math.min(elevation[b], elevation[c]));
      final hi = math.max(elevation[a], math.max(elevation[b], elevation[c]));
      for (
        var level = math.max(0, (lo * 10).ceil());
        level / 10 < hi;
        level++
      ) {
        final h = level / 10;
        final path = level == 0 ? coast : contours;
        var first = true;
        for (int j = 0; j < 3; j++) {
          final from = indices[i + j], to = indices[i + (j + 1) % 3];
          if ((elevation[from] > h) == (elevation[to] > h)) continue;
          final t = (h - elevation[from]) / (elevation[to] - elevation[from]);
          final x = positions[2 * from] * (1 - t) + positions[2 * to] * t;
          final y =
              positions[2 * from + 1] * (1 - t) + positions[2 * to + 1] * t;
          if (first) {
            path.moveTo(x, y);
          } else {
            path.lineTo(x, y);
          }
          first = false;
        }
      }
    }
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      contours,
      ink
        ..color = const Color(0x2bbcd9db)
        ..strokeWidth = .65,
    );
    canvas.drawPath(
      coast,
      ink
        ..color = const Color(0x99c3e6da)
        ..strokeWidth = 1.3,
    );
  }

  @override
  bool shouldRepaint(_AtlasGround old) => old.seed != seed;
}

// Flutter Flow reuses the laid-out labels. Camera gestures only change paint
// transforms, without measuring text, building portraits or laying out a Stack.
class _AtlasPinFlow extends FlowDelegate {
  _AtlasPinFlow(this.camera, this.viewport, this.points)
    : super(repaint: camera);
  final TransformationController camera;
  final Size viewport;
  final List<Offset> points;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      constraints.loosen();

  @override
  void paintChildren(FlowPaintingContext context) {
    final matrix = camera.value;
    final zoom = matrix.getMaxScaleOnAxis();
    final visible = (Offset.zero & viewport).inflate(116);
    for (var i = 0; i < points.length; i++) {
      final point = points[i];
      if (!visible.contains(MatrixUtils.transformPoint(matrix, point))) {
        continue;
      }
      final size = context.getChildSize(i)!;
      context.paintChild(
        i,
        transform: Matrix4.identity()
          ..translateByDouble(
            point.dx - size.width / (2 * zoom),
            point.dy - size.height / (2 * zoom),
            0,
            1,
          )
          ..scaleByDouble(1 / zoom, 1 / zoom, 1, 1),
      );
    }
  }

  @override
  bool shouldRepaint(_AtlasPinFlow old) =>
      old.points != points || old.viewport != viewport || old.camera != camera;
}

class _NovelWorldMapPage extends StatefulWidget {
  const _NovelWorldMapPage({
    required this.controller,
    required this.developerPreview,
    this.embedded = false,
    this.onMoveStarted,
  });

  final NovelGameController controller;
  final bool developerPreview;
  final bool embedded;
  final VoidCallback? onMoveStarted;

  @override
  State<_NovelWorldMapPage> createState() => _NovelWorldMapPageState();
}

class _NovelWorldMapPageState extends State<_NovelWorldMapPage>
    with TickerProviderStateMixin {
  late final int _layoutSeed;
  bool _moving = false;

  late final TransformationController _transformController;
  late final AnimationController _zoomAnimController;
  Animation<Matrix4>? _zoomAnimation;
  (Size, String)? _cameraKey;
  final _showPlaces = ValueNotifier(false);
  static const _locationZoom = 1.26;

  void _updateLayer() {
    final zoom = _transformController.value.getMaxScaleOnAxis();
    // A small dead band avoids repeated layer swaps during a slow pinch.
    _showPlaces.value = zoom >= (_showPlaces.value ? .96 : 1.06);
  }

  TapDownDetails? _doubleTapDetails;

  NovelGameController get controller => widget.controller;

  Matrix4 _camera(Size viewport, Offset point, double zoom) =>
      Matrix4.identity()
        ..translateByDouble(
          viewport.width / 2 - point.dx * zoom,
          viewport.height / 2 - point.dy * zoom,
          0,
          1,
        )
        ..scaleByDouble(zoom, zoom, zoom, 1);

  Widget _atlasLabel(_WorldMapEntry e, bool region, VoidCallback tap) {
    final color = e.current
        ? const Color(0xffffda94)
        : e.unlocked
        ? const Color(0xfff4f8fc)
        : const Color(0xffa5b8c8);
    final width = region ? 168.0 : 208.0;
    final height = region ? 120.0 : 166.0;
    final diameter = region ? 62.0 : 68.0;
    const shadow = [
      Shadow(offset: Offset(0, 1), blurRadius: 4, color: Color(0xb0102032)),
    ];
    return SizedBox(
      width: width,
      height: height,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: region || e.unlocked ? tap : null,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (e.showsImage) ...[
              Container(
                width: diameter,
                height: diameter,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color,
                  boxShadow: [
                    const BoxShadow(
                      color: Color(0x55304051),
                      blurRadius: 10,
                      offset: Offset(0, 4),
                    ),
                    if (e.current) ...[
                      const BoxShadow(
                        color: Color(0x3bffcb72),
                        blurRadius: 22,
                        spreadRadius: 4,
                      ),
                      const BoxShadow(
                        color: Color(0x55ffda94),
                        spreadRadius: 5,
                      ),
                    ],
                  ],
                ),
                child: ClipOval(child: _WorldSceneImage(source: e.imageUrl)),
              ),
              const SizedBox(height: 9),
            ] else ...[
              Icon(
                e.current
                    ? Icons.my_location_rounded
                    : e.unlocked
                    ? Icons.location_on_outlined
                    : Icons.lock_outline_rounded,
                size: e.current ? 26 : 18,
                color: color,
                shadows: shadow,
              ),
              const SizedBox(height: 5),
            ],
            Text(
              e.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: region ? 19 : 15,
                fontWeight: FontWeight.w700,
                letterSpacing: region ? 2 : .4,
                shadows: shadow,
              ),
            ),
            if (region)
              Container(
                height: 1,
                width: 76,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.transparent, color, Colors.transparent],
                  ),
                ),
              )
            else if (e.people.isNotEmpty) ...[
              const SizedBox(height: 5),
              FittedBox(
                child: NovelMapCharacterFaces(people: e.people, size: 32),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _layoutSeed = widget.developerPreview
        ? DateTime.now().microsecondsSinceEpoch
        : controller.sessionId.hashCode;

    _transformController = TransformationController()
      ..addListener(_updateLayer);
    _zoomAnimController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 300),
        )..addListener(() {
          if (_zoomAnimation != null) {
            _transformController.value = _zoomAnimation!.value;
          }
        });
  }

  @override
  void dispose() {
    _transformController.dispose();
    _showPlaces.dispose();
    _zoomAnimController.dispose();
    super.dispose();
  }

  List<_WorldMapEntry> _entries(NovelSceneMapData map) {
    if (widget.developerPreview) {
      const names = <String>['乌坦城', '黑岩城', '魔兽山脉', '云岚宗'];
      const childNames = <List<String>>[
        <String>[
          '萧家大厅',
          '萧家后院',
          '乌坦城坊市',
          '萧家演武场',
          '家族议事厅',
          '萧家药房',
          '东院长廊',
          '城门街区',
        ],
        <String>['城主府', '黑市', '城门广场', '炼药师公会', '商会街', '佣兵大厅', '北城墙'],
        <String>[
          '山脚',
          '密林入口',
          '溪谷',
          '采药坡',
          '魔兽巢穴',
          '断崖营地',
          '古树区',
          '山中石台',
          '猎人营地',
        ],
        <String>['山门', '外门区域', '登云梯', '练功台', '藏书阁', '长老峰', '云海栈道'],
      ];
      return <_WorldMapEntry>[
        for (var index = 0; index < names.length; index++)
          _WorldMapEntry(
            id: 'preview-region-$index',
            name: names[index],
            imageUrl: _developerWorldMapScenes[index].imageUrl,
            unlocked: true,
            current: index == 0,
            children: <_WorldMapEntry>[
              for (
                var childIndex = 0;
                childIndex < childNames[index].length;
                childIndex++
              )
                _WorldMapEntry(
                  id: 'preview-region-$index-child-$childIndex',
                  current: index == 0 && childIndex == 0,
                  name: childNames[index][childIndex],
                  imageUrl: '',
                  unlocked: true,
                ),
            ],
          ),
      ];
    }

    // Atlas region/place IDs describe the two visible levels. They are never
    // navigation destinations; clicks must use existing one-hop runtime nodes.
    final entries = <_WorldMapEntry>[];
    for (final region in map.worldRegions) {
      final children = region.places
          .map((place) {
            final routes = map.targets
                .where(
                  (target) =>
                      place.runtimeSceneIds.contains(target.sceneId) &&
                      !target.isLocked,
                )
                .toList(growable: false);
            final here =
                place.current ||
                (map.currentSceneId.isNotEmpty &&
                    (place.runtimeSceneIds.contains(map.currentSceneId) ||
                        place.node.sceneId == map.currentSceneId));
            return _WorldMapEntry(
              id: place.node.sceneId,
              name: place.node.name,
              imageUrl: place.node.imageUrl,
              unlocked: here || routes.isNotEmpty,
              current: here,
              people: place.node.presentCharacters,
              node: routes.length == 1 ? routes.single : null,
              routes: routes,
            );
          })
          .toList(growable: false);
      entries.add(
        _WorldMapEntry(
          id: region.node.sceneId,
          name: region.node.name,
          imageUrl: region.node.imageUrl,
          unlocked: true, // Regions remain visible even without a route.
          current: region.current || children.any((e) => e.current),
          people: region.node.presentCharacters,
          children: children,
        ),
      );
    }
    // Keep authored order so discovering/moving between places does not reshuffle
    // either the regions or their landmarks.
    return entries;
  }

  Future<void> _onEntryTap(_WorldMapEntry entry) async {
    if (!entry.unlocked || _moving) return;
    if (widget.developerPreview) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('地图测试 · ${entry.name}'),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(milliseconds: 1100),
          ),
        );
      return;
    }
    if (entry.current) return;
    if (entry.routes.length > 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('该地点有多个入口，请从场景出口选择路线'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (entry.node == null) return;

    setState(() => _moving = true);
    final accepted = await controller.requestSceneMove(entry.node!);
    if (!mounted) return;
    if (accepted) {
      setState(() => _moving = false);
      widget.onMoveStarted?.call();
      if (!widget.embedded) {
        Navigator.of(context).pop();
      }
      return;
    }
    setState(() => _moving = false);
    final message = controller.sceneMoveError.trim();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message.isEmpty ? '当前无法前往该场景' : message),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[controller, novelDisplayMode]),
      builder: (context, _) {
        final entries = _entries(controller.sceneMap);
        final loading =
            !widget.developerPreview && controller.isSceneMapLoading;

        return Scaffold(
          backgroundColor: const Color(0xFF1E2128),
          body: Material(
            color: const Color(0xFF1E2128),
            child: ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  const DecoratedBox(decoration: _mapBackground),
                  Positioned.fill(
                    child: LayoutBuilder(
                      builder: (context, box) {
                        if (entries.isEmpty) return const SizedBox.expand();
                        final viewport = box.biggest;
                        final atlas = _AtlasGeometry(
                          entries,
                          viewport.aspectRatio,
                          _layoutSeed,
                        );
                        final fit = math
                            .min(
                              (viewport.width - 24) / atlas.size.width,
                              (viewport.height - 90) / atlas.size.height,
                            )
                            .clamp(.06, .84)
                            .toDouble();
                        final exact = entries.indexWhere(
                          (e) => e.children.any((c) => c.current),
                        );
                        final current = exact >= 0
                            ? exact
                            : entries.indexWhere((e) => e.current);
                        final j = current < 0
                            ? -1
                            : entries[current].children.indexWhere(
                                (e) => e.current,
                              );
                        final anchor = current < 0
                            ? atlas.size.center(Offset.zero)
                            : j < 0
                            ? atlas.centers[current]
                            : atlas.place(current, j);
                        final startScale = current < 0
                            ? fit
                            : j < 0
                            ? .84
                            : _locationZoom;
                        final key = (
                          viewport,
                          current < 0
                              ? ''
                              : j < 0
                              ? entries[current].id
                              : entries[current].children[j].id,
                        );
                        if (_cameraKey != key) {
                          _cameraKey = key;
                          _zoomAnimController.stop();
                          _transformController.value = _camera(
                            viewport,
                            anchor,
                            startScale,
                          );
                        }
                        void focus(Offset point, double scale) {
                          _zoomAnimation =
                              Matrix4Tween(
                                begin: _transformController.value,
                                end: _camera(viewport, point, scale),
                              ).animate(
                                CurvedAnimation(
                                  parent: _zoomAnimController,
                                  curve: Curves.easeOutCubic,
                                ),
                              );
                          _zoomAnimController.forward(from: 0);
                        }

                        void overview() =>
                            focus(atlas.size.center(Offset.zero), fit);

                        return GestureDetector(
                          onDoubleTapDown: (d) => _doubleTapDetails = d,
                          onDoubleTap: () {
                            if (_transformController.value.getMaxScaleOnAxis() >
                                1) {
                              overview();
                              return;
                            }
                            focus(
                              _transformController.toScene(
                                _doubleTapDetails!.localPosition,
                              ),
                              1.5,
                            );
                          },
                          child: InteractiveViewer(
                            transformationController: _transformController,
                            onInteractionStart: (_) =>
                                _zoomAnimController.stop(),
                            constrained: false,
                            minScale: fit,
                            maxScale: 3.6,
                            boundaryMargin: EdgeInsets.all(
                              viewport.longestSide / fit,
                            ),
                            child: SizedBox.fromSize(
                              size: atlas.size,
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Positioned.fill(
                                    child: RepaintBoundary(
                                      child: CustomPaint(
                                        painter: _AtlasGround(_layoutSeed),
                                      ),
                                    ),
                                  ),
                                  Positioned.fill(
                                    child: ValueListenableBuilder<bool>(
                                      valueListenable: _showPlaces,
                                      builder: (context, detail, _) {
                                        final points = <Offset>[];
                                        final pins = <Widget>[];
                                        for (
                                          var i = 0;
                                          i < entries.length;
                                          i++
                                        ) {
                                          final region = entries[i];
                                          final center = atlas.centers[i];
                                          if (detail &&
                                              region.children.isNotEmpty) {
                                            for (
                                              var k = 0;
                                              k < region.children.length;
                                              k++
                                            ) {
                                              final place = region.children[k];
                                              points.add(atlas.place(i, k));
                                              pins.add(
                                                _atlasLabel(
                                                  place,
                                                  false,
                                                  () => _onEntryTap(place),
                                                ),
                                              );
                                            }
                                          } else {
                                            points.add(center);
                                            pins.add(
                                              _atlasLabel(
                                                region,
                                                true,
                                                () => focus(
                                                  center,
                                                  _locationZoom,
                                                ),
                                              ),
                                            );
                                          }
                                        }
                                        return Flow(
                                          clipBehavior: Clip.none,
                                          delegate: _AtlasPinFlow(
                                            _transformController,
                                            viewport,
                                            points,
                                          ),
                                          children: pins,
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
                    ),
                  ),
                  const IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0x99101d30),
                            Colors.transparent,
                            Colors.transparent,
                            Color(0x55101d30),
                          ],
                          stops: [0, .2, .78, 1],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: _WorldMapPageHeader(
                      desktopMode: controller.desktopMode,
                      onClose: widget.embedded
                          ? null
                          : () => Navigator.of(context).pop(),
                    ),
                  ),
                  if (entries.isEmpty && !loading)
                    const Center(
                      child: Text(
                        '尚未发现区域',
                        style: TextStyle(color: Color(0xFFB9C0D0)),
                      ),
                    ),
                  if (loading)
                    Positioned(
                      top: 16,
                      right: controller.desktopMode ? 74.0 : 32.0,
                      child: SafeArea(
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.0,
                            color: Colors.white.withValues(alpha: 0.8),
                          ),
                        ),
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

class _WorldMapPageHeader extends StatelessWidget {
  const _WorldMapPageHeader({required this.desktopMode, this.onClose});

  final bool desktopMode;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final leftInset = desktopMode ? 46.0 : 10.0;
    final rightInset = desktopMode ? 54.0 : 12.0;
    final contentMaxWidth = desktopMode ? 1440.0 : double.infinity;
    final topInset = desktopMode ? 14.0 : 4.0;

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: contentMaxWidth),
        child: Padding(
          padding: EdgeInsets.only(left: leftInset, right: rightInset),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: EdgeInsets.only(top: topInset),
              child: SizedBox(
                height: 64,
                child: Row(
                  children: <Widget>[
                    if (onClose != null)
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: onClose,
                          borderRadius: BorderRadius.circular(99),
                          child: const Padding(
                            padding: EdgeInsets.all(10),
                            child: Icon(
                              Icons.arrow_back_ios_new_rounded,
                              size: 20,
                              color: Color(0xFFB9C0D0),
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(width: 8),
                    const Text(
                      '地图',
                      style: TextStyle(
                        color: Color(0xFFF5F8FC),
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.6,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WorldSceneImage extends StatelessWidget {
  const _WorldSceneImage({required this.source});

  final String source;

  @override
  Widget build(BuildContext context) {
    final clean = source.trim();
    // Wide street art is center-cropped into a circular landmark.
    final pixels = (192 * MediaQuery.devicePixelRatioOf(context))
        .ceil()
        .clamp(192, 512)
        .toInt();
    final fallback = Container(color: Colors.transparent);
    if (clean.isEmpty) return fallback;

    if (clean.startsWith('http://') || clean.startsWith('https://')) {
      // 在这里如果你的项目中有 CdnUtil 等工具，可以包裹一下 clean 变量转为低分辨率 webp URL
      return Image.network(
        clean,
        cacheWidth: pixels,
        fit: BoxFit.cover,
        // 将 filterQuality 降为 medium，避免在缩放平移矩阵时消耗过多显存
        filterQuality: FilterQuality.medium,
        errorBuilder: (context, error, stackTrace) => fallback,
      );
    }

    return Image.asset(
      clean,
      cacheWidth: pixels,
      fit: BoxFit.cover,
      // 本地资源同样下调采样质量
      filterQuality: FilterQuality.medium,
      errorBuilder: (context, error, stackTrace) => fallback,
    );
  }
}

// Shared by the inventory item frames.
Path _buildOrganicPlatePath(List<Offset> points) {
  final path = Path();
  if (points.length < 3) return path;

  Offset mid(Offset a, Offset b) => Offset.lerp(a, b, .5)!;

  final start = mid(points.last, points.first);
  path.moveTo(start.dx, start.dy);
  for (var i = 0; i < points.length; i++) {
    final p = points[i];
    final m = mid(p, points[(i + 1) % points.length]);
    path.quadraticBezierTo(p.dx, p.dy, m.dx, m.dy);
  }
  path.close();
  return path;
}

class _OrganicPlateClipper extends CustomClipper<Path> {
  const _OrganicPlateClipper(this.points, {this.smooth = true});

  final List<Offset> points;
  final bool smooth;

  @override
  Path getClip(Size size) =>
      smooth ? _buildOrganicPlatePath(points) : _buildPolygonPath(points);

  @override
  bool shouldReclip(covariant _OrganicPlateClipper oldClipper) =>
      oldClipper.points != points || oldClipper.smooth != smooth;
}

/// 子场景使用直线多边形边界。
///
/// 父区域可以用圆润的曲线，但子区域必须使用同一组 Voronoi 边界的原始
/// 线段。每个子区域单独做曲线平滑会把共享边界向内缩，最终就会产生黑色
/// 缝隙和重复露出的父区域。
Path _buildPolygonPath(List<Offset> points) {
  final path = Path();
  if (points.length < 3) return path;
  path.moveTo(points.first.dx, points.first.dy);
  for (var i = 1; i < points.length; i++) {
    path.lineTo(points[i].dx, points[i].dy);
  }
  path.close();
  return path;
}

class _OrganicPlateBorderPainter extends CustomPainter {
  const _OrganicPlateBorderPainter({
    required this.points,
    required this.current,
    this.nested = false,
  });

  final List<Offset> points;
  final bool current;
  final bool nested;

  @override
  void paint(Canvas canvas, Size size) {
    final path = nested
        ? _buildPolygonPath(points)
        : _buildOrganicPlatePath(points);

    // 子场景共享边界，用柔和的暗色地形缝 + 克制的制图细线表现板块感，
    // 避免高亮白线把地图割成生硬的几何网格。
    if (nested) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..color = Colors.black.withValues(alpha: .58),
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = current ? 1.6 : 0.85
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..color = current
              ? Colors.white.withValues(alpha: .92)
              : Colors.white.withValues(alpha: .22),
      );
      if (current) {
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6.0
            ..strokeJoin = StrokeJoin.round
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4)
            ..color = Colors.white.withValues(alpha: .28),
        );
      }
      return;
    }

    canvas.drawShadow(
      path,
      Colors.black.withValues(alpha: .42),
      current ? 9.0 : 5.0,
      false,
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF0E1116),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = current ? 1.8 : 0.9
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..color = current
            ? Colors.white.withValues(alpha: .88)
            : Colors.white.withValues(alpha: .18),
    );
  }

  @override
  bool shouldRepaint(covariant _OrganicPlateBorderPainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.current != current ||
      oldDelegate.nested != nested;

  @override
  bool hitTest(Offset position) =>
      (nested ? _buildPolygonPath(points) : _buildOrganicPlatePath(points))
          .contains(position);
}
