import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_scene_scale.dart';
import 'package:youran_ai/features/novel/novel_scene_npc.dart';

import 'package:youran_ai/features/novel/novel_portrait_pose.dart';

void main() {
  test('Four-pose sheet preserves scale and foot anchor', () {
    Rect bounds(String pose, Size sprite) => novelScenePoseRect(
      ground: const Offset(120, 300), standingSize: const Size(147, 560),
      spriteSize: sprite, standingDrawWidth: 73.5, pose: pose);
    final crouch = bounds('crouch', const Size(213, 314));
    final sleep = bounds('sleep', const Size(597, 119));
    expect(crouch.size, const Size(106.5, 157));
    expect(sleep.width, closeTo(280, .001));
    expect(sleep.height, closeTo(280 * 119 / 597, .001));
    for (final rect in [crouch, sleep]) {
      expect(rect.bottomCenter, const Offset(120, 300));
    }
  });

  test('Wide battle poses get room without crossing the other lane', () {
    double frame(String url) => novelBattleFrameWidth(
      portrait: url, stageWidth: 1000, height: 400, lane: .32);
    expect(frame('hero.webp'), 320);
    expect(frame('hero-poses-battle_crouch_sleep-stand.webp'), 480);
  });
  test('Narrowing walkable ground never shrinks the character', () {
    Size size(double width) => novelSceneStandingSize(
      canvasSize: const Size(1536, 864),
      imageSize: const Size(512, 1024),
      groundWidth: width,
      sideScroll: true,
    );
    expect(size(1536), size(400));
    expect(size(400).height, 864 * .27);
  });
  test(
    'Different portrait aspect ratios share adult height without stretching',
    () {
      final a = novelSceneStandingSize(
        canvasSize: const Size(1536, 864),
        imageSize: const Size(512, 1024),
        groundWidth: 500,
        sideScroll: true,
      );
      final b = novelSceneStandingSize(
        canvasSize: const Size(1536, 864),
        imageSize: const Size(768, 1024),
        groundWidth: 500,
        sideScroll: true,
      );
      expect(a.height, b.height);
      expect(a.width / a.height, closeTo(.5, 1e-9));
      expect(b.width / b.height, closeTo(.75, 1e-9));
      final pose = novelScenePoseRect(
        ground: const Offset(100, 400),
        standingSize: const Size(512, 1024),
        spriteSize: const Size(400, 400),
        standingDrawWidth: a.width,
        pose: 'crouch',
      );
      expect(pose.height, closeTo(a.height * .55, .001));
      expect(pose.bottom, 400);
    },
  );
  test('Near and standard profiles share the image human-scale contract', () {
    expect(novelSceneCharacterHeightRatio({'camera_profile': 'standard'}), .27);
    expect(novelSceneCharacterHeightRatio({'camera_profile': 'near'}), .30);
    expect(novelSceneCharacterHeightRatio({'camera_profile': 'unknown'}), .27);
  });
  test(
    'Scene calibration is bounded; invalid configuration falls back safely',
    () {
      Size size(dynamic ratio) => novelSceneStandingSize(
        canvasSize: const Size(1536, 864),
        imageSize: const Size(512, 1024),
        groundWidth: 500,
        sideScroll: true,
        stage: {'character_height_ratio': ratio},
      );
      expect(size(double.nan).height, 864 * .27);
      expect(size(9).height, 864 * .34);
      expect(size(.28).height, 864 * .28);
    },
  );
}
