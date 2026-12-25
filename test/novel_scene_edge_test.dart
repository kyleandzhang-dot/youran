import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_scene_motion.dart';

void main() {
  test('exit rings fade in near the destination and hide at a distance', () {
    expect(sceneExitOpacity(10), 0);
    expect(sceneExitOpacity(3.5), 0);
    expect(sceneExitOpacity(2.5), inExclusiveRange(0, 1));
    expect(sceneExitOpacity(sceneExitReach), 1);
    expect(sceneExitOpacity(0), 1);
  });
  const bounds = Rect.fromLTWH(0, 0, 32, 16);
  test('connected exits stay distinct and avoid isolated ground', () {
    bool canStand(Offset p) => p.dy >= 6 && p.dy <= 11 && (p.dx < 22 || p.dx > 25);
    final spots = sceneExitSpots(bounds: bounds, start: const Offset(12, 8),
      sides: {'left': ['a','b'], 'right': ['c'], 'top': ['d']}, canStand: canStand);
    expect(spots.values.toSet(), hasLength(4));
    expect(spots.values.every((p) => canStand(p) && p.dx < 22), isTrue);
    expect(spots['a']!.dy, lessThan(spots['b']!.dy));
    expect(spots['c']!.dx, greaterThan(17));
  });
  test('a narrow walking strip supports multiple exits on one side', () {
    const strip = Rect.fromLTWH(0, 5, 28, .4);
    final spots = sceneExitSpots(bounds: strip, start: const Offset(14, 5.2),
      sides: {'left': ['a','b','c'], 'right': ['d']}, canStand: strip.contains);
    expect(spots.values.toSet(), hasLength(4));
    expect(spots.values.every(strip.contains), isTrue);
  });
  test('only enabled exits appear and disappear outside the edge band', () {
    String? edge(double x) =>
        nearbySceneEdge(Offset(x, 10), bounds, {'left', 'right'});
    expect(edge(1), 'left');
    expect(edge(16), isNull);
    expect(edge(31), 'right');
    expect(nearbySceneEdge(const Offset(1, 10), bounds, {'right'}), isNull);
  });
  test('painted streets use the narrow walking strip', () {
    const strip = Rect.fromLTRB(0, 5, 32, 11);
    expect(nearbySceneEdge(const Offset(4, 5.2), strip, {'top'}), 'top');
    expect(nearbySceneEdge(const Offset(4, 10.8), strip, {'bottom'}), 'bottom');
  });
  test('the shore edge follows the walk mask, ignoring interior obstacles', () {
    final mask = BeachWalkMask.parse({
      'painted_ground': true,
      'width': 1536,
      'baseline': 526,
      'walk_mask': {
        'version': 2,
        'width': 1536,
        'height': 768,
        'spans': List.generate(
          768,
          (y) => y < 400 ? [] : [240, 700, 800, 1440],
        ),
      },
    })!;
    String? edge(double x) =>
        nearbySceneEdge(Offset(x, 10), bounds, {'left', 'right'}, mask: mask);
    expect(edge(5.1), 'left');
    expect(edge(14.5), isNull);
    expect(edge(15), isNull);
    expect(edge(29.9), 'right');
  });
  test(
    'depth tolerance is five percent per face, with no repeated expansion',
    () {
      final spans = List.generate(
        768,
        (y) => y >= 200 && y < 400 ? [0, 500, 600, 1536] : [0, 1536],
      );
      final mask = BeachWalkMask.parse({
        'painted_ground': true,
        'width': 1536,
        'baseline': 526,
        'walk_mask': {
          'version': 2,
          'width': 1536,
          'height': 768,
          'spans': spans,
        },
      })!;
      bool free(double x, double y) => mask.allows(Offset(x, y), 1536, 768);
      expect(free(504, 300), isTrue);
      expect(free(505, 300), isFalse);
      expect(free(595, 300), isTrue);
      expect(free(550, 209), isTrue);
      expect(free(550, 210), isFalse);
      expect(free(550, 389), isFalse);
      expect(free(550, 390), isTrue);
      expect(free(550, 300), isFalse);
      expect(free(-1, 300), isFalse);
      expect(mask.spans![300], [0, 505, 595, 1536]);
      expect(spans[300], [0, 500, 600, 1536]);
    },
  );
}
