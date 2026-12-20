import 'dart:async';
import 'dart:ui';
import 'novel_scene_motion.dart';

const stageAnchors = <String, Offset>{
  'host': Offset(.5, .36),
  'left': Offset(.28, .47),
  'right': Offset(.72, .47),
  'guest': Offset(.63, .56),
  'center': Offset(.5, .54),
  'side': Offset(.25, .66),
};

String readyArrivalEvent(
  Object? stage,
  Map? snapshot,
  String scene,
  String node,
) {
  if (stage is! Map ||
      stage['scene_id'] != scene ||
      scene.isEmpty ||
      (node.isNotEmpty && stage['node_id'] != node) ||
      snapshot?['scene_id'] != scene ||
      snapshot?['stage_ready'] != true)
    return '';
  final actors = stage['actors'], visible = snapshot?['stage_actor_ids'];
  if (actors is! Map ||
      actors.isEmpty ||
      visible is! List ||
      !actors.keys.every(visible.contains))
    return '';
  return stage['event_id'] is String ? stage['event_id'] : '';
}

enum StageAction { face, approach, away, withdraw }

/// A live turn only. Never reconstruct movement from saved prose on reload.
class NovelStagePlan {
  NovelStagePlan._(
    this.turn,
    this.scene,
    this.scale,
    this.actors,
    this.step,
    this.beats,
    this.replies,
    this.targets,
    this.cast, {
    this.speaker = '',
  });

  final Map<String, String> targets;
  final Set<String> cast;
  final String speaker;

  /// Attention changes per line, independently of the movement clock.
  NovelStagePlan focus(String id) {
    if (id.isEmpty || !cast.contains(id)) return this;
    return NovelStagePlan._(
      turn,
      scene,
      scale == 1 ? 1.08 : scale,
      actors,
      step,
      beats,
      replies,
      targets,
      cast,
      speaker: id,
    );
  }

  String? attentionFor(String id) {
    if (speaker.isEmpty || !cast.contains(id)) return null;
    return id == speaker ? targets[id] ?? 'player' : speaker;
  }

  final List<String> replies;
  final int step;
  final List<(String, NovelStagePlan)> beats;
  bool controls(String id) => cast.contains(id) || actors.containsKey(id);

  String get movementId => '$turn/$step';

  // Zoom around the current speaker, with the active actor as a narration fallback.
  Offset cameraAnchor(String speaker, Map? snapshot) {
    if (snapshot?['scene_id'] != scene) return Offset.zero;
    final player = snapshot?['player'];
    final rows = snapshot?['actors'];
    if (player is! Map || rows is! List) return Offset.zero;
    final id = cast.contains(speaker) || actors.containsKey(speaker)
        ? speaker
        : actors.keys.firstOrNull;
    if (id == null) return Offset.zero;
    final actor = rows.whereType<Map>().where((a) => a['id'] == id).firstOrNull;
    if (actor == null) return Offset.zero;
    double axis(String key) {
      final a = actor[key], b = player[key];
      if (a is! num || b is! num) return 0;
      return ((a - b) * 3).clamp(-.85, .85).toDouble();
    }

    return Offset(axis('x'), axis('y'));
  }

  final String turn;
  final String scene;
  final double scale;
  final Map<String, StageAction> actors;

  static NovelStagePlan? parse(Object? raw, String turn, String scene) =>
      _frame(raw, turn, scene, 0);

  static NovelStagePlan? _frame(
    Object? raw,
    String turn,
    String scene,
    int step, [
    Set<String>? inheritedCast,
  ]) {
    if (turn.isEmpty ||
        scene.isEmpty ||
        raw is! Map ||
        raw['scene_id'] != scene) {
      return null;
    }
    final scale = switch (raw['camera']) {
      'auto' when step == 0 => 1.0,
      'medium' => 1.08,
      'close' => 1.22,
      _ => null,
    };
    final cues = raw['actors'];
    final rawCast = raw['cast'];
    final cast =
        inheritedCast ??
        Set<String>.unmodifiable(
          rawCast is List
              ? rawCast.whereType<String>().where(
                  (id) => id.isNotEmpty && id != 'player',
                )
              : const <String>[],
        );
    if (scale == null ||
        cues is! Map ||
        cues.length > 32 ||
        (scale == 1 ? cast.isEmpty || cues.isNotEmpty : cues.isEmpty)) {
      return null;
    }
    final actors = <String, StageAction>{};
    for (final entry in cues.entries) {
      final id = entry.key;
      final action = StageAction.values
          .where((a) => a.name == entry.value)
          .firstOrNull;
      if (id is! String ||
          id.isEmpty ||
          id == 'player' ||
          action == null ||
          (cast.isNotEmpty && !cast.contains(id)))
        return null;
      actors[id] = action;
    }
    final targets = <String, String>{};
    final rawTargets = raw['targets'] ?? const {};
    if (rawTargets is! Map) return null;
    for (final entry in rawTargets.entries) {
      final target = entry.value;
      if (!actors.containsKey(entry.key) ||
          target is! String ||
          target == entry.key ||
          (target != 'player' && !cast.contains(target)))
        return null;
      targets[entry.key as String] = target;
    }
    final beats = <(String, NovelStagePlan)>[];
    final sequence = raw['beats'];
    if (step == 0 && sequence is List) {
      for (final beat in sequence.take(8).whereType<Map>()) {
        final anchor = beat['when'];
        if (anchor is! String || anchor.trim().isEmpty) continue;
        final frame = _frame(beat, turn, scene, beats.length + 1, cast);
        if (frame != null) beats.add((anchor, frame));
      }
    }
    final replies = raw['replies'];
    return NovelStagePlan._(
      turn,
      scene,
      scale,
      Map.unmodifiable(actors),
      step,
      List.unmodifiable(beats),
      step == 0 &&
              replies is List &&
              replies.length == 2 &&
              replies.every((r) => r is String && r.trim().isNotEmpty)
          ? List<String>.unmodifiable(replies)
          : const <String>[],
      Map.unmodifiable(targets),
      cast,
    );
  }
}

