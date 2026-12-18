part of 'procedural_skill_vfx.dart';

// Local space is 720 units high. Geometry uses a stable seed per particle,
// so scrubbing, reverse playback and hit-stop never cause random flicker.
class _EffectBrush {
  _EffectBrush(
    this.c,
    this.t,
    double strength,
    List<double> a,
    List<double> b,
    this.density,
  ) : base = rgb(a),
      light = rgb(b),
      opacity = strength * math.min(1.0, math.min(t * 9, (1 - t) * 5));
  static Color rgb(List<double> v) => Color.fromARGB(
    255,
    (v[0] * 255).round(),
    (v[1] * 255).round(),
    (v[2] * 255).round(),
  );
  final Canvas c;
  final Color base, light;
  final double t, opacity, density;
  static const tau = math.pi * 2, o = Offset.zero;
  double get out => 1 - (1 - t) * (1 - t) * (1 - t);
  double get wave => math.sin(math.pi * t);
  double hash(int i) => _StellarDust.seed(i);
  double phase(int i, [double speed = 1]) => (t * speed + hash(i)) % 1;
  int count(int n) => math.max(1, (n * density).round());
  Offset polar(double a, double r, [double sy = 1]) =>
      Offset(math.cos(a) * r, math.sin(a) * r * sy);
  Color tone(Color k, double a) =>
      k.withValues(alpha: (a * opacity).clamp(0.0, 1.0));
  Paint ink(Color k, double a, [double w = 0]) => Paint()
    ..color = tone(k, a)
    ..style = w == 0 ? PaintingStyle.fill : PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  void glow(Offset p, double r, Color k, [double a = .7, double sy = 1]) {
    if (r < .1) return;
    c.save();
    c.translate(p.dx, p.dy);
    c.scale(1, sy);
    c.drawCircle(
      o,
      r,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = ui.Gradient.radial(
          o,
          r,
          [tone(k, a), tone(k, a * .33), tone(k, 0)],
          const [0, .36, 1],
        ),
    );
    c.restore();
  }

  void arc(
    double r,
    double ratio,
    double begin,
    double sweep,
    Color k,
    double w, [
    double a = 1,
  ]) {
    c.drawArc(
      Rect.fromCenter(center: o, width: r * 2, height: r * ratio * 2),
      begin,
      sweep,
      false,
      ink(k, a, w),
    );
  }

  late final particles = _SpriteBatch(this);

  void draw(_Fx fx, int slot) {
    _FieldMaterial.paint(this, fx, slot);
    switch (fx) {
      case _Fx.galaxy:
      case _Fx.nebula:
      case _Fx.singularity:
      case _Fx.collapse:
      case _Fx.meteors:
      case _Fx.nova:
        _StellarDust(this).paint(fx, slot);
      case _Fx.rift:
      case _Fx.fracture:
      case _Fx.fault:
      case _Fx.tempest:
      case _Fx.bolt:
        lightning(fx);
      case _Fx.portal:
      case _Fx.whirlpool:
      case _Fx.cyclone:
      case _Fx.gravity:
      case _Fx.charge:
      case _Fx.orb:
        vortex(fx);
      case _Fx.greatsword:
      case _Fx.swordRain:
      case _Fx.swordWheel:
      case _Fx.lance:
      case _Fx.volley:
      case _Fx.arrow:
      case _Fx.glaive:
        weapon(fx);
      case _Fx.crescent:
      case _Fx.flurry:
      case _Fx.scythe:
      case _Fx.kick:
      case _Fx.claws:
      case _Fx.cut:
        slash(fx);
      case _Fx.beam:
      case _Fx.railgun:
      case _Fx.tracer:
      case _Fx.orbital:
      case _Fx.pillar:
      case _Fx.rays:
      case _Fx.edge:
      case _Fx.verdict:
      case _Fx.flare:
        shaft(fx);
      case _Fx.frost:
      case _Fx.glacier:
      case _Fx.prism:
      case _Fx.boulders:
      case _Fx.debris:
      case _Fx.eruption:
      case _Fx.casing:
        minerals(fx);
      case _Fx.blizzard:
      case _Fx.snow:
      case _Fx.rain:
      case _Fx.leaves:
      case _Fx.petals:
      case _Fx.feathers:
      case _Fx.spores:
      case _Fx.embers:
      case _Fx.heal:
      case _Fx.revival:
      case _Fx.swarm:
      case _Fx.notes:
        drifting(fx);
      case _Fx.fire:
      case _Fx.inferno:
      case _Fx.geyser:
      case _Fx.tsunami:
      case _Fx.lava:
      case _Fx.sandstorm:
      case _Fx.miasma:
      case _Fx.smoke:
      case _Fx.skyTint:
      case _Fx.aurora:
      case _Fx.clouds:
        fluid(fx);
      case _Fx.sparks:
      case _Fx.blast:
      case _Fx.dust:
      case _Fx.muzzle:
      case _Fx.combo:
      case _Fx.punch:
      case _Fx.detonate:
      case _Fx.venom:
      case _Fx.warp:
        burst(fx);
      case _Fx.vines:
      case _Fx.thorns:
      case _Fx.tendrils:
      case _Fx.blessing:
      case _Fx.specter:
      case _Fx.afterimage:
      case _Fx.chain:
      case _Fx.bind:
        strands(fx);
      case _Fx.seraph:
      case _Fx.wings:
      case _Fx.lotus:
      case _Fx.illusion:
        unfurl(fx);
      case _Fx.devour:
      case _Fx.hex:
      case _Fx.fangs:
      case _Fx.bloodMoon:
      case _Fx.corrosion:
        omen(fx);
      case _Fx.barrier:
      case _Fx.ward:
      case _Fx.domain:
      case _Fx.drones:
      case _Fx.hologram:
        field(fx);
      case _Fx.seal:
      case _Fx.ring:
      case _Fx.halo:
      case _Fx.emp:
      case _Fx.reticle:
      case _Fx.clockwork:
      case _Fx.runes:
      case _Fx.resonance:
      case _Fx.compression:
      case _Fx.howl:
        circles(fx);
    }
    particles.flush();
  }

