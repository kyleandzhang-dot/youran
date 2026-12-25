import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TileControls extends ChangeNotifier {
  bool arcade = true, highDefinition = true, freeOrbit = true;
  double depth = .65, relief = .10, zoom = 1.0, speed = .68;
  String style = 'auto';
  static const key = 'exploration.tile.v1';
  Future<void>? _loading;
  int _revision = 0;
  Future<void> load() => _loading ??= _read();
  Future<void> _read() async {
    final values = (await SharedPreferences.getInstance()).getStringList(key);
    if (_revision != 0 || values == null || values.length < 6) return;
    double read(int i, double low, double high, double fallback) {
      final n = double.tryParse(values[i]);
      return n != null && n.isFinite ? n.clamp(low, high).toDouble() : fallback;
    }

    arcade = values.first != 'classic';
    freeOrbit = values.length < 8 || values[7] != 'fixed';
    highDefinition = values.length < 7 || values[6] != 'standard';
    depth = read(1, .25, .65, .65);
    relief = read(2, 0, 2, .10);
    zoom = read(3, 1, 1.6, 1.0);
    if (depth == .42 && zoom == 1.08) {
      depth = .41;
      zoom = 48 / 38;
    }
    speed = read(4, .5, 2, .68);
    final savedStyle = values[5];
    style = ['auto', 'height', 'flat'].contains(savedStyle)
        ? savedStyle
        : 'auto';
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getInt('exploration.defaults.version') != 3) {
      depth = .65;
      relief = .10;
      zoom = 1.0;
      speed = .68;
      await prefs.setInt('exploration.defaults.version', 3);
      await save();
    }
    notifyListeners();
  }

  void update() {
    _revision++;
    notifyListeners();
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(key, [
      arcade ? 'arcade' : 'classic',
      '$depth',
      '$relief',
      '$zoom',
      '$speed',
      style,
      highDefinition ? 'hd' : 'standard',
      freeOrbit ? 'orbit' : 'fixed',
    ]);
  }

  Map<String, dynamic> floor(Map<String, dynamic> original, {bool fullFrame = false}) {
    // Indoor cutaways already encode perspective and a verified floor patch.
    // Never reinterpret their furniture and walls as outdoor height-map terrain.
    if (!arcade || original['mode'] != 'side_scroll_backdrop') return original;
    final stage = original['stage'] is Map
        ? original['stage'] as Map
        : const {};
    return {
      ...original,
      'walk_band_policy': 'tile',
      'stage': {
        ...stage,
        'camera_zoom': zoom,
        'walk_band_left': 0.0,
        'walk_band_right': 1.0,
        // A full-frame mask and the artwork share the same normalized coordinates.
        'walk_band_top': fullFrame ? 0.0 : 1 - depth,
        'walk_band_bottom': 1.0,
      },
    };
  }
}

final tileControls = TileControls();

