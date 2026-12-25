import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_portrait_pose.dart';

void main() {
  const stand =
      'https://example.org/real/anime-nobg-id-poses-crouch_sleep_battle-stand.webp?v=3';
  test('scene rest art shares sit and crouch without substituting sleep', () {
    expect(novelScenePoseUrl(stand, 'sit', {}), novelPortraitPose(stand, 'crouch'));
    const assets = {'poses': {'sit': {'url': 'seated.webp'}}};
    expect(novelScenePoseUrl('old', 'crouch', assets), 'seated.webp');
    expect(novelScenePoseUrl('old', 'sleep', assets), '');
    expect(novelScenePoseUrl('old', 'sleep', {'sleep': 'bed.webp'}), 'bed.webp');
  });
  test('standing portrait and four-pose siblings', () {
    expect(novelPortraitPose(stand, 'stand'), stand);
    for (final pose in ['crouch', 'sleep', 'battle']) {
      expect(novelPortraitPose(stand, pose), stand.replaceFirst('stand', pose));
    }
    expect(
      novelRestPortrait(stand, 'sleep', 'stale'),
      stand.replaceFirst('stand', 'sleep'),
    );
  });
  test('legacy and unrelated portraits keep the previous sources', () {
    const partial = "https://example.org/real/a-poses-crouch-stand.webp";
    expect(novelPortraitPose(partial, "battle"), partial);
    expect(novelRestPortrait(partial, "sleep", ""), "");
    expect(
      novelPortraitPose(partial, "crouch"),
      partial.replaceFirst("stand", "crouch"),
    );
    const old = 'https://example.org/real/a.webp';
    expect(novelPortraitPose(old, 'battle'), old);
    expect(novelRestPortrait(old, 'sleep', 'sleep-old'), 'sleep-old');
    expect(novelRestPortrait(stand, 'sit', ''), '');
  });
}
