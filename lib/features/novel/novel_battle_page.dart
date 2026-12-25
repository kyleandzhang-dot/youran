import 'dart:async';
import 'novel_portrait_pose.dart';
import 'dart:math' as math;
import 'dart:ui'; // PointerDeviceKind / 绘制支持

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:youran_ai/vfx/procedural_skill_vfx.dart';

import 'novel_socket_service.dart';

part 'battle_hud.dart';
part 'battle_skill_glyph.dart';

/// 战斗页返回给剧情层的最小结果。
enum YoranBattleOutcome {
  victory,
  defeat,
  escaped,
}

/// 一名静态敌人的展示与基础生命数据。
/// 同一场战斗最多使用前 5 名敌人，并按列表顺序依次登场。
class YoranBattleEnemy {
  const YoranBattleEnemy({
    required this.name,
    this.portrait = '',
    this.maxHp = 100,
    this.currentHp,
    this.currentEnergy,
    this.condition = '',
    this.realm = '',
    this.difficultyLabel = '',
    this.openingEstimate = '',
    this.basicAttackPowerPercent = 65,
    this.hitBonus = 4,
    this.playerDamageMultiplier = 1,
    this.opponentDamageMultiplier = 1,
    this.playerHitBonusShift = 0,
    this.opponentHitBonusShift = 0,
    this.allowInstantDefeat = false,
    this.skills = const <YoranBattleSkill>[],
  });

  final String name;
  final String portrait;
  final int maxHp;
  final int? currentHp;
  final int? currentEnergy;
  final String condition;
  final String realm;
  final String difficultyLabel;
  final String openingEstimate;
  final int basicAttackPowerPercent;
  final int hitBonus;
  final double playerDamageMultiplier;
  final double opponentDamageMultiplier;
  final int playerHitBonusShift;
  final int opponentHitBonusShift;
  final bool allowInstantDefeat;
  final List<YoranBattleSkill> skills;
}

/// 后端技能库在战斗页中的运行时视图。
///
/// 新协议只执行百分比技能：伤害使用 power_percent，治疗/回能使用最大值百分比。
/// 旧 damage.min/max、amount、extra_damage 不再读取或换算。
class YoranBattleSkill {
  const YoranBattleSkill({
    this.id = '',
    required this.name,
    required this.detail,
    this.archetype = 'direct',
    this.quality = 0,
    this.powerPercent = 0,
    this.hitBonus = 4,
    this.energyCost = 0,
    this.energyMaxQiPercent = 0,
    this.cooldown = 0,
    this.burnTurns = 0,
    this.burnPowerPercent = 0,
    this.dotStatusKind = 'generic',
    this.healMaxHpPercent = 0,
    this.lifestealPercent = 0,
    this.healthCost = 0,
    this.stunTurns = 0,
    this.guardReductionPercent = 0,
    this.enemyHitDifficultyBonus = 0,
    this.exposeDefenseReductionPercent = 0,
    this.exposeTurns = 0,
    this.nextAttackHitBonus = 0,
    this.nextAttackExtraPowerPercent = 0,
    this.exposes = false,
    this.guarding = false,
    this.dodging = false,
    this.resting = false,
    this.piercesGuard = false,
    this.targetSelf = false,
    this.canSelfKill = false,
    this.counterPowerPercent = 0,
    this.vfxSpec = const <String, dynamic>{},
  });

  final String id;
  final String name;
  final String detail;
  final String archetype;
  final int quality;
  /// 100 = 100% 标准基础威力。实际点数只在本场战斗结算时计算。
  final int powerPercent;
  final int hitBonus;
  final int energyCost;
  final int energyMaxQiPercent;
  final int cooldown;
  final int burnTurns;
  final int burnPowerPercent;
  final String dotStatusKind;
  final int healMaxHpPercent;
  final int lifestealPercent;
  final int healthCost;
  final int stunTurns;
  final int guardReductionPercent;
  final int enemyHitDifficultyBonus;
  final int exposeDefenseReductionPercent;
  final int exposeTurns;
  final int nextAttackHitBonus;
  final int nextAttackExtraPowerPercent;
  final bool exposes;
  final bool guarding;
  final bool dodging;
  final bool resting;
  final bool piercesGuard;
  final bool targetSelf;
  final bool canSelfKill;
  final int counterPowerPercent;
  /// 后端在技能首次学会/命名时生成并持久化的受限 VFX DSL。
  /// 战斗中只解释执行，不再调用 LLM。
  final Map<String, dynamic> vfxSpec;

  bool get isSelfAction => targetSelf || guarding || dodging || resting;
  static final _drawings = Expando<SkillDrawing>();
  SkillDrawing? get drawing {
    return _drawings[this] ??= SkillDrawing.forSkill(name, vfxSpec, self: isSelfAction);
  }
  bool get hasVfx => drawing != null;

  String get iconType {
    final type = archetype.trim().toLowerCase();
    if (const <String>{
      'direct', 'dot', 'guard', 'evade', 'heal', 'energy',
      'lifesteal', 'expose', 'counter', 'stun',
    }.contains(type)) return type;
    if (burnTurns > 0) return 'dot';
    if (guarding) return 'guard';
    if (dodging) return 'evade';
    if (lifestealPercent > 0) return 'lifesteal';
    if (exposes) return 'expose';
    if (counterPowerPercent > 0) return 'counter';
    if (stunTurns > 0) return 'stun';
    if (healMaxHpPercent > 0 && powerPercent <= 0) return 'heal';
    if ((energyMaxQiPercent > 0 || resting) && powerPercent <= 0) return 'energy';
    return 'direct';
  }

  static int _asInt(dynamic value, [int fallback = 0]) {
    if (value is num) return value.round();
    return int.tryParse('$value') ?? fallback;
  }

  static bool _asBool(dynamic value) {
    if (value is bool) return value;
    final text = '$value'.trim().toLowerCase();
    return text == 'true' || text == '1' || text == 'yes';
  }

  static Map<String, dynamic> _stringMap(dynamic value) {
    if (value is! Map) return const <String, dynamic>{};
    return value.map((key, item) => MapEntry(key.toString(), item));
  }

  static YoranBattleSkill? fromState(dynamic raw) {
    if (raw is! Map) return null;
    final skill = _stringMap(raw);
    final name = '${skill['name'] ?? ''}'.trim();
    if (name.isEmpty) return null;

    final spec = _stringMap(skill['battle_spec']);
    if (spec.isEmpty) return null;
    final powerSystem = '${spec['power_system'] ?? ''}'.trim().toLowerCase();
    final schemaVersion = _asInt(spec['schema_version'] ?? spec['version']);
    if (powerSystem != 'percent_v1' && schemaVersion < 4) return null;

    var burnTurns = 0;
    var burnPowerPercent = 0;
    var dotStatusKind = 'generic';
    var healMaxHpPercent = 0;
    var energyMaxQiPercent = 0;
    var lifestealPercent = 0;
    var stunTurns = 0;
    var guardReductionPercent = 0;
    var enemyHitDifficultyBonus = 0;
    var exposeDefenseReductionPercent = 0;
    var exposeTurns = 0;
    var nextAttackHitBonus = 0;
    var nextAttackExtraPowerPercent = 0;
    var guarding = false;
    var dodging = false;
    var exposes = false;
    var counterPowerPercent = 0;

    final effects = spec['effects'];
    if (effects is List) {
      for (final rawEffect in effects.take(2)) {
        final effect = _stringMap(rawEffect);
        switch ('${effect['type'] ?? ''}'.trim().toLowerCase()) {
          case 'damage_over_time':
            burnTurns = _asInt(effect['duration']).clamp(0, 3).toInt();
            burnPowerPercent =
                _asInt(effect['power_percent']).clamp(0, 120).toInt();
            dotStatusKind = _battleNormalizeDotKind(
              '${effect['status_kind'] ?? ''}',
              fallbackText: '$name ${skill['description'] ?? ''}',
            );
            break;
          case 'evade':
            dodging = true;
            enemyHitDifficultyBonus =
                _asInt(effect['enemy_hit_difficulty_bonus'], 5)
                    .clamp(1, 8)
                    .toInt();
            break;
          case 'guard':
            guarding = true;
            guardReductionPercent =
                _asInt(effect['reduction_percent'], 50).clamp(10, 75).toInt();
            break;
          case 'heal':
            healMaxHpPercent =
                _asInt(effect['max_hp_percent']).clamp(0, 60).toInt();
            break;
          case 'energy_restore':
            energyMaxQiPercent =
                _asInt(effect['max_energy_percent']).clamp(0, 60).toInt();
            break;
          case 'lifesteal':
            lifestealPercent = _asInt(effect['percent']).clamp(0, 100).toInt();
            break;
          case 'stun':
            stunTurns = _asInt(effect['duration'], 1).clamp(0, 1).toInt();
            break;
          case 'next_attack_bonus':
            nextAttackHitBonus =
                _asInt(effect['hit_bonus'], 1).clamp(0, 4).toInt();
            nextAttackExtraPowerPercent =
                _asInt(effect['extra_power_percent']).clamp(0, 140).toInt();
            break;
          case 'expose':
            exposes = true;
            exposeTurns = _asInt(effect['duration'], 1).clamp(1, 2).toInt();
            exposeDefenseReductionPercent =
                _asInt(effect['reduction_percent'], 18).clamp(5, 40).toInt();
            break;
          case 'counter':
            counterPowerPercent =
                _asInt(effect['power_percent']).clamp(0, 420).toInt();
            break;
        }
      }
    }

    final powerPercent = _asInt(spec['power_percent']).clamp(0, 500).toInt();
    final energyCost = _asInt(spec['energy_cost']).clamp(0, 40).toInt();
    final cooldown = _asInt(spec['cooldown']).clamp(0, 3).toInt();
    final quality = _asInt(spec['quality'], 3).clamp(1, 10).toInt();
    final designNote = '${spec['design_note'] ?? skill['description'] ?? ''}'.trim();
    final effectLabels = <String>[
      if (powerPercent > 0) '威力 $powerPercent%',
      if (burnPowerPercent > 0 && burnTurns > 0)
        '${_battleDotName(dotStatusKind)}$burnTurns回合 · 每回合威力$burnPowerPercent%',
      if (healMaxHpPercent > 0) '恢复最大生命$healMaxHpPercent%',
      if (energyMaxQiPercent > 0) '恢复最大精力$energyMaxQiPercent%',
      if (lifestealPercent > 0) '吸血$lifestealPercent%',
      if (guardReductionPercent > 0) '减伤$guardReductionPercent%',
      if (enemyHitDifficultyBonus > 0) '敌方命中难度+$enemyHitDifficultyBonus',
      if (stunTurns > 0) '压制1回合',
      if (exposes && exposeDefenseReductionPercent > 0)
        '破绽$exposeTurns回合 · 防御-$exposeDefenseReductionPercent%',
      if (nextAttackHitBonus > 0 || nextAttackExtraPowerPercent > 0)
        '下一击命中+$nextAttackHitBonus · 额外威力$nextAttackExtraPowerPercent%',
      if (counterPowerPercent > 0) '受击反击 · 威力$counterPowerPercent%',
    ];
    final gameplayDetail = effectLabels.join(' · ');

    if (powerPercent <= 0 &&
        burnPowerPercent <= 0 &&
        healMaxHpPercent <= 0 &&
        energyMaxQiPercent <= 0 &&
        lifestealPercent <= 0 &&
        guardReductionPercent <= 0 &&
        enemyHitDifficultyBonus <= 0 &&
        stunTurns <= 0 &&
        exposeDefenseReductionPercent <= 0 &&
        nextAttackHitBonus <= 0 &&
        nextAttackExtraPowerPercent <= 0 &&
        counterPowerPercent <= 0) {
      return null;
    }

    return YoranBattleSkill(
      id: '${skill['id'] ?? ''}'.trim(),
      name: name,
      detail: gameplayDetail.isNotEmpty
          ? gameplayDetail
          : (designNote.isEmpty ? '暂无技能描述' : designNote),
      archetype: '${spec['archetype'] ?? skill['category'] ?? 'direct'}'
          .trim()
          .toLowerCase(),
      quality: quality,
      powerPercent: powerPercent,
      hitBonus: _asInt(spec['hit_bonus'], 4).clamp(0, 10).toInt(),
      energyCost: energyCost,
      energyMaxQiPercent: energyMaxQiPercent,
      cooldown: cooldown,
      burnTurns: burnTurns,
      burnPowerPercent: burnPowerPercent,
      dotStatusKind: dotStatusKind,
      healMaxHpPercent: healMaxHpPercent,
      lifestealPercent: lifestealPercent,
      healthCost: _asInt(spec['health_cost']).clamp(0, 100).toInt(),
      stunTurns: stunTurns,
      guardReductionPercent: guardReductionPercent,
      enemyHitDifficultyBonus: enemyHitDifficultyBonus,
      exposeDefenseReductionPercent: exposeDefenseReductionPercent,
      exposeTurns: exposeTurns,
      nextAttackHitBonus: nextAttackHitBonus,
      nextAttackExtraPowerPercent: nextAttackExtraPowerPercent,
      exposes: exposes,
      guarding: guarding,
      dodging: dodging,
      piercesGuard: '${spec['archetype'] ?? ''}'.trim().toLowerCase() == 'control',
      targetSelf: '${spec['target'] ?? ''}'.trim().toLowerCase() == 'self',
      canSelfKill: _asBool(spec['can_self_kill']),
      counterPowerPercent: counterPowerPercent,
      vfxSpec: Map<String, dynamic>.unmodifiable(_stringMap(skill['vfx_spec'])),
    );
  }
}

String _battleNormalizeDotKind(String raw, {String fallbackText = ''}) {
  final value = raw.trim().toLowerCase();
  if (value == 'generic' || value == 'burn' || value == 'bleed' || value == 'poison') return value;
  final text = fallbackText.trim().toLowerCase();
  if (<String>[
    '中毒', '毒', '蛊', '瘴', '毒雾', '毒液', '腐毒',
    'poison', 'venom', 'toxin',
  ].any((word) => text.contains(word))) {
    return 'poison';
  }
  if (<String>[
    '流血', '出血', '割裂', '撕裂', '裂伤', '血刃', '血痕',
    'bleed', 'bleeding', 'hemorrhage',
  ].any((word) => text.contains(word))) {
    return 'bleed';
  }
  if (<String>[
    '灼烧', '燃烧', '火', '炎', '焰', '灼', '烧', '烬',
    'fire', 'flame', 'burn', 'scorch',
  ].any((word) => text.contains(word))) {
    return 'burn';
  }
  return 'generic';
}

String _battleDotName(String kind) => switch (_battleNormalizeDotKind(kind)) {
      'bleed' => '流血',
      'poison' => '中毒',
      'burn' => '灼烧',
      _ => '持续伤害',
    };

Color _battleDotColor(String kind) => switch (_battleNormalizeDotKind(kind)) {
      'bleed' => const Color(0xFFD85A5A),
      'poison' => const Color(0xFF8FCB6B),
      'burn' => const Color(0xFFFF7A45),
      _ => const Color(0xFFB8BEC8),
    };

// 状态图标预留 WebP 路径。图片未放入 assets 时会自动回退到 Material 线性图标。
// 建议在 pubspec.yaml 中声明 assets/images/battle/status/ 目录。
const String _catEyeStoneAssetPath = 'assets/images/cat_eye_stone.webp';

String _battleStatusAssetPath(String kind) => switch (kind) {
      'stun' => 'assets/images/battle/status/stun.webp',
      'burn' => 'assets/images/battle/status/burn.webp',
      'bleed' => 'assets/images/battle/status/bleed.webp',
      'poison' => 'assets/images/battle/status/poison.webp',
      'expose' => 'assets/images/battle/status/expose.webp',
      _ => 'assets/images/battle/status/dot.webp',
    };

IconData _battleStatusFallbackIcon(String kind) => switch (kind) {
      'stun' => Icons.flash_on,
      'burn' => Icons.whatshot,
      'bleed' => Icons.opacity,
      'poison' => Icons.science,
      'expose' => Icons.gps_fixed,
      _ => Icons.blur_on,
    };

Color _battleStatusColor(String kind) => switch (kind) {
      'stun' => const Color(0xFFF2C94C),
      'expose' => const Color(0xFF67C7E8),
      _ => _battleDotColor(kind),
    };

int _battleDotOrder(String kind) => switch (_battleNormalizeDotKind(kind)) {
      'burn' => 0,
      'bleed' => 1,
      'poison' => 2,
      _ => 3,
    };

class _BattleDotRuntime {
  _BattleDotRuntime({required this.damage, required this.turns});

  int damage;
  int turns;
}

void _mergeBattleDot(
  Map<String, _BattleDotRuntime> dots, {
  required String kind,
  required int damage,
  required int turns,
}) {
  if (damage <= 0 || turns <= 0) return;
  final normalized = _battleNormalizeDotKind(kind);
  final current = dots[normalized];
  if (current == null) {
    dots[normalized] = _BattleDotRuntime(damage: damage, turns: turns);
    return;
  }
  // 同类 DOT 不无限叠层：保留较高单跳伤害，并刷新到较长剩余回合。
  current.damage = math.max(current.damage, damage);
  current.turns = math.max(current.turns, turns);
}

String _battleSkillTypeName(String type) => switch (type) {
      'direct' => '直击',
      'dot' => '持续伤害',
      'guard' => '守护',
      'evade' => '闪避',
      'heal' => '治疗',
      'energy' => '精力恢复',
      'lifesteal' => '吸血',
      'expose' => '破绽',
      'counter' => '反击',
      'stun' => '压制',
      _ => '直击',
    };

Color _battleSkillQualityColor(int quality) =>
    switch (quality.clamp(1, 10)) {
      10 => const Color(0xFFFF5C7C),
      9 => const Color(0xFFFFCA62),
      8 => const Color(0xFFFF9D5C),
      7 => const Color(0xFFD979FF),
      6 => const Color(0xFFA88BFF),
      5 => const Color(0xFF5BD9F5),
      4 => const Color(0xFF64AEFF),
      3 => const Color(0xFF62D6B3),
      2 => const Color(0xFF91A9C7),
      _ => const Color(0xFFB9C5D6),
    };

class _BattleSkillTypeIcon extends StatelessWidget {
  const _BattleSkillTypeIcon({
    required this.skill,
    required this.size,
    required this.color,
  });

  final YoranBattleSkill skill;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final type = skill.iconType;
    final typeName = _battleSkillTypeName(type);
    return Tooltip(
      message: typeName,
      child: Semantics(
        label: typeName,
        image: true,
        child: CustomPaint(
          size: Size.square(size),
          painter: _SkillGlyph(type, skill.name, color),
        ),
      ),
    );
  }
}

class YoranBattleCompanion {
  const YoranBattleCompanion({
    required this.id,
    required this.name,
    required this.avatar,
    required this.portrait,
    required this.skills,
    this.star = 0,
  });

  final String id;
  final String name;
  final String avatar;
  final String portrait;
  final List<YoranBattleSkill> skills;
  final int star;

  // Star is supplied by the backend companion payload. Keep the actual rule in one
  // deterministic place so battle preview and execution always agree.
  double get skillEffectMultiplier => 1.0 + star.clamp(0, 10) * .05;
  int get skillEffectPercent => (skillEffectMultiplier * 100).round();

  static YoranBattleCompanion? fromState(dynamic raw) {
    final data = YoranBattleSkill._stringMap(raw);
    final characterAsset = YoranBattleSkill._stringMap(
      data['character_asset'] ?? data['characterAsset'],
    );

    String firstNonEmpty(Iterable<dynamic> values) {
      for (final value in values) {
        final text = '${value ?? ''}'.trim();
        if (text.isNotEmpty) return text;
      }
      return '';
    }

    final id = '${data['character_instance_id'] ?? data['id'] ?? ''}'.trim();
    final name = '${data['name'] ?? ''}'.trim();
    if (id.isEmpty || name.isEmpty) return null;
    final skills = <YoranBattleSkill>[];
    final rawSkills = data['skills'];
    if (rawSkills is List) {
      for (final item in rawSkills.take(4)) {
        final skill = YoranBattleSkill.fromState(item);
        if (skill != null && skill.id.isNotEmpty) skills.add(skill);
      }
    }

    final avatar = firstNonEmpty(<dynamic>[
      data['avatar_url'],
      data['avatarUrl'],
      data['avatar'],
      characterAsset['avatar_url'],
      characterAsset['avatarUrl'],
      characterAsset['avatar'],
    ]);
    final portrait = firstNonEmpty(<dynamic>[
      data['portrait_url'],
      data['portraitUrl'],
      data['portrait'],
      characterAsset['portrait_url'],
      characterAsset['portraitUrl'],
      characterAsset['portrait'],
    ]);

    return YoranBattleCompanion(
      id: id,
      name: name,
      avatar: avatar,
      portrait: portrait,
      skills: skills,
      star: YoranBattleSkill._asInt(data['star']).clamp(0, 10).toInt(),
    );
  }
}

int _battleImageCacheWidth(
  BuildContext context,
  double logicalWidth,
  int maxCacheWidth,
) {
  final pixelRatio = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 3.0);
  return (logicalWidth * pixelRatio)
      .round()
      .clamp(1, maxCacheWidth)
      .toInt();
}

ImageProvider<Object>? _battleImageProviderForPrecache(
  String source,
  int cacheWidth,
) {
  final path = source.trim();
  if (path.isEmpty) return null;
  final ImageProvider<Object> baseProvider =
      path.startsWith('http://') || path.startsWith('https://')
          ? NetworkImage(path)
          : AssetImage(path);
  return ResizeImage.resizeIfNeeded(cacheWidth, null, baseProvider);
}

Future<void> _precacheBattleImage(
  BuildContext context,
  String source,
  int cacheWidth,
) async {
  final provider = _battleImageProviderForPrecache(source, cacheWidth);
  if (provider == null) return;
  try {
    await precacheImage(provider, context);
  } catch (_) {
    // 图片预热失败不能阻断战斗；正式显示时仍会走原有 fallback/errorBuilder。
  }
}

Future<void> _precacheCompanionBattleImages(
  BuildContext context,
  List<YoranBattleCompanion> companions,
) async {
  if (companions.isEmpty) return;
  final screenWidth = MediaQuery.sizeOf(context).width;
  // 与援助大立绘和底部小头像的 _BattleImage cacheWidth 保持一致，
  // 确保预热后的解码结果能直接命中 Flutter ImageCache。
  final assistCacheWidth =
      _battleImageCacheWidth(context, screenWidth * .5, 900);
  final avatarCacheWidth = _battleImageCacheWidth(context, 48, 192);
  final futures = <Future<void>>[];
  final seen = <String>{};

  void queue(String source, int cacheWidth) {
    final path = source.trim();
    if (path.isEmpty) return;
    final key = '$path@$cacheWidth';
    if (!seen.add(key)) return;
    futures.add(_precacheBattleImage(context, path, cacheWidth));
  }

  for (final companion in companions) {
    final assistSource = companion.portrait.trim().isNotEmpty
        ? companion.portrait
        : companion.avatar;
    final avatarSource = companion.avatar.trim().isEmpty ? assistSource : companion.avatar;
    queue(novelPortraitPose(assistSource, 'battle'), assistCacheWidth);
    queue(avatarSource, avatarCacheWidth);
  }

  if (futures.isNotEmpty) await Future.wait(futures);
}

/// 后端背包消耗品在战斗页中的运行时视图。
/// 只接收已持有、可在战斗中使用且具有 HP/SP 恢复效果的物品。
class YoranBattleItem {
  const YoranBattleItem({
    required this.id,
    required this.name,
    required this.detail,
    required this.quality,
    required this.quantity,
    required this.effectType,
    this.consumeOnUse = true,
  });

  final String id;
  final String name;
  final String detail;
  final int quality;
  final int quantity;
  final String effectType;
  final bool consumeOnUse;

  bool get restoresHp => effectType == 'hp' || effectType == 'both';
  bool get restoresSp => effectType == 'sp' || effectType == 'both';
  int get restorePercent => (5 + quality * 5).clamp(10, 55).toInt();

  String get effectLabel => <String>[
        if (restoresHp) 'HP +$restorePercent%',
        if (restoresSp) 'SP +$restorePercent%',
      ].join(' · ');

  static int _asInt(dynamic value, [int fallback = 0]) {
    if (value is num) return value.round();
    return int.tryParse('$value') ?? fallback;
  }

  static bool _asBool(dynamic value, [bool fallback = false]) {
    if (value is bool) return value;
    final text = '$value'.trim().toLowerCase();
    if (text == 'true' || text == '1' || text == 'yes') return true;
    if (text == 'false' || text == '0' || text == 'no') return false;
    return fallback;
  }

  static Map<String, dynamic> _stringMap(dynamic value) {
    if (value is! Map) return const <String, dynamic>{};
    return value.map((key, item) => MapEntry(key.toString(), item));
  }

  static YoranBattleItem? fromState(dynamic raw) {
    if (raw is YoranBattleItem) return raw;
    final item = _stringMap(raw);
    final name = '${item['name'] ?? ''}'.trim();
    final type = '${item['type'] ?? item['item_type'] ?? item['itemType'] ?? ''}'
        .trim()
        .toLowerCase();
    final quantity = _asInt(item['quantity'] ?? item['count'])
        .clamp(0, 9999)
        .toInt();
    if (name.isEmpty || type != 'consumable' || quantity <= 0) return null;

    final quality = _asInt(item['quality'] ?? item['grade'], 1)
        .clamp(1, 10)
        .toInt();
    final spec = _stringMap(item['item_spec'] ?? item['itemSpec'] ?? item['spec']);
    if (spec.isNotEmpty && !_asBool(spec['usable_in_battle'], true)) return null;

    var restoresHp = false;
    var restoresSp = false;
    final directType = '${item['effect_type'] ?? spec['effect_type'] ?? ''}'
        .trim()
        .toLowerCase();
    if (<String>{'hp', 'heal', 'hp_restore', 'health_restore'}.contains(directType)) {
      restoresHp = true;
    } else if (<String>{'sp', 'energy', 'energy_restore', 'sp_restore', 'qi_restore'}
        .contains(directType)) {
      restoresSp = true;
    } else if (<String>{'both', 'hp_sp', 'hp+sp', 'hp/sp'}.contains(directType)) {
      restoresHp = true;
      restoresSp = true;
    }
    // 兼容旧存档：只迁移效果类型，不读取旧 amount。
    final effects = spec['effects'];
    if (effects is List) {
      for (final rawEffect in effects.take(2)) {
        final legacyType = '${_stringMap(rawEffect)['type'] ?? ''}'.trim().toLowerCase();
        if (legacyType == 'heal') restoresHp = true;
        if (legacyType == 'energy_restore') restoresSp = true;
      }
    }
    if (!restoresHp && !restoresSp) return null;

    final id = '${item['id'] ?? item['item_id'] ?? ''}'.trim();
    final detail = '${item['description'] ?? item['detail'] ?? ''}'.trim();
    return YoranBattleItem(
      id: id.isEmpty ? 'item_${name.replaceAll(RegExp(r'\s+'), '')}' : id,
      name: name,
      detail: detail,
      quality: quality,
      quantity: quantity,
      effectType: restoresHp && restoresSp ? 'both' : (restoresHp ? 'hp' : 'sp'),
      consumeOnUse: _asBool(spec['consume_on_use'], true),
    );
  }
}

typedef YoranBattleItemConsumeCallback = Future<bool> Function(
  YoranBattleItem item,
);

class YoranBattleItemConsumption {
  const YoranBattleItemConsumption({
    required this.itemId,
    required this.name,
    required this.quantity,
  });

  final String itemId;
  final String name;
  final int quantity;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'item_id': itemId,
        'name': name,
        'quantity': quantity,
      };
}

/// 返回 null 表示结算失败；成功时返回后端的完整结算结果，供结束页展示奖励。
typedef YoranBattleItemSettlementCallback = Future<Map<String, dynamic>?> Function(
  List<YoranBattleItemConsumption> consumptions,
  YoranBattleOutcome outcome,
  int rounds,
  double healthPercent,
);

/// 猫眼石扣除回调：后端只负责扣 1 个道具；成功后页面沿用旧版 _resetBattle()。
typedef YoranBattleRetryCallback = Future<Map<String, dynamic>?> Function();

/// 当前穿戴装备。槽位与品质提供固定加成，后端持久化的基础词条提供差异化加成。
class YoranBattleEquipment {
  const YoranBattleEquipment({
    required this.id,
    required this.name,
    required this.slot,
    required this.quality,
    this.enhancementLevel = 0,
    this.affixes = const <String, int>{},
  });

  final String id;
  final String name;
  final String slot;
  final int quality;
  final int enhancementLevel;
  final Map<String, int> affixes;

  static const Map<String, int> _affixCaps = <String, int>{
    'attack_percent': 5,
    'max_hp_percent': 5,
    'max_energy_percent': 5,
    'defense_percent': 3,
    'hit_percent': 3,
    'critical_percent': 3,
    'dodge_percent': 2,
  };

  static const Set<String> _validSlots = <String>{
    'handheld',
    'upper',
    'head',
    'lower',
    'feet',
    'back',
    'face',
    'accessory',
  };

  static bool _asBool(dynamic value, [bool fallback = false]) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    final text = '$value'.trim().toLowerCase();
    if (<String>{'true', '1', 'yes', 'y', 'on', 'equipped', 'worn'}
        .contains(text)) {
      return true;
    }
    if (<String>{'false', '0', 'no', 'n', 'off', 'unequipped'}
        .contains(text)) {
      return false;
    }
    return fallback;
  }

  static int _asInt(dynamic value, [int fallback = 0]) {
    if (value is num) return value.round();
    return int.tryParse('$value') ?? fallback;
  }

  static Map<String, int> _normalizeAffixes(dynamic raw) {
    final result = <String, int>{};

    void add(String rawKey, dynamic rawValue) {
      final key = rawKey.trim().toLowerCase();
      final cap = _affixCaps[key];
      if (cap == null) return;
      final value = _asInt(rawValue).clamp(0, cap).toInt();
      if (value <= 0) return;
      // 服务端不会生成重复词条；旧数据若重复，仅保留最高值，不叠加伪造数值。
      result[key] = math.max(result[key] ?? 0, value);
    }

    if (raw is Map) {
      raw.forEach((key, value) => add('$key', value));
    } else if (raw is List) {
      for (final entry in raw.take(5)) {
        if (entry is! Map) continue;
        add('${entry['key'] ?? entry['type'] ?? ''}', entry['value']);
      }
    }
    return Map<String, int>.unmodifiable(result);
  }

  static String _normalizeSlot(Map<dynamic, dynamic> raw) {
    final explicit = '${raw['slot'] ?? raw['wear_slot'] ?? raw['wearSlot'] ?? ''}'
        .trim()
        .toLowerCase();
    final itemType = '${raw['item_type'] ?? raw['itemType'] ?? raw['type'] ?? ''}'
        .trim()
        .toLowerCase();
    final value = explicit.isNotEmpty ? explicit : itemType;
    if (value.isEmpty) return '';
    if (<String>{'handheld', 'hand', 'weapon', 'main_hand', 'off_hand', 'tool'}
            .contains(value) ||
        value.contains('武器') ||
        value.contains('手持')) {
      return 'handheld';
    }
    if (<String>{'upper', 'upper_body', 'body', 'chest', 'armor', 'wearable', 'clothes', 'clothing'}
            .contains(value) ||
        value.contains('上装') ||
        value.contains('上身') ||
        value.contains('衣') ||
        value.contains('护甲')) {
      return 'upper';
    }
    if (<String>{'head', 'helmet', 'hat', 'headwear'}.contains(value) ||
        value.contains('头') ||
        value.contains('帽')) {
      return 'head';
    }
    if (<String>{'lower', 'lower_body', 'legs', 'pants', 'trousers'}.contains(value) ||
        value.contains('下装') ||
        value.contains('下身') ||
        value.contains('裤') ||
        value.contains('腿')) {
      return 'lower';
    }
    if (<String>{'feet', 'foot', 'shoes', 'boots', 'footwear'}.contains(value) ||
        value.contains('脚') ||
        value.contains('足') ||
        value.contains('鞋') ||
        value.contains('靴')) {
      return 'feet';
    }
    if (<String>{'back', 'backpack', 'cape', 'cloak', 'wings'}.contains(value) ||
        value.contains('背') ||
        value.contains('披风') ||
        value.contains('翅膀')) {
      return 'back';
    }
    if (<String>{'face', 'mask', 'eyewear', 'glasses'}.contains(value) ||
        value.contains('面') ||
        value.contains('眼镜')) {
      return 'face';
    }
    if (<String>{'accessory', 'jewelry', 'jewellery', 'ring', 'necklace'}
            .contains(value) ||
        value.contains('饰') ||
        value.contains('首饰') ||
        value.contains('戒指') ||
        value.contains('项链')) {
      return 'accessory';
    }
    return _validSlots.contains(value) ? value : '';
  }

  static YoranBattleEquipment? fromState(dynamic raw) {
    if (raw is YoranBattleEquipment) return raw;
    if (raw is! Map) return null;
    final equipped = raw['equipped'] ??
        raw['is_equipped'] ??
        raw['isEquipped'] ??
        raw['worn'] ??
        raw['wearing'];
    if (!_asBool(equipped)) return null;
    final name = '${raw['name'] ?? ''}'.trim();
    final slot = _normalizeSlot(raw);
    if (name.isEmpty || !_validSlots.contains(slot)) return null;
    final rawQuality = raw['quality'] ?? raw['grade'];
    final quality = (rawQuality is num
            ? rawQuality.round()
            : int.tryParse('$rawQuality') ?? 1)
        .clamp(1, 10)
        .toInt();
    final id = '${raw['id'] ?? raw['item_id'] ?? ''}'.trim();
    final enhancementLevel = _asInt(
      raw['enhancement_level'] ??
          raw['enhancementLevel'] ??
          raw['enhance_level'] ??
          raw['upgrade_level'],
    ).clamp(0, 10).toInt();
    final affixes = _normalizeAffixes(
      raw['affixes'] ?? raw['affix_stats'] ?? raw['affixStats'],
    );
    return YoranBattleEquipment(
      id: id.isEmpty ? 'equipment_${slot}_$name' : id,
      name: name,
      slot: slot,
      quality: quality,
      enhancementLevel: enhancementLevel,
      affixes: affixes,
    );
  }
}

