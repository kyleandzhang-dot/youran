part of '../novel_sheets.dart';

// ============================================================================
// 角色 / 人物档案页（赛博绿极简暗黑主题）
// ============================================================================

const Color _charInkSoft = Color(0xFF242A33); // 辅助暗灰
const Color _charAccent = NovelPalette.accent;
const Color _charText = Color(0xFFFFFFFF); // 纯白
const Color _charTextSoft = Color(0xFFE0E0E0); // 柔和白
const Color _charMuted = Color(0x80FFFFFF); // 半透白
const Color _charLine = Color(0x15FFFFFF); // 极简线

Future<void> showNovelCharactersSheet(
  BuildContext context,
  NovelGameController controller,
) async {
  await _runNovelPageOnce('characters', () async {
    await _showNovelArchivePage<void>(
      context,
      child: _CharactersPanel(controller: controller),
    );
  });
}

class NovelCharactersTab extends StatelessWidget {
  const NovelCharactersTab({
    super.key,
    required this.controller,
    this.focusCharacterKey = '',
    this.focusRequestId = 0,
    this.onBackToStory,
  });

  final NovelGameController controller;
  final String focusCharacterKey;
  final int focusRequestId;

  final VoidCallback? onBackToStory;

  @override
  Widget build(BuildContext context) {
    return _CharactersPanel(
      controller: controller,
      embedded: true,
      focusCharacterKey: focusCharacterKey,
      focusRequestId: focusRequestId,
      onBackToStory: onBackToStory,
    );
  }
}

class _CharactersPanel extends StatefulWidget {
  const _CharactersPanel({
    required this.controller,
    this.embedded = false,
    this.focusCharacterKey = '',
    this.focusRequestId = 0,
    this.onBackToStory,
  });

  final NovelGameController controller;
  final bool embedded;
  final String focusCharacterKey;
  final int focusRequestId;
  final VoidCallback? onBackToStory;

  @override
  State<_CharactersPanel> createState() => _CharactersPanelState();
}

class _CharactersPanelState extends State<_CharactersPanel> {
  int filter = 0; 
  bool loading = true;
  String selectedCharacterKey = '';

  @override
  void initState() {
    super.initState();
    selectedCharacterKey = widget.focusCharacterKey.trim();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_refresh());
    });
  }

  @override
  void didUpdateWidget(covariant _CharactersPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final focusChanged =
        widget.focusRequestId != oldWidget.focusRequestId ||
        widget.focusCharacterKey != oldWidget.focusCharacterKey;
    if (!focusChanged) return;

    final key = widget.focusCharacterKey.trim();
    if (key.isEmpty) return;

    filter = 0;
    selectedCharacterKey = key;
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() => loading = true);
    await widget.controller.refreshCharacterStatus();
    if (mounted) setState(() => loading = false);
  }

  bool _isClose(NovelCharacter c) => c.affection >= 60;

  String _characterKey(NovelCharacter c) =>
      c.id.trim().isNotEmpty ? c.id.trim() : c.name.trim();

  List<NovelCharacter> _applyFilter(List<NovelCharacter> source) {
    if (filter == 1) {
      return source.where((c) => !c.isMain && _isClose(c)).toList();
    }
    if (filter == 2) {
      return source.where((c) => !c.isMain && !_isClose(c)).toList();
    }
    return source;
  }

  String _summaryOf(NovelCharacter c) {
    final status = c.status;
    final persona = c.persona;
    final values = <String>[
      stringValue(status['description']),
      stringValue(persona['description']),
      stringValue(status['background']),
      stringValue(persona['background']),
      stringValue(status['personality']),
      stringValue(persona['personality']),
    ].where((e) => e.trim().isNotEmpty).toList();
    return values.isNotEmpty ? values.first : '这个人物的故事还没有完全展开。';
  }

  String _identityOf(NovelCharacter c) {
    final identity = stringValue(c.status['identity'] ?? c.persona['identity']).trim();
    if (identity.isNotEmpty) return identity;
    final occupation = stringValue(c.status['occupation'] ?? c.persona['occupation']).trim();
    return occupation;
  }

  NovelCharacter _selected(List<NovelCharacter> source) {
    if (source.isEmpty) {
      throw StateError('No character available');
    }
    final currentKey = selectedCharacterKey.trim();
    if (currentKey.isNotEmpty) {
      for (final item in source) {
        if (_characterKey(item) == currentKey) return item;
      }
    }
    return source.first;
  }

  void _changeFilter(int value) {
    if (filter == value) return;
    setState(() {
      filter = value;
      selectedCharacterKey = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final scenarioCharacters =
            widget.controller.scenario?.characters.values.toList() ??
                <NovelCharacter>[];

        NovelCharacter? host = widget.controller.protagonist;
        if (host == null) {
          for (final item in scenarioCharacters) {
            if (item.isMain) {
              host = item;
              break;
            }
          }
        }

        final npcs = scenarioCharacters
            .where((character) => !character.isMain)
            .toList();
        npcs.sort((a, b) {
          if (_isClose(a) != _isClose(b)) return _isClose(a) ? -1 : 1;
          return b.affection.compareTo(a.affection);
        });

        final characters = <NovelCharacter>[
          if (host != null) host,
          ...npcs,
        ];

        Widget header(_CharacterViewportMode mode) => _CharacterArchiveHeader(
              dense: mode == _CharacterViewportMode.landscape,
              onBack: widget.embedded ? widget.onBackToStory : null,
              onClose: widget.embedded
                  ? null
                  : () => Navigator.of(context).pop(),
            );

        if (characters.isEmpty) {
          return _CharacterArchiveBackground(
            controller: widget.controller,
            embedded: widget.embedded,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final mode = _characterViewportMode(
                  constraints,
                  widget.controller.desktopMode,
                );
                return Column(
                  children: <Widget>[
                    header(mode),
                    Expanded(
                      child: _ArchiveEmptyState(
                        text: loading ? '正在整理人物档案…' : '还没有人物资料',
                      ),
                    ),
                  ],
                );
              },
            ),
          );
        }

        final closeCount = npcs.where(_isClose).length;
        final normalCount = npcs.length - closeCount;
        final filtered = _applyFilter(characters);

        Widget filterBar(_CharacterViewportMode mode) => _CharacterFilterBar(
              filter: filter,
              total: characters.length,
              closeCount: closeCount,
              normalCount: normalCount,
              dense: mode == _CharacterViewportMode.landscape,
              onChanged: _changeFilter,
            );

        Widget shell(
          _CharacterViewportMode mode,
          Widget content,
        ) {
          switch (mode) {
            case _CharacterViewportMode.desktop:
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1280),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: content,
                  ),
                ),
              );
            case _CharacterViewportMode.landscape:
              return Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 7),
                child: content,
              );
            case _CharacterViewportMode.portrait:
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 3, 10, 3),
                    child: content,
                  ),
                ),
              );
          }
        }

        if (filtered.isEmpty) {
          return _CharacterArchiveBackground(
            controller: widget.controller,
            embedded: widget.embedded,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final mode = _characterViewportMode(
                  constraints,
                  widget.controller.desktopMode,
                );
                return shell(
                  mode,
                  Column(
                    children: <Widget>[
                      header(mode),
                      const Expanded(
                        child: _ArchiveEmptyState(text: '当前筛选下暂无角色'),
                      ),
                      if (mode == _CharacterViewportMode.landscape)
                        Align(
                          alignment: Alignment.centerRight,
                          child: Padding(
                            padding: EdgeInsets.only(
                              right: constraints.maxWidth < 780 ? 62 : 76,
                            ),
                            child: SizedBox(
                              width: math.min(constraints.maxWidth * .58, 540.0),
                              child: _CharacterFilterBar(
                                filter: filter,
                                total: characters.length,
                                closeCount: closeCount,
                                normalCount: normalCount,
                                dense: true,
                                alignEnd: true,
                                onChanged: _changeFilter,
                              ),
                            ),
                          ),
                        )
                      else ...<Widget>[
                        filterBar(mode),
                        const SizedBox(height: 106),
                      ],
                    ],
                  ),
                );
              },
            ),
          );
        }

        final selected = _selected(filtered);

        return _CharacterArchiveBackground(
          controller: widget.controller,
          embedded: widget.embedded,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final mode = _characterViewportMode(
                constraints,
                widget.controller.desktopMode,
              );

              void selectCharacter(NovelCharacter character) {
                setState(() => selectedCharacterKey = _characterKey(character));
              }

              final rightFloatingRailReserve =
                  constraints.maxWidth < 780 ? 62.0 : 76.0;
              final landscapeFooterWidth = math.min(
                constraints.maxWidth * .58,
                540.0,
              );

              final landscapeFooter = Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: EdgeInsets.only(right: rightFloatingRailReserve),
                  child: SizedBox(
                    width: landscapeFooterWidth,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        _CharacterFilterBar(
                          filter: filter,
                          total: characters.length,
                          closeCount: closeCount,
                          normalCount: normalCount,
                          dense: true,
                          alignEnd: true,
                          onChanged: _changeFilter,
                        ),
                        _CharacterThumbStrip(
                          characters: filtered,
                          selectedKey: _characterKey(selected),
                          onSelected: selectCharacter,
                          dense: true,
                        ),
                      ],
                    ),
                  ),
                ),
              );

              final portraitFooter = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  filterBar(mode),
                  _CharacterThumbStrip(
                    characters: filtered,
                    selectedKey: _characterKey(selected),
                    onSelected: selectCharacter,
                  ),
                ],
              );

              final stage = _CharacterShowcaseStage(
                controller: widget.controller,
                character: selected,
                summary: _summaryOf(selected),
                identity: _identityOf(selected),
                mode: mode,
                landscapeFooter: mode == _CharacterViewportMode.landscape
                    ? landscapeFooter
                    : null,
                portraitFooter: mode != _CharacterViewportMode.landscape
                    ? portraitFooter
                    : null,
              );

              return shell(
                mode,
                Column(
                  children: <Widget>[
                    header(mode),
                    Expanded(child: stage),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _NovelPrimaryTabSafeContent extends StatelessWidget {
  const _NovelPrimaryTabSafeContent({
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: EdgeInsets.zero,
        child: child,
      ),
    );
  }
}

class _CharacterArchiveBackground extends StatelessWidget {
  const _CharacterArchiveBackground({
    required this.controller,
    required this.child,
    this.embedded = false,
  });

  final NovelGameController controller;
  final Widget child;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final content = embedded
        ? _NovelPrimaryTabSafeContent(child: child)
        : SafeArea(child: child);

    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -.18),
          radius: 1.05,
          colors: <Color>[
            Color(0xFF303641),
            Color(0xFF242A33),
            Color(0xFF171B22),
          ],
          stops: <double>[0, .52, 1],
        ),
      ),
      child: content,
    );
  }
}

