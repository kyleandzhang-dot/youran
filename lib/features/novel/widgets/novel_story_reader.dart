part of '../novel_widgets.dart';

// Novel Widgets · 核心剧情阅读器
// 对外入口：NovelDialogPanel
// 内部实现：旁白、对白、混合正文、逐字显示、说话者信息、推进提示。

class NovelDialogPanel extends StatelessWidget {
  const NovelDialogPanel({
    super.key,
    required this.controller,
    required this.textController,
    required this.focusNode,
    required this.onSend,
    required this.onContinue,
    required this.onForceContinue,
    required this.onOpenChoices,
    required this.onOpenInventory,
    required this.onOpenCharacters,
    required this.onOpenJourney,
    required this.onRevert,
    this.onStageFinished,
    this.onOpenPortrait,
    this.stageScreen,
    this.illustratedReading = true,
    this.targetActorName = '',
    this.targetActorAvatarUrl = '',
    this.targetActorPlaceholder = '',
    this.targetActorMode = 'private',
    this.onClearTargetActor,
    this.active = true,
    this.bottomReservedHeight = 0,
    this.isExploring = false,
    this.quickItems,
  });

  final NovelGameController controller;
  final TextEditingController textController;
  final FocusNode focusNode;
  final ValueChanged<String> onSend;
  final VoidCallback onContinue;
  final VoidCallback onForceContinue;
  final VoidCallback onOpenChoices;
  final VoidCallback onOpenInventory;
  final VoidCallback onOpenCharacters;
  final VoidCallback onOpenJourney;
  final VoidCallback onRevert;
  final VoidCallback? onStageFinished;
  final VoidCallback? onOpenPortrait;
  /// Comic artwork owns the actors; the reader only overlays names and prose.
  final StageScreen? stageScreen;
  final bool illustratedReading;
  final String targetActorName;
  final String targetActorAvatarUrl;
  final String targetActorPlaceholder;
  final String targetActorMode;
  final VoidCallback? onClearTargetActor;

  /// 剧情页底部由外层占用的固定高度。
  /// 例如主页内嵌的走路探索区会占据屏幕底部，正文、选择框与输入栏
  /// 统一基于这个高度上移，而不是各自硬编码偏移。
  final double bottomReservedHeight;

  /// 剧情页虽然会被右侧一级 Tab 盖住，但 State 仍然保留。
  /// active=false 时必须暂停本地逐字 Timer，并停止打字音，避免后台继续“打字”。
  final bool active;

  /// 玩家已拨动摇杆进入探索模式：正文、立绘、空白推进手势全部隐藏/让开，
  /// 只保留底部输入框 (_NovelDialogFooter) 常驻可用。
  final bool isExploring;
  final NovelQuickItemActions? quickItems;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => _NovelDialogPanelBody(
        panel: this,
        width: constraints.maxWidth,
      ),
    );
  }
}

class _NovelDialogPanelBody extends StatefulWidget {
  const _NovelDialogPanelBody({required this.panel, required this.width});

  final NovelDialogPanel panel;
  final double width;

  @override
  State<_NovelDialogPanelBody> createState() => _NovelDialogPanelState();
}

enum _NovelLineMode { narration, npc, protagonist }

// 混合句不再在同一个舞台里按逐字进度切换“正文 / 对白”。
// 前置正文、角色对白、后置正文各自成为阅读子页，长旁白可继续翻页。
enum _NovelMixedPageKind { leadingNarration, dialogue, trailingNarration }

class _NovelMixedReaderPage {
  const _NovelMixedReaderPage({required this.kind, required this.text});

  final _NovelMixedPageKind kind;
  final String text;
}

class _NovelStageActorVisual {
  const _NovelStageActorVisual({
    required this.id,
    required this.name,
    required this.portraitUrl,
    required this.active,
    required this.selected,
    required this.protagonist,
  });

  final String id;
  final String name;
  final String portraitUrl;
  final bool active;
  final bool selected;
  final bool protagonist;

  _NovelStageActorVisual copyWith({
    String? portraitUrl,
    bool? active,
    bool? selected,
  }) {
    return _NovelStageActorVisual(
      id: id,
      name: name,
      portraitUrl: portraitUrl ?? this.portraitUrl,
      active: active ?? this.active,
      selected: selected ?? this.selected,
      protagonist: protagonist,
    );
  }
}

class _NovelPresenceStage extends StatelessWidget {
  const _NovelPresenceStage({
    required this.actors,
    required this.stageSize,
    required this.reservedBottom,
    required this.wideDialogueLayout,
    required this.shortWide,
    required this.compact,
  });

  final List<_NovelStageActorVisual> actors;
  final Size stageSize;
  final double reservedBottom;
  final bool wideDialogueLayout;
  final bool shortWide;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (actors.isEmpty) return const SizedBox.shrink();

    final singleActor = actors.length == 1;
    late final double portraitWidth;
    late final double portraitHeightRatio;
    late final double sinkRatio;

    if (singleActor) {
      if (wideDialogueLayout) {
        // 【电脑端修改】：系数从 .55 降到 .40，最大最小值相应调低
        final widthBased =
            (stageSize.width * .40).clamp(400.0, 720.0).toDouble(); 
        // 高度系数从 1.05 降到 .85
        final heightBased =
            (stageSize.height * .85).clamp(400.0, 800.0).toDouble(); 
        portraitWidth = math.min(widthBased, heightBased);
        portraitHeightRatio = 1.25;
        sinkRatio = .45; // 如果你觉得立绘沉在屏幕下面太多或太少，可以微调这个值
      } else if (shortWide) {
        // 【横屏修改】：系数从 .55 降到 .40，高度系数从 1.22 降到 .90
        portraitWidth = math
            .min(stageSize.width * .40, stageSize.height * .90)
            .clamp(260.0, 420.0) // 上下限从 330-520 降低到 260-420
            .toDouble();
        portraitHeightRatio = 1.25;
        sinkRatio = .45;
      } else {
      
        const double minStage = 320.0;
        const double maxStage = 600.0;
        final t = ((stageSize.width - minStage) / (maxStage - minStage))
            .clamp(0.0, 1.0);
        final widthRatio = lerpDouble(1.00, .82, t)!;
        final minPortraitWidth = lerpDouble(350.0, 420.0, t)!;
        final maxPortraitWidth = lerpDouble(500.0, 600.0, t)!;
        portraitWidth = (stageSize.width * widthRatio)
            .clamp(minPortraitWidth, maxPortraitWidth)
            .toDouble();
        portraitHeightRatio = 1.22;
        sinkRatio = lerpDouble(.24, .16, t)!;
      }
    } else if (wideDialogueLayout) {
      portraitWidth = math
          .min(stageSize.width * .36, stageSize.height * .88)
          .clamp(330.0, 560.0)
          .toDouble();
      portraitHeightRatio = 1.25;
      sinkRatio = .43;
    } else if (shortWide) {
      portraitWidth = math
          .min(stageSize.width * .36, stageSize.height * 1.08)
          .clamp(230.0, 380.0)
          .toDouble();
      portraitHeightRatio = 1.25;
      sinkRatio = .44;
    } else {
      portraitWidth = (stageSize.width * .76).clamp(270.0, 410.0).toDouble();
      portraitHeightRatio = 1.22;
      sinkRatio = .20;
    }

    final portraitHeight = portraitWidth * portraitHeightRatio;
    final sinkOffset = -(portraitHeight * sinkRatio);
    final centers = switch (actors.length) {
      1 => <double>[actors.first.protagonist ? .72 : .24],
      2 => <double>[.24, .72],
      _ => <double>[.13, .50, .84],
    };

