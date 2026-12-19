part of 'procedural_skill_vfx.dart';

enum _Cue {
  hairline,
  crossCut,
  doubleCut,
  tripleCut,
  drawCut,
  rainCut,
  needle,
  mirrorCut,
  arcCut,
  reverseCut,
  sickleCut,
  spiralCut,
  inkCut,
  voidCut,
  seam,
  foldCut,
  glintCut,
  delayedCut,
  scissor,
  silentCut,
  jab,
  palm,
  knuckle,
  kickWake,
  elbow,
  parry,
  block,
  clash,
  dodgeWake,
  footDust,
  groundCrack,
  crater,
  rubble,
  grit,
  skid,
  bulletHole,
  bulletPath,
  ricochet,
  muzzleSmoke,
  buckshot,
  inkBloom,
  inkDrops,
  brushRing,
  splash,
  waterRing,
  airWave,
  sonicBoom,
  pressure,
  bodyHit,
  rebound,
  split,
  splitCross,
  stripSplit,
  paneSlip,
  prismSplit,
  glass,
  spider,
  chip,
  windshield,
  iceLens,
  bulge,
  dent,
  rippleLens,
  airLens,
  shockLens,
  tiltLens,
  splitFocus,
  scanSlip,
  heatHaze,
  tunnel,
  shutter,
  irisClose,
  letterbox,
  speedLines,
  edgeRush,
  monochrome,
  negative,
  silhouette,
  bleach,
  sepia,
  coldGrade,
  warmGrade,
  noir,
  exposure,
  underexpose,
  softFocus,
  edgeBlur,
  radialBlur,
  horizontalBlur,
  verticalBlur,
  vignette,
  whiteout,
  blackout,
  lightLeak,
  filmGrain,
  chroma,
  ghost,
  snapZoom,
  roll,
  snapBack,
}

const battleMoveNames = <String>[
  'stepIn',
  'lunge',
  'rush',
  'blink',
  'passThrough',
  'backstep',
  'sidestep',
  'duck',
  'feint',
  'brace',
  'vault',
  'dive',
  'rise',
  'hover',
  'land',
  'draw',
  'sweep',
  'recoil',
  'recover',
  'vanish',
];
final battleFeedbackNames = List<String>.unmodifiable(
  _Cue.values.map((e) => e.name),
);
final _trackKinds = <String, Enum>{
  for (final fx in _Fx.values) fx.name: fx,
  for (final cue in _Cue.values) cue.name: cue,
  for (final mark in _Mark.values) mark.name: mark,
};

// Thin contact marks live in the same 720-unit coordinate system as the
// particle tracks, but require neither an emitter nor a texture.
class _ContactArt {
  _ContactArt(
    this.c,
    this.t,
    double gain,
    List<double> rgb,
    List<double> highlight,
  ) : color = _EffectBrush.rgb(rgb),
      light = _EffectBrush.rgb(highlight),
      alpha = (gain * math.min(1.0, t * 16) * math.min(1.0, (1 - t) * 3)).clamp(
        0.0,
        1.0,
      );
  final Canvas c;
  final double t, alpha;
  final Color color, light;
  static const o = Offset.zero, tau = 2 * math.pi, black = Color(0xff020408);
  double get u => 1 - math.pow(1 - t, 3).toDouble();
  double get pulse => math.sin(t * math.pi);
  double seed(int i) => _StellarDust.seed(i);
  Color tint(Color k, double a) =>
      k.withValues(alpha: (a * alpha).clamp(0.0, 1.0));
  Paint pen(Color k, double a, [double w = 0]) => Paint()
    ..color = tint(k, a)
    ..style = w == 0 ? PaintingStyle.fill : PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round;
  Offset polar(double a, double r) => Offset.fromDirection(a, r);
  void rotate(double a, Offset p, void Function() draw) {
    c.save();
    c.translate(p.dx, p.dy);
    c.rotate(a);
    draw();
    c.restore();
  }

  void slash(
    double angle,
    Offset center,
    double span,
    double width, {
    double bend = 0,
    double power = 1,
    Color? hue,
  }) {
    rotate(angle, center, () {
      final ink = hue ?? light;
      final start = Offset(-span, 0), end = Offset(span, 0);
      final path = Path()
        ..moveTo(-span, 0)
        ..quadraticBezierTo(0, bend - width, span, 0)
        ..quadraticBezierTo(0, bend + width, -span, 0)
        ..close();
      c.drawPath(
        path,
        Paint()
          ..shader = ui.Gradient.linear(
            start,
            end,
            [tint(ink, 0), tint(ink, power), tint(ink, power), tint(ink, 0)],
            const [0, .32, .68, 1],
          ),
      );
    });
  }

