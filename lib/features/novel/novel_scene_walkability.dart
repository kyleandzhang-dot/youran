import 'dart:ui';
import 'dart:math' as math;

/// Keyboard movement has priority. A half throw gives full walking speed.
({Offset intent, bool running}) novelMovementInput(
  Offset keyboard, Offset stick, {required bool shift}
) {
  if (keyboard != Offset.zero) return (intent: keyboard, running: shift);
  final reach = stick.distance;
  if (reach <= .03) return (intent: Offset.zero, running: false);
  return (
    intent: stick / math.max(.5, reach),
    running: reach >= .85,
  );
}

List<Map<String,dynamic>> novelSceneDepthOrder(List<Map<String,dynamic>> entries) {
  final indexed=entries.indexed.toList();
  indexed.sort((a,b) {
    final depth=(a.$2['depth'] as num).compareTo(b.$2['depth'] as num);
    return depth!=0 ? depth : a.$1.compareTo(b.$1);
  });
  return indexed.map((e)=>e.$2).toList();
}

/// Pickup reach uses the same projected ground plane as the rendered feet.
double novelScenePickupDistance(Offset a, Offset b, Map<String,dynamic> floor,
    int gridWidth, int gridHeight) {
  final delta=a-b;
  if (floor['mode']=='side_scroll_backdrop' || floor['mode']=='indoor_overhead' || floor['mode']=='oblique_scene') {
    final stage=floor['stage'] is Map ? floor['stage'] as Map : const {};
    final width=((stage['design_width'] as num?)?.toDouble() ?? 1536).clamp(640.0,4096.0);
    final height=((stage['design_height'] as num?)?.toDouble() ?? 864).clamp(360.0,2160.0);
    final band=novelSceneWalkRect(floor);
    return Offset(delta.dx/gridWidth*width*band.width,delta.dy/gridHeight*height*band.height).distance;
  }
  return Offset((delta.dx-delta.dy)*17,(delta.dx+delta.dy)*8.5).distance;
}

double novelScenePickupReach(Map<String,dynamic> floor,int gridWidth) {
  var tileWidth=34.0;
  if (floor['mode']=='side_scroll_backdrop' || floor['mode']=='indoor_overhead' || floor['mode']=='oblique_scene') {
    final stage=floor['stage'] is Map ? floor['stage'] as Map : const {};
    final width=((stage['design_width'] as num?)?.toDouble() ?? 1536).clamp(640.0,4096.0);
    tileWidth=width*novelSceneWalkRect(floor).width/gridWidth;
  }
  return math.max(32,tileWidth*1.15);
}

/// Normalized source-image coordinates; legacy plates retain their old band.
Rect novelSceneWalkRect(Map<String, dynamic> floor) {
  final bottomTenth = floor['walk_band_policy'] == 'foreground_10pct';
  final fallback = Rect.fromLTRB(0, bottomTenth ? .90 : .75, 1, 1);
  final stage = floor['stage'];
  if (stage is! Map) return fallback;
  const keys = [
    'walk_band_left',
    'walk_band_top',
    'walk_band_right',
    'walk_band_bottom',
  ];
  final values = <double>[];
  for (final key in keys) {
    final value = stage[key];
    if (value is! num || !value.isFinite || value < 0 || value > 1)
      return fallback;
    values.add(value.toDouble());
  }
  if (values[2] - values[0] < .08 || values[3] - values[1] < .025)
    return fallback;
  if (bottomTenth) {
    final top = math.max(.90, values[1]);
    if (values[3] - top < .025) return Rect.zero;
    return Rect.fromLTRB(values[0], top, values[2], values[3]);
  }
  return Rect.fromLTRB(values[0], values[1], values[2], values[3]);
}
