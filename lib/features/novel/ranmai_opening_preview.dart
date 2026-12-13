import 'dart:ui' as ui;
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

Future<void> showRanmaiOpeningPreview(BuildContext context) => Navigator.of(
  context,
).push<void>(MaterialPageRoute(builder: (_) => const RanmaiOpeningPreview()));

/// A standalone opening experiment. Never advances or resets the real session.
class RanmaiOpeningPreview extends StatefulWidget {
  const RanmaiOpeningPreview({super.key});
  @override
  State<RanmaiOpeningPreview> createState() => _RanmaiOpeningPreviewState();
}

class _RanmaiOpeningPreviewState extends State<RanmaiOpeningPreview>
    with SingleTickerProviderStateMixin {
  static const captions = [
    '陆家测气日。五段以下，便要从内院除名。',
    '掌下的红光亮了一瞬，又散了。三年过去，你仍停在三段。',
    '陆秉抬眼看你：“三段。三年，毫无长进。”',
    '栏边传来两声轻响。姜黎敲了敲白瓷瓶，朝石台示意。',
  ];
  ui.Image? _image;
  bool _playing = true, _failed = false;
  int _index = 0;
  late final AnimationController _clock =
      AnimationController(vsync: this, duration: const Duration(seconds: 6))
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed && _playing) {
            if (_index < captions.length - 1) {
              _go(_index + 1);
            } else {
              setState(() => _playing = false);
            }
          }
        });
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await rootBundle.load(
        'assets/images/novel/ranmai_opening_flux31.png',
      );
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      if (!mounted) {
        image.dispose();
        return;
      }
      setState(() => _image = image);
      _clock.forward();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _go(int index) {
    setState(() => _index = index.clamp(0, captions.length - 1));
    _clock.reset();
    if (_playing) _clock.forward();
  }

  @override
  void dispose() {
    _clock.dispose();
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    body: Stack(
      fit: StackFit.expand,
      children: [
        if (_image != null)
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 650),
            child: SizedBox.expand(
              key: ValueKey('backdrop-$_index'),
              child: ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: 40, sigmaY: 40),
                child: CustomPaint(
                  painter: _FramePainter(_image!, _index, cover: true),
                ),
              ),
            ),
          ),
        if (_image != null)
          LayoutBuilder(
            builder: (context, box) {
              final width = math.min(box.maxWidth, box.maxHeight * 1.50);
              return Center(
                child: SizedBox(
                  width: width,
                  height: math.min(box.maxHeight, width / 1.50),
                  child: ShaderMask(
                    blendMode: BlendMode.dstIn,
                    // Feather the full height of both sides, rather than only
                    // rounding the corners of a visibly rectangular image.
                    shaderCallback: (r) => const LinearGradient(
                      colors: [
                        Colors.transparent,
                        Color(0x50FFFFFF),
                        Colors.white,
                        Colors.white,
                        Color(0x50FFFFFF),
                        Colors.transparent,
                      ],
                      stops: [0, .08, .24, .76, .92, 1],
                    ).createShader(r),
                    child: ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (r) => const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.white,
                          Colors.white,
                          Colors.transparent,
                        ],
                        stops: [0, .10, .90, 1],
                      ).createShader(r),
                      child: ClipRect(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 650),
                          child: AnimatedBuilder(
                            key: ValueKey('shot-$_index'),
                            animation: _clock,
                            builder: (context, _) => Transform.scale(
                              scale: 1 + _clock.value * .025,
                              alignment: const [
                                Alignment.center,
                                Alignment.centerLeft,
                                Alignment(0, -.3),
                                Alignment(-.2, -.35),
                              ][_index],
                              child: CustomPaint(
                                size: Size.infinite,
                                painter: _FramePainter(_image!, _index),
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
          ),
        const IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                radius: 1.0,
                colors: [
                  Colors.transparent,
                  Color(0x18000000),
                  Color(0x85000000),
                ],
                stops: [0, .55, 1],
              ),
            ),
          ),
        ),
        const IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x38000000),
                  Colors.transparent,
                  Colors.transparent,
                  Color(0xD9000000),
                ],
                stops: [0, .2, .65, 1],
              ),
            ),
          ),
        ),
        Semantics(
          label: '轻触切换镜头，末尾轻触重播',
          button: true,
          child: GestureDetector(
            key: const ValueKey('opening-trailer-surface'),
            behavior: HitTestBehavior.opaque,
            onTap: _image == null
                ? null
                : () {
                    _playing = true;
                    _go((_index + 1) % captions.length);
                  },
            child: const SizedBox.expand(),
          ),
        ),
        if (_image == null)
          Center(
            child: _failed
                ? const Text(
                    '分镜加载失败，请重新打开预览',
                    style: TextStyle(color: Colors.white70),
                  )
                : const CircularProgressIndicator(color: Colors.white70),
          ),
        Positioned(
          left: 24,
          right: 24,
          bottom: MediaQuery.paddingOf(context).bottom + 26,
          child: IgnorePointer(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              child: Text(
                captions[_index],
                key: ValueKey(_index),
                textAlign: TextAlign.center,
                maxLines: 3,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: MediaQuery.sizeOf(context).height < 450 ? 16 : 20,
                  fontWeight: FontWeight.w700,
                  height: 1.5,
                  shadows: const [
                    Shadow(
                      color: Colors.black,
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: MediaQuery.paddingOf(context).top + 8,
          right: 8,
          child: IconButton(
            tooltip: '关闭预览',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(
              Icons.close_rounded,
              color: Colors.white54,
              size: 20,
            ),
          ),
        ),
      ],
    ),
  );
}

class _FramePainter extends CustomPainter {
  _FramePainter(this.image, this.index, {this.cover = false});
  final ui.Image image;
  final int index;
  final bool cover;
  @override
  void paint(Canvas canvas, Size size) {
    final cell = Rect.fromLTWH(
      (index % 2 * .5 + .006) * image.width,
      (index ~/ 2 * .5 + .008) * image.height,
      .488 * image.width,
      .484 * image.height,
    );
    final fit = applyBoxFit(
      cover ? BoxFit.cover : BoxFit.contain,
      cell.size,
      size,
    );
    final src = Alignment.center.inscribe(fit.source, cell),
        dst = Alignment.center.inscribe(fit.destination, Offset.zero & size);
    canvas.drawImageRect(
      image,
      src,
      dst,
      Paint()..filterQuality = FilterQuality.high,
    );
  }

  @override
  bool shouldRepaint(covariant _FramePainter old) =>
      old.image != image || old.index != index || old.cover != cover;
}
