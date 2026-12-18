part of '../novel_sheets.dart';

// ============================================================================

const Color _characterHighStar = Color(0xFFE75B62);
const int _characterRecruitFragmentsRequired = 15;
const int _characterUpgradeFragmentsRequired = 10;
// 赛博绿极简暗黑：队伍 / 结缘 / 图鉴 / 伙伴养成页
// 页面入口 / 对外入口：
//   - NovelTeamTab
//
// 绿白“角色 / 人物档案”页已拆分到 novel_characters.dart。
// ============================================================================

/// 队伍、结缘、图鉴与伙伴养成页。
class NovelTeamTab extends StatelessWidget {
  const NovelTeamTab({
    super.key,
    required this.controller,
  });

  final NovelGameController controller;

  @override
  Widget build(BuildContext context) {
    return _NovelCharacterHub(
      controller: controller,
      embedded: true,
    );
  }
}

// ============================================================================
// 游戏化角色中心
// ============================================================================

const Color _characterInk = Color(0xFF171B22);
const Color _characterInkSoft = Color(0xFF242A33);
const Color _characterBlue = NovelPalette.accent;
const Color _characterBlueBright = NovelPalette.accent;
const Color _characterGold = NovelPalette.accent;
const Color _characterGoldSoft = NovelPalette.accentDeep;
const Color _characterText = Color(0xFFFFFFFF);
const Color _characterTextSoft = Color(0xFFE0E0E0);
const Color _characterTextMuted = Color(0x80FFFFFF);
const Color _characterLine = Color(0x15FFFFFF);


void _showCharacterFloatingNotice(BuildContext context, String message) {
  final text = message.trim();
  if (text.isEmpty) return;
  ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;

  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (overlayContext) => _CharacterFloatingNotice(
      message: text,
      onFinished: () {
        if (entry.mounted) entry.remove();
      },
    ),
  );
  overlay.insert(entry);
}

class _CharacterFloatingNotice extends StatefulWidget {
  const _CharacterFloatingNotice({
    required this.message,
    required this.onFinished,
  });

  final String message;
  final VoidCallback onFinished;

  @override
  State<_CharacterFloatingNotice> createState() => _CharacterFloatingNoticeState();
}

class _CharacterFloatingNoticeState extends State<_CharacterFloatingNotice>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<double> _lift;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _opacity = TweenSequence<double>(<TweenSequenceItem<double>>[
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 0, end: 1)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 18,
      ),
      TweenSequenceItem<double>(tween: ConstantTween<double>(1), weight: 52),
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 1, end: 0)
            .chain(CurveTween(curve: Curves.easeInCubic)),
        weight: 30,
      ),
    ]).animate(_controller);
    _lift = Tween<double>(begin: 10, end: -18).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) widget.onFinished();
    });
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color _noticeColor() {
    final text = widget.message;
    if (RegExp(r'失败|不足|错误|最多|无法|不存在').hasMatch(text)) {
      return _characterHighStar;
    }
    if (RegExp(r'已|成功|获得|领悟|更新').hasMatch(text)) {
      return _characterGold;
    }
    return _characterTextSoft;
  }

  @override
  Widget build(BuildContext context) {
    final color = _noticeColor();
    return Positioned(
      left: 24,
      right: 24,
      top: MediaQuery.paddingOf(context).top + 66,
      child: IgnorePointer(
        child: Material(
          type: MaterialType.transparency,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, child) => Transform.translate(
              offset: Offset(0, _lift.value),
              child: Opacity(opacity: _opacity.value, child: child),
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Text(
                  widget.message,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: color,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: .75,
                    height: 1.35,
                    decoration: TextDecoration.none,
                    decorationColor: Colors.transparent,
                    shadows: <Shadow>[
                      Shadow(color: Colors.black.withOpacity(.95), blurRadius: 10),
                      Shadow(color: color.withOpacity(.30), blurRadius: 8),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CharacterDialogBackdrop extends StatelessWidget {
  const _CharacterDialogBackdrop({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 3.8, sigmaY: 3.8),
      child: child,
    );
  }
}

// 透明叠加在立绘上的文字统一使用细描边，替代大面积深色遮罩。
const List<Shadow> _characterTextOutlineShadows = <Shadow>[
  Shadow(color: Color(0xF2000000), offset: Offset(-.9, 0), blurRadius: 1.2),
  Shadow(color: Color(0xF2000000), offset: Offset(.9, 0), blurRadius: 1.2),
  Shadow(color: Color(0xF2000000), offset: Offset(0, -.9), blurRadius: 1.2),
  Shadow(color: Color(0xF2000000), offset: Offset(0, .9), blurRadius: 1.2),
  Shadow(color: Color(0xB3000000), offset: Offset(0, 1.6), blurRadius: 3.4),
];

enum _CharacterViewportMode { portrait, landscape, desktop }

_CharacterViewportMode _characterViewportMode(
  BoxConstraints constraints,
  bool desktopMode,
) {
  final width = constraints.maxWidth;
  final height = constraints.maxHeight;

  // 真正的手机横屏优先于 desktopMode。这样 iPhone 横过来时不会误套 PC。
  final phoneLandscape =
      width > height && height <= 540 && width <= 1100;
  if (phoneLandscape) return _CharacterViewportMode.landscape;

  // 竖屏手机也直接按实际画布识别，保证旋转回来后恢复竖屏布局。
  final phonePortrait = height >= width && width <= 640;
  if (phonePortrait) return _CharacterViewportMode.portrait;

  if (desktopMode) return _CharacterViewportMode.desktop;
  return width > height
      ? _CharacterViewportMode.landscape
      : _CharacterViewportMode.portrait;
}

class _CharacterGameBackdrop extends StatelessWidget {
  const _CharacterGameBackdrop({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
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
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Positioned(
            left: 24,
            right: 24,
            top: 0,
            height: 1,
            child: ColoredBox(color: _characterLine),
          ),
          child,
        ],
      ),
    );
  }
}

class _NovelCharacterHub extends StatefulWidget {
  const _NovelCharacterHub({
    required this.controller,
    this.embedded = false,
    this.focusCharacterKey = '',
    this.focusRequestId = 0,
  });

  final NovelGameController controller;
  final bool embedded;
  final String focusCharacterKey;
  final int focusRequestId;

  @override
  State<_NovelCharacterHub> createState() => _NovelCharacterHubState();
}

class _NovelCharacterHubState extends State<_NovelCharacterHub> {
  int tab = 0; // 0 角色主页 / 1 图鉴
  bool loading = true;
  bool showingSummon = false;
  bool isDrawing = false; 
  String selectedCharacterKey = '';
  List<_CharacterDrawResult> lastDrawResults = <_CharacterDrawResult>[];

  // 角色主页的大立绘使用 1280px CDN 版本；左侧 140px 头像与它不是同一个
  // ImageProvider key。进入页面后主动预热常用大图，切换角色时才能直接命中缓存。
  final Set<String> _heroPortraitPrecacheStarted = <String>{};
  static const int _heroPortraitPrecacheLimit = 6;

  @override
  void initState() {
    super.initState();
    selectedCharacterKey = widget.focusCharacterKey.trim();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_refresh());
    });
  }

  @override
  void didUpdateWidget(covariant _NovelCharacterHub oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changed = widget.focusRequestId != oldWidget.focusRequestId ||
        widget.focusCharacterKey != oldWidget.focusCharacterKey;
    if (!changed || widget.focusCharacterKey.trim().isEmpty) return;
    setState(() {
      selectedCharacterKey = widget.focusCharacterKey.trim();
      showingSummon = false;
    });
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() => loading = true);
    try {
      await widget.controller.refreshNovelCharacterRoster(notify: false);
      await widget.controller.refreshCharacterStatus(notify: false);
    } catch (error) {
      if (mounted) {
        _message(
          error is NovelBackendException
              ? error.message
              : '角色数据加载失败：$error',
        );
      }
    } finally {
      if (mounted) {
        setState(() => loading = false);
        // 先让角色页完成这一帧，再在后台预热大立绘；不阻塞页面进入。
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_precacheOwnedHeroPortraits());
        });
      }
    }
  }

  String _heroPortraitSource(NovelCharacter character) {
    final portrait = character.portraitUrl.trim();
    if (portrait.isNotEmpty) return portrait;
    return character.avatarUrl.trim();
  }

  String _heroPortraitResolvedUrl(NovelCharacter character) {
    final source = _heroPortraitSource(character);
    if (source.isEmpty || source.startsWith('data:image/')) return '';
    // 必须与 _CharacterHeroStage 中 NovelArtwork 的 URL 完全一致，
    // precacheImage 才能复用同一个网络图片缓存条目。
    return CdnUtil.resize(source, width: 1280).trim();
  }

  Future<void> _precacheHeroPortrait(NovelCharacter character) async {
    if (!mounted) return;
    final resolved = _heroPortraitResolvedUrl(character);
    if (resolved.isEmpty || !_heroPortraitPrecacheStarted.add(resolved)) return;

    final ImageProvider<Object> provider =
        resolved.startsWith('http://') || resolved.startsWith('https://')
            ? NetworkImage(resolved)
            : AssetImage(resolved);
    try {
      await precacheImage(provider, context);
    } catch (_) {
      // 失败后允许下次点击再次尝试；正式 NovelArtwork 仍会按原逻辑加载/fallback。
      _heroPortraitPrecacheStarted.remove(resolved);
    }
  }

  Future<void> _precacheOwnedHeroPortraits() async {
    if (!mounted) return;
    final all = widget.controller.scenario?.characters.values
            .where((character) => !character.isMain && _isOwned(character))
            .toList(growable: false) ??
        const <NovelCharacter>[];
    if (all.isEmpty) return;

    // 优先当前选中的角色，然后按角色栏顺序预热其余角色。
    final ordered = <NovelCharacter>[];
    final selectedKey = selectedCharacterKey.trim();
    if (selectedKey.isNotEmpty) {
      for (final character in all) {
        if (_keyOf(character) == selectedKey) {
          ordered.add(character);
          break;
        }
      }
    }
    for (final character in all) {
      if (!ordered.contains(character)) ordered.add(character);
    }

    // 大图解码后的内存占用远高于 140px 头像，因此只预热最常用的一小批，
    // 并以 2 张一组加载，避免进入角色页时瞬间抢满带宽/解码线程。
    final targets = ordered.take(_heroPortraitPrecacheLimit).toList(growable: false);
    for (var i = 0; i < targets.length && mounted; i += 2) {
      final end = (i + 2).clamp(0, targets.length).toInt();
      await Future.wait(
        targets.sublist(i, end).map(_precacheHeroPortrait),
      );
    }
  }

  String _keyOf(NovelCharacter character) => character.id.trim().isNotEmpty
      ? character.id.trim()
      : character.name.trim();

  bool _asBool(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    return const <String>{'1', 'true', 'yes', 'on'}
        .contains(value?.toString().trim().toLowerCase());
  }

  int _asInt(dynamic value, [int fallback = 0]) {
    if (value is int) return value;
    if (value is num) return value.round();
    return int.tryParse(value?.toString() ?? '') ?? fallback;
  }

  bool _isOwned(NovelCharacter character) {
    if (character.isMain) return true;
    final id = character.id.trim();
    if (id.isNotEmpty) {
      final roster = widget.controller.novelCharacterRosterEntry(id);
      if (roster.isNotEmpty) return boolValue(roster['owned']);
    }
    final explicit = character.status['owned'] ??
        character.status['is_owned'] ??
        character.persona['owned'] ??
        character.persona['is_owned'];
    return _asBool(explicit);
  }

  bool _isRecruitable(NovelCharacter character) {
    if (character.isMain) return false;
    final explicit = character.status['recruitable'] ??
        character.persona['recruitable'];
    return explicit == null || _asBool(explicit);
  }

  int _fragmentsOf(NovelCharacter character) {
    final id = character.id.trim();
    if (id.isNotEmpty) {
      final roster = widget.controller.novelCharacterRosterEntry(id);
      if (roster.isNotEmpty) {
        return intValue(roster['fragments']).clamp(0, 9999).toInt();
      }
    }
    return _asInt(
      character.status['fragments'] ?? character.status['character_fragments'],
    ).clamp(0, 9999).toInt();
  }

  int _starOf(NovelCharacter character) {
    if (character.isMain) return 0;
    final id = character.id.trim();
    if (id.isNotEmpty) {
      final roster = widget.controller.novelCharacterRosterEntry(id);
      if (roster.isNotEmpty) {
        return intValue(roster['star']).clamp(0, 10).toInt();
      }
    }
    return _asInt(
      character.status['star'] ?? character.status['stars'],
      0,
    ).clamp(0, 10).toInt();
  }

  String _summaryOf(NovelCharacter character) {
    final values = <dynamic>[
      character.status['description'],
      character.persona['description'],
      character.status['background'],
      character.persona['background'],
      character.status['personality'],
      character.persona['personality'],
    ];
    for (final value in values) {
      final text = stringValue(value).trim();
      if (text.isNotEmpty) return text;
    }
    return '更多故事，将在与你的相遇中逐渐解锁。';
  }

  void _message(String text) {
    _showCharacterFloatingNotice(context, text);
  }

  void _selectHero(NovelCharacter character) {
    // 正常情况下页面进入后已经预热；若用户点到预热批次之外的角色，
    // 这里也立即启动同一个 1280px 请求，不等待任何业务接口。
    unawaited(_precacheHeroPortrait(character));
    setState(() {
      selectedCharacterKey = _keyOf(character);
      showingSummon = false;
    });
  }

  void _openSummon() {
    setState(() {
      tab = 0;
      showingSummon = true;
    });
  }

  Future<void> _syncCharacterRosterAfterDraw() async {
    if (!mounted) return;
    try {
      // 合成/自动获得由后端决定。抽取完成后只重新读取权威 roster/status，
      // 不在 Flutter 端用碎片数量自行推断 owned，避免前后端阈值漂移。
      await widget.controller.refreshNovelCharacterRoster(notify: false);
      await widget.controller.refreshCharacterStatus(notify: false);
    } catch (error) {
      if (mounted) {
        _message(
          error is NovelBackendException
              ? error.message
              : '角色状态同步失败：$error',
        );
      }
      return;
    }
    if (!mounted) return;
    setState(() {});
    unawaited(_precacheOwnedHeroPortraits());
  }

  Future<void> _draw(List<NovelCharacter> characters, int count) async {
    final flowers = widget.controller.novelCharacterFlowers;
    if (flowers < count) {
      _message('鲜花不足，还需要 ${count - flowers} 朵');
      return;
    }

    final candidates = characters
        .where((character) => !character.isMain && _isRecruitable(character))
        .toList();
    if (candidates.isEmpty) {
      _message('暂无可结缘角色');
      return;
    }

    // 弹出独立的沉浸式结缘动画窗口
    final results = await showGeneralDialog<List<_CharacterDrawResult>>(
      context: context,
      barrierDismissible: false,
      barrierColor: const Color(0xEE171B22),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, _, __) {
        return _SummonProcessModal(
          controller: widget.controller,
          candidates: candidates,
          count: count,
        );
      },
    );

    if (results != null && results.isNotEmpty && mounted) {
      setState(() => lastDrawResults = results);
      await _syncCharacterRosterAfterDraw();
      if (!mounted) return;
      for (final result in results.where((item) => item.newlyOwned)) {
        final characterId = result.character.id.trim();
        if (characterId.isEmpty) continue;
        try {
          final payload =
              await widget.controller.drawNovelCompanionSkill(characterId);
          final skill = asJsonMap(payload['drawn_skill']);
          if (skill.isNotEmpty && mounted) {
            await _nameInitialCompanionSkill(result.character, skill);
          }
        } catch (error) {
          if (mounted) {
            _message(error is NovelBackendException
                ? error.message
                : '初始技能生成失败：$error');
          }
        }
      }
    }
  }

  Future<void> _nameInitialCompanionSkill(
    NovelCharacter character,
    JsonMap skill,
  ) async {
    var draftName = '';
    while (mounted) {
      final canDiscard = _canDiscardCompanionSkill(
        widget.controller,
        character.id,
        skill,
      );
      var latestDraft = draftName;
      final name = await _showCompanionSkillNamingDialog(
        context,
        skill,
        title: '${character.name}获得新技能',
        initialName: draftName,
        allowDiscard: canDiscard,
        onDraftChanged: (value) => latestDraft = value,
        confirmLabel: '命名并领悟',
      );
      draftName = latestDraft;
      if (name == null || !mounted) return;

      if (name == _companionSkillDiscardToken) {
        if (!_canDiscardCompanionSkill(widget.controller, character.id, skill)) {
          _message('首个援战技能必须保留，学习其他技能后才可舍弃');
          continue;
        }
        final skillName = stringValue(skill['name'], '该技能');
        final confirmed = await _confirmDiscardCompanionSkill(context, skillName);
        if (!mounted) return;
        if (confirmed != true) {
          // 用户只是从“确认舍弃”返回：继续编辑刚才输入的草稿名。
          continue;
        }
        try {
          await widget.controller.renameNovelCompanionSkill(
            characterInstanceId: character.id,
            skillId: stringValue(skill['id']),
            name: _companionSkillDiscardToken,
          );
          if (mounted) _message('已舍弃技能「$skillName」');
        } catch (error) {
          if (mounted) {
            _message(
              error is NovelBackendException ? error.message : '舍弃技能失败：$error',
            );
          }
        }
        return;
      }

      final clean = name.trim();
      if (clean.isEmpty) continue;
      if (_companionSkillNameExists(
        widget.controller,
        character.id,
        clean,
        excludeSkillId: stringValue(skill['id']),
      )) {
        draftName = clean;
        _message('技能名称已存在，请修改后重新提交');
        continue;
      }
      final finalizeResult = await _finalizeCompanionSkillWithPreview(
        context: context,
        controller: widget.controller,
        character: character,
        skill: skill,
        name: clean,
      );
      if (!mounted) return;
      if (finalizeResult == _CompanionSkillFinalizeResult.renameRequired) {
        draftName = clean;
        _message('技能名称已存在，请修改后重新提交');
        continue;
      }
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final source =
            widget.controller.scenario?.characters.values.toList() ??
                <NovelCharacter>[];
        final npcs = source.where((character) => !character.isMain).toList()
          ..sort((a, b) => b.affection.compareTo(a.affection));
        final allCharacters = npcs;

        final ownedCharacters = allCharacters.where(_isOwned).toList();
        ownedCharacters.sort((a, b) {
          final ak = _keyOf(a);
          final bk = _keyOf(b);
          final ad = widget.controller.isNovelCompanionDeployed(ak);
          final bd = widget.controller.isNovelCompanionDeployed(bk);
          if (ad && !bd) return -1;
          if (bd && !ad) return 1;
          return 0;
        });

        NovelCharacter? selected;
        for (final character in allCharacters) {
          if (_keyOf(character) == selectedCharacterKey) {
            selected = character;
            break;
          }
        }

        final archiveVisible = tab == 1;
        final activeSection = showingSummon
            ? 'summon'
            : (archiveVisible ? 'archive' : 'characters');
        final firstOwnedNpc =
            ownedCharacters.isEmpty ? null : ownedCharacters.first;
        final hero = selected != null && _isOwned(selected!)
            ? selected
            : firstOwnedNpc;
        // 第一次进入角色页时 roster 是异步读取的。此时星级是“未知”，不是 0。
        // 在权威 roster 完成前显示加载态，避免先画 0 星再跳到真实星级。
        final waitingForRoster =
            loading && !widget.controller.hasLoadedNovelCharacterRoster;

        Widget buildBody(_CharacterViewportMode mode) {
          final desktop = mode == _CharacterViewportMode.desktop;
          final landscape = mode == _CharacterViewportMode.landscape;

          return Column(
            children: <Widget>[
              _CharacterGameHeader(
                flowers: widget.controller.novelCharacterFlowers,
                activeSection: activeSection,
                dense: landscape,
                onCharacters: () => setState(() {
                  tab = 0;
                  showingSummon = false;
                }),
                onArchive: () => setState(() {
                  tab = 1;
                  showingSummon = false;
                }),
                onSummon: _openSummon,
                onClose: widget.embedded
                    ? null
                    : () => Navigator.of(context).pop(),
              ),
              Expanded(
                child: showingSummon
                    ? _CharacterSummonView(
                        characters: allCharacters,
                        desktopMode: desktop,
                        landscapeMode: landscape,
                        flowers: widget.controller.novelCharacterFlowers,
                        results: lastDrawResults,
                        isDrawing: isDrawing,
                        isOwned: _isOwned,
                        fragmentsOf: _fragmentsOf,
                        onDrawOne: () => _draw(allCharacters, 1),
                        onDrawFive: () => _draw(allCharacters, 5),
                      )
                    : waitingForRoster
                        ? _CharacterEmptyTeamState(
                            loading: true,
                            onSummon: _openSummon,
                          )
                        : tab == 0 && hero != null
                            ? _CharacterHeroStage(
                                controller: widget.controller,
                                character: hero,
                                characters: ownedCharacters,
                                star: _starOf(hero),
                                fragments: _fragmentsOf(hero),
                                onSelect: _selectHero,
                              )
                            : tab == 0
                                ? _CharacterEmptyTeamState(
                                    loading: false,
                                    onSummon: _openSummon,
                                  )
                                : _CharacterGridPage(
                                    desktopMode: desktop,
                                    landscapeMode: landscape,
                                    characters: allCharacters,
                                    loading: false,
                                    isOwned: _isOwned,
                                    fragmentsOf: _fragmentsOf,
                                    starOf: _starOf,
                                  ),
              ),
            ],
          );
        }

        return _CharacterGameBackdrop(
          child: SafeArea(
            bottom: false,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final mode = _characterViewportMode(
                  constraints,
                  widget.controller.desktopMode,
                );

                switch (mode) {
                  case _CharacterViewportMode.desktop:
                    return Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1280),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: buildBody(mode),
                        ),
                      ),
                    );
                  case _CharacterViewportMode.landscape:
                    // 手机横屏：独立画布。横向空间全部使用，纵向间距单独收紧。
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(10, 2, 10, 2),
                      child: buildBody(mode),
                    );
                  case _CharacterViewportMode.portrait:
                    // 手机竖屏：保留原来的窄屏结构，不被横屏布局影响。
                    return Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(10, 4, 12, 4),
                          child: buildBody(mode),
                        ),
                      ),
                    );
                }
              },
            ),
          ),
        );
      },
    );
  }
}

