import 'dart:convert';

typedef JsonMap = Map<String, dynamic>;

JsonMap asJsonMap(dynamic value) {
  if (value is JsonMap) return value;
  if (value is Map) {
    return value.map((key, value) => MapEntry(key.toString(), value));
  }
  return <String, dynamic>{};
}

List<JsonMap> asJsonList(dynamic value) {
  if (value is! List) return const <JsonMap>[];
  return value.map(asJsonMap).where((item) => item.isNotEmpty).toList();
}

String stringValue(dynamic value, [String fallback = '']) {
  if (value == null) return fallback;
  final result = value.toString();
  return result == 'null' ? fallback : result;
}

int intValue(dynamic value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(stringValue(value)) ?? fallback;
}

double doubleValue(dynamic value, [double fallback = 0]) {
  if (value is double) return value;
  if (value is num) return value.toDouble();
  return double.tryParse(stringValue(value)) ?? fallback;
}

bool boolValue(dynamic value, [bool fallback = false]) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  final normalized = stringValue(value).toLowerCase();
  if (const {'1', 'true', 'yes', 'y'}.contains(normalized)) return true;
  if (const {'0', 'false', 'no', 'n', ''}.contains(normalized)) return false;
  return fallback;
}

JsonMap decodeJsonMap(String value) {
  try {
    return asJsonMap(jsonDecode(value));
  } catch (_) {
    return <String, dynamic>{};
  }
}

class NovelStoryClock {
  const NovelStoryClock({
    this.version = 1,
    this.enabled = true,
    this.dayIndex = 1,
    this.minuteOfDay,
    this.period = '',
    this.timePrecision = 'unknown',
    this.configuredPrecision = 'auto',
    this.dayLabel = '',
    this.timeDescription = '',
    this.display = '',
  });

  final int version;
  final bool enabled;
  final int dayIndex;
  final int? minuteOfDay;
  final String period;
  final String timePrecision;
  final String configuredPrecision;
  final String dayLabel;
  final String timeDescription;
  final String display;

  String get periodKey => period.trim().toLowerCase();

  bool get hasKnownTime =>
      enabled && (display.trim().isNotEmpty || periodKey.isNotEmpty || minuteOfDay != null);

  String get displayLabel {
    final explicit = display.trim();
    if (explicit.isNotEmpty) return explicit;
    if (!enabled) return '';
    final day = dayLabel.trim().isNotEmpty ? dayLabel.trim() : '第${dayIndex < 1 ? 1 : dayIndex}天';
    final time = timeDescription.trim();
    return time.isEmpty ? day : '$day · $time';
  }

  factory NovelStoryClock.fromDynamic(dynamic value) {
    final json = asJsonMap(value);
    if (json.isEmpty) return const NovelStoryClock();

    final rawMinute = json['minute_of_day'];
    final parsedMinute = rawMinute == null ? null : intValue(rawMinute, -1);
    final minute = parsedMinute != null && parsedMinute >= 0 && parsedMinute < 1440
        ? parsedMinute
        : null;
    final dayIndex = intValue(json['day_index'], 1);

    return NovelStoryClock(
      version: intValue(json['version'], 1),
      enabled: boolValue(json['enabled'], true),
      dayIndex: dayIndex < 1 ? 1 : dayIndex,
      minuteOfDay: minute,
      period: stringValue(json['period'] ?? json['period_key']).trim().toLowerCase(),
      timePrecision: stringValue(json['time_precision'], 'unknown').trim().toLowerCase(),
      configuredPrecision:
          stringValue(json['configured_precision'], 'auto').trim().toLowerCase(),
      dayLabel: stringValue(json['day_label']),
      timeDescription: stringValue(
        json['time_desc'] ?? json['period_name'],
      ),
      display: stringValue(json['display']),
    );
  }
}

class NovelWorldState {
  const NovelWorldState({
    this.location = '',
    this.currentSceneId = '',
    this.weather = '',
    this.timeDescription = '',
    this.atmosphere = '',
    this.backgroundUrl = '',
    this.timeLabel = '故事开始',
    this.currentDay = 1,
  });

  final String location;
  final String currentSceneId;
  final String weather;
  final String timeDescription;
  final String atmosphere;
  final String backgroundUrl;
  final String timeLabel;
  final int currentDay;

  factory NovelWorldState.fromJson(JsonMap json) {
    final custom = asJsonMap(json['custom_attributes']);
    return NovelWorldState(
      location: stringValue(json['current_location'] ?? json['location']),
      currentSceneId: stringValue(json['current_scene_id'] ?? custom['current_scene_id']),
      weather: stringValue(json['weather']),
      timeDescription: stringValue(
        custom['time_desc'] ?? json['time_desc'] ?? json['world_time_str'],
      ),
      atmosphere: stringValue(custom['atmosphere'] ?? json['atmosphere']),
      backgroundUrl: stringValue(
        custom['current_background_url'] ??
            json['current_background_url'] ??
            json['background_image'],
      ),
      timeLabel: stringValue(json['time_label'], '故事开始'),
      currentDay: intValue(json['story_current_day'] ?? json['current_day'], 1),
    );
  }

  NovelWorldState copyWith({
    String? location,
    String? currentSceneId,
    String? weather,
    String? timeDescription,
    String? atmosphere,
    String? backgroundUrl,
    String? timeLabel,
    int? currentDay,
  }) {
    return NovelWorldState(
      location: location ?? this.location,
      // 地点先更新、地图稍后刷新时，不能继续用上一个地点的 ID 取显示名。
      currentSceneId: currentSceneId ??
          (location != null && location != this.location ? '' : this.currentSceneId),
      weather: weather ?? this.weather,
      timeDescription: timeDescription ?? this.timeDescription,
      atmosphere: atmosphere ?? this.atmosphere,
      backgroundUrl: backgroundUrl ?? this.backgroundUrl,
      timeLabel: timeLabel ?? this.timeLabel,
      currentDay: currentDay ?? this.currentDay,
    );
  }
}

