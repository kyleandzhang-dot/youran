import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_game_controller.dart';
import 'package:youran_ai/features/novel/novel_widgets.dart';

void main() {
  test('map node parses avatar identities with their precise room', () {
    final node = NovelSceneMapNode.fromDynamic({
      'scene_id': 'room',
      'present_characters': [
        {
          'id': '7',
          'name': '陆秉',
          'avatar_url': 'avatar.webp',
          'scene_id': 'room',
          'location': '侧房',
        },
      ],
    });
    expect(node.presentCharacters.single['location'], '侧房');
    expect(node.presentCharacters.single['avatar_url'], 'avatar.webp');
  });
  testWidgets('map faces retain identity, deduplicate and cap crowded groups', (
    tester,
  ) async {
    final rows = <Map<String, dynamic>>[
      for (var i = 0; i < 6; i++)
        {'id': '$i', 'name': '角色$i', 'location': i == 0 ? '侧房' : '演武堂'},
      {'id': '0', 'name': '角色0', 'location': '侧房'},
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(child: NovelMapCharacterFaces(people: rows)),
        ),
      ),
    );
    expect(find.byType(Tooltip), findsNWidgets(4));
    expect(find.text('+2'), findsOneWidget);
    expect(
      tester.widgetList<Tooltip>(find.byType(Tooltip)).first.message,
      '角色0 · 侧房',
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'source and destination avatar UI follows the latest presence snapshot',
    (tester) async {
      Future<void> paint(List<Map<String, dynamic>> people) =>
          tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Center(child: NovelMapCharacterFaces(people: people)),
              ),
            ),
          );
      await paint([
        {'id': '7', 'name': '陆秉', 'location': '演武堂'},
      ]);
      expect(find.byType(Tooltip), findsOneWidget);
      await paint([]);
      expect(find.byType(Tooltip), findsNothing);
      await paint([
        {'id': '7', 'name': '陆秉', 'location': '侧房'},
      ]);
      expect(tester.widget<Tooltip>(find.byType(Tooltip)).message, '陆秉 · 侧房');
    },
  );
}
