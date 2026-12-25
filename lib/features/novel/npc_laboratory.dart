import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'npc_lab_tile.dart' if (dart.library.js_interop) 'npc_lab_tile_web.dart';
import 'novel_models.dart';
import 'novel_scene_bubble_paging.dart';
import 'npc_lab_details.dart';

class NpcLaboratory extends StatefulWidget {
  const NpcLaboratory({super.key, required this.request, this.initialModel = '2B', this.onLocalModel});
  final String initialModel;
  final ValueChanged<String>? onLocalModel;
  final Future<JsonMap> Function(JsonMap) request;
  @override
  State<NpcLaboratory> createState() => _LabState();
}

class _LabState extends State<NpcLaboratory> with WidgetsBindingObserver {
  static const mint = Color(0xff97edcc);
  static const faint = Color(0xffaac1be);
  JsonMap data = {};
  final tileKey = GlobalKey<NpcLabTileState>();
  bool vision = false;
  bool local = false, personal = false, verified = false;
  bool get selectedModel => local || personal;
  JsonMap get modelRequest {
    if (local) return {'local': true, 'local_model': localModel};
    if (personal) return {'personal': true};
    throw StateError('请选择模型');
  }

  String localModel = '0.8B';
  List<String> get models =>
      (data['local_models'] as List?)?.cast<String>() ?? const [];
  String get modelLabel =>
      local ? '本地 $localModel · ${verified ? '已响应' : '等待响应'}' : '个人模型计费中';
  Future<String?> capture(String id) async {
    if (local || !vision) return null;
    final image = await tileKey.currentState?.capture(id);
    if (image == null && mounted && vision) {
      setState(() => error = '未获取到周边画面，本轮使用文字感知。');
    }
    return image;
  }

  String selected = '1', error = '';
  bool busy = false, playing = false, follow = false;
  Timer? timer;
  int generation = 0;
  final Map<String, Timer> cooldowns = {};
  final Map<String, Timer> speaking = {};

  void clearDelays() {
    for (final timer in [...cooldowns.values, ...speaking.values]) {
      timer.cancel();
    }
    cooldowns.clear();
    speaking.clear();
  }

  void delayDecision(Map<String, Timer> delays, String id, Duration duration) {
    delays.remove(id)?.cancel();
    delays[id] = Timer(duration, () {
      delays.remove(id);
      if (mounted && playing && !busy) startDecisions();
    });
  }

