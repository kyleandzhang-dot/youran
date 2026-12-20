part of '../novel_sheets.dart';

// ============================================================================
// 道具兑换 / 商城页
// 页面入口 / 对外入口：
//   - showNovelStoreSheet(...)
// ============================================================================

Future<void> showNovelStoreSheet(
  BuildContext context,
  NovelGameController controller,
) async {
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '关闭道具兑换',
    barrierColor: Colors.black.withValues(alpha: .24),
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (dialogContext, _, __) {
      return SafeArea(
        minimum: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540, maxHeight: 580),
            child: Material(
              color: const Color(0xFFFAFBF9),
              borderRadius: BorderRadius.circular(22),
              clipBehavior: Clip.antiAlias,
              child: _StoreSheet(controller: controller),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, .035),
          end: Offset.zero,
        ).animate(curved),
        child: FadeTransition(opacity: curved, child: child),
      );
    },
  );
}

class _StoreSheet extends StatefulWidget {
  const _StoreSheet({required this.controller});
  final NovelGameController controller;

  @override
  State<_StoreSheet> createState() => _StoreSheetState();
}

class _StoreSheetState extends State<_StoreSheet> {
  String busy = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _fetchShopData();
  }

  Future<void> _fetchShopData() async {
    await widget.controller.refreshShop();
    if (mounted) {
      setState(() {
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final viewportWidth = MediaQuery.of(context).size.width;
        final horizontalPadding = viewportWidth >= 600 ? 16.0 : 10.0;
        return Stack(
          children: <Widget>[
            ColoredBox(
              color: const Color(0xFFFAFBF9),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _StoreHeader(
                    score: widget.controller.score.total,
                    onClose: () => Navigator.of(context).pop(),
                  ),
                  Flexible(
                    child: _loading
                        ? const Center(
                            heightFactor: 4,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Color(0xFF7C8B96),
                            ),
                          )
                        : widget.controller.shopItems.isEmpty
                        ? const _EmptyState(text: '暂无可兑换物品')
                        : ListView.separated(
                            shrinkWrap: true,
                            padding: EdgeInsets.fromLTRB(
                              horizontalPadding,
                              4,
                              horizontalPadding,
                              16,
                            ),
                            itemCount: widget.controller.shopItems.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final item = widget.controller.shopItems[index];
                              final affordable =
                                  widget.controller.score.total >= item.price;
                              return _ItemCard(
                                iconUrl: item.imageUrl,
                                itemType: item.itemType,
                                fallback: _itemFallback(item.itemType),
                                name: item.name,
                                description: item.description,
                                badge: '已拥有 ${item.quantity}',
                                actionText: '${item.price}',
                                showPointIcon: true,
                                loading: busy == item.itemType,
                                enabled: affordable && busy.isEmpty,
                                onAction: () async {
                                  if (busy.isNotEmpty) return;
                                  setState(() => busy = item.itemType);
                                  try {
                                    await widget.controller.buyShopItem(item);
                                  } finally {
                                    if (mounted) setState(() => busy = '');
                                  }
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            if (widget.controller.hudEvent != null)
              Positioned.fill(
                child: KeyedSubtree(
                  key: ValueKey<int>(widget.controller.hudEvent!.id),
                  child: NovelHudEventOverlay(
                    event: widget.controller.hudEvent!,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _StoreHeader extends StatelessWidget {
  const _StoreHeader({required this.score, required this.onClose});

  final int score;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 10, 8, 6),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              '道具兑换',
              style: TextStyle(
                color: Color(0xFF202925),
                fontSize: 18,
                fontWeight: FontWeight.w700,
                letterSpacing: .8,
              ),
            ),
          ),
          DecoratedBox(
            decoration: const ShapeDecoration(
              color: Color(0xFFEBEFEB),
              shape: StadiumBorder(),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(6, 2, 12, 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset('assets/images/xing.webp', width: 30, height: 30),
                  const SizedBox(width: 4),
                  Text(
                    '$score',
                    style: const TextStyle(
                      color: Color(0xFF25322A),
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: '关闭',
            onPressed: onClose,
            icon: const Icon(Icons.close, size: 20, color: Color(0xFF59665C)),
          ),
        ],
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({
    required this.iconUrl,
    required this.itemType,
    required this.fallback,
    required this.name,
    required this.description,
    required this.badge,
    required this.actionText,
    required this.loading,
    required this.enabled,
    required this.onAction,
    this.showPointIcon = false,
  });

  final String iconUrl;
  final String itemType;
  final String fallback;
  final String name;
  final String description;
  final String badge;
  final String actionText;
  final bool loading;
  final bool enabled;
  final VoidCallback onAction;
  final bool showPointIcon;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 380;
    final side = compact ? 42.0 : 54.0;
    return Container(
      padding: EdgeInsets.all(compact ? 10 : 13),
      decoration: BoxDecoration(
        color: const Color(0xFFEEF1EE),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        children: [
          SizedBox.square(
            dimension: side,
            child: NovelArtwork(
              url: iconUrl,
              assetCandidates: [
                if (itemType.trim().isNotEmpty)
                  'assets/images/${itemType.trim()}.webp',
              ],
              fit: BoxFit.contain,
              fallbackText: fallback,
            ),
          ),
          SizedBox(width: compact ? 8 : 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  inventoryTextOnly(name, fallback: '道具'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF202925),
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  inventoryTextOnly(
                    description,
                    fallback: _itemTypeLabel(itemType),
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF59665F),
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
                if (badge.isNotEmpty && badge != '已拥有 0')
                  Text(
                    badge,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF35704A),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: compact ? 72 : 86,
            child: FilledButton(
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 7),
                minimumSize: const Size(0, 38),
                backgroundColor: DreamTheme.green,
                foregroundColor: const Color(0xFF1C3020),
                disabledBackgroundColor: const Color(0xFFE0E5E0),
                disabledForegroundColor: const Color(0xFF69756C),
              ),
              onPressed: loading || !enabled ? null : onAction,
              child: loading
                  ? const SizedBox.square(
                      dimension: 15,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (showPointIcon)
                            Image.asset(
                              'assets/images/xing.webp',
                              width: 26,
                              height: 26,
                            ),
                          const SizedBox(width: 3),
                          Text(
                            actionText,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  String _itemTypeLabel(String type) {
    return switch (type) {
      'misc' => '普通物品',
      'consumable' => '消耗品',
      'material' => '材料',
      'quest' => '任务道具',
      'gift' => '赠礼道具',
      'skill_book' => '技能道具',
      'lucky_card' => '特殊道具',
      _ => '故事物品',
    };
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      heightFactor: 5,
      child: Text(
        text,
        style: const TextStyle(color: Color(0xFF657169), fontSize: 14),
      ),
    );
  }
}

String _itemFallback(String type) {
  return switch (type) {
    'fate_card' => '命',
    'revert_card' => '溯',
    'gift' => '绊',
    'skill_book' => '技',
    'image_card' => '幻',
    'lucky_card' => '运',
    _ => '物',
  };
}