  void rim(
    Offset p,
    double r,
    double ratio,
    double a,
    double sweep,
    double w, {
    Color? ink,
    double power = 1,
  }) {
    c.drawArc(
      Rect.fromCenter(center: p, width: 2 * r, height: 2 * r * ratio),
      a,
      sweep,
      false,
      pen(ink ?? light, power, w),
    );
  }

  void paint(_Cue fx) {
    if (fx.index < _Cue.jab.index) {
      cut(fx);
      return;
    }
    final ground = Offset(0, 175);
    switch (fx) {
      case _Cue.jab:
      case _Cue.knuckle:
      case _Cue.elbow:
      case _Cue.bodyHit:
        final heavy = fx == _Cue.knuckle;
        final n = heavy
            ? 15
            : fx == _Cue.elbow
            ? 4
            : fx == _Cue.jab
            ? 7
            : 10;
        for (int i = 0; i < n; i++) {
          final a = fx == _Cue.elbow
              ? i * .25 - .48
              : i * tau / n + .31 * seed(i + 13);
          final r = (29 + seed(i + 26) * 92) * u * (heavy ? 1.5 : 1);
          slash(
            a,
            polar(a, r),
            r * .72,
            heavy ? 8 : 3.8,
            hue: i % 3 == 0 ? color : light,
          );
        }
        if (fx != _Cue.jab) {
          rim(o, (heavy ? 159 : 96) * u, .92, .23, 4.91, 2.9, power: 1 - t);
        }
        if (fx == _Cue.bodyHit) {
          slash(-.19, Offset(-98 * u, 0), 341, 7, power: .8);
        }
      case _Cue.palm:
      case _Cue.airWave:
      case _Cue.sonicBoom:
      case _Cue.pressure:
      case _Cue.rebound:
        final back = fx == _Cue.rebound;
        final n = fx == _Cue.airWave
            ? 2
            : fx == _Cue.pressure
            ? 5
            : 3;
        for (int i = 0; i < n; i++) {
          final f = (u - i * .104).clamp(0.0, 1.0);
          final r = fx == _Cue.pressure
              ? 258 * (1 - f)
              : f * (fx == _Cue.palm ? 112 : 191);
          final p = Offset(
            (back ? -1 : 1) * f * (fx == _Cue.sonicBoom ? 391 : 127),
            0,
          );
          final a = back ? math.pi : 0.0;
          rim(
            p,
            r,
            fx == _Cue.airWave ? 1.01 : 1.74,
            a - 1.28,
            fx == _Cue.pressure ? tau : 2.56,
            2 + i * .75,
            power: 1 - i * .15,
          );
          rim(p, r + 6, 1.74, a - .68, 1.36, 6, power: .17);
        }
        if (fx == _Cue.sonicBoom) {
          for (int s in [-1, 1]) {
            slash(s * .53, Offset(12, 167.0 * s), 462, 5);
          }
        }
      case _Cue.kickWake:
      case _Cue.dodgeWake:
        for (int i = 0; i < 4; i++) {
          slash(
            fx == _Cue.kickWake ? -.84 + t * 1.33 : -.21,
            Offset(-137 * t, 22.0 * i),
            310 - i * 29,
            10 - i * 1.8,
            bend: fx == _Cue.kickWake ? -234 : -46,
            power: 1 - i * .2,
          );
        }
      case _Cue.parry:
      case _Cue.block:
      case _Cue.clash:
        if (fx == _Cue.block) {
          for (int i = 0; i < 3; i++) {
            rim(
              Offset(-i * 17.0, 0),
              72 + 84 * u,
              1.51,
              -1.08,
              2.16,
              5 - i * 1.6,
            );
          }
        } else {
          final a = fx == _Cue.parry ? .72 : .37;
          slash(a, o, 214 * u, 5);
          slash(-a, o, 297 * u, 4, hue: color);
          for (int i = 0; i < (fx == _Cue.parry ? 6 : 14); i++) {
            final dir = seed(i) * tau;
            slash(
              dir,
              polar(dir, (92 + seed(i + 63) * 181) * u),
              59 * (1 - t) + 6,
              2.3,
            );
          }
        }
      case _Cue.groundCrack:
      case _Cue.crater:
        rotate(0, ground, () {
          c.scale(1, .34);
          if (fx == _Cue.crater) {
            c.drawCircle(o, 218 * u, pen(black, .56));
            rim(o, 219 * u, 1, 0, tau, 10, ink: black);
            rim(o, 223 * u, 1, .44, 2.8, 4);
          }
          for (int i = 0; i < 12; i++) {
            final a = (i + seed(i) * .65) * tau / 12;
            final path = Path();
            for (int j = 1; j <= 9; j++) {
              final p = polar(
                a + seed(i * 11 + j) * .23,
                (31 + seed(i + 12) * 24) * u * j,
              );
              path.lineTo(p.dx, p.dy);
            }
            c.drawPath(path, pen(black, .92, 6));
            c.drawPath(path.shift(const Offset(0, 4)), pen(light, .71, 1.8));
          }
        });
      case _Cue.footDust:
      case _Cue.grit:
      case _Cue.rubble:
      case _Cue.skid:
        for (int i = 0; i < (fx == _Cue.grit ? 89 : 26); i++) {
          final x = (seed(i) - .5) * 652 * u;
          final h = seed(i + 99) * pulse;
          final p = ground + Offset(x, -h * (fx == _Cue.rubble ? 346 : 94));
          if (fx == _Cue.footDust) {
            final radius = 23 + 58 * seed(i + 17);
            c.drawCircle(
              p,
              radius,
              Paint()
                ..shader = ui.Gradient.radial(p, radius, [
                  tint(light, .14),
                  tint(light, 0),
                ]),
            );
          } else if (fx == _Cue.skid) {
            slash(
              -.083,
              ground + Offset(-u * 106, seed(i) * 49),
              230 * u,
              1 + i % 4 * .69,
              hue: i.isOdd ? black : light,
              power: .39,
            );
          } else {
            final r = (fx == _Cue.rubble ? 18 : 5) * seed(i + 18) + 1;
            final shape = Path()
              ..addPolygon([
                for (int k = 0; k < 5; k++)
                  p + polar(k * 1.26 + t * 7, r * (.45 + seed(i + k + 81))),
              ], true);
            c.drawPath(shape, pen(black, .91));
            c.drawPath(shape, pen(color, .66, 1.3));
          }
        }
      case _Cue.bulletPath:
      case _Cue.ricochet:
        if (fx == _Cue.bulletPath) {
          slash(0, Offset(-882 + 1810 * u, 0), 566, 3);
          slash(0, o, 877, 1.44, power: 1 - t);
        } else {
          slash(0, const Offset(-315, 0), 374, 2);
          slash(-.65, polar(-.65, 245 * u), 287 * u, 3.4);
        }
      case _Cue.bulletHole:
      case _Cue.buckshot:
        final many = fx == _Cue.buckshot;
        for (int i = 0; i < (many ? 9 : 1); i++) {
          final p = many ? polar(i * 2.4, 149 * seed(i)) : o;
          final r = (many ? 9 : 24) * (.82 + .18 * pulse);
          c.drawCircle(p, r, pen(black, 1));
          rim(p, r, 1, .2, 5.61, 2.6);
          for (int j = 0; j < 9; j++) {
            final a = j * .7;
            slash(a, p + polar(a, r * 1.24), r * seed(i + j), 3.5, hue: color);
          }
        }
      case _Cue.muzzleSmoke:
        for (int j = 0; j < 7; j++) {
          final s = Path()
            ..moveTo(0, 0)
            ..cubicTo(
              48,
              26 * j * t,
              142 * u,
              -152 * u,
              281 * u,
              -(123 + j * 14.0) * u,
            );
          c.drawPath(
            s,
            pen(light, .19, 2.4 + 1.3 * j)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
          );
        }
      case _Cue.inkBloom:
      case _Cue.inkDrops:
      case _Cue.brushRing:
        for (int i = 0; i < 124; i++) {
          final f = seed(i + 46), a = i * 2.4;
          final ring = fx == _Cue.brushRing;
          final r = ring ? 182 + 31 * seed(i) : f * f * 247;
          final p = polar(a, r * u);
          if (ring) {
            rim(o, r * u, 1, a, .27, 2 + 9 * f, ink: black, power: .87);
          } else {
            c.drawCircle(
              p,
              (fx == _Cue.inkBloom ? 85 * (1 - f) : 19) * seed(i + 23) * u,
              pen(black, .71),
            );
          }
        }
      case _Cue.waterRing:
      case _Cue.splash:
        for (int i = 0; i < 4; i++) {
          rim(
            ground,
            315 * (u - i * .09).clamp(0.0, 1.0),
            .23,
            0,
            tau,
            1.2 + i * .68,
            power: 1 - i * .19,
          );
        }
        if (fx == _Cue.splash) {
          for (int i = 0; i < 39; i++) {
            final x = (seed(i) - .5) * 544;
            slash(
              math.atan2(t - .5, x / 610),
              ground + Offset(x * u, -pulse * seed(i + 25) * 233),
              9 + 13 * seed(i),
              4,
            );
          }
        }
      default:
        break;
    }
  }