Future<void> showTileConsole(
  BuildContext context, {
  VoidCallback? editor,
  VoidCallback? retry,
}) async {
  final c = tileControls;
  await c.load();
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        Widget slider(
          String label,
          double value,
          double low,
          double high,
          ValueChanged<double> change,
        ) => Row(
          children: [
            Text(label),
            Expanded(
              child: Slider(
                value: value,
                min: low,
                max: high,
                onChanged: (v) {
                  change(v);
                  c.update();
                },
              ),
            ),
            Text('${(value * 100).round()}%'),
          ],
        );
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '探索控制台',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 19,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        c.arcade = true;
                        c.freeOrbit = true;
                        c.highDefinition = true;
                        c.depth = .65;
                        c.relief = .10;
                        c.speed = .68;
                        c.zoom = 1.0;
                        c.style = 'auto';
                        c.update();
                      },
                      child: const Text('恢复默认'),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('高清模式'),
                  subtitle: const Text('原版高清画质、精细阴影和写实光影'),
                  value: c.highDefinition,
                  onChanged: (value) {
                    c.highDefinition = value;
                    c.update();
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(c.arcade ? '三维探索' : '经典探索'),
                  subtitle: Text(c.arcade ? '使用当前场景的三维地形和建筑' : '使用原场景的移动范围和镜头'),
                  value: c.arcade,
                  onChanged: (v) {
                    c.arcade = v;
                    c.update();
                  },
                ),
                if (c.arcade) ...[
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(c.freeOrbit ? '自由视角' : '横版街机'),
                    subtitle: const Text('开启后拖动场景旋转镜头，双指缩放，双击回正'),
                    value: c.freeOrbit,
                    onChanged: (value) {
                      c.freeOrbit = value;
                      c.update();
                    },
                  ),
                  if (editor != null || retry != null)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.terrain),
                      title: Text(
                        editor != null ? 'Three.js 场景编辑器' : '重新加载三维场景',
                      ),
                      subtitle: Text(
                        editor != null ? '地形、贴图、建造、自然与镜头' : '当前使用平面预览',
                      ),
                      onTap: () {
                        Navigator.pop(context);
                        (editor ?? retry)?.call();
                      },
                    ),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final e in const {
                        'auto': '自动地形',
                        'height': '亮度高度',
                        'flat': '平地',
                      }.entries)
                        ChoiceChip(
                          label: Text(e.value),
                          selected: c.style == e.key,
                          onSelected: (_) {
                            c.style = e.key;
                            c.update();
                          },
                        ),
                    ],
                  ),
                  slider('地面纵深', c.depth, .25, .65, (v) => c.depth = v),
                  if (c.style != 'flat')
                    slider('地形起伏', c.relief, 0, 2, (v) => c.relief = v),
                  slider('镜头缩放', c.zoom, 1, 1.6, (v) => c.zoom = v),
                ],
                slider('移动速度', c.speed, .5, 2, (v) => c.speed = v),
              ],
            ),
          ),
        );
      },
    ),
  );
  await c.save();
}

// Sample only the ground. Sky and blue signs should never become depressions.
class TileGround {
  static const cols = 96, rows = 16;
  final List<double> auto, height;
  TileGround(this.auto, this.height);
  static Future<TileGround> fromImage(ui.Image image, double start) async {
    const w = cols + 1, h = rows + 1;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawImageRect(
      image,
      Rect.fromLTRB(
        0,
        image.height * start,
        image.width.toDouble(),
        image.height.toDouble(),
      ),
      const Rect.fromLTWH(0, 0, 97, 17),
      Paint()..filterQuality = FilterQuality.medium,
    );
    final picture = recorder.endRecording();
    final small = await picture.toImage(w, h);
    picture.dispose();
    final data = await small.toByteData();
    small.dispose();
    if (data == null) throw StateError('Ground pixels unavailable');
    final grass = List.filled(w * h, 0.0),
        wet = List.filled(w * h, 0.0),
        road = List.filled(w * h, 0.0),
        light = List.filled(w * h, 0.0);
    for (int i = 0; i < w * h; i++) {
      final r = data.getUint8(i * 4),
          g = data.getUint8(i * 4 + 1),
          b = data.getUint8(i * 4 + 2);
      light[i] = (r * .25 + g * .6 + b * .15) / 255;
      if (r > b - 9 && g > r + 9 && g > b + 36 && g > 65) grass[i] = 1;
      if (b > r + 36 && b > g - 25 && g > r + 12 && b > 82) wet[i] = 1;
      if (light[i] < .49 &&
          math.max(r, math.max(g, b)) - math.min(r, math.min(g, b)) < 45)
        road[i] = 1;
    }
    void blur(List<double> a, int passes) {
      for (int p = 0; p < passes; p++) {
        final t = List.generate(
          a.length,
          (i) =>
              (2 * a[i] +
                  a[i % w == 0 ? i : i - 1] +
                  a[i % w == cols ? i : i + 1]) *
              .25,
        );
        for (int i = 0; i < a.length; i++)
          a[i] =
              (2 * t[i] + t[i < w ? i : i - w] + t[i >= w * rows ? i : i + w]) *
              .25;
      }
    }

    blur(grass, 4);
    blur(wet, 4);
    blur(road, 38);
    blur(light, 7);
    double smooth(double n) {
      final v = n.clamp(0.0, 1.0);
      return v * v * (3 - 2 * v);
    }

    return TileGround(
      List.generate(
        w * h,
        (i) =>
            2.95 * smooth((grass[i] - .16) * 1.55) -
            5.1 * smooth((wet[i] - .16) * 1.55) -
            .95 * smooth((road[i] - .29) * 2.3) +
            (light[i] - .5) * .27,
      ),
      light.map((l) => (l - .45) * 15).toList(),
    );
  }
}

