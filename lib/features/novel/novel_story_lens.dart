import 'dart:ui' as ui;
import 'novel_settings_service.dart';
import 'package:flutter/material.dart';

/// Keep the action in focus and soften the distant scenery more than the foreground.
class NovelStoryLens extends StatelessWidget {
  const NovelStoryLens({super.key, required this.child});
  final Widget child;

  static final _blur = ui.ImageFilter.blur(
    sigmaX: 2.6,
    sigmaY: 2.6,
    tileMode: TileMode.clamp,
  );
  static const _light = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0x12FFE2AD), Color(0x00FFF1CE), Color(0x080E2538)],
    stops: [0, .6, 1],
  );

  static Shader _mask(Rect rect, [double focus = .52]) {
    final y = focus.clamp(.34, .68);
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: const [
        Color(0xDAFFFFFF),
        Colors.transparent,
        Colors.transparent,
        Color(0x85FFFFFF),
      ],
      stops: [0, y - .19, y + .19, 1],
    ).createShader(rect);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: NovelSettingsService.sceneEffects,
    builder: (context, enabled, _) => enabled ? _buildLens() : child,
  );

  Widget _buildLens() => RepaintBoundary(
    child: Stack(
      fit: StackFit.expand,
      children: [
        child,
        IgnorePointer(
          child: ExcludeSemantics(
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: _mask,
              child: ImageFiltered(imageFilter: _blur, child: child),
            ),
          ),
        ),
        const IgnorePointer(
          child: DecoratedBox(decoration: BoxDecoration(gradient: _light)),
        ),
      ],
    ),
  );

  /// Record only scenery. Replay the visible edges without recording actors or UI.
  static void paintScene(
    Canvas canvas,
    Size size,
    double focus,
    void Function(Canvas) draw,
  ) {
    if (!NovelSettingsService.sceneEffects.value) { draw(canvas); return; }
    final bounds = Offset.zero & size;
    final visible = canvas.getLocalClipBounds().intersect(bounds);
    if (visible.isEmpty) return;
    final recorder = ui.PictureRecorder();
    draw(Canvas(recorder, bounds));
    final scene = recorder.endRecording();
    canvas.drawPicture(scene);
    final y = focus.clamp(.34, .68);
    for (final edge in [
      Rect.fromLTRB(0, 0, size.width, size.height * (y - .19)),
      Rect.fromLTRB(0, size.height * (y + .19), size.width, size.height),
    ]) {
      final area = visible.intersect(edge);
      if (area.isEmpty) continue;
      canvas.save();
      canvas.clipRect(area);
      canvas.saveLayer(area, Paint());
      canvas.saveLayer(area.inflate(10), Paint()..imageFilter = _blur);
      canvas.drawPicture(scene);
      canvas.restore();
      canvas.drawRect(
        bounds,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = _mask(bounds, y),
      );
      canvas.restore();
      canvas.restore();
    }
    scene.dispose();
    canvas.drawRect(bounds, Paint()..shader = _light.createShader(bounds));
  }
}
