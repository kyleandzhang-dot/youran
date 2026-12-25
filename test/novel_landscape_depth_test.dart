import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_landscape_depth.dart';
import 'package:youran_ai/services/depth_service.dart';

void main() {
  test('landscape grid covers the full depth image in row order', () {
    final data = base64Decode(
      landscapeGrid(
        DepthResult(
          width: 3,
          height: 2,
          sourceWidth: 1536,
          sourceHeight: 768,
          depthPng: Uint8List(0),
          normalizedDepth: Float32List.fromList([0, .5, 1, .25, .75, .9]),
        ),
      ),
    );
    expect(data.length, 129 * 65);
    expect([data.first, data[64], data[128], data.last], [0, 128, 255, 229]);
  });
}