  double scatter(int i) => hash(i) + hash(i + 127) + hash(i + 821) - 1.5;
  double pulse(double x) => 4 * x * (1 - x);
  Offset rotate(Offset p, double a) => Offset(
    p.dx * math.cos(a) - p.dy * math.sin(a),
    p.dy * math.cos(a) + p.dx * math.sin(a),
  );
  void mote(Offset p, double r, double heat, double energy) =>
      particles.emit(p, r, heat, energy);
  void vapor(Offset p, double r, double heat, double energy) =>
      particles.emit(p, r, heat, energy, sprite: 1);
  void streak(
    Offset p,
    double length,
    double angle,
    double heat,
    double energy,
  ) => particles.emit(p, length, heat, energy, sprite: 2, angle: angle);

  void glint(Offset p, double size, [double energy = 1]) {
    vapor(p, size * 2.3, .08, .35 * energy);
    mote(p, size * 1.2, .8, .86 * energy);
    mote(p, size * .48, 1, energy);
    streak(p, size * 2.2, 0, .83, energy * .72);
    streak(p, size * .99, math.pi / 2, .65, energy * .66);
  }

  // Emitters are painted sequentially. Share the sampled spine across
  // particles to avoid evaluating a complex curve twice for each mote.
  static final _spine = List<Offset>.filled(113, Offset.zero);
  void stream(
    int seed,
    int n,
    double width,
    Offset Function(double) path, {
    double power = 1,
    double speed = .52,
    double heat = .48,
    double drift = 1,
  }) {
    final amount = count(n);
    final steps = (amount ~/ 4).clamp(16, 112);
    for (int i = 0; i <= steps; i++) {
      _spine[i] = path(i / steps);
    }
    for (int i = 0; i < amount; i++) {
      final j = i + seed * 173;
      final f = phase(j, speed * (.78 + .39 * hash(j + 87)));
      final s = f * steps;
      final index = s.floor();
      final v = _spine[index + 1] - _spine[index];
      final p = _spine[index] + v * (s - index);
      final length = math.max(.0001, v.distance);
      final normal = Offset(-v.dy, v.dx) / length;
      final taper = pulse(f);
      final d = scatter(j + 32);
      final spread = width * (.18 + .82 * taper);
      final wobble = math.sin(f * 21 + seed + t * 6) * .24 * drift;
      final at = p + normal * ((d + wobble) * spread);
      final a = power * (.32 + .68 * taper);
      if (i % 7 == 0) {
        vapor(at, 21 + spread * 1.17, .06, .115 * a);
      } else if (i % 5 == 0) {
        streak(
          at,
          7 + hash(j + 8) * 17,
          math.atan2(v.dy, v.dx),
          heat + .15,
          .61 * a,
        );
      } else {
        mote(
          at,
          2.3 + hash(j + 12) * 6.8,
          heat + .48 * hash(j + 10) - d.abs() * .37,
          a * (.35 + hash(j + 33) * .62),
        );
      }
    }
  }

  void lightning(_Fx fx) {
    final sky = fx == _Fx.bolt || fx == _Fx.tempest;
    final rift = fx == _Fx.rift;
    final ground = fx == _Fx.fault;
    final arms = rift
        ? 2
        : sky
        ? (fx == _Fx.tempest ? 5 : 1)
        : 11;
    final frame = sky ? (t * 17).floor() : 0;
    for (int k = 0; k < arms; k++) {
      final seed = k * 89 + frame * 553;
      final angle = sky
          ? -math.pi / 2 + (k - (arms - 1) * .5) * .21
          : rift
          ? (k - .5) * math.pi
          : (k + hash(k) * .57) * tau / arms;
      final len = sky
          ? 744.0
          : rift
          ? 520.0
          : (325 + 240 * hash(k + 69)) * out;
      Offset ray(double f) {
        final z = f * 28;
        final cell = z.floor();
        final jitter = ui.lerpDouble(
          scatter(seed + cell),
          scatter(seed + cell + 1),
          z - cell,
        )!;
        final dx =
            math.sin(11 * f + k + t * 1.7) * 24 + jitter * (sky ? 64 : 34);
        final p =
            polar(angle, len * f) +
            polar(angle + math.pi / 2, dx * math.min(1.0, 5 * f));
        return ground ? Offset(p.dx, p.dy * .4 + 106) : p;
      }

      // Keep branched filaments connected to the displaced parent.
      stream(
        k,
        sky
            ? 1130
            : rift
            ? 1400
            : 325,
        rift ? 12 : 4,
        ray,
        power: sky ? 1.32 : 1,
        speed: sky ? -1 : .47,
        heat: .72,
      );
      for (int j = 0; j < (sky ? 11 : 4); j++) {
        final root = ray(.09 + hash(j + seed) * .72);
        final a =
            angle + (j.isOdd ? 1 : -1) * (.36 + .64 * hash(seed + j + 23));
        final l = 54 + hash(j + seed + 78) * 169;
        stream(
          seed + j,
          sky ? 119 : 52,
          2.3,
          (f) =>
              root +
              polar(a, f * l, ground ? .36 : 1) +
              polar(a + 1.57, math.sin(f * 23 + j) * 11 * f),
          power: .86,
        );
      }
    }
    if (rift) {
      for (int i = 0; i < count(760); i++) {
        final p = Offset(scatter(i + 22) * 183 * wave, scatter(i) * 392);
        streak(p, 3 + hash(i + 64) * 24, hash(i + 129) * tau, .42, .61);
      }
    }
    glint(Offset(0, ground ? 106 : 0), sky ? 102 : 63);
  }

  void vortex(_Fx fx) {
    final funnel = fx == _Fx.cyclone, water = fx == _Fx.whirlpool;
    final inward = fx == _Fx.charge || fx == _Fx.gravity;
    final orb = fx == _Fx.orb;
    final n = count(3280);
    for (int i = 0; i < n; i++) {
      final f = phase(i, inward ? .93 : .3), z = hash(i + 61);
      final angle = i * 2.39996 + t * (2.5 + z * 3) + f * (inward ? 4 : 2);
      final r = switch (fx) {
        _Fx.cyclone => 32 + f * f * 295 + scatter(i + 125) * 34,
        _Fx.charge => 452 * (1 - f * f),
        _Fx.gravity => 51 + f * f * 426,
        _Fx.orb => 166 * (1 - .59 * out) + scatter(i + 6) * 23,
        _ => 223 + scatter(i + 31) * (water ? 186 : 66),
      };
      final sy = funnel
          ? .21
          : water
          ? .26
          : fx == _Fx.gravity
          ? .54
          : 1.0;
      final p =
          polar(angle, r, sy) +
          (funnel ? Offset(41 * math.sin(f * 5 + t * 5), 272 - 633 * f) : o);
      final a = math.atan2(sy * math.cos(angle), -math.sin(angle));
      if (i % 9 == 0) {
        vapor(p, 21 + 36 * z, .14, .093);
      } else if (i % 4 == 0) {
        streak(p, 6 + z * 26, inward ? angle + .39 : a, .67, .7);
      } else {
        mote(p, 2 + z * 7, .18 + .77 * z, .4 + .51 * z);
      }
    }
    if (fx == _Fx.gravity) {
      for (int j = 0; j < 5; j++) {
        stream(
          j,
          317,
          5,
          (u) => polar(j * tau / 5 + t * 2 + u * 4, 25 + u * u * 431, .56),
        );
      }
    }
    if (inward || orb) glint(o, 73);
  }

