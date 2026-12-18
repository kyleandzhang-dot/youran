part of 'procedural_skill_vfx.dart';

/// One small generated texture for all particle tracks. The white sprites
/// carry opacity only. Per-particle color, size and orientation come from
/// the emitter and never require decoding a skill-specific image.
class _SpriteBatch {
  _SpriteBatch(this.brush)
    : colors = [
        for (int i = 0; i <= 63; i++)
          (i <= 48
                      ? Color.lerp(brush.base, brush.light, i / 48)!
                      : Color.lerp(brush.light, Colors.white, (i - 48) / 15)!)
                  .toARGB32() &
              0xffffff,
      ];
  final _EffectBrush brush;
  final List<int> colors;
  static ui.Image? image;
  static const capacity = 4096;
  static final _xform = Float32List(capacity * 4);
  static final _rect = Float32List(capacity * 4);
  static final _rgba = Int32List(capacity);
  int length = 0;
  static Future<void> load() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (int i = 0; i < 3; i++) {
      canvas.save();
      canvas.translate(32 + i * 64, 32);
      if (i == 2) canvas.scale(1, .065);
      canvas.drawCircle(
        Offset.zero,
        31,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset.zero,
            31,
            const [
              Color(0xffffffff),
              Color(0xcfffffff),
              Color(0x50ffffff),
              Color(0x11ffffff),
              Color(0x00ffffff),
            ],
            switch (i) {
              0 => const [0, .115, .225, .53, 1],
              1 => const [0, .215, .54, .79, 1],
              _ => const [0, .255, .61, .85, 1],
            },
          ),
      );
      canvas.restore();
    }
    final picture = recorder.endRecording();
    try {
      image = await picture.toImage(192, 64);
    } catch (e) {
      debugPrint('Using point particles: $e');
    } finally {
      picture.dispose();
    }
  }

  void emit(
    Offset p,
    double radius,
    double heat,
    double energy, {
    int sprite = 0,
    double angle = 0,
  }) {
    assert(p.isFinite && radius.isFinite && angle.isFinite);
    final a = (energy * brush.opacity * 255).round().clamp(0, 255);
    if (a == 0 || radius < .08) return;
    final rgb = colors[(heat * 63).round().clamp(0, 63)];
    if (image == null) {
      // First-frame fallback, also used when a device cannot create textures.
      final paint = Paint()
        ..color = Color(rgb | (a << 24))
        ..blendMode = BlendMode.plus;
      if (sprite == 2) {
        final v = Offset.fromDirection(angle, radius * .7);
        brush.c.drawLine(
          p - v,
          p + v,
          paint..strokeWidth = math.max(.8, radius * .05),
        );
      } else {
        brush.c.drawCircle(p, radius * (sprite == 0 ? .18 : .49), paint);
      }
      return;
    }
    final j = length * 4;
    final cos = angle == 0 ? radius / 32 : math.cos(angle) * radius / 32;
    final sin = angle == 0 ? 0.0 : math.sin(angle) * radius / 32;
    _xform[j] = cos;
    _xform[j + 1] = sin;
    _xform[j + 2] = p.dx - 32 * (cos - sin);
    _xform[j + 3] = p.dy - 32 * (cos + sin);
    _rect[j] = sprite * 64.0;
    _rect[j + 1] = 0;
    _rect[j + 2] = (sprite + 1) * 64.0;
    _rect[j + 3] = 64;
    _rgba[length++] = rgb | (a << 24);
    if (length == capacity) flush();
  }

  void flush() {
    if (length == 0) return;
    brush.c.drawRawAtlas(
      image!,
      Float32List.sublistView(_xform, 0, length * 4),
      Float32List.sublistView(_rect, 0, length * 4),
      Int32List.sublistView(_rgba, 0, length),
      BlendMode.modulate,
      null,
      Paint()
        ..blendMode = BlendMode.plus
        ..filterQuality = FilterQuality.low,
    );
    length = 0;
  }
}

/// Secondary continuous fields for participating media and turbulence.
/// Their indices are local to skill_tracks.frag, independent of wire order.
class _FieldMaterial {
  static final _pool = <ui.FragmentShader>[];
  static Future<void> load() async {
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/skill_tracks.frag',
      );
      for (int i = 0; i < 10; i++) {
        _pool.add(program.fragmentShader());
      }
    } catch (e) {
      debugPrint('Particles only, field shader unavailable: $e');
    }
  }

  static void paint(_EffectBrush b, _Fx fx, int slot) {
    if (slot >= _pool.length) return;
    final mode = switch (fx) {
      _Fx.fire || _Fx.inferno || _Fx.lava => 0,
      _Fx.detonate || _Fx.blast => 1,
      _Fx.smoke || _Fx.miasma || _Fx.clouds || _Fx.sandstorm => 2,
      _Fx.aurora || _Fx.skyTint => 3,
      _Fx.beam || _Fx.railgun || _Fx.edge || _Fx.cut => 4,
      _Fx.pillar || _Fx.orbital || _Fx.verdict => 5,
      _Fx.orb || _Fx.domain || _Fx.barrier => 6,
      _Fx.tsunami || _Fx.geyser => 7,
      _Fx.frost || _Fx.glacier => 8,
      _Fx.portal || _Fx.whirlpool || _Fx.cyclone => 9,
      _ => -1,
    };
    if (mode < 0) return;
    final variant = switch (fx) {
      _Fx.inferno ||
      _Fx.detonate ||
      _Fx.miasma ||
      _Fx.skyTint ||
      _Fx.railgun ||
      _Fx.orbital ||
      _Fx.domain ||
      _Fx.geyser ||
      _Fx.glacier ||
      _Fx.whirlpool => 1,
      _Fx.lava ||
      _Fx.clouds ||
      _Fx.edge ||
      _Fx.verdict ||
      _Fx.barrier ||
      _Fx.cyclone => 2,
      _Fx.sandstorm || _Fx.cut => 3,
      _ => 0,
    };
    final shader = _pool[slot];
    final a = b.base, h = b.light;
    final values = [
      b.t,
      mode.toDouble(),
      variant.toDouble(),
      b.opacity,
      a.r,
      a.g,
      a.b,
      h.r,
      h.g,
      h.b,
    ];
    for (int j = 0; j < values.length; j++) {
      shader.setFloat(j, values[j]);
    }
    final bounds = switch (mode) {
      2 || 3 => const Rect.fromLTRB(-1220, -680, 1220, 680),
      4 => const Rect.fromLTRB(-1220, -208, 1220, 208),
      5 => const Rect.fromLTRB(-354, -960, 354, 580),
      _ => const Rect.fromLTRB(-630, -630, 630, 630),
    };
    b.c.drawRect(bounds, Paint()..shader = shader);
  }
}
