import 'dart:collection';
import 'dart:ui';

/// Bounded four-way routing over the existing collision map, in logical units.
/// An unreachable target produces no motion; no teleport or corner cutting.
List<Offset> novelSceneFindPath(
  Offset start,
  Offset target, {
  required int width,
  required int height,
  required bool Function(Offset) canStand,
}) {
  bool safe(Offset p) => canStand(p) &&
      canStand(p + const Offset(.01, 0)) &&
      canStand(p - const Offset(.01, 0)) &&
      canStand(p + const Offset(0, .01)) &&
      canStand(p - const Offset(0, .01));
  bool clear(Offset a, Offset b) {
    final count = ((b - a).distance / .12).ceil().clamp(1, 1000);
    for (var i = 1; i <= count; i++) {
      if (!safe(Offset.lerp(a, b, i / count)!)) return false;
    }
    return true;
  }

  if (!canStand(start) || !safe(target)) return [];
  if ((target - start).distance < .03) return [];
  if (clear(start,target)) return [target];
  const step = .5;
  final queue = Queue<(int, int)>()..add((0, 0));
  final parent = <(int, int), (int, int)?>{(0, 0): null};
  Offset point((int, int) key) => start + Offset(key.$1 * step, key.$2 * step);
  (int, int)? found;
  while (queue.isNotEmpty && parent.length < 25000) {
    final key = queue.removeFirst();
    final p = point(key);
    if ((target - p).distance <= .72 && clear(p, target)) {
      found = key;
      break;
    }
    for (final d in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
      final next = (key.$1 + d.$1, key.$2 + d.$2);
      final q = point(next);
      if (parent.containsKey(next) ||
          q.dx < 0 ||
          q.dy < 0 ||
          q.dx > width ||
          q.dy > height ||
          !safe(q) ||
          !clear(p, q)) {
        continue;
      }
      parent[next] = key;
      queue.add(next);
    }
  }
  if (found == null) return [];
  final path = <Offset>[target];
  for (
    (int, int)? key = found;
    key != null && parent[key] != null;
    key = parent[key]
  ) {
    path.add(point(key));
  }
  final raw = path.reversed.toList();
  final smooth = <Offset>[];
  var anchor = start, index = 0;
  while (index < raw.length) {
    var farthest = index;
    for (var j=raw.length-1;j>index;j--) {
      if (clear(anchor,raw[j])) { farthest=j; break; }
    }
    smooth.add(raw[farthest]);
    anchor=raw[farthest];index=farthest+1;
  }
  return smooth;
}