  void weapon(_Fx fx) {
    final wheel = fx == _Fx.swordWheel,
        arrow = fx == _Fx.arrow || fx == _Fx.volley;
    final rain = fx == _Fx.swordRain,
        volley = fx == _Fx.volley,
        lance = fx == _Fx.lance;
    final n = wheel
        ? 11
        : rain
        ? 10
        : volley
        ? 14
        : fx == _Fx.glaive
        ? 3
        : 1;
    for (int k = 0; k < n; k++) {
      final u = phase(k + 328, .94), a = k * tau / n + t * 3.7;
      final tip = switch (fx) {
        _Fx.swordWheel => polar(a, 264 * wave),
        _Fx.swordRain => Offset(
          (hash(k + 37) - .5) * 820 + 125 * (.5 - u),
          1150 * u - 608,
        ),
        _Fx.volley => Offset(
          (u - .62) * 1380,
          850 * (u * u - .51) + 191 * hash(k + 3),
        ),
        _Fx.greatsword => Offset(0, -495 + 732 * out),
        _Fx.lance => Offset(486 * out - 335, 0),
        _Fx.glaive => polar(a, 187),
        _ => o,
      };
      final angle = wheel || fx == _Fx.glaive
          ? a
          : volley
          ? math.atan2(1700 * u, 1380)
          : rain
          ? 1.68
          : fx == _Fx.greatsword
          ? math.pi / 2
          : 0.0;
      final len = (wheel
          ? 191.0
          : rain
          ? 252.0
          : volley
          ? 168.0
          : arrow
          ? 315.0
          : lance
          ? 586.0
          : 525.0);
      final width = len * (lance || arrow ? .037 : .071);
      final forward = polar(angle, 1), side = polar(angle + math.pi / 2, 1);
      final total = count(3580 ~/ n);
      for (int i = 0; i < total; i++) {
        final j = i + 133 * k, f = hash(j + 92), q = phase(j + 614, .8);
        final body = f < .74;
        final half = arrow || lance
            ? (f < .25 ? width * f * 5 : width * .072)
            : width * (body ? math.min(1.0, f * 6) : .15);
        final plume = i % 6 == 0;
        final spread = plume
            ? scatter(j + 43) * width * 2 * f
            : (i.isEven ? 1 : -1) * half * (i % 3 == 0 ? hash(j + 427) : 1);
        final p =
            tip -
            forward * (len * (plume ? q * 1.45 : f)) +
            side * (spread + scatter(j + 44) * (n > 1 ? 1.8 : 4));
        if (plume) {
          streak(p, 7 + 17 * f, angle, .18, .44);
        } else if (i % 7 == 0) {
          vapor(p, 17 + half * 1.39, .03, .109);
        } else {
          mote(p, 2 + hash(j + 30) * 5, .21 + q * .73, .32 + .63 * q);
        }
      }
      streak(tip - forward * (len * .36), len * .44, angle, .42, .92);
      streak(tip - forward * (len * .48), len * .66, angle, .1, .63);
      if (!lance && !arrow) {
        for (int sign in [-1, 1]) {
          stream(
            k + sign,
            math.max(61, 360 ~/ n),
            width * .19,
            (f) =>
                tip -
                forward * (len * (.745 - .112 * f * f)) +
                side * (sign * width * 2.71 * f),
            heat: .82,
          );
        }
        glint(tip - forward * (len * .74), n > 1 ? 14 : 42);
      }
      glint(tip, n > 1 ? 11 : 43);
    }
  }

  void slash(_Fx fx) {
    final claws = fx == _Fx.claws;
    final n = claws
        ? 3
        : fx == _Fx.flurry
        ? 5
        : 1;
    for (int j = 0; j < n; j++) {
      final f = fx == _Fx.flurry ? phase(j) : t;
      final a = switch (fx) {
        _Fx.kick => 3.45 + f * 3.8,
        _Fx.scythe => -2.1 + 3 * f,
        _Fx.flurry => j * 2.4,
        _Fx.claws => .64,
        _ => -.57 + f * .91,
      };
      final r = claws ? 610.0 : 333.0;
      Offset path(double u) {
        if (fx == _Fx.cut) {
          return Offset((u - .5) * 1470, -49 * (u - .5) * (u - .5));
        }
        final p =
            polar(
              (u - .5) *
                  (claws
                      ? 1.16
                      : fx == _Fx.scythe
                      ? 4.55
                      : 2.88),
              r,
              fx == _Fx.kick ? .48 : 1,
            ) -
            Offset(r * .78, 0);
        return rotate(p, a) + Offset(claws ? j * 48 - 180.0 : 0, 0);
      }

      final w = (n == 1 ? 58 : 23) * pulse(f);
      for (int layer = 0; layer < 4; layer++) {
        Offset strand(double u) {
          final p = path(u), v = path(u + .001) - p;
          final q = Offset(-v.dy, v.dx) / math.max(.001, v.distance);
          return p +
              q *
                  (w *
                      pulse(u) *
                      (layer * .33 + .12 * math.sin(u * 11 + layer + t * 7)));
        }

        stream(
          j * 4 + layer,
          1140 ~/ n,
          layer == 0 ? 4 : 5 + w * .13,
          strand,
          heat: layer == 0 ? .9 : .5 - layer * .15,
          power: layer == 0 ? 1.3 : .68,
          speed: -1.2,
        );
      }
      glint(path(.2 + f * .62), n == 1 ? 53 : 22);
      for (int i = 0; i < count(630 ~/ n); i++) {
        final b = phase(i);
        final p =
            path(hash(i + 27)) +
            polar(a + 3.13 + scatter(i + 7) * .5, 213 * b * b);
        streak(p, 2 + 15 * b, a + .36 * hash(i), .67, (1 - b) * .87);
      }
    }
  }

