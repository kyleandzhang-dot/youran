// flutter run -t tool/vfx_preview.dart
import 'package:flutter/material.dart';
import 'package:youran_ai/vfx/procedural_skill_vfx.dart';
import 'vfx_examples.dart';

void main() => runApp(
  MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData.dark(useMaterial3: true),
    home: const _Preview(),
  ),
);

class _Preview extends StatefulWidget {
  const _Preview();
  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview>
    with SingleTickerProviderStateMixin {
  late final AnimationController clock = AnimationController(vsync: this);
  int index = 0;
  bool reverse = false;
  late SkillDrawing skill;
  @override
  void initState() {
    super.initState();
    choose(0);
  }

  void choose(int i) {
    index = i;
    skill = SkillDrawing.parse(Map<String, dynamic>.from(examples[i]))!;
    clock
      ..reset()
      ..duration = Duration(milliseconds: skill.durationMs)
      ..repeat(min: 0, max: 1);
  }

  @override
  void dispose() {
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xff080c18),
    appBar: AppBar(title: const Text('Youran · 技能特效预览')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 10,
            children: [
              for (final (i, data) in examples.indexed)
                ChoiceChip(
                  label: Text(data['caption'] as String),
                  selected: i == index,
                  onSelected: (_) => setState(() => choose(i)),
                ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: MediaQuery.sizeOf(context).height * .46,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xff080c1f),
                    Color(0xff233963),
                    Color(0xff091126),
                  ],
                ),
              ),
              child: LayoutBuilder(
                builder: (_, box) {
                  final size = box.biggest;
                  return CustomPaint(
                    painter: SkillDrawingPainter(
                      skill,
                      clock,
                      Offset(size.width * .15, size.height * .58),
                      Offset(
                        size.width * (reverse ? .4 : .6),
                        size.height * .52,
                      ),
                      reverse: reverse,
                    ),
                  );
                },
              ),
            ),
          ),
          AnimatedBuilder(
            animation: clock,
            builder: (_, child) => Slider(
              value: clock.value,
              onChanged: (v) {
                setState(() {
                  clock.stop();
                  clock.value = v;
                });
              },
            ),
          ),
          Wrap(
            spacing: 10,
            children: [
              FilledButton.icon(
                icon: Icon(clock.isAnimating ? Icons.pause : Icons.play_arrow),
                label: Text(clock.isAnimating ? '暂停' : '播放'),
                onPressed: () => setState(() {
                  if (clock.isAnimating) {
                    clock.stop();
                  } else {
                    clock.repeat();
                  }
                }),
              ),
              OutlinedButton(
                onPressed: () => setState(() {
                  clock.stop();
                  clock.value = skill.impact;
                }),
                child: const Text('命中帧'),
              ),
              OutlinedButton(
                onPressed: () => setState(() => reverse = !reverse),
                child: const Text('切换方向'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FutureBuilder<bool>(
            future: SkillDrawing.prepareTracks(),
            builder: (_, snap) => Text(
              snap.data == true
                  ? 'Flutter Shader · 离线样例 · 拖动进度条逐帧查看'
                  : snap.hasData
                  ? '着色器加载失败，使用兼容绘制'
                  : '加载中…',
            ),
          ),
        ],
      ),
    ),
  );
}