class NovelCharacter {
  const NovelCharacter({
    required this.id,
    required this.name,
    this.avatarUrl = '',
    this.portraitUrl = '',
    this.isMain = false,
    this.affection = 0,
    this.affectionLabel = '',
    this.romance = 0,
    this.inhibition = 0,
    this.aliases = const <String>[],
    this.gender = '',
    this.status = const <String, dynamic>{},
    this.persona = const <String, dynamic>{},
    this.milestones = const <JsonMap>[],
  });

  final String id;
  final String name;
  final String avatarUrl;
  final String portraitUrl;
  final bool isMain;
  final int affection;
  final String affectionLabel;
  final int romance;
  final int inhibition;
  final List<String> aliases;
  final String gender;
  final JsonMap status;
  final JsonMap persona;
  final List<JsonMap> milestones;

  factory NovelCharacter.fromJson(JsonMap json) {
    dynamic personaRaw = json['persona'] ?? json['json_data'];
    final persona = personaRaw is String
        ? decodeJsonMap(personaRaw)
        : asJsonMap(personaRaw);
    final status = asJsonMap(json['status']);
    final aliasesRaw = json['aliases'] ?? persona['aliases'];
    final aliases = aliasesRaw is List
        ? aliasesRaw.map(stringValue).where((e) => e.isNotEmpty).toList()
        : stringValue(aliasesRaw)
            .split(RegExp(r'[、,，\s]+'))
            .where((e) => e.isNotEmpty)
            .toList();

    return NovelCharacter(
      id: stringValue(json['id'] ?? json['character_id']),
      name: stringValue(json['name'], '未命名角色'),
      avatarUrl: stringValue(json['avatar'] ?? json['avatar_url']),
      portraitUrl: stringValue(
        json['tachie'] ?? json['sprite_url'] ?? json['portrait_url'] ?? json['portrait'],
      ),
      isMain: boolValue(json['is_main_character'] ?? json['is_main']),
      affection: intValue(json['affection'] ?? status['affection']),
      affectionLabel: stringValue(
        json['affection_label'] ?? status['affection_label'] ?? status['relationship'],
      ),
      romance: intValue(json['romance'] ?? json['romance_level']),
      inhibition: intValue(json['inhibition'] ?? json['inhibition_level']),
      aliases: aliases,
      gender: stringValue(json['gender'] ?? persona['gender']),
      status: status,
      persona: persona,
      milestones: asJsonList(json['milestones']),
    );
  }

  NovelCharacter copyWith({
    String? id,
    String? name,
    String? avatarUrl,
    String? portraitUrl,
    bool? isMain,
    int? affection,
    String? affectionLabel,
    int? romance,
    int? inhibition,
    List<String>? aliases,
    String? gender,
    JsonMap? status,
    JsonMap? persona,
    List<JsonMap>? milestones,
  }) {
    return NovelCharacter(
      id: id ?? this.id,
      name: name ?? this.name,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      portraitUrl: portraitUrl ?? this.portraitUrl,
      isMain: isMain ?? this.isMain,
      affection: affection ?? this.affection,
      affectionLabel: affectionLabel ?? this.affectionLabel,
      romance: romance ?? this.romance,
      inhibition: inhibition ?? this.inhibition,
      aliases: aliases ?? this.aliases,
      gender: gender ?? this.gender,
      status: status ?? this.status,
      persona: persona ?? this.persona,
      milestones: milestones ?? this.milestones,
    );
  }

  bool matchesName(String target) {
    final normalized = target.trim();
    return normalized.isNotEmpty && (name == normalized || aliases.contains(normalized));
  }
}

class NovelScenario {
  const NovelScenario({
    required this.id,
    required this.title,
    this.description = '',
    this.openingMessage = '',
    this.hostAvatarUrl = '',
    this.artStyle = 'anime',
    this.characters = const <String, NovelCharacter>{},
    this.worldState = const NovelWorldState(),
    this.lorebook = const <JsonMap>[],
    this.bgmConfig = const <String, dynamic>{},
    this.raw = const <String, dynamic>{},
  });

  final String id;
  final String title;
  final String description;
  final String openingMessage;
  final String hostAvatarUrl;
  final String artStyle;
  final Map<String, NovelCharacter> characters;
  final NovelWorldState worldState;
  final List<JsonMap> lorebook;
  final JsonMap bgmConfig;
  final JsonMap raw;

  NovelCharacter? get protagonist {
    for (final character in characters.values) {
      if (character.isMain) return character;
    }
    return null;
  }

  factory NovelScenario.fromJson(JsonMap json) {
    final characterList = asJsonList(
      json['characters_detailed'] ?? json['characters'],
    );
    final characters = <String, NovelCharacter>{};
    for (var i = 0; i < characterList.length; i++) {
      final character = NovelCharacter.fromJson(characterList[i]);
      final key = character.id.isNotEmpty ? character.id : 'character-$i';
      characters[key] = character;
    }

    final world = asJsonMap(json['world_state']);
    final worldSetting = asJsonMap(json['world_setting']);
    final lorebookRoot = asJsonMap(json['lorebook']);
    return NovelScenario(
      id: stringValue(json['id'] ?? json['scenario_id']),
      title: stringValue(json['title'], '互动世界'),
      description: stringValue(json['description']),
      openingMessage: stringValue(
        json['opening_message'],
      ),
      hostAvatarUrl: stringValue(json['host_avatar']),
      artStyle: stringValue(
        json['art_style_base'] ?? worldSetting['art_style_base'],
        'anime',
      ),
      characters: characters,
      worldState: NovelWorldState.fromJson(world),
      lorebook: asJsonList(json['lorebook_entries'] ?? lorebookRoot['entries']),
      bgmConfig: asJsonMap(worldSetting['bgm_config']),
      raw: json,
    );
  }

