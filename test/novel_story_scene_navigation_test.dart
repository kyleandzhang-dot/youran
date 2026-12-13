import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_widgets.dart';

void main() {
  testWidgets('Scene and illustrated story are separate visible navigation entries', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var selected = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: StatefulBuilder(
      builder: (context, setState) => NovelBottomArchiveBar(
        selectedIndex: selected,
        onSelected: (index) => setState(() => selected = index),
      ),
    ))));
    await tester.pump();
    expect(find.text('场景'), findsOneWidget);
    expect(find.text('剧情'), findsOneWidget);
    expect(find.text('经历'), findsNothing);
    expect(tester.getTopLeft(find.text('剧情')).dy, lessThan(tester.getTopLeft(find.text('场景')).dy));
    expect(tester.getTopLeft(find.text('场景')).dy, lessThan(tester.getTopLeft(find.text('人物')).dy));
    await tester.tap(find.text('剧情'));
    await tester.pumpAndSettle();
    expect(selected, 4);
    await tester.tap(find.text('场景'));
    await tester.pumpAndSettle();
    expect(selected, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('All six navigation entries fit a short landscape viewport', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: NovelBottomArchiveBar(
      selectedIndex: 4, onSelected: (_) {},
    ))));
    await tester.pumpAndSettle();
    for (final label in ['场景', '人物', '队伍', '背包', '剧情', '地图']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });
}
