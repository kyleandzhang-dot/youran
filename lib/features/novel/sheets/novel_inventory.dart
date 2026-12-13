part of '../novel_sheets.dart';

Color get _inventoryInk => DreamTheme.panel;
Color get _inventoryAccent => DreamTheme.accent;
Color get _inventoryHighEnhancement => DreamTheme.error;
Color get _inventoryText => DreamTheme.ink;
Color get _inventoryTextSoft => DreamTheme.text;
Color get _inventoryMuted => DreamTheme.muted;

Future<void> showNovelInventorySheet(
  BuildContext context,
  NovelGameController controller,
) async {
  await _runNovelPageOnce('inventory', () async {
    await _showNovelArchivePage<void>(
      context,
      child: _GameStyleInventoryPage(controller: controller),
    );
  });
}

class NovelInventoryTab extends StatelessWidget {
  const NovelInventoryTab({super.key, required this.controller});

  final NovelGameController controller;

  @override
  Widget build(BuildContext context) {
    return _GameStyleInventoryPage(controller: controller, embedded: true);
  }
}

class _GameStyleSkillView {
  const _GameStyleSkillView({
    required this.name,
    this.mastery = '',
    this.description = '',
    this.isAbility = false,
  });

  final String name;
  final String mastery;
  final String description;
  final bool isAbility;
}

class _GameStyleInventoryPage extends StatefulWidget {
  const _GameStyleInventoryPage({
    required this.controller,
    this.embedded = false,
  });

  final NovelGameController controller;
  final bool embedded;

  @override
  State<_GameStyleInventoryPage> createState() =>
      _GameStyleInventoryPageState();
}

class _GameStyleInventoryPageState extends State<_GameStyleInventoryPage> {
  bool loading = true;
  String busy = '';
  bool _skillsExpanded = false;
  bool _equippedExpanded = false;
  int _filterIndex = 0;