class _CharacterEmptyTeamState extends StatelessWidget {
  const _CharacterEmptyTeamState({
    required this.loading,
    required this.onSummon,
  });

  final bool loading;
  final VoidCallback onSummon;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(
        child: Text(
          '正在整理队伍资料…',
          style: TextStyle(
            color: _characterTextMuted,
            fontSize: 10.5,
            letterSpacing: .8,
          ),
        ),
      );
    }

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            Icons.local_florist_outlined,
            size: 32,
            color: _characterGoldSoft.withOpacity(.82),
          ),
          const SizedBox(height: 12),
          const Text(
            '还没有结缘角色',
            style: TextStyle(
              color: _characterText,
              fontSize: 15,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            '前往结缘，遇见可以加入队伍的角色',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _characterTextMuted,
              fontSize: 10.5,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 15),
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onSummon,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: const <Widget>[
                    Text(
                      '前往结缘',
                      style: TextStyle(
                        color: _characterGoldSoft,
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.1,
                      ),
                    ),
                    SizedBox(width: 6),
                    Icon(
                      Icons.arrow_forward,
                      size: 14,
                      color: _characterGoldSoft,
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
}

class _CharacterGameHeader extends StatelessWidget {
  const _CharacterGameHeader({
    required this.flowers,
    required this.activeSection,
    required this.onCharacters,
    required this.onArchive,
    required this.onSummon,
    this.onClose,
    this.dense = false,
  });

  final int flowers;
  final String activeSection;
  final VoidCallback onCharacters;
  final VoidCallback onArchive;
  final VoidCallback onSummon;
  final VoidCallback? onClose;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final gap = dense ? 12.0 : 18.0;
    return SizedBox(
      height: dense ? 48 : 56,
      child: Row(
        children: <Widget>[
          Expanded(
            child: Row(
              children: <Widget>[
                _CharacterHeaderNavAction(
                  label: '角色',
                  selected: activeSection == 'characters',
                  dense: dense,
                  onTap: onCharacters,
                ),
                SizedBox(width: gap),
                _CharacterHeaderNavAction(
                  label: '图鉴',
                  selected: activeSection == 'archive',
                  dense: dense,
                  onTap: onArchive,
                ),
                SizedBox(width: gap),
                _CharacterHeaderNavAction(
                  label: '结缘',
                  selected: activeSection == 'summon',
                  dense: dense,
                  featured: true,
                  icon: Icons.local_florist_outlined,
                  onTap: onSummon,
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: dense ? 2 : 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SizedBox(
                  width: dense ? 19 : 23,
                  height: dense ? 19 : 23,
                  child: Image.asset(
                    'assets/images/gift.webp',
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.local_florist_outlined,
                      size: 18,
                      color: _characterGold,
                    ),
                  ),
                ),
                SizedBox(width: dense ? 5 : 8),
                Text(
                  '$flowers',
                  style: TextStyle(
                    color: _characterText,
                    fontSize: dense ? 10.5 : 11.5,
                    fontWeight: FontWeight.w700,
                    shadows: _characterTextOutlineShadows,
                  ),
                ),
              ],
            ),
          ),
          if (onClose != null) ...<Widget>[
            SizedBox(width: dense ? 7 : 12),
            IconButton(
              onPressed: onClose,
              padding: EdgeInsets.zero,
              splashRadius: 18,
              constraints: BoxConstraints.tightFor(
                width: dense ? 28 : 32,
                height: dense ? 28 : 32,
              ),
              icon: Icon(
                Icons.close,
                size: dense ? 16 : 18,
                color: _characterTextSoft,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CharacterHeaderNavAction extends StatelessWidget {
  const _CharacterHeaderNavAction({
    required this.label,
    required this.selected,
    required this.dense,
    required this.onTap,
    this.featured = false,
    this.icon,
  });

  final String label;
  final bool selected;
  final bool dense;
  final bool featured;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final selectedColor = _characterGold;
    final idleColor = _characterTextMuted;
    final color = selected ? selectedColor : idleColor;

    // 顶部导航不使用 InkWell，避免手机按下时出现方形白色遮罩。
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        height: dense ? 34 : 42,
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (icon != null) ...<Widget>[
                    Icon(icon, size: dense ? 12 : 14, color: color),
                    SizedBox(width: dense ? 4 : 5),
                  ],
                  Text(
                    label,
                    style: TextStyle(
                      color: color,
                      fontSize: dense ? 11 : 12.5,
                      fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
                      letterSpacing: selected ? 1.25 : 1.0,
                      shadows: _characterTextOutlineShadows,
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              Positioned(
                left: 4,
                right: 4,
                bottom: 2,
                child: Container(
                  height: 2,
                  color: selectedColor.withOpacity(.92),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CharacterGridPage extends StatelessWidget {
  const _CharacterGridPage({
    required this.characters,
    required this.loading,
    required this.isOwned,
    required this.fragmentsOf,
    required this.starOf,
    required this.desktopMode,
    this.landscapeMode = false,
  });

  final List<NovelCharacter> characters;
  final bool loading;
  final bool Function(NovelCharacter) isOwned;
  final int Function(NovelCharacter) fragmentsOf;
  final int Function(NovelCharacter) starOf;
  final bool desktopMode;
  final bool landscapeMode;

  @override
  Widget build(BuildContext context) {
    if (characters.isEmpty) {
      return Center(
        child: Text(
          loading
              ? '正在整理角色资料…'
              : '还没有获得角色',
          style: const TextStyle(
            color: _characterTextMuted,
            fontSize: 10.5,
            letterSpacing: .8,
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        // 模式决定密度；尺寸只在当前模式内部决定具体列数。
        final count = desktopMode
            ? (constraints.maxWidth >= 1260
                ? 7
                : constraints.maxWidth >= 980
                    ? 6
                    : 5)
            : landscapeMode
                ? (constraints.maxWidth >= 820
                    ? 7
                    : constraints.maxWidth >= 680
                        ? 6
                        : 5)
                : (constraints.maxWidth >= 420 ? 4 : 3);
        return GridView.builder(
          padding: EdgeInsets.fromLTRB(
            desktopMode ? 6 : 2,
            2,
            desktopMode ? 6 : 2,
            desktopMode ? 34 : 28,
          ),
          physics: const BouncingScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: count,
            crossAxisSpacing: desktopMode ? 14 : (landscapeMode ? 10 : 8),
            mainAxisSpacing: desktopMode ? 14 : (landscapeMode ? 10 : 9),
            childAspectRatio: desktopMode ? .69 : (landscapeMode ? .76 : .65), 
          ),
          itemCount: characters.length,
          itemBuilder: (context, index) {
            final character = characters[index];
            return _CharacterGameCard(
              character: character,
              owned: isOwned(character),
              fragments: fragmentsOf(character),
              star: starOf(character),
            );
          },
        );
      },
    );
  }
}

class _CharacterArchiveStars extends StatelessWidget {
  const _CharacterArchiveStars({
    required this.star,
    this.compact = false,
  });

  final int star;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final safeStar = star.clamp(0, 10).toInt();
    final secondStage = safeStar > 5;
    final visibleStars = secondStage ? safeStar - 5 : safeStar;
    final activeColor = secondStage ? _characterHighStar : _characterGold;
    final inactiveColor = secondStage
        ? _characterHighStar.withOpacity(.18)
        : _characterGoldSoft.withOpacity(.25);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List<Widget>.generate(5, (index) {
        return Padding(
          padding: EdgeInsets.only(right: compact ? 1 : 3),
          child: Icon(
            Icons.star_rounded,
            size: compact ? 10 : 13,
            color: index < visibleStars ? activeColor : inactiveColor,
          ),
        );
      }),
    );
  }
}

class _CharacterGameCard extends StatelessWidget {
  const _CharacterGameCard({
    required this.character,
    required this.owned,
    required this.fragments,
    required this.star,
  });

  final NovelCharacter character;
  final bool owned;
  final int fragments;
  final int star;

  @override
  Widget build(BuildContext context) {
    final fallbackAsset = character.gender.trim() == '女'
        ? 'assets/images/portrait_female.png'
        : 'assets/images/portrait_male.png';
    final imageUrl = character.avatarUrl.trim().isNotEmpty
        ? character.avatarUrl
        : character.portraitUrl;
        
    return Container(
        decoration: BoxDecoration(
            color: Colors.white.withOpacity(.035),
            borderRadius: BorderRadius.zero,
            border: Border.all(
              color: _characterLine,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              ColorFiltered(
                colorFilter: const ColorFilter.matrix(<double>[
                        1, 0, 0, 0, 0,
                        0, 1, 0, 0, 0,
                        0, 0, 1, 0, 0,
                        0, 0, 0, 1, 0,
                      ]),
                child: NovelArtwork(
                  url: CdnUtil.resize(imageUrl, width: 420),
                  assetCandidates: <String>[
                    fallbackAsset,
                    'assets/images/portrait_female.png',
                    'assets/images/portrait_male.png',
                  ],
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                  fallbackText: '',
                  fallbackIcon: Icons.person_outline_rounded,
                ),
              ),
              const Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 60,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[
                        Colors.transparent,
                        Color(0xD9171B22),
                        Color(0xFF171B22),
                      ],
                      stops: <double>[0, .4, 1],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 8,
                top: 8,
                child: Text(
                  owned
                      ? '已拥有'
                      : '碎片 $fragments/$_characterRecruitFragmentsRequired',
                  style: TextStyle(
                    color: owned ? _characterGold : _characterTextSoft,
                    fontSize: 7.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: owned ? .8 : .45,
                    shadows: _characterTextOutlineShadows,
                  ),
                ),
              ),
              Positioned(
                left: 10,
                right: 10,
                bottom: 8, 
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      character.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _characterText,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: .6,
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (owned)
                      _CharacterArchiveStars(star: star, compact: true)
                    else
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: (fragments / _characterRecruitFragmentsRequired)
                              .clamp(0.0, 1.0)
                              .toDouble(),
                          minHeight: 2.5,
                          backgroundColor: Colors.white.withOpacity(.10),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            _characterBlueBright.withOpacity(.82),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
  }
}

// ============================================================================
// 结缘抽卡及沉浸式动画全集
// ============================================================================
class _CharacterDrawResult {
  const _CharacterDrawResult({
    required this.character,
    required this.fragments,
    required this.direct,
    required this.newlyOwned,
    required this.duplicate,
  });

  final NovelCharacter character;
  final int fragments;
  final bool direct;
  final bool newlyOwned;
  final bool duplicate;
}

class _CharacterSummonView extends StatelessWidget {
  const _CharacterSummonView({
    required this.characters,
    required this.desktopMode,
    this.landscapeMode = false,
    required this.flowers,
    required this.results,
    required this.isDrawing,
    required this.isOwned,
    required this.fragmentsOf,
    required this.onDrawOne,
    required this.onDrawFive,
  });

  final List<NovelCharacter> characters;
  final bool desktopMode;
  final bool landscapeMode;
  final int flowers;
  final List<_CharacterDrawResult> results;
  final bool isDrawing;
  final bool Function(NovelCharacter) isOwned;
  final int Function(NovelCharacter) fragmentsOf;
  final VoidCallback onDrawOne;
  final VoidCallback onDrawFive;

  Widget _buildBannerPortrait(NovelCharacter character, double width, double opacity, Alignment alignment) {
    final fallbackAsset = character.gender.trim() == '男' ? 'assets/images/portrait_male.png' : 'assets/images/portrait_female.png';
    final imageUrl = character.portraitUrl.isNotEmpty ? character.portraitUrl : character.avatarUrl;

    return Align(
      alignment: alignment,
      child: Opacity(
        opacity: opacity,
        child: SizedBox(
          width: width,
          height: double.infinity,
          // 直接让 PNG 立绘自身的 alpha 在底部淡出，而不是再叠一层有色遮罩。
          // 这样透明区域不会把页面背景染蓝，也不会出现矩形渐变边界。
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (Rect bounds) {
              return const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  Colors.white,
                  Colors.white,
                  Color(0xD9FFFFFF),
                  Colors.transparent,
                ],
                stops: <double>[0, .68, .86, 1],
              ).createShader(bounds);
            },
            child: NovelArtwork(
              url: CdnUtil.resize(imageUrl, width: width.toInt() * 2),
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
    );
  }

  Widget _buildSummonButton({required String label, required int cost, required bool enabled, required VoidCallback onTap, required bool primary}) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.zero,
        child: Container(
          width: 150,
          height: 48,
          decoration: BoxDecoration(
            color: !enabled
                ? Colors.white.withOpacity(.04)
                : primary
                    ? _characterGold
                    : Colors.white.withOpacity(.08),
            borderRadius: BorderRadius.zero,
            border: Border.all(
              color: primary && enabled ? _characterGold : _characterLine,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(label, style: TextStyle(color: enabled ? (primary ? Colors.black : _characterText) : _characterTextMuted, fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 1.5)),
              const SizedBox(width: 8),
              Opacity(
                opacity: enabled ? 1.0 : 0.4,
                child: Image.asset('assets/images/gift.webp', width: 18, height: 18, fit: BoxFit.contain, errorBuilder: (_, __, ___) => Icon(Icons.local_florist_rounded, size: 16, color: enabled ? _characterGold : _characterTextMuted)),
              ),
              const SizedBox(width: 4),
              Text('$cost', style: TextStyle(color: enabled ? (primary ? Colors.black : _characterGold) : _characterTextMuted, fontSize: 14, fontWeight: FontWeight.w900)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final candidates = characters.where((character) => !character.isMain).toList();
    final topCharacters = candidates.take(3).toList();
    final screen = MediaQuery.sizeOf(context);
    final bannerHeight = screen.height *
        (desktopMode ? .64 : (landscapeMode ? .82 : .49));
    final sidePortraitWidth = desktopMode ? 300.0 : (landscapeMode ? 150.0 : 185.0);
    final heroPortraitWidth = desktopMode ? 420.0 : (landscapeMode ? 235.0 : 270.0);
    final actionBottom = desktopMode
        ? screen.height * .09
        : (landscapeMode ? 6.0 : screen.height * .08);

    return Stack(
      fit: StackFit.expand,
      children: [
        if (topCharacters.isNotEmpty)
          Positioned(
            top: 0, left: 0, right: 0, height: bannerHeight,
            child: Stack(
              children: [
                if (topCharacters.length >= 2) _buildBannerPortrait(topCharacters[1], sidePortraitWidth, desktopMode ? .52 : .38, const Alignment(-0.9, 1.0)),
                if (topCharacters.length >= 3) _buildBannerPortrait(topCharacters[2], sidePortraitWidth, desktopMode ? .52 : .38, const Alignment(0.9, 1.0)),
                _buildBannerPortrait(topCharacters[0], heroPortraitWidth, 1.0, const Alignment(0.0, 1.0)),
              ],
            ),
          ),
        Positioned(
          left: 0, right: 0, bottom: actionBottom,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '寻 访 角 色',
                style: TextStyle(
                  color: _characterText,
                  fontSize: desktopMode ? 30 : (landscapeMode ? 17 : 21),
                  fontWeight: FontWeight.w900,
                  letterSpacing: desktopMode ? 7 : (landscapeMode ? 3.2 : 4.5),
                  shadows: const [Shadow(color: Colors.black87, blurRadius: 10)],
                ),
              ),
              SizedBox(height: desktopMode ? 14 : (landscapeMode ? 4 : 9)),
              const Text(
                '消耗鲜花寻访，获取完整角色或角色碎片',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _characterTextSoft,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.0,
                  shadows: <Shadow>[
                    Shadow(color: Colors.black87, blurRadius: 8),
                  ],
                ),
              ),
              SizedBox(height: desktopMode ? 32 : (landscapeMode ? 8 : 20)),
              Wrap(
                spacing: desktopMode ? 20 : 10,
                runSpacing: 12,
                alignment: WrapAlignment.center,
                children: [
                  _buildSummonButton(label: '寻访 1 次', cost: 1, enabled: flowers >= 1 && candidates.isNotEmpty, onTap: onDrawOne, primary: false),
                  _buildSummonButton(label: '寻访 5 次', cost: 5, enabled: flowers >= 5 && candidates.isNotEmpty, onTap: onDrawFive, primary: true),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SummonProcessModal extends StatefulWidget {
  const _SummonProcessModal({required this.controller, required this.candidates, required this.count});
  final NovelGameController controller;
  final List<NovelCharacter> candidates;
  final int count;
  @override
  State<_SummonProcessModal> createState() => _SummonProcessModalState();
}

class _SummonProcessModalState extends State<_SummonProcessModal> {
  bool _loading = true;
  String _error = '';
  List<_CharacterDrawResult> _results = [];

  @override
  void initState() {
    super.initState();
    _doDraw();
  }

  Future<void> _doDraw() async {
    final startedAt = DateTime.now();
    try {
      final payload = await widget.controller.drawNovelCharacters(widget.count);
      final results = <_CharacterDrawResult>[];
      for (final raw in asJsonList(payload['results'])) {
        final item = asJsonMap(raw);
        final id = stringValue(item['character_instance_id'] ?? item['character_id']).trim();
        final name = stringValue(item['character_name']).trim();
        NovelCharacter? matched;
        for (final character in widget.candidates) {
          if ((id.isNotEmpty && character.id == id) || (name.isNotEmpty && character.name == name)) {
            matched = character;
            break;
          }
        }
        if (matched == null) continue;
        results.add(_CharacterDrawResult(character: matched, fragments: intValue(item['fragments_gained']), direct: boolValue(item['direct']), newlyOwned: boolValue(item['newly_owned']), duplicate: boolValue(item['duplicate'])));
      }
      final elapsed = DateTime.now().difference(startedAt);
      if (elapsed < const Duration(milliseconds: 1800)) {
        await Future<void>.delayed(const Duration(milliseconds: 1800) - elapsed);
      }
      if (mounted) setState(() { _results = results; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e is NovelBackendException ? e.message : '寻访失败：$e'; _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () { if (!_loading) Navigator.pop(context, _results); },
        child: SizedBox(
          width: double.infinity, height: double.infinity,
          child: _loading
              ? const Center(child: _DestinyLoadingIndicator())
              : _error.isNotEmpty
                  ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text(_error, style: const TextStyle(color: _characterHighStar, fontSize: 13)), const SizedBox(height: 20), const _PulseContinueText()]))
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final compact = !widget.controller.desktopMode;
                        return Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Spacer(flex: 3),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              child: Wrap(
                                spacing: 16, runSpacing: 20, alignment: WrapAlignment.center,
                                children: _results.asMap().entries.map((e) => SizedBox(width: compact ? 102 : 132, height: compact ? 150 : 192, child: _CharacterDrawResultCard(result: e.value, revealIndex: e.key))).toList(),
                              ),
                            ),
                            const Spacer(flex: 2),
                            const _PulseContinueText(),
                            const Spacer(flex: 1),
                          ],
                        );
                      },
                    ),
        ),
      ),
    );
  }
}

class _DestinyLoadingIndicator extends StatefulWidget {
  const _DestinyLoadingIndicator();
  @override
  State<_DestinyLoadingIndicator> createState() => _DestinyLoadingIndicatorState();
}

class _DestinyLoadingIndicatorState extends State<_DestinyLoadingIndicator> with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  @override
  void initState() { super.initState(); _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat(reverse: true); }
  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) {
        return Container(
          width: 90, height: 90,
          decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: _characterGold.withOpacity(0.15 + 0.35 * _ctrl.value), blurRadius: 20 + 30 * _ctrl.value, spreadRadius: 5 + 10 * _ctrl.value)]),
          child: Center(
            child: Opacity(
              opacity: 0.5 + 0.5 * _ctrl.value,
              child: Image.asset('assets/images/gift.webp', width: 36 + 8 * _ctrl.value, height: 36 + 8 * _ctrl.value, fit: BoxFit.contain, errorBuilder: (_, __, ___) => Icon(Icons.local_florist_rounded, color: _characterGold, size: 36 + 8 * _ctrl.value)),
            ),
          ),
        );
      },
    );
  }
}

class _PulseContinueText extends StatefulWidget {
  const _PulseContinueText();
  @override
  State<_PulseContinueText> createState() => _PulseContinueTextState();
}

class _PulseContinueTextState extends State<_PulseContinueText> with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  @override
  void initState() { super.initState(); _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000))..repeat(reverse: true); }
  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) => Opacity(opacity: 0.3 + 0.7 * _ctrl.value, child: const Text('—  点击任意处继续  —', style: TextStyle(color: _characterTextSoft, fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 3))),
    );
  }
}

class _CharacterDrawResultCard extends StatefulWidget {
  const _CharacterDrawResultCard({super.key, required this.result, required this.revealIndex});
  final _CharacterDrawResult result;
  final int revealIndex;
  @override
  State<_CharacterDrawResultCard> createState() => _CharacterDrawResultCardState();
}

class _CharacterDrawResultCardState extends State<_CharacterDrawResultCard> with SingleTickerProviderStateMixin {
  bool _visible = false;
  bool _revealed = false;
  late AnimationController _animController;
  late Animation<double> _flipAnim;
  late Animation<double> _flashAnim;
  late Animation<double> _scaleAnim;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
    _flipAnim = Tween<double>(begin: 0, end: 1).animate(CurvedAnimation(parent: _animController, curve: const Interval(0.0, 0.4, curve: Curves.easeOutBack)));
    _flashAnim = TweenSequence<double>([TweenSequenceItem(tween: Tween<double>(begin: 0, end: 1).chain(CurveTween(curve: Curves.easeIn)), weight: 1), TweenSequenceItem(tween: Tween<double>(begin: 1, end: 0).chain(CurveTween(curve: Curves.easeOut)), weight: 2)]).animate(CurvedAnimation(parent: _animController, curve: const Interval(0.35, 0.75)));
    _scaleAnim = Tween<double>(begin: 1.0, end: 1.12).animate(CurvedAnimation(parent: _animController, curve: const Interval(0.4, 1.0, curve: Curves.easeOutCubic)));
    Future<void>.delayed(Duration(milliseconds: 100 + widget.revealIndex * 150), () { if (mounted) setState(() => _visible = true); });
  }

  @override
  void dispose() { _animController.dispose(); super.dispose(); }

  void _onTapReveal() {
    if (!_visible || _revealed) return;
    setState(() => _revealed = true);
    _animController.forward();
  }

  @override
  Widget build(BuildContext context) {
    final character = widget.result.character;
    final fallbackAsset = character.gender.trim() == '女' ? 'assets/images/portrait_female.png' : 'assets/images/portrait_male.png';

    return AnimatedOpacity(
      opacity: _visible ? 1 : 0, duration: const Duration(milliseconds: 260), curve: Curves.easeOut,
      child: AnimatedScale(
        scale: _visible ? 1 : .8, duration: const Duration(milliseconds: 360), curve: Curves.easeOutBack,
        child: widget.result.direct
            ? GestureDetector(
                onTap: _onTapReveal,
                child: AnimatedBuilder(
                  animation: _animController,
                  builder: (context, _) {
                    final showFront = _flipAnim.value >= 0.5;
                    final angle = showFront ? math.pi * (_flipAnim.value - 1) : math.pi * _flipAnim.value;
                    return Transform(alignment: Alignment.center, transform: Matrix4.identity()..setEntry(3, 2, 0.0015)..rotateY(angle), child: showFront ? _buildFront(character, fallbackAsset, isFlipping: true) : _buildBack());
                  },
                ),
              )
            : _buildFront(character, fallbackAsset),
      ),
    );
  }

  Widget _buildBack() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Colors.white.withOpacity(.12), _characterGoldSoft.withOpacity(.15), Colors.white.withOpacity(.04)]),
        border: Border.all(color: _characterGold.withOpacity(.4)),
        borderRadius: BorderRadius.zero,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(child: Padding(padding: const EdgeInsets.all(8.0), child: Container(decoration: BoxDecoration(borderRadius: BorderRadius.zero, border: Border.all(color: _characterGoldSoft.withOpacity(.3)), gradient: const RadialGradient(colors: [Colors.transparent, Color(0x33000000)], radius: 0.8)), child: Center(child: Icon(Icons.change_history_rounded, color: _characterGold.withOpacity(0.5), size: 28))))),
          const Positioned(left: 0, right: 0, bottom: 15, child: Text('启示', textAlign: TextAlign.center, style: TextStyle(color: _characterGold, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 4.0))),
        ],
      ),
    );
  }

  Widget _buildFront(NovelCharacter character, String fallbackAsset, {bool isFlipping = false}) {
    final result = widget.result;
    return Container(
      decoration: BoxDecoration(
        color: _characterInkSoft,
        border: Border.all(color: result.direct ? _characterGold.withOpacity(.7) : Colors.white.withOpacity(.08), width: result.direct ? 1.5 : 1.0),
        borderRadius: BorderRadius.zero,
        boxShadow: result.direct && _revealed ? [BoxShadow(color: _characterGold.withOpacity(.12), blurRadius: 12)] : [],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Column(
            children: <Widget>[
              Expanded(
                child: ClipRect(
                  child: Transform.scale(
                    // 结缘结果卡也统一从立绘顶部裁出头肩，不再依赖单独 avatar 图。
                    // 翻牌动画本身还会追加 _scaleAnim，所以这里把头像基础放大保留下来。
                    scale: (isFlipping ? _scaleAnim.value : 1.0) * 1.32,
                    alignment: Alignment.topCenter,
                    child: NovelArtwork(
                      url: CdnUtil.resize(
                        character.portraitUrl.trim().isNotEmpty
                            ? character.portraitUrl
                            : character.avatarUrl,
                        width: 360,
                      ),
                      assetCandidates: <String>[
                        fallbackAsset,
                        'assets/images/portrait_female.png',
                        'assets/images/portrait_male.png',
                      ],
                      fit: BoxFit.cover,
                      alignment: Alignment.topCenter,
                      fallbackText: '',
                      fallbackIcon: Icons.person_outline_rounded,
                    ),
                  ),
                ),
              ),
              Container(
                width: double.infinity, padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
                decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [Color(0xFF171B22), Color(0xCC171B22), Colors.transparent])),
                child: Column(
                  children: <Widget>[
                    Text(character.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _characterText, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1.0)),
                    const SizedBox(height: 4),
                    Text(result.direct ? (result.duplicate ? '重复角色 · 转${result.fragments}碎片' : '新角色 · 命运结缘') : (result.newlyOwned ? '碎片集齐 · 加入队伍' : '角色碎片 · ${result.fragments} 片'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: result.direct ? (result.duplicate ? _characterBlueBright : _characterGold) : _characterTextMuted, fontSize: 8.5, fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
            ],
          ),
          if (isFlipping) Positioned.fill(child: IgnorePointer(child: Container(color: Colors.white.withOpacity(_flashAnim.value)))),
        ],
      ),
    );
  }
}

