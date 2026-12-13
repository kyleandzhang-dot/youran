import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_movement_fade.dart';

void main() {
  testWidgets(
    'walking fades input out, blocks hidden taps, restores input and draft on stop',
    (tester) async {
      final snapshots = ValueNotifier<Map<String, dynamic>>({});
      final text = TextEditingController(text: '还没发的文字');
      await tester.pumpWidget(
        MaterialApp(
          home: NovelMovementFade(
            snapshots: snapshots,
            sceneId: 'scene',
            enabled: true,
            child: Material(child: TextField(controller: text)),
          ),
        ),
      );
      snapshots.value = {
        'scene_id': 'scene',
        'player': {'moving': true},
      };
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        tester
            .widget<FadeTransition>(
              find
                  .descendant(
                    of: find.byType(NovelMovementFade),
                    matching: find.byType(FadeTransition),
                  )
                  .first,
            )
            .opacity
            .value,
        0,
      );
      expect(
        tester
            .widget<IgnorePointer>(
              find
                  .descendant(
                    of: find.byType(NovelMovementFade),
                    matching: find.byType(IgnorePointer),
                  )
                  .first,
            )
            .ignoring,
        isTrue,
      );
      expect(text.text, '还没发的文字');
      snapshots.value = {
        'scene_id': 'scene',
        'player': {'moving': false},
      };
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        tester
            .widget<FadeTransition>(
              find
                  .descendant(
                    of: find.byType(NovelMovementFade),
                    matching: find.byType(FadeTransition),
                  )
                  .first,
            )
            .opacity
            .value,
        1,
      );
      await tester.pumpWidget(const SizedBox());
      text.dispose();
      snapshots.dispose();
    },
  );
  testWidgets('story input ignores stale movement from another scene', (
    tester,
  ) async {
    final snapshots = ValueNotifier<Map<String, dynamic>>({
      'scene_id': 'old',
      'player': {'moving': true},
    });
    await tester.pumpWidget(
      MaterialApp(
        home: NovelMovementFade(
          snapshots: snapshots,
          sceneId: 'new',
          enabled: true,
          child: const Text('输入'),
        ),
      ),
    );
    expect(
      tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity,
      1,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: NovelMovementFade(
          snapshots: snapshots,
          sceneId: 'old',
          enabled: false,
          child: const Text('输入'),
        ),
      ),
    );
    expect(
      tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity,
      1,
    );
    await tester.pumpWidget(const SizedBox());
    snapshots.dispose();
  });
}
