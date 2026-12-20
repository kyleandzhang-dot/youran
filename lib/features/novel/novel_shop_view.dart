import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'novel_backend.dart';
import 'novel_game_controller.dart';
import 'novel_image_provider.dart';
import 'novel_models.dart';
import 'novel_widgets.dart';

class NovelShopView extends StatefulWidget {
  const NovelShopView({
    super.key,
    required this.game,
    required this.onLeave,
    required this.people,
  });
  final NovelGameController game;
  final VoidCallback onLeave;
  final List<NovelSceneBarkActor> people;
  @override
  State<NovelShopView> createState() => _ShopState();
}

class _ShopState extends State<NovelShopView> {
  NovelGameController get game => widget.game;
  late final scene = game.sceneMap.currentSceneId;
  final text = TextEditingController();
  final focus = FocusNode();
  JsonMap data = {};
  String line = '正在连接柜台…', error = '';
  bool busy = false, leaving = false, polling = false;
  NovelSceneBarkActor? other;
  Timer? poll, quoteExpiry, noticeExpiry;
  NovelHudEvent? notice;
  void trackQuote() {
    quoteExpiry?.cancel();
    final expires = intValue(order['expires']);
    if (expires <= 0) return;
    final remaining = DateTime.fromMillisecondsSinceEpoch(expires * 1000).difference(DateTime.now());
    quoteExpiry = Timer(remaining, () {
      if (mounted) setState(() => data = {...data, 'order': null});
    });
  }
  String money = '', pending = '';
  int turn = 0;
  String get currency => stringValue(data['currency']);
  JsonMap get order => asJsonMap(data['order']);
  String get portrait => other?.portraitUrl ?? stringValue(data['portrait']);

  @override
  void initState() {
    super.initState();
    unawaited(request('shop_open'));
    poll = Timer.periodic(const Duration(seconds: 4), (timer) async {
      if (timer.tick > 75 || stringValue(data['portrait']).isNotEmpty) {
        timer.cancel();
        return;
      }
      if (busy || polling || data.isEmpty) return;
      polling = true;
      try {
        final result = await call('shop_status', {});
        if (mounted && stringValue(result['portrait']).isNotEmpty)
          setState(() => data['portrait'] = result['portrait']);
      } catch (_) {
        /* An intermittent portrait fetch need not block the register. */
      } finally {
        polling = false;
      }
    });
  }

  @override
  void dispose() {
    noticeExpiry?.cancel();
    poll?.cancel();
    quoteExpiry?.cancel();
    text.dispose();
    focus.dispose();
    super.dispose();
  }

