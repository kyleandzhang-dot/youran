import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_widgets.dart';

void main() {
  testWidgets('Task title remains readable and opens its completion details', (tester) async {
    var opened = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: NovelGoalHud(
      text: '解决今晚的入住问题', onTap: () => opened++,
    ))));
    await tester.tap(find.byType(NovelGoalHud));
    expect(opened, 1);
    expect(find.textContaining('解决今晚的入住问题'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