class TileSurface {
  final Rect rect;
  final double sourceTop;
  final List<double> levels = [];
  final bool raised;
  static const nx = TileGround.cols, ny = TileGround.rows;
  TileSurface(
    this.rect,
    this.sourceTop,
    TileGround? ground,
    String style,
    double relief,
  ) : raised = ground != null && style != "flat" && relief > 0 {
    final field = style == 'height' ? ground?.height : ground?.auto;
    final step = rect.height / ny;
    for (int j = 0; j <= ny; j++) {
      for (int i = 0; i <= nx; i++) {
        final k = j * (nx + 1) + i;
        final base = rect.top + j * step;
        // Keep rows strictly ordered so a tap always has one inverse.
        final shift = style == 'flat'
            ? 0.0
            : (field?[k] ?? 0) *
                  relief *
                  step *
                  .48 *
                  math.sin(math.pi * j / ny);
        final y = j == 0 || j == ny
            ? base
            : (base - shift)
                  .clamp(
                    math.min(
                      levels[k - nx - 1] + step * .35,
                      rect.bottom - (ny - j) * step * .35,
                    ),
                    rect.bottom - (ny - j) * step * .35,
                  )
                  .toDouble();
        levels.add(y);
      }
    }
  }
  double project(double u, double v) {
    if (v <= 0 || v >= 1) return rect.top + rect.height * v;
    final x = u.clamp(0.0, 1.0) * nx, y = v * ny;
    final i = x.floor().clamp(0, nx - 1), j = y.floor().clamp(0, ny - 1);
    final k = j * (nx + 1) + i, a = x - i, b = y - j;
    if (a + b <= 1)
      return levels[k] * (1 - a - b) +
          levels[k + 1] * a +
          levels[k + nx + 1] * b;
    return levels[k + nx + 2] * (a + b - 1) +
        levels[k + 1] * (1 - b) +
        levels[k + nx + 1] * (1 - a);
  }

  double inverse(double u, double y) {
    if (y <= rect.top || y >= rect.bottom) return (y - rect.top) / rect.height;
    double lo = 0, hi = 1;
    for (int i = 0; i < 30; i++) {
      final mid = (lo + hi) / 2;
      if (project(u, mid) < y) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return (lo + hi) / 2;
  }

  final _textures = <ui.Image, ui.Image>{};
  void dispose() {
    for (final texture in _textures.values) {
      texture.dispose();
    }
    _textures.clear();
  }

  // Bake the ground once using ordinary image draws. The main scene never
  // depends on a texture shader or on support for textured vertex meshes.
  ui.Image _bake(ui.Image image) {
    final width = math.min(2048, image.width);
    final height = rect.height.ceil();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()
      ..isAntiAlias = false
      ..filterQuality = FilterQuality.low;
    final top = image.height * sourceTop;
    final slice = (image.height - top) / ny;
    for (int x = 0; x < nx; x++) {
      final u = (x + .5) / nx;
      double previous = 0;
      for (int y = 1; y <= ny; y++) {
        final next = project(u, y / ny) - rect.top;
        canvas.drawImageRect(
          image,
          Rect.fromLTWH(
            x * image.width / nx,
            top + (y - 1) * slice,
            image.width / nx,
            slice,
          ),
          Rect.fromLTRB(
            x * width / nx,
            previous,
            (x + 1) * width / nx + .5,
            next + .5,
          ),
          paint,
        );
        previous = next;
      }
    }
    final picture = recorder.endRecording();
    try {
      return picture.toImageSync(width, height);
    } finally {
      picture.dispose();
    }
  }

  void paint(Canvas canvas, ui.Image image, double opacity) {
    final top = image.height * sourceTop;
    final paint = Paint()
      ..filterQuality = FilterQuality.low
      ..color = Color.fromRGBO(255, 255, 255, opacity);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), top),
      Rect.fromLTWH(0, 0, rect.width, rect.top + .5),
      paint,
    );
    final source = Rect.fromLTRB(
      0,
      top,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    if (opacity == 1 || !raised)
      canvas.drawImageRect(image, source, rect, paint);
    if (!raised) return;
    final texture = _textures.putIfAbsent(image, () => _bake(image));
    canvas.drawImageRect(
      texture,
      Rect.fromLTWH(0, 0, texture.width.toDouble(), texture.height.toDouble()),
      rect,
      paint,
    );
  }
}
