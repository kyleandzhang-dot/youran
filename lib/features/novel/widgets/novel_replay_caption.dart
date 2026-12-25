part of '../novel_widgets.dart';

class NovelReplayCaption extends StatelessWidget {
  const NovelReplayCaption({
    super.key,
    required this.line,
    required this.portrait,
    this.illustrated = false,
    required this.onTap,
    this.fontFamily,
    this.fontSize = 13,
  });
  final NovelSentence line;
  final String portrait;
  final bool illustrated;
  final VoidCallback onTap;
  final String? fontFamily;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final viewport = NovelViewportMetrics.of(
      context,
      desktopMode: size.width >= 1024,
    );
    final text = stageSubtitle(line.readerText);
    if (line.isNarration) {
      return SafeArea(
        child: Align(
          alignment: const Alignment(0, .72),
          child: Container(
            constraints: BoxConstraints(
              maxWidth: 680,
              maxHeight: size.height * .38,
            ),
            margin: const EdgeInsets.symmetric(horizontal: 24),
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
            child: SingleChildScrollView(
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: _illustratedNarrationStyle(
                  viewport,
                  fontFamily: fontFamily,
                  fontSize: fontSize,
                ),
              ),
            ),
          ),
        ),
      );
    }
    final bottom = MediaQuery.paddingOf(context).bottom + 24;
    final host = line.isProtagonist;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (!illustrated && portrait.isNotEmpty)
          _NovelPresenceStage(
            actors: [
              _NovelStageActorVisual(
                id: line.characterId,
                name: line.speakerName,
                portraitUrl: portrait,
                active: true,
                selected: false,
                protagonist: host,
              ),
            ],
            stageSize: size,
            reservedBottom: bottom,
            wideDialogueLayout: viewport.useDesktopDialogue,
            shortWide: viewport.shortWide,
            compact: viewport.compactContent,
          ),
        Positioned(
          left: 0,
          right: 0,
          bottom: bottom,
          child: _NovelCharacterDialogueSurface(
            illustratedReading: illustrated || portrait.isEmpty,
            speakerPortrait: illustrated ? portrait : '',
            storySubtitle: true,
            mode: host ? _NovelLineMode.protagonist : _NovelLineMode.npc,
            desktopMode: viewport.useDesktopDialogue,
            sentence: line,
            speakerName: line.speakerName,
            affection: null,
            affectionPulse: null,
            onAffectionPulseConsumed: (_) {},
            displayTextListenable: AlwaysStoppedAnimation(line.readerText),
            emptyTextFallback: text,
            isGenerating: false,
            isRevealing: false,
            fontFamily: fontFamily,
            fontSize: fontSize,
            hasNext: true,
            choices: const [],
            playerHint: '',
            showPlayerHint: false,
            maxPanelHeight: size.height * .40,
            onSelected: (_) {},
            onCustomInput: () {},
            onForceContinue: () {},
            onTap: onTap,
          ),
        ),
      ],
    );
  }
}
