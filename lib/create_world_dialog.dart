import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'dream_theme.dart';
import 'dream_guide.dart';
import 'world_cover.dart';

import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'api/api_client.dart';

String _newWorldClientRequestId() {
  final now = DateTime.now().microsecondsSinceEpoch.toRadixString(16);
  final random = math.Random.secure();
  final partA = random.nextInt(0x7fffffff).toRadixString(16);
  final partB = random.nextInt(0x7fffffff).toRadixString(16);
  return 'world_${now}_$partA$partB';
}

class CreateWorldDialog extends StatefulWidget {
  const CreateWorldDialog({
    super.key,
    this.generatePath = defaultGeneratePath,
    this.onTaskSubmitted,
    this.post,
  });

  static const String defaultGeneratePath = '/chat/ai/generate-scenario/submit';

  static const cinemaEnabled = bool.fromEnvironment('ENABLE_CINEMA_CREATION');

  final DreamPost? post;
  final String generatePath;
  final ValueChanged<String>? onTaskSubmitted;

  /// 提交任务后先通知外层立即显示真实生成进度，再播放“收进左下角”的交接动画。
  static Future<String?> show(
    BuildContext context, {
    String generatePath = defaultGeneratePath,
    ValueChanged<String>? onTaskSubmitted,
  }) {
    return showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '创建梦境',
      barrierColor: DreamTheme.scrim,
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (context, animation, secondaryAnimation) {
        return CreateWorldDialog(
          generatePath: generatePath,
          onTaskSubmitted: onTaskSubmitted,
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.98, end: 1.0).animate(
              CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
            ),
            child: child,
          ),
        );
      },
    );
  }

  @override
  State<CreateWorldDialog> createState() => _CreateWorldDialogState();
}

