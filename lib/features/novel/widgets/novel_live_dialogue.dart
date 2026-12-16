part of '../novel_widgets.dart';

// A single conversation turn, using the story reader's rendering and pacing.
class NovelLiveDialogue extends StatefulWidget {
  const NovelLiveDialogue({
    super.key,
    required this.game,
    required this.speaker,
    required this.line,
    required this.height,
    this.player = false,
  });
  final NovelGameController game;
  final String speaker, line;
  final double height;
  final bool player;
  @override
  State<NovelLiveDialogue> createState() => _NovelLiveDialogueState();
}

class _NovelLiveDialogueState extends State<NovelLiveDialogue> {
  final visible = ValueNotifier('');
  Timer? timer;
  late Iterator<String> letters;
  bool? instant;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disabled = MediaQuery.disableAnimationsOf(context);
    if (instant != disabled) {
      instant = disabled;
      start();
    }
  }

  @override
  void didUpdateWidget(NovelLiveDialogue old) {
    super.didUpdateWidget(old);
    if (old.line != widget.line || old.speaker != widget.speaker) start();
  }

  void start() {
    timer?.cancel();
    if (instant == true ||
        widget.game.settings.textSpeedCps <= 0) {
      finish();
      return;
    }
    letters = widget.line.characters.iterator;
    visible.value = '';
    next();
  }

  void next() {
    if (!letters.moveNext()) return;
    final letter = letters.current;
    visible.value += letter;
    if (visible.value.length < widget.line.length) {
      timer = Timer(
        widget.player
            ? Duration(milliseconds: (1000 ~/ widget.game.settings.textSpeedCps).clamp(1, 40).toInt())
            : _storyTypingDelay(widget.game.settings.textSpeedCps, letter),
        next,
      );
    }
  }

  void finish() {
    timer?.cancel();
    visible.value = widget.line;
  }

  @override
  void dispose() {
    timer?.cancel();
    visible.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: visible,
    builder: (_, value, __) => widget.player
        ? Align(
            alignment: Alignment.centerRight,
            heightFactor: 1,
            child: GestureDetector(
              onTap: finish,
              child: Container(
                margin: const EdgeInsets.only(right: 16, bottom: 6),
                constraints: BoxConstraints(
                  maxHeight: widget.height - 6,
                  maxWidth: math.min(440.0, MediaQuery.sizeOf(context).width * .76),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  boxShadow: [BoxShadow(color: Color(0x24000000), blurRadius: 6, offset: Offset(0, 2))],
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(17), topRight: Radius.circular(17),
                    bottomLeft: Radius.circular(17), bottomRight: Radius.circular(4),
                  ),
                ),
                child: SingleChildScrollView(
                  reverse: true,
                  child: Text(value, semanticsLabel: '我，$value',
                    style: TextStyle(color: const Color(0xff22262b),
                    fontFamily: widget.game.settings.fontFamily,
                    fontSize: widget.game.settings.fontSize, height: 1.35)),
                ),
              ),
            ),
          )
        : _NovelCharacterDialogueSurface(
      mode: widget.player ? _NovelLineMode.protagonist : _NovelLineMode.npc,
      desktopMode: widget.game.desktopMode,
      sentence: null,
      speakerName: widget.speaker,
      affection: null,
      affectionPulse: null,
      onAffectionPulseConsumed: (_) {},
      displayTextListenable: visible,
      emptyTextFallback: '',
      isGenerating: false,
      isRevealing: value != widget.line,
      fontFamily: widget.game.settings.fontFamily,
      fontSize: widget.game.settings.fontSize,
      hasNext: false,
      choices: const [],
      playerHint: '',
      showPlayerHint: false,
      maxPanelHeight: widget.height,
      onSelected: (_) {},
      onCustomInput: () {},
      onForceContinue: () {},
      onTap: finish,
    ),
  );
}

Duration _storyTypingDelay(int cps, String afterCharacter) {
  int baseDelay = 1000 ~/ (cps > 0 ? cps : 20);
  int delayMs = baseDelay;

  if (afterCharacter.isNotEmpty) {
    final char = afterCharacter;
    if (char == '，' || char == '、' || char == ',') {
      delayMs = baseDelay * 3;
    } else if (char == '。' ||
        char == '！' ||
        char == '？' ||
        char == '!' ||
        char == '?') {
      delayMs = baseDelay * 7;
    } else if (char == '…' || char == '—' || char == '~' || char == '～') {
      delayMs = baseDelay * 5;
    } else if (char == '\n') {
      delayMs = baseDelay * 10;
    }
  }
  return Duration(milliseconds: delayMs);
}
