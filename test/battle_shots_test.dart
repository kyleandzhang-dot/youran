import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/vfx/procedural_skill_vfx.dart';
import '../tool/vfx_examples.dart';

void main() {
  test('cinema is monotonic and preserves damage and turn boundaries', () {
    final c = BattleCinema.parse([1, .7, .8, .5, .4, -90], 1.6, 3.2)!;
    for (final t in [0.0, 1.6, 3.2]) {
      expect(c.sceneTime(t), t);
    }
    for (int i = 1; i <= 320; i++) {
      expect(c.sceneTime(i / 100), greaterThan(c.sceneTime((i - 1) / 100)));
    }
    expect(c.sceneTime(1.8), lessThan(1.8));
    expect(BattleCinema.parse([1, 2, 0, 0, 0, 0], 1.6, 3.2), isNull);
  });
  const shots = [
    [0, 'wide', 1, 0, 0, 0, 1, 0, 0, 'smooth'],
    [1, 'caster', 2, .3, .1, 15, 1, 0, 0, 'smooth'],
    [1.4, 'pair', 1.5, 1.16, .05, 12, .7, 0, 0, 'cut'],
    [1.8, 'target', 2, 1.2, 0, 6, 1, .1, .08, 'dash'],
    [3, 'wide', 1, 0, 0, 0, 1, 0, 0, 'smooth'],
  ];
  final scene = BattleShots.parse(shots, 3, 1.5)!;
  BattlePose at(
    double t, {
    bool reverse = false,
    bool hit = true,
    bool self = false,
  }) => scene.sample(
    t,
    size: const Size(800, 420),
    caster: Offset(reverse ? 600 : 200, 260),
    target: Offset(reverse ? 200 : 600, 260),
    landed: hit,
    self: self,
    casterHeight: 212,
    targetHeight: 216,
  );
  test('close-up, cut, enemy mirror and deterministic return', () {
    expect(at(1).zoom, 2);
    expect(at(1.39).move.dx, 120);
    expect(at(1.4).behind, true);
    expect(at(1.4).move.dx, closeTo(464, .01));
    expect(at(1.8, reverse: true).move.dx, -at(1.8).move.dx);
    expect(at(1.8, reverse: true).recoil.dx, -40);
    expect(at(1.8).recoil.dy, lessThan(0));
    expect(at(1.8, hit: false).recoil, Offset.zero);
    expect(at(1.8, self: true).recoil, Offset.zero);
    expect(at(1.8, self: true).move.dx, 0);
    expect(at(3), BattlePose.rest);
    expect(at(0), BattlePose.rest);
  });
  test('bad blocking disables only choreography', () {
    final old = examples.first;
    final plan = Map<String, dynamic>.from(old['timeline']);
    plan['shots'] = [shots[0], shots[2], shots[1], shots.last];
    final d = SkillDrawing.parse({...old, 'timeline': plan})!;
    expect(d.usesTracks, true);
    expect(d.shots, isNull);
    plan['shots'] = shots;
    plan['tracks'] = [
      ['cut', 1, .6, 640, 360, 1, 5, 1, 'pair'],
    ];
    expect(SkillDrawing.parse({...old, 'timeline': plan})!.shots, isNotNull);
  });
  test('camera arcs and jumps mirror and land exactly on keyframes', () {
    BattlePose pose(String mode, double time, {bool reverse = false}) {
      return BattleShots.parse(
        [
          shots.first,
          [1, 'pair', 1.2, .6, 0, 0, 1, 0, 0, mode],
          shots.last,
        ],
        3,
        1.5,
      )!.sample(
        time,
        size: const Size(800, 420),
        caster: Offset(reverse ? 600 : 200, 260),
        target: Offset(reverse ? 200 : 600, 260),
        landed: true,
        self: false,
        casterHeight: 212,
        targetHeight: 216,
      );
    }

    expect(pose('orbit', .4).zoom, greaterThan(pose('smooth', .4).zoom));
    expect(
      pose('orbit', .4).pan.dx,
      closeTo(-pose('orbit', .4, reverse: true).pan.dx, .001),
    );
    expect(pose('leap', .5).move.dy, lessThan(-60));
    expect(pose('leap', 1).move.dy, 0);
    expect(pose('orbit', 1).zoom, 1.2);
  });
}
