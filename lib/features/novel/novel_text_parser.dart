import 'dart:math' as math;

import 'novel_models.dart';

class NovelTextParser {
  const NovelTextParser({
    // 先按句分页，字数限制保护超长句，旁白由阅读器继续按实际行数拆页。
    this.maxDialogueCharsPerPage = 96,
    this.maxNarrationCharsPerPage = 150,
    this.mergeNarrationMaxChars = 140,
  });

  final int maxDialogueCharsPerPage;
  final int maxNarrationCharsPerPage;
  final int mergeNarrationMaxChars;


  static final RegExp _structuredTagBlock = RegExp(
    r'<(inner|template|think|score|suggested_replies|reply|state_update|protagonist_update|node_status|current_intent|planted_hooks|next_plan|item_event|dice_check|task_update|relation_state|memory_anchors|past_milestones|immutable_facts|current_scene|scene_presence|pacing_reference|hook_style_reference)\b[^>]*>[\s\S]*?<\/\1>',
    caseSensitive: false,
  );

  static final RegExp _structuredSelfClosing = RegExp(
    r'<(inner|template|think|score|suggested_replies|reply)\b[^>]*\/?>',
    caseSensitive: false,
  );

  String cleanAiTags(String text) {
    if (text.isEmpty) return '';
    var result = text.replaceAll(RegExp(r'[\u200B-\u200D\uFEFF]'), '');
    result = result.replaceAllMapped(
      RegExp(r'[\*_]*\[([^\]]+)\][\*_]*'),
      (match) => '[${match.group(1)}]',
    );
    result = result.replaceAll(_structuredTagBlock, '');
    result = result.replaceAll(_structuredSelfClosing, '');
    result = result.replaceAll(
      RegExp(
        r'<(inner|template|think|score|suggested_replies|reply)\b[\s\S]*',
        caseSensitive: false,
      ),
      '',
    );
    result = result.replaceAll(
      RegExp(r'<\/?(?:[a-zA-Z_][a-zA-Z0-9_:-]*)\b[^>]*>'),
      '',
    );
    result = result.replaceAll(RegExp(r'<[\/a-zA-Z_]+[^>]*$'), '');
    result = result.replaceAll(RegExp(r'\n\s*\n'), '\n');
    return result;
  }

  String cleanStreamingText(String text) {
    var filtered = cleanAiTags(text);
    filtered = filtered.replaceAll(
      RegExp(r'<[a-z_]{3,30}(?:[^>]*)?>(?:[^<]*)$', caseSensitive: false),
      '',
    );
    return filtered;
  }

  String extractSpeaker(String chunk) {
    if (chunk.isEmpty) return '';
    final match = RegExp(r'^[\s\*]*[【\[]([^】\]\n]{1,20})[】\]]')
        .firstMatch(chunk);
    return match?.group(1)?.trim() ?? '';
  }

  String stripSpeakerPrefix(String chunk) {
    if (chunk.isEmpty) return '';
    var text = chunk.replaceFirst(
      RegExp(r'^[\s\*]*[【\[][^】\]\n]{1,20}[】\]]\s*'),
      '',
    );
    text = text.replaceFirst(RegExp(r'^[:：]\s*'), '');
    text = text.replaceFirstMapped(
      RegExp(r'^([(（][^)）]+[)）])\s*[:：]\s*'),
      (match) => '${match.group(1)} ',
    );
    return text;
  }