    Widget actorWidget(_NovelStageActorVisual actor, int index) {
      final focused = actor.active;
      final selected = actor.selected;
      final opacity = focused ? 1.0 : (selected ? .82 : .58);
      final scale = focused ? 1.035 : (selected ? .985 : .94);
      final verticalOffset = focused ? -0.018 : (selected ? 0.0 : .018);
      final dimStrength = focused ? 0.0 : (selected ? .08 : .22);
      final centerX = centers[index.clamp(0, centers.length - 1)];
      final left = stageSize.width * centerX - portraitWidth / 2;

      return Positioned(
        key: ValueKey<String>('presence-position|${actor.id}|${actor.portraitUrl}'),
        left: left,
        bottom: reservedBottom + sinkOffset,
        width: portraitWidth,
        height: portraitHeight,
        child: IgnorePointer(
          child: AnimatedSlide(
            offset: Offset(0, verticalOffset),
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            child: AnimatedScale(
              scale: scale,
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              alignment: Alignment.bottomCenter,
              child: AnimatedOpacity(
                opacity: opacity,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: ColorFiltered(
                  colorFilter: ColorFilter.mode(
                    Colors.black.withOpacity(dimStrength),
                    BlendMode.srcATop,
                  ),
                  child: _NovelPortraitMotion(
                    key: ValueKey<String>(
                      'presence-motion|${actor.id}|${actor.portraitUrl}',
                    ),
                    speaking: focused,
                    alignRight: centerX >= .5,
                    child: _StagePortraitArtwork(
                      url: actor.portraitUrl,
                      fit: BoxFit.cover,
                      alignment: Alignment.topCenter,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final indexed = <({int index, _NovelStageActorVisual actor})>[
      for (var i = 0; i < actors.length; i++) (index: i, actor: actors[i]),
    ]..sort((a, b) {
        final aDepth = a.actor.active ? 2 : (a.actor.selected ? 1 : 0);
        final bDepth = b.actor.active ? 2 : (b.actor.selected ? 1 : 0);
        return aDepth.compareTo(bDepth);
      });

    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        for (final entry in indexed) actorWidget(entry.actor, entry.index),
      ],
    );
  }
}

double _novelNarrationInset(
  NovelViewportMetrics viewport, {
  required bool mixed,
}) {
  return mixed
      ? (viewport.compactContent ? 20 : 34)
      : (viewport.compactContent ? 16 : 30);
}

double _novelNarrationMaxWidth(NovelViewportMetrics viewport) =>
    viewport.shortWide ? 520 : 560;

TextStyle _novelDialogueStyle(
  NovelViewportMetrics viewport, {
  required String? fontFamily,
  required double fontSize,
}) => TextStyle(
  color: const Color(0xFF2C3135),
  fontFamily: fontFamily,
  fontSize: fontSize + (viewport.shortWide ? -.2 : (viewport.compactContent ? 0 : .4)),
  height: viewport.shortWide ? 1.55 : 1.72,
  fontWeight: FontWeight.w600,
  letterSpacing: .35,
  shadows: const <Shadow>[],
);

TextStyle _illustratedNarrationStyle(
  NovelViewportMetrics viewport, {
  required String? fontFamily,
  required double fontSize,
  double glow = 1,
}) => _novelNarrationStyle(
  viewport,
  fontFamily: fontFamily,
  fontSize: fontSize,
  mixed: false,
).copyWith(
  shadows: <Shadow>[
    Shadow(
      color: Color.lerp(
        const Color(0x8A000000),
        const Color(0xB0000000),
        glow,
      )!,
      blurRadius: 2,
      offset: const Offset(0, 1),
    ),
    const Shadow(
      color: Color(0x4D000000),
      blurRadius: 5,
      offset: Offset(0, 1),
    ),
  ],
);

TextStyle _novelNarrationStyle(
  NovelViewportMetrics viewport, {
  required String? fontFamily,
  required double fontSize,
  required bool mixed,
}) {
  final height = viewport.shortWide
      ? 1.56
      : (viewport.compactContent ? 1.62 : 1.68);
  return TextStyle(
    color: const Color(0xFFF3F4F6),
    fontFamily: fontFamily,
    fontSize: fontSize + (mixed ? .25 : .4),
    height: height - (mixed ? .02 : 0),
    fontWeight: FontWeight.w600,
    letterSpacing: mixed ? .20 : .22,
  );
}

class _NovelNarrationPager {
  _NovelNarrationPager({
    required this.stage,
    required this.width,
    required this.mixedWidth,
    required this.style,
    required this.mixedStyle,
    required this.maxLines,
    required this.scaler,
    required this.direction,
    required this.locale,
  });

  final bool stage;
  final double width;
  final double mixedWidth;
  final TextStyle style;
  final TextStyle mixedStyle;
  final int maxLines;
  final TextScaler scaler;
  final TextDirection direction;
  final Locale? locale;
  final _cache = <(bool, String), List<String>>{};

  bool hasSameLayout(_NovelNarrationPager other) =>
      stage == other.stage &&
      width == other.width &&
      mixedWidth == other.mixedWidth &&
      style == other.style &&
      mixedStyle == other.mixedStyle &&
      maxLines == other.maxLines &&
      scaler == other.scaler &&
      direction == other.direction &&
      locale == other.locale;

  List<String> pages(String text, {bool mixed = false}) {
    final key = (mixed, text);
    final cached = _cache[key];
    if (cached != null) return cached;
    if (_cache.length >= 256) _cache.remove(_cache.keys.first);
    if (stage) return _cache[key] = stagePhrases(text);
    return _cache[key] = _paginate(
      text,
      mixed ? mixedWidth : width,
      mixed ? mixedStyle : style,
    );
  }

  List<String> _paginate(String text, double width, TextStyle style) {
    final pages = <String>[];
    final current = <String>[];
    var remainingLines = maxLines;

    void flush() {
      pages.add(current.join('\n'));
      current.clear();
      remainingLines = maxLines;
    }

    final painter = TextPainter(
      textAlign: TextAlign.center,
      textDirection: direction,
      textScaler: scaler,
      locale: locale,
    );
    int lineCount(String paragraph) {
      painter.text = TextSpan(
        style: style,
        children: _buildNovelNarrationDisplaySpans(paragraph, style),
      );
      painter.layout(maxWidth: width);
      return painter.computeLineMetrics().length;
    }

    try {
      for (final paragraph in text.split('\n')) {
        if (_novelVisibleNarrationText(paragraph).trim().isEmpty) continue;
        var tail = paragraph.trimRight();
        while (tail.isNotEmpty) {
          final lines = lineCount(tail);
          if (lines <= remainingLines) {
            current.add(tail);
            remainingLines -= lines;
            break;
          }

          // Start the next paragraph on a fresh page when it cannot fit here.
          if (current.isNotEmpty) {
            flush();
            continue;
          }

          final boundaries = <int>[];
          var offset = 0;
          for (final character in tail.characters) {
            offset += character.length;
            boundaries.add(offset);
          }
          var low = 0;
          var high = boundaries.length - 1;
          var fit = 0;
          while (low <= high) {
            final mid = (low + high) ~/ 2;
            if (lineCount(tail.substring(0, boundaries[mid])) <= maxLines) {
              fit = mid;
              low = mid + 1;
            } else {
              high = mid - 1;
            }
          }
          final cutoff = _novelNarrationBreak(tail, boundaries, fit);
          final part = tail.substring(0, cutoff).trimRight();
          if (_novelVisibleNarrationText(part).trim().isNotEmpty) {
            current.add(part);
            flush();
          }
          final rest = tail.substring(cutoff).trimLeft();
          final continued = _novelNarrationContinuation(tail, cutoff) + rest;
          tail = continued == tail ? rest : continued;
        }
        if (current.length >= 2) flush();
      }
      if (current.isNotEmpty) flush();
      return pages;
    } finally {
      painter.dispose();
    }
  }
}

final _novelNarrationSentenceEnd = RegExp(r'[。！？.!?…]+[”」』）】"’]*$');
final _novelNarrationPhraseEnd = RegExp(r'[，、；：,;:\s]$');

int _novelNarrationBreak(String text, List<int> boundaries, int fit) {
  if (fit == boundaries.length - 1) return boundaries[fit];

  // Prefer a nearby sentence ending, then a clause or word boundary.
  final earliest = (fit * .7).ceil();
  int? phraseEnd;
  for (var i = fit; i >= earliest; i--) {
    final cutoff = boundaries[i];
    final prefix = text.substring(0, cutoff);
    if (_novelNarrationSentenceEnd.hasMatch(prefix)) return cutoff;
    if (_novelNarrationPhraseEnd.hasMatch(prefix)) phraseEnd ??= cutoff;
  }
  return phraseEnd ?? boundaries[fit];
}

final _novelNarrationWhitespace = RegExp(r'\s+');

int _novelNarrationReadingLength(String page) => page.split('\n')
    .map(_novelVisibleNarrationText)
    .join()
    .replaceAll(_novelNarrationWhitespace, '')
    .length;

int _novelNarrationPageAtOffset(List<String> pages, int offset) {
  for (var i = 0; i < pages.length; i++) {
    offset -= _novelNarrationReadingLength(pages[i]);
    if (offset < 0) return i;
  }
  return math.max(0, pages.length - 1);
}

bool _novelSentenceLooksLikeStandaloneNarration(NovelSentence sentence) {
  return !sentence.hasMixedContent &&
      sentence.speakerName.trim().isEmpty &&
      sentence.isNarration;
}

List<_NovelMixedReaderPage> _novelMixedReaderPages(
  NovelSentence? sentence, {
  _NovelNarrationPager? narrationPager,
}) {
  if (sentence == null || !sentence.hasMixedContent) {
    return const <_NovelMixedReaderPage>[];
  }

  final pages = <_NovelMixedReaderPage>[];
  final leading = _sanitizeNovelStreamingText(sentence.leadingNarration);
  final dialogue = _sanitizeNovelSpokenText(sentence.text);
  final trailing = _sanitizeNovelStreamingText(sentence.trailingNarration);

  void addNarrationPages(_NovelMixedPageKind kind, String text) {
    if (_novelVisibleNarrationText(text).trim().isEmpty) return;
    final narrationPages =
        narrationPager?.pages(text, mixed: true) ?? <String>[text];
    for (final page in narrationPages) {
      if (page.trim().isEmpty) continue;
      pages.add(_NovelMixedReaderPage(kind: kind, text: page));
    }
  }

  addNarrationPages(_NovelMixedPageKind.leadingNarration, leading);
  if (dialogue.trim().isNotEmpty) {
    pages.add(_NovelMixedReaderPage(
      kind: _NovelMixedPageKind.dialogue,
      text: dialogue,
    ));
  }
  addNarrationPages(_NovelMixedPageKind.trailingNarration, trailing);

  return pages;
}

int _novelReaderPageCount(
  NovelSentence sentence, {
  _NovelNarrationPager? narrationPager,
}) {
  final mixedPages = _novelMixedReaderPages(
    sentence,
    narrationPager: narrationPager,
  );
  if (mixedPages.isNotEmpty) return mixedPages.length;

  if (narrationPager != null &&
      _novelSentenceLooksLikeStandaloneNarration(sentence)) {
    final text = _sanitizeNovelSentenceReaderText(sentence);
    final pages = narrationPager.pages(text);
    if (pages.isNotEmpty) return pages.length;
  }
  return 1;
}

class _NovelDialogPanelState extends State<_NovelDialogPanelBody>
    with SingleTickerProviderStateMixin {
  Timer? _revealTimer;
  Timer? _introTimer;
  bool _introPaused = false;
  (int, int, int)? _introPage;

  void _scheduleIntro() {
    if (!controller.isPrologue || controller.prologueFinished ||
        !controller.storyStarted || controller.isGenerating ||
        panel.isExploring || !panel.active || controller.tts.enabled ||
        _revealing || _swipeTransitioning || _swipeVisualOffset != 0 ||
        panel.focusNode.hasFocus || _introPaused || controller.sentences.isEmpty) {
      _introTimer?.cancel();
      _introPage = null;
      return;
    }
    final page = (controller.currentSentenceIndex, _mixedPageIndex, _narrationPageIndex);
    if (_introPage == page) return;
    _introPage = page;
    _introTimer?.cancel();
    _introTimer = Timer(const Duration(milliseconds: 2400), () {
      if (!mounted) return;
      _introPage = null;
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
          ModalRoute.of(context)?.isCurrent == false || panel.focusNode.hasFocus ||
          _revealing || _swipeTransitioning || _introPaused ||
          !panel.active || panel.isExploring || controller.isGenerating ||
          controller.tts.enabled || !controller.isPrologue || controller.prologueFinished ||
          page != (controller.currentSentenceIndex, _mixedPageIndex, _narrationPageIndex)) {
        _scheduleIntro();
        return;
      }
      if (_canMoveNextReaderPage) {
        _advanceReaderPage();
      } else {
        controller.finishPrologue();
      }
    });
  }
  int _visibleLength = 0;
  String _lastIdentity = '';
  String _lastSentenceIdentity = '';
  bool _restoreEntryTail = true;
  String _lastRevealMessageKey = '';
  int _lastRevealSentenceIndex = -1;
  int _mixedPageIndex = 0;
  int _narrationPageIndex = 0;
  // A retained reader State may predate this field after a web hot reload.
  bool? _advancingReaderPage;
  _NovelNarrationPager? _narrationPager;
  NovelSentence? _lastSyncedSentence;
  bool _enterPreviousSentenceAtLastReaderPage = false;
  String _skippedRevealIdentity = '';
  String _lastFullText = '';
  List<int> _lastFullRunes = const <int>[];
  late final ValueNotifier<String> _displayTextNotifier;
  bool _revealing = false;
  bool _typingSoundForReveal = false;
  final Set<String> _typingSoundVisited = <String>{};
  bool _showSwipeHint = true;
  Timer? _swipeHintTimer;
  double _horizontalDragDistance = 0;
  double _swipeVisualOffset = 0;
  bool _swipeTransitioning = false;
  bool _animationsDisabled = false;
  int _lastTextSpeedCps = -1;
  bool _lastTtsEnabled = false;
  double _measuredInputBarHeight = 0;
  late final AnimationController _swipeController;
  bool _readerDragging = false;

  NovelDialogPanel get panel => widget.panel;
  NovelGameController get controller => panel.controller;
  _NovelNarrationPager? get _activeNarrationPager =>
      controller.tts.enabled ? null : _narrationPager;

  @override
  void initState() {
    super.initState();
    _displayTextNotifier = ValueNotifier<String>('')..addListener(_syncStageText);
    panel.textController.addListener(_handleInputTextChanged);
    _lastTextSpeedCps = panel.controller.settings.textSpeedCps;
    panel.controller.settings.addListener(_handleRevealSettingsChanged);
    _lastTtsEnabled = panel.controller.tts.enabled;
    panel.controller.tts.addListener(_handleTtsModeChanged);
    _swipeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _swipeHintTimer = Timer(const Duration(seconds: 5), () {
      if (mounted && _showSwipeHint) {
        setState(() => _showSwipeHint = false);
      }
    });
  }

  @override
  void didUpdateWidget(covariant _NovelDialogPanelBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.panel.controller.tts != panel.controller.tts) {
      oldWidget.panel.controller.tts.removeListener(_handleTtsModeChanged);
      _lastTtsEnabled = panel.controller.tts.enabled;
      panel.controller.tts.addListener(_handleTtsModeChanged);
    }
    if (oldWidget.panel.controller.settings != panel.controller.settings) {
      oldWidget.panel.controller.settings.removeListener(_handleRevealSettingsChanged);
      _lastTextSpeedCps = panel.controller.settings.textSpeedCps;
      panel.controller.settings.addListener(_handleRevealSettingsChanged);
    }
    if (oldWidget.panel.textController != panel.textController) {
      oldWidget.panel.textController.removeListener(_handleInputTextChanged);
      panel.textController.addListener(_handleInputTextChanged);
    }
    _updateNarrationLayout();
    _syncReveal();

    final targetActorClosed = oldWidget.panel.targetActorName.trim().isNotEmpty &&
        panel.targetActorName.trim().isEmpty;
    if (targetActorClosed && !_readerDragging && !_swipeTransitioning) {
      _swipeController.stop(canceled: false);
      _horizontalDragDistance = 0;
      _swipeVisualOffset = 0;
      _swipeTransitioning = false;
      if (panel.focusNode.hasFocus) {
        panel.focusNode.unfocus();
      }
    }

    if (oldWidget.panel.active != panel.active) {
      if (panel.active) {
        _resumeRevealIfNeeded();
      } else {
        _pauseRevealForHiddenStory();
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final media = MediaQuery.of(context);
    final nextAnimationsDisabled = media.disableAnimations;
    final firstLayout = _narrationPager == null;
    final animationsChanged = nextAnimationsDisabled != _animationsDisabled;
    _animationsDisabled = nextAnimationsDisabled;
    final pagingChanged = _updateNarrationLayout();
    if (animationsChanged || pagingChanged) {
      _syncReveal(force: firstLayout || animationsChanged);
    }
    if (firstLayout) _settleCommittedHistoryOnMount();
  }

  bool _updateNarrationLayout() {
    final media = MediaQuery.of(context);
    final viewport = NovelViewportMetrics.fromMediaQuery(media);
    final defaults = DefaultTextStyle.of(context).style;
    TextStyle style(bool mixed) => defaults.merge(
      _novelNarrationStyle(
        viewport,
        fontFamily: controller.settings.fontFamily,
        fontSize: controller.settings.fontSize,
        mixed: mixed,
      ),
    );

    double width(bool mixed) => math.max(
      0.0,
      math.min(
        _novelNarrationMaxWidth(viewport),
        widget.width - 2 * _novelNarrationInset(viewport, mixed: mixed),
      ),
    );

    final next = _NovelNarrationPager(
      stage: panel.stageScreen != null,
      width: width(false),
      mixedWidth: width(true),
      style: style(false),
      mixedStyle: style(true),
      maxLines: viewport.shortWide ? 3 : 4,
      scaler: media.textScaler,
      direction: Directionality.of(context),
      locale: Localizations.maybeLocaleOf(context),
    );
    final previous = _narrationPager;
    if (previous?.hasSameLayout(next) == true) return false;
    final sentence = controller.currentSentence;
    if (previous != null &&
        !controller.tts.enabled &&
        sentence != null &&
        identical(sentence, _lastSyncedSentence)) {
      _preservePageAfterReflow(sentence, previous, next);
    }
    _narrationPager = next;
    return true;
  }

  void _preservePageAfterReflow(
    NovelSentence sentence,
    _NovelNarrationPager previous,
    _NovelNarrationPager next,
  ) {
    if (sentence.hasMixedContent) {
      final oldPages = _novelMixedReaderPages(
        sentence,
        narrationPager: previous,
      );
      if (oldPages.isEmpty) return;
      final oldIndex = _safeMixedPageIndex(oldPages);
      final kind = oldPages[oldIndex].kind;
      final offset = oldPages
          .take(oldIndex)
          .where((page) => page.kind == kind)
          .fold(0, (sum, page) => sum + _novelNarrationReadingLength(page.text));
      final newPages = _novelMixedReaderPages(sentence, narrationPager: next);
      final first = newPages.indexWhere((page) => page.kind == kind);
      if (first < 0) return;
      final phasePages = newPages
          .skip(first)
          .takeWhile((page) => page.kind == kind)
          .map((page) => page.text)
          .toList();
      _mixedPageIndex = first + _novelNarrationPageAtOffset(phasePages, offset);
    } else if (_currentSentenceUsesNarrationPaging(sentence)) {
      final text = _sanitizeNovelSentenceReaderText(sentence);
      final offset = previous
          .pages(text)
          .take(_narrationPageIndex)
          .fold(0, (sum, page) => sum + _novelNarrationReadingLength(page));
      _narrationPageIndex = _novelNarrationPageAtOffset(next.pages(text), offset);
    }
  }

  void _handleTtsModeChanged() {
    if (!mounted) return;
    final enabled = controller.tts.enabled;
    if (enabled) {
      // 朗读模式下由真实音频 item 驱动字幕；停止原有逐字动画和打字音。
      _revealTimer?.cancel();
      _revealTimer = null;
      _revealing = false;
      _typingSoundForReveal = false;
      controller.setReaderRevealing(false, notify: false);
      if (!_lastTtsEnabled) unawaited(controller.bgm.stopTypingSound());
    } else if (_lastTtsEnabled) {
      // 只在退出朗读模式时恢复普通阅读的逐字显示。
      _syncReveal(force: true);
    }
    _lastTtsEnabled = enabled;
    setState(() {});
  }

  void _handleInputTextChanged() {
    if (mounted) setState(() {});
  }

  StageLine? _stageLine;
  bool _pendingStageText = false;
  void _syncStageText() {
    if (panel.stageScreen == null || _pendingStageText) return;
    _pendingStageText = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pendingStageText = false;
      if (!mounted) return;
      final screen = panel.stageScreen;
      if (screen == null) return;
      final line = _stageLine;
      screen.readerShowsDialogue = !controller.tts.enabled;
      screen.line.value = line == null ? null : (
        actor: line.actor, listener: line.listener, name: line.name,
        avatar: line.avatar, portrait: line.portrait,
        full: line.full, visible: controller.tts.enabled ? line.full : stageSubtitle(_displayTextNotifier.value),
        fontSize: line.fontSize, font: line.font, bottom: line.bottom,
      );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  String? _replayMessageKey;
  bool get _replayingTurn => _replayMessageKey == _currentAssistantMessageKey;

  void _replayTurn() {
    if (controller.sentences.isEmpty || _swipeTransitioning) return;
    panel.focusNode.unfocus();
    if (controller.tts.enabled) controller.toggleTts();
    _replayMessageKey = _currentAssistantMessageKey;
    _restoreEntryTail = false;
    _enterPreviousSentenceAtLastReaderPage = false;
    _mixedPageIndex = _narrationPageIndex = 0;
    _advancingReaderPage = true;
    _skippedRevealIdentity = '';
    _typingSoundVisited.clear();
    controller.rewindReader();
    setState(() => _syncReveal(force: true));
  }

  bool get _revealInstantly =>
      _animationsDisabled || (!_replayingTurn &&
      ((controller.isEntryHistoryMessage && !controller.stagingOpening) ||
          controller.settings.textSpeedCps <= 0));

  bool get _mountedFromCommittedHistory {
    if (controller.isGenerating) return false;
    final message = controller.lastAssistantMessage;
    if (message == null) return false;
    final status = message.status.trim().toLowerCase();
    return !const <String>{
      'sending',
      'streaming',
      'pending',
      'generating',
    }.contains(status);
  }

  void _settleCommittedHistoryOnMount() {
    if (!_mountedFromCommittedHistory || controller.stagingOpening) return;
    _revealTimer?.cancel();
    _revealTimer = null;
    _visibleLength = _fullRuneLength;
    _publishVisibleText();
    _revealing = false;
    _typingSoundForReveal = false;
    controller.setReaderRevealing(false, notify: false);
  }

  void _handleRevealSettingsChanged() {
    if (!mounted) return;
    final layoutChanged = _updateNarrationLayout();
    if (layoutChanged) setState(_syncReveal);
    final nextSpeed = controller.settings.textSpeedCps;
    if (nextSpeed == _lastTextSpeedCps) return;
    _lastTextSpeedCps = nextSpeed;
    if (_revealInstantly) {
      _revealTimer?.cancel();
      _revealTimer = null;
      _visibleLength = _fullRuneLength;
      _publishVisibleText();
      _typingSoundForReveal = false;
      if (_revealing && mounted) setState(() => _revealing = false);
      unawaited(controller.bgm.stopTypingSound());
      return;
    }
    if (_revealing) _scheduleReveal();
  }

  void _handleInputLayoutHeightChanged(double height) {
    final safeHeight = height.isFinite ? math.max(0.0, height) : 0.0;
    if ((_measuredInputBarHeight - safeHeight).abs() < .5) return;
    if (!mounted) return;
    setState(() => _measuredInputBarHeight = safeHeight);
  }

  double _adaptiveFooterHeight({
    required double availableWidth,
    required bool compact,
    required bool shortViewport,
    required bool choicesVisible,
    required bool inputContextVisible,
  }) {
    final base = shortViewport ? 46.0 : (compact ? 52.0 : 54.0);
    final contextReserve = inputContextVisible
        ? (shortViewport ? 30.0 : (compact ? 33.0 : 34.0))
        : 0.0;
    final text = panel.textController.text;
    if (text.isEmpty) return base + contextReserve;

    var textWidth = math.min(availableWidth, 720.0) - 124.0;
    if (!choicesVisible) textWidth -= 56.0;
    if (controller.luckyCardCount > 0) textWidth -= 50.0;
    textWidth = textWidth.clamp(150.0, 560.0).toDouble();

    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(fontSize: 14, height: 1.35),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 5,
    )..layout(maxWidth: textWidth);

    final lines = painter.computeLineMetrics().length.clamp(1, 5);
    return base +
        contextReserve +
        (lines - 1) * (shortViewport ? 17.0 : (compact ? 19.0 : 20.0));
  }

  String get _fullText => _lastFullText;

  int get _fullRuneLength => _lastFullRunes.length;

  void _publishVisibleText() {
    final safeLength = _visibleLength.clamp(0, _fullRuneLength);
    final next = safeLength >= _fullRuneLength
        ? _fullText
        : String.fromCharCodes(_lastFullRunes.take(safeLength));
    // Streaming updates compare raw prefixes. Format only the rendered subtitles.
    if (_displayTextNotifier.value != next) {
      _displayTextNotifier.value = next;
    }
  }

  void _pauseRevealForHiddenStory() {
    _revealTimer?.cancel();
    _revealTimer = null;
    _revealing = false;
    controller.setReaderRevealing(false, notify: false);
    unawaited(controller.bgm.stopTypingSound());
  }

  void _resumeRevealIfNeeded() {
    if (!panel.active ||
        _revealInstantly ||
        _skippedRevealIdentity == _lastIdentity ||
        _visibleLength >= _fullRuneLength) {
      return;
    }
    _revealing = true;
    _scheduleReveal();
  }

  String get _currentAssistantMessageKey {
    final message = controller.lastAssistantMessage;
    final timestamp = message?.timestamp ?? 0;
    if (timestamp > 0) return 'timestamp:$timestamp';
    final id = message?.id.trim() ?? '';
    if (id.isNotEmpty) return id;
    return 'assistant-message';
  }

  List<_NovelMixedReaderPage> _mixedReaderPagesForCurrentSentence() {
    return _novelMixedReaderPages(
      controller.currentSentence,
      narrationPager: _activeNarrationPager,
    );
  }

  int _safeMixedPageIndex(List<_NovelMixedReaderPage> pages) {
    if (pages.isEmpty) return 0;
    return _mixedPageIndex.clamp(0, pages.length - 1).toInt();
  }

  bool _currentSentenceUsesNarrationPaging(NovelSentence? sentence) {
    if (controller.tts.enabled ||
        sentence == null ||
        !_novelSentenceLooksLikeStandaloneNarration(sentence)) {
      return false;
    }

    return controller.currentSpeakerName.trim().isEmpty &&
        controller.currentSpeakerCharacter == null;
  }

  List<String> _narrationPagesForCurrentSentence() {
    final sentence = controller.currentSentence;
    final full = _sanitizeNovelSentenceReaderText(sentence);
    if (!_currentSentenceUsesNarrationPaging(sentence)) {
      return <String>[full];
    }
    final pages = _activeNarrationPager?.pages(full);
    return pages == null || pages.isEmpty ? <String>[full] : pages;
  }

  int _safeNarrationPageIndex(List<String> pages) {
    if (pages.isEmpty) return 0;
    return _narrationPageIndex.clamp(0, pages.length - 1).toInt();
  }

  bool get _hasNextNarrationReaderPage {
    final sentence = controller.currentSentence;
    if (!_currentSentenceUsesNarrationPaging(sentence)) return false;
    final pages = _narrationPagesForCurrentSentence();
    return pages.length > 1 &&
        _safeNarrationPageIndex(pages) < pages.length - 1;
  }

  bool get _hasPreviousNarrationReaderPage {
    final sentence = controller.currentSentence;
    if (!_currentSentenceUsesNarrationPaging(sentence)) return false;
    final pages = _narrationPagesForCurrentSentence();
    return pages.length > 1 && _safeNarrationPageIndex(pages) > 0;
  }

  void _setNarrationReaderPage(int nextIndex) {
    final pages = _narrationPagesForCurrentSentence();
    if (pages.length <= 1) return;
    final target = nextIndex.clamp(0, pages.length - 1).toInt();
    if (target == _safeNarrationPageIndex(pages)) return;

    if (mounted) {
      setState(() => _narrationPageIndex = target);
    } else {
      _narrationPageIndex = target;
    }
    _syncReveal(force: true);
  }

  bool get _hasNextMixedReaderPage {
    final pages = _mixedReaderPagesForCurrentSentence();
    return pages.isNotEmpty && _safeMixedPageIndex(pages) < pages.length - 1;
  }

  bool get _hasPreviousMixedReaderPage {
    final pages = _mixedReaderPagesForCurrentSentence();
    return pages.isNotEmpty && _safeMixedPageIndex(pages) > 0;
  }

  bool get _canBrowseStoryboard =>
      panel.illustratedReading && !controller.isGenerating;

  bool get _hasNextStoryboardReaderFrame =>
      _canBrowseStoryboard && controller.hasNextStoryboardFrame;

  bool get _hasPreviousStoryboardReaderFrame =>
      _canBrowseStoryboard && controller.hasPreviousStoryboardFrame;

  bool get _canMoveNextReaderPage =>
      controller.tts.enabled ? controller.hasNext :
      _hasNextMixedReaderPage ||
      _hasNextNarrationReaderPage ||
      _hasNextStoryboardReaderFrame ||
      controller.hasNext;

  bool get _canMovePreviousReaderPage =>
      controller.tts.enabled ? controller.hasPrevious :
      _hasPreviousMixedReaderPage ||
      _hasPreviousNarrationReaderPage ||
      _hasPreviousStoryboardReaderFrame ||
      controller.hasPrevious;

  void _setMixedReaderPage(int nextIndex) {
    final pages = _mixedReaderPagesForCurrentSentence();
    if (pages.isEmpty) return;
    final target = nextIndex.clamp(0, pages.length - 1).toInt();
    if (target == _safeMixedPageIndex(pages)) return;

    if (mounted) {
      setState(() => _mixedPageIndex = target);
    } else {
      _mixedPageIndex = target;
    }
    _syncReveal(force: true);
  }

  int? _preservedRevealLengthForStructuralRefresh({
    required String messageKey,
    required int sentenceIndex,
    required String nextFull,
  }) {
    if (_lastIdentity.isEmpty ||
        _lastRevealMessageKey != messageKey ||
        _lastRevealSentenceIndex != sentenceIndex ||
        nextFull.isEmpty) {
      return null;
    }

    final previousFull = _lastFullText;
    final visibleText = _displayTextNotifier.value;
    final nextLength = nextFull.runes.length;

    if (previousFull == nextFull) {
      return _visibleLength.clamp(0, nextLength).toInt();
    }

    if (visibleText.isNotEmpty && nextFull.startsWith(visibleText)) {
      return visibleText.runes.length.clamp(0, nextLength).toInt();
    }
    if (visibleText.isNotEmpty && visibleText.startsWith(nextFull)) {
      return nextLength;
    }
    return null;
  }

  void _syncReveal({bool force = false}) {
    if (controller.tts.enabled) {
      _revealTimer?.cancel();
      _revealTimer = null;
      _revealing = false;
      _typingSoundForReveal = false;
      _displayTextNotifier.value = '';
      controller.setReaderRevealing(false, notify: false);
      unawaited(controller.bgm.stopTypingSound());
      return;
    }
    final sentence = controller.currentSentence;
    _lastSyncedSentence = sentence;
    final messageKey = _currentAssistantMessageKey;

    final sentenceIdentity =
        '$messageKey|${controller.currentSentenceIndex}|${sentence?.speakerName ?? ''}|${sentence?.type ?? ''}';
    final mixedPages = _novelMixedReaderPages(
      sentence,
      narrationPager: _activeNarrationPager,
    );
    final usesNarrationPaging =
        mixedPages.isEmpty && _currentSentenceUsesNarrationPaging(sentence);
    final narrationPages = usesNarrationPaging
        ? _narrationPagesForCurrentSentence()
        : <String>[];
    final restoreEntryTail = _restoreEntryTail && controller.isEntryHistoryMessage && !controller.hasNext;

    if (sentenceIdentity != _lastSentenceIdentity) {
      _lastSentenceIdentity = sentenceIdentity;
      if (_enterPreviousSentenceAtLastReaderPage || restoreEntryTail) {
        if (mixedPages.isNotEmpty) {
          _mixedPageIndex = mixedPages.length - 1;
          _narrationPageIndex = 0;
        } else if (usesNarrationPaging && narrationPages.isNotEmpty) {
          _mixedPageIndex = 0;
          _narrationPageIndex = narrationPages.length - 1;
        } else {
          _mixedPageIndex = 0;
          _narrationPageIndex = 0;
        }
      } else {
        _mixedPageIndex = 0;
        _narrationPageIndex = 0;
      }
      _enterPreviousSentenceAtLastReaderPage = false;
    } else if (mixedPages.isNotEmpty) {
      _mixedPageIndex = _safeMixedPageIndex(mixedPages);
      _narrationPageIndex = 0;
    } else {
      _mixedPageIndex = 0;
      _narrationPageIndex = usesNarrationPaging
          ? _safeNarrationPageIndex(narrationPages)
          : 0;
    }
    // Keyboard/viewport changes can repaginate an already restored paragraph.
    // Stay at its end until the reader explicitly swipes to review earlier text.
    if (restoreEntryTail) {
      if (mixedPages.isNotEmpty) _mixedPageIndex = mixedPages.length - 1;
      if (narrationPages.isNotEmpty) _narrationPageIndex = narrationPages.length - 1;
    }

    final activeMixedPage = mixedPages.isEmpty
        ? null
        : mixedPages[_safeMixedPageIndex(mixedPages)];
    final activeNarrationPage = usesNarrationPaging && narrationPages.isNotEmpty
        ? narrationPages[_safeNarrationPageIndex(narrationPages)]
        : null;

    final full = sentence?.hasMixedContent == true
        ? (activeMixedPage?.text ?? '')
        : (activeNarrationPage ?? _sanitizeNovelSentenceReaderText(sentence));
    final pageToken = activeMixedPage != null
        ? '${activeMixedPage.kind.name}:$_mixedPageIndex'
        : activeNarrationPage != null
            ? 'narration:$_narrationPageIndex'
            : (sentence?.hasMixedContent == true ? 'mixed-empty' : 'single');
    final identity = '$sentenceIdentity|$pageToken';

    final structuralPreservedLength = !force && identity != _lastIdentity
        ? _preservedRevealLengthForStructuralRefresh(
            messageKey: messageKey,
            sentenceIndex: controller.currentSentenceIndex,
            nextFull: full,
          )
        : null;

    if (force || identity != _lastIdentity) {
      if (_replayingTurn && identity != _lastIdentity) _skippedRevealIdentity = '';
      final keepTypingSound = _typingSoundForReveal;
      _lastIdentity = identity;
      _lastFullText = full;
      _lastFullRunes = full.runes.toList(growable: false);
      _lastRevealMessageKey = messageKey;
      _lastRevealSentenceIndex = controller.currentSentenceIndex;
      _revealTimer?.cancel();
      _revealTimer = null;

      if (structuralPreservedLength != null) {
        _visibleLength = structuralPreservedLength
            .clamp(0, _fullRuneLength)
            .toInt();
        _publishVisibleText();
        _typingSoundForReveal = keepTypingSound;

        if (_revealInstantly || _visibleLength >= _fullRuneLength) {
          _visibleLength = _fullRuneLength;
          _publishVisibleText();
          _revealing = false;
          _typingSoundForReveal = false;
        } else {
          _revealing = true;
          _scheduleReveal();
        }
        return;
      }

      _visibleLength = 0;
      _displayTextNotifier.value = '';

      if (_revealInstantly || _skippedRevealIdentity == identity) {
        _visibleLength = _fullRuneLength;
        _publishVisibleText();
        _revealing = false;
        _typingSoundForReveal = false;
        return;
      }

      final soundKey = '$messageKey|${controller.currentSentenceIndex}|$pageToken';
      _typingSoundForReveal = _typingSoundVisited.add(soundKey);

      _revealing = full.isNotEmpty;
      _scheduleReveal();
      return;
    }

    if (full != _lastFullText) {
      final previousLength = _lastFullRunes.length;
      final nextRunes = full.runes.toList(growable: false);
      final nextLength = nextRunes.length;
      _lastFullText = full;
      _lastFullRunes = nextRunes;

      if (_revealInstantly || _skippedRevealIdentity == identity) {
        _revealTimer?.cancel();
        _revealTimer = null;
        _visibleLength = nextLength;
        _publishVisibleText();
        _typingSoundForReveal = false;
        if (_revealing && mounted) setState(() => _revealing = false);
        return;
      }

      if (_visibleLength > nextLength) {
        _visibleLength = nextLength;
        _publishVisibleText();
      }

      if (nextLength > previousLength &&
          _visibleLength < nextLength &&
          _revealTimer == null) {
        _revealing = true;
        _scheduleReveal();
      }
    }
  }

  void _scheduleReveal({String afterCharacter = ''}) {
    _revealTimer?.cancel();
    _revealTimer = null;
    if (controller.tts.enabled) {
      _revealing = false;
      _typingSoundForReveal = false;
      unawaited(controller.bgm.stopTypingSound());
      return;
    }

    if (!panel.active) {
      _revealing = false;
      return;
    }

    final runes = _lastFullRunes;
    final skippedByUser = _skippedRevealIdentity == _lastIdentity;
    if (_revealInstantly || skippedByUser) {
      _visibleLength = runes.length;
      _publishVisibleText();
      _typingSoundForReveal = false;
      if (_revealing && mounted) setState(() => _revealing = false);
      if (skippedByUser || !controller.isGenerating) {
        unawaited(controller.bgm.stopTypingSound());
      }
      return;
    }
    if (!mounted || _visibleLength >= runes.length) {
      if (_revealing && mounted) {
        setState(() => _revealing = false);
      }
      if (!controller.isGenerating) {
        unawaited(controller.bgm.stopTypingSound());
      }
      return;
    }

    final configured = controller.settings.textSpeedCps;
    final speed = _replayingTurn && configured <= 0 ? 36 : configured;
    var delay = _storyTypingDelay(panel.stageScreen == null ? speed : stageTypingSpeed(speed), afterCharacter);
    if (panel.stageScreen != null && _visibleLength == 0) {
      delay = const Duration(milliseconds: 360);
    }

    if (controller.isGenerating &&
        _visibleLength == 0 &&
        afterCharacter.isEmpty &&
        delay < const Duration(milliseconds: 72)) {
      delay = const Duration(milliseconds: 72);
    }

    _revealTimer = Timer(delay, () {
      if (!mounted || !panel.active) {
        _revealTimer = null;
        unawaited(controller.bgm.stopTypingSound());
        return;
      }

      final latestRunes = _lastFullRunes;
      if (latestRunes.isEmpty || _visibleLength >= latestRunes.length) {
        _finishReveal();
        return;
      }

      final current =
          String.fromCharCode(latestRunes[_visibleLength.clamp(0, latestRunes.length - 1)]);
      _visibleLength = (_visibleLength + 1).clamp(0, latestRunes.length);
      _publishVisibleText();

      if (controller.settings.typingSoundEnabled &&
          _typingSoundForReveal &&
          _shouldPlayNovelTypingTick(
            visibleLength: _visibleLength,
            currentCharacter: current,
          )) {
        controller.bgm.playTypingTick();
      }

      if (_visibleLength >= latestRunes.length) {
        _finishReveal();
      } else {
        _scheduleReveal(afterCharacter: current);
      }
    });
  }

  void _finishReveal() {
    _revealTimer?.cancel();
    _revealTimer = null;
    if (mounted) setState(() => _revealing = false);

    if (!controller.isGenerating) {
      unawaited(controller.bgm.stopTypingSound());
    }
  }

  void _handleStageTap() {
    if (!panel.active || _swipeTransitioning) return;

    if (panel.targetActorName.trim().isNotEmpty) return;

    if (panel.focusNode.hasFocus &&
        MediaQuery.viewInsetsOf(context).bottom > 0) {
      panel.focusNode.unfocus();
      return;
    }

    if (panel.focusNode.hasFocus) {
      panel.focusNode.unfocus();
    }
    _handleStoryTap();
  }

  void _handleStoryTap() {
    if (_revealing) {
      _skippedRevealIdentity = _lastIdentity;
      _typingSoundForReveal = false;
      _visibleLength = _fullRuneLength;
      _publishVisibleText();
      _finishReveal();
      unawaited(controller.bgm.stopTypingSound());
      return;
    }

    if (_hasNextMixedReaderPage ||
        _hasNextNarrationReaderPage ||
        _hasNextStoryboardReaderFrame) {
      unawaited(_goNextAfterTypingStops());
      return;
    }

    if (controller.isGenerating) {
      _skippedRevealIdentity = _lastIdentity;
      _typingSoundForReveal = false;
      _visibleLength = _fullRuneLength;
      _publishVisibleText();
      _finishReveal();
      unawaited(controller.bgm.stopTypingSound());
      return;
    }

    if (controller.hasNext || controller.pendingFateRevert) {
      unawaited(_goNextAfterTypingStops());
    } else if (controller.stagingOpening) {
      controller.finishPrologue();
    } else if (!panel.isExploring && controller.usesStoryMap &&
        controller.choices.isEmpty && !controller.forcedBattlePending) {
      panel.onStageFinished?.call();
    }
  }

  Future<void> _goNextAfterTypingStops() async {
    await controller.bgm.stopTypingSound();
    if (!mounted) return;
    _advanceReaderPage();
  }

  void _advanceReaderPage() {
    if (_canBrowseStoryboard && controller.moveStoryboardFrame(1)) return;
    if (_hasNextMixedReaderPage) {
      _advancingReaderPage = panel.illustratedReading;
      _setMixedReaderPage(_mixedPageIndex + 1);
      return;
    }
    if (_hasNextNarrationReaderPage) {
      _advancingReaderPage = panel.illustratedReading;
      _setNarrationReaderPage(_narrationPageIndex + 1);
      return;
    }

    final hadControllerNext = controller.hasNext;
    _advancingReaderPage = panel.illustratedReading && hadControllerNext;
    controller.goNext();
    if (hadControllerNext) {
      _syncReveal(force: true);
    }
  }

  double _swipeLimit(double width) =>
      (width * .22).clamp(72.0, 126.0).toDouble();

  Widget _withSwipeMotion(Widget child, double width) {
    final progress =
        (_swipeVisualOffset.abs() / _swipeLimit(width)).clamp(0.0, 1.0);
    final opacity = (1.0 - progress * .20).clamp(.80, 1.0).toDouble();

    return Opacity(
      opacity: opacity,
      child: Transform.translate(
        offset: Offset(_swipeVisualOffset, 0),
        child: child,
      ),
    );
  }

  Future<void> _animateSwipeTo(
    double target, {
    required Duration duration,
    required Curve curve,
  }) async {
    if (!mounted) return;

    _swipeController.stop();
    _swipeController.duration = duration;
    final begin = _swipeVisualOffset;
    final animation = Tween<double>(begin: begin, end: target).animate(
      CurvedAnimation(parent: _swipeController, curve: curve),
    );

    void tick() {
      if (!mounted) return;
      setState(() => _swipeVisualOffset = animation.value);
    }

    _swipeController.addListener(tick);
    try {
      await _swipeController.forward(from: 0);
    } finally {
      _swipeController.removeListener(tick);
    }
  }

  Future<void> _springSwipeBack() async {
    if (_swipeTransitioning) return;
    _swipeTransitioning = true;
    try {
      await _animateSwipeTo(
        0,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
      );
    } finally {
      _horizontalDragDistance = 0;
      _swipeTransitioning = false;
    }
  }

  Future<void> _commitSwipe(int direction) async {
    if (_swipeTransitioning || !mounted) return;

    final canMove = direction < 0
        ? _canMoveNextReaderPage
        : _canMovePreviousReaderPage;
    if (!canMove) {
      await _springSwipeBack();
      return;
    }

    _swipeTransitioning = true;
    _swipeHintTimer?.cancel();
    if (_showSwipeHint && mounted) {
      setState(() => _showSwipeHint = false);
    }

    if (_revealing) {
      _finishReveal();
    }
    await controller.bgm.stopTypingSound();
    if (!mounted) return;

    final width = MediaQuery.sizeOf(context).width;
    final exit = _swipeLimit(width) * (direction < 0 ? -1 : 1);

    try {
      await _animateSwipeTo(
        exit,
        duration: const Duration(milliseconds: 125),
        curve: Curves.easeOutCubic,
      );
      if (!mounted) return;

      if (controller.tts.enabled) {
        // 朗读以整句同步，手动翻页也交给控制器切换对应语音。
        if (direction < 0) {
          controller.goNext();
        } else {
          controller.goPrevious();
        }
        _syncReveal(force: true);
      } else if (direction < 0) {
        _advanceReaderPage();
      } else if (!_canBrowseStoryboard || !controller.moveStoryboardFrame(-1)) {
        if (_hasPreviousMixedReaderPage) {
          _mixedPageIndex = _safeMixedPageIndex(
                _mixedReaderPagesForCurrentSentence(),
              ) -
              1;
          _syncReveal(force: true);
        } else if (_hasPreviousNarrationReaderPage) {
          final pages = _narrationPagesForCurrentSentence();
          _narrationPageIndex = _safeNarrationPageIndex(pages) - 1;
          _syncReveal(force: true);
        } else {
          _enterPreviousSentenceAtLastReaderPage = true;
          controller.goPrevious();
          _syncReveal(force: true);
        }
      }

      if (!mounted) return;

      setState(() {
        _horizontalDragDistance = 0;
        _swipeVisualOffset = direction < 0 ? 30.0 : -30.0;
      });

      await _animateSwipeTo(
        0,
        duration: const Duration(milliseconds: 190),
        curve: Curves.easeOutCubic,
      );
    } finally {
      _horizontalDragDistance = 0;
      _swipeVisualOffset = 0;
      _swipeTransitioning = false;
      if (mounted) setState(() {});
    }
  }

  bool get _inputBlocksReaderGesture {
    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
    return !panel.active || panel.isExploring ||
        (panel.focusNode.hasFocus && keyboardVisible);
  }

  void _handleHorizontalDragStart(DragStartDetails details) {
    _restoreEntryTail = false;
    if (_inputBlocksReaderGesture ||
        _swipeTransitioning) {
      return;
    }
    _swipeController.stop();
    _horizontalDragDistance = 0;
    _readerDragging = true;
    panel.focusNode.unfocus();
    if (panel.targetActorName.trim().isNotEmpty) {
      panel.onClearTargetActor?.call();
    }
  }

  void _handleHorizontalDragUpdate(DragUpdateDetails details) {
    if (_inputBlocksReaderGesture ||
        _swipeTransitioning) {
      return;
    }

    _horizontalDragDistance += details.primaryDelta ?? 0;
    final width = MediaQuery.sizeOf(context).width;
    final limit = _swipeLimit(width);
    final wantsNext = _horizontalDragDistance < 0;
    final canMove =
        wantsNext ? _canMoveNextReaderPage : _canMovePreviousReaderPage;

    final rawVisual = canMove
        ? _horizontalDragDistance
        : _horizontalDragDistance * .18;
    final visual = rawVisual.clamp(-limit, limit).toDouble();

    setState(() => _swipeVisualOffset = visual);
  }

  void _handleHorizontalDragEnd(DragEndDetails details) {
    _readerDragging = false;
    if (_inputBlocksReaderGesture ||
        _swipeTransitioning) {
      _horizontalDragDistance = 0;
      if (_swipeVisualOffset != 0) {
        unawaited(_springSwipeBack());
      }
      return;
    }

    final velocity = details.primaryVelocity ?? 0;
    final distance = _horizontalDragDistance;

    final hasEnoughDistance = distance.abs() >= 46;
    final hasEnoughVelocity = velocity.abs() >= 320;
    if (!hasEnoughDistance && !hasEnoughVelocity) {
      unawaited(_springSwipeBack());
      return;
    }

    final directionSource = hasEnoughDistance ? distance : velocity;
    final direction = directionSource < 0 ? -1 : 1;
    final canMove = direction < 0
        ? _canMoveNextReaderPage
        : _canMovePreviousReaderPage;

    if (!canMove) {
      unawaited(_springSwipeBack());
      return;
    }

    unawaited(_commitSwipe(direction));
  }

  void _handleHorizontalDragCancel() {
    _readerDragging = false;
    if (_swipeVisualOffset != 0 && !_swipeTransitioning) {
      unawaited(_springSwipeBack());
    }
  }

  @override
  void dispose() {
    _revealTimer?.cancel();
    _swipeHintTimer?.cancel();
    unawaited(controller.bgm.stopTypingSound());
    controller.setReaderRevealing(false, notify: false);
    panel.textController.removeListener(_handleInputTextChanged);
    panel.controller.settings.removeListener(_handleRevealSettingsChanged);
    panel.controller.tts.removeListener(_handleTtsModeChanged);
    _introTimer?.cancel();
    _swipeController.dispose();
    _displayTextNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final movieReading = controller.tts.enabled;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _scheduleIntro();
        controller.setReaderRevealing(
          !movieReading && panel.active && _revealing,
        );
      }
    });
    final ttsMessage = controller.lastAssistantMessage;
    final ttsItemIndex = controller.tts.currentItemIndex;
    final activeTtsItem = ttsMessage != null &&
            ttsItemIndex != null &&
            ttsItemIndex >= 0 &&
            ttsItemIndex < ttsMessage.sentenceItems.length
        ? ttsMessage.sentenceItems[ttsItemIndex]
        : null;
    final ttsSentence = activeTtsItem ?? controller.currentSentence;
    final ttsDialogue = ttsSentence != null && ttsSentence.hasSpeech && !ttsSentence.isNarration;
    final ttsSpeaker = ttsSentence?.isProtagonist == true
        ? controller.protagonistName
        : ((ttsSentence?.speakerName.trim().isNotEmpty ?? false) ? ttsSentence!.speakerName.trim() : '???');
    final ttsSubtitle = ttsSentence == null
        ? ''
        : ttsDialogue
            ? _novelDialogueBody(_sanitizeNovelSpokenText(ttsSentence.text),
                ttsSpeaker, ttsSentence.isProtagonist, originalSpeakerName: ttsSentence.speakerName)
            : _sanitizeNovelStreamingText(ttsSentence.readerText).trim();
    final sentence = controller.currentSentence;
    final controllerSpeaker = controller.currentSpeakerName.trim();
    final sentenceSpeaker = sentence?.speakerName.trim() ?? '';
    final speaker =
        controllerSpeaker.isNotEmpty ? controllerSpeaker : sentenceSpeaker;
    final character = controller.currentSpeakerCharacter;
    final sentenceType = sentence?.type.toLowerCase().trim() ?? '';
    final isHost =
        sentence?.isProtagonist == true || character?.isMain == true;
    final hasSpeaker = speaker.isNotEmpty || character != null;
    final isNarration = sentence == null ||
        (!hasSpeaker &&
            (sentence.isNarration ||
                sentenceType == 'narration' ||
                sentenceType == 'action'));
    final mode = isNarration
        ? _NovelLineMode.narration
        : isHost
            ? _NovelLineMode.protagonist
            : _NovelLineMode.npc;

    final mixedPages = _novelMixedReaderPages(
      sentence,
      narrationPager: _activeNarrationPager,
    );
    final mixedPageIndex = _safeMixedPageIndex(mixedPages);
    final activeMixedPage =
        mixedPages.isEmpty ? null : mixedPages[mixedPageIndex];
    final isMixedSentence = sentence?.hasMixedContent == true;
    final mixedNarrationPageActive = isMixedSentence &&
        activeMixedPage != null &&
        activeMixedPage.kind != _NovelMixedPageKind.dialogue;
    final dialoguePageActive = isMixedSentence
        ? activeMixedPage?.kind == _NovelMixedPageKind.dialogue
        : mode != _NovelLineMode.narration;
    final currentPortraitUrl = controller.currentPortraitUrl.trim();
    final staged = panel.stageScreen != null && !panel.isExploring;
    final stageActors = !staged && !panel.illustratedReading && !movieReading && dialoguePageActive && currentPortraitUrl.isNotEmpty
        ? <_NovelStageActorVisual>[
            _NovelStageActorVisual(
              id: character?.id.trim().isNotEmpty == true
                  ? character!.id.trim()
                  : (sentence?.characterId.trim().isNotEmpty == true
                      ? sentence!.characterId.trim()
                      : speaker),
              name: speaker.isNotEmpty
                  ? speaker
                  : (isHost ? controller.protagonistName : '角色'),
              portraitUrl: currentPortraitUrl,
              active: true,
              selected: false,
              protagonist: isHost,
            ),
          ]
        : const <_NovelStageActorVisual>[];
    final hasNextMixedReaderPage =
        mixedPages.isNotEmpty && mixedPageIndex < mixedPages.length - 1;
    final hasPreviousMixedReaderPage =
        mixedPages.isNotEmpty && mixedPageIndex > 0;
    final targetActorActive = panel.targetActorName.trim().isNotEmpty;
    final forcedBattlePending = controller.forcedBattlePending;
    final narrationPages = _narrationPagesForCurrentSentence();
    final narrationPageIndex = _safeNarrationPageIndex(narrationPages);
    final narrationPagingActive =
        _currentSentenceUsesNarrationPaging(sentence) && narrationPages.length > 1;
    final hasNextNarrationReaderPage = narrationPagingActive &&
        narrationPageIndex < narrationPages.length - 1;
    final hasPreviousNarrationReaderPage =
        narrationPagingActive && narrationPageIndex > 0;
    final hasNextStoryboardReaderFrame =
        !movieReading && _hasNextStoryboardReaderFrame;
    final readerHasNext = hasNextMixedReaderPage ||
        hasNextNarrationReaderPage ||
        hasNextStoryboardReaderFrame ||
        (forcedBattlePending ? false : controller.hasNext);
    final readerHasPrevious = hasPreviousMixedReaderPage ||
        hasPreviousNarrationReaderPage ||
        (!movieReading && _hasPreviousStoryboardReaderFrame) ||
        controller.hasPrevious;

    final affection = mode == _NovelLineMode.npc ? character?.affection : null;
    final affectionPulse = mode == _NovelLineMode.npc
        ? controller.affectionPulseFor(character, speaker)
        : null;

    final storyContextOpacity = targetActorActive ? .50 : 1.0;
    final canShowChoices = !targetActorActive &&
        !forcedBattlePending &&
        controller.choices.isNotEmpty &&
        !readerHasNext &&
        !controller.isGenerating &&
        !_revealing &&
        !panel.isExploring;
    final inputEnabled = (panel.isExploring || targetActorActive ||
        (!hasNextMixedReaderPage && !hasNextNarrationReaderPage &&
            !hasNextStoryboardReaderFrame && !_revealing)) &&
        !controller.isGenerating &&
        !controller.isCinematic &&
        !controller.pendingFateRevert;

    final emptyTextFallback =
        controller.isGenerating ? '' : '等待故事继续…';

    return LayoutBuilder(
      builder: (context, constraints) {
        final screen = MediaQuery.sizeOf(context);
        final viewport = NovelViewportMetrics.of(
          context,
          desktopMode: controller.desktopMode,
        );
        final compact = viewport.compactContent;
        final shortViewport = viewport.shortViewport;
        final shortWide = viewport.shortWide;
        final availableHeight = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : screen.height - MediaQuery.paddingOf(context).vertical;

        final wideDialogueLayout = viewport.useDesktopDialogue;

        const narrationRightSafeWidth = 0.0;
        
        final dialogueRightSafeWidth = wideDialogueLayout
            ? 0.0 
            : (shortWide 
                ? 52.0 
                : ((controller.hasNext || controller.isGenerating)
                    ? (compact ? 58.0 : 70.0)
                    : 0.0));
        final browsingStory = readerHasNext;

        final composerVisible =
            (panel.isExploring || targetActorActive || (!browsingStory && !_revealing)) &&
            !controller.isGenerating &&
            !forcedBattlePending;

        final surroundingsAction = NovelChoiceDockActionScope.maybeOf(context);
        final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
        final keyboardActive = compact && keyboardInset > 0;
        final surroundingsActionVisible =
            composerVisible &&
            !keyboardActive &&
            surroundingsAction?.visible == true;

        const navigationHeight = 0.0;
        final inputContextVisible = targetActorActive;
        final estimatedComposerHeight = composerVisible
            ? _adaptiveFooterHeight(
                  availableWidth: constraints.maxWidth,
                  compact: compact,
                  shortViewport: shortViewport,
                  choicesVisible: canShowChoices,
                  inputContextVisible: inputContextVisible,
                )
            : 0.0;
        final composerHeight = composerVisible
            ? math.max(estimatedComposerHeight, _measuredInputBarHeight)
            : 0.0;
        final footerHeight = navigationHeight +
            (composerVisible ? composerHeight + (compact ? 4.0 : 6.0) : 0.0);
        final reservedBottom = keyboardActive
            ? 0.0
            : math.max(0.0, panel.bottomReservedHeight);
        final explorationLift = panel.isExploring ? (shortViewport ? 16.0 : 24.0) : 0.0;
        final composerBottom = keyboardActive ? keyboardInset : reservedBottom + explorationLift;
        final footerBottom = reservedBottom;

        final choiceDockHeight = canShowChoices
            ? (shortWide
                ? 30.0
                : (shortViewport ? 38.0 : (compact ? 42.0 : 44.0)))
            : 0.0;

        const choiceBottomGap = 2.0;
        final contentChoiceGap = shortViewport ? 4.0 : (compact ? 5.0 : 6.0);
        final dialogGap = shortViewport ? 10.0 : (compact ? 18.0 : 24.0);
        // Keep the text above the input area even while the composer is hidden.
        final readingInset = panel.isExploring ? 0.0 : viewport.readingInset;
        // Lift the reading layer and speaker together, keeping controls fixed.
        final textLift = panel.isExploring || keyboardActive
            ? 0.0
            : math.min(56.0, availableHeight * (shortViewport ? .035 : .055));
        final panelBottom = footerBottom + textLift + math.max(
          readingInset,
          footerHeight + dialogGap,
        );
        final dialogueBottom = panelBottom + (panel.illustratedReading ? (shortWide ? 8.0 : (compact ? 12.0 : 18.0)) : 0.0);

        final choiceContentBottom = footerBottom + textLift + math.max(
          readingInset,
          footerHeight + choiceBottomGap + choiceDockHeight + contentChoiceGap,
        );
        final choiceContentTop =
            MediaQuery.paddingOf(context).top + viewport.topContentReserve;
        final choiceAvailableContentHeight =
            (availableHeight - choiceContentTop - choiceContentBottom)
                .clamp(0.0, availableHeight)
                .toDouble();

        if (staged) {
          final spoken = movieReading ? ttsDialogue : dialoguePageActive;
          final player = movieReading ? ttsSentence?.isProtagonist == true : isHost;
          final id = movieReading ? ttsSentence?.characterId : sentence?.characterId;
          final actor = !spoken ? '' : player ? 'player' :
              (id?.isNotEmpty == true ? id! : character?.id ?? '');
          final name = !spoken ? '' : player ? '你' :
              movieReading ? ttsSpeaker : character?.name ?? speaker;
          final source = movieReading ? ttsSentence : sentence;
          final person = !spoken ? null : player ? controller.protagonist :
              movieReading ? controller.scenario?.characters[actor] : character;
          final line = (
            avatar: person?.avatarUrl ?? source?.avatarUrl ?? '',
            portrait: person?.portraitUrl ?? source?.portraitUrl ?? '',
            actor: actor,
            listener: actor.isEmpty ? '' : controller.currentStage?.attentionFor(actor) ?? 'player',
            name: name,
            full: stageSubtitle(movieReading ? ttsSubtitle : _fullText), visible: '',
            fontSize: controller.settings.fontSize,
            font: controller.settings.fontFamily,
            bottom: textLift + math.max(58.0, footerHeight + (canShowChoices ? choiceDockHeight + 35 : 20)),
          );
          if (_stageLine != line || panel.stageScreen!.line.value == null) {
            _stageLine = line;
            _syncStageText();
          }
        } else {
          _stageLine = null;
        }
        final addressed = controller.currentStage?.targets[_stageLine?.actor];
        final listenerName = addressed == 'player' ? '你'
            : controller.scenario?.characters[addressed]?.name;
        final sentenceReaderPageIndex = mixedPages.isNotEmpty
            ? mixedPageIndex
            : (narrationPagingActive ? narrationPageIndex : 0);
        final sentenceReaderPageTotal = mixedPages.isNotEmpty
            ? mixedPages.length
            : narrationPages.length;
        var readerPageIndex = sentenceReaderPageIndex;
        var readerPageTotal = 0;
        for (var i = 0; i < controller.sentences.length; i++) {
          final pageCount = i == controller.currentSentenceIndex
              ? sentenceReaderPageTotal
              : _novelReaderPageCount(
                  controller.sentences[i],
                  narrationPager: _activeNarrationPager,
                );
          if (i < controller.currentSentenceIndex) {
            readerPageIndex += pageCount;
          }
          readerPageTotal += pageCount;
        }
        if (readerPageTotal <= 0) readerPageTotal = 1;
        readerPageIndex = readerPageIndex.clamp(0, readerPageTotal - 1).toInt();

        final readerSentenceIndex = controller.currentSentenceIndex;
        final readerTurnId = controller.currentStoryboardTurnId;
        final advancing = _advancingReaderPage == true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted ||
              readerSentenceIndex != controller.currentSentenceIndex ||
              readerTurnId != controller.currentStoryboardTurnId) return;
          if (advancing) _advancingReaderPage = false;
          controller.setReaderPagePosition(
            readerPageIndex,
            readerPageTotal,
            sentencePageIndex: sentenceReaderPageIndex,
            sentencePageTotal: sentenceReaderPageTotal,
            sentenceIndex: readerSentenceIndex,
            advancing: advancing,
          );
        });

        final readerTapTop = (MediaQuery.paddingOf(context).top +
                viewport.topContentReserve +
                (shortWide ? 2.0 : 4.0))
            .clamp(0.0, availableHeight)
            .toDouble();
        final readerTapSideInset =
            shortWide ? 72.0 : (compact ? 68.0 : 88.0);
        final requestedReaderTapBottom = canShowChoices
            ? choiceContentBottom
            : math.max(panelBottom, footerBottom + footerHeight + 10.0);
        final readerTapBottom = requestedReaderTapBottom
            .clamp(0.0, math.max(0.0, availableHeight - readerTapTop - 48.0))
            .toDouble();

        return GestureDetector(
          // Only actual reading/input regions claim hits; transparent header
          // and side space must pass through to the surrounding HUD.
          behavior: HitTestBehavior.deferToChild,
          onHorizontalDragStart:
              panel.active && !panel.isExploring ? _handleHorizontalDragStart : null,
          onHorizontalDragUpdate:
              panel.active && !panel.isExploring ? _handleHorizontalDragUpdate : null,
          onHorizontalDragEnd:
              panel.active && !panel.isExploring ? _handleHorizontalDragEnd : null,
          onHorizontalDragCancel:
              panel.active && !panel.isExploring ? _handleHorizontalDragCancel : null,
          child: SizedBox(
            width: double.infinity,
            height: availableHeight,
            child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              Positioned(
                left: staged ? 0 : readerTapSideInset,
                right: staged ? 0 : readerTapSideInset,
                top: readerTapTop,
                bottom: readerTapBottom,
                child: IgnorePointer(
                  ignoring: panel.isExploring || !panel.active,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: movieReading ? null : _handleStageTap,
                    child: const SizedBox.expand(),
                  ),
                ),
              ),

              if (stageActors.isNotEmpty)
                Positioned.fill(
                  child: AnimatedOpacity(
                    opacity: panel.isExploring ? 0.0 : 1.0,
                    duration: const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    child: IgnorePointer(
                      ignoring: panel.isExploring,
                      child: _NovelPresenceStage(
                        actors: stageActors,
                        stageSize: Size(constraints.maxWidth, availableHeight),
                        reservedBottom: panelBottom,
                        wideDialogueLayout: wideDialogueLayout,
                        shortWide: shortWide,
                        compact: compact,
                      ),
                    ),
                  ),
                ),

              if (!staged && mixedNarrationPageActive && !movieReading)
                Positioned(
                  left: 0,
                  right: narrationRightSafeWidth,
                  top: canShowChoices ? choiceContentTop : 0,
                  bottom: canShowChoices ? choiceContentBottom : panelBottom,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    opacity: panel.isExploring ? 0.0 : storyContextOpacity,
                    child: IgnorePointer(
                      ignoring: targetActorActive || panel.isExploring,
                      child: _withSwipeMotion(
                    Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: _novelNarrationInset(viewport, mixed: true),
                      ),
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: _novelNarrationMaxWidth(viewport),
                            maxHeight:
                                availableHeight * (shortWide ? .40 : .46),
                          ),
                          child: _NovelMixedNarrationSurface(
                            displayTextListenable: _displayTextNotifier,
                            isRevealing: _revealing,
                            fontFamily: controller.settings.fontFamily,
                            fontSize: controller.settings.fontSize,
                            storyAction: null,
                            onTap: _handleStoryTap,
                          ),
                        ),
                      ),
                    ),
                    screen.width,
                      ),
                    ),
                  ),
                ),

              if (!staged && !movieReading &&
                  !isMixedSentence &&
                  mode == _NovelLineMode.narration)
                if (canShowChoices)
                  Positioned(
                    left: 0,
                    right: narrationRightSafeWidth,
                    top: choiceContentTop,
                    bottom: choiceContentBottom,
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      opacity: panel.isExploring ? 0.0 : storyContextOpacity,
                      child: IgnorePointer(
                        ignoring: targetActorActive || panel.isExploring,
                        child: _withSwipeMotion(
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: _novelNarrationInset(viewport, mixed: false),
                        ),
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: _novelNarrationMaxWidth(viewport),
                          ),
                          child: _NovelNarrationSurface(
                            key: ValueKey<String>('narration-${controller.currentSentenceIndex}'),
                            displayTextListenable: _displayTextNotifier,
                            emptyTextFallback: emptyTextFallback,
                            isGenerating: controller.isGenerating,
                            isRevealing: _revealing,
                            fontFamily: controller.settings.fontFamily,
                            fontSize: controller.settings.fontSize,
                            hasNext: readerHasNext,
                            choices: controller.choices,
                            playerHint: controller.playerHint,
                            storyAction: null,
                            onSelected: controller.selectChoice,
                            onCustomInput: () => panel.focusNode.requestFocus(),
                            onForceContinue: panel.onForceContinue,
                            onTap: _handleStoryTap,
                            ),
                          ),
                        ),
                      ),
                      screen.width,
                        ),
                      ),
                    ),
                  )
                else
                  Positioned(
                    left: 0,
                    right: narrationRightSafeWidth,
                    top: 0,
                    bottom: footerBottom + textLift + math.max(
                      readingInset, footerHeight + (compact ? 18.0 : 24.0),
                    ),
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      opacity: panel.isExploring ? 0.0 : storyContextOpacity,
                      child: IgnorePointer(
                        ignoring: targetActorActive || panel.isExploring,
                        child: _withSwipeMotion(
                      Align(
                        alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: _novelNarrationInset(viewport, mixed: false),
                        ),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: _novelNarrationMaxWidth(viewport),
                            maxHeight:
                                availableHeight * (shortWide ? .42 : .48),
                          ),
                          child: _NovelNarrationSurface(
                            key: ValueKey<String>('narration-${controller.currentSentenceIndex}'),
                            displayTextListenable: _displayTextNotifier,
                            emptyTextFallback: emptyTextFallback,
                            isGenerating: controller.isGenerating,
                            isRevealing: _revealing,
                            fontFamily: controller.settings.fontFamily,
                            fontSize: controller.settings.fontSize,
                            hasNext: readerHasNext,
                            choices: const <NovelChoice>[],
                            playerHint: controller.playerHint,
                            storyAction: null,
                            onSelected: controller.selectChoice,
                            onCustomInput: () => panel.focusNode.requestFocus(),
                            onForceContinue: panel.onForceContinue,
                            onTap: _handleStoryTap,
                            ),
                          ),
                        ),
                      ),
                      screen.width,
                        ),
                      ),
                    ),
                  ),
              if (dialoguePageActive && !movieReading && !controller.showStoryBrewing)
                Positioned(
                  left: 0,
                  right: panel.illustratedReading ? 0 : dialogueRightSafeWidth,
                  top: canShowChoices ? choiceContentTop : null,
                  bottom: canShowChoices ? choiceContentBottom : dialogueBottom,
                  child: ValueListenableBuilder<String>(
                    valueListenable: _displayTextNotifier,
                    builder: (context, _, __) {
                      return TweenAnimationBuilder<double>(
                        key: ValueKey<String>(
                          'dialogue-phase|${controller.currentSentenceIndex}|$speaker',
                        ),
                        tween: Tween<double>(begin: 0, end: 1),
                        duration: const Duration(milliseconds: 190),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, child) {
                          final direction =
                              mode == _NovelLineMode.protagonist ? -1.0 : 1.0;
                          return Opacity(
                            opacity: value,
                            child: FractionalTranslation(
                              translation: Offset(
                                panel.illustratedReading ? 0 : direction * .025 * (1 - value),
                                0,
                              ),
                              child: child,
                            ),
                          );
                        },
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeOutCubic,
                          opacity: panel.isExploring ? 0.0 : storyContextOpacity,
                          child: IgnorePointer(
                            ignoring: targetActorActive || panel.isExploring,
                            child: _withSwipeMotion(
                          _NovelCharacterDialogueSurface(
                                key: ValueKey<String>(
                                  '${mode.name}-${controller.currentSentenceIndex}-$speaker',
                                ),
                                mode: mode,
                                storySubtitle: true,
                                speakerPortrait: panel.illustratedReading ? currentPortraitUrl : '',
                                stageSpeaker: staged ? _stageLine : null,
                                listenerName: staged ? listenerName : null,
                                advanceLabel: staged && !canShowChoices && !controller.isGenerating
                                    ? (_revealing ? '点击显示全文' : _canMoveNextReaderPage ? '点击下一句' : '点击继续')
                                    : null,
                                illustratedReading: panel.illustratedReading,
                                desktopMode: wideDialogueLayout,
                                sentence: sentence,
                                speakerName: speaker.isEmpty
                                    ? (mode == _NovelLineMode.protagonist
                                        ? controller.protagonistName
                                        : '角色')
                                    : speaker,
                                affection: affection,
                                affectionPulse: affectionPulse,
                                onAffectionPulseConsumed:
                                    controller.consumeAffectionPulse,
                                displayTextListenable: _displayTextNotifier,
                                emptyTextFallback: emptyTextFallback,
                                isGenerating: controller.isGenerating,
                                isRevealing: _revealing,
                                fontFamily: controller.settings.fontFamily,
                                fontSize: controller.settings.fontSize,
                                hasNext: readerHasNext,
                                choices: canShowChoices
                                    ? controller.choices
                                    : const <NovelChoice>[],
                                playerHint: controller.playerHint,
                                showPlayerHint: !_revealing &&
                                    !readerHasNext &&
                                    !controller.isGenerating,
                            storyAction: null,
                                maxPanelHeight: canShowChoices
                                    ? choiceAvailableContentHeight
                                    : availableHeight *
                                        (shortWide ? .52 : (compact ? .38 : .31)),
                                onSelected: controller.selectChoice,
                                onCustomInput: () =>
                                    panel.focusNode.requestFocus(),
                                onForceContinue: panel.onForceContinue,
                                onTap: _handleStoryTap,
                                onOpenPortrait: panel.illustratedReading ? null : panel.onOpenPortrait,
                          ),
                          screen.width,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              if (!movieReading &&
                  canShowChoices &&
                  !controller.isGenerating &&
                  !_revealing)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: footerBottom + footerHeight + choiceBottomGap,
                  child: _withSwipeMotion(
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: wideDialogueLayout
                              ? 920.0
                              : (shortWide
                                  ? math.min(720.0, screen.width)
                                  : screen.width),
                        ),
                        child: NovelChoiceDock(
                          choices: controller.choices,
                          onSelected: controller.selectChoice,
                        ),
                      ),
                    ),
                    screen.width,
                  ),
                ),
              if (surroundingsActionVisible && !movieReading)
                Positioned(
                  left: compact ? 8.0 : 14.0,
                  top: math.max(
                    MediaQuery.paddingOf(context).top +
                        viewport.topContentReserve +
                        (shortWide ? 8.0 : 14.0),
                    availableHeight * (shortWide ? .30 : .38),
                  ),
                  child: AnimatedOpacity(
                    opacity: panel.isExploring ? 0.0 : 1.0,
                    duration: const Duration(milliseconds: 180),
                    child: IgnorePointer(
                      ignoring: panel.isExploring,
                      child: _NovelFloatingSurroundingsAction(
                        scope: surroundingsAction!,
                        compact: compact || shortWide,
                      ),
                    ),
                  ),
                ),
              if (controller.isPrologue && !controller.prologueFinished &&
                  !panel.isExploring && !movieReading && panel.active)
                Positioned(
                  top: 10,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Material(
                      color: const Color(0x560F1218),
                      borderRadius: BorderRadius.circular(24),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(
                          tooltip: _introPaused ? '自动播放' : '暂停播放',
                          color: Colors.white,
                          iconSize: 19,
                          icon: Icon(_introPaused ? Icons.play_arrow_rounded : Icons.pause_rounded),
                          onPressed: () => setState(() => _introPaused = !_introPaused),
                        ),
                        TextButton(
                          onPressed: controller.finishPrologue,
                          child: const Text('跳过', style: TextStyle(color: Colors.white, fontSize: 13)),
                        ),
                      ]),
                    ),
                  ),
                ),
              if (!movieReading)
                Positioned(
                  key: const ValueKey<String>('novel-story-input-footer'),
                  left: 0,
                  right: 0,
                  bottom: composerBottom,
                  child: _NovelDialogFooter(
                  quickItems: panel.quickItems,
                  controller: controller,
                  choicesAvailable: canShowChoices,
                  inputEnabled: inputEnabled,
                  showComposer: composerVisible,
                  textController: panel.textController,
                  focusNode: panel.focusNode,
                  onSend: panel.onSend,
                  onOpenInventory: panel.onOpenInventory,
                  onOpenCharacters: panel.onOpenCharacters,
                  onOpenJourney: panel.onOpenJourney,
                  onContinue: panel.onContinue,
                  showBattleContinue: forcedBattlePending && !readerHasNext,
                  onForceContinue: panel.onForceContinue,
                  targetActorName: panel.targetActorName,
                  targetActorAvatarUrl: panel.targetActorAvatarUrl,
                  targetActorPlaceholder: panel.targetActorPlaceholder,
                  targetActorMode: panel.targetActorMode,
                  onClearTargetActor: panel.onClearTargetActor,
                  onInputLayoutHeightChanged: _handleInputLayoutHeightChanged,
                  isExploring: panel.isExploring,
                ),
              ),
              if (panel.isExploring && composerVisible && !movieReading)
                Positioned(
                  left: compact ? 60 : 100,
                  right: compact ? 60 : 100,
                  bottom: composerBottom + 10 + math.max(
                    footerHeight,
                    viewport.portraitPhone && !keyboardActive
                        ? viewport.joystickBottom + NovelViewportMetrics.joystickSize
                        : 0.0,
                  ),
                  child: Center(child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: _NovelSceneChatLog(controller: controller,
                      maxHeight: shortViewport ? 48 : 64),
                  )),
                ),
              if (!movieReading &&
                  _showSwipeHint &&
                  !canShowChoices &&
                  !controller.isGenerating &&
                  !_revealing &&
                  (readerHasPrevious || readerHasNext))
                Positioned(
                  left: compact ? 18 : 34,
                  right: compact ? 18 : 34,
                  bottom: footerBottom + footerHeight + (browsingStory ? 26 : 7),
                  child: AnimatedOpacity(
                    opacity: panel.isExploring ? 0.0 : 1.0,
                    duration: const Duration(milliseconds: 180),
                    child: const Center(
                      child: _LuxurySwipeHint(),
                    ),
                  ),
                ),
              if (!movieReading)
                Positioned(
                  left: compact ? 18 : 34,
                  right: compact ? 18 : 34,
                  bottom: footerBottom + navigationHeight + (compact ? 6 : 8),
                  child: AnimatedOpacity(
                    opacity: panel.isExploring ? 0.0 : 1.0,
                    duration: const Duration(milliseconds: 180),
                    child: _StoryProgressLocator(
                    currentIndex: readerPageIndex,
                    totalCount: readerPageTotal,
                    isBrowsingHistory: browsingStory,
                  ),
                ),
              ),
              // 留出任务说明（手机最多三行）的空间，再放朗读控件。
              Positioned(
                left: compact ? 14 : 28,
                top: readerTapTop + (compact ? 82 : 76),
                child: AnimatedOpacity(
                  opacity: panel.isExploring ? 0.0 : 1.0,
                  duration: const Duration(milliseconds: 180),
                  child: IgnorePointer(
                    ignoring: panel.isExploring,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _NovelTtsControls(controller: controller),
                        if (controller.sentences.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          _ReaderCircleButton(
                            tooltip: '从第一页回放',
                            icon: Icons.replay_rounded,
                            onTap: _replayTurn,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              if (movieReading && !staged)
                Positioned(
                  left: compact ? 16 : 30,
                  right: compact ? 16 : 30,
                  bottom: textLift + math.max(
                    math.max(readingInset, compact ? 20.0 : 30.0),
                    MediaQuery.paddingOf(context).bottom +
                        (compact ? 16.0 : 24.0),
                  ).toDouble(),
                  child: IgnorePointer(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: math.min(
                            constraints.maxWidth,
                            compact ? 760.0 : 1120.0,
                          ),
                        ),
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 260),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          transitionBuilder: (child, animation) =>
                              FadeTransition(
                            opacity: animation,
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: const Offset(0, .06),
                                end: Offset.zero,
                              ).animate(animation),
                              child: child,
                            ),
                          ),
                          child: _IllustratedSpeaker(
                            url: ttsDialogue && panel.illustratedReading
                                ? controller.portraitForSentence(ttsSentence) : '',
                            isHost: ttsSentence?.isProtagonist == true,
                            key: ValueKey<String>(
                              'tts-subtitle-${ttsItemIndex ?? -1}-$ttsSubtitle',
                            ),
                            child: Container(
                              decoration: ttsDialogue ? BoxDecoration(
                                color: const Color(0xFFF8F9FA),
                                borderRadius: BorderRadius.circular(24),
                                boxShadow: const [BoxShadow(color:Color(0x33000000),blurRadius:14)],
                              ) : null,
                              width: double.infinity,
                              padding: EdgeInsets.symmetric(
                                horizontal: compact ? 18 : 34,
                                vertical: compact ? 12 : 18,
                              ),
                              child: Column(mainAxisSize: MainAxisSize.min, children: [
                                if (ttsDialogue) Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Text(ttsSpeaker, key: const ValueKey('novel-tts-speaker'),
                                    style: const TextStyle(color:Color(0xFF343A40),fontWeight:FontWeight.w800)),
                                ),
                                Text(

                                ttsSubtitle.isEmpty
                                    ? (controller.tts.loading
                                        ? '正在准备朗读…'
                                        : '正在等待下一句…')
                                    : stageSubtitle(ttsSubtitle),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  // 与普通阅读旁白一致：字号和字体完全跟随设置，不使用独立 clamp。
                                  color: ttsDialogue ? const Color(0xFF20252B) : const Color(0xFFF3F4F6),
                                  fontFamily: controller.settings.fontFamily,
                                  fontSize: controller.settings.fontSize + .4,
                                  fontWeight: FontWeight.w600,
                                  height: shortWide ? 1.56 : (compact ? 1.62 : 1.68),
                                  letterSpacing: .22,
                                  shadows: ttsDialogue ? const <Shadow>[] : const <Shadow>[
                                    Shadow(
                                      color: Color(0x8A000000),
                                      blurRadius: 2,
                                      offset: Offset(0, 1),
                                    ),
                                    Shadow(
                                      color: Color(0x4D000000),
                                      blurRadius: 5,
                                      offset: Offset(0, 1),
                                    ),
                                  ],
                                ),
                              ),
                              ]),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        );
      },
    );
  }
}

