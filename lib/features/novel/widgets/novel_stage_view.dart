part of '../novel_widgets.dart';

typedef StageLine = ({
  String actor,
  String listener,
  String name,
  String avatar,
  String portrait,
  String full,
  String visible,
  double fontSize,
  String? font,
  double bottom,
});

/// Map bounds are in viewport pixels before the dialogue camera transform.
class StageScreen {
  bool readerShowsDialogue = false;
  final line = ValueNotifier<StageLine?>(null);
  final bounds = ValueNotifier<Map<String, Rect>>(const {});
  bool _disposed = false;
  void project(Map<String, Rect> actors) {
    if (_disposed || mapEquals(bounds.value, actors)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed) bounds.value = actors;
    });
  }

  void dispose() {
    _disposed = true;
    line.dispose();
    bounds.dispose();
  }
}

Rect stageShot(
  Size size,
  Rect? speaker,
  Rect? listener, {
  required bool brief,
}) {
  final wide = Offset.zero & size;
  if (speaker == null || !wide.contains(speaker.center)) return wide;
  final pair =
      brief &&
      listener != null &&
      wide.contains(listener.center) &&
      (listener.center.dx - speaker.center.dx).abs() < size.width * .48;
  final focus = pair ? speaker.expandToInclude(listener) : speaker;
  final zoom = math
      .min(
        pair ? 1.22 : 1.34,
        math.min(
          size.height * .45 / math.max(1.0, focus.height),
          size.width * .77 / math.max(1.0, focus.width),
        ),
      )
      .clamp(1.0, 1.34)
      .toDouble();
  double shift(double delta, double extent) =>
      delta.clamp(extent * (1 - zoom), 0.0).toDouble();
  return Rect.fromLTWH(
    shift(size.width * .5 - focus.center.dx * zoom, size.width),
    shift(size.height * .39 - focus.top * zoom, size.height),
    size.width * zoom,
    size.height * zoom,
  );
}

class NovelStageView extends StatelessWidget {
  const NovelStageView({super.key, required this.screen, required this.child});
  final StageScreen? screen;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final feed = screen;
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        return AnimatedBuilder(
          animation: Listenable.merge([feed?.line, feed?.bounds]),
          child: child,
          builder: (context, map) {
            final line = feed?.line.value;
            final actor = feed?.bounds.value[line?.actor];
            final listener = feed?.bounds.value[line?.listener];
            final target = stageShot(
              size,
              actor,
              listener,
              brief: (line?.full.runes.length ?? 0) <= 18,
            );
            final reduced = MediaQuery.disableAnimationsOf(context);
            return ClipRect(
              child: TweenAnimationBuilder<Rect?>(
                tween: RectTween(begin: Offset.zero & size, end: target),
                duration: reduced
                    ? Duration.zero
                    : const Duration(milliseconds: 540),
                curve: Curves.easeInOutCubic,
                child: map,
                builder: (context, frame, scene) {
                  final zoom = frame!.width / size.width;
                  final head = actor == null
                      ? null
                      : frame.topLeft + actor.topCenter * zoom;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      Transform.translate(
                        offset: frame.topLeft,
                        child: Transform.scale(
                          scale: zoom,
                          alignment: Alignment.topLeft,
                          child: scene,
                        ),
                      ),
                      if (line != null && !(feed!.readerShowsDialogue && line.name.isNotEmpty) &&
                          (line.visible.isNotEmpty || line.name.isNotEmpty))
                        IgnorePointer(
                          child: StageCaption(line: line, head: head),
                        ),
                    ],
                  );
                },
              ),
            );
          },
        );
      },
    );
  }
}

