import 'package:flutter/material.dart';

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
    required this.busy,
    required this.post,
    required this.onSubmit,
    required this.onEdited,
    required this.error,
  });

  final TextEditingController idea;
  final bool busy;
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

  Widget _heading(String text) => Text(
    text,
    style: TextStyle(
      color: DreamTheme.text,
      fontWeight: FontWeight.w600,
      fontSize: 16,
      height: 1.4,
    ),
  );

  Widget _note(String text) => Text(
    text,
    style: TextStyle(color: DreamTheme.muted, height: 1.5, fontSize: 12),
  );

  InputDecoration _decoration(String hint) {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderSide: BorderSide(color: color),
      borderRadius: BorderRadius.circular(10),
    );
    return InputDecoration(
      filled: true,
      fillColor: DreamTheme.field,
      hintText: hint,
      hintStyle: TextStyle(color: DreamTheme.muted, fontSize: 14),
      enabledBorder: border(DreamTheme.line),
      focusedBorder: border(DreamTheme.accent),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    );
  }

  Widget _button(String title, VoidCallback action, {bool primary = false}) {
    final style = FilledButton.styleFrom(
      backgroundColor: primary ? DreamTheme.green : DreamTheme.field,
      foregroundColor: primary ? DreamTheme.onGreen : DreamTheme.accent,
      disabledBackgroundColor: DreamTheme.field,
      minimumSize: const Size.fromHeight(46),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    );
    return FilledButton(
      onPressed: widget.busy ? null : action,
      style: style,
      child: Text(title, textAlign: TextAlign.center),
    );
  }

  Widget _questionView(_Question q) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _heading(q.text),
      const SizedBox(height: 6),
      _note(q.multiple ? '可多选，也可以补充自己的想法' : '可选一项，也可以自己写'),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final option in q.options)
            FilterChip(
              label: Text(option, softWrap: true),
              labelStyle: TextStyle(
                color: _selected.contains(option)
                    ? DreamTheme.accent
                    : DreamTheme.ink,
              ),
              selected: _selected.contains(option),
              showCheckmark: true,
              checkmarkColor: DreamTheme.accent,
              selectedColor: DreamTheme.accent.withValues(alpha: .13),
              backgroundColor: DreamTheme.field,
              side: BorderSide(
                color: _selected.contains(option)
                    ? DreamTheme.accent
                    : DreamTheme.line,
              ),
              onSelected: widget.busy
                  ? null
                  : (selected) {
                      _edited();
                      setState(() {
                        if (!q.multiple) _selected.clear();
                        if (selected) {
                          _selected.add(option);
                        } else {
                          _selected.remove(option);
                        }
                      });
                    },
            ),
        ],
      ),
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
        decoration: _decoration('写下你的想法…').copyWith(counterText: ''),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final review = _step == _Step.review;
    final asking = _step == _Step.asking;
    final error = _error ?? widget.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (asking) ...[
          Row(
            children: [
              Expanded(child: _note(_question?.topic ?? 'AI 引导')),
              TextButton(
                onPressed: widget.busy ? null : _review,
                style: TextButton.styleFrom(foregroundColor: DreamTheme.accent),
                child: Text('查看设定（${_answers.length}）'),
              ),
            ],
          ),
          if (_waiting) ...[
            _heading('正在整理你的想法…'),
            const SizedBox(height: 14),
            LinearProgressIndicator(
              color: DreamTheme.accent,
              backgroundColor: DreamTheme.field,
            ),
          ] else if (_question != null)
            _questionView(_question!),
        ] else ...[
          _heading(review ? '确认梦境设定' : '你想进入怎样的世界？'),
          const SizedBox(height: 6),
          _note(
            review
                ? '可直接修改，清空某项即可移除。未指定的部分交给 AI。'
                : '一句灵感就能开始。也可以让 AI 提几个问题，随时跳过。',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: widget.idea,
            readOnly: widget.busy,
            minLines: review ? 2 : 3,
            maxLines: 6,
            cursorColor: DreamTheme.accent,
            style: TextStyle(color: DreamTheme.ink, fontSize: 14, height: 1.55),
            onChanged: (_) => _edited(),
            decoration: _decoration('想去一个有魔法的中世纪王国，开一家小旅店…'),
          ),
          if (review)
            for (final key in _answers.keys.toList()) ...[
              const SizedBox(height: 10),
              _note(key),
              const SizedBox(height: 4),
              TextFormField(
                key: ValueKey(key),
                initialValue: _answers[key],
                readOnly: widget.busy,
                style: TextStyle(color: DreamTheme.ink, fontSize: 14),
                minLines: 1,
                maxLines: 4,
                maxLength: 600,
                decoration: _decoration('交给 AI 决定').copyWith(counterText: ''),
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
        const SizedBox(height: 16),
        if (widget.busy)
          Center(child: CircularProgressIndicator(color: DreamTheme.accent))
        else if (review) ...[
          _button('确认生成 · 5 积分', _submit, primary: true),
          if (!_ready) ...[
            const SizedBox(height: 8),
            _button('继续完善', _ask),
          ],
        ] else ...[
          if (!_waiting) ...[
            _button(
              asking ? (_question == null ? '重试提问' : '下一步') : 'AI 帮我完善',
              _ask,
              primary: true,
            ),
            const SizedBox(height: 8),
          ],
          _button(asking ? '跳过引导，直接生成 · 5 积分' : '直接生成 · 5 积分', _submit),
          const SizedBox(height: 10),
          _note('引导不扣创建积分。使用自有模型时，提问会消耗模型用量。'),
        ],
      ],
    );
  }
}