class _NovelNarrationSurface extends StatelessWidget {
  const _NovelNarrationSurface({
    super.key,
    required this.displayTextListenable,
    required this.emptyTextFallback,
    required this.isGenerating,
    required this.isRevealing,
    required this.fontFamily,
    required this.fontSize,
    required this.hasNext,
    required this.choices,
    required this.playerHint,
    this.storyAction,
    required this.onSelected,
    required this.onCustomInput,
    required this.onForceContinue,
    required this.onTap,
  });

  final ValueListenable<String> displayTextListenable;
  final String emptyTextFallback;
  final bool isGenerating;
  final bool isRevealing;
  final String? fontFamily;
  final double fontSize;
  final bool hasNext;
  final List<NovelChoice> choices;
  final String playerHint;
  final Widget? storyAction;
  final ValueChanged<NovelChoice> onSelected;
  final VoidCallback onCustomInput;
  final VoidCallback onForceContinue;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final viewport = NovelViewportMetrics.of(context);
    final compact = viewport.compactContent;
    final shortWide = viewport.shortWide;

    return SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        clipBehavior: Clip.none,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: shortWide
              ? CrossAxisAlignment.stretch
              : CrossAxisAlignment.start,
          children: <Widget>[
            if (storyAction != null) ...<Widget>[
              Align(
                alignment: Alignment.centerLeft,
                child: storyAction!,
              ),
              SizedBox(height: shortWide ? 3 : (compact ? 5 : 7)),
            ],
            GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: onTap,
              child: ValueListenableBuilder<String>(
              valueListenable: displayTextListenable,
              builder: (context, value, _) => TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: isRevealing ? 1.0 : 0.0),
                duration: const Duration(milliseconds: 600),
                curve: Curves.easeOutCubic,
                builder: (context, glow, child) {
                  final style = _illustratedNarrationStyle(
                    viewport,
                    fontFamily: fontFamily,
                    fontSize: fontSize,
                    glow: glow,
                  );
                  return _NovelNarrationParagraphText(
                    value: value.isEmpty ? emptyTextFallback : stageSubtitle(value),
                    style: style,
                    textAlign: TextAlign.center,
                    paragraphSpacing: compact ? 7 : 9,
                  );
                },
              ),
              ),
            ),
            if (!hasNext &&
                !isGenerating &&
                !isRevealing &&
                playerHint.trim().isNotEmpty) ...<Widget>[
              const SizedBox(height: 14),
              _NarratorHint(text: playerHint),
            ],
          ],
        ),
      );
  }
}

