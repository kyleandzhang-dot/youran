part of 'procedural_skill_vfx.dart';

/// Map a single replayable clock to a pose that stays exactly on the hit
/// keyframe. No delayed callback can unfreeze a later replay.
class _PreviewClock extends Animatable<double> {
  _PreviewClock(this.drawing);
  final SkillDrawing drawing;
  int get hold => drawing.self ? 0 : drawing.freezeMs ?? 0;
  int get total => drawing.playbackMs + hold;

  @override
  double transform(double t) {
    final ms = t * total;
    final contact = drawing.impact * drawing.playbackMs;
    if (ms < contact) return ms / drawing.playbackMs;
    if (ms <= contact + hold) return drawing.impact;
    return ((ms - hold) / drawing.playbackMs).clamp(0.0, 1.0);
  }
}

Widget _previewStage(
  SkillDrawing d,
  Animation<double> clock,
  Size size,
  Offset caster,
  Offset target,
) {
  final shots = d.shots!;
  final cinema = shots.cinema;
  final time = d.secondsAt(clock.value);
  final h = math.min(size.height * .56, size.width * .36);
  BattlePose sample(double t) => shots.sample(
    t,
    size: size,
    caster: caster,
    target: target,
    landed: true,
    self: d.self,
    casterHeight: h,
    targetHeight: h,
  );
  final pose = sample(time);
  final from = caster + pose.move;
  final to = d.self ? from : target + pose.recoil;
  final age = shots.sceneTime(time) - shots.hit;
  Widget figure(bool enemy) {
    final pos = enemy ? to : from;
    final body = CustomPaint(painter: _DuelSilhouette(enemy, age));
    return Positioned(
      left: pos.dx - h * .5,
      top: pos.dy - h * .5,
      width: h,
      height: h,
      child: enemy
          ? body
          : cinema?.trails(body, pose, sample, time, size.width) ??
                pose.actor(body),
    );
  }

  final stage = Stack(
    fit: StackFit.expand,
    clipBehavior: Clip.none,
    children: [
      const RepaintBoundary(child: CustomPaint(painter: _MoonRidge())),
      figure(false),
      if (!d.self) figure(true),
      CustomPaint(painter: SkillDrawingPainter(d, clock, from, to)),
    ],
  );
  final scene = d.feedbackFrame(stage, time, size, from, to);
  return pose.frame(
    d.self || cinema == null
        ? scene
        : cinema.impact(scene, time, size, to, false, d.cinemaAccent),
  );
}

class _MoonRidge extends CustomPainter {
  const _MoonRidge();
  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final p = Paint();
    c.drawRect(
      Offset.zero & s,
      p
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xff040819),
            Color(0xff23466b),
            Color(0xff0c1626),
            Color(0xff050814),
          ],
          stops: [0, .61, .78, 1],
        ).createShader(Offset.zero & s),
    );
    p.shader = null;
    final moon = Offset(w * .49, h * .26);
    c.drawCircle(
      moon,
      h * .28,
      p
        ..shader = const RadialGradient(
          colors: [Color(0x9988dbff), Color(0x002474ff)],
        ).createShader(Rect.fromCircle(center: moon, radius: h * .28)),
    );
    p.shader = null;
    c.drawCircle(moon, h * .073, p..color = const Color(0xffcff3ff));
    for (int i = 0; i < 64; i++) {
      c.drawCircle(
        Offset((i * 71 % 101) * w / 101, (i * 47 % 109) * h / 210),
        h * (.001 + i % 3 * .0008),
        p..color = const Color(0x9986c9ff),
      );
    }
    for (int j = 0; j < 3; j++) {
      final path = Path()..moveTo(0, h * .8);
      for (int i = 0; i <= 100; i++) {
        final y =
            .49 +
            .1 * j +
            .085 * math.sin(i * .16 + j * 5) +
            .04 * math.sin(i * .49 + j) +
            .013 * math.sin(i * 2.1);
        path.lineTo(w * i / 100, h * y);
      }
      path.lineTo(w, h * .8);
      c.drawPath(
        path..close(),
        p
          ..color = [
            const Color(0xff1c3657),
            const Color(0xff12233c),
            const Color(0xff080f20),
          ][j],
      );
    }
    for (int i = 0; i < 36; i++) {
      final a = Offset(
        w * (i * 31 % 37) / 37,
        h * (.80 + .0055 * (i * 17 % 36)),
      );
      c.drawLine(
        a,
        a + Offset(w * (.02 + .018 * (i % 6)), 0),
        p
          ..strokeWidth = h * .002
          ..color = const Color(0x485e9dc3),
      );
    }
  }

  @override
  bool shouldRepaint(_MoonRidge old) => false;
}

