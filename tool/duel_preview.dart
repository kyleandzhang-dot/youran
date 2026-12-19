import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:youran_ai/features/novel/novel_battle_page.dart';

void main() => runApp(duelPreview());

Widget duelPreview() => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: ThemeData(fontFamily: 'NovelMiSans'),
  home: YoranBattlePage(
    playerName: '沈清霜',
    enemyName: '玄甲将',
    // Preview only. Keep the skill power at 100% to compare with the base 10.
    equipment: const [
      YoranBattleEquipment(id: 'blade', name: '试炼长刀', slot: 'handheld', quality: 10, enhancementLevel: 10),
      YoranBattleEquipment(id: 'ring', name: '试炼戒指', slot: 'accessory', quality: 10),
      YoranBattleEquipment(id: 'charm', name: '试炼玉佩', slot: 'accessory', quality: 10),
    ],
    companions: [
      YoranBattleCompanion(
        id: 'wing',
        name: '羽衣',
        star: 10,
        avatar: '',
        portrait: 'assets/images/red_wolf.png',
        skills: [
          YoranBattleSkill(
            id: 'wing_dance',
            name: '天羽屠龙舞',
            detail: '腾空展翼，俯冲斩击。',
            powerPercent: 100,
            vfxSpec: jsonDecode(_wing) as Map<String, dynamic>,
          ),
        ],
      ),
    ],
    skills: [
      YoranBattleSkill(
        id: 'musou_preview',
        name: '无想一刀',
        detail: '一线寒光横贯战场，余威化作涟漪。',
        powerPercent: 100,
        hitBonus: 100,
        vfxSpec: jsonDecode(_musou) as Map<String, dynamic>,
      ),
      YoranBattleSkill(
        id: 'ice_slash_preview',
        name: '破空寒冰砍',
        detail: '蓄力突进，挥出寒冰斩击。',
        powerPercent: 100,
        hitBonus: 100,
        vfxSpec: jsonDecode(_spec) as Map<String, dynamic>,
      ),
    ],
  ),
);

