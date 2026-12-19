part of 'procedural_skill_vfx.dart';

/// Presentation only. Coordinates are fractions of the initial actor gap and
/// stage height. Never feeds back into turn order, hit detection or health.
class BattleShots {
  BattleShots._(this._keys, this.hit, this.cinema, this.beats);
  final List<double> beats;
  final BattleCinema? cinema;
  final List<List<dynamic>> _keys;
  final double hit;

  static BattleShots? parse(
    Object? rows,
    double end,
    double hit, {
    Object? cinema,
    List<double> beats = const [],
  }) {
    if (rows is! List || rows.length < 3 || rows.length > 14) return null;
    final keys = <List<dynamic>>[];
    double last = -1;
    for (final row in rows) {
      if (row is! List ||
          row.length != 10 ||
          !const {'wide', 'caster', 'target', 'pair'}.contains(row[1]) ||
          (!const {'smooth', 'dash', 'cut', 'orbit', 'leap'}.contains(row[9]) &&
              !battleMoveNames.contains(row[9]))) {
        return null;
      }
      const limits = <int, (double, double)>{
        0: (0, 5),
        2: (1, 2.4),
        3: (-.12, 1.28),
        4: (-.05, .32),
        5: (-25, 25),
        6: (0, 1),
        7: (-.18, .18),
        8: (0, .22),
      };
      for (final entry in limits.entries) {
        final n = row[entry.key];
        if (n is! num ||
            !n.isFinite ||
            n < entry.value.$1 ||
            n > entry.value.$2) {
          return null;
        }
      }
      final t = (row.first as num).toDouble();
      if (t <= last || t > end) return null;
      last = t;
      if (t > 0 && t < end) keys.add(List<dynamic>.unmodifiable(row));
    }
    if (keys.isEmpty || keys.length > 12) return null;
    List<dynamic> wide(double t) => [t, 'wide', 1, 0, 0, 0, 1, 0, 0, 'smooth'];
    return BattleShots._(
      [wide(0), ...keys, wide(end)],
      hit,
      BattleCinema.parse(cinema, hit, end),
      List.unmodifiable(beats),
    );
  }

  double sceneTime(double t) => cinema?.sceneTime(t) ?? t;

