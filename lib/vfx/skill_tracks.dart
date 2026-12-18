part of 'procedural_skill_vfx.dart';

// Preserve the wire names and ordering used by the skill designer.
enum _Fx {
  orb,
  cut,
  bolt,
  beam,
  fire,
  frost,
  wings,
  seal,
  domain,
  blast,
  ring,
  dust,
  snow,
  flare,
  galaxy,
  nebula,
  singularity,
  collapse,
  meteors,
  nova,
  rift,
  fracture,
  portal,
  gravity,
  warp,
  prism,
  greatsword,
  swordRain,
  crescent,
  flurry,
  swordWheel,
  edge,
  lance,
  volley,
  arrow,
  chain,
  glaive,
  scythe,
  cyclone,
  tsunami,
  blizzard,
  glacier,
  whirlpool,
  geyser,
  lava,
  fault,
  boulders,
  eruption,
  inferno,
  embers,
  vines,
  thorns,
  petals,
  lotus,
  leaves,
  spores,
  pillar,
  feathers,
  halo,
  seraph,
  rays,
  verdict,
  miasma,
  corrosion,
  specter,
  devour,
  hex,
  tendrils,
  railgun,
  orbital,
  emp,
  hologram,
  reticle,
  drones,
  muzzle,
  tracer,
  detonate,
  smoke,
  sparks,
  casing,
  punch,
  kick,
  compression,
  combo,
  afterimage,
  debris,
  rain,
  sandstorm,
  skyTint,
  clouds,
  aurora,
  tempest,
  heal,
  barrier,
  blessing,
  revival,
  charge,
  ward,
  clockwork,
  runes,
  bind,
  resonance,
  notes,
  illusion,
  claws,
  fangs,
  swarm,
  venom,
  bloodMoon,
  howl,
}

final skillEffectNames = List<String>.unmodifiable([
  for (final kind in _Fx.values) kind.name,
]);

class _Motion {
  const _Motion(
    this.delta,
    this.spin,
    this.endScale,
    this.density,
    this.flight,
    this.tint,
  );
  final Offset delta;
  final double spin, density;
  final double? endScale;
  final bool flight;
  final List<double>? tint;
}

class _Track {
  _Track(
    this.kind,
    this.start,
    this.duration,
    this.offset,
    this.scale,
    this.radians,
    this.gain,
    this.anchor,
    this.motion,
  );
  final String anchor;
  final _Motion motion;
  final _Fx kind;
  final double start, duration, scale, radians, gain;
  final Offset offset;
}

class _TrackPlan {
  _TrackPlan(
    this.tracks,
    this.primary,
    this.accent,
    this.dim,
    this.zoom,
    this.shake,
    this.freeze,
    this.duration,
    this.impact,
    this.shots,
  );
  final BattleShots? shots;
  final List<_Track> tracks;
  // Size the budget once for peak overlap, so a new track doesn't abruptly
  // thin the particles already visible on screen.
  late final double layerBudget =
      5 /
      tracks.fold<int>(
        5,
        (peak, track) => math.max(
          peak,
          tracks
              .where(
                (other) =>
                    other.start <= track.start &&
                    track.start < other.start + other.duration,
              )
              .length,
        ),
      );
  final List<double> primary, accent;
  final double dim, zoom, shake, freeze, duration, impact;

