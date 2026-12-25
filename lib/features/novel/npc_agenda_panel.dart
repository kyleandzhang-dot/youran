import 'package:flutter/material.dart';
import 'novel_models.dart';

const _base = Color(0xff0e171d);
const _surface = Color(0xff19262f);
const _mint = Color(0xff9de4d0);
const _muted = Color(0xffadbec6);
const _amber = Color(0xffffc886);

/// Read-only view of the current game's published plan and observed activity.
class NpcAgendaPanel extends StatefulWidget {
  const NpcAgendaPanel({super.key, required this.load});
  final Future<JsonMap> Function() load;

  @override
  State<NpcAgendaPanel> createState() => _NpcAgendaPanelState();
}

class _NpcAgendaPanelState extends State<NpcAgendaPanel> {
  JsonMap? data;
  bool loading = false, failed = false, issuesOnly = false;
  String search = '';
  String? selected;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    if (loading) return;
    setState(() {
      loading = true;
      failed = false;
    });
    try {
      final next = await widget.load();
      if (next['actors'] is! List) throw const FormatException();
      if (mounted) setState(() => data = next);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  bool issue(JsonMap a) => (a['notes'] as List?)?.isNotEmpty ?? false;

  @override
  Widget build(BuildContext context) {
    final snapshot = data ?? {};
    final all = asJsonList(snapshot['actors']);
    final count = all.where(issue).length;
    final actors = all
        .where(
          (a) =>
              (!issuesOnly || issue(a)) &&
              '${a["name"]} ${a["place"]}'.toLowerCase().contains(search),
        )
        .toList();
    final mode = switch (snapshot['mode']) {
      'open' => '半开放',
      'free' => '自由探索',
      'linear' => '强剧情',
      _ => '模式未标注',
    };
    final day = snapshot['day'];
    final batches = snapshot['batches'];
    return Theme(
      data: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: _base,
        colorScheme: const ColorScheme.dark(primary: _mint, surface: _surface),
        appBarTheme: const AppBarTheme(
          backgroundColor: _base,
          surfaceTintColor: Colors.transparent,
        ),
      ),
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            'NPC 日程观察',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          actions: [
            IconButton(
              tooltip: '刷新存档',
              onPressed: loading ? null : refresh,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1080),
              child: LayoutBuilder(
                builder: (context, box) {
                  final wide = box.maxWidth >= 760;
                  final focus =
                      actors.where((a) => a['id'] == selected).firstOrNull ??
                      actors.firstOrNull;
                  final header = <Widget>[
                    if (loading) const LinearProgressIndicator(minHeight: 2),
                    if (failed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              data == null
                                  ? '无法读取当前存档，请确认管理员权限和开发者工具状态。'
                                  : '刷新失败，仍显示上次读取的记录。',
                              style: const TextStyle(color: _amber),
                            ),
                            TextButton(
                              onPressed: refresh,
                              child: const Text('重试'),
                            ),
                          ],
                        ),
                      ),
                    if (data != null && snapshot['mode'] == null)
                      const Text('此剧本未启用新版日程。请在新建剧本中查看。')
                    else if (data != null) ...[
                      Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (day != null)
                            Text(
                              '第 $day 天  ${snapshot["time"]}',
                              style: const TextStyle(
                                color: _mint,
                                fontSize: 19,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          Text(
                            '$mode · ${snapshot["status"]}',
                            style: const TextStyle(color: _muted),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '已排程 ${snapshot["planned"]} / ${all.length} 人${batches == null ? "" : "   ·   $batches 批"}',
                        style: const TextStyle(color: _muted),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              onChanged: (s) => setState(
                                () => search = s.toLowerCase().trim(),
                              ),
                              decoration: InputDecoration(
                                hintText: '角色或地点',
                                isDense: true,
                                filled: true,
                                fillColor: _surface,
                                prefixIcon: const Icon(Icons.search, size: 19),
                                border: OutlineInputBorder(
                                  borderSide: BorderSide.none,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          FilterChip(
                            label: Text('异常 $count'),
                            selected: issuesOnly,
                            showCheckmark: false,
                            onSelected: (v) => setState(() => issuesOnly = v),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      if (actors.isEmpty)
                        Text(
                          all.isEmpty
                              ? '暂无角色记录。进入探索并推进游戏时间后再刷新。'
                              : '没有符合条件的角色。',
                          style: const TextStyle(color: _muted),
                        ),
                    ],
                  ];
                  final list = ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                    itemCount: actors.length + 1,
                    itemBuilder: (context, i) {
                      if (i == 0) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: header,
                        );
                      }
                      final a = actors[i - 1];
                      final open = wide ? a == focus : a['id'] == selected;
                      final activity = stringValue(a['activity']);
                      return Card(
                        key: ValueKey(a['id']),
                        margin: const EdgeInsets.only(bottom: 10),
                        color: _surface,
                        elevation: 0,
                        clipBehavior: Clip.antiAlias,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(
                            color: open
                                ? _mint.withValues(alpha: .55)
                                : Colors.transparent,
                          ),
                        ),
                        child: Column(
                          children: [
                            ListTile(
                              onTap: () => setState(
                                () => selected = open && !wide ? null : a['id'],
                              ),
                              leading: Icon(
                                issue(a)
                                    ? Icons.error_outline
                                    : Icons.person_outline,
                                color: issue(a) ? _amber : _mint,
                              ),
                              title: Text(
                                stringValue(a['name']),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                [
                                  a['place'],
                                  if (activity.isNotEmpty) activity,
                                  if (a['planned'] != true) '未排程',
                                ].join(' · '),
                                style: const TextStyle(color: _muted),
                              ),
                              trailing: Icon(
                                wide
                                    ? Icons.chevron_right
                                    : open
                                    ? Icons.expand_less
                                    : Icons.expand_more,
                                size: 19,
                              ),
                            ),
                            if (!wide && open) _Details(a),
                          ],
                        ),
                      );
                    },
                  );
                  if (!wide) return list;
                  return Row(
                    children: [
                      SizedBox(width: 350, child: list),
                      const VerticalDivider(width: 1),
                      Expanded(
                        child: focus == null
                            ? const SizedBox.shrink()
                            : ListView(
                                key: ValueKey(focus['id']),
                                padding: const EdgeInsets.all(16),
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                    ),
                                    child: Text(
                                      focus['name'],
                                      style: const TextStyle(
                                        fontSize: 22,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  _Details(focus),
                                ],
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
    );
  }
}

class _Details extends StatelessWidget {
  const _Details(this.actor);
  final JsonMap actor;

  Widget section(String title) => Padding(
    padding: const EdgeInsets.only(top: 19, bottom: 10),
    child: Text(
      title,
      style: const TextStyle(
        color: _mint,
        fontWeight: FontWeight.w600,
        letterSpacing: 1,
      ),
    ),
  );

  Widget row(String time, String text, {String? meta, bool active = false}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 55,
              child: Text(
                time,
                style: TextStyle(color: active ? _mint : _muted, fontSize: 13),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    text,
                    style: TextStyle(
                      color: active ? _mint : Colors.white,
                      height: 1.45,
                    ),
                  ),
                  if (meta != null)
                    Text(
                      meta,
                      style: const TextStyle(
                        color: _muted,
                        fontSize: 12,
                        height: 1.6,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final slots = asJsonList(actor['timeline']);
    final logs = asJsonList(actor['logs']);
    final thoughts = asJsonList(actor['reflections']);
    final days = asJsonList(actor['days']);
    final decision = asJsonMap(actor['decision']);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final note in actor['notes'] ?? [])
            Text(note, style: const TextStyle(color: _amber, height: 1.6)),
          if (stringValue(actor['intent']).isNotEmpty) ...[
            section('当前目标'),
            Text(actor['intent']),
          ],
          if (stringValue(actor['concern']).isNotEmpty) ...[
            section('当前牵挂'),
            Text(actor['concern']),
          ],
          if (decision.isNotEmpty) ...[
            section('最近一次场景决策'),
            Text('${decision["action"]} · ${decision["model"]} · ${decision["ms"]} ms'),
          ],
          section('今日行程'),
          if (slots.isEmpty)
            const Text('暂无固定安排', style: TextStyle(color: _muted)),
          for (final s in slots)
            row(
              '${s["start"]}\n${s["end"]}',
              '${s["place"]} · ${s["activity"]}',
              active: s['status'] == '进行中',
              meta: [
                s['status'],
                if (intValue(s['delay']) > 0) '推迟 ${s["delay"]} 分钟',
                if ((s['peers'] as List).isNotEmpty)
                  '${s["met"] == true ? "已会面" : "约见"} ${s["peers"].join("、")}',
              ].join(' · '),
            ),
          section('今日实际记录'),
          if (logs.isEmpty) const Text('暂无记录', style: TextStyle(color: _muted)),
          for (final e in logs) row(e['time'], e['detail']),
          if (thoughts.isNotEmpty) section('最近反思'),
          for (final r in thoughts.reversed) row('第${r["day"]}天', r['text']),
          if (days.isNotEmpty) section('往日经历'),
          for (final d in days.reversed)
            row('第${d["day"]}天', d['facts'].join(' · ')),
        ],
      ),
    );
  }
}
