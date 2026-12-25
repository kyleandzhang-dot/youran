import 'dart:async';
import 'dart:ui';
import 'dart:math' as math;
import 'novel_scene_motion.dart';
import 'novel_models.dart';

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

/// Keep the original text and its pauses. Only split at natural clause breaks.
List<String> stagePhrases(String text, {int limit = 28}) {
  final pages = <String>[];
  var pending = '';
  for (final clause in text.split(RegExp(r'(?<=[，,。！？!?；;\n])'))) {
    if (clause.trim().isEmpty) continue;
    if (pending.isNotEmpty &&
        (pending + clause).runes.length > limit &&
        clause.runes.length > 5) {
      pages.add(pending.trim());
      pending = '';
    }
    pending += clause;
    if (pending.runes.length >= 10 && RegExp(r'[。！？!?\n]$').hasMatch(clause)) {
      pages.add(pending.trim());
      pending = '';
    }
  }
  if (pending.trim().isNotEmpty) pages.add(pending.trim());
  return pages;
}

int stageTypingSpeed(int cps) => cps <= 0 ? 0 : (cps * .4).round().clamp(9, 22);

/// Keep the source for speech and memory. Preserve numeric punctuation.
String stageSubtitle(String raw) => raw
    .replaceAll(RegExp(r'[“”‘’「」『』《》【】"（）()]'), '')
    .replaceAll(RegExp(r'[，、；：…—。！？!?;]+|(?<!\d)[.,:]|[.,:](?!\d)'), ' ')
    .replaceAll(RegExp(r'[ \t]+'), ' ')
    .trim();

