part of '../novel_widgets.dart';

/// Prefer the smallest matching region, as in the server's plate lookup.
JsonMap? novelRegionAt(
  List<JsonMap> rows,
  Offset uv, {
  List waterRows = const [],
}) {
  JsonMap? hit;
  var area = double.infinity;
  for (final row in rows) {
    final box = row['box'];
    if (box is! List || box.length != 4) continue;
    final rect = Rect.fromLTRB(
      doubleValue(box[0]),
      doubleValue(box[1]),
      doubleValue(box[2]),
      doubleValue(box[3]),
    );
    final size = rect.width * rect.height;
    if (!rect.isEmpty && size < area && rect.contains(uv * 1000)) {
      if (row['motion'] == 'water' && waterRows.length == 768) {
        final spans = waterRows[(uv.dy * 768).floor().clamp(0, 767)] as List;
        final x = uv.dx * 1536;
        var wet = false;
        for (var i = 0; i + 1 < spans.length; i += 2) {
          if (x >= spans[i] && x < spans[i + 1]) {
            wet = true;
            break;
          }
        }
        if (!wet) continue;
      }
      hit = row;
      area = size;
    }
  }
  return hit;
}

class NovelSelectionPainter extends CustomPainter {
  const NovelSelectionPainter(this.box);
  final Rect box;
  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(box, const Radius.circular(4));
    canvas.drawRRect(
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = Colors.black26
        ..strokeWidth = 3,
    );
    canvas.drawRRect(
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = Colors.white
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(NovelSelectionPainter old) => old.box != box;
}

class NovelSceneryAction extends StatefulWidget {
  const NovelSceneryAction({
    super.key,
    required this.controller,
    required this.entity,
  });
  final NovelGameController controller;
  final JsonMap entity;
  @override
  State<NovelSceneryAction> createState() => _SceneryState();
}

class _SceneryState extends State<NovelSceneryAction> {
  static const _fieldBorder = OutlineInputBorder(
    borderSide: BorderSide.none,
    borderRadius: BorderRadius.all(Radius.circular(12)),
  );
  late final input = TextEditingController(
    text: stringValue(widget.entity['draft']),
  );
  late Map<String, int> chosen = {
    for (final r in asJsonList(widget.entity['references']))
      stringValue(r['id']): intValue(r['quantity'], 1),
  };
  List<JsonMap> get references => [
    for (final e in chosen.entries) {'id': e.key, 'quantity': e.value},
  ];

  Future<void> _chooseTools(List<NovelInventoryItem> items) async {
    final picked = await showDialog<Map<String, int>>(
      context: context,
      builder: (_) => _SceneryTools(items: items, initial: chosen),
    );
    if (mounted && picked != null) setState(() => chosen = picked);
  }