/// 后端“测试对手”接口返回的一场完整战斗快照。
/// 玩家与对手都从同一次响应构建，避免前端使用旧角色数据进行比较。
class YoranGeneratedBattleSetup {
  const YoranGeneratedBattleSetup({
    this.battleId = '',
    this.playerBaseHp = 100,
    this.healthPercent = 100,
    required this.playerName,
    required this.playerAvatar,
    required this.playerPortrait,
    required this.playerSkills,
    this.companions = const <YoranBattleCompanion>[],
    this.playerItems = const <YoranBattleItem>[],
    this.playerEquipment = const <YoranBattleEquipment>[],
    required this.enemy,
    required this.difficultyLabel,
    required this.openingEstimate,
  });

  final String battleId;
  final int playerBaseHp;
  final double healthPercent;
  final String playerName;
  final String playerAvatar;
  final String playerPortrait;
  final List<YoranBattleSkill> playerSkills;
  final List<YoranBattleCompanion> companions;
  final List<YoranBattleItem> playerItems;
  final List<YoranBattleEquipment> playerEquipment;
  final YoranBattleEnemy enemy;
  final String difficultyLabel;
  final String openingEstimate;

  static String _string(dynamic value) => '${value ?? ''}'.trim();

  static int _int(dynamic value, [int fallback = 0]) {
    if (value is num) return value.round();
    return int.tryParse('$value') ?? fallback;
  }

  static double _double(dynamic value, [double fallback = 1]) {
    if (value is num) return value.toDouble();
    return double.tryParse('$value') ?? fallback;
  }

  static List<YoranBattleSkill> _skills(dynamic raw) {
    if (raw is! List) return const <YoranBattleSkill>[];
    final result = <YoranBattleSkill>[];
    final seen = <String>{};
    for (final item in raw) {
      final skill = YoranBattleSkill.fromState(item);
      if (skill == null) continue;
      final key = skill.name.replaceAll(RegExp(r'\s+'), '').toLowerCase();
      if (key.isNotEmpty && seen.add(key)) result.add(skill);
    }
    return result;
  }

  static List<YoranBattleItem> _items(dynamic raw) {
    if (raw is! List) return const <YoranBattleItem>[];
    final result = <YoranBattleItem>[];
    final seen = <String>{};
    for (final rawItem in raw) {
      final item = YoranBattleItem.fromState(rawItem);
      if (item == null || !seen.add(item.id)) continue;
      result.add(item);
    }
    return result;
  }

  static List<YoranBattleEquipment> _equipment(dynamic raw) {
    if (raw is! List) return const <YoranBattleEquipment>[];
    final result = <YoranBattleEquipment>[];
    final seen = <String>{};
    for (final rawItem in raw) {
      final item = YoranBattleEquipment.fromState(rawItem);
      if (item == null || !seen.add(item.id)) continue;
      result.add(item);
    }
    return result;
  }

  static List<YoranBattleCompanion> _companions(dynamic raw) {
    if (raw is! List) return const <YoranBattleCompanion>[];
    return raw
        .map(YoranBattleCompanion.fromState)
        .whereType<YoranBattleCompanion>()
        .where((companion) => companion.skills.isNotEmpty)
        .take(3)
        .toList(growable: false);
  }

  static List<dynamic> _playerAssets(
    Map<String, dynamic> player,
    Map<String, dynamic> json,
  ) {
    final result = <dynamic>[];

    void append(dynamic raw, {bool assumeEquipped = false}) {
      final values = <dynamic>[];
      if (raw is List) {
        values.addAll(raw);
      } else if (raw is Map) {
        for (final entry in raw.entries) {
          if (entry.value is Map) {
            final item = (entry.value as Map).map<String, dynamic>(
              (key, value) => MapEntry<String, dynamic>('$key', value),
            );
            item.putIfAbsent('slot', () => '${entry.key}');
            values.add(item);
          }
        }
      }
      for (final value in values) {
        if (!assumeEquipped || value is! Map) {
          result.add(value);
          continue;
        }
        final item = value.map<String, dynamic>(
          (key, item) => MapEntry<String, dynamic>('$key', item),
        );
        if (!item.containsKey('equipped') &&
            !item.containsKey('is_equipped') &&
            !item.containsKey('isEquipped') &&
            !item.containsKey('worn') &&
            !item.containsKey('wearing')) {
          item['equipped'] = true;
        }
        result.add(item);
      }
    }

    // 独立 equipment 数组中的条目默认就是已穿戴；背包条目仍要求显式穿戴标记。
    append(player['equipment'], assumeEquipped: true);
    append(json['equipment'], assumeEquipped: true);
    append(player['inventory']);
    append(player['items']);
    append(json['inventory']);
    append(json['items']);
    return result;
  }

  factory YoranGeneratedBattleSetup.fromJson(Map<String, dynamic> json) {
    final player = YoranBattleSkill._stringMap(json['player_snapshot']);
    final design = YoranBattleSkill._stringMap(json['battle_opponent']);
    final assessedPlayer = YoranBattleSkill._stringMap(design['player_assessment']);
    final opponent = YoranBattleSkill._stringMap(design['opponent']);
    final stats = YoranBattleSkill._stringMap(opponent['stats']);
    final runtime = YoranBattleSkill._stringMap(opponent['runtime_state']);
    final basicAttack = YoranBattleSkill._stringMap(stats['basic_attack']);
    final matchup = YoranBattleSkill._stringMap(design['matchup']);
    final playerAsset = YoranBattleSkill._stringMap(
      player['character_asset'] ?? player['characterAsset'],
    );
    final playerVisuals = YoranBattleSkill._stringMap(
      player['visuals'] ?? player['visual'],
    );
    final playerCharacter = YoranBattleSkill._stringMap(player['character']);
    final enemyAsset = YoranBattleSkill._stringMap(
      opponent['character_asset'] ?? opponent['characterAsset'],
    );

    String firstNonEmpty(Iterable<dynamic> values) {
      for (final value in values) {
        final text = _string(value);
        if (text.isNotEmpty) return text;
      }
      return '';
    }

    final resolvedPlayerAvatar = firstNonEmpty(<dynamic>[
      playerAsset['avatar_url'],
      playerAsset['avatarUrl'],
      playerAsset['avatar'],
      player['avatar_url'],
      player['avatarUrl'],
      player['avatar'],
      playerVisuals['avatar_url'],
      playerVisuals['avatarUrl'],
      playerVisuals['avatar'],
      playerCharacter['avatar_url'],
      playerCharacter['avatarUrl'],
      playerCharacter['avatar'],
      json['player_avatar_url'],
      json['playerAvatarUrl'],
      json['player_avatar'],
    ]);
    final resolvedPlayerPortrait = firstNonEmpty(<dynamic>[
      playerAsset['portrait_url'],
      playerAsset['portraitUrl'],
      playerAsset['portrait'],
      player['portrait_url'],
      player['portraitUrl'],
      player['portrait'],
      playerVisuals['portrait_url'],
      playerVisuals['portraitUrl'],
      playerVisuals['portrait'],
      playerCharacter['portrait_url'],
      playerCharacter['portraitUrl'],
      playerCharacter['portrait'],
      json['player_portrait_url'],
      json['playerPortraitUrl'],
      json['player_portrait'],
    ]);

    final opponentName = _string(opponent['name']);
    if (opponentName.isEmpty) {
      throw const FormatException('后端没有返回有效的对手名称');
    }
    final basicPowerPercent =
        _int(basicAttack['power_percent'], 65).clamp(35, 220).toInt();
    final maxHp = _int(stats['max_health'], 100).clamp(1, 10000).toInt();
    final playerMultiplier =
        _double(matchup['player_damage_multiplier']).clamp(.05, 40).toDouble();
    final opponentMultiplier = _double(
      matchup['opponent_damage_multiplier'],
    ).clamp(.05, 40).toDouble();

    final learned = _skills(player['skills'])
        .where((skill) => skill.name.trim() != '普通攻击')
        .toList(growable: false);
    final playerSkills = learned.isEmpty
        ? yoranDefaultBattleSkills
        : <YoranBattleSkill>[
            yoranDefaultBattleSkills.first,
            ...learned,
          ];
    final enemySkills = _skills(opponent['skills']);
    final playerAssets = _playerAssets(player, json);

    return YoranGeneratedBattleSetup(
      battleId: _string(json['battle_id']),
      healthPercent: (double.tryParse('${player['health_percent']}') ?? 100.0).clamp(0.0, 100.0).toDouble(),
      playerBaseHp: _int(player['max_health'], 100).clamp(1, 10000).toInt(),
      playerName: _string(player['name']).isNotEmpty
          ? _string(player['name'])
          : (_string(assessedPlayer['name']).isNotEmpty
              ? _string(assessedPlayer['name'])
              : '玩家'),
      playerAvatar: resolvedPlayerAvatar,
      playerPortrait: resolvedPlayerPortrait,
      playerSkills: playerSkills,
      companions: _companions(player['companions']),
      playerItems: _items(playerAssets),
      playerEquipment: _equipment(playerAssets),
      difficultyLabel: [
        if (player['level'] is int && stats['level'] is int)
          "Lv.${player['level']} vs Lv.${stats['level']}",
        if (_string(matchup['difficulty_label']).isNotEmpty)
          _string(matchup['difficulty_label']),
      ].join(' · '),
      openingEstimate: _string(matchup['opening_estimate']),
      enemy: YoranBattleEnemy(
        name: opponentName,
        portrait: _string(enemyAsset['portrait_url']).isNotEmpty
            ? _string(enemyAsset['portrait_url'])
            : _string(enemyAsset['avatar_url']),
        maxHp: maxHp,
        currentHp: _int(runtime['current_health'], maxHp)
            .clamp(1, maxHp)
            .toInt(),
        currentEnergy: _int(runtime['current_energy'], 100)
            .clamp(0, 100)
            .toInt(),
        condition: _string(runtime['condition']),
        realm: _string(opponent['realm']),
        difficultyLabel: _string(matchup['difficulty_label']),
        openingEstimate: _string(matchup['opening_estimate']),
        basicAttackPowerPercent: basicPowerPercent,
        hitBonus: _int(stats['hit_bonus'], 4).clamp(0, 10).toInt(),
        playerDamageMultiplier: playerMultiplier,
        opponentDamageMultiplier: opponentMultiplier,
        playerHitBonusShift:
            _int(matchup['player_hit_bonus_shift']).clamp(-10, 10).toInt(),
        opponentHitBonusShift:
            _int(matchup['opponent_hit_bonus_shift']).clamp(-10, 10).toInt(),
        allowInstantDefeat: matchup['allow_instant_defeat'] == true,
        skills: enemySkills,
      ),
    );
  }
}

/// 每个角色始终可用的基础行动。它们不来自剧情技能库，
/// 而是回合制战斗的保底选择，避免精力耗尽后无法行动。
const List<YoranBattleSkill> yoranBaseBattleSkills = <YoranBattleSkill>[
  YoranBattleSkill(
    name: '普通攻击',
    detail: '基础攻击动作，无需消耗精力',
    powerPercent: 65,
    hitBonus: 6,
  ),
  YoranBattleSkill(
    name: '休整',
    detail: '放缓呼吸并调整状态，恢复大量精力',
    archetype: 'energy',
    energyMaxQiPercent: 20,
    resting: true,
    targetSelf: true,
  ),
  YoranBattleSkill(
    name: '防御',
    detail: '稳住重心，大幅降低下次受到的伤害',
    archetype: 'guard',
    energyCost: 5,
    guarding: true,
    guardReductionPercent: 50,
    targetSelf: true,
  ),
  YoranBattleSkill(
    name: '闪避',
    detail: '放轻脚步，提高敌方的命中难度',
    archetype: 'evade',
    energyCost: 10,
    dodging: true,
    // D20 命中难度 +5：通常等价于敌方命中率下降约 25 个百分点，
    // 并不是“闪避率 +5%”。例如敌方命中加值为 +4 时，约从 70% 降至 45%。
    enemyHitDifficultyBonus: 5,
    targetSelf: true,
  ),
];

const List<YoranBattleSkill> yoranDefaultBattleSkills = <YoranBattleSkill>[
  ...yoranBaseBattleSkills,
  // 通用强力攻击只作为“普通攻击”的进阶保底，不应压过角色真正学会的技能。
  YoranBattleSkill(
    name: '强力攻击',
    detail: '蓄力后发动更重的一击，可穿过部分防御',
    quality: 2,
    powerPercent: 110,
    hitBonus: 4,
    energyCost: 15,
    cooldown: 1,
    piercesGuard: true,
  ),
];

/// `socketService` 参数暂为兼容旧调用保留；当前战斗页不再包含语音输入入口。
/// `skills` 与 `items` 可直接传入后端战斗快照中的真实技能和背包消耗品。
/// 正式模式应提供 [onSettleItems]，在返回剧情时一次性扣除本场消耗品。
Future<YoranBattleOutcome?> showYoranBattlePage(
  BuildContext context, {
  int playerBaseHp = 100,
  double healthPercent = 100,
  String playerName = '玩家',
  String playerAvatar = '',
  String playerPortrait = '',
  String enemyName = '对手',
  String enemyPortrait = '',
  String sceneBackground = '',
  String sceneTitle = '',
  String sceneSubtitle = '',
  String battleId = '',
  NovelSocketService? socketService,
  List<YoranBattleEnemy> enemies = const <YoranBattleEnemy>[],
  List<YoranBattleSkill> skills = yoranDefaultBattleSkills,
  List<YoranBattleCompanion> companions = const <YoranBattleCompanion>[],
  List<dynamic> items = const <dynamic>[],
  List<dynamic> equipment = const <dynamic>[],
  YoranBattleItemSettlementCallback? onSettleItems,
  YoranBattleRetryCallback? onRetryBattle,
  @Deprecated('请改用战斗结束批量结算 onSettleItems')
  YoranBattleItemConsumeCallback? onConsumeItem,
}) {
  FocusManager.instance.primaryFocus?.unfocus();
  return Navigator.of(context).push<YoranBattleOutcome>(
    PageRouteBuilder<YoranBattleOutcome>(
      settings: const RouteSettings(name: 'yoran-battle'),
      transitionDuration: const Duration(milliseconds: 220),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, animation, secondaryAnimation) => YoranBattlePage(
        playerBaseHp: playerBaseHp,
        healthPercent: healthPercent,
        playerName: playerName,
        playerAvatar: playerAvatar,
        playerPortrait: playerPortrait,
        enemyName: enemyName,
        enemyPortrait: enemyPortrait,
        sceneBackground: sceneBackground,
        sceneTitle: sceneTitle,
        sceneSubtitle: sceneSubtitle,
        battleId: battleId,
        socketService: socketService,
        enemies: enemies,
        skills: skills,
        companions: companions,
        items: items,
        equipment: equipment,
        onSettleItems: onSettleItems,
        onRetryBattle: onRetryBattle,
        onConsumeItem: onConsumeItem,
      ),
      transitionsBuilder: (_, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: child,
        );
      },
    ),
  );
}


typedef YoranGeneratedBattleSetupLoader = Future<YoranGeneratedBattleSetup> Function();

/// 对手需要较长时间由后端生成时使用：先进入战斗路由展示 VS 加载态，
/// 数据返回后再挂载现有 [YoranBattlePage]，让正式入场动画与战斗逻辑保持原样。
Future<YoranBattleOutcome?> showYoranGeneratedBattlePage(
  BuildContext context, {
  required YoranGeneratedBattleSetupLoader setupLoader,
  String playerName = '玩家',
  String playerAvatar = '',
  String playerPortrait = '',
  String enemyName = '对手',
  String sceneBackground = '',
  String sceneTitle = '',
  String sceneSubtitle = '',
  NovelSocketService? socketService,
  YoranBattleItemSettlementCallback? onSettleItems,
  YoranBattleRetryCallback? onRetryBattle,
}) {
  FocusManager.instance.primaryFocus?.unfocus();
  return Navigator.of(context).push<YoranBattleOutcome>(
    PageRouteBuilder<YoranBattleOutcome>(
      settings: const RouteSettings(name: 'yoran-battle-loading'),
      transitionDuration: const Duration(milliseconds: 220),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, animation, secondaryAnimation) =>
          _YoranGeneratedBattleLoaderPage(
        setupLoader: setupLoader,
        playerName: playerName,
        playerAvatar: playerAvatar,
        playerPortrait: playerPortrait,
        enemyName: enemyName,
        sceneBackground: sceneBackground,
        sceneTitle: sceneTitle,
        sceneSubtitle: sceneSubtitle,
        socketService: socketService,
        onSettleItems: onSettleItems,
        onRetryBattle: onRetryBattle,
      ),
      transitionsBuilder: (_, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(opacity: curved, child: child);
      },
    ),
  );
}

class _YoranGeneratedBattleLoaderPage extends StatefulWidget {
  const _YoranGeneratedBattleLoaderPage({
    required this.setupLoader,
    required this.playerName,
    required this.playerAvatar,
    required this.playerPortrait,
    required this.enemyName,
    required this.sceneBackground,
    required this.sceneTitle,
    required this.sceneSubtitle,
    required this.socketService,
    required this.onSettleItems,
    required this.onRetryBattle,
  });

  final YoranGeneratedBattleSetupLoader setupLoader;
  final String playerName;
  final String playerAvatar;
  final String playerPortrait;
  final String enemyName;
  final String sceneBackground;
  final String sceneTitle;
  final String sceneSubtitle;
  final NovelSocketService? socketService;
  final YoranBattleItemSettlementCallback? onSettleItems;
  final YoranBattleRetryCallback? onRetryBattle;

  @override
  State<_YoranGeneratedBattleLoaderPage> createState() =>
      _YoranGeneratedBattleLoaderPageState();
}

class _YoranGeneratedBattleLoaderPageState
    extends State<_YoranGeneratedBattleLoaderPage> {
  YoranGeneratedBattleSetup? _setup;
  Object? _loadError;
  bool _loading = false;
  int _loadEpoch = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_loadSetup());
  }

  Future<void> _loadSetup() async {
    if (_loading) return;
    final epoch = ++_loadEpoch;
    setState(() {
      _loading = true;
      _loadError = null;
    });

    try {
      final setup = await widget.setupLoader();
      if (!mounted || epoch != _loadEpoch) return;

      // 后端数据一到就先预热援助角色图片。加载页会继续显示，
      // 等大立绘/头像进入 Flutter ImageCache 后再真正挂载战斗页。
      await _precacheCompanionBattleImages(context, setup.companions);
      if (!mounted || epoch != _loadEpoch) return;
      setState(() {
        _setup = setup;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || epoch != _loadEpoch) return;
      setState(() {
        _loadError = error;
        _loading = false;
      });
    }
  }

  String get _errorText {
    final error = _loadError;
    if (error == null) return '';
    var text = '$error'.trim();
    for (final prefix in const <String>[
      'Exception: ',
      'Bad state: ',
      'FormatException: ',
    ]) {
      if (text.startsWith(prefix)) {
        text = text.substring(prefix.length).trim();
        break;
      }
    }
    return text.isEmpty ? '对手数据生成失败，请重试。' : text;
  }

  String _finalSceneSubtitle(YoranGeneratedBattleSetup setup) {
    return <String>[
      if (widget.sceneSubtitle.trim().isNotEmpty)
        widget.sceneSubtitle.trim(),
      if (setup.difficultyLabel.trim().isNotEmpty)
        setup.difficultyLabel.trim(),
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final setup = _setup;
    if (setup != null) {
      return YoranBattlePage(
        playerBaseHp: setup.playerBaseHp,
        healthPercent: setup.healthPercent,
        playerName: setup.playerName.trim().isNotEmpty
            ? setup.playerName.trim()
            : widget.playerName,
        // 外层若已经持有当前角色最新头像，优先使用本地值；
        // 战斗快照只作为兜底，避免旧快照/错误字段把头像覆盖成立绘。
        playerAvatar: widget.playerAvatar.trim().isNotEmpty
            ? widget.playerAvatar.trim()
            : setup.playerAvatar.trim(),
        playerPortrait: widget.playerPortrait.trim().isNotEmpty
            ? widget.playerPortrait.trim()
            : setup.playerPortrait.trim(),
        enemyName: setup.enemy.name,
        enemyPortrait: setup.enemy.portrait,
        enemies: <YoranBattleEnemy>[setup.enemy],
        skills: setup.playerSkills,
        companions: setup.companions,
        items: setup.playerItems,
        equipment: setup.playerEquipment,
        sceneBackground: widget.sceneBackground,
        sceneTitle: widget.sceneTitle,
        sceneSubtitle: _finalSceneSubtitle(setup),
        battleId: setup.battleId,
        socketService: widget.socketService,
        onSettleItems: widget.onSettleItems,
        onRetryBattle: widget.onRetryBattle,
      );
    }

    return Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: _BattleColors.background,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          _BattleSceneBackground(image: widget.sceneBackground),
          // 战前加载只轻轻压暗场景，不做厚重黑幕；让等待页更像一层轻薄过场。
          const ColoredBox(color: Color(0x78080908)),
          _BattleSetupLoadingOverlay(
            playerName: widget.playerName,
            enemyName: widget.enemyName,
            playerPortrait: widget.playerPortrait.trim().isNotEmpty
                ? widget.playerPortrait
                : widget.playerAvatar,
            loading: _loading,
            errorText: _errorText,
            onRetry: _loading ? null : _loadSetup,
          ),
        ],
      ),
    );
  }
}

class _BattleSetupLoadingOverlay extends StatelessWidget {
  const _BattleSetupLoadingOverlay({
    required this.playerName,
    required this.enemyName,
    required this.playerPortrait,
    required this.loading,
    required this.errorText,
    required this.onRetry,
  });