/// A live turn only. Never reconstruct movement from saved prose on reload.
class NovelStagePlan {
  NovelStagePlan._(
    this.turn,
    this.scene,
    this.scale,
    this.actors,
    this.step,
    this.beats,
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
      targets,
      cast,
      speaker: id,
    );
  }

  String? attentionFor(String id) {
    if (speaker.isEmpty || !cast.contains(id)) return null;
    return id == speaker ? targets[id] ?? 'player' : speaker;
  }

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

  static NovelStagePlan? opening({
    required String scene,
    required String turn,
    required List<NovelSentence> lines,
    required Iterable<NovelCharacter> people,
    required int index,
    required int furthest,
    List<dynamic> beats = const [],
  }) {
    if (scene.isEmpty || turn.isEmpty || index < 0 || index >= lines.length)
      return null;
    final speakers = <String>[];
    final cast = <String>{};
    for (final line in lines) {
      final person = line.isNarration || line.isProtagonist
          ? null
          : people
                .where(
                  (c) =>
                      !c.isMain &&
                      c.id.isNotEmpty &&
                      (line.characterId.isNotEmpty
                          ? c.id == line.characterId
                          : line.speakerName.isNotEmpty &&
                                c.matchesName(line.speakerName)),
                )
                .firstOrNull;
      speakers.add(person?.id ?? '');
      if (person != null) cast.add(person.id);
    }
    if (cast.isEmpty) return null;
    final speaker = speakers[index];
    final firstEntry = speaker.isNotEmpty && speakers.indexOf(speaker) == index;
    final beat = index < beats.length ? beats[index] : null;
    final cue = beat is Map && beat['speaker'] == lines[index].speakerName
        ? beat
        : const {};
    final address = cue['address'];
    final target = people
        .where(
          (p) => p.name == address && p.id != speaker && cast.contains(p.id),
        )
        .firstOrNull
        ?.id;
    final movement = StageAction.values
        .where((a) => a.name == cue['movement'])
        .firstOrNull;
    final approach = firstEntry && speaker != cast.first;
    final action = index < furthest
        ? StageAction.face
        : movement ?? (approach ? StageAction.approach : StageAction.face);
    return NovelStagePlan._(
      turn,
      scene,
      speaker.isEmpty ? 1 : 1.08,
      {if (speaker.isNotEmpty) speaker: action},
      index + 1,
      const [],
      {if (speaker.isNotEmpty && target != null) speaker: target},
      Set.unmodifiable(cast),
      speaker: speaker,
    );
  }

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
    return NovelStagePlan._(
      turn,
      scene,
      scale,
      Map.unmodifiable(actors),
      step,
      List.unmodifiable(beats),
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
  Duration _remaining = Duration.zero;
  final Stopwatch _elapsed = Stopwatch();
  void Function()? _onTimeout;
  bool _paused = false;
  bool get active => _onTimeout != null;

  void setPaused(bool paused) {
    if (_paused == paused) return;
    _paused = paused;
    if (!active) return;
    if (paused) {
      _timeout?.cancel();
      _elapsed.stop();
      _remaining -= _elapsed.elapsed;
    } else {
      _runTimer();
    }
  }

  void _runTimer() {
    _elapsed..reset()..start();
    _timeout = Timer(_remaining, () {
      final callback = _onTimeout;
      _onTimeout = null;
      _elapsed.stop();
      callback?.call();
    });
  }

  int _step = 0;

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
    _remaining = const Duration(seconds: 45);
    _onTimeout = onTimeout;
    if (!_paused) _runTimer();
  }

  void clear() {
    _epoch++;
    _timeout?.cancel();
    _timeout = null;
    _onTimeout = null;
    _elapsed.stop();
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

/// Painted streets use upright portraits. Depth separates feet, but it does
/// little to separate faces, so reserve horizontal space in projected units.
class StreetStage {
  StreetStage({required double streetPixels, required int columns})
    : gap = math.max(
        1.35,
        portraitHeight *
            math.cos(math.pi / 6) *
            .65 *
            columns /
            math.max(1, streetPixels / 4 - 12),
      );

  // Same scale and playable width as displayStreet and playWidth in bridge.js.
  static const portraitHeight = 8.9 * 1.05 * 1.38 * 3.1;
  final double gap;

  Offset? slot(
    int index,
    Offset player,
    Iterable<Offset> occupied,
    bool Function(Offset) canStand,
  ) {
    final taken = occupied.toList();
    for (final step in [1.24, 1.01]) {
      for (var i = 0; i < taken.length + 3; i++) {
        final side = (index + i).isEven ? 1 : -1;
        final rank = i ~/ 2 + 1;
        final x = player.dx + side * rank * step * gap;
        if (taken.any((p) => (p.dx - x).abs() < gap)) continue;
        for (final dy in [rank.isOdd ? -1.0 : 1.5, 0.0, -2.0, 2.0]) {
          final point = Offset(x, player.dy + dy);
          if (canStand(point)) return point;
        }
      }
    }
    return null;
  }

  Offset? destination(
    StageAction action,
    Offset start,
    Offset target,
    Iterable<Offset> occupied,
  ) {
    if (action != StageAction.approach && action != StageAction.withdraw)
      return null;
    final toward = (target.dx - start.dx).sign;
    if (toward == 0) return null;
    final direction = action == StageAction.approach ? toward : -toward;
    var travel = action == StageAction.approach
        ? (target.dx - start.dx).abs() - gap
        : gap * .45;
    for (final other in occupied) {
      final ahead = (other.dx - start.dx) * direction;
      if (ahead >= 0) travel = math.min(travel, ahead - gap);
    }
    if (travel < .1) return null;
    return start.translate(direction * travel, 0);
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
    StreetStage? street,
  }) {
    final delta = start - player;
    if (busy || delta.distance < .01) return;
    if (street != null) {
      final goal = street.destination(action, start, player, occupied);
      if (goal == null) return;
      path.addAll(
        novelSceneFindPath(
          start,
          goal,
          width: width,
          height: height,
          canStand: (p) =>
              canStand(p) &&
              (p.dx - start.dx) * (p.dx - goal.dx) <= .03 &&
              (p.dy - start.dy).abs() <= 1.5,
        ),
      );
      return;
    }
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