class _NovelMixedNarrationSurface extends StatelessWidget {
  const _NovelMixedNarrationSurface({
    required this.displayTextListenable,
    required this.isRevealing,
    required this.fontFamily,
    required this.fontSize,
    this.storyAction,
    required this.onTap,
  });

  final ValueListenable<String> displayTextListenable;
  final bool isRevealing;
  final String? fontFamily;
  final double fontSize;
  final Widget? storyAction;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final viewport = NovelViewportMetrics.of(context);
    final shortWide = viewport.shortWide;
    final compact = viewport.compactContent;

    return SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        clipBehavior: Clip.none,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (storyAction != null) ...<Widget>[
              Align(
                alignment: Alignment.centerLeft,
                child: storyAction!,
              ),
              SizedBox(height: shortWide ? 3 : (compact ? 5 : 7)),
            ],
            GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: onTap,
              child: ValueListenableBuilder<String>(
          valueListenable: displayTextListenable,
          builder: (context, value, _) {
            final visibleNarration = _novelVisibleNarrationText(value).trim();
            if (visibleNarration.isEmpty) return const SizedBox.shrink();

            return TweenAnimationBuilder<double>(
              key: ValueKey<String>('mixed-narration-page'),
              tween: Tween<double>(begin: 0, end: 1),
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              builder: (context, entrance, child) {
                final glow = isRevealing ? 1.0 : 0.0;
                final style = _novelNarrationStyle(
                  viewport,
                  fontFamily: fontFamily,
                  fontSize: fontSize,
                  mixed: true,
                ).copyWith(
                  shadows: <Shadow>[
                    Shadow(
                      color: Color.lerp(
                        const Color(0x8A000000),
                        const Color(0xB0000000),
                        glow,
                      )!,
                      blurRadius: 2,
                      offset: const Offset(0, 1),
                    ),
                    const Shadow(
                      color: Color(0x4D000000),
                      blurRadius: 5,
                      offset: Offset(0, 1),
                    ),
                  ],
                );

                return Opacity(
                  opacity: entrance,
                  child: Transform.translate(
                    offset: Offset(0, (1 - entrance) * 5),
                    child: _NovelNarrationParagraphText(
                      value: stageSubtitle(value),
                      style: style,
                      textAlign: TextAlign.center,
                    ),
                  ),
                );
              },
            );
          },
              ),
            ),
          ],
        ),
      );
  }
}

