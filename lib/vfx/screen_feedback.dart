part of 'procedural_skill_vfx.dart';

/// Filter only the scene already painted beneath this stage. The command
/// deck, status and combat text are siblings painted after this layer.
extension BattleFeedback on SkillDrawing {
  bool get hasFeedback =>
      _plan?.tracks.any(
        (e) => e.kind is _Cue || e.kind is _Mark || e.motion.path != null,
      ) ??
      false;
  Widget previewScene(Animation<double> clock, Size size) {
    final start = Offset(size.width * (self ? .5 : .19), size.height * .53);
    return _previewStage(
      this,
      clock,
      size,
      start,
      self ? start : Offset(size.width * .69, size.height * .53),
    );
  }

  Widget feedbackFrame(
    Widget stage,
    double seconds,
    Size size,
    Offset caster,
    Offset target, {
    bool reverse = false,
    bool landed = true,
    Size? viewport,
  }) {
    final plan = _plan;
    if (plan == null || !hasFeedback || !landed || size.isEmpty) return stage;
    final now = plan.shots?.sceneTime(seconds) ?? seconds;
    final overlays = <Widget>[];
    final margin = Offset(
      math.max(0.0, (viewport ?? size).width - size.width),
      math.max(0.0, (viewport ?? size).height - size.height),
    );
    final extent = Size(
      size.width + 2 * margin.dx,
      size.height + 2 * margin.dy,
    );
    final span = math.min(size.height, size.width * 1.05);
    final unit =
        span /
        720 *
        (1 +
            plan.zoom *
                math.min(1.0, seconds / (plan.duration * plan.impact)) *
                plan._fade(now));
    final dt = now - plan.duration * plan.impact;
    final jitter = dt < 0
        ? Offset.zero
        : Offset(math.sin(now * 147), math.cos(now * 193)) *
              (math.exp(-dt * 8) * plan.shake * span * .016);
    final sign = reverse ? -1.0 : 1.0;
    int filterCount = 0;
    final active = plan.tracks.where(
      (row) =>
          row.kind is _Cue &&
          row.kind.index >= _Cue.split.index &&
          now > row.start &&
          now < row.start + row.duration,
    );
    int remaining = active.length;
    for (final row in active) {
      remaining--;
      final kind = row.kind;
      if (kind is! _Cue || kind.index < _Cue.split.index) continue;
      final u = row.motion.phase((now - row.start) / row.duration);
      if (u <= 0 || u >= 1) continue;
      final home = switch (row.anchor) {
        'pair' => Offset.lerp(caster, target, .5)!,
        'caster' => caster,
        _ => target,
      };
      final anchor = row.motion.position(
        u,
        caster,
        target,
        home,
        unit,
        reverse,
      );
      final offset = row.offset + row.motion.delta * u;
      final p =
          anchor + margin + jitter + Offset(offset.dx * sign, offset.dy) * unit;
      final angle = (row.radians + row.motion.spin * u) * sign;
      final strength =
          (row.gain *
                  plan._fade(now) *
                  math.min(1.0, math.min(9 * u, (1 - u) * 4)))
              .clamp(0.0, 1.0);
      final cue = _ScreenCue(
        kind,
        extent,
        p,
        angle,
        unit * ui.lerpDouble(row.scale, row.motion.endScale ?? row.scale, u)!,
        u,
        strength,
        _EffectBrush.rgb(row.motion.tint ?? plan.primary),
      );
      // Keep backdrop reads bounded even on a malformed or crowded timeline.
      if (filterCount < 6) {
        final filters = cue.filters(math.max(1, 6 - filterCount - remaining));
        filterCount += filters.length;
        overlays.addAll(filters);
      }
      overlays.add(CustomPaint(painter: cue));
    }
    if (overlays.isEmpty) return stage;
    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.expand,
      children: [
        stage,
        Positioned(
          left: -margin.dx,
          right: -margin.dx,
          top: -margin.dy,
          bottom: -margin.dy,
          child: IgnorePointer(
            child: Stack(fit: StackFit.expand, children: overlays),
          ),
        ),
      ],
    );
  }
}

class _Region extends CustomClipper<Path> {
  const _Region(this.path);
  final Path path;
  @override
  Path getClip(Size size) => path;
  @override
  bool shouldReclip(_Region old) => true;
}

