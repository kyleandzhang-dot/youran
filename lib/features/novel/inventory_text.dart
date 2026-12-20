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
