part of 'procedural_skill_vfx.dart';

// World-space routes use the live actors. Local orbits use the selected
// anchor. Positive horizontal offsets always follow the caster's facing.
enum SkillPath {
  swift,
  homing,
  lob,
  skim,
  sine,
  helix,
  zigzag,
  skip,
  crescent,
  curve,
  drawBack,
  pierce,
  hook,
  loft,
  ground,
  underground,
  stair,
  phase,
  flutter,
  torpedo,
  boomerang,
  shuttle,
  recall,
  loopBack,
  figureEight,
  drain,
  siphon,
  reelIn,
  rebound,
  ricochetAim,
  orbitFlat,
  satellite,
  vortex,
  spiralOut,
  bloomOrbit,
  pendulum,
  infinity,
  drop,
  meteorDive,
  geyserRise,
  levitate,
  coilUp,
  coilDown,
  pulseIn,
  quake,
  scytheArc,
  rainFall,
  bounce,
  squareOrbit,
  collapseFold;

  Offset sample(
    double t,
    Offset caster,
    Offset target,
    Offset anchor,
    double unit,
    bool reverse,
  ) {
    const tau = math.pi * 2;
    double sin(double cycles) => math.sin(tau * cycles * t);
    double cos(double cycles) => math.cos(tau * cycles * t);
    double zig(double cycles, [double shift = 0]) =>
        1 - 4 * (((t * cycles + shift + .25) % 1) - .5).abs();
    double pow(double base, int exp) => math.pow(base, exp).toDouble();
    final u = t * t * (3 - 2 * t), s = sin(.5), w = sin(1), h = 4 * t * (1 - t);
    Offset flight(double k, [double y = 0]) =>
        Offset.lerp(caster, target, k)! + Offset(0, y * unit);
    Offset local(double x, double y) =>
        anchor + Offset(reverse ? -x : x, y) * unit;
    return switch (this) {
      SkillPath.swift => flight(t * t), // 直线加速
      SkillPath.homing => flight(u, -136 * s * (1 - t)), // 追踪折向
      SkillPath.lob => flight(t, -220 * h), // 高抛弧线
      SkillPath.skim => flight(t, 96 * h), // 低空掠射
      SkillPath.sine => flight(t, 70 * w), // 波浪穿行
      SkillPath.helix => flight(
        t + 0.035 * s * sin(3),
        92 * s * cos(3),
      ), // 螺旋飞行
      SkillPath.zigzag => flight(t, 72 * zig(3) * s), // 闪电折线
      SkillPath.skip => flight(
        t,
        100 * s - 158 * sin(2).abs() * (1 - .6 * t),
      ), // 弹跳前进
      SkillPath.crescent => flight(u, -156 * s), // 半月绕袭
      SkillPath.curve => flight(u, 132 * w), // 反曲绕行
      SkillPath.drawBack => flight(t * t * (2 * t - 1), -50 * s), // 后拉弹射
      SkillPath.pierce => flight(t * 1.36), // 贯穿越身
      SkillPath.hook => flight(t + .38 * s, -76 * w), // 钩回穿刺
      SkillPath.loft => flight(1 - (1 - t) * (1 - t), -200 * h * t), // 挑飞下劈
      SkillPath.ground => flight(t, 169 - 12 * sin(4).abs()), // 沿地蔓延
      SkillPath.underground => flight(u, 245 * s), // 地底突袭
      SkillPath.stair => flight(
        t - .041 * sin(3),
        -105 * s + 26 * sin(3),
      ), // 阶梯跃进
      SkillPath.phase => flight(
        (t * 4).floor() / 4 + .25 * pow((t * 4) % 1, 6),
        44 * w,
      ), // 分段瞬移
      SkillPath.flutter => flight(
        t + 0.055 * sin(2),
        -152 * (1 - t) + 35 * sin(4),
      ), // 飘叶缓落
      SkillPath.torpedo => flight(pow(t, 4), 18 * sin(5) * s), // 蓄力突进
      SkillPath.boomerang => flight(h, -110 * w), // 回旋返回
      SkillPath.shuttle => flight(.5 - .5 * cos(2), -66 * sin(2)), // 往返穿梭
      SkillPath.recall => flight(1 - (1 - 2 * t).abs()), // 原路折返
      SkillPath.loopBack => flight(1.22 * s, -100 * w), // 绕背折返
      SkillPath.figureEight => flight(.5 - .5 * cos(1), 94 * sin(2)), // 双端八字
      SkillPath.drain => flight(1 - u, -84 * s), // 反向汲取
      SkillPath.siphon => flight(1 - t, s * 78 * sin(2)), // 螺旋吸收
      SkillPath.reelIn => flight(1 - t * t, 45 * h), // 回收牵引
      SkillPath.rebound => flight(
        t < .6 ? t / .6 : 1 - (t - .6) * .85,
        t < .6 ? 0 : -140 * math.sin(math.pi * (t - .6) / .4),
      ), // 击中弹开
      SkillPath.ricochetAim => flight(
        t,
        -198 * (1 - (t * 2 - 1).abs()),
      ), // 折射命中
      SkillPath.orbitFlat => local(165 * cos(1), 61 * w), // 平面环绕
      SkillPath.satellite => local(146 * cos(2), 146 * sin(2)), // 卫星环绕
      SkillPath.vortex => local(
        220 * (1 - t) * cos(2),
        196 * (1 - t) * sin(2),
      ), // 旋涡收束
      SkillPath.spiralOut => local(220 * t * cos(2), 196 * t * sin(2)), // 旋转扩散
      SkillPath.bloomOrbit => local(
        162 * cos(3) * cos(1),
        162 * cos(3) * w,
      ), // 花瓣环舞
      SkillPath.pendulum => local(182 * w, 84 * (1 - cos(2))), // 钟摆横扫
      SkillPath.infinity => local(182 * w, 89 * sin(2)), // 无穷回环
      SkillPath.drop => local(0, -375 * (1 - t * t)), // 高空坠落
      SkillPath.meteorDive => local(-304 * (1 - t), -340 * (1 - t * t)), // 斜向陨落
      SkillPath.geyserRise => local(0, 188 - 405 * u), // 破土升起
      SkillPath.levitate => local(24 * w, -90 * s), // 浮空悬停
      SkillPath.coilUp => local(112 * sin(2), 195 - 405 * t), // 盘旋升天
      SkillPath.coilDown => local(
        105 * sin(2) * (1 - t),
        -323 * (1 - t),
      ), // 盘旋降临
      SkillPath.pulseIn => local(
        0,
        -206 * (1 - t) * (1 - .26 * sin(3)),
      ), // 呼吸聚拢
      SkillPath.quake => local(
        77 * sin(6) * (1 - t),
        39 * cos(7) * (1 - t),
      ), // 震颤衰减
      SkillPath.scytheArc => local(-200 * cos(.5), -155 * s), // 镰弧收割
      SkillPath.rainFall => local(
        -149 + 298 * t + 36 * w,
        -248 + 475 * t,
      ), // 风吹斜落
      SkillPath.bounce => local(
        0,
        171 - 360 * sin(1.5).abs() * (1 - t),
      ), // 落地反弹
      SkillPath.squareOrbit => local(146 * zig(1), 146 * zig(1, .25)), // 方形环绕
      SkillPath.collapseFold => local(
        208 * zig(3) * (1 - t),
        -198 * (1 - t),
      ), // 折线聚拢
    };
  }
}