class _ScreenCue extends CustomPainter {
  _ScreenCue(
    this.kind,
    this.size,
    this.p,
    this.angle,
    this.unit,
    this.t,
    this.power,
    this.color,
  );
  final _Cue kind;
  final Size size;
  final Offset p;
  final double angle, unit, t, power;
  final Color color;
  static const tau = math.pi * 2;
  double get span => size.longestSide * 2;
  double get out => 1 - math.pow(1 - t, 3).toDouble();
  double seed(int i) => _StellarDust.seed(i);
  Offset ray(double a, double r) => Offset.fromDirection(angle + a, r);
  Rect get bounds => Offset.zero & size;
  Path disc(double radius) =>
      Path()..addOval(Rect.fromCircle(center: p, radius: radius * unit));
  Path band(double from, double to) => Path()
    ..addPolygon([
      for (final (x, y) in [
        (-span, from),
        (span, from),
        (span, to),
        (-span, to),
      ])
        p + ray(0, x) + ray(math.pi / 2, y),
    ], true);
  Path wedge(double a, double sweep) => Path()
    ..addPolygon([
      p,
      for (int i = 0; i <= 5; i++) p + ray(a + sweep * i / 5, span),
    ], true);
  Path annulus(double a, double b) => Path()
    ..fillType = PathFillType.evenOdd
    ..addPath(disc(a), Offset.zero)
    ..addPath(disc(b), Offset.zero);
  List<Widget> filters(int limit) {
    final layers = <Widget>[];
    void add(ui.ImageFilter filter, {Path? mask, double alpha = 1}) {
      if (layers.length >= limit || alpha <= 0) return;
      if (alpha < 1) {
        final red = kind == _Cue.chroma && layers.isEmpty;
        final blue = kind == _Cue.chroma && layers.isNotEmpty;
        filter = ui.ImageFilter.compose(
          outer: ui.ColorFilter.matrix(<double>[
            red
                ? 1.8
                : blue
                ? 0
                : 1,
            0,
            0,
            0,
            0,
            0,
            red ? .3 : 1,
            0,
            0,
            0,
            0,
            0,
            blue
                ? 1.8
                : red
                ? 0
                : 1,
            0,
            0,
            0,
            0,
            0,
            alpha,
            0,
          ]),
          inner: filter,
        );
      }
      final child = BackdropFilter(
        filter: filter,
        child: const SizedBox.expand(),
      );
      layers.add(
        mask == null
            ? ClipRect(child: child)
            : ClipPath(clipper: _Region(mask), child: child),
      );
    }

    void shift(
      Offset delta, {
      Path? mask,
      double zoom = 1,
      double rotation = 0,
      double alpha = 1,
    }) {
      final matrix = Matrix4.identity()
        ..translateByDouble(p.dx + delta.dx, p.dy + delta.dy, 0, 1)
        ..rotateZ(rotation)
        ..scaleByDouble(zoom, zoom, 1, 1)
        ..translateByDouble(-p.dx, -p.dy, 0, 1);
      add(
        ui.ImageFilter.matrix(matrix.storage, filterQuality: FilterQuality.low),
        mask: mask,
        alpha: alpha,
      );
    }

    final push = unit * power;
    final axis = ray(0, push);
    switch (kind) {
      case _Cue.iceLens:
        add(
          ui.ImageFilter.blur(sigmaX: 4 * push, sigmaY: 4 * push),
          mask: annulus(92 * out, 384 * out),
        );
        shift(-axis * 11, mask: disc(153 * out), zoom: 1 + .09 * power);
      case _Cue.split:
        shift(axis * 29, mask: band(0, span));
        shift(-axis * 22, mask: band(-span, 0));
      case _Cue.splitCross:
      case _Cue.prismSplit:
      case _Cue.paneSlip:
        final n = kind == _Cue.splitCross
            ? 4
            : kind == _Cue.prismSplit
            ? 3
            : 6;
        for (int i = 0; i < n; i++) {
          final a = tau * i / n;
          shift(
            ray(
              a + math.pi / n,
              (kind == _Cue.paneSlip ? 32 * seed(i) : 16) * push,
            ),
            mask: wedge(a, tau / n),
            rotation: kind == _Cue.paneSlip
                ? (seed(i + 15) - .5) * .14 * power
                : 0,
          );
        }
      case _Cue.stripSplit:
      case _Cue.scanSlip:
      case _Cue.heatHaze:
        for (int i = 0; i < 5; i++) {
          final y = switch (kind) {
            _Cue.heatHaze => (i - 2) * 63.0,
            _Cue.scanSlip => (i * 59 - 310 + 441 * t),
            _ => i * 102 - 270.0,
          };
          final h = kind == _Cue.heatHaze
              ? 63
              : kind == _Cue.scanSlip
              ? 18
              : 98;
          final d = kind == _Cue.heatHaze
              ? 6 * math.sin(i + t * 13)
              : (i.isEven ? 1 : -1) * (16 + seed(i) * 36);
          shift(axis * d, mask: band(y * unit, (y + h) * unit));
        }
      case _Cue.glass:
      case _Cue.spider:
      case _Cue.chip:
      case _Cue.windshield:
        final r = kind == _Cue.chip
            ? 112.0
            : kind == _Cue.windshield
            ? 184.0
            : 347.0;
        shift(axis * 7, mask: disc(r * out), zoom: 1 + .033 * power);
        if (kind == _Cue.glass) {
          for (int j = 0; j < 3; j++) {
            shift(
              ray(j * 2.1, 14 * push),
              mask: wedge(j * 2.1, .39),
              rotation: power * .018,
            );
          }
        }
      case _Cue.bulge:
      case _Cue.dent:
      case _Cue.tiltLens:
        for (int i = 0; i < 3; i++) {
          final tilt = kind == _Cue.tiltLens;
          shift(
            Offset.zero,
            mask: disc(225 - i * 57.0),
            zoom: tilt ? 1 : 1 + (kind == _Cue.dent ? -.063 : .069) * power,
            rotation: tilt ? .055 * power : 0,
          );
        }
      case _Cue.rippleLens:
      case _Cue.shockLens:
      case _Cue.airLens:
      case _Cue.tunnel:
        final n = kind == _Cue.shockLens
            ? 1
            : kind == _Cue.airLens
            ? 2
            : 4;
        for (int i = 0; i < n; i++) {
          final r = kind == _Cue.tunnel
              ? 118 + i * 119.0
              : 66 + 434 * ((out + i / n) % 1);
          final w = kind == _Cue.airLens
              ? 24.0
              : kind == _Cue.tunnel
              ? 117.0
              : 48.0;
          shift(
            Offset.zero,
            mask: annulus(r, r + w),
            zoom:
                1 +
                power *
                    (kind == _Cue.tunnel
                        ? .025 * (i + 1)
                        : (i.isEven ? .049 : -.038)),
          );
        }
      case _Cue.splitFocus:
      case _Cue.softFocus:
      case _Cue.edgeBlur:
      case _Cue.radialBlur:
      case _Cue.horizontalBlur:
      case _Cue.verticalBlur:
        final blur = math.min(9.0, 8 * push);
        if (kind == _Cue.radialBlur) {
          for (int i = 0; i < 3; i++) {
            add(
              ui.ImageFilter.blur(
                sigmaX: blur * (i + 1) / 3,
                sigmaY: blur * (i + 1) / 3,
              ),
              mask: annulus(94 + i * 146, 240 + i * 146),
            );
          }
        } else {
          add(
            ui.ImageFilter.blur(
              sigmaX: kind == _Cue.verticalBlur ? 0 : blur,
              sigmaY: kind == _Cue.horizontalBlur ? 0 : blur,
            ),
            mask: kind == _Cue.splitFocus
                ? band(0, span)
                : kind == _Cue.edgeBlur
                ? annulus(196, span / unit)
                : null,
          );
        }
      case _Cue.snapZoom:
      case _Cue.snapBack:
      case _Cue.roll:
        shift(
          Offset.zero,
          zoom:
              1 +
              power *
                  (kind == _Cue.snapZoom
                      ? .18
                      : kind == _Cue.roll
                      ? .09
                      : .16 * (1 - t)),
          rotation: kind == _Cue.roll ? .056 * power : 0,
        );
      case _Cue.chroma:
      case _Cue.ghost:
        shift(axis * (kind == _Cue.chroma ? 8 : 41), alpha: .39 * power);
        if (kind == _Cue.chroma) shift(-axis * 9, alpha: .31 * power);
      case _Cue.monochrome:
      case _Cue.negative:
      case _Cue.silhouette:
      case _Cue.bleach:
      case _Cue.sepia:
      case _Cue.coldGrade:
      case _Cue.warmGrade:
      case _Cue.noir:
      case _Cue.exposure:
      case _Cue.underexpose:
        final (sat, contrast, bias, r, g, b) = switch (kind) {
          _Cue.negative => (1.0, -1.0, 255.0, 1.0, 1.0, 1.0),
          _Cue.silhouette => (0.0, 6.0, -570.0, 1.0, 1.0, 1.0),
          _Cue.bleach => (.23, 1.27, 19.0, 1.0, 1.0, 1.0),
          _Cue.sepia => (.14, 1.0, 7.0, 1.25, 1.02, .74),
          _Cue.coldGrade => (.84, 1.1, -3.0, .72, .96, 1.27),
          _Cue.warmGrade => (1.09, 1.0, 4.0, 1.23, .97, .73),
          _Cue.noir => (0.0, 1.85, -69.0, .97, 1.0, 1.07),
          _Cue.exposure => (.87, 1.46, 36.0, 1.0, 1.0, 1.0),
          _Cue.underexpose => (.9, .61, -9.0, 1.0, 1.0, 1.0),
          _ => (0.0, 1.0, 0.0, 1.0, 1.0, 1.0),
        };
        final gains = [r, g, b];
        const luma = [.2126, .7152, .0722];
        final values = <double>[];
        for (int i = 0; i < 3; i++) {
          for (int j = 0; j < 3; j++) {
            final d = i == j ? 1.0 : 0.0;
            values.add(
              d * (1 - power) +
                  power * gains[i] * contrast * (sat * d + (1 - sat) * luma[j]),
            );
          }
          values.addAll([0, bias * power]);
        }
        values.addAll([0, 0, 0, 1, 0]);
        add(ui.ColorFilter.matrix(values));
      default:
        break;
    }
    return layers;
  }