  final String playerName;
  final String enemyName;
  final String playerPortrait;
  final bool loading;
  final String errorText;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final compact = size.width <= 430;
    final leftName = playerName.trim().isEmpty ? '玩家' : playerName.trim();
    final rightName = enemyName.trim().isEmpty ? '对手' : enemyName.trim();

    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: compact ? 16 : 32, vertical: 8),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: compact ? 330 : 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                // 加载页只保留双方名字、VS 与一条白色进度线。
                // 不再铺角色立绘、卡片、阵营色，避免等待十几秒时画面显得厚重。
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        leftName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withOpacity(.88),
                          fontSize: compact ? 18 : 20,
                          height: 1,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.7,
                        ),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 16),
                      child: Text(
                        'VS',
                        style: TextStyle(
                          color: Colors.white.withOpacity(.48),
                          fontFamily: 'WenJinMinchoP0',
                          fontSize: compact ? 12.5 : 13.5,
                          height: 1,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 2.4,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        rightName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          color: Colors.white.withOpacity(.82),
                          fontSize: compact ? 18 : 20,
                          height: 1,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.7,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: compact ? 22 : 26),
                if (loading)
                  SizedBox(
                    width: compact ? 176 : 210,
                    child: ClipRRect(
                      borderRadius: BorderRadius.zero,
                      child: LinearProgressIndicator(
                        minHeight: 1.15,
                        backgroundColor: Colors.white.withOpacity(.07),
                        color: Colors.white.withOpacity(.78),
                      ),
                    ),
                  )
                else ...<Widget>[
                  SizedBox(
                    width: compact ? 176 : 210,
                    child: Container(
                      height: .8,
                      color: Colors.white.withOpacity(.12),
                    ),
                  ),
                  const SizedBox(height: 17),
                  Text(
                    '生成失败',
                    style: TextStyle(
                      color: Colors.white.withOpacity(.84),
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.4,
                    ),
                  ),
                  if (errorText.trim().isNotEmpty) ...<Widget>[
                    const SizedBox(height: 7),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 280),
                      child: Text(
                        errorText.trim(),
                        textAlign: TextAlign.center,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                          height: 1.45,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 15),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 12,
                    children: [
                      OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white38),
                          minimumSize: const Size(96, 44),
                        ),
                        child: const Text('返回'),
                      ),
                      FilledButton(
                        onPressed: onRetry,
                        style: FilledButton.styleFrom(
                          foregroundColor: const Color(0xFF102010),
                          backgroundColor: const Color(0xFF92DE82),
                          minimumSize: const Size(96, 44),
                        ),
                        child: const Text('重试'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class YoranBattlePage extends StatefulWidget {
  const YoranBattlePage({
    super.key,
    this.random,
    this.playerBaseHp = 100,
    this.healthPercent = 100,
    this.playerName = '玩家',
    this.playerAvatar = '',
    this.playerPortrait = '',
    this.enemyName = '对手',
    this.enemyPortrait = '',
    this.sceneBackground = '',
    this.sceneTitle = '',
    this.sceneSubtitle = '',
    this.battleId = '',
    this.socketService,
    this.enemies = const <YoranBattleEnemy>[],
    this.skills = yoranDefaultBattleSkills,
    this.companions = const <YoranBattleCompanion>[],
    this.items = const <dynamic>[],
    this.equipment = const <dynamic>[],
    this.onSettleItems,
    this.onRetryBattle,
    this.onConsumeItem,
  });

  final math.Random? random;
  final int playerBaseHp;
  final double healthPercent;
  final String playerName;
  final String playerAvatar;
  final String playerPortrait;
  final String enemyName;
  final String enemyPortrait;
  final String sceneBackground;
  final String sceneTitle;
  final String sceneSubtitle;
  final String battleId;
  final NovelSocketService? socketService;
  final List<YoranBattleEnemy> enemies;
  final List<YoranBattleSkill> skills;
  final List<YoranBattleCompanion> companions;
  final List<dynamic> items;
  final List<dynamic> equipment;
  final YoranBattleItemSettlementCallback? onSettleItems;
  final YoranBattleRetryCallback? onRetryBattle;
  @Deprecated('请改用战斗结束批量结算 onSettleItems')
  final YoranBattleItemConsumeCallback? onConsumeItem;

  @override
  State<YoranBattlePage> createState() => _YoranBattlePageState();
}

enum _BattleCommandCategory { skills, items, companions }

enum _EnemyIntentKind {
  claw,
  heavy,
  guard,
  recover,
  skill,
}

class _YoranBattlePageState extends State<YoranBattlePage>
    with TickerProviderStateMixin {
  static const int _baseMaxHp = 100;
  static const int _baseMaxQi = 100;
  static const double _baseSkillPower = 10.0;
  static const double _skillDamageVariance = .10;
  static const int _maxBattleLogEntries = 120;
  static const int _maxCatEyeRetriesPerBattle = 3;

  late final math.Random _random = widget.random ?? math.Random();
  final ScrollController _logController = ScrollController();

  late final AnimationController _entranceController;
  late final AnimationController _playerAttackController;
  late final AnimationController _enemyAttackController;
  late final AnimationController _playerDamageController;
  late final AnimationController _enemyDamageController;
  late final AnimationController _enemyDodgeController;
  late final AnimationController _playerDodgeController;
  late final AnimationController _playerHealController;
  late final AnimationController _playerRestController;
  late final AnimationController _playerGuardController;
  late final AnimationController _playerGuardImpactController;
  late final AnimationController _combatTextController;
  late final AnimationController _companionAssistController;
  late final AnimationController _skillVfxController;

  late final AnimationController _playerBreathController;
  late final AnimationController _enemyBreathController;


  late int _playerHp;
  int _enemyHp = _baseMaxHp;
  late final List<YoranBattleEnemy> _battleEnemies;
  late final List<YoranBattleItem> _battleItems;
  late final List<YoranBattleEquipment> _playerEquipment;
  late final List<YoranBattleCompanion> _battleCompanions;
  late List<YoranBattleSkill> _availableSkillsCache;
  late final int _playerMaxHp;
  late final int _playerMaxQi;
  late final double _equipmentAttackMultiplier;
  late final double _equipmentDefenseMultiplier;
  late final int _equipmentHitPercent;
  late final int _equipmentDodgePercent;
  late final int _equipmentCriticalPercent;
  late final int _maxItemUsesPerBattle;
  final Map<String, int> _itemCounts = <String, int>{};
  final Map<String, int> _consumedItemCounts = <String, int>{};
  int _itemUsesThisBattle = 0;
  bool _settlingItems = false;
  bool _settlementAccepted = false;
  Map<String, dynamic> _battleSettlement = const <String, dynamic>{};
  String _settlementError = '';
  bool _retryingBattle = false;
  String _retryError = '';
  int _battleRetryCount = 0;
  final int _battleRetryLimit = _maxCatEyeRetriesPerBattle;
  int? _catEyeStoneQuantityRemaining;
  int _enemyIndex = 0;
  String? _selectedSkillName;
  // 拖拽技能卡时用于显示场景中央的“释放区”。
  String? _draggingSkillName;
  bool _dragReady = false;
  String? _selectedItemId;
  String? _selectedCompanionId;
  String? _selectedCompanionSkillId;
  YoranBattleCompanion? _activeAssistCompanion;
  YoranBattleSkill? _activeAssistSkill;
  final Set<String> _usedCompanionSkillIds = <String>{};
  bool _companionAssistUsedThisRound = false;
  bool _companionImagesPrecacheStarted = false;
  int _enemyStunnedByCompanion = 0;
  int _companionCounterMin = 0;
  int _companionCounterMax = 0;
  String _companionCounterName = '';
  late int _playerQi;
  int _enemyQi = 100;
  // 不同 DOT 类型独立保存：灼烧 / 流血 / 中毒 / 通用持续伤害可同时存在。
  // 同类型由 _mergeBattleDot 负责取较强伤害并刷新剩余回合。
  final Map<String, _BattleDotRuntime> _enemyDots = <String, _BattleDotRuntime>{};
  final Map<String, _BattleDotRuntime> _playerDots = <String, _BattleDotRuntime>{};
  int _playerStunnedTurns = 0;
  int _enemyExposedTurns = 0;
  int _enemyExposedDefenseReductionPercent = 0;
  int _playerNextAttackHitBonus = 0;
  int _playerNextAttackExtraPowerPercent = 0;
  int _enemyNextAttackHitBonus = 0;
  int _enemyNextAttackExtraPowerPercent = 0;
  int _round = 1;
  bool _playerGuarding = false;
  bool _playerDodging = false;
  int _playerGuardReductionPercent = 0;
  int _playerDodgeDifficultyBonus = 0;
  _EnemyIntentKind _enemyIntent = _EnemyIntentKind.claw;
  YoranBattleSkill? _enemyIntentSkill;
  final Map<String, int> _skillCooldowns = <String, int>{};
  final Map<String, int> _enemySkillCooldowns = <String, int>{};
  String _combatText = '';
  bool _combatTextOnEnemy = true;
  bool _combatTextCritical = false;
  Color _combatTextColor = _BattleColors.enemy;
  bool _playerDamageCritical = false;
  bool _enemyDamageCritical = false;
  YoranBattleSkill? _activeSkillVfx;
  bool _closeStrike = false;
  bool _activeSkillVfxHit = true;
  bool _enemyCasting = false;
  YoranBattleCompanion? _castingCompanion;
  bool _busy = true;
  bool _entranceVisible = true;
  YoranBattleOutcome? _outcome;
  
  _BattleCommandCategory? _activeCategory = _BattleCommandCategory.skills;
  
  final List<_BattleLogEntry> _logs = <_BattleLogEntry>[];
  final ValueNotifier<int> _logRevision = ValueNotifier<int>(0);

  bool get _canAct => !_busy && _outcome == null && !_entranceVisible;
  int get _battleRetriesRemaining =>
      math.max(0, _battleRetryLimit - _battleRetryCount);
  bool get _canRetryBattleWithCatEye =>
      _battleRetryCount < _battleRetryLimit &&
      !_retryingBattle &&
      (_catEyeStoneQuantityRemaining == null ||
          _catEyeStoneQuantityRemaining! > 0);
  YoranBattleEnemy get _currentEnemy => _battleEnemies[_enemyIndex];
  String get _enemyName => _currentEnemy.name.trim().isEmpty
      ? '对手${_enemyIndex + 1}'
      : _currentEnemy.name.trim();
  String get _enemyPortrait => _currentEnemy.portrait;
  int get _enemyMaxHp => math.max(1, _currentEnemy.maxHp);
  int get _enemyStartingHp =>
      (_currentEnemy.currentHp ?? _enemyMaxHp).clamp(1, _enemyMaxHp).toInt();
  int get _enemyStartingQi =>
      (_currentEnemy.currentEnergy ?? 100).clamp(0, 100).toInt();
  double get _playerDamageMultiplier =>
      _currentEnemy.playerDamageMultiplier.clamp(.05, 40).toDouble();
  double get _opponentDamageMultiplier =>
      _currentEnemy.opponentDamageMultiplier.clamp(.05, 40).toDouble();
  int get _playerHitBonusShift => _currentEnemy.playerHitBonusShift;
  int get _opponentHitBonusShift => _currentEnemy.opponentHitBonusShift;
  bool get _hasNextEnemy => _enemyIndex + 1 < _battleEnemies.length;

  int _qualityForSlot(String slot) {
    var quality = 0;
    for (final item in _playerEquipment) {
      if (item.slot == slot) quality = math.max(quality, item.quality);
    }
    return quality.clamp(0, 10).toInt();
  }

  int _accessoryQualityTotal() {
    final qualities = _playerEquipment
        .where((item) => item.slot == 'accessory')
        .map((item) => item.quality)
        .toList(growable: false)
      ..sort((a, b) => b.compareTo(a));
    return qualities.take(3).fold<int>(0, (sum, quality) => sum + quality);
  }

  int _enhancementForSlot(String slot) {
    var level = 0;
    for (final item in _playerEquipment) {
      if (item.slot == slot) level = math.max(level, item.enhancementLevel);
    }
    return level.clamp(0, 10).toInt();
  }

  int _accessoryEnhancementTotal() {
    final levels = _playerEquipment
        .where((item) => item.slot == 'accessory')
        .map((item) => item.enhancementLevel)
        .toList(growable: false)
      ..sort((a, b) => b.compareTo(a));
    return levels.take(3).fold<int>(0, (sum, level) => sum + level);
  }

  int _equipmentAffixTotal(String key, {required int cap}) {
    var total = 0;
    for (final item in _playerEquipment) {
      total += item.affixes[key] ?? 0;
    }
    return total.clamp(0, cap).toInt();
  }

  String get _equipmentEffectSummary {
    if (_playerEquipment.isEmpty) return '';
    final effects = <String>[
      if (_playerMaxHp != _baseMaxHp) '生命$_playerMaxHp',
      if (_playerMaxQi != _baseMaxQi) '精力$_playerMaxQi',
      if (_equipmentAttackMultiplier > 1)
        '威力×${_equipmentAttackMultiplier.toStringAsFixed(1)}',
      if (_equipmentDefenseMultiplier < 1)
        '承伤×${_equipmentDefenseMultiplier.toStringAsFixed(2)}',
      if (_equipmentHitPercent > 0) '精准$_equipmentHitPercent%',
      if (_equipmentDodgePercent > 0) '机动$_equipmentDodgePercent%',
      if (_equipmentCriticalPercent > 0) '爆发$_equipmentCriticalPercent%',
      if (_qualityForSlot('back') > 0) '本局道具$_maxItemUsesPerBattle次',
    ];
    return effects.join(' · ');
  }

  @override
  void initState() {
    super.initState();
    // 猫眼石每场最多 3 次完全由当前战斗页本地计数；后端只负责扣库存。
    _battleRetryCount = 0;
    _battleEnemies = (widget.enemies.isEmpty
            ? <YoranBattleEnemy>[
                YoranBattleEnemy(
                  name: widget.enemyName,
                  portrait: widget.enemyPortrait,
                ),
              ]
            : widget.enemies)
        .take(5)
        .toList(growable: false);
    _battleItems = widget.items
        .map(YoranBattleItem.fromState)
        .whereType<YoranBattleItem>()
        .toList(growable: false);
    _playerEquipment = widget.equipment
        .map(YoranBattleEquipment.fromState)
        .whereType<YoranBattleEquipment>()
        .toList(growable: false);
    _battleCompanions = widget.companions.take(3).toList(growable: false);
    _selectedCompanionId =
        _battleCompanions.isEmpty ? null : _battleCompanions.first.id;
    _availableSkillsCache = _collectAvailableSkills();

    final upperQuality = _qualityForSlot('upper');
    final faceQuality = _qualityForSlot('face');
    final handheldQuality = _qualityForSlot('handheld');
    final lowerQuality = _qualityForSlot('lower');
    final backQuality = _qualityForSlot('back');
    final upperEnhancement = _enhancementForSlot('upper');
    final faceEnhancement = _enhancementForSlot('face');
    final handheldEnhancement = _enhancementForSlot('handheld');
    final lowerEnhancement = _enhancementForSlot('lower');
    final headEnhancement = _enhancementForSlot('head');
    final feetEnhancement = _enhancementForSlot('feet');
    final backEnhancement = _enhancementForSlot('back');
    final accessoryEnhancementTotal = _accessoryEnhancementTotal();
    final hpAffix = _equipmentAffixTotal('max_hp_percent', cap: 40);
    final energyAffix = _equipmentAffixTotal('max_energy_percent', cap: 40);
    final attackAffix = _equipmentAffixTotal('attack_percent', cap: 40);
    final defenseAffix = _equipmentAffixTotal('defense_percent', cap: 15);
    final hitAffix = _equipmentAffixTotal('hit_percent', cap: 24);
    final dodgeAffix = _equipmentAffixTotal('dodge_percent', cap: 16);
    final criticalAffix = _equipmentAffixTotal('critical_percent', cap: 24);

    // 强化最高+10；成功率由后端结算。攻击/生命/精力每级+3%；其余主属性采用较小增幅并继续受原硬上限约束。
    _playerMaxHp = (widget.playerBaseHp *
            (1 + upperQuality * .10 + upperEnhancement * .03 + hpAffix / 100))
        .round();
    _playerMaxQi = (_baseMaxQi *
            (1 + faceQuality * .10 + faceEnhancement * .03 + energyAffix / 100))
        .round();
    _equipmentAttackMultiplier = 1 +
        handheldQuality * .10 +
        handheldEnhancement * .03 +
        attackAffix / 100;
    // 下装强化每级额外1%减伤；总减伤仍封顶65%。
    final defenseReduction = (lowerQuality * .05 +
            lowerEnhancement * .01 +
            defenseAffix / 100)
        .clamp(0.0, .65)
        .toDouble();
    _equipmentDefenseMultiplier = 1 - defenseReduction;
    // 头部强化每级+1%装备命中，仍封顶45%。
    _equipmentHitPercent = (_qualityForSlot('head') * 3 +
            headEnhancement +
            hitAffix)
        .clamp(0, 45)
        .toInt();
    // 足部强化每2级+1%装备闪避，+10共+5%，仍封顶25%。
    _equipmentDodgePercent = (_qualityForSlot('feet') +
            (feetEnhancement ~/ 2) +
            dodgeAffix)
        .clamp(0, 25)
        .toInt();
    // 饰品强化总等级每约3.33级提供1%暴击；三件+10合计+9%，最终仍封顶50%。
    final accessoryEnhancementCritical =
        (accessoryEnhancementTotal * .30).round();
    _equipmentCriticalPercent = (_accessoryQualityTotal() +
            accessoryEnhancementCritical +
            criticalAffix)
        .clamp(0, 50)
        .toInt();
    // 背包+5/+10各额外增加1次道具使用；整场战斗共享次数。
    _maxItemUsesPerBattle = 2 + backQuality + (backEnhancement ~/ 5);
    _playerHp = _initialHp;
    _playerQi = (_playerMaxQi * .40).round();
    for (final item in _battleItems) {
      _itemCounts[item.id] = item.quantity;
    }
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150), // 入场动画：短促的黑白斜切过场
    )..addStatusListener((status) {
        if (status != AnimationStatus.completed || !mounted) return;
        setState(() {
          _entranceVisible = false;
          _busy = false;
          _activeCategory = _BattleCommandCategory.skills; 
        });
      });
    _playerAttackController = _controller(440);
    _enemyAttackController = _controller(480);
    _playerDamageController = _controller(420);
    _enemyDamageController = _controller(420);
    _enemyDodgeController = _controller(440);
    _playerDodgeController = _controller(440);
    _playerHealController = _controller(720);
    _playerRestController = _controller(900);
    _playerGuardController = _controller(520);
    _playerGuardImpactController = _controller(460);
    _combatTextController = _controller(760);
    _companionAssistController = _controller(1080)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() {
            _activeAssistCompanion = null;
            _activeAssistSkill = null;
          });
        }
      });
    _skillVfxController = _controller(1200)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() {
            _activeSkillVfx = null;
            _castingCompanion = null;
          });
        }
      });
    _playerBreathController = _controller(3900)
      ..value = .18
      ..repeat(reverse: true);
    _enemyBreathController = _controller(4400)
      ..value = .62
      ..repeat(reverse: true);
    _resetBattle(startEntrance: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_companionImagesPrecacheStarted) return;
    _companionImagesPrecacheStarted = true;
    // 兼容直接 showYoranBattlePage 的入口：没有战前 loader 时，
    // 也会在战斗页第一次拿到 MediaQuery 后立刻预热援助角色图片。
    unawaited(_precacheCompanionBattleImages(context, _battleCompanions));
  }

  AnimationController _controller(int milliseconds) => AnimationController(
        vsync: this,
        duration: Duration(milliseconds: milliseconds),
      );

  @override
  void didUpdateWidget(covariant YoranBattlePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.skills, widget.skills)) {
      _availableSkillsCache = _collectAvailableSkills();
    }
  }

  @override
  void dispose() {
    _entranceController.dispose();
    _playerAttackController.dispose();
    _enemyAttackController.dispose();
    _playerDamageController.dispose();
    _enemyDamageController.dispose();
    _enemyDodgeController.dispose();
    _playerDodgeController.dispose();
    _playerHealController.dispose();
    _playerRestController.dispose();
    _playerGuardController.dispose();
    _playerGuardImpactController.dispose();
    _combatTextController.dispose();
    _companionAssistController.dispose();
    _skillVfxController.dispose();

    _playerBreathController.dispose();
    _enemyBreathController.dispose();
    _logController.dispose();
    _logRevision.dispose();
    super.dispose();
  }

  void _toggleCategory(_BattleCommandCategory category) {
    if (!_canAct) return;
    if (_activeCategory == category) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _activeCategory = category;
      _selectedSkillName = null;
      _selectedItemId = null;
    });
  }


  // 渲染技能卡片
  final _handKey = GlobalKey<_BattleCardHandState>();

  Widget _buildSkillCards({bool compact = false, bool portrait = false}) {
    final hand = LayoutBuilder(builder: (_, box) => _buildHand(
      compact,
      fixedFan: !portrait && _BattleCardHand.fits(_availableSkills.length, compact, box.maxWidth),
    ));
    if (!portrait || _availableSkills.length < 4) return hand;
    return Stack(alignment: Alignment.topRight, children: [
      SizedBox.expand(child: hand),
      IconButton.filledTonal(
        tooltip: '切换技能',
        style: IconButton.styleFrom(backgroundColor: const Color(0xbf191a1e), foregroundColor: Colors.white),
        onPressed: _canAct ? () => _handKey.currentState?.nextSkill() : null,
        icon: const Icon(Icons.chevron_right),
      ),
    ]);
  }

  Widget _buildHand(bool compact, {required bool fixedFan}) {
    return _BattleCardHand(
      key: _handKey,
      fixedFan: fixedFan,
      compact: compact,
      skills: _availableSkills,
      cooldowns: _skillCooldowns,
      playerQi: _playerQi,
      maxQi: _playerMaxQi,
      playerHp: _playerHp,
      enabled: _canAct,
      selectedSkillName: _selectedSkillName,
      onSkillSelected: (name) {
        if (!_canAct) return;
        setState(() {
          if (_selectedSkillName == name) {
            _selectedSkillName = null;
          } else {
            _selectedSkillName = name;
            _selectedItemId = null;
          }
        });
        unawaited(HapticFeedback.selectionClick());
      },
      onSkillQuickCast: (name) {
        if (!_canUseSkill(name)) return;
        if (mounted) {
          setState(() {
            _draggingSkillName = null;
            _selectedSkillName = null;
            _selectedItemId = null;
          });
        }
        unawaited(HapticFeedback.mediumImpact());
        unawaited(_useSkill(name));
      },
      onDragStateChanged: (name, ready) {
        if (!mounted) return;
        setState(() {
          // 拖拽和“选择技能”彻底解耦：任意可用卡都能直接上滑释放。
          _draggingSkillName = name;
          _dragReady = ready;
          if (name != null) _selectedItemId = null;
        });
      },
    );
  }

  YoranBattleCompanion? get _currentSupport => _battleCompanions
      .where((c) => c.id == _selectedCompanionId).firstOrNull;

  bool _assistReady(YoranBattleSkill skill) =>
      _canAct && _activeCategory == _BattleCommandCategory.companions &&
      !_companionAssistUsedThisRound && !_usedCompanionSkillIds.contains(skill.id) &&
      (_currentSupport?.skills.contains(skill) ?? false);

  void _castAssist(YoranBattleSkill skill) {
    final party = _currentSupport;
    if (party == null || !_assistReady(skill)) return;
    setState(() => _draggingSkillName = null);
    unawaited(_useCompanionSkill(party, skill));
  }

  Widget _assistHand(bool compact) {
    final party = _currentSupport;
    if (party == null || party.skills.isEmpty) {
      return const Center(child: Text('暂无援助技能', style: TextStyle(color: Colors.white70)));
    }
    YoranBattleSkill resolve(String id) => party.skills.firstWhere((skill) => skill.id == id);
    return TweenAnimationBuilder<double>(
      key: ValueKey('assist-entry-${party.id}'),
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 240),
      curve: Curves.easeOutCubic,
      builder: (_, value, child) => FractionalTranslation(
        translation: Offset(.36 * (1 - value), 0),
        child: Opacity(opacity: .2 + .8 * value, child: child),
      ),
      child: LayoutBuilder(builder: (_, box) => _BattleCardHand(
      key: ValueKey('assist_${party.id}'),
      skills: party.skills,
      compact: compact,
      fixedFan: _BattleCardHand.fits(party.skills.length, compact, box.maxWidth),
      assistStatus: (skill) => _usedCompanionSkillIds.contains(skill.id) ? '已使用'
          : _companionAssistUsedThisRound ? '本回合已援助' : '援助 · 限一次',
      assistReady: _assistReady,
      enabled: _canAct,
      cooldowns: const {},
      playerQi: _playerQi, maxQi: _playerMaxQi, playerHp: _playerHp,
      selectedSkillName: _selectedCompanionSkillId,
      onSkillSelected: (id) {
        final skill = resolve(id);
        if (!_assistReady(skill)) {
          _showCompanionUnavailableMessage(used: _usedCompanionSkillIds.contains(id));
          return;
        }
        setState(() => _selectedCompanionSkillId = id);
        unawaited(HapticFeedback.selectionClick());
      },
      onSkillQuickCast: (id) => _castAssist(resolve(id)),
      onDragStateChanged: (id, ready) {
        if (mounted) setState(() {
          _draggingSkillName = id;
          _dragReady = ready;
        });
      },
    )),
    );
  }

  Widget _itemOrders(bool short) {
    final count = _battleItems.length;
    if (count == 0)
      return Center(
        child: Text(
          '暂无可用道具',
          style: const TextStyle(color: Colors.white60, fontSize: 12),
        ),
      );
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(
        dragDevices: {
          PointerDeviceKind.mouse,
          PointerDeviceKind.touch,
          PointerDeviceKind.trackpad,
          PointerDeviceKind.stylus,
        },
      ),
      child: ListView.builder(
        key: const ValueKey('items'),
        scrollDirection: Axis.horizontal,
        itemExtent: short ? 108 : 124,
        itemCount: count,
        itemBuilder: (_, i) {
          final item = _battleItems[i];
          final qty = _itemCounts[item.id] ?? 0;
          final locked = qty <= 0;
          final selected = _selectedItemId == item.id;
          final color = locked
              ? Colors.white38
              : selected
              ? _BattleColors.accent
              : _BattleColors.text;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (!_canAct) return;
              if (locked) {

                return;
              }
              setState(() {
                _selectedItemId = selected ? null : item.id;
                _selectedCompanionSkillId = null;
              });
              unawaited(HapticFeedback.selectionClick());
            },
            child: Container(
              decoration: BoxDecoration(
                gradient: selected
                    ? const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x40ffcf7b), Colors.transparent],
                      )
                    : null,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                    Icon(
                      item.restoresHp
                          ? Icons.favorite_outline
                          : Icons.bolt_outlined,
                      color: color,
                      size: short ? 20 : 26,
                    ),
                  Text(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: short ? 12 : 14, color: color),
                  ),
                  Text(
                    '剩余 $qty',
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: short ? 10 : 11,
                      color: Colors.white60,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showCompanionUnavailableMessage({required bool used}) {
    final String message;
    if (used) {
      message = '该援助技能本场已经使用过了';
    } else if (_companionAssistUsedThisRound) {
      message = '本回合援助已使用 · 下一回合可再次援助';
    } else if (!_canAct) {
      message = '当前行动正在结算，请稍候';
    } else {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        duration: const Duration(milliseconds: 1500),
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xEE111317),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
          side: BorderSide(color: _BattleColors.borderBright),
        ),
        margin: const EdgeInsets.fromLTRB(18, 0, 18, 18),
      ),
    );
  }


  MapEntry<YoranBattleCompanion, YoranBattleSkill>? _selectedCompanionSkill() {
    final selectedId = _selectedCompanionSkillId;
    if (selectedId == null) return null;
    for (final companion in _battleCompanions) {
      if (companion.id != _selectedCompanionId) continue;
      for (final skill in companion.skills) {
        if (skill.id == selectedId) {
          return MapEntry<YoranBattleCompanion, YoranBattleSkill>(companion, skill);
        }
      }
    }
    return null;
  }

  Future<void> _useCompanionSkill(
    YoranBattleCompanion companion,
    YoranBattleSkill skill,
  ) async {
    if (!_canAct ||
        _companionAssistUsedThisRound ||
        _usedCompanionSkillIds.contains(skill.id)) return;
    setState(() {
      _busy = true;
      _usedCompanionSkillIds.add(skill.id);
      _companionAssistUsedThisRound = true;
      _selectedCompanionSkillId = null;
      _activeAssistCompanion = companion;
      _activeAssistSkill = skill;
    });
    unawaited(HapticFeedback.mediumImpact());
    // Companion assist and skill VFX play sequentially: finish assist first,
    // then start VFX so the assist overlay cannot cover the skill effect.
    try {
      await _companionAssistController.forward(from: 0).orCancel;
    } catch (_) {
      return;
    }
    if (!mounted) return;
    if (!await _advanceCompanionSkillToImpact(companion, skill)) return;

    final starMultiplier = companion.skillEffectMultiplier;
    final rolledDamage = _rollSkillDamage(
      skill,
      effectMultiplier: starMultiplier,
    );
    // 援助共享装备威力和装备暴击率。
    // HP / SP 上限不在这里额外继承，治疗与回能仍按原有规则结算。
    final companionCritical = rolledDamage > 0 &&
        _equipmentCriticalPercent > 0 &&
        _random.nextInt(100) < _equipmentCriticalPercent;
    final exposePercent = _activeExposePercent;
    final companionDamageBeforeScale =
        companionCritical ? (rolledDamage * 1.6).round() : rolledDamage;
    final actualDamage = math.min(
      _enemyHp,
      _directDamage(companionDamageBeforeScale, exposePercent),
    );
    final directHeal = _skillHealAmount(
      skill,
      _playerMaxHp,
      effectMultiplier: starMultiplier,
    );
    final recovered = math.min(
      directHeal + (actualDamage * skill.lifestealPercent / 100).round(),
      _playerMaxHp - _playerHp,
    );
    final energyGain = _skillEnergyGain(
      skill,
      _playerMaxQi,
      effectMultiplier: starMultiplier,
    );
    final beforeQi = _playerQi;
    if (actualDamage > 0) {
      if (!await _performSkillHitStop(
        skill,
        critical: companionCritical,
        stopPlayerAttack: false,
      )) return;
    }
    setState(() {
      _enemyHp = _clampEnemyHp(_enemyHp - actualDamage);
      _playerHp = _clampPlayerHp(_playerHp + recovered);
      _playerQi = _clampPlayerQi(_playerQi + energyGain);
      final burnBase = _skillBurnBaseDamage(
        skill,
        effectMultiplier: starMultiplier,
      );
      if (skill.burnTurns > 0 && burnBase > 0) {
        _mergeBattleDot(
          _enemyDots,
          kind: skill.dotStatusKind,
          damage: _scalePlayerDamage(burnBase),
          turns: skill.burnTurns,
        );
      }
      if (skill.guarding) {
        _playerGuarding = true;
        _playerGuardReductionPercent = math.max(
          _playerGuardReductionPercent,
          skill.guardReductionPercent,
        );
      }
      if (skill.dodging) {
        _playerDodging = true;
        _playerDodgeDifficultyBonus = math.max(
          _playerDodgeDifficultyBonus,
          skill.enemyHitDifficultyBonus,
        );
      }
      _consumeCompanionExpose(actualDamage);
      if (skill.exposes) {
        _enemyExposedTurns = math.max(_enemyExposedTurns, skill.exposeTurns);
        _enemyExposedDefenseReductionPercent = math.max(
          _enemyExposedDefenseReductionPercent,
          skill.exposeDefenseReductionPercent,
        );
      }
      if (skill.nextAttackHitBonus > 0 || skill.nextAttackExtraPowerPercent > 0) {
        _playerNextAttackHitBonus = math.max(
          _playerNextAttackHitBonus,
          skill.nextAttackHitBonus,
        );
        _playerNextAttackExtraPowerPercent = math.max(
          _playerNextAttackExtraPowerPercent,
          (skill.nextAttackExtraPowerPercent * starMultiplier).round(),
        );
      }
      if (skill.stunTurns > 0) {
        _enemyStunnedByCompanion = math.max(_enemyStunnedByCompanion, 1);
      }
      if (skill.counterPowerPercent > 0) {
        final counterPower =
            (skill.counterPowerPercent * starMultiplier).round();
        _companionCounterMin = _powerDamageMin(counterPower);
        _companionCounterMax = _powerDamageMax(counterPower);
        _companionCounterName = companion.name;
      }
    });
    if (actualDamage > 0) {
      unawaited(_enemyDamageController.forward(from: 0));
      _showCombatText(
        '-$actualDamage',
        onEnemy: true,
        color: _BattleColors.player,
        critical: companionCritical,
      );
    }
    if (recovered > 0) unawaited(_playerHealController.forward(from: 0));
    _addLog(
      _BattleLogEntry(
        label: companionCritical
            ? '${companion.name} · ${skill.name} · 暴击'
            : '${companion.name} · ${skill.name}',
        before: '${companion.name}发动${skill.name}',
        emphasis: actualDamage > 0 ? '  ${companionCritical ? '暴击' : '伤害'} $actualDamage' : '',
        meta: <String>[
          '${skill.quality}品',
          if (_equipmentAttackMultiplier > 1.0)
            '装备威力×${_equipmentAttackMultiplier.toStringAsFixed(2)}',
          if (_equipmentCriticalPercent > 0)
            '援助暴击${_equipmentCriticalPercent}%',
          if (companion.star > 0) '星级+${companion.skillEffectPercent - 100}%',
          if (actualDamage > 0 && exposePercent > 0) '破绽+$exposePercent%',
          if (actualDamage > 0) '伤害$actualDamage',
          if (recovered > 0) '生命+$recovered',
          if (_playerQi > beforeQi) '精力+${_playerQi - beforeQi}',
          '本场剩余${_battleCompanions.fold<int>(0, (sum, item) => sum + item.skills.where((candidate) => !_usedCompanionSkillIds.contains(candidate.id)).length)}个援战技能',
        ].join(' · '),
        tone: _BattleLogTone.success,
      ),
    );
    if (!await _pause(390)) return;
    if (_enemyHp <= 0) {
      await _finishVictory();
      return;
    }
    if (!await _finishShot()) return;
    if (mounted) {
      setState(() {
        _busy = false;
        _activeCategory = _BattleCommandCategory.skills;
      });
    }
  }

  int _d20() => 1 + _random.nextInt(20);

  int _clampPlayerHp(int value) => value.clamp(0, _playerMaxHp).toInt();

  int _clampEnemyHp(int value) => value.clamp(0, _enemyMaxHp).toInt();

  int _clampPlayerQi(int value) => value.clamp(0, _playerMaxQi).toInt();

  int _clampEnemyQi(int value) => value.clamp(0, 100).toInt();

  int get _initialHp => math.max(1, (_playerMaxHp * widget.healthPercent / 100).round());

  double get _remainingHealth => _playerHp == _initialHp
      ? widget.healthPercent
      : 100 * _playerHp / _playerMaxHp;

  int _scalePlayerDamage(int value) {
    if (value <= 0) return 0;
    return math.max(
      1,
      (value * _playerDamageMultiplier * _equipmentAttackMultiplier *
          (widget.healthPercent < 15 ? .7 : widget.healthPercent < 40 ? .85 : 1)).round(),
    );
  }

  int _scaleOpponentDamage(int value) {
    if (value <= 0) return 0;
    return math.max(
      1,
      (value * _opponentDamageMultiplier * _equipmentDefenseMultiplier).round(),
    );
  }

  int _rollBetween(int min, int max) =>
      min + _random.nextInt(math.max(1, max - min + 1));

  int _rollPowerDamage(int powerPercent, {double effectMultiplier = 1.0}) {
    if (powerPercent <= 0) return 0;
    final variance = 1 - _skillDamageVariance +
        _random.nextDouble() * (_skillDamageVariance * 2);
    return math.max(
      1,
      (_baseSkillPower * (powerPercent / 100) * effectMultiplier * variance)
          .round(),
    );
  }

  int _powerDamageMin(int powerPercent, {double effectMultiplier = 1.0}) {
    if (powerPercent <= 0) return 0;
    return math.max(
      1,
      (_baseSkillPower * (powerPercent / 100) * effectMultiplier *
              (1 - _skillDamageVariance))
          .round(),
    );
  }

  int _powerDamageMax(int powerPercent, {double effectMultiplier = 1.0}) {
    if (powerPercent <= 0) return 0;
    return math.max(
      1,
      (_baseSkillPower * (powerPercent / 100) * effectMultiplier *
              (1 + _skillDamageVariance))
          .round(),
    );
  }

  int _rollSkillDamage(YoranBattleSkill skill, {double effectMultiplier = 1.0}) {
    return _rollPowerDamage(
      skill.powerPercent,
      effectMultiplier: effectMultiplier,
    );
  }

  int _percentAmount(int maximum, int percent, {double effectMultiplier = 1.0}) {
    if (maximum <= 0 || percent <= 0) return 0;
    return math.max(
      1,
      (maximum * (percent / 100) * effectMultiplier).round(),
    );
  }

  int _skillHealAmount(
    YoranBattleSkill skill,
    int maximum, {
    double effectMultiplier = 1.0,
  }) {
    return _percentAmount(
      maximum,
      skill.healMaxHpPercent,
      effectMultiplier: effectMultiplier,
    );
  }

  int _skillEnergyGain(
    YoranBattleSkill skill,
    int maximum, {
    double effectMultiplier = 1.0,
  }) {
    return _percentAmount(
      maximum,
      skill.energyMaxQiPercent,
      effectMultiplier: effectMultiplier,
    );
  }

  int _skillBurnBaseDamage(
    YoranBattleSkill skill, {
    double effectMultiplier = 1.0,
  }) {
    return _rollPowerDamage(
      skill.burnPowerPercent,
      effectMultiplier: effectMultiplier,
    );
  }

  int get _activeExposePercent => _enemyExposedTurns > 0
      ? _enemyExposedDefenseReductionPercent.clamp(0, 40).toInt()
      : 0;

  // 主角直伤、援战直伤和反击共享破绽倍率，持续伤害不消耗破绽。
  int _directDamage(int base, int exposePercent) {
    final scaled = _scalePlayerDamage(base);
    return (scaled * (100 + exposePercent.clamp(0, 40)) / 100).round();
  }

  void _consumeCompanionExpose(int damage) {
    if (damage > 0 && _enemyExposedTurns > 0) {
      _enemyExposedTurns = 0;
      _enemyExposedDefenseReductionPercent = 0;
    }
  }

  String _modifierLabel(int value, String label) {
    if (value == 0) return '';
    return ' ${value > 0 ? '+' : ''}$value$label';
  }

  // 战斗场景中的状态提示只展示真实生效的状态。
  // 不展示 guard / dodge 等敌方意图，也不显示状态名称或文字说明。
  // 不同 DOT 可并存；视觉仅显示图标 + 对应状态色 + 1~3 个回合圆点。
  List<_BattleEffectStatusVisual> get _enemyVisibleStatuses {
    final statuses = <_BattleEffectStatusVisual>[];
    if (_enemyStunnedByCompanion > 0) {
      statuses.add(
        _BattleEffectStatusVisual(
          kind: 'stun',
          color: _battleStatusColor('stun'),
          turns: _enemyStunnedByCompanion,
        ),
      );
    }
    final dotKinds = _enemyDots.keys.toList(growable: false)
      ..sort((a, b) => _battleDotOrder(a).compareTo(_battleDotOrder(b)));
    for (final kind in dotKinds) {
      final dot = _enemyDots[kind];
      if (dot == null || dot.turns <= 0 || dot.damage <= 0) continue;
      statuses.add(
        _BattleEffectStatusVisual(
          kind: kind,
          color: _battleStatusColor(kind),
          turns: dot.turns,
        ),
      );
    }
    if (_enemyExposedTurns > 0) {
      statuses.add(
        _BattleEffectStatusVisual(
          kind: 'expose',
          color: _battleStatusColor('expose'),
          turns: _enemyExposedTurns,
        ),
      );
    }
    return statuses;
  }

  List<_BattleEffectStatusVisual> get _playerVisibleStatuses {
    final statuses = <_BattleEffectStatusVisual>[];
    if (_playerStunnedTurns > 0) {
      statuses.add(
        _BattleEffectStatusVisual(
          kind: 'stun',
          color: _battleStatusColor('stun'),
          turns: _playerStunnedTurns,
        ),
      );
    }
    final dotKinds = _playerDots.keys.toList(growable: false)
      ..sort((a, b) => _battleDotOrder(a).compareTo(_battleDotOrder(b)));
    for (final kind in dotKinds) {
      final dot = _playerDots[kind];
      if (dot == null || dot.turns <= 0 || dot.damage <= 0) continue;
      statuses.add(
        _BattleEffectStatusVisual(
          kind: kind,
          color: _battleStatusColor(kind),
          turns: dot.turns,
        ),
      );
    }
    return statuses;
  }

  List<YoranBattleSkill> _collectAvailableSkills() {
    final skillsByName = <String, YoranBattleSkill>{};
    for (final skill in yoranBaseBattleSkills) {
      skillsByName[skill.name.trim()] = skill;
    }
    for (final skill in widget.skills) {
      final name = skill.name.trim();
      if (name.isNotEmpty && !skillsByName.containsKey(name)) {
        skillsByName[name] = skill;
      }
    }
    return skillsByName.values.toList(growable: false);
  }

  List<YoranBattleSkill> get _availableSkills => _availableSkillsCache;

  YoranBattleSkill _skillFor(String rawName) {
    final name = rawName.trim();
    for (final skill in _availableSkills) {
      if (skill.name.trim() == name) return skill;
    }
    for (final skill in yoranDefaultBattleSkills) {
      if (skill.name == name) return skill;
    }
    return YoranBattleSkill(
      name: name.isEmpty ? '技能攻击' : name,
      detail: '暂无技能描述',
      quality: 3,
      powerPercent: 120,
      hitBonus: 4,
      energyCost: 12,
      cooldown: 1,
    );
  }

  int _cooldownFor(String skillName) => _skillCooldowns[skillName] ?? 0;

  bool _canUseSkill(String skillName) {
    final skill = _skillFor(skillName);
    return _canAct &&
        (!skill.resting || _playerQi < _playerMaxQi) &&
        _playerQi >= skill.energyCost &&
        (skill.canSelfKill || _playerHp > skill.healthCost) &&
        _cooldownFor(skill.name) <= 0;
  }

  void _tickSkillCooldowns() {
    for (final name in _skillCooldowns.keys.toList(growable: false)) {
      final next = (_skillCooldowns[name] ?? 0) - 1;
      if (next <= 0) {
        _skillCooldowns.remove(name);
      } else {
        _skillCooldowns[name] = next;
      }
    }
  }

  void _tickEnemySkillCooldowns() {
    for (final name in _enemySkillCooldowns.keys.toList(growable: false)) {
      final next = (_enemySkillCooldowns[name] ?? 0) - 1;
      if (next <= 0) {
        _enemySkillCooldowns.remove(name);
      } else {
        _enemySkillCooldowns[name] = next;
      }
    }
  }

  bool _enemySkillWouldBeUseful(YoranBattleSkill skill) {
    final hpMissing = math.max(0, _enemyMaxHp - _enemyHp);
    final qiMissing = math.max(0, 100 - _enemyQi);
    final hasHealing = skill.healMaxHpPercent > 0;
    final hasEnergyRestore = skill.energyMaxQiPercent > 0 || skill.resting;
    final hasDefense = skill.guarding || skill.dodging;
    final hasNextAttackBuff =
        skill.nextAttackHitBonus > 0 || skill.nextAttackExtraPowerPercent > 0;
    final hasSupportedOffense = skill.powerPercent > 0 ||
        (skill.burnTurns > 0 && skill.burnPowerPercent > 0) ||
        skill.stunTurns > 0;

    // 敌方 AI 不再浪费资源做“看起来行动了、实际上没有收益”的技能。
    // 满血不纯治疗，满精力不纯回能；未被前端实现的纯自用效果也不选。
    if (skill.isSelfAction) {
      if (hasDefense) return true;
      if (hasHealing && hpMissing > 0) return true;
      if (hasEnergyRestore && qiMissing > 0) return true;
      if (hasNextAttackBuff &&
          (_enemyNextAttackHitBonus <= 0 && _enemyNextAttackExtraPowerPercent <= 0)) {
        return true;
      }
      return false;
    }
    return hasSupportedOffense;
  }

  double _enemySkillScore(YoranBattleSkill skill) {
    final hpRatio = _enemyHp / math.max(1, _enemyMaxHp);
    final playerHpRatio = _playerHp / math.max(1, _playerMaxHp);
    final hpMissing = math.max(0, _enemyMaxHp - _enemyHp);
    final qiMissing = math.max(0, 100 - _enemyQi);
    var score = 0.0;

    if (!skill.isSelfAction) {
      score += skill.powerPercent * 1.25;
      score += skill.burnPowerPercent * skill.burnTurns * .70;
      if (skill.stunTurns > 0) score += 105;
      if (playerHpRatio < .35 && skill.powerPercent > 0) {
        score += 40 + skill.powerPercent * .30;
      }
      if (skill.lifestealPercent > 0 && hpMissing > 0) {
        score += skill.lifestealPercent * (1 - hpRatio) * .65;
      }
    }

    if (skill.healMaxHpPercent > 0 && hpMissing > 0) {
      final expectedHeal = math.min(
        hpMissing,
        _percentAmount(_enemyMaxHp, skill.healMaxHpPercent),
      );
      score += expectedHeal / math.max(1, _enemyMaxHp) *
          (hpRatio < .35 ? 270 : 165);
    }

    if ((skill.energyMaxQiPercent > 0 || skill.resting) && qiMissing > 0) {
      final expectedEnergy = math.min(
        qiMissing,
        _percentAmount(100, skill.energyMaxQiPercent),
      );
      score += expectedEnergy * 1.35;
      if (_enemyQi < 25) score += 42;
    }

    if (skill.guarding) score += 34 + (1 - hpRatio) * 72;
    if (skill.dodging) score += 30 + (1 - hpRatio) * 58;
    if (skill.nextAttackHitBonus > 0 || skill.nextAttackExtraPowerPercent > 0) {
      score += skill.nextAttackHitBonus * 18 +
          skill.nextAttackExtraPowerPercent * .75;
    }
    score -= skill.energyCost * .55;
    return score;
  }

  YoranBattleSkill _pickEnemySkill(List<YoranBattleSkill> skills) {
    final ranked = List<YoranBattleSkill>.from(skills)
      ..sort((a, b) => _enemySkillScore(b).compareTo(_enemySkillScore(a)));
    if (ranked.length == 1) return ranked.first;

    final best = ranked[0];
    final second = ranked[1];
    final bestScore = math.max(1.0, _enemySkillScore(best));
    final secondScore = _enemySkillScore(second);
    // 大多数时候选最优解，少量选择接近最优的第二方案，避免 AI 机械重复。
    if (secondScore >= bestScore * .72 && _random.nextInt(100) < 22) {
      return second;
    }
    return best;
  }

  void _chooseNextEnemyIntent() {
    final availableSkills = _currentEnemy.skills.where((skill) {
      final cooldown = _enemySkillCooldowns[skill.name] ?? 0;
      return cooldown <= 0 &&
          _enemyQi >= skill.energyCost &&
          (skill.canSelfKill || _enemyHp > skill.healthCost) &&
          _enemySkillWouldBeUseful(skill);
    }).toList(growable: false);

    if (availableSkills.isNotEmpty) {
      final selected = _pickEnemySkill(availableSkills);
      final score = _enemySkillScore(selected);
      final useSkillChance = score >= 160
          ? 92
          : score >= 95
              ? 86
              : 78;
      if (_random.nextInt(100) < useSkillChance) {
        _enemyIntentSkill = selected;
        _enemyIntent = _EnemyIntentKind.skill;
        return;
      }
    }

    _enemyIntentSkill = null;
    final hpRatio = _enemyHp / math.max(1, _enemyMaxHp);
    final missingHp = math.max(0, _enemyMaxHp - _enemyHp);
    final recoverThreshold =
        math.max(6, (_enemyMaxHp * .06).round()).toInt();
    final canRecover = missingHp >= recoverThreshold;
    final roll = _random.nextInt(100);

    // 没有技能可用时也优先保持压迫感：重击占比提高；防御/恢复都不再是空回合。
    if (hpRatio < .42 && canRecover && roll < 14) {
      _enemyIntent = _EnemyIntentKind.recover;
    } else if (roll < 34) {
      _enemyIntent = _EnemyIntentKind.claw;
    } else if (roll < 76) {
      _enemyIntent = _EnemyIntentKind.heavy;
    } else if (roll < 90) {
      _enemyIntent = _EnemyIntentKind.guard;
    } else if (canRecover && hpRatio < .72) {
      _enemyIntent = _EnemyIntentKind.recover;
    } else {
      _enemyIntent = _EnemyIntentKind.heavy;
    }
  }

  Future<bool> _pause(int milliseconds) async {
    await Future<void>.delayed(Duration(milliseconds: milliseconds));
    return mounted;
  }

  Future<void> _evictUnusedBattleImage(String source) async {
    final path = source.trim();
    if (path.isEmpty) return;
    try {
      final ImageProvider provider =
          path.startsWith('http://') || path.startsWith('https://')
              ? NetworkImage(path)
              : AssetImage(path);
      await provider.evict();
    } catch (_) {
      // 图片缓存清理失败不应影响战斗流程。
    }
  }

  void _resetBattle({bool startEntrance = false}) {
    if (!_playerBreathController.isAnimating) {
      unawaited(_playerBreathController.repeat(reverse: true));
    }
    if (!_enemyBreathController.isAnimating) {
      unawaited(_enemyBreathController.repeat(reverse: true));
    }
    _playerHp = _initialHp;
    _enemyIndex = 0;
    _enemyHp = _enemyStartingHp;
    _selectedSkillName = null;
    _draggingSkillName = null;
    _selectedItemId = null;
    _selectedCompanionId =
        _battleCompanions.isEmpty ? null : _battleCompanions.first.id;
    _selectedCompanionSkillId = null;
    _activeAssistCompanion = null;
    _activeAssistSkill = null;
    _activeSkillVfx = null;
    _castingCompanion = null;
    _skillVfxController.reset();
    _companionAssistController.reset();
    _usedCompanionSkillIds.clear();
    _companionAssistUsedThisRound = false;
    _enemyStunnedByCompanion = 0;
    _companionCounterMin = 0;
    _companionCounterMax = 0;
    _companionCounterName = '';
    _itemCounts.clear();
    for (final item in _battleItems) {
      _itemCounts[item.id] = item.quantity;
    }
    _consumedItemCounts.clear();
    _itemUsesThisBattle = 0;
    _settlingItems = false;
    _settlementAccepted = false;
    _battleSettlement = const <String, dynamic>{};
    _settlementError = '';
    _playerQi = (_playerMaxQi * .40).round();
    _enemyQi = _enemyStartingQi;
    _enemyDots.clear();
    _playerDots.clear();
    _playerStunnedTurns = 0;
    _enemyExposedTurns = 0;
    _enemyExposedDefenseReductionPercent = 0;
    _playerNextAttackHitBonus = 0;
    _playerNextAttackExtraPowerPercent = 0;
    _enemyNextAttackHitBonus = 0;
    _enemyNextAttackExtraPowerPercent = 0;
    _round = 1;
    _playerGuarding = false;
    _playerDodging = false;
    _playerGuardReductionPercent = 0;
    _playerDodgeDifficultyBonus = 0;
    _enemyIntent = _EnemyIntentKind.claw;
    _enemyIntentSkill = null;
    _playerDamageCritical = false;
    _enemyDamageCritical = false;
    _skillCooldowns.clear();
    _enemySkillCooldowns.clear();
    _outcome = null;
    _busy = startEntrance;
    _entranceVisible = startEntrance;
    
    _activeCategory = _BattleCommandCategory.skills;
    
    _chooseNextEnemyIntent();
    _logs
      ..clear()
      ..add(
        _BattleLogEntry(
          label: '遭遇',
          before: '你遭遇了【$_enemyName】。对方已经摆出战斗姿态。',
          // 战斗 HUD 不再展示场景名称，遭遇日志也保持纯战斗信息。
          meta: '遭遇战',
          ),
      )
      ..addAll(
        <_BattleLogEntry>[
          if (_equipmentEffectSummary.isNotEmpty)
            _BattleLogEntry(
              label: '装备生效',
              before: '已载入${_playerEquipment.length}件穿戴装备。',
              meta: _equipmentEffectSummary,
              tone: _BattleLogTone.success,
            ),
          if (_currentEnemy.difficultyLabel.trim().isNotEmpty)
            _BattleLogEntry(
              label: '战力判定',
              before: <String>[
                _currentEnemy.difficultyLabel.trim(),
                if (_currentEnemy.realm.trim().isNotEmpty)
                  '对手境界：${_currentEnemy.realm.trim()}',
                if (_currentEnemy.condition.trim().isNotEmpty &&
                    _currentEnemy.condition.trim() != '正常')
                  '当前状态：${_currentEnemy.condition.trim()}',
              ].join(' · '),
              meta: _currentEnemy.openingEstimate.trim().isNotEmpty
                  ? _currentEnemy.openingEstimate.trim()
                  : '后端中立裁判 · 不进行玩家保护',
              tone: _currentEnemy.allowInstantDefeat
                  ? _BattleLogTone.enemy
                  : _BattleLogTone.neutral,
            ),
        ],
      );
    if (startEntrance) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(_entranceController.forward(from: 0));
      });
    } else if (mounted) {
      setState(() {});
    }
    _scrollLogToEnd();
  }

  void _scrollLogToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_logController.hasClients) return;
      unawaited(
        _logController.animateTo(
          _logController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        ),
      );
    });
  }

  void _addLog(_BattleLogEntry entry) {
    if (!mounted) return;
    _logs.add(entry);
    final overflow = _logs.length - _maxBattleLogEntries;
    if (overflow > 0) _logs.removeRange(0, overflow);
    _logRevision.value++;
    _scrollLogToEnd();
  }

  void _showMiss({required bool onEnemy}) {
    _showCombatText('MISS', onEnemy: onEnemy, color: Colors.white);
  }

  void _showCombatText(
    String text, {
    required bool onEnemy,
    required Color color,
    bool critical = false,
  }) {
    if (!mounted) return;
    setState(() {
      _combatText = text;
      _combatTextOnEnemy = onEnemy;
      _combatTextColor = color;
      _combatTextCritical = critical;
    });
    unawaited(_combatTextController.forward(from: 0));
  }


  int _skillVfxDurationMs(YoranBattleSkill skill) =>
      skill.drawing?.playbackMs ?? 1600;

  double _skillVfxImpactProgress(YoranBattleSkill skill) => skill.drawing?.impact ?? .6;

  int _skillHitStopMs(YoranBattleSkill? skill, bool critical) {
    final drawing = skill?.drawing;
    if (drawing == null) return critical ? 94 : 48;
    if (drawing.freezeMs != null) return drawing.freezeMs!;
    return 58 + (drawing.strength * 82).round() + (critical ? 34 : 0);
  }

  void _startSkillVfx(
    YoranBattleSkill skill, {
    required bool hit,
    bool enemy = false,
    YoranBattleCompanion? companion,
  }) {
    if (!skill.hasVfx || !mounted) return;
    final duration = _skillVfxDurationMs(skill);
    _skillVfxController
      ..stop()
      ..duration = Duration(milliseconds: duration)
      ..value = 0;
    setState(() {
      _activeSkillVfx = skill;
      _activeSkillVfxHit = hit;
      _enemyCasting = enemy;
      _castingCompanion = companion;
    });
    unawaited(_skillVfxController.forward());
  }

  Future<bool> _advancePlayerSkillToImpact(
    YoranBattleSkill? skill, {
    required bool hit,
    required bool critical,
  }) async {
    if (skill == null || !skill.hasVfx) {
      _closeStrike = true;
      unawaited(_playerAttackController.forward(from: 0));
      return _pause(198);
    }

    _closeStrike = false;
    _startSkillVfx(skill, hit: hit);
    final duration = _skillVfxDurationMs(skill);
    final impactMs = math.max(198, (duration * _skillVfxImpactProgress(skill)).round());
    const attackLeadMs = 198;
    final chargeMs = math.max(0, impactMs - attackLeadMs);
    if (chargeMs > 0 && !await _pause(chargeMs)) return false;
    unawaited(_playerAttackController.forward(from: 0));
    return _pause(attackLeadMs);
  }

  Future<bool> _advanceCompanionSkillToImpact(
    YoranBattleCompanion companion,
    YoranBattleSkill skill,
  ) async {
    if (!skill.hasVfx) return _pause(260);
    _startSkillVfx(skill, hit: true, companion: companion);
    final duration = _skillVfxDurationMs(skill);
    final impactMs = math.max(260, (duration * _skillVfxImpactProgress(skill)).round());
    return _pause(impactMs);
  }

  Future<bool> _performSkillHitStop(
    YoranBattleSkill? skill, {
    required bool critical,
    bool stopPlayerAttack = true,
  }) async {
    final stopMs = _skillHitStopMs(skill, critical);
    if (stopPlayerAttack && _playerAttackController.isAnimating) {
      _playerAttackController.stop(canceled: false);
      _playerAttackController.value = .45;
    }
    final shouldFreezeVfx = skill != null && skill.hasVfx && _skillVfxController.isAnimating;
    if (shouldFreezeVfx) _holdSkillImpact(skill);

    unawaited(critical ? HapticFeedback.heavyImpact() : HapticFeedback.mediumImpact());
    if (!await _pause(stopMs)) return false;

    if (stopPlayerAttack && _playerAttackController.value < 1) {
      unawaited(_playerAttackController.forward());
    }
    if (shouldFreezeVfx && _skillVfxController.value < 1) {
      unawaited(_skillVfxController.forward());
    }
    return true;
  }

  void _holdSkillImpact(YoranBattleSkill skill) {
    _skillVfxController.stop(canceled: false);
    if (skill.drawing?.shots?.cinema != null && _activeSkillVfx == skill) {
      _skillVfxController.value = _skillVfxImpactProgress(skill);
    }
  }

  Widget _buildSkillVfxOverlay(Size stage, Offset player, Offset enemy) {
    final skill = _activeSkillVfx;
    final drawing = skill?.drawing;
    if (skill == null || drawing == null) return const SizedBox.shrink();
    final caster = _enemyCasting ? enemy : player;
    final target = skill.isSelfAction ? caster : (_enemyCasting ? player : enemy);
    // 保留舞台坐标与技能尺度。两边各留足不对称的安全区和 HUD 空间。
    final screen = MediaQuery.sizeOf(context);
    final dx = math.max(0.0, screen.width - stage.width);
    final dy = math.max(0.0, screen.height - stage.height);
    return Positioned(
      left: -dx, right: -dx, top: -dy, bottom: -dy,
      child: IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: SkillDrawingPainter(drawing, _skillVfxController, caster, target,
                hit: _activeSkillVfxHit, reverse: _enemyCasting, paintBackdrop: false, stageSize: stage),
          ),
        ),
      ),
    );
  }

  Future<void> _useSkill([String skillName = '普通攻击']) async {
    if (!_canAct) return;
    final skill = _skillFor(skillName);
    if (!_canUseSkill(skill.name)) {
      final reason = _cooldownFor(skill.name) > 0
          ? '${skill.name}仍需冷却 ${_cooldownFor(skill.name)} 回合。'
          : skill.resting && _playerQi >= _playerMaxQi
              ? '当前精力已满，无需休整。'
          : _playerQi < skill.energyCost
              ? '精力不足，${skill.name}需要 ${skill.energyCost} 点精力。'
              : '当前生命不足以承担${skill.name}的代价。';
      _addLog(
        _BattleLogEntry(
          label: skill.name,
          before: reason,
          meta: '本回合尚未消耗',
        ),
      );
      return;
    }

    if (skill.isSelfAction) {
      await _useSelfSkill(skill);
      return;
    }

    final exposed = _enemyExposedTurns > 0;
    final exposedDefenseReductionPercent =
        exposed ? _enemyExposedDefenseReductionPercent : 0;
    final nextAttackHitBonus = _playerNextAttackHitBonus;
    final nextAttackExtraPowerPercent = _playerNextAttackExtraPowerPercent;
    final roll = _d20();
    final enemyDodgeBonus = _enemyIntent == _EnemyIntentKind.skill &&
            (_enemyIntentSkill?.dodging ?? false)
        ? _enemyIntentSkill!.enemyHitDifficultyBonus
        : 0;
    final hitDifficulty = 11 + enemyDodgeBonus;
    final total =
        roll + skill.hitBonus + nextAttackHitBonus + _playerHitBonusShift;
    final baseHit = roll != 1 && (roll == 20 || total >= hitDifficulty);
    final equipmentHit = roll != 1 &&
        !baseHit &&
        _equipmentHitPercent > 0 &&
        _random.nextInt(100) < _equipmentHitPercent;
    final hit = baseHit || equipmentHit;
    final baseCritical = hit && roll == 20;
    final accessoryCritical = hit &&
        !baseCritical &&
        _equipmentCriticalPercent > 0 &&
        _random.nextInt(100) < _equipmentCriticalPercent;
    final critical = baseCritical || accessoryCritical;
    final nextAttackExtraDamage = hit && nextAttackExtraPowerPercent > 0
        ? _rollPowerDamage(nextAttackExtraPowerPercent)
        : 0;
    final damage = hit
        ? _rollSkillDamage(skill) + nextAttackExtraDamage
        : 0;

    final skillEnergyGain = _skillEnergyGain(skill, _playerMaxQi);
    setState(() {
      _tickSkillCooldowns();
      _playerQi = _clampPlayerQi(
        _playerQi - skill.energyCost + skillEnergyGain,
      );
      if (skill.healthCost > 0) {
        _playerHp = _clampPlayerHp(_playerHp - skill.healthCost);
      }
      if (skill.cooldown > 0) {
        _skillCooldowns[skill.name] = skill.cooldown;
      }
      if (nextAttackHitBonus > 0 || nextAttackExtraPowerPercent > 0) {
        _playerNextAttackHitBonus = 0;
        _playerNextAttackExtraPowerPercent = 0;
      }
    });

    await _resolvePlayerAttack(
      actionName: skill.name,
      skillVfx: skill,
      hit: hit,
      critical: critical,
      damage: damage,
      burnTurns: skill.burnTurns,
      burnDamage: _skillBurnBaseDamage(skill),
      dotStatusKind: skill.dotStatusKind,
      exposes: skill.exposes,
      exposeTurns: skill.exposeTurns,
      exposeDefenseReductionPercent: skill.exposeDefenseReductionPercent,
      consumeExpose: exposed,
      activeExposeDefenseReductionPercent: exposedDefenseReductionPercent,
      piercesGuard: skill.piercesGuard,
      healAmount: _skillHealAmount(skill, _playerMaxHp),
      lifestealPercent: skill.lifestealPercent,
      stunTurns: skill.stunTurns,
      successText: '攻击正中目标，',
      failureText: '你的招式被$_enemyName敏捷地避开，未能命中。',
      meta: 'D20：$roll + ${skill.hitBonus}'
          '${nextAttackHitBonus > 0 ? ' + $nextAttackHitBonus强化' : ''}'
          '${_modifierLabel(_playerHitBonusShift, '阶位')}'
          '${equipmentHit ? '  ·  装备命中修正' : ''}'
          '${accessoryCritical ? '  ·  饰品暴击' : ''}'
          '${nextAttackExtraDamage > 0 ? '  ·  强化伤害+$nextAttackExtraDamage' : ''}'
          '${exposedDefenseReductionPercent > 0 ? '  ·  破绽防御-${exposedDefenseReductionPercent}%' : ''}'
          '  ·  难度：$hitDifficulty',
    );
  }

  Future<void> _useSelfSkill(YoranBattleSkill skill) async {
    if (!_canAct) return;
    final healthAfterCost = _clampPlayerHp(_playerHp - skill.healthCost);
    final healAmount = _skillHealAmount(skill, _playerMaxHp);
    final energyGain = _skillEnergyGain(skill, _playerMaxQi);
    final recovered = math.min(
      healAmount,
      _playerMaxHp - healthAfterCost,
    );
    final qiBefore = _playerQi;
    final qiAfter = _clampPlayerQi(
      _playerQi - skill.energyCost + energyGain,
    );
    final restoredEnergy = math.max(0, qiAfter - qiBefore);
    setState(() {
      _busy = true;

      _tickSkillCooldowns();
      _playerQi = qiAfter;
      _playerHp = _clampPlayerHp(healthAfterCost + recovered);
      if (skill.cooldown > 0) {
        _skillCooldowns[skill.name] = skill.cooldown;
      }
      if (skill.guarding) {
        _playerGuarding = true;
        _playerGuardReductionPercent = math.max(
          _playerGuardReductionPercent,
          math.max(1, skill.guardReductionPercent),
        );
      }
      if (skill.dodging) {
        _playerDodging = true;
        _playerDodgeDifficultyBonus = math.max(
          _playerDodgeDifficultyBonus,
          math.max(1, skill.enemyHitDifficultyBonus),
        );
      }
      if (skill.nextAttackHitBonus > 0 || skill.nextAttackExtraPowerPercent > 0) {
        _playerNextAttackHitBonus = math.max(
          _playerNextAttackHitBonus,
          skill.nextAttackHitBonus,
        );
        _playerNextAttackExtraPowerPercent = math.max(
          _playerNextAttackExtraPowerPercent,
          skill.nextAttackExtraPowerPercent,
        );
      }
    });
    if (skill.hasVfx) {
      _startSkillVfx(skill, hit: true);
    }
    _addLog(
      _BattleLogEntry(
        label: skill.name,
        before: recovered > 0
            ? '你运转${skill.name}，恢复了 $recovered 点生命。'
            : skill.resting
                ? '你放缓呼吸并调整状态，恢复了$restoredEnergy点精力。'
            : skill.guarding
            ? '你稳住重心并集中注意，准备承受敌方接下来的攻势。'
            : skill.dodging
                ? '你放轻脚步，将注意力锁定在敌人的肩胯变化上。'
                : '你发动了${skill.name}。',
        meta: <String>[
          if (skill.guarding)
            '下次伤害降低${_playerGuardReductionPercent}%',
          if (skill.dodging)
            '敌方命中难度提高至${11 + _playerDodgeDifficultyBonus}',
          if (skill.nextAttackHitBonus > 0)
            '下一击命中+${skill.nextAttackHitBonus}',
          if (skill.nextAttackExtraPowerPercent > 0)
            '下一击额外威力${skill.nextAttackExtraPowerPercent}%',
          if (restoredEnergy > 0) '精力+$restoredEnergy',
          if (skill.healthCost > 0) '生命-${skill.healthCost}',
        ].join(' · '),
        tone: _BattleLogTone.success,
      ),
    );
    if (skill.guarding) {
      unawaited(_playerGuardController.forward(from: 0));
      unawaited(HapticFeedback.lightImpact());
    }
    if (recovered > 0) {
      unawaited(_playerHealController.forward(from: 0));
      _showCombatText(
        '+$recovered',
        onEnemy: false,
        color: _BattleColors.player,
      );
    } else if (skill.resting && restoredEnergy > 0) {
      unawaited(_playerRestController.forward(from: 0));
      unawaited(HapticFeedback.lightImpact());
      _showCombatText(
        '+$restoredEnergy',
        onEnemy: false,
        color: _BattleColors.energy,
      );
    }
    if (_playerHp <= 0) {
      await _finishBattle(YoranBattleOutcome.defeat);
      return;
    }
    if (!await _pause(720)) return;
    await _enemyAction();
  }

  Future<void> _resolvePlayerAttack({
    required String actionName,
    YoranBattleSkill? skillVfx,
    required bool hit,
    required int damage,
    required String successText,
    required String failureText,
    required String meta,
    bool critical = false,
    int burnTurns = 0,
    int burnDamage = 0,
    String dotStatusKind = 'burn',
    bool exposes = false,
    int exposeTurns = 0,
    int exposeDefenseReductionPercent = 0,
    bool consumeExpose = false,
    int activeExposeDefenseReductionPercent = 0,
    bool piercesGuard = false,
    int healAmount = 0,
    int lifestealPercent = 0,
    int stunTurns = 0,
  }) async {
    if (!_canAct) return;
    setState(() {
      _busy = true;
   
    });

    // 有 vfx_spec 时，先按技能自己的时间轴蓄力/飞行，在真正的视觉命中点
    // 再进入结算；没有 VFX 的普通攻击继续沿用198ms 冲刺命中点。
    if (!await _advancePlayerSkillToImpact(
      skillVfx,
      hit: hit,
      critical: critical,
    )) return;

    if (hit) {
      // 真正的“卡刀”：接触帧同时暂停角色攻击动画和技能 VFX。
      // 斩击/终结技/高品质以及暴击会得到更明显但仍很短的 hit-stop。
      if (!await _performSkillHitStop(skillVfx, critical: critical)) return;

      var resolvedDamage = critical ? (damage * 1.6).round() : damage;
      resolvedDamage = _directDamage(resolvedDamage, activeExposeDefenseReductionPercent);
      final intentSkill = _enemyIntent == _EnemyIntentKind.skill
          ? _enemyIntentSkill
          : null;
      final guarded =
          _enemyIntent == _EnemyIntentKind.guard || (intentSkill?.guarding ?? false);
      if (guarded) {
        final reduction = intentSkill?.guardReductionPercent ?? 48;
        final remaining = (100 - reduction).clamp(10, 100).toInt();
        resolvedDamage = math.max(
          1,
          (resolvedDamage * (piercesGuard ? .82 : remaining / 100)).round(),
        );
      }
      final recovered = math.min(
        healAmount + (resolvedDamage * lifestealPercent / 100).round(),
        _playerMaxHp - _playerHp,
      );
      setState(() {
        _enemyHp = _clampEnemyHp(_enemyHp - resolvedDamage);
        if (recovered > 0) {
          _playerHp = _clampPlayerHp(_playerHp + recovered);
        }
        if (consumeExpose) {
          _enemyExposedTurns = 0;
          _enemyExposedDefenseReductionPercent = 0;
        }
        if (exposes) {
          _enemyExposedTurns = math.max(1, exposeTurns);
          _enemyExposedDefenseReductionPercent =
              exposeDefenseReductionPercent.clamp(5, 40).toInt();
        }
        if (burnTurns > 0) {
          _mergeBattleDot(
            _enemyDots,
            kind: dotStatusKind,
            damage: _scalePlayerDamage(burnDamage),
            turns: burnTurns,
          );
        }
        _enemyDamageCritical = critical;
      });
      unawaited(_enemyDamageController.forward(from: 0));

      _showCombatText(
        '-$resolvedDamage',
        onEnemy: true,
        color: _BattleColors.enemy,
        critical: critical,
      );
      _addLog(
        _BattleLogEntry(
          label: critical ? '$actionName · 暴击' : actionName,
          before: critical ? '$successText力量在命中瞬间彻底爆发，造成 ' : successText,
          emphasis: '$resolvedDamage',
          after: guarded
              ? ' 点伤害。敌人以防御姿态削弱了冲击。'
              : ' 点伤害。',
          meta: '$meta'
              '${_equipmentAttackMultiplier > 1 ? ' · 装备威力×${_equipmentAttackMultiplier.toStringAsFixed(1)}' : ''}',
          tone: _BattleLogTone.damage,
        ),
      );
      if (recovered > 0) {
        unawaited(_playerHealController.forward(from: 0));
        _addLog(
          _BattleLogEntry(
            label: lifestealPercent > 0 ? '生命汲取' : '恢复',
            before: '技能效果令你恢复了 ',
            emphasis: '$recovered',
            after: ' 点生命。',
            tone: _BattleLogTone.heal,
          ),
        );
      }
      if (exposes) {
        _addLog(
          _BattleLogEntry(
            label: '破绽',
            before: '敌人的防御被撕开，受到直接攻击时伤害提高。',
            meta: '防御-${_enemyExposedDefenseReductionPercent}% · 持续${_enemyExposedTurns}回合',
            tone: _BattleLogTone.success,
          ),
        );
      }
      if (burnTurns > 0) {
        final normalizedDotKind = _battleNormalizeDotKind(dotStatusKind);
        final dotName = _battleDotName(normalizedDotKind);
        final activeDot = _enemyDots[normalizedDotKind];
        _addLog(
          _BattleLogEntry(
            label: dotName,
            before: '$dotName效果附着在目标身上，将在敌方行动前持续造成伤害。',
            meta: '$burnTurns回合 · 每回合${activeDot?.damage ?? _scalePlayerDamage(burnDamage)}伤害',
            tone: _BattleLogTone.damage,
          ),
        );
      }
      if (stunTurns > 0 && _enemyHp > 0) {
        _addLog(
          _BattleLogEntry(
            label: '眩晕',
            before: '$_enemyName暂时无法行动。',
            meta: '跳过本次敌方行动',
            tone: _BattleLogTone.success,
          ),
        );
      }
    } else {
      if (consumeExpose) {
        setState(() {
          _enemyExposedTurns = 0;
          _enemyExposedDefenseReductionPercent = 0;
        });
      }
      unawaited(_enemyDodgeController.forward(from: 0));
      _showMiss(onEnemy: true);
      _addLog(
        _BattleLogEntry(
          label: actionName,
          before: failureText,
          meta: meta,
        ),
      );
    }

    if (_enemyHp <= 0) {
      if (!await _pause(620)) return;
      await _finishVictory();
      return;
    }

    if (hit && stunTurns > 0) {
      if (!await _pause(700)) return;
      await _openNextPlayerTurn();
      return;
    }
    if (!await _pause(skillVfx?.hasVfx == true ? 670 : 440)) return;
    await _enemyAction();
  }

  Future<bool> _finishShot() async {
    if (!mounted) return false;
    if (!_skillVfxController.isAnimating ||
        _activeSkillVfx?.drawing == null ||
        MediaQuery.disableAnimationsOf(context)) return true;
    try {
      await _skillVfxController.forward().orCancel;
      return mounted;
    } on TickerCanceled {
      return false;
    }
  }

  Future<void> _finishVictory() async {
    if (!await _finishShot()) return;
    final defeatedName = _enemyName;
    final defeatedPortrait = _enemyPortrait;
    _addLog(
      _BattleLogEntry(
        label: '击败',
        before: '你击败了【$defeatedName】。',
        meta: _hasNextEnemy
            ? '敌人 ${_enemyIndex + 1}/${_battleEnemies.length}'
            : '全部敌人已被击败',
        tone: _BattleLogTone.success,
      ),
    );

    if (_hasNextEnemy) {
      if (!await _pause(720)) return;
      setState(() {
        _enemyIndex++;
        _enemyHp = _enemyStartingHp;
        _enemyQi = _enemyStartingQi;
        _enemyDots.clear();
        _enemyIntentSkill = null;
        _enemySkillCooldowns.clear();
        _enemyExposedTurns = 0;
        _enemyExposedDefenseReductionPercent = 0;
        _enemyNextAttackHitBonus = 0;
        _enemyNextAttackExtraPowerPercent = 0;
        _playerGuarding = false;
        _playerDodging = false;
        _playerGuardReductionPercent = 0;
        _playerDodgeDifficultyBonus = 0;
        _companionAssistUsedThisRound = false;
        _selectedCompanionSkillId = null;
        _enemyStunnedByCompanion = 0;
        _companionCounterMin = 0;
        _companionCounterMax = 0;
        _companionCounterName = '';
        _round++;
        _chooseNextEnemyIntent();
        _busy = true;
        _activeCategory = null;
      });
      _addLog(
        _BattleLogEntry(
          label: '下一名敌人',
          before: '【$_enemyName】进入战斗。',
          meta: '敌人 ${_enemyIndex + 1}/${_battleEnemies.length}',
          tone: _BattleLogTone.enemy,
        ),
      );
      if (!await _pause(620)) return;
      if (defeatedPortrait.trim().isNotEmpty &&
          defeatedPortrait != _enemyPortrait) {
        unawaited(_evictUnusedBattleImage(defeatedPortrait));
      }
      setState(() {
        _busy = false;
        _activeCategory = _BattleCommandCategory.skills;
      });
      return;
    }

    await _finishBattle(YoranBattleOutcome.victory);
  }

  YoranBattleItem? _battleItemById(String itemId) {
    for (final item in _battleItems) {
      if (item.id == itemId) return item;
    }
    return null;
  }

  bool _canUseItem(String itemId) {
    final item = _battleItemById(itemId);
    if (item == null ||
        (_itemCounts[item.id] ?? 0) <= 0 ||
        _itemUsesThisBattle >= _maxItemUsesPerBattle) {
      return false;
    }
    final canRestoreHp = item.restoresHp && _playerHp < _playerMaxHp;
    final canRestoreSp = item.restoresSp && _playerQi < _playerMaxQi;
    return canRestoreHp || canRestoreSp;
  }

  Future<void> _useItem(String itemId) async {
    if (!_canAct) return;

    final item = _battleItemById(itemId);
    if (item == null) return;
    final count = _itemCounts[item.id] ?? 0;
    if (count <= 0) {
      _addLog(
        _BattleLogEntry(
          label: item.name,
          before: '你检查随身物品，却发现已经用完了。',
          meta: '物品耗尽',
        ),
      );
      return;
    }
    if (_itemUsesThisBattle >= _maxItemUsesPerBattle) {
      _addLog(
        _BattleLogEntry(
          label: item.name,
          before: '本场战斗的道具使用次数已耗尽。',
          meta: '本局道具 $_itemUsesThisBattle/$_maxItemUsesPerBattle',
        ),
      );
      return;
    }
    if (!_canUseItem(item.id)) {
      _addLog(
        _BattleLogEntry(
          label: item.name,
          before: '当前生命与精力状态无需使用这个道具。',
          meta: '无法使用',
        ),
      );
      return;
    }

    setState(() => _busy = true);
    final hpAmount = item.restoresHp
        ? (_playerMaxHp * item.restorePercent / 100).round()
        : 0;
    final spAmount = item.restoresSp
        ? (_playerMaxQi * item.restorePercent / 100).round()
        : 0;
    final hpRecovered = math.min(hpAmount, _playerMaxHp - _playerHp);
    final spRecovered = math.min(spAmount, _playerMaxQi - _playerQi);
    setState(() {
      _tickSkillCooldowns();
      _itemUsesThisBattle++;
      if (item.consumeOnUse) {
        _itemCounts[item.id] = math.max(0, count - 1);
        _consumedItemCounts[item.id] = (_consumedItemCounts[item.id] ?? 0) + 1;
      }
      _playerHp = _clampPlayerHp(_playerHp + hpRecovered);
      _playerQi = _clampPlayerQi(_playerQi + spRecovered);
    });

    if (hpRecovered > 0) {
      unawaited(_playerHealController.forward(from: 0));
      unawaited(HapticFeedback.lightImpact());
      _showCombatText('+$hpRecovered', onEnemy: false, color: _BattleColors.player);
    }
    if (spRecovered > 0) {
      unawaited(_playerRestController.forward(from: 0));
      unawaited(HapticFeedback.lightImpact());
      if (hpRecovered <= 0) {
        _showCombatText('+$spRecovered', onEnemy: false, color: _BattleColors.energy);
      }
    }

    final recoveryText = <String>[
      if (hpRecovered > 0) 'HP+$hpRecovered',
      if (spRecovered > 0) 'SP+$spRecovered',
    ].join(' · ');
    _addLog(
      _BattleLogEntry(
        label: item.name,
        before: '你使用${item.name}，',
        emphasis: recoveryText,
        after: '。',
        meta: '本局道具 $_itemUsesThisBattle/$_maxItemUsesPerBattle',
        tone: hpRecovered > 0 ? _BattleLogTone.heal : _BattleLogTone.success,
      ),
    );

    if (!await _pause(1100)) return;
    await _enemyAction();
  }

  static const _escapeBonus = 4;
  int get _escapeDifficulty =>
      (14 + (_opponentHitBonusShift / 2).round()).clamp(8, 20).toInt();

  Future<void> _confirmEscape() async {
    if (!_canAct) return;
    final difficulty = _escapeDifficulty;
    final winningRolls = (21 + _escapeBonus - difficulty).clamp(0, 20);
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: const Color(0x7005090D),
      builder: (_) => _EscapeDialog(chance: winningRolls * 5),
    );

    if (confirmed == true && mounted) {
      await _attemptEscape(difficulty);
    }
  }

  Future<void> _attemptEscape(int dc) async {
    if (!_canAct) return;
    setState(() {
      _busy = true;
     
      _tickSkillCooldowns();
    });
    final roll = _d20();
    if (roll + _escapeBonus >= dc) {
      _addLog(
        _BattleLogEntry(
          label: '逃跑',
          before: '你借着空隙遮蔽视线，迅速脱离了$_enemyName的追击。',
          meta: 'D20：$roll + $_escapeBonus  ·  难度：$dc',
          tone: _BattleLogTone.success,
        ),
      );
      await _finishBattle(YoranBattleOutcome.escaped);
      return;
    }

    _addLog(
      _BattleLogEntry(
        label: '逃跑失败',
        before: '$_enemyName封死了退路，你没能摆脱战斗。',
        meta: 'D20：$roll + $_escapeBonus  ·  难度：$dc',
        tone: _BattleLogTone.enemy,
      ),
    );
    if (!await _pause(650)) return;
    await _enemyAction();
  }

  Future<bool> _useEnemySkill(YoranBattleSkill skill) async {
    if (_enemyQi < skill.energyCost ||
        (!skill.canSelfKill && _enemyHp <= skill.healthCost) ||
        !_enemySkillWouldBeUseful(skill)) {
      return false;
    }

    final healthAfterCost = _clampEnemyHp(_enemyHp - skill.healthCost);
    final nominalEnergyGain = _skillEnergyGain(skill, 100);
    final qiAfterCost = _clampEnemyQi(_enemyQi - skill.energyCost);
    final actualEnergyGain = math.min(
      nominalEnergyGain,
      math.max(0, 100 - qiAfterCost),
    ).toInt();
    final qiAfter = _clampEnemyQi(qiAfterCost + actualEnergyGain);
    setState(() {
      _enemyQi = qiAfter;
      _enemyHp = healthAfterCost;
      if (skill.cooldown > 0) {
        _enemySkillCooldowns[skill.name] = skill.cooldown;
      }
    });

    if (skill.isSelfAction) {
      if (skill.hasVfx) {
        _startSkillVfx(skill, hit: true, enemy: true);
        if (!await _pause((_skillVfxDurationMs(skill) * _skillVfxImpactProgress(skill)).round())) return true;
      }
      final recovered = math.min(
        _skillHealAmount(skill, _enemyMaxHp),
        _enemyMaxHp - _enemyHp,
      );
      if (skill.nextAttackHitBonus > 0 || skill.nextAttackExtraPowerPercent > 0) {
        setState(() {
          _enemyNextAttackHitBonus = math.max(
            _enemyNextAttackHitBonus,
            skill.nextAttackHitBonus,
          );
          _enemyNextAttackExtraPowerPercent = math.max(
            _enemyNextAttackExtraPowerPercent,
            skill.nextAttackExtraPowerPercent,
          );
        });
      }
      if (recovered > 0) {
        setState(() => _enemyHp = _clampEnemyHp(_enemyHp + recovered));
        _showCombatText(
          '+$recovered',
          onEnemy: true,
          color: _BattleColors.player,
        );
      }
      _addLog(
        _BattleLogEntry(
          label: skill.name,
          before: recovered > 0
              ? '$_enemyName发动${skill.name}，恢复了 $recovered 点生命。'
              : skill.guarding
                  ? '$_enemyName以${skill.name}化解了你的攻势，并重新稳住架势。'
                  : skill.dodging
                      ? '$_enemyName施展${skill.name}避开正面交锋。'
                      : '$_enemyName发动了${skill.name}。',
          meta: <String>[
            if (skill.energyCost > 0) '精力-${skill.energyCost}',
            if (actualEnergyGain > 0) '精力+$actualEnergyGain',
            if (skill.healthCost > 0) '生命-${skill.healthCost}',
            if (skill.cooldown > 0) 'CD${skill.cooldown}',
          ].join(' · '),
          tone: _BattleLogTone.enemy,
        ),
      );
      if (_enemyHp <= 0) {
        await _finishVictory();
        return true;
      }
      if (!await _pause(180)) return true;
      await _performEnemyBasicAttack(
        powerMultiplier: skill.guarding || skill.dodging ? .82 : .74,
        actionLabel: skill.guarding
            ? '守势追击'
            : skill.dodging
                ? '闪身追击'
                : recovered > 0
                    ? '恢复后追击'
                    : '调息追击',
        actionBefore: '$_enemyName在${skill.name}后立即衔接攻势，造成 ',
        qiGain: 8,
      );
      return true;
    }

    final roll = _d20();
    final nextAttackHitBonus = _enemyNextAttackHitBonus;
    final nextAttackExtraPowerPercent = _enemyNextAttackExtraPowerPercent;
    final hitBonus =
        (skill.hitBonus + nextAttackHitBonus + _opponentHitBonusShift)
            .clamp(-10, 20)
            .toInt();
    final dc = 11 + (_playerDodging ? _playerDodgeDifficultyBonus : 0);
    final baseHit = roll != 1 && (roll == 20 || roll + hitBonus >= dc);
    final equipmentDodge = baseHit &&
        roll != 20 &&
        _equipmentDodgePercent > 0 &&
        _random.nextInt(100) < _equipmentDodgePercent;
    final hit = baseHit && !equipmentDodge;
    final critical = hit && roll == 20;
    if (skill.hasVfx) {
      _startSkillVfx(skill, hit: hit, enemy: true);
      final impact = (_skillVfxDurationMs(skill) * _skillVfxImpactProgress(skill)).round();
      if (!await _pause(impact - 216)) return true;
    }
    unawaited(_enemyAttackController.forward(from: 0));
    if (!await _pause(216)) return true;
    if (nextAttackHitBonus > 0 || nextAttackExtraPowerPercent > 0) {
      setState(() {
        _enemyNextAttackHitBonus = 0;
        _enemyNextAttackExtraPowerPercent = 0;
      });
    }
    
    if (!hit) {
      unawaited(_playerDodgeController.forward(from: 0));
      _showMiss(onEnemy: false);
      _addLog(
        _BattleLogEntry(
          label: equipmentDodge ? '装备闪避' : '${skill.name}落空',
          before: '你避开了$_enemyName发动的${skill.name}。',
          meta: 'D20：$roll + $hitBonus · 难度：$dc'
              '${equipmentDodge ? ' · 装备机动生效' : ''}',
          tone: _BattleLogTone.success,
        ),
      );
      if (_enemyHp <= 0) {
        await _finishVictory();
        return true;
      }
      await _openNextPlayerTurn();
      return true;
    }

    if (skill.hasVfx) _holdSkillImpact(skill);
    if (!await _freezeEnemyStrike(critical,
        freezeMs: skill.drawing?.shots?.cinema == null ? null : skill.drawing?.freezeMs)) return true;
    if (skill.hasVfx) unawaited(_skillVfxController.forward());
    final rolledDamage = _rollSkillDamage(skill) +
        (nextAttackExtraPowerPercent > 0
            ? _rollPowerDamage(nextAttackExtraPowerPercent)
            : 0);
    var damage = _scaleOpponentDamage(
      critical ? (rolledDamage * 1.5).round() : rolledDamage,
    );
    final guarded = _playerGuarding;
    if (guarded) {
      final remainingPercent =
          (100 - _playerGuardReductionPercent).clamp(10, 100).toInt();
      damage = math.max(1, (damage * remainingPercent / 100).round());
    }
    final recovered = math.min(
      _skillHealAmount(skill, _enemyMaxHp) +
          (damage * skill.lifestealPercent / 100).round(),
      _enemyMaxHp - _enemyHp,
    );
    setState(() {
      _playerHp = _clampPlayerHp(_playerHp - damage);
      if (recovered > 0) _enemyHp = _clampEnemyHp(_enemyHp + recovered);
      final enemyBurnBase = _skillBurnBaseDamage(skill);
      if (skill.burnTurns > 0 && enemyBurnBase > 0) {
        _mergeBattleDot(
          _playerDots,
          kind: skill.dotStatusKind,
          damage: _scaleOpponentDamage(enemyBurnBase),
          turns: skill.burnTurns,
        );
      }
      if (skill.stunTurns > 0) {
        _playerStunnedTurns = math.max(_playerStunnedTurns, skill.stunTurns);
      }
      _playerDamageCritical = critical;
    });
    if (guarded) {
      unawaited(_playerGuardImpactController.forward(from: 0));
    }
    unawaited(_playerDamageController.forward(from: 0));
    unawaited(
      critical ? HapticFeedback.heavyImpact() : HapticFeedback.mediumImpact(),
    );
    _showCombatText(
      '-$damage',
      onEnemy: false,
      color: _BattleColors.enemy,
      critical: critical,
    );
    _addLog(
      _BattleLogEntry(
        label: critical ? '${skill.name} · 暴击' : skill.name,
        before: '$_enemyName发动${skill.name}，造成 ',
        emphasis: '$damage',
        after: guarded
            ? ' 点伤害。你的防御化解了$_playerGuardReductionPercent%冲击。'
            : ' 点伤害。',
        meta: 'D20：$roll + $hitBonus · 难度：$dc'
            '${skill.energyCost > 0 ? ' · 精力-${skill.energyCost}' : ''}'
            '${skill.cooldown > 0 ? ' · CD${skill.cooldown}' : ''}',
        tone: _BattleLogTone.enemyDamage,
      ),
    );
    if (skill.burnTurns > 0) {
      final normalizedDotKind = _battleNormalizeDotKind(skill.dotStatusKind);
      final activeDot = _playerDots[normalizedDotKind];
      if (activeDot != null && activeDot.damage > 0) {
        final dotName = _battleDotName(normalizedDotKind);
        _addLog(
          _BattleLogEntry(
            label: dotName,
            before: '${skill.name}留下了$dotName效果。',
            meta: '${skill.burnTurns}回合 · 每回合${activeDot.damage}伤害',
            tone: _BattleLogTone.enemy,
          ),
        );
      }
    }
    if (skill.stunTurns > 0) {
      _addLog(
        _BattleLogEntry(
          label: '眩晕',
          before: '你被${skill.name}压制，下一次行动将被跳过。',
          tone: _BattleLogTone.enemy,
        ),
      );
    }
    if (_playerHp <= 0) {
      await _finishBattle(YoranBattleOutcome.defeat);
      return true;
    }
    if (_enemyHp <= 0) {
      await _finishVictory();
      return true;
    }
    if (await _triggerCompanionCounter(damage)) return true;
    await _openNextPlayerTurn();
    return true;
  }

  Future<bool> _triggerCompanionCounter(int receivedDamage) async {
    if (receivedDamage <= 0 || _companionCounterMax <= 0 || _enemyHp <= 0) {
      return false;
    }
    final sourceName = _companionCounterName.isEmpty ? '支援角色' : _companionCounterName;
    final damage = math.min(
      _enemyHp,
      _directDamage(_rollBetween(_companionCounterMin, _companionCounterMax), _activeExposePercent),
    );
    setState(() {
      _enemyHp = _clampEnemyHp(_enemyHp - damage);
      _consumeCompanionExpose(damage);
      _companionCounterMin = 0;
      _companionCounterMax = 0;
      _companionCounterName = '';
    });
    unawaited(_enemyDamageController.forward(from: 0));
    _showCombatText('-$damage', onEnemy: true, color: _BattleColors.energy);
    _addLog(
      _BattleLogEntry(
        label: '$sourceName · 援护反击',
        before: '$sourceName抓住敌方攻击后的空隙反击，造成 ',
        emphasis: '$damage',
        after: ' 点伤害。',
        meta: '反击效果已消耗',
        tone: _BattleLogTone.success,
      ),
    );
    if (!await _pause(360)) return true;
    if (_enemyHp <= 0) {
      await _finishVictory();
      return true;
    }
    return false;
  }

  Future<bool> _freezeEnemyStrike(bool heavy, {int? freezeMs}) async {
    _enemyAttackController.stop(canceled: false);
    _enemyAttackController.value = .45;
    if (!await _pause(freezeMs ?? (heavy ? 88 : 44))) return false;
    unawaited(_enemyAttackController.forward());
    return true;
  }

  Future<void> _performEnemyBasicAttack({
    bool heavy = false,
    double powerMultiplier = 1.0,
    String? actionLabel,
    String? actionBefore,
    int qiGain = 10,
  }) async {
    if (!mounted || _enemyHp <= 0 || _playerHp <= 0 || _outcome != null) return;

    unawaited(_enemyAttackController.forward(from: 0));
    if (!await _pause(216)) return;

    final roll = _d20();
    final nextAttackHitBonus = _enemyNextAttackHitBonus;
    final nextAttackExtraPowerPercent = _enemyNextAttackExtraPowerPercent;
    final hitBonus = (_currentEnemy.hitBonus +
            (heavy ? 1 : 0) +
            nextAttackHitBonus +
            _opponentHitBonusShift)
        .clamp(-10, 20)
        .toInt();
    final dc = 11 + (_playerDodging ? _playerDodgeDifficultyBonus : 0);
    final baseHit = roll != 1 && (roll == 20 || roll + hitBonus >= dc);
    final equipmentDodge = baseHit &&
        roll != 20 &&
        _equipmentDodgePercent > 0 &&
        _random.nextInt(100) < _equipmentDodgePercent;
    final hit = baseHit && !equipmentDodge;
    final critical = hit && roll == 20;
    if (nextAttackHitBonus > 0 || nextAttackExtraPowerPercent > 0) {
      setState(() {
        _enemyNextAttackHitBonus = 0;
        _enemyNextAttackExtraPowerPercent = 0;
      });
    }

    if (!hit) {
      unawaited(_playerDodgeController.forward(from: 0));
      unawaited(HapticFeedback.selectionClick());
      _showMiss(onEnemy: false);
      _addLog(
        _BattleLogEntry(
          label: _playerDodging || equipmentDodge
              ? '闪避成功'
              : actionLabel == null
                  ? '攻击落空'
                  : '$actionLabel落空',
          before: _playerDodging || equipmentDodge
              ? '你提前捕捉到发力方向，侧身让攻击擦肩而过。'
              : '$_enemyName的攻击从你身侧掠过，没有命中。',
          meta: 'D20：$roll + $hitBonus  ·  难度：$dc'
              '${equipmentDodge ? '  ·  装备闪避' : ''}',
          tone: _playerDodging || equipmentDodge
              ? _BattleLogTone.success
              : _BattleLogTone.enemy,
        ),
      );
      await _openNextPlayerTurn();
      return;
    }

    if (!await _freezeEnemyStrike(critical || heavy)) return;
    final basicPower =
        _currentEnemy.basicAttackPowerPercent.clamp(35, 220).toInt();
    final attackScale =
        heavy ? 1.9 : powerMultiplier.clamp(.35, 2.2).toDouble();
    final rolledDamage = _rollPowerDamage((basicPower * attackScale).round()) +
        (nextAttackExtraPowerPercent > 0
            ? _rollPowerDamage(nextAttackExtraPowerPercent)
            : 0);
    var damage = _scaleOpponentDamage(
      critical ? (rolledDamage * 1.5).round() : rolledDamage,
    );
    final guarded = _playerGuarding;
    if (guarded) {
      final remainingPercent =
          (100 - _playerGuardReductionPercent).clamp(10, 100).toInt();
      damage = math.max(1, (damage * remainingPercent / 100).round());
    }
    setState(() {
      _playerHp = _clampPlayerHp(_playerHp - damage);
      if (qiGain > 0 && _enemyQi < 100) {
        _enemyQi = _clampEnemyQi(_enemyQi + qiGain);
      }
      _playerDamageCritical = critical;
    });
    if (guarded) {
      unawaited(_playerGuardImpactController.forward(from: 0));
    }
    unawaited(_playerDamageController.forward(from: 0));
    unawaited(
      critical ? HapticFeedback.heavyImpact() : HapticFeedback.mediumImpact(),
    );
    _showCombatText(
      '-$damage',
      onEnemy: false,
      color: _BattleColors.enemy,
      critical: critical,
    );

    final baseLabel = actionLabel ?? (heavy ? '蓄力重击' : '快速攻击');
    _addLog(
      _BattleLogEntry(
        label: critical ? '$baseLabel · 暴击' : baseLabel,
        before: actionBefore ??
            (heavy
                ? '$_enemyName积蓄的力量瞬间释放，发动强力攻击，造成 '
                : '$_enemyName抓住空隙迅速进攻，造成 '),
        emphasis: '$damage',
        after: guarded
            ? ' 点伤害。你的防御化解了$_playerGuardReductionPercent%冲击。'
            : ' 点伤害。',
        meta: 'D20：$roll + $hitBonus  ·  难度：$dc',
        tone: _BattleLogTone.enemyDamage,
      ),
    );

    if (_playerHp <= 0) {
      await _finishBattle(YoranBattleOutcome.defeat);
      return;
    }
    if (await _triggerCompanionCounter(damage)) return;
    await _openNextPlayerTurn();
  }

  Future<bool> _tickEnemyDotsBeforeAction() async {
    final kinds = _enemyDots.keys.toList(growable: false)
      ..sort((a, b) => _battleDotOrder(a).compareTo(_battleDotOrder(b)));
    for (final kind in kinds) {
      final dot = _enemyDots[kind];
      if (dot == null || dot.turns <= 0 || dot.damage <= 0) continue;
      final damage = dot.damage;
      var remainingTurns = dot.turns;
      setState(() {
        _enemyHp = _clampEnemyHp(_enemyHp - damage);
        dot.turns--;
        remainingTurns = dot.turns;
        if (dot.turns <= 0) _enemyDots.remove(kind);
        _enemyDamageCritical = false;
      });
      unawaited(_enemyDamageController.forward(from: 0));
      _showCombatText(
        '-$damage',
        onEnemy: true,
        color: _battleDotColor(kind),
      );
      final dotName = _battleDotName(kind);
      _addLog(
        _BattleLogEntry(
          label: dotName,
          before: '$dotName效果再次生效，造成 ',
          emphasis: '$damage',
          after: ' 点持续伤害。',
          meta: remainingTurns > 0 ? '剩余$remainingTurns回合' : '效果结束',
          tone: _BattleLogTone.damage,
        ),
      );
      if (_enemyHp <= 0) {
        if (!await _pause(520)) return false;
        await _finishVictory();
        return false;
      }
      if (!await _pause(220)) return false;
    }
    return mounted && _outcome == null && _enemyHp > 0;
  }

  Future<bool> _tickPlayerDotsBeforeTurn() async {
    final kinds = _playerDots.keys.toList(growable: false)
      ..sort((a, b) => _battleDotOrder(a).compareTo(_battleDotOrder(b)));
    for (final kind in kinds) {
      final dot = _playerDots[kind];
      if (dot == null || dot.turns <= 0 || dot.damage <= 0) continue;
      final damage = dot.damage;
      var remainingTurns = dot.turns;
      setState(() {
        _playerHp = _clampPlayerHp(_playerHp - damage);
        dot.turns--;
        remainingTurns = dot.turns;
        if (dot.turns <= 0) _playerDots.remove(kind);
        _playerDamageCritical = false;
      });
      unawaited(_playerDamageController.forward(from: 0));
      _showCombatText(
        '-$damage',
        onEnemy: false,
        color: _battleDotColor(kind),
      );
      final dotName = _battleDotName(kind);
      _addLog(
        _BattleLogEntry(
          label: dotName,
          before: '$dotName效果再次生效，造成 ',
          emphasis: '$damage',
          after: ' 点伤害。',
          meta: remainingTurns > 0 ? '剩余$remainingTurns回合' : '效果结束',
          tone: _BattleLogTone.enemyDamage,
        ),
      );
      if (_playerHp <= 0) {
        await _finishBattle(YoranBattleOutcome.defeat);
        return false;
      }
      if (!await _pause(220)) return false;
    }
    return mounted && _outcome == null && _playerHp > 0;
  }

  Future<void> _enemyAction() async {
    if (!await _finishShot()) return;
    if (!mounted || _enemyHp <= 0 || _outcome != null) return;
    _tickEnemySkillCooldowns();
    if (!await _tickEnemyDotsBeforeAction()) return;

    if (_enemyStunnedByCompanion > 0) {
      setState(() => _enemyStunnedByCompanion--);
      _addLog(
        _BattleLogEntry(
          label: '援战压制',
          before: '$_enemyName被援战技能压制，本次行动被打断。',
          meta: '敌方跳过行动',
          tone: _BattleLogTone.success,
        ),
      );
      await _openNextPlayerTurn();
      return;
    }

    if (_enemyIntent == _EnemyIntentKind.skill) {
      final selectedSkill = _enemyIntentSkill;
      if (selectedSkill != null && await _useEnemySkill(selectedSkill)) return;
      _enemyIntent = _EnemyIntentKind.claw;
      _enemyIntentSkill = null;
    }

    if (_enemyIntent == _EnemyIntentKind.guard) {
      _addLog(
        _BattleLogEntry(
          label: '防御反击',
          before: '$_enemyName稳住架势化解攻势，随即寻找反击空隙。',
          meta: '防御后追击',
          tone: _BattleLogTone.enemy,
        ),
      );
      if (!await _pause(180)) return;
      await _performEnemyBasicAttack(
        powerMultiplier: .82,
        actionLabel: '守势反击',
        actionBefore: '$_enemyName从守势中骤然反击，造成 ',
        qiGain: 8,
      );
      return;
    }

    if (_enemyIntent == _EnemyIntentKind.recover) {
      final recovered = math.min(16, _enemyMaxHp - _enemyHp);
      if (recovered > 0) {
        setState(() {
          _enemyHp = _clampEnemyHp(_enemyHp + recovered);
        });
        _showCombatText(
          '+$recovered',
          onEnemy: true,
          color: _BattleColors.player,
        );
        _addLog(
          _BattleLogEntry(
            label: '恢复状态',
            before: '$_enemyName短暂调整状态，恢复了 ',
            emphasis: '$recovered',
            after: ' 点生命，并立刻重新压上。',
            meta: '恢复后追击',
            tone: _BattleLogTone.enemy,
          ),
        );
      }
      if (!await _pause(180)) return;
      await _performEnemyBasicAttack(
        powerMultiplier: .74,
        actionLabel: '调整后追击',
        actionBefore: '$_enemyName调整气息后没有停手，紧接着发动攻击，造成 ',
        qiGain: 8,
      );
      return;
    }

    await _performEnemyBasicAttack(
      heavy: _enemyIntent == _EnemyIntentKind.heavy,
    );
  }

  Future<void> _openNextPlayerTurn() async {
    if (!await _pause(390)) return;
    if (!await _finishShot()) return;
    if (!await _tickPlayerDotsBeforeTurn()) return;
    final stunned = _playerStunnedTurns > 0;
    setState(() {
      _round++;
      _companionAssistUsedThisRound = false;
      _selectedCompanionSkillId = null;
      if (stunned) _playerStunnedTurns--;
      _playerGuarding = false;
      _playerDodging = false;
      _playerGuardReductionPercent = 0;
      _playerDodgeDifficultyBonus = 0;
      _chooseNextEnemyIntent();
      _busy = stunned;
      _activeCategory = stunned ? null : _BattleCommandCategory.skills;
    });
    if (stunned) {
      _addLog(
        _BattleLogEntry(
          label: '行动受限',
          before: '你仍未从压制中恢复，本回合无法行动。',
          meta: '$_enemyName继续行动',
          tone: _BattleLogTone.enemy,
        ),
      );
      if (!await _pause(650)) return;
      await _enemyAction();
      return;
    }
  }

  Future<void> _retryBattleWithCatEyeStone() async {
    if (!mounted ||
        _outcome != YoranBattleOutcome.defeat ||
        _retryingBattle ||
        _settlingItems) {
      return;
    }
    if (_battleRetryCount >= _battleRetryLimit) {
      setState(() => _retryError = '本场战斗最多使用$_battleRetryLimit次猫眼石');
      return;
    }

    final callback = widget.onRetryBattle;
    // 纯预览战斗没有后端结算，因此仍允许免费本地重置；正式战斗绝不允许绕过猫眼石。
    if (callback == null) {
      if (widget.onSettleItems == null) {
        _resetBattle();
        return;
      }
      setState(() => _retryError = '当前战斗入口尚未接入猫眼石重试接口');
      return;
    }
    setState(() {
      _retryingBattle = true;
      _retryError = '';
    });

    Map<String, dynamic>? result;
    Object? retryFailure;
    try {
      result = await callback();
    } catch (error) {
      retryFailure = error;
    }
    if (!mounted) return;
    if (result == null) {
      var message = '${retryFailure ?? '猫眼石使用失败，请重试'}'.trim();
      for (final prefix in const <String>['Exception: ', 'NovelBackendException: ']) {
        if (message.startsWith(prefix)) {
          message = message.substring(prefix.length).trim();
          break;
        }
      }
      setState(() {
        _retryingBattle = false;
        _retryError = message.isEmpty ? '猫眼石使用失败，请重试' : message;
      });
      return;
    }

    final remaining = int.tryParse('${result['quantity_remaining'] ?? ''}');
    _battleRetryCount = math.min(
      _battleRetryLimit,
      _battleRetryCount + 1,
    );
    _catEyeStoneQuantityRemaining =
        remaining == null ? null : math.max(0, remaining).toInt();
    _retryingBattle = false;
    _retryError = '';

    // 保留最旧版“重新挑战”的行为：后端只负责先扣 1 个猫眼石，
    // 扣除成功后仍然执行原来的本地 _resetBattle()，不创建新战斗、不重播 VS。
    _resetBattle();
  }

  Future<void> _finishBattle(YoranBattleOutcome outcome) async {
    if (!mounted || _outcome != null) return;
    setState(() => _busy = true);
    if (!await _pause(650)) return;
    _playerBreathController.stop(canceled: false);
    _enemyBreathController.stop(canceled: false);
    setState(() => _outcome = outcome);
    // 胜利后立即进行权威结算，拿到奖励后留在结算页展示。
    // 失败不立即提交；玩家可先消耗猫眼石重试，或继续剧情接受失败。
    if (outcome == YoranBattleOutcome.victory) {
      await _settleBattle(outcome, returnAfterSettlement: false);
    }
  }

  List<YoranBattleItemConsumption> _battleConsumptions() {
    return _battleItems
        .where((item) => (_consumedItemCounts[item.id] ?? 0) > 0)
        .map((item) => YoranBattleItemConsumption(
              itemId: item.id,
              name: item.name,
              quantity: _consumedItemCounts[item.id]!,
            ))
        .toList(growable: false);
  }

  Future<void> _settleBattle(
    YoranBattleOutcome outcome, {
    required bool returnAfterSettlement,
  }) async {
    if (_settlingItems) return;
    if (_settlementAccepted) {
      if (returnAfterSettlement && mounted) Navigator.of(context).pop(outcome);
      return;
    }
    final consumptions = _battleConsumptions();
    setState(() {
      _settlingItems = true;
      _settlementError = '';
    });
    Map<String, dynamic>? settlement = const <String, dynamic>{};
    try {
      // 正式战斗无论是否使用道具都必须回传胜负。旧逻辑只在 consumptions
      // 非空时调用回调，会让绝大多数战斗永远停留在 active 状态。
      if (widget.onSettleItems != null) {
        settlement = await widget.onSettleItems!(consumptions, outcome, _round, _remainingHealth);
      } else if (consumptions.isNotEmpty && widget.onConsumeItem != null) {
        // 兼容旧接入：仍然延迟到战斗结束才调用，不在使用瞬间扣库存。
        for (final consumption in consumptions) {
          final item = _battleItemById(consumption.itemId);
          if (item == null) continue;
          for (var i = 0; i < consumption.quantity; i++) {
            if (!await widget.onConsumeItem!(item)) {
              settlement = null;
              break;
            }
          }
          if (settlement == null) break;
        }
      }
    } catch (_) {
      settlement = null;
    }
    if (!mounted) return;
    if (settlement == null) {
      setState(() {
        _settlingItems = false;
        _settlementError = '战斗结算失败，请重试';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('战斗结算失败，请重试。')),
      );
      return;
    }
    setState(() {
      _settlingItems = false;
      _settlementAccepted = true;
      _battleSettlement = settlement!;
    });
    if (returnAfterSettlement) Navigator.of(context).pop(outcome);
  }

  Widget _buildCompanionAssistOverlay() {
    final companion = _activeAssistCompanion;
    final skill = _activeAssistSkill;
    if (companion == null || skill == null) return const SizedBox.shrink();
    final portrait = companion.portrait.trim().isNotEmpty
        ? companion.portrait
        : companion.avatar;

    // 援护要“大气”，但不靠华丽配饰：用大幅人物、全屏压暗、轻微推镜和排版制造电影感。
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _companionAssistController,
        builder: (context, _) {
          final t = _companionAssistController.value;
          double phase(double start, double end) =>
              ((t - start) / (end - start)).clamp(0.0, 1.0).toDouble();
          final enter = Curves.easeOutCubic.transform(phase(0, .22));
          final exit = Curves.easeInCubic.transform(phase(.80, 1));
          final opacity =
              (math.min(enter, 1 - exit)).clamp(0.0, 1.0).toDouble();
          final focus = math.sin(t * math.pi).clamp(0.0, 1.0).toDouble();

          return LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth > constraints.maxHeight * 1.15;
              final compact = constraints.maxWidth < 560 || constraints.maxHeight < 520;
              // 援护角色要一眼看清：大幅立绘从屏幕边缘切入，而不是小头像式展示。
              final portraitHeight = (constraints.maxHeight *
                      (wide ? 1.08 : (compact ? .78 : .84)))
                  .clamp(220.0, wide ? 620.0 : 680.0)
                  .toDouble();
              final portraitWidth = math
                  .min(
                    constraints.maxWidth * (wide ? .56 : .74),
                    portraitHeight * .92,
                  )
                  .toDouble();
              final slideX = -portraitWidth * .52 * (1 - enter) +
                  portraitWidth * .28 * exit;
              final portraitScale = .96 + enter * .08 - exit * .02;
              final bottom = wide
                  ? -portraitHeight * .08
                  : constraints.maxHeight * .025;
              final fallback = Center(
                child: Icon(
                  Icons.person_rounded,
                  size: portraitHeight * .30,
                  color: Colors.white.withOpacity(.22),
                ),
              );

              return Opacity(
                opacity: opacity,
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    ColoredBox(
                      color: Colors.black.withOpacity(.10 + .12 * focus),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: <Color>[
                            Colors.black.withOpacity(.42 * focus),
                            Colors.black.withOpacity(.15 * focus),
                            Colors.transparent,
                          ],
                          stops: const <double>[0, .48, 1],
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            center: const Alignment(-.58, .08),
                            radius: .72,
                            colors: <Color>[
                              Colors.white.withOpacity(.055 * focus),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                    // 一道非常克制的电影式扫光，只负责把援护瞬间“拉开”。
                    Positioned(
                      left: -constraints.maxWidth * .28 +
                          constraints.maxWidth * 1.45 * phase(.02, .62),
                      top: -constraints.maxHeight * .12,
                      bottom: -constraints.maxHeight * .12,
                      width: constraints.maxWidth * .16,
                      child: Transform.rotate(
                        angle: -.12,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                              colors: <Color>[
                                Colors.transparent,
                                Colors.white.withOpacity(.04 * focus),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: wide ? -portraitWidth * .03 : -portraitWidth * .08,
                      bottom: bottom,
                      width: portraitWidth,
                      height: portraitHeight,
                      child: Transform.translate(
                        offset: Offset(slideX, 0),
                        child: Transform.scale(
                          scale: portraitScale,
                          alignment: Alignment.bottomCenter,
                          child: _BattleImage(
                            source: novelPortraitPose(portrait, 'battle'),
                            fallback: fallback,
                            logicalWidth: portraitWidth,
                            maxCacheWidth: 900,
                            fit: BoxFit.contain,
                            alignment: Alignment.bottomCenter,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: wide
                          ? constraints.maxWidth * .42
                          : constraints.maxWidth * .38,
                      right: compact ? 16 : constraints.maxWidth * .08,
                      bottom: wide
                          ? constraints.maxHeight * .18
                          : constraints.maxHeight * .20,
                      child: Transform.translate(
                        offset: Offset(slideX * .14, 0),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Container(
                                  width: compact ? 28 : 42,
                                  height: 1,
                                  color: Colors.white.withOpacity(.34),
                                ),
                                const SizedBox(width: 9),
                                Text(
                                  '援 护',
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(.72),
                                    fontSize: compact ? 9.5 : 10.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 3.0,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: compact ? 7 : 9),
                            Text(
                              companion.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withOpacity(.64),
                                fontSize: compact ? 11 : 13,
                                fontWeight: FontWeight.w600,
                                letterSpacing: .8,
                              ),
                            ),
                            SizedBox(height: compact ? 3 : 5),
                            Text(
                              skill.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white,
                                fontFamily: 'WenJinMinchoP0',
                                fontSize: compact ? 23 : 31,
                                height: 1.02,
                                fontWeight: FontWeight.w800,
                                letterSpacing: .5,
                                shadows: const <Shadow>[
                                  Shadow(color: Color(0xA0000000), blurRadius: 8),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // 正式剧情战斗不能通过系统返回键绕过结算；预览模式没有结算回调，
      // 仍保持原本可直接退出的行为。
      canPop: widget.onSettleItems == null || _settlementAccepted,
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        backgroundColor: _BattleColors.background,
        body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          AnimatedBuilder(
            animation: Listenable.merge(<Listenable>[
              _playerAttackController,
              _enemyAttackController,
              _playerDamageController,
              _enemyDamageController,
            ]),
            child: _BattleSceneBackground(image: widget.sceneBackground),
            builder: (context, child) {
              final playerAttack = math.sin(_playerAttackController.value * math.pi);
              final enemyAttack = math.sin(_enemyAttackController.value * math.pi);
              final impact = math.max(
                math.sin(_playerDamageController.value * math.pi),
                math.sin(_enemyDamageController.value * math.pi),
              ).clamp(0.0, 1.0).toDouble();
              final focus = playerAttack - enemyAttack;
              return Transform.translate(
                offset: Offset(-focus * 3.4, impact * 1.1),
                child: Transform.scale(
                  scale: 1.0 + impact * .006,
                  alignment: const Alignment(.10, .10),
                  child: child,
                ),
              );
            },
          ),
          // 轻量电影式遮罩：只保证 HUD 可读，不压掉场景本身的颜色。
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  Color(0xAA05090D),
                  Color(0x4603080F),
                  Color(0x00000000),
                  Color(0x3004080B),
                  Color(0xAA05090D),
                ],
                stops: <double>[0, .16, .45, .74, 1],
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(0, -.10),
                radius: 1.06,
                colors: <Color>[
                  Color(0x00000000),
                  Color(0x08000000),
                  Color(0x38000000),
                ],
                stops: <double>[0, .62, 1],
              ),
            ),
          ),
          // 全屏环境层独立于 SafeArea、角色舞台及镜头的缩放裁剪。
          if (_activeSkillVfx?.drawing case final drawing?)
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _skillVfxController,
                  builder: (_, _) => ColoredBox(
                    key: const ValueKey('battle-skill-backdrop'),
                    color: drawing.backdropAt(_skillVfxController.value),
                  ),
                ),
              ),
            ),
          if (_outcome != YoranBattleOutcome.victory)
          FadeTransition(
            opacity: CurvedAnimation(
              parent: _entranceController,
              curve: const Interval(.23, .95, curve: Curves.easeOutCubic),
            ),
            child: DefaultTextStyle.merge(style:const TextStyle(fontFamily:'NovelMiSans'),child:_buildBattleBody()),
          ),
          _buildCompanionAssistOverlay(),
          if (_entranceVisible)
            _BattleEntranceOverlay(
              animation: _entranceController,
              playerName: widget.playerName,
              enemyName: _enemyName,
            ),
          if (_outcome == YoranBattleOutcome.victory)
            _VictoryScene(
              portrait: widget.playerPortrait,
              round: _round,
              enemy: _enemyName,
              rewards: _buildSettlementRewards(YoranBattleOutcome.victory),
              onContinue: _settlementAccepted && !_settlingItems
                  ? () => unawaited(_settleBattle(YoranBattleOutcome.victory, returnAfterSettlement: true))
                  : null,
            )
          else if (_outcome != null)
            _buildEndOverlay(_outcome!),
        ],
        ),
      ),
    );
  }

  Widget _buildBattleBody() {
    return SafeArea(
      bottom: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compactHeight = constraints.maxHeight < 720;
          final landscapeMode =
              constraints.maxWidth > constraints.maxHeight * 1.12;
          final phoneLandscape = landscapeMode &&
              constraints.maxHeight <= 560;

          if (landscapeMode) {
            final veryShort = phoneLandscape && constraints.maxHeight < 360;
            final roomyLandscape = !phoneLandscape && constraints.maxHeight > 560;
            final statusHeight = phoneLandscape
                ? 54.0
                : (roomyLandscape ? 64.0 : 56.0);
            final historyHeight = phoneLandscape
                ? (veryShort ? 24.0 : 28.0)
                : (roomyLandscape ? 38.0 : 32.0);
            final commandRailWidth = phoneLandscape
                ? (veryShort ? 80.0 : 86.0)
                : (roomyLandscape ? 104.0 : 90.0);
            final companionRailWidth = _battleCompanions.isEmpty
                ? commandRailWidth
                : phoneLandscape
                    ? (veryShort ? 70.0 : 76.0)
                    : (roomyLandscape ? 104.0 : 90.0);
            final trayHeight = phoneLandscape
                ? (veryShort ? 130.0 : 146.0)
                : (roomyLandscape ? 190.0 : 152.0);
            final stageBottom = trayHeight -
                (phoneLandscape
                    ? 10.0
                    : (roomyLandscape ? 36.0 : 20.0));

            return Stack(
              fit: StackFit.expand,
              children: <Widget>[
                // 中央舞台明确避开左右操作栏和底部手牌区，横屏不再依赖互相覆盖。
                Positioned(
                  left: commandRailWidth + (phoneLandscape ? 3 : 6),
                  right: companionRailWidth + (phoneLandscape ? 3 : 6),
                  top: statusHeight + historyHeight - 2,
                  bottom: stageBottom,
                  child: _buildStage(landscape: true),
                ),
                Positioned(
                  left: phoneLandscape ? 6 : 8,
                  right: phoneLandscape ? 6 : 8,
                  top: 0,
                  height: statusHeight,
                  child: _shotVisibility(_buildStatusBars(landscape: true)),
                ),
                Positioned(
                  left: commandRailWidth + (phoneLandscape ? 8 : 12),
                  right: companionRailWidth + (phoneLandscape ? 8 : 12),
                  top: statusHeight - 2,
                  height: historyHeight,
                  child: _shotVisibility(_buildHistory(compact: true)),
                ),
                Positioned(
                  left: 6, bottom: 4, height: trayHeight - 8, width: commandRailWidth - 9,
                  child: _buildActionUiVisibility(
                    child: Center(child: _buildLandscapeCommandRail(veryShort: trayHeight < 170)),
                  ),
                ),
                if (_battleCompanions.isNotEmpty)
                  Positioned(
                    right: 6, bottom: 4, height: trayHeight - 8, width: companionRailWidth - 6,
                    child: _buildActionUiVisibility(
                      child: _buildLandscapeCompanionRail(veryShort: veryShort),
                    ),
                  ),
                Positioned(
                  left: commandRailWidth + 4,
                  right: commandRailWidth + 4,
                  bottom: 0,
                  height: trayHeight,
                  child: _buildActionUiVisibility(
                    child: _buildLandscapeCenterTray(
                      compact: !roomyLandscape,
                      veryShort: veryShort,
                    ),
                  ),
                ),
                _buildSkillDropTarget(landscape: true),
              ],
            );
          }

          // 竖屏不再用很小的 flex 强塞战况文字。
          // 战况区按可用高度自适应 48~72px，剩余空间全部交给人物舞台。
          final historyHeight = (constraints.maxHeight * .085)
              .clamp(compactHeight ? 48.0 : 54.0, 72.0)
              .toDouble();

          return Stack(
            fit: StackFit.expand,
            children: <Widget>[
              Column(
                children: <Widget>[
                  _buildStatusBars(),
                  Expanded(child: _buildStage()),
                  SizedBox(
                    height: historyHeight,
                    child: _buildHistory(compact: compactHeight),
                  ),
                  _buildActionUiVisibility(
                    child: _buildControls(compact: compactHeight),
                  ),
                ],
              ),
              _buildSkillDropTarget(landscape: false),
            ],
          );
        },
      ),
    );
  }

  Widget _shotVisibility(Widget child) {
    final playing = _activeSkillVfx?.drawing?.shots != null &&
        !MediaQuery.disableAnimationsOf(context);
    return IgnorePointer(
      ignoring: playing,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 170),
        opacity: playing ? 0 : 1,
        child: child,
      ),
    );
  }

  Widget _buildHistory({bool compact = false}) {
    final intent = switch (_enemyIntent) {
      _EnemyIntentKind.heavy => '重击',
      _EnemyIntentKind.guard => '防御',
      _EnemyIntentKind.recover => '回复',
      _EnemyIntentKind.skill => _enemyIntentSkill?.name ?? '技能',
      _ => '攻击',
    };

    final intentGlyph = switch (_enemyIntent) {
      _EnemyIntentKind.guard => 'guard',
      _EnemyIntentKind.recover => 'heal',
      _EnemyIntentKind.heavy => 'impact',
      _EnemyIntentKind.skill => _enemyIntentSkill?.iconType ?? 'impact',
      _ => 'direct',
    };
    return Tooltip(
      message: '战斗记录',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _openRecord,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0x00050a10), Color(0x66050a10), Color(0x48050a10),
                Color(0x12050a10), Color(0x55050a10), Color(0x00050a10)],
              stops: [0, .055, .39, .68, .94, 1],
            ),
          ),
          child: Row(children: [
            CustomPaint(size: Size.square(compact ? 16 : 18),
              painter: _SkillGlyph('journal', '', const Color(0xffe6e5df))),
            const SizedBox(width: 8),
            Expanded(flex: 2, child: ValueListenableBuilder<int>(
              valueListenable: _logRevision,
              builder: (context, revision, _) => ClipRect(
                child: AnimatedSwitcher(
                  duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 220),
                  layoutBuilder: (current, old) => Stack(
                    alignment: Alignment.centerLeft,
                    children: [...old, if (current != null) current],
                  ),
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: AnimatedBuilder(
                      animation: animation,
                      child: child,
                      builder: (_, content) => Transform.translate(
                        offset: Offset(0, (animation.status == AnimationStatus.reverse ? -7 : 7) *
                            (1 - animation.value)),
                        child: content,
                      ),
                    ),
                  ),
                  child: _logs.isEmpty ? const SizedBox.shrink() : KeyedSubtree(
                    key: ValueKey(revision),
                    child: _BattleCurrentStatus(entry: _logs.last, compact: compact,
                        maxLines: 1, showMeta: false),
                  ),
                ),
              ),
            )),
            const SizedBox(width: 8),
            Flexible(child: Align(alignment: Alignment.centerRight,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Text('意图', style: TextStyle(color: Colors.white70, fontSize: 11)),
                const SizedBox(width: 6),
                CustomPaint(size: const Size.square(16),
                    painter: _SkillGlyph(intentGlyph, intent, _BattleColors.text)),
                const SizedBox(width: 4),
                Flexible(child: Text(intent, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600))),
              ]),
            )),
          ]),
        ),
      ),
    );
  }

  void _openRecord() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xfa10171b),
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              '战斗记录',
              style: TextStyle(color: _BattleColors.text, fontSize: 17, letterSpacing: 3),
            ),
            Flexible(
              child: ValueListenableBuilder<int>(
                valueListenable: _logRevision,
                builder: (_, _, _) => ListView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.all(20),
                  itemCount: _logs.length,
                  itemBuilder: (_, i) =>
                      _BattleLogTile(entry: _logs[_logs.length - 1 - i]),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusBars({bool landscape = false}) {
    return Padding(
      padding: landscape
          ? const EdgeInsets.fromLTRB(10, 2, 10, 0)
          : const EdgeInsets.fromLTRB(14, 10, 14, 4),
      child: Row( 
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Expanded(
            child: _BattleStatusBar(
              showNumbers: landscape,
              name: widget.playerName,
              // 与角色页左侧头像轨保持一致：立绘优先，头像兜底，
              // 再由 _BattleStatusBar 顶部对齐放大裁成头肩头像。
              portrait: widget.playerPortrait.trim().isNotEmpty
                  ? widget.playerPortrait
                  : widget.playerAvatar,
              hp: _playerHp,
              maxHp: _playerMaxHp,
              qi: _playerQi,   
              maxQi: _playerMaxQi,
              alignEnd: false,
              damageAnimation: _playerDamageController,
              healAnimation: _playerHealController,
              isGuarding: _playerGuarding,
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: landscape ? 14 : 10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                const Text(
                  'ROUND',
                  style: TextStyle(
                    color: Colors.white70, 
                    fontSize: 8,
                    height: 1,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 2.0,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _round.toString().padLeft(2, '0'),
                  key: const ValueKey('battle-round'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    height: 1,
                    fontWeight: FontWeight.w600,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _BattleStatusBar(
              showNumbers: landscape,
              name: _enemyName,
              portrait: _enemyPortrait,
              hp: _enemyHp,
              maxHp: _enemyMaxHp,
              qi: _enemyQi,    
              maxQi: 100,      
              alignEnd: true,
              enemyIndex: _enemyIndex,
              enemyCount: _battleEnemies.length,
              damageAnimation: _enemyDamageController,
              // 敌方防御仍参与真实结算，但不提前给 HUD 预告。
              isGuarding: false,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSkillDropTarget({required bool landscape}) {
    final assist = _activeCategory == _BattleCommandCategory.companions;
    final visible = _draggingSkillName != null &&
        (assist || _activeCategory == _BattleCommandCategory.skills) &&
        _canAct;

    if (!visible) return const SizedBox.shrink();
    return Align(
      alignment: landscape ? const Alignment(.08, -.08) : const Alignment(0, -.12),
      child: DragTarget<YoranBattleSkill>(
        onWillAccept: (skill) {
          if (skill == null || !visible) return false;
          return assist ? _assistReady(skill) : _canUseSkill(skill.name);
        },
        onAccept: (skill) {
          if (assist) { _castAssist(skill); return; }
          if (!_canUseSkill(skill.name)) return;
          setState(() {
            _draggingSkillName = null;
            _selectedSkillName = null;
          });
          unawaited(HapticFeedback.mediumImpact());
          unawaited(_useSkill(skill.name));
        },
        onLeave: (_) {
          // 保留拖拽态，真正结束时由 Draggable.onDragEnd 清理。
        },
        builder: (context, candidateData, rejectedData) {
          final hovering = candidateData.isNotEmpty;
          final rejected = rejectedData.isNotEmpty;
          final diameter = landscape ? 146.0 : 132.0;

          final ready = !rejected && (hovering || _dragReady);
          final label = rejected ? '当前不可释放' : ready ? '松手释放' : '继续上滑';
          final ink = rejected ? const Color(0xffffbab0)
              : ready ? const Color(0xff152027) : _BattleColors.text;
          // Keep the full drop area. Position the caption above the raised card.
          return SizedBox.square(
            dimension: diameter,
            child: Align(
              alignment: Alignment.topCenter,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 100),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                  color: ready ? _BattleColors.text : const Color(0xcc10191f),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: ready ? Colors.white : Colors.white30),
                  boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 10)],
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (!rejected) ...[
                    AnimatedSlide(
                      duration: const Duration(milliseconds: 130),
                      offset: ready ? const Offset(0, -.08) : Offset.zero,
                      child: RotatedBox(
                        quarterTurns: 3,
                        child: CustomPaint(size: const Size.square(16),
                            painter: _SkillGlyph('evade', '', ink)),
                      ),
                    ),
                    const SizedBox(width: 5),
                  ],
                  Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: ink, fontSize: 12,
                        fontWeight: FontWeight.w700, letterSpacing: .6))),
                ]),
              ),
            ),
          );
        },
      ),
    );
  }


  Widget _buildStage({bool landscape = false}) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final stageWidth = constraints.maxWidth;
        final stageHeight = constraints.maxHeight;
        final wide = landscape || stageWidth > stageHeight * 1.25;
        final compactLandscape = landscape && stageHeight < 340;
        final narrow = stageWidth < 430;
        // 矮屏保留辨识度。随舞台高度连续缩放，避免窗口跨过断点时立绘突然变大。
        final space = ((stageHeight - 180) / 280).clamp(0.0, 1.0);
        final playerHeight = landscape
            ? math.min(480.0, stageHeight * (.86 - .10 * space))
            : (stageHeight * (wide ? .86 : (narrow ? .82 : .86)))
                .clamp(140.0, wide ? 365.0 : 335.0).toDouble();
        final enemyHeight = landscape
            ? math.min(440.0, stageHeight * (.81 - .09 * space))
            : (stageHeight * (wide ? .76 : (narrow ? .72 : .76)))
                .clamp(128.0, wide ? 320.0 : 295.0).toDouble();
        // Wide guards need space for arms and weapons. Keep both foot
        // anchors and leave a gap between fighters at rest.
        final playerWidth = novelBattleFrameWidth(
          portrait: widget.playerPortrait, stageWidth: stageWidth,
          height: playerHeight,
          lane: landscape ? .32 : (wide ? .36 : (narrow ? .54 : .51)),
        );
        final enemyWidth = novelBattleFrameWidth(
          portrait: _enemyPortrait, stageWidth: stageWidth,
          height: enemyHeight,
          lane: landscape ? .30 : (wide ? .34 : (narrow ? .50 : .49)),
        );

        // 横屏不再把我方脚底压在屏幕外：双方整体上移，避免与手牌重叠。
        final playerLeft = landscape ? stageWidth * .249 - playerWidth * .5 : stageWidth * .246 - playerWidth * .5;
          final enemyRight = landscape ? stageWidth * .249 - enemyWidth * .5 : stageWidth * .246 - enemyWidth * .5;
          final playerBottom = stageHeight * (landscape ? .045 : .018);
          final enemyBottom = stageHeight * (landscape ? .085 : .092);
          final gap = stageWidth - playerLeft - enemyRight - (playerWidth + enemyWidth) * .5;
          final approach = math.max(0.0, gap - (playerWidth + enemyWidth) * .22);
          final reduced = MediaQuery.disableAnimationsOf(context);

          final cameraAnimation = Listenable.merge(<Listenable>[
          _skillVfxController,
          _playerAttackController,
          _enemyAttackController,
          _playerDamageController,
          _enemyDamageController,
        ]);

        return AnimatedBuilder(
          animation: cameraAnimation,
          builder: (context, _) {
            final playerAttack = math
                .sin(_playerAttackController.value * math.pi)
                .clamp(0.0, 1.0)
                .toDouble();
            final enemyAttack = math
                .sin(_enemyAttackController.value * math.pi)
                .clamp(0.0, 1.0)
                .toDouble();
            final playerImpact = math
                .sin(_playerDamageController.value * math.pi)
                .clamp(0.0, 1.0)
                .toDouble();
            final enemyImpact = math
                .sin(_enemyDamageController.value * math.pi)
                .clamp(0.0, 1.0)
                .toDouble();
            final attackPulse = math.max(playerAttack, enemyAttack).toDouble();
            final impactPulse = math.max(playerImpact, enemyImpact).toDouble();
            final focusX = playerAttack - enemyAttack;
            final kick = math.sin((_enemyDamageController.value +
                  _playerDamageController.value) * math.pi * 8);
              final cameraX = reduced ? 0.0 : focusX * 6.0 + kick * impactPulse * 3.4;
            final cameraY = reduced ? 0.0 : -impactPulse * 2.0;
            final cameraScale = reduced ? 1.0 : 1.0 + attackPulse * .025 + impactPulse * .026;

            final skill = _activeSkillVfx;
            final drawing = skill?.drawing;
            final shots = reduced ? null : drawing?.shots;
            // The assist cut-in ends before the shot. Keep the actual caster
            // on the field for the whole effect, then restore the protagonist.
            final assist = _castingCompanion;
            final playerHome = Offset(playerLeft + playerWidth / 2,
                stageHeight - playerBottom - playerHeight / 2);
            final enemyHome = Offset(stageWidth - enemyRight - enemyWidth / 2,
                stageHeight - enemyBottom - enemyHeight / 2);
            final time = drawing?.secondsAt(_skillVfxController.value) ?? 0.0;
            final cinema = shots?.cinema;
            BattlePose sample(double seconds) => shots?.sample(
              seconds,
              size: Size(stageWidth, stageHeight),
              caster: _enemyCasting ? enemyHome : playerHome,
              target: _enemyCasting ? playerHome : enemyHome,
              casterHeight: _enemyCasting ? enemyHeight : playerHeight,
              targetHeight: _enemyCasting ? playerHeight : enemyHeight,
              self: skill!.isSelfAction,
              landed: _activeSkillVfxHit,
            ) ?? BattlePose.rest;
            final pose = sample(time);
            final playerShift = _enemyCasting ? pose.recoil : pose.move;
            final enemyShift = _enemyCasting ? pose.move : pose.recoil;
            Widget actor(bool enemy, Widget child) {
              if (shots == null || enemy != _enemyCasting) return child;
              return cinema?.trails(child, pose, sample, time, stageWidth) ?? pose.actor(child);
            }
            final stage = Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: <Widget>[
                // 一层非常轻的地面空气感，不画透视网格、不伪造 3D 地板。
                Positioned(
                  left: -stageWidth * .08,
                  right: -stageWidth * .08,
                  bottom: -stageHeight * .04,
                  height: stageHeight * .38,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0, .42),
                          radius: .92,
                          colors: <Color>[
                            Colors.black.withOpacity(.03),
                            Colors.black.withOpacity(.10),
                            Colors.transparent,
                          ],
                          stops: const <double>[0, .58, 1],
                        ),
                      ),
                    ),
                  ),
                ),
                for (final enemy in [false, true])
                  Positioned(
                    left: enemy ? null : playerLeft + playerShift.dx,
                    right: enemy ? enemyRight - enemyShift.dx : null,
                    bottom: (enemy ? enemyBottom : playerBottom) - 9,
                    width: enemy ? enemyWidth : playerWidth,
                    height: 26,
                    child: IgnorePointer(child: CustomPaint(
                      painter: _BattleFooting(enemy ? _BattleColors.enemy : _BattleColors.player),
                    )),
                  ),
                Positioned(
                  left: playerLeft + cameraX * .82 + playerShift.dx,
                  bottom: playerBottom + cameraY * .72 - playerShift.dy,
                  width: playerWidth,
                  height: playerHeight,
                  child: actor(false, Transform.scale(
                    scale: cameraScale + playerAttack * .006,
                    alignment: Alignment.bottomCenter,
                    child: _AnimatedBattleFighter(
                      name: assist?.name ?? widget.playerName,
                      portrait: assist == null ? widget.playerPortrait
                          : assist.portrait.trim().isNotEmpty ? assist.portrait : assist.avatar,
                      width: playerWidth,
                      height: playerHeight,
                      isPlayer: true,
                      approach: shots != null ? 0 : reduced ? 8 : _closeStrike ? approach : playerWidth * .22,
                      attack: _playerAttackController,
                      damage: _playerDamageController,
                      breath: _playerBreathController,
                      dodge: _playerDodgeController,
                      heal: _playerHealController,
                      rest: _playerRestController,
                      guard: _playerGuardController,
                      guardImpact: _playerGuardImpactController,
                      isGuarding: _playerGuarding,
                      criticalHit: _playerDamageCritical,
                      entrance: _entranceController,
                    ),
                  )),
                ),
                Positioned(
                  right: enemyRight - cameraX * .34 - enemyShift.dx,
                  bottom: enemyBottom + cameraY * .28 - enemyShift.dy,
                  width: enemyWidth,
                  height: enemyHeight,
                  child: actor(true, Transform.scale(
                    scale: 1.0 + enemyAttack * .006 + impactPulse * .003,
                    alignment: Alignment.bottomCenter,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 520),
                      child: _AnimatedBattleFighter(
                        key: ValueKey<int>(_enemyIndex),
                        name: _enemyName,
                        portrait: _enemyPortrait,
                        width: enemyWidth,
                        height: enemyHeight,
                        isPlayer: false,
                        approach: shots != null ? 0 : reduced ? 8 : _enemyCasting && _activeSkillVfx != null ? enemyWidth * .22 : approach,
                        attack: _enemyAttackController,
                        damage: _enemyDamageController,
                        breath: _enemyBreathController,
                        dodge: _enemyDodgeController,
                        criticalHit: _enemyDamageCritical,
                        entrance: _entranceController,
                      ),
                    ),
                  )),
                ),
                if (_activeSkillVfx != null)
                  _buildSkillVfxOverlay(
                    Size(stageWidth, stageHeight),
                    Offset(playerLeft + playerWidth / 2 + cameraX * .82,
                        stageHeight - playerBottom - playerHeight / 2) + playerShift,
                    Offset(stageWidth - enemyRight - enemyWidth / 2 + cameraX * .34,
                        stageHeight - enemyBottom - enemyHeight / 2) + enemyShift,
                  ),
                if (_canTargetEnemy)
                  Positioned(
                    right: enemyRight + enemyWidth * .12,
                    bottom: enemyBottom,
                    width: enemyWidth * .76,
                    height: enemyHeight * .92,
                    child: Semantics(
                      button: true,
                      label: '用${_selectedSkillName ?? "普通攻击"}攻击$_enemyName',
                      child: GestureDetector(
                        key: const ValueKey('battle-enemy-target'),
                        behavior: HitTestBehavior.opaque,
                        onTap: _executeCommand,
                      ),
                    ),
                  ),
                if (shots == null && _playerVisibleStatuses.isNotEmpty)
                  Positioned(
                    left: math.max(0.0, playerLeft + cameraX * .82 - playerWidth * .12),
                    bottom: playerBottom + playerHeight + 3 + cameraY * .72,
                    width: playerWidth * 1.24,
                    child: IgnorePointer(
                      child: _BattleEffectStatusStrip(
                        statuses: _playerVisibleStatuses,
                        compact: compactLandscape || stageHeight < 390,
                      ),
                    ),
                  ),
                if (shots == null && _enemyVisibleStatuses.isNotEmpty)
                  Positioned(
                    right: math.max(0.0, enemyRight - cameraX * .34 - enemyWidth * .12),
                    bottom: enemyBottom + enemyHeight + 3 + cameraY * .28,
                    width: enemyWidth * 1.24,
                    child: IgnorePointer(
                      child: _BattleEffectStatusStrip(
                        statuses: _enemyVisibleStatuses,
                        alignEnd: true,
                        compact: compactLandscape || stageHeight < 390,
                      ),
                    ),
                  ),
                if (!MediaQuery.disableAnimationsOf(context))
                  for (final enemy in [false, true])
                    Positioned(
                      left: (enemy ? stageWidth - enemyRight - enemyWidth * .55
                          : playerLeft + playerWidth * .55) - 84 + (enemy ? enemyShift.dx : playerShift.dx),
                      bottom: (enemy ? enemyBottom + enemyHeight * .5
                          : playerBottom + playerHeight * .5) - 84 - (enemy ? enemyShift.dy : playerShift.dy),
                      width: 168, height: 168,
                      child: IgnorePointer(child: RepaintBoundary(
                        child: CustomPaint(painter: _ContactSpark(
                          enemy ? _enemyDamageController : _playerDamageController,
                          enemy ? _enemyDamageCritical : _playerDamageCritical, enemy)),
                      )),
                    ),
              ],
            );
            final scene = reduced || drawing == null ? stage : drawing.feedbackFrame(
              stage, time, Size(stageWidth,stageHeight),
              (_enemyCasting ? enemyHome : playerHome) + pose.move,
              skill!.isSelfAction ? (_enemyCasting ? enemyHome : playerHome) + pose.move :
                  (_enemyCasting ? playerHome : enemyHome) + pose.recoil,
              reverse:_enemyCasting, landed:_activeSkillVfxHit,
              viewport:MediaQuery.sizeOf(context),
            );
            return Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: [
                if (shots == null) scene else pose.frame(
                  cinema != null && _activeSkillVfxHit && !skill!.isSelfAction
                      ? cinema.impact(scene, time, Size(stageWidth, stageHeight),
                          (_enemyCasting ? playerHome : enemyHome) + pose.recoil,
                          _enemyCasting, drawing!.cinemaAccent)
                      : scene,
                ),
                _buildCombatFeedback(),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildCombatFeedback() {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _combatTextController,
        builder: (context, _) {
          if (_combatText.isEmpty || _combatTextController.isCompleted || _combatTextController.value <= 0) {
            return const SizedBox.shrink();
          }
          final miss = _combatText == 'MISS';
          final t = _combatTextController.value;
          final opacity = t < .62
              ? 1.0
              : (1 - (t - .62) / .38).clamp(0.0, 1.0).toDouble();
          final pop = t < .14
            ? Curves.easeOutBack.transform(t / .14)
            : 1 - .20 * Curves.easeOutCubic.transform((t - .14) / .86);
          final scale = (.62 + .66 * pop) * (_combatTextCritical ? 1.16 : 1);
        return Align(
            alignment: Alignment(
              _combatTextOnEnemy ? .60 : -.58,
              _combatTextOnEnemy ? -.16 : -.04,
            ),
            child: Transform.translate(
              offset: Offset(0, -30 * Curves.easeOutCubic.transform(t)),
              child: Transform.scale(
                scale: scale,
                child: Opacity(
                  opacity: opacity,
                  child: Text(
                    _combatText,
                    style: TextStyle(
                      color: _combatTextCritical
                          ? _BattleColors.accent
                          : _combatTextColor,
                      fontSize: _combatTextCritical ? 34 : 25,
                      fontWeight: _combatTextCritical
                          ? FontWeight.w900
                          : FontWeight.w800,
                      fontStyle: _combatTextCritical || miss
                          ? FontStyle.italic
                          : FontStyle.normal,
                      letterSpacing: miss ? 2 : _combatTextCritical ? -.45 : .5,
                      height: .95,
                      shadows: miss
                          ? const [
                              Shadow(color: Colors.black, blurRadius: 4),
                              Shadow(color: Colors.black, offset: Offset(0, 2), blurRadius: 7),
                            ]
                          : _combatTextCritical
                          ? const <Shadow>[
                              Shadow(
                                color: Color(0xB3000000),
                                offset: Offset(0, 2),
                                blurRadius: 3,
                              ),
                            ]
                          : const [Shadow(color: Colors.black, blurRadius: 5, offset: Offset(0, 2))],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }


  void _handleConfirm() {
    if (!_canAct) return;
    if (_activeCategory == _BattleCommandCategory.companions) {
      final selected = _selectedCompanionSkill();
      if (selected == null) return;
      unawaited(_useCompanionSkill(selected.key, selected.value));
    } else if (_activeCategory == _BattleCommandCategory.skills && _selectedSkillName != null) {
      final skill = _selectedSkillName!;
      setState(() {
        _selectedSkillName = null;
      });
      unawaited(_useSkill(skill));
    } else if (_selectedItemId != null) {
      final itemId = _selectedItemId!;
      setState(() {
        _selectedItemId = null;
      });
      unawaited(_useItem(itemId));
    }
  }

  void _openCompanionSkills(YoranBattleCompanion companion) {
    if (!_canAct) return;
    setState(() {
      _selectedCompanionId = companion.id;
      _selectedCompanionSkillId = null;
      _selectedSkillName = null;
      _selectedItemId = null;
      _activeCategory = _BattleCommandCategory.companions;
    });
    unawaited(HapticFeedback.selectionClick());
  }

  Widget _buildCompanionAvatarStrip({
    bool large = false,
    bool vertical = false,
    bool dense = false,
  }) {
    final avatarSize = dense ? 40.0 : 44.0;
    return Flex(
      direction: vertical ? Axis.vertical : Axis.horizontal,
      mainAxisSize: MainAxisSize.min,
      children: _battleCompanions.map((companion) {
        final selected =
            _activeCategory == _BattleCommandCategory.companions &&
                companion.id == _selectedCompanionId;
        final remaining = companion.skills
            .where((skill) => !_usedCompanionSkillIds.contains(skill.id))
            .length;
        final allUsed = remaining == 0;
        final dim = allUsed || _companionAssistUsedThisRound;
        final hasAvatar = companion.avatar.trim().isNotEmpty;
        final source = hasAvatar ? companion.avatar.trim() : companion.portrait.trim();
        final fallback = Center(
          child: Text(
            companion.name.isEmpty
                ? '?'
                : String.fromCharCode(companion.name.runes.first),
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w900,
            ),
          ),
        );
        return Padding(
          padding: EdgeInsets.symmetric(
            horizontal: vertical ? 0 : 2,
            vertical: vertical ? 7 : 0,
          ),
          child: Tooltip(
            message: _companionAssistUsedThisRound && !allUsed
                ? '${companion.name} · 本回合已援助，下一回合恢复'
                : '${companion.name} · 剩余$remaining个限定技',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _canAct ? () => _openCompanionSkills(companion) : null,
              child: AnimatedScale(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOutCubic,
                scale: selected ? 1.06 : 1.0,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOutCubic,
                  width: avatarSize,
                  height: avatarSize,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xff222931),
                    border: Border.all(
                      color: dim ? Colors.white38 : Colors.white.withValues(alpha: selected ? 1 : .8),
                      width: 1,
                    ),
                    boxShadow: [
                      const BoxShadow(color: Colors.black54, blurRadius: 6, offset: Offset(0, 2)),
                      if (selected && !dim) ...const [
                        BoxShadow(color: Colors.white24, blurRadius: 8, spreadRadius: 3),
                        BoxShadow(color: Colors.white, spreadRadius: 3),
                        BoxShadow(color: Color(0xff27303a), spreadRadius: 2),
                      ],
                    ],
                  ),
                  padding: const EdgeInsets.all(1),
                  child: Stack(
                    fit: StackFit.expand,
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      ClipOval(
                        key: ValueKey('assist-portrait-${companion.id}'),
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 160),
                          opacity: dim ? .48 : 1,
                          child: ColorFiltered(
                            // Rec. 709 luminance, preserving the source alpha.
                            colorFilter: dim
                                ? const ColorFilter.matrix(<double>[
                                    .2126, .7152, .0722, 0, 0,
                                    .2126, .7152, .0722, 0, 0,
                                    .2126, .7152, .0722, 0, 0,
                                    0, 0, 0, 1, 0,
                                  ])
                                : const ColorFilter.mode(Colors.transparent, BlendMode.dst),
                            child: source.isEmpty ? fallback : Transform.scale(
                              scale: hasAvatar ? 1 : 1.42,
                              alignment: Alignment.topCenter,
                              child: _BattleImage(
                                source: source,
                                fallback: fallback,
                                logicalWidth: avatarSize,
                                maxCacheWidth: large ? 208 : 192,
                                fit: BoxFit.cover,
                                alignment: hasAvatar ? Alignment.center : Alignment.topCenter,
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (!allUsed)
                        Positioned(
                          left: -2, right: -2, bottom: -10,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              for (var i = 0; i < remaining; i++)
                                Container(
                                  margin: const EdgeInsets.symmetric(horizontal: 1.5),
                                  width: 4, height: 4,
                                  decoration: BoxDecoration(
                                    color: dim ? Colors.white38 : _BattleColors.text,
                                    shape: BoxShape.circle,
                                    boxShadow: const [BoxShadow(color: Colors.black87, blurRadius: 3)],
                                  ),
                                ),
                            ]),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(growable: false),
    );
  }

  bool _canConfirmCurrentSelection() {
    if (!_canAct) return false;
    if (_activeCategory == _BattleCommandCategory.items) {
      return _selectedItemId != null && _canUseItem(_selectedItemId!);
    }
    if (_activeCategory == _BattleCommandCategory.companions) {
      final selected = _selectedCompanionSkill();
      return !_companionAssistUsedThisRound &&
          selected != null &&
          !_usedCompanionSkillIds.contains(selected.value.id);
    }
    return _selectedSkillName != null && _canUseSkill(_selectedSkillName!);
  }

  Widget _buildActionUiVisibility({required Widget child}) {
    final visible = _canAct;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      opacity: visible ? 1 : _activeSkillVfx != null ? 0 : .38,
      child: IgnorePointer(
        ignoring: !visible,
        child: child,
      ),
    );
  }


  bool get _hasSelection => switch (_activeCategory) {
    _BattleCommandCategory.items => _selectedItemId != null,
    _BattleCommandCategory.companions => _selectedCompanionSkillId != null,
    _BattleCommandCategory.skills => _selectedSkillName != null,
    null => false,
  };

  String get _commandLabel => switch (_activeCategory) {
    _BattleCommandCategory.items => '使用',
    _BattleCommandCategory.companions => '援助',
    _ => '施放',
  };

  bool get _basicReady => _activeCategory == _BattleCommandCategory.skills &&
      _selectedSkillName == null && _canUseSkill('普通攻击');

  bool get _canTargetEnemy =>
      _activeCategory == _BattleCommandCategory.skills &&
      _draggingSkillName == null &&
      (_basicReady || (_canConfirmCurrentSelection() &&
          !_skillFor(_selectedSkillName!).isSelfAction));

  void _executeCommand() {
    if (!_canAct) return;
    if (_basicReady) {
      unawaited(_useSkill('普通攻击'));
    } else if (_canConfirmCurrentSelection()) {
      _handleConfirm();
    }
  }

  Widget _buildLandscapeRailButton({
    required String label,
    required _CommandMark icon,
    required bool selected,
    required bool veryShort,
    required VoidCallback? onTap,
  }) {
    final ink = selected ? const Color(0xff17191c) : Colors.white;
    return Semantics(
      button: true, selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: veryShort ? 33 : 42,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            color: selected ? _BattleColors.text : const Color(0x9610161b),
            border: Border.all(color: selected ? Colors.white70 : Colors.white24, width: .7),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _CommandGlyph(icon, color: ink, size: veryShort ? 19 : 22),
            const SizedBox(width: 5),
            Text(label, style: TextStyle(color: ink, fontFamily: "NovelMiSans", fontSize: veryShort ? 11 : 13, fontWeight: FontWeight.w600)),
          ]),
        ),
      ),
    );
  }

  Widget _buildLandscapeCommandRail({required bool veryShort}) {
    final isItems = _activeCategory == _BattleCommandCategory.items;
    final isCompanions = _activeCategory == _BattleCommandCategory.companions;
    final isSkills = !isItems && !isCompanions;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        veryShort ? 4 : 5,
        veryShort ? 4 : 7,
        veryShort ? 4 : 6,
        veryShort ? 4 : 7,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _buildLandscapeRailButton(
            label: '行动',
            icon: _CommandMark.action,
            selected: isSkills,
            veryShort: veryShort,
            onTap: _canAct
                ? () => _toggleCategory(_BattleCommandCategory.skills)
                : null,
          ),
          SizedBox(height: veryShort ? 6 : 8),
          _buildLandscapeRailButton(
            label: '道具',
            icon: _CommandMark.items,
            selected: isItems,
            veryShort: veryShort,
            onTap: _canAct
                ? () => _toggleCategory(_BattleCommandCategory.items)
                : null,
          ),
          SizedBox(height: veryShort ? 6 : 8),
          _buildLandscapeRailButton(
            label: '逃跑',
            icon: _CommandMark.retreat,
            selected: false,
            veryShort: veryShort,
            onTap: _canAct ? () => unawaited(_confirmEscape()) : null,
          ),
        ],
      ),
    );
  }

  Widget _buildLandscapeCompanionRail({required bool veryShort}) {
    if (_battleCompanions.isEmpty) return const SizedBox.shrink();
    
    return Padding(
      padding: EdgeInsets.fromLTRB(
        veryShort ? 4 : 6,
        veryShort ? 5 : 7,
        veryShort ? 4 : 5,
        veryShort ? 5 : 7,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Flexible(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Center(
                child: _buildCompanionAvatarStrip(
                  vertical: true,
                  dense: true,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLandscapeActionSummary({required bool veryShort}) {
    if (_draggingSkillName != null) return const SizedBox.shrink();
    final isItems = _activeCategory == _BattleCommandCategory.items;
    final isCompanions = _activeCategory == _BattleCommandCategory.companions;

    String title = '';
    String detail = '点击敌人普攻   ·   上滑技能卡施放';
    if (isItems) {
      title = '道具';
      final selected = _selectedItemId == null
          ? null
          : _battleItemById(_selectedItemId!);
      detail = selected == null
          ? '选择要使用的道具'
          : '${selected.name} · ${selected.effectLabel}';
    } else if (isCompanions) {
      final selected = _selectedCompanionSkill();
      title = selected?.value.name ?? _currentSupport?.name ?? '角色援助';
      detail = selected != null
          ? selected.value.detail
          : (_companionAssistUsedThisRound
              ? '本回合援助已使用 · 下一回合恢复'
              : '点击查看技能，或上滑释放援助');
    } else if (_selectedSkillName != null) {
      for (final skill in _availableSkills) {
        if (skill.name == _selectedSkillName) {
          title = skill.name;
          detail = skill.detail;
          break;
        }
      }
    }

    return Center(
      child: Container(
        padding: EdgeInsets.symmetric(vertical: _hasSelection ? 1 : 4).copyWith(left: 14, right: _hasSelection ? 2 : 14),
        decoration: BoxDecoration(
          color: const Color(0x88101519),
          border: Border.all(color: Colors.white12, width: .6),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (title.isNotEmpty) ...[
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 104),
              child: Text(title, overflow: TextOverflow.ellipsis, maxLines: 1,
                style: TextStyle(color: Colors.white, fontSize: veryShort ? 11 : 13, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(width: 10),
          ],
          Flexible(child: Text(detail, overflow: TextOverflow.ellipsis, maxLines: 1,
            style: TextStyle(color: Colors.white.withValues(alpha: .83), fontSize: veryShort ? 10 : 12))),
          if (_hasSelection) ...[
            const SizedBox(width: 10),
            _selectionButton(compact: veryShort),
          ],
        ]),
      ),
    );
  }

  Widget _selectionButton({required bool compact}) {
    return FilledButton(
      key: const ValueKey('battle-primary-action'),
      onPressed: _canConfirmCurrentSelection() ? _executeCommand : null,
      style: FilledButton.styleFrom(
        minimumSize: Size(compact ? 52 : 64, compact ? 24 : 30),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        backgroundColor: _BattleColors.text,
        foregroundColor: const Color(0xff141719),
        disabledForegroundColor: Colors.white60,
        disabledBackgroundColor: Colors.white12,
        textStyle: const TextStyle(fontFamily: 'NovelMiSans', fontSize: 12, fontWeight: FontWeight.w700),
      ),
      child: Text(_commandLabel),
    );
  }

  Widget _buildLandscapeCenterTray({required bool veryShort, required bool compact}) {
    final isItems = _activeCategory == _BattleCommandCategory.items;
    final isCompanions = _activeCategory == _BattleCommandCategory.companions;
    return Column(children: [
      SizedBox(
        height: veryShort ? 28 : 36,
        child: _buildLandscapeActionSummary(veryShort: veryShort),
      ),
      Expanded(child: isItems
        ? _itemOrders(true)
        : isCompanions ? _assistHand(compact)
        : _buildSkillCards(compact: compact)),
    ]);
  }

  Widget _buildControls({required bool compact, bool landscape = false}) {
    // skills 是战斗页的默认模式。某些短暂状态（敌方行动、眩晕）
    // 会把 _activeCategory 暂时置空，但视觉上不应该让用户误以为切到了别的模式。
    final bool isItems = _activeCategory == _BattleCommandCategory.items;
    final bool isCompanions =
        _activeCategory == _BattleCommandCategory.companions;
    final bool isSkills = !isItems && !isCompanions;

    YoranBattleSkill? selectedSkill;
    if (isSkills && _selectedSkillName != null) {
      for (final skill in _availableSkills) {
        if (skill.name == _selectedSkillName) {
          selectedSkill = skill;
          break;
        }
      }
    }



    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            Color(0x00080A0C),
            Color(0x18080A0C),
            Color(0x52080A0C),
            Color(0xA6080A0C),
          ],
          stops: <double>[0, .20, .60, 1],
        ),
      ),
      padding: EdgeInsets.only(
        top: landscape ? 6 : (compact ? 7 : 10),
        bottom: math.max(
          landscape ? 4.0 : (compact ? 4.0 : 10.0),
          MediaQuery.viewPaddingOf(context).bottom,
        ).toDouble(),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: EdgeInsets.symmetric(horizontal: landscape ? 12 : (compact ? 8 : 16)),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          _buildMenuTab(
                            label: '行动',
                            symbol: _CommandMark.action,
                            isSelected: isSkills,
                            large: landscape,
                            onTap: () {
                              if (_canAct) {
                                _toggleCategory(_BattleCommandCategory.skills);
                              }
                            },
                          ),
                          const SizedBox(width: 6),
                          _buildMenuTab(
                            label: '道具',
                            symbol: _CommandMark.items,
                            isSelected: isItems,
                            large: landscape,
                            onTap: () {
                              if (_canAct) {
                                _toggleCategory(_BattleCommandCategory.items);
                              }
                            },
                          ),
                          const SizedBox(width: 6),
                          _buildEscapeAction(large: landscape),
                          if (_battleCompanions.isNotEmpty) ...<Widget>[
                            const SizedBox(width: 7),
                            _buildCompanionAvatarStrip(large: landscape),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                if (_hasSelection) ...[
                  const SizedBox(width: 8),
                  _selectionButton(compact: false),
                ],
              ],
            ),
          ),
          // 技能说明永远占据固定高度：选中技能只替换内容，不改变整个操作区高度。
          // 这样点击/抬起卡牌时，手牌和上方战场都不会被重新顶动。
          SizedBox(
            height: compact ? 48 : 54,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 140),
              layoutBuilder: (currentChild, previousChildren) => Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  ...previousChildren,
                  if (currentChild != null) currentChild,
                ],
              ),
              child: isCompanions
                  ? Container(
                      key: ValueKey<String>(
                        _companionAssistUsedThisRound
                            ? 'companion-rule-locked'
                            : 'companion-rule-ready',
                      ),
                      width: double.infinity,
                      margin: EdgeInsets.symmetric(
                        horizontal: compact ? 10 : 18,
                        vertical: 4,
                      ),
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? 10 : 12,
                        vertical: compact ? 6 : 7,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0x32080A0C),
                        border: Border(
                          top: BorderSide(
                            color: Colors.white.withOpacity(.12),
                            width: .8,
                          ),
                        ),
                      ),
                      child: Row(
                        children: <Widget>[
                          Icon(
                            _companionAssistUsedThisRound
                                ? Icons.schedule_rounded
                                : Icons.person_add_alt_1_rounded,
                            size: compact ? 15 : 17,
                            color: Colors.white.withOpacity(
                              _companionAssistUsedThisRound ? .82 : .68,
                            ),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              _companionAssistUsedThisRound
                                  ? '本回合援助已使用 · 下一回合恢复'
                                  : '援助每回合可发动 1 次 · 选择援助技能后执行',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withOpacity(
                                  _companionAssistUsedThisRound ? .88 : .74,
                                ),
                                fontSize: compact ? 10.2 : 10.8,
                                fontWeight: FontWeight.w700,
                                letterSpacing: .12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : selectedSkill == null
                      ? const SizedBox.expand(
                          key: ValueKey<String>('skill-detail-empty'),
                        )
                      : Container(
                          key: ValueKey<String>('skill-detail-${selectedSkill.name}'),
                      width: double.infinity,
                      margin: EdgeInsets.symmetric(
                        horizontal: compact ? 10 : 18,
                        vertical: 4,
                      ),
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? 10 : 12,
                        vertical: compact ? 6 : 7,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0x3A080A0C),
                        border: Border(
                          top: BorderSide(
                            color: Colors.white.withOpacity(.10),
                            width: .7,
                          ),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: compact ? 92 : 132,
                            ),
                            child: Text(
                              selectedSkill.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _BattleColors.text,
                                fontFamily: 'WenJinMinchoP0',
                                fontSize: 11.8,
                                fontWeight: FontWeight.w800,
                                letterSpacing: .6,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            width: 1,
                            height: compact ? 15 : 19,
                            color: Colors.white.withOpacity(.16),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              selectedSkill.detail,
                              maxLines: compact ? 1 : 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withOpacity(.90),
                                fontSize: compact ? 10.5 : 11.0,
                                height: 1.24,
                                fontWeight: FontWeight.w500,
                                letterSpacing: .04,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
          SizedBox(
            height: compact ? 142 : 148,
            child: isSkills
                ? _buildSkillCards(compact: true, portrait: true)
                : isItems
                    ? _itemOrders(compact)
                    : _assistHand(true),
          ),
        ],
      ),
    );
  }

  Widget _buildMenuTab({
    required String label,
    required _CommandMark symbol,
    required bool isSelected,
    required VoidCallback onTap,
    bool large = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOutCubic,
        height: large ? 42 : 36,
        padding: EdgeInsets.symmetric(horizontal: large ? 10 : 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
          color: isSelected
              ? const Color(0xFFF0EEE8)
              : Colors.white.withOpacity(.025),
          border: Border.all(
            color: isSelected
                ? const Color(0xFFF0EEE8)
                : Colors.white.withOpacity(.24),
            width: isSelected ? .9 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _CommandGlyph(symbol, color: isSelected ? const Color(0xff15191c) : Colors.white, size: 20),
            const SizedBox(width: 3),
            Text(
              label,
              style: TextStyle(
                color: isSelected
                    ? const Color(0xFF0B0C0E)
                    : Colors.white.withOpacity(.80),
                fontSize: large ? 14.0 : 12.2,
                height: 1,
                fontWeight: FontWeight.w800,
                letterSpacing: .8,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEscapeAction({bool large = false}) {
    return GestureDetector(
      onTap: _canAct ? () => unawaited(_confirmEscape()) : null,
      behavior: HitTestBehavior.opaque,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 150),
        opacity: _canAct ? 1 : .36,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOutCubic,
          height: large ? 42 : 36,
          padding: EdgeInsets.symmetric(horizontal: large ? 10 : 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: Colors.white.withOpacity(.025),
            border: Border.all(
              color: Colors.white.withOpacity(.24),
              width: 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const _CommandGlyph(_CommandMark.retreat, color: Colors.white, size: 20),
              const SizedBox(width: 3),
              Text(
                '逃跑',
                style: TextStyle(
                  color: Colors.white.withOpacity(.80),
                  fontSize: large ? 14.0 : 12.2,
                  height: 1,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .8,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSettlementRewards(YoranBattleOutcome outcome) {
    if (outcome != YoranBattleOutcome.victory) {
      if (outcome == YoranBattleOutcome.escaped) {
        return Text(
          '脱离战斗不会获得战斗奖励。',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white.withOpacity(.48),
            fontSize: 11.5,
            height: 1.55,
          ),
        );
      }
      if (_retryError.isEmpty) return const SizedBox.shrink();
      return Text(
        _retryError,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Color(0xFFFF8B8B),
          fontSize: 10.5,
          height: 1.35,
        ),
      );
    }
    if (_settlingItems) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 1.5),
            ),
            SizedBox(width: 9),
            Text('正在结算奖励…', style: TextStyle(color: Colors.white60, fontSize: 11.5)),
          ],
        ),
      );
    }
    if (_settlementError.isNotEmpty) {
      return TextButton.icon(
        onPressed: () => unawaited(
          _settleBattle(outcome, returnAfterSettlement: false),
        ),
        icon: const Icon(Icons.refresh_rounded, size: 15),
        label: Text(_settlementError),
      );
    }

    final rewards = <Widget>[];
    final progress = _battleSettlement['progress'];
    if (progress is Map) {
      final xp = progress['xp_gained'] ?? 0;
      if (xp != 0) {
        rewards.add(_buildRewardRow(Icons.trending_up_rounded,
            "Lv.${progress['level']} · ${progress['xp']}/${progress['xp_required']}", '+$xp'));
      }
      if (progress['affection_delta'] == 1) {
        rewards.add(_buildRewardRow(Icons.favorite_border_rounded, '好感', '+1'));
      }
    }
    final rawScore = _battleSettlement['score_reward'];
    if (rawScore is Map) {
      final gained = int.tryParse('${rawScore['score'] ?? 0}') ?? 0;
      if (gained > 0) {
        rewards.add(_buildRewardRow(Icons.auto_awesome_rounded, '星块', '×$gained'));
      }
    }
    final rawAcquired = _battleSettlement['acquired'];
    if (rawAcquired is List) {
      for (final raw in rawAcquired) {
        if (raw is! Map) continue;
        final name = '${raw['name'] ?? ''}'.trim();
        if (name.isEmpty) continue;
        final quantity = int.tryParse('${raw['quantity'] ?? 1}') ?? 1;
        final quality = int.tryParse('${raw['quality'] ?? 0}') ?? 0;
        rewards.add(_buildRewardRow(
          Icons.inventory_2_outlined,
          name,
          quality > 0
              ? 'Q$quality${quantity > 1 ? ' · ×$quantity' : ''}'
              : quantity > 1
                  ? '×$quantity'
                  : '获得',
        ));
      }
    }
    final rawSkill = _battleSettlement['skill_reward'];
    if (rawSkill is Map) {
      final name = '${rawSkill['name'] ?? ''}'.trim();
      if (name.isNotEmpty) {
        final quality = int.tryParse('${rawSkill['quality'] ?? 0}') ?? 0;
        rewards.add(_buildRewardRow(
          Icons.bolt_rounded,
          name,
          quality > 0 ? '新技能 · Q$quality' : '新技能',
        ));
      }
    }
    if (!_settlementAccepted) return const SizedBox(height: 18);
    if (rewards.isEmpty) {
      return Text(
        '本场没有额外战利品',
        style: TextStyle(color: Colors.white70, fontSize: 13),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          '获得奖励',
          style: TextStyle(
            color: Colors.white70,
            fontSize: 12,
            letterSpacing: 1.6,
          ),
        ),
        const SizedBox(height: 10),
        ...rewards,
      ],
    );
  }

  Widget _buildRewardRow(IconData icon, String name, String trailing) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(.07),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withOpacity(.08), width: .7),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 15, color: _BattleColors.accent),
          const SizedBox(width: 9),
          Expanded(
            child: Text(name, style: const TextStyle(color: Colors.white, fontSize: 13)),
          ),
          Text(
            trailing,
            style: TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildEndOverlay(YoranBattleOutcome outcome) {
    final title = switch (outcome) {
      YoranBattleOutcome.victory => '战斗胜利',
      YoranBattleOutcome.defeat => '战斗失败',
      YoranBattleOutcome.escaped => '逃跑成功',
    };

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: ColoredBox(
            color: const Color(0xC7000000),
            child: Center(
              child: Transform.translate(
                offset: Offset(0, 12 * (1 - value)),
                child: SingleChildScrollView(child:child),
              ),
            ),
          ),
        );
      },
      child: Container(
        width: 340,
        padding: const EdgeInsets.fromLTRB(22, 23, 22, 18),
        decoration: BoxDecoration(
          color: const Color(0xee0b1318),
          border: Border.all(
            color: _BattleColors.accent.withValues(alpha:.36),
            width: .8,
          ),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0xB8000000),
              blurRadius: 32,
              offset: Offset(0, 16),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text('第 $_round 回合',style:const TextStyle(color:_BattleColors.accent,letterSpacing:2,fontSize:12)),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _BattleColors.text,
                fontFamily: 'WenJinMinchoP0',
                fontSize: 21,
                fontWeight: FontWeight.w700,
                letterSpacing: 2.6,
              ),
            ),
            const SizedBox(height: 15),
            _buildSettlementRewards(outcome),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                if (outcome == YoranBattleOutcome.defeat) ...<Widget>[
                  Expanded(
                    child: SizedBox(
                      height: 42,
                      child: TextButton(
                        onPressed: _settlingItems ||
                                _retryingBattle ||
                                !_canRetryBattleWithCatEye
                            ? null
                            : () => unawaited(_retryBattleWithCatEyeStone()),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white.withOpacity(.78),
                          disabledForegroundColor: Colors.white.withOpacity(.25),
                          backgroundColor: Colors.transparent,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.zero,
                            side: BorderSide(
                              color: Colors.white.withOpacity(.12),
                              width: .8,
                            ),
                          ),
                        ),
                        child: _retryingBattle
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 1.6),
                              )
                            : Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  const Text(
                                    '重试',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: .4,
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    '×',
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(.52),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: Image.asset(
                                      _catEyeStoneAssetPath,
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, __, ___) => const Icon(
                                        Icons.remove_red_eye_outlined,
                                        size: 16,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 9),
                                  Text(
                                    '$_battleRetriesRemaining/$_battleRetryLimit',
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(.46),
                                      fontSize: 10.2,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: .2,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: SizedBox(
                    height: 42,
                    child: FilledButton(
                      onPressed: _settlingItems
                          ? null
                          : () => unawaited(_settleBattle(
                                outcome,
                                returnAfterSettlement: true,
                              )),
                      style: FilledButton.styleFrom(
                        backgroundColor: _BattleColors.text,
                        foregroundColor: _BattleColors.background,
                        disabledBackgroundColor: Colors.white12,
                        disabledForegroundColor: Colors.white30,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.zero,
                        ),
                      ),
                      child: Text(
                        outcome == YoranBattleOutcome.victory
                            ? '领取并继续'
                            : '继续剧情',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          letterSpacing: .5,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BattleColors {
  static const Color background = Color(0xFF08090B);

  static const Color borderBright = Color(0x32FFFFFF);

  static const Color text = Color(0xFFF1EFE9);

  // 白色调承担交互强调，玩家与能量仅保留轻微灰青层次。
  static const Color accent = Color(0xFFE7E4DC);
  static const Color player = Color(0xFFA7B6AC);
  static const Color energy = Color(0xFF91A3B0);
  static const Color enemy = Color(0xFFB97A7A);
}

/// 统一战斗页图片加载策略。图片只按当前显示宽度解码，避免手机浏览器
/// 把 2K/4K 原图全部展开成大尺寸纹理；同时兼容网络地址与本地资源路径。
class _BattleImage extends StatelessWidget {
  const _BattleImage({
    required this.source,
    required this.fallback,
    required this.logicalWidth,
    this.maxCacheWidth = 1280,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
  });

  final String source;
  final Widget fallback;
  final double logicalWidth;
  final int maxCacheWidth;
  final BoxFit fit;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    final path = source.trim();
    if (path.isEmpty) return fallback;

    final pixelRatio = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 3.0);
    final cacheWidth = (logicalWidth * pixelRatio)
        .round()
        .clamp(1, maxCacheWidth)
        .toInt();
    final errorBuilder = (
      BuildContext _,
      Object __,
      StackTrace? ___,
    ) => fallback;

    if (path.startsWith('http://') || path.startsWith('https://')) {
      return Image.network(
        path,
        fit: fit,
        alignment: alignment,
        cacheWidth: cacheWidth,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
        errorBuilder: errorBuilder,
      );
    }
    return Image.asset(
      path,
      fit: fit,
      alignment: alignment,
      cacheWidth: cacheWidth,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
      errorBuilder: errorBuilder,
    );
  }
}

class _BattleSceneBackground extends StatelessWidget {
  const _BattleSceneBackground({required this.image});

  final String image;

  @override
  Widget build(BuildContext context) {
    final path = image.trim();
    final fallback = RepaintBoundary(
      child: Image.asset(
        'assets/images/novel/duel_court.png',
        fit: BoxFit.cover,
        alignment: const Alignment(.12, 0),
        errorBuilder: (_, _, _) => const ColoredBox(color: Color(0xff13212b)),
      ),
    );
    if (path.isEmpty) return fallback;

    final imageWidget = _BattleImage(
      source: path,
      fallback: fallback,
      logicalWidth: MediaQuery.sizeOf(context).width,
      maxCacheWidth: 1600,
    );

    return RepaintBoundary(
      child: Transform.scale(scale: 1.06, child: imageWidget),
    );
  }
}

class _BattleEffectStatusVisual {
  const _BattleEffectStatusVisual({
    required this.kind,
    required this.color,
    required this.turns,
  });

  final String kind;
  final Color color;
  final int turns;
}

class _BattleEffectStatusStrip extends StatelessWidget {
  const _BattleEffectStatusStrip({
    required this.statuses,
    this.alignEnd = false,
    this.compact = false,
  });

  final List<_BattleEffectStatusVisual> statuses;
  final bool alignEnd;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (statuses.isEmpty) return const SizedBox.shrink();
    final key = statuses
        .map((status) => '${status.kind}:${status.color.value}:${status.turns}')
        .join('|');
    final rows = <List<_BattleEffectStatusVisual>>[];
    for (var start = 0; start < statuses.length; start += 5) {
      rows.add(statuses.sublist(start, math.min(start + 5, statuses.length)));
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      child: Column(
        key: ValueKey<String>(key),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment:
            alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: <Widget>[
          for (var rowIndex = 0; rowIndex < rows.length; rowIndex++) ...<Widget>[
            Wrap(
              alignment: alignEnd ? WrapAlignment.end : WrapAlignment.start,
              runAlignment: alignEnd ? WrapAlignment.end : WrapAlignment.start,
              spacing: compact ? 5 : 6,
              runSpacing: 4,
              children: rows[rowIndex]
                  .map(
                    (status) => _BattleEffectStatusBadge(
                      status: status,
                      compact: compact,
                    ),
                  )
                  .toList(growable: false),
            ),
            if (rowIndex != rows.length - 1) const SizedBox(height: 4),
          ],
        ],
      ),
    );
  }
}

class _BattleEffectStatusBadge extends StatelessWidget {
  const _BattleEffectStatusBadge({
    required this.status,
    required this.compact,
  });

  final _BattleEffectStatusVisual status;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    // 状态只靠图标识别，所以图标本体保持足够大：竖屏 28，紧凑模式 24。
    // 外层状态槽稍大于图标，既保证轮廓清晰，也给 WebP 留出安全边距。
    final badgeSize = compact ? 30.0 : 34.0;
    final iconSize = compact ? 24.0 : 28.0;
    final pipSize = compact ? 3.0 : 3.5;
    final pipCount = status.turns.clamp(1, 3).toInt();
    return SizedBox(
      width: badgeSize,
      height: badgeSize + (compact ? 5 : 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: badgeSize,
            height: badgeSize,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: status.color.withOpacity(.17),
              borderRadius: BorderRadius.circular(badgeSize * .30),
              border: Border.all(
                color: status.color.withOpacity(.72),
                width: compact ? .85 : 1.0,
              ),
              boxShadow: const <BoxShadow>[
                BoxShadow(
                  color: Color(0x72000000),
                  blurRadius: 3,
                  offset: Offset(0, 1),
                ),
              ],
            ),
            child: SizedBox(
              width: iconSize,
              height: iconSize,
              child: Image.asset(
                _battleStatusAssetPath(status.kind),
                fit: BoxFit.contain,
                filterQuality: FilterQuality.high,
                errorBuilder: (context, error, stackTrace) => Icon(
                  _battleStatusFallbackIcon(status.kind),
                  size: compact ? 20.0 : 23.0,
                  color: status.color,
                ),
              ),
            ),
          ),
          SizedBox(height: compact ? 1 : 2),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: List<Widget>.generate(
              pipCount,
              (_) => Container(
                width: pipSize,
                height: pipSize,
                margin: EdgeInsets.symmetric(horizontal: compact ? .7 : .8),
                decoration: BoxDecoration(
                  color: status.color.withOpacity(.90),
                  shape: BoxShape.circle,
                ),
              ),
              growable: false,
            ),
          ),
        ],
      ),
    );
  }
}


