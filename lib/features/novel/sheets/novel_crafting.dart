part of '../novel_sheets.dart';

class NovelCraftingDialog extends StatefulWidget {
  const NovelCraftingDialog({
    super.key,
    required this.items,
    required this.submit,
  });
  final List<NovelInventoryItem> items;
  final Future<JsonMap> Function(String, List<JsonMap>) submit;

  @override
  State<NovelCraftingDialog> createState() => _CraftingState();
}

class _CraftingState extends State<NovelCraftingDialog> {
  final goal = TextEditingController();
  final quantities = <String, int>{};
  bool busy = false;
  String notice = '';
  JsonMap? result;
  static const muted = TextStyle(
    color: _inventoryMuted,
    fontSize: 12,
    height: 1.55,
  );
  static const title = TextStyle(
    color: _inventoryText,
    fontSize: 16,
    fontWeight: FontWeight.w600,
  );

  @override
  void dispose() {
    goal.dispose();
    super.dispose();
  }

  bool ingredient(NovelInventoryItem item) =>
      item.supplyLabel.isNotEmpty && item.supplyKind != 'tool';
  void change(NovelInventoryItem item, int n) {
    if (busy || result != null) return;
    setState(() {
      notice = '';
      if (n == 0) {
        quantities.remove(item.id);
      } else if (!quantities.containsKey(item.id) && quantities.length >= 5) {
        notice = '最多选择 5 种物品';
      } else if (n <= item.quantity) {
        quantities[item.id] = n;
      }
    });
  }

