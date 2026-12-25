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
    if (vitals['sleeping'] == true) return '睡眠中';
    if (vitals['rest_until'] != null) return '休息中';
    if (activity.trim().isNotEmpty) return activity;
    final task = stringValue(vitals['activity']);
    if (task.isNotEmpty) return task;
    if (vitals['follow_id'] == 'player') return '与你同行';
    return role.trim();
  }

  @override
  Widget build(BuildContext context) {
    return CustomSingleChildLayout(
      delegate: _ScenePlacement(anchor, player, MediaQuery.paddingOf(context)),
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
  static const width = 258.0;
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
    for (final (key, label, icon, accent) in const [
      ('hp', '健康', Icons.favorite_rounded, Color(0xffe16879)),
      ('stamina', '体力', Icons.bolt_rounded, Color(0xff349a77)),
      ('satiety', '饱食', Icons.restaurant_rounded, Color(0xffcb8426)),
      ('hydration', '水分', Icons.water_drop_rounded, Color(0xff388bc7)),
      ('energy', '精力', Icons.nightlight_round, Color(0xff9170ce)),
      ('thermal_state', '体感', Icons.thermostat_rounded, Color(0xffe48248)),
    ]) {
      final temp = key == 'thermal_state';
      if (temp && (vitals[key] == null || vitals[key] == '舒适')) continue;
      final n = temp ? 0.0 : double.tryParse('${vitals[key]}');
      if (n == null || !n.isFinite) continue;
      final maxValue = key == 'energy' || key == 'hp' ? 100 : capacity;
      final ratio = n.clamp(0, maxValue) / maxValue;
      final percent = key == 'stamina'
          ? (ratio * 100).ceil()
          : (ratio * 100).round();
      final warning = temp || ratio < .2;
      final color = warning ? const Color(0xffbd3c35) : accent;
      final display = temp
          ? '体感 ${vitals[key]}'
          : '$label $percent%';
      stats.add(
        Tooltip(
          message: temp ? '体感受天气、遮蔽和火源影响' : '$label ${n.ceil()} / $maxValue',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 15, color: color),
                  const SizedBox(width: 5),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        display,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: warning ? color : const Color(0xff222528),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              if (!temp)
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: ratio,
                    color: color,
                    minHeight: 4,
                    backgroundColor: const Color(0xffedf0ee),
                    semanticsLabel: label,
                  ),
                )
              else
                const SizedBox(height: 4),
            ],
          ),
        ),
      );
    }
    return _NpcSurface(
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
                              color: Color(0xff62666a),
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
                      color: Color(0xff62666a),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (stats.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(15, 0, 15, 11),
              child: LayoutBuilder(
                builder: (context, bounds) {
                  final columns = bounds.maxWidth < 180 ? 1 : 2;
                  return Wrap(
                    spacing: 16,
                    runSpacing: 12,
                    children: [
                      for (final stat in stats)
                        SizedBox(
                          width:
                              (bounds.maxWidth - 16 * (columns - 1)) / columns,
                          child: stat,
                        ),
                    ],
                  );
                },
              ),
            ),
          if (vitals['sleeping'] == true &&
              stringValue(vitals['rest_until']).isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                '预计 ${vitals['rest_until']} 醒来',
                style: const TextStyle(fontSize: 12, color: Color(0xff62666a)),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 10),
            child: NovelNpcActionButtons(
              sleeping: vitals['sleeping'] == true,
              onSelected: onSelected,
            ),
          ),
        ],
      ),
    );
  }
}

class _NpcSurface extends StatelessWidget {
  const _NpcSurface({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    return Material(
      key: const ValueKey('npc-action-panel'),
      color: Colors.white,
      surfaceTintColor: Colors.white,
      elevation: 6,
      shadowColor: const Color(0x38213128),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      textStyle: const TextStyle(
        fontFamily: 'NovelMiSans',
        fontSize: 14,
        color: Color(0xff222528),
        height: 1.25,
      ),
      child: child,
    );
  }
}

class NovelNpcActionButtons extends StatelessWidget {
  const NovelNpcActionButtons({
    super.key,
    required this.onSelected,
    this.sleeping = false,
  });
  final bool sleeping;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    Widget action(String label, String route) => TextButton(
      style: TextButton.styleFrom(
        foregroundColor: const Color(0xff222528),
        backgroundColor: route == 'interaction'
            ? const Color(0xfff1f2f3)
            : AppColors.accent,
        padding: const EdgeInsets.symmetric(horizontal: 3),
        minimumSize: const Size.fromHeight(44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: const StadiumBorder(),
        textStyle: const TextStyle(
          fontFamily: 'NovelMiSans',
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
      ),
      onPressed: () => onSelected(route),
      child: Text(label),
    );
    final talk = sleeping ? action('叫醒', 'wake') : action('私聊', 'private');
    final act = action('行为', 'interaction');
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth < 174
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [talk, const SizedBox(height: 6), act],
            )
          : Row(
              children: [
                Expanded(child: talk),
                const SizedBox(width: 8),
                Expanded(child: act),
              ],
            ),
    );
  }
}

class _ScenePlacement extends SingleChildLayoutDelegate {
  const _ScenePlacement(
    this.anchor,
    this.player,
    this.safe, {
    this.panelWidth = NovelNpcPanel.width,
  });
  final double panelWidth;
  final Offset anchor, player;
  final EdgeInsets safe;
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final width = math.min(
      panelWidth,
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
  bool shouldRelayout(_ScenePlacement oldDelegate) =>
      oldDelegate.anchor != anchor ||
      oldDelegate.player != player ||
      oldDelegate.panelWidth != panelWidth ||
      oldDelegate.safe != safe;
}
