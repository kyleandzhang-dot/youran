import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_scene_motion.dart';

void main() {
  bool passable(Offset p) => p.dx >= 0 && p.dy >= 0 && p.dx <= 32 && p.dy <= 32;
  test('tracks a moving player and stops within transfer range', () {
    const origin = Offset(3, 16);
    for (final player in [const Offset(17, 20), const Offset(30, 8)]) {
      final path = npcApproachPath(
        origin,
        player,
        width: 32,
        height: 32,
        canStand: passable,
      );
      expect(
        npcPlayerGap(path.last, player, 32, 32),
        inInclusiveRange(.055, .065),
      );
    }
  });
  test('cannot hand through a wall', () {
    final path = npcApproachPath(
      const Offset(2, 2),
      const Offset(24, 6),
      width: 32,
      height: 32,
      canStand: (p) => passable(p) && (p.dx - 16).abs() > 1,
    );
    expect(path, isEmpty);
  });
}
