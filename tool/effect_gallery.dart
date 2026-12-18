// flutter run -d chrome -t tool/effect_gallery.dart
import 'package:flutter/material.dart';
import 'package:youran_ai/vfx/procedural_skill_vfx.dart';
import 'effect_samples.dart';

void main() => runApp(
  MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData.dark(useMaterial3: true),
    home: const EffectGallery(),
  ),
);

Map<String, dynamic> isolatedEffect(String id) => {
  ...effectSamples.first,
  'caption': effectLabels[id],
  'timeline': {
    'end': 2.4,
    'hit': 1.2,
    'color': effectColors[id]!.first,
    'accent': effectColors[id]!.last,
    'tracks': [
      [id, 0, 2.4, 640, 360, .83, 0, 1, 'pair'],
    ],
  },
};

class EffectGallery extends StatefulWidget {
  const EffectGallery({super.key});
  @override
  State<EffectGallery> createState() => _GalleryState();
}

class _GalleryState extends State<EffectGallery> {
  Map<String, dynamic> current = effectSamples.first;
  int replay = 0;
  bool single = false;
  bool closeUp = true;
  String filter = '';
  void select(Map<String, dynamic> spec) => setState(() {
    current = spec;
    closeUp = true;
    replay++;
  });

  @override
  Widget build(BuildContext context) {
    final names = effectLabels.keys
        .where((id) => '$id ${effectLabels[id]}'.toLowerCase().contains(filter))
        .toList();
    final tracks = current['timeline']['tracks'] as List;
    final width = MediaQuery.sizeOf(context).width;
    final height = MediaQuery.sizeOf(context).height;
    final stage = ColoredBox(
      color: const Color(0xff0c162b),
      child: closeUp
          ? _DetailView(key: ValueKey(replay), spec: current)
          : ProceduralSkillVfx(key: ValueKey(replay), vfxSpec: current),
    );
    final controls = Column(
      children: [
        Row(
          children: [
            for (final entry in [(false, '完整技能 · 18'), (true, '单项 · 110')])
              Expanded(
                child: TextButton(
                  onPressed: () => setState(() {
                    single = entry.$1;
                    filter = '';
                  }),
                  child: Text(
                    entry.$2,
                    style: TextStyle(
                      color: single == entry.$1
                          ? const Color(0xffabe9ff)
                          : Colors.white54,
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (single)
          TextField(
            onChanged: (s) => setState(() => filter = s.trim().toLowerCase()),
            decoration: const InputDecoration(
              isDense: true,
              hintText: '搜索名称或英文 ID',
              prefixIcon: Icon(Icons.search),
            ),
          ),
        Expanded(
          child: ListView.builder(
            key: ValueKey((single, filter)),
            itemCount: single ? names.length : effectSamples.length,
            itemBuilder: (context, i) {
              final name = single
                  ? effectLabels[names[i]]!
                  : effectSamples[i]['caption'] as String;
              return ListTile(
                dense: true,
                selected: name == current['caption'],
                selectedColor: const Color(0xffa0edff),
                selectedTileColor: Colors.white10,
                title: Text(name),
                trailing: single
                    ? Text(
                        names[i],
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.white54,
                        ),
                      )
                    : const Icon(Icons.play_arrow_rounded, size: 16),
                onTap: () => select(
                  single ? isolatedEffect(names[i]) : effectSamples[i],
                ),
              );
            },
          ),
        ),
      ],
    );
    final wide = width > 720;
    final landscape = wide || (width > 640 && height < 460);
    final screen = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const SizedBox(width: 18),
            Text(
              current['caption'],
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const Spacer(),
            TextButton(
              onPressed: () => setState(() => closeUp = !closeUp),
              child: Text(closeUp ? '看战斗分镜' : '看特效细节'),
            ),
            IconButton(
              tooltip: '重播',
              onPressed: () => setState(() => replay++),
              icon: const Icon(Icons.replay),
            ),
          ],
        ),
        Expanded(child: ClipRect(child: stage)),
        SizedBox(
          height: 53,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final row in tracks)
                TextButton(
                  onPressed: () => select(isolatedEffect(row[0])),
                  child: Text(effectLabels[row[0]]!),
                ),
            ],
          ),
        ),
      ],
    );
    return Scaffold(
      backgroundColor: const Color(0xff10141e),
      body: SafeArea(
        child: landscape
            ? Row(
                children: [
                  Expanded(child: screen),
                  SizedBox(width: 246, child: controls),
                ],
              )
            : Column(
                children: [
                  Expanded(flex: 6, child: screen),
                  Expanded(flex: 5, child: controls),
                ],
              ),
      ),
    );
  }
}

/// Center the emitter for material inspection. The battle view above keeps
/// its normal character positions, camera, timing and hit-stop.
class _DetailView extends StatefulWidget {
  const _DetailView({super.key, required this.spec});
  final Map<String, dynamic> spec;
  @override
  State<_DetailView> createState() => _DetailState();
}

class _DetailState extends State<_DetailView>
    with SingleTickerProviderStateMixin {
  late final drawing = SkillDrawing.parse(widget.spec)!;
  late final AnimationController clock = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: drawing.playbackMs),
  )..repeat();

  @override
  void dispose() {
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(
        child: LayoutBuilder(
          builder: (_, box) {
            final size = box.biggest;
            final center = size.center(Offset.zero);
            final solo =
                (widget.spec['timeline']['tracks'] as List).length == 1;
            final target = drawing.self || solo
                ? center
                : Offset(size.width * .561, size.height * .508);
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: toggle,
              child: CustomPaint(
                size: size,
                painter: SkillDrawingPainter(
                  drawing,
                  clock,
                  drawing.self || solo
                      ? center
                      : Offset(size.width * .161, size.height * .508),
                  target,
                ),
              ),
            );
          },
        ),
      ),
      Row(
        children: [
          IconButton(
            tooltip: clock.isAnimating ? '暂停' : '播放',
            onPressed: toggle,
            icon: Icon(clock.isAnimating ? Icons.pause : Icons.play_arrow),
          ),
          Expanded(
            child: AnimatedBuilder(
              animation: clock,
              builder: (_, child) =>
                  Slider(value: clock.value, onChanged: seek),
            ),
          ),
          TextButton(
            onPressed: () => seek(drawing.impact),
            child: const Text('命中帧'),
          ),
        ],
      ),
    ],
  );

  void seek(double value) => setState(() {
    clock.stop();
    clock.value = value;
  });

  void toggle() => setState(() {
    if (clock.isAnimating) {
      clock.stop();
    } else {
      clock.repeat();
    }
  });
}
