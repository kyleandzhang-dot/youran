/// Uses monotonic elapsed time so clock changes cannot trigger extra NPC calls.
class NovelSceneIdleGate {
  static const interval = Duration(seconds: 30);
  Duration? _lastActivity;
  Duration? _lastAttempt;
  String? _sceneId;

  void activity(Duration now) => _lastActivity = now;

  bool takeAttempt(
    Duration now, {
    required String sceneId,
    required bool available,
    bool local = false,
    bool moving = false,
  }) {
    final delay = local ? const Duration(seconds: 6) : interval;
    if (_sceneId != sceneId) {
      _sceneId = sceneId;
      _lastActivity = now;
      _lastAttempt = null;
      return false;
    }
    if (!available || (moving && !local)) {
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

/// One live question at a time. Replaying history cannot restart a question.
class NovelReplyWait {
  Duration _remaining = Duration.zero;
  Duration? _since;
  String _scene = '';
  String _turn = '';
  String token = '';
  String actor = '';
  String channel = 'nearby';
  int seconds = 0;
  int unanswered = 0;
  bool get pending => seconds > 0;
  bool get story => pending && token.isEmpty;

  void arm(String scene, String turn, int delay, {String id = '', String speaker = '',
      String scope = 'nearby', int previous = 0}) {
    cancel();
    if (scene.isEmpty || delay <= 0 || delay > 300) return;
    _scene = scene;
    _turn = turn;
    seconds = delay < 20 ? 20 : delay;
    _remaining = Duration(seconds: seconds);
    unanswered = previous + 1;
    token = id;
    actor = speaker;
    channel = scope;
  }

  void suspend(Duration now) {
    if (_since != null) _remaining -= now - _since!;
    _since = null;
  }

  bool take(Duration now, {required String scene, required String turn, required bool ready}) {
    if (!pending) return false;
    if (scene != _scene || turn != _turn) {
      cancel();
      return false;
    }
    if (!ready) {
      suspend(now);
      return false;
    }
    _since ??= now;
    if (now - _since! < _remaining) return false;
    _since = null;
    seconds = 0;
    return true;
  }

  void cancel() {
    _since = null;
    seconds = 0;
    unanswered = 0;
    token = actor = '';
    channel = 'nearby';
  }
}
