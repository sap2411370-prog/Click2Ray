import 'package:flutter_test/flutter_test.dart';
import 'package:click2ray/core/app_exclusion_policy.dart';

void main() {
  test('keeps Click2Ray inside the VPN while preserving other exclusions', () {
    expect(
      safeVpnExcludedApps(
        ['com.example.chat', 'com.click2ray', 'com.example.video'],
        'com.click2ray',
      ),
      {'com.example.chat', 'com.example.video'},
    );
  });

  test('trims entries, removes empty values and deduplicates package names', () {
    expect(
      safeVpnExcludedApps(
        [' com.example.chat ', '', 'com.example.chat', 'com.click2ray'],
        'com.click2ray',
      ),
      {'com.example.chat'},
    );
  });
}
