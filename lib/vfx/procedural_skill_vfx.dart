import 'dart:math' as math;
import 'package:flutter/material.dart';

part 'dragon.dart';

// Expressions compile once per skill. No dynamic code, recursion at render time
// is bounded by the parser, and all loops have a static cost.
typedef _Expr = double Function(_Frame);

class _Frame {
  _Frame(this.t, double impact, bool landed)
    : p = (t / impact).clamp(0.0, 1.0),
      q = ((t - impact) / (1 - impact)).clamp(0.0, 1.0),
      hit = landed ? 1 : 0;
  final double t, p, q, hit;
  double i = 0, u = 0, r = 0, v = 0;
}

double _limit(double v) => v.isFinite ? v.clamp(-4096.0, 4096.0) : 0;
Never _invalid() => throw const FormatException('Invalid skill canvas');

class _Compiler {
  int budget = 30000, draws = 900, glows = 32, n = 1;
  _Expr expr(dynamic v, [int depth = 0, int samples = 1]) {
    budget -= n * samples;
    if (budget < 0 || depth > 10) _invalid();
    if (v is num && v.abs() <= 4096) {
      final c = v.toDouble();
      return (_) => c;
    }
    if (v is String) {
      return switch (v) {
        'v' when samples > 1 => (f) => f.v,
        't' => (f) => f.t,
        'p' => (f) => f.p,
        'q' => (f) => f.q,
        'hit' => (f) => f.hit,
        'i' => (f) => f.i,
        'u' => (f) => f.u,
        'r' => (f) => f.r,
        'pi' => (_) => math.pi,
        _ => _invalid(),
      };
    }
    if (v is! List || (v.length != 2 && v.length != 3)) _invalid();
    final a = expr(v[1], depth + 1, samples);
    if (v.length == 2) {
      return switch (v[0]) {
        'sin' => (f) => math.sin(a(f)),
        'cos' => (f) => math.cos(a(f)),
        'sqrt' => (f) => math.sqrt(math.max(0, a(f))),
        'abs' => (f) => a(f).abs(),
        'sat' => (f) => a(f).clamp(0.0, 1.0),
        _ => _invalid(),
      };
    }
    final b = expr(v[2], depth + 1, samples);
    return switch (v[0]) {
      '+' => (f) => _limit(a(f) + b(f)),
      '-' => (f) => _limit(a(f) - b(f)),
      '*' => (f) => _limit(a(f) * b(f)),
      '/' => (f) => _limit(a(f) / b(f)),
      'min' => (f) => math.min(a(f), b(f)),
      'max' => (f) => math.max(a(f), b(f)),
      'atan2' => (f) => math.atan2(a(f), b(f)),
      _ => _invalid(),
    };
  }

  _Shape shape(dynamic raw) {
    draws -= n;
    if (raw is! List || raw.length < 6 || raw.length > 67 || draws < 0) {
      _invalid();
    }
    final kind = raw[0], color = raw[1];
    if (color is! String || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(color)) {
      _invalid();
    }
    if (kind == 'glow') glows -= n;
    if (glows < 0 ||
        !((kind == 'trace' &&
                raw.length == 6 &&
                raw[3] is int &&
                raw[3] >= 2 &&
                raw[3] <= 96) ||
            ((kind == 'oval' || kind == 'glow') && raw.length == 6) ||
            (kind == 'poly' && raw.length >= 8 && raw.length.isEven) ||
            (kind == 'line' && raw.length >= 7 && raw.length.isOdd))) {
      _invalid();
    }
    return _Shape(
      kind,
      Color(0xff000000 | int.parse(color.substring(1), radix: 16)),
      [
        for (var j = 2; j < raw.length; j++)
          expr(raw[j], 0, kind == 'trace' && j >= 4 ? raw[3] : 1),
      ],
    );
  }

