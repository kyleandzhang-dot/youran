import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_shared.dart';

/// Keep a world's artwork consistent between the drawer, the shelf and detail.
class WorldCover extends StatelessWidget {
  const WorldCover({
    super.key,
    required this.title,
    required this.url,
    required this.pixelWidth,
    this.fit = BoxFit.cover,
  });
  final String title;
  final String url;
  final int pixelWidth;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final landscape = RepaintBoundary(
      child: CustomPaint(
        painter: _Landscape(title),
        child: const SizedBox.expand(),
      ),
    );
    final source = url.trim();
    if (source.isEmpty) return landscape;
    Widget onFrame(BuildContext context, Widget image, int? frame, bool sync) =>
        frame == null ? landscape : image;
    Widget original() => Image.network(
      source,
      fit: fit,
      frameBuilder: onFrame,
      errorBuilder: (_, __, ___) => landscape,
    );
    if (source.startsWith('assets/')) {
      return Image.asset(
        source,
        fit: fit,
        frameBuilder: onFrame,
        errorBuilder: (_, __, ___) => landscape,
      );
    }
    final resized = CdnUtil.resize(source, width: pixelWidth);
    if (resized == source) return original();
    return Image.network(
      resized,
      fit: fit,
      frameBuilder: onFrame,
      errorBuilder: (_, __, ___) => original(),
    );
  }
}