class _BattleFooting extends CustomPainter {
  const _BattleFooting(this.ink);
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(1, size.height / size.width);
    final bounds = Rect.fromCircle(center: Offset.zero, radius: size.width / 2);
    canvas.drawOval(bounds, Paint()..shader = RadialGradient(
      colors: [const Color(0xCE070B11), const Color(0x90101A23),
        ink.withValues(alpha: .085), ink.withValues(alpha: 0)],
      stops: const [0,.46,.73,1],
    ).createShader(bounds));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BattleFooting old) => old.ink != ink;
}

/// A contact spark in fighter space. Its timeline starts at damage application.
class _ContactSpark extends CustomPainter {
  _ContactSpark(this.phase, this.critical, this.fromLeft) : super(repaint: phase);
  final Animation<double> phase;
  final bool critical;
  final bool fromLeft;

  @override
  void paint(Canvas canvas, Size size) {
    final t = (phase.value * 1.48).clamp(0.0, 1.0).toDouble();
    if (t <= 0 || t >= 1) return;
    final reach = Curves.easeOutCubic.transform(t);
    final alpha = (1-t)*(1-t);
    final radius = size.shortestSide * (critical ? .64 : .48);
    canvas.translate(size.width/2, size.height/2);
    if (!fromLeft) canvas.scale(-1, 1);
    final tint = critical ? const Color(0xffffbf54) : const Color(0xffffecc6);
    final brush = Paint()..strokeCap = StrokeCap.round;
    canvas.drawCircle(Offset.zero, radius, brush..shader = RadialGradient(
      colors: [Colors.white.withValues(alpha:alpha),tint.withValues(alpha:alpha*.44),tint.withValues(alpha:0)],
      stops: const [0,.22,1],
    ).createShader(Rect.fromCircle(center: Offset.zero,radius:radius)));
    brush.shader = null;
    for (int i=0;i<(critical ? 19 : 11);i++) {
      final angle = i * 2.4;
      final dir = Offset(math.cos(angle), math.sin(angle));
      final extent = radius * (1 + (i%5)*.16);
      canvas.drawLine(dir*extent*reach*.48,dir*extent*reach,
        brush..color=tint.withValues(alpha:1-t)..strokeWidth=(1-t)*(1.6+i%3));
    }
    canvas.rotate(-.67);
    final x=radius*(reach*1.3-.45);
    final arc=Path()..moveTo(x-radius*1.36,6)
      ..quadraticBezierTo(x,-14*(1-t),x+radius*.76,-3)
      ..quadraticBezierTo(x,4,x-radius*1.36,6);
    canvas.drawPath(arc,brush..color=Colors.white.withValues(alpha:1-t));
  }