  NovelScenario copyWith({
    String? id,
    String? title,
    String? description,
    String? openingMessage,
    String? hostAvatarUrl,
    String? artStyle,
    Map<String, NovelCharacter>? characters,
    NovelWorldState? worldState,
    List<JsonMap>? lorebook,
    JsonMap? bgmConfig,
    JsonMap? raw,
  }) {
    return NovelScenario(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      openingMessage: openingMessage ?? this.openingMessage,
      hostAvatarUrl: hostAvatarUrl ?? this.hostAvatarUrl,
      artStyle: artStyle ?? this.artStyle,
      characters: characters ?? this.characters,
      worldState: worldState ?? this.worldState,
      lorebook: lorebook ?? this.lorebook,
      bgmConfig: bgmConfig ?? this.bgmConfig,
      raw: raw ?? this.raw,
    );
  }
}

enum NovelMessageRole { user, assistant, system }

class NovelSentence {
  const NovelSentence({
    required this.text,
    this.type = 'narration',
    this.leadingNarration = '',
    this.trailingNarration = '',
    this.speakerName = '',
    this.characterId = '',
    this.avatarUrl = '',
    this.portraitUrl = '',
    this.isProtagonist = false,
    this.hasSpeech = true,
    this.preloadPortrait = false,
    this.nextSpeakerName = '',
    this.nextCharacterId = '',
    this.nextPortraitUrl = '',
    this.nextAvatarUrl = '',
    this.storySourceStartSegment = -1,
    this.storySourceEndSegment = -1,
    this.storyDisplaySegment,
    this.speakerInfo = const <String, dynamic>{},
    this.sourceItemIndices = const <int>[],
  });

  final String text;
  final String type;
  /// 阅读页允许在同一角色对白前后承载短旁白，减少碎片化翻页。
  final String leadingNarration;
  final String trailingNarration;
  final String speakerName;
  final String characterId;
  final String avatarUrl;
  final String portraitUrl;
  final bool isProtagonist;
  final bool hasSpeech;
  final bool preloadPortrait;
  final String nextSpeakerName;
  final String nextCharacterId;
  final String nextPortraitUrl;
  final String nextAvatarUrl;
  /// Raw Writer display-segment range consumed by this reader sentence.
  /// Storyboard Director uses the exact same segmentation, so this is a stable
  /// chronology clock rather than a guessed percentage through the turn.
  final int storySourceStartSegment;
  final int storySourceEndSegment;
  /// Exact source segment of this displayed sentence, retained across line pages.
  final int? storyDisplaySegment;
  final JsonMap speakerInfo;
  /// 本阅读句由后端 sentence_items 的哪些条目合并/拆分而来（下标 = 后端 sentence_items 下标）。
  /// 仅由 NovelTextParser 在 sentenceItems 路径下填写，朗读(TTS)据此让后端按条目取音频；
  /// 空数组表示无法对应（例如流式中的纯文本回退），此时不提供朗读。
  final List<int> sourceItemIndices;

  bool get isNarration {
    final kind = type.toLowerCase().trim();
    if (const <String>{'dialogue', 'speech', 'character'}.contains(kind)) {
      return false;
    }
    return const <String>{
          'narration',
          'narrative',
          'action',
          'description',
        }.contains(kind) ||
        (speakerName.trim().isEmpty && characterId.trim().isEmpty);
  }

  bool get hasMixedContent =>
      leadingNarration.trim().isNotEmpty || trailingNarration.trim().isNotEmpty;

  String get readerText => <String>[
        leadingNarration.trim(),
        text.trim(),
        trailingNarration.trim(),
      ].where((value) => value.isNotEmpty).join('\n\n');

  factory NovelSentence.fromJson(JsonMap json) {
    final legacyUnknownSpeech = stringValue(json['speakerReason'])
        .startsWith('speaker_unresolved_to_narration');
    final type = legacyUnknownSpeech
        ? 'dialogue'
        : stringValue(json['type'], 'narration');
    final characterId = stringValue(json['characterId'] ?? json['character_id']);
    final protagonist = boolValue(json['is_protagonist'] ?? json['isProtagonist']);
    final speaker = stringValue(json['speakerName'] ?? json['speaker_name']);
    final unknownSpeech = type == 'dialogue' &&
        !protagonist && characterId.isEmpty &&
        !(json['speakerReason'] == 'prologue' && speaker.trim().isNotEmpty);
    return NovelSentence(
      text: stringValue(
        json['currentSentence'] ?? json['current_sentence'] ?? json['text'] ?? json['content'],
      ),
      type: type,
      leadingNarration: stringValue(
        json['leadingNarration'] ?? json['leading_narration'],
      ),
      trailingNarration: stringValue(
        json['trailingNarration'] ?? json['trailing_narration'],
      ),
      speakerName: unknownSpeech ? '???' : speaker,
      characterId: characterId,
      avatarUrl: stringValue(json['avatarUrl'] ?? json['avatar_url']),
      portraitUrl: stringValue(json['portraitUrl'] ?? json['portrait_url']),
      isProtagonist: protagonist,
      hasSpeech: json.containsKey('has_speech')
          ? boolValue(json['has_speech'])
          : boolValue(json['hasSpeech'], true),
      preloadPortrait: boolValue(json['preloadPortrait'] ?? json['preload_portrait']),
      nextSpeakerName: stringValue(json['nextSpeakerName'] ?? json['next_speaker_name']),
      nextCharacterId: stringValue(json['nextCharacterId'] ?? json['next_character_id']),
      nextPortraitUrl: stringValue(json['nextPortraitUrl'] ?? json['next_portrait_url']),
      nextAvatarUrl: stringValue(json['nextAvatarUrl'] ?? json['next_avatar_url']),
      storySourceStartSegment: intValue(
        json['storySourceStartSegment'] ?? json['story_source_start_segment'],
        -1,
      ),
      storySourceEndSegment: intValue(
        json['storySourceEndSegment'] ?? json['story_source_end_segment'],
        -1,
      ),
      speakerInfo: asJsonMap(json['speakerInfo'] ?? json['speaker_info']),
    );
  }

