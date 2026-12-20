import 'dart:ui' show FramePhase, FrameTiming;
import 'package:flutter/material.dart';

/// Counts Flutter frames presented to the rasterizer, not the screen refresh rate.
class NovelFps extends StatefulWidget {
  const NovelFps({super.key});

  @override
  State<NovelFps> createState() => _NovelFpsState();
}

class _NovelFpsState extends State<NovelFps> {
  int? _start;
  int _intervals = 0;
  int? _fps;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addTimingsCallback(_measure);
  }

  void _measure(List<FrameTiming> timings) {
    if (!mounted) return;
    for (final timing in timings) {
      final now = timing.timestampInMicroseconds(FramePhase.rasterFinish);
      final elapsed = now - (_start ??= now);
      if (elapsed <= 0) continue;
      _intervals++;
      if (elapsed < 1000000) continue;
      final rate = (_intervals * 1000000 / elapsed).round();
      _start = now;
      _intervals = 0;
      if (rate != _fps) setState(() => _fps = rate);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeTimingsCallback(_measure);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Text(
      '${_fps ?? '–'} FPS',
      style: const TextStyle(
        fontFamily: 'YoranMono',
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: Colors.white,
        decoration: TextDecoration.none,
        shadows: [Shadow(blurRadius: 4, color: Colors.black)],
      ),
    ),
  );
}
