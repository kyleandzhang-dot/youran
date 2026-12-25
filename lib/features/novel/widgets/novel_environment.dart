part of '../novel_widgets.dart';

// Novel Widgets · 世界环境
// 对外入口：NovelWeatherEffect / NovelTimePeriod / NovelTimeOverlay / NovelWeatherOverlay / NovelWorldBackground
// 内部实现：天气 Painter、时间色调、背景预载与切换动画。

enum NovelWeatherEffect {
  none,
  cloudy,
  rain,
  heavyRain,
  thunderstorm,
  snow,
  blizzard,
  fog,
  wind,
  sandstorm,
}

NovelWeatherEffect novelWeatherEffectFromKey(String raw) {
  final key = raw
      .trim()
      .toLowerCase()
      .replaceAll('-', '_')
      .replaceAll(' ', '_');
  // Match severe/compound weather before broad words such as “晴” or “风”.
  if (key.contains('sandstorm') ||
      key.contains('dust') ||
      key.contains('沙尘') ||
      key.contains('扬沙'))
    return NovelWeatherEffect.sandstorm;
  if (key.contains('thunder') || key.contains('雷'))
    return NovelWeatherEffect.thunderstorm;
  if (key.contains('blizzard') ||
      key.contains('snowstorm') ||
      key.contains('暴雪') ||
      key.contains('风雪'))
    return NovelWeatherEffect.blizzard;
  if (key.contains('heavy_rain') ||
      key.contains('downpour') ||
      key.contains('暴雨') ||
      key.contains('大雨'))
    return NovelWeatherEffect.heavyRain;
  if (key.contains('snow') || key.contains('雪')) return NovelWeatherEffect.snow;
  if (key.contains('rain') || key.contains('drizzle') || key.contains('雨'))
    return NovelWeatherEffect.rain;
  if (key.contains('fog') ||
      key.contains('mist') ||
      key.contains('haze') ||
      key.contains('雾') ||
      key.contains('霾'))
    return NovelWeatherEffect.fog;
  if (key.contains('wind') || key.contains('breeze') || key.contains('风'))
    return NovelWeatherEffect.wind;
  if (key.contains('cloud') ||
      key.contains('overcast') ||
      key.contains('多云') ||
      key.contains('阴'))
    return NovelWeatherEffect.cloudy;
  return NovelWeatherEffect.none;
}

extension NovelWeatherEffectLabel on NovelWeatherEffect {
  String get label {
    return switch (this) {
      NovelWeatherEffect.none => '晴',
      NovelWeatherEffect.cloudy => '阴',
      NovelWeatherEffect.rain => '小雨',
      NovelWeatherEffect.heavyRain => '大雨',
      NovelWeatherEffect.thunderstorm => '雷暴雨',
      NovelWeatherEffect.snow => '雪',
      NovelWeatherEffect.blizzard => '暴雪',
      NovelWeatherEffect.fog => '雾',
      NovelWeatherEffect.wind => '风',
      NovelWeatherEffect.sandstorm => '沙尘',
    };
  }

  IconData get icon {
    return switch (this) {
      NovelWeatherEffect.none => Icons.wb_sunny_outlined,
      NovelWeatherEffect.cloudy => Icons.cloud_outlined,
      NovelWeatherEffect.rain => Icons.water_drop_outlined,
      NovelWeatherEffect.heavyRain => Icons.water_rounded,
      NovelWeatherEffect.thunderstorm => Icons.thunderstorm_outlined,
      NovelWeatherEffect.snow => Icons.ac_unit_rounded,
      NovelWeatherEffect.blizzard => Icons.ac_unit_rounded,
      NovelWeatherEffect.fog => Icons.foggy,
      NovelWeatherEffect.wind => Icons.air_rounded,
      NovelWeatherEffect.sandstorm => Icons.blur_on_rounded,
    };
  }
}

enum NovelTimePeriod { morning, noon, afternoon, evening, night, midnight }

NovelTimePeriod novelTimePeriodFromKey(String raw) {
  final key = raw
      .trim()
      .toLowerCase()
      .replaceAll('-', '_')
      .replaceAll(' ', '_');
  if (key == 'midnight' || key.contains('凌晨') || key.contains('深夜')) {
    return NovelTimePeriod.midnight;
  }
  if (key == 'night' || key.contains('夜晚') || key.contains('晚上')) {
    return NovelTimePeriod.night;
  }
  if (key == 'evening' || key.contains('傍晚') || key.contains('黄昏')) {
    return NovelTimePeriod.evening;
  }
  if (key == 'afternoon' || key.contains('下午') || key.contains('午后')) {
    return NovelTimePeriod.afternoon;
  }
  if (key == 'noon' || key.contains('中午') || key.contains('正午')) {
    return NovelTimePeriod.noon;
  }
  return NovelTimePeriod.morning;
}

extension NovelTimePeriodVisual on NovelTimePeriod {
  String get label {
    return switch (this) {
      NovelTimePeriod.morning => '早晨',
      NovelTimePeriod.noon => '中午',
      NovelTimePeriod.afternoon => '下午',
      NovelTimePeriod.evening => '傍晚',
      NovelTimePeriod.night => '夜晚',
      NovelTimePeriod.midnight => '深夜',
    };
  }

  IconData get icon {
    return switch (this) {
      NovelTimePeriod.morning => Icons.wb_twilight_outlined,
      NovelTimePeriod.noon => Icons.light_mode_outlined,
      NovelTimePeriod.afternoon => Icons.wb_sunny_outlined,
      NovelTimePeriod.evening => Icons.wb_twilight_rounded,
      NovelTimePeriod.night => Icons.nights_stay_outlined,
      NovelTimePeriod.midnight => Icons.dark_mode_outlined,
    };
  }
}

class NovelTimeOverlay extends StatelessWidget {
  const NovelTimeOverlay({
    super.key,
    required this.period,
    this.weatherEffect = NovelWeatherEffect.none,
  });

  final NovelTimePeriod period;
  final NovelWeatherEffect weatherEffect;

  bool get _isWetWeather => switch (weatherEffect) {
    NovelWeatherEffect.cloudy ||
    NovelWeatherEffect.rain ||
    NovelWeatherEffect.heavyRain ||
    NovelWeatherEffect.thunderstorm => true,
    _ => false,
  };

  bool get _isSnowWeather => switch (weatherEffect) {
    NovelWeatherEffect.snow || NovelWeatherEffect.blizzard => true,
    _ => false,
  };