/// Original cutout sparring figures for skill cards with no battle portraits.
class _DuelSilhouette extends CustomPainter {
  const _DuelSilhouette(this.enemy, this.age);
  final bool enemy;
  final double age;
  @override
  void paint(Canvas c, Size size) {
    c.save();
    c.translate(size.width / 2, size.height / 2);
    final scale = size.height / 100;
    c.scale(enemy ? -scale : scale, scale);
    final light = enemy ? const Color(0xffffa06a) : const Color(0xff83f3ff);
    final mid = enemy ? const Color(0xff8f3437) : const Color(0xff17658a);
    const ink = Color(0xff070b19);
    final pen = Paint()..strokeJoin = StrokeJoin.round;
    void poly(List<double> pts, Color color, {double rim = 0}) {
      final p = Path()..moveTo(pts[0], pts[1]);
      for (int i = 2; i < pts.length; i += 2) {
        p.lineTo(pts[i], pts[i + 1]);
      }
      p.close();
      c.drawPath(
        p,
        pen
          ..style = PaintingStyle.fill
          ..color = color,
      );
      if (rim > 0) {
        c.drawPath(
          p,
          pen
            ..style = PaintingStyle.stroke
            ..strokeWidth = rim
            ..color = light,
        );
      }
    }

    final recoil = enemy && age >= 0
        ? math.sin(math.pi * (age / .52).clamp(0, 1))
        : 0.0;
    c.rotate(-.29 * recoil);
    final flutter = math.sin(7 * age) * 4;
    poly(
      [
        -6,
        -23,
        -44,
        -18 + flutter,
        -63,
        -26,
        -52,
        -14,
        -31,
        -12 + flutter,
        -14,
        -9,
      ],
      mid,
      rim: .6,
    );
    poly(
      [
        -6,
        9,
        -22,
        30,
        -29,
        45,
        -37,
        49,
        -20,
        49,
        -13,
        34,
        5,
        17,
        12,
        32,
        16,
        49,
        31,
        49,
        21,
        43,
        20,
        26,
        9,
        5,
      ],
      ink,
      rim: .8,
    );
    poly(
      [
        -10,
        -22,
        -21,
        4,
        -48,
        24,
        -30,
        22,
        -41,
        37,
        -18,
        28,
        -4,
        15,
        9,
        25,
        18,
        20,
        9,
        0,
        15,
        -17,
        4,
        -26,
      ],
      ink,
      rim: 1,
    );
    poly([-12, -17, -8, 0, -32, 26, -10, 16, 2, -1, 12, -20, 1, -14], mid);
    poly([-10, -5, 11, -2, 10, 2, -12, 0], light);
    poly(
      [
        -10,
        -23,
        -18,
        -29,
        -12,
        -38,
        -22,
        -38,
        -8,
        -44,
        -9,
        -49,
        6,
        -44,
        13,
        -35,
        9,
        -35,
        10,
        -27,
        4,
        -22,
      ],
      ink,
      rim: 1,
    );
    poly([-13, -38, -4, -44, 7, -41, 13, -36, 2, -40, -5, -35], light);
    poly([3, -32, 11, -33, 5, -30], light);
    poly([-8, -24, 8, -24, 17, -20, 12, -15, -5, -19, -17, -14], mid, rim: .7);
    final slash = enemy ? .0 : ((age + .19) / .22).clamp(0.0, 1.0);
    c.translate(7, -15);
    c.rotate(enemy ? -.42 : -.94 + 1.37 * slash);
    poly([-4, -5, 6, -3, 14, 4, 26, 2, 26, 7, 10, 11, -3, 5], ink, rim: .8);
    c.translate(24, 4);
    c.rotate(-.34);
    poly([-9, -1, 5, -1, 5, -7, 7, -7, 7, 7, 5, 7, 5, 1, -9, 1], light);
    poly(
      [7, -1, 47, -2, 65, -6, 57, -2, 40, 1, 7, 2],
      const Color(0xffedfaff),
      rim: .7,
    );
    c.restore();
  }

  @override
  bool shouldRepaint(_DuelSilhouette old) =>
      age != old.age || enemy != old.enemy;
}
