import 'package:flutter_test/flutter_test.dart';
import 'package:click2ray/core/network_profiles.dart';
import 'package:click2ray/core/media_asset_diagnostics.dart';

void main() {
  group('NetworkProfile', () {
    test('keeps carrier and access type in a stable independent key', () {
      const mobile = NetworkProfile(carrier: CarrierProfile.irancell, accessType: 1);
      const wifi = NetworkProfile(carrier: CarrierProfile.irancell, accessType: 2);
      expect(mobile.storageKey, '2:1'); expect(wifi.storageKey, '2:2');
      expect(mobile.storageKey, isNot(wifi.storageKey));
    });
    test('round trips and safely handles unknown codes', () {
      final restored = NetworkProfile.fromStorageKey('1:2');
      expect(restored.carrier, CarrierProfile.hamrahAval);
      expect(restored.accessType, 2);
      expect(NetworkProfile.fromStorageKey('99:8').carrier, CarrierProfile.unknown);
      expect(NetworkProfile.fromStorageKey('99:8').accessType, 3);
    });
  });
  group('MediaAssetProbeResult', () {
    test('requires successful HTTP, image content type and non-empty body', () {
      expect(MediaAssetProbeResult.validatesResponse(statusCode: 200, contentType: 'image/webp', bytesReceived: 900), isTrue);
      expect(MediaAssetProbeResult.validatesResponse(statusCode: 403, contentType: 'image/png', bytesReceived: 900), isFalse);
      expect(MediaAssetProbeResult.validatesResponse(statusCode: 200, contentType: 'text/html', bytesReceived: 900), isFalse);
      expect(MediaAssetProbeResult.validatesResponse(statusCode: 200, contentType: 'image/png', bytesReceived: 0), isFalse);
    });
  });
}
