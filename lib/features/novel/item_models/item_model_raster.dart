// Local, deterministic orthographic rendering of the bounded item mesh schema.
// No HTTP, uploads, external textures, or generated executable code.
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:vector_math/vector_math_64.dart';

class ItemModelRaster {
  static const prefix = 'item-model:';
  static final _cache = <String, Future<Uint8List>>{};
  static String source(Map<String, dynamic> spec) =>
      '$prefix${jsonEncode(spec)}';
  static Future<Uint8List> png(String source) {
    final existing = _cache.remove(source);
    if (existing != null) {
      _cache[source] = existing;
      return existing;
    }
    final future = _render(
      jsonDecode(source.substring(prefix.length)) as Map<String, dynamic>,
    );
    _cache[source] = future;
    if (_cache.length > 64) _cache.remove(_cache.keys.first);
    future.then(
      (_) {},
      onError: (Object _, StackTrace __) {
        if (identical(_cache[source], future)) _cache.remove(source);
      },
    );
    return future;
  }

  static Vector3 _rotate(Vector3 p, List<double> degrees) {
    final x = degrees[0] * math.pi / 180,
        y = degrees[1] * math.pi / 180,
        z = degrees[2] * math.pi / 180;
    final a = Vector3(
      p.x * math.cos(z) - p.y * math.sin(z),
      p.x * math.sin(z) + p.y * math.cos(z),
      p.z,
    );
    final b = Vector3(
      a.x * math.cos(y) + a.z * math.sin(y),
      a.y,
      -a.x * math.sin(y) + a.z * math.cos(y),
    );
    return Vector3(
      b.x,
      b.y * math.cos(x) - b.z * math.sin(x),
      b.y * math.sin(x) + b.z * math.cos(x),
    );
  }

  static List<double> _vector(dynamic value, double min, double max) {
    if (value is! List || value.length != 3) {
      throw const FormatException('Invalid model vector');
    }
    final result = value.map((x) => (x as num).toDouble()).toList();
    if (result.any((x) => !x.isFinite || x < min || x > max)) {
      throw const FormatException('Invalid model bounds');
    }
    return result;
  }