  void shaft(_Fx fx) {
    if (fx == _Fx.edge) {
      // A brief traveling draw cut. The trailing edge separates into filaments.
      final front = 1260 * out - 630;
      for (int j = 0; j < 4; j++) {
        stream(
          j,
          612,
          2 + j * 1.8,
          (u) {
            final x = front - u * 1260;
            return Offset(
              x,
              .000055 * x * x + j * u * 12 * math.sin(u * 5 + t * 6 + j),
            );
          },
          heat: .82 - j * .19,
          power: 1.14 - j * .19,
        );
      }
      glint(Offset(front, .000055 * front * front), 83);
      return;
    }
    final sun = fx == _Fx.rays, cross = fx == _Fx.verdict || fx == _Fx.flare;
    final vertical = fx == _Fx.orbital || fx == _Fx.pillar;
    final gun = fx == _Fx.railgun, single = fx == _Fx.tracer;
    final n = sun
        ? 9
        : cross
        ? 2
        : 1;
    for (int j = 0; j < n; j++) {
      final axis = sun
          ? 1.95
          : vertical
          ? math.pi / 2
          : j * math.pi / 2;
      final origin = sun ? Offset((hash(j + 76) - .5) * 1390 + 88 * t, 0) : o;
      final width =
          (sun
              ? 40 + 37 * hash(j + 61)
              : vertical
              ? 110.0
              : gun
              ? 49.0
              : single
              ? 5.0
              : 19.0) *
          (.29 + .71 * wave);
      final forward = polar(axis, 1), side = polar(axis + math.pi / 2, 1);
      for (int i = 0; i < count(2240 ~/ n); i++) {
        final z = i + j * 251,
            age = phase(z, sun ? .32 : 1.32),
            q = hash(z + 37);
        final x = single
            ? -651 * (1 - age)
            : vertical
            ? age * 999 - 766
            : cross
            ? (age - .5) * 711
            : (age - .5) * 2087;
        final y = width * scatter(z + 22) * (i.isEven ? 2.1 : .4);
        final p = origin + forward * x + side * y;
        final energy = pulse(age) * (sun ? .28 : .51);
        if (i % 11 == 0) {
          vapor(p, width * .86 + 24, .15, energy * .15);
        } else if (i % 3 == 0) {
          streak(p, 8 + 55 * q, axis, .6 + .31 * q, energy);
        } else {
          mote(p, 2 + q * 5, .34 + .64 * q, energy * 1.7);
        }
      }
      if (gun || fx == _Fx.orbital) {
        for (int k = 0; k < 6; k++) {
          stream(
            k,
            137,
            2,
            (u) =>
                forward * (-622 * phase(k, .86) + 23 * math.cos(u * tau)) +
                side * (87 * math.sin(u * tau)),
          );
        }
      }
    }
    if (!sun) {
      glint(
        o,
        fx == _Fx.flare
            ? 183
            : single
            ? 29
            : 99,
      );
    }
  }

  void minerals(_Fx fx) {
    final ice = fx == _Fx.glacier || fx == _Fx.frost,
        crystal = fx == _Fx.prism,
        hot = fx == _Fx.eruption;
    final n = ice
        ? 11
        : crystal
        ? 5
        : fx == _Fx.casing
        ? 8
        : 28;
    for (int k = 0; k < n; k++) {
      final f = hash(k + 19), angle = k * tau / n + t * 2, z = phase(k, .59);
      final origin = switch (fx) {
        _Fx.glacier => Offset((k - 5) * 38.0, 184),
        _Fx.frost => Offset((k - 5) * 18.0, 87),
        _Fx.prism => polar(angle, 159, .62),
        _Fx.boulders => Offset((f - .5) * 690, 367 - 781 * z),
        _Fx.eruption => Offset(
          (f - .5) * 1110 * t,
          215 - 787 * wave * hash(k + 4),
        ),
        _Fx.casing => Offset(-363 * z, 538 * z * z - 354 * z + 87 * f),
        _ => polar(k * 2.4, 487 * f * out) + Offset(0, 295 * t * t),
      };
      final h = ice
          ? (265 + 246 * hash(k + 7)) * out
          : crystal
          ? 174.0
          : fx == _Fx.casing
          ? 23.0
          : 18 + f * (fx == _Fx.debris ? 25 : 61);
      final a = ice ? (k - 5) * (fx == _Fx.frost ? .176 : .115) - 1.57 : angle;
      final w =
          h *
          (ice
              ? .113
              : crystal
              ? .35
              : .49);
      final axis = polar(a, h), normal = polar(a + math.pi / 2, w);
      final tip = origin + axis;
      final steps = count((ice ? 5300 : 2800) ~/ n);
      for (int i = 0; i < steps; i++) {
        final j = i + k * 367;
        final u = hash(j + 73), p = phase(j + 14, .54);
        final facet = i % 5;
        final half =
            math.min(1.0, (1 - u) * 3.92) * (ice ? .65 + .35 * u : 1.0);
        final d = switch (facet) {
          0 => -1.0,
          1 => 1.0,
          2 => .21 - u * .4,
          _ => scatter(j + 32) * .84,
        };
        final pos =
            origin +
            axis * u +
            normal * (d * half) +
            Offset(scatter(j) * 4, scatter(j + 17) * 4);
        final sparkle = .43 + .51 * math.sin(u * 7 - t * 11 + k);
        if (i % 8 == 0) {
          vapor(pos, 14 + w * .33, .09, .084);
        } else {
          mote(
            pos,
            2 + hash(j + 66) * 6,
            facet == 2
                ? .94
                : facet == 0
                ? .79
                : .3 + p * .35,
            .47 + sparkle * .31,
          );
        }
      }
      if (ice || crystal) {
        glint(tip, 18 + f * 17);
        stream(
          k,
          99,
          5,
          (u) => origin + axis * u + normal * (.35 * math.sin(6 * u + k)),
          power: .76,
        );
      } else if (hot) {
        glint(origin, h * .49);
        streak(
          origin - Offset((f - .5) * 48, -44),
          81,
          math.atan2(44, (f - .5) * 48),
          .37,
          .84,
        );
      }
    }
  }