  List<String> splitNovelText(String text) {
    if (text.trim().isEmpty) return const <String>[];
    var content = cleanAiTags(text).trim();
    if (content.isEmpty) return const <String>[];
    content = content.replaceAll(RegExp(r'^[ \t\u3000]+', multiLine: true), '');

    final marker = RegExp(r'(?=[\[【][^\]】]{1,10}[\]】]\s*[：:])');
    final rawSegments = content.split(marker);
    final result = <String>[];
    final speakerPrefix = RegExp(r'^[\[【][^\]】]{1,10}[\]】]\s*[：:]');

    for (var segment in rawSegments) {
      segment = segment.trim();
      if (segment.isEmpty) continue;
      if (speakerPrefix.hasMatch(segment)) {
        final firstNewline = segment.indexOf('\n');
        if (firstNewline >= 0) {
          final dialogue = segment.substring(0, firstNewline).trim();
          final pureText = dialogue
              .replaceFirst(RegExp(r'^[\[【][^\]】]{1,10}[\]】]\s*[：:]\s*'), '')
              .trim();
          if (pureText.isNotEmpty) result.add(dialogue);
          final narration = segment.substring(firstNewline).split('\n');
          for (final line in narration) {
            final cleaned = line.trim();
            if (cleaned.isNotEmpty) result.add(cleaned);
          }
        } else {
          final pureText = segment
              .replaceFirst(RegExp(r'^[\[【][^\]】]{1,10}[\]】]\s*[：:]\s*'), '')
              .trim();
          if (pureText.isNotEmpty) result.add(segment);
        }
      } else {
        for (final line in segment.split('\n')) {
          final cleaned = line.trim();
          if (cleaned.isNotEmpty) result.add(cleaned);
        }
      }
    }
    return result;
  }

  List<String> _completeTailPieces(String chunk) {
    if (chunk.isEmpty) return const <String>[];
    final speaker = extractSpeaker(chunk);
    final body = stripSpeakerPrefix(chunk);
    final prefix = speaker.isEmpty ? '' : '【$speaker】：';
    final result = <String>[];
    var start = 0;
    for (var i = 0; i < body.length; i++) {
      if ('。！？；…?!;'.contains(body[i])) {
        final piece = body.substring(start, i + 1).trim();
        if (piece.isNotEmpty) result.add('$prefix$piece');
        start = i + 1;
      }
    }
    if (start >= body.length) return result;
    return result;
  }

  List<String> splitReaderSentences(String text) {
    final result = <String>[];
    final endings = RegExp(r'[。！？!?]+[”」』"’]*|\n+');
    var start = 0;
    for (final match in endings.allMatches(text)) {
      final sentence = text.substring(start, match.end).trim();
      if (sentence.isNotEmpty) result.add(sentence);
      start = match.end;
    }
    final tail = text.substring(start).trim();
    if (tail.isNotEmpty) result.add(tail);
    return result;
  }

  List<String> _splitPlainText(String body, int maxChars) {
    if (body.trim().isEmpty) return const <String>[];
    if (body.trim().length <= maxChars) return <String>[body.trim()];

    final tokens = <String>[];
    final tokenRegex = RegExp(
      r'(\*\*[\s\S]*?\*\*|\*[\s\S]*?\*|["【《（\[(][\s\S]*?["】》）\])]|[a-zA-Z0-9_]+[。！？，、；：.,!?;:]*|[\s\S][。！？，、；：.,!?;:]*)',
    );
    for (final match in tokenRegex.allMatches(body)) {
      final value = match.group(0);
      if (value != null && value.isNotEmpty) tokens.add(value);
    }
    if (tokens.isEmpty) tokens.add(body);

    final result = <String>[];
    var current = '';
    for (final token in tokens) {
      if (current.isNotEmpty && current.length + token.length > maxChars) {
        result.add(current.trim());
        current = token.trimLeft();
      } else {
        current = current.isEmpty ? token.trimLeft() : '$current$token';
      }
    }
    if (current.trim().isNotEmpty) result.add(current.trim());
    return result;
  }

  List<String> _splitLongChunk(String chunk) {
    final speaker = extractSpeaker(chunk);
    final body = stripSpeakerPrefix(chunk);
    final maxChars = speaker.isEmpty
        ? maxNarrationCharsPerPage
        : maxDialogueCharsPerPage;
    if (body.trim().length <= maxChars) return <String>[chunk.trim()];
    final prefix = speaker.isEmpty ? '' : '【$speaker】：';
    return _splitPlainText(body, maxChars)
        .map((piece) => '$prefix$piece'.trim())
        .toList(growable: false);
  }

