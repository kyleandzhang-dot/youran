import 'dart:ui' as ui;

/// Server story minutes drive lighting, including the online exploration clock.
/// The client never advances lighting from its own wall clock.
double novelSceneNightMix({required String periodKey, int? minuteOfDay}) {
  if (minuteOfDay != null && minuteOfDay >= 0 && minuteOfDay < 1440) {
    if (minuteOfDay < 270 || minuteOfDay >= 1200) return 1;
    if (minuteOfDay < 450) return (450 - minuteOfDay) / 180;
    if (minuteOfDay <= 1020) return 0;
    return (minuteOfDay - 1020) / 180;
  }
  return switch (periodKey.trim().toLowerCase()) {
    'night' || 'midnight' => 1,
    'evening' => .55,
    _ => 0,
  };
}

/// The night plate uses the same destination as day, never a separate camera.
void paintNovelSceneNight(ui.Canvas canvas, ui.Rect destination, {
  required double amount,
  ui.Image? nightImage,
}) {
  final mix = amount.clamp(0.0, 1.0).toDouble();
  if (mix == 0) return;
  if (nightImage == null) {
    // Missing/failed optional media keeps the valid daytime scene usable.
    canvas.drawRect(destination, ui.Paint()..color = ui.Color.fromRGBO(15, 27, 55, mix * .56));
    return;
  }
  canvas.drawImageRect(
    nightImage,
    ui.Rect.fromLTWH(0, 0, nightImage.width.toDouble(), nightImage.height.toDouble()),
    destination,
    ui.Paint()
      ..filterQuality = ui.FilterQuality.high
      ..color = ui.Color.fromRGBO(255, 255, 255, mix),
  );
}
