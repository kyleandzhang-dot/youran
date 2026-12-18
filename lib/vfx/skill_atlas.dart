part of 'procedural_skill_vfx.dart';

/// Two bounded, lazy-loaded 1K sheets shared between battle and character preview.
enum SkillAtlas {
  dragon('玄冰龙翔', 4000, .63, Color(0xff81dcff)),
  finger('大荒囚天指', 4200, .64, Color(0xffffd46b));

  const SkillAtlas(this.title, this.duration, this.impact, this.color);
  final String title;
  final int duration;
  final double impact;
  final Color color;
  static SkillAtlas? lookup(String name) {
    for (final a in values) {
      if (name.trim() == a.title) return a;
    }
    return null;
  }

  static final _images = {
    for (final a in values) a: ValueNotifier<ui.Image?>(null),
  };
  static final _requests = <SkillAtlas, Future<void>>{};
  ValueNotifier<ui.Image?> get ready => _images[this]!;
  ui.Image? get image => ready.value;
  Future<void> load() => _requests.putIfAbsent(this, () async {
    try {
      final data = await rootBundle.load('assets/effects/skills/$name.png');
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      try {
        final raw = (await codec.getNextFrame()).image;
        try {
          ready.value = await _prepare(raw);
        } finally {
          raw.dispose();
        }
      } finally {
        codec.dispose();
      }
    } catch (e) {
      _requests.remove(this);
      debugPrint('Skill atlas $name unavailable: $e');
    }
  });