  void scheduleAfterAction(
    String action,
    JsonMap result,
    Map<String, JsonMap>? decisions,
  ) {
    if (action == 'reset' || action == 'open') {
      clearDelays();
      return;
    }
    final notices = result['notices'] as List? ?? [];
    final seen = (data['notices'] as List? ?? []).length;
    for (final notice in notices.skip(seen)) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('世界通报 · ${notice["text"]}')));
    }
    final previous = {for (final p in data['people'] as List) p['id']: p};
    for (final p in result['people'] as List) {
      final String id = p['id'];
      final old = previous[id];
      if (p['dead'] == true) {
        pending.remove(id);
        failed.remove(id);
        continue;
      }
      final finished = old?['ready'] == false && p['ready'] == true;
      final decided =
          decisions?.containsKey(id) == true ||
          action == 'step' ||
          old?['decided_at'] != p['decided_at'];
      if (finished || decided) {
        final walking = playing ? (p['travel_ms'] as int? ?? 0) : 0;
        delayDecision(cooldowns, id, Duration(milliseconds: 5000 + walking));
      }
      final pages = novelSceneBubblePages(p['speech'] ?? '');
      if (pages.isNotEmpty) {
        delayDecision(
          speaking,
          id,
          Duration(
            milliseconds: pages.length * novelSceneBubblePageMilliseconds,
          ),
        );
      }
    }
  }

  final Set<String> thinking = {};
  final Map<String, String> failed = {};
  final Map<String, JsonMap> pending = {};
  bool inspecting = false;
  void inspect(String id) {
    if (!mounted || !(data['people'] as List).any((p) => p['id'] == id)) return;
    setState(() {
      selected = id;
      follow = true;
      inspecting = true;
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(run('open'));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && playing) toggle();
  }

  @override
  void dispose() {
    generation++;
    clearDelays();
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void toggle() {
    timer?.cancel();
    generation++;
    thinking.clear();
    pending.clear();
    setState(() => playing = !playing);
    if (playing) {
      failed.clear();
      error = "";
      startDecisions();
      timer = Timer.periodic(const Duration(seconds: 3), (_) => tick());
    }
  }

  void startDecisions() {
    if (!playing || busy || !mounted) return;
    for (final person in data['people'] as List) {
      final id = person['id'] as String;
      if (person['ready'] == true &&
          !cooldowns.containsKey(id) &&
          !speaking.containsKey(id) &&
          !failed.containsKey(id) &&
          !pending.containsKey(id) &&
          thinking.add(id)) {
        unawaited(think(id, generation));
      }
    }
    setState(() {});
  }

  Future<void> think(String id, int token) async {
    try {
      final image = await capture(id);
      if (!mounted || token != generation) return;
      final reply = await widget.request({
        if (image != null) 'vision': image,
        'action': 'think',
        ...modelRequest,
        'version': data['version'],
        'actor': id,
      });
      if (!mounted || token != generation) return;
      if (local && reply['used_model'] != localModel) {
        throw StateError('模型响应不匹配');
      }
      final choice = Map<String, dynamic>.from(reply['decision'] as Map);
      setState(() {
        thinking.remove(id);
        verified = true;
        pending[id] = choice;
      });
    } catch (_) {
      if (!mounted || token != generation) return;
      final name = (data['people'] as List).firstWhere(
        (p) => p['id'] == id,
      )['name'];
      setState(() {
        thinking.remove(id);
        failed[id] = name;
      });
      if ((data['people'] as List).every(
        (p) => p['dead'] == true || failed.containsKey(p['id']),
      )) {
        toggle();
        setState(
          () => error = local
              ? '本地 $localModel 决策失败，已暂停。请检查本地服务。'
              : '所有角色的决策均失败，已暂停。请检查个人模型配置。',
        );
      }
    }
  }

  Future<void> tick() async {
    if (!playing || busy || !mounted) return;
    if (pending.isEmpty && thinking.length == (data['people'] as List).length) {
      return;
    }
    final batch = Map<String, JsonMap>.of(pending);
    pending.clear();
    await run('advance', decisions: batch);
    if (mounted && playing) startDecisions();
  }

  Future<void> run(String action, {Map<String, JsonMap>? decisions}) async {
    if (busy || !mounted) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final image = action == 'ai' ? await capture(selected) : null;
      if (!mounted) return;
      final result = await widget.request({
        if (image != null) 'vision': image,
        'action': action,
        if (action == 'ai') ...modelRequest,
        if (decisions != null) 'decisions': decisions,
        'actor': selected,
        'version': data['version'] ?? '',
      });
      if (!mounted) return;
      if (result['people'] is! List || (result['people'] as List).isEmpty) {
        throw StateError('未取得角色');
      }
      if (action == 'reset' || action == 'open') failed.clear();
      scheduleAfterAction(action, result, decisions);
      if (action == 'open') {
        final options = result['local_models'] as List?;
        personal = widget.initialModel == 'cloud';
        local =
            !personal &&
            result['local_enabled'] == true &&
            options != null &&
            options.isNotEmpty;
        if (local) {
          localModel = options!.contains(widget.initialModel)
              ? widget.initialModel : options.first as String;
        }
        verified = false;
        vision = false;
      } else if (action == 'ai') {
        verified = local && result['used_model'] == localModel;
      }
      data = result;
      if (playing && (data['people'] as List).every((p) => p['dead'] == true)) {
        toggle();
      }
    } catch (e) {
      if (!mounted) return;
      if (playing) toggle();
      error = action == 'ai' && local
          ? '本地 $localModel 决策失败，请检查本地模型服务。'
          : action == 'ai' && vision
          ? '视觉决策失败，请检查个人视觉模型是否支持图片，或关闭周边视觉。'
          : action == 'ai'
          ? 'AI 决策失败，请检查个人模型配置后重新载入。'
          : '存档同步失败，请确认后端开发者工具已开启，或重新载入。';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> reset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('重置观察世界？'),
        content: const Text('将清空这四人的经历、物品变化和交易记录，原剧本不受影响。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('重置'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await run('reset');
  }

  String time(int n) =>
      '${(n ~/ 60 % 24).toString().padLeft(2, "0")}:${(n % 60).toString().padLeft(2, "0")}';
  void selectModel(String model) {
    if (playing) toggle();
    if (model != 'personal') widget.onLocalModel?.call(model);
    setState(() {
      personal = model == 'personal';
      local = !personal;
      if (local) localModel = model;
      verified = false;
      vision = false;
      failed.clear();
      error = '';
    });
  }

  Widget modelButton(String model) {
    final paid = model == 'personal';
    final active = paid ? personal : local && localModel == model;
    return TextButton(
      key: ValueKey('npc-model-$model'),
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        minimumSize: const Size(48, 40),
        backgroundColor: active ? mint.withValues(alpha: .18) : null,
        foregroundColor: active ? mint : faint,
      ),
      onPressed: active || (busy && !playing) ? null : () => selectModel(model),
      child: Text(
        paid ? '个人模型（计费）' : model,
        style: TextStyle(
          color: active ? mint : null,
          fontWeight: active ? FontWeight.bold : null,
        ),
      ),
    );
  }

  Widget controls() {
    final primary = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: mint,
            foregroundColor: const Color(0xff132b25),
          ),
          icon: Icon(playing ? Icons.pause : Icons.play_arrow, size: 18),
          label: Text(playing ? '暂停' : '自动运行'),
          onPressed: !playing && (busy || !selectedModel) ? null : toggle,
        ),

        if (models.isNotEmpty) ...[
          const SizedBox(width: 8),
          const Text('本地', style: TextStyle(color: faint, fontSize: 12)),
          for (final model in models) modelButton(model),
        ],
      ],
    );
    final secondary = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(
            onPressed: playing || busy ? null : () => run('step'),
            child: const Text('规则单步 +5 分'),
          ),
          TextButton(
            onPressed:
                !selectedModel ||
                    playing ||
                    busy ||
                    (data['people'] as List).any(
                      (p) => p['id'] == selected && p['dead'] == true,
                    )
                ? null
                : () => run('ai'),
            child: const Text('AI 单步'),
          ),
          modelButton('personal'),
          if (personal)
            FilterChip(
              label: const Text('周边视觉'),
              selected: vision,
              tooltip: '每次 AI 决策向个人视觉模型发送一张 320×320 场景图，可能增加费用',
              onSelected: busy || playing
                  ? null
                  : (v) => setState(() => vision = v),
            ),
          IconButton(
            tooltip: '重置观察世界',
            onPressed: playing || busy ? null : reset,
            icon: const Icon(Icons.restart_alt),
          ),
        ],
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 720) {
          return Row(
            children: [
              primary,
              const SizedBox(width: 8),
              Expanded(child: secondary),
            ],
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(fit: BoxFit.scaleDown, child: primary),
            secondary,
          ],
        );
      },
    );
  }

  Widget records(List rows) => ListView.builder(
    padding: const EdgeInsets.only(top: 6),
    itemCount: rows.length,
    itemBuilder: (c, i) {
      final r = rows[rows.length - 1 - i] as Map;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              time(r['minute'] as int),
              style: const TextStyle(color: faint, fontSize: 12),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${r['name']}  ',
                          style: TextStyle(
                            color: r['speech'] == true
                                ? mint
                                : const Color(0xffe6c69e),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        TextSpan(text: r['text'] as String),
                      ],
                    ),
                    style: const TextStyle(fontSize: 13, height: 1.45),
                  ),
                  if (r['speech'] == true)
                    Text(
                      '听众  ${(r['heard'] as List).isEmpty ? "无人" : (r['heard'] as List).join("、")}',
                      style: const TextStyle(fontSize: 11, color: faint),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
  Widget panel(List people, Map a) {
    final lootActions = <String, Map>{};
    for (final bag in (data['loot'] as List? ?? [])) {
      for (final action in (a['choices'] as List? ?? [])) {
        if (action == '拾取遗物${bag["id"]}' || action == '走向遗物${bag["id"]}') {
          lootActions[action] = bag;
        }
      }
    }
    final items = (a['bag'] as List)
        .map((i) => "${i['name']} × ${i['quantity']}")
        .join('、');
    return ColoredBox(
      color: const Color(0xff18292c),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final p in people)
                          SizedBox(
                            width: 60,
                            child: GestureDetector(
                              onTap: () => inspect(p['id']),
                              child: Container(
                                alignment: Alignment.center,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  color: selected == p['id']
                                      ? const Color(0xff294940)
                                      : null,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  p['dead'] == true
                                      ? '${p['name']}†'
                                      : p['name'],
                                  style: TextStyle(
                                    color: selected == p['id'] ? mint : faint,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => setState(() => follow = !follow),
                  tooltip: follow ? '查看全景' : '跟随所选角色',
                  icon: Icon(
                    follow ? Icons.zoom_out_map : Icons.center_focus_strong,
                    size: 18,
                  ),
                ),
              ],
            ),
            if (lootActions.isNotEmpty)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final e in lootActions.entries)
                      TextButton.icon(
                        icon: const Icon(Icons.work_outline, size: 16),
                        onPressed: playing || busy
                            ? null
                            : () => run(
                                'loot',
                                decisions: {
                                  selected: {'action': e.key},
                                },
                              ),
                        label: Text(
                          '${e.key.startsWith("拾取") ? "拾取" : "走向"}${e.value["owner"]}的遗物 · ${e.value["contents"]}  +5 分',
                        ),
                      ),
                  ],
                ),
              ),
            if (inspecting)
              Expanded(
                child: NpcLabDetails(
                  key: ValueKey(selected),
                  actor: {
                    ...a,
                    'thinking': thinking.contains(selected),
                    'failed': failed.containsKey(selected),
                    'pending': pending.containsKey(selected),
                  },
                  people: people,
                  now: data['now'],
                  onClose: () => setState(() => inspecting = false),
                ),
              )
            else ...[
              Flexible(
                flex: 4,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "${a['occupation']} · ${a['gender'] ?? ''}    HP ${a['hp'] ?? 100}    ${a['wallet']} 元    饱腹 ${a['satiety']}%",
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          height: 1.8,
                        ),
                      ),
                      Text(
                        '背包  ${items.isEmpty ? "空" : items}    ${a["can_hire"] == true ? "可招聘" : ""} ${a["can_sell"] == true ? "可经营" : ""}',
                        style: const TextStyle(color: faint, fontSize: 12),
                      ),
                      Text(
                        "目标  ${a['goals'][0]}\n当前  ${a['action']}",
                        style: const TextStyle(fontSize: 13, height: 1.55),
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(),
              const Text(
                '附近对话与世界记录',
                style: TextStyle(
                  color: mint,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              Expanded(flex: 6, child: records(data['log'] as List)),
            ],
          ],
        ),
      ),
    );
  }

  Widget world() {
    final people = data['people'] as List;
    final a = people.firstWhere((e) => e['id'] == selected) as Map;
    final payload = jsonEncode({
      'type': 'npc-lab',
      'focus': follow ? selected : '',
      'paused': !playing,
      'revision': data['revision'],
      'loot': data['loot'] ?? [],
      'people': [
        for (final p in people)
          {
            for (final k in [
              'name',
              'id',
              'x',
              'z',
              'path',
              'travel_ms',
              'dead',
              'corpse_ms',
              'target',
            ])
              k: p[k],
            if ((p['speech'] ?? '').isNotEmpty) ...{
              'pages': novelSceneBubblePages(p['speech']),
              'pageMs': novelSceneBubblePageMilliseconds,
            },
          },
      ],
    });
    return LayoutBuilder(
      builder: (c, b) {
        final wide = b.maxWidth >= 720 || b.maxWidth > b.maxHeight * 1.45;
        return Flex(
          direction: wide ? Axis.horizontal : Axis.vertical,
          children: [
            Expanded(
              flex: wide ? 7 : 4,
              child: ColoredBox(
                color: const Color(0xff162323),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    const Center(child: Text('正在载入雨中荷塘…')),
                    NpcLabTile(payload, key: tileKey, onInspect: inspect),
                  ],
                ),
              ),
            ),
            Expanded(flex: wide ? 4 : 6, child: panel(people, a)),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final n = data['now'] as int? ?? 480;
    return Theme(
      data: ThemeData.dark(
        useMaterial3: true,
      ).copyWith(colorScheme: const ColorScheme.dark(primary: mint)),
      child: Scaffold(
        backgroundColor: const Color(0xff101d20),
        appBar: AppBar(
          backgroundColor: const Color(0xff101d20),
          title: const Text('NPC 观察世界', style: TextStyle(fontSize: 17)),
          actions: [
            Text(
              '第 ${n ~/ 1440 + 1} 天  ${time(n)}  ',
              style: const TextStyle(color: mint, fontSize: 14),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              if (error.isNotEmpty)
                Row(
                  children: [
                    Expanded(child: Text(error)),
                    TextButton(
                      onPressed: () => run('open'),
                      child: const Text('重新载入'),
                    ),
                  ],
                ),
              Expanded(
                child: data.isEmpty
                    ? Center(
                        child: busy
                            ? const CircularProgressIndicator()
                            : const Text('等待连接'),
                      )
                    : world(),
              ),
              if (data.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 5,
                    horizontal: 8,
                  ),
                  child: Column(
                    children: [
                      controls(),
                      Text(
                        playing
                            ? failed.isNotEmpty
                                  ? '${failed.values.join('、')} 决策失败 · 其余角色继续 · 暂停再运行可重试'
                                  : '思考中 ${thinking.length} 人 · 待执行 ${pending.length} 人 · $modelLabel · 换模型会暂停'
                            : busy
                            ? '同步存档中…'
                            : local
                            ? '本地 Qwen3.5-$localModel · 同步至正式探索 · 文字感知'
                            : personal
                            ? '自动运行按角色调用个人模型，持续计费'
                            : '请选择模型，当前未发起调用',
                        style: const TextStyle(color: faint, fontSize: 11),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