class _CreateWorldDialogState extends State<CreateWorldDialog>
    with TickerProviderStateMixin {
  String _selectedMode = 'novel';
  static const String _qualityMode = 'standard';

  final TextEditingController _controller = TextEditingController();

  bool _isLoading = false;
  bool _showError = false;
  bool _handoffActive = false;
  String? _requestError;
  late String _clientRequestId;
  String? _lastSubmission;

  Future<Map<String, dynamic>> _post(
    String path, {
    required Map<String, dynamic> body,
  }) {
    if (ApiClient.instance.accessToken?.trim().isNotEmpty != true) {
      throw const ApiException('请先登录');
    }
    return widget.post?.call(path, body: body) ??
        ApiClient.instance.post(path, body: body);
  }

  late final AnimationController _shakeController;
  late final AnimationController _handoffController;

  @override
  void initState() {
    super.initState();
    _clientRequestId = _newWorldClientRequestId();
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _handoffController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 720),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    _shakeController.dispose();
    _handoffController.dispose();
    super.dispose();
  }

  Future<void> _handleCreate([
    Map<String, String> preferences = const {},
  ]) async {
    final idea = _controller.text.trim();
    if (idea.isEmpty) {
      setState(() {
        _showError = true;
        _requestError = null;
      });
      _shakeController.forward(from: 0.0);
      return;
    }

    if (_isLoading || _handoffActive) return;

    if (ApiClient.instance.accessToken == null ||
        ApiClient.instance.accessToken!.trim().isEmpty) {
      _showRequestError('请先登录');
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _showError = false;
      _requestError = null;
      _isLoading = true;
    });

    try {
      if (CreateWorldDialog.cinemaEnabled && _selectedMode == 'cinema') {
        final title = idea.split('\n').first.trim();
        final response = await ApiClient.instance.post(
          '/cinema/works',
          body: <String, dynamic>{
            'title': title.isEmpty ? '未命名电影作品' : title,
            'description': idea,
          },
        );
        final raw = response['data'] is Map ? response['data'] : response;
        final workId = raw is Map ? raw['id']?.toString() : null;
        if (workId == null || workId.isEmpty) {
          throw const ApiException('电影作品创建成功，但没有返回作品ID');
        }
        if (mounted) Navigator.of(context).pop('cinema:$workId');
        return;
      }
      if (ApiClient.instance.userId == null ||
          ApiClient.instance.userId!.trim().isEmpty) {
        throw ApiException('当前登录状态缺少用户ID，请重新登录');
      }

      final signature = jsonEncode([idea, _selectedMode, preferences]);
      if (_lastSubmission != null && _lastSubmission != signature) {
        _clientRequestId = _newWorldClientRequestId();
      }
      _lastSubmission = signature;
      final submitResponse = await _post(
        widget.generatePath,
        body: <String, dynamic>{
          'idea': idea,
          'mode': 'novel',
          if (preferences.isNotEmpty) 'preferences': preferences,
          'quality_mode': _qualityMode,
          'enable_refinement': false,
          'client_request_id': _clientRequestId,
        },
      );

      if (!mounted) return;

      final data = submitResponse['data'] ?? submitResponse;
      final taskId = data['task_id']?.toString().trim();

      if (taskId == null || taskId.isEmpty) {
        throw ApiException('生成任务提交成功，但后端没有返回 task_id');
      }

      // 先把真实任务交给 GameShell：左下角进度立即开始，不等弹窗消失。
      widget.onTaskSubmitted?.call(taskId);

      setState(() {
        _isLoading = false;
        _handoffActive = true;
      });

      // 给用户一个很短的“已接收”确认，再把卡片收进左下角进度区。
      await Future<void>.delayed(const Duration(milliseconds: 260));
      if (!mounted) return;
      await _handoffController.forward(from: 0);
      if (!mounted) return;
      Navigator.of(context).pop(taskId);
    } on ApiException catch (error) {
      if (!mounted) return;
      _showRequestError(error.message);
    } catch (error) {
      if (!mounted) return;
      _showRequestError('生成失败：$error');
    } finally {
      if (mounted && !_handoffActive) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _showRequestError(String message) {
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _requestError = message;
    });
  }

  void _triggerShake() {
    setState(() => _showError = true);
    _shakeController.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;

    return PopScope(
      canPop: !_isLoading && !_handoffActive,
      child: Material(
        color: Colors.transparent,
        child: SafeArea(
          child: AnimatedPadding(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            padding: EdgeInsets.fromLTRB(18, 20, 18, 20 + keyboard),
            child: Center(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: AnimatedBuilder(
                  animation: _handoffController,
                  builder: (context, handoffChild) {
                    final raw = _handoffController.value;
                    final t = Curves.easeInOutCubic.transform(raw);
                    final screen = MediaQuery.sizeOf(context);
                    final targetX = -(screen.width * 0.5 - 92);
                    final targetY = screen.height * 0.5 - 92;
                    final scale = 1.0 - 0.78 * t;
                    final opacity = (1.0 - 0.88 * t).clamp(0.0, 1.0).toDouble();

                    return Transform.translate(
                      offset: Offset(targetX * t, targetY * t),
                      child: Transform.scale(
                        scale: scale,
                        child: Opacity(opacity: opacity, child: handoffChild),
                      ),
                    );
                  },
                  child: AnimatedBuilder(
                    animation: _shakeController,
                    builder: (context, child) {
                      final t = _shakeController.value;
                      final offset = _showError
                          ? math.sin(t * math.pi * 6) * 5 * (1 - t)
                          : 0.0;
                      return Transform.translate(
                        offset: Offset(offset, 0),
                        child: child,
                      );
                    },
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 494),
                      child: Container(
                        width: media.size.width * 0.90,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: DreamTheme.light
                              ? Colors.white
                              : const Color(0xFF161717),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: DreamTheme.line),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: DreamTheme.light ? .13 : .55,
                              ),
                              blurRadius: 36,
                              offset: const Offset(0, 16),
                            ),
                          ],
                        ),
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          child: _handoffActive
                              ? _buildHandoffView()
                              : _buildInputView(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHandoffView() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Column(
        key: ValueKey<String>('handoff'),
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            '梦境已开始生成',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: DreamTheme.text,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          SizedBox(height: 7),
          Text(
            '生成进度将在左下角继续显示',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: DreamTheme.muted,
              fontSize: 12,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputView() {
    final busy = _isLoading || _handoffActive;
    final cinema = CreateWorldDialog.cinemaEnabled && _selectedMode == 'cinema';
    return Column(
      key: const ValueKey<String>('input'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: MediaQuery.sizeOf(context).height < 520 ? 84 : 132,
          child: Stack(
            fit: StackFit.expand,
            children: [
              const WorldCover(title: '梦境', url: '', pixelWidth: 960),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomLeft,
                    end: Alignment.topRight,
                    colors: [Color(0x990e1519), Color(0x070e1519)],
                  ),
                ),
              ),
              const Positioned(
                left: 24,
                bottom: 18,
                child: Text(
                  '创建梦境',
                  style: TextStyle(
                    fontFamily: 'WenJinMinchoP0',
                    fontSize: 28,
                    letterSpacing: 1.5,
                    color: Colors.white,
                  ),
                ),
              ),
              Positioned(
                top: 6,
                right: 6,
                child: IconButton(
                  tooltip: '关闭',
                  onPressed: busy ? null : () => Navigator.pop(context),
                  icon: const Icon(
                    LucideIcons.x,
                    size: 20,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (CreateWorldDialog.cinemaEnabled) ...[
                Row(
                  children: [
                    _mode('novel', '互动梦境', LucideIcons.bookOpen),
                    const SizedBox(width: 10),
                    _mode('cinema', '电影模式', LucideIcons.clapperboard),
                  ],
                ),
                const SizedBox(height: 18),
              ],
              if (!cinema)
                DreamGuide(
                  idea: _controller,
                  busy: busy,
                  post: _post,
                  onSubmit: _handleCreate,
                  error: _requestError,
                  onEdited: () {
                    if (_requestError != null) {
                      setState(() => _requestError = null);
                    }
                  },
                )
              else ...[
                Text(
                  '镜头从哪里开始？',
                  style: TextStyle(
                    color: DreamTheme.text,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                  decoration: BoxDecoration(
                    color: DreamTheme.field,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _showError ? DreamTheme.error : DreamTheme.line,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _controller,
                        readOnly: busy,
                        minLines: 3,
                        maxLines: 7,
                        cursorColor: DreamTheme.accent,
                        textInputAction: TextInputAction.newline,
                        style: TextStyle(
                          color: DreamTheme.ink,
                          fontSize: 14,
                          height: 1.65,
                        ),
                        onChanged: (text) {
                          if (_showError || _requestError != null) {
                            setState(() {
                              _showError = text.trim().isEmpty;
                              _requestError = null;
                            });
                          }
                        },
                        decoration: InputDecoration(
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                          border: InputBorder.none,
                          hintText: '夜班列车驶过海边。玻璃上，乘客的倒影先一步站了起来。',
                          hintStyle: TextStyle(
                            color: DreamTheme.muted,
                            fontSize: 14,
                            height: 1.65,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _controller,
                        builder: (_, value, __) => Text(
                          _showError
                              ? '请先写下梦境设定'
                              : '${value.text.characters.length} 字',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: 12,
                            color: _showError
                                ? DreamTheme.error
                                : DreamTheme.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_requestError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      _requestError!,
                      style: TextStyle(color: DreamTheme.error, fontSize: 13),
                    ),
                  ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: busy
                      ? null
                      : () {
                          if (_controller.text.trim().isEmpty) {
                            _triggerShake();
                            return;
                          }
                          _handleCreate();
                        },
                  style: FilledButton.styleFrom(
                    backgroundColor: DreamTheme.green,
                    foregroundColor: DreamTheme.onGreen,
                    disabledBackgroundColor: DreamTheme.green.withValues(
                      alpha: .65,
                    ),
                    minimumSize: const Size.fromHeight(46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                  child: busy
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: DreamTheme.onGreen,
                          ),
                        )
                      : const Text(
                          '创建电影',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _mode(String id, String title, IconData icon) {
    final selected = id == _selectedMode;
    final color = selected ? DreamTheme.accent : DreamTheme.muted;
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: selected ? color.withValues(alpha: .10) : DreamTheme.field,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(
              color: selected
                  ? color.withValues(alpha: .44)
                  : Colors.transparent,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _isLoading || _handoffActive
                ? null
                : () => setState(() {
                    _selectedMode = id;
                    _requestError = null;
                  }),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 5),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 16, color: color),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        color: color,
                        fontWeight: FontWeight.w600,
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
  }
}