  _Layer layer(dynamic raw) {
    if (raw is! Map ||
        raw.length > 8 ||
        raw.keys.any(
          (k) => !const {
            'anchor',
            'n',
            'x',
            'y',
            'angle',
            'scale',
            'alpha',
            'draw',
          }.contains(k),
        )) {
      _invalid();
    }
    final anchor = raw['anchor'],
        count = raw.containsKey('n') ? raw['n'] : 1,
        shapes = raw['draw'];
    if (!const {'caster', 'target', 'flight', 'center'}.contains(anchor) ||
        count is! int ||
        count < 1 ||
        count > 96 ||
        shapes is! List ||
        shapes.isEmpty ||
        shapes.length > 16) {
      _invalid();
    }
    n = count;
    _Expr param(String k, [double fallback = 0]) =>
        raw.containsKey(k) ? expr(raw[k]) : (_) => fallback;
    return _Layer(
      anchor,
      n,
      param('x'),
      param('y'),
      param('scale', 1),
      param('angle'),
      param('alpha', 1),
      shapes.map<_Shape>(shape).toList(),
    );
  }
}

class _Shape {
  _Shape(this.kind, this.color, this.args);
  final String kind;
  final Color color;
  final List<_Expr> args;
  void paint(Canvas canvas, _Frame frame, double opacity) {
    double a(int k) => args[k](frame);
    final tint = color.withValues(alpha: opacity);
    final paint = Paint()..color = tint;
    if (kind == 'oval' || kind == 'glow') {
      final rect = Rect.fromCenter(
        center: Offset(a(0), a(1)),
        width: a(2).abs().clamp(0, 420) * 2.0,
        height: a(3).abs().clamp(0, 420) * 2.0,
      );
      if (rect.isEmpty) return;
      if (kind == 'glow') {
        paint.shader = RadialGradient(
          colors: [tint, color.withValues(alpha: 0)],
        ).createShader(rect);
        paint.blendMode = BlendMode.plus;
      }
      canvas.drawOval(rect, paint);
      return;
    }
    final line = kind != 'poly';
    final path = Path();
    if (kind == 'trace') {
      final count = a(1).toInt();
      for (var j = 0; j < count; j++) {
        frame.v = j / (count - 1);
        if (j == 0) {
          path.moveTo(a(2), a(3));
        } else {
          path.lineTo(a(2), a(3));
        }
      }
    } else {
      final first = line ? 1 : 0;
      path.moveTo(a(first), a(first + 1));
      for (var j = first + 2; j < args.length; j += 2) {
        path.lineTo(a(j), a(j + 1));
      }
    }
    if (line) {
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = a(0).clamp(.25, 36.0)
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round;
    } else {
      path.close();
    }
    canvas.drawPath(path, paint);
  }
}

class _Layer {
  _Layer(
    this.anchor,
    this.count,
    this.x,
    this.y,
    this.scale,
    this.angle,
    this.alpha,
    this.shapes,
  );
  final String anchor;
  final int count;
  final _Expr x, y, scale, angle, alpha;
  final List<_Shape> shapes;
}

/// The same compiled object is used by character previews and battle playback.
class SkillDrawing {
  SkillDrawing._(
    this._layers,
    this._dragon,
    this.impact,
    this.durationMs,
    this.strength,
    this.self,
  );
  final _Dragon? _dragon;
  final List<_Layer> _layers;
  final double impact, strength;
  final int durationMs;
  final bool self;
  static SkillDrawing? parse(Map<String, dynamic> spec) {
    final program = spec['program'];
    if (spec['engine'] != 'skill_canvas' ||
        spec['schema_version'] != 1 ||
        program is! List ||
        program.isEmpty ||
        program.length > 32) {
      return null;
    }
    double number(String key, double fallback, double low, double high) {
      final v = spec[key];
      return v is num && v.isFinite ? v.toDouble().clamp(low, high) : fallback;
    }

    try {
      final compiler = _Compiler();
      final node = program.first;
      final dragon =
          program.length == 1 &&
              node is Map &&
              node['component'] == 'eastern_dragon'
          ? _Dragon.parse(node)
          : null;
      return SkillDrawing._(
        dragon == null
            ? program.map<_Layer>(compiler.layer).toList()
            : const <_Layer>[],
        dragon,
        number('impact_at', .6, .2, .85),
        number('duration_ms', 3000, 1600, 5000).round(),
        number('hit_stop_strength', .55, 0, 1),
        const {'self', 'ally', 'team'}.contains(spec['application_target']),
      );
    } on FormatException {
      {
        return null;
      }
    }
  }

