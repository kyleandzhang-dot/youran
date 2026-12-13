import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_models.dart';
import 'package:youran_ai/features/novel/novel_widgets.dart';

void main() {
  Widget hud(String status) => MaterialApp(home: Scaffold(body:
    Align(alignment: Alignment.topLeft, child: NovelSubtaskHud(tasks: <JsonMap>[
      {'id': 'fire', 'title': '准备篝火', 'status': status},
    ]))));

  testWidgets('Completion shows a right-hand green check then disappears', (tester) async {
    await tester.pumpWidget(hud('active'));
    expect(find.text('准备篝火'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
    await tester.pumpWidget(hud('completed'));
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    expect(find.text('+5'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 270));
    await tester.pumpAndSettle();
    expect(find.text('准备篝火'), findsNothing);
    // Repeated server snapshots cannot bring back the completed task.
    await tester.pumpWidget(hud('completed'));
    expect(find.text('准备篝火'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Reopening does not replay completed tasks or reward feedback', (tester) async {
    await tester.pumpWidget(hud('completed'));
    expect(find.text('准备篝火'), findsNothing);
    expect(find.text('+5'), findsNothing);
  });
}
