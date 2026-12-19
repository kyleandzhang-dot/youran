part of 'novel_battle_page.dart';

class _BattleStatusBar extends StatelessWidget {
  const _BattleStatusBar({
    required this.showNumbers,
    required this.name,
    required this.portrait,
    required this.hp,
    required this.maxHp,
    required this.qi,
    required this.maxQi,
    this.alignEnd = false,
    this.enemyIndex,
    this.enemyCount = 0,
    required this.damageAnimation,
    this.healAnimation,
    this.isGuarding = false,

    // 保留旧版本字段，避免 Flutter hot reload 因 const 类字段被移除而拒绝重载。
    // 当前头像构图已统一，不再依赖该字段。
  });

  final bool showNumbers;
  final String name;
  final String portrait;
  final int hp;
  final int maxHp;
  final int qi;
  final int maxQi;
  final bool alignEnd;
  final int? enemyIndex;
  final int enemyCount;
  final Animation<double> damageAnimation;
  final Animation<double>? healAnimation;
  final bool isGuarding;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: damageAnimation,
      builder: (context, child) {
        final progress = (hp / maxHp).clamp(0.0, 1.0).toDouble();
        final qiProgress = (qi / maxQi).clamp(0.0, 1.0).toDouble();
        final sideColor = alignEnd ? _BattleColors.enemy : _BattleColors.player;
        final hpColor = progress <= .25
            ? _BattleColors.enemy
            : _BattleColors.text;

        final damageWave =
            math.sin(damageAnimation.value * math.pi * 6) *
            (1 - damageAnimation.value);
        final shakeOffset = damageWave * 3.0;
        final flashOpacity =
            (math.sin(damageAnimation.value * math.pi).clamp(0.0, 1.0) * .18)
                .toDouble();
        final avatarFallback = Center(
          child: Text(
            name.isNotEmpty ? String.fromCharCode(name.runes.first) : '?',
            style: TextStyle(
              color: sideColor,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        );

        // HUD 小头像与角色页左侧头像轨使用同一套构图：
        // 圆形裁切 + 顶部对齐 + 1.42 倍放大 + cover，只保留头肩区域。
        Widget avatarWidget = SizedBox(
          width: 42,
          height: 42,
          child: portrait.isNotEmpty
              ? ClipOval(
                  child: Transform.scale(
                    scale: 1.42,
                    alignment: Alignment.topCenter,
                    child: _BattleImage(
                      source: portrait,
                      fallback: avatarFallback,
                      logicalWidth: 42,
                      maxCacheWidth: 168,
                      fit: BoxFit.cover,
                      alignment: Alignment.topCenter,
                    ),
                  ),
                )
              : avatarFallback,
        );

        Widget infoWidget = Expanded(
          child: Column(
            crossAxisAlignment: alignEnd
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Row(
                mainAxisAlignment: alignEnd
                    ? MainAxisAlignment.end
                    : MainAxisAlignment.start,
                children: <Widget>[
                  if (!alignEnd)
                    Container(
                      width: 4,
                      height: 4,
                      margin: const EdgeInsets.only(right: 6),
                      decoration: BoxDecoration(
                        color: sideColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _BattleColors.text,
                        fontSize: 12.5,
                        height: 1,
                        fontWeight: FontWeight.w700,
                        letterSpacing: .8,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (showNumbers)
                    Text(
                      '$hp / $maxHp',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                      ),
                    ),
                  if (alignEnd)
                    Container(
                      width: 4,
                      height: 4,
                      margin: const EdgeInsets.only(left: 6),
                      decoration: BoxDecoration(
                        color: sideColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              _BattleMeter(
                value: progress,
                color: hpColor,
                reverse: alignEnd,
                height: 5,
              ),
              const SizedBox(height: 4),
              _BattleMeter(
                value: qiProgress,
                color: _BattleColors.energy,
                reverse: alignEnd,
                height: 2.5,
              ),
              if (enemyIndex != null && enemyCount > 1) ...[
                const SizedBox(height: 4),
                _EnemyRosterIndicator(
                  currentIndex: enemyIndex!,
                  count: enemyCount,
                ),
              ],
            ],
          ),
        );

        Widget content = Row(
          mainAxisAlignment: alignEnd
              ? MainAxisAlignment.end
              : MainAxisAlignment.start,
          // 右上角敌方头像在横/竖屏都隐藏；左上角玩家头像保留。
          children: alignEnd
              ? <Widget>[infoWidget]
              : <Widget>[avatarWidget, const SizedBox(width: 10), infoWidget],
        );

        if (flashOpacity > 0) {
          content = ColorFiltered(
            colorFilter: ColorFilter.mode(
              _BattleColors.enemy.withOpacity(flashOpacity),
              BlendMode.srcATop,
            ),
            child: content,
          );
        }

        return Transform.translate(
          offset: Offset(shakeOffset, 0),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
            child: content,
          ),
        );
      },
    );
  }
}

class _EnemyRosterIndicator extends StatelessWidget {
  const _EnemyRosterIndicator({
    required this.currentIndex,
    required this.count,
  });

  final int currentIndex;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List<Widget>.generate(count.clamp(0, 5).toInt(), (index) {
        final defeated = index < currentIndex;
        final current = index == currentIndex;
        return Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.skewX(-.38),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 280),
              width: 14,
              height: 5,
              decoration: BoxDecoration(
                color: defeated
                    ? const Color(0x0DFFFFFF)
                    : _BattleColors.enemy.withOpacity(current ? 1 : .62),
                border: Border.all(
                  color: defeated
                      ? const Color(0x24FFFFFF)
                      : current
                      ? const Color(0xE6FFFFFF)
                      : _BattleColors.enemy.withOpacity(.72),
                  width: current ? 1 : .7,
                ),
                borderRadius: BorderRadius.circular(5),
              ),
            ),
          ),
        );
      }),
    );
  }
}

