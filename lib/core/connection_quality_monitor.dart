class ConnectionQualityMonitor {
  int _consecutiveLowSamples = 0;
  DateTime? _lastFailoverAt;

  static const int poorScoreThreshold = 40;
  static const int recoveryScoreThreshold = 55;
  static const int requiredLowSamples = 2;
  static const Duration failoverCooldown = Duration(minutes: 30);

  bool observe({
    required int score,
    required bool hasKnownGoodAlternative,
    required DateTime now,
  }) {
    if (score >= recoveryScoreThreshold) {
      _consecutiveLowSamples = 0;
      return false;
    }
    if (score >= poorScoreThreshold) {
      _consecutiveLowSamples = 0;
      return false;
    }

    _consecutiveLowSamples++;
    if (_consecutiveLowSamples < requiredLowSamples ||
        !hasKnownGoodAlternative) {
      return false;
    }

    final previous = _lastFailoverAt;
    if (previous != null) {
      final elapsed = now.difference(previous);
      if (elapsed.isNegative || elapsed < failoverCooldown) return false;
    }

    _lastFailoverAt = now;
    _consecutiveLowSamples = 0;
    return true;
  }

  void resetSession() {
    _consecutiveLowSamples = 0;
  }

  int get consecutiveLowSamples => _consecutiveLowSamples;
}