  @override
  Widget build(BuildContext context) {
    // 时间只负责“基础光照”。天气拥有更高视觉优先级：
    // 阴雨/雷暴会压掉早晨、下午、傍晚的暖色，雪天则改成冷白漫射光。
    // 这样不会出现“明媚雷暴雨”或“橙红暴雪”的违和组合。
    final Color tint;
    final List<Color> lightColors;

    if (weatherEffect == NovelWeatherEffect.thunderstorm) {
      tint = switch (period) {
        NovelTimePeriod.morning => const Color(0x24415267),
        NovelTimePeriod.noon => const Color(0x1E46576A),
        NovelTimePeriod.afternoon => const Color(0x263C4D61),
        NovelTimePeriod.evening => const Color(0x30313D52),
        NovelTimePeriod.night => const Color(0x56203350),
        NovelTimePeriod.midnight => const Color(0x7210192C),
      };
      lightColors = switch (period) {
        NovelTimePeriod.morning || NovelTimePeriod.noon => const <Color>[
          Color(0x1C8192A4),
          Color(0x123C4E62),
          Colors.transparent,
        ],
        NovelTimePeriod.afternoon => const <Color>[
          Color(0x174B5D70),
          Color(0x16334255),
          Colors.transparent,
        ],
        NovelTimePeriod.evening => const <Color>[
          Color(0x123A465A),
          Color(0x26303A4C),
          Color(0x30090E19),
        ],
        NovelTimePeriod.night => const <Color>[
          Color(0x102F4868),
          Color(0x35223653),
          Color(0x55080D18),
        ],
        NovelTimePeriod.midnight => const <Color>[
          Color(0x0D263B59),
          Color(0x4A14233A),
          Color(0x70050912),
        ],
      };
    } else if (weatherEffect == NovelWeatherEffect.heavyRain ||
        weatherEffect == NovelWeatherEffect.rain ||
        weatherEffect == NovelWeatherEffect.cloudy) {
      final strength = weatherEffect == NovelWeatherEffect.heavyRain
          ? 1.0
          : weatherEffect == NovelWeatherEffect.rain
          ? .72
          : .52;
      final neutralAlpha = (0x24 * strength).round().clamp(0, 255).toInt();
      tint = switch (period) {
        NovelTimePeriod.morning => Color.fromARGB(neutralAlpha, 75, 91, 108),
        NovelTimePeriod.noon => Color.fromARGB(
          (neutralAlpha * .55).round(),
          210,
          219,
          225,
        ),
        NovelTimePeriod.afternoon => Color.fromARGB(neutralAlpha, 76, 91, 106),
        NovelTimePeriod.evening => Color.fromARGB(
          (neutralAlpha * 1.15).round().clamp(0, 255).toInt(),
          61,
          66,
          82,
        ),
        NovelTimePeriod.night => const Color(0x4A203860),
        NovelTimePeriod.midnight => const Color(0x7310192C),
      };
      lightColors = switch (period) {
        NovelTimePeriod.morning => <Color>[
          Color.fromARGB((26 * strength).round(), 164, 177, 187),
          Color.fromARGB((12 * strength).round(), 104, 119, 132),
          Colors.transparent,
        ],
        NovelTimePeriod.noon => <Color>[
          Color.fromARGB((18 * strength).round(), 226, 232, 235),
          Colors.transparent,
          Colors.transparent,
        ],
        NovelTimePeriod.afternoon => <Color>[
          Color.fromARGB((22 * strength).round(), 138, 149, 159),
          Color.fromARGB((12 * strength).round(), 78, 91, 104),
          Colors.transparent,
        ],
        NovelTimePeriod.evening => <Color>[
          Color.fromARGB((18 * strength).round(), 92, 96, 108),
          Color.fromARGB((22 * strength).round(), 58, 63, 78),
          const Color(0x220B1020),
        ],
        NovelTimePeriod.night => const <Color>[
          Color(0x142D4B77),
          Color(0x2B213B61),
          Color(0x4D080D1A),
        ],
        NovelTimePeriod.midnight => const <Color>[
          Color(0x12243B64),
          Color(0x46101E38),
          Color(0x6D050A14),
        ],
      };
    } else if (_isSnowWeather) {
      final blizzard = weatherEffect == NovelWeatherEffect.blizzard;
      tint = switch (period) {
        NovelTimePeriod.morning => Color(blizzard ? 0x24D8E6F2 : 0x1CE8F4FC),
        NovelTimePeriod.noon => Color(blizzard ? 0x20E1EAF1 : 0x18F2F8FC),
        NovelTimePeriod.afternoon => Color(blizzard ? 0x24CCD9E6 : 0x1BDDEAF4),
        NovelTimePeriod.evening => Color(blizzard ? 0x2A8799B2 : 0x229BAEC7),
        NovelTimePeriod.night => const Color(0x4D294568),
        NovelTimePeriod.midnight => const Color(0x68203957),
      };
      lightColors = switch (period) {
        NovelTimePeriod.morning => <Color>[
          Color(blizzard ? 0x30EDF4F8 : 0x35F5FAFC),
          const Color(0x14C8D8E6),
          Colors.transparent,
        ],
        NovelTimePeriod.noon => <Color>[
          Color(blizzard ? 0x2AE9F0F4 : 0x30F8FBFD),
          const Color(0x10D8E4EC),
          Colors.transparent,
        ],
        NovelTimePeriod.afternoon => const <Color>[
          Color(0x28E1EAF2),
          Color(0x139FB4C8),
          Colors.transparent,
        ],
        NovelTimePeriod.evening => const <Color>[
          Color(0x2097A8BE),
          Color(0x1C687A95),
          Color(0x220B1320),
        ],
        NovelTimePeriod.night => const <Color>[
          Color(0x183A5C83),
          Color(0x302A4364),
          Color(0x4B09101C),
        ],
        NovelTimePeriod.midnight => const <Color>[
          Color(0x122C4B71),
          Color(0x44213B5C),
          Color(0x65060D18),
        ],
      };
    } else {
      tint = switch (period) {
        NovelTimePeriod.morning => const Color(0x18FFD49A),
        NovelTimePeriod.noon => const Color(0x06FFFBEA),
        NovelTimePeriod.afternoon => const Color(0x17F1B06E),
        NovelTimePeriod.evening => const Color(0x32B85D38),
        NovelTimePeriod.night => const Color(0x4A203860),
        NovelTimePeriod.midnight => const Color(0x7310192C),
      };

      lightColors = switch (period) {
        NovelTimePeriod.morning => const <Color>[
          Color(0x3AFFDCA8),
          Color(0x0AFFF0D0),
          Colors.transparent,
        ],
        NovelTimePeriod.noon => const <Color>[
          Color(0x16FFFCE9),
          Colors.transparent,
          Colors.transparent,
        ],
        NovelTimePeriod.afternoon => const <Color>[
          Color(0x28F4B66F),
          Color(0x09E59A52),
          Colors.transparent,
        ],
        NovelTimePeriod.evening => const <Color>[
          Color(0x38D77B50),
          Color(0x1CA14642),
          Color(0x260B1020),
        ],
        NovelTimePeriod.night => const <Color>[
          Color(0x142D4B77),
          Color(0x2B213B61),
          Color(0x4D080D1A),
        ],
        NovelTimePeriod.midnight => const <Color>[
          Color(0x12243B64),
          Color(0x46101E38),
          Color(0x6D050A14),
        ],
      };
    }

    return IgnorePointer(
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero : const Duration(milliseconds: 2800),
        curve: Curves.easeInOutCubic,
        // Animate tint AND gradient; the old child DecoratedBox snapped its
        // night gradient even while the outer tint was still transitioning.
        decoration: BoxDecoration(
          color: tint,
          gradient: LinearGradient(
            begin: period == NovelTimePeriod.morning && !_isWetWeather
                ? Alignment.topLeft : Alignment.topCenter,
            end: Alignment.bottomRight,
            stops: const <double>[0, .48, 1],
            colors: lightColors,
          ),
        ),
      ),
    );
  }
}

class NovelWeatherOverlay extends StatefulWidget {
  const NovelWeatherOverlay({
    super.key,
    required this.effect,
    this.pureParticles = false,
  });

  final NovelWeatherEffect effect;
  final bool pureParticles;

  @override
  State<NovelWeatherOverlay> createState() => _NovelWeatherOverlayState();
}

class _NovelWeatherOverlayState extends State<NovelWeatherOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _animationsDisabled = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animationsDisabled = MediaQuery.of(context).disableAnimations;
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant NovelWeatherOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.effect != widget.effect) {
      _syncAnimation(reset: true);
    }
  }

  void _syncAnimation({bool reset = false}) {
    if (_animationsDisabled || widget.effect == NovelWeatherEffect.none) {
      // Respect reduced motion and stop unused weather tickers.
      _controller.stop();
      if (reset) _controller.value = 0;
      return;
    }
    if (reset) _controller.value = 0;
    if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.effect == NovelWeatherEffect.none) {
      return const SizedBox.shrink();
    }

    final compact = MediaQuery.sizeOf(context).shortestSide < 600;
    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final rawPhase = _animationsDisabled ? .18 : _controller.value;
            // 手机端把天气绘制节奏限制在约 20fps。AnimatedBuilder 仍可接收 ticker，
            // 但 phase 未变化的帧 shouldRepaint 会返回 false，显著减少 Canvas 重绘。
            final paintPhase = compact && !_animationsDisabled
                ? (rawPhase * 240).floorToDouble() / 240
                : rawPhase;
            return CustomPaint(
              painter: _NovelWeatherPainter(
                effect: widget.effect,
                phase: paintPhase,
                compact: compact,
                pureParticles: widget.pureParticles,
                reducedMotion: _animationsDisabled,
              ),
              size: Size.infinite,
            );
          },
        ),
      ),
    );
  }
}

class _NovelWeatherPainter extends CustomPainter {
  const _NovelWeatherPainter({
    required this.effect,
    required this.phase,
    required this.compact,
    this.pureParticles = false,
    this.reducedMotion = false,
  });

  final bool reducedMotion;
  final NovelWeatherEffect effect;
  final double phase;
  final bool compact;
  final bool pureParticles;

  static double _hash(int index, int salt) {
    final value = math.sin(index * 127.1 + salt * 311.7) * 43758.5453123;
    return value - value.floorToDouble();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    switch (effect) {
      case NovelWeatherEffect.none:
        return;
      case NovelWeatherEffect.cloudy:
        _paintCloudy(canvas, size);
        return;
      case NovelWeatherEffect.rain:
        _paintRain(canvas, size);
        return;
      case NovelWeatherEffect.heavyRain:
        _paintHeavyRain(canvas, size);
        return;
      case NovelWeatherEffect.snow:
        _paintSnow(canvas, size);
        return;
      case NovelWeatherEffect.blizzard:
        _paintBlizzard(canvas, size);
        return;
      case NovelWeatherEffect.thunderstorm:
        _paintThunderstorm(canvas, size);
        return;
      case NovelWeatherEffect.fog:
        _paintFog(canvas, size);
        return;
      case NovelWeatherEffect.wind:
        _paintWind(canvas, size);
        return;
      case NovelWeatherEffect.sandstorm:
        _paintWind(canvas, size, sand: true);
        return;
    }
  }

