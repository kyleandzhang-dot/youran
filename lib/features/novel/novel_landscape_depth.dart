import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../../services/depth_service.dart';

// Release the grid with the decoded source. Never infer again on camera updates.
final _grids = Expando<Future<String>>('landscape depth');

Future<Map<String, dynamic>?> landscapeStreet(
  Map<String, dynamic>? street,
  ui.Image image,
  Uint8List png,
) async {
  if (street == null ||
      street['version'] != 2 ||
      street['painted_ground'] != true ||
      street['motion'] != null ||
      street['width'] != 1536 ||
      (street['segments'] as List?)?.isNotEmpty == true ||
      image.width != 1536 ||
      image.height != 768) {
    return street;
  }
  try {
    final future = _grids[image] ??= _sample(png);
    final grid = await future.timeout(const Duration(seconds: 8));
    return {
      ...street,
      'motion': {
        'kind': 'terrain-v1',
        'width': 1536,
        'height': street['walk_mask']?['version'] == 2 ? 768 : 724,
        'cols': 129,
        'rows': 65,
        'depth': grid,
      },
    };
  } catch (error) {
    debugPrint('[SceneMap] Optional landscape depth unavailable: $error');
    return street;
  }
}

Future<String> _sample(Uint8List png) async {
  final depth = await DepthService.instance.generate(png);
  return landscapeGrid(depth);
}

@visibleForTesting
String landscapeGrid(DepthResult depth) {
  final samples = Uint8List(129 * 65);
  for (var y = 0; y <= 64; y++) {
    final row = (y * (depth.height - 1) / 64).round() * depth.width;
    for (var x = 0; x <= 128; x++) {
      final index = row + (x * (depth.width - 1) / 128).round();
      samples[y * 129 + x] = (255 * depth.normalizedDepth[index].clamp(0, 1))
          .round();
    }
  }
  return base64Encode(samples);
}
