import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'novel_landscape_depth.dart';
import 'novel_three_stub.dart'
    if (dart.library.js_interop) 'novel_three_web.dart';

bool get supportsThreeScene =>
    kIsWeb ||
    const {
          TargetPlatform.android,
          TargetPlatform.iOS,
          TargetPlatform.macOS,
        }.contains(defaultTargetPlatform) &&
        WebViewPlatform.instance != null;

class ThreeGround {
  ThreeGround(Map data)
    : width = (data['width'] as num).toDouble(),
      length = (data['length'] as num).toDouble(),
      samples = (data['heights'] as List).cast<num>() {
    if (samples.length != 65 * 33 || width <= 0 || length <= 0)
      throw const FormatException();
  }
  // The playable rectangle covers 90% of the mesh width and 80% of its depth.
  double overviewZoom(double aspect, double yaw, double pitch) {
    final w = width / .9, d = length / .8;
    final c = math.cos(yaw).abs(), s = math.sin(yaw).abs();
    final horizontal = (w * c + d * s) / aspect;
    final vertical = (w * s + d * c) * math.sin(pitch) + 40 * math.cos(pitch);
    return 48 * .92 / math.max(horizontal, vertical);
  }

  final double width, length;
  final List<num> samples;
  double height(Offset uv) {
    final x = uv.dx.clamp(0.0, 1.0) * 64, z = uv.dy.clamp(0.0, 1.0) * 32;
    final i = math.min(63, x.floor()),
        j = math.min(31, z.floor()),
        k = j * 65 + i;
    double row(int n) => ui.lerpDouble(samples[n], samples[n + 1], x - i)!;
    return ui.lerpDouble(row(k), row(k + 65), z - j)! / 100;
  }
}

/// Shared orthographic camera. Flutter projects actors and passes the same
/// world-space target to Tile, avoiding a second, delayed follower in WebGL.
class TileFollow {
  final _clock = Stopwatch()..start();
  int _timestamp = 0;
  ThreeGround? _ground;
  Offset _last = Offset.zero;
  double x = 0, y = 0, z = 0;
  double _vx = 0,
      _vy = 0,
      _vz = 0,
      _lead = 0,
      _direction = 0,
      _pending = 0,
      _held = 0,
      _travel = 0,
      _stop = 1;
  List<double> get target => [x, y, z];

  void advance(ThreeGround g, Offset uv, double span, {double? seconds}) {
    final now = _clock.elapsedMicroseconds;
    final dt = seconds ?? ((now - _timestamp) / 1e6).clamp(0.0, .08).toDouble();
    _timestamp = now;
    final p = Offset((uv.dx - .5) * g.width, (uv.dy - .5) * g.length);
    final delta = p - _last;
    _last = p;
    final limit = math.max(0.0, g.width / 1.8 - span / 2);
    double bound(double value) => value.clamp(-limit, limit).toDouble();
    final elevation = math.max(0.0, g.height(uv)) + 5.45;
    final back = (p.dy - 6).clamp(-g.length / 1.6, g.length / 1.6).toDouble();
    if (!identical(g, _ground) || delta.distance > span * .6) {
      _ground = g;
      x = bound(p.dx);
      y = elevation;
      z = back;
      _vx = _vy = _vz = _lead = _direction = _pending = _held = _travel = 0;
      _stop = 1;
      return;
    }
    x = bound(x);
    if (dt <= 0) return;
    final moving = delta.distance > .0001;
    if (!moving && _stop >= .94) return;
    final sign = delta.dx.sign;
    if (sign != _pending) {
      _pending = sign;
      _held = 0;
      if (sign != 0) _travel = 0;
    }
    if (moving) {
      _stop = 0;
      _travel += delta.distance;
    } else {
      _stop += dt;
    }
    if (sign != 0) _held += dt;
    if (_held > .38) _direction = sign;
    if (_travel < math.min(3.2, span * .052) &&
        delta.dy.abs() < .0001 &&
        (p.dx - x).abs() < span * .17 &&
        _vx.abs() < .05 &&
        _vz.abs() < .05 &&
        _vy.abs() < .05)
      return;
    final leadGoal = _direction * math.min(span * .108, 10.0);
    _lead += ((leadGoal - _lead) * (1 - math.exp(-dt * 1.65))).clamp(
      -span * .105 * dt,
      span * .105 * dt,
    );
    final relax = math.exp(-_stop * 6);
    final push = (((p.dx - x).abs() / span - .14) / .15).clamp(0.0, 1.0);
    double desired = x + (bound(p.dx + _lead) - x) * relax;
    if (sign == 0 && moving) desired = x;
    if ((p.dx - x).abs() > span * .21) desired += push * (p.dx - desired);
    (double, double) ease(
      double pos,
      double velocity,
      double goal,
      double rate,
      double speed,
    ) {
      final offset = pos - goal,
          decay = math.exp(-rate * dt),
          j = velocity + rate * offset;
      final step = ((offset + j * dt) * decay - offset).clamp(
        -speed * dt,
        speed * dt,
      );
      return (
        pos + step,
        ((velocity - rate * j * dt) * decay).clamp(-speed, speed).toDouble(),
      );
    }

    final nextx = ease(
      x,
      _vx,
      bound(desired),
      7 + push * 7,
      math.max(16.0, delta.dx.abs() / dt + span * .095),
    );
    x = nextx.$1;
    _vx = nextx.$2;
    x = bound(x.clamp(p.dx - span * .34, p.dx + span * .34).toDouble());
    // Clamp after look-ahead AND the soft leash. Drop residual outward velocity.
    if (p.dx.abs() >= limit && (bound(p.dx) - x).abs() < .02) {
      x = bound(p.dx);
      _vx = 0;
    }
    if (x.abs() >= limit && x * _vx >= 0) _vx = 0;
    double goal(double pos, double to, double dead) =>
        pos + (to - pos).sign * math.max(0.0, (to - pos).abs() - dead) * relax;
    final nexty = ease(y, _vy, goal(y, elevation, 1.45), 3.2, 5);
    y = nexty.$1;
    _vy = nexty.$2;
    final nextz = ease(z, _vz, goal(z, back, 2.8), 5.2, 22);
    z = nextz.$1;
    _vz = nextz.$2;
    if (_stop >= .94) {
      _vx = _vy = _vz = _travel = 0;
    }
  }
}