  @override
  bool shouldRepaint(_ContactSpark old) => old.phase != phase ||
      old.critical != critical || old.fromLeft != fromLeft;
}

class _AnimatedBattleFighter extends StatelessWidget {
  const _AnimatedBattleFighter({
    super.key,
    required this.name,
    required this.portrait,
    required this.width,
    required this.height,
    required this.isPlayer,
    required this.attack,
    required this.approach,
    required this.damage,
    required this.breath,
    required this.entrance, 
    this.dodge,
    this.heal,
    this.rest,
    this.guard,
    this.guardImpact,
    this.isGuarding = false,
    this.criticalHit = false,
  });

  final String name;
  final String portrait;
  final double width;
  final double height;
  final bool isPlayer;
  final double approach;
  final AnimationController attack;
  final AnimationController damage;
  final AnimationController breath;
  final Animation<double> entrance; 
  final AnimationController? dodge;
  final AnimationController? heal;
  final AnimationController? rest;
  final AnimationController? guard;
  final AnimationController? guardImpact;
  final bool isGuarding;
  final bool criticalHit;

  double _criticalReaction(double t) {
    if (!criticalHit || t <= 0 || t >= 1) return 0;
    if (t <= .18) {
      return Curves.easeOutCubic.transform((t / .18).clamp(0.0, 1.0));
    }
    if (t <= .34) return 1;
    return 1 - Curves.easeOutCubic.transform(
      ((t - .34) / .66).clamp(0.0, 1.0),
    );
  }

