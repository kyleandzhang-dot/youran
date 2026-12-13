import 'dart:ui' show Offset, Size, Rect;
import 'novel_scene_bubble_paging.dart';

Rect novelScenePoseRect({required Offset ground, required Size standingSize,
  required Size spriteSize, required double standingDrawWidth, required String pose}) {
  final ratio = switch (pose) {'sit' => .68, 'crouch' => .55, 'sleep' => .25, _ => 1.0};
  final height = standingDrawWidth * standingSize.height / standingSize.width * ratio;
  final width = height * spriteSize.width / spriteSize.height;
  return Rect.fromLTWH(ground.dx - width / 2, ground.dy - height, width, height);
}

/// Stable across app launches and independent of the order of the cast list.
Offset novelSceneNpcAnchor(String sceneId, String characterId, Size grid) {
  int hash(String value) {
    var result = 5381;
    for (final unit in value.codeUnits) {
      result = ((result * 33) ^ unit) & 0x7fffffff;
    }
    return result;
  }

  final key = '$sceneId|$characterId';
  return Offset(
    grid.width * (.18 + (hash('$key:x') % 10001) / 10000 * .64),
    grid.height * (.35 + (hash('$key:y') % 10001) / 10000 * .32),
  );
}

class NovelSceneSpeech {
  NovelSceneSpeech(this.actorId, this.text, this.token, this.duration);
  final String actorId;
  final String text;
  final String token;
  final double duration;
  double age = 0;
  double get remaining => (duration - age).clamp(0.0, duration);
}

/// Local playback only. Consumes model-authored lines once, never calls a model.
class NovelNpcSpeechScheduler {
  final Set<String> _spoken = <String>{};
  final Map<String, double> _cooldowns = <String, double>{};
  double _delay = 4;
  NovelSceneSpeech? active;

  void tick(double dt, {required bool enabled, required String sceneId,
    required List<Map<String, dynamic>> actors,
    required Set<String> visibleIds, required Set<String> nearbyIds,
  }) {
    for (final id in _cooldowns.keys.toList()) {
      _cooldowns[id] = (_cooldowns[id]! - dt).clamp(0.0, 120.0);
    }
    bool maySpeak(Map<String, dynamic> actor) {
      final state = actor['scene_behavior'] as Map? ?? const {};
      return state['scene_id'] == sceneId && state['pose'] != 'sleep' &&
          state['speech_policy'] != 'silent';
    }
    if (!enabled) {
      active = null;
      _delay = 4;
      return;
    }
    final speech = active;
    if (speech != null) {
      final matches = actors.where((actor) => '${actor['id']}' == speech.actorId && maySpeak(actor));
      speech.age += dt;
      if (speech.remaining <= 0 || matches.isEmpty || !visibleIds.contains(speech.actorId)) {
        active = null;
        _delay = 14;
      }
      return;
    }
    _delay -= dt;
    if (_delay > 0) return;
    for (final actor in actors) {
      final id = '${actor['id']}';
      if (!maySpeak(actor) || !visibleIds.contains(id) || (_cooldowns[id] ?? 0) > 0) continue;
      final state = actor['scene_behavior'] as Map? ?? const {};
      final lines = state['lines'] as List? ?? const [];
      for (var index = 0; index < lines.length; index++) {
        final line = lines[index] as Map? ?? const {};
        final text = '${line['text'] ?? ''}'.trim();
        final trigger = line['trigger'];
        if (text.isEmpty || (trigger != 'idle' && trigger != 'nearby')) continue;
        if (trigger == 'nearby' && !nearbyIds.contains(id)) continue;
        final token = '$sceneId|$id|${state['source_turn']}|$index|$text';
        if (!_spoken.add(token)) continue;
        if (_spoken.length > 256) _spoken.remove(_spoken.first);
        _cooldowns[id] = 40;
        active = NovelSceneSpeech(id, text, token,
          novelSceneBubblePages(text).length * novelSceneBubblePageMilliseconds / 1000.0);
        return;
      }
    }
    _delay = 2;
  }
}
