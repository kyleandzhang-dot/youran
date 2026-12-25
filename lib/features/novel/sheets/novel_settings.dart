part of '../novel_sheets.dart';

// ============================================================================
// 偏好设置页
// 页面入口 / 对外入口：
//   - showNovelSettingsSheet(...)
// 其余以下划线 `_` 开头的类型/方法均为该页面内部实现或共享私有实现。
// ============================================================================

const Color _novelDrawerAccent = NovelPalette.accent;

bool _settingsCompactLandscape(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return size.width > size.height && size.height < 520;
}

Future<void> showNovelSettingsSheet(
  BuildContext context,
  NovelGameController controller, {
  required bool immersiveMode,
  required Future<void> Function(bool immersiveMode) onReadingModeChanged,
  bool isAdmin = false,
  NovelDeveloperPreviewActions? developerPreview,
}) async {
  final panel = _SettingsPanel(
    controller: controller,
    immersiveMode: immersiveMode,
    onReadingModeChanged: onReadingModeChanged,
    isAdmin: isAdmin,
    developerPreview: developerPreview,
  );

  // Reading mode can rotate the device. Keep the same route and panel state.
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '关闭偏好设置',
    barrierColor: DreamTheme.scrim,
    transitionDuration: const Duration(milliseconds: 230),
    pageBuilder: (_, __, ___) => panel,
    transitionBuilder: (_, animation, __, child) => Align(
      alignment: Alignment.centerRight,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).chain(CurveTween(curve: Curves.easeOutCubic)).animate(animation),
        child: child,
      ),
    ),
  );
}

class _SettingsDrawerScaffold extends StatelessWidget {
  const _SettingsDrawerScaffold({
    required this.title,
    required this.child,
    this.onBack,
  });
  final String title;
  final Widget child;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final compact = _settingsCompactLandscape(context);
    final margin = compact ? 16.0 : 22.0;
    return Column(
      children: [
        SizedBox(
          height: compact ? 48 : 64,
          child: Padding(
            padding: EdgeInsets.only(
              left: onBack == null ? margin : 6,
              right: margin - 12,
            ),
            child: Row(
              children: [
                if (onBack != null)
                  IconButton(
                    tooltip: '返回',
                    onPressed: onBack,
                    icon: const Icon(LucideIcons.chevronLeft, size: 20),
                  ),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: compact ? 17 : 20,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '关闭偏好设置',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(LucideIcons.x, size: 20),
                ),
              ],
            ),
          ),
        ),
        Expanded(child: child),
      ],
    );
  }
}

class _SettingsPanel extends StatefulWidget {
  const _SettingsPanel({
    required this.controller,
    required this.immersiveMode,
    required this.onReadingModeChanged,
    required this.isAdmin,
    this.developerPreview,
  });

  final NovelGameController controller;
  final bool immersiveMode;
  final Future<void> Function(bool immersiveMode) onReadingModeChanged;
  final bool isAdmin;
  final NovelDeveloperPreviewActions? developerPreview;

  @override
  State<_SettingsPanel> createState() => _SettingsPanelState();
}

class _SettingsPanelState extends State<_SettingsPanel> {
  NovelGameController get controller => widget.controller;
  bool _showDeveloperTools = false;
  late bool _immersiveMode;

