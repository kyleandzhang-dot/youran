import 'dart:async';
import 'dart:ui';
import 'novel_scene_motion.dart';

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
  );

  final List<String> replies;
  final int step;
  final List<(String, NovelStagePlan)> beats;
  String get movementId => '$turn/$step';

  // Zoom around the current speaker, with the active actor as a narration fallback.
  Offset cameraAnchor(String speaker, Map? snapshot) {
    if (snapshot?['scene_id'] != scene) return Offset.zero;
    final player = snapshot?['player'];
    final rows = snapshot?['actors'];
    if (player is! Map || rows is! List) return Offset.zero;
    final id = actors.containsKey(speaker) ? speaker : actors.keys.first;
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
    int step,
  ) {
    if (turn.isEmpty ||
        scene.isEmpty ||
        raw is! Map ||
        raw['scene_id'] != scene) {
      return null;
    }
    final scale = switch (raw['camera']) {
      'medium' => 1.08,
      'close' => 1.22,
      _ => null,
    };
    final cues = raw['actors'];
    if (scale == null || cues is! Map || cues.isEmpty || cues.length > 3) {
      return null;
    }
    final actors = <String, StageAction>{};
    for (final entry in cues.entries) {
      final id = entry.key;
      final action = StageAction.values
          .where((a) => a.name == entry.value)
          .firstOrNull;
      if (id is! String || id.isEmpty || action == null) return null;
      actors[id] = action;
    }
    final beats = <(String, NovelStagePlan)>[];
    final sequence = raw['beats'];
    if (step == 0 && sequence is List) {
      for (final beat in sequence.take(3).whereType<Map>()) {
        final anchor = beat['when'];
        if (anchor is! String || anchor.trim().isEmpty) continue;
        final frame = _frame(beat, turn, scene, beats.length + 1);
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
    );
  }
}

/// Consume a verified goal once, after any live replies finish playing.
class NovelStageGate {
  String? _lastNode;
  String? _queuedNode;
  (String, String)? _pending;
  String _eventId = '';
  String get eventId => _pending == null ? '' : _eventId;

  void queue(String node, String scene, String turn, {String eventId = ''}) {
    if (node.isEmpty || node == _lastNode || scene.isEmpty) return;
    // A verified completion takes priority over a concurrent optional cue.
    if (_pending != null && _eventId.isEmpty && eventId.isNotEmpty) return;
    _eventId = eventId;
    _queuedNode = node;
    _pending = (scene, turn);
  }

  void cancel() => _pending = null;

  bool take(String scene, String turn, {required bool ready}) {
    if (_pending != (scene, turn)) cancel();
    if (!ready || _pending == null) return false;
    _lastNode = _queuedNode;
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

/// Local blocking shares map collision checks but never emits an arrival event.
class StageMovement {
  final String turn;
  final StageAction action;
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
  }) {
    final delta = start - player;
    if (busy || delta.distance < .01) return;
    final direction = delta / delta.distance;
    final destination = switch (action) {
      StageAction.approach when delta.distance > 1.5 =>
        player + direction * 1.35,
      StageAction.withdraw => start + direction * 1.5,
      _ => null,
    };
    if (destination == null) return;
    path.addAll(
      novelSceneFindPath(
        start,
        destination,
        width: width,
        height: height,
        canStand: (point) => (point - player).distance >= 1 && canStand(point),
      ),
    );
  }

  String facing(Offset position, Offset player) =>
      (position.dx > player.dx) !=
          (action == StageAction.away || action == StageAction.withdraw)
      ? 'W'
      : 'E';
}