// Validated DeepSeek response. Offline playback uses the production battle page.
const _spec = r'''
{
  "engine": "skill_canvas",
  "schema_version": 1,
  "caption": "破空寒冰砍",
  "source": "llm",
  "semantic_role": "damage",
  "application_target": "enemy",
  "duration_ms": 3200,
  "impact_at": 0.5,
  "hit_stop_strength": 0.5333333333333333,
  "program": [
    {
      "anchor": "flight",
      "n": 12,
      "angle": [
        "-",
        [
          "*",
          0.524,
          "i"
        ],
        [
          "*",
          2,
          "t"
        ]
      ],
      "scale": [
        "+",
        0.45,
        [
          "*",
          0.7,
          [
            "sin",
            [
              "*",
              "pi",
              "t"
            ]
          ]
        ]
      ],
      "alpha": 0.62,
      "draw": [
        [
          "poly",
          "#71CDFF",
          6,
          0,
          45,
          -16,
          72,
          -13,
          109,
          0,
          72,
          13,
          45,
          16
        ],
        [
          "line",
          "#CFFFFF",
          1.5,
          6,
          0,
          45,
          -16,
          72,
          -13,
          109,
          0
        ]
      ]
    },
    {
      "anchor": "flight",
      "n": 9,
      "angle": [
        "+",
        [
          "*",
          0.698,
          "i"
        ],
        [
          "*",
          5,
          "t"
        ]
      ],
      "scale": [
        "+",
        0.2,
        [
          "*",
          0.8,
          [
            "sin",
            [
              "*",
              "pi",
              "t"
            ]
          ]
        ]
      ],
      "draw": [
        [
          "poly",
          "#71CDFF",
          0,
          0,
          32,
          -12,
          53,
          -12,
          81,
          0,
          53,
          12,
          32,
          12
        ],
        [
          "line",
          "#FFFFFF",
          2,
          0,
          0,
          32,
          -12,
          53,
          -12,
          81,
          0
        ]
      ]
    },
    {
      "anchor": "flight",
      "draw": [
        [
          "glow",
          "#71CDFF",
          0,
          0,
          70,
          70
        ],
        [
          "oval",
          "#FFFFFF",
          0,
          0,
          11,
          11
        ]
      ]
    },
    {
      "anchor": "target",
      "n": 32,
      "angle": [
        "*",
        6.283,
        "r"
      ],
      "alpha": [
        "*",
        "hit",
        [
          "*",
          [
            "sat",
            [
              "*",
              22,
              "q"
            ]
          ],
          [
            "-",
            1,
            "q"
          ]
        ]
      ],
      "scale": [
        "+",
        0.45,
        "u"
      ],
      "draw": [
        [
          "line",
          "#71CDFF",
          3,
          [
            "*",
            150,
            "q"
          ],
          0,
          [
            "*",
            215,
            "q"
          ],
          0
        ],
        [
          "oval",
          "#FFFFFF",
          [
            "*",
            220,
            "q"
          ],
          0,
          3,
          2
        ]
      ]
    }
  ],
  "timeline": {
    "end": 3.2,
    "hit": 1.6,
    "launch": 0.9,
    "dim": 0.25,
    "zoom": 0.12,
    "shake": 0.8,
    "freeze": 0.08,
    "color": "#7FE8FF",
    "accent": "#E8FBFF",
    "visual_concept": "施术者凝霜成刃，一记斜斩撕裂空间，冰晶沿裂痕炸裂，寒气如碎镜四散。",
    "element": "ice",
    "mood": "凌厉、冷冽、决绝",
    "knowledge_basis": "name_inference",
    "tracks": [
      [
        "orb",
        0.5,
        0.5,
        640,
        360,
        0.8,
        0,
        0.6,
        "caster"
      ],
      [
        "cut",
        1.45,
        0.35,
        640,
        360,
        1.2,
        -35,
        1.0,
        "pair"
      ],
      [
        "frost",
        1.55,
        0.8,
        640,
        360,
        1.0,
        0,
        0.9,
        "target"
      ],
      [
        "blast",
        1.58,
        0.4,
        640,
        360,
        0.9,
        0,
        0.8,
        "target"
      ],
      [
        "ring",
        1.6,
        0.6,
        640,
        360,
        1.1,
        0,
        0.7,
        "target"
      ],
      [
        "dust",
        1.6,
        0.9,
        640,
        360,
        1.0,
        0,
        0.6,
        "target"
      ],
      [
        "snow",
        1.7,
        1.2,
        640,
        360,
        1.0,
        0,
        0.5,
        "target"
      ],
      [
        "flare",
        1.62,
        0.25,
        640,
        360,
        0.8,
        0,
        0.9,
        "target"
      ]
    ],
    "shots": [
      [
        0,
        "wide",
        1,
        0,
        0,
        0,
        1,
        0,
        0,
        "smooth"
      ],
      [
        0.6,
        "caster",
        1.8,
        0.05,
        0,
        5,
        1,
        0,
        0,
        "dash"
      ],
      [
        1.2,
        "caster",
        2.2,
        0.35,
        0.02,
        12,
        1,
        0,
        0,
        "smooth"
      ],
      [
        1.55,
        "pair",
        1.6,
        0.72,
        0.04,
        18,
        1,
        0,
        0,
        "cut"
      ],
      [
        1.65,
        "target",
        2.0,
        0.72,
        0.04,
        18,
        1,
        0.06,
        0.02,
        "cut"
      ],
      [
        2.1,
        "pair",
        1.4,
        0.72,
        0.04,
        10,
        1,
        0.12,
        0.05,
        "smooth"
      ],
      [
        2.6,
        "wide",
        1.2,
        0.3,
        0,
        0,
        1,
        0.08,
        0.03,
        "smooth"
      ],
      [
        3.2,
        "wide",
        1,
        0,
        0,
        0,
        1,
        0,
        0,
        "smooth"
      ]
    ]
  }
}
''';