/// Consume a verified goal once, after any live replies finish playing.
class NovelStageGate {
  String? _lastNode;
  ({String node, String scene, String turn, String eventId})? _pending;
  String get eventId => _pending?.eventId ?? '';

  void queue(String node, String scene, String turn, {String eventId = ''}) {
    if (node.isEmpty || node == _lastNode || scene.isEmpty) return;
    // A verified completion takes priority over a concurrent optional cue.
    if (_pending?.eventId == '' && eventId.isNotEmpty) return;
    _pending = (node: node, scene: scene, turn: turn, eventId: eventId);
  }

  void cancel() => _pending = null;

  bool take(String scene, String turn, {required bool ready}) {
    final next = _pending;
    if (next == null) return false;
    if (next.scene != scene || next.turn != turn) {
      cancel();
      return false;
    }
    if (!ready) return false;
    _lastNode = next.node;
    cancel();
    return true;
  }
}

/// Separates the reader backdrop from the time-limited actor and camera lock.
class NovelStageSession {
  NovelStagePlan? _plan;
  Timer? _timeout;
  int _epoch = 0;

  int get epoch => _epoch;
  bool get active => _timeout != null;

  int _step = 0;

  List<String> repliesFor(String turn, String scene) =>
      _plan?.turn == turn && _plan?.scene == scene ? _plan!.replies : const [];

  NovelStagePlan? forTurn(String turn, String scene, {String? readText}) {
    final plan = _plan;
    if (plan == null || plan.turn != turn || plan.scene != scene) return null;
    // Moving back through dialogue never repeats movement.
    if (active && readText != null) {
      for (var i = _step; i < plan.beats.length; i++) {
        if (readText.contains(plan.beats[i].$1)) _step = i + 1;
      }
    }
    return _step == 0 ? plan : plan.beats[_step - 1].$2;
  }

  void start(NovelStagePlan plan, void Function() onTimeout) {
    clear();
    _plan = plan;
    _timeout = Timer(const Duration(seconds: 45), () {
      _timeout = null;
      onTimeout();
    });
  }

  void clear() {
    _epoch++;
    _timeout?.cancel();
    _timeout = null;
    _step = 0;
    _plan = null;
  }
}

/// Keep ownership across silent beats and reader pauses. The map remains the
/// source of truth for pending tasks. Never replay a cached path or receipt.
class StageControl {
  bool _held = false;
  bool get held => _held;

  bool update({
    required bool directed,
    required bool reading,
    required bool resting,
    required bool pending,
  }) {
    _held = directed || (_held && (reading || (resting && pending)));
    return _held;
  }
}

/// Local blocking shares map collision checks but never emits an arrival event.
class StageMovement {
  final String turn;
  final StageAction action;
  final String target;
  final List<Offset> path = [];

  StageMovement(
    this.turn,
    this.action,
    Offset start,
    Offset player, {
    required int width,
    required int height,
    required bool Function(Offset) canStand,
    required bool busy,
    this.target = 'player',
    Iterable<Offset> occupied = const [],
    double spacing = 1.35,
  }) {
    final delta = start - player;
    if (busy || delta.distance < .01) return;
    final direction = delta / delta.distance;
    final destination = switch (action) {
      StageAction.approach when delta.distance > spacing + .15 =>
        player + direction * spacing,
      StageAction.withdraw => start + direction * 1.5,
      _ => null,
    };
    if (destination == null) return;
    // Spread a group around the addressee instead of stacking their feet.
    var goal = destination;
    bool available(Offset p) =>
        canStand(p) &&
        occupied.every((other) => (p - other).distance >= spacing * .8);
    if (!available(goal)) {
      if (action != StageAction.approach) return;
      final angle = direction.direction;
      final alternate = [
        for (final side in [1, -1, 2, -2])
          player + Offset.fromDirection(angle + side * 1.04, spacing),
      ].where(available).firstOrNull;
      if (alternate == null) return;
      goal = alternate;
    }
    path.addAll(
      novelSceneFindPath(
        start,
        goal,
        width: width,
        height: height,
        canStand: (point) =>
            (point - player).distance >= spacing * .72 && canStand(point),
      ),
    );
  }

  String facing(Offset position, Offset player) =>
      (position.dx > player.dx) !=
          (action == StageAction.away || action == StageAction.withdraw)
      ? 'W'
      : 'E';
}