  @override
  void paint(Canvas c, Size size) {
    Color tone(Color k, double a) =>
        k.withValues(alpha: (power * a).clamp(0.0, 1.0));
    Paint ink(Color k, double a) => Paint()..color = tone(k, a);
    void line(Offset a, Offset b, double w, Color k, double opacity) {
      c.drawLine(a, b, ink(k, opacity)..strokeWidth = math.max(.46, w * unit));
    }

    const white = Colors.white, black = Colors.black;
    switch (kind) {
      case _Cue.iceLens:
        final radius = 363 * unit * out;
        c.drawCircle(
          p,
          radius,
          Paint()
            ..shader = ui.Gradient.radial(
              p,
              radius,
              [
                tone(color, 0),
                tone(const Color(0xff92e7ff), .23),
                tone(color, 0),
              ],
              const [0, .78, 1],
            ),
        );
        for (int i = 0; i < 12; i++) {
          final a = i * tau / 12;
          final tip = ray(a, radius * (.59 + .4 * seed(i)));
          line(p, p + tip, 1.97, white, .94);
          for (int j = 1; j < 7; j++) {
            final start = p + tip * (j / 7);
            for (int s in [-1, 1]) {
              final end =
                  start +
                  ray(
                    a + s * math.pi / 3,
                    radius * (.05 + .11 * seed(i * 11 + j)),
                  );
              line(start, end, 1.35, white, .72);
              line(end, end + tip * .073, 1, color, .61);
            }
          }
        }
      case _Cue.glass:
      case _Cue.spider:
      case _Cue.chip:
      case _Cue.windshield:
      case _Cue.paneSlip:
        final web = kind == _Cue.spider || kind == _Cue.windshield;
        final count = web
            ? 19
            : kind == _Cue.chip
            ? 7
            : 12;
        final r =
            (kind == _Cue.chip
                ? 133
                : kind == _Cue.windshield
                ? 233
                : web
                ? 499
                : 741) *
            unit *
            out;
        Offset knot(int i, int j) {
          if (j == 0) return p;
          i = i % count;
          final a =
              tau * (i + .39 * seed(i + 157) + .21 * seed(j * 49 + i)) / count;
          final distance = j == 6 ? 1.0 : (j - .51 + .8 * seed(i * 37 + j)) / 6;
          return p +
              ray(a, r * distance * distance * (.66 + .45 * seed(i + 405)));
        }
        for (int i = 0; i < count; i++) {
          for (int j = 1; j <= 6; j++) {
            final a = knot(i, j - 1), b = knot(i, j), d = knot(i + 1, j);
            final k = i * 73 + j;
            line(a, b, 3.7, black, .54);
            line(a, b, 1.61, white, .93 - j * .072);
            if ((web || seed(k) > .52) && j < 6) {
              final bend =
                  Offset.lerp(b, d, .5)! +
                  ray(i * tau / count, -r * .022 * seed(k + 22));
              line(b, bend, .91, color, .67);
              line(bend, d, 1.14, white, .58);
              if (seed(k + 39) > .64) {
                final shape = Path()..addPolygon([a, b, bend, d], true);
                c.drawPath(
                  shape,
                  ink(i.isEven ? white : black, .06 + .1 * seed(k + 91)),
                );
              }
            }
            if (j > 2 && seed(k + 81) > .39) {
              final point = Offset.lerp(a, b, .41)!;
              final tip = point + ray(i * tau / count + .61, r * .089);
              line(point, tip, 1, white, .62);
              line(tip, tip + ray(i * tau / count, r * .069), .71, color, .48);
            }
          }
        }
        if (kind == _Cue.windshield) {
          c.drawCircle(p, 12 * unit, ink(black, .94));
          c.drawCircle(
            p,
            15 * unit,
            ink(white, .82)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.3,
          );
        }
      case _Cue.split:
      case _Cue.splitCross:
      case _Cue.stripSplit:
      case _Cue.prismSplit:
        final n = kind == _Cue.split
            ? 1
            : kind == _Cue.splitCross
            ? 2
            : kind == _Cue.stripSplit
            ? 5
            : 3;
        for (int i = 0; i < n; i++) {
          final strip = kind == _Cue.stripSplit;
          final center = strip
              ? p + ray(math.pi / 2, (102 * i - 270) * unit)
              : p;
          final delta = ray(strip ? 0 : i * math.pi / n, span);
          line(center - delta, center + delta, 6 * power, black, .89);
          line(center - delta, center + delta, 2.6, white, 1);
          final highlight = center + delta * (.22 * (t - .45));
          final half = delta * (144 * unit / span);
          c.drawLine(
            highlight - half,
            highlight + half,
            Paint()
              ..strokeWidth = 3.8 * unit
              ..shader = ui.Gradient.linear(
                highlight - half,
                highlight + half,
                [tone(color, 0), tone(white, 1), tone(color, 0)],
                const [0, .5, 1],
              ),
          );
        }
      case _Cue.shutter:
      case _Cue.letterbox:
        final h = size.height * power * (kind == _Cue.shutter ? .49 : .116);
        for (final y in [0.0, size.height - h]) {
          c.drawRect(
            Rect.fromLTWH(0, y, size.width, h),
            Paint()..color = black,
          );
        }
      case _Cue.irisClose:
      case _Cue.vignette:
        final iris = kind == _Cue.irisClose;
        final radius = iris
            ? math.max(1.0, span * (1 - .94 * power))
            : size.shortestSide * .93;
        c.drawRect(
          bounds,
          Paint()
            ..shader = ui.Gradient.radial(
              p,
              radius,
              [tone(black, 0), tone(black, iris ? 1 : .83)],
              [iris ? .985 : .14, 1],
            ),
        );
      case _Cue.speedLines:
      case _Cue.edgeRush:
        for (int i = 0; i < 94; i++) {
          final a = seed(i + 71) * tau;
          final dist = (231 + seed(i + 28) * 442) * unit;
          final v = ray(a, dist);
          final point = p + v * (1 + .63 * ((t + seed(i)) % 1));
          final tail = kind == _Cue.speedLines
              ? point + v * .73
              : point - ray(0, 338 * unit);
          line(
            point,
            tail,
            .62 + seed(i + 95) * 3,
            white,
            .11 + .36 * seed(i + 112),
          );
        }
      case _Cue.whiteout:
      case _Cue.blackout:
        c.drawRect(bounds, ink(kind == _Cue.whiteout ? white : black, .94));
      case _Cue.lightLeak:
        c.drawRect(
          bounds,
          Paint()
            ..shader = ui.Gradient.radial(
              Offset(size.width * t, 0),
              size.width * .67,
              [
                tone(const Color(0xffffd699), .71),
                tone(const Color(0xfff26035), 0),
              ],
            ),
        );
      case _Cue.filmGrain:
        final points = Float32List(7200);
        for (int i = 0; i < points.length; i++) {
          points[i] =
              seed(i + (t * 31).floor() * 997) *
              (i.isEven ? size.width : size.height);
        }
        c.drawRawPoints(
          ui.PointMode.points,
          points,
          ink(white, .22)..strokeWidth = 1.3,
        );
      case _Cue.chroma:
        c.drawRect(
          bounds,
          Paint()
            ..shader = ui.Gradient.linear(
              bounds.centerLeft,
              bounds.centerRight,
              [
                tone(const Color(0xffff1548), .21),
                tone(black, 0),
                tone(const Color(0xff12efff), .21),
              ],
              const [0, .5, 1],
            ),
        );
      default:
        break;
    }
  }

  @override
  bool shouldRepaint(_ScreenCue old) => true;
}
