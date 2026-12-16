import 'package:flutter/material.dart';

class NpcLabDetails extends StatelessWidget {
  const NpcLabDetails({
    super.key,
    required this.actor,
    required this.people,
    required this.now,
    required this.onClose,
  });
  final Map actor;
  final List people;
  final int now;
  final VoidCallback onClose;
  static const mint = Color(0xff97edcc),
      soft = Color(0xffb6c9c7),
      gold = Color(0xfff2c88e);
  static const stats = {
    'hp': '生命',
    'satiety': '饱腹',
    'hydration': '水分',
    'stamina': '体力',
  };
  String stamp(int t) =>
      '${t ~/ 1440 == now ~/ 1440 ? "" : "第 ${t ~/ 1440 + 1} 天 "}${(t ~/ 60 % 24).toString().padLeft(2, "0")}:${(t % 60).toString().padLeft(2, "0")}';
  Widget heading(String title) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 5),
    child: Text(
      title,
      style: const TextStyle(
        color: mint,
        fontWeight: FontWeight.w600,
        fontSize: 13,
      ),
    ),
  );
  Widget line(String key, String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 76,
          child: Text(
            key,
            style: const TextStyle(color: soft, fontSize: 12, height: 1.5),
          ),
        ),
        Expanded(
          child: Text(text, style: const TextStyle(fontSize: 13, height: 1.45)),
        ),
      ],
    ),
  );
  String join(String field, String empty) {
    final list = actor[field] as List? ?? [];
    return list.isEmpty ? empty : list.join('、');
  }

  String choice(String v) {
    for (final p in people) {
      if (v == '出售${p["id"]}') return '出售给${p["name"]}';
      if (v == '招聘${p["id"]}') return '招聘${p["name"]}';
    }
    return v;
  }

  Widget overview() {
    final a = actor;
    final source = a['decision_source'];
    final job = a['job'];
    final b = a['business'] as Map? ?? {};
    final employees = b['employees'] as List? ?? [];
    final rights = [
      if (a['can_sell'] == true) '经营',
      if (a['can_hire'] == true) '招聘',
    ];
    return ListView(
      padding: const EdgeInsets.only(bottom: 20),
      children: [
        heading('身体状态'),
        line(
          '身份',
          '${a["gender"] ?? ""} · ${a["occupation"]} · ${a["dead"] == true
              ? "已死亡"
              : a["wanted"] == true
              ? "被通缉"
              : "正常"}',
        ),
        if (a['medicine'] != null) line('医疗用品', '${a["medicine"]} 份'),
        for (final stat in stats.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                SizedBox(
                  width: 50,
                  child: Text(
                    stat.value,
                    style: const TextStyle(color: soft, fontSize: 13),
                  ),
                ),
                Expanded(
                  child: LinearProgressIndicator(
                    value: ((a[stat.key] as num? ?? 0) / 100).clamp(0.0, 1.0),
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(6),
                    color: (a[stat.key] ?? 0) < 20 ? gold : mint,
                    backgroundColor: Colors.white10,
                  ),
                ),
                SizedBox(
                  width: 48,
                  child: Text(
                    a[stat.key] == null ? '—' : '${a[stat.key]}%',
                    textAlign: TextAlign.end,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        line(
          '体温',
          a['temperature'] == null ? '等待首次更新' : '${a["temperature"]} °C',
        ),
        line('需求', join('needs', '暂无紧急需求')),
        heading('行动与决策'),
        line('个人目标', join('goals', '暂无目标')),
        if (a['failed'] == true)
          line('决策进度', '决策失败，暂停再运行可重试')
        else if (a['thinking'] == true)
          line('决策进度', '独立思考中')
        else if (a['pending'] == true)
          line('决策进度', '已决定，等待执行'),
        if ((a['intent'] ?? '') != '') line('行动目的', a['intent']),
        if (a['destination'] != null) line('目的地', a['destination']['name']),
        if ((a['outcome'] ?? '') != '') line('行动结果', a['outcome']),
        if (a['destination'] == null && (a['wake_at'] ?? 0) > now)
          line('预计唤醒', stamp(a['wake_at'])),
        line('AI 决策', '${a["ai_count"] ?? 0} 次'),
        line('当前行动', a['action'] ?? '等待'),
        line(
          '上次决策',
          source == null
              ? '暂无决策记录'
              : '${source == "ai" ? "AI 决策" : "程序规则"} · ${stamp(a["decided_at"])}',
        ),
        line(
          '可选行动',
          (a['choices'] as List? ?? []).map((c) => choice(c)).join('、'),
        ),
        line('所在位置', '雨中荷塘  (${a["x"]}, ${a["z"]})'),
        line('附近角色', join('nearby', '附近无人')),
        line('职业权限', rights.isEmpty ? '无经营或招聘权限' : rights.join('、')),
        if (b['stock'] != null) ...[
          heading('干粮店 · 今日经营'),
          line('在售', '干粮 ${b["stock"]} 份 · 每份 ${b["price"]} 元'),
          line('生产', '面粉 ${b["flour"]} 份 · 已制 ${b["produced"]} 份'),
          line('销售', '售出 ${b["sold"]} 份 · 收入 ${b["revenue"]} 元'),
          line('支出', '进货 ${b["purchases"]} 元 · 发薪 ${b["wages"]} 元'),
          line('净收支', '${b["cash_flow"]} 元'),
          line('在岗员工', employees.isEmpty ? '暂无' : employees.join('、')),
          line('招聘名额', '${b["remaining"]} 人'),
        ],
        if (b['until'] != null)
          line(
            '当前班次',
            '至 ${stamp(b["until"])} · 已赚 ${b["earned"]} / ${b["pay"]} 元',
          ),
        if (b['harvest'] != null)
          line('原料供应', '可采 ${b["harvest"]} 份 · 在售 ${b["listed"]} 份'),
        if (job != null)
          line(
            '待招岗位',
            '${job["task"]} · ${job["minutes"]} 分钟 · ${job["pay"]} 元',
          ),
      ],
    );
  }

  Widget item(Map i) {
    final effects = i['effects'] as Map? ?? {};
    final type =
        const {
          'eat': '食物',
          'drink': '饮品',
          'material': '原料',
        }[i['consume_kind']] ??
        '普通物品';
    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .05),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  i['name'],
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Text('× ${i["quantity"]}', style: const TextStyle(color: gold)),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            [
              type,
              if (i['equipped'] == true) '已装备',
              for (final e in effects.entries)
                '${stats[e.key] ?? e.key} +${e.value}',
            ].join('   ·   '),
            style: const TextStyle(color: soft, fontSize: 12),
          ),
          if (i['description'] != null) Text(i['description']),
        ],
      ),
    );
  }

  Widget deal(Map d) {
    final work = d['kind'] == 'work';
    final label = work
        ? (d['outgoing'] ? '雇用' : '受雇')
        : (d['outgoing'] ? '出售' : '买入');
    final status =
        const {
          'pending': '待确认',
          'completed': '已完成',
          'working': '工作中',
          'declined': '已拒绝',
          'expired': '已过期',
          'failed': '失败',
        }[d['status']] ??
        '未知';
    return line(
      status,
      '$label · ${d["peer"]} · ${d["title"]} · ${d["price"]} 元${d["escrow"] == null ? "" : "\n工资已预扣，${stamp(d["due"])} 结算"}',
    );
  }

  Widget inventory() {
    final items = actor['bag'] as List;
    final deals = actor['deals'] as List? ?? [];
    return ListView(
      padding: const EdgeInsets.only(bottom: 20),
      children: [
        heading('随身物品 · ${items.length} 种'),
        if (items.isEmpty) const Text('背包为空', style: TextStyle(color: soft)),
        for (final i in items) item(i),
        heading('交易与雇佣'),
        if (deals.isEmpty) const Text('暂无记录', style: TextStyle(color: soft)),
        for (final d in deals.reversed) deal(d),
      ],
    );
  }

  Widget memory() {
    final events = actor['memory'] as List? ?? [],
        days = actor['days'] as List? ?? [];
    return ListView(
      padding: const EdgeInsets.only(bottom: 20),
      children: [
        heading('个人经历与听闻'),
        if (events.isEmpty)
          const Text('今天还没有新记录', style: TextStyle(color: soft)),
        for (final e in events.reversed) line(stamp(e['minute']), e['detail']),
        for (final d in days.reversed) ...[
          heading('第 ${d["day"]} 天'),
          Text((d['facts'] as List).join('\n')),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    child: Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${actor["name"]} · ${actor["occupation"]}',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ),
            Text(
              '${actor["wallet"]} ${actor["currency"] ?? "元"}',
              style: const TextStyle(color: gold, fontSize: 14),
            ),
            IconButton(
              tooltip: '返回世界记录',
              onPressed: onClose,
              icon: const Icon(Icons.close, size: 18),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
        const TabBar(
          labelColor: mint,
          unselectedLabelColor: soft,
          indicatorColor: mint,
          labelPadding: EdgeInsets.zero,
          tabs: [
            Tab(text: '状态', height: 32),
            Tab(text: '背包与账目', height: 32),
            Tab(text: '记忆', height: 32),
          ],
        ),
        Expanded(
          child: TabBarView(children: [overview(), inventory(), memory()]),
        ),
      ],
    ),
  );
}
