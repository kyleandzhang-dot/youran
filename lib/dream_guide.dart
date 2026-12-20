import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'api/api_client.dart';
import 'dream_theme.dart';

typedef DreamPost =
    Future<Map<String, dynamic>> Function(
      String path, {
      required Map<String, dynamic> body,
    });

class DreamGuide extends StatefulWidget {
  const DreamGuide({
    super.key,
    required this.idea,
    this.cinema = false,
    required this.busy,
    required this.post,
    required this.onSubmit,
    required this.onEdited,
    required this.error,
  });

  final TextEditingController idea;
  final bool busy;
  final bool cinema;
  final DreamPost post;
  final ValueChanged<Map<String, String>> onSubmit;
  final VoidCallback onEdited;
  final String? error;

  @override
  State<DreamGuide> createState() => _DreamGuideState();
}

class _Question {
  _Question(Map data)
    : topic = data['topic'] as String,
      text = data['question'] as String,
      options = List<String>.from(data['options'] as List),
      multiple = data['multiple'] == true;

  final String topic;
  final String text;
  final List<String> options;
  final bool multiple;
}

enum _Step { idea, asking, review }

class _DreamGuideState extends State<DreamGuide> {
  final _answers = <String, String>{};
  final _selected = <String>{};
  final _custom = TextEditingController();
  _Step _step = _Step.idea;
  _Question? _question;
  String? _error;
  bool _waiting = false;
  bool _ready = false;
  int _request = 0;

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  String get _answer => [
    ..._selected,
    if (_custom.text.trim().isNotEmpty) _custom.text.trim(),
  ].join('、');

  void _edited() {
    if (_error != null || _ready) {
      setState(() {
        _error = null;
        _ready = false;
      });
    }
    widget.onEdited();
  }

  bool _validate() {
    if (widget.idea.text.trim().isEmpty) {
      setState(() => _error = '先写一句你想进入的梦境。');
      return false;
    }
    if (_answer.characters.length > 600) {
      setState(() => _error = '请把这一项精简到 600 字以内。');
      return false;
    }
    return true;
  }

  Map<String, String> get _current => {
    for (final entry in _answers.entries)
      if (entry.value.isNotEmpty) entry.key: entry.value,
    if (_question != null && _answer.isNotEmpty) _question!.topic: _answer,
  };

  void _saveAnswer() {
    if (_question != null && _answer.isNotEmpty) {
      _answers[_question!.topic] = _answer;
    }
    _question = null;
    _selected.clear();
    _custom.clear();
  }

  void _review() {
    FocusScope.of(context).unfocus();
    if (!_validate()) return;
    setState(() {
      _request++;
      _waiting = false;
      _error = null;
      _saveAnswer();
      _step = _Step.review;
    });
  }

  void _submit() {
    if (widget.busy || !_validate()) return;
    // Ignore any guide response still in flight. Only this action submits a paid task.
    setState(() {
      _request++;
      _waiting = false;
      _error = null;
    });
    widget.onSubmit(_current);
  }

  Future<void> _ask() async {
    if (_waiting || widget.busy || !_validate()) return;
    if (widget.idea.text.trim().length > 8000) {
      setState(() => _error = '引导最多读取 8000 字，你也可以直接生成。');
      return;
    }
    if (_question != null && _answer.isEmpty) {
      setState(() => _error = '请选择或填写回答，也可以跳过引导直接生成。');
      return;
    }
    FocusScope.of(context).unfocus();
    _edited();
    final id = ++_request;
    setState(() {
      _answers.removeWhere((_, value) => value.isEmpty);
      _saveAnswer();
      _step = _Step.asking;
      _waiting = true;
    });
    try {
      final response = await widget.post(
        '/chat/ai/generate-scenario/guide',
        body: {'idea': widget.idea.text.trim(), 'preferences': _current},
      );
      if (!mounted || id != _request) return;
      final data = response['data'] as Map;
      final question = data['ready'] == true ? null : _Question(data);
      setState(() {
        _waiting = false;
        if (question == null || _answers.containsKey(question.topic)) {
          _ready = true;
          _step = _Step.review;
        } else {
          _question = question;
        }
      });
    } catch (e) {
      if (!mounted || id != _request) return;
      setState(() {
        _waiting = false;
        _error = e is ApiException ? e.message : '暂时无法继续提问，可以重试或直接生成。';
      });
    }
  }