  void drifting(_Fx fx) {
    final wing = fx == _Fx.revival || fx == _Fx.swarm;
    final rising =
        fx == _Fx.notes ||
        fx == _Fx.revival ||
        fx == _Fx.heal ||
        fx == _Fx.embers ||
        fx == _Fx.spores;
    final small =
        fx == _Fx.snow ||
        fx == _Fx.rain ||
        fx == _Fx.embers ||
        fx == _Fx.spores;
    final n = count(
      small
          ? 1170
          : fx == _Fx.heal
          ? 455
          : fx == _Fx.blizzard
          ? 120
          : fx == _Fx.notes
          ? 19
          : wing
          ? 22
          : 47,
    );
    for (int k = 0; k < n; k++) {
      final depth = hash(k + 249);
      final f = phase(
        k,
        (fx == _Fx.rain
                ? 2.2
                : fx == _Fx.spores
                ? .18
                : .79) *
            (.41 + depth),
      );
      final x = hash(k + 1561) - .5;
      final p = switch (fx) {
        _Fx.rain => Offset(x * 1800 - 218 * (f - .5), 1135 * f - 571),
        _Fx.swarm => Offset(f * 1428 - 714, 516 * x + 86 * math.sin(f * 6 + k)),
        _Fx.blizzard => Offset(857 - 1705 * f, 729 * x + 346 * (f - .5)),
        _Fx.leaves => polar(k * 2.39 + t * 6, 113 + f * 299, .73),
        _Fx.heal =>
          polar(k * 2.39 + t * 2.8, 78 + 179 * depth, .26) +
              Offset(0, 281 - 586 * f),
        _ => Offset(
          x * (rising ? 752 : 1476) + 73 * math.sin(k + t * 5),
          (rising ? -1 : 1) * (f * 966 - 483),
        ),
      };
      final r = 6 + depth * 17, energy = .16 + .8 * pulse(f);
      if (fx == _Fx.rain) {
        streak(p, r * 1.43, 1.76, .55, .63 * energy);
      } else if (small || fx == _Fx.heal) {
        if (fx == _Fx.embers) {
          streak(p, r * .87, 1.47 + .41 * x, .76, energy);
        } else {
          mote(
            p,
            2 + depth * (fx == _Fx.snow ? 7 : 12),
            .4 + .56 * depth,
            energy,
          );
        }
        if (k % 29 == 0) glint(p, r * .93, energy);
      } else if (fx == _Fx.blizzard) {
        for (int j = 0; j < 6; j++) {
          final a = j * tau / 6 + k + t * 4;
          streak(p + polar(a, r * .48), r * .73, a, .84, energy);
          mote(p + polar(a, r * .8), 4, .46, .77 * energy);
        }
        streak(p + const Offset(23, -6), 49, -.22, .45, energy * .46);
      } else if (fx == _Fx.notes) {
        stream(
          k,
          68,
          3,
          (u) => p + polar(u * tau, r * .45, .59),
          power: energy,
        );
        stream(
          k,
          72,
          2,
          (u) => p + Offset(r * .39 + 15 * math.pow(u, 7), -36 * u),
          power: energy,
        );
        vapor(p, r, .65, .43);
      } else {
        final flap = .22 + .78 * math.sin(t * 33 + k).abs();
        final angle = wing ? 0.0 : t * 5 + k;
        for (int i = 0; i < (wing ? 116 : 62); i++) {
          final j = k * 153 + i;
          final u = hash(j + 213);
          final local = wing
              ? Offset(
                  (i.isOdd ? 1 : -1) * u * r * 2.2,
                  r * flap * (scatter(j + 133) * 1.47 - u * 1.21),
                )
              : Offset(
                  (u - .5) * r * (fx == _Fx.feathers ? 4.8 : 2.1),
                  r *
                      pulse(u) *
                      (scatter(j + 78) * .67 +
                          .4 * math.sin(u * 5 + k + t * 6)),
                );
          mote(
            p + rotate(local, angle),
            2 + hash(j + 19) * 5,
            .28 + u * .69,
            energy * .76,
          );
        }
        vapor(p, r * 1.61, .25, .17 * energy);
      }
    }
    if (fx == _Fx.heal) {
      for (int j = 0; j < 4; j++) {
        stream(
          j,
          361,
          9,
          (u) =>
              polar(u * 4.9 + t * 4 + j * 1.57, 142 + 56 * u, .32) +
              Offset(0, 216 - 424 * u),
          power: .73,
        );
      }
      glint(o, 61, .79);
    }
  }

