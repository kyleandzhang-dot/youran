import 'dart:collection';
import 'package:characters/characters.dart';
import 'package:flutter/painting.dart';

const novelScenePlayerBubbleMilliseconds = 2000;
const novelSceneBubblePageMilliseconds = 6000;
final _pageCache = LinkedHashMap<String, List<String>>();

List<String> novelSceneBubblePages(String text, {bool private = false}) {
  text=text.replaceAll(RegExp(r'[\u{1F000}-\u{1FAFF}\u{2300}-\u{23FF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}\u{FE0F}\u{200D}\u{20E3}]',unicode:true),'');
  final key = '$private|$text';
  final cached = _pageCache[key];
  if (cached != null) return cached;
  final chars = text.trim().characters.toList();
  final pages = <String>[];
  var offset = 0;
  while (offset < chars.length) {
    var lo = 1, hi = chars.length - offset, fit = 1;
    while (lo <= hi) {
      final mid = (lo + hi) ~/ 2;
      final painter = TextPainter(
        text: TextSpan(text: chars.sublist(offset, offset + mid).join(),
          style: TextStyle(fontSize: private ? 13 : 12, height: 1.3, fontWeight: FontWeight.w600)),
        textDirection: TextDirection.ltr, maxLines: 3,
      )..layout(maxWidth: private ? 150 : 136);
      final exceeds = painter.didExceedMaxLines;
      painter.dispose();
      if (exceeds) { hi = mid - 1; } else { fit = mid; lo = mid + 1; }
    }
    // Prefer a nearby punctuation boundary without discarding any characters.
    if (offset + fit < chars.length) {
      for (var i = fit; i >= (fit * .65).ceil(); i--) {
        if ('。！？；，,.!?;'.contains(chars[offset + i - 1])) { fit = i; break; }
      }
    }
    pages.add(chars.sublist(offset, offset + fit).join());
    offset += fit;
  }
  if (_pageCache.length >= 128) _pageCache.remove(_pageCache.keys.first);
  return _pageCache[key] = List.unmodifiable(pages);
}

int novelScenePlayerBubbleDuration(Map<String,dynamic> dialogue) =>
    novelSceneBubblePages('${dialogue['player_text'] ?? ''}',
        private: dialogue['channel'] == 'private').isEmpty
    ? 0 : novelScenePlayerBubbleMilliseconds;

int novelSceneReplyStartMilliseconds(Map<String,dynamic> dialogue) {
  final playerTime = novelScenePlayerBubbleDuration(dialogue);
  final start=(dialogue['at'] as num?)?.toInt() ?? 0;
  final received=(dialogue['received_at'] as num?)?.toInt() ?? start;
  return received-start>playerTime ? received-start : playerTime;
}

bool novelSceneReplyIsPrivate(Map reply, Map dialogue) =>
    (reply['channel'] ?? dialogue['channel']) == 'private';

/// Actions share the bubble clock, including late replies and multi-page lines.
typedef NovelReplyCue = ({int index, int start, int end, int release, Map reply});

List<NovelReplyCue> novelReplyCues(Map<String, dynamic> dialogue) {
  final cues = <NovelReplyCue>[];
  var end = ((dialogue['at'] as num?)?.toInt() ?? 0) +
      novelSceneReplyStartMilliseconds(dialogue);
  for (final reply in dialogue['replies'] as List? ?? const []) {
    final pages = novelSceneBubblePages('${reply['text'] ?? ''}',
        private: novelSceneReplyIsPrivate(reply, dialogue));
    final start = end;
    end += pages.length * novelSceneBubblePageMilliseconds;
    final walking = reply['move_timing'] == 'during' && reply['movement'] is Map;
    cues.add((index: cues.length, start: start, end: end,
        release: pages.isEmpty ? 0 : walking ? start : end, reply: reply as Map));
  }
  return cues;
}

Map<String, int> novelSceneActionTimes(Map<String, dynamic> dialogue) => {
  for (final cue in novelReplyCues(dialogue))
    if (cue.start != cue.end) '${cue.reply['id']}': cue.release,
};

int novelSceneDialogueDuration(Map<String, dynamic> dialogue) {
  final replies=dialogue['replies'] as List? ?? const [];
  final playerTime = novelScenePlayerBubbleDuration(dialogue);
  if(replies.isEmpty) return playerTime;
  var duration=novelSceneReplyStartMilliseconds(dialogue);
  for(final reply in replies) {
    duration+=novelSceneBubblePages('${reply['text'] ?? ''}',
      private:novelSceneReplyIsPrivate(reply, dialogue)).length*novelSceneBubblePageMilliseconds;
  }
  if (replies.any((r) => r is Map && r['movement'] is Map)) {
    final minimum=novelSceneReplyStartMilliseconds(dialogue)+1200;
    if (duration<minimum) return minimum;
  }
  return duration>0 ? duration : novelSceneBubblePageMilliseconds;
}

