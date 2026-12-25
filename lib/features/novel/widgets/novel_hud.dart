part of '../novel_widgets.dart';

// Novel Widgets · HUD / 导航
// 对外入口：NovelTopHud / NovelGoalHud / NovelLocationHud / NovelActionRail / NovelArchiveRail / NovelScoreChip / NovelTaskBadge / NovelHudEventOverlay
// 内部实现：顶部按钮、状态头像、健康条、侧栏按钮与 HUD 动画。

/// 从人物/经历/背包等嵌入式主标签返回剧情主画面。
///
/// 这些页面与剧情共用同一个游戏路由，因此这里必须切换主标签，
/// 不能通过 Navigator.pop() 返回，否则会把整个剧情路由退出。
void showNovelStoryPrimaryTab() {
  if (_novelPrimaryTabIndex.value != 4) {
    _novelPrimaryTabIndex.value = 4;
  }
}

class NovelTopHud extends StatelessWidget {
  const NovelTopHud({
    super.key,
    required this.controller,
    required this.onMenu,
    required this.onOpenProfile,
    required this.onOpenStore,
    required this.onOpenSettings,
    this.onTogglePause,
    this.paused = false,
  });

  final NovelGameController controller;
  final VoidCallback onMenu;
  final VoidCallback onOpenProfile;
  final VoidCallback onOpenStore;
  final VoidCallback onOpenSettings;
  final VoidCallback? onTogglePause;
  final bool paused;