  void fluid(_Fx fx) {
    final fire = fx == _Fx.fire || fx == _Fx.inferno,
        water = fx == _Fx.geyser || fx == _Fx.tsunami;
    final vaporous =
        fx == _Fx.smoke ||
        fx == _Fx.clouds ||
        fx == _Fx.miasma ||
        fx == _Fx.sandstorm;
    final broad = fx == _Fx.skyTint || fx == _Fx.aurora;
    for (int i = 0; i < count(2140); i++) {
      final f = phase(
        i,
        (fire
                ? 1.27
                : vaporous
                ? .33
                : .63) *
            (.64 + .68 * hash(i + 70)),
      );
      final x = hash(i + 67) - .5, z = hash(i + 2137), k = i % 17;
      final height = (329 + 382 * z) * out;
      final curl = math.sin(8 * f + k + t * 5) * 61;
      final p = switch (fx) {
        _Fx.tsunami =>
          Offset(422 * (out - .65), 77 + 147 * x) +
              polar(2.5 + 5.22 * f, 442 * (1 - .82 * f), .83),
        _Fx.geyser => Offset(
          x * 807 * f * f,
          241 - height * math.sin(f * 2.39),
        ),
        _Fx.lava => Offset(x * 924 * f, 233 - height * math.sin(f * 2.81)),
        _Fx.smoke => Offset(x * (183 + 319 * f) + curl, 193 - 569 * f),
        _Fx.clouds => Offset(2091 * f - 1045, -326 + 263 * x + curl * .47),
        _Fx.miasma =>
          polar(f * tau + t * 1.8, 228 + x * 283, .59) + Offset(0, curl),
        _Fx.sandstorm => Offset(2175 * f - 1091, x * 898 + curl),
        _Fx.aurora => Offset(
          x * 1764 - 127 * f,
          151 * math.sin(x * 10 + t * 4) - 379 * f,
        ),
        _Fx.skyTint => Offset(x * 1930, 561 - 1145 * f),
        _ => Offset(
          x * (fx == _Fx.fire ? 188 : 421) * (1 - .69 * f) + curl,
          (fx == _Fx.fire ? 77 : 221) - height * f,
        ),
      };
      final life = pulse(f);
      final j = p + Offset(scatter(i + 27) * 19, scatter(i + 71) * 11);
      if (vaporous || broad) {
        if (i % 8 == 0) {
          vapor(j, 33 + 128 * z, .12, .063 * life);
        } else if (fx == _Fx.sandstorm || fx == _Fx.aurora) {
          streak(
            j,
            6 + 42 * z,
            fx == _Fx.sandstorm ? .05 : 1.27,
            .56,
            life * .32,
          );
        } else {
          mote(j, 2 + 6 * z, .11 + .76 * z, life * (vaporous ? .29 : .49));
        }
      } else if (i % 5 == 0) {
        vapor(j, 17 + 38 * z, water ? .31 : .04, .128 * life);
      } else if (i % 3 == 0) {
        final a = water
            ? f * 4
            : fire
            ? 1.57 + .53 * x
            : math.atan2(-height * 2.81 * math.cos(f * 2.81), 924 * x);
        streak(j, 8 + 23 * z, a, .53 + z * .38, life * .64);
      } else {
        mote(j, 3 + 8 * z, water ? .72 + z * .27 : 1 - f, .76 * life);
      }
    }
    if (fire || water || fx == _Fx.lava) {
      for (int k = 0; k < 8; k++) {
        final x = hash(k + 3) - .5;
        stream(
          k,
          214,
          13,
          (u) {
            final y = (391 + hash(k) * 251) * u * out;
            return switch (fx) {
              _Fx.tsunami =>
                Offset(422 * (out - .65), 77 + 147 * x) +
                    polar(2.5 + 5.22 * u, 442 * (1 - .82 * u), .83),
              _Fx.geyser => Offset(
                x * 807 * u * u,
                241 - 555 * math.sin(u * 2.39) * out,
              ),
              _Fx.lava => Offset(
                x * 924 * u,
                233 - 573 * math.sin(u * 2.81) * out,
              ),
              _ => Offset(
                x * (fx == _Fx.fire ? 161 : 393) +
                    math.sin(k + u * 8 + t * 6) * 56,
                (fx == _Fx.fire ? 77 : 211) - y,
              ),
            };
          },
          power: .72,
          speed: 1.36,
        );
      }
    }
  }

  void burst(_Fx fx) {
    final flash = fx == _Fx.muzzle, melee = fx == _Fx.punch || fx == _Fx.combo;
    final n = fx == _Fx.combo ? 8 : 1;
    final hot = fx == _Fx.detonate || fx == _Fx.blast;
    for (int j = 0; j < n; j++) {
      final f = n == 1 ? t : phase(j, .91);
      final center = n == 1 ? o : polar(j * 2.41, 198 * hash(j + 6));
      final size = n == 1 ? 1.0 : .39;
      for (int i = 0; i < count(2140 ~/ n); i++) {
        final k = i + j * 377, z = hash(k + 328);
        final age = fx == _Fx.warp ? phase(i + 714) : f;
        final d = (1 - (1 - age) * (1 - age)) * (.07 + .93 * z * z);
        final angle =
            (hash(k) - .5) *
                (flash
                    ? 1.13
                    : melee
                    ? 1.38
                    : tau) +
            (melee ? math.pi : 0);
        final travel = switch (fx) {
          _Fx.warp => 86 + 974 * age * age,
          _Fx.sparks => 551 * d,
          _Fx.venom => 344 * d,
          _Fx.dust => 481 * d,
          _Fx.blast => 616 * d,
          _Fx.muzzle => (7 + z * z * 376) * (1 - .71 * f),
          _ => 443 * d,
        };
        final gravity = switch (fx) {
          _Fx.venom => 391.0,
          _Fx.sparks => 259.0,
          _Fx.detonate => -83.0,
          _ => 0.0,
        };
        final p =
            center +
            polar(angle, travel * size) +
            Offset(0, gravity * f * f * hash(k + 43));
        final power = n == 1 ? .93 : pulse(f);
        if (fx == _Fx.warp || flash || i % 4 == 0) {
          streak(
            p,
            (4 + travel * (fx == _Fx.warp ? .15 : .091)) * size,
            angle,
            z,
            .71 * power,
          );
        } else if (i % 9 == 0) {
          vapor(p, (hot ? 62 : 21) * size, .12, .16 * power);
        } else {
          mote(
            p,
            (fx == _Fx.venom ? 21 : 9) * (.23 + hash(k + 7)),
            .37 + .62 * z,
            .78 * power,
          );
        }
      }
      if (fx != _Fx.warp && fx != _Fx.dust) {
        glint(center, (flash ? 106 : 159) * size * (1 - .77 * f));
      }
    }
    if (melee) {
      stream(8, 762, 14, (u) => polar(tau * u, 83 * out, 2.08), power: .8);
    }
  }

