part of '../novel_widgets.dart';

class NovelNpcInspector extends StatelessWidget {
  const NovelNpcInspector({
    super.key,
    required this.anchor,
    required this.player,
    required this.name,
    required this.vitals,
    required this.role,
    required this.activity,
    required this.onDismiss,
    required this.onSelected,
  });
  final Offset anchor, player;
  final String name, role, activity;
  final JsonMap vitals;
  final VoidCallback onDismiss;
  final ValueChanged<String> onSelected;

  String get status {
    if (activity.trim().isNotEmpty) return activity;
    if (vitals['rest_until'] != null) return '休息中';
    final task = stringValue(vitals['activity']);
    if (task.isNotEmpty) return task;
    if (vitals['follow_id'] == 'player') return '与你同行';
    return role.trim();
  }

  @override
  Widget build(BuildContext context) {
    return CustomSingleChildLayout(
      delegate: _NpcPlacement(anchor, player, MediaQuery.paddingOf(context)),
      child: TapRegion(
        onTapOutside: (_) => onDismiss(),
        child: TweenAnimationBuilder<double>(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 150),
          curve: Curves.easeOutCubic,
          tween: Tween(begin: 0, end: 1),
          builder: (context, t, child) => Opacity(
            opacity: t,
            child: Transform.translate(
              offset: Offset(0, 4 * (1 - t)),
              child: child,
            ),
          ),
          child: SingleChildScrollView(
            primary: false,
            child: NovelNpcPanel(
              name: name,
              status: status,
              vitals: vitals,
              onDismiss: onDismiss,
              onSelected: onSelected,
            ),
          ),
        ),
      ),
    );
  }
}

class NovelNpcPanel extends StatelessWidget {
  const NovelNpcPanel({
    super.key,
    required this.name,
    required this.status,
    required this.vitals,
    required this.onDismiss,
    required this.onSelected,
  });
  static const width = 212.0;
  final String name, status;
  final JsonMap vitals;
  final VoidCallback onDismiss;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final capacity = math.max(
      1,
      int.tryParse('${vitals['npc_capacity']}') ?? 100,
    );
    final stats = <Widget>[];
    for (final (key, label) in const [
      ('satiety', '饱食'),
      ('hydration', '水分'),
      ('stamina', '体力'),
    ]) {
      final n = double.tryParse('${vitals[key]}');
      if (n == null || !n.isFinite) continue;
      final ratio = n.clamp(0, capacity) / capacity;
      final percent = key == 'stamina'
          ? (ratio * 100).ceil()
          : (ratio * 100).round();
      stats.add(
        Tooltip(
          message: '$label ${n.ceil()} / $capacity',
          child: Text(
            '$label $percent%',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: ratio < .2
                  ? const Color(0xffffbd72)
                  : const Color(0xfff1f1f3),
            ),
          ),
        ),
      );
    }
    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6),
          child: Material(
            color: const Color(0x604c4958),
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(19),
              side: const BorderSide(width: .7, color: Color(0x40ffffff)),
            ),
            child: DefaultTextStyle(
              style: const TextStyle(
                fontFamily: 'NovelMiSans',
                shadows: [
                  Shadow(
                    color: Color(0x80000000),
                    blurRadius: 3,
                    offset: Offset(0, 1),
                  ),
                ],
                color: Colors.white,
                height: 1.25,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 15, right: 2, top: 2),
                    child: Row(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  name,
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (status.isNotEmpty) ...[
                                const SizedBox(width: 9),
                                Flexible(
                                  child: Text(
                                    status,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Color(0xe6ffffff),
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        SizedBox.square(
                          dimension: 40,
                          child: IconButton(
                            tooltip: '关闭',
                            onPressed: onDismiss,
                            padding: EdgeInsets.zero,
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: Colors.white70,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (stats.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(15, 0, 15, 11),
                      child: Row(
                        children: [
                          for (final stat in stats)
                            Expanded(
                              child: FittedBox(
                                alignment: Alignment.centerLeft,
                                fit: BoxFit.scaleDown,
                                child: stat,
                              ),
                            ),
                        ],
                      ),
                    ),
                  const Divider(
                    height: 1,
                    thickness: .6,
                    color: Colors.white24,
                  ),
                  NovelNpcActionButtons(onSelected: onSelected),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class NovelNpcActionButtons extends StatelessWidget {
  const NovelNpcActionButtons({super.key, required this.onSelected});
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    Widget action(String label, String route) => TextButton(
      style: TextButton.styleFrom(
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 3),
        minimumSize: const Size.fromHeight(44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: const RoundedRectangleBorder(),
        textStyle: const TextStyle(
          fontFamily: 'NovelMiSans',
          shadows: [
            Shadow(
              color: Color(0x80000000),
              blurRadius: 3,
              offset: Offset(0, 1),
            ),
          ],
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
      ),
      onPressed: () => onSelected(route),
      child: Text(label),
    );
    final talk = action('私聊', 'private'), act = action('行为', 'interaction');
    final challenge = action('切磋', 'challenge');
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth < 174
          ? Column(mainAxisSize: MainAxisSize.min, children: [talk, act, challenge])
          : Row(
              children: [
                Expanded(child: talk),
                const SizedBox(
                  height: 16,
                  width: .6,
                  child: ColoredBox(color: Colors.white24),
                ),
                Expanded(child: act),
                const SizedBox(
                  height: 16,
                  width: .6,
                  child: ColoredBox(color: Colors.white24),
                ),
                Expanded(child: challenge),
              ],
            ),
    );
  }
}

class _NpcPlacement extends SingleChildLayoutDelegate {
  const _NpcPlacement(this.anchor, this.player, this.safe);
  final Offset anchor, player;
  final EdgeInsets safe;
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final width = math.min(
      NovelNpcPanel.width,
      math.max(0.0, constraints.maxWidth - safe.horizontal - 24),
    );
    return BoxConstraints(
      minWidth: width,
      maxWidth: width,
      maxHeight: math.max(0, constraints.maxHeight - safe.vertical - 28),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final left = safe.left + 12,
        right = size.width - safe.right - 12 - childSize.width;
    final top = safe.top + 14,
        bottom = size.height - safe.bottom - 14 - childSize.height;
    final toRight = anchor.dx + 40, toLeft = anchor.dx - 40 - childSize.width;
    final fitsRight = toRight <= right, fitsLeft = toLeft >= left;
    final preferRight = fitsRight && (!fitsLeft || player.dx <= anchor.dx);
    double x = preferRight ? toRight : toLeft;
    double y = anchor.dy - 52 - childSize.height * .5;
    if (!fitsLeft && !fitsRight) {
      x = anchor.dx - childSize.width * .5;
      final above = anchor.dy - 114 - childSize.height;
      y = above >= top || anchor.dy + 18 > bottom ? above : anchor.dy + 18;
    }
    return Offset(
      x.clamp(left, math.max(left, right)).toDouble(),
      y.clamp(top, math.max(top, bottom)).toDouble(),
    );
  }

  @override
  bool shouldRelayout(_NpcPlacement oldDelegate) =>
      oldDelegate.anchor != anchor ||
      oldDelegate.player != player ||
      oldDelegate.safe != safe;
}
