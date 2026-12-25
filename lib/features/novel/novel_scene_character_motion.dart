import 'dart:math' as math;
import 'dart:async';
import 'dart:typed_data';
import 'dart:ui';

import 'portrait_matte.dart';

/// Original alternating-leg gait using only browser-compatible image draws.
void paintNovelSceneCharacter(
  Canvas canvas,
  Image image,
  Rect destination, {
  double phase = 0,
  double strength = 0,
}) {
  final source = Rect.fromLTWH(
    0,
    0,
    image.width.toDouble(),
    image.height.toDouble(),
  );
  final paint = Paint()..filterQuality = FilterQuality.none;
  if (strength <= .01) {
    canvas.drawImageRect(image, source, destination, paint);
    return;
  }
  final legTop = destination.top + destination.height * .70;
  final overlap = destination.height * .025;
  final center = destination.center.dx;
  final phase01 = (math.sin(phase) + 1) * .5;
  final stride = math.cos(phase);
  void leg(
    double left,
    double right,
    double lift,
    double shift,
    double backness,
  ) {
    final bounds = Rect.fromLTRB(
      left,
      legTop - overlap,
      right,
      destination.bottom,
    );
    canvas.saveLayer(bounds, Paint());
    canvas.clipRect(bounds);
    final centerX = (left + right) / 2;
    canvas.translate(centerX + shift, legTop - lift);
    canvas.scale(1 - backness * .05, 1 - backness * .05);
    canvas.translate(-centerX, -legTop);
    canvas.drawImageRect(image, source, destination, paint);
    if (backness > .01) {
      canvas.drawRect(
        destination,
        Paint()
          ..color = Color.fromRGBO(0, 0, 0, backness * .22)
          ..blendMode = BlendMode.srcATop,
      );
    }
    canvas.restore();
  }

  leg(
    destination.left,
    center,
    (1 - phase01) * 6 * strength,
    stride * 5 * strength,
    math.max(0, -stride),
  );
  leg(
    center,
    destination.right,
    phase01 * 6 * strength,
    -stride * 5 * strength,
    math.max(0, stride),
  );
  final upper = Rect.fromLTRB(
    destination.left - 2,
    destination.top - 2,
    destination.right + 2,
    legTop + overlap + 6,
  );
  final solidStop = ((legTop - overlap - upper.top) / upper.height).clamp(
    0.0,
    1.0,
  );
  canvas.saveLayer(upper, Paint());
  canvas.drawImageRect(image, source, destination, paint);
  canvas.drawRect(
    upper,
    Paint()
      ..shader = Gradient.linear(
        upper.topCenter,
        upper.bottomCenter,
        [
          const Color(0xFFFFFFFF),
          const Color(0xFFFFFFFF),
          const Color(0x00FFFFFF),
        ],
        [0, solidStop, 1],
      )
      ..blendMode = BlendMode.dstIn,
  );
  canvas.restore();
}

Size novelSceneGroundShadowSize(Size characterSize) => Size(
  math
      .max(characterSize.width * .90, characterSize.height * .48)
      .clamp(48.0, 150.0),
  (characterSize.height * .10).clamp(12.0, 28.0),
);

/// Broad soft ambient occlusion plus a small contact core, anchored to the floor.
void paintNovelSceneGroundShadow(
  Canvas canvas,
  Offset ground,
  Size characterSize, {
  double lift = 0,
}) {
  final footprint = novelSceneGroundShadowSize(characterSize);
  final width = footprint.width;
  final height = footprint.height;
  void ellipse(Offset offset, double w, double h, double alpha) {
    canvas.save();
    canvas.translate(ground.dx + offset.dx, ground.dy + offset.dy);
    canvas.scale(w / 2, h / 2);
    canvas.drawCircle(
      Offset.zero,
      1,
      Paint()
        ..shader = Gradient.radial(
          Offset.zero,
          1,
          [Color.fromRGBO(18, 22, 23, alpha), const Color(0x00121617)],
          [.2, 1],
        ),
    );
    canvas.restore();
  }

  final castWidth = (characterSize.height * .42).clamp(48.0, 130.0);
  final castHeight = (characterSize.height * .085).clamp(10.0, 25.0);
  ellipse(
    Offset(castWidth * .28, castHeight * .22),
    castWidth,
    castHeight,
    .26,
  );
  ellipse(
    const Offset(0, 1),
    width,
    height,
    .28 * (1 - lift.clamp(0.0, 1.0) * .08),
  );
  ellipse(const Offset(0, .6), width * .62, height * .32, .62);
}

final _novelCharacterFootAnchors = Expando<double>(
  'scene-character-foot-anchor',
);
double novelSceneCharacterFootAnchor(Image image) =>
    _novelCharacterFootAnchors[image] ?? .93;

final _sceneAmbientTints = Expando<Color>('scene-ground-bounce');
Color novelSceneAmbientTint(Image? image) => image == null
    ? const Color(0xFFF7F3EB) : _sceneAmbientTints[image] ?? const Color(0xFFF7F3EB);

Future<void> cacheNovelSceneAmbient(Image image) async {
  if (_sceneAmbientTints[image] != null) return;
  final data = await image.toByteData(format: ImageByteFormat.rawRgba);
  if (data == null) return;
  var red=0, green=0, blue=0, count=0;
  // Sample the walkable foreground, excluding the sky and empty bottom corners.
  for (var row=0;row<5;row++) {
    for (var col=0;col<7;col++) {
      final x=(image.width*(.2+col*.1)).floor().clamp(0,image.width-1);
      final y=(image.height*(.58+row*.065)).floor().clamp(0,image.height-1);
      final offset=(y*image.width+x)*4;
      if (data.getUint8(offset+3)<240) continue;
      red+=data.getUint8(offset);green+=data.getUint8(offset+1);blue+=data.getUint8(offset+2);count++;
    }
  }
  if (count>0) {
    _sceneAmbientTints[image]=Color.lerp(const Color(0xFFFFFFFF),
      Color.fromARGB(255,red~/count,green~/count,blue~/count),.065)!;
  }
}

