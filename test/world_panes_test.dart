import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/api/store_api.dart';
import 'package:youran_ai/app_shared.dart';
import 'package:youran_ai/game_drawer.dart';
import 'package:youran_ai/world_cover.dart';

class _Feed extends DiscoverFeedController {
  _Feed(this.count);
  final int count;
  @override
  bool get loading => false;
  @override
  Future<void> ensureLoaded() async {}
  @override
  List<StoreItem> get filteredItems => List.generate(
    count,
    (i) => StoreItem(
      id: '$i',
      title: '一部标题很长很长很长很长很长的小说',
      mode: 'novel',
      coverUrl: '',
      authorName: '长名字的作者',
      avatarUrl: '',
      likes: 15648,
    ),
  );
  @override
  String genderOf(StoreItem item) => '女';
}

void main() {
  for (final width in [300.0, 756.0, 1220.0]) {
    testWidgets(
      'World pane at $width preserves indices and handles missing covers',
      (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 850));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        int? entered, edited;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: WorldsRightPane(
                games: List.generate(
                  3,
                  (i) => GameData(
                    id: '$i',
                    title: '世界$i',
                    category: 'novel',
                    mode: 'novel',
                    imageUrl: '',
                  ),
                ),
                selectedGameIndex: 1,
                onGameSelected: (i) => entered = i,
                onEditWorld: (i) => edited = i,
                onCreateWorld: () {},
                onGoDiscover: () {},
              ),
            ),
          ),
        );
        expect(find.byType(WorldCover), findsNWidgets(3));
        await tester.tap(find.byTooltip('更多操作').first);
        expect(edited, 1);
        expect(entered, isNull);
        await tester.tap(find.text('世界0'));
        expect(entered, 0);
        await tester.tap(find.text('世界2'));
        expect(entered, 2);
        expect(tester.takeException(), isNull);
      },
    );
    testWidgets('Discover pane at $width with one or many results', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(Size(width, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final n in [1, 7]) {
        final feed = _Feed(n);
        addTearDown(feed.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DiscoverRightPane(controller: feed, isLoggedIn: false),
            ),
          ),
        );
        expect(find.byType(WorldCover), findsWidgets);
        expect(tester.takeException(), isNull);
      }
    });
  }
}