  static Future<Uint8List> _render(Map<String, dynamic> spec) async {
    final parts = spec['parts'];
    if (spec['version'] != 'item-mesh-v1' ||
        parts is! List ||
        parts.isEmpty ||
        parts.length > 10) {
      throw const FormatException('Invalid model');
    }
    final meshes = <_Mesh>[];
    for (final raw in parts) {
      final p = Map<String, dynamic>.from(raw as Map);
      final size = _vector(p['size'], .03, 3),
          position = _vector(p['position'] ?? [0, 0, 0], -3, 3),
          rot = _vector(p['rotation'] ?? [0, 0, 0], -180, 180);
      final hex = p['color'] as String;
      if (!RegExp(r'^#[a-fA-F0-9]{6}$').hasMatch(hex)) {
        throw const FormatException('Invalid color');
      }
      final mesh = _geometry(
        p['shape'] as String,
        p['broken'] == true,
        ui.Color(0xff000000 | int.parse(hex.substring(1), radix: 16)),
      );
      for (var i = 0; i < mesh.points.length; i++) {
        final v = mesh.points[i];
        v.setValues(v.x * size[0], v.y * size[1], v.z * size[2]);
        mesh.points[i] = _rotate(v, rot) + Vector3.array(position);
      }
      meshes.add(mesh);
    }
    final all = meshes.expand((m) => m.points),
        lo = Vector3.all(double.infinity),
        hi = Vector3.all(double.negativeInfinity);
    for (final p in all) {
      lo.setValues(
        math.min(lo.x, p.x),
        math.min(lo.y, p.y),
        math.min(lo.z, p.z),
      );
      hi.setValues(
        math.max(hi.x, p.x),
        math.max(hi.y, p.y),
        math.max(hi.z, p.z),
      );
    }
    final center = (lo + hi) * .5, forward = Vector3(4, 3.5, 8).normalized();
    final right = Vector3(0, 1, 0).cross(forward).normalized(),
        up = forward.cross(right);
    final faces = <_Face>[];
    var minX = double.infinity,
        minY = double.infinity,
        maxX = double.negativeInfinity,
        maxY = double.negativeInfinity;
    final light = Vector3(-.3, .7, .64).normalized();
    for (final mesh in meshes) {
      final points = mesh.points.map((p) {
        final v = _rotate(p - center, [0, 0, -20]);
        return Vector3(v.dot(right), v.dot(up), v.dot(forward));
      }).toList();
      for (final ids in mesh.faces) {
        final p = ids.map((i) => points[i]).toList();
        final normal = (p[1] - p[0]).cross(p[2] - p[0]);
        if (normal.length < 1e-9) continue;
        final shade = .64 + .36 * normal.normalized().dot(light).abs();
        final c = mesh.color;
        final color = ui.Color.fromARGB(
          255,
          (c.r * 255 * shade).round(),
          (c.g * 255 * shade).round(),
          (c.b * 255 * shade).round(),
        );
        final xy = p.map((v) => ui.Offset(v.x, v.y)).toList();
        for (final v in xy) {
          minX = math.min(minX, v.dx);
          minY = math.min(minY, v.dy);
          maxX = math.max(maxX, v.dx);
          maxY = math.max(maxY, v.dy);
        }
        faces.add(
          _Face(p.map((v) => v.z).reduce((a, b) => a + b) / 3, xy, color),
        );
      }
    }
    if (faces.isEmpty) throw const FormatException('Empty mesh');
    final scale = 320 * .86 / math.max(maxX - minX, maxY - minY),
        middle = ui.Offset((minX + maxX) / 2, (minY + maxY) / 2);
    faces.sort((a, b) => a.depth.compareTo(b.depth));
    final recorder = ui.PictureRecorder(), canvas = ui.Canvas(recorder);
    for (final face in faces) {
      final xy = face.points.map((p) {
        final q = p - middle;
        return ui.Offset(160 + q.dx * scale, 160 - q.dy * scale);
      }).toList();
      final path = ui.Path()..addPolygon(xy, true);
      canvas.drawPath(
        path,
        ui.Paint()
          ..color = face.color
          ..isAntiAlias = true,
      );
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(320, 320);
    picture.dispose();
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      return bytes!.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }
}

class _Face {
  _Face(this.depth, this.points, this.color);
  final double depth;
  final List<ui.Offset> points;
  final ui.Color color;
}

class _Mesh {
  _Mesh(this.color);
  final ui.Color color;
  final points = <Vector3>[];
  final faces = <List<int>>[];
  void point(double x, double y, double z) => points.add(Vector3(x, y, z));
  void quad(int a, int b, int c, int d) {
    faces.add([a, b, c]);
    faces.add([a, c, d]);
  }
}

_Mesh _geometry(String shape, bool broken, ui.Color color) {
  final m = _Mesh(color);
  const n = 32;
  if (shape == 'box') {
    for (final x in [-.5, .5]) {
      for (final y in [-.5, .5]) {
        for (final z in [-.5, .5]) {
          m.point(x, y, z);
        }
      }
    }
    for (final q in [
      [0, 1, 3, 2],
      [4, 6, 7, 5],
      [0, 4, 5, 1],
      [2, 3, 7, 6],
      [0, 2, 6, 4],
      [1, 5, 7, 3],
    ]) {
      m.quad(q[0], q[1], q[2], q[3]);
    }
  } else if (['cylinder', 'hollow_cylinder', 'cone'].contains(shape)) {
    final hollow = shape == 'hollow_cylinder';
    for (var ring = 0; ring < (hollow ? 4 : 2); ring++) {
      for (var i = 0; i < n; i++) {
        final a = i / n * math.pi * 2;
        var radius = ring < 2 ? 0.5 : .39;
        if (shape == 'cone' && ring == 1) radius = .005;
        var y = ring.isOdd ? 0.5 : -.5;
        if (ring == 2) y = -.44;
        if (ring.isOdd && broken) {
          y += .055 * math.sin(i * 2.31) + .025 * math.cos(i * .87);
        }
        m.point(math.cos(a) * radius, y, math.sin(a) * radius);
      }
    }
    for (final pair
        in hollow
            ? [
                [0, 1],
                [3, 2],
                [1, 3],
              ]
            : [
                [0, 1],
              ]) {
      for (var i = 0; i < n; i++) {
        final j = (i + 1) % n;
        m.quad(
          pair[0] * n + i,
          pair[1] * n + i,
          pair[1] * n + j,
          pair[0] * n + j,
        );
      }
    }
    for (final ring in hollow ? [0, 2] : [0, 1]) {
      final center = m.points.length;
      m.point(0, ring == 2 ? -.44 : (ring == 0 ? -.5 : .5), 0);
      for (var i = 0; i < n; i++) {
        m.faces.add([center, ring * n + i, ring * n + (i + 1) % n]);
      }
    }
  } else if (shape == 'sphere') {
    for (var j = 0; j <= 12; j++) {
      final t = j / 12 * math.pi;
      for (var i = 0; i < 24; i++) {
        final a = i / 24 * math.pi * 2;
        m.point(
          .5 * math.sin(t) * math.cos(a),
          .5 * math.cos(t),
          .5 * math.sin(t) * math.sin(a),
        );
      }
    }
    for (var j = 0; j < 12; j++) {
      for (var i = 0; i < 24; i++) {
        m.quad(
          j * 24 + i,
          (j + 1) * 24 + i,
          (j + 1) * 24 + (i + 1) % 24,
          j * 24 + (i + 1) % 24,
        );
      }
    }
  } else if (shape == 'torus') {
    for (var i = 0; i < 32; i++) {
      final a = i / 32 * math.pi * 2;
      for (var j = 0; j < 8; j++) {
        final b = j / 8 * math.pi * 2, r = .43 + .07 * math.cos(b);
        m.point(r * math.cos(a), .5 * math.sin(b), r * math.sin(a));
      }
    }
    for (var i = 0; i < 32; i++) {
      for (var j = 0; j < 8; j++) {
        m.quad(
          i * 8 + j,
          ((i + 1) % 32) * 8 + j,
          ((i + 1) % 32) * 8 + (j + 1) % 8,
          i * 8 + (j + 1) % 8,
        );
      }
    }
  } else {
    throw const FormatException('Unsupported model shape');
  }
  return m;
}
