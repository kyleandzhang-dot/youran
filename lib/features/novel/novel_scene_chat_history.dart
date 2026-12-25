import 'dart:collection';
import 'dart:async';
import 'novel_scene_bubble_paging.dart';
import 'package:flutter/foundation.dart';

class NovelSceneChatEntry {
  const NovelSceneChatEntry(this.speaker, this.text, this.isPrivate);
  final String speaker;
  final String text;
  final bool isPrivate;
}

/// Archive each speaker only after all of their bubble pages have finished.
class NovelSceneChatHistory extends ValueNotifier<List<NovelSceneChatEntry>> {
  NovelSceneChatHistory({int Function()? nowMilliseconds, this.canRecord})
    : _now = nowMilliseconds ?? (() => DateTime.now().millisecondsSinceEpoch),
      super(const []);
  final int Function() _now;
  final bool Function(String sceneId)? canRecord;
  final _seen = LinkedHashSet<String>();
  Timer? _timer;
  Map<String, dynamic>? _dialogue;

  void ingest(Map<String, dynamic> dialogue) {
    if (dialogue['at'] is! num) return;
    // Finish due lines from the old exchange before replacing it. Interrupted
    // lines that never finished are not silently archived as already spoken.
    _flush();
    _dialogue = Map<String, dynamic>.of(dialogue);
    _flush();
  }

  void _flush() {
    _timer?.cancel();
    _timer = null;
    final dialogue = _dialogue;
    if (dialogue == null) return;
    if (canRecord?.call('${dialogue['scene_id'] ?? ''}') == false) {
      _dialogue = null;
      return;
    }
    final now = _now();
    final at = (dialogue['at'] as num).toInt();
    final private =
        dialogue['channel'] == 'private' || dialogue['channel'] == 'target';
    final entries = List<NovelSceneChatEntry>.of(value);
    int? nextEnd;
    void archive(String key, String speaker, String text, int end, {bool? isPrivate}) {
      if (text.trim().isEmpty || _seen.contains('$at|$key')) return;
      if (end > now) {
        if (nextEnd == null || end < nextEnd!) nextEnd = end;
        return;
      }
      _seen.add('$at|$key');
      entries.add(NovelSceneChatEntry(speaker, text.trim(), isPrivate ?? private));
    }

    final player = '${dialogue['player_text'] ?? ''}';
    archive(
      'player',
      '你',
      player,
      at + novelScenePlayerBubbleDuration(dialogue),
    );
    var end = at + novelSceneReplyStartMilliseconds(dialogue);
    final replies = dialogue['replies'] as List? ?? const [];
    for (var i = 0; i < replies.length; i++) {
      final reply = replies[i];
      if (reply is! Map) continue;
      final text = '${reply['text'] ?? ''}';
      end +=
          novelSceneBubblePages(text, private: novelSceneReplyIsPrivate(reply, dialogue)).length *
          novelSceneBubblePageMilliseconds;
      final target = reply['addressed_to'] == 'player'
          ? '你'
          : '${reply['addressed_name'] ?? ''}'.trim();
      final speaker = '${reply['name'] ?? '角色'}';
      archive('reply:$i:${reply['id']}', target.isEmpty ? speaker : '$speaker → $target', text, end,
        isPrivate:novelSceneReplyIsPrivate(reply, dialogue));
    }
    while (_seen.length > 80) {
      _seen.remove(_seen.first);
    }
    if (entries.length != value.length ||
        entries.lastOrNull != value.lastOrNull) {
      value = List.unmodifiable(
        entries.skip(entries.length > 20 ? entries.length - 20 : 0),
      );
    }
    if (nextEnd != null)
      _timer = Timer(Duration(milliseconds: nextEnd! - now), _flush);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