class _CharacterPortraitRail extends StatelessWidget {
  const _CharacterPortraitRail({
    required this.characters,
    required this.selected,
    required this.onSelect,
    this.isCooperating,
  });

  final List<NovelCharacter> characters;
  final NovelCharacter selected;
  final ValueChanged<NovelCharacter> onSelect;
  final bool Function(NovelCharacter character)? isCooperating;

  String _keyOf(NovelCharacter value) => value.id.trim().isNotEmpty
      ? value.id.trim()
      : value.name.trim();

  @override
  Widget build(BuildContext context) {
    final visibleCharacters =
        characters.where((character) => !character.isMain).toList();
    return ListView.separated(
      // 角色头像始终保持竖向列表；角色过多时从上往下滚动。
      scrollDirection: Axis.vertical,
      padding: const EdgeInsets.symmetric(vertical: 4),
      physics: const BouncingScrollPhysics(),
      itemCount: visibleCharacters.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final character = visibleCharacters[index];
        final active = _keyOf(character) == _keyOf(selected);
        final cooperating = !character.isMain &&
            (isCooperating?.call(character) ?? false);
        final fallbackAsset = character.gender.trim() == '女'
            ? 'assets/images/portrait_female.png'
            : 'assets/images/portrait_male.png';
        // 角色栏头像统一从立绘生成：顶部对齐后放大裁切头肩。
        // 不再优先使用 avatarUrl，保证头像和当前立绘始终一致。
        final imageUrl = character.portraitUrl.trim().isNotEmpty
            ? character.portraitUrl
            : character.avatarUrl;
        return SizedBox(
          width: 46,
          height: 46,
          child: Center(
            // 纯圆形头像交互：不使用 Material/InkWell，不绘制背景或方形按压层。
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () => onSelect(character),
              child: AnimatedScale(
                scale: active ? 1.08 : 1,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                child: SizedBox(
                  width: 36,
                  height: 36,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      Positioned.fill(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: EdgeInsets.all(active || cooperating ? 2 : 0),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            // 只保留圆形状态边框；未选中时完全没有底色/遮罩/阴影。
                            border: Border.all(
                              color: active
                                  ? _characterGold
                                  : cooperating
                                      ? _characterBlueBright
                                      : Colors.transparent,
                            ),
                          ),
                          child: ClipOval(
                            child: Transform.scale(
                              // 全身立绘直接裁成头像：锁定顶部并放大，只保留头肩区域。
                              scale: 1.42,
                              alignment: Alignment.topCenter,
                              child: NovelArtwork(
                                url: CdnUtil.resize(imageUrl, width: 240),
                                assetCandidates: <String>[
                                  fallbackAsset,
                                  'assets/images/portrait_female.png',
                                  'assets/images/portrait_male.png',
                                ],
                                fit: BoxFit.cover,
                                alignment: Alignment.topCenter,
                                fallbackText: '',
                                fallbackIcon: Icons.person_outline_rounded,
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (cooperating)
                        Positioned(
                          right: -3,
                          bottom: -2,
                          child: Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              color: _characterBlueBright,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: _characterInkSoft,
                                width: 1.5,
                              ),
                            ),
                            child: const Icon(
                              Icons.link_rounded,
                              size: 9,
                              color: Colors.white,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ============================================================================
// 角色主舞台
// ============================================================================

class _CharacterHeroStage extends StatefulWidget {
  const _CharacterHeroStage({
    required this.controller,
    required this.character,
    required this.characters,
    required this.star,
    required this.fragments,
    required this.onSelect,
  });

  final NovelGameController controller;
  final NovelCharacter character;
  final List<NovelCharacter> characters;
  final int star;
  final int fragments;
  final ValueChanged<NovelCharacter> onSelect;

  @override
  State<_CharacterHeroStage> createState() => _CharacterHeroStageState();
}

class _CharacterHeroStageState extends State<_CharacterHeroStage> {
  late int _localStar;
  bool _upgrading = false;
  bool _companionBusy = false;

  @override
  void initState() {
    super.initState();
    _localStar = widget.star;
  }

  @override
  void didUpdateWidget(covariant _CharacterHeroStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.character != widget.character || oldWidget.star != widget.star) {
      _localStar = widget.star;
    }
  }

  String _statusValue(List<String> keys) {
    for (final key in keys) {
      final value = widget.character.status[key];
      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString();
      }
    }
    return '—';
  }

  Widget _stars() {
    final secondStage = _localStar > 5;
    final visibleStars = secondStage ? _localStar - 5 : _localStar;
    return Wrap(
      spacing: 1,
      runSpacing: 2,
      children: List<Widget>.generate(5, (index) {
        return Icon(
          Icons.star_rounded,
          size: 10.5,
          color: index < visibleStars
              ? (secondStage ? _characterHighStar : _characterGold)
              : (secondStage
                  ? _characterHighStar.withOpacity(.18)
                  : _characterGoldSoft.withOpacity(.25)),
        );
      }),
    );
  }

  void _showCompanionMessage(String message) {
    _showCharacterFloatingNotice(context, message);
  }

  Future<void> _toggleCooperation() async {
    if (_companionBusy || widget.character.isMain) return;
    final id = widget.character.id.trim();
    if (id.isEmpty) return;
    final deployed = widget.controller.isNovelCompanionDeployed(id);
    if (!deployed && widget.controller.deployedNovelCompanionCount >= 3) {
      _showCompanionMessage('最多只能让 3 名角色进入协同状态');
      return;
    }
    setState(() => _companionBusy = true);
    try {
      await widget.controller.updateNovelCompanionDeployment(id, !deployed);
    } catch (error) {
      if (mounted) {
        _showCompanionMessage(
          error is NovelBackendException ? error.message : '协同状态更新失败：$error',
        );
      }
    } finally {
      if (mounted) setState(() => _companionBusy = false);
    }
  }

  Future<void> _nameCompanionSkill(JsonMap skill) async {
    if (_companionBusy || widget.character.isMain) return;
    final customNamed = boolValue(skill['custom_named']);

    // 已经领悟的技能改名：重名时不关闭流程，也不清空刚才输入的名字。
    if (customNamed) {
      final oldName = stringValue(skill['name']).trim();
      var draftName = oldName;
      while (mounted) {
        var latestDraft = draftName;
        final name = await _showCompanionSkillNamingDialog(
          context,
          skill,
          title: '修改技能名称',
          initialName: draftName,
          allowCancel: true,
          allowDiscard: false,
          onDraftChanged: (value) => latestDraft = value,
          confirmLabel: '确认修改',
        );
        draftName = latestDraft;
        if (name == null || !mounted) return;

        final clean = name.trim();
        if (clean.isEmpty || clean == oldName) return;
        if (_companionSkillNameExists(
          widget.controller,
          widget.character.id,
          clean,
          excludeSkillId: stringValue(skill['id']),
        )) {
          draftName = clean;
          _showCompanionMessage('技能名称已存在，请修改后重新提交');
          continue;
        }

        var retryRename = false;
        setState(() => _companionBusy = true);
        try {
          await widget.controller.renameNovelCompanionSkill(
            characterInstanceId: widget.character.id,
            skillId: stringValue(skill['id']),
            name: clean,
          );
          if (mounted) _showCompanionMessage('技能已更名为「$clean」');
        } catch (error) {
          if (!mounted) return;
          if (_isCompanionSkillNameConflict(error)) {
            draftName = clean;
            retryRename = true;
            _showCompanionMessage('技能名称已存在，请修改后重新提交');
          } else {
            _showCompanionMessage(
              error is NovelBackendException ? error.message : '技能改名失败：$error',
            );
            return;
          }
        } finally {
          if (mounted) setState(() => _companionBusy = false);
        }
        if (retryRename) continue;
        return;
      }
      return;
    }

    // 新抽到的技能必须完成“命名并领悟”或真正确认舍弃。
    // 若误点舍弃后选择返回，则回到命名框并保留刚才的草稿。
    var draftName = '';
    while (mounted) {
      final canDiscard = _canDiscardCompanionSkill(
        widget.controller,
        widget.character.id,
        skill,
      );
      var latestDraft = draftName;
      final name = await _showCompanionSkillNamingDialog(
        context,
        skill,
        title: '学习到新技能',
        initialName: draftName,
        allowCancel: false,
        allowDiscard: canDiscard,
        onDraftChanged: (value) => latestDraft = value,
        confirmLabel: '命名并领悟',
      );
      draftName = latestDraft;
      if (name == null || !mounted) return;

      if (name == _companionSkillDiscardToken) {
        if (!_canDiscardCompanionSkill(
          widget.controller,
          widget.character.id,
          skill,
        )) {
          _showCompanionMessage('首个援战技能必须保留，学习其他技能后才可舍弃');
          continue;
        }
        final skillName = stringValue(skill['name'], '该技能');
        final confirmed = await _confirmDiscardCompanionSkill(context, skillName);
        if (!mounted) return;
        if (confirmed != true) {
          continue;
        }
        await _discardCompanionSkillConfirmed(skill);
        return;
      }

      final clean = name.trim();
      if (clean.isEmpty) continue;
      if (_companionSkillNameExists(
        widget.controller,
        widget.character.id,
        clean,
        excludeSkillId: stringValue(skill['id']),
      )) {
        draftName = clean;
        _showCompanionMessage('技能名称已存在，请修改后重新提交');
        continue;
      }
      setState(() => _companionBusy = true);
      try {
        final finalizeResult = await _finalizeCompanionSkillWithPreview(
          context: context,
          controller: widget.controller,
          character: widget.character,
          skill: skill,
          name: clean,
        );
        if (!mounted) return;
        if (finalizeResult == _CompanionSkillFinalizeResult.renameRequired) {
          draftName = clean;
          _showCompanionMessage('技能名称已存在，请修改后重新提交');
          continue;
        }
      } finally {
        if (mounted) setState(() => _companionBusy = false);
      }
      return;
    }
  }

  Future<void> _learnCompanionSkill() async {
    if (_companionBusy || widget.character.isMain) return;
    final id = widget.character.id.trim();
    if (id.isEmpty) return;
    final skills = widget.controller.novelCompanionSkills(id);
    if (skills.length >= 4) {
      _showCompanionMessage('每名角色最多学习 4 个援战技能');
      return;
    }
    setState(() => _companionBusy = true);
    JsonMap? drawn;
    try {
      final payload = await widget.controller.drawNovelCompanionSkill(id);
      drawn = asJsonMap(payload['drawn_skill']);
    } catch (error) {
      if (mounted) {
        _showCompanionMessage(
          error is NovelBackendException ? error.message : '技能学习失败：$error',
        );
      }
    } finally {
      if (mounted) setState(() => _companionBusy = false);
    }
    if (drawn != null && drawn.isNotEmpty && mounted) {
      await _nameCompanionSkill(drawn);
    }
  }

  Future<void> _discardCompanionSkill(JsonMap skill) async {
    if (_companionBusy || widget.character.isMain) return;
    if (!_canDiscardCompanionSkill(
      widget.controller,
      widget.character.id,
      skill,
    )) {
      _showCompanionMessage('首个援战技能必须保留，学习其他技能后才可舍弃');
      return;
    }
    final skillName = stringValue(skill['name'], '该技能');
    final confirmed = await _confirmDiscardCompanionSkill(context, skillName);
    if (confirmed != true || !mounted) return;
    await _discardCompanionSkillConfirmed(skill);
  }

  Future<void> _discardCompanionSkillConfirmed(JsonMap skill) async {
    if (_companionBusy || widget.character.isMain || !mounted) return;
    if (!_canDiscardCompanionSkill(
      widget.controller,
      widget.character.id,
      skill,
    )) {
      _showCompanionMessage('首个援战技能必须保留，学习其他技能后才可舍弃');
      return;
    }
    final skillName = stringValue(skill['name'], '该技能');
    setState(() => _companionBusy = true);
    try {
      // 兼容现有控制器：后端把这个 UI 无法输入的保留名称解释为“舍弃技能”。
      await widget.controller.renameNovelCompanionSkill(
        characterInstanceId: widget.character.id,
        skillId: stringValue(skill['id']),
        name: _companionSkillDiscardToken,
      );
      if (mounted) _showCompanionMessage('已舍弃技能「$skillName」');
    } catch (error) {
      if (mounted) {
        _showCompanionMessage(
          error is NovelBackendException ? error.message : '舍弃技能失败：$error',
        );
      }
    } finally {
      if (mounted) setState(() => _companionBusy = false);
    }
  }

  Future<void> _openCompanionSkill(JsonMap skill) async {
    if (_companionBusy) return;
    final action = await _showCompanionSkillDetails(
      context,
      skill,
      allowDiscard: _canDiscardCompanionSkill(
        widget.controller,
        widget.character.id,
        skill,
      ),
    );
    if (!mounted) return;
    if (action == 'rename') {
      await _nameCompanionSkill(skill);
    } else if (action == 'discard') {
      await _discardCompanionSkill(skill);
    }
  }

  Future<void> _upgradeCharacter() async {
    if (_upgrading) return;
    if (_localStar >= 10) {
      _showCompanionMessage('该角色已达到最高等级');
      return;
    }
    if (widget.fragments < _characterUpgradeFragmentsRequired) {
      _showCompanionMessage(
        '升级需要 $_characterUpgradeFragmentsRequired 个角色碎片 · 当前 ${widget.fragments}/$_characterUpgradeFragmentsRequired',
      );
      return;
    }
    final id = widget.character.id.trim();
    if (id.isEmpty) {
      _showCompanionMessage('角色数据异常，暂时无法升级');
      return;
    }
    setState(() => _upgrading = true);
    try {
      final payload = await widget.controller.upgradeNovelCharacter(id);
      if (!mounted) return;
      final nextStar = intValue(
        payload['star'],
        _localStar + 1,
      ).clamp(0, 10).toInt();
      setState(() => _localStar = nextStar);
      _showCompanionMessage('升级成功 · 援战技能效果 +3%');
    } catch (error) {
      if (!mounted) return;
      final message = error is NovelBackendException
          ? error.message
          : '升级失败：$error';
      _showCharacterFloatingNotice(context, message);
    } finally {
      if (mounted) setState(() => _upgrading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fallbackAsset = widget.character.gender.trim() == '男'
        ? 'assets/images/portrait_male.png'
        : 'assets/images/portrait_female.png';
    final imageUrl = widget.character.portraitUrl.trim().isNotEmpty
        ? widget.character.portraitUrl
        : widget.character.avatarUrl;
    final identity = stringValue(
      widget.character.status['identity'] ?? widget.character.persona['identity'],
    ).trim();
    final appearance = stringValue(
      widget.character.status['appearance'] ?? widget.character.persona['appearance'],
    ).trim();
    final stats = <MapEntry<String, String>>[
      MapEntry<String, String>('生命', _statusValue(<String>['hp', 'health', 'max_hp'])),
      MapEntry<String, String>('攻击', _statusValue(<String>['attack', 'strength'])),
      MapEntry<String, String>('防御', _statusValue(<String>['defense', 'tenacity'])),
      MapEntry<String, String>('好感', '${widget.character.affection}'),
    ];
    final companionSkills = widget.character.isMain
        ? const <JsonMap>[]
        : widget.controller.novelCompanionSkills(widget.character.id);
    final cooperating = !widget.character.isMain &&
        widget.controller.isNovelCompanionDeployed(widget.character.id);


    Widget infoPanel({required bool compact}) {
      final panel = compact
          ? _CharacterCompactMeta(
              character: widget.character,
              identity: identity,
              appearance: appearance,
              stars: _stars(),
              stats: stats,
              star: _localStar,
              fragments: widget.fragments,
              onUpgrade: _upgradeCharacter,
              upgrading: _upgrading,
              companionSkills: companionSkills,
              cooperating: cooperating,
              companionBusy: _companionBusy,
              onToggleCooperation:
                  widget.character.isMain ? null : _toggleCooperation,
              onLearn: widget.character.isMain ? null : _learnCompanionSkill,
              onRename: _openCompanionSkill,
            )
          : _CharacterStageInfo(
              character: widget.character,
              identity: identity,
              appearance: appearance,
              stars: _stars(),
              stats: stats,
              star: _localStar,
              fragments: widget.fragments,
              onUpgrade: _upgradeCharacter,
              upgrading: _upgrading,
              companionSkills: companionSkills,
              cooperating: cooperating,
              companionBusy: _companionBusy,
              onToggleCooperation:
                  widget.character.isMain ? null : _toggleCooperation,
              onLearn: widget.character.isMain ? null : _learnCompanionSkill,
              onRename: _openCompanionSkill,
            );
      return panel;
    }

    Widget artwork(Alignment alignment) {
      return Hero(
        tag: 'character-stage-${widget.character.id}-${widget.character.name}',
        child: NovelArtwork(
          url: CdnUtil.resize(imageUrl, width: 1280),
          assetCandidates: <String>[
            fallbackAsset,
            'assets/images/portrait_female.png',
            'assets/images/portrait_male.png',
          ],
          fit: BoxFit.contain,
          alignment: alignment,
          fallbackText: '',
          fallbackIcon: Icons.person_outline_rounded,
        ),
      );
    }

    Widget portraitRail() => _CharacterPortraitRail(
          characters: widget.characters,
          selected: widget.character,
          onSelect: widget.onSelect,
          isCooperating: (character) =>
              widget.controller.isNovelCompanionDeployed(character.id),
        );

    return LayoutBuilder(
      builder: (context, constraints) {
        final mode = _characterViewportMode(
          constraints,
          widget.controller.desktopMode,
        );
        final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
        final keyboardVisible = keyboardInset > 0;
        // 手机底部输入框避开 Home Indicator / 系统手势区。
        // 键盘弹出时 viewInsets 已经负责抬升，不重复叠加安全区。
        final bottomSafeInset = MediaQuery.viewPaddingOf(context).bottom;

        switch (mode) {
          case _CharacterViewportMode.desktop:
            final shortViewport = constraints.maxHeight < 620;
            final chatHeight = shortViewport ? 164.0 : 218.0;
            return ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  const Positioned.fill(
                    child: CustomPaint(painter: _CharacterOrbitPainter()),
                  ),
                  Positioned(
                    left: 68,
                    right: 318,
                    top: 0,
                    bottom: 0,
                    child: artwork(const Alignment(-0.35, 0)),
                  ),
                  Positioned(
                    left: 0,
                    top: 14,
                    bottom: 138,
                    width: 60,
                    child: portraitRail(),
                  ),
                  Positioned(
                    right: 26,
                    top: 24,
                    bottom: shortViewport ? 170 : 226,
                    width: 336,
                    child: infoPanel(compact: false),
                  ),
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    left: 140,
                    right: 382,
                    bottom: keyboardVisible ? keyboardInset + 8 : 8,
                    height: chatHeight,
                    child: _CharacterInlineChat(
                      controller: widget.controller,
                      character: widget.character,
                    ),
                  ),
                ],
              ),
            );

          case _CharacterViewportMode.landscape:
            // 手机横屏：聊天记录需要足够高度回看历史。
            // 默认占舞台高度约 70%，但仍保留合理上下限；
            // 底部输入框高度保持不变，横向只增加少量呼吸边距。
            const globalNavInset = 64.0;
            final chatHeight = (constraints.maxHeight * .70)
                .clamp(210.0, 340.0)
                .toDouble();
            final infoWidth = constraints.maxWidth < 760 ? 210.0 : 238.0;
            return ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  const Positioned.fill(
                    child: CustomPaint(painter: _CharacterOrbitPainter()),
                  ),
                  if (!keyboardVisible)
                    Positioned(
                      left: 0,
                      top: 44,
                      // 聊天记录只覆盖中间立绘区，不再把左侧头像轨向上挤。
                      // 仅避开最底部 34px 输入框。
                      bottom: 42,
                      width: 48,
                      child: portraitRail(),
                    ),
                  Positioned(
                    left: 48,
                    right: infoWidth + globalNavInset + 4,
                    top: 0,
                    // 横屏聊天记录改为覆盖在立绘下半部，因此立绘只需避开
                    // 最底部的输入框，不再为整块聊天记录让出高度。
                    bottom: 42,
                    child: artwork(const Alignment(-0.08, 0.12)),
                  ),
                  if (!keyboardVisible)
                    Positioned(
                      right: globalNavInset + 6,
                      top: 6,
                      // 记录区通过 messageRightInset 避开人物资料栏，
                      // 所以资料栏无需再为 70% 高的聊天记录让出纵向空间。
                      bottom: 42,
                      width: infoWidth,
                      child: SingleChildScrollView(
                        physics: const BouncingScrollPhysics(),
                        child: infoPanel(compact: true),
                      ),
                    ),
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    // 横屏聊天整体留出左右呼吸空间，避免输入框贴住头像轨 / 右侧导航。
                    left: 18,
                    right: globalNavInset + 12,
                    bottom: keyboardVisible
                        ? keyboardInset + 4
                        : bottomSafeInset + 8,
                    height: chatHeight,
                    child: _CharacterInlineChat(
                      controller: widget.controller,
                      character: widget.character,
                      dense: true,
                      // 父聊天区现在从 x=18 开始；记录区再向内收一点，
                      // 最终比立绘左右边缘各留约 8px，阅读时不会贴边。
                      // 底部输入框不使用这两个 inset，只使用上面的整体左右留白。
                      messageLeftInset: 38,
                      messageRightInset: infoWidth,
                    ),
                  ),
                ],
              ),
            );

          case _CharacterViewportMode.portrait:
            // 手机竖屏保持独立构图和交互尺寸，不复用横屏的尺寸/定位。
            // 但聊天透明化与文字描边作为统一视觉规则同步应用。
            const globalNavInset = 64.0;
            const chatHeight = 250.0;
            return ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  const Positioned.fill(
                    child: CustomPaint(painter: _CharacterOrbitPainter()),
                  ),
                  Positioned(
                    left: -52,
                    right: 52,
                    top: 0,
                    bottom: 0,
                    child: artwork(const Alignment(-0.15, 0)),
                  ),
                  if (!keyboardVisible)
                    Positioned(
                      left: 0,
                      top: 8,
                      bottom: chatHeight + 128,
                      width: 52,
                      child: portraitRail(),
                    ),
                  if (!keyboardVisible)
                    Positioned(
                      right: 7,
                      top: 10,
                      width: 158,
                      child: infoPanel(compact: true),
                    ),
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    left: 8,
                    right: globalNavInset,
                    bottom: keyboardVisible
                        ? keyboardInset + 8
                        : bottomSafeInset + 10,
                    height: chatHeight,
                    child: _CharacterInlineChat(
                      controller: widget.controller,
                      character: widget.character,
                    ),
                  ),
                ],
              ),
            );
        }
      },
    );
  }
}

