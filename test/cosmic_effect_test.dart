import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/vfx/procedural_skill_vfx.dart';
import '../tool/effect_samples.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('cosmic charge, hit, and release are distinct and replayable', () async {
    expect(await SkillDrawing.prepareTracks(), true);
    final d = SkillDrawing.parse(effectSamples.first)!;
    final output = Platform.environment['COSMIC_OUTPUT'];
    const size = Size(900, 480);
    Future<List<int>> frame(double t) async {
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      c.drawColor(const Color(0xff081228), BlendMode.src);
      d.paint(c, size, t, const Offset(145, 244), const Offset(505, 244));
      final pic = rec.endRecording();
      final img = await pic.toImage(900, 480);
      final png = (await img.toByteData(
        format: ui.ImageByteFormat.png,
      ))!.buffer.asUint8List();
      img.dispose();
      pic.dispose();
      return png;
    }

    final frames = <int>{};
    for (final (i, t) in [.405, d.impact, d.impact + .097, .815].indexed) {
      final pixels = await frame(t);
      frames.add(Object.hashAll(pixels));
      if (output != null) File('$output-$i.png').writeAsBytesSync(pixels);
    }
    expect(frames, hasLength(4));
    expect(Object.hashAll(await frame(.405)), frames.first);
  });
}
