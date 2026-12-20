part of '../novel_sheets.dart';

/// Short local patrols use the same collision solver as the player.
class _FieldOpponent {
  _FieldOpponent(this.node, this.home, this.phase) : position = home;

  final JsonMap node;
  final Offset home;
  Offset position;
  double phase;
  bool alert = false;
  bool returning = false;
  bool facingLeft = false;

  void advance(Offset player, Offset Function(Offset, Offset) move) {
    phase += .1;
    final distance = (player - position).distance;
    if ((player - home).distance > 6 || distance > 5) {
      returning = alert || returning;
      alert = false;
    }
    if (returning && (position - home).distance < .3) returning = false;
    if (!returning && distance < 3) alert = true;
    final target = returning
        ? home
        : alert
        ? player
        : home + Offset(math.sin(phase * .6), math.cos(phase * .4)) * 1.2;
    final direction = target - position;
    if (direction.distance < (alert ? .9 : .08)) return;
    final speed = alert ? .16 : .065;
    final next = move(
      position,
      position + direction / direction.distance * speed,
    );
    if ((next.dx - position.dx).abs() > .01) facingLeft = next.dx < position.dx;
    position = next;
  }

  Widget sprite(Offset foot) {
    final encounter = _sceneMap(node['encounter']);
    final name = _sceneString(encounter['name']);
    final elite = encounter['tier'] == 'elite';
    final height = elite ? 58.0 : 44.0;
    return Positioned(
      left: foot.dx - 70,
      top: foot.dy - height - 20,
      width: 140,
      child: IgnorePointer(
        child: Column(
          children: [
            Text(
              "${alert ? '! ' : ''}$name  Lv.${encounter['level']}",
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                height: 1.4,
                fontWeight: FontWeight.w700,
                color: alert
                    ? const Color(0xffffad92)
                    : elite
                    ? const Color(0xffffdd9c)
                    : Colors.white,
                shadows: const [Shadow(color: Colors.black, blurRadius: 4)],
              ),
            ),
            Transform.flip(
              flipX: facingLeft,
              child: SizedBox(
                height: height,
                width: height,
                child: name.contains('狼')
                    ? Image.asset('assets/images/red_wolf.png', cacheWidth: 144)
                    : CustomPaint(
                        painter: _OpponentSilhouette(
                          beast: RegExp('兽|豹|熊|虎|犬|狮|狐|狗').hasMatch(name),
                          phase: phase,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OpponentSilhouette extends CustomPainter {
  const _OpponentSilhouette({required this.beast, required this.phase});
  final bool beast;
  final double phase;

  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 48);
    final paint = Paint()..color = const Color(0x55000000);
    c.drawOval(const Rect.fromLTWH(6, 41, 36, 6), paint);
    paint.color = const Color(0xff302831);
    final step = math.sin(phase * 10) * 2;
    for (final sign in [-1, 1]) {
      final x = 24 + sign * (beast ? 10.0 : 4.0);
      c.drawLine(
        Offset(x, 30),
        Offset(x + step * sign, 44),
        paint..strokeWidth = 5,
      );
    }
    if (beast) {
      c.drawOval(const Rect.fromLTWH(4, 17, 36, 20), paint);
      c.drawCircle(const Offset(37, 17), 9, paint);
      c.drawPath(
        Path()
          ..moveTo(30, 14)
          ..lineTo(30, 4)
          ..lineTo(39, 12),
        paint,
      );
    } else {
      c.drawPath(
        Path()
          ..moveTo(18, 13)
          ..lineTo(31, 13)
          ..lineTo(39, 36)
          ..lineTo(8, 34)
          ..close(),
        paint,
      );
      c.drawCircle(const Offset(24, 10), 9, paint);
      c.drawPath(
        Path()
          ..moveTo(16, 16)
          ..lineTo(33, 17)
          ..lineTo(22, 24),
        paint..color = const Color(0xffa75440),
      );
    }
    c.drawCircle(
      beast ? const Offset(40, 16) : const Offset(28, 10),
      1.4,
      paint..color = const Color(0xffffdb9b),
    );
  }

  @override
  bool shouldRepaint(_OpponentSilhouette old) =>
      phase != old.phase || beast != old.beast;
}