  NovelSentence copyWith({
    String? text,
    String? type,
    String? leadingNarration,
    String? trailingNarration,
    String? speakerName,
    String? characterId,
    String? avatarUrl,
    String? portraitUrl,
    bool? isProtagonist,
    bool? hasSpeech,
    bool? preloadPortrait,
    String? nextSpeakerName,
    String? nextCharacterId,
    String? nextPortraitUrl,
    String? nextAvatarUrl,
    int? storySourceStartSegment,
    int? storySourceEndSegment,
    int? storyDisplaySegment,
    JsonMap? speakerInfo,
    List<int>? sourceItemIndices,
  }) {
    return NovelSentence(
      text: text ?? this.text,
      type: type ?? this.type,
      leadingNarration: leadingNarration ?? this.leadingNarration,
      trailingNarration: trailingNarration ?? this.trailingNarration,
      speakerName: speakerName ?? this.speakerName,
      characterId: characterId ?? this.characterId,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      portraitUrl: portraitUrl ?? this.portraitUrl,
      isProtagonist: isProtagonist ?? this.isProtagonist,
      hasSpeech: hasSpeech ?? this.hasSpeech,
      preloadPortrait: preloadPortrait ?? this.preloadPortrait,
      nextSpeakerName: nextSpeakerName ?? this.nextSpeakerName,
      nextCharacterId: nextCharacterId ?? this.nextCharacterId,
      nextPortraitUrl: nextPortraitUrl ?? this.nextPortraitUrl,
      nextAvatarUrl: nextAvatarUrl ?? this.nextAvatarUrl,
      storySourceStartSegment:
          storySourceStartSegment ?? this.storySourceStartSegment,
      storySourceEndSegment:
          storySourceEndSegment ?? this.storySourceEndSegment,
      storyDisplaySegment: storyDisplaySegment ?? this.storyDisplaySegment,
      speakerInfo: speakerInfo ?? this.speakerInfo,
      sourceItemIndices: sourceItemIndices ?? this.sourceItemIndices,
    );
  }
}

final _savedScript = RegExp(r'<script\b[^>]*>.*?(?:</script\s*>|$)|</script\s*>',
    caseSensitive: false, dotAll: true);

class NovelMessage {
  const NovelMessage({
    required this.id,
    required this.role,
    required this.content,
    this.characterName = '',
    this.timestamp = 0,
    this.status = 'success',
    this.customAttributes = const <String, dynamic>{},
    this.sentenceItems = const <NovelSentence>[],
  });

  final String id;
  final NovelMessageRole role;
  final String content;
  final String characterName;
  final int timestamp;
  final String status;
  final JsonMap customAttributes;
  final List<NovelSentence> sentenceItems;

  bool get isTemporary => id.startsWith('temp-');

  factory NovelMessage.fromJson(JsonMap json) {
    final rawRole = stringValue(json['role']).toLowerCase();
    final role = switch (rawRole) {
      'user' => NovelMessageRole.user,
      'system' => NovelMessageRole.system,
      _ => NovelMessageRole.assistant,
    };
    final custom = asJsonMap(json['custom_attributes']);
    final sentenceRaw = json['sentence_items'] ??
        json['sentenceItems'] ??
        custom['sentence_items'];
    final content = stringValue(json['content']);
    final clean = role == NovelMessageRole.assistant && _savedScript.hasMatch(content);
    final sentences = asJsonList(sentenceRaw).map(NovelSentence.fromJson);
    return NovelMessage(
      id: stringValue(json['id'] ?? json['message_id'], 'message-${DateTime.now().microsecondsSinceEpoch}'),
      role: role,
      content: clean ? content.replaceAll(_savedScript, '').trim() : content,
      characterName: stringValue(json['characterName'] ?? json['character_name']),
      timestamp: intValue(json['timestamp'], DateTime.now().millisecondsSinceEpoch),
      status: stringValue(json['status'], 'success'),
      customAttributes: custom,
      sentenceItems: clean
          ? sentences.map((s) => s.copyWith(text: s.text.replaceAll(_savedScript, '').trim()))
              .where((s) => s.readerText.isNotEmpty).toList()
          : sentences.toList(),
    );
  }

  NovelMessage copyWith({
    String? id,
    NovelMessageRole? role,
    String? content,
    String? characterName,
    int? timestamp,
    String? status,
    JsonMap? customAttributes,
    List<NovelSentence>? sentenceItems,
  }) {
    return NovelMessage(
      id: id ?? this.id,
      role: role ?? this.role,
      content: content ?? this.content,
      characterName: characterName ?? this.characterName,
      timestamp: timestamp ?? this.timestamp,
      status: status ?? this.status,
      customAttributes: customAttributes ?? this.customAttributes,
      sentenceItems: sentenceItems ?? this.sentenceItems,
    );
  }
}

class NovelChoice {
  const NovelChoice({
    required this.text,
    this.type = 'normal',
    this.intent = 'dialogue',
    this.role = 'alternative',
    this.dice = false,
    String iconPath = '',
    this.raw = const <String, dynamic>{},
  }) : _iconPath = iconPath;

  /// 剧情选项的默认图标资源路径。
  /// progress 与 dialogue/action/battle 使用完全相同的资源约定；
  /// 只需要把对应图片放到这些位置，并在 pubspec.yaml 中声明 assets。
  static const String dialogueIconPath =
      'assets/images/choices/dialogue.webp';
  static const String actionIconPath =
      'assets/images/choices/action.webp';  
  static const String battleIconPath =
      'assets/images/choices/battle.webp';
  static const String progressIconPath =
      'assets/images/choices/progress.webp';

