import 'package:flutter_test/flutter_test.dart';
import 'package:click2ray/core/internet_reachability_monitor.dart';

void main() {
  group('ReachabilityRecoveryPolicy', () {
    test('does not recover after one failed probe cycle', () {
      expect(
        ReachabilityRecoveryPolicy.shouldRecoverAfterFailures(1),
        isFalse,
      );
    });

    test('recovers only after two consecutive failed probe cycles', () {
      expect(
        ReachabilityRecoveryPolicy.shouldRecoverAfterFailures(2),
        isTrue,
      );
    });

    test('continues to require the threshold for later failures', () {
      expect(
        ReachabilityRecoveryPolicy.shouldRecoverAfterFailures(3),
        isTrue,
      );
    });
  });
}