  @override
  Widget build(BuildContext context) {
    final generating = controller.isGenerating;
    final viewport = NovelViewportMetrics.of(
      context,
      desktopMode: controller.desktopMode,
    );
    final compact = viewport.compactChrome;
    final shortWide = viewport.shortWide;
    final avatarSize = shortWide ? 32.0 : (compact ? 35.0 : 38.0);
    final buttonDimension = shortWide ? 34.0 : (compact ? 36.0 : 38.0);

    final showStoryTime = controller.desktopMode &&
        MediaQuery.orientationOf(context) == Orientation.landscape &&
        controller.storyStarted &&
        !controller.isCinematic &&
        MediaQuery.viewInsetsOf(context).bottom <= 0 &&
        controller.storyClock.enabled;

    return AnimatedOpacity(
      opacity: generating ? .42 : 1,
      duration: const Duration(milliseconds: 420),
      child: SizedBox(
        height: viewport.topHudHeight,
        child: Row(
          children: <Widget>[
            Expanded(
              child: Row(
                children: <Widget>[
                  NovelHudIconButton(
                    tooltip: '菜单',
                    icon: Icons.menu_rounded,
                    assetPath: 'assets/images/icons/menu.png',
                    onTap: onMenu,
                    size: shortWide ? 19 : 21,
                    dimension: buttonDimension,
                  ),
                  SizedBox(width: shortWide ? 1 : 4),
                  Flexible(
                    child: InkWell(
                      onTap: onOpenProfile,
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: shortWide ? 1 : 2,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            _ConditionAvatar(
                              avatarUrl: controller.protagonist?.avatarUrl ?? '',
                              portraitUrl: controller.protagonist?.portraitUrl ?? '',
                              gender: controller.protagonist?.gender ?? '',
                              size: avatarSize,
                            ),
                            SizedBox(width: shortWide ? 6 : 8),
                            Flexible(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    controller.protagonistName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: NovelPalette.text,
                                      fontSize: shortWide ? 11.5 : (compact ? 12.2 : 12.8),
                                      height: 1,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: .35,
                                    ),
                                  ),
                                  SizedBox(height: shortWide ? 4 : 5),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Tooltip(message: '生命 ${controller.protagonistHp}% · ${controller.survivalState["condition"] ?? controller.protagonistCondition}',
                                          child: _HealthBar(progress: controller.protagonistHp / 100)),
                                        if (controller.storyStarted) ...[
                                          const SizedBox(width: 8),
                                          NovelSurvivalIndicators(state: controller.survivalState, compact: shortWide),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: shortWide ? 2 : 6),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (showStoryTime) ...[
                  NovelWorldClockControl(
                    environment: asJsonMap(controller.survivalState['environment']),
                    clock: controller.storyClock,
                    paused: paused,
                    onToggle: onTogglePause,
                    compact: shortWide,
                  ),
                  SizedBox(width: shortWide ? 4 : 6),
                ],
                ValueListenableBuilder<int>(
                  valueListenable: _novelPrimaryTabIndex,
                  builder: (_, tab, child) =>
                      tab == 0 || tab == 4 ? child! : const SizedBox.shrink(),
                  child: NovelScoreChip(
                    score: controller.score,
                    onTap: onOpenStore,
                    compact: compact,
                  ),
                ),
                SizedBox(width: shortWide ? 0 : 2),
                NovelHudIconButton(
                  tooltip: '设置',
                  icon: Icons.settings_outlined,
                  assetPath: 'assets/images/icons/settings.png',
                  onTap: onOpenSettings,
                  size: shortWide ? 18 : 20,
                  dimension: buttonDimension,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class NovelPauseOverlay extends StatelessWidget {
  const NovelPauseOverlay({super.key, required this.onResume});

  final VoidCallback onResume;

  @override
  Widget build(BuildContext context) {
    const shadow = Shadow(color: Color(0x990D111A), blurRadius: 12);
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
        child: ColoredBox(
          color: const Color(0x35101925),
          child: Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              builder: (_, value, child) => Opacity(
                opacity: value,
                child: Transform.translate(offset: Offset(0, 5 * (1 - value)), child: child),
              ),
              child: TextButton(
                onPressed: onResume,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0x39121A24),
                        border: Border.all(color: const Color(0xCCFFF9EA)),
                      ),
                      child: const Icon(Icons.play_arrow_rounded,
                          size: 40, color: Color(0xFFFFF8E8), shadows: [shadow]),
                    ),
                    const SizedBox(height: 14),
                    const Text('继续游戏', style: TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 3,
                      shadows: [shadow],
                    )),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One hit area for the date, time and transport glyph in both HUD layouts.
class NovelWorldClockControl extends StatelessWidget {
  const NovelWorldClockControl({
    super.key,
    required this.clock,
    this.environment = const {},
    required this.paused,
    required this.onToggle,
    this.stacked = false,
    this.compact = false,
  });

  final NovelStoryClock clock;
  final JsonMap environment;
  final bool paused;
  final VoidCallback? onToggle;
  final bool stacked;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final day = clock.dayLabel.trim().isEmpty
        ? '第${math.max(1, clock.dayIndex)}天'
        : clock.dayLabel.trim();
    final time = clock.timeDescription.trim().isNotEmpty
        ? clock.timeDescription.trim()
        : switch (clock.periodKey) {
            'morning' => '早晨',
            'noon' => '中午',
            'afternoon' => '下午',
            'evening' => '傍晚',
            'night' => '夜晚',
            'midnight' => '深夜',
            _ => '',
          };
    final degrees = environment['ambient_c'];
    final sky = const {
      'clear':'晴', 'cloudy':'多云', 'rain':'雨', 'heavy_rain':'大雨',
      'thunderstorm':'雷雨', 'snow':'雪', 'blizzard':'暴雪', 'wind':'风',
      'hot':'高温', 'fog':'雾',
    }[environment['weather']] ?? '';
    final place = environment['indoor'] == true ? '室内' : sky;
    final climate = degrees is num ? '  $place ${degrees.round()}°C' : '';
    final interactive = onToggle != null;
    final action = paused ? '继续探索' : '暂停探索';
    final color = paused ? const Color(0xFFFFDB94) : const Color(0xF5FFFFFF);
    const shadow = [Shadow(color: Color(0x99000000), blurRadius: 4, offset: Offset(0, 1))];
    const duration = Duration(milliseconds: 180);
    return Semantics(
      button: interactive,
      label: '故事时间 $day $time$climate${interactive ? "，$action" : ""}',
      onTap: onToggle,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: interactive ? SystemMouseCursors.click : MouseCursor.defer,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onToggle,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              AnimatedDefaultTextStyle(
                duration: duration,
                style: TextStyle(
                  color: color, fontFamily: 'YoranMono',
                  fontFamilyFallback: const ['YoranSC'],
                  fontSize: compact ? 10 : 11, height: 1.24,
                  fontWeight: FontWeight.w800, letterSpacing: .35,
                  fontFeatures: const [FontFeature.tabularFigures()], shadows: shadow,
                ),
                child: Text(
                  time.isEmpty ? '$day$climate' : stacked ? '$day$climate\n$time' : '$day  ·  $time$climate',
                  textAlign: TextAlign.right,
                ),
              ),
              if (interactive) ...[
                const SizedBox(width: 6),
                AnimatedSwitcher(
                  duration: duration,
                  child: Icon(
                    paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                    key: ValueKey(paused),
                    size: compact ? 17 : 19, color: color, shadows: shadow,
                  ),
                ),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

typedef NovelQuickItemActions = ({
  bool enabled,
  ValueChanged<NovelInventoryItem> onSelected,
  ValueChanged<bool> onDragging,
});

class NovelQuickItemBar extends StatelessWidget {
  static const double tileHeight = 56;
  static const double spacing = 5;
  static double pocketHeight(int rows) => rows * tileHeight + (rows - 1) * spacing;

  static bool accepts(NovelInventoryItem item) => item.canPlaceInScene && item.id.isNotEmpty;

  const NovelQuickItemBar({super.key, required this.items, required this.selectedId,
    required this.onSelected, required this.onDragging, this.enabled = true,
    this.axis = Axis.horizontal, this.pocket = false, this.columns = 3, this.selectedIds = const {}});
  final Set<String> selectedIds;
  final bool pocket;
  final int columns;
  final List<NovelInventoryItem> items;
  final String selectedId;
  final bool enabled;
  final Axis axis;
  final ValueChanged<NovelInventoryItem> onSelected;
  final ValueChanged<bool> onDragging;

  @override
  Widget build(BuildContext context) {
    final physical = items.where(accepts).toList();
    if (physical.isEmpty) return const SizedBox.shrink();
    const itemShadows = [Shadow(color: Colors.black87, blurRadius: 4, offset: Offset(0, 1))];
    return SizedBox(
      height: pocket ? pocketHeight(3) : axis == Axis.vertical ? 386 : 78,
      child: LayoutBuilder(builder: (context, constraints) {
        final width = constraints.hasBoundedWidth ? constraints.maxWidth : 408.0;
        final gap = axis == Axis.vertical ? 6.0 : width < 300 ? 10.0 : 12.0;
        final slotWidth = axis == Axis.vertical
            ? math.min(56.0, width)
            : math.max(20.0, (width - gap * 5) / 6);
        Widget buildSlot(BuildContext context, int index) {
            final item = physical[index];
            final selected = item.id == selectedId || selectedIds.contains(item.id);
            final name = inventoryTextOnly(item.inventoryDisplayName, fallback: '未命名物品');
            final tile = pocket ? _PocketItem(
              item: item, name: name, selected: selected,
            ) : SizedBox(
              width: slotWidth,
              child: Column(children: [
                AnimatedContainer(
                  key: ValueKey('novel-quick-slot-$index'),
                  duration: const Duration(milliseconds: 120),
                  width: slotWidth, height: slotWidth,
                  decoration: BoxDecoration(
                    color: selected ? const Color(0x285EAD83) : const Color(0x09F4F7EF),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: selected ? const Color(0xA6B1E8C7) : const Color(0x24FFFFFF), width: selected ? 1.5 : 1),
                    boxShadow: const [BoxShadow(color: Color(0x08000000), blurRadius: 3, offset: Offset(0, 1))],
                  ),
                  child: Stack(children: [
                    Positioned.fill(child: Padding(padding: const EdgeInsets.fromLTRB(5, 4, 5, 17),
                      child: FittedBox(fit: BoxFit.scaleDown, child: NovelQuickItemIcon(item: item)))),
                    Positioned(left: 3, right: 3, bottom: 4,
                      child: Text(name, maxLines: 1,
                        overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: 9, height: 1.1, shadows: itemShadows))),
                    Positioned(top: 3, right: 4,
                      child: Text('${item.quantity}', key: ValueKey('quick-item-count-${item.id}'),
                        style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w600, height: 1, shadows: itemShadows))),
                  ]),
                ),
              ]),
            );
            final selectable = GestureDetector(onTap: enabled ? () => onSelected(item) : null, child: tile);
            return Builder(builder:(slotContext) => Tooltip(message: '$name：点击引用，拖给角色、地面或输入框',
              child: Draggable<NovelInventoryItem>(data: item,
                affinity: pocket && constraints.maxHeight >= pocketHeight((physical.length + columns - 1) ~/ columns)
                    ? null : axis == Axis.vertical ? Axis.horizontal : Axis.vertical,
                maxSimultaneousDrags: enabled ? 1 : 0, rootOverlay: true,
                dragAnchorStrategy: pointerDragAnchorStrategy,
                onDragStarted: () {
                  final box = slotContext.findRenderObject() as RenderBox?;
                  if (box != null) {
                    final origin = box.localToGlobal(box.size.center(Offset.zero));
                    novelItemDragPath.value = NovelItemDragPath(origin, origin);
                  }
                  onDragging(true);
                },
                onDragUpdate: (details) {
                  final path = novelItemDragPath.value;
                  if (path != null) novelItemDragPath.value = NovelItemDragPath(path.origin, details.globalPosition,canDrop:path.canDrop);
                },
                onDragEnd: (_) { novelItemDragPath.value = null; onDragging(false); },
                feedback: Transform.translate(offset: const Offset(-24, -24),
                  child: Material(color: Colors.transparent, child: SizedBox(width: 48, height: 48,
                    child: Center(child: NovelQuickItemIcon(item: item))))),
                childWhenDragging: Opacity(opacity: .3, child: selectable), child: selectable)));
        }
        if (pocket) {
          return GridView.builder(
            padding: EdgeInsets.zero,
            primary: false,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns, mainAxisExtent: tileHeight,
              mainAxisSpacing: spacing, crossAxisSpacing: spacing,
            ),
            itemCount: physical.length,
            itemBuilder: buildSlot,
          );
        }
        return ListView.separated(
          padding: EdgeInsets.zero,
          scrollDirection: axis,
          itemCount: physical.length,
          separatorBuilder: (_, __) => SizedBox(
            width: axis == Axis.horizontal ? gap : 0,
            height: axis == Axis.vertical ? gap : 0),
          itemBuilder: buildSlot,
        );
      }),
    );
  }
}

class _PocketItem extends StatelessWidget {
  const _PocketItem({required this.item, required this.name, required this.selected});
  final NovelInventoryItem item;
  final String name;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF26332D);
    return Semantics(
      selected: selected,
      child: AnimatedContainer(
        key: ValueKey('pocket-item-${item.id}'),
        duration: const Duration(milliseconds: 130),
        decoration: BoxDecoration(
          color: const Color(0xFFF3F5F4),
          borderRadius: BorderRadius.circular(12),
        ),
        foregroundDecoration: BoxDecoration(
          border: Border.all(width: 2, color: selected ? NovelPalette.accent : Colors.transparent),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Stack(children: [
          Positioned.fill(
            top: 4, bottom: 19,
            child: Center(child: SizedBox.square(dimension: 28,
                child: FittedBox(child: NovelQuickItemIcon(item: item)))),
          ),
          Positioned(left: 2, right: 2, bottom: 4,
            child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 10, height: 1.15, fontWeight: FontWeight.w500, color: ink))),
          if (item.quantity > 1)
            Positioned(right: 4, top: 3, child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 44),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text('${item.quantity}',
                style: const TextStyle(fontSize: 10, height: 1.1,
                    color: Color(0xFF526258), fontWeight: FontWeight.w600))))),
        ]),
      ),
    );
  }
}

class NovelQuickItemIcon extends StatelessWidget {
  const NovelQuickItemIcon({super.key,required this.item});
  final NovelInventoryItem item;
  @override
  Widget build(BuildContext context) {
    final fallback = SizedBox(width: 34, height: 38,
      child: Center(child: Stack(alignment: Alignment.center, children: [
        Text('?', style: TextStyle(fontSize: 34, height: 1, fontWeight: FontWeight.w800,
          foreground: Paint()..style = PaintingStyle.stroke..strokeWidth = 2.4..color = Colors.white,
          shadows: const [Shadow(color: Color(0x44000000), blurRadius: 3, offset: Offset(0, 1))])),
        const Text('?', style: TextStyle(fontSize: 34, height: 1, fontWeight: FontWeight.w800, color: Color(0xFF69A986))),
      ])));
    final source=item.visualAsset;
    if(source.startsWith(ItemModelRaster.prefix)) return ItemModelIcon(source:source,width:30,height:30,fallback:fallback);
    if(source.startsWith('assets/')) return Image.asset(source,width:30,height:30,fit:BoxFit.contain,errorBuilder:(_,__,___)=>fallback);
    if(source.startsWith('https://') || source.startsWith('http://')) return Image.network(source,width:30,height:30,fit:BoxFit.contain,errorBuilder:(_,__,___)=>fallback);
    return fallback;
  }
}

class NovelItemPlacementTarget extends StatelessWidget {
  const NovelItemPlacementTarget({super.key,required this.child,required this.canPlace,
    required this.onPlaced,this.onInvalid,this.enabled=true});
  final VoidCallback? onInvalid;
  final Widget child;
  final bool enabled;
  final bool Function(Offset) canPlace;
  final void Function(NovelInventoryItem,Offset) onPlaced;
  bool _valid(DragTargetDetails<NovelInventoryItem> d) => enabled && d.data.canPlaceInScene && canPlace(d.offset);
  @override
  Widget build(BuildContext context) => DragTarget<NovelInventoryItem>(
    // Keep tracking the pointer inside the scene, even across invalid terrain.
    onWillAcceptWithDetails:(d) {
      novelSetItemDropValidity(_valid(d));
      return enabled && d.data.canPlaceInScene;
    },
    onMove:(d) => novelSetItemDropValidity(_valid(d)),
    onLeave:(_) => novelSetItemDropValidity(false),
    onAcceptWithDetails:(d) { if (_valid(d)) { onPlaced(d.data,d.offset); } else { onInvalid?.call(); } },
    builder:(_,__,___) => child,
  );
}

class NovelItemReferenceTarget extends StatelessWidget {
  const NovelItemReferenceTarget({super.key,required this.child,required this.onReferenced,this.enabled=true});
  final Widget child;
  final ValueChanged<NovelInventoryItem> onReferenced;
  final bool enabled;
  @override
  Widget build(BuildContext context) => DragTarget<NovelInventoryItem>(
    onWillAcceptWithDetails:(d) {
      final valid=enabled && d.data.canPlaceInScene;
      novelSetItemDropValidity(valid);
      return valid;
    },
    onMove:(_) => novelSetItemDropValidity(enabled),
    onLeave:(_) => novelSetItemDropValidity(false),
    onAcceptWithDetails:(d) => onReferenced(d.data),
    builder:(context,candidates,rejected) => DecoratedBox(
      position:DecorationPosition.foreground,
      decoration:BoxDecoration(borderRadius:BorderRadius.circular(24),
        border:Border.all(color:candidates.isEmpty ? Colors.transparent : const Color(0xCCB1E8C7),width:1.5)),
      child:child),
  );
}

class NovelItemDragGuide extends StatelessWidget {
  const NovelItemDragGuide({super.key});
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child:LayoutBuilder(builder:(context,constraints) => ValueListenableBuilder<NovelItemDragPath?>(
      valueListenable:novelItemDragPath,
      builder:(context,path,_) {
        final box=context.findRenderObject() as RenderBox?;
        if (path == null || box == null) return const SizedBox.expand();
        return CustomPaint(size:Size.infinite,painter:_NovelItemDragPainter(
          box.globalToLocal(path.origin),box.globalToLocal(path.pointer),path.canDrop));
      },
    )),
  );
}

class _NovelItemDragPainter extends CustomPainter {
  _NovelItemDragPainter(this.origin,this.pointer,this.canDrop);
  final Offset origin;
  final Offset pointer;
  final bool canDrop;
  @override
  void paint(Canvas canvas,Size size) {
    final outline=Paint()..color=const Color(0x99FFFFFF)..strokeWidth=3..strokeCap=StrokeCap.round;
    final accent=canDrop ? const Color(0xFF88CBA5) : const Color(0xFFE67676);
    final inner=Paint()..color=accent..strokeWidth=1.5..strokeCap=StrokeCap.round;
    canvas.drawLine(origin,pointer,outline);
    canvas.drawLine(origin,pointer,inner);
    canvas.drawCircle(origin,3,inner);
    canvas.drawCircle(pointer,10,Paint()..color=accent.withValues(alpha:.18));
    canvas.drawCircle(pointer,10,Paint()..color=accent..style=PaintingStyle.stroke..strokeWidth=2);
  }
  @override
  bool shouldRepaint(covariant _NovelItemDragPainter old) => old.origin!=origin || old.pointer!=pointer || old.canDrop!=canDrop;
}

class NovelItemCancelTarget extends StatelessWidget {
  const NovelItemCancelTarget({super.key});
  @override
  Widget build(BuildContext context) => DragTarget<NovelInventoryItem>(
    onWillAcceptWithDetails:(_) { novelSetItemDropValidity(false); return true; },
    onMove:(_) => novelSetItemDropValidity(false),
    onAcceptWithDetails:(_) {},
    builder: (context, candidates, rejected) => AnimatedContainer(
      duration: const Duration(milliseconds: 100),
      alignment: Alignment.center,
      constraints: const BoxConstraints(minWidth: 120, minHeight: 56),
      decoration: BoxDecoration(
        color: candidates.isEmpty ? const Color(0xEDF7FAF8) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 10)],
      ),
      child: Text(candidates.isEmpty ? '拖回取消' : '松开取消',
          style: const TextStyle(color: Color(0xFF486557), fontSize: 13, fontWeight: FontWeight.w600)),
    ),
  );
}

class _NovelActorActionButton extends StatelessWidget {
  const _NovelActorActionButton({required this.label,required this.value,required this.icon,required this.onSelected});
  final String label;
  final String value;
  final IconData icon;
  final ValueChanged<String> onSelected;
  @override
  Widget build(BuildContext context) => MouseRegion(cursor:SystemMouseCursors.click,
    child:Semantics(button:true,label:label,child:GestureDetector(
      behavior:HitTestBehavior.opaque,onTap:()=>onSelected(value),
      child:Row(mainAxisSize:MainAxisSize.min,children:[
        Material(color:Colors.white,shape:const CircleBorder(),elevation:3,shadowColor:Colors.black26,
          child:SizedBox.square(dimension:38,child:Icon(icon,size:21,color:NovelPalette.accent))),
        const SizedBox(width:7),
        Text(label,style:const TextStyle(color:Colors.white,fontSize:12,fontWeight:FontWeight.w800,
          shadows:[Shadow(color:Colors.black87,blurRadius:4)])),
      ]))));
}

class NovelSubtaskHud extends StatelessWidget {
  const NovelSubtaskHud({super.key, required this.tasks});
  final List<JsonMap> tasks;

