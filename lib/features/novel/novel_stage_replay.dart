import 'dart:async';
import 'package:flutter/material.dart';
import 'novel_backend.dart';
import 'novel_models.dart';
import 'novel_sheets.dart';
import 'novel_stage.dart';
import 'novel_text_parser.dart';
import 'novel_widgets.dart';

typedef _Cell = ({String url, int panel, int rows});

/// A playback copy never borrows the live controller, clock or NPC actions.
class StageRecording {
  StageRecording._(
    this.title,
    this.package,
    this.player,
    this.actors,
    this.lines,
    this.frames, {
    this.cells = const [],
  });
  final List<_Cell?> cells;
  bool get illustrated => cells.isNotEmpty;
  final String title;
  final JsonMap package;
  final NovelCharacter? player;
  final List<JsonMap> actors;
  final List<NovelSentence> lines;
  final List<NovelStagePlan> frames;

  static StageRecording? read(
    NovelMessage message,
    NovelScenario scenario,
    JsonMap assets, {
    JsonMap? storyboard,
    String openingScene = '',
  }) {
    if (message.isTemporary || message.role != NovelMessageRole.assistant) {
      return null;
    }
    final attrs = message.customAttributes;
    final sheet = storyboard ?? asJsonMap(attrs['storyboard']);
    if (sheet.isNotEmpty) {
      final replay = _illustration(message, scenario, sheet);
      if (replay != null) return replay;
    }
    final intro =
        attrs['is_prologue'] == true &&
        const {'map', 'stage'}.contains(attrs['presentation']);
    final world = asJsonMap(scenario.raw['world_setting']);
    final raw = asJsonMap(attrs['stage_plan']);
    final scene = stringValue(
      intro
          ? world['opening_scene_id'] ??
                attrs['current_scene_id'] ??
                openingScene
          : raw['scene_id'],
    );
    if (scene.isEmpty) return null;
    final package = asJsonMap(asJsonMap(assets[scene])['asset_package']);
    if (package['scene_id'] != scene ||
        stringValue(asJsonMap(package['floor'])['url']).isEmpty) {
      return null;
    }
    final lines = const NovelTextParser().buildSentences(
      message: message,
      isGenerating: false,
    );
    if (lines.isEmpty) return null;
    final people = scenario.characters.values;
    final frames = <NovelStagePlan>[];
    if (intro) {
      final beats = asJsonList(asJsonMap(world['prologue'])['beats']);
      for (var i = 0; i < lines.length; i++) {
        final frame = NovelStagePlan.opening(
          scene: scene,
          turn: message.id,
          lines: lines,
          people: people,
          index: i,
          furthest: i,
          beats: beats,
        );
        if (frame == null) return null;
        frames.add(frame);
      }
    } else {
      final plan = NovelStagePlan.parse(raw, message.id, scene);
      if (plan == null) return null;
      var frame = plan;
      var step = 0;
      for (final line in lines) {
        for (var i = step; i < plan.beats.length; i++) {
          if (line.readerText.contains(plan.beats[i].$1)) {
            frame = plan.beats[i].$2;
            step = i + 1;
          }
        }
        frames.add(frame.focus(line.characterId));
      }
    }
    final (pages, directions) = _paginate(lines, frames);
    if (pages.isEmpty) return null;
    final ids = {
      for (final frame in frames) ...[...frame.cast, ...frame.actors.keys],
    };
    final actors = [
      for (final p in people)
        if (!p.isMain && ids.contains(p.id))
          NovelSceneBarkActor(
            id: p.id,
            name: p.name,
            kind: 'story',
            portraitUrl: p.portraitUrl,
            avatarUrl: p.avatarUrl,
          ).toJson(),
    ];
    final title = intro ? '序章' : stringValue(package['name'], '剧情');
    return StageRecording._(
      title,
      package,
      scenario.protagonist,
      actors,
      pages,
      directions,
    );
  }

  static (List<NovelSentence>, List<T>) _paginate<T>(
    List<NovelSentence> lines,
    List<T> frames,
  ) {
    // Keep the original beat index for direction, even when it spans multiple
    // subtitle pages. A line's narration never belongs inside its speech bubble.
    final pages = <NovelSentence>[];
    final directions = <T>[];
    for (final (i, line) in lines.indexed) {
      void narrate(String text) {
        for (final part in stagePhrases(text)) {
          pages.add(NovelSentence(text: part, hasSpeech: false));
          directions.add(frames[i]);
        }
      }

      narrate(line.leadingNarration);
      if (line.isNarration) {
        narrate(line.text);
      } else {
        for (final part in stagePhrases(line.text, limit: 34)) {
          pages.add(
            line.copyWith(
              text: part,
              leadingNarration: '',
              trailingNarration: '',
            ),
          );
          directions.add(frames[i]);
        }
      }
      narrate(line.trailingNarration);
    }
    return (pages, directions);
  }