  BattlePose sample(
    double seconds, {
    required Size size,
    required Offset caster,
    required Offset target,
    required bool landed,
    required bool self,
    required double casterHeight,
    required double targetHeight,
  }) {
    seconds = sceneTime(seconds);
    if (seconds <= 0 || seconds >= _keys.last[0]) return BattlePose.rest;
    final index = _keys.indexWhere((k) => k[0] > seconds);
    final a = _keys[index - 1], b = _keys[index];
    final linear = ((seconds - a[0]) / (b[0] - a[0]));
    final x = linear.toDouble();
    final smooth = x * x * (3 - 2 * x);
    final arc = math.sin(math.pi * x);
    final lateDash = math.pow(x, 4).toDouble();
    final fast = 1 - math.pow(1 - x, 4).toDouble();
    final f = switch (b[9]) {
      'stepIn' => x * .4 + smooth * .6,
      'lunge' => lateDash,
      'rush' => x * x,
      'blink' => x < .52 ? 0.0 : 1.0,
      'passThrough' => math.min(1.0, x * 1.6),
      'backstep' => fast,
      'feint' => smooth + .21 * math.sin(x * math.pi * 2),
      'vault' => x,
      'dive' => x * x * x,
      'rise' => math.sqrt(x),
      'land' => x * x * .8 + .2 * x,
      'draw' => smooth * smooth,
      'recover' => 1 - math.pow(1 - x, 2).toDouble(),
      'cut' => 0.0,
      'dash' => 1 - math.pow(1 - linear, 3).toDouble(),
      _ => linear * linear * (3 - 2 * linear),
    };
    double value(int k) => ui.lerpDouble(a[k], b[k], f)!;
    final gap = target.dx - caster.dx;
    final motion = switch (b[9]) {
      // Extra approach, lift, tilt and visibility. Offsets vanish at the keys.
      'stepIn' => (.012, .023, 3.0, 1.0),
      'lunge' => (-.046, .008, 13.0, 1.0),
      'rush' => (.04, .025, 9.0, 1.0),
      'blink' => (0.0, 0.0, 0.0, 1 - arc * arc),
      'passThrough' => (.11, .03, 8.0, 1 - .49 * arc),
      'backstep' => (-.05, .04, -9.0, 1.0),
      'sidestep' => (-.105, .024, -11.0, 1 - .37 * arc),
      'duck' => (.023, -.049, 15.0, 1.0),
      'feint' => (.068, .016, 8 * math.cos(x * math.pi), 1.0),
      'brace' => (-.024, -.031, 6.0, 1.0),
      'vault' => (.058, .26, 14.0, 1.0),
      'dive' => (-.03, .144, 18.0, 1.0),
      'rise' => (.045, .213, -8.0, 1.0),
      'hover' => (.0, .094, -3.0, 1.0),
      'land' => (0.0, .095 - .18 * x, 7.0, 1.0),
      'draw' => (-.076, -.017, -14.0, 1.0),
      'sweep' => (.034, .011, 19 * math.sin(x * math.pi * 2), 1.0),
      'recoil' => (-.066, .012, -12.0, 1.0),
      'recover' => (0.0, .019, -6.0, 1.0),
      'vanish' => (0.0, .072, 0.0, math.max(0.0, 1 - 1.5 * arc)),
      _ => (0.0, 0.0, 0.0, 1.0),
    };
    final reach = self ? 0.0 : (value(3) + arc * motion.$1).clamp(-.12, 1.28);
    // A leap is a parabolic offset between keyframes. Endpoints stay exact.
    final lift = b[9] == 'leap' ? .17 * 4 * f * (1 - f) : 0.0;
    final displacement = Offset(
      gap * reach,
      -size.height * (value(4) + lift + arc * motion.$2).clamp(-.05, .32),
    );
    final reaction = landed && !self
        ? ((seconds - hit) / .06).clamp(0.0, 1.0)
        : 0.0;
    var recoil = Offset(gap * value(7), -size.height * value(8)) * reaction;
    // Additional visual contacts never advance the battle clock or deal damage.
    if (landed && !self) {
      for (final beat in beats) {
        final v = (seconds - beat) / math.min(.15, _keys.last[0] - beat);
        if (v > 0 && v < 1) {
          recoil +=
              Offset(gap * .052, -size.height * .016) *
              (math.sin(v * math.pi) * (1 - v));
        }
      }
    }
    final from = caster + displacement;
    final to = self ? from : target + recoil;
    final center = size.center(Offset.zero);
    Offset focus(String name) => switch (name) {
      'caster' => from - Offset(0, casterHeight * .23),
      'target' => to - Offset(0, (self ? casterHeight : targetHeight) * .23),
      'pair' => Offset.lerp(from, to, .5)!,
      _ => center,
    };
    // A shallow elliptical camera move in the stage plane. Both arc and
    // extra push-in vanish at the keys, including a mirrored enemy cast.
    final sweep = b[9] == 'orbit' ? math.sin(math.pi * f) : 0.0;
    final z = math.min(2.4, value(2) + .18 * sweep);
    final aim =
        Offset.lerp(focus(a[1]), focus(b[1]), f)! +
        Offset(gap * .13 * math.cos(math.pi * f), -size.height * .068) * sweep;
    // Keep the cropped stage within the real battle area.
    final delta = center - aim;
    final mx = size.width * (z - 1) * .5, my = size.height * (z - 1) * .5;
    return BattlePose(
      displacement,
      recoil,
      z,
      Offset((delta.dx * z).clamp(-mx, mx), (delta.dy * z).clamp(-my, my)),
      (value(5) + arc * motion.$3).clamp(-25.0, 25.0) *
          math.pi /
          180 *
          gap.sign,
      value(6) * motion.$4,
      reach > 1.03,
    );
  }
}

class BattlePose {
  const BattlePose(
    this.move,
    this.recoil,
    this.zoom,
    this.pan,
    this.tilt,
    this.opacity,
    this.behind,
  );
  static const rest = BattlePose(
    Offset.zero,
    Offset.zero,
    1,
    Offset.zero,
    0,
    1,
    false,
  );
  final Offset move, recoil, pan;
  final double zoom, tilt, opacity;
  final bool behind;

  Widget actor(Widget child) => Opacity(
    opacity: opacity,
    child: Transform.rotate(
      angle: tilt,
      alignment: Alignment.bottomCenter,
      child: Transform.flip(flipX: behind, child: child),
    ),
  );
  Widget frame(Widget stage) => Transform.translate(
    offset: pan,
    child: Transform.scale(
      key: const ValueKey('battle-shot-camera'),
      scale: zoom,
      child: stage,
    ),
  );
}

// Cinema cues share the timeline with tracks and blocking. The turn clock
// remains linear, including the exact instant at which damage is applied.
class BattleCinema {
  BattleCinema._(this._values, this.hit, this.end);
  final List<double> _values;
  final double hit, end;
  bool get strongImpact => _values[2] >= .6 || _values[3] >= .7;

