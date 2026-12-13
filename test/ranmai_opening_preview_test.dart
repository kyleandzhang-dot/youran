import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/ranmai_opening_preview.dart';

void main() {
  testWidgets('trailer has no player controls and tap switches the shot', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: RanmaiOpeningPreview()));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 250)),
    );
    await tester.pump();
    expect(find.byTooltip('暂停'), findsNothing);
    expect(find.byTooltip('播放'), findsNothing);
    expect(find.text('1 / 6'), findsNothing);
    expect(find.byType(ImageFiltered), findsOneWidget);
    expect(find.byType(ShaderMask), findsNWidgets(2));
    await tester.tap(find.byKey(const ValueKey('opening-trailer-surface')));
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.textContaining('掌下的红光'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const ValueKey('opening-trailer-surface')));
      await tester.pump(const Duration(milliseconds: 800));
    }
    expect(find.textContaining('陆家测气日'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