class ThreeProjection {
  ThreeProjection(
    this.ground,
    this.player,
    this.size,
    this.zoom,
    this.pitch, {
    this.curved = false,
    this.yaw = 0,
    this.aspect,
    this.target,
  });
  final List<double>? target;
  final double? aspect;
  double get centerZ =>
      target == null ? player.dy : .5 + target![2] / ground.length;
  double get centerY => target == null ? ground.height(player) : target![1];
  double get baseline => size.height * (target == null ? .68 : .5);
  double get centerX {
    if (target != null) return .5 + target![0] / ground.width;
    final halfView = 24 * (aspect ?? size.aspectRatio) / zoom / ground.width;
    final limit = math.max(0.0, 1 / 1.8 - halfView);
    return player.dx.clamp(.5 - limit, .5 + limit).toDouble();
  }

  final ThreeGround ground;
  final Offset player;
  final Size size;
  final bool curved;
  double _drop(Offset uv) {
    if (!curved) return 0;
    final x = math.max(0.0, (uv.dx - centerX).abs() * ground.width - 9);
    final z = math.max(0.0, (uv.dy - player.dy).abs() * ground.length - 9);
    return .00085 * x * x + .0015 * z * z;
  }

  final double zoom, pitch, yaw;
  double get unit => size.height * zoom / 48;
  Offset project(Offset uv) {
    final x = (uv.dx - centerX) * ground.width,
        z = (uv.dy - centerZ) * ground.length;
    final c = math.cos(yaw), s = math.sin(yaw);
    return Offset(
      size.width * .5 + (x * c - z * s) * unit,
      baseline +
          unit *
              ((x * s + z * c) * math.sin(pitch) -
                  (ground.height(uv) - _drop(uv) - centerY) * math.cos(pitch)),
    );
  }

  Offset inverse(Offset point) {
    if (yaw != 0) {
      // Intersect the rotated orthographic ray with the sampled terrain, near to far.
      final lateral = (point.dx - size.width * .5) / unit;
      final depth = (point.dy - baseline) / unit / math.sin(pitch);
      final c = math.cos(yaw), s = math.sin(yaw);
      Offset at(double z) => Offset(
        centerX + (lateral * c + z * s) / ground.width,
        centerZ + (z * c - lateral * s) / ground.length,
      );
      final extent = (ground.width + ground.length) * .65;
      var near = depth + extent;
      for (int i = 1; i <= 96; i++) {
        final far = depth + extent * (1 - i / 48);
        if (project(at(far)).dy <= point.dy) {
          var lo = far, hi = near;
          for (int n = 0; n < 18; n++) {
            final mid = (lo + hi) / 2;
            if (project(at(mid)).dy < point.dy) {
              lo = mid;
            } else {
              hi = mid;
            }
          }
          return at((lo + hi) / 2);
        }
        near = far;
      }
      return at(depth);
    }
    final x = centerX + (point.dx - size.width * .5) / unit / ground.width;
    final guess =
        centerZ +
        (point.dy - baseline) / unit / ground.length / math.sin(pitch);
    if (guess < -.5 || guess > 1.5) return Offset(x, guess);
    // Pick the nearest visible crossing on steep terrain.
    for (int j = 32; j > 0; j--) {
      final y0 = (j - 1) / 32, y1 = j / 32;
      final a = project(Offset(x, y0)).dy, b = project(Offset(x, y1)).dy;
      if (a <= point.dy && point.dy <= b && b > a)
        return Offset(x, y0 + (point.dy - a) / (b - a) / 32);
    }
    return Offset(x, point.dy < project(Offset(x, 0)).dy ? -1 : 2);
  }
}