class NovelSceneBubblePlayback {
  const NovelSceneBubblePlayback(this.text,this.age,{this.isPrivate=false, this.speakerName = '', this.speakerId='', this.targetId='', this.targetName='',this.typingAge});
  final String speakerName;
  final String speakerId;
  final String targetId;
  final String targetName;
  final double? typingAge;

  String label(Map<String,String> names) {
    final target = targetId == 'player' ? '你' : targetName.isNotEmpty ? targetName : names[targetId];
    if (target == null || target.isEmpty) return isPrivate ? '低声说' : '';
    return isPrivate ? '低声对$target说' : '对$target说';
  }
  String? partnerOf(String id) {
    if (targetId.isEmpty || targetId == speakerId) return null;
    if (speakerId == id) return targetId;
    if (targetId == id) return speakerId;
    return null;
  }

  final bool isPrivate;
  final String text;
  final double age;
}

NovelSceneBubblePlayback? novelSceneBubblePlayback(
    Map<String,dynamic> dialogue,String? actorId,int nowMs) {
  final elapsed=nowMs-((dialogue['at'] as num?)?.toInt() ?? 0);
  NovelSceneBubblePlayback? playback(String text,int offset,bool private,Map reply) {
    if(elapsed<offset)return null;
    final pages=novelSceneBubblePages(text,private:private);
    final page=(elapsed-offset)~/novelSceneBubblePageMilliseconds;
    if(page>=pages.length)return null;
    return NovelSceneBubblePlayback(pages[page],
      ((elapsed-offset)%novelSceneBubblePageMilliseconds)/1000.0,isPrivate:private,speakerName:"${reply['name'] ?? ''}".trim(),
      speakerId:"${reply['id']}",targetId:"${reply['addressed_to'] ?? ''}".trim(),
      targetName:"${reply['addressed_name'] ?? ''}".trim());
  }
  if(actorId=='player-dialogue' || (actorId==null && elapsed>=0 && elapsed<novelScenePlayerBubbleDuration(dialogue))) {
    if (elapsed < 0 || elapsed >= novelScenePlayerBubbleMilliseconds) return null;
    final private = dialogue['channel'] == 'private';
    final pages = novelSceneBubblePages('${dialogue['player_text'] ?? ''}', private: private);
    if (pages.isEmpty) return null;
    // One time budget for the entire message, with a single fade in and out.
    final page = elapsed * pages.length ~/ novelScenePlayerBubbleMilliseconds;
    return NovelSceneBubblePlayback(pages[page], elapsed / 1000.0, isPrivate: private, speakerName: '你', speakerId:'player',
        targetId:"${dialogue['target_id'] ?? ''}".trim(),targetName:"${dialogue['target_name'] ?? ''}".trim(),
        typingAge: (elapsed * pages.length % novelScenePlayerBubbleMilliseconds) / 1000.0);
  }
  var offset=novelSceneReplyStartMilliseconds(dialogue);
  for(final reply in dialogue['replies'] as List? ?? const []) {
    final text='${reply['text'] ?? ''}';
    final private=novelSceneReplyIsPrivate(reply,dialogue);
    if(actorId==null || '${reply['id']}'==actorId) {
      final current=playback(text,offset,private,reply);
      if(current!=null)return current;
    }
    offset+=novelSceneBubblePages(text,private:private).length*novelSceneBubblePageMilliseconds;
  }
  return null;
}

String novelSceneTypewriterText(String text, double age, {bool player = false}) {
  final chars=text.characters;
  // Leave reading time before the next page, even in the shorter player window.
  final duration=(chars.length*.045).clamp(.2,player ? 1.35 : 2.6);
  final fraction=(age/duration).clamp(0.0,1.0);
  return chars.take((chars.length*fraction).floor()).toString();
}

/// One owner for NPC speech until the whole exchange (including all pages) ends.
bool novelSceneConversationActive(Map<String,dynamic> dialogue, int nowMs, {String? sceneId}) {
  if (dialogue.isEmpty || (sceneId != null && dialogue['scene_id'] != sceneId)) return false;
  if (dialogue['awaiting_reply'] == true) return true;
  final at = (dialogue['at'] as num?)?.toInt();
  if (at == null) return false;
  final elapsed = nowMs-at;
  return elapsed >= 0 && elapsed < novelSceneDialogueDuration(dialogue);
}
