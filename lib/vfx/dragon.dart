part of 'procedural_skill_vfx.dart';

class _Dragon {
  static const colors = {
    'ice': [0xff072b62, 0xff147cc7, 0xff62dfff, 0xffecffff],
    'fire': [0xff701030, 0xffe44212, 0xffffa129, 0xfffff6bb],
    'storm': [0xff242068, 0xff604fee, 0xffb998ff, 0xfffcfdff],
    'shadow': [0xff290d44, 0xff8d2588, 0xfff55adc, 0xffffdeff],
  };
  final List<Color> palette;
  final double wave, density;
  _Dragon(this.palette, this.wave, this.density);
  factory _Dragon.parse(Map node) {
    final c = colors[node['element']];
    if (c == null ||
        node.keys.any(
          (k) => !const {'component', 'element', 'wave', 'density'}.contains(k),
        )) {
      throw const FormatException();
    }
    double param(String key) {
      final x = node.containsKey(key) ? node[key] : 1;
      if (x is! num || !x.isFinite || x < .65 || x > 1.35) {
        throw const FormatException();
      }
      return x.toDouble();
    }

    return _Dragon(
      c.map((v) => Color(v)).toList(),
      param('wave'),
      param('density'),
    );
  }
  void paint(
    Canvas canvas,
    Size size,
    double t,
    double impact,
    Offset caster,
    Offset target,
    bool hit,
    bool reverse,
  ) {
    final unit = math.min(size.shortestSide / 420, size.width / 545);
    canvas.translate(target.dx, target.dy);
    canvas.scale(reverse ? -unit : unit, unit);
    final start =
        Offset(
          (caster.dx - target.dx) * (reverse ? -1 : 1),
          caster.dy - target.dy,
        ) /
        unit;
    final deep = palette[0],
        blue = palette[1],
        ice = palette[2],
        white = palette[3];
    final brush = Paint()
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    double sat(double x) => x.clamp(0.0, 1.0);
    double opacity = 1;
    void path(Path p, Color color, [double width = 0, double alpha = 1]) {
      brush
        ..color = color.withAlpha((255 * sat(alpha * opacity)).round())
        ..style = width == 0 ? PaintingStyle.fill : PaintingStyle.stroke
        ..strokeWidth = width;
      canvas.drawPath(p, brush);
    }

    void poly(Color c, List<double> xy, [double alpha = 1]) {
      final p = Path()..moveTo(xy[0], xy[1]);
      for (int i = 2; i < xy.length; i += 2) {
        p.lineTo(xy[i], xy[i + 1]);
      }
      path(p..close(), c, 0, alpha);
    }

    void light(Offset o, double r, Color color, double alpha) {
      final col = color.withAlpha((255 * sat(alpha * opacity)).round());
      final rect = Rect.fromCircle(center: o, radius: r);
      final shader = RadialGradient(
        colors: [col, col.withAlpha(0)],
      ).createShader(rect);
      canvas.drawOval(
        rect,
        Paint()
          ..shader = shader
          ..blendMode = BlendMode.plus,
      );
      shader.dispose();
    }

    void shard(Offset o, double a, double l, double w) {
      canvas.save();
      canvas.translate(o.dx, o.dy);
      canvas.rotate(a);
      poly(blue, [0, 0, l * .4, w, l, 0, l * .3, -w]);
      poly(ice, [0, 0, l * .3, -w, l, 0]);
      poly(white, [l * .3, -w, l, 0, l * .4, -w * .1]);
      poly(ice, [l * .38, w, l, 0, l * .48, w * .52], .75);
      canvas.restore();
    }

    final p = sat(t / impact), q = sat((t - impact) / (1 - impact));
    final rng = math.Random(19);
    final rand = rng.nextDouble;
    if (p < .45) {
      opacity = sat(p * 8) * sat((.45 - p) * 9);
      light(start, 106, ice, .75);
      for (int i = 0; i < 55 * density; i++) {
        final a = rand() * 6.283 + p * 6;
        shard(
          start + Offset.fromDirection(a, rand() * 215 * (1 - p / .45)),
          a + 2,
          6 + rand() * 20,
          2,
        );
      }
    }
    if (q < .32) {
      opacity = sat((p - .08) * 6) * sat(1 - q / .32);
      final v = sat((p - .12) / .88);
      final head = Offset.lerp(start, Offset.zero, v)!;
      // Body centreline and its normal share one phase. The snout lands at the target.
      final amp = wave * math.min(66.0, size.height / unit * .15);
      Offset axis(double k) =>
          head +
          Offset(
            -k - 56,
            amp *
                (math.sin(6.283185 * v - k / 91) - .43 * math.sin(math.pi * v)),
          );
      final length =
          math.min(600.0, math.max(325.0, start.distance * 1.18)) *
          sat(v * 1.55 + .08);
      final spine = Path()..moveTo(axis(0).dx, axis(0).dy);
      for (double k = 0; k <= length; k += 6) {
        final o = axis(k);
        spine.lineTo(o.dx, o.dy);
      }
      for (final r in [27.0, 10.0]) {
        brush.maskFilter = MaskFilter.blur(BlurStyle.normal, r);
        path(spine, ice, 35, r == 27 ? .55 : .7);
      }
      brush.maskFilter = null;
      for (int j = 0; j < 9; j++) {
        final tail = Path();
        for (double k = 0; k <= length; k += 6) {
          final o = axis(k);
          final y =
              o.dy + (j - 4) * 7 + math.sin(k / 61 + t * 11 + j * .47) * 34;
          if (k == 0) {
            tail.moveTo(o.dx, y);
          } else {
            tail.lineTo(o.dx, y);
          }
        }
        path(tail, ice, 1.2, .16 + j * .05);
      }
      // Continuous taper, alternating scale facets and dorsal crystals.
      final ridges = List.generate(8, (_) => <Offset>[]);
      for (int i = 0; i <= 100; i++) {
        final k = length * i / 100;
        final o = axis(k);
        final a = math.atan2(amp * math.cos(6.283185 * v - k / 91), 91);
        final radius = 23 * math.pow(1 - i / 103, .69).toDouble();
        final normal = Offset(-math.sin(a), math.cos(a));
        for (int j = 0; j < 8; j++) {
          ridges[j].add(o + normal * (radius * (j / 3.5 - 1)));
        }
        if (i % 3 == 0) {
          shard(
            o - normal * radius * .65,
            a - 2.22,
            radius * (1.85 + .32 * math.cos(i * 1.7)),
            radius * .4,
          );
        }
      }
      for (int j = 0; j < 7; j++) {
        path(
          Path()..addPolygon([...ridges[j], ...ridges[j + 1].reversed], true),
          [white, ice, blue, deep, blue, ice, white][j],
        );
      }
      for (int i = 2; i < 99; i += 2) {
        for (int j = 2; j <= 4; j++) {
          path(
            Path()..addPolygon([
              ridges[j][i],
              Offset.lerp(ridges[j][i + 1], ridges[j + 1][i + 1], .5)!,
              ridges[j + 1][i],
            ], false),
            ice,
            1,
            .85,
          );
        }
      }
      canvas.save();
      final h = axis(0);
      canvas.translate(head.dx, h.dy);
      canvas.rotate(.52 * (math.cos(v * 6.283185) - v));
      canvas.translate(-66, 0);
      light(Offset.zero, 98, ice, .46);
      for (int j = 0; j < 14; j++) {
        final y = j * 5.0 - 36;
        poly([blue, ice, white][j % 3], [
          8,
          y * .48,
          -40,
          y - 12,
          -85 - 24 * math.sin(j * 3 + t * 19),
          y * 1.7 + 9 * math.sin(t * 25 + j),
          -34,
          y + 5,
        ]);
      }
      for (final z in [0.0, 18.0]) {
        poly(white, [
          4 + z,
          -18,
          -37 + z,
          -54,
          -50 + z,
          -83,
          -46 + z,
          -55,
          -90 + z,
          -74,
          -42 + z,
          -42,
          -72 + z,
          -42,
          -16 + z,
          -30,
        ]);
      }
      poly(blue, [
        -44,
        -18,
        6,
        -30,
        35,
        -8,
        60,
        -11,
        69,
        1,
        61,
        10,
        17,
        6,
        -10,
        29,
        -38,
        17,
      ]);
      poly(white, [-44, -22, 4, -33, 32, -10, 59, -15, 68, -3, 41, -6, 18, -3]);
      poly(ice, [-45, -21, 21, -8, -16, 17, -57, 29, -24, 4]);
      poly(deep, [-19, -17, 27, -7, 10, 4]);
      poly(const Color(0xffffdc55), [-7, -12, 20, -7, 9, -2]);
      poly(white, [-22, 16, 12, 15, 54, 23, 61, 19, 57, 30, 0, 29, -38, 48]);
      for (double x = 28; x < 60; x += 7) {
        poly(white, [x, 6, x + 5, 6, x + 2, x > 54 ? 18 : 12]);
      }
      for (final sign in [-1, 1]) {
        path(
          Path()..addPolygon(
            List.generate(86, (i) {
              final u = i * 2.0;
              return Offset(
                56 - u + 25 * math.sin(u / 27),
                sign * (8 + u * .32 + 15 * math.sin(u / 23 + t * 16)),
              );
            }),
            false,
          ),
          white,
          1.65,
        );
      }
      canvas.restore();
    }
    if (q <= 0 || !hit) return;
    opacity = sat((1 - q) * 3) * sat(q * 55);
    light(Offset.zero, 220, ice, .63 * (1 - q));
    light(Offset.zero, 145, white, sat(1 - q * 5));
    for (int i = 0; i < 26 * density; i++) {
      final a = -1.57 + (rand() - .5) * 2.45;
      final l = (55 + rand() * 173) * math.sqrt(sat((q - rand() * .09) * 9));
      shard(Offset(rand() * 76 - 38, 62), a, l, 6 + rand() * 21);
    }
    for (int i = 0; i < 115 * density; i++) {
      final a = rand() * 6.283;
      final r = (rand() * 440 + 65) * (1 - math.exp(-q * 4));
      shard(
        Offset.fromDirection(a, r) + Offset(0, q * q * 470),
        a + q * 5,
        4 + rand() * 32,
        1 + rand() * 5,
      );
    }
    light(Offset.zero, 170, white, sat(1 - q * 7));
  }
}
