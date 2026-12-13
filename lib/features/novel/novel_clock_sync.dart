import 'novel_models.dart';

/// History clocks bootstrap the UI; only current snapshots can advance it.
class NovelClockSync {
  bool _hasCurrentClock = false;
  int? _lastMinute;
  int generation = 0;

  void reset() {
    generation++;
    _hasCurrentClock = false;
    _lastMinute = null;
  }

  bool accept(NovelStoryClock clock, {bool historical = false, int? requestGeneration}) {
    if (requestGeneration != null && requestGeneration != generation) return false;
    if (historical) return !_hasCurrentClock;
    final minute = clock.minuteOfDay == null ? null : (clock.dayIndex - 1) * 1440 + clock.minuteOfDay!;
    if (clock.enabled && _hasCurrentClock && _lastMinute != null &&
        (minute == null || minute < _lastMinute!)) return false;
    _hasCurrentClock = true;
    _lastMinute = clock.enabled ? minute : null;
    return true;
  }
}
