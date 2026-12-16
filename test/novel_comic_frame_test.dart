import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_widgets.dart';

void main() {
  testWidgets('comic cells switch with feathered edges without layout overflow', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final data = await tester.runAsync(() => rootBundle.load('assets/images/novel/ranmai_opening_flux31.png'));
    for (var index = 0; index < 8; index++) {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: NovelWorldBackground(
        url: '', memoryBytes: data!.buffer.asUint8List(), memoryCacheKey: 'comic-test',
        storyboardMode: true, storyboardPanelIndex: index, storyboardGridRows: 4,
      ))));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
      expect(find.byType(ShaderMask), findsNWidgets(2));
      final expected = Alignment(
        index.isEven ? -1 : 1, -1 + 2 * (index ~/ 2) / 3,
      );
      expect(
        tester.widgetList<OverflowBox>(find.byType(OverflowBox))
            .every((box) => box.alignment == expected),
        isTrue,
      );
    }
    await tester.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride = null;
  });
  testWidgets('outgoing and incoming cells retain different immutable crops during crossfade', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final data = await tester.runAsync(() => rootBundle.load('assets/images/novel/ranmai_opening_flux31.png'));
    Widget frame(int cell) => MaterialApp(home: Scaffold(body: NovelWorldBackground(
      url:'', memoryBytes:data!.buffer.asUint8List(), memoryCacheKey:'comic-crossfade',
      storyboardMode:true, storyboardPanelIndex:cell,
    )));
    await tester.pumpWidget(frame(0));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds:100)));
    await tester.pump(const Duration(seconds:2));
    await tester.pumpWidget(frame(1));
    await tester.pump(const Duration(milliseconds:250));
    final crops = tester.widgetList<OverflowBox>(find.byType(OverflowBox)).map((w)=>w.alignment).toList();
    expect(crops.where((a)=>a==Alignment.topLeft).length,2);
    expect(crops.where((a)=>a==Alignment.topRight).length,2);
    await tester.pump(const Duration(seconds:1));
    expect(tester.widgetList<OverflowBox>(find.byType(OverflowBox)).every((w)=>w.alignment==Alignment.topRight),isTrue);
    expect(tester.takeException(),isNull);
    await tester.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride=null;
  });

  testWidgets('settled comic pixels stay stable instead of drifting and exposing edges', (tester) async {
    debugDefaultTargetPlatformOverride=TargetPlatform.linux;
    final data=await tester.runAsync(()=>rootBundle.load('assets/images/novel/ranmai_opening_flux31.png'));
    const capture=ValueKey('comic-pixels');
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: RepaintBoundary(key:capture,
      child:NovelWorldBackground(url:'',memoryBytes:data!.buffer.asUint8List(),memoryCacheKey:'stable-comic',
        storyboardMode:true,storyboardPanelIndex:0),
    ))));
    await tester.runAsync(()=>Future<void>.delayed(const Duration(milliseconds:100)));
    await tester.pump(const Duration(seconds:2));
    Future<List<int>> pixels() async {
      final boundary=tester.renderObject<RenderRepaintBoundary>(find.byKey(capture));
      final image=await boundary.toImage(pixelRatio:.2);
      final bytes=await image.toByteData(format:ui.ImageByteFormat.rawRgba);
      final result=bytes!.buffer.asUint8List().toList();
      image.dispose();
      return result;
    }
    final first=await tester.runAsync(pixels);
    await tester.pump(const Duration(seconds:5));
    final later=await tester.runAsync(pixels);
    expect(listEquals(first,later),isTrue);
    expect(tester.takeException(),isNull);
    await tester.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride=null;
  });

}