double _mix(num from, num to, double t) =>
    from.toDouble() +
    (to.toDouble() - from.toDouble()) * t.clamp(0.0, 1.0).toDouble();

class _BattleCardHand extends StatefulWidget {
  static double spacing(bool compact) => compact ? 74 : 90;
  static double width(bool compact) => compact ? 76 : 92;

  static bool fits(int count, bool compact, double available) =>
      count <= 9 &&
      (count - 1) * spacing(compact) + width(compact) + 12 <= available;

  final bool fixedFan;
  const _BattleCardHand({
    required this.fixedFan,
    super.key,
    required this.maxQi,
    required this.skills,
    required this.cooldowns,
    required this.playerQi,
    required this.playerHp,
    required this.enabled,
    required this.selectedSkillName,
    required this.onSkillSelected,
    required this.onSkillQuickCast,
    required this.onDragStateChanged,
    this.assistReady,
    this.assistStatus,
    this.compact = false,
  });

  final int maxQi;
  final List<YoranBattleSkill> skills;
  final Map<String, int> cooldowns;
  final int playerQi;
  final int playerHp;
  final bool enabled;
  final String? selectedSkillName;
  final ValueChanged<String> onSkillSelected;
  final ValueChanged<String> onSkillQuickCast;
  final void Function(String? key, bool ready) onDragStateChanged;
  final bool Function(YoranBattleSkill)? assistReady;
  final String Function(YoranBattleSkill)? assistStatus;
  final bool compact;

  @override
  State<_BattleCardHand> createState() => _BattleCardHandState();
}

