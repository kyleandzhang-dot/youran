import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui';
import 'dart:typed_data';

/// Only confirmed, visible work belongs above an actor. Agenda text is private.
String? novelNpcWorkBadge(Map<String, dynamic> state) {
  final task = state['task'];
  if (task is! Map || task['status'] != 'working') return null;
  final name = task['name'];
  if (name is! String || name.trim().isEmpty) return null;
  if (const ['清点', '盘点', '观察', '等待', '思考'].any(name.contains)) return null;
  return '${name.trim()}中';
}

/// Bounded four-way routing over the existing collision map, in logical units.
/// An unreachable target produces no motion; no teleport or corner cutting.
List<Offset> novelSceneFindPath(
  Offset start,
  Offset target, {
  required int width,
  required int height,
  required bool Function(Offset) canStand,
  List<Offset> alternatives = const [],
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

  if (!canStand(start)) return [];
  final goals = [target, ...alternatives].where(safe).toList();
  if (goals.isEmpty) return [];
  target = goals.first;
  if ((target - start).distance < .03) return [];
  for (final goal in goals) {
    if (clear(start,goal)) return [goal];
  }
  const step = .5;
  final queue = Queue<(int, int)>()..add((0, 0));
  final parent = <(int, int), (int, int)?>{(0, 0): null};
  Offset point((int, int) key) => start + Offset(key.$1 * step, key.$2 * step);
  (int, int)? found;
  while (queue.isNotEmpty && parent.length < 25000) {
    final key = queue.removeFirst();
    final p = point(key);
    for (final goal in goals) {
      if ((goal-p).distanceSquared <= .72*.72 && clear(p,goal)) {
        target=goal;
        found=key;
        break;
      }
    }
    if(found!=null)break;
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

/// Reserve a standing place, not a wall: actors can still pass in a corridor.
/// Keep every alternative within the server's arrival tolerance.
List<Offset> npcStandingSlots(Offset goal, {
  required int width, required int height, required List<Offset> occupied,
  required bool Function(Offset) canStand, bool tracking=false,
}) {
  final candidates=<Offset>[];
  final radius=tracking ? .071 : .055;
  final spacing=math.min(1.55,math.min(width,height)*.055);
  for(final r in tracking ? [radius,.052,.036] : [0.0,.045,radius,.025]){
    for(var i=0;i<(r==0?1:12);i++){
      final angle=i*math.pi/6;
      final p=goal+Offset(math.cos(angle)*width*r,math.sin(angle)*height*r);
      if(p.dx<0||p.dy<0||p.dx>width||p.dy>height||!canStand(p))continue;
      if(occupied.any((q)=>(q-p).distanceSquared<spacing*spacing))continue;
      // Don't choose a slot across an intervening wall.
      final steps=((goal-p).distance/.15).ceil();
      var blocked=false;
      for(var k=1;k<steps;k++){
        if(!canStand(Offset.lerp(p,goal,k/steps)!)){blocked=true;break;}
      }
      if(!blocked)candidates.add(p);
    }
  }
  return candidates;
}

/// Keep a wider start radius than the stop radius so small turns do not
/// continually send a companion around the player.
class NovelFollowPace {
  double _delay = 0;
  double speed = 0;

  bool ready(double gap, int slot, bool walking, double dt) {
    final row = slot ~/ 2;
    if (gap >= .65 && gap <= (walking ? 1.85 : 2.85) + row * .95) {
      reset();
      return false;
    }
    if (walking) return true;
    _delay += dt;
    return _delay >= .32 + .13 * (slot % 4);
  }

  void reset() {
    _delay = speed = 0;
  }

  double advance(double gap, int slot, double leaderSpeed, double walkSpeed, double dt) {
    final distance = gap - (slot ~/ 2) * .95;
    final catchUp = ((distance - 3) / 5).clamp(0.0, 1.0);
    final cruise = leaderSpeed.clamp(70.0, math.max(70.0, walkSpeed));
    final cap = math.max(88.0, walkSpeed * 1.15);
    final target = distance < .65 ? 55.0 :
        (cruise + (cap - cruise) * catchUp) *
            ((distance - 1.5) / 1.7).clamp(.36, 1.0);
    speed += (target - speed) * (1 - math.exp(-dt * 5));
    return speed;
  }
}

/// Alternate left and right, adding rows for larger groups.
Offset novelFollowSlot(Offset leader,Offset forward,int slot) {
  final side=Offset(-forward.dy,forward.dx);
  final row=slot~/2;
  return leader-forward*(1.55+.95*row)+side*(slot.isEven ? 1.0 : -1.0);
}

/// Follow paths run locally. Send their actual positions on the existing tick.
Map<String, dynamic>? novelCompanionSnapshot(
  Map<String, dynamic>? snapshot,
  String sceneId,
  Map<String, dynamic> status,
) {
  final actors = snapshot?['actors'];
  final captured = snapshot?['captured_at_ms'];
  if (sceneId.isEmpty || snapshot?['scene_id'] != sceneId ||
      captured is! int || actors is! List) return null;
  final positions = <Map<String, dynamic>>[];
  for (final actor in actors) {
    if (actor is! Map) continue;
    final id = actor['id'].toString();
    final vitals = status[id];
    final target = vitals is Map ? vitals['follow_id'] : null;
    final x = actor['x'], y = actor['y'];
    if (target == null || target.toString().isEmpty ||
        x is! num || !x.isFinite || x < 0 || x > 1 ||
        y is! num || !y.isFinite || y < 0 || y > 1) continue;
    positions.add({'id': id, 'x': x, 'y': y, 'follow_id': target.toString()});
    if (positions.length == 50) break;
  }
  if (positions.isEmpty) return null;
  return {'scene_id': sceneId, 'captured_at_ms': captured, 'actors': positions};
}

/// Normalized foot positions shared with the painted beach in tile/bridge.js.
/// Padding for the actor is already included in the baked cells.
class BeachWalkMask {
  const BeachWalkMask._(this.rows, {this.fullFrame = false, this.spans});

  // The native walker consumes these same intervals, without applying the
  // collision allowance a second time.
  final List<List<int>>? spans;

  final List<String> rows;
  final bool fullFrame;
  int get columns => fullFrame ? 1536 : 248;
  int get lines => rows.length;
  static final _rowPattern = RegExp(r'^[01]{248}$');

  static BeachWalkMask? parse(Object? street) {
    if (street is! Map || street['painted_ground'] != true ||
        (street['width'] != 1536 && !(street['square'] == true && street['width'] == 1280)) || street['baseline'] != 526 ||
        (street['segments'] as List?)?.isNotEmpty == true) return null;
    final data = street['walk_mask'];
    if (data is! Map) return null;
    if (data['version'] == 2) {
      final spans = data['spans'];
      if (data['width'] != 1536 || data['height'] != 768 ||
          spans is! List || spans.length != 768) return null;
      return _fromDepth(spans, padded: data['contact'] == true);
    }
    if (data['version'] != 1) return null;
    final rows = data['rows'];
    if (rows is! List || rows.length != 112 ||
        !rows.every((row) => row is String && _rowPattern.hasMatch(row)) ||
        rows[56][124] != '1') return null;
    return BeachWalkMask._(rows.cast<String>());
  }

  static BeachWalkMask? _fromDepth(List spans, {required bool padded}) {
    const width = 1536, height = 768;
    // Contact spans are already padded. Decode each row in bulk, keeping
    // its validated intervals for the renderer instead of scanning it again.
    final pixels = Uint8List(padded ? width : width * height);
    final ready = <String>[];
    final intervals = <List<int>>[];
    for (var y = 0; y < height; y++) {
      final row = spans[y];
      if (row is! List || row.length.isOdd) return null;
      if (padded) pixels.fillRange(0, width, 48);
      var last = 0;
      for (var i = 0; i < row.length; i += 2) {
        final a = row[i], b = row[i + 1];
        if (a is! int || b is! int || a < last || a >= b || b > width) return null;
        if (padded) {
          pixels.fillRange(a, b, 49);
        } else {
          pixels.fillRange(y * width + a, y * width + b, 1);
        }
        last = b;
      }
      if (padded) {
        ready.add(String.fromCharCodes(pixels));
        intervals.add(List<int>.from(row));
      }
    }
    if (padded) return BeachWalkMask._(ready, fullFrame: true, spans: intervals);

    // Measure both axes against the original (1) cells. Mark the new fringe
    // as 2 so corners cannot recursively grow or tunnel through a barrier.
    void soften(int lines, int length, int stride, int lineStep) {
      for (var line = 0; line < lines; line++) {
        final start = line * lineStep;
        var gap = 0;
        for (var i = 0; i <= length; i++) {
          if (i < length && pixels[start + i * stride] != 1) continue;
          final margin = (i - gap) ~/ 20;
          for (var n = 0; n < margin; n++) {
            if (gap > 0) pixels[start + (gap + n) * stride] = 2;
            if (i < length) pixels[start + (i - 1 - n) * stride] = 2;
          }
          gap = i + 1;
        }
      }
    }

    soften(height, width, 1, width);
    soften(width, height, width, 1);
    final decoded = <String>[];
    final expanded = <List<int>>[];
    for (var y = 0; y < height; y++) {
      final row = <int>[];
      var open = false;
      final base = y * width;
      for (var x = 0; x < width; x++) {
        final next = pixels[base + x] != 0;
        if (next != open) row.add(x);
        open = next;
        pixels[base + x] = open ? 49 : 48;
      }
      if (open) row.add(width);
      expanded.add(row);
      decoded.add(String.fromCharCodes(pixels, base, base + width));
    }
    return BeachWalkMask._(decoded, fullFrame: true, spans: expanded);
  }

  bool allows(Offset point, int width, int height) {
    if (!point.isFinite) return false;
    final x = (point.dx / width * columns).floor();
    final y = (point.dy / height * lines).floor();
    return x >= 0 && x < columns && y >= 0 && y < lines &&
        rows[y].codeUnitAt(x) == 49;
  }

  Offset nearest(Offset point, int width, int height) {
    if (allows(point, width, height)) return point;
    var best = Offset(width / 2, height / 2);
    var distance = double.infinity;
    final x = point.dx / width * columns;
    final y = point.dy / height * lines;
    for (var j = 0; j < lines; j++) {
      final dy = j + .5 - y;
      if (dy * dy >= distance) continue;
      final row = rows[j];
      final column = x.floor().clamp(0, columns - 1).toInt();
      final first = row.lastIndexOf('1', column);
      final last = row.indexOf('1', column);
      for (final i in [first, last]) {
        if (i < 0) continue;
        final dx = i + .5 - x;
        final score = dx * dx + dy * dy;
        if (score < distance) {
          best = Offset((i + .5) * width / columns, (j + .5) * height / lines);
          distance = score;
        }
      }
    }
    return best;
  }
}

/// A tap can hit the artwork above the anchor without triggering a proximity label.
T? landmarkAtTap<T>(Offset player, Iterable<T> points, Offset Function(T) anchor,
    {required bool fullFrame}) {
  T? nearest;
  var best = 1.0;
  for (final point in points) {
    final delta = player - anchor(point);
    final dy = delta.dy / (fullFrame && delta.dy < 0 ? 6.5 : 2.25);
    final dx = delta.dx / 2.5;
    final distance = dx * dx + dy * dy;
    if (distance <= best) {
      best = distance;
      nearest = point;
    }
  }
  return nearest;
}

/// Distances are in scene tiles. Use the outermost walkable cells, so an
/// obstacle in the middle of a path cannot act as a scene boundary.
String? nearbySceneEdge(
  Offset feet,
  Rect bounds,
  Set<String> sides, {
  BeachWalkMask? mask,
}) {
  if (sides.isEmpty || bounds.isEmpty || !feet.isFinite) return null;
  var left = bounds.left, right = bounds.right;
  var top = bounds.top, bottom = bounds.bottom;
  if (mask != null) {
    final dx = bounds.width / mask.columns, dy = bounds.height / mask.lines;
    final x = ((feet.dx - left) / dx).floor().clamp(0, mask.columns - 1);
    final y = ((feet.dy - top) / dy).floor().clamp(0, mask.lines - 1);
    final row = mask.rows[y];
    if (row.codeUnitAt(x) != 49) return null;
    right = left + (row.lastIndexOf('1') + 1) * dx;
    left += row.indexOf('1') * dx;
    if (sides.contains('top') || sides.contains('bottom')) {
      bool open(String r) => r.codeUnitAt(x) == 49;
      bottom = top + (mask.rows.lastIndexWhere(open) + 1) * dy;
      top += mask.rows.indexWhere(open) * dy;
    }
  }
  String? nearest;
  var best = double.infinity;
  void check(String side, double distance, double span) {
    if (!sides.contains(side) || distance < -.05) return;
    final radius = (span * .08).clamp(.9, 2.0);
    if (distance <= radius && distance < best) {
      nearest = side;
      best = distance;
    }
  }
  check('left', feet.dx - left, right - left);
  check('right', right - feet.dx, right - left);
  check('top', feet.dy - top, bottom - top);
  check('bottom', bottom - feet.dy, bottom - top);
  return nearest;
}

/// A handoff stops short of the player, on the same reachable path.
/// The matching server receipt allows 0.085 in normalized scene coordinates.
double npcPlayerGap(Offset npc, Offset player, int width, int height) =>
    Offset((npc.dx - player.dx) / width, (npc.dy - player.dy) / height).distance;

List<Offset> npcApproachPath(Offset npc, Offset player, {
  required int width,
  required int height,
  required bool Function(Offset) canStand,
}) {
  final path = novelSceneFindPath(npc, player, width: width, height: height, canStand: canStand);
  if (path.isEmpty) return const [];
  final result = <Offset>[];
  var from = npc;
  for (final next in path) {
    if (npcPlayerGap(next, player, width, height) <= .06) {
      var outside = from;
      var inside = next;
      for (var i = 0; i < 10; i++) {
        final mid = (outside + inside) / 2;
        if (npcPlayerGap(mid, player, width, height) > .06) {
          outside = mid;
        } else {
          inside = mid;
        }
      }
      result.add(inside);
      break;
    }
    result.add(next);
    from = next;
  }
  return result;
}

/// Legacy full-frame maps used a common baseline. Prefer a substantial
/// foreground object in the landmark's column over small overlapping props.
Rect? landmarkFootprint(double u, List<Map<String, dynamic>> regions) {
  Rect? best;
  var score = 0.0;
  for (final region in regions) {
    final box = region['box'];
    if (box is! List || box.length != 4 || !box.every((v) => v is num)) continue;
    if (region['motion'] == 'water' || region['motion'] == 'leaf') continue;
    final r = Rect.fromLTRB(box[0]/1000, box[1]/1000, box[2]/1000, box[3]/1000);
    if (r.width < .045 || r.width > .32 || r.height < .05 ||
        r.bottom < .4 || r.bottom > .74 || r.left < 0 || r.right > 1) continue;
    final dx = (u - r.center.dx).abs();
    if (dx > r.width / 2 + .035 || dx > .13) continue;
    final weight = r.width * r.height / (1 + dx * 14);
    if (weight > score) {
      score = weight;
      best = r;
    }
  }
  return best;
}

/// Assign each connection a distinct spot on the player's connected floor.
/// The caller caches this layout until terrain or connections change.
Map<String, Offset> sceneExitSpots({
  required Rect bounds,
  required Offset start,
  required Map<String, List<String>> sides,
  required bool Function(Offset) canStand,
}) {
  if (bounds.isEmpty || sides.isEmpty || !start.isFinite) return {};
  final step = (bounds.longestSide / 64).clamp(.5, 3.2).toDouble();
  final open = <Offset>[];
  final queue = Queue<(int, int)>()..add((0, 0));
  final seen = <(int, int)>{(0, 0)};
  Offset point((int, int) k) => start + Offset(k.$1 * step, k.$2 * step);
  while (queue.isNotEmpty) {
    final k = queue.removeFirst();
    final p = point(k);
    if (bounds.contains(p) && canStand(p)) open.add(p);
    for (final d in const [(1,0), (-1,0), (0,1), (0,-1)]) {
      final next = (k.$1 + d.$1, k.$2 + d.$2);
      if (seen.contains(next)) continue;
      final q = point(next);
      if (!bounds.contains(q) || !canStand(q) || !canStand((p + q) / 2)) continue;
      seen.add(next);
      queue.add(next);
    }
  }
  if (open.isEmpty) return {};
  var floor = Rect.fromPoints(open.first, open.first);
  for (final p in open) {
    floor = floor.expandToInclude(Rect.fromPoints(p, p));
  }
  final result = <String, Offset>{};
  for (final side in ['left', 'right', 'top', 'bottom']) {
    final ids = sides[side] ?? const [];
    for (var i = 0; i < ids.length; i++) {
      final t = (i + .5) / ids.length;
      final u = side == 'left' ? .09 : side == 'right' ? .91 : t;
      final v = side == 'top' ? .12 : side == 'bottom' ? .88 : t;
      final aim = floor.topLeft + Offset(u * floor.width, v * floor.height);
      Offset? best;
      var cost = double.infinity;
      for (final p in open) {
        var score = (p - aim).distanceSquared;
        if (score >= cost) continue;
        for (final other in result.values) {
          final distance = (other - p).distanceSquared;
          if (distance == 0) { score = double.infinity; break; }
          if (distance < 9) score += 4 * (9 - distance);
        }
        if (score < cost) { cost = score; best = p; }
      }
      if (best != null) result[ids[i]] = best;
    }
  }
  return result;
}


const sceneExitReach = 1.45;

double sceneExitOpacity(double distance) {
  if (!distance.isFinite || distance >= 3.5) return 0;
  final t = ((3.5 - distance) / (3.5 - sceneExitReach)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}