class _CharacterStarUpgradeAction extends StatelessWidget {
  const _CharacterStarUpgradeAction({
    required this.star,
    required this.fragments,
    required this.onTap,
    this.compact = false,
    this.busy = false,
  });

  final int star;
  final int fragments;
  final VoidCallback onTap;
  final bool compact;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final fullStar = star >= 10;
    final canUpgrade = !fullStar && fragments >= _characterUpgradeFragmentsRequired;
    const accent = _characterGold;
    const radius = BorderRadius.zero;

    final foreground = fullStar
        ? accent.withOpacity(.92)
        : canUpgrade
            ? accent
            : _characterTextMuted.withOpacity(.92);
    final background = fullStar
        ? accent.withOpacity(.08)
        : canUpgrade
            ? accent.withOpacity(.14)
            : _characterInkSoft.withOpacity(.34);
    final borderColor = fullStar
        ? accent.withOpacity(.24)
        : canUpgrade
            ? accent.withOpacity(.55)
            : Colors.white.withOpacity(.10);

    return Semantics(
      button: !fullStar,
      label: fullStar ? '已达到最高等级' : '升级，角色碎片 $fragments/$_characterUpgradeFragmentsRequired',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          // 材料不足时仍允许点击，由升级逻辑给出明确的碎片提示。
          onTap: fullStar || busy ? null : onTap,
          borderRadius: radius,
          child: Container(
            height: compact ? 22 : 26,
            padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 9),
            decoration: BoxDecoration(
              color: background,
              borderRadius: radius,
              border: Border.all(color: borderColor),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (busy) ...<Widget>[
                  SizedBox(
                    width: compact ? 9 : 10,
                    height: compact ? 9 : 10,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.4,
                      color: foreground,
                    ),
                  ),
                  SizedBox(width: compact ? 3 : 4),
                ],
                Text(
                  fullStar
                      ? '满级'
                      : '升级 $fragments/$_characterUpgradeFragmentsRequired · +3%',
                  maxLines: 1,
                  style: TextStyle(
                    color: foreground,
                    fontSize: compact ? 7.3 : 8.7,
                    fontWeight: FontWeight.w800,
                    letterSpacing: compact ? .1 : .2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const String _companionSkillDiscardToken = '__discard_skill__';

String _companionSkillEffectText(JsonMap skill) {
  for (final key in <String>[
    'effect_text',
    'effect_summary',
    'description',
    'effect',
  ]) {
    final value = stringValue(skill[key]).trim();
    if (value.isNotEmpty) return value;
  }
  final effects = skill['effects'];
  if (effects is List && effects.isNotEmpty) {
    final lines = <String>[];
    for (final raw in effects) {
      if (raw is Map) {
        final effect = asJsonMap(raw);
        final name = stringValue(
          effect['description'] ?? effect['name'] ?? effect['type'],
        ).trim();
        final value = stringValue(
          effect['value'] ?? effect['amount'] ?? effect['power'],
        ).trim();
        final duration = intValue(effect['duration_turns']);
        final parts = <String>[
          if (name.isNotEmpty) name,
          if (value.isNotEmpty) value,
          if (duration > 0) '持续 $duration 回合',
        ];
        if (parts.isNotEmpty) lines.add(parts.join(' · '));
      } else {
        final value = raw.toString().trim();
        if (value.isNotEmpty) lines.add(value);
      }
    }
    if (lines.isNotEmpty) return lines.join('\n');
  }
  return '该技能的具体效果将在战斗中生效';
}

String _companionSkillTypeOf(JsonMap skill) {
  var type = stringValue(skill['category']).trim().toLowerCase();
  if (type.isEmpty) {
    type = stringValue(asJsonMap(skill['battle_spec'])['archetype'])
        .trim()
        .toLowerCase();
  }
  if (type.isNotEmpty) return type;
  final effects = asJsonList(asJsonMap(skill['battle_spec'])['effects']);
  if (effects.isNotEmpty) {
    final effectType =
        stringValue(asJsonMap(effects.first)['type']).trim().toLowerCase();
    return switch (effectType) {
      'damage_over_time' => 'dot',
      'energy_restore' => 'energy',
      'next_attack_bonus' => 'expose',
      _ => effectType,
    };
  }
  return 'direct';
}

String _companionSkillTypeName(String type) => switch (type) {
      'direct' => '直击',
      'dot' => '持续伤害',
      'guard' => '守护',
      'evade' => '闪避',
      'heal' => '治疗',
      'energy' => '精力恢复',
      'lifesteal' => '吸血',
      'expose' => '破绽',
      'counter' => '反击',
      'stun' => '压制',
      _ => '攻击',
    };

String _companionSkillTypeAsset(String type) =>
    'assets/images/companion_skill_icons/${switch (type) {
      'direct' => 'direct',
      'dot' => 'dot',
      'guard' => 'guard',
      'evade' => 'evade',
      'heal' => 'heal',
      'energy' => 'energy',
      'lifesteal' => 'lifesteal',
      'expose' => 'expose',
      'counter' => 'counter',
      'stun' => 'stun',
      _ => 'direct',
    }}.webp';

IconData _companionSkillFallbackIcon(String type) => switch (type) {
      'direct' => Icons.flash_on_rounded,
      'dot' => Icons.local_fire_department_rounded,
      'guard' => Icons.shield_rounded,
      'evade' => Icons.air_rounded,
      'heal' => Icons.favorite_rounded,
      'energy' => Icons.bolt_rounded,
      'lifesteal' => Icons.bloodtype_rounded,
      'expose' => Icons.gps_fixed_rounded,
      'counter' => Icons.reply_rounded,
      'stun' => Icons.auto_awesome_rounded,
      _ => Icons.flash_on_rounded,
    };

Color _companionSkillQualityColor(int quality) =>
    switch (quality.clamp(1, 10)) {
      10 => const Color(0xFFFF5C7C),
      9 => const Color(0xFFFFCA62),
      8 => const Color(0xFFFF9D5C),
      7 => const Color(0xFFD979FF),
      6 => const Color(0xFFA88BFF),
      5 => const Color(0xFF5BD9F5),
      4 => const Color(0xFF64AEFF),
      3 => const Color(0xFF62D6B3),
      2 => const Color(0xFF91A9C7),
      _ => const Color(0xFFB9C5D6),
    };

class _CharacterGlassDialogFrame extends StatelessWidget {
  const _CharacterGlassDialogFrame({
    required this.width,
    required this.child,
  });

  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: _characterInkSoft.withOpacity(.65),
        border: Border.all(
          color: Colors.white.withOpacity(.09),
          width: .8,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withOpacity(.24),
            blurRadius: 32,
            offset: const Offset(0, 18),
          ),
        ],
      ),
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[
                      Colors.white.withOpacity(.075),
                      Colors.white.withOpacity(.018),
                      Colors.transparent,
                    ],
                    stops: const <double>[0, .28, 1],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: Container(height: .8, color: Colors.white.withOpacity(.12)),
          ),
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            child: Container(width: .8, color: Colors.white.withOpacity(.08)),
          ),
          child,
        ],
      ),
    );
  }
}