  final String text;
  final String type;
  /// 玩法语义，与路由 type 分离。progress 表示继续玩家已经确定的当前目标。
  final String intent;
  /// primary 只是展示优先级，不改变 dialogue/action/battle 的执行路由。
  final String role;
  final bool dice;
  final String _iconPath;
  final JsonMap raw;

  String get normalizedType => type.trim().toLowerCase();
  String get normalizedIntent => intent.trim().toLowerCase();
  String get normalizedRole => role.trim().toLowerCase();

  bool get isProgress => normalizedIntent == 'progress';
  bool get isPrimary => normalizedRole == 'primary';

  bool get isDialogue =>
      normalizedType == 'dialogue' ||
      normalizedType == 'normal' ||
      normalizedType.isEmpty;

  bool get isAction => normalizedType == 'action' || dice;

  bool get isBattle => normalizedType == 'battle';

  /// 后端生成的不可伪造选项标识。正式战斗只回传这个 ID，
  /// 不让前端自行提交对手名称、等级或技能。
  String get optionId =>
      stringValue(raw['option_id'] ?? raw['optionId']).trim();

  int get sourceMessageId =>
      intValue(raw['source_message_id'] ?? raw['sourceMessageId']);

  JsonMap get battleTarget => asJsonMap(raw['target']);

  String get battleTargetName => stringValue(
        battleTarget['name'] ?? raw['target_name'] ?? raw['targetName'],
      ).trim();

  String get battleMode =>
      stringValue(raw['battle_mode'] ?? raw['battleMode'], 'hostile')
          .trim()
          .toLowerCase();

  /// 优先使用后端/调用方显式传入的 icon；没有时按选项类型走本地默认资源。
  /// 未识别的旧类型继续按 dialogue 图标兜底，避免旧存档出现空图标。
  String get iconPath {
    final explicit = _iconPath.trim();
    if (explicit.isNotEmpty) return explicit;

    // 路由危险性优先：正式 battle/action 仍显示原来的战斗/判定图标；
    // 只有无需检定的普通 progress 才显示独立推进图标。
    if (isBattle) return battleIconPath;
    if (isAction) return actionIconPath;
    if (isProgress) return progressIconPath;
    return dialogueIconPath;
  }

  factory NovelChoice.fromDynamic(dynamic value) {
    if (value is String) return NovelChoice(text: value);
    final json = asJsonMap(value);
    return NovelChoice(
      text: stringValue(json['text'] ?? json['label']),
      type: stringValue(json['type'], 'normal'),
      intent: stringValue(json['intent'], 'dialogue'),
      role: stringValue(json['role'], 'alternative'),
      dice: boolValue(json['dice'] ?? json['need_check']),
      iconPath: stringValue(
        json['icon_path'] ?? json['iconPath'] ?? json['icon'],
      ),
      raw: json,
    );
  }
}

class NovelTask {
  const NovelTask({
    this.display = '',
    this.completed = false,
    this.isNew = false,
  });

  final String display;
  final bool completed;
  final bool isNew;

  factory NovelTask.fromJson(JsonMap json) {
    return NovelTask(
      display: stringValue(json['display']),
      completed: boolValue(json['completed']),
      isNew: boolValue(json['new_task']),
    );
  }
}

class NovelScore {
  const NovelScore({
    this.total = 0,
    this.delta = 0,
    this.reason = '',
  });

  final int total;
  final int delta;
  final String reason;

  factory NovelScore.fromJson(JsonMap json) {
    return NovelScore(
      total: intValue(json['total_score'] ?? json['score_left']),
      delta: intValue(json['score_value']),
      reason: stringValue(json['score_reason']),
    );
  }
}

class NovelDiceRoll {
  const NovelDiceRoll({
    this.roll = 0,
    this.dc = 0,
    this.skill = '',
    this.grade = '',
    this.label = '成功',
    this.effect = 'success',
    this.narration = '',
  });

  final int roll;
  final int dc;
  final String skill;
  final String grade;
  final String label;
  final String effect;
  final String narration;

  factory NovelDiceRoll.fromJson(JsonMap json) {
    final label = stringValue(json['label'], '成功');
    final grade = stringValue(json['grade']).trim().toLowerCase();
    var effect = stringValue(json['effect']).trim().toLowerCase();

    // 后端 grade 才是判定结果的稳定协议；中文 label 只是展示文案。
    // 例如自然 20 后端会返回 grade=critical、label=“暴击！”，
    // 旧前端只猜 label 会把它误判成普通 success。
    if (effect.isEmpty) {
      effect = switch (grade) {
        'critical' => 'critical',
        'great' => 'critical',
        'critical_fail' => 'fumble',
        'fumble' => 'fumble',
        'fail' => 'fail',
        'partial' => 'partial',
        'success' => 'success',
        _ => '',
      };
    }
    if (effect.isEmpty) {
      if (label.contains('暴击') || label.contains('完美') || label.contains('大成功')) {
        effect = 'critical';
      } else if (label.contains('大失败')) {
        effect = 'fumble';
      } else if (label.contains('失败')) {
        effect = 'fail';
      } else if (label.contains('部分') || label.contains('基本成功')) {
        effect = 'partial';
      } else {
        effect = 'success';
      }
    }
    return NovelDiceRoll(
      roll: intValue(json['roll']),
      dc: intValue(json['dc']),
      skill: stringValue(json['skill']),
      grade: grade,
      label: label,
      effect: effect,
      narration: stringValue(json['narration']),
    );
  }
}

class NovelEnding {
  const NovelEnding({
    this.text = '',
    this.backgroundUrl = '',
    this.title = '故事终章',
    this.code = '结局',
    this.triggeredEvents = const <String>[],
    this.milestones = const <String>[],
    this.affection = 0,
    this.romance = 0,
  });

  final String text;
  final String backgroundUrl;
  final String title;
  final String code;
  final List<String> triggeredEvents;
  final List<String> milestones;
  final int affection;
  final int romance;