  void _paintRain(Canvas canvas, Size size) {
    if (!pureParticles) {
      final hazePaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            const Color(0x11283B49),
            const Color(0x061B2831),
            const Color(0x0D33444F),
          ],
        ).createShader(Offset.zero & size);
      canvas.drawRect(Offset.zero & size, hazePaint);
    }

    final count = compact ? 82 : 176;
    final backPaint = Paint()
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x35D6E8F4);
    final midPaint = Paint()
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x58E1EEF7);
    final frontPaint = Paint()
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x72EDF6FC);

    for (var i = 0; i < count; i++) {
      final depth = _hash(i, 1);
      final lane = _hash(i, 2);
      final seed = _hash(i, 3);
      final speedTurns = 7 + (_hash(i, 4) * 7).floor();
      final travel = (seed + phase * speedTurns) % 1.0;

      final length = 7.0 + depth * 21.0;
      final y = travel * (size.height + length + 24) - length - 12;
      final wind = 6.0 + depth * 14.0;
      final xBase = lane * (size.width + 48) - 24;
      final x = xBase + travel * wind;

      final paint = depth < .38
          ? backPaint
          : depth < .82
          ? midPaint
          : frontPaint;
      paint.strokeWidth = .28 + depth * .56;

      canvas.drawLine(
        Offset(x, y),
        Offset(x + 2.2 + depth * 4.5, y + length),
        paint,
      );
    }

    _paintRainSplashes(canvas, size);

    final softPaint = Paint()
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x30FFFFFF)
      ..strokeWidth = 1.15
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.35);
    for (var i = 0; i < (compact ? 3 : 5); i++) {
      final seed = _hash(i, 21);
      final travel = (seed + phase * (1 + (i % 2))) % 1.0;
      final x = _hash(i, 22) * size.width + travel * 12;
      final y = travel * (size.height + 88) - 54;
      canvas.drawLine(Offset(x, y), Offset(x + 7, y + 48), softPaint);
    }
  }

  void _paintCloudy(Canvas canvas, Size size) {
    if (pureParticles) return; // 纯阴天且没有粒子的话，什么都不画

    final shade = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const <Color>[
          Color(0x342B3440),
          Color(0x162C3640),
          Color(0x0C202832),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, shade);

    final cloudPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(.08, -.92),
        radius: 1.18,
        colors: const <Color>[
          Color(0x384D5864),
          Color(0x1D3C4650),
          Colors.transparent,
        ],
        stops: const <double>[0, .52, 1],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, cloudPaint);
    _paintDriftingVeil(
      canvas,
      size,
      const Color(0xFF687783),
      strength: .07,
      high: true,
    );
  }

  void _paintHeavyRain(Canvas canvas, Size size) {
    if (!pureParticles) {
      final dark = Paint()..color = const Color(0x24202B36);
      canvas.drawRect(Offset.zero & size, dark);
    }
    _paintRain(canvas, size);

    final extraPaint = Paint()
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x55DFEEF7);
    final count = compact ? 58 : 136;
    for (var i = 0; i < count; i++) {
      final depth = _hash(i, 81);
      final travel = (_hash(i, 82) + phase * (12 + (i % 7))) % 1.0;
      final length = 9.0 + depth * 24.0;
      final x = _hash(i, 83) * (size.width + 44) - 22 + travel * 16;
      final y = travel * (size.height + 56) - 34;
      extraPaint.strokeWidth = .30 + depth * .52;
      canvas.drawLine(
        Offset(x, y),
        Offset(x + 3 + depth * 5.5, y + length),
        extraPaint,
      );
    }
  }

  void _paintBlizzard(Canvas canvas, Size size) {
    if (!pureParticles) {
      final veil = Paint()..color = const Color(0x283B4754);
      canvas.drawRect(Offset.zero & size, veil);
    }
    _paintSnow(canvas, size);
    _paintDriftingVeil(canvas, size, const Color(0xFFCFDFEB), strength: .09);

    final streakPaint = Paint()
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x65F3F7FA);
    final count = compact ? 50 : 110;
    for (var i = 0; i < count; i++) {
      final depth = _hash(i, 91);
      final travel = (_hash(i, 92) + phase * (6 + (i % 4))) % 1.0;
      final x = travel * (size.width + 90) - 45;
      final y =
          _hash(i, 93) * size.height + math.sin(phase * math.pi * 2 + i) * 18;
      final len = 10 + depth * 24;
      streakPaint.strokeWidth = .45 + depth * .8;
      canvas.drawLine(
        Offset(x, y),
        Offset(x + len, y + len * .28),
        streakPaint,
      );
    }
  }

  void _paintThunderstorm(Canvas canvas, Size size) {
    if (!pureParticles) {
      final stormDarkPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            const Color(0x52050B12),
            const Color(0x3808121C),
            const Color(0x28050A10),
          ],
          stops: const <double>[0, .58, 1],
        ).createShader(Offset.zero & size);
      canvas.drawRect(Offset.zero & size, stormDarkPaint);

      final cloudShadePaint = Paint()
        ..shader = RadialGradient(
          center: const Alignment(.18, -.92),
          radius: 1.15,
          colors: <Color>[
            const Color(0x78101825),
            const Color(0x3D111A24),
            Colors.transparent,
          ],
          stops: const <double>[0, .52, 1],
        ).createShader(Offset.zero & size);
      canvas.drawRect(Offset.zero & size, cloudShadePaint);
    }

    _paintRain(canvas, size);

    final extraPaint = Paint()
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x45DDEBF4);
    final extraCount = compact ? 38 : 82;
    for (var i = 0; i < extraCount; i++) {
      final depth = _hash(i, 71);
      final seed = _hash(i, 72);
      final travel = (seed + phase * (12 + (i % 7))) % 1.0;
      final length = 10.0 + depth * 25.0;
      final x = _hash(i, 73) * (size.width + 40) - 20 + travel * 18;
      final y = travel * (size.height + 56) - 34;
      extraPaint.strokeWidth = .34 + depth * .52;
      canvas.drawLine(
        Offset(x, y),
        Offset(x + 3 + depth * 5, y + length),
        extraPaint,
      );
    }

    if (reducedMotion) return;
    final seconds = phase * 12.0;
    double pulse(double center, double width) {
      final d = (seconds - center).abs();
      if (d >= width) return 0;
      final x = 1 - d / width;
      return Curves.easeOut.transform(x);
    }

    final flash = math.max(
      math.max(pulse(1.15, .11), pulse(1.34, .07) * .58),
      math.max(pulse(6.05, .09), pulse(9.72, .13) * .78),
    );
    if (flash <= 0) return;

    if (!pureParticles) {
      final flashPaint = Paint()
        ..color = const Color(
          0xFFE4EEFF,
        ).withOpacity((flash * .46).clamp(0.0, .46).toDouble());
      canvas.drawRect(Offset.zero & size, flashPaint);
    }

    if (pulse(6.05, .09) > .35) {
      final bolt = Path()
        ..moveTo(size.width * .72, -8)
        ..lineTo(size.width * .67, size.height * .16)
        ..lineTo(size.width * .70, size.height * .25)
        ..lineTo(size.width * .63, size.height * .43)
        ..lineTo(size.width * .66, size.height * .50);
      final glow = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 5.5
        ..color = const Color(0x667EAEFF)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.5);
      final core = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 1.15
        ..color = const Color(0xE8EFF6FF);
      canvas.drawPath(bolt, glow);
      canvas.drawPath(bolt, core);
    }
  }

  void _paintSnow(Canvas canvas, Size size) {
    if (!pureParticles) {
      final veilPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            const Color(0x0AFFFFFF),
            Colors.transparent,
            const Color(0x102A3540),
          ],
        ).createShader(Offset.zero & size);
      canvas.drawRect(Offset.zero & size, veilPaint);
    }

    final count = compact ? 50 : 108;
    final crispPaint = Paint()..style = PaintingStyle.fill;
    final softPaint = Paint()
      ..style = PaintingStyle.fill
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2);

    for (var i = 0; i < count; i++) {
      final depth = _hash(i, 31);
      final seed = _hash(i, 32);
      final speedTurns = depth > .72 ? 2 : 1;
      final travel = (seed + phase * speedTurns) % 1.0;

      final radius = .85 + depth * 2.65;
      final fallY = travel * (size.height + 42) - 22;
      final amplitude = 7 + depth * 24;
      final frequency = 1.0 + (_hash(i, 33) * 2).floor();
      final sway =
          math.sin(
            phase * math.pi * 2 * frequency + _hash(i, 34) * math.pi * 2,
          ) *
          amplitude;
      final x = _hash(i, 35) * size.width + sway;

      final opacity = .30 + depth * .58;
      final paint = depth > .82 ? softPaint : crispPaint;
      paint.color = Colors.white.withOpacity(
        opacity.clamp(0.0, .88).toDouble(),
      );

      canvas.drawCircle(Offset(x, fallY), radius, paint);

      if (depth > .90) {
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(x + radius * .8, fallY + radius * 1.4),
            width: radius * 1.15,
            height: radius * 2.5,
          ),
          paint,
        );
      }
    }
  }

  void _paintRainSplashes(Canvas canvas, Size size) {
    final heavy =
        effect == NovelWeatherEffect.heavyRain ||
        effect == NovelWeatherEffect.thunderstorm;
    final count = compact ? (heavy ? 18 : 9) : (heavy ? 36 : 18);
    final paint = Paint()..style = PaintingStyle.stroke;
    for (var i = 0; i < count; i++) {
      final t = (_hash(i, 110) + phase * (heavy ? 24 : 16)) % 1.0;
      final x = _hash(i, 111) * size.width;
      final y = size.height * (.55 + _hash(i, 112) * .42);
      final radius = 1.5 + t * (3 + _hash(i, 113) * 5);
      paint
        ..strokeWidth = .55
        ..color = const Color(
          0xFFCEE2EE,
        ).withValues(alpha: (1 - t) * (heavy ? .24 : .15));
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(x, y),
          width: radius * 2,
          height: radius * .48,
        ),
        paint,
      );
      if (heavy && t < .28) {
        final lift = math.sin(t / .28 * math.pi) * 5;
        canvas.drawLine(Offset(x - 2, y), Offset(x - 4, y - lift), paint);
        canvas.drawLine(Offset(x + 2, y), Offset(x + 4, y - lift), paint);
      }
    }
  }

  void _paintDriftingVeil(
    Canvas canvas,
    Size size,
    Color color, {
    double strength = .12,
    bool high = false,
  }) {
    final count = compact ? 4 : 7;
    final paint = Paint();
    for (var i = 0; i < count; i++) {
      final depth = _hash(i, 120);
      final travel = (_hash(i, 121) + phase * (i.isEven ? 1 : 2)) % 1.0;
      final width = size.width * (1.0 + depth * .9);
      final height = size.height * (high ? .45 : .22 + depth * .22);
      final x = -width / 2 + travel * (size.width + width);
      final y = size.height * (high ? -.05 + depth * .3 : .18 + depth * .8);
      final rect = Rect.fromCenter(
        center: Offset(x, y),
        width: width,
        height: height,
      );
      final edgeFade = math.min(1.0, math.min(travel, 1 - travel) * 8);
      paint.shader = RadialGradient(
        colors: [
          color.withValues(alpha: strength * edgeFade),
          color.withValues(alpha: 0),
        ],
        stops: const [0, 1],
      ).createShader(const Rect.fromLTWH(-1, -1, 2, 2));
      canvas.save();
      canvas.translate(rect.center.dx, rect.center.dy);
      canvas.scale(rect.width / 2, rect.height / 2);
      canvas.drawCircle(Offset.zero, 1, paint);
      canvas.restore();
    }
  }

  void _paintFog(Canvas canvas, Size size) {
    if (pureParticles) return;
    final tint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0x0C9DAEB6), Color(0x229DAEB6), Color(0x329DAEB6)],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, tint);
    _paintDriftingVeil(canvas, size, const Color(0xFFD9E2E5), strength: .15);
  }

  void _paintWind(Canvas canvas, Size size, {bool sand = false}) {
    if (sand && !pureParticles) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = const Color(0x2489673F),
      );
      _paintDriftingVeil(canvas, size, const Color(0xFFCAAA77), strength: .18);
    }
    final gust = .5 + .5 * math.sin(phase * math.pi * 4);
    final count = compact ? (sand ? 42 : 12) : (sand ? 86 : 24);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < count; i++) {
      final depth = _hash(i, 130);
      final travel = (_hash(i, 131) + phase * (3 + i % 4)) % 1.0;
      final x = travel * (size.width + 160) - 80;
      final y =
          _hash(i, 132) * size.height + math.sin(phase * math.pi * 2 + i) * 15;
      paint
        ..strokeWidth = sand ? .6 + depth : .5
        ..color = (sand ? const Color(0xFFEAD4A3) : const Color(0xFFD7E4E8))
            .withValues(alpha: (sand ? .12 : .06) + depth * .12 + gust * .05);
      if (sand) {
        canvas.drawLine(Offset(x, y), Offset(x + 3 + depth * 14, y - 1), paint);
      } else {
        final length = 24 + depth * 55;
        canvas.drawPath(
          Path()
            ..moveTo(x, y)
            ..quadraticBezierTo(
              x + length * .5,
              y - 8 - gust * 5,
              x + length,
              y - 3,
            ),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _NovelWeatherPainter oldDelegate) {
    return oldDelegate.effect != effect ||
        oldDelegate.phase != phase ||
        oldDelegate.compact != compact ||
        oldDelegate.pureParticles != pureParticles ||
        oldDelegate.reducedMotion != reducedMotion; // 增加对比纯粒子状态
  }
}

class NovelWorldBackground extends StatefulWidget {
  const NovelWorldBackground({
    super.key,
    required this.url,
    this.memoryBytes,
    this.memoryCacheKey = '',
    this.parallaxStrength = 1.5,
    this.fallbackAsset = '',
    this.storyboardMode = false,
    this.storyboardPanelIndex = -1,
    this.storyboardGridRows = 2,
    this.characterPresent = false,
    this.storyLens = false,
    this.isGenerating = false,
    this.weatherEffect = NovelWeatherEffect.none,
    this.timePeriod = NovelTimePeriod.noon,
    this.disableEnvironmentTint = true, // ⚠️ 直接把这里的 false 改成 true！
  });

  final String url;
  final Uint8List? memoryBytes;
  final String memoryCacheKey;
  final double parallaxStrength;
  final String fallbackAsset;
  final bool storyboardMode;
  final int storyboardPanelIndex;
  final int storyboardGridRows;
  final bool characterPresent;
  final bool storyLens;
  final bool isGenerating;
  final NovelWeatherEffect weatherEffect;
  final NovelTimePeriod timePeriod;
  final bool disableEnvironmentTint; // 新增变量声明

  @override
  State<NovelWorldBackground> createState() => _NovelWorldBackgroundState();
}

class _NovelBackgroundCrop {
  const _NovelBackgroundCrop(this.storyboardMode, this.panelIndex, this.gridRows);

  factory _NovelBackgroundCrop.fromWidget(NovelWorldBackground value) =>
      _NovelBackgroundCrop(value.storyboardMode, value.storyboardPanelIndex,
          value.storyboardGridRows > 1 ? value.storyboardGridRows : 2);

  final bool storyboardMode;
  final int panelIndex;
  final int gridRows;

  String get key => '$storyboardMode:$panelIndex:$gridRows';
}

class _ResolvedNovelBackgroundImage {
  _ResolvedNovelBackgroundImage({required this.bytes, required this.image});

  final Uint8List bytes;
  final ui.Image image;

  void dispose() => image.dispose();
}

class _NovelWorldBackgroundState extends State<NovelWorldBackground>
    with SingleTickerProviderStateMixin {
  // Cross-mount latch for the last successfully rendered remote story image.
  // GameShell / route restoration can rebuild this widget with a temporarily empty URL;
  // keeping this outside the State instance prevents a one-frame storyboard from vanishing
  // into the fallback when the whole State is recreated.
  static String _stickySuccessfulRemoteUrl = '';
  static bool _stickySuccessfulUseOriginalNetworkUrl = false;
  static DateTime? _stickySuccessfulAt;
  static _NovelBackgroundCrop? _stickySuccessfulCrop;
  static const Duration _stickySuccessfulTtl = Duration(minutes: 30);

  late final AnimationController _motionController;
  bool _lowPowerEffects = false;
  bool _animationsDisabled = false;

  // 真正显示在屏幕上的 source key：新图完整解码后才更新，避免切图黑屏。
  // 对正式剧情它就是 URL / asset；对开发者本地图则是 memory:<cacheKey>。
  late String _displayedUrl;
  _NovelBackgroundCrop? _displayedCropStore;
  _NovelBackgroundCrop get _displayedCrop =>
      _displayedCropStore ??= _NovelBackgroundCrop.fromWidget(widget);
  Uint8List? _displayedMemoryBytes;
  // CDN resize 变体偶发失败时，当前成功画面可锁定为原始 URL。
  // 只有下一张图片确认解码成功后才会更新这组 displayed 状态。
  bool _displayedUseOriginalNetworkUrl = false;
  // true = 屏幕上目前只是小图（完整图还在下载/解码）。_displayedUrl 仍是完整图 URL，
  // 所以 AnimatedSwitcher 的 key 不变，小图 -> 大图是原地无缝升级，不会再播一次淡入。
  bool _displayedThumbOnly = false;
  int _loadToken = 0;

  // 2.5D 资源。人物立绘不进入这条链路，只有世界背景参与 Depth + Shader。
  Uint8List? _debugDepthPng;
  bool _depthGenerating = false;
  String _depthSourceKey = '';
  String _depthError = '';
  String _shaderError = '';
  int _depthToken = 0;
  ui.FragmentShader? _parallaxShader;
  ui.Image? _parallaxSourceImage;
  ui.Image? _parallaxDepthImage;

  // 设备运动：陀螺仪负责即时响应，加速度计的重力方向负责慢速锚定，
  // 避免纯陀螺仪积分长期漂移。
  StreamSubscription<GyroscopeEvent>? _gyroscopeSubscription;
  StreamSubscription<AccelerometerEvent>? _accelerometerSubscription;
  DateTime? _lastGyroscopeTimestamp;
  double? _gravityOriginX;
  double? _gravityOriginY;
  double _sensorViewX = 0;
  double _sensorViewY = 0;
  bool? _lastLandscape;

  // 手指只作为背景视差的“辅助输入”。使用 PointerRouter 监听原始指针，
  // 不创建新的横滑 GestureRecognizer，因此不会抢 NovelDialogPanel 的翻页手势。
  int? _activeTouchPointer;
  Offset? _touchAnchor;
  double _touchStartX = 0;
  double _touchStartY = 0;
  double _touchViewX = 0;
  double _touchViewY = 0;
  Timer? _touchReturnTimer;
  bool _pointerRouteRegistered = false;

  double _viewX = 0;
  double _viewY = 0;

  bool get _depthParallaxSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  bool get _parallaxReady =>
      !_displayedCrop.storyboardMode &&
      _depthParallaxSupported &&
      _depthSourceKey == _displayedUrl.trim() &&
      _parallaxShader != null &&
      _parallaxSourceImage != null &&
      _parallaxDepthImage != null;

  double get _effectiveParallaxStrength =>
      widget.parallaxStrength.clamp(.15, 2.5).toDouble();

  String _sourceKeyForWidget(NovelWorldBackground value) {
    final bytes = value.memoryBytes;
    if (bytes != null && bytes.isNotEmpty) {
      final explicitKey = value.memoryCacheKey.trim();
      final key = explicitKey.isNotEmpty
          ? explicitKey
          : '${bytes.lengthInBytes}:${identityHashCode(bytes)}';
      return 'memory:$key';
    }
    return value.url.trim();
  }

  bool _isRemoteSource(String value) =>
      value.startsWith('http://') || value.startsWith('https://');

  bool get _hasFreshStickyRemote {
    final url = _stickySuccessfulRemoteUrl.trim();
    final at = _stickySuccessfulAt;
    if (url.isEmpty || at == null) return false;
    return DateTime.now().difference(at) <= _stickySuccessfulTtl;
  }

  void _rememberSuccessfulRemote(
    String value, {
    required bool useOriginalNetworkUrl,
    _NovelBackgroundCrop? crop,
  }) {
    final clean = value.trim();
    if (!_isRemoteSource(clean)) return;
    _stickySuccessfulRemoteUrl = clean;
    _stickySuccessfulUseOriginalNetworkUrl = useOriginalNetworkUrl;
    _stickySuccessfulAt = DateTime.now();
    _stickySuccessfulCrop = crop ?? _displayedCrop;
  }

  void _restoreStickyRemoteIfNeeded(String requested) {
    if (requested.trim().isNotEmpty || !_hasFreshStickyRemote) return;
    _displayedUrl = _stickySuccessfulRemoteUrl;
    _displayedCropStore = _stickySuccessfulCrop ?? _NovelBackgroundCrop.fromWidget(widget);
    _displayedMemoryBytes = null;
    _displayedUseOriginalNetworkUrl = _stickySuccessfulUseOriginalNetworkUrl;
    debugPrint(
      '[NovelBG] restored sticky storyboard after remount: $_displayedUrl',
    );
  }

  @override
  void initState() {
    super.initState();
    _motionController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 22),
    );
    final requestedSource = _sourceKeyForWidget(widget);
    _displayedUrl = requestedSource;
    _displayedCropStore = _NovelBackgroundCrop.fromWidget(widget);
    _displayedMemoryBytes = widget.memoryBytes;
    _restoreStickyRemoteIfNeeded(requestedSource);
    final shownAtStart = _displayedUrl.trim();
    if (_isRemoteSource(shownAtStart) &&
        NovelImageProvider.thumb(shownAtStart) != null) {
      _displayedThumbOnly = true; // 首帧先用小图，完整图后台升级
    }

    if (_depthParallaxSupported) {
      WidgetsBinding.instance.pointerRouter.addGlobalRoute(
        _handleGlobalPointerEvent,
      );
      _pointerRouteRegistered = true;
      _startMotionSensors();
      unawaited(_loadParallaxShader());
    }

    // context / ImageConfiguration 在首帧后才稳定；此时再从已经显示的
    // ImageProvider 取像素并交给 Depth Anything。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_displayedThumbOnly) {
        unawaited(
          _upgradeThumbToFull(
            _displayedUrl.trim(),
            _displayedMemoryBytes,
            ++_loadToken,
            Stopwatch()..start(),
          ),
        );
      } else {
        unawaited(_prepareDepthForDisplayedImage());
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final media = MediaQuery.of(context);
    final nextLowPower = media.size.shortestSide < 600;
    final nextAnimationsDisabled = media.disableAnimations;
    final nextLandscape = media.size.width > media.size.height;

    if (_lastLandscape != null && _lastLandscape != nextLandscape) {
      _resetMotionReference();
    }
    _lastLandscape = nextLandscape;
    _lowPowerEffects = nextLowPower;
    _animationsDisabled = nextAnimationsDisabled;

    if (_animationsDisabled) {
      _sensorViewX = 0;
      _sensorViewY = 0;
      _touchViewX = 0;
      _touchViewY = 0;
      _viewX = 0;
      _viewY = 0;
    }
    _syncLegacyBackgroundMotion();
  }

  @override
  void didUpdateWidget(covariant NovelWorldBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = _sourceKeyForWidget(widget);
    final previous = _sourceKeyForWidget(oldWidget);
    _displayedCropStore ??= _NovelBackgroundCrop.fromWidget(oldWidget);
    // A pending replacement owns no pixels yet. Keep the decoded image's crop
    // until that replacement commits; same-image page changes are immediate.
    if (next == _displayedUrl) {
      _displayedCropStore = _NovelBackgroundCrop.fromWidget(widget);
    }
    if (next != previous) {
      unawaited(_preloadThenSwap(next, widget.memoryBytes));
    }

    if (oldWidget.storyboardMode != widget.storyboardMode) {
      // Switching between world background and storyboard CG must also switch the
      // rendering pipeline even when the URL itself happens to stay unchanged.
      _depthToken += 1;
      _clearParallaxImages();
      _depthGenerating = false;
      _depthError = '';
      _syncLegacyBackgroundMotion();
      if (!widget.storyboardMode) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_prepareDepthForDisplayedImage());
        });
      }
    }
  }

  @override
  void dispose() {
    if (_pointerRouteRegistered) {
      WidgetsBinding.instance.pointerRouter.removeGlobalRoute(
        _handleGlobalPointerEvent,
      );
    }
    _touchReturnTimer?.cancel();
    final gyroscopeSubscription = _gyroscopeSubscription;
    final accelerometerSubscription = _accelerometerSubscription;
    if (gyroscopeSubscription != null) {
      unawaited(gyroscopeSubscription.cancel());
    }
    if (accelerometerSubscription != null) {
      unawaited(accelerometerSubscription.cancel());
    }
    _parallaxSourceImage?.dispose();
    _parallaxDepthImage?.dispose();
    _parallaxShader?.dispose();
    _motionController.dispose();
    _loadToken++; // 让所有还在飞行中的 precache 回调失效
    _depthToken++; // 丢弃仍在执行中的 depth 结果
    super.dispose();
  }

  void _syncLegacyBackgroundMotion() {
    if (_animationsDisabled || _parallaxReady || _displayedCrop.storyboardMode) {
      _motionController.stop();
      if (_animationsDisabled) _motionController.value = .5;
      return;
    }
    if (!_motionController.isAnimating) {
      _motionController.repeat(reverse: true);
    }
  }

  void _resetMotionReference() {
    _lastGyroscopeTimestamp = null;
    _gravityOriginX = null;
    _gravityOriginY = null;
    _sensorViewX = 0;
    _sensorViewY = 0;
    _viewX = _touchViewX.clamp(-1.0, 1.0).toDouble();
    _viewY = _touchViewY.clamp(-1.0, 1.0).toDouble();
  }

  void _startMotionSensors() {
    if (!_depthParallaxSupported) return;

    _gyroscopeSubscription =
        gyroscopeEventStream(
          samplingPeriod: SensorInterval.gameInterval,
        ).listen(
          _handleGyroscopeEvent,
          onError: (Object error, StackTrace stack) {
            debugPrint('2.5D gyroscope unavailable: $error');
          },
          cancelOnError: true,
        );

    _accelerometerSubscription =
        accelerometerEventStream(
          samplingPeriod: SensorInterval.uiInterval,
        ).listen(
          _handleAccelerometerEvent,
          onError: (Object error, StackTrace stack) {
            debugPrint('2.5D accelerometer unavailable: $error');
          },
          cancelOnError: true,
        );
  }

  void _handleGyroscopeEvent(GyroscopeEvent event) {
    if (!mounted || _animationsDisabled) return;

    final previous = _lastGyroscopeTimestamp;
    _lastGyroscopeTimestamp = event.timestamp;
    if (previous == null) return;

    var dt = event.timestamp.difference(previous).inMicroseconds / 1000000.0;
    if (!dt.isFinite || dt <= 0 || dt > .20) return;
    dt = dt.clamp(.004, .05).toDouble();

    final landscape = _lastLandscape ?? false;
    final horizontalRate = landscape ? -event.x : event.y;
    final verticalRate = landscape ? event.y : -event.x;

    // 强视差手感：左右更明显，上下稍弱，避免横屏游玩时产生过强晕动。
    // 2.5 档现在会在轻微倾斜时就产生清晰的近远景分离，而不是只在大幅转动时可见。
    const horizontalGyroGain = 1.95;
    const verticalGyroGain = 1.65;
    _sensorViewX = (_sensorViewX + horizontalRate * dt * horizontalGyroGain)
        .clamp(-.98, .98)
        .toDouble();
    _sensorViewY = (_sensorViewY + verticalRate * dt * verticalGyroGain)
        .clamp(-.98, .98)
        .toDouble();
    _publishParallaxView();
  }

  void _handleAccelerometerEvent(AccelerometerEvent event) {
    if (!mounted || _animationsDisabled) return;

    _gravityOriginX ??= event.x;
    _gravityOriginY ??= event.y;
    final originX = _gravityOriginX;
    final originY = _gravityOriginY;
    if (originX == null || originY == null) return;

    final dx = event.x - originX;
    final dy = event.y - originY;
    final landscape = _lastLandscape ?? false;

    // 重力锚点也同步增强，否则陀螺仪推开后会被过于保守的锚定迅速“吃掉”。
    // 横向仍比纵向稍强：横屏视觉小说里左右景深最自然。
    final targetX = (landscape ? -dy : dx) / 3.35;
    final targetY = (landscape ? -dx : -dy) / 3.75;

    // 保留慢速稳定感，但提高锚定目标幅度与跟随比例。
    _sensorViewX =
        (_sensorViewX * .86 + targetX.clamp(-.94, .94).toDouble() * .14)
            .clamp(-.98, .98)
            .toDouble();
    _sensorViewY =
        (_sensorViewY * .87 + targetY.clamp(-.90, .90).toDouble() * .13)
            .clamp(-.98, .98)
            .toDouble();
    _publishParallaxView();
  }

  void _handleGlobalPointerEvent(PointerEvent event) {
    if (!mounted || !_depthParallaxSupported || _animationsDisabled) return;
    if (event.kind != PointerDeviceKind.touch &&
        event.kind != PointerDeviceKind.stylus &&
        event.kind != PointerDeviceKind.invertedStylus) {
      return;
    }

    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return;
    final localPosition = renderObject.globalToLocal(event.position);
    final localBounds = Offset.zero & renderObject.size;

    if (event is PointerDownEvent) {
      if (_activeTouchPointer != null || !localBounds.contains(localPosition)) {
        return;
      }
      _touchReturnTimer?.cancel();
      _activeTouchPointer = event.pointer;
      _touchAnchor = localPosition;
      _touchStartX = _touchViewX;
      _touchStartY = _touchViewY;
      return;
    }

    if (event.pointer != _activeTouchPointer) return;

    if (event is PointerMoveEvent) {
      final anchor = _touchAnchor;
      if (anchor == null) return;
      final width = math.max(1.0, renderObject.size.width);
      final height = math.max(1.0, renderObject.size.height);
      final delta = localPosition - anchor;

      _touchViewX = (_touchStartX + delta.dx / (width * .42))
          .clamp(-.62, .62)
          .toDouble();
      _touchViewY = (_touchStartY + delta.dy / (height * .36))
          .clamp(-.62, .62)
          .toDouble();
      _publishParallaxView();
      return;
    }

    if (event is PointerUpEvent || event is PointerCancelEvent) {
      _activeTouchPointer = null;
      _touchAnchor = null;
      _scheduleTouchRecentering();
    }
  }

  void _scheduleTouchRecentering() {
    _touchReturnTimer?.cancel();
    if (_touchViewX.abs() < .001 && _touchViewY.abs() < .001) return;

    _touchReturnTimer = Timer.periodic(const Duration(milliseconds: 16), (
      timer,
    ) {
      if (!mounted || _activeTouchPointer != null) {
        timer.cancel();
        return;
      }
      _touchViewX *= .82;
      _touchViewY *= .82;
      if (_touchViewX.abs() < .002 && _touchViewY.abs() < .002) {
        _touchViewX = 0;
        _touchViewY = 0;
        timer.cancel();
      }
      _publishParallaxView();
    });
  }

  void _publishParallaxView() {
    final nextX = (_sensorViewX + _touchViewX).clamp(-1.0, 1.0).toDouble();
    final nextY = (_sensorViewY + _touchViewY).clamp(-1.0, 1.0).toDouble();
    if ((nextX - _viewX).abs() < .0015 && (nextY - _viewY).abs() < .0015) {
      return;
    }

    _viewX = nextX;
    _viewY = nextY;
    if (_parallaxReady && mounted) {
      setState(() {});
    }
  }

  Future<void> _loadParallaxShader() async {
    if (!_depthParallaxSupported) return;
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/depth_parallax.frag',
      );
      final shader = program.fragmentShader();
      if (!mounted) {
        shader.dispose();
        return;
      }
      _parallaxShader?.dispose();
      _parallaxShader = shader;
      _shaderError = '';
      _syncLegacyBackgroundMotion();
      setState(() {});
    } catch (error, stack) {
      debugPrint('2.5D shader load failed: $error');
      debugPrint('$stack');
      if (!mounted) return;
      setState(() => _shaderError = error.toString());
      _syncLegacyBackgroundMotion();
    }
  }

  ImageProvider? _providerFor(
    String value, {
    Uint8List? memoryBytes,
    bool useOriginalNetworkUrl = false,
    bool thumb = false,
  }) {
    if (value.isEmpty) return null;
    if (thumb) {
      return _isRemoteSource(value) ? NovelImageProvider.thumb(value) : null;
    }
    if (value.startsWith('memory:')) {
      final bytes = memoryBytes;
      if (bytes == null || bytes.isEmpty) return null;
      return MemoryImage(bytes);
    }
    if (value.startsWith('data:image/')) {
      try {
        return MemoryImage(base64Decode(value.split(',').last));
      } catch (_) {
        return null;
      }
    }

    if (value.startsWith('http://') || value.startsWith('https://')) {
      // 统一入口：解码限制在 maxDecodeEdge，且各处 ImageCache key 一致。
      return NovelImageProvider.network(value);
    }
    return AssetImage(value);
  }

  /// 新图必须先完整解码成功，才有资格替换当前画面。
  ///
  /// 这里把当前成功背景当成“锁存帧”：
  /// - 上游短暂给空 URL：忽略，绝不清屏；
  /// - resize/CDN 变体失败：自动重试原始 URL；
  /// - 两个 URL 都失败：继续显示上一张成功图；
  /// - 只有新图确认可解码后才更新 _displayedUrl。
  ///
  /// 这样历史翻页 / storyboard 状态异步更新时，即使中间出现空值、迟到值或
  /// CDN resize 抖动，也不会出现“正确画面闪一下随后变黑”的窗口。
  Future<void> _preloadThenSwap(String value, Uint8List? memoryBytes) async {
    final token = ++_loadToken;
    final nextValue = value.trim();

    if (nextValue.isEmpty) {
      debugPrint(
        '[NovelBG] ignore empty background update; keep=${_displayedUrl.trim()}',
      );
      return;
    }

    final provider = _providerFor(nextValue, memoryBytes: memoryBytes);
    if (provider == null) {
      debugPrint(
        '[NovelBG] ignore invalid background source; keep=${_displayedUrl.trim()} next=$nextValue',
      );
      return;
    }

    final watch = Stopwatch()..start();

    // 阶段 1（可选）：有小图规则、且完整图还没进缓存时，先把小图顶上去。
    // 完整图已缓存就直接跳过，避免"先糊后清"的多余闪烁。
    final thumbProvider = _providerFor(nextValue, thumb: true);
    if (thumbProvider != null && !await _isFullImageCached(provider)) {
      if (!mounted || token != _loadToken) return;
      // 完整图同时开始下载，不等小图。
      unawaited(precacheImage(provider, context, onError: (_, __) {}));
      Object? thumbError;
      await precacheImage(
        thumbProvider,
        context,
        onError: (error, stack) {
          thumbError = error;
        },
      );
      if (!mounted || token != _loadToken) return;
      if (thumbError == null) {
        setState(() {
          _displayedUrl = nextValue;
          _displayedCropStore = _NovelBackgroundCrop.fromWidget(widget);
          _displayedMemoryBytes = memoryBytes;
          _displayedUseOriginalNetworkUrl = false;
          _displayedThumbOnly = true;
        });
        _syncLegacyBackgroundMotion();
        debugPrint(
          '[NovelImageTiming] background thumb shown ms=${watch.elapsedMilliseconds}',
        );
      }
    }

    // 阶段 2：完整图解码完成后替换（无小图时就是原来的单段流程）。
    await _upgradeThumbToFull(nextValue, memoryBytes, token, watch);
  }

  Future<bool> _isFullImageCached(ImageProvider provider) async {
    try {
      final key = await provider.obtainKey(
        createLocalImageConfiguration(context),
      );
      final status = PaintingBinding.instance.imageCache.statusForKey(key);
      return status.keepAlive || status.live;
    } catch (_) {
      return false;
    }
  }

  /// 完整图解码成功后才上屏；失败则保持当前画面（小图或上一张好图）。
  Future<void> _upgradeThumbToFull(
    String value,
    Uint8List? memoryBytes,
    int token,
    Stopwatch watch,
  ) async {
    if (!mounted) return;
    final provider = _providerFor(value, memoryBytes: memoryBytes);
    if (provider == null) return;

    Object? loadError;
    await precacheImage(
      provider,
      context,
      onError: (error, stack) {
        loadError = error;
      },
    );
    if (loadError != null) {
      debugPrint(
        '[NovelImageTiming] background preload failed ms=${watch.elapsedMilliseconds}',
      );
      return; // Keep the last good frame. Controller handles preview fallback.
    }
    debugPrint(
      '[NovelImageTiming] background ready ms=${watch.elapsedMilliseconds}',
    );

    // token 不一致说明等待图片期间上游又切到了更新的一张，只认最新请求。
    if (!mounted || token != _loadToken) return;

    setState(() {
      _displayedUrl = value;
      _displayedCropStore = _NovelBackgroundCrop.fromWidget(widget);
      _displayedMemoryBytes = memoryBytes;
      _displayedUseOriginalNetworkUrl = false;
      _displayedThumbOnly = false;
    });
    _rememberSuccessfulRemote(value, useOriginalNetworkUrl: false);
    _syncLegacyBackgroundMotion();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && token == _loadToken) {
        debugPrint(
          '[NovelImageTiming] displayed ms=${watch.elapsedMilliseconds}',
        );
      }
    });
    unawaited(_prepareDepthForDisplayedImage());
  }

  Future<_ResolvedNovelBackgroundImage?> _imageFrameFromProvider(
    ImageProvider provider,
  ) async {
    final completer = Completer<_ResolvedNovelBackgroundImage?>();
    final stream = provider.resolve(createLocalImageConfiguration(context));
    late final ImageStreamListener listener;

    listener = ImageStreamListener(
      (info, synchronousCall) async {
        stream.removeListener(listener);
        final ownedImage = info.image.clone();
        try {
          // Depth 模型输入只有几百像素，没必要把整张大图编码成 PNG。
          final bytes = await _encodeDepthInput(info.image);
          if (bytes == null || bytes.isEmpty) {
            ownedImage.dispose();
            if (!completer.isCompleted) completer.complete(null);
            return;
          }
          if (!completer.isCompleted) {
            completer.complete(
              _ResolvedNovelBackgroundImage(bytes: bytes, image: ownedImage),
            );
          } else {
            ownedImage.dispose();
          }
        } catch (error, stack) {
          ownedImage.dispose();
          if (!completer.isCompleted) completer.completeError(error, stack);
        }
      },
      onError: (Object error, StackTrace? stackTrace) {
        stream.removeListener(listener);
        if (!completer.isCompleted) {
          completer.completeError(error, stackTrace ?? StackTrace.current);
        }
      },
    );

    stream.addListener(listener);
    return completer.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () {
        stream.removeListener(listener);
        return null;
      },
    );
  }

  /// 深度推理输入的长边上限。若 DepthService 内部需要更大输入，调大这个值。
  static const int _depthInputMaxEdge = 768;

  Future<Uint8List?> _encodeDepthInput(ui.Image source) async {
    final w = source.width;
    final h = source.height;
    final scale = math.min(1.0, _depthInputMaxEdge / math.max(w, h));
    if (scale >= 1.0) {
      final data = await source.toByteData(format: ImageByteFormat.png);
      return data?.buffer.asUint8List();
    }
    final tw = math.max(1, (w * scale).round());
    final th = math.max(1, (h * scale).round());
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawImageRect(
      source,
      Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      Rect.fromLTWH(0, 0, tw.toDouble(), th.toDouble()),
      Paint()..filterQuality = FilterQuality.medium,
    );
    final picture = recorder.endRecording();
    ui.Image? small;
    try {
      small = await picture.toImage(tw, th);
      final data = await small.toByteData(format: ImageByteFormat.png);
      return data?.buffer.asUint8List();
    } finally {
      small?.dispose();
      picture.dispose();
    }
  }

  Future<ui.Image> _decodeUiImage(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      final frame = await codec.getNextFrame();
      return frame.image;
    } finally {
      codec.dispose();
    }
  }

  void _clearParallaxImages() {
    _parallaxSourceImage?.dispose();
    _parallaxDepthImage?.dispose();
    _parallaxSourceImage = null;
    _parallaxDepthImage = null;
    _debugDepthPng = null;
    _depthSourceKey = '';
  }

  Future<void> _prepareDepthForDisplayedImage() async {
    if (!_depthParallaxSupported || !mounted) return;
    if (_displayedThumbOnly) return; // 小图阶段不跑深度，完整图就绪后再跑

    if (_displayedCrop.storyboardMode) {
      // A storyboard is already a composed cinematic frame. Depth-based motion can
      // tear silhouettes, hands and hair away from their intended contact points.
      // Keep it flat and let the existing fade/scale transition provide motion.
      if (_parallaxSourceImage != null ||
          _parallaxDepthImage != null ||
          _depthGenerating ||
          _depthSourceKey.isNotEmpty) {
        setState(() {
          _depthToken += 1;
          _clearParallaxImages();
          _depthGenerating = false;
          _depthError = '';
        });
        _syncLegacyBackgroundMotion();
      }
      return;
    }

    final sourceKey = _displayedUrl.trim();
    final provider = _providerFor(
      sourceKey,
      memoryBytes: _displayedMemoryBytes,
      useOriginalNetworkUrl: _displayedUseOriginalNetworkUrl,
    );
    if (provider == null || sourceKey.isEmpty) {
      if (mounted) {
        setState(() {
          _clearParallaxImages();
          _depthGenerating = false;
          _depthError = '';
        });
        _syncLegacyBackgroundMotion();
      }
      return;
    }

    // 当前画面已经拥有 source + depth 两张 GPU 图片时不做任何工作。
    if (_depthSourceKey == sourceKey &&
        _parallaxSourceImage != null &&
        _parallaxDepthImage != null) {
      return;
    }

    final token = ++_depthToken;
    setState(() {
      _depthGenerating = true;
      _depthError = '';
      _debugDepthPng = null;
    });

    _ResolvedNovelBackgroundImage? resolved;
    ui.Image? depthImage;
    try {
      // 背景已经在 _preloadThenSwap 中 precache；这里通常直接从 Flutter
      // ImageCache 取得解码图，不再次请求网络原图。
      resolved = await _imageFrameFromProvider(provider);
      if (resolved == null || resolved.bytes.isEmpty) {
        throw StateError('无法取得背景图片像素');
      }

      // Backward compatibility: only historical extreme-tall stitched storyboard
      // sheets stay flat. Normal portrait/square CGs are valid Depth inputs and should
      // receive the same 2.5D treatment as landscape scene backgrounds.
      final sourceAspectHeightOverWidth =
          resolved.image.height / resolved.image.width;
      if (sourceAspectHeightOverWidth >= 2.35) {
        final width = resolved.image.width;
        final height = resolved.image.height;
        resolved.dispose();
        resolved = null;
        if (!mounted ||
            token != _depthToken ||
            sourceKey != _displayedUrl.trim()) {
          return;
        }
        setState(() {
          _clearParallaxImages();
          _depthGenerating = false;
          _depthError = '';
        });
        debugPrint(
          '[NovelBG] keep flat image for extreme-tall stitched source: ${width}x$height',
        );
        _syncLegacyBackgroundMotion();
        return;
      }

      // 全局 DepthService 缓存以 URL/asset key 去重：同一张背景只跑一次 ONNX。
      final depthPng = await DepthService.instance.generatePngCached(
        sourceKey,
        resolved.bytes,
      );
      depthImage = await _decodeUiImage(depthPng);

      if (!mounted ||
          token != _depthToken ||
          sourceKey != _displayedUrl.trim()) {
        resolved.dispose();
        depthImage.dispose();
        return;
      }

      final nextSourceImage = resolved.image;
      resolved = null; // ownership moves to _parallaxSourceImage
      final nextDepthImage = depthImage;
      depthImage = null; // ownership moves to _parallaxDepthImage

      setState(() {
        _parallaxSourceImage?.dispose();
        _parallaxDepthImage?.dispose();
        _parallaxSourceImage = nextSourceImage;
        _parallaxDepthImage = nextDepthImage;
        _debugDepthPng = depthPng;
        _depthSourceKey = sourceKey;
        _depthGenerating = false;
        _depthError = '';
      });
      _syncLegacyBackgroundMotion();
    } catch (error, stack) {
      resolved?.dispose();
      depthImage?.dispose();
      if (!mounted || token != _depthToken) return;
      setState(() {
        _debugDepthPng = null;
        _depthGenerating = false;
        _depthError = error.toString();
      });
      debugPrint('Depth Anything background inference failed: $error');
      debugPrint('$stack');
      _syncLegacyBackgroundMotion();
    }
  }

  Widget _depthDebugPreview() {
    if (!_depthParallaxSupported || !kDebugMode) {
      return const SizedBox.shrink();
    }

    Widget content;
    if (_debugDepthPng != null) {
      content = Image.memory(
        _debugDepthPng!,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        filterQuality: FilterQuality.low,
      );
    } else if (_depthGenerating) {
      content = const Center(
        child: SizedBox.square(
          dimension: 18,
          child: CircularProgressIndicator(strokeWidth: 1.5),
        ),
      );
    } else {
      final failed = _depthError.isNotEmpty || _shaderError.isNotEmpty;
      content = Center(
        child: Text(
          failed ? '2.5D 失败' : '等待 Depth',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 10,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    return Positioned(
      top: 92,
      right: 10,
      child: IgnorePointer(
        child: Container(
          width: 112,
          height: 168,
          clipBehavior: Clip.hardEdge,
          decoration: BoxDecoration(
            color: const Color(0xCC090B0D),
            border: Border.all(color: Colors.white24, width: .7),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              content,
              Align(
                alignment: Alignment.topLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 3,
                  ),
                  color: const Color(0xB8000000),
                  child: Text(
                    _parallaxReady
                        ? '2.5D  ${_effectiveParallaxStrength.toStringAsFixed(1)}'
                        : 'DEPTH',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 8.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .4,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _darkFallbackGradient() {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color(0xFF25282B),
            Color(0xFF121416),
            Color(0xFF08090A),
          ],
        ),
      ),
    );
  }

  Widget _fallback() {
    final asset = widget.fallbackAsset.trim();
    if (asset.isEmpty) return _darkFallbackGradient();

    // This asset is missing from the current web bundle (404 at
    // assets/assets/images/home_background.jpg). Do not keep issuing a failing
    // request every time the story background temporarily has no source.
    if (kIsWeb && asset.endsWith('home_background.jpg')) {
      return _darkFallbackGradient();
    }

    return Transform.scale(
      scale: 1.06,
      child: Image.asset(
        asset,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => _darkFallbackGradient(),
      ),
    );
  }

  Widget _stickyRemoteImageOrFallback({String exclude = ''}) {
    final sticky = _stickySuccessfulRemoteUrl.trim();
    if (!_hasFreshStickyRemote || sticky.isEmpty || sticky == exclude.trim()) {
      return _fallback();
    }
    final provider = _providerFor(
      sticky,
      useOriginalNetworkUrl: _stickySuccessfulUseOriginalNetworkUrl,
    );
    if (provider == null) return _fallback();
    return Image(
      image: provider,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, __, ___) => _fallback(),
    );
  }

  Widget _image() {
    // 这里读的是已经确认解码完成的 _displayedUrl，而不是仍可能在加载的 widget.url。
    final value = _displayedUrl;
    // Outgoing switcher children must retain their own cell, including when a
    // LayoutBuilder rebuilds them halfway through the next frame's transition.
    final crop = _displayedCrop;
    final storyboardMode = crop.storyboardMode;
    final panelIndex = crop.panelIndex;
    final gridRows = crop.gridRows;
    final thumbOnly = _displayedThumbOnly;
    final provider = _providerFor(
      value,
      memoryBytes: _displayedMemoryBytes,
      useOriginalNetworkUrl: _displayedUseOriginalNetworkUrl,
      thumb: _displayedThumbOnly,
    );
    if (provider == null) return _stickyRemoteImageOrFallback(exclude: value);
    return Image(
      image: provider,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (frame != null && _isRemoteSource(value) && !thumbOnly) {
          _rememberSuccessfulRemote(
            value,
            useOriginalNetworkUrl: _displayedUseOriginalNetworkUrl,
            crop: crop,
          );
        }
        if (storyboardMode && panelIndex >= 0) {
          final index = panelIndex;
          return ClipRect(
            child: LayoutBuilder(
              builder: (context, box) {
                // The generated grid has a painted gutter across each boundary.
                // Enlarge the selected cell about its own center, inside the clip,
                // so the blurred backdrop and foreground sample the same interior.
                return Transform.scale(
                  scale: 1.025,
                  child: OverflowBox(
                    alignment: Alignment(
                      index.isEven ? -1 : 1,
                      -1 + 2 * (index ~/ 2) / (gridRows - 1),
                    ),
                    minWidth: box.maxWidth * 2,
                    maxWidth: box.maxWidth * 2,
                    minHeight: box.maxHeight * gridRows,
                    maxHeight: box.maxHeight * gridRows,
                    child: child,
                  ),
                );
              },
            ),
          );
        }
        return child;
      },
      errorBuilder: (_, error, __) {
        debugPrint(
          '[NovelBG] displayed image failed; trying sticky. current=$value error=$error',
        );
        return _stickyRemoteImageOrFallback(exclude: value);
      },
    );
  }

  Widget _buildComicPresentation() {
    // Capture both layers now; outgoing frames must not rebuild from new state.
    final backdrop = _image();
    final foreground = widget.storyLens ? NovelStoryLens(child: _image()) : _image();
    return RepaintBoundary(child: LayoutBuilder(
    builder: (context, box) {
      final width = math.min(box.maxWidth, box.maxHeight * 1.5);
      return Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: NovelPalette.background),
          ClipRect(
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: 40, sigmaY: 40, tileMode: ui.TileMode.clamp),
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(width: 1500, height: 1000, child: backdrop),
              ),
            ),
          ),
          Center(
            child: SizedBox(
              width: width,
              height: width / 1.5,
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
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
                    stops: [0, .1, .9, 1],
                  ).createShader(r),
                  child: foreground,
                ),
              ),
            ),
          ),
        ],
      );
    },
  ));
  }

  Widget _buildFlatImageLayer() {
    return AnimatedSwitcher(
      duration: Duration(
        milliseconds: _displayedCrop.storyboardMode
            ? 650
            : (_lowPowerEffects ? 800 : 1500),
      ),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeOutCubic,
      transitionBuilder: (child, animation) {
        final isIncoming =
            child.key ==
            ValueKey<String>('$_displayedUrl:${_displayedCrop.key}');
        if (isIncoming && _displayedCrop.storyboardMode) {
          return FadeTransition(opacity: animation, child: child);
        }
        if (isIncoming) {
          return FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween<double>(begin: 1.05, end: 1.0).animate(animation),
              child: child,
            ),
          );
        }
        // 老图保持 100% 可见，直到新图完整盖住，避免网络切图白屏。
        return child;
      },
      child: SizedBox.expand(
        key: ValueKey<String>('$_displayedUrl:${_displayedCrop.key}'),
        child: _displayedCrop.storyboardMode ? _buildComicPresentation() : _image(),
      ),
    );
  }

  Widget _buildLegacyBackgroundLayer(double blur) {
    final imageLayer = _buildFlatImageLayer();
    return AnimatedBuilder(
      animation: _motionController,
      child: imageLayer,
      builder: (context, child) {
        final raw = _animationsDisabled ? .5 : _motionController.value;
        final t = Curves.easeInOut.transform(raw);
        final breathe = math.sin(t * math.pi);

        final scale = _lowPowerEffects
            ? 1.035 + breathe * .012
            : 1.052 + breathe * .016;
        final dx = _lowPowerEffects ? 9 - 18 * t : 14 - 28 * t;
        final dy = _lowPowerEffects ? 5 - 10 * t : 8 - 16 * t;

        Widget movingChild = child ?? const SizedBox.shrink();
        if (!_lowPowerEffects && blur > 0) {
          movingChild = ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
            child: movingChild,
          );
        }

        return Transform.scale(
          scale: scale,
          alignment: Alignment.center,
          child: Transform.translate(
            offset: Offset(dx, dy),
            child: movingChild,
          ),
        );
      },
    );
  }

  Widget _buildParallaxSurface(double blur) {
    final source = _parallaxSourceImage;
    final depth = _parallaxDepthImage;
    final shader = _parallaxShader;
    if (source == null || depth == null || shader == null) {
      return _buildLegacyBackgroundLayer(blur);
    }

    Widget surface = LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        if (!width.isFinite || !height.isFinite || width <= 0 || height <= 0) {
          return _image();
        }

        // Shader 的画布保持原图宽高比，再用 cover 逻辑让它溢出并居中裁切。
        // 这样 2.5D 不会把 16:9 / 3:2 背景硬拉伸到手机屏幕比例。
        final sourceAspect = source.width / source.height;
        final targetAspect = width / height;
        late final double paintWidth;
        late final double paintHeight;
        if (targetAspect > sourceAspect) {
          paintWidth = width;
          paintHeight = width / sourceAspect;
        } else {
          paintHeight = height;
          paintWidth = height * sourceAspect;
        }

        return ClipRect(
          child: OverflowBox(
            alignment: Alignment.center,
            minWidth: paintWidth,
            maxWidth: paintWidth,
            minHeight: paintHeight,
            maxHeight: paintHeight,
            child: SizedBox(
              width: paintWidth,
              height: paintHeight,
              child: CustomPaint(
                painter: _NovelBackgroundParallaxPainter(
                  shader: shader,
                  source: source,
                  depth: depth,
                  viewX: _animationsDisabled ? 0 : _viewX,
                  viewY: _animationsDisabled ? 0 : _viewY,
                  strength: _effectiveParallaxStrength,
                ),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        );
      },
    );

    if (!_lowPowerEffects && blur > 0) {
      surface = ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: surface,
      );
    }
    return surface;
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: NovelSettingsService.sceneEffects,
    builder: (context, enabled, _) => _buildScene(context, enabled),
  );

  Widget _buildScene(BuildContext context, bool enabled) {
    // AI 背景统一后处理只发生在世界背景层内部：人物、正文、选项、输入框
    // 都不进入这条链路。时间 / 天气仍然在后面叠加，保留原有昼夜语义。
    final weatherDim = widget.disableEnvironmentTint
        ? .0
        : switch (widget.weatherEffect) {
            NovelWeatherEffect.thunderstorm => .18,
            NovelWeatherEffect.heavyRain => .09,
            NovelWeatherEffect.blizzard => .06,
            NovelWeatherEffect.cloudy => .03,
            _ => .0,
          };
    final dim = math.max(weatherDim, widget.characterPresent ? .025 : .0);

    // 原来人物出现时整张背景 blur=2.2，会连中心主体一起明显变糊。
    // 现在只留极轻的空气柔化；手机低功耗路径本身不会执行 ImageFiltered。
    final blur = enabled && widget.characterPresent ? .65 : 0.0;

    final rawBackgroundLayer = _displayedCrop.storyboardMode
        ? _buildFlatImageLayer()
        : enabled && _parallaxReady
        ? _buildParallaxSurface(blur)
        : _buildLegacyBackgroundLayer(blur);

    // 轻微降饱和 + 极轻暖化。矩阵只处理背景本体，不碰时间 / 天气颜色，
    // 因此不同来源的 AI 图会更接近同一套美术语言，又不会被统一染黄。
    final backgroundLayer = ColorFiltered(
      colorFilter: const ColorFilter.matrix(<double>[
        .9448,
        .0596,
        .0116,
        0,
        0,
        .0299,
        .9587,
        .0114,
        0,
        0,
        .0295,
        .0578,
        .8977,
        0,
        0,
        0,
        0,
        0,
        1,
        0,
      ]),
      child: widget.storyLens && !_displayedCrop.storyboardMode
          ? NovelStoryLens(child: rawBackgroundLayer)
          : rawBackgroundLayer,
    );

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        // 1. 继续全屏铺满；只在背景本体内部做统一色彩处理。
        ClipRect(child: RepaintBoundary(child: enabled ? backgroundLayer : rawBackgroundLayer)),

        // 2. 原有时间 / 天气保持原顺序，避免统一滤镜破坏夜晚、雨雪等语义。
        if (!widget.disableEnvironmentTint)
          NovelTimeOverlay(
            period: widget.timePeriod,
            weatherEffect: widget.weatherEffect,
          ),

        AnimatedContainer(
          duration: const Duration(milliseconds: 760),
          curve: Curves.easeOutCubic,
          color: Colors.black.withOpacity(dim),
        ),

        if (widget.weatherEffect != NovelWeatherEffect.none)
          NovelWeatherOverlay(
            effect: widget.weatherEffect,
            pureParticles: widget.disableEnvironmentTint, // 传递给天气画布
          ),

        // 3. 中央主体基本不压；从约 70% 半径以后才逐步进入四周雾暗。
        // 这层主要压住 AI 背景常见的边缘高频细节，不会形成明显黑框。
        if (enabled) const DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -.08),
              radius: 1.12,
              stops: <double>[.38, .70, .88, 1],
              colors: <Color>[
                Colors.transparent,
                Colors.transparent,
                Color(0x100A0C0E),
                Color(0x2A050708),
              ],
            ),
          ),
        ),

        // 4. 横屏两侧再加极淡的空气层，让左右 HUD / 人物附近少一点杂讯。
        // 中间 60% 完全透明，因此场景主体和远景焦点仍然清楚。
        if (enabled) const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              stops: <double>[0, .20, .80, 1],
              colors: <Color>[
                Color(0x0D0A0C0D),
                Colors.transparent,
                Colors.transparent,
                Color(0x0D0A0C0D),
              ],
            ),
          ),
        ),

        // 5. 底部只在后 40% 开始渐暗，专门给正文 / 选项 / 输入区留对比度。
        // 比旧版 .38 的整底压黑更晚、更柔，不会让场景像套了黑色对话框。
        if (enabled) const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: <double>[0, .58, .80, 1],
              colors: <Color>[
                Colors.transparent,
                Colors.transparent,
                Color(0x18070A0D),
                Color(0x46050709),
              ],
            ),
          ),
        ),

        // 保留生成中的轻微光感，但不让它成为长期滤镜。
        IgnorePointer(
          child: AnimatedOpacity(
            opacity: enabled ? (widget.isGenerating ? .15 : .045) : 0,
            duration: const Duration(milliseconds: 600),
            child: const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[
                    Color(0x12FFFFFF),
                    Colors.transparent,
                    Color(0x0C000000),
                  ],
                ),
              ),
            ),
          ),
        ),
        _depthDebugPreview(),
      ],
    );
  }
}

