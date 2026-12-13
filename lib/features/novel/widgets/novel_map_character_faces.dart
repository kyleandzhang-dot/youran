part of '../novel_widgets.dart';

/// Small existing portrait crops; no extra generation or interaction mode.
class NovelMapCharacterFaces extends StatelessWidget {
  const NovelMapCharacterFaces({
    super.key,
    required this.people,
    this.size = 22,
    this.maxVisible = 4,
  });
  final List<JsonMap> people;
  final double size;
  final int maxVisible;
  @override
  Widget build(BuildContext context) {
    final unique = <String, JsonMap>{};
    for (final person in people) {
      final key = stringValue(person['id'], stringValue(person['name']));
      if (key.isNotEmpty) unique.putIfAbsent(key, () => person);
    }
    if (unique.isEmpty) return const SizedBox.shrink();
    final rows = unique.values.take(maxVisible).toList(),
        extra = unique.length - maxVisible;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const SizedBox(width: 5),
          Tooltip(
            message: [
              stringValue(rows[i]['name']),
              stringValue(rows[i]['location']),
            ].where((s) => s.isNotEmpty).join(' · '),
            child: Semantics(
              label:
                  '${stringValue(rows[i]['name'])}在${stringValue(rows[i]['location'])}',
              child: _TargetActorMiniAvatar(
                name: stringValue(rows[i]['name']),
                avatarUrl: stringValue(rows[i]['avatar_url']),
                portraitUrl: stringValue(rows[i]['portrait_url']),
                size: size,
              ),
            ),
          ),
        ],
        if (extra > 0)
          Padding(
            padding: const EdgeInsets.only(left: 5),
            child: Text(
              '+$extra',
              style: const TextStyle(
                fontSize: 10,
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );
  }
}