class StageCaption extends StatelessWidget {
  const StageCaption({super.key, required this.line, required this.head});
  final StageLine line;
  final Offset? head;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final size = box.biggest;
      final point = head;
      final safe = MediaQuery.paddingOf(context);
      final viewport = NovelViewportMetrics.of(
        context,
        desktopMode: size.width >= 1024,
      );
      if (line.name.isEmpty && line.actor.isEmpty) {
        return Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              28,
              0,
              28,
              math.min(
                size.height * .4,
                math.max(safe.bottom + 44, line.bottom),
              ),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: _novelNarrationMaxWidth(viewport),
                maxHeight: size.height * .42,
              ),
              child: SingleChildScrollView(
                reverse: true,
                child: _NovelNarrationParagraphText(
                  value: line.visible,
                  style: _illustratedNarrationStyle(
                    viewport,
                    fontFamily: line.font,
                    fontSize: line.fontSize,
                  ),
                  textAlign: TextAlign.center,
                  paragraphSpacing: viewport.compactContent ? 7 : 9,
                ),
              ),
            ),
          ),
        );
      }

      final style = _novelDialogueStyle(
        viewport,
        fontFamily: line.font,
        fontSize: line.fontSize,
      );
      final inset = viewport.compactContent ? 18.0 : 22.0;
      final gutter = math.max(16.0, math.max(safe.left, safe.right) + 8);
      final maxWidth = math.max(88.0, math.min(420.0, size.width - 2 * gutter));
      // Reserve the final lines before typing so the pointer stays on the speaker.
      final measure = TextPainter(
        text: TextSpan(
          children: _buildNovelDialogueDisplaySpans(line.full, style),
        ),
        textScaler: MediaQuery.textScalerOf(context),
        textDirection: Directionality.of(context),
      )..layout(maxWidth: maxWidth - 2 * inset);
      final width = math.min(
        maxWidth,
        math.max(106.0, measure.width.ceilToDouble() + 2 * inset + 2),
      );
      final bodyHeight = math.min(
        size.height * .27,
        measure.height.ceilToDouble() + 1,
      );
      measure.dispose();
      final height = bodyHeight + 24;
      final minTop = safe.top + 96;
      final onScreen = point != null && (Offset.zero & size).contains(point);
      final x = onScreen ? point.dx : size.width / 2;
      final left = (x - width / 2)
          .clamp(gutter, math.max(gutter, size.width - width - gutter))
          .toDouble();
      final top = onScreen
          ? math.max(minTop, point.dy - height - 18)
          : minTop + 8;
      final tip = onScreen && point.dy >= top + height + 12
          ? (x - left).clamp(38.0, width - 38).toDouble()
          : null;
      return Stack(
        children: [
          Positioned(
            left: left,
            top: top,
            width: width,
            child: TweenAnimationBuilder<double>(
              key: ValueKey((line.actor, line.full)),
              tween: Tween(begin: 0.0, end: 1.0),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              builder: (context, t, child) => Opacity(
                opacity: t,
                child: Transform.translate(
                  offset: Offset(0, 5 * (1 - t)),
                  child: child,
                ),
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  CustomPaint(
                    key: const ValueKey('stage-white-bubble'),
                    painter: _SpeechBubblePainter(
                      isHost: line.actor == 'player',
                      showTail: false,
                      bottomTip: tip,
                      cornerRadius: 28,
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: inset,
                        vertical: 12,
                      ),
                      child: SizedBox(
                        width: double.infinity,
                        height: bodyHeight,
                        child: SingleChildScrollView(
                          reverse: true,
                          child: Text.rich(
                            TextSpan(
                              children: _buildNovelDialogueDisplaySpans(
                                line.visible,
                                style,
                              ),
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (line.name.isNotEmpty)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: height + 6,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: _StageSpeakerBadge(line: line),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _StageSpeakerBadge extends StatelessWidget {
  const _StageSpeakerBadge({required this.line});
  final StageLine line;

  @override
  Widget build(BuildContext context) {
    final hasFace = line.avatar.isNotEmpty || line.portrait.isNotEmpty;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xD1262B30),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white30),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(hasFace ? 3 : 12, 3, 12, 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasFace) ...[
              _TargetActorMiniAvatar(
                name: line.name,
                avatarUrl: line.avatar,
                portraitUrl: line.portrait,
                size: 30,
              ),
              const SizedBox(width: 7),
            ],
            _SpeakerIdentity(
              name: line.name,
              affection: null,
              isHost: line.actor == 'player',
              affectionPulse: null,
              onAffectionPulseConsumed: (_) {},
            ),
          ],
        ),
      ),
    );
  }
}
