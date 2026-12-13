import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:youran_ai/features/novel/item_models/item_model_preview.dart';
import 'package:youran_ai/features/novel/item_models/item_model_raster.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'static model detail uses a complete local image without rotation',
    (tester) async {
      final spec =
          jsonDecode(
                File(
                  'test/fixtures/item_models/bamboo.json',
                ).readAsStringSync(),
              )
              as Map<String, dynamic>;
      final source = ItemModelRaster.source(spec);
      await tester.runAsync(() => ItemModelRaster.png(source));
      await tester.pumpWidget(
        MaterialApp(
          home: SizedBox(
            width: 160,
            height: 160,
            child: ItemModelPreview(modelKey: '', asset: source),
          ),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      final image = tester.widget<Image>(find.byType(Image));
      expect(image.image, isA<MemoryImage>());
      expect(image.fit, BoxFit.contain);
      expect(find.byType(HtmlElementView), findsNothing);
    },
  );
  test(
    'all model primitives render locally with transparent margins and shared cache',
    () async {
      for (final shape in [
        'box',
        'cylinder',
        'hollow_cylinder',
        'sphere',
        'cone',
        'torus',
      ]) {
        final spec = <String, dynamic>{
          'version': 'item-mesh-v1',
          'parts': [
            {
              'shape': shape,
              'size': [.8, 2, .8],
              'position': [0, 0, 0],
              'rotation': [0, 0, 0],
              'color': '#879453',
              'broken': true,
            },
          ],
        };
        final source = ItemModelRaster.source(spec);
        final first = ItemModelRaster.png(source);
        expect(identical(first, ItemModelRaster.png(source)), isTrue);
        final codec = await ui.instantiateImageCodec(await first);
        final frame = await codec.getNextFrame();
        expect(frame.image.width, 320);
        final bytes = await frame.image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        expect(bytes!.getUint8(3), 0);
        var opaque = 0;
        for (var i = 3; i < bytes.lengthInBytes; i += 4) {
          if (bytes.getUint8(i) > 0) opaque++;
        }
        expect(opaque, greaterThan(1000));
        frame.image.dispose();
        codec.dispose();
      }
    },
  );
  test('untrusted shapes and out of bound sizes cannot render', () async {
    for (final part in [
      {
        'shape': 'script',
        'size': [1, 1, 1],
        'color': '#ffffff',
      },
      {
        'shape': 'box',
        'size': [99, 1, 1],
        'color': '#ffffff',
      },
    ]) {
      await expectLater(
        ItemModelRaster.png(
          ItemModelRaster.source({
            'version': 'item-mesh-v1',
            'parts': [part],
          }),
        ),
        throwsFormatException,
      );
    }
  });
  test(
    'saved LLM example renders offline without using its former uploaded image',
    () async {
      final file = File('test/fixtures/item_models/bamboo.json');
      final spec = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final png = await ItemModelRaster.png(ItemModelRaster.source(spec));
      // Optional local preview artifact for this development session only.
      if (Platform.environment['ITEM_MODEL_PREVIEW'] case final String path) {
        File(path).writeAsBytesSync(png);
      }
      expect(png.length, greaterThan(100));
    },
  );
}
