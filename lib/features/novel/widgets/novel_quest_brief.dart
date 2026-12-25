import 'package:flutter/material.dart';
import '../novel_models.dart';

class NovelQuestBrief extends StatelessWidget {
  const NovelQuestBrief({
    super.key,
    required this.quest,
    required this.headline,
    this.extra = '',
  });

  final JsonMap quest;
  final String headline;
  final String extra;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chapter = intValue(quest['chapter']);
    final title = stringValue(quest['title']);
    final minutes = double.tryParse(stringValue(quest['remaining']));
    final place = stringValue(quest['scene']);
    final label = [
      if (chapter > 0)
        '主线 · 第 $chapter 章'
      else if (quest['source'] == 'story')
        '主线'
      else if (quest['source'] == 'npc')
        '委托'
      else if (quest['source'] == 'encounter')
        '偶遇',
      if (title.isNotEmpty && title != headline) title,
    ].join('  ');
    final location = [
      if (place.isNotEmpty) place,
      if (minutes != null) '剩余 ${minutes.ceil()} 游戏分钟',
    ].join('   ·   ');
    final contextText = stringValue(quest['known_problem']);
    final hint = stringValue(quest['hint']);
    final hints = {
      extra,
      if (hint.isEmpty) contextText,
      hint,
      for (final row in asJsonList(quest['parallel_leads']))
        stringValue(row['hint']),
    }..removeAll(['', headline]);
    final clues = asJsonList(quest['progress'])
        .map((row) => stringValue(row['text']))
        .where((text) => text.isNotEmpty)
        .toSet();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label.isNotEmpty)
          Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
        const SizedBox(height: 6),
        Text(
          headline,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        if (location.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(location, style: theme.textTheme.bodySmall),
          ),
        if (hint.isNotEmpty &&
            contextText.isNotEmpty &&
            contextText != headline)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(contextText),
          ),
        if (clues.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('已发现线索', style: theme.textTheme.titleSmall),
          for (final clue in clues) Text('·  $clue'),
        ],
        if (hints.isNotEmpty)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            expandedAlignment: Alignment.centerLeft,
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            title: const Text('查看提示'),
            children: [
              for (final text in hints)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(text),
                ),
            ],
          ),
      ],
    );
  }
}
