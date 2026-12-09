import 'package:flutter_test/flutter_test.dart';
import 'package:click2ray/core/click_ai_engine.dart';

void main() {
  const engine = ClickAiEngine();
  final now = DateTime.utc(2026, 12, 9, 12);

  test('prefers fresh stable server over low-ping unstable server', () {
    final ranked = engine.rank([
      ClickAiObservation(
        id: 'fast-unstable',
        pingMs: 35,
        stabilityScore: 25,
        jitterMs: 45,
        sampleCount: 5,
        lastTestAt: now,
        downloadMbps: 4,
      ),
      ClickAiObservation(
        id: 'stable',
        pingMs: 65,
        stabilityScore: 96,
        jitterMs: 3,
        sampleCount: 5,
        lastTestAt: now,
        downloadMbps: 30,
      ),
    ], now: now);

    expect(ranked.first.id, 'stable');
  });

  test('uses measured upload throughput when comparing otherwise equal servers', () {
    final ranked = engine.rank([
      ClickAiObservation(
        id: 'slow-upload',
        pingMs: 40,
        stabilityScore: 95,
        jitterMs: 2,
        sampleCount: 5,
        lastTestAt: now,
        downloadMbps: 30,
        uploadMbps: 1,
      ),
      ClickAiObservation(
        id: 'fast-upload',
        pingMs: 40,
        stabilityScore: 95,
        jitterMs: 2,
        sampleCount: 5,
        lastTestAt: now,
        downloadMbps: 30,
        uploadMbps: 40,
      ),
    ], now: now);

    expect(ranked.first.id, 'fast-upload');
  });

  test('excludes failed and stale servers from automatic failover', () {
    final candidates = engine.failoverCandidates([
      ClickAiObservation(
        id: 'failed-current',
        pingMs: 20,
        stabilityScore: 100,
        jitterMs: 1,
        sampleCount: 5,
        lastTestAt: now,
      ),
      ClickAiObservation(
        id: 'stale',
        pingMs: 40,
        stabilityScore: 90,
        jitterMs: 2,
        sampleCount: 5,
        lastTestAt: now.subtract(const Duration(days: 4)),
      ),
      ClickAiObservation(
        id: 'fresh-backup',
        pingMs: 80,
        stabilityScore: 90,
        jitterMs: 4,
        sampleCount: 3,
        lastTestAt: now.subtract(const Duration(minutes: 5)),
      ),
    ], failedId: 'failed-current', now: now);

    expect(candidates.map((item) => item.id), ['fresh-backup']);
  });

  test('marks unknown and failed measurements as ineligible', () {
    final decision = engine.evaluate(const ClickAiObservation(
      id: 'unknown',
      pingMs: -1,
      stabilityScore: 0,
      jitterMs: 0,
      sampleCount: 0,
      lastTestAt: null,
    ), now: now);

    expect(decision.eligible, isFalse);
    expect(decision.confidence, 0);
  });

  test('prefers the server with better Instagram reachability', () {
    final ranked = engine.rank([
      ClickAiObservation(
        id: 'instagram-blocked',
        pingMs: 40,
        stabilityScore: 95,
        jitterMs: 2,
        sampleCount: 5,
        lastTestAt: now,
        downloadMbps: 25,
        uploadMbps: 10,
        instagramCompatibilityScore: 0,
      ),
      ClickAiObservation(
        id: 'instagram-reachable',
        pingMs: 40,
        stabilityScore: 95,
        jitterMs: 2,
        sampleCount: 5,
        lastTestAt: now,
        downloadMbps: 25,
        uploadMbps: 10,
        instagramCompatibilityScore: 95,
      ),
    ], now: now);

    expect(ranked.first.id, 'instagram-reachable');
  });

}