class ThreeScene extends StatefulWidget {
  const ThreeScene({
    super.key,
    required this.image,
    required this.params,
    this.buildings = const [],
    this.street,
    required this.editing,
    required this.paused,
    required this.onGround,
    required this.onError,
    this.sourceOverride,
    this.onSource,
    this.onEditorExit,
    this.onWalk,
    this.onNpcReady,
    this.onLayout,
  });
  final String? sourceOverride;
  final ValueChanged<String>? onSource;
  final VoidCallback? onEditorExit;
  final ValueChanged<Set<String>>? onNpcReady;
  final ValueChanged<Map<String, dynamic>>? onLayout;
  final void Function(Offset, int, List<double>, double?)? onWalk;
  // Browser and native WebView must agree on the camera tuple and actor yaw.
  void receiveWalk(List values) {
    if (values.length < 6) return;
    onWalk?.call(
      Offset((values[0] as num).toDouble(), (values[1] as num).toDouble()),
      values[2] as int,
      values.skip(3).take(3).map((v) => (v as num).toDouble()).toList(),
      values.length > 6 ? (values[6] as num?)?.toDouble() : null,
    );
  }
  final ui.Image image;
  final String params;
  final List buildings;
  final Map<String, dynamic>? street;
  final bool editing, paused;
  final ValueChanged<ThreeGround> onGround;
  final ValueChanged<Object> onError;
  @override
  State<ThreeScene> createState() =>
      kIsWeb ? webSceneState() : _ThreeSceneState();
}

class _ThreeSceneState extends State<ThreeScene> {
  WebViewController? controller;
  bool ready = false, failed = false, uploading = false, sending = false;
  Timer? timeout;
  @override
  void initState() {
    super.initState();
    timeout = Timer(const Duration(seconds: 35), () => fail('WebGL timeout'));
    unawaited(start());
  }

  void fail(Object e) {
    if (!mounted || failed) return;
    failed = true;
    timeout?.cancel();
    debugPrint('Three.js: $e');
    widget.onError(e);
  }

