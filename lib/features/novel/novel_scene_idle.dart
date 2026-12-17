/// Uses monotonic elapsed time so clock changes cannot trigger extra NPC calls.
class NovelSceneIdleGate {
  static const interval = Duration(seconds: 30);
  Duration? _lastActivity;
  Duration? _lastAttempt;
  String? _sceneId;

  void activity(Duration now) => _lastActivity = now;

  bool takeAttempt(Duration now, {required String sceneId, required bool available, bool local = false}) {
    final delay = local ? const Duration(seconds: 10) : interval;
    if (_sceneId != sceneId) {
      _sceneId = sceneId;
      _lastActivity = now;
      _lastAttempt = null;
      return false;
    }
    if (!available) {
      activity(now);
      return false;
    }
    if (_lastActivity == null) {
      activity(now);
      return false;
    }
    if (now - _lastActivity! < delay ||
        (_lastAttempt != null && now - _lastAttempt! < delay)) {
      return false;
    }
    // Quiet replies and errors also count as attempts: never poll every second.
    _lastAttempt = now;
    return true;
  }
}