  Widget _note(String text) => Text(
    text,
    style: TextStyle(color: DreamTheme.muted, height: 1.5, fontSize: 12),
  );

  InputDecoration _decoration(String hint) {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderSide: BorderSide(color: color),
      borderRadius: BorderRadius.circular(12),
    );
    return InputDecoration(
      filled: true,
      fillColor: DreamTheme.field,
      hintText: hint,
      hintMaxLines: 3,
      hintStyle: TextStyle(color: DreamTheme.muted, fontSize: 14, height: 1.7),
      enabledBorder: border(Colors.transparent),
      focusedBorder: border(DreamTheme.accent.withValues(alpha: .6)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      counterText: '',
    );
  }

  Widget _idea({required bool review}) {
    final short = MediaQuery.sizeOf(context).height < 480;
    return TextField(
      controller: widget.idea,
      readOnly: widget.busy,
      minLines: review || short ? 2 : 5,
      maxLines: review ? 4 : 8,
      cursorColor: DreamTheme.accent,
      style: TextStyle(color: DreamTheme.ink, fontSize: 15, height: 1.7),
      onChanged: (_) => _edited(),
      decoration: _decoration(
        widget.cinema ? '写下片名，另起一行描述开场镜头…' : '写下你想进入的世界…',
      ),
    );
  }