  @override
  void initState() {
    super.initState();
    _immersiveMode = widget.immersiveMode;
    if (controller.settings.artStyle != 'anime') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && controller.settings.artStyle != 'anime') {
          controller.settings.setArtStyle('anime');
        }
      });
    }
  }

  Future<void> _setReadingMode(bool immersiveMode) async {
    if (_immersiveMode == immersiveMode) return;
    setState(() => _immersiveMode = immersiveMode);
    await widget.onReadingModeChanged(immersiveMode);
  }

  String _modelLabel() {
    if (controller.currentNovelModel.isEmpty) return '自动选择';
    for (final model in controller.availableModels) {
      if (model.id == controller.currentNovelModel) return model.name;
    }
    return controller.currentNovelModel.split('/').last;
  }

  bool _showEffects = false;
  bool _stylesOpen = false;
  int _replay = 0;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final compact = _settingsCompactLandscape(context);
    final width = compact
        ? (size.width * .48).clamp(320.0, 390.0)
        : math.min(
            394.0,
            size.width < 440 ? size.width * .94 : size.width * .88,
          );
    final developer = widget.developerPreview;
    final tools = _showDeveloperTools && widget.isAdmin && developer != null;
    // The developer console draws its own dark-only previews and labels.
    final dark = tools || !DreamTheme.light;
    final surface = tools ? const Color(0xff171717) : DreamTheme.panel;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: DreamTheme.green,
          brightness: dark ? Brightness.dark : Brightness.light,
        ).copyWith(
          primary: dark ? DreamTheme.green : DreamTheme.greenInk,
          surface: surface,
          onSurface: dark ? Colors.white : DreamTheme.ink,
        );
    return SizedBox(
      width: width,
      height: double.infinity,
      child: Theme(
        data: Theme.of(context).copyWith(
          colorScheme: scheme,
          brightness: scheme.brightness,
          iconTheme: IconThemeData(
            color: dark ? const Color(0xffb5b8b6) : DreamTheme.muted,
          ),
        ),
        child: Material(
          color: surface,
          elevation: 10,
          shadowColor: Colors.black26,
          child: SafeArea(
            left: false,
            child: tools
                ? _DeveloperToolsPanel(
                    actions: developer,
                    onBack: () => setState(() => _showDeveloperTools = false),
                  )
                : _SettingsDrawerScaffold(
                    title: '偏好设置',
                    child: Column(
                      children: [
                        if (compact)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                            child: _choices(
                              const {'read': '阅读', 'effects': '画面与声音'},
                              _showEffects ? 'effects' : 'read',
                              (key) => setState(
                                () => _showEffects = key == 'effects',
                              ),
                            ),
                          ),
                        Expanded(
                          child: ListenableBuilder(
                            listenable: Listenable.merge([
                              controller,
                              controller.settings,
                            ]),
                            builder: (context, _) => _content(compact),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _content(bool compact) {
    final settings = controller.settings;
    final margin = compact ? 16.0 : 22.0;
    return ListView(
      key: PageStorageKey(
        compact ? (_showEffects ? 'effects' : 'read') : 'preferences',
      ),
      padding: EdgeInsets.fromLTRB(margin, 0, margin, 20),
      children: [
        if (!compact || !_showEffects) ...[
          _sample(compact),
          const SizedBox(height: 10),
          _optionRow(
            '阅读模式',
            _choices(
              const {'standard': '标准', 'immersive': '沉浸'},
              _immersiveMode ? 'immersive' : 'standard',
              (key) => _setReadingMode(key == 'immersive'),
              icons: const {
                'standard': LucideIcons.smartphone,
                'immersive': LucideIcons.monitor,
              },
            ),
          ),
          _fontSize(),
          _optionRow(
            '字体',
            _choices(
              NovelSettingsService.fontLabels,
              settings.fontKey,
              settings.setFont,
              fonts: const {
                'font-misans': 'NovelMiSans',
                'font-song': 'WenJinMinchoP0',
                'font-wenkai': 'LXGWWenKaiGBScreen',
              },
            ),
          ),
          _optionRow(
            '文字速度',
            _choices(
              NovelSettingsService.textSpeedLabels,
              settings.textSpeedKey,
              settings.setTextSpeed,
            ),
          ),
        ],
        if (!compact) _divider(),
        if (!compact || _showEffects) ...[
          _stylePicker(),
          _toggle(Icons.photo_library_outlined, '剧情插画',
              settings.storyIllustrations, settings.setStoryIllustrations),
          const Text('默认使用地图演出。开启后从下一轮开始生成剧情插画，会产生出图费用。',
              style: TextStyle(fontSize: 12, color: Colors.white60)),
          _toggle(Icons.movie_outlined, '地图演出镜头', settings.stageCamera, settings.setStageCamera),
          _toggle(
            LucideIcons.box,
            '3D 效果',
            settings.enable3DEffect,
            settings.setEnable3DEffect,
          ),
          _toggle(
            LucideIcons.cloudRain,
            '天气特效',
            settings.weatherEffectsEnabled,
            settings.setWeatherEffectsEnabled,
          ),
          _toggle(LucideIcons.music, '背景音乐', controller.bgm.enabled, (enabled) {
            unawaited(controller.bgm.setEnabled(enabled));
            setState(() {});
          }),
          _toggle(LucideIcons.keyboard, '打字音效', settings.typingSoundEnabled, (
            enabled,
          ) async {
            await settings.setTypingSoundEnabled(enabled);
            if (!enabled) await controller.bgm.stopTypingSound();
          }),
          _divider(),
          _modelPicker(),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: BehaviorModelPicker(),
          ),
          if (controller.scenario?.title == '燃脉')
            _link(
              LucideIcons.film,
              '燃脉开场漫画 · 播放预览',
              () => showRanmaiOpeningPreview(context),
            ),
          if (widget.isAdmin && widget.developerPreview != null)
            _link(
              LucideIcons.flaskConical,
              '开发者测试',
              () => setState(() => _showDeveloperTools = true),
            ),
        ],
      ],
    );
  }

  Widget _sample(bool compact) {
    final settings = controller.settings;
    const line = '微风掠过山谷，树影轻轻摇晃。';
    final speed = settings.textSpeedCps;
    final duration = speed == 0 || MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : Duration(milliseconds: (line.length * 1000 / speed).round());
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: compact ? 88 : 116,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              'assets/images/bg-anime.webp',
              fit: BoxFit.cover,
              alignment: const Alignment(0, -.12),
              excludeFromSemantics: true,
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Color(0x14000000),
                    Color(0xc2000000),
                  ],
                  stops: [0, .25, 1],
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 4,
              bottom: 5,
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      label: '文字预览，$line',
                      excludeSemantics: true,
                      child: TweenAnimationBuilder<double>(
                        key: ValueKey((speed, _replay)),
                        tween: Tween(begin: 0.0, end: 1.0),
                        duration: duration,
                        builder: (context, progress, _) => Text(
                          line.substring(0, (line.length * progress).round()),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: settings.fontSize,
                            fontFamily: settings.fontFamily,
                            height: 1.45,
                            color: Colors.white,
                            shadows: const [
                              Shadow(color: Colors.black54, blurRadius: 4),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '重播文字预览',
                    onPressed: () => setState(() => _replay++),
                    icon: const Icon(
                      LucideIcons.rotateCcw,
                      color: Colors.white,
                      size: 16,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  TextStyle get _label => TextStyle(
    color: DreamTheme.ink,
    fontSize: 14,
    fontWeight: FontWeight.w500,
  );

  Widget _divider() =>
      Divider(height: 24, thickness: 1, color: DreamTheme.line);

  Widget _optionRow(String title, Widget control) => LayoutBuilder(
    builder: (context, box) {
      final stacked =
          box.maxWidth < 287 || MediaQuery.textScalerOf(context).scale(14) > 16;
      final label = Text(title, style: _label);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [label, const SizedBox(height: 8), control],
              )
            : Row(
                children: [
                  SizedBox(width: 78, child: label),
                  Expanded(child: control),
                ],
              ),
      );
    },
  );

  Widget _choices(
    Map<String, String> items,
    String selected,
    ValueChanged<String> onSelect, {
    Map<String, String> fonts = const {},
    Map<String, IconData> icons = const {},
  }) {
    return Material(
      color: DreamTheme.field,
      borderRadius: BorderRadius.circular(9),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Row(
          children: [
            for (final e in items.entries)
              Expanded(
                child: Semantics(
                  selected: e.key == selected,
                  button: true,
                  child: Material(
                    borderRadius: BorderRadius.circular(7),
                    color: e.key == selected
                        ? (DreamTheme.light
                              ? Colors.white
                              : const Color(0xff393b39))
                        : Colors.transparent,
                    elevation: e.key == selected ? 1 : 0,
                    shadowColor: Colors.black26,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(7),
                      onTap: () => onSelect(e.key),
                      child: Container(
                        alignment: Alignment.center,
                        height: 34,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (icons[e.key] != null) ...[
                                Icon(
                                  icons[e.key],
                                  size: 15,
                                  color: e.key == selected
                                      ? DreamTheme.accent
                                      : DreamTheme.muted,
                                ),
                                const SizedBox(width: 6),
                              ],
                              Text(
                                e.value,
                                style: TextStyle(
                                  fontFamily: fonts[e.key],
                                  fontSize: 13,
                                  color: e.key == selected
                                      ? DreamTheme.accent
                                      : DreamTheme.muted,
                                  fontWeight: e.key == selected
                                      ? FontWeight.w600
                                      : FontWeight.w400,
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
          ],
        ),
      ),
    );
  }

  Widget _fontSize() {
    final settings = controller.settings;
    final size = settings.fontSize.round().clamp(8, 20);
    return _optionRow(
      '字号',
      Row(
        children: [
          IconButton(
            tooltip: '减小字号',
            onPressed: size > 8 ? () => settings.setFontSize(size - 1.0) : null,
            icon: const Icon(LucideIcons.minus, size: 16),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: DreamTheme.green,
                inactiveTrackColor: DreamTheme.line,
                thumbColor: DreamTheme.green,
                trackHeight: 4,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                tickMarkShape: SliderTickMarkShape.noTickMark,
              ),
              child: Slider(
                value: size.toDouble(),
                min: 8,
                max: 20,
                divisions: 12,
                onChanged: settings.setFontSize,
                semanticFormatterCallback: (n) => '字号 ${n.round()}',
              ),
            ),
          ),
          IconButton(
            tooltip: '增大字号',
            onPressed: size < 20
                ? () => settings.setFontSize(size + 1.0)
                : null,
            icon: const Icon(LucideIcons.plus, size: 16),
          ),
          SizedBox(
            width: 27,
            child: Text(
              '$size',
              textAlign: TextAlign.end,
              style: _label.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(IconData icon, String title, Widget trailing) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 48),
    child: Row(
      children: [
        Icon(icon, color: DreamTheme.muted, size: 18),
        const SizedBox(width: 12),
        Expanded(child: Text(title, style: _label)),
        trailing,
      ],
    ),
  );

  Widget _toggle(
    IconData icon,
    String title,
    bool value,
    ValueChanged<bool> change,
  ) {
    return MergeSemantics(
      child: InkWell(
        onTap: () => change(!value),
        child: _row(
          icon,
          title,
          Transform.scale(
            scale: .84,
            alignment: Alignment.centerRight,
            child: Switch(
              value: value,
              onChanged: change,
              activeTrackColor: DreamTheme.green,
              activeThumbColor: Colors.white,
              inactiveTrackColor: DreamTheme.light
                  ? const Color(0xffd6dad7)
                  : const Color(0xff484a49),
              inactiveThumbColor: Colors.white,
              trackOutlineColor: const WidgetStatePropertyAll(
                Colors.transparent,
              ),
              thumbIcon: const WidgetStatePropertyAll(
                Icon(Icons.circle, color: Colors.white, size: 10),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _link(IconData icon, String title, VoidCallback onTap) => InkWell(
    onTap: onTap,
    child: _row(
      icon,
      title,
      Icon(LucideIcons.chevronRight, color: DreamTheme.muted, size: 16),
    ),
  );

  Widget _stylePicker() {
    const styles = [
      ('动漫', 'anime'),
      ('3D', '3d'),
      ('写实', 'realistic'),
      ('梦幻', 'painterly'),
    ];
    return Column(
      children: [
        Semantics(
          expanded: _stylesOpen,
          button: true,
          child: InkWell(
            onTap: () => setState(() => _stylesOpen = !_stylesOpen),
            child: _row(
              LucideIcons.image,
              '画面风格',
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '动漫',
                    style: _label.copyWith(
                      color: DreamTheme.muted,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    _stylesOpen
                        ? LucideIcons.chevronUp
                        : LucideIcons.chevronDown,
                    color: DreamTheme.muted,
                    size: 16,
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 170),
          alignment: Alignment.topCenter,
          child: !_stylesOpen
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(bottom: 10, top: 4),
                  child: LayoutBuilder(
                    builder: (context, box) => Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final (name, asset) in styles)
                          SizedBox(
                            width: (box.maxWidth - 10) / 2,
                            height: 80,
                            child: Semantics(
                              label: asset == 'anime'
                                  ? '当前画风，动漫'
                                  : '$name，暂未开放',
                              excludeSemantics: true,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    Image.asset(
                                      'assets/images/bg-$asset.webp',
                                      fit: BoxFit.cover,
                                    ),
                                    DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            asset == 'anime'
                                                ? Colors.transparent
                                                : Colors.black38,
                                            Colors.black87,
                                          ],
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      left: 10,
                                      bottom: 8,
                                      right: 10,
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              name,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 13,
                                              ),
                                            ),
                                          ),
                                          if (asset == 'anime')
                                            const Icon(
                                              LucideIcons.check,
                                              size: 17,
                                              color: DreamTheme.green,
                                            )
                                          else
                                            const Tooltip(
                                              message: '暂未开放',
                                              child: Icon(
                                                LucideIcons.lock,
                                                size: 13,
                                                color: Colors.white70,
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
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _modelPicker() {
    final enabled =
        controller.availableModels.isNotEmpty && !controller.isChangingModel;
    return PopupMenuButton<String>(
      tooltip: '选择模型',
      enabled: enabled,
      color: DreamTheme.panel,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      onSelected: controller.setNovelModel,
      itemBuilder: (_) => [
        for (final model in controller.availableModels)
          PopupMenuItem(
            value: model.id,
            child: Row(
              children: [
                Expanded(child: Text(model.name, style: _label)),
                if (model.id == controller.currentNovelModel)
                  Icon(LucideIcons.check, size: 16, color: DreamTheme.accent),
              ],
            ),
          ),
      ],
      child: _row(
        LucideIcons.cpu,
        '生成模型',
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 138),
              child: Text(
                _modelLabel(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _label.copyWith(color: DreamTheme.muted, fontSize: 13),
              ),
            ),
            if (enabled) ...[
              const SizedBox(width: 6),
              Icon(LucideIcons.chevronDown, size: 16, color: DreamTheme.muted),
            ],
          ],
        ),
      ),
    );
  }
}

class _CleanSettingsCard extends StatelessWidget {
  const _CleanSettingsCard({
    required this.child,
    this.padding = const EdgeInsets.symmetric(vertical: 13),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.transparent,
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha: .12), width: 1),
          bottom: BorderSide(color: Colors.white.withValues(alpha: .12), width: 1),
        ),
      ),
      child: child,
    );
  }
}