  void strands(_Fx fx) {
    final chain = fx == _Fx.chain || fx == _Fx.bind;
    final n = chain
        ? (fx == _Fx.bind ? 3 : 1)
        : fx == _Fx.afterimage
        ? 6
        : 10;
    for (int k = 0; k < n; k++) {
      final a = k * tau / n;
      final x = hash(k + 3) - .5;
      Offset path(double f) {
        final u = f * out;
        final y = 248 - (388 + 273 * hash(k)) * u;
        return switch (fx) {
          _Fx.vines => Offset(x * 499 + 61 * math.sin(8 * u + k + t * 4), y),
          _Fx.thorns => Offset(
            (k.isOdd ? 1 : -1) * (276 - 243 * u),
            y + 72 * math.sin(u * 5 + k),
          ),
          _Fx.tendrils => polar(
            a + .51 * math.sin(t * 5 + u * 6),
            414 * (1 - u),
          ),
          _Fx.specter =>
            polar(a + t * 5 - u * .88, 189, .81) +
                Offset(32 * math.sin(u * 5 + k), -176 * u),
          _Fx.blessing => Offset(191 * math.sin(6 * u + t * 4 + a), y),
          _Fx.afterimage =>
            Offset(-396 * phase(k), 0) + polar(-1.2 + 2.4 * u, 95, 2.21),
          _ => rotate(
            Offset(1491 * (f - .5), 45 * math.sin(f * 12 + t * 5) * (1 - out)),
            k * 1.05 - .51,
          ),
        };
      }

      if (chain) {
        for (int i = 0; i < 26; i++) {
          final center = path((i + t * 1.9) % 26 / 26);
          final p = k * 1.05 - .51;
          stream(
            i + k * 30,
            158 ~/ n,
            3.2,
            (u) => center + rotate(polar(tau * u, 39, i.isEven ? .22 : .54), p),
            heat: .69,
          );
        }
      } else {
        stream(
          k,
          2730 ~/ n,
          fx == _Fx.blessing ? 7 : 15,
          path,
          power: .91,
          speed: .92,
        );
        if (fx == _Fx.thorns || fx == _Fx.vines) {
          for (int i = 1; i <= 5; i++) {
            final start = path(i / 6);
            stream(
              i + k * 7,
              39,
              5,
              (u) => start + Offset((i.isOdd ? 53 : -53) * u, -47 * u * u),
              heat: .72,
            );
          }
        }
        if (fx == _Fx.specter) glint(path(0), 45);
        if (fx == _Fx.afterimage) {
          for (int i = 0; i < 74; i++) {
            final p = path(hash(i + 116));
            streak(
              p - Offset(169 * phase(i), 0),
              23 + 61 * hash(i),
              0,
              .47,
              .46,
            );
          }
        }
      }
    }
  }

  void unfurl(_Fx fx) {
    final wing = fx == _Fx.wings || fx == _Fx.seraph;
    final layers = fx == _Fx.seraph
        ? 3
        : fx == _Fx.wings
        ? 1
        : 2;
    final n = wing ? 22 : 14;
    for (int j = 0; j < layers; j++) {
      for (int k = 0; k < n; k++) {
        final index = k + j * n;
        final z = (k % (n ~/ 2)) / (n ~/ 2);
        final len = wing
            ? (454 - 147 * z - 69 * j) * out
            : (295 - 89 * j) * out;
        final angle = wing
            ? -.59 + j * .42 + z * .62 + .11 * math.sin(t * 6.3)
            : k * tau / n + j * .23 + (fx == _Fx.illusion ? t * 3 : t * .57);
        Offset path(double f) {
          if (wing) {
            final p = rotate(
              Offset(
                f * len,
                -79 * math.sin(f * 3) +
                    58 * f * z +
                    22 * math.sin(f * 7 + t * 5) * f,
              ),
              angle,
            );
            return Offset(k >= n ~/ 2 ? -p.dx : p.dx, p.dy);
          }
          final d = math.sin(f * math.pi);
          return rotate(
            Offset(
              len * d,
              math.sin(f * tau) * len * (fx == _Fx.illusion ? .37 : .155),
            ),
            angle,
          );
        }

        stream(
          index,
          6120 ~/ (layers * n),
          wing ? 9 : 12,
          path,
          heat: .42 + .29 * z,
          power: .94,
        );
        if (wing) {
          final tip = path(1);
          for (int i = 0; i < 26; i++) {
            final f = phase(i + index * 53);
            final p =
                tip +
                Offset(
                  (k >= n ~/ 2 ? -1 : 1) * f * 93,
                  scatter(i + index) * 49 + f * 117,
                );
            mote(p, 3 + hash(i + 245) * 6, .75, (1 - f) * .95);
          }
        }
      }
    }
    glint(o, 91);
  }

  void omen(_Fx fx) {
    if (fx == _Fx.corrosion) {
      for (int i = 0; i < 31; i++) {
        final f = phase(i, .63), r = 8 + hash(i + 18) * 36;
        final center = Offset(
          scatter(i + 3) * 287 + 27 * math.sin(f * 7 + i),
          314 - f * 586,
        );
        stream(
          i,
          87,
          3,
          (u) => center + polar(u * tau, r * pulse(f)),
          power: .75,
        );
        vapor(center, r * 1.71, .22, .32 * pulse(f));
      }
    } else if (fx == _Fx.bloodMoon) {
      final center = Offset(0, 216 - 395 * out);
      c.drawCircle(center, 162, ink(const Color(0xff0a0214), .95));
      for (int i = 0; i < count(3730); i++) {
        final a = hash(i) * tau, r = 162 + math.pow(hash(i + 48), 3) * 116;
        final p = center + polar(a + t * .41, r.toDouble());
        final value = .5 + .48 * math.sin(a * 7 + t * 4 + hash(i + 27));
        mote(p, 3 + 8 * hash(i + 2), value * .66, .21 + value * .66);
        if (i % 12 == 0) vapor(p, 41, .11, .073);
      }
      for (int i = 0; i < 113; i++) {
        streak(
          center + Offset(752 * (phase(i, .42) - .5), scatter(i + 37) * 121),
          27 + hash(i + 76) * 116,
          0,
          .16,
          .27,
        );
      }
    } else if (fx == _Fx.hex) {
      for (int s in [-1, 1]) {
        stream(
          s,
          971,
          14,
          (u) => Offset((u - .5) * 621, s * 131 * wave * math.sin(u * math.pi)),
        );
      }
      for (int i = 0; i < count(2170); i++) {
        final a = i * 2.4 + t * .46;
        final r = 41 + hash(i + 52) * 71;
        final p = polar(a, r, wave);
        if (p.dx.abs() > 21 * (1 - p.dy.abs() / 173)) {
          streak(p, 8 + hash(i + 9) * 19, a, .3 + .66 * hash(i + 4), .74);
        }
      }
      vapor(o, 194, .34, .29);
    } else {
      final n = fx == _Fx.fangs ? 2 : 13;
      for (int s in [-1, 1]) {
        if (n == 2 && s == 1) continue;
        for (int i = 0; i < n; i++) {
          final x = n == 2 ? i * 215 - 107.0 : (i - 6) * 39.0;
          final y = s * (425 - 297 * out + x * x * .001);
          final h = n == 2 ? 302.0 : 111 + hash(i) * 69;
          for (int j in [-1, 1]) {
            stream(
              i * 7 + j,
              1070 ~/ n,
              6,
              (u) => Offset(
                x * (1 - u * .25) + j * (1 - u) * (n == 2 ? 74 : 21),
                y - h * s * u,
              ),
              heat: .68,
            );
          }
        }
      }
    }
  }