  void paint(
    Canvas canvas,
    Size size,
    double t,
    Offset caster,
    Offset target, {
    bool hit = true,
    bool reverse = false,
  }) {
    if (size.isEmpty || !t.isFinite || t <= 0 || t >= 1) return;
    final frame = _Frame(t, impact, hit);
    final unit = math.min(size.shortestSide / 420, size.width / 610);
    final end = hit ? target : target - Offset(0, unit * 132);
    final envelope = math.min(1.0, math.min(t * 18, (1 - t) * 9));
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    if (_dragon != null) {
      _dragon.paint(canvas, size, t, impact, caster, end, hit, reverse);
      canvas.restore();
      return;
    }
    var index = 0;
    for (final layer in _layers) {
      final origin = switch (layer.anchor) {
        'caster' => caster,
        'target' => end,
        'center' => Offset.lerp(caster, end, .5)!,
        _ => Offset.lerp(caster, end, frame.p)!,
      };
      index++;
      for (var j = 0; j < layer.count; j++) {
        frame
          ..i = j.toDouble()
          ..u = j / math.max(1, layer.count - 1)
          ..r = (math.sin(index * 17.31 + j * 78.233) * 43758.5453) % 1.0;
        final opacity = layer.alpha(frame).clamp(0.0, 1.0) * envelope;
        final scale = layer.scale(frame).clamp(0.0, 4.0);
        if (opacity <= .001 || scale <= .001) continue;
        canvas.save();
        canvas.translate(origin.dx, origin.dy);
        canvas.scale(reverse ? -unit : unit, unit);
        canvas.translate(layer.x(frame), layer.y(frame));
        canvas.rotate(layer.angle(frame));
        canvas.scale(scale);
        for (final shape in layer.shapes) {
          shape.paint(canvas, frame, opacity);
        }
        canvas.restore();
      }
    }
    canvas.restore();
  }
}

class SkillDrawingPainter extends CustomPainter {
  SkillDrawingPainter(
    this.drawing,
    this.timeline,
    this.caster,
    this.target, {
    this.hit = true,
    this.reverse = false,
  }) : super(repaint: timeline);
  final SkillDrawing drawing;
  final Animation<double> timeline;
  final Offset caster, target;
  final bool hit, reverse;
  @override
  void paint(Canvas canvas, Size size) => drawing.paint(
    canvas,
    size,
    timeline.value,
    caster,
    target,
    hit: hit,
    reverse: reverse,
  );
  @override
  bool shouldRepaint(SkillDrawingPainter old) =>
      drawing != old.drawing ||
      timeline != old.timeline ||
      caster != old.caster ||
      target != old.target ||
      hit != old.hit ||
      reverse != old.reverse;
}

class ProceduralSkillVfx extends StatefulWidget {
  const ProceduralSkillVfx({
    super.key,
    required this.vfxSpec,
    this.tapToReplay = true,
  });
  final Map<String, dynamic> vfxSpec;
  final bool tapToReplay;
  @override
  State<ProceduralSkillVfx> createState() => _PreviewState();
}

class _PreviewState extends State<ProceduralSkillVfx>
    with SingleTickerProviderStateMixin {
  late final AnimationController timeline = AnimationController(vsync: this);
  SkillDrawing? drawing;
  void load() {
    drawing = SkillDrawing.parse(widget.vfxSpec);
    if (drawing != null) {
      timeline
        ..duration = Duration(milliseconds: drawing!.durationMs)
        ..forward(from: 0);
    }
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(ProceduralSkillVfx oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.vfxSpec['program'] != widget.vfxSpec['program']) load();
  }

  @override
  void dispose() {
    timeline.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = drawing;
    if (d == null) return const Center(child: Text('暂无可用特效，请重新生成'));
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.tapToReplay ? () => timeline.forward(from: 0) : null,
      child: LayoutBuilder(
        builder: (_, constraints) {
          final size = constraints.biggest;
          final start = Offset(
            size.width * (d.self ? .5 : .18),
            size.height * .52,
          );
          return CustomPaint(
            size: size,
            painter: SkillDrawingPainter(
              d,
              timeline,
              start,
              d.self ? start : Offset(size.width * .78, size.height * .52),
            ),
          );
        },
      ),
    );
  }
}
