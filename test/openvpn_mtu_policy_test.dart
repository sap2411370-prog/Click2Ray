import 'package:flutter_test/flutter_test.dart';
import 'package:click2ray/core/openvpn_mtu_policy.dart';

void main() {
  group('OpenVpnMtuPolicy', () {
    test('adds conservative MTU and MSS fix for UDP profiles', () {
      final result = OpenVpnMtuPolicy.apply(
        'client\\ndev tun\\nproto udp\\nremote 8.8.8.8 1194\\n',
      );
      expect(result, contains('tun-mtu 1280'));
      expect(result, contains('mssfix 1240'));
    });

    test('does not add MSS fix to TCP profiles', () {
      final result = OpenVpnMtuPolicy.apply(
        'client\\ndev tun\\nproto tcp-client\\nremote 8.8.8.8 443\\n',
      );
      expect(result, contains('tun-mtu 1280'));
      expect(result, isNot(contains('mssfix')));
    });

    test('replaces existing MTU directives instead of duplicating them', () {
      final result = OpenVpnMtuPolicy.apply(
        'client\\nproto udp4\\ntun-mtu 1500\\nmssfix 1450\\n',
      );
      expect(RegExp(r'^tun-mtu ', multiLine: true).allMatches(result), hasLength(1));
      expect(RegExp(r'^mssfix ', multiLine: true).allMatches(result), hasLength(1));
      expect(result, contains('tun-mtu 1280'));
      expect(result, contains('mssfix 1240'));
    });
  });
}
