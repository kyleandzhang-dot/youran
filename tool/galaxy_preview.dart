import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:youran_ai/features/novel/novel_battle_page.dart';

// Exact local fallback returned by design_skill_vfx_spec when the provider was unavailable.
const _fallback =
    r'''{"engine": "skill_canvas", "schema_version": 1, "caption": "银河星爆", "source": "local", "semantic_role": "damage", "application_target": "enemy", "duration_ms": 3000, "impact_at": 0.6, "hit_stop_strength": 0.55, "program": [{"anchor": "flight", "n": 12, "angle": ["-", ["*", 0.524, "i"], ["*", 2, "t"]], "scale": ["+", 0.45, ["*", 0.7, ["sin", ["*", "pi", "t"]]]], "alpha": 0.62, "draw": [["poly", "#71CDFF", 6, 0, 45, -16, 72, -13, 109, 0, 72, 13, 45, 16], ["line", "#CFFFFF", 1.5, 6, 0, 45, -16, 72, -13, 109, 0]]}, {"anchor": "flight", "n": 9, "angle": ["+", ["*", 0.698, "i"], ["*", 5, "t"]], "scale": ["+", 0.2, ["*", 0.8, ["sin", ["*", "pi", "t"]]]], "draw": [["poly", "#71CDFF", 0, 0, 32, -12, 53, -12, 81, 0, 53, 12, 32, 12], ["line", "#FFFFFF", 2, 0, 0, 32, -12, 53, -12, 81, 0]]}, {"anchor": "flight", "draw": [["glow", "#71CDFF", 0, 0, 70, 70], ["oval", "#FFFFFF", 0, 0, 11, 11]]}, {"anchor": "target", "n": 32, "angle": ["*", 6.283, "r"], "alpha": ["*", "hit", ["*", ["sat", ["*", 22, "q"]], ["-", 1, "q"]]], "scale": ["+", 0.45, "u"], "draw": [["line", "#71CDFF", 3, ["*", 150, "q"], 0, ["*", 215, "q"], 0], ["oval", "#FFFFFF", ["*", 220, "q"], 0, 3, 2]]}]}''';

void main() => runApp(
  MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(fontFamily: 'NovelMiSans'),
    home: galaxyBattle(),
  ),
);

Widget galaxyBattle() => YoranBattlePage(
  playerName: '沈清霜',
  enemyName: '玄甲将',
  playerPortrait: 'assets/images/novel/duel_sword.png',
  enemyPortrait: 'assets/images/novel/duel_mask.png',
  sceneBackground: 'assets/images/novel/duel_court.png',
  skills: [
    YoranBattleSkill(
      id: 'galaxy_preview',
      name: '银河星爆',
      detail: '银河星爆 · 本地备用特效',
      powerPercent: 100,
      hitBonus: 100,
      vfxSpec: jsonDecode(_fallback) as Map<String, dynamic>,
    ),
  ],
);