String _novelDialogueBody(String value, String speakerName, bool isPlayer, {String originalSpeakerName = ''}) {
  final names = <String>{speakerName.trim(), originalSpeakerName.trim(), if (isPlayer) ...['你', '我', '玩家']}
      .map((name) => name.replaceAll(RegExp(r'[:：]+$'), '').trim())
      .where((name) => name.isNotEmpty).map(RegExp.escape).join('|');
  var text = value;
  if (names.isNotEmpty) {
    text = text.replaceFirst(RegExp(r'^\s*[【\[]?(?:' + names + r')[】\]]?\s*[:：]+\s*'), '');
  }
  return text.replaceFirst(RegExp(r'^\s*[:：]+\s*'), '');
}

/// A cropped speaking portrait sits beside the caption, leaving the panel visible.
class _IllustratedSpeaker extends StatelessWidget {
  const _IllustratedSpeaker({super.key, required this.url, required this.isHost, required this.child});

  final String url;
  final bool isHost;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (url.isEmpty) return child;
    final screen = MediaQuery.sizeOf(context);
    final height = math.min(132.0, math.min(screen.height * .18, screen.width * .22));
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      textDirection: isHost ? TextDirection.rtl : TextDirection.ltr,
      children: [
        IgnorePointer(
          child: SizedBox(
            key: const ValueKey('novel-speaker-bust'),
            height: height,
            width: height * 1.1,
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.white, Colors.transparent],
                stops: [.78, 1],
              ).createShader(bounds),
              child: _NovelPortraitMotion(
                key: ValueKey(url),
                speaking: true,
                alignRight: isHost,
                child: _StagePortraitArtwork(url: url),
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        Flexible(child: child),
      ],
    );
  }
}

