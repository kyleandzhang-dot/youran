part of 'procedural_skill_vfx.dart';

/// Particle positions are analytic functions of the track clock. Rewinding,
/// stopping on impact or mirroring the battle requires no simulation steps.
class _StellarDust {
  _StellarDust(this.brush);
  final _EffectBrush brush;
  Canvas get canvas => brush.c;
  double get t => brush.t;
  static const tau = math.pi * 2;
  static final _shaders = <ui.FragmentShader>[];
  static Future<void> load() async {
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/stellar_dust.frag',
      );
      for (int i = 0; i < 10; i++) {
        _shaders.add(program.fragmentShader());
      }
    } catch (e) {
      debugPrint('Stellar shader unavailable, retaining particles: $e');
    }
  }

  // Bounded, shared seed table. Each drawRawPoints call copies its coordinates
  // into the display list, so the next batch can reuse the same scratch space.
  static final _seed = Float32List.fromList(
    List.generate(8192, (i) => (math.sin(i * 91.37 + 541.8) * 47317.121) % 1),
  );
  static double seed(int i) => _seed[i & 8191];
  static final _xy = Float32List(4096 * 4);
  void batch(int n, bool trails, Color hue, double opacity, double width) {
    if (n == 0) return;
    final paint = brush.ink(hue, opacity, width)..blendMode = BlendMode.plus;
    canvas.drawRawPoints(
      trails ? ui.PointMode.lines : ui.PointMode.points,
      Float32List.sublistView(_xy, 0, n * (trails ? 4 : 2)),
      paint,
    );
  }

  void paint(_Fx fx, int slot) {
    final pass = switch (fx) {
      _Fx.galaxy => 0,
      _Fx.nebula => 1,
      _Fx.singularity => 2,
      _Fx.nova => 3,
      _ => -1,
    };
    if (pass >= 0 && slot < _shaders.length) {
      final shader = _shaders[slot];
      final a = brush.base, b = brush.light;
      final values = <double>[
        t,
        pass.toDouble(),
        brush.opacity,
        brush.density,
        a.r,
        a.g,
        a.b,
        b.r,
        b.g,
        b.b,
      ];
      for (int i = 0; i < values.length; i++) {
        shader.setFloat(i, values[i]);
      }
      final rect = switch (fx) {
        _Fx.galaxy => const Rect.fromLTRB(-630, -345, 630, 345),
        _Fx.nebula => const Rect.fromLTRB(-990, -770, 990, 770),
        _Fx.singularity => const Rect.fromLTRB(-505, -326, 505, 326),
        _ => const Rect.fromLTRB(-782, -782, 782, 782),
      };
      canvas.drawRect(rect, Paint()..shader = shader);
    } else if (pass >= 0) {
      brush.glow(Offset.zero, 320, brush.base, .57, fx == _Fx.galaxy ? .42 : 1);
      if (fx == _Fx.singularity) {
        canvas.drawCircle(
          Offset.zero,
          120,
          brush.ink(const Color(0xff020415), 1),
        );
        brush.arc(121, 1, 0, tau, brush.light, 2);
      }
    }
    switch (fx) {
      case _Fx.galaxy:
        disk();
      case _Fx.nebula:
        background();
      case _Fx.singularity:
        infall(true);
      case _Fx.collapse:
        infall(false);
      case _Fx.nova:
        explosion();
      case _Fx.meteors:
        comets();
      default:
        break;
    }
  }

  // A small luminous core and anisotropic diffraction, with no opaque tips.
  void glint(double x, double y, double r, double luminosity) {
    final p = Offset(x, y);
    brush.glow(p, r * 2.3, brush.base, luminosity * .33);
    brush.glow(p, r * .66, brush.light, luminosity * .92);
    brush.glow(p, r * .23, Colors.white, luminosity);
    if (r > 7) {
      brush.glow(p, r * 2.7, brush.light, luminosity * .67, .036);
      brush.glow(p, r * .095, Colors.white, luminosity * .71, 12);
    }
  }

  void background() {
    for (int layer = 0; layer < 3; layer++) {
      final n = brush.count(570 ~/ (layer + 1));
      for (int i = 0; i < n; i++) {
        final j = layer * 801 + i;
        final x = (seed(j) - .5) * 1820 + (layer + 1) * 18 * t;
        final y = (seed(j + 1701) - .5) * 1130 - (layer + 1) * 31 * t;
        _xy[i * 2] = x;
        _xy[i * 2 + 1] = y;
        if (layer == 2 && i % 21 == 0) {
          glint(x, y, 6 + 8 * seed(j + 501), .81 + .18 * math.sin(j + 9 * t));
        }
      }
      batch(n, false, Colors.white, .34 + .26 * layer, 1.04 + layer * .68);
    }
  }

  double smooth(double a, double b) {
    final x = ((t - a) / (b - a)).clamp(0.0, 1.0);
    return x * x * (3 - 2 * x);
  }

  void disk() {
    final size = (.45 + .55 * smooth(0, .32)) * (1 - .77 * smooth(.54, .81));
    for (int layer = 0; layer < 4; layer++) {
      final n = brush.count([2180, 1160, 480, 125][layer]);
      for (int i = 0; i < n; i++) {
        final j = i + layer * 2371;
        final f = seed(j), r = .042 + .705 * f * f;
        final spread = seed(j + 701) + seed(j + 1983) + seed(j + 3827) - 1.5;
        final angle =
            (i.isEven ? 0 : math.pi) +
            (i % 5 == 0 ? math.pi * .5 : 0) -
            2.45 * math.log(r + .102) +
            t * 2.58 +
            .085 * t / (.063 + r) +
            spread * (.29 + .097 * layer);
        final depth = math.sin(angle) * r;
        final radius = 720 * size * r / (1 - .27 * depth);
        final x = radius * math.cos(angle);
        final y =
            radius * math.sin(angle) * .431 +
            (seed(j + 557) - .5) * size * (15 + f * 41);
        _xy[i * 2] = x;
        _xy[i * 2 + 1] = y;
        if (layer == 3 && i % 11 == 0) {
          glint(x, y, 6 + 8 * seed(j + 91), .72 + .26 * math.sin(11 * t + j));
        }
      }
      batch(
        n,
        false,
        [brush.base, brush.light, Colors.white, const Color(0xffffdfad)][layer],
        [.39, .53, .82, .95][layer],
        [.93, 1.24, 1.66, 2.22][layer],
      );
    }
  }

  void infall(bool disk) {
    if (disk) canvas.rotate(-.315);
    for (int layer = 0; layer < 3; layer++) {
      final n = brush.count((disk ? 360 : 520) ~/ (layer + 1));
      int visible = 0;
      for (int i = 0; i < n; i++) {
        final j = i + layer * 641;
        final u = (seed(j) + t * (.71 + seed(j + 412) * .64)) % 1;
        final start = seed(j + 759) * tau;
        final angle = start + (disk ? 5 : 1.4) * u * u;
        final len = (1 - u * u);
        final r = disk
            ? 128 + len * 182
            : 116 + len * (511 + seed(j + 31) * 372);
        final trail = (disk ? .014 : .023) * (layer + 1) * u;
        final r2 = r + (disk ? 4 : 22) * trail * 36;
        final squash = disk ? .195 : .61 + seed(j + 29) * .39;
        final x = r * math.cos(angle), y = r * math.sin(angle) * squash;
        // Particles on the far side of the disk disappear behind the shadow.
        if (disk && y < 0 && x * x + y * y < 15876) continue;
        _xy[visible * 4] = x;
        _xy[visible * 4 + 1] = y;
        _xy[visible * 4 + 2] = r2 * math.cos(angle - trail);
        _xy[visible * 4 + 3] = r2 * math.sin(angle - trail) * squash;
        visible++;
      }
      batch(
        visible,
        true,
        layer == 0 ? brush.base : brush.light,
        .23 + layer * .13,
        .82 + layer * .26,
      );
    }
    if (disk) canvas.rotate(.315);
  }

  void explosion() {
    final f = brush.out;
    for (int layer = 0; layer < 4; layer++) {
      final n = brush.count(1260 ~/ (layer + 1));
      for (int i = 0; i < n; i++) {
        final j = i + layer * 1321;
        final a = tau * seed(j + 261);
        final v = seed(j + 516);
        final r = (73 + 887 * v * v) * f;
        final trail = layer == 0 ? .12 : .016 * layer;
        final x = r * math.cos(a), y = r * math.sin(a);
        _xy[i * 4] = x;
        _xy[i * 4 + 1] = y;
        _xy[i * 4 + 2] = x * (1 - trail);
        _xy[i * 4 + 3] = y * (1 - trail);
        if (layer == 3 && i % 24 == 0) glint(x, y, 10 * (1 - t), .88);
      }
      batch(
        n,
        true,
        [brush.base, brush.light, Colors.white, const Color(0xffffb377)][layer],
        (.32 + layer * .19) * (1 - t),
        .86 + .36 * layer,
      );
    }
    glint(0, 0, 163 * math.exp(-4 * t), 1);
  }

  void comets() {
    for (int i = 0; i < brush.count(14); i++) {
      final a = 1.93 + .21 * seed(i + 673);
      final f = (seed(i) + t * (1.09 + seed(i + 26) * .68)) % 1;
      final x = (seed(i + 128) - .5) * 1660 + (f - .5) * 1490 * math.cos(a);
      final y = f * 1450 - 672;
      final length = 118 + 254 * seed(i + 201);
      final power = .3 + .7 * seed(i + 565);
      final head = Offset(x, y), tail = head - Offset.fromDirection(a, length);
      for (final width in [22.0, 4.1, 1.4]) {
        final hue = width > 10
            ? brush.base
            : width > 2
            ? brush.light
            : Colors.white;
        canvas.drawLine(
          tail,
          head,
          Paint()
            ..strokeWidth = width
            ..blendMode = BlendMode.plus
            ..shader = ui.Gradient.linear(tail, head, [
              brush.tone(hue, 0),
              brush.tone(hue, power * (width > 10 ? .068 : .88)),
            ]),
        );
      }
      for (int j = 0; j < 92; j++) {
        final s = seed(i * 100 + j);
        final drift = (seed(1581 + i * 100 + j) - .5) * s * 41;
        _xy[j * 2] = x - s * length * math.cos(a) + drift;
        _xy[j * 2 + 1] = y - s * length * math.sin(a) + drift * .42;
      }
      batch(92, false, brush.light, power * .78, 1.26);
      glint(x, y, 19 * power, power);
    }
  }
}
