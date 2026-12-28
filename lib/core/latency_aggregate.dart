import 'dart:math' as math;

/// Aggregates recent probe rounds without treating failed samples as latency.
class LatencyAggregate {
  const LatencyAggregate({required this.totalSamples, required this.successfulSamples,
    required this.medianMs, required this.jitterMs});
  final int totalSamples;
  final List<int> successfulSamples;
  final int? medianMs;
  final double jitterMs;
  double get successRatio => totalSamples == 0 ? 0 : successfulSamples.length / totalSamples;
  static LatencyAggregate from(Iterable<int> values) {
    final all = values.toList(growable: false);
    final successful = all.where((value) => value > 0).toList()..sort();
    int? median;
    if (successful.isNotEmpty) {
      final middle = successful.length ~/ 2;
      median = successful.length.isOdd ? successful[middle] :
          ((successful[middle - 1] + successful[middle]) / 2).round();
    }
    var jitter = 0.0;
    if (successful.length > 1) {
      final mean = successful.reduce((a, b) => a + b) / successful.length;
      final variance = successful.map((value) => (value - mean) * (value - mean))
          .reduce((a, b) => a + b) / successful.length;
      jitter = math.sqrt(variance);
    }
    return LatencyAggregate(totalSamples: all.length,
      successfulSamples: List<int>.unmodifiable(successful),
      medianMs: median, jitterMs: jitter);
  }
}
