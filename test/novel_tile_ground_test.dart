import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:youran_ai/features/novel/novel_three_scene.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:youran_ai/features/novel/novel_tile_ground.dart';
import 'package:youran_ai/features/novel/novel_scene_walkability.dart';

import 'package:youran_ai/features/novel/novel_scene_proximity.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('full-frame contact maps keep the original vertical coordinate range', () {
    final controls = TileControls()..depth = .25;
    final floor = {'mode':'side_scroll_backdrop'};
    expect(novelSceneWalkRect(controls.floor(floor, fullFrame:true)),
        const Rect.fromLTRB(0,0,1,1));
    expect(novelSceneWalkRect(controls.floor(floor)).top, .75);
  });
  test('Rolling street keeps feet level and taps aligned at a distance', () {
    final ground = ThreeGround({
      'width': 230.4, 'length': 102.4, 'heights': List.filled(65 * 33, 0),
    });
    ThreeProjection view(bool curved) => ThreeProjection(
      ground, const Offset(.5, .5), const Size(1280, 640), .56, .53,
      target: const [0, 9, -10], curved: curved,
    );
    final street = view(true), flat = view(false);
    const near = Offset(.52, .55), far = Offset(.78, .25);
    expect(street.project(near), flat.project(near));
    expect(street.project(far).dy, greaterThan(flat.project(far).dy));
    expect((street.inverse(street.project(far)) - far).distance, lessThan(.001));
  });
  test('Walk packet preserves model yaw and keeps the front lobe on the face across camera turns', () {
    final image=(ui.PictureRecorder());
    ui.Canvas(image);
    final frame=image.endRecording().toImageSync(1,1);
    addTearDown(frame.dispose);
    final ground=ThreeGround({'width':230.4,'length':230.4,'heights':List.filled(65*33,0)});
    const center=Offset(.5,.5);
    double? heading;
    final scene=ThreeScene(image:frame, params:'[]', editing:false, paused:false,
      onGround:(_){},onError:(_){},onWalk:(uv,warp,focus,yaw){
        expect(focus,[12.0,7.0,2.0]);
        heading=yaw;
      });
    for(final angle in [0.0, math.pi/4, math.pi/2, math.pi, -math.pi/2]) {
      scene.receiveWalk([.5,.5,2,12,7,2,angle]);
      final front=Offset(math.sin(heading!),math.cos(heading!));
      final scale=novelHearingScale(ground.width,ground.length,9.345);
      final points=novelHearingOutline(center,front,scale,[]);
      final index=(((math.pi/2-angle)*128/(2*math.pi)).round())%128;
      for(final yaw in [0.0,.7,math.pi/2,math.pi]) {
        final camera=ThreeProjection(ground,center,const Size(1440,800),1.2,.7,yaw:yaw);
        final foot=camera.project(center);
        final tip=camera.project(points[index])-foot;
        final rear=camera.project(points[(index+64)%128])-foot;
        final facing=camera.project(center+Offset(front.dx/ground.width,front.dy/ground.length))-foot;
        expect((tip-facing*9.345*11.9364).distance,lessThan(.001));
        expect(tip.distance/rear.distance,closeTo(1.45/.45,.001));
      }
    }
    scene.receiveWalk([.5,.5,2,12,7,2]);
    expect(heading,isNull);
  });

  test('overview fits map corners and rooftops in landscape and portrait', () {
    final ground = ThreeGround({
      'width': 230.4,
      'length': 102.4,
      'heights': List.filled(65 * 33, 0),
    });
    for (final aspect in [.46, 1.0, 1.84]) {
      for (final yaw in [0.0, .38, 1.57, 2.7]) {
        for (final pitch in [.25, .65, 1.43]) {
          final span = 48 / ground.overviewZoom(aspect, yaw, pitch);
          final proj = ThreeProjection(
            ground,
            Offset.zero,
            Size(aspect * 800, 800),
            48 / span,
            pitch,
            yaw: yaw,
            target: [0, 18, 0],
          );
          for (final u in [-.05556, 1.05556])
            for (final v in [-.125, 1.125]) {
              final pt = proj.project(Offset(u, v));
              expect(pt.dx, inInclusiveRange(0, 800 * aspect));
              expect(pt.dy, inInclusiveRange(0, 800));
              expect(pt.dy - 36 * proj.unit * math.cos(pitch), greaterThan(0));
            }
        }
      }
    }
  });
  test('free orbit projects and picks across camera quadrants', () {
    final ground = ThreeGround({
      'width': 230.4,
      'length': 102.4,
      'heights': List.generate(65 * 33, (i) => 200 + i % 65),
    });
    for (final yaw in [.38, 1.570796, 3.14, 4.75, -.9]) {
      final view = ThreeProjection(
        ground,
        const Offset(.5, .5),
        const Size(1440, 800),
        1.2,
        .7,
        yaw: yaw,
        target: [0, 6.6, 0],
      );
      for (final uv in [const Offset(.55, .4), const Offset(.45, .65)]) {
        expect(
          (view.inverse(view.project(uv)) - uv).distance,
          lessThan(.00001),
        );
      }
    }
  });
  test(
    'saved previous defaults migrate once to the requested camera and movement settings',
    () async {
      SharedPreferences.setMockInitialValues({
        'exploration.tile.v1': [
          'arcade',
          '.41',
          '.15',
          '1.5',
          '.68',
          'auto',
          'hd',
        ],
        'exploration.defaults.version': 2,
      });
      final controls = TileControls();
      await controls.load();
      expect(controls.depth, .65);
      expect(controls.relief, .10);
      expect(controls.zoom, 1.0);
      expect(controls.speed, .68);
      expect(controls.freeOrbit, isTrue);
      controls.freeOrbit = false;
      controls.zoom = 1.2;
      await controls.save();
      final restored = TileControls();
      await restored.load();
      expect(restored.zoom, 1.2);
      expect(restored.freeOrbit, isFalse);
    },
  );
  test('Tile follow holds both edges through stops and reversals', () {
    final ground = ThreeGround({
      'width': 230.4,
      'length': 51.2,
      'heights': List.filled(65 * 33, 0),
    });
    for (final direction in [-1.0, 1.0]) {
      final follow = TileFollow();
      for (int i = 0; i <= 500; i++) {
        final uv = Offset(.5 + direction * i / 1000, .5);
        follow.advance(ground, uv, 76, seconds: 1 / 60);
        expect(follow.x.abs(), lessThanOrEqualTo(90.0001));
      }
      for (int i = 0; i < 120; i++) {
        final uv = Offset(.5 + direction * (.5 - i % 2 * .001), .5);
        follow.advance(ground, uv, 76, seconds: 1 / 60);
        expect(follow.x, closeTo(direction * 90, .0001));
        final view = ThreeProjection(
          ground,
          uv,
          const Size(1600, 800),
          48 / 38,
          .41,
          target: follow.target,
        );
        expect((view.inverse(view.project(uv)) - uv).distance, lessThan(1e-6));
      }
    }
  });
  test('camera stops at both edges and inverse still finds the player', () {
    final ground = ThreeGround({
      'width': 230.4,
      'length': 51.2,
      'heights': List.filled(65 * 33, 0),
    });
    for (final end in [0.0, 1.0]) {
      ThreeProjection camera(double u) =>
          ThreeProjection(ground, Offset(u, .5), const Size(1600, 900), 1, .42);
      final edge = camera(end);
      expect(edge.centerX, camera(end == 0 ? 0.01 : 0.99).centerX);
      final feet = edge.project(edge.player);
      expect(feet.dx, inInclusiveRange(0, 1600));
      expect(edge.inverse(feet).dx, closeTo(end, 1e-8));
    }
  });
  test(
    'Three camera keeps feet anchored and maps clicks back across slopes',
    () {
      final terrain = ThreeGround({
        'width': 230.4,
        'length': 51.2,
        'heights': List.generate(65 * 33, (i) => i % 65 + i ~/ 65 * 4),
      });
      for (final player in [const Offset(.25, .1), const Offset(.8, .83)]) {
        final projection = ThreeProjection(
          terrain,
          player,
          const Size(1536, 864),
          1.08,
          .42,
        );
        expect(projection.project(player), const Offset(768, 864 * .68));
        for (final point in [const Offset(.3, .27), const Offset(.85, .64)]) {
          expect(
            (projection.inverse(projection.project(point)) - point).distance,
            lessThan(1e-6),
          );
        }
      }
    },
  );
  test(
    'arcade expands the foreground without changing the stored scene',
    () async {
      SharedPreferences.setMockInitialValues({});
      final c = TileControls();
      final floor = {
        'mode': 'side_scroll_backdrop',
        'walk_band_policy': 'foreground_10pct',
      };
      expect(novelSceneWalkRect(c.floor(floor)).height, closeTo(.65, .001));
      c.arcade = false;
      await c.save();
      final restored = TileControls();
      await restored.load();
      expect(restored.floor(floor), same(floor));
      expect(novelSceneWalkRect(floor).height, closeTo(.1, .001));
    },
  );
  test(
    'indoor cutaways retain their verified walkable floor in arcade mode',
    () {
      final floor = <String, dynamic>{
        'mode': 'indoor_overhead',
        'projection': 'elevated_oblique_cutaway',
        'stage': {
          'walk_band_left': .12,
          'walk_band_top': .3,
          'walk_band_right': .88,
          'walk_band_bottom': .85,
        },
      };
      final rendered = TileControls().floor(floor);
      expect(rendered, same(floor));
      expect(
        novelSceneWalkRect(rendered),
        const Rect.fromLTRB(.12, .3, .88, .85),
      );
    },
  );
  test(
    'image-derived ground renders and has invertible contact points',
    () async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawColor(Colors.red, BlendMode.src);
      canvas.drawRect(
        const Rect.fromLTWH(0, 90, 200, 10),
        Paint()..color = Colors.blue,
      );
      canvas.drawRect(
        const Rect.fromLTWH(0, 90, 100, 10),
        Paint()..color = Colors.green,
      );
      final image = await recorder.endRecording().toImage(200, 100);
      final field = await TileGround.fromImage(image, .9);
      final surface = TileSurface(
        const Rect.fromLTWH(0, 58, 200, 42),
        .9,
        field,
        'auto',
        2,
      );
      expect(surface.project(.25, .5), lessThan(surface.project(.75, .5)));
      for (final x in [.0, .23, .495, .52, .8, 1.0]) {
        for (int j = 0; j <= 100; j++) {
          expect(
            surface.inverse(x, surface.project(x, j / 100)),
            closeTo(j / 100, 1e-6),
          );
        }
      }
      final out = ui.PictureRecorder();
      surface.paint(Canvas(out), image, 1);
      final rendered = await out.endRecording().toImage(200, 100);
      final data = await rendered.toByteData();
      expect(data!.getUint8((75 * 200 + 150) * 4 + 2), greaterThan(180));
      expect(data.getUint8((75 * 200 + 50) * 4 + 1), greaterThan(130));
      rendered.dispose();
      surface.dispose();
      image.dispose();
    },
  );
}