  @override
  Widget build(BuildContext context) {
    final active = tasks.where((row) => row['status'] != 'completed').take(2).toSet();
    return IgnorePointer(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: math.min(340, MediaQuery.sizeOf(context).width * .5)),
        child: Padding(
          padding: EdgeInsets.only(
            left: NovelViewportMetrics.of(context).compactChrome ? 28 : 35,
            top: 3,
          ),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
            children: [for (final task in tasks.where((t) => t['status'] == 'completed' || active.contains(t)))
              _NovelSubtaskRow(key: ValueKey(task['id']), task: task)],
          ),
        ),
      ),
    );
  }
}

class _NovelSubtaskRow extends StatefulWidget {
  const _NovelSubtaskRow({super.key, required this.task});
  final JsonMap task;
  @override
  State<_NovelSubtaskRow> createState() => _NovelSubtaskRowState();
}

class _NovelSubtaskRowState extends State<_NovelSubtaskRow> {
  Timer? _hold;
  Timer? _collapse;
  late bool _visible;
  late bool _expanded;
  bool get _completed => widget.task['status'] == 'completed';

  @override
  void initState() {
    super.initState();
    // Loading an old completion never replays its reward animation.
    _visible = _expanded = !_completed;
  }

  @override
  void didUpdateWidget(covariant _NovelSubtaskRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_completed && oldWidget.task['status'] != 'completed') {
      _visible = _expanded = true;
      _hold?.cancel();
      _collapse?.cancel();
      _hold = Timer(const Duration(seconds: 2), () {
        if (!mounted) return;
        setState(() => _visible = false);
        _collapse = Timer(const Duration(milliseconds: 260), () {
          if (mounted) setState(() => _expanded = false);
        });
      });
    } else if (!_completed) {
      _hold?.cancel();
      _collapse?.cancel();
      _visible = _expanded = true;
    }
  }

  @override
  void dispose() {
    _hold?.cancel();
    _collapse?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedSize(
    duration: const Duration(milliseconds: 260), alignment: Alignment.topLeft,
    child: !_expanded ? const SizedBox.shrink() : AnimatedOpacity(
      duration: const Duration(milliseconds: 240), opacity: _visible ? 1 : 0,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(child: Text(stringValue(widget.task['title']), maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700,
              color: _completed ? const Color(0xFFA9EAB9) : Colors.white.withValues(alpha: .92),
              shadows: const [Shadow(color: Colors.black87, blurRadius: 4, offset: Offset(0, 1))]))),
          const SizedBox(width: 8),
          if (_completed) ...[
            const Text('+5', style: TextStyle(color: Color(0xFFA9EAB9), fontSize: 11, fontWeight: FontWeight.w800)),
            const SizedBox(width: 4),
            const Icon(Icons.check_circle_rounded, color: Color(0xFF65D98A), size: 17),
          ],
        ]),
      ),
    ),
  );
}