  Widget _option(_Question q, String option) {
    final selected = _selected.contains(option);
    final color = selected ? DreamTheme.accent : DreamTheme.muted;
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: widget.busy
            ? null
            : () {
                _edited();
                setState(() {
                  if (!q.multiple) _selected.clear();
                  if (selected) {
                    _selected.remove(option);
                  } else {
                    _selected.add(option);
                  }
                });
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: q.multiple ? BoxShape.rectangle : BoxShape.circle,
                  borderRadius: q.multiple ? BorderRadius.circular(5) : null,
                  border: Border.all(
                    color: selected ? color : color.withValues(alpha: .55),
                  ),
                  color: selected ? color : Colors.transparent,
                ),
                child: selected
                    ? Icon(
                        LucideIcons.check,
                        size: 13,
                        color: DreamTheme.light
                            ? Colors.white
                            : DreamTheme.onGreen,
                      )
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  option,
                  style: TextStyle(
                    color: selected ? color : DreamTheme.ink,
                    height: 1.5,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _questionView(_Question q) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        q.text,
        style: TextStyle(
          color: DreamTheme.text,
          fontSize: 17,
          fontWeight: FontWeight.w600,
          height: 1.5,
        ),
      ),
      const SizedBox(height: 10),
      for (final option in q.options) _option(q, option),
      const SizedBox(height: 12),
      TextField(
        controller: _custom,
        readOnly: widget.busy,
        minLines: 1,
        maxLines: 4,
        maxLength: 600,
        style: TextStyle(color: DreamTheme.ink, fontSize: 14),
        cursorColor: DreamTheme.accent,
        onChanged: (_) => _edited(),
        decoration: _decoration('也可以写下自己的想法…'),
      ),
    ],
  );

  Widget _action(
    String title,
    VoidCallback action, {
    bool primary = false,
    IconData? icon,
  }) {
    final style = FilledButton.styleFrom(
      backgroundColor: primary ? DreamTheme.green : Colors.transparent,
      foregroundColor: primary ? DreamTheme.onGreen : DreamTheme.ink,
      side: primary ? BorderSide.none : BorderSide(color: DreamTheme.line),
      minimumSize: const Size(0, 46),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: Theme.of(context).textTheme.labelLarge!.copyWith(
        letterSpacing: .45,
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
    );
    return FilledButton(
      onPressed: action,
      style: style,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[Icon(icon, size: 16), const SizedBox(width: 7)],
          Flexible(child: Text(title, textAlign: TextAlign.center)),
        ],
      ),
    );
  }

  Widget _actions() {
    if (widget.busy) {
      return SizedBox(
        height: 46,
        child: Center(
          child: SizedBox.square(
            dimension: 19,
            child: CircularProgressIndicator(
              color: DreamTheme.accent,
              strokeWidth: 2,
            ),
          ),
        ),
      );
    }
    if (widget.cinema) return _action('创建电影', _submit, primary: true);
    final review = _step == _Step.review;
    final asking = _step == _Step.asking;
    final submit = _action(
      review
          ? '确认生成 · 5 积分'
          : asking
          ? '跳过引导，直接生成 · 5 积分'
          : '直接生成 · 5 积分',
      _submit,
      primary: review,
    );
    if (_waiting || (review && _ready)) return submit;
    final guide = _action(
      review
          ? '继续完善'
          : asking
          ? (_question == null ? '重试提问' : '下一步')
          : 'AI 帮我完善',
      _ask,
      primary: !review,
      icon: _step == _Step.idea ? LucideIcons.feather : null,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final small =
            constraints.maxWidth <
            MediaQuery.textScalerOf(context).scale(asking ? 360 : 284);
        if (small) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              review ? submit : guide,
              const SizedBox(height: 10),
              review ? guide : submit,
            ],
          );
        }
        return Row(
          children: [
            Expanded(flex: asking ? 2 : 1, child: review ? guide : submit),
            const SizedBox(width: 12),
            Expanded(child: review ? submit : guide),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final review = _step == _Step.review;
    final asking = _step == _Step.asking;
    final error = _error ?? widget.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (asking) ...[
          Row(
            children: [
              Expanded(
                child: _note(
                  _question == null
                      ? 'AI 引导'
                      : '${_question!.topic}  ·  ${_question!.multiple ? "可多选" : "单选"}',
                ),
              ),
              TextButton(
                onPressed: widget.busy ? null : _review,
                style: TextButton.styleFrom(foregroundColor: DreamTheme.accent),
                child: Text('查看设定（${_answers.length}）'),
              ),
            ],
          ),
          if (_waiting) ...[
            _note('正在整理你的想法…'),
            const SizedBox(height: 16),
            LinearProgressIndicator(
              minHeight: 2,
              color: DreamTheme.accent,
              backgroundColor: DreamTheme.field,
            ),
          ] else if (_question != null)
            _questionView(_question!),
        ] else ...[
          if (review) ...[
            Text(
              '确认梦境设定',
              style: TextStyle(
                color: DreamTheme.ink,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            _note('可直接修改，清空某项即可移除。'),
            const SizedBox(height: 14),
          ],
          _idea(review: review),
          if (review)
            for (final key in _answers.keys) ...[
              const SizedBox(height: 16),
              _note(key),
              const SizedBox(height: 6),
              TextFormField(
                key: ValueKey(key),
                initialValue: _answers[key],
                readOnly: widget.busy,
                style: TextStyle(color: DreamTheme.ink, fontSize: 14),
                cursorColor: DreamTheme.accent,
                minLines: 1,
                maxLines: 4,
                maxLength: 600,
                decoration: _decoration('交给 AI 决定'),
                onChanged: (value) {
                  _answers[key] = value.trim();
                  _edited();
                },
              ),
            ],
        ],
        if (error != null) ...[
          const SizedBox(height: 10),
          Text(error, style: TextStyle(color: DreamTheme.error, fontSize: 13)),
        ],
        if (!review && !widget.cinema) ...[
          const SizedBox(height: 12),
          _note('AI 引导不扣积分，使用自有模型会消耗额度。'),
        ],
        const SizedBox(height: 20),
        _actions(),
      ],
    );
  }
}