  JsonMap result = {};
  final actionFocus = FocusNode();
  NovelDiceRoll? showingRoll;
  bool busy = false;
  String error = '';
  NovelGameController get game => widget.controller;
  @override
  void dispose() {
    actionFocus.dispose();
    input.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    final message = input.text.trim();
    if (message.isEmpty && asJsonMap(widget.entity['region']).isNotEmpty) {
      actionFocus.requestFocus();
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = '';
    });
    try {
      if (game.sceneMap.currentSceneId != widget.entity['scene_id'])
        throw Exception('场景已变化');
      final data = await game.performSceneInteraction(
        action: message.isEmpty ? 'look' : 'scenery',
        point: {
          ...asJsonMap(widget.entity['point']),
          if (message.isNotEmpty && chosen.isNotEmpty) 'references': references,
        },
        message: message,
        itemId: message.isEmpty || chosen.isEmpty ? '' : chosen.keys.first,
      );
      if (!mounted) return;
      if (data.isEmpty) {
        Navigator.pop(context);
        return;
      }
      if (data['approach'] != null) {
        Navigator.pop(context, {
          'foot': data['approach'],
          'draft': message,
          'references': references,
        });
        return;
      }
      if (data['inventory_changed'] == true) chosen.clear();
      result = data;
      final dice = asJsonMap(data['dice']);
      if (dice.isNotEmpty) {
        setState(() => showingRoll = NovelDiceRoll.fromJson(dice));
        await Future<void>.delayed(const Duration(milliseconds: 1650));
        if (mounted) setState(() => showingRoll = null);
      }
    } catch (e) {
      error = e.toString();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final entity = widget.entity;
    final size = MediaQuery.sizeOf(context);
    final anchor = Offset(
      doubleValue(entity['screenX'], size.width / 2),
      doubleValue(entity['screenY'], size.height / 2),
    );
    final ground = asJsonMap(entity['ground']);
    final target = asJsonMap(result['target']);
    final region = asJsonMap(entity['region']);
    final landmark = asJsonMap(target['landmark'] ?? entity['landmark']);
    final destination = stringValue(landmark['name']).trim();
    final dice = asJsonMap(result['dice']);
    final name = stringValue(
      ground.isEmpty ? target['name'] : asJsonMap(ground['item'])['name'],
      stringValue(region['name'], destination.isEmpty ? '周围环境' : destination),
    );
    final items = game.inventory.storyItems
        .where(
          (i) =>
              i.id.isNotEmpty &&
              i.quantity > 0 &&
              !i.isEquipped &&
              !const {'currency', 'gift', 'lucky_card'}.contains(i.itemType),
        )
        .toList();
    final names = {for (final i in items) i.id: i.name};
    final label = chosen.isEmpty
        ? '选择工具'
        : chosen.entries
              .map(
                (e) =>
                    '${names[e.key] ?? '已失效'}${e.value > 1 ? ' ×${e.value}' : ''}',
              )
              .join('、');
    final frame = entity['frame'];
    return PopScope(
      canPop: !busy,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (frame is Rect)
            IgnorePointer(
              child: CustomPaint(painter: NovelSelectionPainter(frame)),
            ),
          AnimatedPadding(
            duration: const Duration(milliseconds: 130),
            padding: MediaQuery.viewInsetsOf(context),
            child: CustomSingleChildLayout(
              delegate: _ScenePlacement(
                anchor,
                anchor,
                MediaQuery.paddingOf(context),
                panelWidth: 266,
              ),
              child: Material(
                key: const ValueKey('scenery-action-panel'),
                color: Colors.white,
                surfaceTintColor: Colors.white,
                elevation: 6,
                shadowColor: const Color(0x38213128),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                clipBehavior: Clip.antiAlias,
                textStyle: const TextStyle(
                  fontFamily: 'NovelMiSans',
                  fontSize: 14,
                  color: const Color(0xff222528),
                  height: 1.4,
                ),
                child: SingleChildScrollView(
                  primary: false,
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 0, 0, 0),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (!busy)
                              IconButton(
                                tooltip: '关闭',
                                onPressed: () => Navigator.pop(context),
                                icon: const Icon(
                                  Icons.close_rounded,
                                  size: 20,
                                  color: Color(0xff62666a),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (busy && result.isEmpty) ...[
                        const Padding(
                          padding: EdgeInsets.all(15),
                          child: Text('正在判断…'),
                        ),
                      ] else if (ground.isNotEmpty) ...[
                        if (entity['inReach'] == true)
                          _action(
                            '拾取',
                            () => Navigator.pop(context, {'pickup': true}),
                          )
                        else
                          _action(
                            '走近交互',
                            () => Navigator.pop(context, {'foot': ground}),
                          ),
                      ] else if (result.isNotEmpty) ...[
                        if (dice.isNotEmpty)
                          _note(
                            "${dice['label']}   D20  ${dice['roll']}   难度  ${dice['dc']}",
                          ),
                        _note(
                          stringValue(
                            result['summary'],
                          ).replaceFirst('$name · ', ''),
                        ),

                        _action('继续交互', () {
                          setState(() {
                            result = {};
                            input.clear();
                          });
                        }),
                      ] else ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: TextField(
                            controller: input,
                            focusNode: actionFocus,
                            maxLength: 180,
                            minLines: 1,
                            maxLines: 3,
                            cursorColor: AppColors.accent,
                            textInputAction: TextInputAction.done,
                            style: const TextStyle(
                              fontFamily: 'NovelMiSans',
                              fontSize: 14,
                              color: const Color(0xff222528),
                            ),
                            decoration: InputDecoration(
                              hintText: '想怎么做？',
                              hintStyle: const TextStyle(
                                color: Color(0xff777b80),
                              ),
                              counterText: '',
                              filled: true,
                              fillColor: const Color(0xfff4f6f5),
                              isDense: true,
                              contentPadding: const EdgeInsets.all(12),
                              border: _fieldBorder,
                              enabledBorder: _fieldBorder,
                              focusedBorder: _fieldBorder,
                            ),
                          ),
                        ),

                        Row(
                          children: [
                            Expanded(
                              child: TextButton(
                                onPressed: () => _chooseTools(items),
                                style: TextButton.styleFrom(
                                  alignment: Alignment.centerLeft,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                  ),
                                  foregroundColor: const Color(0xff4c5952),
                                ),
                                child: Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                    ),
                                    const Icon(
                                      Icons.expand_more_rounded,
                                      size: 17,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 86,
                              child: ValueListenableBuilder<TextEditingValue>(
                                valueListenable: input,
                                builder: (_, v, __) => _action(
                                  region.isEmpty && v.text.trim().isEmpty
                                      ? '观察'
                                      : '执行',
                                  submit,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (!busy &&
                          destination.isNotEmpty &&
                          stringValue(landmark['id']).isNotEmpty)
                        TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xff34483f),
                            minimumSize: const Size(0, 42),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => Navigator.pop(context, {
                            'story': true,
                            'landmark': {
                              ...landmark,
                              'kind': 'landmark_action',
                            },
                          }),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.search_rounded, size: 18),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  '调查$destination',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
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
          if (showingRoll != null)
            Positioned.fill(
              child: AbsorbPointer(child: NovelDiceOverlay(roll: showingRoll!)),
            ),
          if (result['success'] != null || error.isNotEmpty)
            Positioned(
              left: 12,
              right: 12,
              bottom: 14 + MediaQuery.paddingOf(context).bottom,
              child: IgnorePointer(child: Center(child: _outcome(dice))),
            ),
        ],
      ),
    );
  }

  Widget _outcome(JsonMap dice) {
    final body = asJsonMap(result['survival']);
    final spent = doubleValue(result['spent']);
    final failed = error.isNotEmpty || result['success'] == false;
    final details = <String>[
      if (error.isNotEmpty)
        error.replaceFirst('Exception: ', '')
      else ...[
        stringValue(dice['label'], failed ? '失败' : '成功'),
        if (spent > 0) '体力 −${spent.ceil()}',
        if (body['stamina_cap'] != null)
          '今日上限 ${doubleValue(body['stamina_cap']).ceil()}',
        if (dice['grade'] == 'critical_fail') '含额外损耗',
      ],
    ];
    return Material(
      color: const Color(0xF2222826),
      borderRadius: BorderRadius.circular(15),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Text(
          details.join('  ·  '),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: failed ? const Color(0xFFFFACA0) : Colors.white,
          ),
        ),
      ),
    );
  }

  Widget _note(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
    child: Text(text),
  );
  Widget _action(String text, VoidCallback onTap) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      minimumSize: const Size(0, 44),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: const StadiumBorder(),
      backgroundColor: text == '执行'
          ? AppColors.accent
          : const Color(0xfff1f2f3),
      foregroundColor: const Color(0xff222528),
      textStyle: const TextStyle(
        fontFamily: 'NovelMiSans',
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
    ),
    child: Text(text),
  );
}

class _SceneryTools extends StatefulWidget {
  const _SceneryTools({required this.items, required this.initial});
  final List<NovelInventoryItem> items;
  final Map<String, int> initial;

  @override
  State<_SceneryTools> createState() => _SceneryToolsState();
}

class _SceneryToolsState extends State<_SceneryTools> {
  static const limit = 5;
  late final selection = Map<String, int>.of(widget.initial);
  bool showLimit = false;

  void change(NovelInventoryItem item, int amount) {
    final exceedsLimit =
        amount > 0 &&
        !selection.containsKey(item.id) &&
        selection.length >= limit;
    setState(() {
      showLimit = exceedsLimit;
      if (exceedsLimit) return;
      if (amount <= 0) {
        selection.remove(item.id);
      } else {
        selection[item.id] = amount.clamp(1, item.quantity);
      }
    });
  }

  Widget _quantity(NovelInventoryItem item, int count) {
    Widget step(IconData icon, int delta) => IconButton(
      tooltip: delta < 0 ? '减少数量' : '增加数量',
      onPressed: count + delta > item.quantity
          ? null
          : () => change(item, count + delta),
      icon: Icon(icon, size: 20),
      color: AppColors.accentDeep,
      disabledColor: Colors.black26,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 40, height: 42),
      style: IconButton.styleFrom(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          step(Icons.remove, -1),
          SizedBox(
            width: 30,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$count',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Color(0xff23382b),
                ),
              ),
            ),
          ),
          step(Icons.add, 1),
        ],
      ),
    );
  }

  Widget _row(NovelInventoryItem item) {
    final count = selection[item.id] ?? 0;
    final selected = count > 0;
    final main = selected && selection.keys.first == item.id;
    return Semantics(
      selected: selected,
      child: Material(
        color: selected ? const Color(0xffedf7ed) : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => change(item, selected ? 0 : 1),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 7, 0),
            child: SizedBox(
              height: 60,
              child: Row(
                children: [
                  Icon(
                    selected ? Icons.check_rounded : Icons.add_rounded,
                    color: selected
                        ? AppColors.accentDeep
                        : const Color(0xff9ba9a0),
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xff24312a),
                            fontWeight: FontWeight.w600,
                            fontSize: 16,
                          ),
                        ),
                        if (main || item.quantity > 1)
                          Text(
                            [
                              if (main) '主工具',
                              if (item.quantity > 1) '持有 ${item.quantity}',
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: main
                                  ? AppColors.accentDeep
                                  : const Color(0xff728078),
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (selected && item.quantity > 1) _quantity(item, count),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: Colors.white,
    surfaceTintColor: Colors.transparent,
    insetPadding: const EdgeInsets.all(14),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 412, maxWidth: 348),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: widget.items.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('暂无可用工具'),
                    )
                  : ListView.separated(
                      padding: EdgeInsets.zero,
                      shrinkWrap: true,
                      itemCount: widget.items.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 4),
                      itemBuilder: (_, i) => _row(widget.items[i]),
                    ),
            ),
            if (showLimit)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  '最多可选5个',
                  semanticsLabel: '最多可选5个',
                  style: TextStyle(fontSize: 13, color: Color(0xff9b531a)),
                ),
              ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: () => Navigator.pop(context, selection),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                backgroundColor: AppColors.accent,
                foregroundColor: const Color(0xff18291c),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                textStyle: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                ),
              ),
              child: const Text('确定'),
            ),
          ],
        ),
      ),
    ),
  );
}
