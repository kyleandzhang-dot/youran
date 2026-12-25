import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_models.dart';
import 'package:youran_ai/features/novel/novel_sheets.dart';

void main() {
  testWidgets(
    'select ingredients, preserve tools and display the server receipt',
    (t) async {
      t.view.physicalSize = const Size(844, 390);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      const capture = bool.fromEnvironment('CRAFT_PREVIEW');
      if (capture)
        await t.runAsync(() async {
          final manifest =
              jsonDecode(await rootBundle.loadString('FontManifest.json'))
                  as List;
          for (final f in manifest) {
            final family = f['family'] as String;
            if (family == 'MaterialIcons' || family.contains('Lucide')) {
              await (FontLoader(
                family,
              )..addFont(rootBundle.load(f['fonts'][0]['asset']))).load();
            }
          }
          await (FontLoader('MiSans')..addFont(
                File(
                  'assets/fonts/MiSans-Regular.ttf',
                ).readAsBytes().then((b) => ByteData.sublistView(b)),
              ))
              .load();
        });
      final key = GlobalKey();
      final items = [
        for (final (name, kind, count) in [
          ('木棍', 'material', 3),
          ('藤条', 'material', 5),
          ('锋利的石片', 'material', 2),
          ('折叠刀', 'tool', 1),
          ('椰果', 'food', 2),
          ('空瓶', 'tool', 1),
        ])
          NovelInventoryItem(
            id: name,
            name: name,
            quantity: count,
            itemType: 'quest',
            raw: {'world_kind': kind},
          ),
      ];
      final requests = <Object>[];
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(fontFamily: 'MiSans'),
            home: Scaffold(
              backgroundColor: const Color(0xff0c1015),
              body: NovelCraftingDialog(
                items: items,
                submit: (goal, refs) async {
                  requests.add([goal, refs]);
                  return {
                    'dice': {'label': '成功', 'roll': 14, 'dc': 10},
                    'spent': 5,
                    'acquired': {'name': goal},
                    'category': '武器',
                    'used_materials': [
                      {'name': '藤条', 'quantity': 2},
                    ],
                  };
                },
              ),
            ),
          ),
        ),
      );
      await t.enterText(find.byType(TextField), '简易石矛');
      await t.tap(find.text('木棍'));
      await t.pumpAndSettle();
      expect(
        t.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      for (final name in ['藤条', '锋利的石片', '折叠刀']) {
        await t.tap(find.text(name));
        await t.pumpAndSettle();
      }
      await t.tap(find.byIcon(Icons.add).at(1));
      await t.enterText(find.byType(TextField), '简易石矛');
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      if (capture)
        await t.runAsync(() async {
          final im =
              await (key.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 1.5);
          final data = await im.toByteData(format: ui.ImageByteFormat.png);
          File(
            '/private/tmp/yoran-crafting.png',
          ).writeAsBytesSync(data!.buffer.asUint8List());
          im.dispose();
        });
      final button = find.text('开始合成');
      expect(t.getCenter(button).dy, greaterThan(310));
      await t.tap(button);
      await t.pumpAndSettle();
      expect(requests.single, [
        '简易石矛',
        [
          {'id': '木棍', 'quantity': 1},
          {'id': '藤条', 'quantity': 2},
          {'id': '锋利的石片', 'quantity': 1},
          {'id': '折叠刀', 'quantity': 1},
        ],
      ]);
      expect(find.textContaining('骰点 14'), findsOneWidget);
      expect(find.textContaining('藤条 −2'), findsOneWidget);
    },
  );
}