enum _Mark {
  sparkCore,
  leech,
  bleeding,
  bandage,
  repair,
  cleanse,
  rally,
  silence,
  sleep,
  daze,
  armorBreak,
  shackle,
  poison,
  burnMark,
  frozen,
  shockMark,
  regen,
  slow,
  haste,
  focusMark,
}

final skillMarkNames = List.unmodifiable(_Mark.values.map((e) => e.name));

// Each mark is a short animation of a combat state, independent of turn logic.
extension _StatusArt on _ContactArt {
  void mark(_Mark kind) {
    const tau = math.pi * 2, o = Offset.zero;
    final core = pen(light, .98, 3), glow = pen(color, .63, 7);
    void line(Offset a, Offset b, [double width = 3]) {
      c.drawLine(a, b, pen(color, .28, width * 3));
      c.drawLine(a, b, pen(light, .93, width));
    }

    void segment(double radius, double a, double span, [double width = 4]) {
      c.drawArc(
        Rect.fromCircle(center: o, radius: radius),
        a,
        span,
        false,
        pen(color, .88, width),
      );
      c.drawArc(
        Rect.fromCircle(center: o, radius: radius),
        a,
        span,
        false,
        pen(light, .97, 1.6),
      );
    }

    switch (kind) {
      case _Mark.sparkCore:
        for (final r in [38.0, 23.0, 13.0, 7.0]) {
          c.drawCircle(
            o,
            r * (.82 + .18 * pulse),
            pen(r < 10 ? light : color, r < 10 ? 1 : 9 / r),
          );
        }
        slash(0, o, 54, 3);
        slash(1.57, o, 26, 2);
      case _Mark.leech:
        for (int i = 0; i < 9; i++) {
          final p = polar(i * 2.4 + tau * t, (i * 5.2 + 2) * pulse);
          c.drawCircle(p, 16 - i * .9, pen(color, .3));
          c.drawCircle(p, 9 - i * .65, pen(color, .98));
          c.drawCircle(p - const Offset(2, 2), 2.6, pen(light, .96));
        }
      case _Mark.bleeding:
        slash(-.4, o, 103, 9, hue: color);
        for (int i = 0; i < 11; i++) {
          final x = (seed(i) - .5) * 132;
          final p = Offset(x, 235 * t * t * (.18 + seed(20 + i)) - .42 * x);
          c.drawLine(p, p - Offset(0, 8 + 32 * pulse), pen(color, .82, 6));
          c.drawCircle(p, 5, pen(color, 1));
        }
      case _Mark.bandage:
        for (int i = 0; i < 5; i++) {
          final k = ((t - i * .1) * 3).clamp(0.0, 1.0);
          final y = 75.0 - i * 34;
          if (k > 0) {
            rotate(i.isEven ? -.19 : .15, Offset(0, y), () {
              final band = Rect.fromLTWH(-100, -15, 200 * k, 30);
              c.drawRect(band, pen(light, .76));
              c.drawRect(band, pen(color, .95, 2));
              c.drawLine(band.topRight, band.bottomRight, core);
            });
          }
        }
      case _Mark.repair:
        for (int i = 0; i < 42; i++) {
          final k = ((t - seed(i) * .48) * 3.2).clamp(0.0, 1.0);
          final p =
              Offset((i % 6 - 2.5) * 29, (i ~/ 6 - 3) * 29.0) +
              polar(i * 2.4, 158 * (1 - k));
          final tile = Rect.fromCenter(center: p, width: 23, height: 23);
          c.drawRect(tile, pen(color, .72 - k * .52));
          c.drawRect(tile, pen(light, .72 - k * .5, 1.6));
        }
        slash(0, Offset(0, 144 - 288 * t), 172, 7);
      case _Mark.cleanse:
        for (int i = 0; i < 3; i++) {
          final k = (t + i / 3) % 1;
          rim(
            Offset(0, 158 - 340 * k),
            146 + 35 * math.sin(k * math.pi),
            .22,
            i * 2 + tau * t,
            5.15,
            5,
            power: math.sin(math.pi * k),
          );
        }
        for (int i = 0; i < 17; i++) {
          final p = polar(i * 2.4, 50 + u * 138) - Offset(0, t * t * 114);
          slash(-1.2, p, 13, 3);
        }
      case _Mark.rally:
      case _Mark.haste:
      case _Mark.slow:
        final horizontal = kind == _Mark.haste;
        c.rotate(
          horizontal
              ? math.pi / 2
              : kind == _Mark.slow
              ? math.pi
              : 0,
        );
        for (int i = 0; i < 3; i++) {
          final p = Offset(0, 145 - 220 * u + 50 * i);
          line(p - const Offset(66, -34), p, 5);
          line(p, p + const Offset(66, 34), 5);
        }
        if (horizontal) {
          for (int i = 0; i < 9; i++) {
            slash(
              math.pi / 2,
              Offset(i * 29 - 113.0, 160 - 170 * t + 55 * seed(i)),
              93,
              3,
            );
          }
        }
      case _Mark.silence:
        segment(90 * u, t, tau, 9);
        for (int j = -4; j <= 4; j++) {
          final h = 6 + 49 * (1 - u) * math.cos(j + 8 * t).abs();
          line(Offset(j * 13.0, -h), Offset(j * 13.0, h));
        }
        slash(-.86, o, 130 * u, 11);
      case _Mark.sleep:
        final pivot = Offset(0, -120);
        final p = pivot + polar(math.pi / 2 + .72 * math.sin(tau * t), 180);
        c.drawLine(pivot, p, core);
        c.drawCircle(p, 34, glow);
        c.drawCircle(p, 24, pen(light, .84));
        c.drawArc(
          Rect.fromCircle(center: pivot, radius: 180),
          .76,
          1.62,
          false,
          pen(color, .6, 3),
        );
      case _Mark.daze:
        rim(const Offset(0, -127), 121, .27, 3 * t, 5.6, 3);
        for (int i = 0; i < 4; i++) {
          final p = polar(t * tau + i * 1.57, 120);
          final q = Offset(p.dx, -127 + .27 * p.dy);
          slash(t, q, 23, 6);
          slash(t + 1.57, q, 22, 5);
        }
      case _Mark.armorBreak:
      case _Mark.frozen:
        final breaking = kind == _Mark.armorBreak;
        for (int i = 0; i < 12; i++) {
          final a = i * tau / 12;
          final d = breaking ? u * (45 + seed(i) * 103) : (1 - u) * 148;
          final delta = polar(a, d) + Offset(0, breaking ? 129 * t * t : 0);
          final p = delta + polar(a, breaking ? 22 : 34);
          final q = delta + polar(a - .24, 113);
          final r = delta + polar(a + .22, 104 + 61 * seed(i));
          final facet = Path()
            ..moveTo(p.dx, p.dy)
            ..lineTo(q.dx, q.dy)
            ..lineTo(r.dx, r.dy)
            ..close();
          c.drawPath(facet, pen(color, .29 + .41 * seed(i + 12)));
          c.drawPath(facet, pen(light, .87, 2));
        }
      case _Mark.shackle:
        for (int i = -1; i <= 1; i++) {
          rotate(i * .41, o, () {
            for (int j = -5; j <= 5; j++) {
              c.drawOval(
                Rect.fromCenter(
                  center: Offset(j * (28 + 19 * (1 - u)), i * 41.0),
                  width: 42,
                  height: j.isEven ? 22 : 9,
                ),
                glow,
              );
            }
          });
        }
      case _Mark.poison:
        for (int i = 0; i < 28; i++) {
          final k = (t + seed(i)) % 1;
          final p = Offset(
            188 * (seed(i + 22) - .5) + 17 * math.sin(k * tau),
            156 - 320 * k,
          );
          final r = math.sin(k * math.pi) * (6 + 19 * seed(i + 5));
          c.drawCircle(p, r, pen(color, .57));
          c.drawCircle(p, r, pen(light, .72, 2));
        }
      case _Mark.burnMark:
        for (int i = 0; i < 17; i++) {
          final p = polar(i * 2.4, 94 * pulse);
          final h = 60 + 113 * seed(i) * pulse;
          slash(
            -1.55,
            p - Offset(0, h * .45),
            h * .68,
            19,
            bend: 57 * math.sin(t * tau + i),
            hue: color,
          );
          slash(-1.55, p, h * .25, 6);
        }
      case _Mark.shockMark:
        for (int i = 0; i < 6; i++) {
          var p = polar(i * 1.05, 51);
          for (int j = 1; j < 8; j++) {
            final q = polar(
              i * 1.05 + .23 * math.sin(j * 43 + i + 31 * t),
              51 + 18 * j.toDouble(),
            );
            line(p, q, 2.4);
            p = q;
          }
        }
      case _Mark.regen:
        for (int i = 0; i < 8; i++) {
          final k = (t + i * .125) % 1;
          final p = Offset(223 * (seed(i) - .5), 172 - 341 * k);
          final r = 20 * math.sin(k * math.pi);
          c.drawRect(
            Rect.fromCenter(center: p, width: r * 2, height: r * .58),
            pen(color, .93),
          );
          c.drawRect(
            Rect.fromCenter(center: p, width: r * .58, height: r * 2),
            pen(light, .93),
          );
        }
      case _Mark.focusMark:
        for (int i = 0; i < 4; i++) {
          final a = i * 1.571 + .68 * u;
          segment(69 + 120 * (1 - u), a, .98, 8);
          line(polar(a + .49, 95), polar(a + .49, 125));
        }
        c.drawCircle(o, 11 * pulse, core);
    }
  }
}
