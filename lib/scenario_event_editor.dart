part of 'scenario_edit_page.dart';

const _zones = {
  '主位': 'host',
  '左侧': 'left',
  '右侧': 'right',
  '客席': 'guest',
  '中央': 'center',
  '旁观': 'side',
};

extension _WorldEventEditor on _ScenarioEditPageState {
  bool get _eventMode =>
      const {'open', 'free'}.contains(_worldSetting['narrative_mode']);

  Map<String, String> get _areas {
    final areas = <String, String>{};
    for (final region
        in _worldSetting['scene_skeleton']?['major_regions'] ?? []) {
      for (final parent in region['parent_scenes'] ?? []) {
        for (final child in parent['child_scenes'] ?? []) {
          areas[child['scene_id']] = child['name'];
        }
      }
    }
    return areas;
  }

  Map<String, dynamic> _newEvent() {
    final places = _areas;
    return {
      ..._newPlotPoint(),
      'id': 'E${DateTime.now().microsecondsSinceEpoch}',
      'arc': '世界事件',
      'node_type': 'event',
      'is_ending': false,
      'scene_id': places.keys.firstOrNull ?? '',
      'scene': places.values.firstOrNull ?? '',
      'depends_on': [],
      'memory_refs': [],
      'quest_contract': <String, dynamic>{
        'event': <String, dynamic>{
          'source': 'encounter',
          'control': 'flexible',
          'start': 0,
          'end': 0,
        },
        'rhythm': <String, dynamic>{
          'trigger': 'enter',
          'target': places.values.firstOrNull ?? '',
        },
        'policy': 'any_observable_outcome',
        'outcomes': [],
      },
    };
  }

  String? _validateEvents() {
    for (final node in _plotPoints) {
      final q = node['quest_contract'];
      final event = q['event'];
      final rhythm = q['rhythm'];
      final title = node['display_title'] ?? node['scene'];
      final start = event['start'] ?? 0;
      final end = event['end'] ?? 0;
      if (start < 0 ||
          end < 0 ||
          (end != 0 &&
              (end <= start || (event['missed'] ?? '').trim().isEmpty))) {
        return '请检查「$title」的时间范围和错过后果';
      }
      if (!_areas.containsKey(node['scene_id']) ||
          (node['goal'] ?? '').trim().isEmpty ||
          (rhythm['target'] ?? '').trim().isEmpty ||
          (q['outcomes'] as List).isEmpty ||
          q['outcomes'].length > 3) {
        return '请为「$title」填写目标、触发地点与对象、1 至 3 条结果';
      }
      if (rhythm['stageDraft'] != null) {
        final staging = <String, String>{};
        for (final line in (rhythm['stageDraft'] as String).split('\n')) {
          if (line.trim().isEmpty) continue;
          final parts = line.split(RegExp('[=：:]'));
          if (parts.length != 2 ||
              parts.first.trim().isEmpty ||
              !_zones.containsKey(parts.last.trim())) {
            return '「$title」的站位请按“姓名=位置”填写';
          }
          staging[parts.first.trim()] = _zones[parts.last.trim()]!;
        }
        rhythm['staging'] = staging;
        rhythm.remove('stageDraft');
      }
    }
    _worldSetting['story_plan']?['recommended_node_count'] = _plotPoints.length;
    _worldSetting['story_plan']?['main_story_arc'] = _mainStoryController.text;
    return null;
  }