  NovelEnding copyWith({
    String? text,
    String? backgroundUrl,
    String? title,
    String? code,
    List<String>? triggeredEvents,
    List<String>? milestones,
    int? affection,
    int? romance,
  }) {
    return NovelEnding(
      text: text ?? this.text,
      backgroundUrl: backgroundUrl ?? this.backgroundUrl,
      title: title ?? this.title,
      code: code ?? this.code,
      triggeredEvents: triggeredEvents ?? this.triggeredEvents,
      milestones: milestones ?? this.milestones,
      affection: affection ?? this.affection,
      romance: romance ?? this.romance,
    );
  }
}

class FateRevertData {
  const FateRevertData({
    this.deathCount = 1,
    this.scoreDeduct = 0,
    this.totalScore,
    this.message = '',
    this.deathSceneContent = '',
  });

  final int deathCount;
  final int scoreDeduct;
  final int? totalScore;
  final String message;
  final String deathSceneContent;

  factory FateRevertData.fromJson(JsonMap json) {
    return FateRevertData(
      deathCount: intValue(json['death_count'], 1),
      scoreDeduct: intValue(json['score_deduct']),
      totalScore: json['total_score'] == null ? null : intValue(json['total_score']),
      message: stringValue(json['message']),
      deathSceneContent: stringValue(json['death_scene_content']),
    );
  }
}

class NovelInventoryItem {
  const NovelInventoryItem({
    required this.id,
    required this.name,
    this.description = '',
    this.itemType = '',
    this.quantity = 0,
    this.isEquipped = false,
    this.imageUrl = '',
    this.raw = const <String, dynamic>{},
  });

  final String id;
  final String name;
  final String description;
  final String itemType;
  final int quantity;
  final bool isEquipped;
  final String imageUrl;
  final JsonMap raw;

  bool get isConsumable => itemType.isNotEmpty;

  bool get isQuestItem => const {
    'quest', 'quest_item', 'key_item', 'mission', 'mission_item',
    'story', 'story_item', 'plot', 'plot_item',
  }.contains(itemType.trim().toLowerCase());

  bool get isStoreItem => const {
    'gift', 'blind_box', 'lucky_card', 'fate_card', 'revert_card',
    'skill_book', 'image_card', 'cat_eye_stone', 'enhance_stone',
  }.contains(itemType.trim().toLowerCase());

  bool get canPlaceInScene => canReference || (itemType == 'currency' && !isEquipped && quantity > 0);

  bool get canReference => isQuestItem && !isEquipped && quantity > 0;

  static const supplyLabels = <String, String>{
    'food': '食物', 'drink': '饮品', 'energy_food': '功能食品',
    'medical': '医疗用品', 'tool': '工具', 'material': '材料',
  };

  String get supplyKind {
    final kind = stringValue(raw['world_kind'] ?? raw['item_type'] ?? raw['type']);
    return switch (kind) {
      'water' => 'drink',
      'materials' => 'material',
      _ => kind,
    };
  }

  String get selfUseLabel {
    if (supplyKind == 'medical' && !isEquipped && quantity > 0 &&
        (canReference || raw['type'] == 'consumable')) return '用药';
    if (!canReference) return '';
    if (supplyKind == 'drink' || raw['consume_kind'] == 'drink') return '饮用';
    if (const {'food', 'energy_food'}.contains(supplyKind) || raw['consume_kind'] == 'eat') return '食用';
    return '';
  }

  String get supplyLabel => supplyLabels[supplyKind] ?? '';

  String get supplyEffectText {
    if (supplyKind == 'medical') return '探索时恢复20至38点体力，品质越高恢复越多';
    final effects = asJsonMap(raw['survival_effects']);
    const labels = {'satiety': '饱食', 'hydration': '水分', 'stamina': '体力'};
    return [
      for (final stat in labels.entries)
        if (intValue(effects[stat.key]) > 0)
          '${stat.value} +${intValue(effects[stat.key])}',
    ].join(' · ');
  }

  String get potionEffect {
    final effect = stringValue(raw['effect_type'] ?? asJsonMap(raw['item_spec'])['effect_type']);
    if (itemType == 'health_potion') return 'hp';
    if (itemType == 'energy_potion') return 'sp';
    return itemType == 'consumable' && (effect == 'hp' || effect == 'sp') ? effect : '';
  }

  int get potionLevel => intValue(raw['quality'], 1).clamp(1, 10).toInt();

  String get groundLabel => quantity > 1 ? '$inventoryDisplayName ×$quantity' : inventoryDisplayName;

  String get inventoryDisplayName => supplyKind == 'medical' || potionEffect.isEmpty
      ? name
      : '${potionEffect == 'hp' ? '恢复药水' : '精力药水'} Lv.$potionLevel';

  String get potionAsset => supplyKind == 'medical' ? '' : switch (potionEffect) {
    'hp' => 'assets/images/health_potion.png',
    'sp' => 'assets/images/energy_potion.png',
    _ => '',
  };


  JsonMap get generatedModelSpec => asJsonMap(raw['visual_model_spec']);
  bool get hasGeneratedModel => isQuestItem && potionEffect.isEmpty && generatedModelSpec['version'] == 'item-mesh-v1' &&
      generatedModelSpec['parts'] is List;

  /// Stable visual identity; inventory IDs and quantities remain unchanged.
  String get proceduralModelKey {
    final explicit = stringValue(raw['visual_model']);
    if (const {'broken_bamboo_tube', 'broken_bamboo_slip'}.contains(explicit)) {
      return explicit;
    }
    if (const {'残破竹筒', '破损竹筒', '破旧竹筒'}.contains(name.trim())) {
      return 'broken_bamboo_tube';
    }
    if (name.trim() == '残破竹简签') return 'broken_bamboo_slip';
    return '';
  }

