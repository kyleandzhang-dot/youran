part of '../novel_sheets.dart';

const _inventoryInk = _characterInk;
const _inventoryAccent = DreamTheme.green;
const _inventoryHighEnhancement = Color(0xFFFF9187);
const _inventoryText = Color(0xFFF2F2F4);
const _inventoryTextSoft = _characterTextSoft;
const _inventoryMuted = Color(0xA8FFFFFF);
const _inventoryLine = _characterLine;

const _inventoryDialogShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(22)),
  side: BorderSide(color: Color(0x30FFFFFF), width: 1),
);

Widget _inventoryOverlay(Widget child) => BackdropFilter(
  filter: ImageFilter.blur(sigmaX: 3, sigmaY: 3),
  child: child,
);

String _itemName(NovelInventoryItem item) =>
    inventoryTextOnly(item.inventoryDisplayName, fallback: '未命名物品');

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
  });

  final String name;
  final String mastery;
  final String description;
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
  String _loadError = '';
  bool _skillsExpanded = false;
  String? _expandedSkill;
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
    try {
      _loadError = '';
      await Future.wait<void>([
        widget.controller.refreshInventory(notify: false),
        widget.controller.refreshCharacterStatus(notify: false),
      ]);
    } catch (_) {
      if (mounted) _loadError = '背包暂时无法刷新，已保留现有物品';
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  List<NovelInventoryItem> _allItems(NovelInventoryData data) {
    final result = <NovelInventoryItem>[];
    final seen = <String>{};
    for (final item in <NovelInventoryItem>[
      ...data.storyItems,
      ...data.consumables,
    ]) {
      if (item.isStoreItem || item.itemType == 'currency') continue;
      final key = item.id.trim().isNotEmpty
          ? 'id:${item.id.trim()}'
          : '${item.itemType.trim()}:${item.name.trim()}';
      if (seen.add(key)) result.add(item);
    }
    return novelInventoryDisplayItems(result);
  }

  String _itemSlot(NovelInventoryItem item) {
    final raw = item.raw;
    final explicit = stringValue(
      raw['slot'] ?? raw['wear_slot'],
    ).trim().toLowerCase();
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
    if (item.supplyLabel.isNotEmpty) return item.supplyLabel;
    if (_category(item) == 3) return "道具";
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
    return intValue(
      raw['enhancement_level'] ?? raw['enhancementLevel'],
    ).clamp(0, 10).toInt();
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
      _EquipmentBonusValue(_InventoryGlyph.life, hp, 170, '+$hp%'),
      _EquipmentBonusValue(_InventoryGlyph.energy, energy, 170, '+$energy%'),
      _EquipmentBonusValue(_InventoryGlyph.power, attack, 170, '+$attack%'),
      _EquipmentBonusValue(_InventoryGlyph.guard, defense, 65, '+$defense%'),
      _EquipmentBonusValue(_InventoryGlyph.aim, hit, 45, '+$hit%'),
      _EquipmentBonusValue(_InventoryGlyph.motion, dodge, 25, '+$dodge%'),
      _EquipmentBonusValue(_InventoryGlyph.burst, critical, 50, '+$critical%'),
      _EquipmentBonusValue(
        _InventoryGlyph.capacity,
        itemUses - 2,
        12,
        '${itemUses}次',
      ),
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
                glyph: bonus.glyph,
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
    final rawSkills =
        widget.controller.inventory.protagonistState['skills'] ??
        status['skills'];
    if (rawSkills is List) {
      for (final raw in rawSkills) {
        if (raw is String) {
          final name = profileLabel(raw);
          if (name.isNotEmpty && names.add(name)) {
            result.add(_GameStyleSkillView(name: name));
          }
          continue;
        }
        if (raw is Map) {
          final map = raw.map((key, value) => MapEntry(key.toString(), value));
          final name = profileLabel(map['name']);
          if (name.isEmpty || !names.add(name)) continue;
          result.add(
            _GameStyleSkillView(
              name: name,
              mastery: profileLabel(map['mastery']),
              description: inventoryTextOnly(stringValue(map['description'])),
            ),
          );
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
            content: Text(inventoryTextOnly(message)),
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

  Future<void> _recycle(BuildContext detail, NovelInventoryItem item) async {
    final c = widget.controller;
    final backend = c.backend;
    if (backend is! NovelRecycleBackend || busy.isNotEmpty) return;
    final price = item.raw['recycle_price'] as int;
    final available = c.inventory.storyItems
        .firstWhere((i) => i.id == item.id, orElse: () => item)
        .quantity;
    var amount = 1;
    final ok = await showDialog<bool>(
      context: detail,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          backgroundColor: _inventoryInk,
          surfaceTintColor: Colors.transparent,
          shape: _inventoryDialogShape,
          elevation: 12,
          shadowColor: Colors.black54,
          title: Text(
            '回收${_itemName(item)}',
            style: const TextStyle(color: _inventoryText, fontSize: 18),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (available > 1)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      color: _inventoryText,
                      onPressed: amount > 1
                          ? () => update(() => amount--)
                          : null,
                      icon: const Icon(Icons.remove),
                    ),
                    Text(
                      '$amount / $available',
                      style: const TextStyle(color: _inventoryText),
                    ),
                    IconButton(
                      color: _inventoryText,
                      onPressed: amount < available
                          ? () => update(() => amount++)
                          : null,
                      icon: const Icon(Icons.add),
                    ),
                    TextButton(
                      onPressed: () => update(() => amount = available),
                      child: const Text('全部'),
                    ),
                  ],
                ),
              Text(
                '获得 ${price * amount} ${inventoryTextOnly(stringValue(item.raw['currency']))}，回收后无法撤销',
                style: const TextStyle(color: _inventoryTextSoft),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('确认回收'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted || !detail.mounted || busy.isNotEmpty) return;
    Navigator.pop(detail);
    setState(() => busy = item.id);
    try {
      await (backend as NovelRecycleBackend).recycleItem(
        c.sessionId,
        c.scenarioInstanceId,
        item.id,
        amount,
        price,
      );
      await c.refreshInventory();
      if (mounted)
        _showCharacterFloatingNotice(
          context,
          '已回收 · +${price * amount} ${inventoryTextOnly(stringValue(item.raw['currency']))}',
        );
    } catch (_) {
      if (mounted) _showCharacterFloatingNotice(context, '请刷新背包核对物品与余额');
    } finally {
      if (mounted) setState(() => busy = '');
    }
  }

  Future<void> _showItemDetail(NovelInventoryItem item) async {
    final wearable = _isWearable(item);
    final quality = _inventoryItemQuality(item);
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
      barrierColor: Colors.black.withValues(alpha: .32),
      pageBuilder: (outerDialogContext, _, __) {
        return _inventoryOverlay(StatefulBuilder(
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
                flashText = inventoryTextOnly(text);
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

            final media = MediaQuery.of(dialogContext);
            final source = _inventoryItemImageSource(displayItem);
            final model =
                displayItem.proceduralModelKey.isNotEmpty ||
                displayItem.hasGeneratedModel;
            final description = inventoryTextOnly(displayItem.description);
            final supply = inventoryTextOnly(displayItem.supplyEffectText);
            final currency = inventoryTextOnly(
              stringValue(item.raw['currency']),
            );
            final split =
                media.size.width - media.padding.horizontal >= 560 &&
                media.orientation == Orientation.landscape &&
                (model || source.isNotEmpty);
            final metadata = [
              _displayTypeLabel(item),
              if (quality > 0)
                item.potionEffect.isNotEmpty ? 'Lv.$quality' : '品质 $quality',
              if (wearable && enhancement > 0) '强化 +$enhancement',
              '持有 ×${item.quantity}',
            ].where((part) => part.isNotEmpty).join('  ·  ');
            final preview = model || source.isNotEmpty
                ? Container(
                    height: split ? 148 : 114,
                    width: double.infinity,
                    padding: const EdgeInsets.all(8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      gradient: RadialGradient(
                        colors: [
                          _inventoryAccent.withValues(alpha: .10),
                          const Color(0x06FFFFFF),
                        ],
                      ),
                    ),
                    child: model
                        ? ItemModelPreview(
                            modelKey: displayItem.proceduralModelKey,
                            asset: displayItem.visualAsset,
                            spec: displayItem.generatedModelSpec,
                          )
                        : _InventoryItemIcon(
                            source: source,
                            size: split ? 130 : 98,
                          ),
                  )
                : null;
            final details = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (description.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      description,
                      style: const TextStyle(
                        color: _inventoryTextSoft,
                        fontSize: 14,
                        height: 1.55,
                      ),
                    ),
                  ),
                if (supply.isNotEmpty && supply != description)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      supply,
                      style: const TextStyle(
                        color: _inventoryAccent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                if (!split && preview != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: preview,
                  ),
                if (item.raw['unit_price'] is int)
                  effectRow('单价', '${item.raw["unit_price"]} $currency'),
                if (wearable) ...[
                  const SizedBox(height: 8),
                  effectRow('基础效果', _baseEquipmentEffect(item)),
                  effectRow(
                    '强化效果',
                    _enhancementEffectForLevel(item, enhancement),
                    valueColor: enhancement <= 0
                        ? _inventoryMuted
                        : enhanceTone,
                  ),
                  if (affixes.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    for (final affix in affixes)
                      effectRow(
                        _affixDisplayNames[affix.key] ?? '属性',
                        '+${affix.value}%',
                        valueColor: _inventoryAccent,
                      ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Image.asset(
                        'assets/images/enhance_stone.webp',
                        width: 20,
                        height: 20,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '玄石 ×$enhanceStoneQuantity',
                          style: const TextStyle(
                            color: _inventoryText,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      Text(
                        enhancement >= 10 ? '已满级' : '成功率 $enhancementRate%',
                        style: const TextStyle(
                          color: _inventoryMuted,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ],
                TextButtonTheme(
                  data: TextButtonThemeData(
                    style: TextButton.styleFrom(
                      foregroundColor: _inventoryAccent,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      backgroundColor: const Color(0x0DFFFFFF),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      if (item.selfUseLabel.isNotEmpty)
                        TextButton.icon(
                          icon: Icon(
                            switch (item.selfUseLabel) {
                              '饮用' => Icons.water_drop_rounded,
                              '用药' => Icons.medical_services_outlined,
                              _ => Icons.restaurant_rounded,
                            },
                            size: 16,
                          ),
                          label: Text('${item.selfUseLabel} ×1'),
                          onPressed:
                              enhancing || generatingModel || busy.isNotEmpty
                              ? null
                              : () async {
                                  Navigator.of(dialogContext).pop();
                                  setState(() => busy = item.id);
                                  try {
                                    final result = await widget.controller
                                        .useOwnSupply(item);
                                    if (mounted)
                                      _showCharacterFloatingNotice(
                                        context,
                                        inventoryTextOnly(
                                          stringValue(result['summary']),
                                        ),
                                      );
                                  } catch (error) {
                                    if (mounted)
                                      _showCharacterFloatingNotice(
                                        context,
                                        inventoryTextOnly('$error'),
                                      );
                                  } finally {
                                    if (mounted) setState(() => busy = '');
                                  }
                                },
                        ),
                      if (item.canReference &&
                          item.potionEffect.isEmpty &&
                          !wearable &&
                          !displayItem.hasGeneratedModel)
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: _inventoryAccent,
                          ),
                          onPressed: generatingModel
                              ? null
                              : () async {
                                  setDialogState(() => generatingModel = true);
                                  try {
                                    await widget.controller.generateItemModel(
                                      item,
                                    );
                                    if (!dialogContext.mounted) return;
                                    final updated = widget
                                        .controller
                                        .inventory
                                        .storyItems
                                        .where((entry) => entry.id == item.id)
                                        .firstOrNull;
                                    setDialogState(() {
                                      displayItem = updated ?? item;
                                    });
                                  } catch (error) {
                                    if (dialogContext.mounted)
                                      showFlash(
                                        success: false,
                                        text: error is NovelBackendException
                                            ? error.message
                                            : '外观生成失败，请稍后重试',
                                      );
                                  } finally {
                                    if (dialogContext.mounted)
                                      setDialogState(
                                        () => generatingModel = false,
                                      );
                                  }
                                },
                          icon: generatingModel
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : null,
                          label: Text(generatingModel ? '正在生成外观…' : '生成物品外观'),
                        ),
                      if (item.raw['recycle_price'] is int && !item.isEquipped)
                        TextButton(
                          onPressed: enhancing || generatingModel
                              ? null
                              : () => _recycle(dialogContext, item),
                          child: Text(
                            '回收 · ${item.raw["recycle_price"]} ${inventoryTextOnly(stringValue(item.raw['currency']))} / 件',
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );

            return SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 28,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: split ? 602 : 396,
                      maxHeight: 600,
                    ),
                    child: Material(
                      color: _inventoryInk,
                      surfaceTintColor: Colors.transparent,
                      textStyle: const TextStyle(
                        fontFamily: 'YoranUI',
                        fontFamilyFallback: ['YoranSC'],
                        color: _inventoryText,
                      ),
                      shape: _inventoryDialogShape,
                      elevation: 12,
                      shadowColor: Colors.black54,
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 16, 8, 12),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _itemName(displayItem),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 21,
                                          fontWeight: FontWeight.w700,
                                          height: 1.25,
                                        ),
                                      ),
                                      const SizedBox(height: 5),
                                      Text(
                                        metadata,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: _inventoryMuted,
                                          height: 1.35,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: '关闭',
                                  onPressed: enhancing
                                      ? null
                                      : () => Navigator.pop(dialogContext),
                                  icon: const Icon(
                                    LucideIcons.x,
                                    size: 20,
                                    color: _inventoryTextSoft,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Flexible(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.fromLTRB(
                                20,
                                14,
                                20,
                                18,
                              ),
                              child: split
                                  ? Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        SizedBox(width: 156, child: preview),
                                        const SizedBox(width: 18),
                                        Expanded(child: details),
                                      ],
                                    )
                                  : details,
                            ),
                          ),
                          if (flashText.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 5,
                              ),
                              child: Text(
                                flashText,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: flashSuccess == true
                                      ? _inventoryAccent
                                      : _inventoryHighEnhancement,
                                ),
                              ),
                            ),
                          if (wearable)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: FilledButton(
                                      style: FilledButton.styleFrom(
                                        foregroundColor: enhanceTone,
                                        backgroundColor: Colors.white.withValues(alpha: .08),
                                        disabledBackgroundColor: Colors.white.withValues(alpha: .04),
                                        minimumSize: const Size(0, 44),
                                        disabledForegroundColor:
                                            _inventoryMuted,
                                      ),
                                      onPressed: canEnhance ? enhanceNow : null,
                                      child: Text(
                                        enhancing
                                            ? '强化中…'
                                            : enhancement >= 10
                                            ? '已满级'
                                            : '强化',
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: FilledButton(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: _inventoryAccent,
                                        foregroundColor: DreamTheme.onGreen,
                                        minimumSize: const Size(0, 44),
                                      ),
                                      onPressed: busy.isNotEmpty || enhancing
                                          ? null
                                          : () {
                                              Navigator.pop(dialogContext);
                                              unawaited(_toggleWear(item));
                                            },
                                      child: Text(
                                        item.isEquipped ? '卸下' : '穿戴',
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ));
      },
    );
  }

  bool _profileOpen = false;
  static const _categories = ['全部', '任务道具', '装备', '道具'];

  int _category(NovelInventoryItem item) {
    if (_isWearable(item)) return 2;
    // The story protocol also marks ordinary supplies as referenceable quests.
    final rawType = stringValue(
      item.raw['item_type'] ?? item.raw['type'],
    ).trim().toLowerCase();
    if (item.supplyLabel.isNotEmpty ||
        const {
          'misc',
          'resource',
          'ingredient',
          'item',
          'consumable',
        }.contains(rawType))
      return 3;
    return item.isQuestItem ? 1 : 3;
  }

  Widget _profile(
    NovelCharacter? host,
    List<NovelInventoryItem> equipped, {
    required bool collapsed,
    required bool dense,
  }) {
    final name = inventoryTextOnly(
      host?.name.trim().isNotEmpty == true
          ? host!.name
          : widget.controller.protagonistName,
      fallback: '主角',
    );
    final status = host?.status ?? const <String, dynamic>{};
    final state = widget.controller.inventory.protagonistState;
    final level = profileLevel(state['level'] ?? status['level']);
    final portrait = host?.portraitUrl.trim() ?? '';
    final avatar = host?.avatarUrl.trim() ?? '';
    final skills = _skills(host);
    final textStyle = TextStyle(
      color: _inventoryText,
      fontSize: dense ? 13 : 14,
      fontWeight: FontWeight.w500,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: collapsed
              ? () => setState(() => _profileOpen = !_profileOpen)
              : null,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Container(
                  width: dense ? 48 : 60,
                  height: dense ? 48 : 60,
                  clipBehavior: Clip.antiAlias,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0x66000000),
                  ),
                  child: NovelArtwork(
                    url: avatar.isEmpty ? portrait : avatar,
                    alignment: Alignment.topCenter,
                    assetCandidates: [
                      host?.gender == '女'
                          ? 'assets/images/female.webp'
                          : 'assets/images/male.webp',
                    ],
                    fallbackText: name,
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: dense ? 18 : 22,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1,
                          color: _inventoryText,
                        ),
                      ),
                      if (level.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          level,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: _inventoryMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (collapsed)
                  Icon(
                    _profileOpen
                        ? LucideIcons.chevronUp
                        : LucideIcons.chevronDown,
                    size: 18,
                    color: _inventoryMuted,
                    semanticLabel: _profileOpen ? '收起角色信息' : '展开角色信息',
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
                      if (_inventoryItemImageSource(item).isNotEmpty) ...[
                        _InventoryItemIcon(
                          source: _inventoryItemImageSource(item),
                          size: 38,
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: Text(
                          _itemName(item),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textStyle,
                        ),
                      ),
                      if (_equipmentEnhancement(item) > 0)
                        Text(
                          ' +${_equipmentEnhancement(item)}',
                          style: textStyle.copyWith(color: _inventoryAccent),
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
              _skillRow(skill, textStyle),
          ],
          if (collapsed) const SizedBox(height: 14),
        ],
      ],
    );
  }

  Widget _skillRow(_GameStyleSkillView skill, TextStyle style) {
    final hasDetail = skill.description.isNotEmpty;
    final open = hasDetail && _expandedSkill == skill.name;
    return InkWell(
      onTap: hasDetail
          ? () => setState(() => _expandedSkill = open ? null : skill.name)
          : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _InventoryGlyph.skill.icon(size: 18),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    skill.name,
                    style: style,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (skill.mastery.isNotEmpty && skill.mastery != '已掌握')
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 72),
                    child: Text(
                      skill.mastery,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: _inventoryMuted,
                      ),
                    ),
                  ),
                if (hasDetail) ...[
                  const SizedBox(width: 6),
                  Icon(
                    open ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                    color: _inventoryMuted,
                    size: 15,
                  ),
                ],
              ],
            ),
            if (open)
              Padding(
                padding: const EdgeInsets.only(left: 27, top: 6),
                child: Text(
                  skill.description,
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.5,
                    color: _inventoryMuted,
                  ),
                ),
              ),
          ],
        ),
      ),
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
              color: _inventoryText,
              fontSize: dense ? 14 : 16,
            ),
          ),
          if (count != null)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text(
                '$count',
                style: TextStyle(color: _inventoryMuted, fontSize: 13),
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
                  style: TextStyle(color: _inventoryAccent, fontSize: 13),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _craft() async {
    final c = widget.controller;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: .32),
      builder: (_) => _inventoryOverlay(NovelCraftingDialog(
        items: c.inventory.storyItems.where((i) =>
            i.id.isNotEmpty && !i.isEquipped && i.quantity > 0 &&
            !i.isStoreItem && !const {'currency', 'gift', 'lucky_card'}.contains(i.itemType)).toList(),
        submit: (goal, refs) => c.performSceneInteraction(
          action: 'craft',
          message: goal,
          itemId: refs.first['id'] as String,
          point: {'references': refs},
        ),
      )),
    );
    if (mounted) setState(() {});
  }

  Widget _header(int count, bool dense) => SizedBox(
    height: dense ? 48 : 66,
    child: Row(
      children: [
        Text(
          '背包',
          style: TextStyle(
            color: _inventoryText,
            fontSize: 18,
            letterSpacing: 1.6,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 12),
        if (!loading)
          Expanded(
            child: Text(
              '$count 种物品',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: _inventoryMuted),
            ),
          )
        else
          const Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: SizedBox.square(
                dimension: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: _inventoryAccent,
                ),
              ),
            ),
          ),
        Expanded(
          flex: 2,
          child: FittedBox(
            alignment: Alignment.centerRight,
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.controller.inventory.currencyLabel.isNotEmpty) ...[
                  Text(
                    inventoryTextOnly(
                      widget.controller.inventory.currencyLabel,
                    ),
                    style: const TextStyle(color: _inventoryText, fontSize: 14),
                  ),
                  const SizedBox(width: 10),
                ],
                NovelScoreChip(score: widget.controller.score, compact: true),
              ],
            ),
          ),
        ),
        if (!widget.embedded)
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            tooltip: '关闭背包',
            icon: Icon(LucideIcons.x, size: 20, color: _inventoryText),
          ),
      ],
    ),
  );

  Widget _filters() => ClipRRect(
    borderRadius: BorderRadius.circular(99),
    child: Container(
      constraints: const BoxConstraints(maxWidth: 334),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFF0C0F12),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        children: [
          for (var i = 0; i < _categories.length; i++)
            Expanded(
              flex: i == 1 ? 4 : 3,
              child: Semantics(
                key: ValueKey('inventory-filter-${_categories[i]}'),
                selected: _filterIndex == i,
                button: true,
                child: Material(
                  color: _filterIndex == i
                      ? _inventoryAccent
                      : Colors.transparent,
                  animationDuration: const Duration(milliseconds: 180),
                  shape: const StadiumBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => setState(() => _filterIndex = i),
                    child: SizedBox(
                      height: 40,
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _categories[i],
                            style: TextStyle(
                              color: _filterIndex == i
                                  ? _inventoryInk
                                  : _inventoryTextSoft,
                              fontWeight: _filterIndex == i
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              fontSize: 13,
                              letterSpacing: .7,
                            ),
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

  Widget _empty(double height) {
    final everything = _filterIndex == 0;
    return SizedBox(
      height: height,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!loading) ...[
              Text(
                everything ? '暂无物品' : '暂无${_categories[_filterIndex]}',
                style: TextStyle(
                  color: _inventoryText,
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                ),
              ),
              if (everything)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '探索时拾取的物品会放在这里',
                    style: TextStyle(fontSize: 13, color: _inventoryMuted),
                  ),
                )
              else
                TextButton(
                  onPressed: () => setState(() => _filterIndex = 0),
                  style: TextButton.styleFrom(
                    foregroundColor: _inventoryAccent,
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
    final compact = dense && MediaQuery.sizeOf(context).height <= 400;
    final filtered = backpack
        .where((item) => _filterIndex == 0 || _category(item) == _filterIndex)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(backpack.length, dense),
        if (_loadError.isNotEmpty)
          Row(
            children: [
              Expanded(
                child: Text(
                  _loadError,
                  style: const TextStyle(color: _inventoryMuted, fontSize: 13),
                ),
              ),
              TextButton(
                onPressed: _refresh,
                style: TextButton.styleFrom(foregroundColor: _inventoryAccent),
                child: const Text('重试'),
              ),
            ],
          ),
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              RefreshIndicator(
                onRefresh: _refresh,
                color: _inventoryAccent,
                backgroundColor: _inventoryInk,
                child: CustomScrollView(
                  key: ValueKey(_filterIndex),
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    if (profile != null) ...[
                      SliverToBoxAdapter(child: profile),
                    ],
                    if (filtered.isEmpty)
                      SliverLayoutBuilder(
                        builder: (context, box) => SliverToBoxAdapter(
                          child: _empty(
                            math.max(
                              204.0,
                              box.viewportMainAxisExtent -
                                  box.precedingScrollExtent -
                                  84,
                            ),
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: EdgeInsets.only(
                          top: compact
                              ? 6
                              : dense
                              ? 10
                              : 16,
                        ),
                        sliver: SliverLayoutBuilder(
                          builder: (context, box) {
                            final columns = box.crossAxisExtent >= 428 ? 2 : 1;
                            const gap = 12.0;
                            return SliverGrid.builder(
                              itemCount: filtered.length,
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: columns,
                                    crossAxisSpacing: gap,
                                    mainAxisSpacing: compact ? 6 : 8,
                                    mainAxisExtent: compact
                                        ? 54
                                        : dense
                                        ? 64
                                        : 74,
                                  ),
                              itemBuilder: (context, index) =>
                                  _tile(filtered[index], dense),
                            );
                          },
                        ),
                      ),
                    const SliverToBoxAdapter(child: SizedBox(height: 84)),
                  ],
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 12,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(child: _filters()),
                    const SizedBox(width: 12),
                    IconButton.filled(
                      tooltip: '制造',
                      style: IconButton.styleFrom(
                        backgroundColor: _inventoryAccent,
                        minimumSize: const Size.square(46),
                      ),
                      onPressed: loading || busy.isNotEmpty ? null : _craft,
                      icon: const _ForgeMark(_inventoryInk, 23),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _tile(NovelInventoryItem item, bool dense) {
    final wearable = _isWearable(item);
    final enhancement = _equipmentEnhancement(item);
    final source = _inventoryItemImageSource(item);
    final side = dense ? 34.0 : 42.0;
    final price = item.raw['unit_price'];
    final label = _category(item) == 1
        ? '任务道具'
        : wearable
        ? _displayTypeLabel(item)
        : item.supplyLabel.isEmpty
        ? '道具'
        : item.supplyLabel;
    final detail = [
      label,
      if (item.raw['quality_name'] != null)
        '${item.raw['quality_name']} Q${_inventoryItemQuality(item)}',
      if (enhancement > 0) '强化 +$enhancement',
      if (price is int)
        '$price ${inventoryTextOnly(stringValue(item.raw['currency']))} / 件',
    ].join('  ·  ');
    return Material(
      color: const Color(0x0BFFFFFF),
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _showItemDetail(item),
        hoverColor: _inventoryAccent.withValues(alpha: .06),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: dense ? 10 : 14),
          child: Row(
            children: [
              if (source.isNotEmpty) ...[
                _InventoryItemIcon(source: source, size: side),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _itemName(item),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: dense ? 15 : 16,
                        fontWeight: FontWeight.w600,
                        color: _inventoryText,
                        letterSpacing: .5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      inventoryTextOnly(detail),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: _inventoryMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (item.quantity > 1 || item.potionEffect.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Text(
                    '×${item.quantity}',
                    style: const TextStyle(
                      fontSize: 14,
                      color: _inventoryMuted,
                    ),
                  ),
                ),
              if (wearable)
                TextButton(
                  onPressed: busy.isEmpty ? () => _toggleWear(item) : null,
                  style: TextButton.styleFrom(
                    foregroundColor: _inventoryAccent,
                    backgroundColor: _inventoryAccent.withValues(alpha: .12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    textStyle: Theme.of(context).textTheme.labelMedium
                        ?.copyWith(fontWeight: FontWeight.w700, fontSize: 12),
                    minimumSize: const Size(48, 32),
                  ),
                  child: Text(
                    busy.isNotEmpty && busy == item.id ? '处理中' : '穿戴',
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final host = widget.controller.protagonist;
        final items = _allItems(widget.controller.inventory)
          ..sort((a, b) {
            final diff = _inventoryItemQuality(
              b,
            ).compareTo(_inventoryItemQuality(a));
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
          color: _inventoryInk,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(-.22, -.6),
                radius: 1.15,
                colors: [Color(0xFF282F36), Color(0xFF171B22)],
              ),
            ),
            child: SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(0, 8, rail, 8),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1160),
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final dense =
                            box.maxHeight <= 540 || box.maxWidth < 840;
                        final margin = dense ? 18.0 : 36.0;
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
                                  dense ? 16 : 32,
                                  24,
                                ),
                                child: profile,
                              ),
                            ),

                            Expanded(
                              child: Padding(
                                padding: inset.copyWith(
                                  left: dense ? 12 : 32,
                                  top: dense ? 2 : 16,
                                ),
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
    required this.glyph,
    required this.level,
    required this.valueText,
  });
  final _InventoryGlyph glyph;
  final int level;
  final String valueText;
  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Row(
          children: [
            glyph.icon(size: 14, color: _inventoryMuted),
            const SizedBox(width: 5),
            Text(
              glyph.label,
              style: const TextStyle(fontSize: 13, color: _inventoryMuted),
            ),
            const SizedBox(width: 3),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  valueText,
                  style: TextStyle(
                    fontSize: 13,
                    color: level > 0 ? _inventoryAccent : _inventoryText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        LinearProgressIndicator(
          value: level / 10,
          minHeight: 3,
          color: _inventoryAccent,
          borderRadius: BorderRadius.circular(3),
          backgroundColor: _inventoryLine,
        ),
      ],
    );
  }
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
  const _InventoryItemIcon({required this.source, required this.size});

  final String source;
  final double size;

  @override
  Widget build(BuildContext context) {
    final errorBuilder = (BuildContext _, Object __, StackTrace? ___) =>
        const SizedBox.shrink();

    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * .10),
      child: source.startsWith(ItemModelRaster.prefix)
          ? ItemModelIcon(source: source)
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

class _EquipmentBonusValue {
  const _EquipmentBonusValue(
    this.glyph,
    this.rawValue,
    this.maxValue,
    this.valueText,
  );

  final _InventoryGlyph glyph;
  final int rawValue;
  final int maxValue;
  final String valueText;

  int get level {
    if (maxValue <= 0 || rawValue <= 0) return 0;
    return ((rawValue / maxValue) * 10).round().clamp(1, 10).toInt();
  }
}