const _musou = r'''
{
  "engine": "skill_canvas",
  "schema_version": 1,
  "caption": "无想一刀",
  "source": "llm",
  "semantic_role": "damage",
  "application_target": "enemy",
  "duration_ms": 3200,
  "impact_at": 0.5,
  "hit_stop_strength": 0.8,
  "program": [
    {
      "anchor": "flight",
      "n": 12,
      "angle": [
        "-",
        [
          "*",
          0.524,
          "i"
        ],
        [
          "*",
          2,
          "t"
        ]
      ],
      "scale": [
        "+",
        0.45,
        [
          "*",
          0.7,
          [
            "sin",
            [
              "*",
              "pi",
              "t"
            ]
          ]
        ]
      ],
      "alpha": 0.62,
      "draw": [
        [
          "poly",
          "#71CDFF",
          6,
          0,
          45,
          -16,
          72,
          -13,
          109,
          0,
          72,
          13,
          45,
          16
        ],
        [
          "line",
          "#CFFFFF",
          1.5,
          6,
          0,
          45,
          -16,
          72,
          -13,
          109,
          0
        ]
      ]
    },
    {
      "anchor": "flight",
      "n": 9,
      "angle": [
        "+",
        [
          "*",
          0.698,
          "i"
        ],
        [
          "*",
          5,
          "t"
        ]
      ],
      "scale": [
        "+",
        0.2,
        [
          "*",
          0.8,
          [
            "sin",
            [
              "*",
              "pi",
              "t"
            ]
          ]
        ]
      ],
      "draw": [
        [
          "poly",
          "#71CDFF",
          0,
          0,
          32,
          -12,
          53,
          -12,
          81,
          0,
          53,
          12,
          32,
          12
        ],
        [
          "line",
          "#FFFFFF",
          2,
          0,
          0,
          32,
          -12,
          53,
          -12,
          81,
          0
        ]
      ]
    },
    {
      "anchor": "flight",
      "draw": [
        [
          "glow",
          "#71CDFF",
          0,
          0,
          70,
          70
        ],
        [
          "oval",
          "#FFFFFF",
          0,
          0,
          11,
          11
        ]
      ]
    },
    {
      "anchor": "target",
      "n": 32,
      "angle": [
        "*",
        6.283,
        "r"
      ],
      "alpha": [
        "*",
        "hit",
        [
          "*",
          [
            "sat",
            [
              "*",
              22,
              "q"
            ]
          ],
          [
            "-",
            1,
            "q"
          ]
        ]
      ],
      "scale": [
        "+",
        0.45,
        "u"
      ],
      "draw": [
        [
          "line",
          "#71CDFF",
          3,
          [
            "*",
            150,
            "q"
          ],
          0,
          [
            "*",
            215,
            "q"
          ],
          0
        ],
        [
          "oval",
          "#FFFFFF",
          [
            "*",
            220,
            "q"
          ],
          0,
          3,
          2
        ]
      ]
    }
  ],
  "timeline": {
    "end": 3.2,
    "hit": 1.6,
    "launch": 0.8,
    "dim": 0.45,
    "zoom": 0.12,
    "shake": 0.8,
    "freeze": 0.12,
    "color": "#E0F7FF",
    "accent": "#FF4D6D",
    "visual_concept": "刀客凝神，一线寒光横贯战场，瞬间斩断空间，残影与碎光交错，余威化作无声涟漪。",
    "element": "斩击",
    "mood": "凌厉、寂静、决绝",
    "knowledge_basis": "name_inference",
    "tracks": [
      [
        "cut",
        1.3,
        0.4,
        640,
        360,
        1.2,
        0,
        1.2,
        "pair"
      ],
      [
        "flare",
        1.55,
        0.3,
        640,
        360,
        1.0,
        0,
        1.0,
        "target"
      ],
      [
        "ring",
        1.6,
        0.8,
        640,
        360,
        1.4,
        0,
        0.8,
        "target"
      ],
      [
        "dust",
        1.6,
        1.0,
        640,
        360,
        1.1,
        0,
        0.7,
        "target"
      ],
      [
        "orb",
        0.8,
        0.7,
        640,
        360,
        0.8,
        0,
        0.6,
        "caster"
      ],
      [
        "seal",
        0.6,
        1.0,
        640,
        360,
        0.9,
        45,
        0.5,
        "caster"
      ]
    ],
    "cinema": [
      0.6,
      0.7,
      0.8,
      0.5,
      0.4,
      0
    ],
    "shots": [
      [
        0,
        "wide",
        1,
        0,
        0,
        0,
        1,
        0,
        0,
        "smooth"
      ],
      [
        0.5,
        "caster",
        2.2,
        0,
        0,
        5,
        1,
        0,
        0,
        "smooth"
      ],
      [
        0.9,
        "wide",
        1.4,
        0.72,
        0,
        10,
        1,
        0,
        0,
        "dash"
      ],
      [
        1.5,
        "pair",
        1.8,
        0.72,
        0,
        15,
        1,
        0,
        0,
        "cut"
      ],
      [
        1.7,
        "target",
        2.0,
        0.72,
        0,
        5,
        1,
        0.08,
        0,
        "cut"
      ],
      [
        2.2,
        "wide",
        1.2,
        0.72,
        0,
        0,
        1,
        0.12,
        0,
        "smooth"
      ],
      [
        3.2,
        "wide",
        1,
        0,
        0,
        0,
        1,
        0,
        0,
        "smooth"
      ]
    ]
  }
}
''';