  Widget _eventCard(int i, Map<String, dynamic> node) {
    final q = node['quest_contract'];
    final event = q['event'];
    final rhythm = q['rhythm'];
    final places = _areas;
    final zones = {for (final z in _zones.entries) z.value: z.key};
    final staging = (rhythm['staging'] as Map? ?? {}).entries
        .map((e) => '${e.key}=${zones[e.value]}')
        .join('\n');
    void put(Map map, String field, dynamic value) {
      map[field] = value;
      _updatePlotPoint(i, 'quest_contract', q);
    }

    Widget field(
      String label,
      dynamic value,
      ValueChanged<String> change, [
      String hint = '',
    ]) => _inlineInitialField(
      label: label,
      value: '${value ?? ''}',
      hint: hint,
      onChanged: change,
    );
    Widget menu(
      String label,
      Map map,
      String key,
      Map<String, String> options,
    ) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: _dropdownField(
        label: label,
        value: map[key] ?? '',
        items: options.keys.toList(),
        labels: options.values.toList(),
        onChanged: (value) {
          if (key == 'trigger') {
            rhythm['target'] = value == 'enter' ? node['scene'] : '';
          }
          put(map, key, value);
        },
      ),
    );
    return Container(
      key: ValueKey(node['id']),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: _editorSurface,
        borderRadius: _editorRadiusLg,
        border: Border.all(color: _editorLine),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: 14),
          title: Text(
            (node['display_title'] ?? '').isEmpty
                ? '新事件'
                : node['display_title'],
            style: TextStyle(color: _editorText),
          ),
          subtitle: Text(
            node['scene'] ?? '',
            style: TextStyle(color: _editorMuted),
          ),
          initiallyExpanded: (node['goal'] ?? '').isEmpty,
          children: [
            field(
              '事件名',
              node['display_title'],
              (s) => put(node, 'display_title', s),
            ),
            menu('来源', event, 'source', {
              if (_worldSetting['narrative_mode'] != 'free') 'story': '主线',
              'npc': '人物委托',
              'encounter': '偶遇',
            }),
            menu('演出方式', event, 'control', const {
              'fixed': '遵循作者设定',
              'flexible': '保留核心，自由应对',
              'ai': 'AI 即兴演出',
            }),
            if (places.isNotEmpty)
              _dropdownField(
                label: '发生地点',
                value: node['scene_id'] ?? '',
                items: places.keys.toList(),
                labels: places.values.toList(),
                onChanged: (id) {
                  node['scene_id'] = id;
                  if (rhythm['trigger'] == 'enter') {
                    rhythm['target'] = places[id];
                  }
                  put(node, 'scene', places[id]);
                },
              ),
            menu('触发方式', rhythm, 'trigger', const {
              'enter': '到达现场',
              'meet': '当面交谈',
              'pickup': '拾取物品',
              'buy': '购买物品',
            }),
            if (rhythm['trigger'] != 'enter')
              KeyedSubtree(
                key: ValueKey(rhythm['trigger']),
                child: field(
                  '触发对象',
                  rhythm['target'],
                  (s) => put(rhythm, 'target', s.trim()),
                  '准确的人名或物品名',
                ),
              ),
            field(
              '现场情况',
              node['player_facing_problem'],
              (s) => _updatePlotPoint(i, 'player_facing_problem', s),
            ),
            field('可选目标', node['goal'], (s) => _updatePlotPoint(i, 'goal', s)),
            field(
              '达成任一结果即可 · 每行一条，最多三条',
              (q['outcomes'] as List).map((o) => o['text']).join('\n'),
              (s) {
                final lines = s
                    .split('\n')
                    .map((v) => v.trim())
                    .where((v) => v.isNotEmpty)
                    .toSet()
                    .toList();
                q['outcomes'] = [
                  for (final line in lines.indexed)
                    {'id': 'outcome_${line.$1 + 1}', 'text': line.$2},
                ];
                node['resolution_target'] = node['completion_condition'] =
                    '仅当以下任一具体结果已发生：${lines.join('；或')}';
                node['completion_variants'] = lines.take(2).toList();
                put(node, 'choice_design', lines);
              },
            ),
            field(
              '开放时间 · 开局后几分钟',
              event['start'] ?? 0,
              (s) => put(event, 'start', int.tryParse(s.trim()) ?? -1),
            ),
            field(
              '截止时间 · 开局后几分钟，0 表示不限时',
              event['end'] ?? 0,
              (s) => put(event, 'end', int.tryParse(s.trim()) ?? -1),
            ),
            field(
              '错过后的变化',
              event['missed'],
              (s) => put(event, 'missed', s),
              '无人介入时，世界会怎样变化？',
            ),
            field(
              '角色站位 · 主位、左侧、右侧、客席、中央、旁观',
              rhythm['stageDraft'] ?? staging,
              (s) => put(rhythm, 'stageDraft', s),
              '每行一人，例如 店主=左侧',
            ),
            TextButton.icon(
              onPressed: () => _removePlotPoint(i),
              icon: const Icon(Icons.delete_outline),
              label: const Text('删除事件'),
            ),
          ],
        ),
      ),
    );
  }
}