class _NovelCharacterDialogueSurface extends StatelessWidget {
  const _NovelCharacterDialogueSurface({
    this.storySubtitle = false,
    this.speakerPortrait = '',
    this.stageSpeaker,
    this.listenerName,
    this.advanceLabel,
    super.key,
    required this.mode,
    required this.desktopMode,
    required this.sentence,
    required this.speakerName,
    required this.affection,
    required this.affectionPulse,
    required this.onAffectionPulseConsumed,
    required this.displayTextListenable,
    required this.emptyTextFallback,
    required this.isGenerating,
    required this.isRevealing,
    required this.fontFamily,
    required this.fontSize,
    required this.hasNext,
    required this.choices,
    required this.playerHint,
    required this.showPlayerHint,
    this.storyAction,
    required this.maxPanelHeight,
    required this.onSelected,
    required this.onCustomInput,
    required this.onForceContinue,
    required this.onTap,
    this.onOpenPortrait,
    this.illustratedReading = true,
  });

  final bool storySubtitle;
  final String speakerPortrait;
  final StageLine? stageSpeaker;
  final String? listenerName;
  final String? advanceLabel;

  String _displayBody(String raw, bool isHost) {
    final body = _novelDialogueBody(raw, speakerName, isHost,
        originalSpeakerName: sentence?.speakerName ?? '');
    return storySubtitle ? stageSubtitle(body) : body;
  }