class _BattleCardHandState extends State<_BattleCardHand>
    with TickerProviderStateMixin {
  String _keyFor(YoranBattleSkill skill) =>
      widget.assistReady == null ? skill.name : skill.id;
  double get _cardSpacing => widget.fixedFan
      ? _BattleCardHand.spacing(widget.compact)
      : (widget.compact ? 58 : 86);
  double get _dragDistancePerCard => widget.compact ? 44.0 : 52.0;
  double get _maxAngle => widget.compact ? 0.24 : 0.30;
  double get _minScale => widget.compact ? 0.84 : 0.86;
  double get _cardWidth => _BattleCardHand.width(widget.compact);
  double get _cardHeight => widget.compact ? 102.0 : 124.0;

  late final AnimationController _snapController;
  bool _sliding = false;
  double _scrollPosition = 0.0;
  double _snapFrom = 0.0;
  double _snapTo = 0.0;
  Offset? _quickDragStartGlobal;
  Offset? _quickDragLatestGlobal;
  String? _activeDragSkillName;
  final _travel = ValueNotifier<Offset>(Offset.zero);
  late final _settle = AnimationController(vsync: this);
  bool _casting = false;
  bool _cancelled = false;

  void _beginDrag(YoranBattleSkill skill) {
    _snapController.stop();
    _settle.stop();
    _settle.value = 0;
    _travel.value = Offset.zero;
    setState(() {
      _casting = false;
      _activeDragSkillName = _keyFor(skill);
    });
    _ready = false;
    widget.onDragStateChanged(_keyFor(skill), false);
    unawaited(HapticFeedback.selectionClick());
  }

  void _endDrag(YoranBattleSkill skill, DraggableDetails details) {
    if (!mounted) return;
    final quick = !_cancelled && !details.wasAccepted && _shouldQuickCast();
    setState(() => _casting = details.wasAccepted || quick);
    _clearQuickDragPointer();
    widget.onDragStateChanged(null, false);
    if (quick) widget.onSkillQuickCast(_keyFor(skill));
    _settle.duration = Duration(milliseconds: _casting ? 185 : 235);
    _settle.forward(from: 0).whenCompleteOrCancel(() {
      if (mounted && _settle.isCompleted) {
        setState(() => _activeDragSkillName = null);
      }
    });
  }

  void _rememberQuickDragPointer(PointerDownEvent event) {
    _cancelled = false;
    _quickDragStartGlobal = event.position;
    _quickDragLatestGlobal = event.position;
  }

  void _updateQuickDrag(DragUpdateDetails details) {
    _quickDragLatestGlobal = details.globalPosition;
    final start = _quickDragStartGlobal;
    if (start == null || !mounted) return;
    _travel.value = details.globalPosition - start;
    final ready = _shouldQuickCast();
    if (ready != _ready) {
      _ready = ready;
      widget.onDragStateChanged(_activeDragSkillName, ready);
    }
  }

  bool _ready = false;

  bool _shouldQuickCast() {
    final start = _quickDragStartGlobal;
    final end = _quickDragLatestGlobal;
    if (start == null || end == null) return false;
    final dx = (end.dx - start.dx).abs();
    final upward = start.dy - end.dy;
    // 快捷出牌：明显向上拖出卡面后松手即可，不要求进入中央释放圈。
    // 同时保留方向判断，避免横向转手牌时误触释放。
    final threshold = widget.compact ? 34.0 : 42.0;
    return upward >= threshold && upward >= dx * .65;
  }

  void _clearQuickDragPointer() {
    _quickDragStartGlobal = null;
    _quickDragLatestGlobal = null;
  }

  @override
  void initState() {
    super.initState();
    _scrollPosition = widget.skills.isEmpty
        ? 0.0
        : (widget.skills.length - 1) / 2.0;
    _snapController =
        AnimationController(
            vsync: this,
            duration: const Duration(milliseconds: 280),
          )
          ..addListener(() {
            final t = Curves.easeOutCubic.transform(_snapController.value);
            setState(() {
              _scrollPosition = _mix(_snapFrom, _snapTo, t);
            });
          })
          ..addStatusListener((status) {
            if (status != AnimationStatus.completed) return;
            _scrollPosition = _snapTo;
          });
  }

  @override
  void didUpdateWidget(covariant _BattleCardHand oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.skills.isEmpty) {
      _snapController.stop();
      _scrollPosition = 0.0;
      return;
    }
    if (widget.skills.length != oldWidget.skills.length) {
      _snapController.stop();
      _scrollPosition = _scrollPosition
          .clamp(0.0, (widget.skills.length - 1).toDouble())
          .toDouble();
    }
  }

  @override
  void dispose() {
    _settle.dispose();
    _travel.dispose();
    _snapController.dispose();
    super.dispose();
  }

  double _clampPosition(double value) {
    if (widget.skills.length <= 1) return 0.0;
    return value.clamp(0.0, (widget.skills.length - 1).toDouble()).toDouble();
  }

  void nextSkill() {
    if (!widget.enabled || widget.skills.isEmpty) return;
    final next = (_scrollPosition.round() + 1) % widget.skills.length;
    _animateToCard(next.toDouble(), selectCentered: true);
  }

  void _selectCard(YoranBattleSkill skill, int index) {
    widget.onSkillSelected(_keyFor(skill));
    if (!widget.fixedFan) _animateToCard(index.toDouble());
  }

  void _animateToCard(double target, {bool selectCentered = false}) {
    final next = _clampPosition(target.roundToDouble());
    if (selectCentered && widget.skills.isNotEmpty) {
      final index = next.round().clamp(0, widget.skills.length - 1).toInt();
      final skill = widget.skills[index];
      if (widget.selectedSkillName != _keyFor(skill)) {
        widget.onSkillSelected(_keyFor(skill));
      }
    }

    if ((_scrollPosition - next).abs() < 0.001) {
      if (mounted) setState(() => _scrollPosition = next);
      return;
    }

    _snapController.stop();
    _snapFrom = _scrollPosition;
    _snapTo = next;

    final distance = (_snapTo - _snapFrom).abs();
    _snapController.duration = Duration(
      milliseconds: (220 + distance * 55).clamp(220, 380).round(),
    );
    _snapController.forward(from: 0.0);
  }

  double get _centerIndex =>
      widget.fixedFan ? (widget.skills.length - 1) / 2 : _scrollPosition;

  int _indexForTap(Offset localPosition, double handWidth) {
    if (widget.skills.length <= 1) return 0;
    final centerX = handWidth / 2;
    final relative = (localPosition.dx - centerX) / _cardSpacing;
    return (_centerIndex + relative)
        .round()
        .clamp(0, widget.skills.length - 1)
        .toInt();
  }

  void _handleTap(TapUpDetails details, double handWidth) {
    if (!widget.enabled || widget.skills.isEmpty) return;
    final size = context.size;
    if (size == null ||
        details.localPosition.dy <
            size.height - _cardHeight - (widget.compact ? 12 : 24))
      return;
    final index = _indexForTap(details.localPosition, handWidth);
    final center = handWidth / 2 + (index - _centerIndex) * _cardSpacing;
    if ((details.localPosition.dx - center).abs() > _cardWidth / 2) return;
    final skill = widget.skills[index];
    if (widget.selectedSkillName == _keyFor(skill)) {
      widget.onSkillQuickCast(_keyFor(skill));
    } else {
      _selectCard(skill, index);
    }
  }

  @override
  Widget build(BuildContext context) {
    final int count = widget.skills.length;
    if (count == 0) return const SizedBox.shrink();

    // 越靠近轮盘中心的卡越后绘制；选中卡永远最后绘制，避免被遮挡。
    // 手牌只构建中心附近的卡。远处卡片本来就在屏幕外，继续构建只会
    // 增加手机浏览器的布局与图层压力。
    final List<int> drawOrder = List<int>.generate(count, (i) => i)
        .where((index) {
          final selected =
              _keyFor(widget.skills[index]) == widget.selectedSkillName;
          return selected || (index - _centerIndex).abs() <= 4.0;
        })
        .toList(growable: false);
    drawOrder.sort((a, b) {
      final aMoving = _keyFor(widget.skills[a]) == _activeDragSkillName;
      final bMoving = _keyFor(widget.skills[b]) == _activeDragSkillName;
      if (aMoving != bMoving) return aMoving ? 1 : -1;
      final aSelected = _keyFor(widget.skills[a]) == widget.selectedSkillName;
      final bSelected = _keyFor(widget.skills[b]) == widget.selectedSkillName;
      if (aSelected != bSelected) return aSelected ? 1 : -1;
      final aDistance = (a - _centerIndex).abs();
      final bDistance = (b - _centerIndex).abs();
      return bDistance.compareTo(aDistance);
    });

    return LayoutBuilder(
      builder: (context, constraints) {
        final handWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;

        // 视觉层和手势层彻底分开：卡片可以互相重叠，但每个技能拥有独立的
        // 拖拽槽位。这样侧边露出的卡不会再被中央卡的矩形 hitbox 抢走。
        final visualCards = <Widget>[];
        final dragLanes = <Widget>[];

        for (final index in drawOrder) {
          final skill = widget.skills[index];
          final cooldown = widget.cooldowns[_keyFor(skill)] ?? 0;
          final isSelected = _keyFor(skill) == widget.selectedSkillName;
          final canUse =
              widget.assistReady?.call(skill) ??
              (widget.enabled &&
                  cooldown <= 0 &&
                  (!skill.resting || widget.playerQi < widget.maxQi) &&
                  widget.playerQi >= skill.energyCost &&
                  (skill.canSelfKill || widget.playerHp > skill.healthCost));

          final relative = index - _centerIndex;
          final distance = relative.abs();
          final baseAngle = (relative * 0.058)
              .clamp(-_maxAngle, _maxAngle)
              .toDouble();
          final offsetX = relative * _cardSpacing;
          final baseOffsetY = math.min(
            distance * distance * (widget.compact ? 1.0 : 1.35),
            widget.compact ? 11.0 : 15.0,
          );
          final baseScale = (1.0 - distance * 0.045)
              .clamp(_minScale, 1.0)
              .toDouble();
          final focusOpacity = isSelected
              ? 1.0
              : (1.0 - distance * .05).clamp(.78, 1.0).toDouble();
          final draggingThis = _activeDragSkillName == _keyFor(skill);
          final raised =
              isSelected ||
              (draggingThis && (_casting || !_settle.isAnimating));

          // 保持同一张卡在手牌树中，指针位移不经过补间，只有姿态与松手轨迹做缓动。
          final face = _BattleCard(
            assistStatus: widget.assistStatus?.call(skill),
            skill: skill,
            cooldown: cooldown,
            canUse: canUse,
            isSelected: raised,
            playerQi: widget.playerQi,
            playerHp: widget.playerHp,
            compact: widget.compact,
          );
          visualCards.add(
            Positioned(
              key: ValueKey('card_${_keyFor(skill)}'),
              bottom: widget.compact ? 8 : 16,
              child: IgnorePointer(
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: raised ? 1 : 0),
                  duration: const Duration(milliseconds: 165),
                  curve: Curves.easeOutCubic,
                  child: face,
                  builder: (_, lift, child) {
                    Widget pose(Offset delta, double floating, double alpha) {
                      final y = _mix(
                        baseOffsetY,
                        widget.compact ? -2 : -7,
                        lift,
                      );
                      return Opacity(
                        opacity: alpha * _mix(focusOpacity, 1, lift),
                        child: Transform.translate(
                          offset: Offset(offsetX, y - 8 * floating) + delta,
                          child: Transform.scale(
                            scale: _mix(baseScale, 1, lift) + .085 * floating,
                            child: Transform.rotate(
                              angle: baseAngle * (1 - lift),
                              child: child,
                            ),
                          ),
                        ),
                      );
                    }

                    if (!draggingThis) return pose(Offset.zero, 0, 1);
                    return AnimatedBuilder(
                      animation: Listenable.merge([_travel, _settle]),
                      builder: (_, _) {
                        final t = _settle.value;
                        final fade = Curves.easeInCubic.transform(t);
                        final progress = _casting
                            ? fade
                            : Curves.easeOutCubic.transform(t);
                        final motion = _casting
                            ? _travel.value - Offset(0, 48 * progress)
                            : _travel.value * (1 - progress);
                        return pose(
                          motion,
                          lift * (1 - progress),
                          _casting ? 1 - fade : 1,
                        );
                      },
                    );
                  },
                ),
              ),
            ),
          );

          if (!canUse) continue;

          dragLanes.add(
            Positioned(
              key: ValueKey('drag_lane_${_keyFor(skill)}'),
              bottom: widget.compact ? 8 : 16,
              child: Transform.translate(
                offset: Offset(
                  offsetX,
                  isSelected ? (widget.compact ? -2.0 : -7.0) : baseOffsetY,
                ),
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _rememberQuickDragPointer,
                  onPointerCancel: (_) => _cancelled = true,
                  child: Draggable<YoranBattleSkill>(
                    data: skill,
                    affinity: Axis.vertical,
                    hitTestBehavior: HitTestBehavior.opaque,
                    maxSimultaneousDrags: 1,
                    onDragStarted: () => _beginDrag(skill),
                    onDragUpdate: _updateQuickDrag,
                    onDragEnd: (details) => _endDrag(skill, details),
                    feedback: const SizedBox.shrink(),
                    child: SizedBox(
                      // 拖拽槽位按扇形间距切分，彼此不重叠；不需要先选中或居中。
                      width: count <= 1 ? _cardWidth : _cardSpacing,
                      height: _cardHeight,
                      child: const ColoredBox(color: Colors.transparent),
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          // 先选中，再次点击同一张卡直接施放。
          onTapUp: (details) => _handleTap(details, handWidth),
          onHorizontalDragStart: widget.fixedFan
              ? null
              : (_) {
                  _sliding = true;
                  _snapController.stop();
                },
          onHorizontalDragUpdate: widget.fixedFan || count <= 1
              ? null
              : (details) {
                  setState(() {
                    _scrollPosition = _clampPosition(
                      _scrollPosition - details.delta.dx / _dragDistancePerCard,
                    );
                  });
                },
          onHorizontalDragEnd: widget.fixedFan || count <= 1
              ? null
              : (details) {
                  _sliding = false;
                  final velocity = details.primaryVelocity ?? 0.0;
                  final projected = _scrollPosition - velocity / 760.0;
                  _animateToCard(projected, selectCentered: true);
                },
          onHorizontalDragCancel: widget.fixedFan || count <= 1
              ? null
              : () {
                  // 轻点或竖向拖拽获胜时，横滑也会收到取消事件。
                  if (!_sliding) return;
                  _sliding = false;
                  _animateToCard(_scrollPosition);
                },
          child: Stack(
            alignment: Alignment.bottomCenter,
            clipBehavior: Clip.none,
            children: <Widget>[...visualCards, ...dragLanes],
          ),
        );
      },
    );
  }
}

/// 单张卡牌的美术呈现
/// 卡面使用通透的暗灰层级；选中态通过米白细边和轻微品质光晕聚焦。
class _BattleCard extends StatelessWidget {
  final String? assistStatus;
  const _BattleCard({
    this.assistStatus,
    required this.skill,
    required this.cooldown,
    required this.canUse,
    required this.isSelected,
    required this.playerQi,
    required this.playerHp,
    this.compact = false,
  });

  final YoranBattleSkill skill;
  final int cooldown;
  final bool canUse;
  final bool isSelected;
  final int playerQi;
  final int playerHp;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final light = isSelected && canUse;
    final ink = light ? const Color(0xff161a1f) : _BattleColors.text;
    final muted = ink.withValues(alpha: .72);
    final unavailable =
        playerQi < skill.energyCost ||
        (!skill.canSelfKill && playerHp <= skill.healthCost);
    final cost =
        assistStatus ??
        (cooldown > 0
            ? '冷却 $cooldown'
            : skill.energyCost > 0
            ? 'SP −${skill.energyCost}'
            : '');
    final quality = _battleSkillQualityColor(skill.quality);
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 160),
      opacity: !canUse && !isSelected ? .56 : 1,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        width: _BattleCardHand.width(compact),
        height: compact ? 102 : 124,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(compact ? 7 : 9),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: light
                ? const [Color(0xfffdfcf6), Color(0xf5dcdedb)]
                : const [Color(0xb0363d44), Color(0xd0111519)],
          ),
          border: Border.all(
            color: isSelected ? Colors.white : const Color(0x50ebeff1),
            width: isSelected ? 1 : .75,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black26,
              blurRadius: light ? 16 : 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Stack(
          children: [
            if (cost.isNotEmpty)
              Positioned(
                top: compact ? 6 : 8,
                left: 0,
                right: 0,
                child: Text(
                  cost,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: compact ? 9 : 10,
                    fontWeight: FontWeight.w600,
                    color: assistStatus == null && (unavailable || cooldown > 0)
                        ? const Color(0xffffb7ae)
                        : muted,
                  ),
                ),
              ),
            Positioned(
              top: compact ? 21 : 26,
              left: 0,
              right: 0,
              child: Center(
                child: _BattleSkillTypeIcon(
                  skill: skill,
                  size: compact ? 20 : 24,
                  color: light ? ink : Color.lerp(ink, quality, .24)!,
                ),
              ),
            ),
            Positioned(
              top: compact ? 46 : 56,
              left: 6,
              right: 6,
              child: Text(
                skill.name,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: ink,
                  fontFamily: 'WenJinMinchoP0',
                  fontSize: compact ? 11.8 : 14,
                  height: 1.12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Positioned(
              bottom: compact ? 8 : 11,
              left: 6,
              right: 6,
              child: Text(
                _battleSkillTypeName(skill.iconType),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: muted,
                  fontSize: compact ? 9 : 10,
                  letterSpacing: .8,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _CommandMark { action, items, retreat }

class _CommandGlyph extends StatelessWidget {
  const _CommandGlyph(this.mark, {required this.color, required this.size});
  final _CommandMark mark;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _CommandPainter(mark, color),
  );
}

class _CommandPainter extends CustomPainter {
  const _CommandPainter(this.mark, this.color);
  final _CommandMark mark;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final solid = Paint()..color = color;
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.55
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    switch (mark) {
      case _CommandMark.action:
        canvas.drawPath(
          Path()
            ..moveTo(6.5, 19)
            ..lineTo(3, 18)
            ..quadraticBezierTo(1.8, 17.6, 2.2, 16.3)
            ..lineTo(6, 4.6)
            ..quadraticBezierTo(6.4, 3.4, 7.8, 3.8)
            ..lineTo(10, 4.5),
          line,
        );
        canvas.save();
        canvas.translate(14.5, 12);
        canvas.rotate(.16);
        final card = Path()
          ..fillType = PathFillType.evenOdd
          ..addRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTWH(-6, -8.7, 12, 17.4),
              const Radius.circular(2.1),
            ),
          )
          ..moveTo(0, -4.5)
          ..quadraticBezierTo(.8, -1, 3.6, 0)
          ..quadraticBezierTo(.8, 1, 0, 4.5)
          ..quadraticBezierTo(-.8, 1, -3.6, 0)
          ..quadraticBezierTo(-.8, -1, 0, -4.5)
          ..close();
        canvas.drawPath(card, solid);
        canvas.restore();
      case _CommandMark.items:
        canvas.drawPath(
          Path()
            ..moveTo(12, 1.6)
            ..lineTo(21, 6.5)
            ..lineTo(12, 11.3)
            ..lineTo(3, 6.5)
            ..close()
            ..moveTo(2.4, 8.1)
            ..lineTo(11.2, 12.8)
            ..lineTo(11.2, 22.3)
            ..lineTo(2.4, 17.5)
            ..close(),
          solid,
        );
        canvas.drawPath(
          Path()
            ..moveTo(13.5, 13.2)
            ..lineTo(20.8, 9.2)
            ..lineTo(20.8, 17.2)
            ..lineTo(13.5, 21.2)
            ..close(),
          line,
        );
      case _CommandMark.retreat:
        for (final dx in [0.0, 8.5]) {
          canvas.drawPath(
            Path()
              ..moveTo(12 + dx, 4)
              ..lineTo(7 + dx, 12)
              ..lineTo(12 + dx, 20)
              ..lineTo(8 + dx, 20)
              ..lineTo(2 + dx, 12)
              ..lineTo(8 + dx, 4)
              ..close(),
            Paint()..color = color.withValues(alpha: dx == 0 ? 1 : .62),
          );
        }
    }
  }

  @override
  bool shouldRepaint(_CommandPainter old) =>
      old.color != color || old.mark != mark;
}

class _BattleMeter extends StatelessWidget {
  const _BattleMeter({
    required this.value,
    required this.color,
    required this.reverse,
    required this.height,
  });
  final double value, height;
  final Color color;
  final bool reverse;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(height / 2);
    return Container(
      height: height,
      alignment: reverse ? Alignment.centerRight : Alignment.centerLeft,
      decoration: BoxDecoration(
        color: const Color(0x80080d12),
        borderRadius: radius,
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 3)],
      ),
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: value),
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
        builder: (_, fraction, child) =>
            FractionallySizedBox(widthFactor: fraction, child: child),
        child: DecoratedBox(
          decoration: BoxDecoration(color: color, borderRadius: radius),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _EscapeDialog extends StatelessWidget {
  const _EscapeDialog({required this.chance});
  final int chance;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).height < 480;
    final gap = compact ? 14.0 : 18.0;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
    );
    return Dialog(
      constraints: BoxConstraints(maxWidth: compact ? 296 : 324),
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      elevation: 0,
      backgroundColor: Colors.transparent,
      child: Container(
        key: const ValueKey('battle-escape-panel'),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white24, width: .8),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xfa252b30), Color(0xfc12161b)],
          ),
          boxShadow: const [
            BoxShadow(
              color: Colors.black38,
              blurRadius: 28,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: SingleChildScrollView(
          padding: EdgeInsets.all(gap),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const _CommandGlyph(
                    _CommandMark.retreat,
                    color: _BattleColors.text,
                    size: 19,
                  ),
                  const SizedBox(width: 7),
                  const Expanded(
                    child: Text(
                      '尝试逃跑？',
                      style: TextStyle(
                        fontFamily: 'NovelMiSans',
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: _BattleColors.text,
                      ),
                    ),
                  ),
                  Text(
                    '成功率  $chance%',
                    style: const TextStyle(
                      fontFamily: 'NovelMiSans',
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: _BattleColors.text,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '若逃跑失败，对手将行动一次。',
                  style: TextStyle(
                    fontFamily: 'NovelMiSans',
                    fontSize: 13,
                    height: 1.45,
                    color: Colors.white70,
                  ),
                ),
              ),
              SizedBox(height: gap),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.pop(context, false),
                      style: FilledButton.styleFrom(
                        backgroundColor: _BattleColors.text,
                        foregroundColor: _BattleColors.background,
                        minimumSize: const Size(0, 40),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: EdgeInsets.zero,
                        shape: shape,
                        textStyle: const TextStyle(
                          fontFamily: 'NovelMiSans',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: const Text('继续战斗'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context, true),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _BattleColors.text,
                        side: const BorderSide(color: Colors.white30),
                        minimumSize: const Size(0, 40),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: EdgeInsets.zero,
                        shape: shape,
                        textStyle: const TextStyle(
                          fontFamily: 'NovelMiSans',
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      child: const Text('尝试逃跑'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VictoryScene extends StatelessWidget {
  const _VictoryScene({
    required this.portrait,
    required this.round,
    required this.enemy,
    required this.rewards,
    required this.onContinue,
  });
  final String portrait, enemy;
  final int round;
  final Widget rewards;
  final VoidCallback? onContinue;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final side =
          box.maxWidth > box.maxHeight &&
          box.maxWidth >= 560 &&
          portrait.trim().isNotEmpty;
      final short = box.maxHeight < 480;
      final gap = short ? 12.0 : 21.0;
      return TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.0, end: 1.0),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
        builder: (_, t, child) => Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 12 * (1 - t)),
            child: child,
          ),
        ),
        child: DefaultTextStyle(
          style: const TextStyle(
            fontFamily: 'NovelMiSans',
            color: _BattleColors.text,
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: side
                        ? const [
                            Color(0x2604090c),
                            Color(0x6004090c),
                            Color(0xeb090e13),
                            Color(0xf5080d11),
                          ]
                        : const [Color(0xd00a1016), Color(0xe0091016)],
                  ),
                ),
              ),
              SafeArea(
                child: Row(
                  children: [
                    if (side)
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: box.maxHeight * .08,
                          ),
                          child: _BattleImage(
                            source: portrait,
                            fallback: const SizedBox.shrink(),
                            logicalWidth: box.maxWidth * .48,
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                    Expanded(
                      child: Center(
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: short ? 12 : 24,
                          ),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 360),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '第 $round 回合  ·  击败$enemy',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 13,
                                    letterSpacing: 1,
                                  ),
                                ),
                                SizedBox(height: gap * .5),
                                Text(
                                  '战斗胜利',
                                  style: TextStyle(
                                    fontFamily: 'WenJinMinchoP0',
                                    fontSize: short ? 32 : 42,
                                    letterSpacing: 6,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                SizedBox(height: gap),
                                const Row(
                                  children: [
                                    Expanded(
                                      child: Divider(
                                        color: Colors.white24,
                                        height: 1,
                                      ),
                                    ),
                                    Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 10,
                                      ),
                                      child: Icon(
                                        Icons.diamond_outlined,
                                        size: 13,
                                        color: Colors.white70,
                                      ),
                                    ),
                                    Expanded(
                                      child: Divider(
                                        color: Colors.white24,
                                        height: 1,
                                      ),
                                    ),
                                  ],
                                ),
                                SizedBox(height: gap),
                                Flexible(
                                  child: SingleChildScrollView(child: rewards),
                                ),
                                SizedBox(height: gap),
                                if (onContinue != null)
                                  FilledButton(
                                    onPressed: onContinue,
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size(
                                        double.infinity,
                                        44,
                                      ),
                                      backgroundColor: _BattleColors.text,
                                      foregroundColor: _BattleColors.background,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(9),
                                      ),
                                    ),
                                    child: const Text(
                                      '继续剧情',
                                      style: TextStyle(
                                        fontFamily: 'NovelMiSans',
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 2,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