class NovelGoalHud extends StatefulWidget {
  const NovelGoalHud({
    super.key,
    required this.text,
    this.feedbackEvent,
    this.onTap,
  });

  final String text;
  final NovelHudEvent? feedbackEvent;
  final VoidCallback? onTap;

  @override
  State<NovelGoalHud> createState() => _NovelGoalHudState();
}

class _NovelGoalHudState extends State<NovelGoalHud> {
  String _displayText = '';
  String _status = 'normal';
  bool _visible = false;
  double _scale = 1;
  int _lastFeedbackId = -1;
  int _animationToken = 0;

  @override
  void initState() {
    super.initState();
    _displayText = widget.text.trim();
    _visible = _displayText.isNotEmpty;
  }

  bool _isGoalFeedback(NovelHudEvent? event) {
    return event != null &&
        (event.kind == 'goal_completed' || event.kind == 'goal_failed');
  }

  @override
  void didUpdateWidget(covariant NovelGoalHud oldWidget) {
    super.didUpdateWidget(oldWidget);

    final event = widget.feedbackEvent;
    if (_isGoalFeedback(event) && event!.id != _lastFeedbackId) {
      _lastFeedbackId = event.id;
      unawaited(_playGoalFeedback(event));
      return;
    }

    final next = widget.text.trim();
    if (_status == 'normal' && next != _displayText) {
      unawaited(_swapGoal());
    }
  }

  Future<void> _swapGoal() async {
    final token = ++_animationToken;

    if (_displayText.isNotEmpty) {
      setState(() {
        _visible = false;
        _scale = 1;
      });
      await Future<void>.delayed(const Duration(milliseconds: 190));
      if (!mounted || token != _animationToken) return;
    }

    final next = widget.text.trim();
    setState(() {
      _status = 'normal';
      _displayText = next;
      _visible = next.isNotEmpty;
      _scale = 1;
    });
  }

  Future<void> _playGoalFeedback(NovelHudEvent event) async {
    final token = ++_animationToken;
    final feedbackText = event.detail.trim().isNotEmpty
        ? event.detail.trim()
        : (_displayText.isNotEmpty ? _displayText : widget.text.trim());

    setState(() {
      _status = event.kind == 'goal_failed' ? 'failed' : 'completed';
      _displayText = feedbackText;
      _visible = feedbackText.isNotEmpty;
      _scale = 1.15; // ⬅️ 从 1.045 改为 1.15，放大冲击力
    });

    await Future<void>.delayed(const Duration(milliseconds: 300)); // ⬅️ 从 220 延长到 300 毫秒
    if (!mounted || token != _animationToken) return;
    setState(() => _scale = 1);

    // 延长成功/失败状态的停留时间，让玩家有充足时间看清楚左上角的变化
    await Future<void>.delayed(const Duration(milliseconds: 1400)); // ⬅️ 从 650 延长到 1400 毫秒
    if (!mounted || token != _animationToken) return;
    setState(() => _visible = false);

    await Future<void>.delayed(const Duration(milliseconds: 270));
    if (!mounted || token != _animationToken) return;

    final next = widget.text.trim();
    setState(() {
      _status = 'normal';
      _displayText = next;
      _visible = next.isNotEmpty;
      _scale = 1;
    });
  }

