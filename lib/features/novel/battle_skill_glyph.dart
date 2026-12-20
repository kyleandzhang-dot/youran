part of 'novel_battle_page.dart';

// Draw at card size so fine silhouettes stay crisp at different pixel ratios.
class _SkillGlyph extends CustomPainter {
  _SkillGlyph(this.type, this.name, this.ink);
  final String type, name;
  final Color ink;

  String get symbol {
    if (name == '休整') return 'rest';
    if (type != 'direct' || name == '普通攻击') return type;
    if (name.contains('冰') || name.contains('霜')) return 'ice';
    if (name.contains('雷') || name.contains('电')) return 'energy';
    if (name.contains('火') || name.contains('焰')) return 'dot';
    if (name.contains('斩') || name.contains('刀') || name.contains('剑'))
      return 'slash';
    if (name.contains('射') || name.contains('箭') || name.contains('狙'))
      return 'expose';
    return 'impact';
  }

  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 24);
    final stroke = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 1.85;
    final fill = Paint()..color = ink;
    const center = Offset(12, 12);
    void line(double x, double y, double a, double b) =>
        c.drawLine(Offset(x, y), Offset(a, b), stroke);
    void shape(List<double> p, {bool solid = true}) {
      final path = Path()..moveTo(p[0], p[1]);
      for (int i = 2; i < p.length; i += 2) {
        path.lineTo(p[i], p[i + 1]);
      }
      c.drawPath(path..close(), solid ? fill : stroke);
    }

    void radial(int n, void Function() draw) {
      c.save();
      for (int i = 0; i < n; i++) {
        draw();
        c.translate(12, 12);
        c.rotate(2 * math.pi / n);
        c.translate(-12, -12);
      }
      c.restore();
    }

    switch (symbol) {
      case 'journal':
        // A cut crystal and three strokes of an open entry.
        shape([1, 12, 5, 6, 9, 12, 5, 18]);
        line(11, 6, 22, 6);
        line(12, 12, 20, 12);
        line(11, 18, 17, 18);
      case 'direct':
        shape([7, 13, 16, 4, 22, 2, 20, 8, 11, 17, 10, 15, 18, 7, 9, 14]);
        line(5, 12, 12, 19);
        line(8, 16, 3, 21);
        line(2, 20, 4, 22);
      case 'rest':
        c.drawPath(
          Path()
            ..moveTo(18, 3)
            ..cubicTo(6, 1, 2, 13, 9, 19)
            ..cubicTo(14, 23, 21, 20, 22, 14)
            ..cubicTo(13, 18, 9, 7, 18, 3),
          fill,
        );
        shape([19, 4, 20, 7, 23, 8, 20, 9, 19, 12, 18, 9, 15, 8, 18, 7]);
      case 'guard':
        shape([
          12,
          2,
          21,
          6,
          20,
          13,
          17,
          18,
          12,
          22,
          7,
          18,
          4,
          13,
          3,
          6,
        ], solid: false);
        shape([12, 5, 18, 7.5, 17, 13, 15, 16, 12, 18.5]);
      case 'evade':
        shape([8, 3, 21, 12, 8, 21, 15, 12]);
        shape([2, 5, 12, 12, 2, 19, 7, 12]);
      case 'energy':
        shape([14, 1, 4, 14, 11, 14, 8, 23, 21, 9, 13, 9, 17, 1]);
      case 'slash':
        c.drawPath(
          Path()
            ..moveTo(1, 21)
            ..quadraticBezierTo(15, 15, 22, 1)
            ..quadraticBezierTo(20, 17, 1, 21),
          fill,
        );
        c.drawPath(
          Path()
            ..moveTo(9, 22)
            ..quadraticBezierTo(17, 20, 22, 10)
            ..quadraticBezierTo(21, 21, 9, 22),
          fill,
        );
        shape([7, 3, 8, 7, 12, 8, 8, 9, 7, 13, 6, 9, 2, 8, 6, 7]);
      case 'ice':
        radial(6, () {
          line(12, 2, 12, 12);
          line(9.6, 4.5, 12, 7);
          line(14.4, 4.5, 12, 7);
        });
      case 'dot':
        c.drawPath(
          Path()
            ..moveTo(11, 1)
            ..cubicTo(13, 8, 5, 9, 6, 5)
            ..cubicTo(0, 16, 6, 21, 11, 22)
            ..quadraticBezierTo(7, 18, 13, 12)
            ..quadraticBezierTo(17, 18, 14, 22)
            ..cubicTo(21, 20, 23, 12, 17, 7)
            ..lineTo(17, 11)
            ..quadraticBezierTo(16, 4, 11, 1),
          fill,
        );
      case 'heal':
        radial(4, () {
          shape([9, 3, 15, 3, 15, 8, 12, 11, 9, 8]);
        });
      case 'lifesteal':
        c.drawPath(
          Path()
            ..moveTo(12, 2)
            ..cubicTo(10, 6, 4, 11, 4, 14)
            ..arcToPoint(
              const Offset(20, 14),
              radius: const Radius.circular(8),
              clockwise: false,
            )
            ..quadraticBezierTo(20, 11, 12, 2),
          stroke,
        );
        line(12, 11, 12, 17);
        line(9, 14, 15, 14);
      case 'expose':
        c.drawCircle(center, 7, stroke);
        c.drawCircle(center, 2.3, fill);
        radial(4, () => line(12, 2, 12, 6));
      case 'counter':
        shape([
          2,
          10,
          12,
          2,
          12,
          7,
          18,
          8,
          21,
          11,
          22,
          19,
          18,
          14,
          12,
          13,
          12,
          18,
        ]);
      case 'stun':
        radial(4, () {
          shape([12, 1, 14, 9, 12, 11, 10, 9]);
          shape([4, 4, 9, 6, 9, 9, 6, 9]);
        });
      default:
        shape([
          21,
          2,
          15,
          11,
          20,
          13,
          13,
          14,
          12,
          22,
          9,
          16,
          2,
          21,
          7,
          13,
          2,
          10,
          10,
          10,
          11,
          3,
          13,
          8,
        ]);
    }
  }

  @override
  bool shouldRepaint(_SkillGlyph old) =>
      type != old.type || name != old.name || ink != old.ink;
}