  // Match the backend's source segmentation, including quoted blocks and semicolons.
  List<int> _sourceSegmentEnds(String text) {
    const quotes = {'“': '”', '「': '」', '『': '』', '‘': '’', '"': '"'};
    final stack = <String>[];
    final ends = <int>[];
    var start = 0;
    void flush(int end) {
      if (text.substring(start, end).trim().isNotEmpty) ends.add(end);
      start = end;
    }

    for (var i = 0; i < text.length; i++) {
      final char = text[i];
      if (stack.isNotEmpty) {
        if (char == stack.last) {
          stack.removeLast();
          if (stack.isEmpty) flush(i + 1);
        } else if (quotes.containsKey(char)) {
          stack.add(quotes[char]!);
        }
      } else if (quotes.containsKey(char)) {
        flush(i);
        stack.add(quotes[char]!);
      } else if ('。！？!?；;\n'.contains(char)) {
        flush(i + 1);
      }
    }
    flush(text.length);
    return ends;
  }

  List<NovelSentence> _paginateStructuredSentences(
    List<NovelSentence> input,
  ) {
    final result = <NovelSentence>[];
    for (var itemIndex = 0; itemIndex < input.length; itemIndex++) {
      final item = input[itemIndex];
      final maxChars = item.isNarration
          ? maxNarrationCharsPerPage
          : maxDialogueCharsPerPage;
      final ends = _sourceSegmentEnds(item.text);
      final exactRange = item.storySourceStartSegment >= 0 &&
          ends.length == item.storySourceEndSegment - item.storySourceStartSegment + 1;
      final pieces = <({String text, int segment})>[];
      var offset = 0;
      for (final sentence in splitReaderSentences(item.text)) {
        final sentenceStart = item.text.indexOf(sentence, offset);
        var sourceIndex = 0;
        if (exactRange) {
          sourceIndex = ends.indexWhere((end) => end > sentenceStart);
        }
        final segment = item.storySourceStartSegment < 0
            ? -1
            : item.storySourceStartSegment + math.max(0, sourceIndex).toInt();
        for (final piece in _splitPlainText(sentence, maxChars)) {
          pieces.add((text: piece, segment: segment));
        }
        offset = sentenceStart + sentence.length;
      }
      if (pieces.isEmpty) continue;
      for (var i = 0; i < pieces.length; i++) {
        result.add(
          item.copyWith(
            text: pieces[i].text,
            storyDisplaySegment: pieces[i].segment,
            leadingNarration: i == 0 ? item.leadingNarration : '',
            trailingNarration: i == pieces.length - 1 ? item.trailingNarration : '',
            sourceItemIndices: <int>[itemIndex],
            // The final fragment completes the source range for the storyboard.
            storySourceEndSegment:
                i == pieces.length - 1 ? item.storySourceEndSegment : -1,
            // 预加载提示只需要附在最后一页，避免同一句分页时重复触发。
            preloadPortrait: i == pieces.length - 1 && item.preloadPortrait,
            nextSpeakerName:
                i == pieces.length - 1 ? item.nextSpeakerName : '',
            nextCharacterId:
                i == pieces.length - 1 ? item.nextCharacterId : '',
            nextPortraitUrl:
                i == pieces.length - 1 ? item.nextPortraitUrl : '',
            nextAvatarUrl:
                i == pieces.length - 1 ? item.nextAvatarUrl : '',
          ),
        );
      }
    }
    return result;
  }

  List<int> _unionSourceItems(List<int> a, List<int> b) {
    if (a.isEmpty) return b;
    if (b.isEmpty) return a;
    return (<int>{...a, ...b}.toList()..sort());
  }