class _CharacterArchiveHeader extends StatelessWidget {
  const _CharacterArchiveHeader({
    this.onBack,
    this.onClose,
    this.dense = false,
  });

  final VoidCallback? onBack;
  final VoidCallback? onClose;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    if (dense) {
      if (onBack == null && onClose == null) return const SizedBox(height: 7);

      return SizedBox(
        height: 48,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            if (onBack != null) _CharacterBackButton(onTap: onBack!),
            const Spacer(),
            if (onClose != null)
              _CharacterHeaderButton(
                tooltip: '关闭',
                icon: Icons.close_rounded,
                onTap: onClose,
                compact: true,
              ),
          ],
        ),
      );
    }

    return SizedBox(
      height: 56,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            if (onBack != null) ...<Widget>[
              _CharacterBackButton(onTap: onBack!),
              const SizedBox(width: 4),
            ],
            const Expanded(
              child: Text(
                '人物',
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: _charText,
                  fontSize: 23,
                  height: 1,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                ),
              ),
            ),
            if (onClose != null)
              _CharacterHeaderButton(
                tooltip: '关闭',
                icon: Icons.close_rounded,
                onTap: onClose,
              ),
          ],
        ),
      ),
    );
  }
}

class _CharacterBackButton extends StatelessWidget {
  const _CharacterBackButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: '返回剧情',
      onPressed: onTap,
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.standard,
      constraints: const BoxConstraints.tightFor(width: 48, height: 48),
      icon: const IconTheme(
        data: IconThemeData(
          size: 22,
          color: _charTextSoft,
        ),
        child: BackButtonIcon(),
      ),
    );
  }
}

class _CharacterHeaderButton extends StatelessWidget {
  const _CharacterHeaderButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.compact = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: SizedBox(
            width: compact ? 32 : 42,
            height: compact ? 32 : 42,
            child: Icon(
              icon,
              size: compact ? 18 : 22,
              color: onTap == null ? _charMuted : _charTextSoft,
            ),
          ),
        ),
      ),
    );
  }
}

class _CharacterFilterBar extends StatelessWidget {
  const _CharacterFilterBar({
    required this.filter,
    required this.total,
    required this.closeCount,
    required this.normalCount,
    required this.onChanged,
    this.dense = false,
    this.alignEnd = false,
  });

  final int filter;
  final int total;
  final int closeCount;
  final int normalCount;
  final ValueChanged<int> onChanged;
  final bool dense;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        dense ? 8 : 18,
        dense ? 1 : 4,
        dense ? 8 : 18,
        dense ? 1 : 3,
      ),
      child: Row(
        children: <Widget>[
          if (alignEnd) const Spacer(),
          _CharacterFilterText(
            label: '全部',
            count: total,
            selected: filter == 0,
            onTap: () => onChanged(0),
            dense: dense,
          ),
          SizedBox(width: dense ? 10 : 18),
          _CharacterFilterText(
            label: '亲密',
            count: closeCount,
            selected: filter == 1,
            onTap: () => onChanged(1),
            dense: dense,
          ),
          SizedBox(width: dense ? 10 : 18),
          _CharacterFilterText(
            label: '普通',
            count: normalCount,
            selected: filter == 2,
            onTap: () => onChanged(2),
            dense: dense,
          ),
          if (!alignEnd) const Spacer(),
        ],
      ),
    );
  }
}