  Future<void> craft() async {
    if (busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      notice = '';
    });
    try {
      final response = await widget.submit(goal.text.trim(), [
        for (final e in quantities.entries) {'id': e.key, 'quantity': e.value},
      ]);
      if (!mounted) return;
      if (response.isEmpty) {
        notice = '场景已切换，请重新打开背包核对结果';
      } else if (response['preview'] == true) {
        notice = stringValue(response['summary']);
      } else {
        result = response;
      }
    } on NovelBackendException catch (e) {
      notice = e.message;
    } catch (_) {
      notice = '未收到制作结果，请先核对背包';
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Widget row(NovelInventoryItem item) {
    final n = quantities[item.id] ?? 0;
    final selected = n > 0;
    final canUse = ingredient(item);
    Widget step(IconData icon, int value) => IconButton(
      icon: Icon(icon, size: 16),
      color: _inventoryText,
      constraints: const BoxConstraints.tightFor(width: 36, height: 40),
      onPressed: value > item.quantity ? null : () => change(item, value),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 0),
      child: Material(
        color: selected
            ? Colors.white.withValues(alpha: 0.04)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => change(item, selected ? 0 : 1),
          child: Padding(
            padding: const EdgeInsets.only(left: 12, right: 6),
            child: SizedBox(
              height: 47,
              child: Row(
                children: [
                  Icon(
                    selected ? Icons.check_rounded : Icons.add_rounded,
                    color: selected ? _inventoryAccent : Colors.white30,
                    size: 16,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            _itemName(item),
                            style: title.copyWith(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text('×${item.quantity}', style: muted),
                      ],
                    ),
                  ),
                  if (!canUse)
                    const Padding(
                      padding: EdgeInsets.only(right: 10),
                      child: Text('保留', style: muted),
                    ),
                  if (selected && canUse && item.quantity > 1) ...[
                    step(Icons.remove, n - 1),
                    Text('$n', style: title),
                    step(Icons.add, n + 1),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget materials() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          const Text('选择物品', style: title),
          const Spacer(),
          Text('${quantities.length} / 5', style: muted),
        ],
      ),
      const SizedBox(height: 12),
      Expanded(
        child: widget.items.isEmpty
            ? const Center(child: Text('背包里还没有可用物品', style: muted))
            : ListView.separated(
                separatorBuilder: (_, i) => const SizedBox(height: 9),
                itemCount: widget.items.length,
                itemBuilder: (_, i) => row(widget.items[i]),
              ),
      ),
    ],
  );

  Widget editor({required bool compact}) {
    final chosen = widget.items.where((i) => quantities.containsKey(i.id));
    final ready =
        quantities.length >= 2 &&
        chosen.any(ingredient) &&
        goal.text.trim().isNotEmpty &&
        !busy;
    final fields = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('制造目标', style: title),
        const SizedBox(height: 12),
        TextField(
          controller: goal,
          enabled: !busy,
          maxLength: 48,
          style: title.copyWith(fontSize: 15),
          onChanged: (_) => setState(() {
            notice = '';
          }),
          decoration: InputDecoration(
            counterText: '',
            hintText: '例如  简易长矛',
            hintStyle: muted.copyWith(fontSize: 14),
            filled: true,
            fillColor: Colors.white.withValues(alpha: .075),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (compact)
          const SizedBox.shrink()
        else if (chosen.isEmpty)
          const Text('从背包中选择原料，也可以带上工具', style: muted)
        else
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              for (final i in chosen)
                Text(
                  '${_itemName(i)}${ingredient(i) ? " ×${quantities[i.id]}" : "（保留）"}',
                  style: muted.copyWith(color: _inventoryText),
                ),
            ],
          ),
        const SizedBox(height: 12),
        Text(
          notice.isNotEmpty
              ? notice
              : quantities.length < 2
              ? '至少选择 2 种不同物品，包含 1 种原料'
              : !chosen.any(ingredient)
              ? '还需要选择一种原料'
              : '消耗 5～12 点体力，今日体力上限同步降低\n普通失败保留原料，大失败损坏 1 份原料',
          style: notice.isEmpty
              ? muted
              : muted.copyWith(color: const Color(0xffffc594)),
        ),
      ],
    );
    final button = FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: _inventoryAccent,
        textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          letterSpacing: 1,
        ),
        foregroundColor: Colors.black,
        disabledForegroundColor: Colors.white54,
        disabledBackgroundColor: Colors.white10,
        minimumSize: const Size.fromHeight(54),
      ),
      onPressed: ready ? craft : null,
      child: Text(busy ? '正在判定…' : '开始合成'),
    );
    return LayoutBuilder(
      builder: (_, bounds) {
        if (bounds.maxHeight < 145) {
          return ListView(
            padding: EdgeInsets.zero,
            children: [fields, const SizedBox(height: 12), button],
          );
        }
        return Column(
          children: [
            Expanded(child: SingleChildScrollView(child: fields)),
            const SizedBox(height: 12),
            button,
          ],
        );
      },
    );
  }

  Widget receipt(JsonMap data) {
    final dice = asJsonMap(data['dice']);
    final product = asJsonMap(data['acquired']);
    final used = asJsonList(data['used_materials']).map(asJsonMap);
    return ListView(
      children: [
        Text(
          "${dice['label']}    ·    骰点 ${dice['roll']} / 难度 ${dice['dc']}",
          style: title.copyWith(
            color: product.isEmpty ? const Color(0xffffc594) : _inventoryAccent,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          product.isEmpty
              ? '${goal.text.trim()} 未制成'
              : "${product['name']}  × 1   ·   ${data['category']}",
          style: title,
        ),
        if (product.isNotEmpty)
          Text(stringValue(product['description']), style: muted),
        const SizedBox(height: 12),
        Text(
          used.isEmpty
              ? '原料已保留'
              : used.map((r) => "${r['name']} −${r['quantity']}").join('   '),
          style: muted,
        ),
        Text("体力与今日上限 −${data['spent']}", style: muted),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('返回背包', style: TextStyle(color: _inventoryText)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Dialog(
      backgroundColor: _inventoryInk,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      shape: _inventoryDialogShape,
      elevation: 12,
      shadowColor: Colors.black54,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 602, maxHeight: 370),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
          child: Column(
            children: [
              Row(
                children: [
                  Text(
                    '制造',
                    style: title.copyWith(
                      fontSize: 20,
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: busy ? null : () => Navigator.pop(context),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: _inventoryMuted,
                      size: 21,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 8),
              Expanded(
                child: LayoutBuilder(
                  builder: (_, size) {
                    final right = result == null
                        ? editor(compact: size.maxHeight < 265)
                        : receipt(result!);
                    if (size.maxHeight < 160) return right;
                    final wide = size.maxWidth >= 485;
                    if (!wide && result != null) return right;
                    return Flex(
                      direction: wide ? Axis.horizontal : Axis.vertical,
                      children: [
                        Expanded(
                          child: AbsorbPointer(
                            absorbing: busy || result != null,
                            child: materials(),
                          ),
                        ),
                        SizedBox(width: wide ? 24 : 0, height: wide ? 0 : 16),
                        Expanded(child: right),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _ForgeMark extends StatelessWidget {
  const _ForgeMark(this.color, this.size);
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _ForgePainter(color));
}

class _ForgePainter extends CustomPainter {
  const _ForgePainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 28);
    canvas.translate(14, 14);
    canvas.rotate(math.pi / 4);
    final ink = Paint()..color = color;
    final head = Path()
      ..moveTo(-12, -10)
      ..quadraticBezierTo(-12, -11, -11, -11)
      ..lineTo(-7, -11)
      ..lineTo(-5, -10)
      ..lineTo(-3, -11)
      ..lineTo(4, -11)
      ..quadraticBezierTo(9, -11, 12, -4)
      ..quadraticBezierTo(8, -6, 4, -5)
      ..lineTo(2, -3)
      ..lineTo(-3, -3)
      ..lineTo(-5, -5)
      ..lineTo(-7, -4)
      ..lineTo(-11, -4)
      ..quadraticBezierTo(-12, -4, -12, -5)
      ..close();
    canvas.drawPath(head, ink);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(-3, -2, 2, 14),
        const Radius.circular(1.5),
      ),
      ink,
    );
  }

  @override
  bool shouldRepaint(_ForgePainter oldDelegate) => oldDelegate.color != color;
}