  List<NovelSentence> mergeNarrations(List<NovelSentence> input) {
    if (input.isEmpty) return input;
    final result = <NovelSentence>[];
    NovelSentence? pending;

    void flush() {
      if (pending != null) {
        result.add(pending!);
        pending = null;
      }
    }

    for (final item in input) {
      if (!_isPackableNarration(item)) {
        flush();
        result.add(item);
        continue;
      }
      if (pending == null) {
        pending = item;
      } else if (pending!.text.length + item.text.length <=
          mergeNarrationMaxChars) {
        pending = pending!.copyWith(
          text: '${pending!.text}\n\n${item.text}',
          storySourceEndSegment:
              math.max(pending!.storySourceEndSegment, item.storySourceEndSegment),
          sourceItemIndices: _unionSourceItems(
            pending!.sourceItemIndices,
            item.sourceItemIndices,
          ),
          preloadPortrait: item.preloadPortrait || pending!.preloadPortrait,
          nextSpeakerName: item.nextSpeakerName.isNotEmpty
              ? item.nextSpeakerName
              : pending!.nextSpeakerName,
          nextCharacterId: item.nextCharacterId.isNotEmpty
              ? item.nextCharacterId
              : pending!.nextCharacterId,
          nextPortraitUrl: item.nextPortraitUrl.isNotEmpty
              ? item.nextPortraitUrl
              : pending!.nextPortraitUrl,
          nextAvatarUrl: item.nextAvatarUrl.isNotEmpty
              ? item.nextAvatarUrl
              : pending!.nextAvatarUrl,
        );
      } else {
        flush();
        pending = item;
      }
    }
    flush();
    return result;
  }

  bool _isPackableNarration(NovelSentence item) {
    if (!item.isNarration) return false;
    final type = item.type.toLowerCase().trim();
    return type.isEmpty ||
        const <String>{
          'narration',
          'narrative',
          'action',
          'description',
        }.contains(type);
  }

  List<NovelSentence> buildSentences({
    required NovelMessage? message,
    required bool isGenerating,
    List<JsonMap> storyboardShots = const [],
  }) {
    if (message == null) return const <NovelSentence>[];
    if (message.sentenceItems.isNotEmpty) {
      if (message.customAttributes['is_prologue'] == true) {
        return [
          for (final (index, line) in message.sentenceItems.indexed)
            line.copyWith(sourceItemIndices: [index]),
        ];
      }
      final pages = _paginateStructuredSentences(message.sentenceItems);
      return isGenerating ? pages : _pairReaderParagraphs(pages, storyboardShots);
    }
    if (message.content.trim().isEmpty) return const <NovelSentence>[];

    final chunks = splitNovelText(message.content)
        .where((chunk) => chunk.trim().isNotEmpty)
        .toList();
    var displayable = chunks;
    if (isGenerating) {
      if (chunks.isEmpty) return const <NovelSentence>[];
      final completeChunks = chunks.length > 1
          ? chunks.sublist(0, chunks.length - 1)
          : <String>[];
      final tail = chunks.last;
      displayable = <String>[...completeChunks, ..._completeTailPieces(tail)];
    }

    final sentences = <NovelSentence>[];
    for (final chunk in displayable) {
      for (final page in _splitLongChunk(chunk)) {
        final speaker = extractSpeaker(page);
        sentences.add(
          NovelSentence(
            text: stripSpeakerPrefix(page).trim(),
            type: speaker.isEmpty ? 'narration' : 'dialogue',
            speakerName: speaker,
            isProtagonist: speaker == '我',
          ),
        );
      }
    }
    return _paginateStructuredSentences(sentences);
  }

