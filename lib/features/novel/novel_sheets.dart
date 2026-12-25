import 'package:flutter/foundation.dart' show setEquals;
import 'dart:async';
import 'novel_story_lens.dart';
import 'novel_dialogue_camera.dart';
import 'novel_portrait_pose.dart';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';
import 'dart:ui' as ui;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_shared.dart';
import '../../dream_theme.dart';
import 'novel_settings_service.dart';
import 'behavior_model_picker.dart';
import '../../services/depth_parallax_preview.dart';
import 'novel_backend.dart';
import 'novel_game_controller.dart';
import 'novel_display_mode.dart';
import 'novel_models.dart';
import 'inventory_text.dart';
import 'novel_stage.dart';
import 'ranmai_opening_preview.dart';
import 'item_models/item_model_icon.dart';
import 'item_models/item_model_raster.dart';
import 'item_models/item_model_preview.dart';
import 'novel_scene_npc.dart';
import 'novel_scene_bubble_paging.dart';
import 'novel_scene_proximity.dart';
import 'novel_scene_motion.dart';
import 'novel_scene_lighting.dart';
import 'novel_scene_water.dart';
import 'novel_scene_walkability.dart';
import 'novel_tile_ground.dart';
import 'widgets/street_board.dart';
import 'novel_three_scene.dart';
import 'novel_scene_scale.dart';
import 'novel_scene_character_motion.dart';
import 'novel_widgets.dart';
import '../../vfx/procedural_skill_vfx.dart';

// ============================================================================
// Novel Sheets 总入口
//
// 这里只负责：
//   1. 统一 import；
//   2. 声明各页面 part；
//   3. 不再堆放具体页面实现。
//
// 查页面时直接进入对应子文件；每个子文件顶部都标注了“页面入口 / 对外入口”。
// ============================================================================

part 'sheets/novel_sheet_common.dart';
part 'sheets/novel_choices.dart';
part 'sheets/novel_scene_map.dart';
part 'sheets/novel_exploration_page.dart';
part 'sheets/field_opponents.dart';
part 'sheets/novel_inventory.dart';
part 'sheets/novel_crafting.dart';
part 'sheets/inventory_glyphs.dart';
part 'sheets/novel_store.dart';
part 'sheets/novel_character.dart';
part 'sheets/novel_characters.dart';
part 'sheets/novel_journey.dart';
part 'sheets/novel_surroundings.dart';
part 'sheets/novel_settings.dart';
part 'sheets/novel_developer_tools.dart';
part 'sheets/novel_story_dialogs.dart';

final novelMapEditorVisible = ValueNotifier<bool>(false);