  static StageRecording? _illustration(
    NovelMessage message,
    NovelScenario scenario,
    JsonMap payload,
  ) {
    final raw = payload['sheets'];
    final sheets = raw is Map ? raw.values : asJsonList(raw);
    final cues = <(int, _Cell)>[];
    for (final item in sheets) {
      final sheet = asJsonMap(item);
      final url = stringValue(sheet['image_url']);
      final meta = asJsonMap(sheet['storyboard']);
      if (url.isEmpty ||
          !{'grid_2x2', 'grid_2x4'}.contains(meta['panel_layout']))
        continue;
      final rows = meta['panel_layout'] == 'grid_2x4' ? 4 : 2;
      for (final (i, value) in asJsonList(
        meta['shots'] ?? meta['panels'],
      ).indexed) {
        final shot = asJsonMap(value);
        final reveal = intValue(
          shot['reveal_after_segment'] ?? shot['source_segment_end'],
          -1,
        );
        final panel = intValue(shot['panel_index'], i);
        if (reveal < 0 ||
            panel < 0 ||
            panel >= rows * 2 ||
            intValue(shot['shot_id']) <= 0)
          continue;
        cues.add((reveal, (url: url, panel: panel, rows: rows)));
      }
    }
    if (cues.isEmpty) return null;
    cues.sort((a, b) => a.$1.compareTo(b.$1));
    final lines = const NovelTextParser().buildSentences(
      message: message,
      isGenerating: true,
    );
    final frames = <_Cell?>[];
    for (final (i, line) in lines.indexed) {
      final end = line.storyDisplaySegment ?? line.storySourceEndSegment;
      final segment = end >= 0 ? end : (line.sourceItemIndices.lastOrNull ?? i);
      frames.add(cues.where((cue) => cue.$1 <= segment).lastOrNull?.$2);
    }
    final (pages, cells) = _paginate(lines, frames);
    if (pages.isEmpty || cells.every((cell) => cell == null)) return null;
    return StageRecording._(
      stringValue(payload['location'], '剧情插画'),
      const {},
      scenario.protagonist,
      const [],
      pages.map((line) {
        if (line.isNarration) return line;
        final people = scenario.characters.values;
        final person = line.isProtagonist
            ? scenario.protagonist
            : people
                      .where((p) => p.id.isNotEmpty && p.id == line.characterId)
                      .firstOrNull ??
                  people
                      .where((p) => p.matchesName(line.speakerName))
                      .firstOrNull;
        if (person == null) return line;
        return line.copyWith(
          isProtagonist: line.isProtagonist || person.isMain,
          portraitUrl: person.portraitUrl.isEmpty
              ? line.portraitUrl
              : person.portraitUrl,
        );
      }).toList(),
      const [],
      cells: cells,
    );
  }

  String portrait(int index) {
    final line = lines[index];
    if (line.isNarration) return '';
    if (illustrated) return line.portraitUrl;
    if (line.isProtagonist ||
        (player != null &&
            (player!.id == line.characterId ||
                player!.matchesName(line.speakerName)))) {
      return player?.portraitUrl ?? line.portraitUrl;
    }
    final id = frames[index].speaker;
    final person = actors
        .where(
          (p) =>
              p['id'] == id ||
              p['id'] == line.characterId ||
              p['name'] == line.speakerName,
        )
        .firstOrNull;
    return stringValue(person?['portrait_url'], line.portraitUrl);
  }
}

class NovelStageReplay extends StatefulWidget {
  const NovelStageReplay({
    super.key,
    this.stageCamera = true,
    this.fontSize = 13,
    this.fontFamily,
    this.speed = 36,
    required this.recording,
    required this.backend,
  });
  final bool stageCamera;
  final double fontSize;
  final String? fontFamily;
  final int speed;
  final StageRecording recording;
  final NovelBackend backend;
  @override
  State<NovelStageReplay> createState() => _ReplayState();
}

