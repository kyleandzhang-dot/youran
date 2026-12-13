import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_scene_walkability.dart';

void main() {
  test('New exploration policy caps the band and never adds unverified ground', () {
    final floor = <String, dynamic>{'walk_band_policy': 'foreground_10pct',
      'stage': {'walk_band_left': .3, 'walk_band_top': .8,
        'walk_band_right': .7, 'walk_band_bottom': .97}};
    final band = novelSceneWalkRect(floor);
    expect(band, const Rect.fromLTRB(.3, .9, .7, .97));
    expect(band.height, lessThanOrEqualTo(.10));
    expect(novelSceneWalkRect({'walk_band_policy': 'foreground_10pct'}),
      const Rect.fromLTRB(0, .9, 1, 1));
  });
  test('Uses each scene verified footing instead of fixed bottom quarter', () {
    expect(
      novelSceneWalkRect({
        'stage': {
          'walk_band_left': .15,
          'walk_band_top': .68,
          'walk_band_right': .85,
          'walk_band_bottom': .96,
        },
      }),
      const Rect.fromLTRB(.15, .68, .85, .96),
    );
  });
  test(
    'Legacy or invalid bands fall back without inverted or nonfinite geometry',
    () {
      const fallback = Rect.fromLTRB(0, .75, 1, 1);
      expect(novelSceneWalkRect({}), fallback);
      for (final right in [double.nan, .1, 2]) {
        expect(
          novelSceneWalkRect({
            'stage': {
              'walk_band_left': .2,
              'walk_band_top': .8,
              'walk_band_right': right,
              'walk_band_bottom': 1,
            },
          }),
          fallback,
        );
      }
    },
  );
}
