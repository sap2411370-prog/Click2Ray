import 'package:flutter_test/flutter_test.dart';
import 'package:click2ray/core/latency_aggregate.dart';

void main() {
  test('uses median of successful latency samples and ignores failures', () {
    final result = LatencyAggregate.from([30, -1, 50, 40, -1]);
    expect(result.medianMs, 40);
    expect(result.totalSamples, 5);
    expect(result.successfulSamples.length, 3);
    expect(result.successRatio, 0.6);
  });
  test('averages the middle pair for an even successful sample count', () {
    expect(LatencyAggregate.from([20, 40]).medianMs, 30);
  });
  test('returns unknown median for no successful samples', () {
    final result = LatencyAggregate.from([-1, 0, -1]);
    expect(result.medianMs, isNull);
    expect(result.successRatio, 0);
    expect(result.jitterMs, 0);
  });
}