  static const Set<String> _wearableTypes = <String>{
    'weapon',
    'wearable',
    'armor',
    'accessory',
    'head',
    'face',
    'upper',
    'lower',
    'feet',
    'back',
    'handheld',
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_refresh());
    });
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() => loading = true);
    await Future.wait<void>(<Future<void>>[
      widget.controller.refreshInventory(notify: false),
      widget.controller.refreshCharacterStatus(notify: false),
    ]);
    if (mounted) setState(() => loading = false);
  }

  List<NovelInventoryItem> _allItems(NovelInventoryData data) {
    final result = <NovelInventoryItem>[];
    final seen = <String>{};
    for (final item in <NovelInventoryItem>[
      ...data.storyItems,
      ...data.consumables,
    ]) {
      final key = item.id.trim().isNotEmpty
          ? 'id:${item.id.trim()}'
          : '${item.itemType.trim()}:${item.name.trim()}';
      if (seen.add(key)) result.add(item);
    }
    return novelInventoryDisplayItems(result);
  }

  String _itemSlot(NovelInventoryItem item) {
    final raw = item.raw;
    final explicit = stringValue(raw['slot'] ?? raw['wear_slot'])
        .trim()
        .toLowerCase();
    if (explicit.isNotEmpty) {
      if (explicit.contains('头')) return 'head';
      if (explicit.contains('面')) return 'face';
      if (explicit.contains('上身') ||
          explicit.contains('上装') ||
          explicit.contains('衣'))
        return 'upper';
      if (explicit.contains('下身') ||
          explicit.contains('下装') ||
          explicit.contains('裤'))
        return 'lower';
      if (explicit.contains('足') ||
          explicit.contains('脚') ||
          explicit.contains('鞋'))
        return 'feet';
      if (explicit.contains('背') ||
          explicit.contains('披风') ||
          explicit.contains('翅膀'))
        return 'back';
      if (explicit.contains('手持') ||
          explicit.contains('武器') ||
          explicit == 'weapon' ||
          explicit == 'handheld')
        return 'handheld';
      if (explicit.contains('饰') ||
          explicit.contains('首饰') ||
          explicit.contains('项链') ||
          explicit.contains('戒指'))
        return 'accessory';
      return explicit;
    }
    return switch (item.itemType.trim().toLowerCase()) {
      'weapon' => 'handheld',
      'wearable' || 'armor' => 'upper',
      'accessory' => 'accessory',
      _ => '',
    };
  }

  bool _isWearable(NovelInventoryItem item) {
    return item.isEquipped ||
        _wearableTypes.contains(item.itemType.trim().toLowerCase()) ||
        _itemSlot(item).isNotEmpty;
  }

  String _typeLabel(String type) {
    return switch (type.trim().toLowerCase()) {
      'consumable' => '道具',
      'material' => '材料',
      'quest' => '任务道具',
      'gift' => '赠礼',
      'blind_box' => '特殊物品',
      'lucky_card' => '特殊物品',
      'fate_card' => '特殊物品',
      'revert_card' => '特殊物品',
      'skill_book' => '特殊物品',
      'image_card' => '特殊物品',
      'cat_eye_stone' => '特殊物品',
      'enhance_stone' => '特殊物品',
      'weapon' => '手持',
      'wearable' || 'armor' => '穿戴',
      'accessory' => '饰品',
      _ => '物品',
    };
  }

  String _displayTypeLabel(NovelInventoryItem item) {
    return switch (_itemSlot(item)) {
      'handheld' => '手持',
      'head' => '头部',
      'face' => '面部',
      'upper' => '上身',
      'lower' => '下身',
      'feet' => '足部',
      'back' => '背部',
      'accessory' => '饰品',
      _ => _typeLabel(item.itemType),
    };
  }

  int _equipmentQuality(NovelInventoryItem item) {
    return _inventoryItemQuality(item);
  }

  int _equipmentEnhancement(NovelInventoryItem item) {
    final raw = item.raw;
    return intValue(raw['enhancement_level'] ?? raw['enhancementLevel'])
        .clamp(0, 10)
        .toInt();
  }

  int _enhanceStoneQuantity() {
    for (final item in widget.controller.inventory.consumables) {
      if (item.itemType.trim().toLowerCase() == 'enhance_stone') {
        return item.quantity.clamp(0, 999999).toInt();
      }
    }
    return 0;
  }

  int _enhancementForSlot(List<NovelInventoryItem> equipped, String slot) {
    var level = 0;
    for (final item in equipped) {
      if (_itemSlot(item) == slot) {
        level = math.max(level, _equipmentEnhancement(item));
      }
    }
    return level.clamp(0, 10).toInt();
  }

  int _accessoryEnhancementTotal(List<NovelInventoryItem> equipped) {
    final levels =
        equipped
            .where((item) => _itemSlot(item) == 'accessory')
            .map(_equipmentEnhancement)
            .toList(growable: false)
          ..sort((a, b) => b.compareTo(a));
    return levels
        .take(3)
        .fold<int>(0, (sum, value) => sum + value)
        .clamp(0, 30)
        .toInt();
  }

  String _enhancementEffect(NovelInventoryItem item) {
    return _enhancementEffectForLevel(item, _equipmentEnhancement(item));
  }

  String _enhancementEffectForLevel(NovelInventoryItem item, int rawLevel) {
    final level = rawLevel.clamp(0, 10).toInt();
    if (level <= 0) return '尚未强化';
    return switch (_itemSlot(item)) {
      'handheld' => '威力额外 +${level * 3}%',
      'upper' => '生命额外 +${level * 3}%',
      'face' => '精力额外 +${level * 3}%',
      'lower' => '防护额外 +$level%',
      'head' => '精准额外 +$level%',
      'feet' => '机动额外 +${level ~/ 2}%',
      'accessory' => '爆发强化贡献约 +${(level * .30).toStringAsFixed(1)}%',
      'back' => '携行额外 +${level ~/ 5}次',
      _ => '强化 +$level',
    };
  }

  static const Map<String, String> _affixDisplayNames = <String, String>{
    'attack_percent': '威力',
    'max_hp_percent': '生命',
    'max_energy_percent': '精力',
    'defense_percent': '防护',
    'hit_percent': '精准',
    'dodge_percent': '机动',
    'critical_percent': '爆发',
  };

  static const Map<String, int> _affixCaps = <String, int>{
    'attack_percent': 5,
    'max_hp_percent': 5,
    'max_energy_percent': 5,
    'defense_percent': 3,
    'hit_percent': 3,
    'dodge_percent': 2,
    'critical_percent': 3,
  };

  Map<String, int> _itemAffixes(NovelInventoryItem item) {
    final result = <String, int>{};

    void add(dynamic rawKey, dynamic rawValue) {
      final key = stringValue(rawKey).trim().toLowerCase();
      final cap = _affixCaps[key];
      if (cap == null) return;
      final value = intValue(rawValue).clamp(0, cap).toInt();
      if (value <= 0) return;
      result[key] = math.max(result[key] ?? 0, value);
    }

    final raw =
        item.raw['affixes'] ??
        item.raw['affix_stats'] ??
        item.raw['affixStats'];
    if (raw is Map) {
      raw.forEach(add);
    } else if (raw is List) {
      for (final entry in raw.take(5)) {
        if (entry is! Map) continue;
        add(entry['key'] ?? entry['type'], entry['value']);
      }
    }
    return result;
  }

  int _affixTotal(
    List<NovelInventoryItem> equipped,
    String key, {
    required int cap,
  }) {
    var total = 0;
    for (final item in equipped) {
      total += _itemAffixes(item)[key] ?? 0;
    }
    return total.clamp(0, cap).toInt();
  }

  int _accessoryQualityTotal(List<NovelInventoryItem> equipped) {
    final qualities =
        equipped
            .where((item) => _itemSlot(item) == 'accessory')
            .map(_equipmentQuality)
            .toList(growable: false)
          ..sort((a, b) => b.compareTo(a));
    return qualities
        .take(3)
        .fold<int>(0, (sum, value) => sum + value)
        .clamp(0, 30)
        .toInt();
  }

  String _baseEquipmentEffect(NovelInventoryItem item) {
    final quality = _equipmentQuality(item);
    return switch (_itemSlot(item)) {
      'handheld' => '威力 +${quality * 10}%',
      'upper' => '生命 +${quality * 10}%',
      'face' => '精力 +${quality * 10}%',
      'lower' => '防护 +${quality * 5}%',
      'head' => '精准 +${quality * 3}%',
      'feet' => '机动 +$quality%',
      'accessory' => '爆发 +$quality%',
      'back' => '携行 +$quality次',
      _ => '无固定战斗加成',
    };
  }

  int _qualityForSlot(
    List<NovelInventoryItem> equipped,
    String slot, {
    bool stack = false,
  }) {
    var quality = 0;
    for (final item in equipped) {
      if (_itemSlot(item) == slot) {
        if (stack) {
          quality += (_equipmentQuality(item) / 2).ceil();
        } else {
          quality = math.max(quality, _equipmentQuality(item));
        }
      }
    }
    return quality.clamp(0, 10).toInt();
  }

  Widget _equipmentBonusPanel(
    List<NovelInventoryItem> equipped, {
    bool dense = false,
  }) {
    final upperEnhancement = _enhancementForSlot(equipped, 'upper');
    final faceEnhancement = _enhancementForSlot(equipped, 'face');
    final handheldEnhancement = _enhancementForSlot(equipped, 'handheld');
    final lowerEnhancement = _enhancementForSlot(equipped, 'lower');
    final headEnhancement = _enhancementForSlot(equipped, 'head');
    final feetEnhancement = _enhancementForSlot(equipped, 'feet');
    final backEnhancement = _enhancementForSlot(equipped, 'back');
    final accessoryEnhancementTotal = _accessoryEnhancementTotal(equipped);

    final hp =
        (_qualityForSlot(equipped, 'upper') * 10 +
                upperEnhancement * 3 +
                _affixTotal(equipped, 'max_hp_percent', cap: 40))
            .clamp(0, 170)
            .toInt();
    final energy =
        (_qualityForSlot(equipped, 'face') * 10 +
                faceEnhancement * 3 +
                _affixTotal(equipped, 'max_energy_percent', cap: 40))
            .clamp(0, 170)
            .toInt();
    final attack =
        (_qualityForSlot(equipped, 'handheld') * 10 +
                handheldEnhancement * 3 +
                _affixTotal(equipped, 'attack_percent', cap: 40))
            .clamp(0, 170)
            .toInt();
    final defense =
        (_qualityForSlot(equipped, 'lower') * 5 +
                lowerEnhancement +
                _affixTotal(equipped, 'defense_percent', cap: 15))
            .clamp(0, 65)
            .toInt();
    final hit =
        (_qualityForSlot(equipped, 'head') * 3 +
                headEnhancement +
                _affixTotal(equipped, 'hit_percent', cap: 24))
            .clamp(0, 45)
            .toInt();
    final dodge =
        (_qualityForSlot(equipped, 'feet') +
                (feetEnhancement ~/ 2) +
                _affixTotal(equipped, 'dodge_percent', cap: 16))
            .clamp(0, 25)
            .toInt();
    final accessoryEnhancementCritical = (accessoryEnhancementTotal * .30)
        .round();
    final critical =
        (_accessoryQualityTotal(equipped) +
                accessoryEnhancementCritical +
                _affixTotal(equipped, 'critical_percent', cap: 24))
            .clamp(0, 50)
            .toInt();
    final backQuality = _qualityForSlot(equipped, 'back');
    final itemUses = 2 + backQuality + (backEnhancement ~/ 5);

    final bonuses = <_EquipmentBonusValue>[
      _EquipmentBonusValue('生命', hp, 170, '+$hp%'),
      _EquipmentBonusValue('精力', energy, 170, '+$energy%'),
      _EquipmentBonusValue('威力', attack, 170, '+$attack%'),
      _EquipmentBonusValue('防护', defense, 65, '+$defense%'),
      _EquipmentBonusValue('精准', hit, 45, '+$hit%'),
      _EquipmentBonusValue('机动', dodge, 25, '+$dodge%'),
      _EquipmentBonusValue('爆发', critical, 50, '+$critical%'),
      _EquipmentBonusValue('携行', itemUses - 2, 12, '${itemUses}次'),
    ];

    return Padding(
      padding: EdgeInsets.only(top: dense ? 2 : 4),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final crossAxisCount = constraints.maxWidth > 500 ? 4 : 2;
          return GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              mainAxisSpacing: dense ? 5 : 8,
              crossAxisSpacing: dense ? 10 : 16,
              mainAxisExtent: dense ? 34 : 38,
            ),
            itemCount: bonuses.length,
            itemBuilder: (context, index) {
              final bonus = bonuses[index];
              return _EquipmentBonusMeter(
                label: bonus.label,
                level: bonus.level,
                valueText: bonus.valueText,
              );
            },
          );
        },
      ),
    );
  }

  List<_GameStyleSkillView> _skills(NovelCharacter? host) {
    final status = host?.status ?? const <String, dynamic>{};
    final result = <_GameStyleSkillView>[];
    final names = <String>{};
    final rawSkills = status['skills'];
    if (rawSkills is List) {
      for (final raw in rawSkills) {
        if (raw is String) {
          final name = raw.trim();
          if (name.isNotEmpty && names.add(name)) {
            result.add(_GameStyleSkillView(name: name));
          }
          continue;
        }
        if (raw is Map) {
          final map = raw.map((key, value) => MapEntry(key.toString(), value));
          final name = stringValue(map['name']).trim();
          if (name.isEmpty || !names.add(name)) continue;
          result.add(
            _GameStyleSkillView(
              name: name,
              mastery: stringValue(map['mastery']).trim(),
              description: stringValue(map['description']).trim(),
            ),
          );
        }
      }
    }
    final rawAbilities = status['abilities'];
    if (rawAbilities is List) {
      for (final raw in rawAbilities) {
        final name = stringValue(raw).trim();
        if (name.isNotEmpty && names.add(name)) {
          result.add(_GameStyleSkillView(name: name, isAbility: true));
        }
      }
    }
    return result;
  }

  Future<void> _toggleWear(NovelInventoryItem item) async {
    if (busy.isNotEmpty) return;
    final targetEquipped = !item.isEquipped;
    setState(() => busy = item.id);
    try {
      await widget.controller.setEquipped(item, targetEquipped);

      await widget.controller.refreshInventory(notify: false);
      if (mounted) setState(() {});
    } catch (error) {
      if (!mounted) return;
      final message =
          error is NovelBackendException && error.message.trim().isNotEmpty
          ? error.message.trim()
          : (targetEquipped ? '穿戴失败：$error' : '卸下失败：$error');
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(message),
            duration: const Duration(seconds: 2),
          ),
        );
    } finally {
      if (mounted) setState(() => busy = '');
    }
  }

  int _enhancementSuccessRateForTarget(int targetLevel) {
    return switch (targetLevel.clamp(1, 10).toInt()) {
      1 => 100,
      2 => 100,
      3 => 95,
      4 => 90,
      5 => 85,
      6 => 75,
      7 => 65,
      8 => 50,
      9 => 35,
      10 => 20,
      _ => 0,
    };
  }

  Future<JsonMap> _requestEnhanceEquipment(NovelInventoryItem item) {
    return widget.controller.enhanceNovelEquipment(item);
  }

  Future<void> _showItemDetail(NovelInventoryItem item) async {
    final wearable = _isWearable(item);
    final quality = _inventoryItemQuality(item);
    final qualityColor = DreamTheme.ink;
    var enhancement = _equipmentEnhancement(item);
    var enhanceStoneQuantity = _enhanceStoneQuantity();
    var enhancing = false;
    var generatingModel = false;
    var displayItem = item;
    var flashText = '';
    bool? flashSuccess;
    var flashSerial = 0;
    final affixes = _itemAffixes(item).entries.toList(growable: false);

    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '关闭详情',
      barrierColor: DreamTheme.scrim,
      pageBuilder: (outerDialogContext, _, __) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            final targetEnhancement = (enhancement + 1).clamp(1, 10).toInt();
            final enhancementRate = _enhancementSuccessRateForTarget(
              targetEnhancement,
            );
            final canEnhance =
                wearable &&
                enhancement < 10 &&
                enhanceStoneQuantity > 0 &&
                !enhancing &&
                busy.isEmpty;
            final enhanceTone = enhancement > 5
                ? _inventoryHighEnhancement
                : _inventoryAccent;

            void showFlash({required bool success, required String text}) {
              final serial = ++flashSerial;
              setDialogState(() {
                flashSuccess = success;
                flashText = text;
              });
              Future<void>.delayed(const Duration(milliseconds: 950), () {
                if (!dialogContext.mounted || serial != flashSerial) return;
                setDialogState(() {
                  flashText = '';
                  flashSuccess = null;
                });
              });
            }

            Future<void> enhanceNow() async {
              if (!canEnhance) return;
              setDialogState(() => enhancing = true);
              if (mounted) setState(() => busy = 'enhance:${item.id}');

              try {
                final payload = await _requestEnhanceEquipment(item);
                final success = boolValue(payload['success']);
                final level = intValue(
                  payload['enhancement_level'],
                  success ? enhancement + 1 : enhancement,
                ).clamp(0, 10).toInt();
                final stoneLeft = intValue(
                  payload['enhance_stone_quantity'],
                  math.max(0, enhanceStoneQuantity - 1),
                ).clamp(0, 999999).toInt();

                if (!mounted || !dialogContext.mounted) return;
                setDialogState(() {
                  enhancement = level;
                  enhanceStoneQuantity = stoneLeft;
                  enhancing = false;
                });
                showFlash(
                  success: success,
                  text: success ? '强化成功  +$level' : '强化失败',
                );
                setState(() {});
              } catch (error) {
                if (!mounted || !dialogContext.mounted) return;
                setDialogState(() => enhancing = false);
                showFlash(
                  success: false,
                  text:
                      error is NovelBackendException &&
                          error.message.trim().isNotEmpty
                      ? error.message.trim()
                      : '强化失败',
                );
              } finally {
                if (mounted) setState(() => busy = '');
                if (dialogContext.mounted && enhancing) {
                  setDialogState(() => enhancing = false);
                }
              }
            }

            Widget effectRow(String label, String value, {Color? valueColor}) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SizedBox(
                      width: 62,
                      child: Text(
                        label,
                        style: TextStyle(
                          color: _inventoryMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        value,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          color: valueColor ?? _inventoryText,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }

            final screen = MediaQuery.of(dialogContext).size;
            final dialogHeight = math.min(
              wearable ? 608.0 : 430.0,
              screen.height * .90,
            );

            return Center(
              child: Material(
                color: Colors.transparent,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SizedBox(
                    width: 396,
                    height: dialogHeight,
                    child: Stack(
                      children: <Widget>[
                        Container(
                          decoration: BoxDecoration(
                            color: _inventoryInk,
                            border: Border.all(
                              color: DreamTheme.line,
                              width: 1,
                            ),
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: const <BoxShadow>[
                              BoxShadow(
                                color: Color(0x30000000),
                                blurRadius: 32,
                                offset: Offset(0, 14),
                              ),
                            ],
                          ),
                          child: Column(
                            children: <Widget>[
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  18,
                                  15,
                                  10,
                                  10,
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          Text(
                                            item.inventoryDisplayName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: qualityColor,
                                              fontSize: 16,
                                              fontWeight: FontWeight.w900,
                                            ),
                                          ),
                                          const SizedBox(height: 5),
                                          Wrap(
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            spacing: 7,
                                            runSpacing: 4,
                                            children: <Widget>[
                                              Text(
                                                wearable
                                                    ? '品质 $quality · ${affixes.length}条词条'
                                                    : item
                                                          .potionEffect
                                                          .isNotEmpty
                                                    ? '等级 Lv.$quality'
                                                    : '品质 $quality',
                                                style: TextStyle(
                                                  color: _inventoryMuted,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              if (wearable && enhancement > 0)
                                                _InventoryEnhancementStars(
                                                  level: enhancement,
                                                  compact: true,
                                                  showLabel: true,
                                                ),
                                              Text(
                                                _displayTypeLabel(item),
                                                style: TextStyle(
                                                  color: _inventoryTextSoft,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: '关闭',
                                      visualDensity: VisualDensity.compact,
                                      padding: EdgeInsets.zero,
                                      constraints:
                                          const BoxConstraints.tightFor(
                                            width: 32,
                                            height: 32,
                                          ),
                                      onPressed: enhancing
                                          ? null
                                          : () =>
                                                Navigator.of(dialogContext)
                                                    .pop(),
                                      icon: Icon(
                                        Icons.close_rounded,
                                        size: 19,
                                        color: enhancing
                                            ? _inventoryMuted
                                            : _inventoryTextSoft,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(height: 1, color: DreamTheme.line),
                              Expanded(
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.fromLTRB(
                                    18,
                                    12,
                                    18,
                                    12,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      if (displayItem
                                              .proceduralModelKey
                                              .isNotEmpty ||
                                          displayItem.hasGeneratedModel) ...[
                                        SizedBox(
                                          height: 170,
                                          width: double.infinity,
                                          child: ItemModelPreview(
                                            modelKey:
                                                displayItem.proceduralModelKey,
                                            asset: displayItem.visualAsset,
                                            spec:
                                                displayItem.generatedModelSpec,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                      ],
                                      if (displayItem
                                              .proceduralModelKey
                                              .isEmpty &&
                                          !displayItem.hasGeneratedModel)
                                        Container(
                                          height: 136,
                                          alignment: Alignment.center,
                                          margin: const EdgeInsets.only(
                                            bottom: 16,
                                          ),
                                          decoration: BoxDecoration(
                                            color: DreamTheme.field,
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                          child: _InventoryItemIcon(
                                            item: displayItem,
                                            size: 112,
                                          ),
                                        ),
                                      if (item.canReference &&
                                          item.potionEffect.isEmpty &&
                                          !wearable &&
                                          !displayItem.hasGeneratedModel)
                                        TextButton.icon(
                                          style: TextButton.styleFrom(
                                            foregroundColor: DreamTheme.accent,
                                          ),
                                          onPressed: generatingModel
                                              ? null
                                              : () async {
                                                  setDialogState(
                                                    () =>
                                                        generatingModel = true,
                                                  );
                                                  try {
                                                    await widget.controller
                                                        .generateItemModel(
                                                          item,
                                                        );
                                                    if (!dialogContext.mounted)
                                                      return;
                                                    final updated = widget
                                                        .controller
                                                        .inventory
                                                        .storyItems
                                                        .where(
                                                          (entry) =>
                                                              entry.id ==
                                                              item.id,
                                                        )
                                                        .firstOrNull;
                                                    setDialogState(() {
                                                      displayItem =
                                                          updated ?? item;
                                                    });
                                                  } catch (error) {
                                                    if (dialogContext.mounted)
                                                      showFlash(
                                                        success: false,
                                                        text:
                                                            error
                                                                is NovelBackendException
                                                            ? error.message
                                                            : '外观生成失败，请稍后重试',
                                                      );
                                                  } finally {
                                                    if (dialogContext.mounted)
                                                      setDialogState(
                                                        () => generatingModel =
                                                            false,
                                                      );
                                                  }
                                                },
                                          icon: generatingModel
                                              ? const SizedBox(
                                                  width: 14,
                                                  height: 14,
                                                  child:
                                                      CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                      ),
                                                )
                                              : const Icon(
                                                  Icons.view_in_ar_rounded,
                                                  size: 18,
                                                ),
                                          label: Text(
                                            generatingModel
                                                ? '正在生成外观…'
                                                : '生成物品外观',
                                          ),
                                        ),
                                      Text(
                                        item.description.trim().isEmpty
                                            ? '暂无详细描述'
                                            : item.description.trim(),

                                        style: TextStyle(
                                          color: _inventoryTextSoft,
                                          fontSize: 14,
                                          height: 1.48,
                                        ),
                                      ),
                                      if (item.quantity > 1) ...<Widget>[
                                        const SizedBox(height: 5),
                                        Text(
                                          '持有 ×${item.quantity}',
                                          style: TextStyle(
                                            color: _inventoryMuted,
                                            fontSize: 10,
                                          ),
                                        ),
                                      ],
                                      if (wearable) ...<Widget>[
                                        const SizedBox(height: 12),
                                        Container(
                                          height: 1,
                                          color: DreamTheme.field,
                                        ),
                                        const SizedBox(height: 9),
                                        effectRow(
                                          '基础效果',
                                          _baseEquipmentEffect(item),
                                        ),
                                        AnimatedSwitcher(
                                          duration: const Duration(
                                            milliseconds: 180,
                                          ),
                                          child: Container(
                                            key: ValueKey<int>(enhancement),
                                            child: effectRow(
                                              '强化效果',
                                              _enhancementEffectForLevel(
                                                item,
                                                enhancement,
                                              ),
                                              valueColor: enhancement <= 0
                                                  ? _inventoryMuted
                                                  : enhanceTone,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 9,
                                            vertical: 7,
                                          ),
                                          decoration: BoxDecoration(
                                            color: DreamTheme.field,
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                            border: Border.all(
                                              color: enhanceStoneQuantity > 0
                                                  ? DreamTheme.line
                                                  : _inventoryHighEnhancement
                                                        .withValues(alpha: .28),
                                            ),
                                          ),
                                          child: Row(
                                            children: <Widget>[
                                              SizedBox(
                                                width: 19,
                                                height: 19,
                                                child: Image.asset(
                                                  'assets/images/enhance_stone.webp',
                                                  fit: BoxFit.contain,
                                                  errorBuilder: (_, __, ___) =>
                                                      Icon(
                                                        Icons.diamond_outlined,
                                                        size: 15,
                                                        color: _inventoryAccent,
                                                      ),
                                                ),
                                              ),
                                              const SizedBox(width: 7),
                                              Text(
                                                '玄石 ×$enhanceStoneQuantity',
                                                style: TextStyle(
                                                  color:
                                                      enhanceStoneQuantity > 0
                                                      ? _inventoryText
                                                      : _inventoryHighEnhancement,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w900,
                                                ),
                                              ),
                                              const Spacer(),
                                              Text(
                                                enhancement >= 10
                                                    ? '已满级'
                                                    : '成功率 $enhancementRate%',
                                                style: TextStyle(
                                                  color: _inventoryMuted,
                                                  fontSize: 9.6,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        SizedBox(
                                          width: double.infinity,
                                          height: 40,
                                          child: FilledButton(
                                            style: FilledButton.styleFrom(
                                              backgroundColor: enhancement >= 10
                                                  ? DreamTheme.field
                                                  : enhanceStoneQuantity <= 0
                                                  ? DreamTheme.field
                                                  : enhanceTone.withValues(
                                                      alpha: .18,
                                                    ),
                                              foregroundColor:
                                                  enhancement >= 10 ||
                                                      enhanceStoneQuantity <= 0
                                                  ? _inventoryMuted
                                                  : _inventoryText,
                                              disabledBackgroundColor:
                                                  DreamTheme.field,
                                              disabledForegroundColor:
                                                  _inventoryMuted,
                                              side: BorderSide(
                                                color: canEnhance
                                                    ? enhanceTone.withValues(
                                                        alpha: .72,
                                                      )
                                                    : Colors.transparent,
                                                width: 1,
                                              ),
                                              elevation: 0,
                                              padding: EdgeInsets.zero,
                                              shape:
                                                  const RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.all(
                                                          Radius.circular(4),
                                                        ),
                                                  ),
                                            ),
                                            onPressed: canEnhance
                                                ? enhanceNow
                                                : null,
                                            child: enhancing
                                                ? SizedBox.square(
                                                    dimension: 16,
                                                    child:
                                                        CircularProgressIndicator(
                                                          strokeWidth: 1.6,
                                                          color: _inventoryText,
                                                        ),
                                                  )
                                                : Text(
                                                    enhancement >= 10
                                                        ? '已满级'
                                                        : '强化',
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      letterSpacing: .5,
                                                    ),
                                                  ),
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        Text(
                                          '附加词条',
                                          style: TextStyle(
                                            color: _inventoryMuted,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 5),
                                        if (affixes.isEmpty)
                                          Text(
                                            '无额外词条',
                                            style: TextStyle(
                                              color: _inventoryMuted,
                                              fontSize: 10.8,
                                            ),
                                          )
                                        else
                                          ...affixes.map((affix) {
                                            final label =
                                                _affixDisplayNames[affix.key] ??
                                                '属性';
                                            return Padding(
                                              padding: const EdgeInsets.only(
                                                bottom: 3,
                                              ),
                                              child: Row(
                                                children: <Widget>[
                                                  Expanded(
                                                    child: Text(
                                                      label,
                                                      style: TextStyle(
                                                        color:
                                                            _inventoryTextSoft,
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                    ),
                                                  ),
                                                  Text(
                                                    '+${affix.value}%',
                                                    style: TextStyle(
                                                      color: _inventoryAccent,
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            );
                                          }),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                              if (wearable) ...<Widget>[
                                Container(height: 1, color: DreamTheme.line),
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    18,
                                    10,
                                    18,
                                    12,
                                  ),
                                  child: SizedBox(
                                    width: double.infinity,
                                    height: 42,
                                    child: FilledButton(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: item.isEquipped
                                            ? DreamTheme.line
                                            : DreamTheme.green,
                                        foregroundColor: item.isEquipped
                                            ? _inventoryTextSoft
                                            : DreamTheme.onGreen,
                                        side: BorderSide(
                                          color: item.isEquipped
                                              ? DreamTheme.line
                                              : Colors.transparent,
                                          width: 1,
                                        ),
                                        elevation: 0,
                                        shape: const RoundedRectangleBorder(
                                          borderRadius: BorderRadius.all(
                                            Radius.circular(6),
                                          ),
                                        ),
                                      ),
                                      onPressed: busy.isNotEmpty || enhancing
                                          ? null
                                          : () {
                                              Navigator.of(dialogContext).pop();
                                              unawaited(_toggleWear(item));
                                            },
                                      child: Text(
                                        item.isEquipped ? '卸下' : '穿戴',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 1.2,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        Positioned(
                          left: 28,
                          right: 28,
                          top: 66,
                          child: IgnorePointer(
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 180),
                              transitionBuilder: (child, animation) {
                                final curved = CurvedAnimation(
                                  parent: animation,
                                  curve: Curves.easeOutBack,
                                );
                                return FadeTransition(
                                  opacity: animation,
                                  child: ScaleTransition(
                                    scale: Tween<double>(
                                      begin: .88,
                                      end: 1,
                                    ).animate(curved),
                                    child: child,
                                  ),
                                );
                              },
                              child: flashText.isEmpty
                                  ? const SizedBox.shrink()
                                  : Center(
                                      key: ValueKey<int>(flashSerial),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          color:
                                              (flashSuccess == true
                                                      ? DreamTheme.green
                                                      : const Color(0xffff9187))
                                                  .withValues(alpha: .94),
                                          borderRadius: BorderRadius.circular(
                                            99,
                                          ),
                                          boxShadow: const <BoxShadow>[
                                            BoxShadow(
                                              color: Color(0x30000000),
                                              blurRadius: 12,
                                              offset: Offset(0, 5),
                                            ),
                                          ],
                                        ),
                                        child: Text(
                                          flashText,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: Color(0xFF11131A),
                                            fontSize: 13,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  bool _profileOpen = false;
  static const _categories = ['全部', '装备', '任务道具', '道具', '商城道具'];

  int _category(NovelInventoryItem item) {
    if (_isWearable(item)) return 1;
    if (item.isStoreItem) return 4;
    if (item.isQuestItem) return 2;
    return 3;
  }

  Widget _profile(
    NovelCharacter? host,
    List<NovelInventoryItem> equipped, {
    required bool collapsed,
    required bool dense,
  }) {
    final name = host?.name.trim().isNotEmpty == true
        ? host!.name
        : widget.controller.protagonistName;
    final status = host?.status ?? const <String, dynamic>{};
    final metadata = [
      stringValue(status['identity'] ?? host?.persona['identity']).trim(),
      stringValue(status['level']).trim(),
      widget.controller.protagonistCondition.trim(),
    ].where((s) => s.isNotEmpty).join(' · ');
    final portrait = host?.portraitUrl.trim() ?? '';
    final avatar = host?.avatarUrl.trim() ?? '';
    final skills = _skills(host);
    final height = collapsed
        ? 90.0
        : dense
        ? 115.0
        : 176.0;
    final textStyle = TextStyle(
      color: DreamTheme.ink,
      fontSize: dense ? 13 : 14,
      fontWeight: FontWeight.w500,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(13),
          child: SizedBox(
            height: height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  'assets/images/bg-anime.webp',
                  fit: BoxFit.cover,
                  excludeFromSemantics: true,
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomLeft,
                      end: Alignment.topRight,
                      colors: [
                        Color(0xe110201a),
                        Color(0x77182a1c),
                        Color(0x00000000),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  top: 3,
                  bottom: 0,
                  right: 0,
                  width: height * .98,
                  child: NovelArtwork(
                    url: portrait.isEmpty ? avatar : portrait,
                    assetCandidates: [
                      host?.gender == '女'
                          ? 'assets/images/portrait_female.png'
                          : 'assets/images/portrait_male.png',
                    ],
                    fit: BoxFit.cover,
                    alignment: Alignment.topCenter,
                    fallbackText: name,
                  ),
                ),
                Positioned(
                  left: dense ? 13 : 18,
                  right: height * .77,
                  bottom: collapsed ? 14 : 18,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: dense ? 20 : 26,
                          fontWeight: FontWeight.w600,
                          fontFamily: 'WenJinMinchoP0',
                          color: Colors.white,
                        ),
                      ),
                      if (metadata.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          metadata,
                          maxLines: collapsed ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: dense ? 12 : 13,
                            color: Colors.white.withValues(alpha: .92),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (collapsed)
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => setState(() => _profileOpen = !_profileOpen),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: CircleAvatar(
                            radius: 13,
                            backgroundColor: Colors.black38,
                            child: Icon(
                              _profileOpen
                                  ? LucideIcons.chevronUp
                                  : LucideIcons.chevronDown,
                              size: 16,
                              color: Colors.white,
                              semanticLabel: _profileOpen ? '收起角色信息' : '展开角色信息',
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (!collapsed || _profileOpen) ...[
          _sectionHeader('装备加成', dense: dense),
          _equipmentBonusPanel(equipped, dense: dense),
          if (equipped.isNotEmpty) ...[
            _sectionHeader(
              '当前穿戴',
              count: equipped.length,
              dense: dense,
              expanded: _equippedExpanded,
              toggle: () =>
                  setState(() => _equippedExpanded = !_equippedExpanded),
            ),
            for (final item in equipped.take(
              _equippedExpanded ? equipped.length : 3,
            ))
              InkWell(
                onTap: () => _showItemDetail(item),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      _InventoryItemIcon(item: item, size: 38),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          item.inventoryDisplayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textStyle,
                        ),
                      ),
                      if (_equipmentEnhancement(item) > 0)
                        Text(
                          ' +${_equipmentEnhancement(item)}',
                          style: textStyle.copyWith(color: DreamTheme.accent),
                        ),
                      const SizedBox(width: 6),
                      Icon(
                        LucideIcons.chevronRight,
                        size: 16,
                        color: DreamTheme.muted,
                      ),
                    ],
                  ),
                ),
              ),
          ],
          if (skills.isNotEmpty) ...[
            _sectionHeader(
              '技能',
              count: skills.length,
              dense: dense,
              expanded: _skillsExpanded,
              toggle: () => setState(() => _skillsExpanded = !_skillsExpanded),
            ),
            for (final skill in skills.take(
              _skillsExpanded ? skills.length : 3,
            ))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  children: [
                    Icon(
                      skill.isAbility
                          ? LucideIcons.feather
                          : LucideIcons.bookOpen,
                      size: 16,
                      color: DreamTheme.accent,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(skill.name, style: textStyle),
                          if (skill.description.isNotEmpty)
                            Text(
                              skill.description,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.6,
                                color: DreamTheme.muted,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (skill.isAbility || skill.mastery.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 74),
                        child: Text(
                          skill.isAbility ? '能力' : skill.mastery,
                          style: TextStyle(
                            color: DreamTheme.muted,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
          if (collapsed) const SizedBox(height: 14),
        ],
      ],
    );
  }

  Widget _sectionHeader(
    String label, {
    required bool dense,
    int? count,
    bool expanded = false,
    VoidCallback? toggle,
  }) {
    return Padding(
      padding: EdgeInsets.only(top: dense ? 14 : 24, bottom: 6),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: DreamTheme.ink,
              fontSize: dense ? 14 : 16,
            ),
          ),
          if (count != null)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text(
                '$count',
                style: TextStyle(color: DreamTheme.muted, fontSize: 13),
              ),
            ),
          const Spacer(),
          if (count != null && count > 3)
            InkWell(
              onTap: toggle,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Text(
                  expanded ? '收起' : '展开',
                  style: TextStyle(color: DreamTheme.accent, fontSize: 13),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _header(int count, bool dense) => SizedBox(
    height: dense ? 48 : 66,
    child: Row(
      children: [
        Text(
          '背包',
          style: TextStyle(
            color: DreamTheme.ink,
            fontSize: dense ? 22 : 30,
            fontFamily: 'WenJinMinchoP0',
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 12),
        if (!loading)
          Expanded(
            child: Text(
              '$count 种物品',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: DreamTheme.muted),
            ),
          )
        else
          const Spacer(),
        if (loading)
          Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: DreamTheme.accent,
              ),
            ),
          )
        else
          IconButton(
            onPressed: _refresh,
            tooltip: '刷新背包',
            icon: Icon(
              LucideIcons.refreshCw,
              size: 17,
              color: DreamTheme.muted,
            ),
          ),
        if (!widget.embedded)
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            tooltip: '关闭背包',
            icon: Icon(LucideIcons.x, size: 20, color: DreamTheme.ink),
          ),
      ],
    ),
  );

  Widget _filters() => LayoutBuilder(
    builder: (context, box) {
      final short = box.maxWidth < 396;
      return DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: DreamTheme.line)),
        ),
        child: SizedBox(
          height: short ? 46 : 50,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, label) in _categories.indexed)
                Flexible(
                  flex: short ? 1 : 0,
                  fit: short ? FlexFit.tight : FlexFit.loose,
                  child: Semantics(
                    button: true,
                    selected: index == _filterIndex,
                    label: label,
                    excludeSemantics: true,
                    child: InkWell(
                      onTap: () => setState(() => _filterIndex = index),
                      child: Padding(
                        padding: EdgeInsets.only(
                          right: short
                              ? 0
                              : box.maxWidth < 480
                              ? 20
                              : 32,
                        ),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                width: 2,
                                color: _filterIndex == index
                                    ? DreamTheme.accent
                                    : Colors.transparent,
                              ),
                            ),
                          ),
                          child: Center(
                            widthFactor: 1,
                            child: Text(
                              short && label.length > 2
                                  ? label.substring(0, 2)
                                  : label,
                              style: TextStyle(
                                fontSize: short ? 13 : 15,
                                color: _filterIndex == index
                                    ? DreamTheme.ink
                                    : DreamTheme.muted,
                                fontWeight: _filterIndex == index
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );

  Widget _empty(double height) {
    final everything = _filterIndex == 0;
    return SizedBox(
      height: height,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!loading) ...[
              CustomPaint(
                painter: const _EmptyPackPainter(),
                size: Size.square((height * .46).clamp(80, 196)),
              ),
              const SizedBox(height: 8),
              Text(
                everything ? '背包还是空的' : '暂无${_categories[_filterIndex]}',
                style: TextStyle(
                  color: DreamTheme.ink,
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                ),
              ),
              if (everything)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '探索时拾取的物品会放在这里',
                    style: TextStyle(fontSize: 13, color: DreamTheme.muted),
                  ),
                )
              else
                TextButton(
                  onPressed: () => setState(() => _filterIndex = 0),
                  style: TextButton.styleFrom(
                    foregroundColor: DreamTheme.accent,
                  ),
                  child: const Text('查看全部'),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _items(
    List<NovelInventoryItem> backpack, {
    required bool dense,
    Widget? profile,
  }) {
    final filtered = backpack
        .where((item) => _filterIndex == 0 || _category(item) == _filterIndex)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(backpack.length, dense),
        if (profile == null) _filters(),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refresh,
            color: DreamTheme.accent,
            backgroundColor: DreamTheme.panel,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                if (profile != null) ...[
                  SliverToBoxAdapter(child: profile),
                  SliverToBoxAdapter(child: _filters()),
                ],
                if (filtered.isEmpty)
                  SliverLayoutBuilder(
                    builder: (context, box) => SliverToBoxAdapter(
                      child: _empty(
                        math.max(
                          204.0,
                          box.viewportMainAxisExtent -
                              box.precedingScrollExtent,
                        ),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: EdgeInsets.only(top: dense ? 14 : 22, bottom: 28),
                    sliver: SliverLayoutBuilder(
                      builder: (context, box) {
                        final columns =
                            (box.crossAxisExtent / (dense ? 111 : 144))
                                .round()
                                .clamp(1, 6);
                        final gap = dense ? 10.0 : 16.0;
                        final width =
                            (box.crossAxisExtent - gap * (columns - 1)) /
                            columns;
                        return SliverGrid.builder(
                          itemCount: filtered.length,
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: columns,
                                crossAxisSpacing: gap,
                                mainAxisSpacing: gap,
                                mainAxisExtent: width * .83 + 76,
                              ),
                          itemBuilder: (context, index) =>
                              _tile(filtered[index], width),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _tile(NovelInventoryItem item, double width) {
    final wearable = _isWearable(item);
    final quality = _inventoryItemQuality(item);
    final enhancement = _equipmentEnhancement(item);
    final accent = _inventoryQualityColor(quality);
    return InkWell(
      onTap: () => _showItemDetail(item),
      borderRadius: BorderRadius.circular(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: width * .83,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Color.alphaBlend(
                  accent.withValues(alpha: quality > 1 ? .07 : 0),
                  DreamTheme.field,
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Stack(
                children: [
                  Center(
                    child: _InventoryItemIcon(item: item, size: width * .67),
                  ),
                  if (item.quantity > 1 || item.potionEffect.isNotEmpty)
                    Positioned(
                      bottom: 5,
                      right: 8,
                      child: Text(
                        '×${item.quantity}',
                        style: TextStyle(
                          color: DreamTheme.ink,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  if (enhancement > 0)
                    Positioned(
                      top: 6,
                      left: 8,
                      child: Text(
                        '+$enhancement',
                        style: TextStyle(
                          color: DreamTheme.accent,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            item.inventoryDisplayName,
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: DreamTheme.ink,
            ),
          ),
          Expanded(
            child: Row(
              children: [
                if (quality > 1) ...[
                  Icon(Icons.circle, size: 6, color: accent),
                  const SizedBox(width: 5),
                ],
                Expanded(
                  child: Text(
                    _displayTypeLabel(item),
                    style: TextStyle(fontSize: 12, color: DreamTheme.muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (wearable)
                  TextButton(
                    onPressed: busy.isEmpty ? () => _toggleWear(item) : null,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      minimumSize: const Size(40, 34),
                      padding: EdgeInsets.zero,
                      foregroundColor: DreamTheme.accent,
                    ),
                    child: Text(
                      busy.isNotEmpty && busy == item.id ? '处理中' : '穿戴',
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.controller, DreamTheme.day]),
      builder: (context, _) {
        final host = widget.controller.protagonist;
        final items = _allItems(widget.controller.inventory)
          ..sort((a, b) {
            final diff = _inventoryItemQuality(b)
                .compareTo(_inventoryItemQuality(a));
            return diff != 0 ? diff : a.name.compareTo(b.name);
          });
        final equipped = items
            .where((item) => _isWearable(item) && item.isEquipped)
            .toList();
        final backpack = items.where((item) => !item.isEquipped).toList();
        final media = MediaQuery.of(context);
        final rail = !widget.embedded
            ? 0.0
            : media.size.width < 650 || media.size.height < 540
            ? 52.0
            : 78.0;
        return Material(
          color: DreamTheme.page,
          child: SafeArea(
            child: Padding(
              padding: EdgeInsets.only(right: rail),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    right: BorderSide(
                      color: widget.embedded
                          ? DreamTheme.line
                          : Colors.transparent,
                    ),
                  ),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1160),
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final dense =
                            box.maxHeight <= 540 || box.maxWidth < 840;
                        final margin = dense ? 14.0 : 32.0;
                        final split =
                            box.maxWidth >= 640 ||
                            box.maxHeight <= 500 && box.maxWidth >= 555;
                        final profile = _profile(
                          host,
                          equipped,
                          collapsed: !split,
                          dense: dense,
                        );
                        final inset = EdgeInsets.symmetric(horizontal: margin);
                        if (!split)
                          return Padding(
                            padding: inset,
                            child: _items(
                              backpack,
                              dense: true,
                              profile: profile,
                            ),
                          );
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                              width: (box.maxWidth * .32).clamp(230.0, 364.0),
                              child: SingleChildScrollView(
                                primary: false,
                                padding: EdgeInsets.fromLTRB(
                                  margin,
                                  dense ? 16 : 34,
                                  margin,
                                  24,
                                ),
                                child: profile,
                              ),
                            ),
                            VerticalDivider(color: DreamTheme.line, width: 1),
                            Expanded(
                              child: Padding(
                                padding: inset.copyWith(top: dense ? 2 : 16),
                                child: _items(backpack, dense: dense),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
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

class _EquipmentBonusMeter extends StatelessWidget {
  const _EquipmentBonusMeter({
    required this.label,
    required this.level,
    required this.valueText,
  });
  final String label;
  final int level;
  final String valueText;
  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(fontSize: 13, color: DreamTheme.muted),
              ),
            ),
            Text(
              valueText,
              style: TextStyle(
                fontSize: 13,
                color: level > 0 ? DreamTheme.accent : DreamTheme.ink,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        LinearProgressIndicator(
          value: level / 10,
          minHeight: 3,
          color: DreamTheme.green,
          borderRadius: BorderRadius.circular(3),
          backgroundColor: DreamTheme.line,
        ),
      ],
    );
  }
}

/// A small canvas rucksack for an empty category, drawn at a 200-unit scale.
class _EmptyPackPainter extends CustomPainter {
  const _EmptyPackPainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 200);
    final brush = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    const outline = Color(0xff39483c);
    const moss = Color(0xff7e9972);
    const pale = Color(0xffb5c69a);
    const shade = Color(0xff526e54);
    const leather = Color(0xffac6f42);
    const gold = Color(0xffefc777);
    void shape(Path path, Color color, [double edge = 1.65]) {
      canvas.drawPath(
        path,
        brush
          ..style = PaintingStyle.fill
          ..color = color,
      );
      if (edge > 0)
        canvas.drawPath(
          path,
          brush
            ..style = PaintingStyle.stroke
            ..strokeWidth = edge
            ..color = outline,
        );
    }

    void rect(
      double x,
      double y,
      double w,
      double h,
      double r,
      Color color, [
      double edge = 1.65,
    ]) {
      shape(
        Path()..addRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h),
            Radius.circular(r),
          ),
        ),
        color,
        edge,
      );
    }

    void line(
      double x,
      double y,
      double a,
      double b,
      Color color, [
      double width = 1.5,
    ]) {
      canvas.drawLine(
        Offset(x, y),
        Offset(a, b),
        brush
          ..color = color
          ..strokeWidth = width,
      );
    }

    void leaf(double x, double y, double angle, Color color) {
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(angle);
      shape(
        Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(-9, -12, 0, -21)
          ..quadraticBezierTo(9, -11, 0, 0),
        color,
        0,
      );
      canvas.restore();
    }

    shape(
      Path()..addOval(const Rect.fromLTWH(16, 160, 168, 13)),
      const Color(0x34778a63),
      0,
    );
    for (final sign in [-1, 1]) {
      canvas.save();
      canvas.translate(101 + sign * 58.0, 164);
      canvas.scale(sign.toDouble(), 1);
      line(0, 0, 17, -32, moss, 2);
      leaf(12, -22, .28, moss);
      leaf(9, -17, 1.2, pale);
      leaf(6, -10, -.4, shade);
      leaf(16, -1, .96, moss);
      leaf(20, 0, 1.4, pale);
      canvas.restore();
    }
    canvas.translate(98, 103);
    canvas.rotate(-.07);
    canvas.translate(-98, -103);
    rect(80, 35, 36, 25, 11, leather);
    rect(87, 41, 22, 13, 6, const Color(0xffe0d0a9));
    rect(46, 77, 104, 80, 25, shade);
    rect(39, 114, 28, 42, 9, moss);
    rect(37, 111, 29, 11, 4, pale);
    rect(136, 107, 25, 49, 9, moss);
    rect(135, 106, 28, 12, 4, pale);
    rect(54, 62, 91, 104, 17, moss);
    rect(57, 136, 85, 28, 12, shade, 0);
    rect(56, 149, 87, 16, 8, leather);
    rect(68, 115, 60, 39, 8, pale);
    rect(69, 117, 57, 12, 5, moss, 0);
    line(70, 128, 126, 128, outline);
    line(115, 128, 113, 136, outline, 3);
    line(115, 129, 113, 134, gold, 1);
    rect(61, 101, 12, 20, 4, leather);
    rect(122, 101, 12, 20, 4, leather);
    shape(
      Path()
        ..moveTo(55, 72)
        ..lineTo(140, 72)
        ..lineTo(143, 96)
        ..quadraticBezierTo(143, 107, 132, 108)
        ..quadraticBezierTo(97, 116, 63, 108)
        ..quadraticBezierTo(51, 106, 52, 95)
        ..close(),
      pale,
    );
    rect(62, 73, 10, 40, 3, leather);
    rect(123, 73, 10, 40, 3, leather);
    for (final x in [60.0, 121.0]) {
      rect(x, 99, 14, 10, 2, gold, 1.2);
      line(x + 3, 104, x + 11, 104, outline, 2);
    }
    rect(84, 83, 27, 18, 4, const Color(0xffffe3ad), 1.2);
    shape(
      Path()
        ..moveTo(87, 98)
        ..lineTo(95, 88)
        ..lineTo(99, 94)
        ..lineTo(103, 90)
        ..lineTo(108, 98)
        ..close(),
      shade,
      0,
    );
    rect(101, 85, 4, 4, 2, leather, 0);
    rect(44, 48, 108, 28, 13, const Color(0xffe7bd80));
    line(51, 54, 137, 54, const Color(0xfff9dba6), 3);
    rect(132, 48, 21, 28, 12, const Color(0xffc69058));
    rect(137, 54, 11, 16, 6, const Color(0xffecc589), 1);
    line(142, 60, 142, 65, leather, 2);
    rect(61, 47, 10, 30, 3, leather);
    rect(119, 47, 10, 30, 3, leather);
    for (final x in [64.0, 122.0]) line(x, 51, x, 68, const Color(0xffd89d65));
    for (final x in [78.0, 86.0, 94.0, 102.0, 110.0, 118.0])
      line(x, 149, x + 3, 149, shade, 1);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_EmptyPackPainter oldDelegate) => false;
}

String _inventoryItemImageSource(NovelInventoryItem item) {
  if (item.visualAsset.isNotEmpty) return item.visualAsset;
  return switch (item.itemType.trim().toLowerCase()) {
    'fate_card' => 'assets/images/fate_card.webp',
    'revert_card' => 'assets/images/revert_card.webp',
    'gift' => 'assets/images/gift.webp',
    'skill_book' => 'assets/images/skill_book.webp',
    'image_card' => 'assets/images/image_card.webp',
    'lucky_card' => 'assets/images/lucky_card.webp',
    'cat_eye_stone' => 'assets/images/cat_eye_stone.webp',
    'enhance_stone' => 'assets/images/enhance_stone.webp',
    'blind_box' => 'assets/images/blind_box.webp',
    _ => '',
  };
}

class _InventoryItemIcon extends StatelessWidget {
  const _InventoryItemIcon({required this.item, required this.size});

  final NovelInventoryItem item;
  final double size;

  @override
  Widget build(BuildContext context) {
    final source = _inventoryItemImageSource(item);
    final fallback = Icon(
      switch (item.itemType) {
        'armor' || 'upper' || 'wearable' => LucideIcons.shirt,
        'back' => LucideIcons.backpack,
        'accessory' => LucideIcons.gem,
        'quest' || 'quest_item' || 'key_item' => LucideIcons.scrollText,
        _ => LucideIcons.package,
      },
      size: size * .54,
      color: DreamTheme.muted,
    );
    if (source.isEmpty)
      return SizedBox.square(dimension: size, child: fallback);
    final errorBuilder = (BuildContext _, Object __, StackTrace? ___) =>
        fallback;

    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * .10),
      child: source.startsWith(ItemModelRaster.prefix)
          ? ItemModelIcon(source: source, fallback: fallback)
          : source.startsWith('http://') || source.startsWith('https://')
          ? Image.network(
              source,
              fit: BoxFit.contain,
              errorBuilder: errorBuilder,
            )
          : Image.asset(
              source,
              fit: BoxFit.contain,
              errorBuilder: errorBuilder,
            ),
    );
  }
}

int _inventoryItemQuality(NovelInventoryItem item) {
  final rawQuality = item.raw['quality'];
  final quality = rawQuality is num
      ? rawQuality.round()
      : int.tryParse('$rawQuality') ?? 1;
  return quality.clamp(1, 10).toInt();
}

Color _inventoryQualityColor(int quality) {
  final value = quality.clamp(1, 10).toInt();
  return switch (value) {
    10 => const Color(0xFFFF7B7B),
    9 => const Color(0xFFFF83B7),
    8 => const Color(0xFF70D8D0),
    7 => const Color(0xFFFFAA58),
    6 => const Color(0xFFE3C66B),
    5 => const Color(0xFFB89AE8),
    4 => const Color(0xFF83B7EC),
    3 => const Color(0xFF77C890),
    2 => const Color(0xFF8FB99A),
    _ => DreamTheme.muted,
  };
}

class _EquipmentBonusValue {
  const _EquipmentBonusValue(
    this.label,
    this.rawValue,
    this.maxValue,
    this.valueText,
  );

  final String label;
  final int rawValue;
  final int maxValue;
  final String valueText;

  int get level {
    if (maxValue <= 0 || rawValue <= 0) return 0;
    return ((rawValue / maxValue) * 10).round().clamp(1, 10).toInt();
  }
}

class _InventoryEnhancementStars extends StatelessWidget {
  const _InventoryEnhancementStars({
    required this.level,
    this.compact = false,
    this.showLabel = false,
  });

  final int level;
  final bool compact;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final normalized = level.clamp(0, 10).toInt();
    if (normalized <= 0) return const SizedBox.shrink();
    final secondStage = normalized > 5;
    final visibleStars = secondStage ? normalized - 5 : normalized;
    final color = secondStage ? _inventoryHighEnhancement : _inventoryAccent;
    final size = compact ? 8.5 : 10.5;

    return Semantics(
      label: '强化 +$normalized',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (showLabel) ...<Widget>[
            Text(
              '+$normalized',
              style: TextStyle(
                color: color,
                fontSize: compact ? 8.2 : 9.5,
                fontWeight: FontWeight.w900,
                height: 1,
              ),
            ),
            SizedBox(width: compact ? 3 : 4),
          ],
          ...List<Widget>.generate(5, (index) {
            return Icon(
              Icons.star_rounded,
              size: size,
              color: index < visibleStars ? color : color.withOpacity(.16),
            );
          }),
        ],
      ),
    );
  }
}
