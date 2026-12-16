import 'dart:ui';

const novelSceneCameraHeightRatios = <String, double>{
  'standard': .27,
  'near': .30,
};

double novelSceneCharacterHeightRatio(Map<String, dynamic> stage) {
  final profile =
      novelSceneCameraHeightRatios['${stage['camera_profile']}'] ?? .27;
  final configured = stage['character_height_ratio'];
  return configured is num && configured.isFinite
      ? configured.toDouble().clamp(.14, .34)
      : profile;
}

/// Asset-specific framing keeps wide scenes from inheriting a close-up crop.
double novelSceneCameraZoom(Map<String, dynamic> stage) {
  final configured = stage['camera_zoom'];
  return configured is num && configured.isFinite
      ? configured.toDouble().clamp(1.0, 1.6)
      : 1.34;
}

/// Character size belongs to the scene camera, not the width of its walkable patch.
Size novelSceneStandingSize({
  required Size canvasSize,
  required Size imageSize,
  required double groundWidth,
  required bool sideScroll,
  Map<String, dynamic> stage = const {},
}) {
  if (imageSize.width <= 0 || imageSize.height <= 0) return Size.zero;
  if (sideScroll) {
    // Projected Tile portraits must follow zoom without the flat scene size clamp.
    final projected = stage['tile_portrait_height'];
    final ratio = projected is num && projected.isFinite && projected > 0
        ? projected.toDouble()
        : novelSceneCharacterHeightRatio(stage);
    final height = canvasSize.height * ratio;
    return Size(height * imageSize.width / imageSize.height, height);
  }
  final width = (groundWidth * .052 * 1.20).clamp(58.0, 106.0) * .81;
  return Size(width, width * imageSize.height / imageSize.width);
}
