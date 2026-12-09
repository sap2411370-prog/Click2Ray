import 'package:flutter_test/flutter_test.dart';
import 'package:click2ray/core/quick_connect_planner.dart';

void main() {
  const planner = QuickConnectPlanner();
  final now = DateTime.utc(2026, 12, 9, 12);

  QuickConnectCandidate candidate(
    String id, {
    bool valid = true,
    double score = 100,
    int? ping = 80,
    DateTime? tested,
    DateTime? connected,
    bool? lastProbeSucceeded,
  }) => QuickConnectCandidate(
    id: id,
    structurallyValid: valid,
    score: score,
    pingMs: ping,
    lastTestAt: tested,
    lastConnectedAt: connected,
    lastProbeSucceeded: lastProbeSucceeded ?? (ping == null ? null : ping > 0),
  );

  test('prefers a recently successful tunnel before lower-latency alternatives', () {
    final result = planner.rank([
      candidate('fastest', score: 1, tested: now, ping: 20),
      candidate('last-good', score: 50, tested: now, ping: 60,
          connected: now.subtract(const Duration(minutes: 20))),
    ], now: now, lastSuccessfulId: 'last-good');

    expect(result, ['last-good', 'fastest']);
  });

  test('ignores stale, failed and structurally invalid candidates', () {
    final result = planner.rank([
      candidate('stale', tested: now.subtract(const Duration(days: 4))),
      candidate('failed', tested: now, ping: -1),
      candidate('invalid', valid: false, tested: now),
      candidate('fresh', score: 10, tested: now),
    ], now: now, failedId: 'fresh', fallbackId: 'invalid');

    expect(result, isEmpty);
  });

  test('uses fresh measured candidates then the selected profile as fallback', () {
    final result = planner.rank([
      candidate('measured', score: 5, tested: now, ping: 45),
      candidate('selected', ping: null, tested: null),
      candidate('old-success', ping: 60, tested: now.subtract(const Duration(days: 4)),
          connected: now.subtract(const Duration(days: 2))),
    ], now: now, fallbackId: 'selected');

    expect(result, ['measured', 'selected']);
  });

  test('does not prioritize a future last-success timestamp', () {
    final result = planner.rank([
      candidate('future', score: 50, tested: now, ping: 60,
          connected: now.add(const Duration(minutes: 1))),
      candidate('fresh', score: 10, tested: now, ping: 30),
    ], now: now, lastSuccessfulId: 'future');

    expect(result.first, 'fresh');
  });
  test('does not prioritize a recent success when a newer probe failed', () {
    final result = planner.rank([
      candidate('recently-broken', score: 1, ping: 60, tested: now,
          connected: now.subtract(const Duration(hours: 1)), lastProbeSucceeded: false),
      candidate('working', score: 20, ping: 45, tested: now),
    ], now: now, lastSuccessfulId: 'recently-broken');

    expect(result.first, 'working');
  });

}