  /// One source for inventory, drag feedback and depth-sorted ground items.
  String get visualAsset {
    if (potionAsset.isNotEmpty) return potionAsset;
    if (hasGeneratedModel) return 'item-model:${jsonEncode(generatedModelSpec)}';
    if (proceduralModelKey.isNotEmpty) {
      return 'assets/images/item_models/$proceduralModelKey.png';
    }
    for (final value in [raw['image_asset'], raw['imageAsset'], raw['icon'], imageUrl]) {
      final source = stringValue(value).trim();
      if (source.startsWith('assets/') || source.startsWith('https://') || source.startsWith('http://')) return source;
    }
    return '';
  }

  factory NovelInventoryItem.fromJson(JsonMap json) {
    var kind = stringValue(json['item_type'] ?? json['type']).trim().toLowerCase();
    if (const {'misc','material','materials','resource','tool','food','drink','energy_food','water','ingredient','clue','item'}.contains(kind)) {
      kind = 'quest';
    }
    return NovelInventoryItem(
      id: stringValue(json['id'] ?? json['item_id'] ?? json['item_type']),
      name: stringValue(json['name'], '未知道具'),
      description: stringValue(json['desc'] ?? json['description']),
      itemType: kind,
      quantity: intValue(json['quantity'], 1),
      isEquipped: boolValue(json['equipped'] ?? json['is_equipped']),
      imageUrl: stringValue(json['image_url'] ?? json['icon_url']),
      raw: json,
    );
  }
}

/// Backpack presentation only. Original inventory IDs and quantities remain
/// authoritative for battle consumption and settlement.
List<NovelInventoryItem> novelInventoryDisplayItems(
  Iterable<NovelInventoryItem> items,
) {
  final result = <NovelInventoryItem>[];
  final potionGroups = <String, int>{};
  for (final item in items) {
    if (item.quantity <= 0) continue;
    if (item.supplyKind == 'medical' || item.potionEffect.isEmpty || item.isEquipped) {
      result.add(item);
      continue;
    }
    final key = '${item.potionEffect}:${item.potionLevel}:${item.raw['recycle_price']}';
    final index = potionGroups[key];
    if (index == null) {
      potionGroups[key] = result.length;
      result.add(item);
      continue;
    }
    final first = result[index];
    final quantity = first.quantity + item.quantity;
    result[index] = NovelInventoryItem(
      id: first.id,
      name: first.name,
      description: first.description,
      itemType: first.itemType,
      quantity: quantity,
      isEquipped: first.isEquipped,
      imageUrl: first.imageUrl,
      raw: {...first.raw, 'quantity': quantity},
    );
  }
  return result;
}

class NovelInventoryData {
  const NovelInventoryData({
    this.currencyName = '',
    this.storyItems = const <NovelInventoryItem>[],
    this.consumables = const <NovelInventoryItem>[],
    this.protagonistState = const <String, dynamic>{},
    this.survivalState = const <String, dynamic>{},
  });

  final String currencyName;
  String get currencyLabel {
    final wallets = storyItems.where((i) => i.itemType == 'currency');
    final name = currencyName.isNotEmpty ? currencyName : (wallets.isEmpty ? '' : wallets.first.name);
    if(name.isEmpty) return '';
    final amount = wallets.where((i)=>i.name==name).fold<int>(0,(total,i)=>total+i.quantity);
    return '$name：$amount';
  }
  final List<NovelInventoryItem> storyItems;
  final List<NovelInventoryItem> consumables;

  /// 与背包一起返回的主角权威状态。
  /// 这样重新打开游戏后，不依赖上一轮 WS 也能恢复技能/境界/伤势。
  final JsonMap protagonistState;
  final JsonMap survivalState;

  factory NovelInventoryData.fromJson(JsonMap json) {
    final storyJson = <JsonMap>[
      ...asJsonList(json['inventory'] ?? json['items']),
      ...asJsonList(json['currencies']),
    ];
    return NovelInventoryData(
      currencyName: stringValue(asJsonMap(json['economy'])['currency_name']),
      survivalState: asJsonMap(json['survival']),
      storyItems: storyJson.map(NovelInventoryItem.fromJson).toList(),
      consumables: asJsonList(json['consumables'])
          .map(NovelInventoryItem.fromJson)
          .toList(),
      protagonistState: asJsonMap(
        json['protagonist'] ?? json['protagonist_state'],
      ),
    );
  }
}

class NovelShopItem {
  const NovelShopItem({
    required this.itemType,
    required this.name,
    this.description = '',
    this.price = 0,
    this.quantity = 0,
    this.imageUrl = '',
  });

  final String itemType;
  final String name;
  final String description;
  final int price;
  final int quantity;
  final String imageUrl;

  factory NovelShopItem.fromJson(JsonMap json) {
    return NovelShopItem(
      itemType: stringValue(json['item_type']),
      name: stringValue(json['name']),
      description: stringValue(json['desc'] ?? json['description']),
      price: intValue(json['price']),
      quantity: intValue(json['quantity']),
      imageUrl: stringValue(json['image_url'] ?? json['icon_url']),
    );
  }

  NovelShopItem copyWith({int? quantity}) {
    return NovelShopItem(
      itemType: itemType,
      name: name,
      description: description,
      price: price,
      quantity: quantity ?? this.quantity,
      imageUrl: imageUrl,
    );
  }
}

class NovelModelOption {
  const NovelModelOption({
    required this.id,
    required this.name,
    this.raw = const <String, dynamic>{},
  });

  final String id;
  final String name;
  final JsonMap raw;

  factory NovelModelOption.fromJson(JsonMap json) {
    final id = stringValue(
      json['id'] ?? json['model_id'] ?? json['value'] ?? json['name'],
    );
    return NovelModelOption(
      id: id,
      name: stringValue(json['name'] ?? json['label'], id),
      raw: json,
    );
  }
}

class NovelModelConfig {
  const NovelModelConfig({
    this.models = const <NovelModelOption>[],
    this.currentNovelModel = '',
  });