// Layered ink landscapes, seeded by title so a missing image never changes
// on rebuild. Paint directly at the cover's size, including square thumbnails.
class _Landscape extends CustomPainter {
  const _Landscape(this.title);
  final String title;
  static const palettes = [
    [Color(0xff284254), Color(0xffdcbd98), Color(0xff122735)],
    [Color(0xff654c54), Color(0xffefa875), Color(0xff2b1f2a)],
    [Color(0xff2f5553), Color(0xffd1d2af), Color(0xff102629)],
    [Color(0xff373955), Color(0xffcea9a4), Color(0xff15182b)],
    [Color(0xff426078), Color(0xffbbd7df), Color(0xff142332)],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final seed = title.runes.fold<int>(17, (n, c) => (n * 31 + c) & 0x7fffffff);
    final random = math.Random(seed);
    final rand = random.nextDouble;
    final scene = seed % 8;
    final city = scene == 3 || scene == 6;
    final coast = scene == 1 || scene == 4;
    final colors = palettes[scene % palettes.length];
    final sky = colors[0], mist = colors[1], ink = colors[2];
    final w = size.width, h = size.height, unit = size.shortestSide;
    if (size.isEmpty) return;
    final tiny = unit < 80;
    final horizon = h * .63;
    final sun = Offset(w * (.38 + rand() * .38), h * (.21 + rand() * .13));
    final paint = Paint();
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawPaint(
      paint
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [sky, mist, mist, sky],
          stops: const [0, .52, .63, 1],
        ).createShader(Offset.zero & size),
    );
    paint.shader = null;
    const light = Color(0xffffebc5);
    if (coast || city) {
      canvas.drawCircle(
        sun,
        unit * (coast ? .091 : .045),
        paint..color = light,
      );
    } else {
      for (int i = 0; i < 80; i++) {
        canvas.drawCircle(
          Offset(rand() * w, rand() * h * .34),
          unit * rand() * .003,
          paint..color = const Color(0xafffffff),
        );
      }
    }
    for (var i = 0; i < 24; i++) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(rand() * w, rand() * h * .45),
          width: rand() * w * .48,
          height: rand() * h * .012,
        ),
        paint..color = const Color(0x19fff6df),
      );
    }
    // Receding ridges fading into the lake.
    for (var layer = 0; layer < 4; layer++) {
      final phase = rand() * 6;
      final path = Path()..moveTo(0, horizon);
      double noise = 0;
      for (int i = 0; i <= 160; i++) {
        final t = i / 160;
        noise = noise * .84 + (rand() - .5) * .022;
        final rise =
            .24 -
            layer * .054 +
            (t - sun.dx / w).abs() * .32 +
            math.sin(phase + t * 9) * .065 +
            math.cos(phase + t * 23) * .024 +
            noise;
        path.lineTo(t * w, horizon - h * math.max(.005, rise));
      }
      path.lineTo(w, horizon);
      final shade = Color.lerp(mist, ink, .22 + layer * .19)!;
      paint.shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [shade, Color.lerp(shade, mist, .36)!],
      ).createShader(path.getBounds());
      canvas.drawPath(path, paint);
      paint.shader = null;
    }
    for (int i = 0; i < (tiny ? 35 : 220); i++) {
      final t = rand();
      final x = i.isEven
          ? sun.dx + (rand() - .5) * unit * (.14 + t * .3)
          : rand() * w;
      final y = horizon + t * h * .37;
      canvas.drawRect(
        Rect.fromLTWH(x, y, rand() * unit * .09, unit * .003),
        paint
          ..color = i.isEven
              ? const Color(0x99fff0cd)
              : const Color(0x4430414b),
      );
    }
    if (city) {
      // Dusk rooftops and overhead lines.
      for (int layer = 0; layer < 3; layer++) {
        final color = Color.lerp(mist, ink, .58 + .21 * layer)!;
        double x = -unit * .05;
        while (x < w && unit > 0) {
          final width = unit * (.05 + rand() * .13);
          final y = h * (.54 + layer * .15 - rand() * .23);
          canvas.drawRect(
            Rect.fromLTRB(x, y, x + width, h),
            paint..color = color,
          );
          canvas.drawRect(
            Rect.fromLTWH(
              x + width * .15,
              y - unit * .024,
              width * .4,
              unit * .03,
            ),
            paint,
          );
          for (int i = 0; i < 4; i++) {
            for (int j = 0; j < 5; j++) {
              if (rand() < .29)
                canvas.drawRect(
                  Rect.fromLTWH(
                    x + width * (.1 + .21 * i),
                    y + unit * (.017 + j * .033),
                    width * .105,
                    unit * .012,
                  ),
                  paint..color = const Color(0xc5ffdaa0),
                );
            }
          }
          x += width - unit * .003;
        }
      }
      final pole = Offset(.8 * w, h * .21);
      canvas.drawRect(
        Rect.fromLTWH(pole.dx, pole.dy, unit * .021, h),
        paint..color = ink,
      );
      for (int i = 0; i < 3; i++) {
        final y = pole.dy + unit * (.026 + i * .047);
        canvas.drawRect(
          Rect.fromLTWH(pole.dx - unit * .09, y, unit * .2, unit * .009),
          paint,
        );
        canvas.drawPath(
          Path()
            ..moveTo(0, h * (.04 + i * .061))
            ..quadraticBezierTo(.38 * w, y + h * .21, pole.dx, y)
            ..lineTo(w, y - h * .09),
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = unit * .003,
        );
        paint.style = PaintingStyle.fill;
      }
    } else if (coast) {
      for (int i = 0; i < 3; i++) {
        final x = w * (.44 + i * .14), y = h * (.67 + i * .04);
        final r = unit * (.05 + i * .026);
        canvas.drawPath(
          Path()
            ..moveTo(x, y)
            ..lineTo(x, y - r)
            ..lineTo(x - r * .45, y)
            ..close()
            ..moveTo(x + r * .04, y - r * .77)
            ..lineTo(x + r * .04, y)
            ..lineTo(x + r * .34, y)
            ..close(),
          paint..color = light,
        );
        canvas.drawPath(
          Path()
            ..moveTo(x - r * .58, y + r * .04)
            ..lineTo(x + r * .46, y + r * .04)
            ..lineTo(x + r * .29, y + r * .17)
            ..lineTo(x - r * .4, y + r * .17)
            ..close(),
          paint..color = ink,
        );
      }
    } else {
      // A wooded bank at either edge.
      for (final left in [true, false]) {
        final reach = (.2 + rand() * .24) * w;
        final slope = .14 + rand() * .22;
        final path = Path()..moveTo(left ? 0 : w, h);
        for (int i = 0; i <= 52; i++) {
          final t = i / 52;
          final x = left ? t * reach : w - t * reach;
          final y =
              h *
              (.79 +
                  .23 * t * t * t -
                  slope * (1 - t) * (1 - t) +
                  rand() * .012);
          path.lineTo(x, y);
          final height = unit * (.02 + rand() * .29) * (1 - t);
          final tree = Path()..moveTo(x, y - height);
          for (final side in [-1, 1]) {
            tree.moveTo(x, y - height);
            for (int j = 1; j <= 9; j++) {
              final dx = side * height * j * .019;
              tree.lineTo(x + dx, y - height * (1 - j / 9));
              tree.lineTo(x + dx * .45, y - height * (1 - j / 9 + .025));
            }
            tree.lineTo(x, y + height * .1);
            tree.close();
          }
          canvas.drawPath(tree, paint..color = ink);
        }
        path.lineTo(left ? reach : w - reach, h);
        canvas.drawPath(path, paint..color = ink);
      }
    }
    if (!tiny && coast) {
      for (int i = 0; i < 5; i++) {
        final x = sun.dx - unit * (.13 + rand() * .26),
            y = h * (.13 + rand() * .14);
        final r = unit * (.009 + rand() * .012);
        canvas.drawPath(
          Path()
            ..moveTo(x - r, y - r * .25)
            ..quadraticBezierTo(x - r * .4, y - r * .3, x, y)
            ..quadraticBezierTo(x + r * .4, y - r * .65, x + r, y - r * .52)
            ..lineTo(x, y + r * .26)
            ..close(),
          paint..color = ink,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Landscape oldDelegate) => title != oldDelegate.title;
}
