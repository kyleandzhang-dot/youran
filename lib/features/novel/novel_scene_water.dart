import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

/// Coordinates refer to the un-cropped source plate, never the viewport.
class NovelWaterRegion {
  NovelWaterRegion(this.regions, this.exclusions, this.strength);
  final List<List<ui.Offset>> regions;
  final List<List<ui.Offset>> exclusions;
  final double strength;

  static NovelWaterRegion? fromJson(Map<String, dynamic> json) {
    if (json['enabled'] != true) return null;
    List<List<ui.Offset>> parse(dynamic value) {
      if (value is! List) return [];
      return value
          .take(64)
          .map((polygon) {
            if (polygon is! List || polygon.length < 3 || polygon.length > 256)
              return <ui.Offset>[];
            final points = <ui.Offset>[];
            for (final p in polygon) {
              if (p is! List || p.length != 2 || p[0] is! num || p[1] is! num)
                return <ui.Offset>[];
              final x = (p[0] as num).toDouble();
              final y = (p[1] as num).toDouble();
              if (!x.isFinite ||
                  !y.isFinite ||
                  x < 0 ||
                  x > 1 ||
                  y < 0 ||
                  y > 1)
                return <ui.Offset>[];
              points.add(ui.Offset(x, y));
            }
            return points;
          })
          .where((p) => p.isNotEmpty)
          .toList();
    }

    final regions = parse(json['regions']);
    if (regions.isEmpty) return null;
    final rawStrength = json['strength'];
    final strength = rawStrength is num && rawStrength.isFinite
        ? rawStrength.toDouble().clamp(0.0, 2.0)
        : 1.0;
    return NovelWaterRegion(regions, parse(json['exclusions']), strength);
  }

  ui.Path path(ui.Size size) {
    ui.Path polygons(List<List<ui.Offset>> list) {
      final path = ui.Path();
      for (final polygon in list) {
        path.addPolygon(
          polygon
              .map((p) => ui.Offset(p.dx * size.width, p.dy * size.height))
              .toList(),
          true,
        );
      }
      return path;
    }

    return ui.Path.combine(
      ui.PathOperation.difference,
      polygons(regions),
      polygons(exclusions),
    );
  }
}

/// One mask and shader per visible scene; no work or network requests per frame.
class NovelSceneWater {
  NovelSceneWater._(this.shader, this.mask, this.surfMask, this.strength);
  final ui.FragmentShader shader;
  final ui.Image mask;
  final ui.Image surfMask;
  final double strength;
  static Future<ui.FragmentProgram>? _program;
  static Future<List<dynamic>>? _profiles;

  static Future<NovelSceneWater?> load(Map<String, dynamic> floor) async {
    if (floor['mode'] != 'side_scroll_backdrop' ||
        (floor['render_mode'] != 'full_scene_plate' &&
            floor['source_sheet_mode'] != 'full_scene_composite'))
      return null;
    try {
      final lighting = floor['lighting'];
      final day = lighting is Map ? lighting['day'] : null;
      final source = day is Map && day['url'] is String
          ? day['url']
          : floor['url'];
      Map<String, dynamic>? config;
      final explicit = floor['water_effect'];
      if (explicit is Map && explicit['source_url'] == source) {
        config = Map<String, dynamic>.from(explicit);
      } else {
        final profiles = await (_profiles ??= rootBundle
            .loadString('assets/effects/scene_water_profiles.json')
            .then(
              (s) =>
                  (jsonDecode(s) as Map<String, dynamic>)['profiles']
                      as List<dynamic>,
            ));
        for (final item in profiles) {
          if (item is Map && item['source_url'] == source)
            config = Map<String, dynamic>.from(item);
        }
      }
      if (config == null) return null;
      final region = NovelWaterRegion.fromJson(config);
      if (region == null || region.strength == 0) return null;
      final program = await (_program ??= ui.FragmentProgram.fromAsset(
        'shaders/scene_water.frag',
      ));
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      const size = ui.Size(768, 432);
      canvas.drawPath(
        region.path(size),
        ui.Paint()..color = const ui.Color(0xFFFFFFFF),
      );
      final picture = recorder.endRecording();
      try {
        final mask = await picture.toImage(768, 432);
        ui.Image? surf;
        try {
          surf = await _createSurfMask(config, region, size);
          return NovelSceneWater._(
            program.fragmentShader(),
            mask,
            surf,
            region.strength,
          );
        } catch (_) {
          mask.dispose();
          surf?.dispose();
          rethrow;
        }
      } finally {
        picture.dispose();
      }
    } catch (_) {
      // Optional motion never prevents a valid static scene from displaying.
      return null;
    }
  }

  static Future<ui.Image> _createSurfMask(
    Map<String, dynamic> config,
    NovelWaterRegion water,
    ui.Size size,
  ) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final raw = config['surf_regions'];
    if (raw is List) {
      for (final item in raw.take(16)) {
        if (item is! Map) continue;
        final region = NovelWaterRegion.fromJson({
          'enabled': true,
          'regions': [item['polygon']],
          'exclusions': config['exclusions'],
        });
        ui.Offset? point(dynamic p) {
          if (p is! List ||
              p.length != 2 ||
              p.any((v) => v is! num || !v.isFinite || v < 0 || v > 1))
            return null;
          return ui.Offset(
            (p[0] as num).toDouble() * size.width,
            (p[1] as num).toDouble() * size.height,
          );
        }

        final from = point(item['from']);
        final to = point(item['to']);
        if (region == null ||
            from == null ||
            to == null ||
            (from - to).distance < 1)
          continue;
        canvas.drawPath(
          region.path(size),
          ui.Paint()
            ..shader = ui.Gradient.linear(from, to, [
              const ui.Color(0xFF000000),
              const ui.Color(0xFFFF0000),
            ]),
        );
      }
    }
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(size.width.toInt(), size.height.toInt());
    } finally {
      picture.dispose();
    }
  }

  void paint(
    ui.Canvas canvas,
    ui.Rect rect, {
    required ui.Image day,
    ui.Image? night,
    required double nightMix,
    required double seconds,
  }) {
    shader
      ..setFloat(0, rect.width)
      ..setFloat(1, rect.height)
      ..setFloat(2, seconds)
      ..setFloat(3, strength)
      ..setFloat(4, nightMix)
      ..setFloat(5, night == null ? 0 : 1)
      ..setImageSampler(0, day)
      ..setImageSampler(1, night ?? day)
      ..setImageSampler(2, mask)
      ..setImageSampler(3, surfMask);
    canvas.save();
    canvas.translate(rect.left, rect.top);
    canvas.drawRect(ui.Offset.zero & rect.size, ui.Paint()..shader = shader);
    canvas.restore();
  }

  void dispose() {
    shader.dispose();
    mask.dispose();
    surfMask.dispose();
  }
}