class _CharacterFilterText extends StatelessWidget {
  const _CharacterFilterText({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
    this.dense = false,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: dense ? 5 : 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              label,
              style: TextStyle(
                color: selected ? _charAccent : _charMuted,
                fontSize: dense ? 10.2 : 11.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
            SizedBox(width: dense ? 3 : 4),
            Text(
              '$count',
              style: TextStyle(
                color: selected ? _charMuted : _charMuted.withOpacity(0.4),
                fontSize: dense ? 8.4 : 9.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CharacterShowcaseStage extends StatefulWidget {
  const _CharacterShowcaseStage({
    required this.controller,
    required this.character,
    required this.summary,
    required this.identity,
    this.landscapeFooter,
    this.portraitFooter, 
    _CharacterViewportMode? mode,
    bool? compact,
  }) : mode = mode ??
            (compact == false
                ? _CharacterViewportMode.desktop
                : _CharacterViewportMode.portrait);

  final NovelGameController controller;
  final NovelCharacter character;
  final String summary;
  final String identity;
  final Widget? landscapeFooter;
  final Widget? portraitFooter; 
  final _CharacterViewportMode mode;

  @override
  State<_CharacterShowcaseStage> createState() =>
      _CharacterShowcaseStageState();
}

class _CharacterShowcaseStageState extends State<_CharacterShowcaseStage> {
  String _previewPortraitUrl = '';

  String _characterKey(NovelCharacter c) =>
      c.id.trim().isNotEmpty ? c.id.trim() : c.name.trim();

  String get _portraitUrl {
    final preview = _previewPortraitUrl.trim();
    if (preview.isNotEmpty) return preview;
    return widget.character.portraitUrl.trim();
  }

  @override
  void didUpdateWidget(covariant _CharacterShowcaseStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_characterKey(oldWidget.character) != _characterKey(widget.character)) {
      _previewPortraitUrl = '';
    }
  }

  String get _relationLabel {
    if (widget.character.isMain) return '主角';
    return widget.character.affectionLabel.trim().isNotEmpty
        ? widget.character.affectionLabel.trim()
        : (widget.character.affection >= 60 ? '亲密' : '普通');
  }

  @override
  Widget build(BuildContext context) {
    final fallbackAsset = widget.character.gender.trim() == '男'
        ? 'assets/images/portrait_male.png'
        : 'assets/images/portrait_female.png';

    return LayoutBuilder(
      builder: (context, constraints) {
        final desktop = widget.mode == _CharacterViewportMode.desktop;
        final landscape = widget.mode == _CharacterViewportMode.landscape;
        final compact = !desktop;

        if (landscape) {
          final infoWidth =
              (constraints.maxWidth * .31).clamp(220.0, 315.0).toDouble();
          final editorWidth =
              (constraints.maxWidth * .27).clamp(220.0, 300.0).toDouble();

          final rightFloatingRailReserve =
              constraints.maxWidth < 780 ? 62.0 : 76.0;

          Widget portraitArtwork() => AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: NovelArtwork(
                  key: ValueKey<String>(
                    'showcase-landscape-${_portraitUrl}-${widget.character.name}',
                  ),
                  url: CdnUtil.resize(_portraitUrl, width: 800),
                  assetCandidates: <String>[
                    fallbackAsset,
                    'assets/images/portrait_female.png',
                    'assets/images/portrait_male.png',
                  ],
                  fit: BoxFit.contain,
                  alignment: Alignment.bottomCenter,
                  fallbackText: '',
                  fallbackIcon: Icons.person_outline_rounded,
                ),
              );

          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(
                width: infoWidth,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 9, 10, 8),
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: _CharacterShowcaseInfo(
                      character: widget.character,
                      summary: widget.summary,
                      identity: widget.identity,
                      relationLabel: _relationLabel,
                      compact: true,
                      landscapeDense: false,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  children: <Widget>[
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Expanded(
                            child: ClipRect(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(6, 5, 6, 2),
                                child: LayoutBuilder(
                                  builder: (_, bounds) => Center(
                                    child: SizedBox(
                                      width: bounds.maxWidth,
                                      height: _showcaseHeight(bounds.maxHeight),
                                      child: portraitArtwork(),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          SizedBox(
                            width: editorWidth + rightFloatingRailReserve,
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                12,
                                9,
                                rightFloatingRailReserve,
                                9,
                              ),
                              child: _CharacterQuickPortraitEditor(
                                controller: widget.controller,
                                character: widget.character,
                                compact: true,
                                landscapeDense: false,
                                fillHeight: true,
                                onPortraitChanged: (portraitUrl) {
                                  if (!mounted) return;
                                  setState(() => _previewPortraitUrl = portraitUrl);
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (widget.landscapeFooter != null)
                      widget.landscapeFooter!,
                  ],
                ),
              ),
            ],
          );
        }

        final portraitWidth = desktop
            ? math.min(constraints.maxWidth * .55, 620.0)
            : landscape
                ? math.min(constraints.maxWidth * .54, 470.0)
                : math.min(constraints.maxWidth * .78, 430.0);
        final infoWidth = desktop
            ? math.min(constraints.maxWidth * .36, 390.0)
            : landscape
                ? math.min(constraints.maxWidth * .36, 270.0)
                : math.min(constraints.maxWidth * .43, 210.0);

        final portraitLeft = desktop
            ? 28.0
            : landscape
                ? 2.0
                : -portraitWidth * .14;

        return Column(
          children: <Widget>[
            Expanded(
              child: LayoutBuilder(
                builder: (context, innerConstraints) {
                  final innerH = innerConstraints.maxHeight;
                  final portraitHeight = _showcaseHeight(innerH);
                  final portraitBottom = (innerH - portraitHeight) / 2;

                  return Stack(
                    fit: StackFit.expand,
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      Positioned(
                        left: portraitLeft,
                        bottom: portraitBottom,
                        child: IgnorePointer(
                          child: SizedBox(
                            width: portraitWidth,
                            height: portraitHeight,
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 260),
                              switchInCurve: Curves.easeOutCubic,
                              switchOutCurve: Curves.easeInCubic,
                              child: NovelArtwork(
                                key: ValueKey<String>(
                                  'showcase-${_portraitUrl}-${widget.character.name}',
                                ),
                                url: CdnUtil.resize(_portraitUrl, width: 800),
                                assetCandidates: <String>[
                                  fallbackAsset,
                                  'assets/images/portrait_female.png',
                                  'assets/images/portrait_male.png',
                                ],
                                fit: BoxFit.contain,
                                alignment: Alignment.bottomCenter,
                                fallbackText: '',
                                fallbackIcon: Icons.person_outline_rounded,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        right: desktop ? 38 : 7,
                        top: 0, 
                        bottom: 0,
                        width: infoWidth,
                        child: SingleChildScrollView(
                          physics: const BouncingScrollPhysics(),
                          padding: EdgeInsets.only(
                            bottom: compact ? 8 : 12,
                          ),
                          child: _CharacterShowcaseInfo(
                            character: widget.character,
                            summary: widget.summary,
                            identity: widget.identity,
                            relationLabel: _relationLabel,
                            compact: compact,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            Padding(
              padding: EdgeInsets.only(
                top: 8,
                bottom: compact ? 8 : 12,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Expanded(
                    child: widget.portraitFooter ?? const SizedBox.shrink(),
                  ),
                  SizedBox(width: desktop ? 20 : 10),
                  Padding(
                    padding: EdgeInsets.only(
                      right: desktop ? 38 : 7,
                    ),
                    child: SizedBox(
                      width: infoWidth, 
                      child: _CharacterQuickPortraitEditor(
                        controller: widget.controller,
                        character: widget.character,
                        compact: compact,
                        onPortraitChanged: (portraitUrl) {
                          if (!mounted) return;
                          setState(() => _previewPortraitUrl = portraitUrl);
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CharacterShowcaseInfo extends StatelessWidget {
  const _CharacterShowcaseInfo({
    required this.character,
    required this.summary,
    required this.identity,
    required this.relationLabel,
    required this.compact,
    this.landscapeDense = false,
  });

  final NovelCharacter character;
  final String summary;
  final String identity;
  final String relationLabel;
  final bool compact;
  final bool landscapeDense;

  String _valueText(dynamic value) {
    if (value == null) return '';
    if (value is String || value is num || value is bool) {
      return stringValue(value).trim();
    }
    if (value is List) {
      final values = value
          .map(_valueText)
          .where((item) => item.isNotEmpty)
          .toSet()
          .toList();
      return values.join('、');
    }
    if (value is Map) {
      final map = value.map((key, item) => MapEntry(key.toString(), item));
      final name = stringValue(
        map['name'] ?? map['title'] ?? map['event'] ?? map['skill'],
      ).trim();
      final mastery = stringValue(map['mastery'] ?? map['level']).trim();
      final detail = stringValue(
        map['description'] ?? map['detail'] ?? map['content'] ?? map['summary'],
      ).trim();
      final parts = <String>[
        if (name.isNotEmpty) name,
        if (mastery.isNotEmpty && mastery != name) mastery,
        if (detail.isNotEmpty && detail != name) detail,
      ];
      if (parts.isNotEmpty) return parts.join(' · ');
      return map.values
          .map(_valueText)
          .where((item) => item.isNotEmpty)
          .toSet()
          .join('、');
    }
    return value.toString().trim();
  }

  String _firstValue(List<dynamic> values) {
    for (final value in values) {
      final text = _valueText(value);
      if (text.isNotEmpty) return text;
    }
    return '';
  }

  Widget _detailSection(String label, String value) {
    if (value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(top: landscapeDense ? 8 : 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              color: _charMuted,
              fontSize: landscapeDense ? 8.5 : 9.2,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
            ),
          ),
          SizedBox(height: landscapeDense ? 3 : 4),
          Text(
            value,
            style: TextStyle(
              color: _charTextSoft.withOpacity(.92),
              fontSize: landscapeDense ? 9.8 : (compact ? 10.5 : 11.5),
              height: landscapeDense ? 1.42 : 1.55,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final nameSize = landscapeDense ? 25.0 : (compact ? 30.0 : 37.0);
    final status = character.status;
    final persona = character.persona;
    final level = profileLevel(status['level']);
    final condition = stringValue(status['current_condition']).trim();
    final combatPower = stringValue(status['combat_power']).trim();
    final mainStatus = <String>[
      if (condition.isNotEmpty) condition,
      if (level.isNotEmpty) level,
      if (combatPower.isNotEmpty) '战力 $combatPower',
    ];
    final description = _firstValue(<dynamic>[
      status['description'],
      persona['description'],
    ]);
    final personality = _firstValue(<dynamic>[
      status['personality'],
      persona['personality'],
    ]);
    final background = _firstValue(<dynamic>[
      status['background'],
      persona['background'],
    ]);
    final appearance = _firstValue(<dynamic>[
      status['appearance'],
      persona['appearance'],
      persona['portrait_prompt'],
    ]);
    String labels(Object? raw) {
      if (raw is! List) return profileLabel(raw);
      return raw
          .map((entry) => profileLabel(entry is Map ? entry['name'] : entry))
          .where((name) => name.isNotEmpty)
          .toSet()
          .join('、');
    }
    final skills = labels(status['skills']);
    final abilities = labels(status['abilities']);
    final injuries = _valueText(status['injuries']);
    final limits = _valueText(status['known_limits']);
    final milestones = _valueText(character.milestones);
    final aliases = character.aliases.join('、');
    final hasFullDetails = <String>[
      description,
      personality,
      background,
      appearance,
      skills,
      abilities,
      injuries,
      limits,
      milestones,
      aliases,
    ].any((value) => value.isNotEmpty);
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          character.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: _charText,
            fontSize: nameSize,
            height: .95,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.2,
          ),
        ),
        SizedBox(height: landscapeDense ? 5 : 8),
        Text(
          identity.isEmpty
              ? (character.isMain ? '主角' : '故事人物')
              : identity,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: _charMuted,
            fontSize: landscapeDense ? 10.3 : 11.5,
            fontWeight: FontWeight.w700,
            letterSpacing: .4,
          ),
        ),
        SizedBox(height: landscapeDense ? 7 : 10),
        Container(
          width: landscapeDense ? 48 : 64,
          height: 1,
          color: _charLine,
        ),
        if (character.isMain && mainStatus.isNotEmpty) ...<Widget>[
          SizedBox(height: landscapeDense ? 7 : 10),
          Text(
            mainStatus.join('  ·  '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: _charText,
              fontSize: compact ? 10.4 : 11.2,
              height: 1.45,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Icon(
              character.isMain
                  ? Icons.stars_rounded
                  : Icons.favorite_border_rounded,
              size: landscapeDense ? 12 : 14,
              color: _charAccent,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                character.isMain
                    ? relationLabel
                    : '$relationLabel  ·  ${character.affection}',
                style: TextStyle(
                  color: _charMuted,
                  fontSize: landscapeDense ? 9.8 : 10.7,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        if (!hasFullDetails) _detailSection('人物资料', summary),
        _detailSection('人物简介', description),
        _detailSection('性格', personality),
        _detailSection('背景', background),
        _detailSection('外貌', appearance),
        _detailSection('技能', skills),
        _detailSection('特长', abilities),
        _detailSection('伤势', injuries),
        _detailSection('限制', limits),
        _detailSection('里程碑', milestones),
        _detailSection('别名', aliases),
      ],
    );
  }
}

class _CharacterQuickPortraitEditor extends StatefulWidget {
  const _CharacterQuickPortraitEditor({
    required this.controller,
    required this.character,
    required this.compact,
    required this.onPortraitChanged,
    this.landscapeDense = false,
    this.fillHeight = false, 
  });

  final NovelGameController controller;
  final NovelCharacter character;
  final bool compact;
  final bool landscapeDense;
  final bool fillHeight;
  final ValueChanged<String> onPortraitChanged;

  @override
  State<_CharacterQuickPortraitEditor> createState() =>
      _CharacterQuickPortraitEditorState();
}

class _CharacterQuickPortraitEditorState
    extends State<_CharacterQuickPortraitEditor> {
  late final TextEditingController _promptController;
  late final FocusNode _promptFocusNode;
  bool _generating = false;
  PortraitProgress _progress = (label: '提交任务', percent: null);
  bool _uploading = false;
  bool _recognizing = false;
  String _errorText = '';
  int _requestToken = 0;

  String _characterKey(NovelCharacter c) =>
      c.id.trim().isNotEmpty ? c.id.trim() : c.name.trim();

  @override
  void initState() {
    super.initState();
    _promptController = TextEditingController();
    _promptFocusNode = FocusNode();
  }

  @override
  void didUpdateWidget(covariant _CharacterQuickPortraitEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_characterKey(oldWidget.character) != _characterKey(widget.character)) {
      _requestToken++;
      _promptController.clear();
      _errorText = '';
      _generating = false;
      _uploading = false;
      _recognizing = false;
    }
  }

  @override
  void dispose() {
    _promptFocusNode.dispose();
    _promptController.dispose();
    super.dispose();
  }

  Future<bool> _showPortraitPreview({
    String portraitUrl = '',
    Uint8List? reference,
    JsonMap features = const {},
  }) async {
    if (!mounted) return false;

    final isReference = reference != null;
    var attempt = 0;
    final decision = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: false,
      barrierLabel: isReference ? '本地参考' : '立绘预览',
      barrierColor: Colors.black.withOpacity(.82),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (dialogContext, _, __) {
        final media = MediaQuery.of(dialogContext);
        final compact = !widget.controller.desktopMode;
        final dialogWidth = math.min(
          media.size.width - 40,
          compact ? 330.0 : 420.0,
        );
        final dialogHeight = math.min(
          media.size.height * (compact ? .60 : .72),
          compact ? 520.0 : 620.0,
        );

        return PopScope(
          canPop: false,
          child: Material(
            color: Colors.transparent,
            child: SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: SizedBox(
                    width: dialogWidth,
                    height: dialogHeight,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: _charInkSoft,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.white.withOpacity(.08)),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: Colors.black.withOpacity(.40),
                            blurRadius: 32,
                            offset: const Offset(0, 16),
                          ),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 14, 14, 13),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(2, 0, 2, 11),
                              child: Text(
                                isReference ? '本地参考' : '立绘预览',
                                style: TextStyle(
                                  color: _charText,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: ColoredBox(
                                  color: Colors.white.withOpacity(.04),
                                  child: reference != null
                                      ? Image.memory(reference, fit: BoxFit.contain)
                                      : StatefulBuilder(builder: (context, refresh) {
                                          return Image.network(
                                            portraitUrl,
                                            key: ValueKey(attempt),
                                            fit: BoxFit.contain,
                                            frameBuilder: (_, child, frame, __) =>
                                                frame != null ? child : const Center(
                                                  child: _PortraitMeter((label: '加载预览', percent: null)),
                                                ),
                                            errorBuilder: (_, __, ___) => Center(
                                              child: TextButton(
                                                onPressed: () => refresh(() => attempt++),
                                                child: const Text('预览加载失败，点击重新加载',
                                                    style: TextStyle(color: _charAccent)),
                                              ),
                                            ),
                                          );
                                        }),
                                ),
                              ),
                            ),
                            if (isReference)
                              ConstrainedBox(
                                constraints: BoxConstraints(maxHeight: dialogHeight * .32),
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.only(top: 10),
                                  child: Text(
                                    features.isEmpty
                                        ? '4B 未能识别。确认后仅上传原图生成，不使用角色外貌描述。'
                                        : '4B 识别  ${features.values.join(' · ')}\n确认后将原图和识别结果上传至云端生成角色立绘和移动素材。',
                                    style: const TextStyle(color: _charText, fontSize: 12, height: 1.45),
                                  ),
                                ),
                              ),
                            const SizedBox(height: 13),
                            SizedBox(
                              height: 42,
                              child: Row(
                                children: <Widget>[
                                  Expanded(
                                    child: Material(
                                      color: Colors.white.withOpacity(.05),
                                      borderRadius: BorderRadius.circular(6),
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(6),
                                        onTap: () =>
                                            Navigator.of(dialogContext).pop(false),
                                        child: const Center(
                                          child: Text(
                                            '放弃',
                                            style: TextStyle(
                                              color: _charTextSoft,
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Material(
                                      color: _charAccent,
                                      borderRadius: BorderRadius.circular(6),
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(6),
                                        onTap: () =>
                                            Navigator.of(dialogContext).pop(true),
                                        child: Center(
                                          child: Text(
                                            isReference ? '确认生成' : '使用立绘',
                                            style: TextStyle(
                                              color: Colors.black,
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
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
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: .965, end: 1).animate(curved),
            child: child,
          ),
        );
      },
    );

    return decision == true;
  }

  Future<void> _generatePortrait({
    String referenceUrl = '',
    JsonMap referenceFeatures = const {},
  }) async {
    if (_generating || _uploading) return;

    final target = widget.character;
    final targetKey = _characterKey(target);
    final requestToken = ++_requestToken;
    final prompt = _promptController.text.trim();

    setState(() {
      _generating = true;
      _errorText = '';
    });

    try {
      final result = await widget.controller.generatePortrait(
        character: target,
        prompt: prompt,
        referenceUrl: referenceUrl,
        referenceFeatures: referenceFeatures,
        onProgress: (value) {
          if (mounted && requestToken == _requestToken) {
            setState(() => _progress = value);
          }
        },
      );

      if (!mounted ||
          requestToken != _requestToken ||
          _characterKey(widget.character) != targetKey) {
        return;
      }

      final lightweightPortraitUrl = CdnUtil.resize(
        result.portraitUrl,
        width: 800,
      );

      setState(() => _progress = (label: '生成完成', percent: 100));
      final shouldSave = await _showPortraitPreview(
        portraitUrl: lightweightPortraitUrl,
      );
      if (!mounted ||
          !shouldSave ||
          requestToken != _requestToken ||
          _characterKey(widget.character) != targetKey) {
        return;
      }

      setState(() => _progress = (label: '更新角色', percent: null));
      final generatedPortraitUrl = result.portraitUrl.trim();
      final generatedAvatarUrl = result.avatarUrl.trim();
      final savedPortraitUrl = generatedPortraitUrl.isNotEmpty
          ? generatedPortraitUrl
          : lightweightPortraitUrl;

      await widget.controller.updateCharacterVisuals(
        character: target,
        portraitUrl: savedPortraitUrl,
        avatarUrl: generatedAvatarUrl,
      );
      widget.controller.clearMessages();
      await widget.controller.refreshCharacterStatus();

      if (!mounted) return;
      final stillCurrent = requestToken == _requestToken &&
          _characterKey(widget.character) == targetKey;
      if (stillCurrent) {
        widget.onPortraitChanged(savedPortraitUrl);
      }
    } catch (error) {
      if (!mounted || requestToken != _requestToken) return;
      setState(() {
        _errorText = error is NovelBackendException
            ? portraitFailureMessage(error.message)
            : portraitFailureMessage('生成立绘失败：$error');
      });
    } finally {
      if (mounted && requestToken == _requestToken) {
        setState(() => _generating = false);
      }
    }
  }

  Future<JsonMap> _recognizeReference(Uint8List bytes) async {
    final controller = widget.controller;
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final codec = await ui.instantiateImageCodecWithSize(buffer,
      getTargetSize: (w, h) {
        final scale = math.min(1.0, 512 / math.max(w, h));
        return ui.TargetImageSize(
          width: math.max(1, (w * scale).round()),
          height: math.max(1, (h * scale).round()),
        );
      },
    );
    late final String thumbnail;
    try {
      final image = (await codec.getNextFrame()).image;
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        if (data == null) return {};
        thumbnail = base64Encode(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      } finally {
        image.dispose();
      }
    } finally {
      codec.dispose();
    }
    final result = await controller.backend.sendSceneTalk({
      'event': 'portrait_reference',
      'session_id': int.parse(controller.sessionId),
      'scene_id': controller.sceneMap.currentSceneId,
      'snapshot': {'thumbnail': thumbnail},
    });
    return {
      for (final key in ['hair', 'outfit', 'colors', 'style'])
        if (stringValue(result[key]).trim().isNotEmpty) key: stringValue(result[key]).trim(),
    };
  }

  Future<void> _pickLocalReference() async {
    if (_generating || _uploading) return;
    final token = ++_requestToken;
    bool current() => mounted && token == _requestToken;
    setState(() {
      _uploading = true;
      _errorText = '';
    });
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp'],
        allowMultiple: false,
        withData: true,
      );
      final file = picked?.files.single;
      if (!current() || file == null) return;
      final bytes = file.bytes;
      final ext = file.extension?.toLowerCase();
      if (bytes == null || bytes.isEmpty ||
          !const {'png', 'jpg', 'jpeg', 'webp'}.contains(ext)) {
        setState(() => _errorText = '请选择 JPG、PNG 或 WebP 图片');
        return;
      }
      if (bytes.length > 12 * 1024 * 1024) {
        setState(() => _errorText = '图片请控制在 12MB 以内');
        return;
      }
      setState(() => _recognizing = true);
      JsonMap features = const {};
      try {
        features = await _recognizeReference(bytes);
      } catch (_) {
        // The preview explicitly offers image-only generation if 4B is offline.
      }
      if (!current()) return;
      setState(() => _recognizing = false);
      final confirmed = await _showPortraitPreview(
        reference: bytes, features: features,
      );
      if (!current() || !confirmed) return;
      final url = await widget.controller.uploadCharacterImage(
        bytes: bytes,
        filename: 'reference_${DateTime.now().microsecondsSinceEpoch}.$ext',
        contentType: _imageContentType(file.name),
      );
      if (!current()) return;
      setState(() => _uploading = false);
      await _generatePortrait(referenceUrl: url, referenceFeatures: features);
    } catch (error) {
      if (current()) {
        setState(() => _errorText = error is NovelBackendException
            ? portraitFailureMessage(error.message) : '参考图处理失败，请重新选择');
      }
    } finally {
      if (current()) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget inputFieldContainer = Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(.04),
        borderRadius: BorderRadius.zero, 
        border: Border.all(
          color: _charLine, 
          width: 1,
        ),
      ),
      constraints: widget.fillHeight
          ? null 
          : BoxConstraints(
              minHeight: widget.landscapeDense ? 72 : (widget.compact ? 104 : 112),
            ),
      padding: EdgeInsets.fromLTRB(
        widget.landscapeDense ? 9 : 11,
        widget.landscapeDense ? 8 : 11,
        widget.landscapeDense ? 9 : 11,
        widget.landscapeDense ? 7 : 10,
      ),
      child: TextField(
        controller: _promptController,
        focusNode: _promptFocusNode,
        enabled: !_generating,
        minLines: widget.fillHeight ? null : (widget.landscapeDense ? 2 : 4),
        maxLines: widget.fillHeight ? null : (widget.landscapeDense ? 3 : (widget.compact ? 4 : 5)),
        expands: widget.fillHeight,
        textAlignVertical: widget.fillHeight ? TextAlignVertical.top : null,
        scrollPadding: EdgeInsets.zero,
        cursorColor: _charAccent,
        style: TextStyle(
          color: _charText,
          fontSize: widget.landscapeDense ? 10.0 : (widget.compact ? 10.6 : 11.2),
          height: 1.45,
        ),
        decoration: const InputDecoration(
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          isDense: true,
          contentPadding: EdgeInsets.zero,
          hintText: '留空沿用原貌，填写后优先采用，如长发、白衬衫、去掉眼镜',
          hintStyle: TextStyle(
            color: Color(0x66FFFFFF),
            fontSize: 10.2,
            height: 1.4,
          ),
        ),
      ),
    );

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (widget.fillHeight)
            Expanded(child: inputFieldContainer)
          else
            inputFieldContainer,
          if (_errorText.isNotEmpty) ...<Widget>[
            const SizedBox(height: 5),
            Text(
              _errorText,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFFFF5252),
                fontSize: 9.5,
                height: 1.35,
              ),
            ),
          ],
          SizedBox(height: widget.landscapeDense ? 7 : 10),

          SizedBox(
            width: double.infinity,
            height: widget.landscapeDense ? 36 : 42,
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.zero,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                borderRadius: BorderRadius.zero,
                onTap: (_generating || _uploading) ? null : _generatePortrait,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.zero, 
                    color: _generating
                        ? Colors.white.withOpacity(.05)
                        : _charAccent,
                  ),
                  child: _generating
                      ? _PortraitMeter(_progress)
                      : const Text(
                          '生成立绘',
                          style: TextStyle(
                            color: Colors.black,
                            fontSize: 11.4,
                            fontWeight: FontWeight.w900,
                            letterSpacing: .6,
                          ),
                        ),
                ),
              ),
            ),
          ),
          SizedBox(height: widget.landscapeDense ? 7 : 10),

          SizedBox(
            width: double.infinity,
            height: widget.landscapeDense ? 36 : 42,
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.zero,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                borderRadius: BorderRadius.zero,
                onTap: (_generating || _uploading)
                    ? null
                    : _pickLocalReference,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.zero, 
                    color: _uploading 
                        ? Colors.white.withOpacity(.04) 
                        : Colors.white.withOpacity(.08), 
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (_uploading) ...<Widget>[
                        const SizedBox.square(
                          dimension: 11,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.4,
                            color: _charAccent,
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Text(
                        _recognizing ? '4B 识别中' : _uploading ? '处理中…' : '本地参考',
                        style: const TextStyle(
                          color: _charText,
                          fontSize: 10.4,
                          fontWeight: FontWeight.w700,
                          letterSpacing: .35,
                        ),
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


class _CharacterThumbStrip extends StatelessWidget {
  const _CharacterThumbStrip({
    required this.characters,
    required this.selectedKey,
    required this.onSelected,
    this.dense = false,
  });

  final List<NovelCharacter> characters;
  final String selectedKey;
  final ValueChanged<NovelCharacter> onSelected;
  final bool dense;

  String _keyOf(NovelCharacter c) => c.id.trim().isNotEmpty ? c.id.trim() : c.name.trim();

  @override
  Widget build(BuildContext context) {
    Widget buildThumb(NovelCharacter character) {
      final selected = _keyOf(character) == selectedKey;
      final fallbackAsset = character.gender.trim() == '女'
          ? 'assets/images/portrait_female.png'
          : 'assets/images/portrait_male.png';
      final avatarImage = character.avatarUrl.trim();
      final portraitImage = character.portraitUrl.trim();

      final hasAvatar = avatarImage.isNotEmpty &&
          (portraitImage.isEmpty || avatarImage != portraitImage);
      final cardWidth = dense ? 44.0 : 66.0;
      final imageHeight = dense ? 42.0 : 82.0;

      return GestureDetector(
        onTap: () => onSelected(character),
        child: SizedBox(
          width: cardWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: cardWidth,
                height: imageHeight,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(.03),
                  borderRadius: BorderRadius.zero,
                  border: Border.all(
                    color: selected ? _charAccent : Colors.white.withOpacity(.05),
                    width: selected ? 1.35 : 1,
                  ),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    Builder(
                      builder: (context) {
                        Widget portraitFallback() => NovelArtwork(
                              key: ValueKey<String>(
                                'character-thumb-portrait-${_keyOf(character)}-$portraitImage',
                              ),
                              url: CdnUtil.resize(portraitImage, width: 420),
                              assetCandidates: <String>[
                                fallbackAsset,
                                'assets/images/portrait_female.png',
                                'assets/images/portrait_male.png',
                              ],
                              fit: BoxFit.cover,
                              alignment: Alignment.topCenter,
                              fallbackText: '',
                              fallbackIcon: Icons.person_outline_rounded,
                            );

                        if (!hasAvatar) return portraitFallback();

                        final resolvedAvatar = avatarImage.trim();
                        final isNetworkAvatar = resolvedAvatar.startsWith('http://') ||
                            resolvedAvatar.startsWith('https://');

                        if (isNetworkAvatar) {
                          return Image.network(
                            resolvedAvatar,
                            key: ValueKey<String>(
                              'character-thumb-avatar-${_keyOf(character)}-$resolvedAvatar',
                            ),
                            fit: BoxFit.cover,
                            alignment: Alignment.topCenter,
                            filterQuality: FilterQuality.high,
                            errorBuilder: (context, error, stackTrace) =>
                                portraitFallback(),
                          );
                        }

                        return NovelArtwork(
                          key: ValueKey<String>(
                            'character-thumb-avatar-${_keyOf(character)}-$resolvedAvatar',
                          ),
                          url: resolvedAvatar,
                          assetCandidates: <String>[
                            fallbackAsset,
                            'assets/images/portrait_female.png',
                            'assets/images/portrait_male.png',
                          ],
                          fit: BoxFit.cover,
                          alignment: Alignment.topCenter,
                          fallbackText: '',
                          fallbackIcon: Icons.person_outline_rounded,
                        );
                      },
                    ),
                    if (selected)
                      const Positioned(
                        right: 3,
                        top: 3,
                        child: Icon(
                          Icons.check_circle_rounded,
                          size: 13,
                          color: _charAccent,
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(height: dense ? 3 : 6),
              SizedBox(
                width: cardWidth,
                child: Text(
                  character.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: selected ? _charText : _charTextSoft,
                    fontSize: dense ? 8.0 : 9.2,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
                    letterSpacing: .1,
                    height: 1.05,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SizedBox(
      height: dense ? 60 : 106,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        reverse: dense,
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          dense ? 8 : 14,
          dense ? 4 : 3,
          dense ? 10 : 18,
          2,
        ),
        itemCount: characters.length,
        separatorBuilder: (_, __) => SizedBox(width: dense ? 6 : 8),
        itemBuilder: (context, index) => buildThumb(characters[index]),
      ),
    );
  }
}

Future<void> showNovelCharacterProfileSheet(
  BuildContext context,
  NovelGameController controller,
  NovelCharacter character,
) async {
  await _runNovelPageOnce('character-profile', () async {
    final key = character.id.trim().isNotEmpty
        ? character.id.trim()
        : character.name.trim();
    await _showNovelArchivePage<void>(
      context,
      child: _CharactersPanel(
        controller: controller,
        focusCharacterKey: key,
        focusRequestId: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  });
}

Future<void> showNovelNpcProfileSheet(
  BuildContext context,
  NovelGameController controller,
  NovelCharacter character,
) =>
    showNovelCharacterProfileSheet(context, controller, character);

class _InlineCharacterVisualEditor extends StatefulWidget {
  const _InlineCharacterVisualEditor({
    required this.controller,
    required this.character,
  });

  final NovelGameController controller;
  final NovelCharacter character;

  @override
  State<_InlineCharacterVisualEditor> createState() =>
      _InlineCharacterVisualEditorState();
}

class _InlineCharacterVisualEditorState
    extends State<_InlineCharacterVisualEditor> {
  late final TextEditingController _promptController;

  late String _portraitUrl;
  late String _avatarUrl;

  late String _savedPortraitUrl;
  late String _savedAvatarUrl;

  Uint8List? _localBytes;
  String _localFilename = '';
  String _localContentType = '';

  bool _generating = false;
  PortraitProgress _progress = (label: '提交任务', percent: null);
  bool _saving = false;
  String _errorText = '';

  bool get _hasPortrait =>
      _localBytes != null || _portraitUrl.trim().isNotEmpty;

  bool get _hasPendingChanges =>
      _localBytes != null ||
      _portraitUrl != _savedPortraitUrl ||
      _avatarUrl != _savedAvatarUrl;

  @override
  void initState() {
    super.initState();

    _promptController = TextEditingController();


    _portraitUrl = widget.character.portraitUrl;
    _avatarUrl = widget.character.avatarUrl;

    _savedPortraitUrl = _portraitUrl;
    _savedAvatarUrl = _avatarUrl;
  }

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  Future<void> _pickLocalImage() async {
    if (_generating || _saving) return;

    final result = await FilePicker.pickFiles(
      type: FileType.image,
      allowMultiple: false,
      withData: true,
    );

    final file = result?.files.single;
    if (file == null || file.bytes == null) return;

    if (file.size > 12 * 1024 * 1024) {
      setState(() {
        _errorText = '图片请控制在 12MB 以内';
      });
      return;
    }

    setState(() {
      _localBytes = file.bytes;
      _localFilename = file.name;
      _localContentType = _imageContentType(file.name);
      _errorText = '';
    });
  }

  Future<void> _generatePortrait() async {
    if (_generating || _saving) return;

    final prompt = _promptController.text.trim();

    setState(() {
      _generating = true;
      _errorText = '';
    });

    try {
      final result = await widget.controller.generatePortrait(
        character: widget.character,
        prompt: prompt,
        onProgress: (value) {
          if (mounted) setState(() => _progress = value);
        },
      );

      if (!mounted) return;

      setState(() {
        _portraitUrl = result.portraitUrl;
        _avatarUrl = result.avatarUrl;
        _localBytes = null;
        _localFilename = '';
        _localContentType = '';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorText = error is NovelBackendException
            ? portraitFailureMessage(error.message)
            : portraitFailureMessage('生成立绘失败：$error');
      });
    } finally {
      if (mounted) {
        setState(() => _generating = false);
      }
    }
  }

  Future<void> _savePortrait() async {
    if (_generating || _saving || !_hasPendingChanges) return;

    if (!_hasPortrait) {
      setState(() {
        _errorText = '请先上传或生成一张立绘';
      });
      return;
    }

    setState(() {
      _saving = true;
      _errorText = '';
    });

    try {
      var finalPortrait = _portraitUrl;
      var finalAvatar = _avatarUrl;

      if (_localBytes != null) {
        finalPortrait = await widget.controller.uploadCharacterImage(
          bytes: _localBytes!,
          filename:
              _localFilename.isEmpty ? 'portrait.jpg' : _localFilename,
          contentType: _localContentType.isEmpty
              ? 'image/jpeg'
              : _localContentType,
        );

        if (finalAvatar.trim().isEmpty ||
            finalAvatar == widget.character.avatarUrl) {
          finalAvatar = finalPortrait;
        }
      }

      await widget.controller.updateCharacterVisuals(
        character: widget.character,
        portraitUrl: finalPortrait,
        avatarUrl: finalAvatar,
      );

      widget.controller.clearMessages();

      if (!mounted) return;

      setState(() {
        _portraitUrl = finalPortrait;
        _avatarUrl = finalAvatar;

        _savedPortraitUrl = finalPortrait;
        _savedAvatarUrl = finalAvatar;

        _localBytes = null;
        _localFilename = '';
        _localContentType = '';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorText = error is NovelBackendException
            ? error.message
            : '保存失败：$error';
      });
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Widget _buildPreview() {
    if (_localBytes != null) {
      return Image.memory(
        _localBytes!,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
      );
    }

    if (_portraitUrl.trim().isNotEmpty) {
      return NovelArtwork(
        url: CdnUtil.resize(_portraitUrl, width: 600),
        fit: BoxFit.contain,
        fallbackText: '',
        fallbackIcon: Icons.person_outline_rounded,
      );
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: (_generating || _saving) ? null : _pickLocalImage,
        child: Center(
          child: Text(
            '暂无立绘，点击这里上传',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _charMuted,
              fontSize: 11.5,
              height: 1.45,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: [
            Container(
              width: 3,
              height: 14,
              decoration: BoxDecoration(
                color: _charAccent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 8),
            const Text(
              '形象设定',
              style: TextStyle(
                color: _charText,
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 220),
            child: AspectRatio(
              aspectRatio: 3 / 4,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: (_generating || _saving) ? null : _pickLocalImage,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(.04),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.white.withOpacity(.08)),
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        _buildPreview(),
                        if (_generating)
                          ColoredBox(
                            color: Colors.black.withOpacity(.42),
                            child: const Center(
                              child: SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: _charAccent,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (_hasPortrait) ...<Widget>[
          const SizedBox(height: 7),
          Center(
            child: Text(
              '点击立绘可上传',
              style: TextStyle(
                color: _charMuted,
                fontSize: 10.2,
              ),
            ),
          ),
        ],

        const SizedBox(height: 22),
        
        Text(
          '额外形象要求（可选）',
          style: TextStyle(
            color: _charMuted,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(.04), 
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Colors.white.withOpacity(.08)),
          ),
          child: TextField(
            controller: _promptController,
            enabled: !_generating && !_saving,
            minLines: 3,
            maxLines: 5,
            cursorColor: _charAccent,
            style: const TextStyle(
              color: _charText,
              fontSize: 12,
              height: 1.5,
            ),
            decoration: const InputDecoration(
              border: InputBorder.none,
              isDense: true,
              contentPadding: EdgeInsets.zero,
              hintText: '留空沿用原貌，填写后优先采用，如长发、白衬衫、去掉眼镜',
              hintStyle: TextStyle(
                color: Color(0x66FFFFFF),
                fontSize: 11,
              ),
            ),
          ),
        ),

        if (_errorText.isNotEmpty) ...<Widget>[
          const SizedBox(height: 8),
          Text(
            _errorText,
            style: const TextStyle(
              color: Color(0xFFFF5252),
              fontSize: 10.5,
              height: 1.4,
            ),
          ),
        ],

        const SizedBox(height: 16),

        SizedBox(
          width: double.infinity,
          height: 42,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: (_generating || _saving) ? null : _generatePortrait,
              borderRadius: BorderRadius.circular(6),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  color: (_generating || _saving)
                      ? Colors.white.withOpacity(.05)
                      : _charAccent,
                ),
                child: _generating
                    ? _PortraitMeter(_progress)
                    : const Text(
                        '生成立绘',
                        style: TextStyle(
                          color: Colors.black,
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.0,
                        ),
                      ),
              ),
            ),
          ),
        ),

        if (_hasPendingChanges) ...<Widget>[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 42,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _charInkSoft,
                foregroundColor: _charText,
                disabledBackgroundColor: Colors.white.withOpacity(.03),
                side: BorderSide(color: Colors.white.withOpacity(.1)),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              onPressed: (_generating || _saving) ? null : _savePortrait,
              child: _saving
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.8,
                        color: _charText,
                      ),
                    )
                  : const Text(
                      '保存立绘',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.0,
                      ),
                    ),
            ),
          ),
        ],
      ],
    );
  }
}

class _VisualStyleChoice extends StatelessWidget {
  const _VisualStyleChoice({required this.label, required this.selected});

  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: selected ? Colors.white.withOpacity(.1) : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        border: selected ? Border.all(color: _charAccent.withOpacity(.5)) : null,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Text(
        label,
        style: TextStyle(
          color: selected ? _charAccent : _charMuted.withOpacity(.4),
          fontSize: 11.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
        ),
      ),
    );
  }
}

class _ProfileSoftAction extends StatelessWidget {
  const _ProfileSoftAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.loading = false,
    this.primary = false,
    this.greenPrimary = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool loading;
  final bool primary;
  final bool greenPrimary;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;

    return Material(
      color: greenPrimary
          ? (enabled ? _charAccent : Colors.white.withOpacity(.05))
          : primary
              ? (enabled ? Colors.white.withOpacity(.1) : Colors.white.withOpacity(.05))
              : (enabled ? Colors.white.withOpacity(.05) : Colors.transparent),
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          height: 40,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: (primary && enabled) ? Border.all(color: Colors.white.withOpacity(.15)) : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              if (loading)
                SizedBox.square(
                  dimension: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.7,
                    color: greenPrimary
                        ? Colors.black
                        : (primary
                            ? _charText
                            : _charMuted),
                  ),
                )
              else
                Icon(
                  icon,
                  size: 13,
                  color: greenPrimary
                      ? Colors.black
                      : (primary
                          ? _charText
                          : _charMuted),
                ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: greenPrimary
                        ? (enabled
                            ? Colors.black
                            : _charMuted)
                        : (primary
                            ? _charText
                            : (enabled
                                ? _charText
                                : _charMuted)),
                    fontSize: 11.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showNovelPortraitSheet(
  BuildContext context,
  NovelGameController controller, {
  NovelCharacter? character,
}) async {
  final target =
      character ?? controller.currentSpeakerCharacter ?? controller.protagonist;

  if (target == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('当前没有可编辑的角色')),
    );
    return;
  }

  final promptController = TextEditingController();

  var portraitUrl = target.portraitUrl;
  var avatarUrl = target.avatarUrl;

  var savedPortraitUrl = portraitUrl;
  var savedAvatarUrl = avatarUrl;

  Uint8List? localBytes;
  String localFilename = '';
  String localContentType = '';

  var generating = false;
  PortraitProgress progress = (label: '提交任务', percent: null);
  var saving = false;
  var errorText = '';

  bool hasPortrait() =>
      localBytes != null || portraitUrl.trim().isNotEmpty;

  bool hasPendingChanges() =>
      localBytes != null ||
      portraitUrl != savedPortraitUrl ||
      avatarUrl != savedAvatarUrl;

  try {
    await _showNovelArchivePage<void>(
      context,
      child: StatefulBuilder(
        builder: (pageContext, setState) {
          Future<void> pickLocalImage() async {
            if (generating || saving) return;

            final result = await FilePicker.pickFiles(
              type: FileType.image,
              allowMultiple: false,
              withData: true,
            );

            final file = result?.files.single;
            if (file == null || file.bytes == null) return;
            if (!pageContext.mounted) return;

            if (file.size > 12 * 1024 * 1024) {
              setState(() => errorText = '图片请控制在 12MB 以内');
              return;
            }

            setState(() {
              localBytes = file.bytes;
              localFilename = file.name;
              localContentType = _imageContentType(file.name);
              errorText = '';
            });
          }

          Future<void> generateImage() async {
            if (generating || saving) return;

            final prompt = promptController.text.trim();

            setState(() {
              generating = true;
              errorText = '';
            });

            try {
              final result = await controller.generatePortrait(
                character: target,
                prompt: prompt,
                onProgress: (value) {
                  if (pageContext.mounted) setState(() => progress = value);
                },
              );

              if (!pageContext.mounted) return;

              setState(() {
                portraitUrl = result.portraitUrl;
                avatarUrl = result.avatarUrl;
                localBytes = null;
                localFilename = '';
                localContentType = '';
              });
            } catch (error) {
              if (!pageContext.mounted) return;
              setState(() {
                errorText = error is NovelBackendException
                    ? error.message
                    : '生成立绘失败：$error';
              });
            } finally {
              if (pageContext.mounted) {
                setState(() => generating = false);
              }
            }
          }

          Future<void> saveImage() async {
            if (generating || saving || !hasPendingChanges()) return;

            final pageNavigator = Navigator.of(pageContext);

            if (!hasPortrait()) {
              setState(() => errorText = '请先上传或生成一张立绘');
              return;
            }

            setState(() {
              saving = true;
              errorText = '';
            });

            try {
              var finalPortrait = portraitUrl;
              var finalAvatar = avatarUrl;

              if (localBytes != null) {
                finalPortrait = await controller.uploadCharacterImage(
                  bytes: localBytes!,
                  filename:
                      localFilename.isEmpty ? 'portrait.jpg' : localFilename,
                  contentType: localContentType.isEmpty
                      ? 'image/jpeg'
                      : localContentType,
                );

                if (finalAvatar.trim().isEmpty ||
                    finalAvatar == target.avatarUrl) {
                  finalAvatar = finalPortrait;
                }
              }

              await controller.updateCharacterVisuals(
                character: target,
                portraitUrl: finalPortrait,
                avatarUrl: finalAvatar,
              );

              controller.clearMessages();

              if (!pageContext.mounted) return;

              setState(() {
                savedPortraitUrl = finalPortrait;
                savedAvatarUrl = finalAvatar;
                portraitUrl = finalPortrait;
                avatarUrl = finalAvatar;
                localBytes = null;
                localFilename = '';
                localContentType = '';
                saving = false;
              });

              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!pageNavigator.mounted) return;
                if (pageNavigator.canPop()) pageNavigator.pop();
              });
            } catch (error) {
              if (!pageContext.mounted) return;
              setState(() {
                saving = false;
                errorText = error is NovelBackendException
                    ? error.message
                    : '保存失败：$error';
              });
            }
          }

          Widget buildPreview() {
            if (localBytes != null) {
              return Image.memory(
                localBytes!,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.high,
              );
            }

            if (portraitUrl.trim().isNotEmpty) {
              return NovelArtwork(
                url: portraitUrl,
                fit: BoxFit.contain,
                fallbackText: '',
                fallbackIcon: Icons.person_outline_rounded,
              );
            }

            return Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: (generating || saving) ? null : pickLocalImage,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        Icons.add_photo_alternate_outlined,
                        size: 26,
                        color: _charMuted,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '点击上传',
                        style: TextStyle(
                          color: _charText,
                          fontSize: 11.6,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '或在下方生成新的立绘',
                        style: TextStyle(
                          color: _charMuted,
                          fontSize: 10.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          return _ArchivePageScaffold(
            title: '生成立绘',
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compact = !controller.desktopMode;
                final previewHeight = compact ? 240.0 : 340.0;

                return ListView(
                  padding: EdgeInsets.fromLTRB(
                    compact ? 16 : 28,
                    8,
                    compact ? 16 : 28,
                    40,
                  ),
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: SizedBox(
                            width: 34,
                            height: 34,
                            child: NovelArtwork(
                              url: target.avatarUrl.isNotEmpty
                                  ? target.avatarUrl
                                  : target.portraitUrl,
                              fit: BoxFit.cover,
                              fallbackText: '',
                              fallbackIcon: Icons.person_outline_rounded,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            target.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _charText,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          target.isMain ? '主角' : '角色',
                          style: TextStyle(
                            color: _charMuted,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 14),

                    Container(
                      height: previewHeight,
                      alignment: Alignment.bottomCenter,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(.04),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.white.withOpacity(.08)),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: <Widget>[
                          buildPreview(),

                          if (generating)
                            ColoredBox(
                              color: Colors.black.withOpacity(.55),
                              child: Center(child: _PortraitMeter(progress)),
                            ),

                          if (hasPortrait() && !generating)
                            Positioned(
                              top: 10,
                              right: 10,
                              child: Material(
                                color: Colors.black.withOpacity(.28),
                                shape: const CircleBorder(),
                                child: InkWell(
                                  onTap: saving ? null : pickLocalImage,
                                  customBorder: const CircleBorder(),
                                  child: SizedBox(
                                    width: 34,
                                    height: 34,
                                    child: Icon(
                                      Icons.photo_camera_back_outlined,
                                      size: 16,
                                      color: _charText.withOpacity(.88),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 18),

                    Row(
                      children: <Widget>[
                        const _VisualStyleChoice(
                          label: '动漫',
                          selected: true,
                        ),
                        const SizedBox(width: 8),
                        const _VisualStyleChoice(
                          label: '3D（已锁定）',
                          selected: false,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '只需填写想改的部分。本次修改仅用于立绘，不改写角色档案。',
                      style: TextStyle(
                        color: _charMuted,
                        fontSize: 10.2,
                      ),
                    ),

                    const SizedBox(height: 16),

                    Text(
                      '额外形象要求（可选）',
                      style: TextStyle(
                        color: _charMuted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),

                    Container(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(.04),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.white.withOpacity(.08)),
                      ),
                      child: TextField(
                        controller: promptController,
                        enabled: !generating && !saving,
                        minLines: 3,
                        maxLines: 5,
                        cursorColor: _charAccent,
                        style: const TextStyle(
                          color: _charText,
                          fontSize: 12.3,
                          height: 1.55,
                        ),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          hintText:
                              '留空沿用原貌，填写后优先采用，如长发、白衬衫、去掉眼镜',
                          hintStyle: TextStyle(
                            color: Color(0x66FFFFFF),
                            fontSize: 11.1,
                          ),
                        ),
                      ),
                    ),

                    if (errorText.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 9),
                      Text(
                        errorText,
                        style: const TextStyle(
                          color: Color(0xFFFF5252),
                          fontSize: 11,
                          height: 1.45,
                        ),
                      ),
                    ],

                    const SizedBox(height: 16),

                    Row(
                      children: <Widget>[
                        Expanded(
                          child: _ProfileSoftAction(
                            icon: Icons.auto_awesome_rounded,
                            label: generating ? progress.label : '生成立绘',
                            loading: generating,
                            greenPrimary: true,
                            onTap: (generating || saving)
                                ? null
                                : generateImage,
                          ),
                        ),
                        if (hasPendingChanges()) ...<Widget>[
                          const SizedBox(width: 8),
                          Expanded(
                            child: _ProfileSoftAction(
                              icon: Icons.check_rounded,
                              label: saving ? '保存中…' : '保存',
                              loading: saving,
                              primary: true,
                              onTap: (generating || saving)
                                  ? null
                                  : saveImage,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  } finally {
    await Future<void>.delayed(const Duration(milliseconds: 320));
    promptController.dispose();
  }
}

String _imageContentType(String filename) {
  final lower = filename.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.gif')) return 'image/gif';
  if (lower.endsWith('.heic') || lower.endsWith('.heif')) return 'image/heic';
  return 'image/jpeg';
}

/// Only the elapsed time ticks locally. The service owns all progress values.
class _PortraitMeter extends StatefulWidget {
  const _PortraitMeter(this.progress);
  final PortraitProgress progress;

  @override
  State<_PortraitMeter> createState() => _PortraitMeterState();
}

class _PortraitMeterState extends State<_PortraitMeter> {
  final _elapsed = Stopwatch()..start();
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    _elapsed.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final value = widget.progress.percent;
    final elapsed = _elapsed.elapsed;
    final time = '${elapsed.inMinutes}:${elapsed.inSeconds.remainder(60).toString().padLeft(2, '0')}';
    return SizedBox(
      width: 220,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text.rich(TextSpan(children: [
                TextSpan(text: widget.progress.label),
                if (value != null)
                  TextSpan(text: '   $value%', style: const TextStyle(color: _charAccent)),
                if (value != 100)
                  TextSpan(text: '   已用 $time', style: const TextStyle(color: _charTextSoft)),
              ]), style: const TextStyle(fontSize: 12, height: 1.2,
                  color: _charText, fontWeight: FontWeight.w600)),
            ),
            const SizedBox(height: 5),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                minHeight: 3,
                value: value == null ? null : value / 100,
                backgroundColor: Colors.white12,
                color: _charAccent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
