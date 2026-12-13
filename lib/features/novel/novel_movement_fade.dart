import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Keeps the composer mounted (including its draft) while actual walking hides it.
class NovelMovementFade extends StatelessWidget {
  const NovelMovementFade({
    super.key,
    required this.snapshots,
    required this.sceneId,
    required this.enabled,
    required this.child,
  });
  final ValueListenable<Map<String, dynamic>> snapshots;
  final String sceneId;
  final bool enabled;
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<Map<String, dynamic>>(
        valueListenable: snapshots,
        child: child,
        builder: (context, snapshot, child) {
          final player = snapshot['player'];
          final walking =
              enabled &&
              snapshot['scene_id'] == sceneId &&
              player is Map &&
              player['moving'] == true;
          return IgnorePointer(
            ignoring: walking,
            child: AnimatedOpacity(
              opacity: walking ? 0 : 1,
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              child: child,
            ),
          );
        },
      );
}
