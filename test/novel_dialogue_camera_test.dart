import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_dialogue_camera.dart';
import 'package:youran_ai/features/novel/novel_scene_bubble_paging.dart';

void main() {
  test('two-shot eases in, fits both actors, and releases when walking', () {
    final shot = NovelDialogueCamera();
    void tick({
      bool story = false,
      bool moving = false,
      bool reduced = false,
    }) => shot.advance(
      points: const [Offset(2, 4), Offset(8, 6)],
      story: story,
      moving: moving,
      reduceMotion: reduced,
      dt: .04,
    );
    tick();
    expect(shot.focus, const Offset(5, 5));
    expect(shot.zoom, inExclusiveRange(1, 1.13));
    for (var i = 0; i < 50; i++) tick();
    expect(shot.zoom, closeTo(1.13, .001));
    expect(
      NovelDialogueCamera.fit(
        shot.zoom,
        const Size(390, 5),
        const Size(400, 800),
      ),
      1,
    );
    for (var i = 0; i < 50; i++) tick(moving: true);
    expect(shot.zoom, 1);
    for (var i = 0; i < 50; i++) tick(story: true);
    expect(shot.zoom, closeTo(1.24, .001));
    tick(reduced: true);
    expect(shot.zoom, 1);
    expect(shot.mix, 0);
  });

  test(
    'repeated speaker walking cues wait for the right line and late response',
    () {
      final cues = novelReplyCues({
        'at': 0,
        'received_at': 3500,
        'player_text': '你好',
        'replies': [
          {
            'id': 'a',
            'text': '等一下',
            'movement': {'x': .3},
            'move_timing': 'during',
          },
          {'id': 'b', 'text': '怎么了？', 'move_timing': 'during'},
          {
            'id': 'a',
            'text': '走吧。',
            'movement': {'x': .7},
          },
        ],
      });
      expect(cues.map((c) => c.release), [3500, 15500, 21500]);
      expect(cues.last.index, 2);
    },
  );
}