  final _NovelLineMode mode;
  final bool desktopMode;
  final NovelSentence? sentence;
  final String speakerName;
  final int? affection;
  final NovelAffectionPulse? affectionPulse;
  final ValueChanged<int> onAffectionPulseConsumed;
  final ValueListenable<String> displayTextListenable;
  final String emptyTextFallback;
  final bool isGenerating;
  final bool isRevealing;
  final String? fontFamily;
  final double fontSize;
  final bool hasNext;
  final List<NovelChoice> choices;
  final String playerHint;
  final bool showPlayerHint;
  final Widget? storyAction;
  final double maxPanelHeight;
  final ValueChanged<NovelChoice> onSelected;
  final VoidCallback onCustomInput;
  final VoidCallback onForceContinue;
  final VoidCallback onTap;
  final VoidCallback? onOpenPortrait;
  final bool illustratedReading;

  bool get isHost => mode == _NovelLineMode.protagonist;


  
  
  
  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final viewport = NovelViewportMetrics.of(
      context,
      desktopMode: desktopMode,
    );
    final compact = viewport.compactContent;
    final compactChrome = viewport.compactChrome;
    final shortWide = viewport.shortWide;
    final wideDialogueLayout = viewport.useDesktopDialogue;

    final maxDialogueWidth = illustratedReading
        ? math.min(screen.width - (compact ? 28.0 : 56.0), shortWide ? 620.0 : (compact ? 560.0 : 820.0))
        : shortWide
        ? (screen.width * .44).clamp(280.0, 420.0).toDouble()
        : compact
            ? (screen.width * .60).clamp(208.0, 350.0).toDouble()
            : wideDialogueLayout
                ? (screen.width * .52).clamp(500.0, 960.0).toDouble()
                : (screen.width * .50).clamp(360.0, 680.0).toDouble();

    final outerHorizontal = illustratedReading ? (compact ? 14.0 : 28.0) : shortWide ? 26.0 : (compact ? 9.0 : (wideDialogueLayout ? 120.0 : 20.0));
    final isLandscape = screen.width > screen.height;
    final landscapeNpcLeftShift = !illustratedReading && isLandscape && !wideDialogueLayout && !isHost
        ? (screen.width * .08).clamp(72.0, 156.0).toDouble()
        : 0.0;
    final portraitFacingGap = shortWide ? 10.0 : (compact ? 7.0 : (wideDialogueLayout ? 16.0 : 12.0));

    final displayName = isHost ? '你' : speakerName.trim().replaceAll(RegExp(r'[:：]+$'), '').trim();
    final bodyPadding = compact ? 18.0 : 22.0;
    var dialogueWidth = maxDialogueWidth;
    if (illustratedReading) {
      // Follow the visible typewriter text. Width stays capped so long lines wrap.
      final fullText = _displayBody(_sanitizeNovelSpokenText(displayTextListenable.value), isHost);
      final measure = TextPainter(
        text: TextSpan(text: fullText, style: TextStyle(
          fontFamily: fontFamily, fontSize: fontSize + (shortWide ? -.2 : (compact ? 0 : .4)),
          fontWeight: FontWeight.w600, letterSpacing: .35,
        )),
        textDirection: Directionality.of(context), textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: math.max(1.0, maxDialogueWidth - bodyPadding * 2));
      final nameMeasure = TextPainter(
        text: TextSpan(text: displayName, style: const TextStyle(fontSize:14.4, fontWeight:FontWeight.w800, letterSpacing:1.1)),
        textDirection:Directionality.of(context), textScaler:MediaQuery.textScalerOf(context),
      )..layout(maxWidth:maxDialogueWidth);
      final labelWidth = nameMeasure.width + 8 + (affection == null ? 0 : 64);
      dialogueWidth = math.min(maxDialogueWidth, math.max(math.max(72.0, labelWidth), measure.width + bodyPadding * 2));
      measure.dispose(); nameMeasure.dispose();
    }