const _wing = r'''
{
  "engine": "skill_canvas",
  "schema_version": 1,
  "caption": "天羽屠龙舞",
  "source": "llm",
  "semantic_role": "damage",
  "application_target": "enemy",
  "duration_ms": 3800,
  "impact_at": 0.5526315789473685,
  "hit_stop_strength": 0.5333333333333333,
  "program": [
    {
      "component": "eastern_dragon",
      "element": "ice",
      "wave": 1.0,
      "density": 1.0
    }
  ],
  "timeline": {
    "end": 3.8,
    "hit": 2.1,
    "launch": 0.6,
    "dim": 0.15,
    "zoom": 0.12,
    "shake": 0.8,
    "freeze": 0.08,
    "color": "#FFD700",
    "accent": "#00E5FF",
    "visual_concept": "施术者腾空展翼，化作一道贯穿天地的流光，以螺旋俯冲之势斩向目标，命中时爆发出羽翼状冲击波与碎羽残影。",
    "element": "光/风",
    "mood": "凌厉、迅捷、华丽",
    "knowledge_basis": "name_inference",
    "tracks": [
      [
        "wings",
        0.4,
        1.2,
        640,
        360,
        1.2,
        0,
        0.9,
        "caster"
      ],
      [
        "orb",
        0.8,
        0.8,
        640,
        360,
        0.8,
        0,
        0.7,
        "caster"
      ],
      [
        "cut",
        1.8,
        0.6,
        640,
        360,
        1.4,
        45,
        1.0,
        "pair"
      ],
      [
        "blast",
        2.0,
        0.7,
        640,
        360,
        1.3,
        0,
        1.1,
        "target"
      ],
      [
        "ring",
        2.1,
        0.9,
        640,
        360,
        1.1,
        0,
        0.8,
        "target"
      ],
      [
        "dust",
        2.0,
        1.0,
        640,
        360,
        1.0,
        0,
        0.7,
        "target"
      ],
      [
        "flare",
        2.05,
        0.4,
        640,
        360,
        1.2,
        0,
        0.9,
        "target"
      ],
      [
        "snow",
        1.5,
        1.8,
        640,
        360,
        1.0,
        0,
        0.5,
        "pair"
      ]
    ],
    "cinema": [
      0.6,
      0.7,
      0.8,
      0.5,
      0.4,
      45
    ],
    "shots": [
      [
        0,
        "wide",
        1,
        0,
        0,
        0,
        1,
        0,
        0,
        "smooth"
      ],
      [
        0.5,
        "caster",
        1.8,
        0,
        0.1,
        -5,
        1,
        0,
        0,
        "smooth"
      ],
      [
        1.2,
        "wide",
        1.2,
        0.3,
        0.25,
        10,
        1,
        0,
        0,
        "dash"
      ],
      [
        1.9,
        "pair",
        1.6,
        0.7,
        0.15,
        15,
        1,
        0,
        0,
        "dash"
      ],
      [
        2.1,
        "target",
        2.0,
        0.72,
        0.1,
        20,
        1,
        0.08,
        0.05,
        "cut"
      ],
      [
        2.5,
        "pair",
        1.4,
        0.72,
        0.05,
        10,
        0.9,
        0.12,
        0.1,
        "smooth"
      ],
      [
        3.2,
        "wide",
        1.1,
        0.3,
        0,
        0,
        1,
        0.05,
        0,
        "smooth"
      ],
      [
        3.8,
        "wide",
        1,
        0,
        0,
        0,
        1,
        0,
        0,
        "smooth"
      ]
    ]
  }
}
''';