  final List<NovelModelOption> models;
  final String currentNovelModel;

  factory NovelModelConfig.fromJson(JsonMap json) {
    final models = asJsonList(json['models'])
        .map(NovelModelOption.fromJson)
        .where((item) => item.id.isNotEmpty)
        .toList();
    final preferences = asJsonMap(json['scene_preferences']);
    return NovelModelConfig(
      models: models,
      currentNovelModel: stringValue(preferences['novel']),
    );
  }
}

class NovelHistoryResult {
  const NovelHistoryResult({
    this.messages = const <NovelMessage>[],
    this.currentScore = 0,
    this.currentTurn = 0,
    this.currentTask,
    this.bgmIntensity = 'low',
    this.sceneMode = 'normal',
    this.endingCg = '',
  });

  final List<NovelMessage> messages;
  final int currentScore;
  final int currentTurn;
  final NovelTask? currentTask;
  final String bgmIntensity;
  final String sceneMode;
  final String endingCg;
}

class NovelSendRequest {
  const NovelSendRequest({
    required this.prompt,
    required this.sessionId,
    required this.scenarioId,
    this.msgType = 'text',
    this.imageUrl = '',
    this.characterInstanceId = '',
    this.userCharacterId = '',
    this.isCommand = false,
    this.worldEventId = '',
    this.isAction = false,
    this.useLuckyCard = false,
    this.activeLoreEntries = const <String>[],
    this.ragQuery = '',
    this.clientHistory = const <NovelMessage>[],
    this.sceneType = '',
    this.voiceTempKey = '',
    this.source = 'web',
    this.sceneSpatialSnapshot,
    this.storyIllustrations = false,
  });

  final String prompt;
  final String sessionId;
  final String scenarioId;
  final String msgType;
  final String imageUrl;
  final String characterInstanceId;
  final String userCharacterId;
  final bool isCommand;
  final String worldEventId;
  final bool isAction;
  final bool useLuckyCard;

  /// 与 Vue clientAiEngine.scanLorebook() 保持一致：
  /// 发送“命中的世界书 content 字符串”，而不是整条 entry 对象。
  final List<String> activeLoreEntries;
  final String ragQuery;
  final List<NovelMessage> clientHistory;
  final String sceneType;
  final String voiceTempKey;
  final String source;
  final JsonMap? sceneSpatialSnapshot;
  final bool storyIllustrations;

  JsonMap toJson() {
    return <String, dynamic>{
      // 严格按照 Vue src/api/chat.js 的 payload 字段。
      'message': prompt.trim(),
      if (sceneSpatialSnapshot != null) 'scene_spatial_snapshot': sceneSpatialSnapshot,
      'story_illustrations': storyIllustrations,
      'session_id': sessionId,
      'scenario_id': scenarioId,
      'msg_type': msgType,
      'image': imageUrl.isEmpty ? null : imageUrl,
      'active_lorebook_entries': activeLoreEntries,
      'rag_query': ragQuery.trim().isNotEmpty && ragQuery.trim() != prompt.trim()
          ? ragQuery.trim()
          : null,
      'client_history': clientHistory.map((message) => <String, dynamic>{
            'role': message.role == NovelMessageRole.user
                ? 'user'
                : message.role == NovelMessageRole.system
                    ? 'system'
                    : 'assistant',
            'content': message.content,
            'msg_type': 'text',
            'image': null,
          }).toList(),
      'is_command': isCommand,
      if (worldEventId.isNotEmpty) 'world_event_id':worldEventId,
      'source': source,
      'is_action': isAction,
      'use_lucky_card': useLuckyCard,
      if (sceneType.isNotEmpty) 'scene_type': sceneType,
      if (characterInstanceId.isNotEmpty)
        'character_instance_id': characterInstanceId,
      if (userCharacterId.isNotEmpty) 'user_character_id': userCharacterId,
      if (voiceTempKey.isNotEmpty) 'voice_temp_key': voiceTempKey,
    };
  }
}

enum NovelStreamEventType {
  text,
  speakerSentence,
  messageSaved,
  suggestions,
  playerHint,
  score,
  error,
  ignored,
}

class NovelStreamEvent {
  const NovelStreamEvent({
    required this.type,
    this.text = '',
    this.messageId = '',
    this.content = '',
    this.sentenceItems = const <NovelSentence>[],
    this.suggestions = const <NovelChoice>[],
    this.playerHint = '',
    this.score,
    this.errorMessage = '',
    this.statusCode,
    this.raw = const <String, dynamic>{},
  });

  final NovelStreamEventType type;
  final String text;
  final String messageId;
  final String content;
  final List<NovelSentence> sentenceItems;
  final List<NovelChoice> suggestions;
  final String playerHint;
  final NovelScore? score;
  final String errorMessage;
  final int? statusCode;
  final JsonMap raw;

  /// 统一后的后端错误码。前端业务只认这个 code，不匹配厂商拒绝文案。
  String get code => stringValue(raw['code']).trim().toUpperCase();

  bool get retryable => boolValue(raw['retryable']);

  /// error 事件缺省按“未知”处理；MODEL_REFUSAL/CONTENT_BLOCKED 后端会明确传 false。
  bool get storyStateChanged => boolValue(raw['story_state_changed'], true);
}

class NovelSocketEvent {
  const NovelSocketEvent({required this.type, required this.data});

  final String type;
  final JsonMap data;
}

class NovelGiftResult {
  const NovelGiftResult({
    this.characterName = '',
    this.delta = 0,
  });

  final String characterName;
  final int delta;
}

class NovelBlindBoxReward {
  const NovelBlindBoxReward({
    this.type = '',
    this.name = '',
    this.itemType = '',
    this.score = 0,
    this.newScore,
    this.jackpot = false,
  });

  final String type;
  final String name;
  final String itemType;
  final int score;
  final int? newScore;
  final bool jackpot;
}
