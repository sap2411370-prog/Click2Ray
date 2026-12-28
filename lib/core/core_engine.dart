import 'package:flutter_v2ray_client/flutter_v2ray.dart';

/// VPN core lifecycle boundary used by the app. Xray is the current VPN
/// backend; the optional Aether SOCKS transport is supervised separately and
/// does not replace Android's VpnService/TUN implementation.
abstract interface class Click2RayCoreEngine {
  String get id;
  String get displayName;
  bool get experimental;

  Future<void> initialize();
  Future<String> getVersion();
  Future<List<String>> getLogs();
  Future<void> clearLogs();
  Future<int> getServerDelay({required String config});
  Future<bool> requestPermission();
  Future<void> start({
    required String remark,
    required String config,
    required List<String> blockedApps,
  });
  Future<void> stop();
}

/// Production backend. Keeps the currently proven Flutter/Xray plugin path.
class XrayPluginEngine implements Click2RayCoreEngine {
  XrayPluginEngine(this._plugin);

  final V2ray _plugin;

  @override
  String get id => 'xray';

  @override
  String get displayName => 'Xray';

  @override
  bool get experimental => false;

  @override
  Future<void> initialize() => _plugin.initialize(
    notificationIconResourceType: 'drawable',
    notificationIconResourceName: 'click2ray_notification',
  );

  @override
  Future<String> getVersion() => _plugin.getCoreVersion();

  @override
  Future<List<String>> getLogs() => _plugin.getLogs();

  @override
  Future<void> clearLogs() async { await _plugin.clearLogs(); }

  @override
  Future<int> getServerDelay({required String config}) => _plugin.getServerDelay(config: config);

  @override
  Future<bool> requestPermission() => _plugin.requestPermission();

  @override
  Future<void> start({
    required String remark,
    required String config,
    required List<String> blockedApps,
  }) => _plugin.startV2Ray(
    remark: remark,
    config: config,
    blockedApps: blockedApps,
    // These are included routes in the plugin, not route exclusions.
    bypassSubnets: null,
    proxyOnly: false,
  );

  @override
  Future<void> stop() => _plugin.stopV2Ray();
}