  // Feather generated tile boundaries once, never allocate a layer per frame.
  Future<ui.Image> _prepare(ui.Image source) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawImage(
      source,
      Offset.zero,
      Paint()
        ..colorFilter = const ColorFilter.matrix([
          1,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
          0,
          3,
          3,
          3,
          0,
          -80,
        ]),
    );
    for (int i = 0; i < 4; i++) {
      final rect = Rect.fromLTWH(i % 2 * 512.0, i ~/ 2 * 512.0, 512, 512);
      final outer = this == finger && i == 3;
      final pad = outer ? .08 : .015;
      final falloff = outer ? .27 : .095;
      for (final vertical in [true, false]) {
        final shader = ui.Gradient.linear(
          rect.topLeft,
          vertical ? rect.bottomLeft : rect.topRight,
          const [
            Colors.transparent,
            Colors.white,
            Colors.white,
            Colors.transparent,
          ],
          [pad, falloff, 1 - falloff, 1 - pad],
        );
        canvas.drawRect(
          rect,
          Paint()
            ..blendMode = BlendMode.dstIn
            ..shader = shader,
        );
        shader.dispose();
      }
    }
    final pic = recorder.endRecording();
    try {
      return await pic.toImage(1024, 1024);
    } finally {
      pic.dispose();
    }
  }

  Color backdropAt(double t) {
    double smooth(double value) {
      final x = value.clamp(0.0, 1.0);
      return x * x * (3 - 2 * x);
    }

    return Color.fromARGB(
      (120 * smooth(t / .26) * smooth((1 - t) / .32)).round(),
      6,
      10,
      25,
    );
  }

  void paint(
    Canvas c,
    Size size,
    double t,
    Offset caster,
    Offset target,
    bool hit,
    bool reverse,
  ) {
    final isIce = this == dragon;
    final unit = math.min(size.height / 420, size.width / 635);
    final side = reverse ? -1.0 : 1.0;
    final p = (t / impact).clamp(0.0, 1.0),
        q = ((t - impact) / (1 - impact)).clamp(0.0, 1.0);
    double sat(double x) => x.clamp(0.0, 1.0);
    double smooth(double x) => sat(x) * sat(x) * (3 - 2 * sat(x));
    final dst = hit ? target : target - Offset(side * 96 * unit, 26 * unit);
    final flash = hit ? math.exp(-math.pow((t - impact) / .026, 2)) : 0.0;
    final hot = Color.lerp(color, Colors.white, .65)!;
    double rand(int n) => (math.sin(n * 17.627 + 33) * 12345.6) % 1.0;
    final pen = Paint()..strokeCap = StrokeCap.round;
    void line(Offset a, Offset b, double w, double power) {
      pen
        ..color = color.withAlpha((255 * sat(power)).round())
        ..strokeWidth = unit * w;
      c.drawLine(a, b, pen);
    }

    void glow(Offset o, double r, double f) {
      if (f < .005) return;
      final box = Rect.fromCircle(center: o, radius: r * unit);
      final sh = RadialGradient(
        colors: [
          hot.withAlpha((sat(f) * 255).round()),
          color.withAlpha((sat(f) * 75).round()),
          color.withAlpha(0),
        ],
        stops: const [0, .36, 1],
      ).createShader(box);
      c.drawOval(
        box,
        Paint()
          ..shader = sh
          ..blendMode = BlendMode.plus,
      );
      sh.dispose();
    }

    // Coordinates are measured in each 512px cell, relative to the contact point.
    void sprite(
      int n,
      Offset o,
      double ax,
      double ay,
      double scale,
      double angle,
      double opacity, {
      double aspect = 1,
      bool flip = false,
      double light = 1,
    }) {
      if (opacity <= 0 || scale <= 0) return;
      c.save();
      c.translate(o.dx, o.dy);
      c.scale(side, 1);
      c.rotate(angle);
      c.scale((flip ? -1 : 1) * scale * unit, scale * unit * aspect);
      final source = Rect.fromLTWH(
        (n % 2) * 512.0 + 1,
        (n ~/ 2) * 512.0 + 1,
        510,
        510,
      );
      final k = light;
      final ink = Paint()
        ..filterQuality = FilterQuality.low
        ..blendMode = BlendMode.screen
        ..colorFilter = ColorFilter.matrix([
          k,
          0,
          0,
          0,
          -7 * k,
          0,
          k,
          0,
          0,
          -7 * k,
          0,
          0,
          k,
          0,
          -7 * k,
          0,
          0,
          0,
          sat(opacity),
          0,
        ]);
      c.drawImageRect(
        image!,
        source,
        Rect.fromLTWH(1 - ax, 1 - ay, 510, 510),
        ink,
      );
      c.restore();
    }

    c.save();
    c.translate(
      unit * flash * 4 * math.sin(t * 460),
      unit * flash * 4 * math.cos(t * 540),
    );
    final center = Offset(dst.dx, math.max(72 * unit, dst.dy - 125 * unit));
    final origin = isIce ? caster : center;
    for (int j = 0; j < 115; j++) {
      final f = (rand(j) + t * .65) % 1.0;
      final o = Offset(
        rand(j + 100) * size.width,
        size.height * (isIce ? f : 1 - f),
      );
      line(
        o,
        o + Offset(-2, isIce ? -4 : 5) * unit,
        1.4,
        rand(j + 15) * .65 * math.sin(t * math.pi),
      );
    }
    if (p < .74) {
      final k = smooth(p / .27);
      sprite(
        0,
        origin,
        256,
        264,
        (isIce ? .56 : .8) * k,
        p * 3.2,
        k * smooth((.74 - p) / .25),
        aspect: isIce ? 1 : .44,
      );
      for (int j = 0; j < 165; j++) {
        final a = rand(j) * 6.28 + 6 * p;
        final o =
            origin +
            Offset.fromDirection(
              a,
              (80 + rand(j + 1) * 160) * unit * (1 - smooth(p / .56)),
            );
        line(
          o,
          o + Offset.fromDirection(a + 1.57, unit * 6),
          1.5,
          k * rand(j + 11) * smooth((.56 - p) / .25),
        );
      }
    }
    if (isIce) {
      Offset travel(double b) {
        final k = sat((b - .63) / .37);
        final launch = caster + Offset(side * 88, -45) * unit;
        if (b < .63) {
          return Offset.lerp(caster, launch, smooth((b - .28) / .32))!;
        }
        return Offset.lerp(launch, dst, k * k)! -
            Offset(0, 42 * unit * math.sin(k * math.pi));
      }

      final k = sat((p - .63) / .37);
      final o = travel(p);
      if (p > .26 && p < .65) {
        sprite(
          1,
          o,
          130,
          183,
          .15 + .55 * smooth((p - .26) / .3),
          -.38 + .51 * p,
          smooth((p - .26) / .1),
          flip: true,
        );
      }
      if (p > .63) {
        for (int j = 0; j < 360; j++) {
          final age = rand(j);
          final v =
              travel(p - age * .29) +
              Offset(
                    -side * (age * 175 + q * 70 + 92),
                    math.sin(age * 8 + t * 14) * 26 + rand(j + 2) * 94 - 37,
                  ) *
                  unit;
          line(
            v,
            v - Offset(side * rand(j + 20) * 20, 0) * unit,
            1.35,
            rand(j + 7) * smooth(k * 4) * smooth(1 - q * 2),
          );
        }
      }
      if (p >= .65) {
        sprite(
          2,
          o,
          478,
          235,
          .58 + .095 * math.sin(math.pi * k),
          -.4 + .85 * k * k,
          1 - smooth(q * 10),
        );
      }
      glow(o, 105, math.exp(-math.pow((p - .65) / .033, 2)));
    } else {
      final seal = Offset.lerp(caster, center, .47)!;
      sprite(
        1,
        seal,
        256,
        287,
        .31 + .19 * smooth((p - .16) / .33),
        0,
        smooth((p - .16) / .16) * smooth((.57 - p) / .13),
      );
      glow(seal, 143, math.exp(-math.pow((p - .5) / .055, 2)));
      final k = sat((p - .49) / .51);
      final lift = 1 - .24 * k - .76 * math.pow(k, 6).toDouble();
      final tip = dst.translate(
        -side * unit * 42 * lift,
        -lift * math.min(105 * unit, dst.dy * .44),
      );
      for (int j = 0; j < 42; j++) {
        final a =
            tip + Offset((rand(j) - .5) * 175, -rand(800 + j) * 240) * unit;
        line(
          a,
          a.translate(0, -unit * (25 + rand(50 + j) * 80)),
          1 + rand(j) * 2,
          k * .4 * (1 - q),
        );
      }
      final palm = smooth(k * 4) * smooth((.55 - q) / .4);
      glow(tip, 112, palm * .6);
      final scale = math.min(.92, dst.dy / unit / 307).clamp(.38, .92);
      sprite(
        0,
        tip.translate(-side * unit * 47, -unit * 130),
        256,
        264,
        .53,
        -p * 2,
        palm * .83,
        aspect: .39,
      );
      sprite(
        2,
        tip,
        258,
        82,
        scale * (.78 + .22 * k),
        math.pi - .30,
        palm,
        light: 3.2,
      );
      if (hit && q > 0) {
        for (int j = 0; j < 18; j++) {
          final a = j * 2.4;
          Offset prev = dst;
          for (int m = 1; m < 10; m++) {
            final dist = unit * m * 38 * smooth(q * 4);
            final next =
                dst +
                Offset(
                  math.cos(a) * dist,
                  math.sin(a) * dist * .24 + unit * rand(j * 19 + m) * 12,
                );
            line(prev, next, 2.4 - m * .21, (1 - q) * .8);
            prev = next;
          }
        }
      }
    }
    if (!hit) {
      glow(dst, 56, (1 - smooth(q * 6)) * smooth((p - .91) * 11));
    } else if (t >= impact) {
      final fade = smooth((1 - q) / .64);
      final burst = dst.translate(0, unit * 37);
      sprite(
        3,
        burst,
        isIce ? 255 : 257,
        isIce ? 455 : 361,
        .13 + .61 * (1 - math.pow(1 - sat(q * 4), 3).toDouble()),
        0,
        fade,
      );
      for (int j = 0; j < 260; j++) {
        final age = sat(q - rand(j + 789) * .07);
        final a = rand(j) * 6.283;
        final v = Offset.fromDirection(a, unit * (30 + rand(j + 6) * 330));
        final o =
            dst +
            v * (1 - math.exp(-age * 5)) +
            Offset(0, unit * (260 * age * age - 115 * age));
        line(
          o,
          o - v * (.05 * (1 - age)),
          1 + 3 * rand(j + 32),
          fade * rand(11 + j),
        );
      }
      for (int j = 0; j < 3; j++) {
        final r = unit * 430 * (1 - math.exp(-sat(q - .04 * j) * 4));
        c.drawOval(
          Rect.fromCenter(center: burst, width: r * 2, height: r * .33),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = unit * 2
            ..color = color.withAlpha((170 * sat(1 - q * 1.8)).round()),
        );
      }
      glow(dst, 175, flash);
    }
    c.restore();
  }
}