  static BattleCinema? parse(Object? data, double hit, double end) {
    if (data is! List || data.length != 6) return null;
    final values = <double>[];
    for (final v in data) {
      final degrees = values.length == 5;
      if (v is! num ||
          !v.isFinite ||
          v < (degrees ? -180 : 0) ||
          v > (degrees ? 180 : 1)) {
        return null;
      }
      values.add(v.toDouble());
    }
    return BattleCinema._(values, hit, end);
  }

  double sceneTime(double t) {
    final d = t - hit;
    final w = math.min(.72, d < 0 ? hit : end - hit);
    if (w <= 0 || d.abs() >= w) return t;
    final u = d.abs() / w;
    return t - _values[0] * w * u * (1 - u) * (1 - u);
  }

  Widget trails(
    Widget child,
    BattlePose pose,
    BattlePose Function(double) sample,
    double time,
    double width,
  ) {
    if (_values[1] == 0 || time <= 0 || time > hit + .18) {
      return pose.actor(child);
    }
    final copies = <Widget>[];
    for (int i = 3; i >= 1; i--) {
      final past = sample(time - i * .046);
      final offset = past.move - pose.move;
      final opacity =
          (offset.distance / math.max(1.0, width * .07)).clamp(0.0, 1.0) *
          _values[1] *
          (.55 - .108 * i);
      if (opacity < .01) continue;
      copies.add(
        Transform.translate(
          offset: offset,
          child: Opacity(opacity: opacity, child: past.actor(child)),
        ),
      );
    }
    if (copies.isEmpty) return pose.actor(child);
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [...copies, pose.actor(child)],
    );
  }

  Widget impact(
    Widget stage,
    double seconds,
    Size size,
    Offset target,
    bool reverse,
    Color accent,
  ) {
    final age = sceneTime(seconds) - hit;
    if (age < 0 || age >= 1.12) return stage;
    final angle = _values[5] * math.pi / 180;
    final axis = Offset(math.cos(angle) * (reverse ? -1 : 1), math.sin(angle));
    final pulse = math.exp(-age * 8) * _values[3];
    final shift =
        axis * (size.shortestSide * .052 * pulse * math.cos(age * 32));
    final flash = _values[2] * (1 - age / .068).clamp(0.0, 1.0);
    if (flash > .01) {
      final l = flash * 2.6;
      stage = ColorFiltered(
        colorFilter: ColorFilter.matrix([
          1 - flash + l * .3,
          l * .6,
          l * .1,
          0,
          -210 * flash,
          l * .3,
          1 - flash + l * .6,
          l * .1,
          0,
          -210 * flash,
          l * .3,
          l * .6,
          1 - flash + l * .1,
          0,
          -210 * flash,
          0,
          0,
          0,
          1,
          0,
        ]),
        child: stage,
      );
    }
    return Transform.translate(
      offset: shift,
      child: Transform.scale(
        scale: 1 + pulse * .055,
        child: CustomPaint(
          foregroundPainter: _ImpactAir(
            age,
            axis,
            target,
            accent,
            flash,
            _values[4],
          ),
          child: stage,
        ),
      ),
    );
  }
}

class _ImpactAir extends CustomPainter {
  const _ImpactAir(
    this.age,
    this.axis,
    this.origin,
    this.accent,
    this.flash,
    this.wind,
  );
  final double age, flash, wind;
  final Offset axis, origin;
  final Color accent;
  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.shortestSide / 720;
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.rotate(axis.direction);
    final pen = Paint()..strokeCap = StrokeCap.round;
    if (flash > .01) {
      final reach = size.longestSide * 2;
      for (final w in [32.0, 11.0, 3.0]) {
        pen
          ..strokeWidth = w * unit
          ..color = (w == 3 ? Colors.white : accent).withValues(
            alpha: flash * 3 / w,
          );
        canvas.drawLine(Offset(-reach, 0), Offset(reach, 0), pen);
      }
    }
    if (wind > 0) {
      for (int i = 0; i < 88; i++) {
        final q = age / (.3 + (i * 43 % 89) / 89 * .82);
        if (q >= 1) continue;
        final d = Offset(math.cos(i * 2.4), .62 * math.sin(i * 2.4));
        final p =
            d * ((1 - math.pow(1 - q, 3)) * (40 + (i * 67 % 89) * 6) * unit) +
            Offset(0, 100 * q * q * unit);
        pen
          ..strokeWidth = unit * (1 + i % 4)
          ..color = (i % 3 == 0 ? accent : Colors.white).withValues(
            alpha: wind * (1 - q),
          );
        canvas.drawLine(p, p - d * (52 * (1 - q) * unit), pen);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ImpactAir old) =>
      age != old.age ||
      origin != old.origin ||
      axis != old.axis ||
      accent != old.accent ||
      flash != old.flash ||
      wind != old.wind;
}
