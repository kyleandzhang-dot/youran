import 'dart:math' as math;
import 'dart:ui';

/// World-space focus shared by the camera and its tap/label projection.
class NovelDialogueCamera {
  Offset focus = Offset.zero;
  double mix = 0;
  double zoom = 1;

  void advance({
    required List<Offset> points,
    required bool story,
    required bool moving,
    required bool reduceMotion,
    required double dt,
  }) {
    if (reduceMotion) {
      mix = 0;
      zoom = 1;
      return;
    }
    final active = points.length >= 2 && (!moving || story);
    final ease = 1 - math.exp(-dt * (moving ? 9 : 5));
    if (active) {
      var box = Rect.fromPoints(points.first, points.first);
      for (final p in points.skip(1)) {
        box = box.expandToInclude(Rect.fromPoints(p, p));
      }
      focus = mix == 0 ? box.center : Offset.lerp(focus, box.center, ease)!;
    }
    mix += ((active ? 1 : 0) - mix) * ease;
    zoom += ((active ? (story ? 1.24 : 1.13) : 1) - zoom) * ease;
    if (!active && mix < .001) {
      mix = 0;
      zoom = 1;
    }
  }

  static double fit(double zoom, Size span, Size viewport) {
    final width = viewport.width * .72 / math.max(1, span.width);
    final height = viewport.height * .38 / math.max(1, span.height);
    return math.min(zoom, math.min(width, height)).clamp(1.0, zoom).toDouble();
  }
}