  List<NovelSentence> _pairReaderParagraphs(
    List<NovelSentence> sentences,
    List<JsonMap> shots,
  ) {
    if (shots.isEmpty) return sentences;
    int frameFor(NovelSentence sentence) {
      final segment = sentence.storyDisplaySegment ?? -1;
      var frame = 0;
      for (final shot in shots) {
        final checkpoint = intValue(
          shot['reveal_after_segment'] ?? shot['source_segment_end'], -1,
        );
        if (checkpoint >= 0 && checkpoint <= segment) {
          frame = math.max(frame, intValue(shot['shot_id'])).toInt();
        }
      }
      return frame;
    }

    final pages = <NovelSentence>[];
    for (final sentence in sentences) {
      if (pages.isEmpty) {
        pages.add(sentence);
        continue;
      }
      final previous = pages.last;
      final limit = sentence.isNarration
          ? maxNarrationCharsPerPage
          : maxDialogueCharsPerPage;
      final sameSpeaker = previous.type == sentence.type &&
          previous.speakerName == sentence.speakerName &&
          previous.characterId == sentence.characterId &&
          previous.isProtagonist == sentence.isProtagonist;
      final sameUnknownSource = sentence.speakerName != '???' ||
          previous.sourceItemIndices.first == sentence.sourceItemIndices.first;
      if (!previous.hasMixedContent && !sentence.hasMixedContent &&
          sameSpeaker && sameUnknownSource &&
          !previous.text.contains('\n') && !sentence.text.contains('\n') &&
          previous.text.length + sentence.text.length <= limit &&
          frameFor(previous) > 0 && frameFor(previous) == frameFor(sentence)) {
        pages[pages.length - 1] = previous.copyWith(
          text: '${previous.text}\n${sentence.text}',
          storySourceEndSegment: sentence.storySourceEndSegment,
          sourceItemIndices: _unionSourceItems(
            previous.sourceItemIndices, sentence.sourceItemIndices,
          ),
          preloadPortrait: sentence.preloadPortrait,
          nextSpeakerName: sentence.nextSpeakerName,
          nextCharacterId: sentence.nextCharacterId,
          nextPortraitUrl: sentence.nextPortraitUrl,
          nextAvatarUrl: sentence.nextAvatarUrl,
        );
      } else {
        pages.add(sentence);
      }
    }
    return pages;
  }

  List<String> scanLorebook(List<JsonMap> lorebook, String prompt) {
    if (lorebook.isEmpty || prompt.trim().isEmpty) return const <String>[];

    final normalizedPrompt = prompt.toLowerCase();
    final matchedContents = <String>[];
    final dedupe = <String>{};

    for (final entry in lorebook) {
      if (entry['enabled'] == false) continue;

      final keysRaw = entry['keys'] ?? entry['keywords'] ?? entry['key'];
      final keys = keysRaw is List
          ? keysRaw.map(stringValue).where((e) => e.isNotEmpty).toList()
          : stringValue(keysRaw)
              .split(RegExp(r'[,，、\s]+'))
              .where((e) => e.isNotEmpty)
              .toList();

      // Vue 的逻辑是“至少命中一个关键词”才激活；空 keys 不自动注入。
      final hit = keys.any(
        (key) => normalizedPrompt.contains(key.toLowerCase()),
      );
      if (!hit) continue;

      final content = stringValue(entry['content']);
      if (content.isEmpty) continue;
      final identity = stringValue(entry['id'], content);
      if (!dedupe.add(identity)) continue;
      matchedContents.add(content);
    }

    return matchedContents;
  }

  String generateSearchQuery(String prompt, List<NovelMessage> history) {
    if (history.isEmpty) return prompt;
    final last = history.last;
    final context = last.role == NovelMessageRole.assistant ? last.content : '';
    final combined = '$context $prompt';
    return combined.length <= 150
        ? combined
        : combined.substring(combined.length - 150);
  }

  List<NovelMessage> trimHistory(
    List<NovelMessage> history, [
    int maxCount = 20,
    int maxChars = 3000,
  ]) {
    if (history.isEmpty) return const <NovelMessage>[];

    final sliced = history.length <= maxCount
        ? List<NovelMessage>.of(history)
        : history.sublist(history.length - maxCount);

    var totalChars = 0;
    final result = <NovelMessage>[];
    for (var i = sliced.length - 1; i >= 0; i--) {
      final message = sliced[i];
      final length = message.content.length;
      if (totalChars + length > maxChars) break;
      totalChars += length;
      result.insert(0, message);
    }
    return result;
  }

}