  void field(_Fx fx) {
    if (fx == _Fx.ward) {
      for (int s in [-1, 1]) {
        stream(
          s,
          1320,
          9,
          (u) => Offset(
            s * 207 * math.pow(math.sin(u * math.pi), .64) * (1.28 - .61 * u),
            -261 + 522 * u,
          ),
        );
      }
      for (int i = 0; i < count(1160); i++) {
        final f = phase(i);
        mote(
          Offset(hash(i + 367) * 2 - 1, 0) * 176 * math.sin(f * math.pi) +
              Offset(0, 226 - 452 * f),
          6,
          .67,
          pulse(f) * .61,
        );
      }
      glint(o, 118);
    } else if (fx == _Fx.drones) {
      for (int i = 0; i < 6; i++) {
        final a = i * tau / 6 + t * 4, p = polar(a, 318, .65);
        for (int s in [-1, 1]) {
          stream(
            i + s,
            123,
            5,
            (f) => p + rotate(Offset(88 * f - 41, 34 * s * f), a),
          );
        }
        stream(i, 271, 3, (f) => p * f, power: .62);
        glint(p, 37);
      }
    } else if (fx == _Fx.barrier) {
      for (int i = -4; i <= 4; i++) {
        for (int j = -4; j <= 4; j++) {
          final p = Offset(i * 67.5, j * 78.0 + (i.isEven ? 39 : 0));
          if (p.distance > 263) continue;
          final energy =
              .26 + .71 * math.pow(math.sin(p.distance * .019 - t * 6), 2);
          stream(
            i * 11 + j,
            65,
            2.8,
            (u) {
              final k = (u * 6).floor();
              return p +
                  Offset.lerp(
                    polar(k * tau / 6, 43),
                    polar((k + 1) * tau / 6, 43),
                    u * 6 - k,
                  )!;
            },
            power: energy,
            heat: .69,
          );
        }
      }
    } else {
      final hologram = fx == _Fx.hologram;
      for (int i = 0; i < count(3980); i++) {
        final theta = i * 2.4 + t * 3;
        final y = hologram
            ? (hash(i + 217) * 52).floor() / 26 - 1
            : 2 * hash(i + 217) - 1;
        final r = math.sqrt(math.max(0.0, 1 - y * y));
        final z = r * math.sin(theta);
        final p = Offset(r * math.cos(theta), y) * (hologram ? 273 : 330);
        final brightness = .18 + .8 * (1 - z.abs());
        if (hologram) {
          final scan = math.exp(-(p.dy - 593 * t + 295).abs() / 42);
          streak(p, 4 + 13 * hash(i + 44), 0, .68, brightness * (.47 + scan));
        } else {
          mote(p, 2.5 + 6 * hash(i + 1), .46 + .47 * hash(i + 124), brightness);
        }
      }
    }
  }

  void circles(_Fx fx) {
    final wavefront = const {
      _Fx.ring,
      _Fx.emp,
      _Fx.resonance,
      _Fx.howl,
      _Fx.compression,
    }.contains(fx);
    if (wavefront) {
      final n = fx == _Fx.ring ? 2 : 5;
      for (int i = 0; i < n; i++) {
        final f = (t + i / n) % 1;
        final p = fx == _Fx.howl ? Offset(f * 624 - 312, 0) : o;
        final sy = switch (fx) {
          _Fx.ring => .23,
          _Fx.emp => .44,
          _Fx.howl => 1.94,
          _ => 1.0,
        };
        final radius = fx == _Fx.compression
            ? 347 * (1 - f)
            : fx == _Fx.ring
            ? 528 * f
            : 452 * f;
        stream(
          i,
          3360 ~/ n,
          11,
          (u) =>
              p + polar(tau * u, radius + 7 * math.sin(u * 31 + t * 7 + i), sy),
          power: pulse(f),
        );
      }
      if (fx == _Fx.emp) glint(o, 127);
      return;
    }
    final reticle = fx == _Fx.reticle, clock = fx == _Fx.clockwork;
    final r = reticle ? 277 - 161 * out : 217 * out;
    for (int i = 0; i < 3; i++) {
      stream(
        i,
        581,
        4,
        (u) => polar(tau * u + t * (i.isOdd ? -2 : 2), r + 17 * i),
      );
    }
    final n = switch (fx) {
      _Fx.clockwork => 60,
      _Fx.halo => 133,
      _Fx.reticle => 16,
      _Fx.runes => 14,
      _ => 8,
    };
    for (int j = 0; j < n; j++) {
      final a = j * tau / n + (clock ? 0 : t);
      if (fx == _Fx.halo) {
        final l = 101 * hash(j + 17);
        streak(polar(a, r + 31 + l * .45), l, a, .36, .73);
        for (int i = 0; i < 10; i++) {
          mote(polar(a, r + 44 + phase(i + 7 * j) * l), 4, .64, .74);
        }
      } else if (fx == _Fx.runes) {
        for (int i = 0; i < 4; i++) {
          final b = j * 7 + i;
          stream(
            b,
            41,
            3,
            (u) =>
                polar(a, r + 75) +
                rotate(
                  Offset(
                    ui.lerpDouble(hash(b), hash(b + 1), u)! * 61 - 31,
                    12 * (u + i - 2),
                  ),
                  a,
                ),
          );
        }
      } else if (fx == _Fx.seal) {
        final start = polar(a, r * .96), end = polar(a + tau * .375, r * .96);
        stream(j, 283, 3, (u) => Offset.lerp(start, end, u)!, heat: .76);
      } else {
        final l = clock
            ? (j % 5 == 0 ? 36.0 : 13.0)
            : (j % 4 == 0 ? 89.0 : 16.0);
        stream(j, clock ? 25 : 72, 3, (u) => polar(a, r - u * l));
      }
    }
    if (clock) {
      for (int k in [1, 2]) {
        stream(k, 334, 5, (u) => polar(t * k * k * 3, r * u * .82));
      }
      glint(o, 38);
    }
  }
}
