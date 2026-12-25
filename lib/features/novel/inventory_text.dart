import 'package:flutter/widgets.dart';

// Strip whole emoji sequences only at the presentation boundary.
final _inventoryEmoji = RegExp(
  r'[\p{Extended_Pictographic}\p{Regional_Indicator}\p{Emoji_Modifier}\u20E3\uFE0F]',
  unicode: true,
);

String inventoryTextOnly(String value, {String fallback = ''}) {
  final clean = _inventoryEmoji.hasMatch(value)
      ? value.characters
            .where((cluster) => !_inventoryEmoji.hasMatch(cluster))
            .join()
            .trim()
      : value.trim();
  return clean.isEmpty ? fallback : clean;
}

String profileLabel(Object? raw) {
  final text = inventoryTextOnly(raw?.toString() ?? '');
  return text.split(RegExp(r'[（(【\[：:，,。；;\n]')).first.trim();
}

String profileLevel(Object? value) {
  final raw = (value ?? '').toString().trim().replaceFirst(
    RegExp(r'^(?:当前)?(?:等级|境界|修为)\s*[:：]\s*'),
    '',
  );
  final label = profileLabel(raw);
  if (const {
    '',
    'null',
    'none',
    '无',
    '无等级',
    '不适用',
  }.contains(label.toLowerCase())) {
    return '';
  }
  return int.tryParse(label) == null ? label : 'Lv.$label';
}
