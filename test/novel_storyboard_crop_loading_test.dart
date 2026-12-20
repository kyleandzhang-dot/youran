import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_image_provider.dart';
import 'package:youran_ai/features/novel/novel_widgets.dart';

Future<ImageInfo> _frame(int rows) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawColor(Colors.blue, BlendMode.src);
  final picture = recorder.endRecording();
  final image = await picture.toImage(6, rows * 2);
  picture.dispose();
  return ImageInfo(image: image);
}

void main() {
  for (final oldCount in [4, 8]) {
    final nextCount = oldCount == 4 ? 8 : 4;
    testWidgets(
      '$oldCount to $nextCount keeps old crop while next image decodes',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.linux;
        try {
          final oldUrl = 'https://example.test/crop-old-$oldCount.png';
          final newUrl = 'https://example.test/crop-new-$nextCount.png';
          final pending = Completer<ImageInfo>();
          final oldProvider = NovelImageProvider.network(oldUrl);
          final newProvider = NovelImageProvider.network(newUrl);
          final oldKey = await oldProvider.obtainKey(ImageConfiguration.empty);
          final newKey = await newProvider.obtainKey(ImageConfiguration.empty);
          final ready = await tester.runAsync(() => _frame(oldCount ~/ 2));
          PaintingBinding.instance.imageCache.putIfAbsent(
            oldKey,
            () => OneFrameImageStreamCompleter(Future.value(ready!)),
          );
          PaintingBinding.instance.imageCache.putIfAbsent(
            newKey,
            () => OneFrameImageStreamCompleter(pending.future),
          );
          Future<void> show(String url, int count, int panel) =>
              tester.pumpWidget(
                MaterialApp(
                  home: SizedBox(
                    width: 300,
                    height: 200,
                    child: NovelWorldBackground(
                      key: const ValueKey('background'),
                      url: url,
                      storyboardMode: true,
                      storyboardGridRows: count ~/ 2,
                      storyboardPanelIndex: panel,
                    ),
                  ),
                ),
              );
          List<OverflowBox> crops() =>
              tester.widgetList<OverflowBox>(find.byType(OverflowBox)).toList();
          await show(oldUrl, oldCount, oldCount - 1);
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          expect(crops(), isNotEmpty);
          expect(
            crops().every((crop) => crop.alignment == const Alignment(1, 1)),
            isTrue,
          );
          await show(newUrl, nextCount, 0);
          await tester.pump(const Duration(seconds: 1));
          expect(
            crops().every((crop) => crop.alignment == const Alignment(1, 1)),
            isTrue,
            reason: 'old decoded pixels must retain their old last-cell crop',
          );
          expect(
            tester
                .widgetList<Image>(find.byType(Image))
                .any((image) => image.image == oldProvider),
            isTrue,
          );
          await show(newUrl, nextCount, 1);
          expect(
            crops().every((crop) => crop.alignment == const Alignment(1, 1)),
            isTrue,
          );
          await tester.runAsync(() async {
            pending.complete(await _frame(nextCount ~/ 2));
            await Future<void>.delayed(const Duration(milliseconds: 10));
          });
          await tester.pumpAndSettle();
          expect(
            crops().every((crop) => crop.alignment == const Alignment(1, -1)),
            isTrue,
            reason:
                'decoded replacement must atomically use the latest selected cell',
          );
          // The 1248×832 four-cell sheet has a four-pixel cross at its center.
          // Inspect the actual source region visible on both sides of the fade.
          for (final element in find.byType(OverflowBox).evaluate()) {
            final cell = element.renderObject! as RenderBox;
            final clip = element
                .findAncestorRenderObjectOfType<RenderClipRect>()!;
            final origin = cell.globalToLocal(Offset.zero, ancestor: clip);
            final end = cell.globalToLocal(
              clip.size.bottomRight(Offset.zero),
              ancestor: clip,
            );
            expect(origin.dx / cell.size.width, greaterThan(2 / 624));
            expect(origin.dy / cell.size.height, greaterThan(2 / 416));
            expect(end.dx / cell.size.width, lessThan(1 - 2 / 624));
            expect(end.dy / cell.size.height, lessThan(1 - 2 / 416));
          }
          final beforeHeights = crops().map((crop) => crop.maxHeight!).toList();
          await show(newUrl, oldCount, 1);
          await tester.pumpAndSettle();
          final corrected = crops();
          expect(corrected.length, beforeHeights.length);
          for (var i = 0; i < corrected.length; i++) {
            expect(
              corrected[i].maxHeight,
              closeTo(beforeHeights[i] * oldCount / nextCount, .01),
            );
          }
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          PaintingBinding.instance.imageCache.clear();
          PaintingBinding.instance.imageCache.clearLiveImages();
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  }
}