    final stage = stageSpeaker;
    if (stage != null) {
      return Align(
        alignment: Alignment.bottomCenter, heightFactor: 1,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque, onTap: onTap,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 14),
            padding: const EdgeInsets.all(12),
            constraints: BoxConstraints(maxWidth: 720, maxHeight: maxPanelHeight),
            decoration: BoxDecoration(
              color: const Color(0xFDFDFBF5), borderRadius: BorderRadius.circular(18),
              boxShadow: const [BoxShadow(color: Color(0x36000000), blurRadius: 14, offset: Offset(0, 4))],
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _TargetActorMiniAvatar(name: displayName, avatarUrl: stage.avatar,
                  portraitUrl: stage.portrait, size: 48),
              const SizedBox(width: 12),
              Expanded(child: Column(mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(listenerName?.isNotEmpty == true && listenerName != displayName
                      ? '$displayName  →  $listenerName' : displayName,
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Color(0xff755125), fontSize: 15, fontWeight: FontWeight.bold))),
                  if (advanceLabel != null) Text(advanceLabel!, style: const TextStyle(color: Color(0xff70695e), fontSize: 12)),
                ]),
                const SizedBox(height: 5),
                Flexible(child: SingleChildScrollView(reverse: true,
                  child: ValueListenableBuilder<String>(valueListenable: displayTextListenable,
                    builder: (_, text, __) => Text(stageSubtitle(text),
                      style: TextStyle(fontFamily: fontFamily, fontSize: fontSize, height: 1.45,
                        color: const Color(0xff242723)))))),
              ])),
            ]),
          ),
        ),
      );
    }

    // Text gets its target width immediately. Animate only the painted shell,
    // never the layout constraints that decide where existing glyphs wrap.
    final dialogueContent = SizedBox(
      width: dialogueWidth,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxPanelHeight.clamp(0.0, 520.0).toDouble()),
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          clipBehavior: Clip.none,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: illustratedReading
                ? CrossAxisAlignment.stretch
                : wideDialogueLayout
                ? CrossAxisAlignment.start
                : (isHost ? CrossAxisAlignment.end : CrossAxisAlignment.start),
            children: <Widget>[
              Row(
                mainAxisSize: illustratedReading ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: isHost ? MainAxisAlignment.end : MainAxisAlignment.start,
                children: [
                  if (isHost && onOpenPortrait != null) _PortraitSwitchButton(onTap: onOpenPortrait!),
                  if (isHost && onOpenPortrait != null) const SizedBox(width: 8),
                  Padding(
                    key: const ValueKey('novel-dialogue-speaker'),
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    child: _SpeakerIdentity(
                      name: displayName,
                      affection: affection,
                      isHost: isHost,
                      affectionPulse: affectionPulse,
                      onAffectionPulseConsumed: onAffectionPulseConsumed,
                    ),
                  ),
                  if (!isHost && onOpenPortrait != null) const SizedBox(width: 8),
                  if (!isHost && onOpenPortrait != null) _PortraitSwitchButton(onTap: onOpenPortrait!),
                ],
              ),
              
              const SizedBox(height: 6),

              GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: onTap,
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: dialogueWidth),
                  duration: illustratedReading ? const Duration(milliseconds: 100) : Duration.zero,
                  curve: Curves.easeOutCubic,
                  builder: (context, paintedWidth, child) {
                    final style = _novelDialogueStyle(
                      viewport,
                      fontFamily: fontFamily,
                      fontSize: fontSize,
                    );
                    return Container(
                      margin: EdgeInsets.only(
                        bottom: illustratedReading ? 6.0 : 16.0,
                        top: 6.0,
                        right: !illustratedReading && isHost ? 12.0 : 0.0,
                        left: !illustratedReading && !isHost ? 12.0 : 0.0,
                      ),
                      // 找回你的白色气泡画笔
                      child: CustomPaint(
                        painter: _SpeechBubblePainter(isHost: isHost, showTail: !illustratedReading, cornerRadius: illustratedReading ? 28 : 18, paintedWidth: illustratedReading ? paintedWidth : null),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: compact ? 18 : 22, 
                            vertical: compact ? 14 : 16
                          ),
                          child: ValueListenableBuilder<String>(
                            valueListenable: displayTextListenable,
                            builder: (context, value, _) {
                              final raw = value.isEmpty && !(sentence?.readerText.isNotEmpty == true) ? emptyTextFallback : value;
                              final display = _displayBody(raw, isHost);
                              return Text.rich(
                                TextSpan(children: _buildNovelDialogueDisplaySpans(display, style)),
                                textAlign: illustratedReading ? TextAlign.center : TextAlign.left,
                              );
                            },
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (showPlayerHint && playerHint.trim().isNotEmpty) ...<Widget>[
                const SizedBox(height: 2),
                _NarratorHint(text: playerHint),
              ],
            ],
          ),
        ),
      ),
    );

    final sceneHudLeftInset = compactChrome ? 6.0 : 14.0;
    final horizontalReadingAlignment = illustratedReading
        ? Alignment.bottomCenter
        : (isHost ? Alignment.centerLeft : Alignment.centerRight);

    return Align(
        key: illustratedReading ? const ValueKey('novel-illustrated-dialogue') : null,
        alignment: illustratedReading || choices.isNotEmpty ? Alignment.bottomCenter : const Alignment(0, -0.15),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (storyAction != null) ...<Widget>[
              Padding(
                padding: EdgeInsets.only(left: sceneHudLeftInset),
                child: Align(alignment: Alignment.centerLeft, child: storyAction!),
              ),
              SizedBox(height: shortWide ? 3 : (compact ? 5 : 7)),
            ],
            Padding(
              padding: EdgeInsets.only(
                left: outerHorizontal,
                right: outerHorizontal + landscapeNpcLeftShift,
              ),
              child: Align(
                alignment: horizontalReadingAlignment,
                child: Padding(
                  padding: EdgeInsets.only(
                    right: illustratedReading || wideDialogueLayout ? 0 : (isHost ? portraitFacingGap : 0),
                    left: illustratedReading ? 0 : wideDialogueLayout ? portraitFacingGap : (isHost ? 0 : portraitFacingGap),
                  ),
                  child: _IllustratedSpeaker(
                    url: speakerPortrait,
                    isHost: isHost,
                    child: dialogueContent,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
  }
}

class _SpeakerIdentity extends StatefulWidget {
  const _SpeakerIdentity({
    required this.name,
    required this.affection,
    required this.isHost,
    required this.affectionPulse,
    required this.onAffectionPulseConsumed,
  });

  final String name;
  final int? affection;
  final bool isHost;
  final NovelAffectionPulse? affectionPulse;
  final ValueChanged<int> onAffectionPulseConsumed;

  @override
  State<_SpeakerIdentity> createState() =>
      _SpeakerIdentityState();
}

class _SpeakerIdentityState extends State<_SpeakerIdentity> {
  static const Color _affectionPink = Color(0xFFFF7DA5);
  static const Color _affectionPinkGlow = Color(0xFFFFB0C8);
  static const Color _affectionLoss = Color(0xFFCB667B);

  Timer? _affectionPulseTimer;
  int _pulseSerial = 0;
  int _pulseDirection = 0;
  int _pulseDelta = 0;

  @override
  void initState() {
    super.initState();
    _activateInitialPulse(widget.affectionPulse);
  }

  void _activateInitialPulse(NovelAffectionPulse? pulse) {
    if (pulse == null || pulse.delta == 0) return;
    _pulseSerial = pulse.id;
    _pulseDirection = pulse.delta > 0 ? 1 : -1;
    _pulseDelta = pulse.delta;
    _schedulePulseReset();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onAffectionPulseConsumed(pulse.id);
    });
  }

  void _activatePulse(NovelAffectionPulse pulse) {
    _affectionPulseTimer?.cancel();
    setState(() {
      _pulseSerial = pulse.id;
      _pulseDirection = pulse.delta > 0 ? 1 : -1;
      _pulseDelta = pulse.delta;
    });
    _schedulePulseReset();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onAffectionPulseConsumed(pulse.id);
    });
  }

  void _schedulePulseReset() {
    _affectionPulseTimer?.cancel();
    _affectionPulseTimer = Timer(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      setState(() => _pulseDirection = 0);
    });
  }

  @override
  void didUpdateWidget(covariant _SpeakerIdentity oldWidget) {
    super.didUpdateWidget(oldWidget);

    final nextPulse = widget.affectionPulse;
    final oldPulseId = oldWidget.affectionPulse?.id ?? 0;
    if (nextPulse != null &&
        nextPulse.delta != 0 &&
        nextPulse.id != oldPulseId) {
      _activatePulse(nextPulse);
    }
  }

  @override
  void dispose() {
    _affectionPulseTimer?.cancel();
    super.dispose();
  }

  Widget _feedbackTransform({
    required String keyPrefix,
    required Widget child,
  }) {
    if (_pulseDirection == 0) return child;

    return TweenAnimationBuilder<double>(
      key: ValueKey<String>('$keyPrefix-$_pulseSerial'),
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 720),
      curve: Curves.linear,
      child: child,
      builder: (context, value, child) {
        if (_pulseDirection > 0) {
          final double scale;
          if (value < .22) {
            scale = lerpDouble(1.0, 1.25, value / .22)!;
          } else if (value < .46) {
            scale = lerpDouble(1.25, .97, (value - .22) / .24)!;
          } else {
            scale = lerpDouble(.97, 1.0, (value - .46) / .54)!;
          }
          final lift = -2.5 * math.sin(value * math.pi);
          return Transform.translate(
            offset: Offset(0, lift),
            child: Transform.scale(scale: scale, child: child),
          );
        }

        final envelope = 1.0 - value;
        final shakeX = math.sin(value * math.pi * 6) * 3.0 * envelope;
        final scale = 1.0 + math.sin(value * math.pi) * .065;
        return Transform.translate(
          offset: Offset(shakeX, 0),
          child: Transform.scale(scale: scale, child: child),
        );
      },
    );
  }

  Widget _buildAffectionHeart(int affection) {
    final activeColor = _pulseDirection < 0 ? _affectionLoss : _affectionPink;

    final heart = Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: <Widget>[
        if (_pulseDirection > 0)
          TweenAnimationBuilder<double>(
            key: ValueKey<String>('heart-glow-$_pulseSerial'),
            tween: Tween<double>(begin: 0, end: 1),
            duration: const Duration(milliseconds: 650),
            builder: (context, value, child) {
              final opacity = math.sin(value * math.pi).clamp(0.0, 1.0).toDouble();
              return Opacity(
                opacity: opacity * .30,
                child: Transform.scale(
                  scale: 1.0 + value * .70,
                  child: const Icon(
                    Icons.favorite_rounded,
                    size: 14.5,
                    color: _affectionPinkGlow,
                  ),
                ),
              );
            },
          ),
        Icon(
          Icons.favorite_rounded,
          size: _pulseDirection == 0 ? 12.8 : 13.8,
          color: activeColor,
        ),
      ],
    );

    return _feedbackTransform(
      keyPrefix: 'heart',
      child: heart,
    );
  }

  Widget _buildDeltaFeedback() {
    if (_pulseDirection == 0 || _pulseDelta == 0) {
      return const SizedBox.shrink();
    }

    final positive = _pulseDirection > 0;
    return Positioned(
      top: positive ? -19 : 14,
      child: TweenAnimationBuilder<double>(
        key: ValueKey<int>(_pulseSerial),
        tween: Tween<double>(begin: 0, end: 1),
        duration: const Duration(milliseconds: 880),
        curve: Curves.linear,
        builder: (context, value, child) {
          final opacity = value < .12
              ? value / .12
              : value > .66
                  ? (1.0 - value) / .34
                  : 1.0;

          if (positive) {
            final travel = Curves.easeOutCubic.transform(value);
            final offsetY = -18.0 * travel;

            final double scale;
            if (value < .18) {
              scale = lerpDouble(.72, 1.28, value / .18)!;
            } else if (value < .38) {
              scale = lerpDouble(1.28, 1.0, (value - .18) / .20)!;
            } else {
              scale = 1.0;
            }

            final particleOpacity = ((1.0 - value) * .72).clamp(0.0, .72).toDouble();
            return Opacity(
              opacity: opacity.clamp(0.0, 1.0).toDouble(),
              child: Transform.translate(
                offset: Offset(0, offsetY),
                child: Transform.scale(
                  scale: scale,
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: <Widget>[
                      Text(
                        '+$_pulseDelta',
                        style: const TextStyle(
                          color: _affectionPink,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w900,
                          shadows: <Shadow>[
                            Shadow(
                              color: Color(0x99FF7DA5),
                              blurRadius: 9,
                            ),
                            Shadow(
                              color: Color(0xD9000000),
                              blurRadius: 4,
                            ),
                          ],
                        ),
                      ),
                      Transform.translate(
                        offset: Offset(-10 - 7 * value, -5 - 8 * value),
                        child: Opacity(
                          opacity: particleOpacity,
                          child: const Icon(
                            Icons.favorite_rounded,
                            size: 4.8,
                            color: _affectionPinkGlow,
                          ),
                        ),
                      ),
                      Transform.translate(
                        offset: Offset(11 + 8 * value, -2 - 11 * value),
                        child: Opacity(
                          opacity: particleOpacity * .85,
                          child: const Icon(
                            Icons.circle,
                            size: 3.4,
                            color: _affectionPinkGlow,
                          ),
                        ),
                      ),
                      Transform.translate(
                        offset: Offset(4 + 4 * value, -10 - 7 * value),
                        child: Opacity(
                          opacity: particleOpacity * .65,
                          child: const Icon(
                            Icons.circle,
                            size: 2.6,
                            color: _affectionPinkGlow,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          final dropY = 8.0 * Curves.easeOut.transform(value);
          final shakeX = math.sin(value * math.pi * 6) * 2.7 * (1.0 - value);
          final double scale;
          if (value < .20) {
            scale = lerpDouble(.86, 1.12, value / .20)!;
          } else if (value < .42) {
            scale = lerpDouble(1.12, .95, (value - .20) / .22)!;
          } else {
            scale = lerpDouble(.95, 1.0, (value - .42) / .58)!;
          }

          return Opacity(
            opacity: opacity.clamp(0.0, 1.0).toDouble(),
            child: Transform.translate(
              offset: Offset(shakeX, dropY),
              child: Transform.scale(
                scale: scale,
                child: Text(
                  '$_pulseDelta',
                  style: const TextStyle(
                    color: _affectionLoss,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                    shadows: <Shadow>[
                      Shadow(color: Color(0xD9000000), blurRadius: 5),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final affection = widget.affection;

    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        Text(
          widget.name,
          style: const TextStyle(
            color: Color(0xFFF9FAFC),
            fontFamily: 'YoranUI', fontFamilyFallback: const ['YoranSC'],
            fontSize: 14.4,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.10,
            shadows: <Shadow>[
              Shadow(
                color: Color(0x66000000),
                blurRadius: 3,
                offset: Offset(0, 1),
              ),
              Shadow(
                color: Color(0xF0000000),
                blurRadius: 9,
                offset: Offset(0, 2),
              ),
              Shadow(
                color: Color(0x33FFFFFF),
                blurRadius: 7,
              ),
            ],
          ),
        ),
        if (affection != null) ...<Widget>[
          const SizedBox(width: 8),
          _buildAffectionHeart(affection),
          const SizedBox(width: 3),
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: <Widget>[
              _feedbackTransform(
                keyPrefix: 'affection-number',
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) {
                    final direction = _pulseDirection >= 0 ? 1.0 : -1.0;
                    return FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: Offset(0, .20 * direction),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    );
                  },
                  child: Text(
                    '$affection',
                    key: ValueKey<int>(affection),
                    style: TextStyle(
                      color: _pulseDirection < 0
                          ? _affectionLoss
                          : _affectionPink,
                      fontSize: 10.7,
                      fontWeight: FontWeight.w800,
                      shadows: <Shadow>[
                        if (_pulseDirection > 0)
                          const Shadow(
                            color: Color(0x66FF7DA5),
                            blurRadius: 8,
                          ),
                        const Shadow(
                          color: Color(0xD9000000),
                          blurRadius: 5,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              _buildDeltaFeedback(),
            ],
          ),
        ],
      ],
    );
  }
}

class _PortraitSwitchButton extends StatelessWidget {
  const _PortraitSwitchButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '形象',
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          splashColor: Colors.white.withOpacity(.08),
          highlightColor: Colors.white.withOpacity(.04),
          child: Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black.withOpacity(.22),
              border: Border.all(
                color: Colors.white.withOpacity(.18),
                width: .8,
              ),
            ),
            child: Icon(
              Icons.cached_rounded,
              size: 18,
              color: Colors.white.withOpacity(.92),
              shadows: const <Shadow>[
                Shadow(
                  color: Color(0x99000000),
                  blurRadius: 5,
                  offset: Offset(0, 1),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StoryAdvanceCue extends StatefulWidget {
  const _StoryAdvanceCue();

  @override
  State<_StoryAdvanceCue> createState() => _StoryAdvanceCueState();
}

class _StoryAdvanceCueState extends State<_StoryAdvanceCue> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1350),
    )..repeat(reverse: true);
    _opacity = Tween<double>(begin: .46, end: .96).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
    _slide = Tween<Offset>(begin: const Offset(0, -.06), end: const Offset(0, .11)).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOutCubic));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: const _GameContinueGlyph(size: 34),
      ),
    );
  }
}

class _GameContinueGlyph extends StatelessWidget {
  const _GameContinueGlyph({this.size = 36});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Transform.rotate(
            angle: .7853981633974483,
            child: Container(
              width: size * .52,
              height: size * .52,
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(.08),
                border: Border.all(
                  color: const Color(0xFFF3EBDD).withOpacity(.42),
                  width: .75,
                ),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: Colors.black.withOpacity(.18),
                    blurRadius: 9,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
            ),
          ),
          Icon(
            Icons.keyboard_arrow_down_rounded,
            size: size * .50,
            color: const Color(0xFFF6F1E7).withOpacity(.88),
            shadows: const <Shadow>[
              Shadow(color: Color(0x8A000000), blurRadius: 6),
            ],
          ),
        ],
      ),
    );
  }
}

class _NarratorHint extends StatefulWidget {
  const _NarratorHint({required this.text});
  final String text;

  @override
  State<_NarratorHint> createState() => _NarratorHintState();
}

class _NarratorHintState extends State<_NarratorHint> {
  bool revealed = false;

  @override
  Widget build(BuildContext context) {
    final hintText = widget.text.trim();

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => setState(() => revealed = !revealed),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topLeft,
        child: Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              revealed
                  ? '旁白提示：$hintText'
                  : '查看旁白提示',
              maxLines: revealed ? 4 : 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.left,
              style: TextStyle(
                color: Colors.white.withOpacity(revealed ? .86 : .78),
                fontSize: 11.2,
                height: 1.48,
                fontWeight: FontWeight.w600,
                letterSpacing: .12,
                shadows: const <Shadow>[
                  Shadow(
                    color: Color(0x8A000000),
                    blurRadius: 4,
                    offset: Offset(0, 1),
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

class _SpeechBubblePainter extends CustomPainter {
  _SpeechBubblePainter({
    required this.isHost,
    this.showTail = true,
    this.bottomTip,
    this.paintedWidth,
    this.cornerRadius = 18.0,
  });

  final bool isHost;
  final bool showTail;
  final double? bottomTip;
  final double? paintedWidth;
  static const bubbleColor = Color(0xFFF8F9FA);
  static const tailBaseWidth = 14.0;
  static const tailLength = 10.0;
  final double cornerRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = bubbleColor
      ..style = PaintingStyle.fill;

    final path = Path();
    final width = (paintedWidth ?? size.width).clamp(0.0, double.infinity).toDouble();
    final rect = Rect.fromLTWH((size.width - width) / 2, 0, width, size.height);

    // 主体圆角矩形
    path.addRRect(RRect.fromRectAndRadius(rect, Radius.circular(cornerRadius)));

    if (bottomTip case final x?) {
      final y = rect.bottom;
      path
        ..moveTo(x + 12, y)
        ..cubicTo(x + 5, y, x + 3, y + tailLength, x, y + tailLength)
        ..cubicTo(x - 3, y + tailLength, x - 5, y, x - 12, y)
        ..close();
    } else if (showTail) {
    // --- 自适应小尾巴位置逻辑 ---
    final tailPath = Path();
    
    // 理想的默认起始位置
    double preferredTailStartY = 24.0; 
    
    // 尾巴最上方不能画到顶部圆角里
    double minTailStartY = cornerRadius;
    // 尾巴最下方不能画到底部圆角里
    double maxTailStartY = size.height - cornerRadius - tailBaseWidth;
    
    double tailStartY;
    if (maxTailStartY < minTailStartY) {
      // 极端情况：如果气泡特别矮（比如一行字且 padding 很小），连直边都不够画尾巴，就让它强制垂直居中
      tailStartY = (size.height - tailBaseWidth) / 2;
    } else {
      // 正常情况：限制在安全范围内
      tailStartY = preferredTailStartY.clamp(minTailStartY, maxTailStartY);
    }
    // ----------------------------

    if (isHost) {
      // 主角（气泡在左，立绘在右），尾巴在右侧边缘，向右指
      tailPath.moveTo(size.width, tailStartY);
      tailPath.lineTo(size.width + tailLength, tailStartY + tailBaseWidth / 2);
      tailPath.lineTo(size.width, tailStartY + tailBaseWidth);
    } else {
      // NPC（气泡在右，立绘在左），尾巴在左侧边缘，向左指
      tailPath.moveTo(0, tailStartY);
      tailPath.lineTo(-tailLength, tailStartY + tailBaseWidth / 2);
      tailPath.lineTo(0, tailStartY + tailBaseWidth);
    }
    tailPath.close();
    path.addPath(tailPath, Offset.zero);

    }

    // 绘制柔和的弥散阴影
    canvas.drawShadow(path, Colors.black.withOpacity(0.12), 12.0, false);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _SpeechBubblePainter oldDelegate) {
    return oldDelegate.isHost != isHost ||
        oldDelegate.bottomTip != bottomTip ||
        oldDelegate.showTail != showTail ||
        oldDelegate.cornerRadius != cornerRadius ||
        oldDelegate.paintedWidth != paintedWidth;
  }
}

/// 阅读模式开关：第一次点击从当前页开始自动朗读；再次点击关闭阅读并停止后续播放。
/// 不提供暂停/继续按钮，避免把阅读模式误做成普通播放器。
class _NovelTtsControls extends StatelessWidget {
  const _NovelTtsControls({required this.controller});

  final NovelGameController controller;

  @override
  Widget build(BuildContext context) {
    final tts = controller.tts;
    return AnimatedBuilder(
      animation: tts,
      builder: (context, _) {
        final enabled = tts.enabled;
        return _ReaderCircleButton(
          tooltip: enabled ? '关闭阅读' : '开启阅读',
          icon: enabled ? Icons.close_rounded : Icons.headphones_rounded,
          // 保留关闭图标，即使正在等待语音生成，也可以再次点击立即退出阅读模式。
          onTap: controller.toggleTts,
        );
      },
    );
  }
}

class _ReaderCircleButton extends StatelessWidget {
  const _ReaderCircleButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.black.withOpacity(.16),
            border: Border.all(color: Colors.white.withOpacity(.12)),
          ),
          child: Center(
            child: Icon(icon, size: 19, color: Colors.white.withOpacity(.94),
                shadows: const [Shadow(color: Color(0x55000000), blurRadius: 3)]),
          ),
        ),
      ),
    );
  }
}
