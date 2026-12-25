import 'novel_settings_service.dart';
import 'dart:async';
import 'novel_story_lens.dart';
import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'novel_asr_stream_service.dart';
import 'novel_game_controller.dart';
import 'novel_stage.dart' show stageSubtitle, stagePhrases, stageTypingSpeed;
import 'novel_display_mode.dart';
import 'novel_socket_service.dart';
import 'novel_models.dart';
import 'inventory_text.dart';
import 'novel_movement_fade.dart';
import 'item_models/item_model_icon.dart';
import 'item_models/item_model_raster.dart';
import 'novel_image_provider.dart';

import '../../app_shared.dart';
import '../../services/depth_service.dart';

// Novel Widgets 总入口。
// 具体实现按功能域放在 widgets/ 子目录；外部继续只需 import 'novel_widgets.dart'。
// 使用 part/part of 保持原有私有 `_` 类型与方法的 library 可见性，不做业务重构。

part 'widgets/novel_widget_common.dart';
part 'widgets/novel_environment.dart';
part 'widgets/novel_hud.dart';
part 'widgets/novel_npc_panel.dart';
part 'widgets/novel_scenery_action.dart';
part 'widgets/novel_map_character_faces.dart';
part 'widgets/novel_portrait.dart';
part 'widgets/novel_story_reader.dart';
part 'widgets/novel_stage_view.dart';
part 'widgets/novel_replay_caption.dart';
part 'widgets/novel_live_dialogue.dart';
part 'widgets/novel_story_controls.dart';
part 'widgets/novel_scene_chat_log.dart';
part 'widgets/novel_scene_barks.dart';
part 'widgets/novel_input.dart';
part 'widgets/novel_feedback_overlays.dart';
part 'widgets/novel_widget_previews.dart';


/// Shared responsive metrics for the whole novel UI.
///
/// The important distinction is between a genuinely spacious desktop window and
/// a very wide-but-short phone landscape viewport. A modern iPhone in landscape
/// can be wider than 800 logical pixels while still being under 430 pixels tall;
/// width-only breakpoints therefore misclassify it as desktop.
class NovelViewportMetrics {
  const NovelViewportMetrics._({
    required this.size,
    required this.desktopMode,
  });

  factory NovelViewportMetrics.of(
    BuildContext context, {
    bool desktopMode = false,
  }) {
    return NovelViewportMetrics.fromMediaQuery(
      MediaQuery.of(context),
      desktopMode: desktopMode,
    );
  }

  factory NovelViewportMetrics.fromMediaQuery(
    MediaQueryData media, {
    bool desktopMode = false,
  }) {
    return NovelViewportMetrics._(
      size: media.size,
      desktopMode: desktopMode,
    );
  }

  final Size size;
  final bool desktopMode;

  bool get isLandscape => size.width > size.height;
  bool get narrowWidth => size.width <= 600;
  bool get portraitPhone => narrowWidth && !isLandscape;

  static const joystickSize = 124.0;
  double get joystickBottom => portraitPhone ? 94.0 : 48.0;
  double get landscapeEntryBottom => joystickBottom + joystickSize + 12.0;
  double get joystickLeft => portraitPhone ? (size.width - joystickSize) / 2 : 84.0;
  double get readingInset =>
      portraitPhone ? (size.height * .14).clamp(78.0, 144.0).toDouble() : 0.0;

  bool get phoneWidth => size.width <= 430;
  bool get shortViewport => size.height < 520;
  bool get ultraShortViewport => size.height < 400;

  /// Phones in landscape (and similarly short browser windows) need a dedicated
  /// composition instead of the full desktop camera language.
  bool get shortWide => isLandscape && shortViewport;

  /// Compact chrome is used for HUD/nav/input controls. Content width can remain
  /// generous in landscape while the vertical chrome becomes denser.
  bool get compactChrome => phoneWidth || shortViewport;
  bool get compactContent => narrowWidth || shortViewport;

  /// Full desktop dialogue/portrait composition is only enabled when there is
  /// enough vertical room. This keeps PC behavior intact while preventing a
  /// landscape iPhone from inheriting desktop-sized portraits and text panels.
  bool get useDesktopDialogue =>
      desktopMode && !shortWide && size.width >= 700 && size.height >= 520;

  double get topHudHeight => shortWide ? 56.0 : (compactChrome ? 64.0 : 72.0);
  double get topContentReserve =>
      shortWide ? 58.0 : (compactChrome ? 74.0 : 86.0);
}