class _NovelBackgroundParallaxPainter extends CustomPainter {
  const _NovelBackgroundParallaxPainter({
    required this.shader,
    required this.source,
    required this.depth,
    required this.viewX,
    required this.viewY,
    required this.strength,
  });

  final ui.FragmentShader shader;
  final ui.Image source;
  final ui.Image depth;
  final double viewX;
  final double viewY;
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    shader.setFloat(0, size.width);
    shader.setFloat(1, size.height);
    shader.setFloat(2, viewX);
    shader.setFloat(3, viewY);
    // 正式剧情把 UI 的 0.15~2.5 强度映射得更有存在感。
    // 2.5 会得到约 3.05 的 shader 强度；同步增加 overscan，避免强位移露边。
    final visualStrength = strength * 1.22;
    shader.setFloat(4, visualStrength);
    shader.setFloat(5, 1.06 + visualStrength * .045);
    shader.setImageSampler(0, source);
    shader.setImageSampler(1, depth);

    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(covariant _NovelBackgroundParallaxPainter oldDelegate) {
    return oldDelegate.source != source ||
        oldDelegate.depth != depth ||
        oldDelegate.viewX != viewX ||
        oldDelegate.viewY != viewY ||
        oldDelegate.strength != strength ||
        oldDelegate.shader != shader;
  }
}
