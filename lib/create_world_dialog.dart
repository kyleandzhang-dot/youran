import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'dream_theme.dart';
import 'dream_guide.dart';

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

class _CreateWorldDialogState extends State<CreateWorldDialog> {
  String _selectedMode = 'novel';
  static const String _qualityMode = 'standard';

  final TextEditingController _controller = TextEditingController();

  bool _isLoading = false;
  String? _requestError;
  String _clientRequestId = _newWorldClientRequestId();
  String? _lastSubmission;
  String _narrativeMode = '自动';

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

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _handleCreate([
    Map<String, String> preferences = const {},
  ]) async {
    final idea = _controller.text.trim();
    if (_isLoading || idea.isEmpty) return;

    if (ApiClient.instance.accessToken == null ||
        ApiClient.instance.accessToken!.trim().isEmpty) {
      _showRequestError('请先登录');
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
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

      if (_narrativeMode != '自动') {
        preferences = {...preferences, '叙事模式': _narrativeMode};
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

      widget.onTaskSubmitted?.call(taskId);
      if (mounted) Navigator.of(context).pop(taskId);
    } on ApiException catch (error) {
      if (!mounted) return;
      _showRequestError(error.message);
    } catch (error) {
      if (!mounted) return;
      _showRequestError('生成失败：$error');
    } finally {
      if (mounted) {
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

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).shortestSide < 480;
    final gutter = compact ? 18.0 : 28.0;
    final cinema = _selectedMode == 'cinema';
    return PopScope(
      canPop: !_isLoading,
      child: Dialog(
        backgroundColor: DreamTheme.panel,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        insetPadding: EdgeInsets.symmetric(
          horizontal: compact ? 14 : 28,
          vertical: 12,
        ),
        constraints: const BoxConstraints(maxWidth: 532),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: DreamTheme.line, width: .7),
        ),
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(
            gutter,
            compact ? 12 : 18,
            gutter,
            gutter,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '创建梦境',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: compact ? 23 : 26,
                        letterSpacing: 1.8,
                        color: DreamTheme.text,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: _isLoading ? null : () => Navigator.pop(context),
                    icon: Icon(
                      LucideIcons.x,
                      size: 19,
                      color: DreamTheme.muted,
                    ),
                  ),
                ],
              ),
              SizedBox(height: compact ? 10 : 16),
              if (CreateWorldDialog.cinemaEnabled) ...[
                Row(
                  children: [_mode('novel', '互动梦境'), _mode('cinema', '电影模式')],
                ),
                const SizedBox(height: 12),
              ],
              if (!cinema) ...[
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final mode in const ['自动', '强剧情', '半开放', '自由探索'])
                      ChoiceChip(
                        selected: mode == _narrativeMode,
                        showCheckmark: false,
                        label: Text(mode),
                        visualDensity: VisualDensity.compact,
                        onSelected: _isLoading
                            ? null
                            : (_) => setState(() => _narrativeMode = mode),
                      ),
                  ],
                ),
                Text(switch (_narrativeMode) {
                  '强剧情' => '按六幕主线推进，保留明确结局。',
                  '半开放' => '保留主线方向，遇到事件可以参与，也可以离开。',
                  '自由探索' => '不设主线，跟随兴趣探索当地生活与人物。',
                  _ => '根据你的设定选择叙事方式，未指定时默认半开放。',
                }, style: TextStyle(color: DreamTheme.muted, fontSize: 12)),
                const SizedBox(height: 14),
              ],
              DreamGuide(
                key: ValueKey(_selectedMode),
                cinema: cinema,
                idea: _controller,
                busy: _isLoading,
                post: _post,
                onSubmit: _handleCreate,
                error: _requestError,
                onEdited: () {
                  if (_requestError != null) {
                    setState(() => _requestError = null);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _mode(String id, String title) {
    final selected = id == _selectedMode;
    return Semantics(
      selected: selected,
      child: TextButton(
        onPressed: _isLoading
            ? null
            : () => setState(() {
                _selectedMode = id;
                _requestError = null;
              }),
        style: TextButton.styleFrom(
          foregroundColor: selected ? DreamTheme.accent : DreamTheme.muted,
          backgroundColor: selected ? DreamTheme.field : Colors.transparent,
        ),
        child: Text(title),
      ),
    );
  }
}