  Future<JsonMap> call(String event, JsonMap args) =>
      game.backend.sendSceneTalk({
        'session_id': int.parse(game.sessionId),
        'scene_id': scene,
        'event': event,
        ...args,
      });
  Future<void> request(String event, [JsonMap args = const {}]) async {
    if (busy) return;
    setState(() {
      busy = true;
      pending = event == 'shop_chat' ? stringValue(args['message']) : '';
      if (pending.isNotEmpty) money = '';
      turn++;
      error = '';
    });
    try {
      if (other != null && event == 'shop_chat') {
        final reply = await game.backend.sendSceneTalk({
          'session_id': int.parse(game.sessionId),
          'scene_id': scene,
          'event': 'speech',
          'channel': 'private',
          'target_id': other!.id,
          ...args,
          'snapshot': {
            'scene_id': scene,
            'captured_at_ms': DateTime.now().millisecondsSinceEpoch,
            'player': {'x': .5, 'y': .5},
            'actors': [
              {'id': other!.id, 'x': .55, 'y': .5},
            ],
          },
        });
        if (mounted)
          setState(
            () => line = stringValue(
              asJsonMap(asJsonList(reply['replies']).firstOrNull)['text'],
              '……',
            ),
          );
        return;
      }
      final next = await call(event, args);
      if (!mounted) return;
      if(event=='shop_open'){
        final bg=stringValue(game.sceneMapPayload['shop_background'],
          stringValue(asJsonMap(game.currentSceneAssetPackage['floor'])['url']));
        await Future.wait([
          for(final url in [bg,stringValue(next['portrait'])])
            if(url.isNotEmpty) precacheImage(NovelImageProvider.network(url),context),
        ]);
        if(!mounted)return;
      }
      setState(() {
        data = event == 'shop_open' ? {...next, 'order': null} : next;
        line = stringValue(data['line']);
        final receipt = asJsonMap(next['receipt']);
        if (next['paid'] == true && receipt.isNotEmpty &&
            (event == 'shop_pay' || event == 'shop_sell')) {
          notice = event == 'shop_pay'
              ? NovelHudEvent.pickup(turn, [
                  MapEntry(stringValue(receipt['name']), intValue(receipt['count'])),
                ])
              : NovelHudEvent(id: turn, kind: 'inventory', title: '出售成功',
                  detail: '+${receipt['total']} $currency');
          noticeExpiry?.cancel();
          noticeExpiry = Timer(const Duration(seconds: 2), () {
            if (mounted) setState(() => notice = null);
          });
        }
      });
      trackQuote();
      if (event == 'shop_pay' || event == 'shop_sell') await game.refreshInventory();
    } catch (e) {
      if (mounted)
        setState(() {
          error = e is NovelBackendException ? e.message : '$e';
          if (event == 'shop_sell') data = {...data, 'order': null};
          if (event == 'shop_pay' && e is NovelBackendException &&
              (error.contains('失效') || error.contains('库存或单价'))) {
            data = {...data, 'order': null};
          }
          if (event == 'shop_chat') text.text = stringValue(args['message']);
        });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> exit() async {
    if (busy) return;
    final row = asJsonList(
      game.sceneMapPayload['building_entries'],
    ).map(asJsonMap).where((r) => r['leaving'] == true).firstOrNull;
    game.referenceInteractionItem(null);
    if (row == null) {
      widget.onLeave();
      return;
    }
    final c = game;
    setState(() {
      busy = true;
      leaving = true;
      error = '';
    });
    try {
      final backend = c.backend as NovelDoorBackend;
      await backend.doorMove(c.sessionId, scene, row, 'commit');
      await c.refreshSceneMap(force: true);
      if (c.sceneMap.currentSceneId == scene)
        throw const NovelBackendException('场景同步中，请刷新地图');
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted)
        setState(() {
          busy = false;
          leaving = false;
        });
    }
  }

  Future<int?> amountDialog(JsonMap item, {bool pay = false}) async {
    final total = intValue(item['total']);
    focus.unfocus();
    final balance = intValue(data['balance']);
    final checkout = pay && item.isNotEmpty;
    final max = pay ? math.max(balance, total) : intValue(item['quantity']);
    final initial = checkout ? total : (pay ? math.min(1, balance) : 1);
    final input = TextEditingController(text: '$initial');
    final route = DialogRoute<int>(
      context: context,
      barrierColor: Colors.black26,
      builder: (dialog) => StatefulBuilder(
        builder: (context, update) {
          final n = int.tryParse(input.text) ?? 0;
          final valid = n > 0 && n <= max && (!pay || n <= balance);
          void change(int value) {
            if (max <= 0) return;
            input.text = value.clamp(1, max).toString();
            update(() {});
          }

          final canConfirm = valid && (!checkout || n == total);
          return Dialog(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            constraints: const BoxConstraints(maxWidth: 254),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            pay ? currency : stringValue(item['name']),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xff172320),
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        Text(
                          '持有 ${pay ? balance : max}',
                          style: const TextStyle(
                            color: Color(0xff6a7772),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    if (checkout)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          "${item['name']} × ${item['count']} · 应付 $total $currency${balance < total ? '（余额不足）' : ''}",
                          style: const TextStyle(
                            color: Colors.black54,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    const SizedBox(height: 10),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xfff4f6f5),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            onPressed: n > 1 ? () => change(n - 1) : null,
                            icon: const Icon(Icons.remove, size: 18),
                            color: Colors.black87,
                            disabledColor: Colors.black26,
                          ),
                          Expanded(
                            child: TextField(
                              controller: input,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                isDense: true,
                                filled: false,
                              ),
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(13),
                              ],
                              onChanged: (_) => update(() {}),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.black87,
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: n < max ? () => change(n + 1) : null,
                            icon: const Icon(Icons.add, size: 18),
                            color: Colors.black87,
                            disabledColor: Colors.black26,
                          ),
                        ],
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.black54,
                            ),
                            onPressed: () => Navigator.pop(dialog),
                            child: const Text('取消'),
                          ),
                        ),
                        Expanded(
                          child: TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: const Color(0xff28764b),
                              disabledForegroundColor: Colors.black26,
                            ),
                            onPressed: canConfirm
                                ? () => Navigator.pop(
                                    dialog,
                                    pay && !checkout ? -n : n,
                                  )
                                : null,
                            child: Text(checkout ? '确认支付' : '继续'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    final result = await Navigator.of(context, rootNavigator: true).push(route);
    unawaited(route.completed.then<void>((_) => input.dispose()));
    if (!mounted || result == null) return null;
    if (!pay) return result;
    if (result < 0) {
      setState(() => money = '${-result} $currency');
      focus.requestFocus();
      return null;
    }
    setState(() => money = '');
    await request('shop_pay', {'order_id': item['id'], 'amount': result});
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final floor = asJsonMap(game.currentSceneAssetPackage['floor']);
    final bg = stringValue(game.sceneMapPayload['shop_background'], stringValue(floor['url']));
    final cutaway = floor['generation_prompt_version'] == 'building-interior-v1' &&
        bg == floor['url'];
    final clerkName = stringValue(data['name'], '店员');
    final others = widget.people.where(
      (p) => p.id != '${data['clerk_id']}' && p.name != clerkName,
    );
    return Scaffold(
      backgroundColor: const Color(0xff151d22),
      body: LayoutBuilder(
        builder: (context, box) {
          final ready = !busy && data.isNotEmpty;
          final player = pending.isNotEmpty;
          final bill = other == null ? order : <String, dynamic>{};
          final canPay = bill.isNotEmpty;
          final selling = bill['kind'] == 'sale';
          const shadow = [
            Shadow(blurRadius: 6, color: Colors.black),
            Shadow(blurRadius: 2, color: Colors.black87),
          ];
          const label = TextStyle(
            color: Colors.white,
            fontSize: 15,
            fontWeight: FontWeight.w600,
            shadows: shadow,
          );
          final tiny = box.maxHeight < 230;
          final wide = box.maxWidth > box.maxHeight;
          final roomPosition = wide ? const Alignment(.58, 0) : const Alignment(0, -.65);
          return Stack(
            fit: StackFit.expand,
            children: [
              if (cutaway) const ColoredBox(color: Color(0xfffaf8f1)),
              if (bg.isNotEmpty)
                Image(
                  image: NovelImageProvider.network(bg),
                  fit: cutaway ? BoxFit.contain : BoxFit.cover,
                  alignment: cutaway ? roomPosition : Alignment.center,
                  errorBuilder: (_, __, ___) =>
                      const ColoredBox(color: Color(0xff253034)),
                ),
              if (portrait.isNotEmpty)
                Align(
                  alignment: cutaway ? const Alignment(-.78, 1) : Alignment.bottomCenter,
                  child: FractionallySizedBox(
                    heightFactor: cutaway ? (wide ? .78 : .48) : .92,
                    child: NovelPortraitMotion(
                      key: ValueKey(portrait),
                      speaking: !busy && error.isEmpty && line.isNotEmpty,
                      alignRight: false,
                      child: Image(
                        image: NovelImageProvider.network(portrait),
                        fit: BoxFit.contain,
                        alignment: Alignment.bottomCenter,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
                ),
              const IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black38,
                        Colors.transparent,
                        Colors.transparent,
                        Colors.black26,
                      ],
                      stops: [0, .19, .8, 1],
                    ),
                  ),
                ),
              ),
              SafeArea(
                child: Column(
                  children: [
                    if (!tiny)
                      Row(
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(left: 14, top: 10),
                            child: IconButton(
                              tooltip: '返回',
                              onPressed: busy ? null : exit,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints.tightFor(
                                width: 48,
                                height: 48,
                              ),
                              icon: const Icon(
                                Icons.arrow_back_ios_new_rounded,
                                size: 21,
                                color: Colors.white,
                                shadows: shadow,
                              ),
                            ),
                          ),
                          const Spacer(),
                          if (others.isNotEmpty)
                            PopupMenuButton<String>(
                              enabled: ready,
                              tooltip: '切换对话',
                              icon: const Icon(
                                Icons.people_outline_rounded,
                                color: Colors.white,
                                shadows: shadow,
                              ),
                              itemBuilder: (_) => [
                                PopupMenuItem(
                                  value: '',
                                  child: Text(clerkName),
                                ),
                                for (final p in others)
                                  PopupMenuItem(
                                    value: p.id,
                                    child: Text(p.name),
                                  ),
                              ],
                              onSelected: (id) => setState(() {
                                other = others
                                    .where((p) => p.id == id)
                                    .firstOrNull;
                                error = pending = '';
                                line = other == null
                                    ? stringValue(data['line'])
                                    : '……';
                                turn++;
                              }),
                            ),
                        ],
                      ),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, bounds) {
                          if (bounds.maxHeight < 52)
                            return const SizedBox.shrink();
                          final waiting = player && busy;
                          final height = bounds.maxHeight - 8;
                          final showPlayer = player && (waiting || height >= 150);
                          final playerHeight = showPlayer
                              ? math.min(102.0, height * (waiting ? 1 : .36))
                              : 0.0;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                if (showPlayer)
                                  NovelLiveDialogue(
                                    key: ValueKey((turn, true)),
                                    game: game,
                                    player: true,
                                    speaker: '我',
                                    line: pending,
                                    height: playerHeight,
                                  ),
                                if (!waiting)
                                  Flexible(
                                    child: NovelLiveDialogue(
                                      key: ValueKey((turn, false)),
                                      game: game,
                                      speaker: other?.name ?? clerkName,
                                      line: error.isNotEmpty ? error : line,
                                      height: math.min(height - playerHeight, box.maxHeight * .42),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                    if (canPay && !tiny && !busy)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          backgroundColor: Colors.black26,
                          shape: const StadiumBorder(),
                          minimumSize: const Size(48, 34),
                        ),
                        onPressed: ready
                            ? () async {
                                if (selling) {
                                  await request('shop_sell', {'order_id': bill['id'], 'amount': bill['total']});
                                } else {
                                  await amountDialog(bill, pay: true);
                                }
                              }
                            : null,
                        icon: null,
                        label: Text(
                          selling
                              ? '确认出售 ${bill['name']} ×${bill['count']} · +${bill['total']} $currency'
                              : '付款 · ${bill['total']} $currency',
                          style: label,
                        ),
                      ),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: 920,
                        maxHeight: math.max(
                          1,
                          box.maxHeight -
                              (tiny
                                  ? 0
                                  : canPay
                                  ? 122
                                  : 72),
                        ),
                      ),
                      child: SingleChildScrollView(
                        reverse: true,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: NovelInputBar(
                            controller: text,
                            focusNode: focus,
                            gameController: game,
                            socketService: game.socket,
                            enabled: ready,
                            moneyReference: money,
                            currencyName: currency,
                            currencyBalance: intValue(data['balance']),
                            onReferenceCurrency: intValue(data['balance']) > 0
                                ? () => amountDialog({}, pay: true)
                                : null,
                            onReferenceQuantity: (item) => amountDialog({
                              'name': item.name,
                              'quantity': item.quantity,
                            }),
                            onRemoveMoney: () => setState(() => money = ''),
                            luckyCardActive: false,
                            luckyCardCount: 0,
                            onToggleLuckyCard: () {},
                            onSendItem: (s, id, count) {
                              game.referenceInteractionItem(null);
                              unawaited(request('shop_chat', {'message': s, 'item_id': id, 'count': count}));
                            },
                            onSend: (s) {
                              game.referenceInteractionItem(null);
                              unawaited(request('shop_chat', {'message': s}));
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (notice != null)
                NovelHudEventOverlay(key: ValueKey(notice!.id), event: notice!),
              if (leaving || (data.isEmpty && error.isEmpty))
                const Positioned.fill(child:AbsorbPointer(child:ColoredBox(
                  color:Color(0xff111315),child:NovelBrewingOverlay(label:'场景加载中')))),
            ],
          );
        },
      ),
    );
  }
}