class _CharacterDialogCloseButton extends StatelessWidget {
  const _CharacterDialogCloseButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Icon(
            Icons.close,
            size: 16,
            color: _characterTextSoft.withOpacity(.74),
          ),
        ),
      ),
    );
  }
}

Future<String?> _showCompanionSkillNamingDialog(
  BuildContext context,
  JsonMap skill, {
  required String title,
  String initialName = '',
  bool allowCancel = false,
  bool allowDiscard = false,
  ValueChanged<String>? onDraftChanged,
  String? confirmLabel,
}) async {
  final editor = TextEditingController(text: initialName);
  editor.selection = TextSelection.collapsed(offset: editor.text.length);
  final type = _companionSkillTypeOf(skill);
  final typeName = _companionSkillTypeName(type);
  final quality = intValue(skill['quality']).clamp(1, 10).toInt();
  final color = _companionSkillQualityColor(quality);
  final effectText = _companionSkillEffectText(skill);
  final result = await showDialog<String>(
    context: context,
    barrierDismissible: allowCancel,
    barrierColor: Colors.black.withOpacity(.20),
    builder: (dialogContext) {
      final media = MediaQuery.of(dialogContext);
      final landscape = media.size.width > media.size.height;
      final maxDialogHeight = math.max(
        1.0,
        media.size.height -
            media.viewInsets.bottom -
            (landscape ? 12.0 : 48.0),
      );
      final dialogWidth = landscape
          ? math.min(560.0, media.size.width - 28.0)
          : math.min(350.0, media.size.width - 52.0);
      final contentPadding = landscape
          ? const EdgeInsets.fromLTRB(20, 14, 20, 14)
          : const EdgeInsets.fromLTRB(24, 22, 24, 20);
      final iconSize = landscape ? 22.0 : 26.0;

      Widget actionStrip() {
        return Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: landscape ? 8 : 10,
          runSpacing: 8,
          children: <Widget>[
            if (allowDiscard)
              _CharacterSkillDialogAction(
                label: '舍弃',
                foreground: _characterTextMuted.withOpacity(.88),
                fillColor: Colors.white.withOpacity(.018),
                borderColor: Colors.white.withOpacity(.10),
                onTap: () => Navigator.of(dialogContext).pop(
                  _companionSkillDiscardToken,
                ),
              ),
            if (allowCancel)
              _CharacterSkillDialogAction(
                label: '取消',
                foreground: _characterTextMuted.withOpacity(.92),
                fillColor: Colors.white.withOpacity(.025),
                borderColor: Colors.white.withOpacity(.10),
                onTap: () => Navigator.of(dialogContext).pop(),
              ),
            _CharacterSkillDialogAction(
              label: confirmLabel ??
                  (initialName.trim().isEmpty ? '命名并领悟' : '确认修改'),
              foreground: _characterText,
              fillColor: color.withOpacity(.13),
              borderColor: color.withOpacity(.42),
              onTap: () {
                final clean = editor.text.trim();
                if (clean.isNotEmpty) {
                  Navigator.of(dialogContext).pop(clean);
                }
              },
            ),
          ],
        );
      }

      return _CharacterDialogBackdrop(
        child: Dialog(
          elevation: 0,
          backgroundColor: Colors.transparent,
          insetPadding: EdgeInsets.symmetric(
            horizontal: landscape ? 14 : 26,
            vertical: landscape ? 6 : 24,
          ),
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
          child: _CharacterGlassDialogFrame(
            width: dialogWidth,
            child: Stack(
              children: <Widget>[
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxDialogHeight),
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: contentPadding,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Padding(
                          padding: EdgeInsets.only(right: allowCancel ? 30 : 0),
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: _characterText,
                              fontSize: landscape ? 14.5 : 16,
                              fontWeight: FontWeight.w800,
                              letterSpacing: .35,
                            ),
                          ),
                        ),
                        SizedBox(height: landscape ? 9 : 15),
                        Row(
                          children: <Widget>[
                            Image.asset(
                              _companionSkillTypeAsset(type),
                              width: iconSize,
                              height: iconSize,
                              color: color,
                              semanticLabel: typeName,
                              errorBuilder: (_, __, ___) => Icon(
                                _companionSkillFallbackIcon(type),
                                size: iconSize,
                                color: color,
                                semanticLabel: typeName,
                              ),
                            ),
                            SizedBox(width: landscape ? 8 : 10),
                            Container(
                              width: landscape ? 10 : 14,
                              height: 1,
                              color: color.withOpacity(.58),
                            ),
                            SizedBox(width: landscape ? 8 : 10),
                            Expanded(
                              child: Text(
                                '$typeName · $quality 品',
                                style: TextStyle(
                                  color: _characterTextSoft.withOpacity(.86),
                                  fontSize: landscape ? 10 : 10.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: .7,
                                ),
                              ),
                            ),
                            if (landscape && effectText.trim().isNotEmpty)
                              Expanded(
                                flex: 2,
                                child: Text(
                                  effectText,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    color: _characterTextMuted.withOpacity(.84),
                                    fontSize: 9.8,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (!landscape && effectText.trim().isNotEmpty) ...<Widget>[
                          const SizedBox(height: 12),
                          Text(
                            effectText,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: _characterTextMuted.withOpacity(.84),
                              fontSize: 10.5,
                              height: 1.58,
                            ),
                          ),
                        ],
                        SizedBox(height: landscape ? 10 : 18),
                        Container(
                          width: double.infinity,
                          padding: EdgeInsets.fromLTRB(
                            0,
                            landscape ? 3 : 6,
                            0,
                            landscape ? 2 : 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(.028),
                            border: Border(
                              bottom: BorderSide(
                                color: color.withOpacity(.62),
                                width: .9,
                              ),
                            ),
                          ),
                          child: TextField(
                            controller: editor,
                            autofocus: true,
                            maxLength: 7,
                            cursorColor: color,
                            style: TextStyle(
                              color: _characterText,
                              fontSize: landscape ? 14 : 15,
                              fontWeight: FontWeight.w700,
                              letterSpacing: .5,
                            ),
                            decoration: InputDecoration(
                              hintText: '输入技能名称',
                              hintStyle: TextStyle(
                                color: _characterTextMuted.withOpacity(.62),
                                fontSize: landscape ? 12 : 13,
                                fontWeight: FontWeight.w500,
                              ),
                              counterText: '',
                              isDense: true,
                              filled: false,
                              border: InputBorder.none,
                              contentPadding: EdgeInsets.fromLTRB(
                                0,
                                landscape ? 2 : 4,
                                0,
                                landscape ? 5 : 8,
                              ),
                            ),
                            onChanged: onDraftChanged,
                            onSubmitted: (value) {
                              final clean = value.trim();
                              if (clean.isNotEmpty) {
                                Navigator.of(dialogContext).pop(clean);
                              }
                            },
                          ),
                        ),
                        if (allowDiscard) ...<Widget>[
                          SizedBox(height: landscape ? 6 : 10),
                          Text(
                            '不想保留这次技能可以直接舍弃；已消耗的技能书不会返还。',
                            maxLines: landscape ? 1 : 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: _characterTextMuted.withOpacity(.70),
                              fontSize: landscape ? 9.2 : 9.8,
                              height: 1.4,
                            ),
                          ),
                        ],
                        SizedBox(height: landscape ? 8 : 13),
                        Align(
                          alignment: Alignment.centerRight,
                          child: actionStrip(),
                        ),
                      ],
                    ),
                  ),
                ),
                if (allowCancel)
                  Positioned(
                    right: 0,
                    top: 0,
                    child: _CharacterDialogCloseButton(
                      onTap: () => Navigator.of(dialogContext).pop(),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
  editor.dispose();
  return result;
}

bool _canDiscardCompanionSkill(
  NovelGameController controller,
  String characterId,
  JsonMap skill,
) {
  final id = characterId.trim();
  if (id.isEmpty) return false;

  final currentSkillId = stringValue(skill['id']).trim();
  for (final candidate in controller.novelCompanionSkills(id)) {
    final candidateId = stringValue(candidate['id']).trim();
    if (currentSkillId.isNotEmpty && candidateId == currentSkillId) continue;
    return true;
  }

  // 至少保留 1 个援战技能：没有其他技能时，当前技能就是首个/唯一技能。
  return false;
}

bool _companionSkillNameExists(
  NovelGameController controller,
  String characterId,
  String name, {
  String excludeSkillId = '',
}) {
  final target = name.trim();
  if (target.isEmpty) return false;
  final excluded = excludeSkillId.trim();
  for (final skill in controller.novelCompanionSkills(characterId)) {
    final skillId = stringValue(skill['id']).trim();
    if (excluded.isNotEmpty && skillId == excluded) continue;
    if (stringValue(skill['name']).trim() == target) return true;
  }
  return false;
}

bool _isCompanionSkillNameConflict(Object error) {
  final message = error is NovelBackendException
      ? error.message.trim()
      : error.toString().trim();
  final lower = message.toLowerCase();
  return RegExp(r'(技能|名称|名字).{0,12}(已存在|重复|同名|重名)').hasMatch(message) ||
      RegExp(r'(已存在|重复|同名|重名).{0,12}(技能|名称|名字)').hasMatch(message) ||
      lower.contains('already exists') ||
      lower.contains('duplicate name') ||
      lower.contains('name conflict');
}

enum _CompanionSkillFinalizeResult { completed, renameRequired, failed }

Future<_CompanionSkillFinalizeResult> _finalizeCompanionSkillWithPreview({
  required BuildContext context,
  required NovelGameController controller,
  required NovelCharacter character,
  required JsonMap skill,
  required String name,
}) async {
  final skillId = stringValue(skill['id']).trim();
  if (skillId.isEmpty || name.trim().isEmpty) {
    return _CompanionSkillFinalizeResult.failed;
  }

  JsonMap responseSkill = const <String, dynamic>{};
  JsonMap responseVfx = const <String, dynamic>{};
  final result = await showDialog<_CompanionSkillFinalizeResult>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black.withOpacity(.32),
    builder: (dialogContext) => _CharacterDialogBackdrop(child: _CompanionSkillEvolutionDialog(
      skillName: name.trim(),
      seedSkill: <String, dynamic>{...skill, 'name': name.trim()},
      onGenerate: () async {
        // 用 dynamic 兼容旧控制器 Future<void> 与新版 Future<JsonMap> 两种签名。
        final dynamic rawPayload = await (controller as dynamic).renameNovelCompanionSkill(
          characterInstanceId: character.id,
          skillId: skillId,
          name: name.trim(),
        );
        final payload = asJsonMap(rawPayload);
        responseSkill = asJsonMap(payload['renamed_skill']);
        responseVfx = asJsonMap(payload['vfx_spec']);
        if (payload['vfx_ready'] == false || responseVfx['source'] == 'local') {
          throw NovelBackendException(stringValue(
            payload['vfx_error'],
            'AI 特效生成失败，已暂用本地特效。可重新推演。',
          ));
        }
      },
      resolveSkill: () {
        // rename API may return the renamed skill and VFX as sibling fields.
        // Always merge the fresh vfx_spec into the skill used by the preview.
        if (responseSkill.isNotEmpty) {
          return <String, dynamic>{
            ...responseSkill,
            if (responseVfx.isNotEmpty) 'vfx_spec': responseVfx,
          };
        }
        final skills = controller.novelCompanionSkills(character.id);
        for (final candidate in skills) {
          if (stringValue(candidate['id']).trim() == skillId) {
            return candidate;
          }
        }
        return <String, dynamic>{
          ...skill,
          'name': name.trim(),
          if (responseVfx.isNotEmpty) 'vfx_spec': responseVfx,
        };
      },
    )),
  );
  return result ?? _CompanionSkillFinalizeResult.failed;
}

class _CompanionSkillEvolutionDialog extends StatefulWidget {
  const _CompanionSkillEvolutionDialog({
    required this.skillName,
    required this.seedSkill,
    required this.onGenerate,
    required this.resolveSkill,
  });

  final String skillName;
  final JsonMap seedSkill;
  final Future<void> Function() onGenerate;
  final JsonMap Function() resolveSkill;

  @override
  State<_CompanionSkillEvolutionDialog> createState() =>
      _CompanionSkillEvolutionDialogState();
}

class _CompanionSkillEvolutionDialogState
    extends State<_CompanionSkillEvolutionDialog> {
  bool _loading = true;
  String _error = '';
  JsonMap _skill = const <String, dynamic>{};
  int _replayToken = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_generate());
  }

  Future<void> _generate() async {
    if (!_loading && _error.isEmpty) return;
    setState(() {
      _loading = true;
      _error = '';
    });
    final startedAt = DateTime.now();
    try {
      await widget.onGenerate();
      final elapsed = DateTime.now().difference(startedAt);
      if (elapsed < const Duration(milliseconds: 720)) {
        await Future<void>.delayed(
          const Duration(milliseconds: 720) - elapsed,
        );
      }
      if (!mounted) return;
      final resolved = widget.resolveSkill();
      setState(() {
        _skill = resolved.isNotEmpty
            ? resolved
            : <String, dynamic>{
                ...widget.seedSkill,
                'name': widget.skillName,
              };
        _loading = false;
        _replayToken++;
      });
    } catch (error) {
      if (!mounted) return;
      if (_isCompanionSkillNameConflict(error)) {
        Navigator.of(context).pop(
          _CompanionSkillFinalizeResult.renameRequired,
        );
        return;
      }
      setState(() {
        _loading = false;
        _error = error is NovelBackendException
            ? error.message
            : '技能推演失败：$error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final skill = _skill.isNotEmpty
        ? _skill
        : <String, dynamic>{
            ...widget.seedSkill,
            'name': widget.skillName,
          };
    final quality = intValue(skill['quality']).clamp(1, 10).toInt();
    final color = _companionSkillQualityColor(quality);
    final media = MediaQuery.sizeOf(context);
    final landscape = media.width > media.height;
    final width = landscape
        ? math.min(600.0, media.width - 28.0)
        : math.min(430.0, media.width - 30.0);
    final maxDialogHeight = math.max(
      1.0,
      media.height - MediaQuery.viewInsetsOf(context).bottom -
          (landscape ? 20.0 : 40.0),
    );

    return Dialog(
      elevation: 0,
      backgroundColor: Colors.transparent,
      insetPadding: EdgeInsets.symmetric(
        horizontal: 15,
        vertical: landscape ? 10 : 20,
      ),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: _CharacterGlassDialogFrame(
        width: width,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxDialogHeight),
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 320),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: _loading
                  ? _buildLoading(color)
                  : _error.isNotEmpty
                      ? _buildError(color)
                      : _buildPreview(
                          skill,
                          quality,
                          color,
                          landscape: landscape,
                        ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLoading(Color color) {
    return Padding(
      key: const ValueKey<String>('vfx-loading'),
      padding: const EdgeInsets.fromLTRB(28, 30, 28, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            width: 92,
            height: 92,
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
                TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: .72, end: 1.0),
                  duration: const Duration(milliseconds: 850),
                  curve: Curves.easeInOut,
                  builder: (_, value, child) => Transform.scale(
                    scale: value,
                    child: child,
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: color.withOpacity(.42)),
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: color.withOpacity(.22),
                          blurRadius: 28,
                          spreadRadius: 5,
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  width: 48,
                  height: 48,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.6,
                    color: color,
                    backgroundColor: Colors.white.withOpacity(.04),
                  ),
                ),
                Icon(Icons.auto_awesome_rounded, color: color, size: 21),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Text(
            '正在推演「${widget.skillName}」',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _characterText,
              fontSize: 16,
              fontWeight: FontWeight.w900,
              letterSpacing: .6,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '根据技能名称与真实效果凝聚招式表现…',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _characterTextMuted.withOpacity(.86),
              fontSize: 10.5,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildError(Color color) {
    return Padding(
      key: const ValueKey<String>('vfx-error'),
      padding: const EdgeInsets.fromLTRB(26, 26, 26, 22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            '技能推演未完成',
            style: TextStyle(
              color: _characterText,
              fontSize: 16,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            _error,
            style: const TextStyle(
              color: _characterHighStar,
              fontSize: 11,
              height: 1.6,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: <Widget>[
              _CharacterSkillDialogAction(
                label: '返回',
                foreground: _characterTextMuted,
                fillColor: Colors.white.withOpacity(.025),
                borderColor: Colors.white.withOpacity(.10),
                onTap: () => Navigator.of(context).pop(
                  _CompanionSkillFinalizeResult.failed,
                ),
              ),
              const Spacer(),
              _CharacterSkillDialogAction(
                label: '重新推演',
                foreground: _characterText,
                fillColor: color.withOpacity(.13),
                borderColor: color.withOpacity(.42),
                onTap: _generate,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPreview(
    JsonMap skill,
    int quality,
    Color color, {
    required bool landscape,
  }) {
    final type = _companionSkillTypeOf(skill);
    final typeName = _companionSkillTypeName(type);
    return Padding(
      key: const ValueKey<String>('vfx-preview'),
      padding: EdgeInsets.fromLTRB(
        landscape ? 18 : 20,
        landscape ? 14 : 20,
        landscape ? 18 : 20,
        landscape ? 12 : 18,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withOpacity(.10),
                  border: Border.all(color: color.withOpacity(.42)),
                ),
                child: Icon(
                  Icons.auto_awesome_rounded,
                  size: 17,
                  color: color,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      stringValue(skill['name'], widget.skillName),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _characterText,
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        letterSpacing: .5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$typeName · $quality 品 · 技能已成',
                      style: TextStyle(
                        color: color.withOpacity(.92),
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: .65,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: landscape ? 9 : 16),
          Container(
            width: double.infinity,
            height: landscape ? 126 : 218,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: _characterInk,
              border: Border.all(color: Colors.white.withOpacity(.08)),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: color.withOpacity(.11),
                  blurRadius: 22,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: _CompanionSkillVfxPreview(
              key: ValueKey<String>(
                '${stringValue(skill['id'])}-${stringValue(skill['name'])}-$_replayToken',
              ),
              skill: skill,
            ),
          ),
          SizedBox(height: landscape ? 8 : 12),
          Text(
            _companionSkillEffectText(skill),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: _characterTextMuted.withOpacity(.86),
              fontSize: landscape ? 10 : 10.5,
              height: landscape ? 1.4 : 1.55,
            ),
          ),
          SizedBox(height: landscape ? 9 : 16),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              runSpacing: 8,
              children: <Widget>[
                _CharacterSkillDialogAction(
                  label: '再看一次',
                  foreground: _characterTextSoft,
                  fillColor: Colors.white.withOpacity(.025),
                  borderColor: Colors.white.withOpacity(.10),
                  onTap: () => setState(() => _replayToken++),
                ),
                _CharacterSkillDialogAction(
                  label: '确定',
                  foreground: _characterText,
                  fillColor: color.withOpacity(.14),
                  borderColor: color.withOpacity(.48),
                  onTap: () => Navigator.of(context).pop(
                    _CompanionSkillFinalizeResult.completed,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CompanionSkillVfxPreview extends StatelessWidget {
  const _CompanionSkillVfxPreview({
    super.key,
    required this.skill,
    this.tapToReplay = true,
    this.showReplayHint = false,
  });

  final JsonMap skill;
  final bool tapToReplay;
  final bool showReplayHint;

  @override
  Widget build(BuildContext context) {
    final spec = asJsonMap(skill['vfx_spec']);
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          ProceduralSkillVfx(
            key: ValueKey<String>(
              'canvas-${stringValue(skill['id'])}-${stringValue(skill['name'])}-'
              '${stringValue(spec['seed'])}-${stringValue(spec['source'])}',
            ),
            vfxSpec: Map<String, dynamic>.from(spec),
            skillName: stringValue(skill['name']),
            tapToReplay: tapToReplay,
          ),
          if (showReplayHint && tapToReplay)
            Positioned(
              left: 0,
              right: 0,
              bottom: 6,
              child: IgnorePointer(
                child: Text(
                  '点击画面可重播',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withOpacity(.28),
                    fontSize: 8,
                    letterSpacing: .8,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

Future<String?> _showCompanionSkillDetails(
  BuildContext context,
  JsonMap skill, {
  required bool allowDiscard,
}) {
  final type = _companionSkillTypeOf(skill);
  final typeName = _companionSkillTypeName(type);
  final quality = intValue(skill['quality']).clamp(1, 10).toInt();
  final color = _companionSkillQualityColor(quality);
  final skillName = stringValue(skill['name'], '未命名');

  return showDialog<String>(
    context: context,
    barrierColor: Colors.black.withOpacity(.20),
    builder: (dialogContext) {
      final media = MediaQuery.of(dialogContext);
      final landscape = media.size.width > media.size.height;
      final maxDialogHeight = math.max(
        1.0,
        media.size.height -
            media.viewInsets.bottom -
            (landscape ? 12.0 : 48.0),
      );
      final dialogWidth = landscape
          ? math.min(640.0, media.size.width - 28.0)
          : math.min(370.0, media.size.width - 48.0);
      final previewHeight = landscape
          ? (maxDialogHeight * .42).clamp(94.0, 138.0).toDouble()
          : 176.0;

      final header = Padding(
        padding: const EdgeInsets.only(right: 30),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Image.asset(
              _companionSkillTypeAsset(type),
              width: landscape ? 27 : 32,
              height: landscape ? 27 : 32,
              color: color,
              semanticLabel: typeName,
              errorBuilder: (_, __, ___) => Icon(
                _companionSkillFallbackIcon(type),
                size: landscape ? 27 : 32,
                color: color,
                semanticLabel: typeName,
              ),
            ),
            SizedBox(width: landscape ? 10 : 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    skillName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _characterText,
                      fontSize: landscape ? 15 : 17,
                      fontWeight: FontWeight.w900,
                      letterSpacing: .42,
                    ),
                  ),
                  SizedBox(height: landscape ? 3 : 5),
                  Row(
                    children: <Widget>[
                      Container(
                        width: 12,
                        height: 1,
                        color: color.withOpacity(.62),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        typeName,
                        style: TextStyle(
                          color: color.withOpacity(.94),
                          fontSize: landscape ? 10 : 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: .75,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '$quality 品',
                        style: TextStyle(
                          color: _characterTextMuted.withOpacity(.84),
                          fontSize: landscape ? 9.5 : 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: .55,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      );

      final preview = Container(
        width: double.infinity,
        height: previewHeight,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: _characterInk,
          border: Border.all(color: color.withOpacity(.24), width: .8),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: color.withOpacity(.07),
              blurRadius: 16,
              spreadRadius: 0,
            ),
          ],
        ),
        child: _CompanionSkillVfxPreview(
          key: ValueKey<String>(
            'detail-${stringValue(skill['id'])}-$skillName',
          ),
          skill: skill,
          tapToReplay: true,
          showReplayHint: true,
        ),
      );

      final effectPanel = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '技能效果',
            style: TextStyle(
              color: _characterTextMuted.withOpacity(.82),
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.35,
            ),
          ),
          SizedBox(height: landscape ? 7 : 10),
          Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(0, landscape ? 7 : 10, 0, 0),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: Colors.white.withOpacity(.06),
                  width: .8,
                ),
              ),
            ),
            child: Text(
              _companionSkillEffectText(skill),
              style: TextStyle(
                color: _characterTextSoft.withOpacity(.95),
                fontSize: landscape ? 11.2 : 12.5,
                height: landscape ? 1.5 : 1.72,
                letterSpacing: .12,
              ),
            ),
          ),
        ],
      );

      final actions = Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: <Widget>[
          if (allowDiscard)
            _CharacterSkillDialogAction(
              label: '舍弃技能',
              foreground: _characterTextSoft.withOpacity(.86),
              fillColor: Colors.white.withOpacity(.018),
              borderColor: Colors.white.withOpacity(.10),
              onTap: () => Navigator.of(dialogContext).pop('discard'),
            )
          else
            Container(
              constraints: const BoxConstraints(minHeight: 34),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 12.5,
                    color: _characterTextMuted.withOpacity(.72),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '首个技能不可舍弃',
                    style: TextStyle(
                      color: _characterTextMuted.withOpacity(.72),
                      fontSize: 10.2,
                      fontWeight: FontWeight.w700,
                      letterSpacing: .4,
                    ),
                  ),
                ],
              ),
            ),
          _CharacterSkillDialogAction(
            label: '修改名称',
            foreground: _characterText,
            fillColor: color.withOpacity(.12),
            borderColor: color.withOpacity(.40),
            onTap: () => Navigator.of(dialogContext).pop('rename'),
          ),
        ],
      );

      return _CharacterDialogBackdrop(
        child: Dialog(
          elevation: 0,
          backgroundColor: Colors.transparent,
          insetPadding: EdgeInsets.symmetric(
            horizontal: landscape ? 14 : 24,
            vertical: landscape ? 6 : 24,
          ),
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
          child: _CharacterGlassDialogFrame(
            width: dialogWidth,
            child: Stack(
              children: <Widget>[
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxDialogHeight),
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      landscape ? 18 : 24,
                      landscape ? 14 : 22,
                      landscape ? 18 : 24,
                      landscape ? 12 : 18,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        header,
                        SizedBox(height: landscape ? 10 : 16),
                        if (landscape)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Expanded(flex: 5, child: preview),
                              const SizedBox(width: 16),
                              Expanded(
                                flex: 4,
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    minHeight: previewHeight,
                                    maxHeight: previewHeight,
                                  ),
                                  child: SingleChildScrollView(
                                    physics: const BouncingScrollPhysics(),
                                    child: effectPanel,
                                  ),
                                ),
                              ),
                            ],
                          )
                        else ...<Widget>[
                          preview,
                          const SizedBox(height: 18),
                          effectPanel,
                        ],
                        SizedBox(height: landscape ? 10 : 22),
                        Container(
                          width: double.infinity,
                          height: .8,
                          color: Colors.white.withOpacity(.06),
                        ),
                        SizedBox(height: landscape ? 8 : 10),
                        SizedBox(
                          width: double.infinity,
                          child: actions,
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  right: 0,
                  top: 0,
                  child: _CharacterDialogCloseButton(
                    onTap: () => Navigator.of(dialogContext).pop(),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

Future<bool?> _confirmDiscardCompanionSkill(
  BuildContext context,
  String skillName,
) {
  return showDialog<bool>(
    context: context,
    barrierColor: Colors.black.withOpacity(.22),
    builder: (dialogContext) {
      final media = MediaQuery.of(dialogContext);
      final landscape = media.size.width > media.size.height;
      final maxDialogHeight = math.max(
        1.0,
        media.size.height - media.viewInsets.bottom - (landscape ? 12.0 : 48.0),
      );
      final dialogWidth = landscape
          ? math.min(430.0, media.size.width - 28.0)
          : math.min(332.0, media.size.width - 56.0);
      return _CharacterDialogBackdrop(
        child: Dialog(
          elevation: 0,
          backgroundColor: Colors.transparent,
          insetPadding: EdgeInsets.symmetric(
            horizontal: landscape ? 14 : 28,
            vertical: landscape ? 6 : 24,
          ),
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
          child: _CharacterGlassDialogFrame(
            width: dialogWidth,
            child: Stack(
              children: <Widget>[
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxDialogHeight),
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      landscape ? 20 : 23,
                      landscape ? 15 : 22,
                      landscape ? 20 : 23,
                      landscape ? 13 : 16,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Padding(
                          padding: EdgeInsets.only(right: 28),
                          child: Text(
                            '舍弃技能',
                            style: TextStyle(
                              color: _characterText,
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              letterSpacing: .35,
                            ),
                          ),
                        ),
                        SizedBox(height: landscape ? 7 : 11),
                        Text(
                          '「$skillName」舍弃后无法恢复。之后学习新的援战技能会消耗 1 本技能书。',
                          style: TextStyle(
                            color: _characterTextSoft.withOpacity(.86),
                            fontSize: landscape ? 10.8 : 11.5,
                            height: landscape ? 1.5 : 1.68,
                          ),
                        ),
                        SizedBox(height: landscape ? 10 : 18),
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            spacing: 12,
                            runSpacing: 8,
                            children: <Widget>[
                              _CharacterSkillDialogAction(
                                label: '返回',
                                foreground: _characterTextMuted.withOpacity(.92),
                                fillColor: Colors.white.withOpacity(.025),
                                borderColor: Colors.white.withOpacity(.10),
                                onTap: () => Navigator.of(dialogContext).pop(false),
                              ),
                              _CharacterSkillDialogAction(
                                label: '确认舍弃',
                                foreground: _characterText,
                                fillColor: _characterGoldSoft.withOpacity(.09),
                                borderColor: _characterGoldSoft.withOpacity(.30),
                                onTap: () => Navigator.of(dialogContext).pop(true),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  right: 0,
                  top: 0,
                  child: _CharacterDialogCloseButton(
                    onTap: () => Navigator.of(dialogContext).pop(false),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _CharacterSkillDialogAction extends StatelessWidget {
  const _CharacterSkillDialogAction({
    required this.label,
    required this.foreground,
    required this.onTap,
    this.icon,
    this.fillColor = Colors.transparent,
    this.borderColor = Colors.transparent,
  });

  final String label;
  final IconData? icon;
  final Color foreground;
  final Color fillColor;
  final Color borderColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        splashColor: foreground.withOpacity(.06),
        highlightColor: foreground.withOpacity(.035),
        child: Container(
          constraints: const BoxConstraints(minHeight: 34),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            color: fillColor,
            border: Border.all(color: borderColor, width: .8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Text(
                label,
                style: TextStyle(
                  color: foreground,
                  fontSize: 10.8,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .78,
                ),
              ),
              if (icon != null) ...<Widget>[
                const SizedBox(width: 5),
                Icon(icon, size: 12.5, color: foreground),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CharacterCompanionSkillsPanel extends StatelessWidget {
  const _CharacterCompanionSkillsPanel({
    required this.skills,
    required this.cooperating,
    required this.busy,
    required this.onToggleCooperation,
    required this.onLearn,
    required this.onRename,
    this.compact = false,
  });

  final List<JsonMap> skills;
  final bool cooperating;
  final bool busy;
  final VoidCallback onToggleCooperation;
  final VoidCallback onLearn;
  final ValueChanged<JsonMap> onRename;
  final bool compact;

  Color _qualityColor(int quality) {
    return switch (quality.clamp(1, 10)) {
      10 => const Color(0xFFFF5C7C),
      9 => const Color(0xFFFFCA62),
      8 => const Color(0xFFFF9D5C),
      7 => const Color(0xFFD979FF),
      6 => const Color(0xFFA88BFF),
      5 => const Color(0xFF5BD9F5),
      4 => const Color(0xFF64AEFF),
      3 => const Color(0xFF62D6B3),
      2 => const Color(0xFF91A9C7),
      _ => const Color(0xFFB9C5D6),
    };
  }

  String _skillType(JsonMap skill) {
    var type = stringValue(skill['category']).trim().toLowerCase();
    if (type.isEmpty) {
      type = stringValue(asJsonMap(skill['battle_spec'])['archetype'])
          .trim()
          .toLowerCase();
    }
    if (type.isNotEmpty) return type;

    final effects = asJsonList(asJsonMap(skill['battle_spec'])['effects']);
    if (effects.isNotEmpty) {
      final effectType = stringValue(asJsonMap(effects.first)['type'])
          .trim()
          .toLowerCase();
      return switch (effectType) {
        'damage_over_time' => 'dot',
        'energy_restore' => 'energy',
        'next_attack_bonus' => 'expose',
        _ => effectType,
      };
    }
    return 'direct';
  }

  String _skillTypeName(String type) => switch (type) {
        'direct' => '直击',
        'dot' => '持续伤害',
        'guard' => '守护',
        'evade' => '闪避',
        'heal' => '治疗',
        'energy' => '精力恢复',
        'lifesteal' => '吸血',
        'expose' => '破绽',
        'counter' => '反击',
        'stun' => '压制',
        _ => '攻击',
      };

  String _skillTypeAsset(String type) => switch (type) {
        'direct' => 'assets/images/companion_skill_icons/direct.webp',
        'dot' => 'assets/images/companion_skill_icons/dot.webp',
        'guard' => 'assets/images/companion_skill_icons/guard.webp',
        'evade' => 'assets/images/companion_skill_icons/evade.webp',
        'heal' => 'assets/images/companion_skill_icons/heal.webp',
        'energy' => 'assets/images/companion_skill_icons/energy.webp',
        'lifesteal' => 'assets/images/companion_skill_icons/lifesteal.webp',
        'expose' => 'assets/images/companion_skill_icons/expose.webp',
        'counter' => 'assets/images/companion_skill_icons/counter.webp',
        'stun' => 'assets/images/companion_skill_icons/stun.webp',
        _ => 'assets/images/companion_skill_icons/direct.webp',
      };

  IconData _skillTypeFallbackIcon(String type) => switch (type) {
        'direct' => Icons.flash_on_rounded,
        'dot' => Icons.local_fire_department_rounded,
        'guard' => Icons.shield_rounded,
        'evade' => Icons.air_rounded,
        'heal' => Icons.favorite_rounded,
        'energy' => Icons.bolt_rounded,
        'lifesteal' => Icons.bloodtype_rounded,
        'expose' => Icons.gps_fixed_rounded,
        'counter' => Icons.reply_rounded,
        'stun' => Icons.auto_awesome_rounded,
        _ => Icons.flash_on_rounded,
      };

  Widget _skillSlot(JsonMap? skill) {
    if (skill == null) {
      // 桌面端不要在频繁重建的技能槽上使用 Tooltip。Tooltip 内部依赖
      // OverlayPortal，Windows 鼠标 hover + 面板重建时可能触发 overlay/mouse_tracker
      // 的调试断言。这里用 Semantics 保留可访问性说明，不创建悬浮 Overlay。
      return Semantics(
        label: '学习新技能，消耗 1 本技能书',
        button: true,
        enabled: !busy,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: busy ? null : onLearn,
          child: Container(
            height: compact ? 30 : 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(.025),
              border: Border.all(color: Colors.white.withOpacity(.13)),
            ),
            child: Icon(
              Icons.add_rounded,
              size: compact ? 16 : 18,
              color: busy
                  ? _characterTextMuted.withOpacity(.35)
                  : _characterTextMuted,
            ),
          ),
        ),
      );
    }

    final quality = intValue(skill['quality']).clamp(1, 10).toInt();
    final color = _qualityColor(quality);
    final type = _skillType(skill);
    final typeName = _skillTypeName(type);
    final skillName = stringValue(skill['name'], '未命名');
    return Semantics(
      label: '$typeName，$skillName',
      button: true,
      enabled: !busy,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: busy ? null : () => onRename(skill),
        child: Container(
          height: compact ? 30 : 34,
          padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 8),
          decoration: BoxDecoration(
            color: color.withOpacity(.075),
            border: Border.all(color: color.withOpacity(.46)),
          ),
          child: Row(
            children: <Widget>[
              Image.asset(
                _skillTypeAsset(type),
                width: compact ? 13 : 15,
                height: compact ? 13 : 15,
                color: color,
                semanticLabel: typeName,
                errorBuilder: (_, __, ___) => Icon(
                  _skillTypeFallbackIcon(type),
                  size: compact ? 13 : 15,
                  color: color,
                  semanticLabel: typeName,
                ),
              ),
              SizedBox(width: compact ? 4 : 6),
              Expanded(
                child: Text(
                  skillName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontSize: compact ? 8.5 : 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final slots = <JsonMap?>[
      ...skills.take(4),
      ...List<JsonMap?>.filled(4 - skills.take(4).length, null),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(child: _skillSlot(slots[0])),
            const SizedBox(width: 6),
            Expanded(child: _skillSlot(slots[1])),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: <Widget>[
            Expanded(child: _skillSlot(slots[2])),
            const SizedBox(width: 6),
            Expanded(child: _skillSlot(slots[3])),
          ],
        ),
        const SizedBox(height: 9),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: busy ? null : onToggleCooperation,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: double.infinity,
            height: compact ? 34 : 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: cooperating
                  ? _characterBlueBright
                  : Colors.white.withOpacity(.055),
              border: Border.all(
                color: cooperating
                    ? _characterBlueBright
                    : Colors.white.withOpacity(.18),
              ),
              boxShadow: cooperating
                  ? <BoxShadow>[
                      BoxShadow(
                        color: _characterBlueBright.withOpacity(.22),
                        blurRadius: 10,
                      ),
                    ]
                  : const <BoxShadow>[],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(
                  cooperating ? Icons.link_off_rounded : Icons.link_rounded,
                  size: 14,
                  color: cooperating ? Colors.white : _characterTextSoft,
                ),
                const SizedBox(width: 6),
                Text(
                  cooperating ? '取消协同' : '协同出战',
                  style: TextStyle(
                    color: cooperating ? Colors.white : _characterTextSoft,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
class _CharacterCompactMeta extends StatelessWidget {
  const _CharacterCompactMeta({
    required this.character,
    required this.identity,
    required this.appearance,
    required this.stars,
    required this.stats,
    required this.star,
    required this.fragments,
    required this.onUpgrade,
    required this.upgrading,
    required this.companionSkills,
    required this.cooperating,
    required this.companionBusy,
    required this.onToggleCooperation,
    required this.onLearn,
    required this.onRename,
  });

  final NovelCharacter character;
  final String identity;
  final String appearance;
  final Widget stars;
  final List<MapEntry<String, String>> stats;
  final int star;
  final int fragments;
  final VoidCallback onUpgrade;
  final bool upgrading;
  final List<JsonMap> companionSkills;
  final bool cooperating;
  final bool companionBusy;
  final VoidCallback? onToggleCooperation;
  final VoidCallback? onLearn;
  final ValueChanged<JsonMap> onRename;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(),
      child: Padding(
        padding: const EdgeInsets.only(right: 9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Text(
              character.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: _characterText,
                fontSize: 22,
                height: 1,
                fontWeight: FontWeight.w800,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 6),
            if (identity.isNotEmpty)
              Text(
                identity,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: const TextStyle(
                  color: _characterGold,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .7,
                ),
              ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                Flexible(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: stars,
                  ),
                ),
                const SizedBox(width: 6),
                _CharacterStarUpgradeAction(
                  compact: true,
                  star: star,
                  fragments: fragments,
                  busy: upgrading,
                  onTap: onUpgrade,
                ),
              ],
            ),
            if (onToggleCooperation != null && onLearn != null) ...<Widget>[
              const SizedBox(height: 9),
              _CharacterCompanionSkillsPanel(
                skills: companionSkills,
                cooperating: cooperating,
                busy: companionBusy,
                compact: true,
                onToggleCooperation: onToggleCooperation!,
                onLearn: onLearn!,
                onRename: onRename,
              ),
            ],
            if (appearance.isNotEmpty) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                appearance,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: _characterTextSoft.withOpacity(.8),
                  fontSize: 10.5,
                  height: 1.5,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CharacterStageInfo extends StatelessWidget {
  const _CharacterStageInfo({
    required this.character,
    required this.identity,
    required this.appearance,
    required this.stars,
    required this.stats,
    required this.star,
    required this.fragments,
    required this.onUpgrade,
    required this.upgrading,
    required this.companionSkills,
    required this.cooperating,
    required this.companionBusy,
    required this.onToggleCooperation,
    required this.onLearn,
    required this.onRename,
  });

  final NovelCharacter character;
  final String identity;
  final String appearance;
  final Widget stars;
  final List<MapEntry<String, String>> stats;
  final int star;
  final int fragments;
  final VoidCallback onUpgrade;
  final bool upgrading;
  final List<JsonMap> companionSkills;
  final bool cooperating;
  final bool companionBusy;
  final VoidCallback? onToggleCooperation;
  final VoidCallback? onLearn;
  final ValueChanged<JsonMap> onRename;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 24),
      child: DecoratedBox(
        decoration: const BoxDecoration(),
        child: Padding(
          padding: const EdgeInsets.only(left: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                character.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _characterText,
                  fontSize: 34,
                  height: 1,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.6,
                ),
              ),
              if (identity.isNotEmpty) ...<Widget>[
                const SizedBox(height: 7),
                Text(
                  identity,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _characterTextSoft,
                    fontSize: 9.5,
                    letterSpacing: .7,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Flexible(child: stars),
                  const SizedBox(width: 9),
                  _CharacterStarUpgradeAction(
                    star: star,
                    fragments: fragments,
                    busy: upgrading,
                    onTap: onUpgrade,
                  ),
                ],
              ),
              if (onToggleCooperation != null && onLearn != null) ...<Widget>[
                const SizedBox(height: 8),
                _CharacterCompanionSkillsPanel(
                  skills: companionSkills,
                  cooperating: cooperating,
                  busy: companionBusy,
                  onToggleCooperation: onToggleCooperation!,
                  onLearn: onLearn!,
                  onRename: onRename,
                ),
              ],
              if (appearance.isNotEmpty) ...<Widget>[
                const SizedBox(height: 15),
                const Text(
                  '形象',
                  style: TextStyle(
                    color: _characterText,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  appearance,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _characterTextSoft.withOpacity(.88),
                    fontSize: 9.3,
                    height: 1.55,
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

class _CharacterInlineChat extends StatefulWidget {
  const _CharacterInlineChat({
    required this.controller,
    required this.character,
    this.dense = false,
    this.messageLeftInset = 0,
    this.messageRightInset = 0,
  });

  final NovelGameController controller;
  final NovelCharacter character;
  final bool dense;

  /// 只限制聊天记录显示区；底部输入框始终保持父级提供的完整宽度。
  /// 手机横屏时把记录区压进立绘下半部，竖屏 / PC 默认仍为 0。
  final double messageLeftInset;
  final double messageRightInset;

  @override
  State<_CharacterInlineChat> createState() => _CharacterInlineChatState();
}

class _CharacterInlineChatState extends State<_CharacterInlineChat> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<_NovelCharacterChatLine> _messages = <_NovelCharacterChatLine>[];
  bool _loading = true;
  bool _sending = false;
  String _errorText = '';
  int _requestTicket = 0;
  int _lineSequence = 0;

  String get _characterKey => widget.character.id.trim().isNotEmpty
      ? widget.character.id.trim()
      : widget.character.name.trim();

  bool get _canChat =>
      !widget.character.isMain && widget.character.id.trim().isNotEmpty;

  _NovelCharacterChatLine _newLine({
    required String role,
    required String text,
    bool animate = false,
  }) {
    return _NovelCharacterChatLine(
      id: ++_lineSequence,
      role: role,
      text: text,
      animate: animate,
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_loadHistory());
    });
  }

  @override
  void didUpdateWidget(covariant _CharacterInlineChat oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldKey = oldWidget.character.id.trim().isNotEmpty
        ? oldWidget.character.id.trim()
        : oldWidget.character.name.trim();
    if (oldKey != _characterKey) {
      _requestTicket++;
      if (_sending) {
        unawaited(oldWidget.controller.cancelNovelCharacterChatStream());
      }
      _controller.clear();
      _messages.clear();
      _loading = true;
      _sending = false;
      _errorText = '';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_loadHistory());
      });
    }
  }

  @override
  void dispose() {
    _requestTicket++;
    if (_sending) {
      unawaited(widget.controller.cancelNovelCharacterChatStream());
    }
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  List<_NovelCharacterChatLine> _parseHistory(JsonMap payload) {
    final result = <_NovelCharacterChatLine>[];
    for (final raw in asJsonList(payload['messages'])) {
      final item = asJsonMap(raw);
      final role = stringValue(item['role']).trim().toLowerCase();
      if (role != 'user' && role != 'assistant') continue;

      final parts = <String>[];
      if (role == 'assistant') {
        for (final rawPart in asJsonList(item['messages'])) {
          final part = rawPart is Map
              ? stringValue(
                  asJsonMap(rawPart)['text'] ??
                      asJsonMap(rawPart)['content'] ??
                      asJsonMap(rawPart)['message'],
                ).trim()
              : stringValue(rawPart).trim();
          if (part.isNotEmpty) parts.add(part);
        }
      }
      if (parts.isEmpty) {
        final content = stringValue(item['content']).trim();
        if (content.isNotEmpty) parts.add(content);
      }
      for (final text in parts) {
        result.add(
          _newLine(
            role: role,
            text: text,
          ),
        );
      }
    }
    return result;
  }

  Future<void> _loadHistory() async {
    final ticket = ++_requestTicket;
    if (!_canChat) {
      if (!mounted || ticket != _requestTicket) return;
      setState(() {
        _messages.clear();
        _loading = false;
        _sending = false;
        _errorText = '';
      });
      return;
    }

    setState(() {
      _loading = true;
      _errorText = '';
    });
    try {
      final payload = await widget.controller.fetchNovelCharacterChatHistory(
        widget.character.id,
        limit: 50,
      );
      if (!mounted || ticket != _requestTicket) return;
      final history = _parseHistory(payload);
      final affection = intValue(payload['affection'], -1);
      if (affection >= 0) {
        widget.controller.applyNovelCharacterChatEvent(<String, dynamic>{
          'type': 'affection_update',
          'character_instance_id': widget.character.id,
          'character_name': widget.character.name,
          'affection': affection,
        });
      }
      if (!mounted || ticket != _requestTicket) return;
      setState(() {
        _messages
          ..clear()
          ..addAll(history);
        _loading = false;
      });
      _scrollToBottom(jump: true);
    } catch (error) {
      if (!mounted || ticket != _requestTicket) return;
      setState(() {
        _loading = false;
        _errorText = error is NovelBackendException
            ? error.message
            : '聊天记录加载失败：$error';
      });
    }
  }

  Future<void> _appendAssistantText(
    String text, {
    required int ticket,
    required int partIndex,
    required int previousPartLength,
  }) async {
    final value = text.trim();
    if (value.isEmpty) return;

    if (partIndex > 0) {
      final pauseMs = math.min(900, 320 + previousPartLength * 16).toInt();
      await Future<void>.delayed(Duration(milliseconds: pauseMs));
      if (!mounted || ticket != _requestTicket) return;
    }

    setState(() {
      _messages.add(
        _newLine(role: 'assistant', text: value, animate: true),
      );
    });
    _scrollToBottom();
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _loading || _sending || !_canChat) return;

    final characterId = widget.character.id.trim();
    final ticket = ++_requestTicket;
    setState(() {
      _messages.add(_newLine(role: 'user', text: text, animate: true));
      _sending = true;
      _errorText = '';
    });
    _controller.clear();
    _scrollToBottom();

    var receivedReply = false;
    var replyPartIndex = 0;
    var previousReplyLength = 0;
    try {
      await for (final event
          in widget.controller.sendNovelCharacterChatStream(
        characterInstanceId: characterId,
        message: text,
      )) {
        if (!mounted || ticket != _requestTicket) return;
        final type = stringValue(event['type']).trim().toLowerCase();
        if (type == 'chat_message' || type == 'content') {
          final reply = stringValue(
            event['text'] ?? event['content'] ?? event['message'],
          );
          if (reply.trim().isNotEmpty) {
            receivedReply = true;
            await _appendAssistantText(
              reply,
              ticket: ticket,
              partIndex: replyPartIndex,
              previousPartLength: previousReplyLength,
            );
            previousReplyLength = reply.trim().length;
            replyPartIndex++;
          }
        } else if (type == 'affection_update') {
          widget.controller.applyNovelCharacterChatEvent(event);
        } else if (type == 'error' || type == 'empty_reply') {
          throw NovelBackendException(
            stringValue(event['message'], '角色回复失败，请重试'),
            code: stringValue(event['code']),
            details: event,
          );
        }
      }
      if (!mounted || ticket != _requestTicket) return;
      if (!receivedReply) {
        throw const NovelBackendException('没有收到角色回复，请重试');
      }
    } catch (error) {
      if (!mounted || ticket != _requestTicket) return;
      setState(() {
        _errorText = error is NovelBackendException
            ? error.message
            : '发送失败：$error';
      });
    } finally {
      if (mounted && ticket == _requestTicket) {
        setState(() => _sending = false);
        _scrollToBottom();
      }
    }
  }

  void _scrollToBottom({bool jump = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final target = _scrollController.position.maxScrollExtent;
      if (jump) {
        _scrollController.jumpTo(target);
      } else {
        _scrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final desktopMode = widget.controller.desktopMode && !widget.dense;
    return Column(
      children: <Widget>[
        Expanded(
          // 横屏 dense 模式只收窄“聊天记录”本身，让它覆盖在立绘下半部；
          // 下方输入框仍处在 Column 外层，因此继续占用原来的完整宽度。
          child: Padding(
            padding: EdgeInsets.only(
              left: widget.dense ? widget.messageLeftInset : 0,
              right: widget.dense ? widget.messageRightInset : 0,
            ),
            child: Container(
              margin: EdgeInsets.only(bottom: widget.dense ? 5 : 8),
              // 横屏、竖屏和桌面统一取消聊天区的大面积渐变/ShaderMask 遮罩。
              // 对话直接覆盖在立绘上，可读性由消息文字描边负责。
              child: ListView.separated(
                controller: _scrollController,
                padding: EdgeInsets.fromLTRB(
                  widget.dense ? 3 : 6,
                  widget.dense ? 3 : 14,
                  widget.dense ? 3 : 6,
                  widget.dense ? 4 : 18,
                ),
                itemCount: _messages.isEmpty ? 1 : _messages.length,
                separatorBuilder: (_, __) =>
                    SizedBox(height: widget.dense ? 3 : 9),
                itemBuilder: (context, index) {
                  if (_messages.isEmpty) {
                    // 空聊天保持画面干净，不再显示引导文案。
                    if (!_loading && _canChat) {
                      return const SizedBox.shrink();
                    }
                    return Padding(
                      padding: const EdgeInsets.only(top: 22),
                      child: Text(
                        _loading ? '正在读取对话…' : '主角不能与自己私聊',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: widget.dense
                              ? _characterTextSoft
                              : _characterTextMuted,
                          fontSize: widget.dense ? 9.2 : 10.5,
                        ),
                      ),
                    );
                  }
                  final message = _messages[index];
                  final line = _CharacterChatLineView(
                    message: message,
                    desktopMode: desktopMode,
                    dense: widget.dense,
                  );
                  if (!message.animate) return line;
                  return TweenAnimationBuilder<double>(
                    key: ValueKey<int>(message.id),
                    tween: Tween<double>(begin: 0, end: 1),
                    duration: Duration(
                      milliseconds: message.isUser ? 180 : 300,
                    ),
                    curve: Curves.easeOutCubic,
                    builder: (context, value, child) {
                      return Opacity(
                        opacity: value,
                        child: Transform.translate(
                          offset: Offset(0, (1 - value) * 7),
                          child: child,
                        ),
                      );
                    },
                    child: line,
                  );
                },
              ),
            ),
          ),
        ),
        if (_errorText.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    _errorText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFE8A6A6),
                      fontSize: 9.5,
                    ),
                  ),
                ),
                if (!_sending)
                  InkWell(
                    onTap: _loadHistory,
                    child: const Padding(
                      padding: EdgeInsets.only(left: 8),
                      child: Text(
                        '重新加载',
                        style: TextStyle(
                          color: _characterGold,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),

        Container(
          height: widget.dense ? 34 : (desktopMode ? 38 : 46),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            // 用轻量半透明底色保证立绘上的可读性，不再依赖黑色文字描边。
            color: _characterInk.withOpacity(widget.dense ? .42 : .34),
            borderRadius: BorderRadius.zero,
            border: Border.all(
              color: _characterLine,
            ),
          ),
          child: Row(
            children: <Widget>[
              const SizedBox(width: 14),
              Expanded(
                child: TextField(
                  controller: _controller,
                  enabled: _canChat && !_loading && !_sending,
                  onSubmitted: (_) => _send(),
                  textInputAction: TextInputAction.send,
                  cursorColor: _characterGold,
                  style: TextStyle(
                    color: _characterText,
                    fontSize: widget.dense ? 11.5 : 13,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: !_canChat
                        ? '主角不能与自己私聊'
                        : _sending
                            ? '${widget.character.name}正在回复…'
                            : '输入想说的话…',
                    hintStyle: TextStyle(
                      color: _characterTextMuted,
                      fontSize: 12.5,
                    ),
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(vertical: widget.dense ? 6 : 10),
                  ),
                ),
              ),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: _canChat && !_loading && !_sending ? _send : null,
                  borderRadius: BorderRadius.zero,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: _sending
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.5,
                              color: _characterGold,
                            ),
                          )
                        : Icon(
                            Icons.send_rounded,
                            size: 18,
                            color: _canChat && !_loading
                                ? _characterTextSoft
                                : _characterTextMuted,
                          ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
            ],
          ),
        ),
      ],
    );
  }
}

class _NovelCharacterChatLine {
  const _NovelCharacterChatLine({
    required this.id,
    required this.role,
    required this.text,
    this.animate = false,
  });

  final int id;
  final String role;
  final String text;
  final bool animate;

  bool get isUser => role == 'user';
}

class _CharacterChatLineView extends StatelessWidget {
  const _CharacterChatLineView({
    required this.message,
    required this.desktopMode,
    this.dense = false,
  });

  final _NovelCharacterChatLine message;
  final bool desktopMode;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: message.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: desktopMode
              ? 460
              : dense
                  ? MediaQuery.sizeOf(context).width * .46
                  : MediaQuery.sizeOf(context).width * .84,
        ),
        padding: EdgeInsets.symmetric(
          horizontal: dense ? 8 : 12,
          vertical: dense ? 5 : 9,
        ),
        decoration: BoxDecoration(
          color: message.isUser
              ? _characterBlue.withOpacity(dense ? .38 : .42)
              // NPC 气泡只保留轻薄的半透明层，不再用大面积深黑遮住立绘。
              : _characterInkSoft.withOpacity(dense ? .20 : .24),
          borderRadius: BorderRadius.circular(2),
          border: Border.all(
            color: message.isUser
                ? _characterBlueBright.withOpacity(.30)
                : Colors.white.withOpacity(.14),
          ),
        ),
        child: Text(
          message.text,
          style: TextStyle(
            color: _characterText,
            fontSize: dense ? 10.6 : (desktopMode ? 11.8 : 13),
            height: dense ? 1.34 : 1.5,
            fontFamily: 'MiSans',
            // 气泡自身提供对比度，文字保持纯净，不再使用黑色描边。
          ),
        ),
      ),
    );
  }
}

class _CharacterOrbitPainter extends CustomPainter {
  const _CharacterOrbitPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * .43, size.height * .52);
    final orbitPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .75
      ..color = _characterGold.withOpacity(.12);
    final bluePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = _characterBlueBright.withOpacity(.12);
    final radius = math.min(size.width, size.height) * .47;
    canvas.drawCircle(center, radius, orbitPaint);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius * .78),
      -math.pi * .72,
      math.pi * 1.15,
      false,
      bluePaint,
    );
    canvas.drawLine(
      Offset(size.width * .08, size.height * .91),
      Offset(size.width * .67, size.height * .91),
      orbitPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _CharacterOrbitPainter oldDelegate) => false;
}

class _CharacterGameDetail extends StatelessWidget {
  const _CharacterGameDetail({
    required this.character,
    required this.characters,
    required this.owned,
    required this.recruitable,
    required this.fragments,
    required this.star,
    required this.summary,
    required this.compact,
    required this.onSelect,
    required this.onSummon,
  });

  final NovelCharacter character;
  final List<NovelCharacter> characters;
  final bool owned;
  final bool recruitable;
  final int fragments;
  final int star;
  final String summary;
  final bool compact;
  final ValueChanged<NovelCharacter> onSelect;
  final VoidCallback onSummon;

  @override
  Widget build(BuildContext context) {
    final fallbackAsset = character.gender.trim() == '男'
        ? 'assets/images/portrait_male.png'
        : 'assets/images/portrait_female.png';
    final identity = stringValue(
      character.status['identity'] ?? character.persona['identity'],
    ).trim();
    String stat(List<String> keys) {
      for (final key in keys) {
        final value = character.status[key];
        if (value != null && value.toString().trim().isNotEmpty) {
          return value.toString();
        }
      }
      return '—';
    }

    final stats = <MapEntry<String, String>>[
      MapEntry<String, String>('生命', stat(<String>['hp', 'health', 'max_hp'])),
      MapEntry<String, String>('攻击', stat(<String>['attack', 'strength'])),
      MapEntry<String, String>('防御', stat(<String>['defense', 'tenacity'])),
      MapEntry<String, String>('敏捷', stat(<String>['agility', 'speed'])),
      MapEntry<String, String>('暴击', stat(<String>['critical', 'crit_rate'])),
      MapEntry<String, String>('好感', '${character.affection}'),
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(-.18, .05),
          radius: 1.05,
          colors: <Color>[
            _characterBlue.withOpacity(.2),
            const Color(0x00171B22),
          ],
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          if (!compact)
            Positioned(
              left: 2,
              top: 26,
              bottom: 26,
              width: 54,
              child: _CharacterPortraitRail(
                characters: characters,
                selected: character,
                onSelect: onSelect,
              ),
            ),
          Positioned(
            left: compact ? -75 : 64,
            top: compact ? 22 : 2,
            bottom: -12,
            width: compact ? 300 : 540,
            child: NovelArtwork(
              url: CdnUtil.resize(
                character.portraitUrl.trim().isNotEmpty
                    ? character.portraitUrl
                    : character.avatarUrl,
                width: 1100,
              ),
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
          Positioned(
            left: compact ? 128 : 420,
            top: 30,
            bottom: 30,
            width: 1,
            child: ColoredBox(color: _characterGold.withOpacity(.11)),
          ),
          Positioned(
            right: compact ? 10 : 28,
            top: compact ? 15 : 28,
            bottom: compact ? 15 : 28,
            width: compact ? 190 : 370,
            child: Padding(
              padding: EdgeInsets.only(left: compact ? 12 : 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    character.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _characterText,
                      fontSize: compact ? 25 : 38,
                      height: 1,
                      fontWeight: FontWeight.w700,
                      letterSpacing: compact ? 1 : 2,
                    ),
                  ),
                  if (identity.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 8),
                    Text(
                      identity,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _characterTextMuted,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: .6,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  if (owned)
                    _CharacterArchiveStars(star: star)
                  else
                    Text(
                      '碎片  $fragments / $_characterRecruitFragmentsRequired',
                      style: const TextStyle(
                        color: _characterTextSoft,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1,
                      ),
                    ),
                  Container(
                    height: 1,
                    margin: const EdgeInsets.symmetric(vertical: 13),
                    color: _characterGold.withOpacity(.42),
                  ),
                  const Text(
                    '属性',
                    style: TextStyle(
                      color: _characterText,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Wrap(
                    spacing: 5,
                    runSpacing: 5,
                    children: stats.map((entry) {
                      return Container(
                        width: compact ? 82 : 164,
                        height: 25,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        color: Colors.white.withOpacity(.045),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                entry.key,
                                style: const TextStyle(
                                  color: _characterTextMuted,
                                  fontSize: 8.5,
                                ),
                              ),
                            ),
                            Text(
                              entry.value,
                              style: const TextStyle(
                                color: _characterText,
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 13),
                  const Text(
                    '记忆',
                    style: TextStyle(
                      color: _characterText,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      child: Text(
                        summary,
                        style: TextStyle(
                          color: _characterTextSoft.withOpacity(.9),
                          fontSize: compact ? 9.3 : 10.5,
                          height: 1.65,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ),
                  ),
                  if (!owned && recruitable) ...<Widget>[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: fragments / _characterRecruitFragmentsRequired,
                        minHeight: 3,
                        backgroundColor: Colors.white.withOpacity(.08),
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          _characterBlueBright,
                        ),
                      ),
                    ),
                    const SizedBox(height: 9),
                    _CharacterDetailButton(
                      label: '前往鲜花结缘',
                      primary: true,
                      onTap: onSummon,
                    ),
                  ] else if (!owned)
                    const _CharacterLockedNotice(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CharacterDetailButton extends StatelessWidget {
  const _CharacterDetailButton({
    required this.label,
    required this.onTap,
    this.primary = false,
    this.enabled = true,
  });

  final String label;
  final VoidCallback onTap;
  final bool primary;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(2),
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: !enabled
                ? Colors.white.withOpacity(.035)
                : primary
                    ? _characterBlue.withOpacity(.78)
                    : Colors.white.withOpacity(.065),
            border: Border.all(
              color: primary && enabled
                  ? _characterGold.withOpacity(.55)
                  : Colors.white.withOpacity(.08),
            ),
            borderRadius: BorderRadius.circular(2),
          ),
          child: Center(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: enabled ? _characterText : _characterTextMuted,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CharacterLockedNotice extends StatelessWidget {
  const _CharacterLockedNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(.04),
        borderRadius: BorderRadius.circular(2),
      ),
      child: const Text(
        '该角色暂不可结缘',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: _characterTextMuted,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
