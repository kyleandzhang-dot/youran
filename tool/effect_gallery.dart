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

final allSamples = [...motionSamples, ...feedbackSamples, ...effectSamples];
final allLabels = {
  ...feedbackLabels,
  ...moveLabels,
  ...effectLabels,
  ...markLabels,
};

Map<String, dynamic> pathEntry(String path) => {
  ...motionSamples.first,
  'caption': pathLabels[path],
  'timeline': {
    'end': 2.1,
    'hit': 1.56,
    'color': '#58C9FF',
    'accent': '#FFFADF',
    'tracks': [
      [
        'sparkCore',
        .08,
        1.94,
        640,
        360,
        1,
        0,
        1,
        SkillPath.values.byName(path).index >= SkillPath.orbitFlat.index
            ? 'pair'
            : 'target',
        {'path': path},
      ],
    ],
  },
};

Map<String, dynamic> previewEntry(String id) {
  if (effectLabels.containsKey(id)) return isolatedEffect(id);
  final move = moveLabels.containsKey(id);
  return {
    ...feedbackSamples.first,
    'caption': allLabels[id],
    'timeline': {
      'end': 2.2,
      'hit': 1.1,
      'color': '#A6D5EC',
      'accent': '#FFF9E9',
      'tracks': [
        [
          move ? 'jab' : id,
          move ? 1.07 : .51,
          move ? .34 : 1.25,
          640,
          360,
          1,
          move ? 0 : -11,
          1,
          'target',
        ],
      ],
      'shots': [
        [0, 'wide', 1, 0, 0, 0, 1, 0, 0, 'smooth'],
        [
          1.1,
          'pair',
          1.1,
          move ? (id == 'passThrough' ? 1.16 : .57) : .25,
          0,
          0,
          1,
          0,
          0,
          move ? id : 'smooth',
        ],
        [2.2, 'wide', 1, 0, 0, 0, 1, 0, 0, 'smooth'],
      ],
    },
  };
}

class EffectGallery extends StatefulWidget {
  const EffectGallery({super.key});
  @override
  State<EffectGallery> createState() => _GalleryState();
}

class _GalleryState extends State<EffectGallery> {
  Map<String, dynamic> current = allSamples.first;
  int replay = 0;
  int section = 0;
  bool closeUp = true;
  String filter = '';
  void select(Map<String, dynamic> spec) => setState(() {
    current = spec;
    closeUp = true;
    replay++;
  });

  @override
  Widget build(BuildContext context) {
    final labels = [
      allLabels,
      feedbackLabels,
      moveLabels,
      effectLabels,
      pathLabels,
      markLabels,
    ][section];
    final single = section != 0;
    final names = labels.keys
        .where((id) => '$id ${labels[id]}'.toLowerCase().contains(filter))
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
        Wrap(
          children: [
            for (final (i, label) in [
              '整招 · ${allSamples.length}',
              '反馈 · 100',
              '动作 · 20',
              '粒子 · 110',
              '轨迹 · ${pathLabels.length}',
              '状态 · ${markLabels.length}',
            ].indexed)
              SizedBox(
                width: 115,
                child: TextButton(
                  style: TextButton.styleFrom(
                    backgroundColor: section == i ? Colors.white10 : null,
                  ),
                  onPressed: () => setState(() {
                    section = i;
                    filter = '';
                  }),
                  child: Text(
                    label,
                    style: TextStyle(
                      color: section == i
                          ? const Color(0xffabe9ff)
                          : Colors.white60,
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (single)
          TextField(
            key: ValueKey(section),
            onChanged: (s) => setState(() => filter = s.trim().toLowerCase()),
            decoration: const InputDecoration(
              isDense: true,
              hintText: '搜索名称或英文 ID',
              prefixIcon: Icon(Icons.search),
            ),
          ),
        Expanded(
          child: ListView.builder(
            key: ValueKey((section, filter)),
            itemCount: single ? names.length : allSamples.length,
            itemBuilder: (context, i) {
              final name = single
                  ? labels[names[i]]!
                  : allSamples[i]['caption'] as String;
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
                  section == 4
                      ? pathEntry(names[i])
                      : single
                      ? previewEntry(names[i])
                      : allSamples[i],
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
                  onPressed: () => select(previewEntry(row[0])),
                  child: Text(allLabels[row[0]]!),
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
            if (drawing.hasFeedback && drawing.shots != null) {
              return GestureDetector(
                onTap: toggle,
                child: ClipRect(
                  child: AnimatedBuilder(
                    animation: clock,
                    builder: (_, _) => drawing.previewScene(clock, size),
                  ),
                ),
              );
            }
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