  void cut(_Cue fx) {
    final reach = math.min(1.0, t * 5);
    switch (fx) {
      case _Cue.hairline:
      case _Cue.delayedCut:
      case _Cue.drawCut:
      case _Cue.glintCut:
      case _Cue.silentCut:
        final x = fx == _Cue.delayedCut
            ? ((t - .41) * 5).clamp(0.0, 1.0)
            : reach;
        final extent = fx == _Cue.glintCut ? 241.0 : 1190.0;
        final p = Offset(extent * (x - 1), 0);
        if (fx == _Cue.silentCut) slash(0, p, x * extent, 22, hue: black);
        if (fx == _Cue.drawCut) {
          slash(0, p, x * extent, 27 * pulse, hue: color, power: .22);
        }
        slash(0, p, x * extent, fx == _Cue.hairline ? 2.1 : 4);
        if (fx == _Cue.glintCut || fx == _Cue.drawCut) {
          final q = Offset((t - .5) * extent * 1.86, 0);
          slash(0, q, 98, 8);
          slash(1.57, q, 60, 3);
        }
        if (fx == _Cue.delayedCut && t < .41) slash(0, o, 347, 1.6, power: .42);
      case _Cue.crossCut:
      case _Cue.doubleCut:
      case _Cue.tripleCut:
      case _Cue.rainCut:
      case _Cue.mirrorCut:
      case _Cue.scissor:
        final n = fx == _Cue.tripleCut
            ? 3
            : fx == _Cue.rainCut
            ? 9
            : 2;
        for (int j = 0; j < n; j++) {
          final f = ((t - j * .43 / n) * 5).clamp(0.0, 1.0);
          final angle = switch (fx) {
            _Cue.scissor => (j == 0 ? 1 : -1) * (.86 - u * .81),
            _Cue.rainCut => seed(j) * math.pi,
            _Cue.crossCut => j * math.pi / 2,
            _Cue.tripleCut => -.32 + j * .32,
            _ => 0.0,
          };
          final center = switch (fx) {
            _Cue.doubleCut => Offset(0, j * 64.0 - 32),
            _Cue.rainCut => polar(j * 2.4, 189 * seed(j + 4)),
            _Cue.mirrorCut => Offset((j == 0 ? 1 : -1) * 394 * (1 - f), 0),
            _ => o,
          };
          slash(
            angle,
            center,
            (fx == _Cue.mirrorCut ? 311 : 679) * f,
            3.7,
            hue: j.isEven ? light : color,
          );
        }
      case _Cue.inkCut:
        for (int j = 0; j < 45; j++) {
          slash(
            (seed(j) - .5) * .08,
            Offset((seed(j + 7) - .5) * 327, (seed(j + 18) - .5) * 42),
            (220 + seed(j + 26) * 459) * reach,
            2 + 11 * seed(j),
            bend: -53,
            hue: black,
            power: .81,
          );
        }
        slash(0, o, 644 * reach, 2, bend: -53);
      case _Cue.arcCut:
      case _Cue.sickleCut:
      case _Cue.reverseCut:
      case _Cue.spiralCut:
        if (fx == _Cue.spiralCut) {
          for (int j = 0; j < 72; j++) {
            final f = j / 72;
            rim(o, 298 * f * u, 1, 8 * f + t * 3, .15, 1 + 5 * f);
          }
        } else {
          final back = fx == _Cue.reverseCut;
          final angle = back ? 1.65 - u * 2.4 : -1 + u * 1.54;
          slash(
            angle,
            o,
            405 * reach,
            fx == _Cue.sickleCut ? 41 : 8,
            bend: back ? 317 : -387,
          );
          slash(angle, o, 431 * reach, 2, bend: back ? 354 : -423, hue: color);
        }
      case _Cue.voidCut:
      case _Cue.seam:
        final w = fx == _Cue.seam ? 86 * pulse : 32 * pulse;
        slash(0, o, 1200 * reach, w, hue: black);
        for (int s in [-1, 1]) {
          slash(0, o, 1100 * reach, 2.3, bend: s * w, hue: color);
        }
      case _Cue.needle:
        final tip = Offset(-290 + 631 * u, 0);
        slash(0, tip - const Offset(264, 0), 307, 3.2);
        for (int side in [-1, 1]) {
          slash(side * .13, tip - Offset(62, side * 8.0), 75, 4.2, hue: color);
        }
        rim(o, 22 + 39 * u, 1.95, -1.4, 2.8, 2, power: 1 - t);
      case _Cue.foldCut:
        for (int j = 0; j < 5; j++) {
          slash(
            j.isEven ? .35 : -.35,
            Offset((j - 2) * 211.0, 0),
            154 * reach,
            4,
          );
        }
      default:
        break;
    }
  }
}
