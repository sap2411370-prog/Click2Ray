import 'package:flutter_test/flutter_test.dart';
import 'package:click2ray/core/connection_quality_monitor.dart';

void main() {
  group('ConnectionQualityMonitor', () {
    final start = DateTime.utc(2026, 12, 9, 12);

    test('requires two consecutive poor samples and a known-good alternative', () {
      final monitor = ConnectionQualityMonitor();

      expect(monitor.observe(
        score: 25, hasKnownGoodAlternative: true, now: start,
      ), isFalse);
      expect(monitor.observe(
        score: 28, hasKnownGoodAlternative: false,
        now: start.add(const Duration(minutes: 15)),
      ), isFalse);
      expect(monitor.observe(
        score: 22, hasKnownGoodAlternative: true,
        now: start.add(const Duration(minutes: 30)),
      ), isTrue);
    });

    test('a recovered or intermediate score resets consecutive failures', () {
      final monitor = ConnectionQualityMonitor();

      expect(monitor.observe(
        score: 20, hasKnownGoodAlternative: true, now: start,
      ), isFalse);
      expect(monitor.observe(
        score: 60, hasKnownGoodAlternative: true,
        now: start.add(const Duration(minutes: 1)),
      ), isFalse);
      expect(monitor.observe(
        score: 20, hasKnownGoodAlternative: true,
        now: start.add(const Duration(minutes: 2)),
      ), isFalse);
    });

    test('enforces a 30-minute cooldown between failovers', () {
      final monitor = ConnectionQualityMonitor();

      expect(monitor.observe(
        score: 20, hasKnownGoodAlternative: true, now: start,
      ), isFalse);
      expect(monitor.observe(
        score: 20, hasKnownGoodAlternative: true,
        now: start.add(const Duration(minutes: 1)),
      ), isTrue);
      expect(monitor.observe(
        score: 20, hasKnownGoodAlternative: true,
        now: start.add(const Duration(minutes: 10)),
      ), isFalse);
      expect(monitor.observe(
        score: 20, hasKnownGoodAlternative: true,
        now: start.add(const Duration(minutes: 31)),
      ), isTrue);
    });

    test('does not fail over without a measured alternative', () {
      final monitor = ConnectionQualityMonitor();

      expect(monitor.observe(
        score: 10, hasKnownGoodAlternative: false, now: start,
      ), isFalse);
      expect(monitor.observe(
        score: 10, hasKnownGoodAlternative: false,
        now: start.add(const Duration(minutes: 15)),
      ), isFalse);
      expect(monitor.consecutiveLowSamples, 2);
    });
  });
}
