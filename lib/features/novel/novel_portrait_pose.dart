import 'dart:math' as math;

/// Portrait URLs list the siblings that passed silhouette checks at generation.
final _poseSet = RegExp(r'-poses-([a-z_]+)-stand\.webp$');

String novelPortraitPose(String portrait, String pose) {
  if (!portrait.contains('-poses-') ||
      !const {'crouch', 'sleep', 'battle'}.contains(pose))
    return portrait;
  final uri = Uri.tryParse(portrait);
  if (uri == null) return portrait;
  final match = _poseSet.firstMatch(uri.path);
  if (match == null || !match[1]!.split('_').contains(pose)) return portrait;
  return uri
      .replace(
        path:
            '${uri.path.substring(0, match.start)}-poses-${match[1]}-$pose.webp',
      )
      .toString();
}

String novelRestPortrait(String portrait, String pose, String existing) {
  final sibling = novelPortraitPose(portrait, pose);
  return sibling == portrait ? existing : sibling;
}

/// Shared by the player and scene actors. Older saves may wrap the pose map.
String novelScenePoseUrl(String portrait, String pose, Map assets) {
  final entries = assets['poses'] is Map ? assets['poses'] as Map : assets;
  String resolve(String key) {
    final asset = entries[key];
    final url = asset is Map ? asset['url'] : asset;
    return novelRestPortrait(portrait, key, url is String ? url.trim() : '');
  }

  final direct = resolve(pose);
  if (direct.isNotEmpty) return direct;
  return switch (pose) {
    'sit' => resolve('crouch'),
    'crouch' => resolve('sit'),
    _ => '',
  };
}

double novelBattleFrameWidth({
  required String portrait,
  required double stageWidth,
  required double height,
  required double lane,
}) {
  if (novelPortraitPose(portrait, 'battle') == portrait) {
    return math.min(stageWidth * lane, height * .90);
  }
  return math.min(stageWidth * .48, height * 1.35);
}