/// Clear trapped white backing before softening the new alpha boundaries.
Future<Image> softenNovelSceneMatte(Image source) async {
  final data = await source.toByteData(format: ImageByteFormat.rawRgba);
  if (data == null) return source;
  final original = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  final w = source.width, h = source.height;
  var changed = clearPortraitWhiteIslands(original, w, h);
  final output = Uint8List.fromList(original);
  for (var y = 1; y < h-1; y++) {
    for (var x = 1; x < w-1; x++) {
      final i = (y*w+x)*4, a = original[i+3];
      if (a < 16) continue;
      final neighbors = [(i-4), (i+4), (i-w*4), (i+w*4)];
      if (!neighbors.any((n) => original[n+3] < 16)) continue;
      if (a < 240) {
        final solid = neighbors.where((n) => original[n+3] >= 250).toList();
        if (solid.isNotEmpty) {
          final n = solid.first;
          final brightness = (original[i]+original[i+1]+original[i+2])*255/(3*a);
          final inner = (original[n]+original[n+1]+original[n+2])/3;
          if (brightness > inner+35) {
            for (var c=0;c<3;c++) {
              output[i+c] = ((original[i+c]*.3)+(original[n+c]*a/255*.7)).round().clamp(0,a);
            }
            changed = true;
          }
        }
      } else {
        // A single boundary pixel gets subpixel anti-aliasing, never an erosion pass.
        for (var c=0;c<4;c++) { output[i+c]=(original[i+c]*.96).round(); }
        changed = true;
      }
    }
  }
  if (!changed) return source;
  final result = Completer<Image>();
  decodeImageFromPixels(output,w,h,PixelFormat.rgba8888,result.complete);
  final image = await result.future;
  source.dispose();
  return image;
}

/// Convert once per scene sprite. The original portrait and its foot position
/// stay independent of the motion and of the camera's zoom level.
Future<Image> finePixelCharacter(Image source) async {
  final scale = math.min(1.0, 168 / math.max(source.width, source.height));
  final w = math.max(1, (source.width * scale).round());
  final h = math.max(1, (source.height * scale).round());
  final recorder = PictureRecorder();
  Canvas(recorder).drawImageRect(
    source,
    Rect.fromLTWH(0, 0, source.width.toDouble(), source.height.toDouble()),
    Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    Paint()..filterQuality = FilterQuality.medium,
  );
  final picture = recorder.endRecording();
  try {
    final small = await picture.toImage(w, h);
    final bytes = await small.toByteData(format: ImageByteFormat.rawStraightRgba);
    small.dispose();
    if (bytes == null) return source;
    final pixels = bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
    for (var i = 0; i < pixels.length; i += 4) {
      if (pixels[i + 3] < 128) {
        pixels.fillRange(i, i + 4, 0);
        continue;
      }
      pixels[i + 3] = 255;
      for (var c = i; c < i + 3; c++) {
        final tone = ((pixels[c] - 127.5) * 1.07 + 127.5).clamp(0, 255);
        pixels[c] = ((tone * 23 / 255).round() * 255 / 23).round();
      }
    }
    final result = Completer<Image>();
    decodeImageFromPixels(pixels, w, h, PixelFormat.rgba8888, result.complete);
    final sprite = await result.future;
    _novelCharacterFootAnchors[sprite] = novelSceneCharacterFootAnchor(source);
    source.dispose();
    return sprite;
  } finally {
    picture.dispose();
  }
}

/// Remove only empty outer padding; retain all pixels inside the character bounds.
Future<Image> trimNovelSceneCharacterPadding(Image source) async {
  final bytes = await source.toByteData(format: ImageByteFormat.rawRgba);
  if (bytes == null) return source;
  var left = source.width, top = source.height, right = -1, bottom = -1;
  var solidBottom = -1;
  for (var y = 0; y < source.height; y++) {
    for (var x = 0; x < source.width; x++) {
      final alpha = bytes.getUint8((y * source.width + x) * 4 + 3);
      if (alpha >= 128) solidBottom = math.max(solidBottom, y);
      if (alpha < 16) continue;
      left = math.min(left, x);
      right = math.max(right, x);
      top = math.min(top, y);
      bottom = math.max(bottom, y);
    }
  }
  if (right < left || bottom < top) return source;
  // A baked soft shadow must not be mistaken for the soles of the feet.
  final visibleBottom = (solidBottom >= 0 ? solidBottom : bottom) + 1;
  left = math.max(0, left - 2);
  top = math.max(0, top - 2);
  right = math.min(source.width, right + 3);
  bottom = math.min(source.height, bottom + 3);
  if (left == 0 &&
      top == 0 &&
      right == source.width &&
      bottom == source.height) {
    _novelCharacterFootAnchors[source] = visibleBottom / source.height;
    return source;
  }
  final recorder = PictureRecorder();
  Canvas(recorder).drawImageRect(
    source,
    Rect.fromLTRB(
      left.toDouble(),
      top.toDouble(),
      right.toDouble(),
      bottom.toDouble(),
    ),
    Rect.fromLTWH(0, 0, (right - left).toDouble(), (bottom - top).toDouble()),
    Paint(),
  );
  final picture = recorder.endRecording();
  try {
    final trimmed = await picture.toImage(right - left, bottom - top);
    _novelCharacterFootAnchors[trimmed] =
        (visibleBottom - top) / (bottom - top);
    source.dispose();
    return trimmed;
  } finally {
    picture.dispose();
  }
}
