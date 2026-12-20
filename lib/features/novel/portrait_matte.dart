import 'dart:math' as math;
import 'dart:typed_data';

/// Remove flat white backing caught between limbs and strands of hair.
/// Match the portrait thresholds in the WebGL scene's clearWhiteIslands.
/// Input is premultiplied RGBA. Only opaque pixels are eligible.
bool clearPortraitWhiteIslands(Uint8List rgba, int width, int height) {
  final size = width * height;
  final mask = Uint8List(size);
  var candidates = 0, opaque = 0;
  for (var p = 0; p < size; p++) {
    final k = p * 4;
    if (rgba[k + 3] < 250) continue;
    opaque++;
    final lo = math.min(rgba[k], math.min(rgba[k + 1], rgba[k + 2]));
    if (lo < 235 ||
        math.max(rgba[k], math.max(rgba[k + 1], rgba[k + 2])) - lo > 10) {
      continue;
    }
    mask[p] = lo >= 249 ? 2 : 1;
    candidates++;
  }
  if (candidates == 0 || candidates == opaque) return false;
  final queue = Uint32List(candidates);
  var end = 0;
  void visit(int p) {
    if (mask[p] == 1 || mask[p] == 2) {
      queue[end++] = p;
      mask[p] += 2;
    }
  }

  var changed = false;
  for (var i = 0; i < size; i++) {
    if (mask[i] == 0 || mask[i] > 2) continue;
    end = 0;
    visit(i);
    var bright = 0, border = 0;
    for (var j = 0; j < end; j++) {
      final p = queue[j], x = p % width;
      if (mask[p] == 4) bright++;
      if (x == 0 || x == width - 1 || p < width || p >= size - width) border++;
      if (x > 0) visit(p - 1);
      if (x + 1 < width) visit(p + 1);
      if (p >= width) visit(p - width);
      if (p < size - width) visit(p + width);
    }
    if (end < 9 || bright < end * .72) continue;
    if (end > opaque * .08 && border < (width + height) * .5) continue;
    for (var j = 0; j < end; j++) {
      final k = queue[j] * 4;
      rgba[k] = rgba[k + 1] = rgba[k + 2] = rgba[k + 3] = 0;
    }
    changed = true;
  }
  return changed;
}
