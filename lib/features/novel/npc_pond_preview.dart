import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'npc_lab_tile.dart' if (dart.library.js_interop) 'npc_lab_tile_web.dart';
import 'novel_models.dart';
import 'novel_scene_bubble_paging.dart';

class NpcPondPreview extends StatefulWidget {
  const NpcPondPreview({super.key, required this.request});
  final Future<JsonMap> Function(JsonMap) request;
  @override
  State<NpcPondPreview> createState() => _PondState();
}

class _PondState extends State<NpcPondPreview> with WidgetsBindingObserver {
  final tile = GlobalKey<NpcLabTileState>();
  final input = TextEditingController();
  final keyboard = FocusNode();
  Timer? timer;
  JsonMap data = {};
  String selected = '1', error = '', speaker = '';
  bool busy = false, playing = true, follow = true, ticking = false;
  final elapsed = Stopwatch();
  int synced = 0;
  final held = <LogicalKeyboardKey>{};
  bool pinned = false;
  List<String> nearby = [];
  bool get autoSelect =>
      !pinned &&
      !keyboard.hasFocus &&
      input.text.isEmpty &&
      queued != 'talk' &&
      !(busy && !ticking);
  String? queued;
  String playerLine = '';
  int speechId = 0;
  static final directions = <LogicalKeyboardKey, Offset>{
    LogicalKeyboardKey.keyW: const Offset(0, -1),
    LogicalKeyboardKey.arrowUp: const Offset(0, -1),
    LogicalKeyboardKey.keyS: const Offset(0, 1),
    LogicalKeyboardKey.arrowDown: const Offset(0, 1),
    LogicalKeyboardKey.keyA: const Offset(-1, 0),
    LogicalKeyboardKey.arrowLeft: const Offset(-1, 0),
    LogicalKeyboardKey.keyD: const Offset(1, 0),
    LogicalKeyboardKey.arrowRight: const Offset(1, 0),
  };
  bool handleKey(KeyEvent event) {
    final key = event.logicalKey;
    if (!directions.containsKey(key) ||
        keyboard.hasFocus ||
        ModalRoute.of(context)?.isCurrent != true) {
      return false;
    }
    if (event is KeyUpEvent ? held.remove(key) : held.add(key)) setState(() {});
    return true;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      elapsed.stop();
      if (mounted) setState(held.clear);
    }
  }

  void range(String ids) {
    if (!mounted) return;
    final next = ids.isEmpty ? <String>[] : ids.split(',');
    if (next.length == nearby.length && next.every(nearby.contains)) return;
    setState(() {
      nearby = next;
      if (autoSelect && !nearby.contains(selected) && nearby.isNotEmpty) {
        selected = nearby.first;
      }
    });
  }

  void stopWalking() {
    if (keyboard.hasFocus && held.isNotEmpty) setState(held.clear);
  }

  static const accent = Color(0xfface5cf);
  static final pondTheme = ThemeData.dark(useMaterial3: true).copyWith(
    scaffoldBackgroundColor: const Color(0xff101e23),
    colorScheme: ColorScheme.fromSeed(
      seedColor: accent,
      brightness: Brightness.dark,
    ),
  );
  List<JsonMap> get people =>
      asJsonList(data['people']).map(asJsonMap).toList();
  bool awake(JsonMap p) => p['wake'] == '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(handleKey);
    keyboard.addListener(stopWalking);
    run('open');
    timer = Timer.periodic(const Duration(milliseconds: 150), (_) {
      if (!playing ||
          tile.currentState?.ready != true ||
          ModalRoute.of(context)?.isCurrent != true ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        elapsed.stop();
        return;
      }
      elapsed.start();
      if (!busy && elapsed.elapsed.inSeconds > synced) run('step');
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(handleKey);
    timer?.cancel();
    input.dispose();
    keyboard.dispose();
    super.dispose();
  }

  Future<void> run(String action) async {
    if (busy) {
      if (ticking && action != 'step') queued = action;
      return;
    }
    if (action == 'talk' &&
        (input.text.trim().isEmpty ||
            !nearby.contains(selected) ||
            !people.any((p) => p['id'] == selected && awake(p)))) {
      return;
    }
    final delta = (elapsed.elapsed.inSeconds - synced).clamp(1, 15);
    ticking = action == 'step';
    final id = selected;
    final text = input.text.trim();
    busy = true;
    if (!ticking) {
      setState(() {
        error = '';
        if (action == 'talk') {
          playerLine = text;
          speechId++;
        }
      });
    }
    try {
      final result = await widget.request({
        'action': 'pond_$action',
        'version': data['version'] ?? '',
        'actor': id,
        if (action == 'step') 'minutes': delta,
        if (action == 'step' && nearby.contains(id) &&
            (keyboard.hasFocus || text.isNotEmpty))
          'composing': true,
        if (action == 'talk') 'message': text,
      });
      if (!mounted) return;
      setState(() {
        final allAway = people.isNotEmpty && !people.any(awake);
        data = result;
        if (action == 'step') synced += delta.toInt();
        if (action == 'skip' || action == 'open') {
          elapsed.reset();
          synced = 0;
          playerLine = '';
        }
        speaker = action == 'talk' ? id : '';
        if (action == 'talk') playing = true;
        if (action == 'open') {
          pinned = false;
          selected = '1';
          nearby = [];
          held.clear();
          follow = true;
          playing = true;
          input.clear();
        }
        if (action == 'talk' && input.text.trim() == text) {
          input.clear();
          keyboard.unfocus();
        }
        final present = people.where(awake);
        if (allAway && present.isNotEmpty && action != 'open') follow = false;
        if (!pinned &&
            !keyboard.hasFocus &&
            input.text.isEmpty &&
            queued != 'talk' &&
            !present.any((p) => p['id'] == selected) &&
            present.isNotEmpty) {
          selected = present.first['id'];
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          playing = false;
          error = '载入失败，$e';
        });
      }
    } finally {
      if (mounted) {
        busy = false;
        if (!ticking) setState(() {});
        ticking = false;
        final next = queued;
        queued = null;
        if (next != null && error.isEmpty) unawaited(run(next));
      }
    }
  }

  void inspect(String id) {
    setState(() {
      pinned = selected != id || !pinned;
      selected = id;
      if (!pinned && autoSelect && nearby.isNotEmpty && !nearby.contains(id)) {
        selected = nearby.first;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final list = people;
    final actor = list.where((p) => p['id'] == selected).firstOrNull;
    final night = list.isNotEmpty && !list.any(awake);
    final departures = list.where((p) => !awake(p)).toList()
      ..sort((a, b) => (a['wake'] as String).compareTo(b['wake']));
    final firstOut = night ? departures.first : null;
    final direction = held.fold(Offset.zero, (v, k) => v + directions[k]!);
    final locked = busy && !ticking;
    final inRange = nearby.contains(selected);
    final payload = jsonEncode({
      'type': 'npc-lab',
      'revision': data['revision'],
      'focus': follow ? 'self' : '',
      'paused': !playing,
      'people': [
        {
          'id': 'self',
          'name': '我',
          'session': data['version'],
          'resting': false,
          'x': -30,
          'z': 31,
          'dx': direction.dx,
          'dz': direction.dy,
          if (playerLine.isNotEmpty) ...{
            'pages': novelSceneBubblePages(playerLine),
            'speechId': speechId,
            'target': selected,
            'pageMs': 3800,
          },
        },

        for (final p in list.where(awake))
          {
            'id': p['id'],
            'name': p['name'],
            'x': p['x'],
            'z': p['z'],
            'resting': p['resting'],
            'travel_ms': 3900,
            'status': p['status'] == '在荷塘边' ? '' : p['status'],
            if (p['id'] == speaker) ...{
              'target': 'self',
              'pages': novelSceneBubblePages(stringValue(data['speech'])),
              'pageMs': novelSceneBubblePageMilliseconds,
            },
          },
      ],
    });
    return Theme(
      data: pondTheme,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              SizedBox(
                height: 44,
                child: Row(
                  children: [
                    const BackButton(),
                    Expanded(
                      child: Text(
                        "雨中荷塘   ${data['clock'] ?? ''}",
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (locked)
                      const SizedBox.square(
                        dimension: 12,
                        child: CircularProgressIndicator(strokeWidth: 1.5),
                      ),
                    IconButton(
                      tooltip: '重新生成',
                      onPressed: locked ? null : () => run('open'),
                      icon: const Icon(Icons.refresh),
                    ),
                    IconButton(
                      tooltip: playing ? '暂停' : '继续',
                      onPressed: () => setState(() => playing = !playing),
                      icon: Icon(
                        playing
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                      ),
                    ),
                    TextButton(
                      onPressed: locked || actor == null
                          ? null
                          : () => run('skip'),
                      child: Text(
                        firstOut != null
                            ? "快进至 ${firstOut['wake'].split(' ').last}"
                            : '下一时段',
                      ),
                    ),
                  ],
                ),
              ),
              if (error.isNotEmpty)
                Text(
                  error,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.orangeAccent),
                ),
              Expanded(
                child: actor == null
                    ? const Center(child: Text('正在准备荷塘…'))
                    : NpcLabTile(
                        payload,
                        key: tile,
                        onInspect: inspect,
                        onRange: range,
                      ),
              ),
              if (actor != null) ...[
                SizedBox(
                  height: 42,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    children: [
                      TextButton(
                        onPressed: () => setState(() => follow = !follow),
                        child: Text(follow ? '全景' : '跟随我'),
                      ),
                      for (final p in list)
                        TextButton(
                          onPressed: () => inspect(p['id']),
                          child: Text(
                            "${p['name']}",
                            style: TextStyle(
                              color: selected == p['id']
                                  ? accent
                                  : awake(p)
                                  ? Colors.white60
                                  : Colors.white38,
                              fontWeight: selected == p['id'] && pinned
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      firstOut != null && !pinned
                          ? "全部已回家 · ${firstOut['name']} 将于 ${firstOut['wake']} 出门"
                          : awake(actor)
                          ? "${pinned ? '已锁定 · ' : ''}${actor['job']} · ${actor['status']}     体力 ${actor['vitals']['stamina'].round()}   饱腹 ${actor['vitals']['satiety'].round()}   水分 ${actor['vitals']['hydration'].round()}"
                          : "${actor['name']} 预计 ${actor['wake']} 出门",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 5, 6, 5),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: input,
                          focusNode: keyboard,
                          maxLength: 180,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => run('talk'),
                          decoration: InputDecoration(
                            hintText: !awake(actor)
                                ? '已回家休息'
                                : "对${actor['name']}说…${inRange ? '' : '（走近后发送）'}",
                            counterText: '',
                            isDense: true,
                            filled: true,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(20),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: locked || !awake(actor) || !inRange
                            ? null
                            : () => run('talk'),
                        child: const Text('发送'),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
