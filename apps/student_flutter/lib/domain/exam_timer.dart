/// Countdown anchored to SERVER time.
///
/// At every sync we record the server-reported remaining seconds and restart a
/// monotonic stopwatch. Remaining time is `serverRemaining - elapsed`, so
/// changing the device clock or timezone cannot extend (or shorten) the
/// attempt. The server rejects late answers regardless of what this shows.
class ExamTimer {
  ExamTimer({Duration Function()? elapsed}) : _elapsedOverride = elapsed;

  final Duration Function()? _elapsedOverride;
  final Stopwatch _sw = Stopwatch();
  Duration? _serverRemaining;

  bool get isTimed => _serverRemaining != null;

  /// Sync from a server payload: `expires_at - server_now`.
  void syncFromServer({required DateTime serverNow, required DateTime? expiresAt}) {
    if (expiresAt == null) {
      _serverRemaining = null;
      return;
    }
    final r = expiresAt.difference(serverNow);
    _serverRemaining = r.isNegative ? Duration.zero : r;
    _sw
      ..reset()
      ..start();
  }

  Duration get _elapsed => _elapsedOverride?.call() ?? _sw.elapsed;

  Duration? get remaining {
    final base = _serverRemaining;
    if (base == null) return null;
    final r = base - _elapsed;
    return r.isNegative ? Duration.zero : r;
  }

  bool get isExpired => remaining == Duration.zero;

  static String format(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }
}
