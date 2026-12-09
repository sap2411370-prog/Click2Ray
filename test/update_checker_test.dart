import 'package:flutter_test/flutter_test.dart';
import 'package:click2ray/core/update_checker.dart';

void main() {
  test('compares numeric version components', () {
    expect(Click2RayUpdateChecker.compareVersions('1.2.0', '1.1.9'), 1);
    expect(Click2RayUpdateChecker.compareVersions('1.2.0', '1.2.0'), 0);
    expect(Click2RayUpdateChecker.compareVersions('1.2.0', '1.2.1'), -1);
    expect(Click2RayUpdateChecker.compareVersions('v2.10.0', '2.9.9'), 1);
    expect(Click2RayUpdateChecker.compareVersions('Click2Ray-v2.10.0', '2.9.9'), 1);
    expect(Click2RayUpdateChecker.compareVersions('3.0', '3.0.0'), 0);
  });
}
