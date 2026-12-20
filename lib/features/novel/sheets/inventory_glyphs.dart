part of '../novel_sheets.dart';

enum _InventoryGlyph {
  life('生命'),
  energy('精力'),
  power('威力'),
  guard('防护'),
  aim('精准'),
  motion('机动'),
  burst('爆发'),
  capacity('携行'),
  skill('技能'),
  ability('天赋');

  const _InventoryGlyph(this.label);
  final String label;

  Widget icon({double size = 16, Color color = _inventoryAccent}) =>
      CustomPaint(size: Size.square(size), painter: _GlyphPainter(this, color));
}

/// Compact stats use silhouettes. Larger skill marks retain their outlines.
class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.glyph, this.color);
  final _InventoryGlyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final pen = Paint()
      ..color = color
      ..style =
          glyph == _InventoryGlyph.skill || glyph == _InventoryGlyph.ability
          ? PaintingStyle.stroke
          : PaintingStyle.fill
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path();
    switch (glyph) {
      case _InventoryGlyph.life:
        path
          ..moveTo(12, 21)
          ..cubicTo(8, 18, 2, 13, 2, 8.5)
          ..cubicTo(2, 3, 9, 1, 12, 6)
          ..cubicTo(15, 1, 22, 3, 22, 8.5)
          ..cubicTo(22, 13, 16, 18, 12, 21)
          ..close();
      case _InventoryGlyph.energy:
        path
          ..moveTo(15, 1)
          ..lineTo(3, 14)
          ..lineTo(10, 14)
          ..lineTo(8, 23)
          ..lineTo(21, 9)
          ..lineTo(14, 9)
          ..close();
      case _InventoryGlyph.power:
        path
          ..moveTo(9, 12)
          ..lineTo(18, 3)
          ..lineTo(22, 2)
          ..lineTo(21, 6)
          ..lineTo(12, 15)
          ..lineTo(16, 19)
          ..lineTo(13, 20)
          ..lineTo(9, 16)
          ..lineTo(4, 22)
          ..lineTo(2, 20)
          ..lineTo(8, 14)
          ..lineTo(4, 10)
          ..lineTo(5, 8)
          ..close();
      case _InventoryGlyph.guard:
        path
          ..fillType = PathFillType.evenOdd
          ..moveTo(12, 2)
          ..lineTo(21, 5)
          ..quadraticBezierTo(21, 17, 12, 22)
          ..quadraticBezierTo(3, 17, 3, 5)
          ..close()
          ..moveTo(12, 6)
          ..lineTo(17.5, 7.5)
          ..quadraticBezierTo(17, 14, 12, 18)
          ..close();
      case _InventoryGlyph.aim:
        path.fillType = PathFillType.evenOdd;
        for (final radius in [10.0, 7.0, 3.5]) {
          path.addOval(
            Rect.fromCircle(center: const Offset(12, 12), radius: radius),
          );
        }
      case _InventoryGlyph.motion:
        for (final x in [1.0, 11.0]) {
          path
            ..moveTo(x, 4)
            ..lineTo(x + 5, 4)
            ..lineTo(x + 12, 12)
            ..lineTo(x + 5, 20)
            ..lineTo(x, 20)
            ..lineTo(x + 7, 12)
            ..close();
        }
      case _InventoryGlyph.burst:
        path
          ..moveTo(12, 1)
          ..lineTo(15, 9)
          ..lineTo(23, 12)
          ..lineTo(15, 15)
          ..lineTo(12, 23)
          ..lineTo(9, 15)
          ..lineTo(1, 12)
          ..lineTo(9, 9)
          ..close();
      case _InventoryGlyph.capacity:
        path
          ..moveTo(1, 8)
          ..lineTo(12, 2)
          ..lineTo(23, 8)
          ..lineTo(12, 14)
          ..close()
          ..moveTo(1, 13)
          ..lineTo(12, 19)
          ..lineTo(23, 13)
          ..lineTo(23, 17)
          ..lineTo(12, 23)
          ..lineTo(1, 17)
          ..close();
      case _InventoryGlyph.skill:
        path
          ..moveTo(12, 2)
          ..lineTo(21, 12)
          ..lineTo(12, 22)
          ..lineTo(3, 12)
          ..close()
          ..moveTo(8, 13)
          ..lineTo(12, 8)
          ..lineTo(16, 13)
          ..moveTo(12, 9)
          ..lineTo(12, 16);
      case _InventoryGlyph.ability:
        path
          ..moveTo(2, 12)
          ..quadraticBezierTo(12, -2, 22, 12)
          ..quadraticBezierTo(12, 26, 2, 12)
          ..close()
          ..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 3.5));
    }
    canvas.drawPath(path, pen);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlyphPainter oldDelegate) =>
      glyph != oldDelegate.glyph || color != oldDelegate.color;
}
