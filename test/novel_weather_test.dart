import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_widgets.dart';

void main() {
  test('Weather names map to effects, prioritizing severe compound weather', () {
    final cases = {
      '晴转雷阵雨': NovelWeatherEffect.thunderstorm,
      'heavy-rain': NovelWeatherEffect.heavyRain,
      '小雨': NovelWeatherEffect.rain,
      'moderate rain': NovelWeatherEffect.rain,
      'snowstorm': NovelWeatherEffect.blizzard,
      '暴雪夹大风': NovelWeatherEffect.blizzard,
      '薄雾': NovelWeatherEffect.fog,
      'mist': NovelWeatherEffect.fog,
      '大风': NovelWeatherEffect.wind,
      'sandstorm': NovelWeatherEffect.sandstorm,
      '沙尘暴': NovelWeatherEffect.sandstorm,
      '阴转晴': NovelWeatherEffect.cloudy,
      '晴': NovelWeatherEffect.none,
    };
    for (final entry in cases.entries) {
      expect(novelWeatherEffectFromKey(entry.key), entry.value, reason: entry.key);
    }
  });

  testWidgets('All weather modes paint, toggle and respect reduced motion', (tester) async {
    for (final effect in NovelWeatherEffect.values) {
      await tester.pumpWidget(MaterialApp(home: MediaQuery(
        data: const MediaQueryData(size: Size(390, 844), disableAnimations: true),
        child: SizedBox.expand(child: NovelWeatherOverlay(effect: effect)),
      )));
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull, reason: effect.name);
      expect(tester.binding.transientCallbackCount, 0, reason: '${effect.name}: animation should stop');
    }
    await tester.pumpWidget(const MaterialApp(home: NovelWeatherOverlay(
      effect: NovelWeatherEffect.rain, pureParticles: true,
    )));
    await tester.pump(const Duration(milliseconds: 600));
    final paints = tester.widgetList<CustomPaint>(find.byType(CustomPaint));
    final dynamic weather = paints.firstWhere((w) => w.painter.runtimeType.toString() == '_NovelWeatherPainter').painter;
    expect(weather.pureParticles, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Weather contact sheet renders at mobile detail levels', (tester) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final key = GlobalKey();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: RepaintBoundary(
      key: key,
      child: GridView.count(crossAxisCount: 5, childAspectRatio: .48, children: [
        for (final effect in NovelWeatherEffect.values) Stack(fit: StackFit.expand, children: [
          Image.asset('assets/images/world_map/japanese_school_tile.webp', fit: BoxFit.cover),
          MediaQuery(data: const MediaQueryData(size: Size(200, 420)), child: NovelWeatherOverlay(effect: effect)),
          Align(alignment: Alignment.bottomCenter, child: ColoredBox(color: Colors.black54,
            child: Padding(padding: const EdgeInsets.all(8), child: Text(effect.label, style: const TextStyle(color: Colors.white))))),
        ]),
      ]),
    ))));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump(const Duration(milliseconds: 6050));
    expect(tester.takeException(), isNull);
    final path = Platform.environment['WEATHER_PREVIEW_PATH'];
    if (path != null) {
      await tester.runAsync(() async {
        final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await boundary.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(path).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
