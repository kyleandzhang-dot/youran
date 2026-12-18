part of 'procedural_skill_vfx.dart';

// Order is the shader ABI. The wire format uses names, never numeric IDs.
const _modules = [
  'orb',
  'cut',
  'bolt',
  'beam',
  'fire',
  'frost',
  'wings',
  'seal',
  'domain',
  'blast',
  'ring',
  'dust',
  'snow',
  'flare',
];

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
  );
  final String anchor;
  final int kind;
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
            (row.length != 8 && row.length != 9) ||
            row[0] is! String) {
          _invalid();
        }
        final anchor = row.length == 9 ? row[8] : 'target';
        if (!const {'caster', 'target', 'pair'}.contains(anchor)) _invalid();
        final index = _modules.indexOf(row[0] as String);
        final begin = number(row[1], 0, end);
        final duration = number(row[2], .02, end);
        if (index < 0 || begin + duration > end + .001) _invalid();
        tracks.add(
          _Track(
            index,
            begin,
            duration,
            Offset(number(row[3], 0, 1280) - 640, number(row[4], 0, 720) - 360),
            number(row[5], .4, 1.6),
            number(row[6], -360, 360) * math.pi / 180,
            number(row[7], .1, 1.2),
            anchor as String,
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

  // A bounded pool shared by previews and battles, independent of inventory size.
  static final ready = ValueNotifier<bool>(false);
  static Future<bool>? loading;
  static final _shaders = <ui.FragmentShader>[];
  static Future<bool> load() => loading ??= _load();
  static Future<bool> _load() async {
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/skill_tracks.frag',
      );
      for (int i = 0; i < 10; i++) {
        _shaders.add(program.fragmentShader());
      }
      ready.value = true;
      return true;
    } catch (e) {
      debugPrint('Skill shader unavailable, using canvas fallback: $e');
      return false;
    }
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
    Rect bounds,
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

    for (var i = 0; i < tracks.length; i++) {
      final track = tracks[i];
      final u = (t - track.start) / track.duration;
      if (u < 0 || u >= 1) continue;
      final anchor = switch (track.anchor) {
        'caster' => caster,
        'pair' => Offset.lerp(caster, target, .5)!,
        _ => target,
      };
      final center =
          anchor +
          jitter +
          Offset(track.offset.dx * sign, track.offset.dy) * unit;
      final radius = track.scale * unit * 720;
      final shader = _shaders[i];
      final values = [
        t,
        track.kind.toDouble(),
        u,
        track.gain * fade,
        center.dx,
        center.dy,
        radius * sign,
        -radius,
        ...primary,
        track.radians,
        ...accent,
        0.0,
      ];
      for (var j = 0; j < values.length; j++) {
        shader.setFloat(j, values[j]);
      }
      final rect = const {1, 2, 3, 11, 12, 13}.contains(track.kind)
          ? bounds
          : bounds.intersect(
              Rect.fromCircle(center: center, radius: radius * .85),
            );
      if (!rect.isEmpty) canvas.drawRect(rect, Paint()..shader = shader);
    }
  }
}