class _ReplayState extends State<NovelStageReplay> {
  StageRecording get show => widget.recording;
  bool get stageCamera => widget.stageCamera && !show.illustrated;
  @override
  void initState() {
    super.initState();
    ready = show.illustrated;
    if (ready)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) beginLine();
      });
  }

  int index = 0;
  int take = 0;
  Timer? clock;
  bool ready = false, paused = false;
  final screen = StageScreen();
  int count = 0;
  List<int> glyphs = const [];
  void beginLine() {
    glyphs = stageSubtitle(show.lines[index].readerText).runes.toList();
    count =
        widget.speed <= 0 ||
            !stageCamera ||
            MediaQuery.disableAnimationsOf(context)
        ? glyphs.length
        : 0;
    publish();
    schedule();
  }

  void publish() {
    if (!stageCamera) return;
    final line = show.lines[index];
    final frame = show.frames[index];
    final host =
        line.isProtagonist ||
        show.player?.matchesName(line.speakerName) == true;
    final speaker = host
        ? 'player'
        : frame.speaker.isEmpty
        ? line.characterId
        : frame.speaker;
    final actor = line.isNarration ? '' : speaker;
    final who = show.actors.where((e) => e['id'] == actor).firstOrNull;
    screen.line.value = (
      avatar: host
          ? show.player?.avatarUrl ?? line.avatarUrl
          : stringValue(who?['avatar_url'], line.avatarUrl),
      portrait: show.portrait(index),
      actor: actor,
      listener: frame.attentionFor(actor) ?? 'player',
      name: line.isNarration
          ? ''
          : host
          ? '你'
          : stringValue(who?['name'], line.speakerName),
      full: String.fromCharCodes(glyphs),
      visible: String.fromCharCodes(glyphs.take(count)),
      fontSize: widget.fontSize,
      font: widget.fontFamily,
      bottom: 56.0,
    );
  }

  void receive(JsonMap value) {
    if (!mounted || ready || value['stage_ready'] != true) return;
    setState(() => ready = true);
    beginLine();
  }

  void schedule() {
    clock?.cancel();
    if (!ready || paused) return;
    if (count < glyphs.length) {
      final delay = count == 0
          ? 420
          : glyphs[count - 1] == 32
          ? 190
          : (1000 / stageTypingSpeed(widget.speed)).round();
      clock = Timer(Duration(milliseconds: delay), () {
        if (!mounted || paused) return;
        if (WidgetsBinding.instance.lifecycleState ==
            AppLifecycleState.resumed) {
          count++;
          publish();
        }
        schedule();
      });
      return;
    }
    final length = show.lines[index].readerText.runes.length;
    clock = Timer(
      Duration(milliseconds: (1200 + length * 42).clamp(1800, 6500).toInt()),
      () {
        if (!mounted) return;
        if (WidgetsBinding.instance.lifecycleState !=
                AppLifecycleState.resumed ||
            ModalRoute.of(context)?.isCurrent == false) {
          schedule();
          return;
        }
        advance();
      },
    );
  }

  void advance() {
    if (!ready) return;
    if (count < glyphs.length) {
      count = glyphs.length;
      publish();
      schedule();
      return;
    }
    if (index + 1 == show.lines.length) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => index++);
    beginLine();
  }

  void restart() {
    clock?.cancel();
    setState(() {
      take++;
      index = 0;
      ready = show.illustrated;
      paused = false;
      screen.line.value = null;
      screen.bounds.value = const {};
    });
    if (ready) beginLine();
  }

  @override
  void dispose() {
    clock?.cancel();
    screen.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cell = show.illustrated ? show.cells[index] : null;
    final feed = stageCamera ? screen : null;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (show.illustrated)
            if (cell != null)
              IgnorePointer(
                child: NovelWorldBackground(
                  url: cell.url,
                  storyboardMode: true,
                  storyboardPanelIndex: cell.panel,
                  storyboardGridRows: cell.rows,
                  parallaxStrength: 0,
                ),
              )
            else
              const SizedBox.expand()
          else
            IgnorePointer(
              child: NovelStageView(
                screen: feed,
                child: NovelExplorationPage(
                  stageScreen: feed,
                  dialogueCamera: stageCamera,
                  key: ValueKey(take),
                  backend: widget.backend,
                  replay: (
                    package: show.package,
                    player: show.player,
                    snapshot: receive,
                  ),
                  asLayer: true,
                  keepMapVisible: true,
                  movementEnabled: false,
                  worldPaused: paused && ready,
                  speechEnabled: false,
                  initialSceneName: stringValue(show.package['name']),
                  stage: show.frames[index],
                  sceneCharacters: show.actors,
                ),
              ),
            ),
          if (ready)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: advance,
              child: stageCamera
                  ? const SizedBox.expand()
                  : NovelReplayCaption(
                      key: ValueKey(index),
                      line: show.lines[index],
                      portrait: show.portrait(index),
                      illustrated: show.illustrated,
                      fontSize: widget.fontSize,
                      fontFamily: widget.fontFamily,
                      onTap: advance,
                    ),
            ),
          Positioned(
            top: 8,
            left: 12,
            right: 12,
            child: SafeArea(
              child: Center(
                child: Material(
                  color: const Color(0xaa13171b),
                  borderRadius: BorderRadius.circular(28),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: '从头回放',
                        onPressed: restart,
                        icon: const Icon(Icons.replay, color: Colors.white),
                      ),
                      Text(
                        '回放  ${index + 1} / ${show.lines.length}',
                        style: const TextStyle(color: Colors.white),
                      ),
                      IconButton(
                        tooltip: paused ? '继续' : '暂停',
                        onPressed: () {
                          setState(() => paused = !paused);
                          schedule();
                        },
                        icon: Icon(
                          paused ? Icons.play_arrow : Icons.pause,
                          color: Colors.white,
                        ),
                      ),
                      IconButton(
                        tooltip: '退出回放',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close, color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