  // Both attack controllers meet the contact pose at 45% of the clip.
  double _dash(double t) {
    final side = isPlayer ? 1.0 : -1.0;
    final reach = approach;
    if (t < .18) return -side * 9 * Curves.easeOutQuad.transform(t / .18);
    if (t < .45) return side * _mix(-9, reach,
        Curves.easeInQuad.transform((t - .18) / .27));
    return side * reach * (1 - Curves.easeOutCubic.transform((t - .45) / .55));
  }

  double _dashScale(double t) {
    if (t < .18) return _mix(1, .96, t / .18);
    if (t < .45) return _mix(.96, 1.08, (t - .18) / .27);
    return _mix(1.08, 1, Curves.easeOutCubic.transform((t - .45) / .55));
  }

  @override
  Widget build(BuildContext context) {
    final listenables = <Listenable>[attack, damage, breath, entrance];
    if (dodge != null) listenables.add(dodge!);
    if (heal != null) listenables.add(heal!);
    if (rest != null) listenables.add(rest!);
    if (guard != null) listenables.add(guard!);
    if (guardImpact != null) listenables.add(guardImpact!);

    return AnimatedBuilder(
      animation: Listenable.merge(listenables),
      child: RepaintBoundary(
        child: _BattlePortrait(
          name: name,
          portrait: portrait,
          width: width,
          height: height,
          isPlayer: isPlayer,
        ),
      ),
      builder: (context, child) {
        final entranceT = Curves.easeOutCubic.transform(
          ((entrance.value - 0.8) / 0.2).clamp(0.0, 1.0),
        );
        final entranceOffset = isPlayer 
            ? -72 * (1 - entranceT) 
            : 72 * (1 - entranceT);

        final damageWave = math.sin(damage.value * math.pi * 6) *
            (1 - damage.value);
        final dodgeWave = math.sin((dodge?.value ?? 0) * math.pi);
        final healT = heal?.value ?? 0;
        final restT = rest?.value ?? 0;
        final guardT = guard?.value ?? 0;
        final guardImpactT = guardImpact?.value ?? 0;
        final breathWave = math.sin(breath.value * math.pi);
        final criticalReaction = _criticalReaction(damage.value);
        final knockbackDirection = isPlayer ? -1.0 : 1.0;
        
        final x = _dash(attack.value) +
            damageWave * 4 + knockbackDirection * 17 * math.sin(math.pi * math.min(1.0, damage.value * 2.8)) +
            dodgeWave * 20 +
            entranceOffset +
            knockbackDirection * 20 * criticalReaction;
        final y = -dodgeWave * 20 - breathWave * 2.4 + 4 * criticalReaction;
        final scale = _dashScale(attack.value) *
            (1 + breathWave * .008) *
            (1 - .025 * criticalReaction);
        final damageFlash = math
            .sin(damage.value * math.pi)
            .clamp(0.0, 1.0)
            .toDouble();

        return Transform.translate(
          offset: Offset(x, y),
          child: Opacity(
            opacity: entranceT,
            child: Transform.rotate(
              angle: damageWave * .045 +
                  knockbackDirection * .18 * criticalReaction,
              child: Transform.scale(
                scale: scale,
                alignment: Alignment.bottomCenter,
                child: ColorFiltered(
                  colorFilter: ColorFilter.mode(
                    const Color(0xFFF56C6C).withOpacity(damageFlash * .26),
                    BlendMode.srcATop,
                  ),
                  child: Stack(
                    alignment: Alignment.bottomCenter,
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      if (isPlayer && healT > 0 && healT < 1)
                        ...List<Widget>.generate(10, (index) {
                          final phase = ((healT + index * .095) % 1.0);
                          final opacity = math
                              .sin(phase * math.pi)
                              .clamp(0.0, 1.0)
                              .toDouble();
                          const xOffsets = <double>[
                            -.30, -.21, -.12, -.04, .05,
                            .13, .22, .29, -.16, .17,
                          ];
                          final drift =
                              math.sin((phase + index) * math.pi * 2) * .025;
                          final size =
                              index % 3 == 0 ? 4.8 : (index.isEven ? 3.8 : 3.0);
                          return Positioned(
                            left: width * (.50 + xOffsets[index] + drift),
                            bottom: height * (.10 + phase * .62),
                            child: Opacity(
                              opacity: (opacity * .95).clamp(0.0, 1.0),
                              child: Container(
                                width: size,
                                height: size,
                                decoration: BoxDecoration(
                                  color: _BattleColors.player,
                                  shape: BoxShape.circle,
                                  boxShadow: <BoxShadow>[
                                    BoxShadow(
                                      color: _BattleColors.player.withOpacity(.82),
                                      blurRadius: 9,
                                      spreadRadius: .8,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }),
                      if (isPlayer && restT > 0 && restT < 1)
                        ...List<Widget>.generate(12, (index) {
                          final phase = ((restT + index * .078) % 1.0);
                          final opacity = math
                              .sin(phase * math.pi)
                              .clamp(0.0, 1.0)
                              .toDouble();
                          const xOffsets = <double>[
                            -.32, -.25, -.18, -.11, -.04, .04,
                            .11, .18, .25, .32, -.15, .15,
                          ];
                          final drift =
                              math.cos((phase * 1.4 + index) * math.pi * 2) * .03;
                          final wide = index % 4 == 0;
                          return Positioned(
                            left: width * (.50 + xOffsets[index] + drift),
                            bottom: height * (.08 + phase * .68),
                            child: Opacity(
                              opacity: (opacity * .98).clamp(0.0, 1.0),
                              child: Container(
                                width: wide ? 3.8 : 2.8,
                                height: wide ? 7.0 : 4.8,
                                decoration: BoxDecoration(
                                  color: _BattleColors.energy,
                                  borderRadius: BorderRadius.circular(3),
                                  boxShadow: <BoxShadow>[
                                    BoxShadow(
                                      color: _BattleColors.energy.withOpacity(.88),
                                      blurRadius: 10,
                                      spreadRadius: .7,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }),
                      if (isPlayer && guardT > 0 && guardT < 1)
                        ...List<Widget>.generate(8, (index) {
                          const guardGold = Color(0xFFF6C85F);
                          const xOffsets = <double>[
                            -.28, -.20, -.12, -.04, .06, .14, .22, .30,
                          ];
                          final phase = ((guardT + index * .11) % 1.0);
                          final opacity = math
                              .sin(phase * math.pi)
                              .clamp(0.0, 1.0)
                              .toDouble();
                          final outward = (phase * .08) * (index < 4 ? -1 : 1);
                          final size = index.isEven ? 4.2 : 3.1;
                          return Positioned(
                            left: width * (.50 + xOffsets[index] + outward),
                            bottom: height * (.18 + phase * .50),
                            child: Opacity(
                              opacity: (opacity * .95).clamp(0.0, 1.0),
                              child: Container(
                                width: size,
                                height: size,
                                decoration: BoxDecoration(
                                  color: guardGold,
                                  shape: BoxShape.circle,
                                  boxShadow: <BoxShadow>[
                                    BoxShadow(
                                      color: guardGold.withOpacity(.88),
                                      blurRadius: 10,
                                      spreadRadius: .8,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }),
                      if (isPlayer && guardImpactT > 0 && guardImpactT < 1)
                        ...List<Widget>.generate(14, (index) {
                          const guardGold = Color(0xFFFFD36A);
                          const dx = <double>[
                            -.02, .02, -.06, .06, -.10, .10, -.14, .14,
                            -.18, .18, -.22, .22, -.26, .26,
                          ];
                          const dy = <double>[
                            .02, .04, .08, .10, .14, .16, .21, .23,
                            .29, .31, .38, .40, .47, .50,
                          ];
                          final burst = Curves.easeOutCubic.transform(guardImpactT);
                          final fade = (1 - guardImpactT).clamp(0.0, 1.0);
                          final longSpark = index % 3 == 0;
                          return Positioned(
                            left: width * (.50 + dx[index] * burst),
                            bottom: height * (.38 + dy[index] * burst),
                            child: Transform.rotate(
                              angle: dx[index] * 5.5,
                              child: Opacity(
                                opacity: fade,
                                child: Container(
                                  width: longSpark ? 2.4 : 3.4,
                                  height: longSpark ? 10.0 : 4.2,
                                  decoration: BoxDecoration(
                                    color: guardGold,
                                    borderRadius: BorderRadius.circular(3),
                                    boxShadow: <BoxShadow>[
                                      BoxShadow(
                                        color: guardGold.withOpacity(.95),
                                        blurRadius: 11,
                                        spreadRadius: 1.0,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      if (isPlayer && guardImpactT > 0 && guardImpactT < 1)
                        Positioned(
                          left: width * .32,
                          bottom: height * (.68 + guardImpactT * .08),
                          child: Opacity(
                            opacity: math
                                .sin(guardImpactT * math.pi)
                                .clamp(0.0, 1.0)
                                .toDouble(),
                            child: const Text(
                              '格挡',
                              style: TextStyle(
                                color: Color(0xFFFFD36A),
                                fontFamily: 'WenJinMinchoP0',
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.2,
                                shadows: <Shadow>[
                                  Shadow(
                                    color: Color(0x99FFD36A),
                                    blurRadius: 8,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      if (criticalHit && damage.value > 0 && damage.value < .58)
                        ...List<Widget>.generate(6, (index) {
                          const angles = <double>[
                            -.95, -.55, -.20, .20, .55, .95,
                          ];
                          const xOffsets = <double>[
                            -.22, -.12, -.04, .05, .14, .23,
                          ];
                          final burst = Curves.easeOutCubic.transform(
                            (damage.value / .58).clamp(0.0, 1.0),
                          );
                          final fade = (1 - damage.value / .58)
                              .clamp(0.0, 1.0)
                              .toDouble();
                          final longShard = index == 1 || index == 4;
                          return Positioned(
                            left: width * (.50 + xOffsets[index] * burst),
                            bottom: height * (.48 + (index.isEven ? .13 : -.04) * burst),
                            child: Transform.rotate(
                              angle: angles[index],
                              child: Opacity(
                                opacity: fade,
                                child: Container(
                                  width: longShard ? 2.2 : 1.8,
                                  height: longShard ? 18 : 12,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(2),
                                    boxShadow: const <BoxShadow>[
                                      BoxShadow(
                                        color: Color(0x99FFFFFF),
                                        blurRadius: 7,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      child!,
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BattlePortrait extends StatelessWidget {
  const _BattlePortrait({
    required this.name,
    required this.portrait,
    required this.width,
    required this.height,
    required this.isPlayer,
  });

  final String name;
  final String portrait;
  final double width;
  final double height;
  final bool isPlayer;

  @override
  Widget build(BuildContext context) {
    final fallback = _BattlePortraitFallback(
      name: name,
      isPlayer: isPlayer,
      width: width,
      height: height,
    );
    if (portrait.trim().isEmpty || const {
      'assets/images/portrait.png','assets/images/portrait_female.png','assets/images/portrait_male.png'
    }.contains(portrait)) return fallback;
    // 立绘必须完整显示。之前 fitHeight + ClipRect 会把较宽的敌方素材直接裁掉一半。
    // contain 会在当前自适应画布内保留完整人物，再由舞台尺寸控制视觉体量。
    final image = _BattleImage(
      source: novelPortraitPose(portrait, 'battle'),
      fallback: fallback,
      logicalWidth: width,
      maxCacheWidth: 900,
      fit: BoxFit.contain,
      alignment: Alignment.bottomCenter,
    );
    final display = isPlayer
        ? image
        : Transform.flip(
            flipX: true,
            child: image,
          );
    return SizedBox(width: width, height: height, child: display);
  }
}

class _BattlePortraitFallback extends StatelessWidget {
  const _BattlePortraitFallback({
    required this.name,
    required this.isPlayer,
    required this.width,
    required this.height,
  });

  final String name;
  final bool isPlayer;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: name,
      child: SizedBox(
        width: width,
        height: height,
        child: Transform.flip(
          flipX: !isPlayer,
          child: Image.asset(
            isPlayer
                ? 'assets/images/novel/duel_sword.png'
                : 'assets/images/novel/duel_mask.png',
            fit: BoxFit.contain,
            alignment: Alignment.bottomCenter,
            errorBuilder: (_, _, _) => Center(
              child: Text(name, style: const TextStyle(color: _BattleColors.text)),
            ),
          ),
        ),
      ),
    );
  }
}

enum _BattleLogTone {
  neutral,
  enemy,
  damage,
  enemyDamage,
  heal,
  success,
}

class _BattleLogEntry {
  const _BattleLogEntry({
    required this.label,
    required this.before,
    this.emphasis = '',
    this.after = '',
    this.meta = '',
    this.tone = _BattleLogTone.neutral,
  });

  final String label;
  final String before;
  final String emphasis;
  final String after;
  final String meta;
  final _BattleLogTone tone;
}

class _BattleCurrentStatus extends StatelessWidget {
  const _BattleCurrentStatus({
    required this.entry,
    this.compact = false,
    this.maxLines = 2,
    this.showMeta = true,
  });

  final _BattleLogEntry entry;
  final bool compact;
  final int maxLines;
  final bool showMeta;

  @override
  Widget build(BuildContext context) {
    final enemy = entry.tone == _BattleLogTone.enemy ||
        entry.tone == _BattleLogTone.enemyDamage;
    final emphasisColor = switch (entry.tone) {
      _BattleLogTone.heal || _BattleLogTone.success => const Color(0xffbde8d1),
      _BattleLogTone.damage || _BattleLogTone.enemyDamage => const Color(0xffffb9a4),
      _ => Colors.white,
    };

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text.rich(
          TextSpan(
            style: TextStyle(
              color: enemy
                  ? Colors.white.withOpacity(.80)
                  : Colors.white.withOpacity(.90),
              fontSize: compact ? 12.5 : 13.5,
              height: compact ? 1.22 : 1.30,
              fontWeight: FontWeight.w500,
              shadows: const <Shadow>[
                Shadow(color: Color(0x66000000), blurRadius: 2),
              ],
            ),
            children: <InlineSpan>[
              TextSpan(text: entry.before),
              if (entry.emphasis.isNotEmpty)
                TextSpan(
                  text: entry.emphasis,
                  style: TextStyle(
                    color: emphasisColor,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              if (entry.after.isNotEmpty) TextSpan(text: entry.after),
            ],
          ),
          maxLines: maxLines < 1 ? 1 : maxLines,
          overflow: TextOverflow.ellipsis,
          softWrap: true,
        ),
        if (showMeta && entry.meta.isNotEmpty) ...<Widget>[
          const SizedBox(height: 2),
          Text(
            entry.meta,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            softWrap: false,
            style: TextStyle(
              color: Colors.white.withOpacity(.32),
              fontSize: compact ? 8.2 : 8.7,
              height: 1.05,
              fontWeight: FontWeight.w500,
              letterSpacing: .15,
            ),
          ),
        ],
      ],
    );
  }
}

class _BattleLogTile extends StatelessWidget {
  const _BattleLogTile({required this.entry});

  final _BattleLogEntry entry;

  @override
  Widget build(BuildContext context) {
    final enemy = entry.tone == _BattleLogTone.enemy ||
        entry.tone == _BattleLogTone.enemyDamage;
        
    // 1. 整体提亮文字颜色
    final baseColor = enemy ? Colors.white.withOpacity(0.85) : Colors.white;
    final emphasisColor = switch (entry.tone) {
      _BattleLogTone.heal || _BattleLogTone.success => _BattleColors.player,
      _BattleLogTone.damage || _BattleLogTone.enemyDamage => _BattleColors.enemy,
      _ => baseColor,
    };
    final labelColor = switch (entry.tone) {
      _BattleLogTone.enemy || _BattleLogTone.enemyDamage => _BattleColors.enemy,
      _BattleLogTone.heal || _BattleLogTone.success => _BattleColors.player,
      _ => Colors.white, // 把默认的小标签也提亮成纯白
    };

    const textShadows = <Shadow>[
      Shadow(color: Color(0x66000000), blurRadius: 2, offset: Offset(0, 1)),
    ];

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(offset: Offset(0, 3 * (1 - value)), child: child),
      ),
      child: Padding(
        padding: const EdgeInsets.only(left: 1),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (entry.label.isNotEmpty || entry.meta.isNotEmpty)
              Row(
                children: <Widget>[
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: labelColor,
                      shape: BoxShape.rectangle,
                      boxShadow: const [
                        BoxShadow(color: Colors.black, blurRadius: 4, offset: Offset(0, 1))
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (entry.label.isNotEmpty)
                    Flexible(
                      flex: 2,
                      child: Text(
                        entry.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: labelColor,
                          fontSize: 9.2,
                          height: 1,
                          fontWeight: FontWeight.w600,
                          letterSpacing: .7,
                          shadows: textShadows, // 应用阴影
                        ),
                      ),
                    ),
                  if (entry.meta.isNotEmpty) ...<Widget>[
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: Text(
                        entry.meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 9,
                          height: 1,
                          fontWeight: FontWeight.w500,
                          shadows: textShadows,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            if (entry.label.isNotEmpty || entry.meta.isNotEmpty)
              const SizedBox(height: 6),
            Text.rich(
              TextSpan(
                style: TextStyle(
                  color: baseColor,
                  fontSize: 11.7,
                  height: 1.5,
                  fontWeight: FontWeight.w500,
                  shadows: textShadows,
                ),
                children: <InlineSpan>[
                  TextSpan(text: entry.before),
                  if (entry.emphasis.isNotEmpty)
                    TextSpan(
                      text: entry.emphasis,
                      style: TextStyle(
                        color: emphasisColor,
                        fontWeight: FontWeight.w900, // 强调数值极其粗
                      ),
                    ),
                  if (entry.after.isNotEmpty) TextSpan(text: entry.after),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BattleEntranceOverlay extends StatelessWidget {
  const _BattleEntranceOverlay({
    required this.animation,
    required this.playerName,
    required this.enemyName,
  });

  final Animation<double> animation;
  final String playerName;
  final String enemyName;

  @override
  Widget build(BuildContext context) => AbsorbPointer(
    child: AnimatedBuilder(
      animation: animation,
      builder: (_, _) {
        final t = animation.value;
        final enter = Curves.easeOutCubic.transform((t / .44).clamp(0.0, 1.0));
        final fade =
            1 - Curves.easeIn.transform(((t - .60) / .40).clamp(0.0, 1.0));
        return Opacity(
          opacity: fade,
          child: ColoredBox(
            color: const Color(0xaa050b10),
            child: Center(
              child: Opacity(
                opacity: enter,
                child: FractionallySizedBox(
                  widthFactor: .88,
                  child: Row(
                    children: [
                      for (final left in [true, false]) ...[
                        if (!left)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: DecoratedBox(
                              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white54)),
                              child: const SizedBox.square(
                                dimension: 48,
                                child: Center(
                                  child: Text(
                                    '战',
                                    style: TextStyle(
                                      color: _BattleColors.accent,
                                      fontFamily: 'WenJinMinchoP0',
                                      fontSize: 25,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        Expanded(
                          child: Transform.translate(
                            offset: Offset(
                              (left ? -1 : 1) * 70 * (1 - enter),
                              0,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: left
                                  ? CrossAxisAlignment.end
                                  : CrossAxisAlignment.start,
                              children: [
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    left ? playerName : enemyName,
                                    style: const TextStyle(
                                      fontFamily: 'WenJinMinchoP0',
                                      fontSize: 30,
                                      letterSpacing: 4,
                                      color: _BattleColors.text,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Container(
                                  height: 1,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: left
                                          ? Alignment.centerLeft
                                          : Alignment.centerRight,
                                      end: left
                                          ? Alignment.centerRight
                                          : Alignment.centerLeft,
                                      colors: const [
                                        Colors.transparent,
                                        _BattleColors.accent,
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}