  static _TrackPlan? parse(Object? data) {
    if (data is! Map) return null;
    final rows = data['tracks'];
    if (rows is! List || rows.isEmpty || rows.length > 10) return null;
    double number(Object? v, double lo, double hi) {
      if (v is! num || !v.isFinite || v < lo || v > hi) _invalid();
      return v.toDouble();
    }

    List<double> color(Object? hex) {
      if (hex is! String || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(hex)) {
        _invalid();
      }
      return [
        for (int i = 1; i < 7; i += 2)
          int.parse(hex.substring(i, i + 2), radix: 16) / 255,
      ];
    }

    try {
      final end = number(data['end'], 1.6, 5);
      final hit = number(data['hit'], end * .2, end * .85);
      final tracks = <_Track>[];
      for (final row in rows) {
        if (row is! List ||
            row.length < 8 ||
            row.length > 10 ||
            row[0] is! String) {
          _invalid();
        }
        final anchor = row.length >= 9 ? row[8] : 'target';
        if (!const {'caster', 'target', 'pair'}.contains(anchor)) _invalid();
        final index = skillEffectNames.indexOf(row[0] as String);
        final begin = number(row[1], 0, end);
        final duration = number(row[2], .02, end);
        if (index < 0 || begin + duration > end + .001) _invalid();
        final m = row.length == 10 ? row[9] : const {};
        if (m is! Map ||
            m.keys.any(
              (k) => !const {
                'dx',
                'dy',
                'spin',
                'endScale',
                'density',
                'flight',
                'tint',
              }.contains(k),
            ) ||
            (m.containsKey('flight') && m['flight'] is! bool)) {
          _invalid();
        }
        double prop(String key, double lo, double hi, [double fallback = 0]) =>
            m.containsKey(key) ? number(m[key], lo, hi) : fallback;
        final motion = _Motion(
          Offset(prop('dx', -1280, 1280), prop('dy', -720, 720)),
          prop('spin', -720, 720) * math.pi / 180,
          m.containsKey('endScale') ? prop('endScale', .1, 2) : null,
          prop('density', .3, 1.5, 1),
          m['flight'] == true,
          m.containsKey('tint') ? color(m['tint']) : null,
        );
        tracks.add(
          _Track(
            _Fx.values[index],
            begin,
            duration,
            Offset(number(row[3], 0, 1280) - 640, number(row[4], 0, 720) - 360),
            number(row[5], .4, 1.6),
            number(row[6], -360, 360) * math.pi / 180,
            number(row[7], .1, 1.2),
            anchor as String,
            motion,
          ),
        );
      }
      return _TrackPlan(
        tracks,
        color(data['color']),
        color(data['accent']),
        number(data['dim'] ?? 0, 0, .85),
        number(data['zoom'] ?? 0, 0, .18),
        number(data['shake'] ?? 0, 0, 1.5),
        number(data['freeze'] ?? 0, 0, .15),
        end,
        hit / end,
        BattleShots.parse(data["shots"], end, hit, cinema: data['cinema']),
      );
    } on FormatException {
      return null;
    }
  }

  static final ready = ValueNotifier<bool>(false);
  static Future<bool>? loading;
  static Future<bool> load() => loading ??= _load();
  static Future<bool> _load() async {
    await Future.wait([
      _SpriteBatch.load(),
      _StellarDust.load(),
      _FieldMaterial.load(),
    ]);
    ready.value = true;
    return _SpriteBatch.image != null;
  }

  double _fade(double time) =>
      math.min(1.0, math.min(time * 5, (duration - time) * 3)).clamp(0.0, 1.0);

  Color backdropAt(double progress) {
    final raw = duration * progress;
    return Color.fromRGBO(3, 5, 18, dim * _fade(shots?.sceneTime(raw) ?? raw));
  }

  void paint(
    Canvas canvas,
    Size size,
    double progress,
    Offset caster,
    Offset target,
    bool landed,
    bool reverse,
  ) {
    final raw = duration * progress;
    final t = shots?.sceneTime(raw) ?? raw;
    final dt = t - duration * impact;
    final fade = _fade(t);
    final pulse = dt < 0 || !landed ? 0.0 : math.exp(-dt * 8);
    final span = math.min(size.height, size.width * 1.05);
    final unit =
        span / 720 * (1 + zoom * math.min(1.0, progress / impact) * fade);
    final jitter =
        Offset(math.sin(t * 147), math.cos(t * 193)) *
        (pulse * shake * span * .016);
    final sign = reverse ? -1.0 : 1.0;
    // Keep the same particles at a given instant, even when scrubbing/jumping.
    // Cap total overdraw during long, multi-layer casts on small viewports.
    final detail = (span / 450).clamp(.76, 1.0) * layerBudget;

    for (var i = 0; i < tracks.length; i++) {
      final track = tracks[i];
      final u = (t - track.start) / track.duration;
      if (u < 0 || u >= 1) continue;
      final anchor = switch (track.anchor) {
        'caster' => caster,
        'pair' => Offset.lerp(caster, target, .5)!,
        _ => target,
      };
      final motion = track.motion;
      final offset = track.offset + motion.delta * u;
      final center =
          (motion.flight ? Offset.lerp(caster, target, u)! : anchor) +
          jitter +
          Offset(offset.dx * sign, offset.dy) * unit;
      final radius =
          ui.lerpDouble(track.scale, motion.endScale ?? track.scale, u)! *
          unit *
          720;
      final angle = track.radians + motion.spin * u;
      final rgb = motion.tint ?? primary;
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.scale(sign * radius / 720, radius / 720);
      canvas.rotate(angle);
      _EffectBrush(
        canvas,
        u,
        track.gain * fade,
        rgb,
        accent,
        motion.density * detail,
      ).draw(track.kind, i);
      canvas.restore();
    }
  }
}
