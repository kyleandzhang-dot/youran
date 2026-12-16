import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_game_controller.dart';
import 'package:youran_ai/features/novel/novel_sheets.dart';

class _MapController extends ChangeNotifier implements NovelGameController {
  void refreshSnapshot() => notifyListeners();
  @override
  String get sessionId => 'atlas';
  @override
  bool get desktopMode => false;
  @override
  bool get isSceneMapLoading => false;
  @override
  Future<void> refreshSceneMap({
    bool force = false,
    bool notify = true,
  }) async {}
  @override
  NovelSceneMapData get sceneMap => const NovelSceneMapData(
    worldRegions: [
      NovelWorldMapRegion(
        node: NovelSceneMapNode(sceneId: 'north', name: '北岸'),
        current: true,
        places: [
          NovelWorldMapPlace(
            node: NovelSceneMapNode(
              sceneId: 'market',
              name: '商店街',
              imageUrl: 'assets/images/world_map/japanese_school_tile.webp',
              presentCharacters: [
                {'name': '小林', 'id': 'a'},
              ],
            ),
            current: true,
          ),
          NovelWorldMapPlace(
            node: NovelSceneMapNode(sceneId: 'dock', name: '旧码头'),
          ),
        ],
      ),
      NovelWorldMapRegion(
        node: NovelSceneMapNode(sceneId: 'south', name: '南岛'),
      ),
    ],
  );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets(
      '$size opens centered on the current place, supports overview and recenter',
      (tester) async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final controller = _MapController();
        await tester.pumpWidget(
          MaterialApp(home: NovelWorldMapTab(controller: controller)),
        );
        expect(find.text('商店街'), findsOneWidget);
        final viewer = tester.widget<InteractiveViewer>(
          find.byType(InteractiveViewer),
        );
        final camera = viewer.transformationController!;
        final opening = camera.value.clone();
        final label = tester.widget<Text>(find.text('商店街'));
        await tester.tap(find.byTooltip('放大'));
        await tester.pumpAndSettle();
        expect(
          camera.value.getMaxScaleOnAxis(),
          greaterThan(opening.getMaxScaleOnAxis()),
        );
        expect(tester.widget<Text>(find.text('商店街')), same(label));
        final manual = camera.value.clone();
        controller.refreshSnapshot();
        await tester.pumpAndSettle();
        expect(camera.value.storage, orderedEquals(manual.storage));
        await tester.tap(find.byTooltip('当前位置'));
        await tester.pumpAndSettle();
        expect(
          (tester.getCenter(find.text('商店街')).dx - size.width / 2).abs(),
          lessThan(1),
        );
        await tester.tap(find.byTooltip('全图'));
        await tester.pumpAndSettle();
        expect(find.text('北岸'), findsOneWidget);
        expect(find.text('商店街'), findsNothing);
        await tester.tap(find.text('北岸'));
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        expect(find.text('商店街'), findsOneWidget);
        expect(find.byType(Image), findsOneWidget);
        expect(tester.getRect(find.byType(Image)).width, closeTo(64, 0.1));
        expect(find.text('小'), findsOneWidget);
        await tester.tap(find.byTooltip('全图'));
        await tester.pumpAndSettle();
        expect(find.text('商店街'), findsNothing);
        await tester.tap(find.byTooltip('当前位置'));
        await tester.pumpAndSettle();
        expect(camera.value.storage, orderedEquals(opening.storage));
        await tester.pumpWidget(const SizedBox());
        controller.dispose();
      },
    );
  }
}