  @override
  void dispose() {
    _animationToken++;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final compact = NovelViewportMetrics.of(context).compactChrome;
    final completed = _status == 'completed';
    final failed = _status == 'failed';
    final maxGoalWidth = math.min(
      compact ? 286.0 : 372.0,
      media.size.width * .5,
    );

    final feedbackLabel = completed ? '目标完成' : '目标失败';
    final feedbackAccent = failed ? NovelPalette.danger : NovelPalette.accent;
    final feedbackIcon = failed ? Icons.close_rounded : Icons.check_rounded;
    const activeGoalGold = Color(0xFFF1C36A);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxGoalWidth),
        child: Padding(
          padding: EdgeInsets.only(left: compact ? 10 : 14),
          child: AnimatedOpacity(
            opacity: _visible ? 1 : 0,
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            child: AnimatedScale(
              scale: _scale,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.centerLeft,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (completed || failed) ...<Widget>[
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          feedbackIcon,
                          size: compact ? 13 : 14,
                          color: feedbackAccent,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          feedbackLabel,
                          style: TextStyle(
                            color: feedbackAccent,
                            fontFamily: 'YoranUI', fontFamilyFallback: const ['YoranSC'],
                            fontSize: compact ? 9.2 : 9.6,
                            height: 1,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.15,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                  ],
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      if (!completed && !failed) ...<Widget>[
                        SizedBox(
                          width: compact ? 12 : 14,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 1.2),
                            child: Text(
                              '✦',
                              style: TextStyle(
                                color: activeGoalGold,
                                fontSize: compact ? 10.8 : 11.6,
                                height: 1.25,
                                fontWeight: FontWeight.w800,
                                shadows: const <Shadow>[
                                  Shadow(
                                    color: Color(0xB8F1C36A),
                                    blurRadius: 7,
                                  ),
                                  Shadow(
                                    color: Color(0x66FFE7A1),
                                    blurRadius: 13,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        SizedBox(width: compact ? 6 : 7),
                      ],
                      Flexible(
                        child: Text(
                          _displayText + (widget.onTap != null && !completed && !failed ? '  ⓘ' : ''),
                          maxLines: 1,
                          softWrap: true,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.left,
                          style: TextStyle(
                            color: Colors.white.withOpacity(
                              completed || failed ? .86 : .94,
                            ),
                            fontFamily: 'YoranUI', fontFamilyFallback: const ['YoranSC'],
                            fontSize: compact ? 11.4 : 12.0,
                            height: 1.42,
                            fontWeight: FontWeight.w600,
                            letterSpacing: .12,
                            shadows: const <Shadow>[
                              Shadow(
                                color: Color(0xB0000000),
                                blurRadius: 5,
                                offset: Offset(0, 1),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class NovelLocationHud extends StatelessWidget {
  const NovelLocationHud({
    super.key,
    required this.title,
    this.subtitle = '',
    this.dayLabel = '',
    this.onTap,
    this.loading = false,
    this.showMapGlyph = false,
  });

  final String title;

  /// 兼容旧调用参数；地点栏只显示 title，不再绘制所属大区域副标题。
  final String subtitle;

  /// 兼容上一版热重载结构保留；当前不参与地点 HUD 绘制。
  /// 竖屏已恢复旧版布局，故事时间由剧情页面右侧时间戳展示。
  final String dayLabel;

  final VoidCallback? onTap;
  final bool loading;
  final bool showMapGlyph;

  @override
  Widget build(BuildContext context) {
    final sceneTitle = title.trim();
    if (sceneTitle.isEmpty) {
      return const SizedBox.shrink();
    }

    final compact = NovelViewportMetrics.of(context).compactChrome;
    final maxWidth = compact ? 286.0 : 372.0;

    final content = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          compact ? 8 : 10,
          compact ? 6 : 7,
          compact ? 16 : 20,
          compact ? 6 : 7,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        '当前位置',
                        style: TextStyle(
                          color: Colors.white.withOpacity(.46),
                          fontSize: compact ? 8.0 : 8.4,
                          height: 1,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 1.35,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Container(
                        width: compact ? 54 : 72,
                        height: .7,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: <Color>[
                              Colors.white.withOpacity(.34),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    sceneTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withOpacity(.97),
                      fontFamily: 'YoranUI', fontFamilyFallback: const ['YoranSC'],
                      fontSize: compact ? 14.6 : 15.6,
                      height: 1.08,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.10,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    // 这里只展示场景名称，不再承担世界地图入口。
    // onTap / showMapGlyph 保留为兼容参数，避免旧调用处编译报错。
    return Semantics(
      label: '当前位置$sceneTitle',
      child: content,
    );
  }
}

class NovelHudIconButton extends StatelessWidget {
  const NovelHudIconButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.assetPath = '',
    this.size = 20,
    this.dimension = 38,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final String assetPath;
  final double size;
  final double dimension;

  Widget _fallbackIcon() {
    return Icon(
      icon,
      size: size,
      color: Colors.white,
      shadows: const <Shadow>[
        Shadow(color: Color(0xAA000000), blurRadius: 8),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cleanAssetPath = assetPath.trim();
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            width: dimension,
            height: dimension,
            child: Center(
              child: cleanAssetPath.isEmpty
                  ? _fallbackIcon()
                  : Image.asset(
                      cleanAssetPath,
                      width: size,
                      height: size,
                      fit: BoxFit.contain,
                      color: Colors.white,
                      colorBlendMode: BlendMode.srcIn,
                      filterQuality: FilterQuality.high,
                      gaplessPlayback: true,
                      errorBuilder: (_, __, ___) => _fallbackIcon(),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}



class _ConditionAvatar extends StatelessWidget {
  const _ConditionAvatar({
    required this.avatarUrl,
    required this.portraitUrl,
    required this.gender,
    this.size = 38,
  });

  final String avatarUrl;
  final String portraitUrl;
  final String gender;
  final double size;

  bool get _isFemale {
    final value = gender.trim().toLowerCase();
    return value == 'female' ||
        value == 'female_user' ||
        value == 'woman' ||
        value == 'girl' ||
        value == '\u5973' ||
        value == '\u5973\u6027';
  }

  @override
  Widget build(BuildContext context) {
    final fallbackAsset = _isFemale
        ? 'assets/images/female.webp'
        : 'assets/images/male.webp';

    final avatar = avatarUrl.trim();
    final portrait = portraitUrl.trim();

    // Image generation can intentionally reuse portraitUrl as avatarUrl when
    // no separately cropped avatar exists. Treat an identical URL as portrait
    // content instead of pretending it is a face avatar.
    final hasIndependentAvatar =
        avatar.isNotEmpty && (portrait.isEmpty || avatar != portrait);
    final showingPortrait = !hasIndependentAvatar && portrait.isNotEmpty;
    final artworkUrl = hasIndependentAvatar
        ? avatar
        : (portrait.isNotEmpty ? portrait : avatar);

    Widget artwork = NovelArtwork(
      url: artworkUrl,
      assetCandidates: <String>[fallbackAsset],
      fit: showingPortrait ? BoxFit.fitHeight : BoxFit.contain,
      alignment: showingPortrait ? Alignment.topCenter : Alignment.center,
      fallbackText: '',
      filterQuality: showingPortrait ? FilterQuality.high : FilterQuality.medium,
    );

    if (showingPortrait) {
      // Frame the top quarter by body height, independent of sleeve width.
      artwork = Padding(
        padding: EdgeInsets.only(top: size * .075),
        child: FractionallySizedBox(
          heightFactor: 4.45,
          alignment: Alignment.topCenter,
          child: artwork,
        ),
      );
    }

    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white.withOpacity(.16),
            width: .7,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(.7),
          child: ClipOval(child: artwork),
        ),
      ),
    );
  }
}

/// 剧情舞台立绘的克制微动态。
///
/// 单张静态立绘不适合模拟复杂的眨眼或嘴型，否则很容易产生整张图片
/// 被拉扯的廉价感。这里仅做视觉小说常见的三种整体运动：
/// 1. 很慢、幅度极小的待机呼吸；
/// 2. 对白真正开始时的一次轻微前倾；
/// 3. 动画结束后准确回到原位，避免人物持续漂浮。
class NovelActionRail extends StatelessWidget {
  const NovelActionRail({
    super.key,
    required this.onStore,
    required this.onInventory,
    required this.onCharacters,
    required this.onJourney,
  });

  final VoidCallback onStore;
  final VoidCallback onInventory;
  final VoidCallback onCharacters;
  final VoidCallback onJourney;

  @override
  Widget build(BuildContext context) {
    return _GlassSurface(
        radius: 14,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
            Tooltip(
              message: '积分兑换',
              child: InkResponse(
                onTap: onStore,
                radius: 24,
                child: SizedBox(
                  width: 43, 
                  height: 42, 
                  child: Center(
                    child: Image.asset(
                      'assets/images/xing.webp', 
                      width: 19, 
                      height: 19,
                    ),
                  ),
                ),
              ),
            ),
            _RailButton(icon: Icons.inventory_2_outlined, label: '背包', onTap: onInventory),
            _RailButton(icon: Icons.people_outline_rounded, label: '人物', onTap: onCharacters),
            _RailButton(icon: Icons.menu_book_outlined, label: '旅程', onTap: onJourney),
          ]),
        ));
  }
}


class NovelArchiveRail extends StatelessWidget {
  const NovelArchiveRail({
    super.key,
    required this.onCharacters,
    required this.onJourney,
    required this.onInventory,
    // 兼容旧调用；“世界”入口已统一交给 NovelSideArchiveBar，避免重复显示。
    this.onWorld,
  });

  final VoidCallback onCharacters;
  final VoidCallback onJourney;
  final VoidCallback onInventory;
  final VoidCallback? onWorld;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 390;

    // 右下角按钮统一放在一整片“可读性区域”上，而不是给每个按钮单独加黑底。
    // 遮罩在按钮区域内保持足够深，向左、向上同时羽化到完全透明；
    // 这样浅色剧情背景下白色 PNG 也能稳定看清，同时不会出现卡片边框。
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.centerRight,
      children: <Widget>[
        Positioned(
          left: compact ? -112 : -138,
          right: compact ? -30 : -38,
          top: compact ? -46 : -58,
          bottom: compact ? -34 : -44,
          child: const IgnorePointer(
            child: CustomPaint(
              painter: _BottomRightReadabilityMaskPainter(),
              child: SizedBox.expand(),
            ),
          ),
        ),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            _AlwaysWhiteStoryImageAction(
              asset: 'assets/images/relation.webp',
              label: '人物',
              compact: compact,
              onTap: onCharacters,
            ),
            // 暂时隐藏「经历」入口：
            // SizedBox(height: compact ? 5 : 7),
            // _AlwaysWhiteStoryImageAction(
            //   asset: 'assets/images/journey.webp',
            //   label: '经历',
            //   compact: compact,
            //   onTap: onJourney,
            // ),
            SizedBox(height: compact ? 5 : 7),
            _AlwaysWhiteStoryImageAction(
              asset: 'assets/images/inventory.webp',
              label: '背包',
              compact: compact,
              onTap: onInventory,
            ),
          ],
        ),
      ],
    );
  }
}

/// 右下角 HUD 的二维羽化暗场。
///
/// 先铺一层较深的黑，再分别用纵向、横向 alpha 渐变相乘：
/// 按钮所在的右下区域保持稳定暗度，左边和上边自然消失，没有可见矩形边缘。
class _BottomRightReadabilityMaskPainter extends CustomPainter {
  const _BottomRightReadabilityMaskPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.saveLayer(bounds, Paint());

    canvas.drawRect(
      bounds,
      Paint()..color = const Color(0xC7080A0E),
    );

    // 向上羽化：真正的按钮区域仍保持较深，只在区域上沿快速而柔和地消失。
    canvas.drawRect(
      bounds,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            Color(0x00FFFFFF),
            Color(0x48FFFFFF),
            Color(0xD8FFFFFF),
            Color(0xFFFFFFFF),
          ],
          stops: <double>[0, .15, .34, .62],
        ).createShader(bounds),
    );

    // 向左羽化：让遮罩像环境暗部一样融进画面，而不是一块黑色矩形。
    canvas.drawRect(
      bounds,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: <Color>[
            Color(0x00FFFFFF),
            Color(0x2AFFFFFF),
            Color(0xC8FFFFFF),
            Color(0xFFFFFFFF),
          ],
          stops: <double>[0, .20, .52, .76],
        ).createShader(bounds),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BottomRightReadabilityMaskPainter oldDelegate) =>
      false;
}

/// 固定白色的剧情入口按钮。
/// 不读取任何“激活 / 未激活”视觉状态：PNG、文字始终按 100% 白色绘制。
class _AlwaysWhiteStoryImageAction extends StatelessWidget {
  const _AlwaysWhiteStoryImageAction({
    required this.asset,
    required this.label,
    required this.compact,
    required this.onTap,
  });

  final String asset;
  final String label;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final iconSize = compact ? 25.0 : 28.0;
    final width = compact ? 48.0 : 54.0;
    final height = compact ? 48.0 : 54.0;

    return Tooltip(
      message: label,
      child: Material(
        color: Colors.transparent,
        child: InkResponse(
          onTap: onTap,
          radius: compact ? 27 : 30,
          splashColor: Colors.white.withOpacity(.08),
          highlightColor: Colors.white.withOpacity(.04),
          child: SizedBox(
            width: width,
            height: height,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Image.asset(
                  asset,
                  width: iconSize,
                  height: iconSize,
                  fit: BoxFit.contain,
                  color: Colors.white,
                  colorBlendMode: BlendMode.srcIn,
                  filterQuality: FilterQuality.high,
                  gaplessPlayback: true,
                ),
                SizedBox(height: compact ? 2 : 3),
                Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: compact ? 9.0 : 9.6,
                    height: 1,
                    fontWeight: FontWeight.w700,
                    letterSpacing: .45,
                    shadows: const <Shadow>[
                      Shadow(
                        color: Color(0xE0000000),
                        blurRadius: 6,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class NovelScoreChip extends StatefulWidget {
  const NovelScoreChip({
    super.key,
    required this.score,
    this.onTap,
    this.compact = false,
  });

  final NovelScore score;
  final VoidCallback? onTap;
  final bool compact;

  @override
  State<NovelScoreChip> createState() => _NovelScoreChipState();
}

class _NovelScoreChipState extends State<NovelScoreChip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 760),
    );
    _scale = TweenSequence<double>(<TweenSequenceItem<double>>[
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 1, end: 1.28)
            .chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 34,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 1.28, end: 1)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 66,
      ),
    ]).animate(_controller);

    // 积分条重新挂载时如果仍带着 delta，也补播一次原位变化。
    if (widget.score.delta != 0) {
      _controller.forward();
    }
  }

  @override
  void didUpdateWidget(covariant NovelScoreChip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.score.total != oldWidget.score.total) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final animating = _controller.isAnimating;

        return Transform.scale(
          scale: animating ? _scale.value : 1,
          alignment: Alignment.centerRight,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: widget.onTap,
              borderRadius: BorderRadius.circular(20),
              splashColor: Colors.white.withOpacity(.04),
              highlightColor: Colors.white.withOpacity(.02),
              child: Container(
                // 极简风的微透玻璃底，不再死黑
                margin: EdgeInsets.symmetric(
                  horizontal: widget.compact ? 2 : 4,
                  vertical: widget.compact ? 4 : 5,
                ),
                padding: EdgeInsets.fromLTRB(
                  widget.compact ? 3 : 4,
                  3,
                  widget.compact ? 5 : 6,
                  3,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(.18), // 非常清透的底色，若隐若现
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Colors.white.withOpacity(.12), // 极细的微白高光边，模拟玻璃折射
                    width: 0.5,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    // 只增加横向占位，把星币完整收回玻璃条左边界以内。
                    // 高度仍保持原来的 17 / 19，不改变外层玻璃条高度。
                    SizedBox(
                      width: widget.compact ? 31.0 : 34.0,
                      height: widget.compact ? 17.0 : 19.0,
                      child: OverflowBox(
                        alignment: Alignment.center,
                        minWidth: 0,
                        minHeight: 0,
                        maxWidth: widget.compact ? 34.0 : 37.0,
                        maxHeight: 40,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: animating
                              ? (widget.compact ? 34.0 : 37.0)
                              : (widget.compact ? 31.0 : 34.0),
                          height: animating
                              ? (widget.compact ? 34.0 : 37.0)
                              : (widget.compact ? 31.0 : 34.0),
                          child: Image.asset(
                            'assets/images/xing.webp',
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(width: 3),

                    // 2. 纯白极简字体，去掉所有浮夸的颜色和阴影
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: ScaleTransition(
                          scale: Tween<double>(begin: .86, end: 1).animate(animation),
                          child: child,
                        ),
                      ),
                      child: Text(
                        '${widget.score.total}',
                        key: ValueKey<int>(widget.score.total),
                        style: TextStyle(
                          color: Colors.white.withOpacity(.92), // 纯净的白色
                          fontSize: animating
                              ? (widget.compact ? 13.2 : 14.5)
                              : (widget.compact ? 12.6 : 14),
                          height: 1.1,
                          fontWeight: FontWeight.w600, // 字重调得秀气一点
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class NovelTaskBadge extends StatelessWidget {
  const NovelTaskBadge({
    super.key,
    required this.task,
    required this.completed,
  });

  final NovelTask? task;
  final bool completed;

  @override
  Widget build(BuildContext context) {
    final text = completed ? '任务完成' : task?.display ?? '';
    if (text.isEmpty) return const SizedBox.shrink();
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 420),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(position: Tween<Offset>(begin: const Offset(-.08, 0), end: Offset.zero).animate(animation), child: child),
      ),
      child: Container(
        key: ValueKey<String>('$completed|$text'),
        constraints: const BoxConstraints(maxWidth: 250),
        padding: const EdgeInsets.fromLTRB(9, 7, 12, 7),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(.22),
          borderRadius: BorderRadius.circular(5),
          border: Border(left: BorderSide(color: completed ? Colors.white24 : const Color(0xFFF1C36A), width: 2)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
          Text(completed ? '✓' : '✦', style: TextStyle(color: completed ? Colors.white30 : const Color(0xFFF1C36A), fontSize: 11, fontWeight: FontWeight.w800)),
          const SizedBox(width: 7),
          Flexible(
              child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: completed ? Colors.white38 : Colors.white.withOpacity(.84), fontSize: 10.5, height: 1.2, fontWeight: FontWeight.w600, decoration: completed ? TextDecoration.lineThrough : TextDecoration.none),
          )),
        ]),
      ),
    );
  }
}

class NovelHudEventOverlay extends StatefulWidget {
  const NovelHudEventOverlay({
    super.key,
    required this.event,
  });

  final NovelHudEvent event;

  @override
  State<NovelHudEventOverlay> createState() => _NovelHudEventOverlayState();
}

class _NovelHudEventOverlayState extends State<NovelHudEventOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<double> _slide;
  late final Animation<double> _scale;

  bool get _isGoal =>
      widget.event.kind == 'goal_completed' ||
      widget.event.kind == 'goal_failed';

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1900),
    )..forward();

    _opacity = TweenSequence<double>(<TweenSequenceItem<double>>[
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 0, end: 1)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 16,
      ),
      TweenSequenceItem<double>(
        tween: ConstantTween<double>(1),
        weight: 58,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 1, end: 0)
            .chain(CurveTween(curve: Curves.easeInCubic)),
        weight: 26,
      ),
    ]).animate(_controller);

    _slide = Tween<double>(
      begin: _isGoal ? 14 : 9,
      end: -8,
    ).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );

    _scale = TweenSequence<double>(<TweenSequenceItem<double>>[
      TweenSequenceItem<double>(
        tween: Tween<double>(
          begin: _isGoal ? .88 : .96,
          end: _isGoal ? 1.06 : 1.015,
        ).chain(CurveTween(curve: Curves.easeOutBack)),
        weight: _isGoal ? 32 : 26,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(
          begin: _isGoal ? 1.06 : 1.015,
          end: 1,
        ).chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: _isGoal ? 68 : 74,
      ),
    ]).animate(_controller);
  }

  Color get _accent {
    return switch (widget.event.tone) {
      'rose' => const Color(0xFFFF9FBA),
      'danger' => const Color(0xFFFF7A75),
      'critical' => const Color(0xFFD58AFF),
      'warning' => const Color(0xFFF2C268),
      'gold' => const Color(0xFFF0CB76),
      'violet' => const Color(0xFFC4ACE4),
      'accent' => NovelPalette.accent,
      _ => Colors.white.withOpacity(.86),
    };
  }

  IconData get _goalIcon => widget.event.kind == 'goal_failed'
      ? Icons.close_rounded
      : Icons.check_rounded;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _buildPlainFeedback(Color accent) {
    final title = widget.event.title.trim();
    final detail = widget.event.detail.trim();
    final text = <String>[
      if (title.isNotEmpty) title,
      if (detail.isNotEmpty) detail,
    ].join('  ·  ');

    return Text(
      text,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: TextStyle(
        color: widget.event.kind == 'inventory'
            ? Colors.white.withOpacity(.94)
            : accent.withOpacity(.96),
        fontSize: 11.5,
        height: 1.5,
        fontWeight: FontWeight.w700,
        letterSpacing: .35,
        shadows: const <Shadow>[
          Shadow(
            color: Color(0xF0000000),
            blurRadius: 5,
            offset: Offset(0, 2),
          ),
          Shadow(
            color: Color(0xB0000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
    );
  }

  Widget _buildGoalFeedback(Color accent) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 430),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(_goalIcon, color: accent, size: 18),
              const SizedBox(width: 7),
              Text(
                widget.event.title,
                style: TextStyle(
                  color: accent,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  shadows: const <Shadow>[
                    Shadow(
                      color: Color(0xF0000000),
                      blurRadius: 7,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (widget.event.detail.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: 5),
            Text(
              widget.event.detail,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withOpacity(.78),
                fontSize: 10.4,
                height: 1.45,
                fontWeight: FontWeight.w600,
                shadows: const <Shadow>[
                  Shadow(
                    color: Color(0xE6000000),
                    blurRadius: 6,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = _accent;

    return IgnorePointer(
      child: SafeArea(
        child: Align(
          alignment: Alignment(0, _isGoal ? -.34 : -.52),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final failed = widget.event.kind == 'goal_failed';
                final shakeX = failed
                    ? math.sin(_controller.value * math.pi * 8) *
                        (1 - _controller.value) *
                        6
                    : 0.0;

                return Opacity(
                  opacity: _opacity.value,
                  child: Transform.translate(
                    offset: Offset(shakeX, _slide.value),
                    child: Transform.scale(
                      scale: _scale.value,
                      child: _isGoal
                          ? _buildGoalFeedback(accent)
                          : _buildPlainFeedback(accent),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _HealthBar extends StatelessWidget {
  const _HealthBar({required this.progress});
  final double progress;

  Color get _healthColor {
    final p = progress.clamp(0.0, 1.0).toDouble();
    if (p <= .15) return const Color(0xFFC15CFF); // 濒危：紫红
    if (p <= .40) return const Color(0xFFEF5D5D); // 重伤：红
    if (p <= .75) return const Color(0xFFF2B648); // 受损：琥珀
    return NovelPalette.accent; // 健康：统一使用主题主色绿
  }

  @override
  Widget build(BuildContext context) {
    final p = progress.clamp(0.0, 1.0).toDouble();
    final color = _healthColor;
    return SizedBox(
        // HP 条只作为角色状态提示，不需要占据姓名下方整块宽度。
        // 68 -> 48，缩短约 29%，在手机 HUD 上更轻巧。
        width: 48,
        height: 3,
        child: Stack(alignment: Alignment.centerLeft, children: <Widget>[
          Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(color: Colors.black.withOpacity(.36), borderRadius: BorderRadius.circular(20)))),
          FractionallySizedBox(
              widthFactor: p,
              alignment: Alignment.centerLeft,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 420),
                curve: Curves.easeOutCubic,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: color.withOpacity(.72),
                      blurRadius: 10,
                      spreadRadius: .45,
                    ),
                    BoxShadow(
                      color: color.withOpacity(.28),
                      blurRadius: 18,
                      spreadRadius: .8,
                    ),
                  ],
                ),
              )),
        ]));
  }
}

class _RailButton extends StatelessWidget {
  const _RailButton({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
        message: label,
        child: InkResponse(
          onTap: onTap,
          radius: 24,
          child: SizedBox(width: 43, height: 42, child: Icon(icon, color: Colors.white, size: 19)),
        ));
  }
}

class _GlassSurface extends StatelessWidget {
  const _GlassSurface({
    required this.child,
    this.radius = 16,
    this.blur = 18,
    this.color = const Color(0x73191B19),
  });

  final Widget child;
  final double radius;
  final double blur;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: _AdaptiveBackdropBlur(
            sigma: blur,
            child: DecoratedBox(
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(radius), border: Border.all(color: Colors.white.withOpacity(.08)), boxShadow: const <BoxShadow>[BoxShadow(color: Color(0x45000000), blurRadius: 22, offset: Offset(0, 8))]),
              child: child,
            )));
  }
}
/// 选择面板 —— 去掉了闪电/体力消耗徽标，改为反光毛玻璃卡片，
/// 三个选项自然贴底部展示，标题“请做出你的选择”置于选项上方。
/// 用法：NovelChoicePanel(options: ['借势反咬…', '正大光明…', '偷看系统…'], onSelect: (text) {...})


/// Server-owned survival values, compact text beside HP.
class NovelSurvivalIndicators extends StatelessWidget {
  const NovelSurvivalIndicators({super.key, required this.state, this.compact = false});
  final JsonMap state;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final ready = state.isNotEmpty;
    final hunger = double.tryParse('${state['hunger']}') ?? 0;
    final satiety = (double.tryParse('${state['satiety']}') ?? 100-hunger).clamp(0,100);
    final water = (double.tryParse('${state['hydration']}') ?? 100).clamp(0,100);
    final energy = (double.tryParse('${state['energy']}') ?? 100).clamp(0,100);
    final thermal = state['thermal_state'];
    final effect = const {
      '寒冷':'饱食消耗 +25%', '严寒':'饱食消耗 +50% · 掉血',
      '炎热':'水分消耗 +30%', '酷热':'水分消耗 +60% · 掉血',
    }[thermal];
    final cap = (double.tryParse('${state['stamina_cap']}') ?? 100).clamp(0,100);
    final stamina = (double.tryParse('${state['stamina']}') ?? 100).clamp(0,100);
    final style = TextStyle(color:Colors.white.withOpacity(.95),fontSize:compact ? 9.5 : 10.5,
      height:1.1,fontWeight:FontWeight.w800,shadows:const [Shadow(color:Colors.black87,blurRadius:4)]);
    Widget line(String name,String value,{bool warning=false}) => Text('$name ${ready ? value : '—'}',
      style:style.copyWith(color:warning ? const Color(0xFFFFBD72) : null));

    return FittedBox(fit:BoxFit.scaleDown,alignment:Alignment.centerLeft,child:Row(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
      Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
        Tooltip(message:'基础每天消耗70% 饱食低于20%每小时扣2点健康 归零扣5点',child:line('饱食','${satiety.round()}%',warning:ready&&satiety<20)),
        const SizedBox(height:3),
        Tooltip(message:'基础每小时消耗10% 水分低于20%每小时扣3点健康 归零扣10点',child:line('水分','${water.round()}%',warning:ready&&water<20)),
      ]),
      const SizedBox(width:8),
      Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
        if (effect != null) ...[
          Tooltip(message:'$thermal · $effect',child:line('$thermal',effect,warning:true)),
          const SizedBox(height:3),
        ],
        Tooltip(message:'场景行动会降低今日体力上限，休息只能恢复到上限，睡醒后恢复至100。体力不足会减速',child:line('体力',cap<100?'${stamina.ceil()}/${cap.ceil()}':'${stamina.ceil()}%',warning:ready&&stamina<20)),
      ]),
      const SizedBox(width:8),
      Tooltip(message:'清醒24小时耗尽精力 归零每小时扣2点健康 睡眠7小时恢复全部精力',
          child:line('精力','${energy.ceil()}%',warning:ready&&energy<20)),
    ]));
  }
}


/// Small, scene-anchored actions. No panel or text card around the character.
class NovelPlayerActionButtons extends StatelessWidget {
  const NovelPlayerActionButtons({super.key, required this.resting, required this.onSelected});
  final bool resting;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    Widget action(String label,String value,IconData icon) => _NovelActorActionButton(
      label:label,value:value,icon:icon,onSelected:onSelected);
    return Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
      action(resting ? '起身' : '休息',resting ? 'stand' : 'rest',
        resting ? Icons.accessibility_new_rounded : Icons.airline_seat_legroom_reduced),
      const SizedBox(height:8),
      action('睡觉','sleep',Icons.bedtime),
    ]);
  }
}

class NovelSleepOverlay extends StatelessWidget {
  const NovelSleepOverlay({super.key,required this.visible,required this.opacity,
    required this.cancellable,required this.onCancel});
  final bool visible;
  final double opacity;
  final bool cancellable;
  final VoidCallback onCancel;
  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring:!visible,
    child:GestureDetector(behavior:HitTestBehavior.opaque,
      onTap:cancellable ? onCancel : null,
      child:Stack(fit:StackFit.expand,children:[
        AnimatedOpacity(opacity:opacity,duration:opacity > 0 ? const Duration(seconds:5) : const Duration(milliseconds:600),
          curve:Curves.easeInOut,child:const ColoredBox(color:Colors.black)),
        if (visible && cancellable)
          const Positioned(left:0,right:0,bottom:64,
            child:SafeArea(child:Text('点击画面取消睡眠',textAlign:TextAlign.center,
              style:TextStyle(color:Colors.white,fontSize:13,fontWeight:FontWeight.w700,
                shadows:[Shadow(color:Colors.black87,blurRadius:4)])))),
      ]),
    ),
  );
}