  Future<void> start() async {
    try {
      final c = WebViewController();
      await c.setJavaScriptMode(JavaScriptMode.unrestricted);
      await c.addJavaScriptChannel(
        'Yoran',
        onMessageReceived: (msg) {
          if (!mounted || failed) return;
          try {
            final data = jsonDecode(msg.message) as Map;
            if (data['error'] != null) return fail(data['error']);
            if (data['texture'] is String) {
              unawaited(_sendTexture(c, data['texture'] as String));
              return;
            }
            if (data['layout'] is Map) {
              widget.onLayout?.call(
                Map<String, dynamic>.from(data['layout'] as Map),
              );
              return;
            }
            if (data['npcReady'] is List) {
              widget.onNpcReady?.call(
                (data['npcReady'] as List).cast<String>().toSet(),
              );
              return;
            }
            if (data['walk'] is List) {
              widget.receiveWalk(data['walk'] as List);
              return;
            }
            if (data['editorExit'] == true) {
              widget.onEditorExit?.call();
              return;
            }
            if (data['source'] is String) {
              widget.onSource?.call(data['source'] as String);
              return;
            }
            final ground = ThreeGround(data);
            timeout?.cancel();
            ready = true;
            widget.onGround(ground);
            unawaited(sync());
          } catch (e) {
            fail(e);
          }
        },
      );
      await c.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (r) =>
              !uploading && Uri.parse(r.url).scheme == 'file'
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
          onPageFinished: (_) => unawaited(upload(c)),
        ),
      );
      if (!mounted) return;
      setState(() => controller = c);
      await c.loadFlutterAsset('assets/tile/index.html');
    } catch (e) {
      fail(e);
    }
  }

  // Only packaged scene textures may be read through the WebView channel.
  static const _textures = {
    'asagaya-facade.jpg': 'jpeg',
    'asagaya-202.png': 'png',
    'asagaya-props.png': 'png',
    'room202-art.png': 'png',
    'room202-depth.png': 'png',
    'pedestrians.webp': 'webp',
  };

  Future<void> _sendTexture(WebViewController c, String name) async {
    final type = _textures[name];
    if (type == null || failed || !mounted) return;
    try {
      final data = await rootBundle.load('assets/tile/$name');
      final encoded = base64Encode(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      const chunk = 196608;
      for (var i = 0; i < encoded.length; i += chunk) {
        if (!mounted || failed) return;
        final end = math.min(i + chunk, encoded.length);
        final part = encoded.substring(i, end);
        await c.runJavaScript(
          "tile.texture('$name','$type','$part',${end == encoded.length});void 0",
        );
      }
    } catch (e) {
      fail(e);
    }
  }

  Future<void> upload(WebViewController c) async {
    if (uploading || !mounted || failed) return;
    uploading = true;
    try {
      final script = await rootBundle.loadString('assets/tile/bridge.js');
      await c.runJavaScript(script);
      if (!mounted) return;
      final source = widget.sourceOverride;
      if (source != null) {
        final encoded = source.substring(source.indexOf(',') + 1);
        for (int i = 0; i < encoded.length; i += 196608) {
          if (!mounted || failed) return;
          await c.runJavaScript(
            "tile.append('${encoded.substring(i, math.min(i + 196608, encoded.length))}');void 0",
          );
        }
        if (mounted)
          await c.runJavaScript(
            'void tile.start(${widget.params},${jsonEncode(widget.buildings)},${jsonEncode(widget.street)})',
          );
        return;
      }
      final bytes = await widget.image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      if (bytes == null) throw StateError('Scene image unavailable');
      final png = bytes.buffer.asUint8List(
        bytes.offsetInBytes, bytes.lengthInBytes,
      );
      final street = await landscapeStreet(widget.street, widget.image, png);
      if (!mounted || failed) return;
      final encoded = base64Encode(png);
      for (int i = 0; i < encoded.length; i += 196608) {
        if (!mounted || failed) return;
        await c.runJavaScript(
          "tile.append('${encoded.substring(i, math.min(i + 196608, encoded.length))}');void 0",
        );
      }
      if (mounted)
        await c.runJavaScript(
          'void tile.start(${widget.params},${jsonEncode(widget.buildings)},${jsonEncode(street)})',
        );
    } catch (e) {
      fail(e);
    }
  }

  String? last;
  Future<void> sync() async {
    if (!ready || sending || failed) return;
    sending = true;
    try {
      while (mounted && !failed) {
        final cmd = widget.paused
            ? "tile.pause()"
            : widget.editing
            ? 'tile.edit(true)'
            : 'tile.resume();tile.edit(false);tile.update(${widget.params})';
        if (cmd == last) break;
        last = cmd;
        await controller!.runJavaScript('$cmd;void 0');
      }
    } catch (e) {
      fail(e);
    } finally {
      sending = false;
    }
  }

  @override
  void didUpdateWidget(ThreeScene old) {
    super.didUpdateWidget(old);
    if (widget.paused != old.paused ||
        widget.params != old.params ||
        widget.editing != old.editing)
      unawaited(sync());
  }

  @override
  void dispose() {
    timeout?.cancel();
    if (ready)
      unawaited(
        controller!
            .runJavaScript('window.tile?.pause();void 0')
            .catchError((Object _) {}),
      );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => controller == null
      ? const SizedBox.expand()
      : WebViewWidget(controller: controller!);
}

/// Isolated from the running story, including its WebView message channel.
class StageRehearsal extends StatefulWidget {
  const StageRehearsal({super.key});

  @override
  State<StageRehearsal> createState() => _StageRehearsalState();
}

class _StageRehearsalState extends State<StageRehearsal> {
  late final Widget scene;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      scene = rehearsalView();
    } else {
      final controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..loadFlutterAsset('assets/tile/rehearsal.html');
      scene = WebViewWidget(controller: controller);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xff111d21),
    appBar: AppBar(
      backgroundColor: const Color(0xff111d21),
      foregroundColor: const Color(0xffefdbb6),
      toolbarHeight: 44,
      title: const Text('本地排演  /  议事堂', style: TextStyle(fontSize: 15)),
    ),
    body: SafeArea(child: scene),
  );
}
