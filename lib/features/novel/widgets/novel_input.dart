part of '../novel_widgets.dart';

// Novel Widgets · 自由输入
// 仅负责自由行动输入、语音输入、幸运卡入口与发送交互。

const _explorationInputHeight = 38.0;

class NovelInputBar extends StatefulWidget {
  const NovelInputBar({
    super.key,
    required this.controller,
    required this.focusNode,
    this.isExploring = false,
    required this.socketService,
    this.gameController,
    this.quickItems,
    this.moneyReference = '',
    this.onRemoveMoney,
    this.currencyName = '',
    this.currencyBalance = 0,
    this.onReferenceCurrency,
    this.onReferenceQuantity,
    this.onSendItem,
    required this.enabled,
    required this.luckyCardActive,
    required this.luckyCardCount,
    required this.onToggleLuckyCard,
    required this.onSend,
    this.targetActorName = '',
    this.targetActorAvatarUrl = '',
    this.targetActorPortraitUrl = '',
    this.targetActorPlaceholder = '',
    this.targetActorMode = 'private',
    this.onClearTargetActor,
    this.onLayoutHeightChanged,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool isExploring;
  final NovelSocketService socketService;
  final NovelGameController? gameController;
  final NovelQuickItemActions? quickItems;
  final String moneyReference;
  final VoidCallback? onRemoveMoney;
  final String currencyName;
  final int currencyBalance;
  final VoidCallback? onReferenceCurrency;
  final Future<int?> Function(NovelInventoryItem)? onReferenceQuantity;
  final bool enabled;
  final bool luckyCardActive;
  final int luckyCardCount;
  final VoidCallback onToggleLuckyCard;
  final ValueChanged<String> onSend;
  final void Function(String, String, int)? onSendItem;
  final String targetActorName;
  final String targetActorAvatarUrl;
  final String targetActorPortraitUrl;
  final String targetActorPlaceholder;
  final String targetActorMode;
  final VoidCallback? onClearTargetActor;
  /// 可选：输入区总高度发生变化时通知宿主。
  /// 宿主可据此同步增加剧情正文 / 选项区的 bottom inset，避免引用物品后发生遮挡。
  final ValueChanged<double>? onLayoutHeightChanged;

  @override
  State<NovelInputBar> createState() => _NovelInputBarState();
}

class _NovelInputBarState extends State<NovelInputBar> {
  static const Duration _maximumSpeechDuration = Duration(seconds: 30);
  static const Duration _speechTranscriptionTimeout = Duration(seconds: 10);

  late NovelAsrStreamService _asr;

  bool _hasText = false;
  String? _externalReferenceId;
  bool _speechStarting = false;
  bool _isListening = false;
  bool _micHeld = false;
  bool _speechFinishing = false;
  String _speechBaseText = '';
  int _speechSessionId = 0;
  Future<void>? _startFuture;
  Stopwatch? _speechHoldWatch;
  Timer? _speechLimitTimer;

  final GlobalKey _inventoryAnchor = GlobalKey();
  final LayerLink _inventoryLink = LayerLink();
  OverlayEntry? _inventoryOverlay;
  bool _inventoryRefreshing = false;
  String _referenceKey(NovelInventoryItem item) =>
      (widget.onSendItem != null || widget.isExploring) ? item.id : item.name.trim();
  final Set<String> _referenceKeys = <String>{};
  final GlobalKey _layoutMeasureKey = GlobalKey();
  final GlobalKey _textFieldKey = GlobalKey();
  double _lastReportedLayoutHeight = -1;

  bool get _typingEnabled =>
      widget.enabled && !(widget.gameController?.forcedBattlePending ?? false);

  bool get _interactionEnabled =>
      _typingEnabled && !(widget.gameController?.isSceneTalking ?? false);

  void _syncExternalReference() {
    final item = widget.gameController?.interactionItem;
    final quantity = item == null ? 1 : widget.gameController!.interactionQuantity;
    if (widget.isExploring && item?.id == _externalReferenceId &&
        (item == null || (_quantities[item.id] ?? 1) == quantity)) return;
    if (item != null) {
      if (widget.isExploring) _quantities[item.id] = quantity;
      _referenceKeys..clear()..add(_referenceKey(item));
    } else if (_externalReferenceId != null) {
      _referenceKeys.clear();
    }
    _externalReferenceId = item?.id;
  }

  void _onGameControllerChanged() {
    if (!mounted) return;
    _syncExternalReference();
    if (widget.isExploring && !_draggingItem) {
      if (_referenceKeys.isNotEmpty) {
        _referenceKeys.retainAll(_referenceableInventoryItems().map(_referenceKey));
      }
      _inventoryOverlay?.markNeedsBuild();
    }
    if (widget.gameController?.forcedBattlePending == true) {
      _closeInventoryPicker();
      widget.focusNode.unfocus();
      if (_isListening || _micHeld || _speechStarting || _asr.isSessionOpen) {
        _micHeld = false;
        unawaited(_finishHoldListening(commit: false));
      }
    }
    setState(() {});
  }

  // Flutter 会在 TextField.enabled 变为 false 时主动把它移出可聚焦树。
  // 剧情生成/翻页期间 enabled 可能只是短暂关闭；如果用户关闭前正在输入，
  // 恢复可输入后应把焦点还给同一个输入框，而不是让用户再点一次。
  bool _restoreFocusWhenEnabled = false;

  void _requestInputFocusAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !_typingEnabled ||
          _isListening ||
          _micHeld ||
          _speechStarting ||
          _speechFinishing) {
        return;
      }
      widget.focusNode.requestFocus();
    });
  }

  bool _globalPointInsideInputBar(Offset globalPosition) {
    // 将 _layoutMeasureKey 替换为精确的 _textFieldKey
    final renderObject = _textFieldKey.currentContext?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return false;
    final origin = renderObject.localToGlobal(Offset.zero);
    return (origin & renderObject.size).contains(globalPosition);
  }

  @override
  void initState() {
    super.initState();
    _asr = NovelAsrStreamService(socketService: widget.socketService);
    widget.controller.addListener(_update);
    widget.focusNode.addListener(_updateFocus);
    widget.gameController?.addListener(_onGameControllerChanged);
    _syncExternalReference();
    _update();
  }

  @override
  void didUpdateWidget(covariant NovelInputBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_update);
      widget.controller.addListener(_update);
      _update();
    }
    if (oldWidget.focusNode != widget.focusNode) {
      final oldHadFocus = oldWidget.focusNode.hasFocus;
      oldWidget.focusNode.removeListener(_updateFocus);
      widget.focusNode.addListener(_updateFocus);
      if (oldHadFocus && widget.enabled) {
        _requestInputFocusAfterFrame();
      }
    }
    if (oldWidget.socketService != widget.socketService) {
      unawaited(_asr.dispose());
      _asr = NovelAsrStreamService(socketService: widget.socketService);
    }
    if (oldWidget.isExploring != widget.isExploring ||
        oldWidget.gameController != widget.gameController) {
      _removeInventoryOverlay();
    }
    if (oldWidget.gameController != widget.gameController) {
      oldWidget.gameController?.removeListener(_onGameControllerChanged);
      widget.gameController?.addListener(_onGameControllerChanged);
      _syncExternalReference();
    }

    if (oldWidget.enabled && !widget.enabled) {
      // 先记住用户是否真的在输入。临时 disable 会让 TextField 自己失焦，
      // 但这不应被解释成用户主动放弃输入。
      _restoreFocusWhenEnabled = widget.focusNode.hasFocus;
      _removeInventoryOverlay();
    } else if (!oldWidget.enabled && widget.enabled && _restoreFocusWhenEnabled) {
      _restoreFocusWhenEnabled = false;
      _requestInputFocusAfterFrame();
    }

    if (oldWidget.enabled && !widget.enabled &&
        (_isListening || _micHeld || _speechStarting || _asr.isSessionOpen)) {
      _micHeld = false;
      unawaited(_finishHoldListening(commit: false));
    }
  }

  void _update() {
    final next = widget.controller.text.trim().isNotEmpty;
    final changed = next != _hasText;
    _hasText = next;
    if (changed && mounted) setState(() {});
  }

  void _updateFocus() {
    if (mounted) setState(() {});
  }

  List<NovelInventoryItem> _referenceableInventoryItems() {
    final data = widget.gameController?.inventory;
    if (data == null) return const <NovelInventoryItem>[];

    final result = <NovelInventoryItem>[];
    final seen = <String>{};
    for (final item in <NovelInventoryItem>[
      ...data.storyItems,
      ...data.consumables,
    ]) {
      if (item.quantity <= 0 || item.isEquipped) continue;
      if (_isReferenceRestrictedItem(item)) continue;
      final key = item.id.trim().isNotEmpty
          ? 'id:${item.id.trim()}'
          : '${item.itemType.trim()}:${item.name.trim()}';
      if (seen.add(key)) result.add(item);
    }
    return result;
  }

  String _referenceItemTypeLabel(NovelInventoryItem item) {
    return switch (item.itemType.trim().toLowerCase()) {
      'consumable' => '消耗品',
      'material' => '材料',
      'quest' => '任务物品',
      'gift' => '赠礼',
      'blind_box' => '特殊物品',
      'weapon' || 'handheld' => '手持',
      'wearable' || 'armor' => '穿戴',
      'accessory' => '饰品',
      _ => '物品',
    };
  }

  bool _isReferenceRestrictedItem(NovelInventoryItem item) =>
      widget.isExploring ? !item.canPlaceInScene : !item.canReference;

  bool _isItemReferenced(NovelInventoryItem item) {
    final name = _referenceKey(item);
    return name.isNotEmpty && _referenceKeys.contains(name);
  }

  List<NovelInventoryItem> _activeReferencedItems() {
    return _referenceableInventoryItems().where(_isItemReferenced).toList();
  }

  void _removeInventoryReference(NovelInventoryItem item) {
    final name = _referenceKey(item);
    if (name.isEmpty || !_referenceKeys.contains(name)) return;

    _insertInventoryReference(item);
  }

  final _quantities = <String,int>{};

  String _referenceName(NovelInventoryItem item) {
    final count = (_quantities[item.id] ?? 1).clamp(1,item.quantity);
    return count == 1 && (!widget.isExploring || item.quantity == 1) ? item.name.trim() : '${item.name.trim()} × $count';
  }

  Future<void> _pickReference(NovelInventoryItem item) async {
    final choose = widget.onReferenceQuantity;
    if ((choose != null || widget.isExploring) && !_isItemReferenced(item) && item.quantity > 1) {
      if (choose != null) _closeInventoryPicker();
      final count = choose != null ? await choose(item)
          : await showNovelItemQuantity(context, item, action: '引用');
      if (!mounted || count == null || !_interactionEnabled) return;
      _quantities[item.id] = count;
    } else {
      _quantities.remove(item.id);
    }
    _insertInventoryReference(item);
    if (widget.isExploring && _isItemReferenced(item)) widget.quickItems?.onSelected(item);
    if (choose != null) _closeInventoryPicker();
  }

  void _insertInventoryReference(NovelInventoryItem item) {
    final name = _referenceKey(item);
    if (name.isEmpty) return;

    unawaited(HapticFeedback.selectionClick());
    setState(() {
      if (_referenceKeys.contains(name)) {
        _referenceKeys.remove(name);
      } else {
        if (widget.onSendItem != null) _referenceKeys.clear();
        _referenceKeys.add(name);
      }
    });
    if (widget.isExploring) {
      final single = _activeReferencedItems().singleOrNull;
      _externalReferenceId = single?.id;
      widget.gameController?.referenceInteractionItem(single, quantity: _quantities[single?.id] ?? 1);
    } else if (_referenceKeys.contains(name)) {
      widget.gameController?.referenceInteractionItem(item);
    } else if (widget.gameController?.interactionItem?.id == item.id) {
      widget.gameController?.referenceInteractionItem(null);
    }
    _inventoryOverlay?.markNeedsBuild();
  }

  Timer? _anchorTimer;
  bool _draggingItem = false;
  ValueNotifier<JsonMap>? _positionUpdates;

  void _closeOnWalk() {
    final snapshot = _positionUpdates?.value;
    if (!_draggingItem && snapshot != null &&
        snapshot['scene_id'] == widget.gameController?.sceneMap.currentSceneId &&
        asJsonMap(snapshot['player'])['moving'] == true) {
      _closeInventoryPicker();
    }
  }

  void _removeInventoryOverlay() {
    _anchorTimer?.cancel();
    _positionUpdates?.removeListener(_closeOnWalk);
    _positionUpdates = null;
    _draggingItem = false;
    final entry = _inventoryOverlay;
    _inventoryOverlay = null;
    // An inserted entry can still be waiting for its first frame.
    entry?.remove();
    entry?.dispose();
  }

  void _closeInventoryPicker({bool focusInput = false}) {
    if (_inventoryOverlay == null) return;
    _removeInventoryOverlay();
    if (!mounted) return;
    setState(() {});
    if (focusInput) _requestInputFocusAfterFrame();
  }

  Future<void> _refreshInventoryPicker() async {
    final gameController = widget.gameController;
    if (gameController == null || _inventoryRefreshing) return;
    _inventoryRefreshing = true;
    _inventoryOverlay?.markNeedsBuild();
    try {
      // 引用入口只刷新背包，绝不顺带请求商城。
      // 商城接口可能依赖当前页面之外的上下文；从输入栏触发会引入无关的 null 参数风险。
      await gameController.refreshInventory(notify: false);
    } catch (_) {
      // 刷新失败时保留 Controller 当前已有的背包快照，不打断输入。
    } finally {
      _inventoryRefreshing = false;
      _inventoryOverlay?.markNeedsBuild();
    }
  }

  Widget _explorationBag(MediaQueryData media, List<NovelInventoryItem> items, Offset origin) {
    final actions = widget.quickItems;
    final field = _textFieldKey.currentContext?.findRenderObject();
    final bounds = field is RenderBox && field.hasSize
        ? field.localToGlobal(Offset.zero) & field.size
        : origin & const Size(224, 40);
    const closeWidth = 44.0;
    const gap = 10.0;
    final right = media.size.width - media.padding.right - 8;
    final room = right - bounds.right - gap - closeWidth;
    final beside = room >= 124;
    final columns = beside && room < 182 ? 2 : 3;
    final rows = ((items.length + columns - 1) ~/ columns).clamp(1, 3);
    final width = (columns == 2 ? 124.0 : 182.0) + closeWidth;
    final bottom = beside
        ? media.size.height - bounds.bottom
        : math.max(media.padding.bottom + 68, media.size.height - bounds.top + gap +
            (_referenceKeys.isEmpty && widget.targetActorName.isEmpty ? 0 : 40));
    final height = math.min(NovelQuickItemBar.pocketHeight(rows),
        math.max(40.0, media.size.height - media.padding.top - bottom - 24));
    return Positioned(
      left: beside ? bounds.right + gap : right - width,
      bottom: bottom,
      width: width,
      key: const ValueKey('exploration-item-space'),
      child: Stack(children: [
        IgnorePointer(
          ignoring: _draggingItem,
          child: Opacity(
            opacity: _draggingItem ? 0 : 1,
            child: TapRegion(
              groupId: _inventoryLink,
              onTapOutside: (_) {
                if (!_draggingItem && ModalRoute.of(context)?.isCurrent != false) _closeInventoryPicker();
              },
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Material(
                  color: Colors.white,
                  surfaceTintColor: Colors.transparent,
                  elevation: 7,
                  shadowColor: const Color(0x5020392C),
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: SizedBox(height: height, child: items.isEmpty
                        ? Center(child: Text(_inventoryRefreshing ? '加载中' : '暂无可引用的物品',
                            style: const TextStyle(color: Color(0xFF657169), fontSize: 12)))
                        : NovelQuickItemBar(
                            axis: Axis.vertical, pocket: true, columns: columns, items: items,
                            selectedId: '', selectedIds: _referenceKeys,
                            enabled: _interactionEnabled && (actions?.enabled ?? true),
                            onSelected: _pickReference,
                            onDragging: (active) {
                              _draggingItem = active;
                              actions?.onDragging(active);
                              _inventoryOverlay?.markNeedsBuild();
                            },
                          )),
                  ),
                )),
                SizedBox.square(
                  dimension: closeWidth,
                  child: IconButton(
                    onPressed: _closeInventoryPicker,
                    padding: EdgeInsets.zero,
                    icon: const Material(
                      color: Colors.white, shape: CircleBorder(), elevation: 3,
                      shadowColor: Color(0x5020392C),
                      child: SizedBox.square(dimension: 30,
                        child: Icon(Icons.close, size: 17, color: Color(0xFF526258),
                          semanticLabel: '关闭引用物品')),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
        if (_draggingItem)
          const Positioned.fill(right: closeWidth, child: NovelItemCancelTarget()),
      ]),
    );
  }

  void _toggleInventoryPicker() {
    if (_inventoryOverlay != null) {
      _closeInventoryPicker();
      return;
    }
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null || widget.gameController == null) return;

    widget.focusNode.unfocus();
    final entry = OverlayEntry(
      builder: (overlayContext) {
        if (!mounted || _inventoryOverlay == null) return const SizedBox.shrink();
        final media = MediaQuery.of(overlayContext);
        final anchor = _inventoryAnchor.currentContext?.findRenderObject();
        if (anchor is! RenderBox || !anchor.hasSize) return const SizedBox.shrink();
        final origin = anchor.localToGlobal(Offset.zero);
        final left = media.padding.left + 12;
        final right = media.size.width - media.padding.right - 12;
        if (widget.isExploring) {
          final items = _referenceableInventoryItems().where(NovelQuickItemBar.accepts).toList();
          return Stack(children: [_explorationBag(media, items, origin)]);
        }
        final panelWidth = math.min(264.0, math.max(0.0, right - left));
        final panelLeft = (origin.dx - 10).clamp(left, math.max(left, right - panelWidth));
        final panelHeight = math.min(origin.dy - media.padding.top - 16,
            media.size.height - media.viewInsets.bottom - 92).clamp(108.0, 252.0);
        final items = _referenceableInventoryItems();
        final visibleItems = [
          if(widget.currencyBalance>0 && widget.onReferenceCurrency!=null)
            NovelInventoryItem(id:'wallet',name:widget.currencyName,itemType:'currency',quantity:widget.currencyBalance),
          ...items,
        ];
        final selectedCount = items.where(_isItemReferenced).length;

        return Stack(
          children: <Widget>[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTapDown: (details) {
                  // Overlay 位于 TextField 上方。以前用户点输入框时，第一下只会
                  // 被这层 barrier 吃掉并关闭面板，看起来像“输入框无法聚焦”。
                  // 如果这次点击本来就落在输入栏区域，关闭面板后立刻把焦点还回去。
                  final focusInput =
                      _globalPointInsideInputBar(details.globalPosition);
                  _closeInventoryPicker(focusInput: focusInput);
                },
              ),
            ),
            CompositedTransformFollower(
              link: _inventoryLink,
              showWhenUnlinked: false,
              targetAnchor: Alignment.topLeft,
              followerAnchor: Alignment.bottomLeft,
              offset: Offset(panelLeft - origin.dx, -8),
              child: Material(
                color: Colors.transparent,
                child: Container(
                  width: panelWidth,
                  constraints: BoxConstraints(maxHeight: panelHeight),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: const Color(0x120F3324)),
                    borderRadius: BorderRadius.circular(15),
                    boxShadow: const [BoxShadow(color: Color(0x210D261A),blurRadius: 20,offset: Offset(0,6))],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 2, 4, 0),
                        child: Row(children: [
                          const Text('引用物品', style: TextStyle(color:Color(0xFF232B28),
                            fontSize:14,letterSpacing:.2,fontWeight:FontWeight.w600)),
                          const Spacer(),
                          if (_inventoryRefreshing)
                            const SizedBox.square(dimension:14,child:CircularProgressIndicator(strokeWidth:1.5,color:Color(0xFF35704A)))
                          else if (selectedCount > 0)
                            Text('已选 $selectedCount',style:const TextStyle(color:Color(0xFF35704A),fontSize:12)),
                          IconButton(
                            onPressed: _closeInventoryPicker,
                            constraints: const BoxConstraints.tightFor(width:40,height:40),
                            style: IconButton.styleFrom(
                              foregroundColor: const Color(0xFF56645B),
                              overlayColor: const Color(0xFF35704A),
                              splashFactory: NoSplash.splashFactory,
                            ),
                            icon: const Icon(Icons.close, size: 18, semanticLabel: '关闭引用物品'),
                          ),
                        ]),
                      ),
                      if (visibleItems.isEmpty && !_inventoryRefreshing)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 18),
                          child: Text(
                            '暂无可引用的物品',
                            style: TextStyle(
                              color: Color(0xFF657169),
                              fontSize: 13,
                            ),
                          ),
                        )
                      else
                        Flexible(
                          child: ListView.separated(
                            shrinkWrap: true,
                            physics: const BouncingScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
                            itemCount: visibleItems.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 1),
                            itemBuilder: (context, index) {
                              final item = visibleItems[index];
                              return _InventoryReferenceTile(
                                name: inventoryTextOnly(item.inventoryDisplayName, fallback:'未命名物品'),
                                typeLabel: _referenceItemTypeLabel(item),
                                quantity: item.quantity,
                                referenced: _isItemReferenced(item),
                                onTap: item.itemType=='currency' ? (){
                                  _closeInventoryPicker();
                                  widget.onReferenceCurrency?.call();
                                } : () => _pickReference(item),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
    overlay.insert(entry);
    _inventoryOverlay = entry;
    if (widget.isExploring) {
      // Re-anchor after the focused composer finishes shrinking.
      _anchorTimer = Timer(const Duration(milliseconds: 350), () {
        if (mounted && _inventoryOverlay == entry) entry.markNeedsBuild();
      });
      _positionUpdates = widget.gameController?.scenePositionUpdates;
      _positionUpdates?.addListener(_closeOnWalk);
    }
    if (mounted) setState(() {});
    unawaited(_refreshInventoryPicker());
  }

  void _showSendNotice(String text) {
    final box = _layoutMeasureKey.currentContext?.findRenderObject();
    final bottom = box is RenderBox && box.hasSize ? box.size.height + 20 : 96.0;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
      content: Text(text), duration: const Duration(milliseconds: 1600),
      behavior: SnackBarBehavior.floating,
      margin: EdgeInsets.fromLTRB(16, 0, 16, bottom),
    ));
  }

  void _submit() {
    _closeInventoryPicker();
    final visibleText = widget.controller.text.trim();
    final referencedItems = _activeReferencedItems();
    if (!_interactionEnabled && visibleText.isNotEmpty && (widget.gameController?.isSceneTalking ?? false)) {
      _showSendNotice('角色正在回应，请稍后再发送');
      return;
    }
    if (!_interactionEnabled ||
        _isListening ||
        _micHeld ||
        _speechStarting ||
        _speechFinishing ||
        (visibleText.isEmpty && referencedItems.isEmpty && widget.moneyReference.isEmpty)) {
      return;
    }

    final references = [
      for (final item in referencedItems) '〔${_referenceName(item)}〕',
      if (widget.moneyReference.isNotEmpty) '〔${widget.moneyReference}〕',
    ].join();
    final structuredUse = referencedItems.length == 1 && referencedItems.single.canReference &&
        (_quantities[referencedItems.single.id] ?? 1) == 1 && widget.gameController?.interactionItem != null &&
        widget.targetActorMode == 'interaction' && widget.targetActorName.trim().isNotEmpty;
    final publicShow = widget.isExploring && widget.onSendItem == null &&
        widget.targetActorName.trim().isEmpty && referencedItems.length == 1 &&
        referencedItems.single.canReference;
    final sendText = publicShow && visibleText.isEmpty
        ? '给大家看看$references'
        : structuredUse ? visibleText : visibleText.isEmpty
        ? (widget.moneyReference.isEmpty ? (widget.isExploring ? '给你$references' : '使用$references') : '引用$references')
        : references.isEmpty
            ? visibleText
            : '$visibleText $references';

    // A submitted message ends this editing session. Leave the keyboard for
    // exploration; only a new tap should open the composer again.
    _restoreFocusWhenEnabled = false;
    try {
      if (widget.onSendItem != null && referencedItems.isNotEmpty) {
        final item = referencedItems.single;
        final count = (_quantities[item.id] ?? 1).clamp(1, item.quantity).toInt();
        widget.onSendItem!(visibleText.isEmpty ? '给你看看$references' : sendText, item.id, count);
      } else {
        widget.onSend(sendText);
      }
    } catch (error) {
      _showSendNotice('$error');
      return;
    }
    widget.focusNode.unfocus();
    widget.controller.clear();
    if (_referenceKeys.isNotEmpty) {
      _quantities.clear();
      setState(_referenceKeys.clear);
    }
  }

  void _insertNewline() {
    if (!_typingEnabled || _isListening || _micHeld || _speechStarting || _speechFinishing) return;

    final value = widget.controller.value;
    final selection = value.selection;
    final start = selection.isValid ? selection.start : value.text.length;
    final end = selection.isValid ? selection.end : start;
    final nextText = value.text.replaceRange(start, end, '\n');

    widget.controller.value = value.copyWith(
      text: nextText,
      selection: TextSelection.collapsed(offset: start + 1),
      composing: TextRange.empty,
    );
  }

  KeyEventResult _handleInputKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent ||
        !_typingEnabled ||
        _isListening ||
        _micHeld ||
        _speechStarting ||
        _speechFinishing) {
      return KeyEventResult.ignored;
    }

    final isEnter = event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter;
    if (!isEnter) return KeyEventResult.ignored;

    final composing = widget.controller.value.composing;
    if (composing.isValid && !composing.isCollapsed) {
      return KeyEventResult.ignored;
    }

    if (HardwareKeyboard.instance.isShiftPressed) {
      _insertNewline();
      return KeyEventResult.handled;
    }

    _submit();
    return KeyEventResult.handled;
  }

  String _mergeSpeechText(String base, String spoken) {
    final words = spoken.trim();
    if (words.isEmpty) return base;
    if (base.isEmpty) return words;
    if (RegExp(r'\s$').hasMatch(base)) return '$base$words';

    final last = base.runes.isEmpty ? 0 : base.runes.last;
    final first = words.runes.isEmpty ? 0 : words.runes.first;
    bool isCjk(int rune) =>
        (rune >= 0x3400 && rune <= 0x9FFF) ||
        (rune >= 0xF900 && rune <= 0xFAFF);

    return isCjk(last) && isCjk(first) ? '$base$words' : '$base $words';
  }

  void _commitSpeechText(int sessionId, String spoken) {
    if (!mounted || sessionId != _speechSessionId) return;
    final words = spoken.trim();
    if (words.isEmpty) return;

    final nextText = _mergeSpeechText(_speechBaseText, words);
    widget.controller.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: nextText.length),
      composing: TextRange.empty,
    );
  }

  Future<void> _beginHoldListening() async {
    if (!_interactionEnabled || _speechFinishing || _speechStarting || _micHeld) return;

    // 新一轮语音开始时立即清掉上一条轻提示，用户无需等 SnackBar 动画结束。
    ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar(
      reason: SnackBarClosedReason.hide,
    );

    final sessionId = ++_speechSessionId;
    _speechBaseText = widget.controller.text;
    _speechHoldWatch = Stopwatch()..start();
    _speechLimitTimer?.cancel();
    _speechLimitTimer = Timer(_maximumSpeechDuration, () {
      if (!mounted ||
          sessionId != _speechSessionId ||
          (!_micHeld && !_isListening && !_speechStarting)) {
        return;
      }
      // 最长录音 30 秒；到时自动按正常松手流程结束并开始转文字。
      unawaited(_finishHoldListening());
    });
    widget.focusNode.unfocus();
    if (mounted) {
      setState(() {
        _micHeld = true;
        _speechStarting = true;
      });
    }

    // 捕获本轮服务实例；超时后会替换 _asr，旧任务只能清理自己的实例，
    // 不会误取消用户紧接着开始的新一轮录音。
    final asr = _asr;
    final startFuture = asr.start();
    _startFuture = startFuture;
    try {
      await startFuture;
      if (!mounted || sessionId != _speechSessionId) {
        await asr.cancel();
        return;
      }
      setState(() {
        _speechStarting = false;
        _isListening = _micHeld;
      });
    } on NovelAsrStreamException catch (error) {
      if (!mounted || sessionId != _speechSessionId) return;
      _speechLimitTimer?.cancel();
      _speechLimitTimer = null;
      setState(() {
        _speechStarting = false;
        _isListening = false;
        _micHeld = false;
      });
      _showSpeechMessage(error.message);
    } catch (_) {
      if (!mounted || sessionId != _speechSessionId) return;
      _speechLimitTimer?.cancel();
      _speechLimitTimer = null;
      setState(() {
        _speechStarting = false;
        _isListening = false;
        _micHeld = false;
      });
      _showSpeechMessage('无法启动语音输入，请重试。');
    } finally {
      if (identical(_startFuture, startFuture)) _startFuture = null;
    }
  }

  Future<void> _finishHoldListening({bool commit = true}) async {
    if (_speechFinishing) return;

    _speechLimitTimer?.cancel();
    _speechLimitTimer = null;

    final sessionId = _speechSessionId;
    final asr = _asr;
    final hadActiveSession =
        _micHeld || _isListening || _speechStarting || asr.isSessionOpen;
    if (!hadActiveSession) return;

    final heldFor = _speechHoldWatch?.elapsed ?? Duration.zero;
    _speechHoldWatch?.stop();
    _speechHoldWatch = null;
    final tooShort = commit && heldFor < NovelAsrStreamService.minimumSpeechDuration;

    if (mounted) {
      setState(() {
        _micHeld = false;
        // 少于 1 秒属于误触：直接取消，不进入“正在转文字…”状态。
        _speechStarting = false;
        _isListening = false;
        _speechFinishing = commit && !tooShort;
      });
    } else {
      _micHeld = false;
      _speechStarting = false;
      _isListening = false;
      _speechFinishing = commit && !tooShort;
    }

    try {
      if (!commit || tooShort) {
        final starting = _startFuture;
        if (starting != null) {
          try {
            await starting;
          } catch (_) {
            // 启动异常已在 _beginHoldListening 中提示。
          }
        }
        if (sessionId != _speechSessionId) return;
        await asr.cancel();
        if (tooShort && mounted && sessionId == _speechSessionId) {
          _showSpeechMessage('说话太短了', lightweight: true);
        }
      } else {
        // “正在转文字…”从松手开始计时：等待 ASR 启动完成和最终结果
        // 合计最多 10 秒，超时后直接取消并忽略迟到结果。
        final finalText = await (() async {
          final starting = _startFuture;
          if (starting != null) {
            try {
              await starting;
            } catch (_) {
              // 启动异常已在 _beginHoldListening 中提示。
            }
          }
          if (sessionId != _speechSessionId || !asr.isSessionOpen) {
            return '';
          }
          return asr.stopAndGetFinal();
        })().timeout(_speechTranscriptionTimeout);

        if (finalText.trim().isNotEmpty) {
          _commitSpeechText(sessionId, finalText);
        }
      }
    } on TimeoutException {
      // Future.timeout 不会终止底层任务，主动取消 ASR 会话；上面的
      // sessionId 校验和本地 await 链保证迟到结果不会写回输入框。
      unawaited(asr.dispose());
      if (identical(_asr, asr)) {
        _asr = NovelAsrStreamService(socketService: widget.socketService);
      }
      if (commit && mounted && sessionId == _speechSessionId) {
        _showSpeechMessage('识别超时，已放弃', lightweight: true);
      }
    } on NovelAsrStreamException catch (error) {
      if (commit && mounted && sessionId == _speechSessionId) {
        final code = error.code.trim().toUpperCase();
        if (code == 'AUDIO_TOO_SHORT') {
          _showSpeechMessage('说话太短了', lightweight: true);
        } else if (code == 'NO_VOICE' ||
            code == 'EMPTY_RESULT' ||
            code == 'EMPTY_AUDIO') {
          // “没说到话 / 没识别出来”都属于可立即重试的轻反馈，
          // 不使用黑色 SnackBar 卡片，避免打断下一次按住说话。
          _showSpeechMessage('未识别到语音', lightweight: true);
        } else {
          _showSpeechMessage(error.message);
        }
      }
    } catch (_) {
      if (commit && mounted && sessionId == _speechSessionId) {
        _showSpeechMessage('语音识别失败，请再试一次。');
      }
    } finally {
      if (!mounted || sessionId != _speechSessionId) return;
      setState(() {
        _speechStarting = false;
        _isListening = false;
        _speechFinishing = false;
      });
      // 语音识别成功后也不主动弹出软键盘：文字保留在输入框里，
      // 用户可以直接再次按住麦克风追加第二段；需要修改时再点正文进入键盘编辑。
      // 这样“说一段 → 再说一段 → 最后发送”和“说完后手动改字”都顺畅。
    }
  }

  void _showSpeechMessage(String message, {bool lightweight = false}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar(reason: SnackBarClosedReason.hide)
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            textAlign: lightweight ? TextAlign.center : TextAlign.start,
            style: TextStyle(
              color: Colors.white,
              fontSize: lightweight ? 13 : 13,
              fontWeight: lightweight ? FontWeight.w600 : FontWeight.w400,
              shadows: lightweight
                  ? const <Shadow>[
                      Shadow(
                        color: Color(0xB3000000),
                        blurRadius: 5,
                        offset: Offset(0, 1),
                      ),
                    ]
                  : null,
            ),
          ),
          duration: Duration(milliseconds: lightweight ? 650 : 1400),
          behavior: SnackBarBehavior.floating,
          // 可立即重试的语音轻提示（如“说话太短了 / 未识别到语音”）
          // 不显示黑色卡片背景，只保留白字 + 轻微阴影。
          backgroundColor: lightweight
              ? Colors.transparent
              : Colors.black.withOpacity(.72),
          elevation: lightweight ? 0 : 4,
          padding: EdgeInsets.symmetric(
            horizontal: lightweight ? 4 : 14,
            vertical: lightweight ? 2 : 9,
          ),
          width: lightweight ? 112 : null,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(lightweight ? 0 : 12),
          ),
        ),
      );
  }

  Widget _buildReferencedItemChip(NovelInventoryItem item) {
    return _ReferencedInventoryChip(
      item: item,
      name: inventoryTextOnly(_referenceName(item),fallback:'未命名物品'),
      onRemove: () => _removeInventoryReference(item),
    );
  }

  @override
  void dispose() {
    _removeInventoryOverlay();
    _speechSessionId++;
    _micHeld = false;
    _speechLimitTimer?.cancel();
    _speechLimitTimer = null;
    _speechHoldWatch?.stop();
    _speechHoldWatch = null;
    widget.controller.removeListener(_update);
    widget.focusNode.removeListener(_updateFocus);
    widget.gameController?.removeListener(_onGameControllerChanged);
    unawaited(_asr.dispose());
    super.dispose();
  }

  void _reportLayoutHeight() {
    if (widget.onLayoutHeightChanged == null) return;

    void measure() {
      if (!mounted) return;
      final renderObject = _layoutMeasureKey.currentContext?.findRenderObject();
      if (renderObject is! RenderBox || !renderObject.hasSize) return;
      final height = renderObject.size.height;
      if ((_lastReportedLayoutHeight - height).abs() < .5) return;
      _lastReportedLayoutHeight = height;
      widget.onLayoutHeightChanged?.call(height);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => measure());
    // 上下文行用 AnimatedContainer 改变高度；动画结束后再量一次最终值，
    // 让 Stack/Positioned 宿主拿到稳定的 bottom inset。
    Future<void>.delayed(const Duration(milliseconds: 350), measure);
  }

 @override
  Widget build(BuildContext context) {
    final input = _buildInput(context);
    final controller = widget.gameController;
    if (controller == null || !widget.isExploring) return input;
    return NovelMovementFade(
      snapshots: controller.scenePositionUpdates,
      sceneId: controller.sceneMap.currentSceneId,
      enabled: widget.isExploring,
      child: input,
    );
  }

  Widget _buildInput(BuildContext context) {
    // 用 LayoutBuilder 拿"父级实际分给自己的宽度"，而不是整个设备屏幕宽度。
    // 探索模式等场景下父级会把可用宽度压缩到 55%，这里必须跟着变窄，
    // 否则下面 screenWidth * 0.15 的 margin 算的是全屏比例，会和外层的
    // 压缩叠加，导致胶囊比预期窄得多、也不在父级分给的区域里居中。
    return NovelItemReferenceTarget(
      enabled: _interactionEnabled,
      onReferenced: (item) {
        final owned = _referenceableInventoryItems().where((i) => i.id == item.id).firstOrNull;
        if (owned == null) return;
        if (!_isItemReferenced(owned)) unawaited(_pickReference(owned));
        widget.focusNode.unfocus();
      },
      child: LayoutBuilder(
      builder: (context, constraints) {
    final screenWidth = constraints.maxWidth.isFinite
        ? constraints.maxWidth
        : MediaQuery.sizeOf(context).width;
    final interactionEnabled = _interactionEnabled;
    final forcedBattlePending = widget.gameController?.forcedBattlePending ?? false;
    final speaking = _micHeld || _isListening || _speechStarting;
    final speechBusy = speaking || _speechFinishing;
    final referencedItems = _activeReferencedItems();
    final canSend = interactionEnabled &&
        (_hasText || referencedItems.isNotEmpty || widget.moneyReference.isNotEmpty) &&
        !speaking &&
        !_speechFinishing;
    final focused = _typingEnabled && widget.focusNode.hasFocus;
    final glassActive = focused;
    final lowPowerEffects = _useLowPowerNovelEffects(context);
    final micEnabled = interactionEnabled && !_speechFinishing;
    final inventoryPickerOpen = _inventoryOverlay != null;
    final viewport = NovelViewportMetrics.of(
      context,
      desktopMode: widget.gameController?.desktopMode ?? false,
    );
    final shortViewport = viewport.shortViewport;
    final targetActorName = widget.targetActorName.trim();
    final targetActorActive = targetActorName.isNotEmpty;
    final showVoiceHint = focused && widget.isExploring && !targetActorActive &&
        !forcedBattlePending && referencedItems.isEmpty && widget.moneyReference.isEmpty;
    final contextChips = <Widget>[
      if (targetActorActive)
        _TargetActorContextChip(
          name: targetActorName,
          mode: widget.targetActorMode,
          avatarUrl: widget.targetActorAvatarUrl.trim(),
          portraitUrl: widget.targetActorPortraitUrl.trim(),
          onClear: widget.onClearTargetActor,
        ),
      if (widget.moneyReference.isNotEmpty)
        _ReferencedInventoryChip(name: widget.moneyReference, onRemove: () => widget.onRemoveMoney?.call()),
      for (final item in referencedItems) _buildReferencedItemChip(item),
    ];
    _reportLayoutHeight();

    // 如果选中了目标角色（targetActorActive为true），胶囊也会自动展开
    final isCapsule = !focused && !_hasText && !speechBusy && !targetActorActive;
    // 探索场景只要未聚焦，幸运卡和输入框就保持同一套紧凑尺寸。
    final compactExploration = widget.isExploring && !focused;
    final capsuleRadius = isCapsule ? 26.0 : 10.0;
    final inputMargin = compactExploration ? 0.0 : screenWidth *
        (isCapsule ? .15 : (focused ? .025 : .05));
    final avatarLeft = inputMargin + (widget.luckyCardCount > 0
        ? (compactExploration ? 38.0 : (shortViewport ? 50.0 : 54.0)) : 0.0);

    // 提取输入框主体，以便根据聚焦状态动态决定是否包裹毛玻璃效果
    final Widget inputContent = AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      constraints: BoxConstraints(
        minHeight: compactExploration ? _explorationInputHeight : (shortViewport ? 44.0 : 50.0),
        maxHeight: shortViewport ? 118 : 158,
      ),
      padding: EdgeInsets.fromLTRB(
        compactExploration ? 10 : (isCapsule ? 16 : (shortViewport ? 8 : 10)),
        compactExploration ? 2 : (isCapsule ? 2 : (shortViewport ? 4 : 6)),
        compactExploration ? 3 : 5,
        compactExploration ? 2 : (isCapsule ? 2 : (shortViewport ? 4 : 6)),
      ),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(
          speechBusy
              ? .10
              : (focused
                  ? (lowPowerEffects ? .13 : .12)
                  : (isCapsule ? .28 : .15)),
        ),
        borderRadius: BorderRadius.circular(capsuleRadius),
        border: Border.all(
          color: speechBusy
              ? NovelPalette.accent.withOpacity(.68)
              : Colors.white.withOpacity(
                  focused ? .30 : (isCapsule ? .25 : .12),
                ),
          width: speechBusy ? .95 : .85,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          if (widget.gameController != null) ...<Widget>[
            Padding(
              padding: const EdgeInsets.only(bottom: 1),
              child: CompositedTransformTarget(
                key: _inventoryAnchor,
                link: _inventoryLink,
                child: TapRegion(
                  groupId: _inventoryLink,
                  child: Tooltip(
                  message: '引用物品',
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    width: compactExploration ? 26 : (shortViewport ? 29 : 32),
                    height: compactExploration ? 26 : (shortViewport ? 30 : 34),
                    alignment: Alignment.center,
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: interactionEnabled && !speechBusy
                            ? _toggleInventoryPicker
                            : null,
                        borderRadius: BorderRadius.circular(isCapsule ? 16 : 0),
                        splashColor: Colors.white.withOpacity(.055),
                        highlightColor: Colors.white.withOpacity(.035),
                        hoverColor: Colors.white.withOpacity(.025),
                        child: Center(
                          child: Icon(
                            Icons.add_rounded,
                            size: shortViewport ? 19 : 21,
                            color: Colors.white.withValues(
                              alpha: inventoryPickerOpen ? .96 :
                                  interactionEnabled && !speechBusy ? .65 : .24,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],
          Expanded(
            child: Focus(
              onKeyEvent: _handleInputKey,
              child: TextField(
                onTapOutside: (_) => widget.focusNode.unfocus(),
                controller: widget.controller,
                focusNode: widget.focusNode,
                enabled: _typingEnabled && !speaking && !_speechFinishing,
                minLines: 1,
                maxLines: 5,
                keyboardType: TextInputType.multiline,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _submit(),
                cursorColor: targetActorActive
                    ? Colors.white.withOpacity(.92)
                    : NovelPalette.accent,
                style: TextStyle(
                  color: const Color(0xFFF4F3EE),
                  fontSize: shortViewport ? 13.4 : 14,
                  height: shortViewport ? 1.28 : 1.35,
                  fontWeight: FontWeight.w400,
                ),
                decoration: InputDecoration(
                  hintText: forcedBattlePending
                      ? '当前袭击已经发生，请继续阅读…'
                      : _speechFinishing
                          ? '正在转文字…'
                          : speaking
                              ? '正在听… 松开后转成文字'
                              : targetActorActive
                                  ? (widget.targetActorPlaceholder.trim().isNotEmpty
                                      ? widget.targetActorPlaceholder
                                      : widget.targetActorMode == 'landmark' ? '想怎么做？例如掀开看看…'
                                      : widget.targetActorMode == 'interaction' ? '对$targetActorName做什么？' : '对$targetActorName说…')
                                  : (widget.luckyCardActive
                                      ? '运气已加持…'
                                      : !widget.isExploring ? '说点什么，或描述你的行动…'
                                      : showVoiceHint && !_hasText ? '对附近的人说…' : '你想要说什么…'),
                  hintStyle: TextStyle(
                    color: speechBusy
                        ? Colors.white.withOpacity(.58)
                        : Colors.white.withOpacity(
                            targetActorActive
                                ? (focused ? .42 : .30)
                                : (focused ? .48 : .32),
                          ),
                    fontSize: shortViewport ? 12.5 : 13.2,
                    fontWeight: FontWeight.w400,
                  ),
                  isDense: true,
                  contentPadding: EdgeInsets.only(
                    top: compactExploration ? 2.0 : (isCapsule ? (shortViewport ? 3.0 : 5.0) : (shortViewport ? 6.0 : 8.0)),
                    bottom: compactExploration ? 3.0 : (isCapsule ? (shortViewport ? 5.0 : 7.0) : (shortViewport ? 9.0 : 12.0)),
                  ),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Padding(
            padding: const EdgeInsets.only(bottom: 1),
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: micEnabled
                  ? (_) => unawaited(_beginHoldListening())
                  : null,
              onPointerUp: micEnabled
                  ? (_) => unawaited(_finishHoldListening())
                  : null,
              onPointerCancel: micEnabled
                  ? (_) => unawaited(_finishHoldListening(commit: false))
                  : null,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 120),
                opacity: !micEnabled
                    ? .30
                    : (speaking ? 1.0 : (canSend ? .58 : .88)),
                child: AnimatedScale(
                  scale: speaking ? 1.08 : 1,
                  duration: const Duration(milliseconds: 120),
                  curve: Curves.easeOutCubic,
                  child: SizedBox(
                    width: compactExploration ? 26 : (shortViewport ? 30 : 33),
                    height: compactExploration ? 26 : (shortViewport ? 30 : 33),
                    child: CustomPaint(
                      painter: _CutoutVoiceWavePainter(
                        speaking: speaking,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (canSend && !speechBusy) ...<Widget>[
            const SizedBox(width: 2),
            Padding(
              padding: const EdgeInsets.only(bottom: 1),
              child: AnimatedScale(
                duration: const Duration(milliseconds: 150),
                curve: Curves.easeOutCubic,
                scale: canSend ? 1.0 : .96,
                child: SizedBox(
                  width: shortViewport ? 31 : 34,
                  height: shortViewport ? 31 : 34,
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(isCapsule ? 16 : 0),
                      onTap: _submit,
                      splashColor: Colors.white.withOpacity(.06),
                      highlightColor: Colors.white.withOpacity(.035),
                      hoverColor: Colors.white.withOpacity(.025),
                      child: Center(
                        child: Icon(
                          Icons.arrow_upward_rounded,
                          size: shortViewport ? 17 : 18,
                          color: Colors.white.withOpacity(.96),
                          shadows: const <Shadow>[
                            Shadow(
                              color: Color(0x66000000),
                              blurRadius: 4,
                              offset: Offset(0, 1),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );

    return AnimatedOpacity(
      key: _layoutMeasureKey,
      opacity: interactionEnabled ? 1 : .50,
      duration: const Duration(milliseconds: 160),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // 上方引用物品/目标的标签区
          AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            height: contextChips.isEmpty ? 0 : (targetActorActive ? 40 : 38),
            child: contextChips.isEmpty
                ? const SizedBox.shrink()
                : Padding(
                    padding: EdgeInsets.only(bottom: 6, left: avatarLeft),
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      itemCount: contextChips.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 5),
                      itemBuilder: (context, index) => contextChips[index],
                    ),
                  ),
          ),
          // 下方输入框与幸运卡主行
          AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            margin: EdgeInsets.symmetric(
              horizontal: inputMargin,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                // 1. 将幸运卡放置在输入框左侧贴合
                if (widget.luckyCardCount > 0) ...<Widget>[
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 320),
                    curve: Curves.easeOutCubic,
                    width: compactExploration ? 34 : (shortViewport ? 44 : 48),
                    height: compactExploration ? 34 : (shortViewport ? 44 : 48),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: <Widget>[
                        Positioned.fill(
                          child: ClipOval(
                            // 取消幸运卡的毛玻璃 (_AdaptiveBackdropBlur)
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 240),
                              curve: Curves.easeOutCubic,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: widget.luckyCardActive
                                    ? Colors.white.withOpacity(.18)
                                    : Colors.white.withOpacity(.045),
                                border: Border.all(
                                  color: widget.luckyCardActive
                                      ? Colors.white.withOpacity(.90)
                                      : Colors.white.withOpacity(.12),
                                  width: widget.luckyCardActive ? 1.2 : .65,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned.fill(
                          child: Material(
                            color: Colors.transparent,
                            shape: const CircleBorder(),
                            clipBehavior: Clip.hardEdge,
                            child: InkWell(
                              onTap: interactionEnabled ? widget.onToggleLuckyCard : null,
                              child: Padding(
                                padding: EdgeInsets.all(compactExploration ? 5 : 7),
                                child: NovelArtwork(
                                  assetCandidates: <String>['assets/images/lucky_card.webp'],
                                  fit: BoxFit.contain,
                                  fallbackIcon: Icons.auto_awesome_outlined,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: compactExploration ? -1 : -2,
                          right: compactExploration ? -1 : -2,
                          child: Container(
                            constraints: BoxConstraints(minWidth: compactExploration ? 13 : 15),
                            height: compactExploration ? 13 : 15,
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: NovelPalette.text,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              '${widget.luckyCardCount}',
                              style: TextStyle(
                                color: Color(0xFF111512),
                                fontSize: compactExploration ? 7.5 : 8.5,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // 贴合后加一点点右边距
                  SizedBox(width: compactExploration ? 4 : 6),
                ],

                // 2. 占据剩余空间的输入框部分
                // 2. 占据剩余空间的输入框部分
                // 2. 占据剩余空间的输入框部分
                Expanded(
                  child: Listener(
                    key: _textFieldKey, // 将 Key 绑定在这里
                    behavior: HitTestBehavior.opaque,
                    // Complete the tap before focus expands the exploration composer.
                    // A rebuild between down/up can otherwise move the field away
                    // from the original gesture and leave its keyboard disconnected.
                    onPointerUp: (_) {
                      if (interactionEnabled && !speaking && !_speechFinishing) {
                        widget.focusNode.requestFocus();
                      }
                    },
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(capsuleRadius),
                      // 修复：使用 Stack 保证 inputContent 树层级稳定，防止 TextField 重建丢键盘
                      child: Stack(
                        children: <Widget>[
                          // 终极修复：永远保留底层 Positioned 占位，绝不能用 if 动态增减节点！
                          // 这样能保证 inputContent 永远在第 1 位，不会因为索引偏移而被系统卸载重建。
                          Positioned.fill(
                            child: glassActive
                                ? _AdaptiveBackdropBlur(
                                    sigma: 6,
                                    child: const SizedBox.shrink(),
                                  )
                                : const SizedBox.shrink(), // 没聚焦时用透明空盒子占位
                          ),
                          // 输入框内容作为顶层，索引永远固定，彻底解决丢焦点问题
                          inputContent,
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
      },
    ),
    );
  }
}

class _InventoryReferenceTile extends StatelessWidget {
  const _InventoryReferenceTile({
    required this.name, required this.typeLabel, required this.quantity,
    required this.referenced, required this.onTap,
  });

  final String name;
  final String typeLabel;
  final int quantity;
  final bool referenced;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: referenced,
    label: typeLabel,
    button: true,
    child: Material(
      color: referenced ? const Color(0xFFEDF5EF) : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 42),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            child: Row(children: [
              Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: 'NovelMiSans', fontSize: 14,
                  color: referenced ? const Color(0xFF35704A) : const Color(0xFF232B28),
                  fontWeight: referenced ? FontWeight.w600 : FontWeight.w500))),
              const SizedBox(width: 8),
              ConstrainedBox(constraints: const BoxConstraints(maxWidth: 86), child: Text('持有 $quantity',
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Color(0xFF727D76), fontSize: 12))),
              const SizedBox(width: 7),
              Icon(referenced ? Icons.check_rounded : Icons.add_rounded, size: 16,
                color: referenced ? const Color(0xFF35704A) : const Color(0xFF89948E)),
            ]),
          ),
        ),
      ),
    ),
  );
}

class _ReferencedInventoryChip extends StatelessWidget {
  const _ReferencedInventoryChip({required this.name, required this.onRemove, this.item});
  final String name;
  final VoidCallback onRemove;
  final NovelInventoryItem? item;

  @override
  Widget build(BuildContext context) {
    final source = item;
    return Semantics(
      button: true,
      label: '取消引用',
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onRemove,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              SizedBox.square(
                dimension: 21,
                child: source == null
                    ? const Icon(Icons.toll_rounded, size: 17, color: Color(0xFFBA914E))
                    : FittedBox(child: NovelQuickItemIcon(item: source)),
              ),
              const SizedBox(width: 5),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 92),
                child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xFF223129), fontSize: 12,
                        fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 7),
              const Icon(Icons.close_rounded, size: 15, color: Color(0xFF748179)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _TargetActorContextChip extends StatelessWidget {
  const _TargetActorContextChip({
    required this.name,
    this.avatarUrl = '',
    this.mode = 'private',
    this.portraitUrl = '',
    this.onClear,
  });

  final String name;
  final String mode;
  final String avatarUrl;
  final String portraitUrl;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final modeLabel = mode == 'landmark' ? '行动' : mode == 'story' ? '对话' : mode == 'interaction' ? '行为' : '私聊';
    return Semantics(
      button: true,
      label: '取消与$name的$modeLabel',
      child: Tooltip(
        message: '点击取消与$name的$modeLabel',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onClear,
          child: Row(mainAxisSize:MainAxisSize.min,children:[
          Container(
            width: 34,
            height: 34,
            padding: const EdgeInsets.all(.5),
            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
            child: _TargetActorMiniAvatar(name: name, avatarUrl: avatarUrl,
              portraitUrl: portraitUrl, size: 33),
          ),
          const SizedBox(width:5),
          Text(modeLabel,style:const TextStyle(color:Colors.white,fontSize:11,fontWeight:FontWeight.w700,
            shadows:[Shadow(color:Colors.black87,blurRadius:3)])),
          ]),
        ),
      ),
    );
  }

}

class _TargetActorMiniAvatar extends StatelessWidget {
  const _TargetActorMiniAvatar({
    required this.name,
    required this.avatarUrl,
    required this.portraitUrl,
    required this.size,
  });

  final String name;
  final String avatarUrl;
  final String portraitUrl;
  final double size;

  Widget _initialFallback() {
    final cleanName = name.trim();
    final initial = cleanName.isEmpty
        ? '？'
        : String.fromCharCodes(cleanName.runes.take(1));
    return _AvatarFallback(
      initial: initial,
      size: size,
      radius: BorderRadius.circular(size / 2),
    );
  }

  Widget _portraitFallback(String cleanPortrait) {
    Widget image;
    if (cleanPortrait.startsWith('http://') ||
        cleanPortrait.startsWith('https://')) {
      image = Image.network(
        cleanPortrait,
        key: ValueKey<String>('target-portrait-$cleanPortrait'),
        width: size,
        height: size,
        fit: BoxFit.cover,
        alignment: Alignment.topCenter,
        gaplessPlayback: true,
        filterQuality: FilterQuality.high,
        errorBuilder: (_, __, ___) => _initialFallback(),
      );
    } else if (cleanPortrait.startsWith('assets/')) {
      image = Image.asset(
        cleanPortrait,
        key: ValueKey<String>('target-portrait-$cleanPortrait'),
        width: size,
        height: size,
        fit: BoxFit.cover,
        alignment: Alignment.topCenter,
        filterQuality: FilterQuality.high,
        errorBuilder: (_, __, ___) => _initialFallback(),
      );
    } else {
      return _initialFallback();
    }

    // 和右侧“附近角色”保持同一套立绘回退：放大并从顶部居中裁切，
    // 小圆头像里优先看到脸部 + 上半身，而不是整张立绘缩成一个小人。
    return Transform.scale(
      scale: 1.42,
      alignment: Alignment.topCenter,
      child: image,
    );
  }

  @override
  Widget build(BuildContext context) {
    // NovelGamePage 为了不扩散修改 NovelDialogPanel / footer 的接口，
    // 会把 avatar + portrait 封装进既有 targetActorAvatarUrl 字符串。
    // 其它旧调用仍可继续直接传普通 URL，完全向后兼容。
    var cleanAvatar = avatarUrl.trim();
    var cleanPortrait = portraitUrl.trim();
    const sourceMarker = 'novel-target\u001F';
    if (avatarUrl.startsWith(sourceMarker)) {
      final parts = avatarUrl.split('\u001F');
      cleanAvatar = parts.length > 1 ? parts[1].trim() : '';
      if (cleanPortrait.isEmpty && parts.length > 2) {
        cleanPortrait = parts[2].trim();
      }
    }

    final hasIndependentAvatar = cleanAvatar.isNotEmpty &&
        (cleanPortrait.isEmpty || cleanAvatar != cleanPortrait);

    Widget portraitFallback() => _portraitFallback(cleanPortrait);

    Widget image;
    if (!hasIndependentAvatar) {
      image = portraitFallback();
    } else if (cleanAvatar.startsWith('http://') ||
        cleanAvatar.startsWith('https://')) {
      image = Image.network(
        cleanAvatar,
        key: ValueKey<String>('target-avatar-$cleanAvatar'),
        width: size,
        height: size,
        fit: BoxFit.cover,
        alignment: Alignment.topCenter,
        gaplessPlayback: true,
        filterQuality: FilterQuality.high,
        errorBuilder: (_, __, ___) => portraitFallback(),
      );
    } else if (cleanAvatar.startsWith('assets/')) {
      image = Image.asset(
        cleanAvatar,
        key: ValueKey<String>('target-avatar-$cleanAvatar'),
        width: size,
        height: size,
        fit: BoxFit.cover,
        alignment: Alignment.topCenter,
        filterQuality: FilterQuality.high,
        errorBuilder: (_, __, ___) => portraitFallback(),
      );
    } else {
      image = portraitFallback();
    }

    return Container(
      width: size,
      height: size,
      foregroundDecoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.white.withOpacity(.40),
          width: .8,
        ),
      ),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withOpacity(.16),
            blurRadius: 6,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: ClipOval(child: image),
    );
  }
}

class _AvatarFallback extends StatelessWidget {
  const _AvatarFallback({
    required this.initial,
    required this.size,
    required this.radius,
  });

  final String initial;
  final double size;
  final BorderRadius radius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: radius,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        color: Colors.white.withOpacity(.070),
        child: Text(
          initial,
          maxLines: 1,
          overflow: TextOverflow.clip,
          style: TextStyle(
            color: Colors.white.withOpacity(.86),
            fontSize: size * .48,
            height: 1,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

Future<int?> showNovelItemQuantity(BuildContext context, NovelInventoryItem item,
    {required String action}) async {
  final input = TextEditingController(text: '1');
  final route = DialogRoute<int>(
    context: context,
    barrierColor: Colors.black26,
    builder: (dialog) => StatefulBuilder(builder: (context, update) {
      final count = int.tryParse(input.text) ?? 0;
      final valid = count > 0 && count <= item.quantity;
      void change(int n) => update(() {
        input.text = n.clamp(1, item.quantity).toString();
      });
      void confirm() {
        if (valid) Navigator.pop(dialog, count);
      }
      return Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: SizedBox(width: 284, child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Expanded(child: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xff21332b)))),
              Text('持有 ${item.quantity}', style: const TextStyle(fontSize: 12, color: Color(0xff738078))),
            ]),
            const SizedBox(height: 14),
            DecoratedBox(
              decoration: BoxDecoration(color: const Color(0xfff3f6f4), borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                IconButton(onPressed: count > 1 ? () => change(count - 1) : null,
                    icon: const Icon(Icons.remove, size: 18)),
                Expanded(child: TextField(
                  controller: input, textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(isDense: true, filled: false,
                      border: InputBorder.none, focusedBorder: InputBorder.none, enabledBorder: InputBorder.none),
                  style: const TextStyle(fontSize: 16, color: Color(0xff21332b)),
                  onChanged: (_) => update(() {}), onSubmitted: (_) => confirm(),
                )),
                IconButton(onPressed: count < item.quantity ? () => change(count + 1) : null,
                    icon: const Icon(Icons.add, size: 18)),
                TextButton(onPressed: () => change(item.quantity),
                    style: TextButton.styleFrom(foregroundColor: NovelPalette.accentDeep),
                    child: const Text('全部')),
              ]),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: TextButton(onPressed: () => Navigator.pop(dialog),
                style: TextButton.styleFrom(foregroundColor: const Color(0xff657169)), child: const Text('取消'))),
              Expanded(flex: 2, child: FilledButton(onPressed: valid ? confirm : null,
                style: FilledButton.styleFrom(backgroundColor: NovelPalette.accent, foregroundColor: Colors.white),
                child: Text('确认$action'))),
            ]),
          ]),
        )),
      );
    }),
  );
  final result = await Navigator.of(context, rootNavigator: true).push(route);
  unawaited(route.completed.then((_) => input.dispose()));
  return result;
}
