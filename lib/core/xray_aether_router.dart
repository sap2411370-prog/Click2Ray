import 'dart:convert';

/// Adds Aether's loopback SOCKS5 listener as an outer transport relay using
/// Xray 26.9.9's supported streamSettings.sockopt.dialerProxy field. Existing
/// Xray proxy chains remain intact; the last selected profile remains the exit.
class XrayAetherRouter {
  const XrayAetherRouter._();

  static String attach(String source, {int socksPort = 1819}) {
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('ساختار تنظیمات Xray برای Aether معتبر نیست');
    }
    final config = Map<String, dynamic>.from(decoded);
    final rawOutbounds = config['outbounds'];
    if (rawOutbounds is! List) {
      throw const FormatException('فهرست outbound در تنظیمات Xray پیدا نشد');
    }
    final outbounds = rawOutbounds
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    const directProtocols = {'freedom', 'blackhole', 'dns', 'loopback'};
    Map<String, dynamic>? finalProxy;
    for (final outbound in outbounds) {
      final protocol = (outbound['protocol'] ?? '').toString().toLowerCase();
      if (!directProtocols.contains(protocol) && outbound['tag'] != 'click2ray-aether') {
        finalProxy = outbound;
      }
    }
    if (finalProxy == null) {
      throw const FormatException('هیچ outbound پروکسی برای اتصال به Aether وجود ندارد');
    }
    if (finalProxy.containsKey('proxySettings')) {
      throw const FormatException('این کانفیگ از proxySettings قدیمی استفاده می‌کند و با Xray 26.9.9 سازگار نیست');
    }
    final streamRaw = finalProxy['streamSettings'];
    final stream = streamRaw is Map
        ? Map<String, dynamic>.from(streamRaw)
        : <String, dynamic>{};
    final sockoptRaw = stream['sockopt'];
    final sockopt = sockoptRaw is Map
        ? Map<String, dynamic>.from(sockoptRaw)
        : <String, dynamic>{};
    if ((sockopt['dialerProxy']?.toString().isNotEmpty ?? false)) {
      throw const FormatException('این کانفیگ از قبل dialerProxy دارد و با مسیر آزمایشی Aether قابل ترکیب نیست');
    }
    sockopt['dialerProxy'] = 'click2ray-aether';
    stream['sockopt'] = sockopt;
    finalProxy['streamSettings'] = stream;
    outbounds.removeWhere((item) => item['tag'] == 'click2ray-aether');
    outbounds.add(<String, dynamic>{
      'tag': 'click2ray-aether',
      'protocol': 'socks',
      'settings': <String, dynamic>{
        'servers': <Map<String, dynamic>>[
          <String, dynamic>{'address': '127.0.0.1', 'port': socksPort}
        ]
      }
    });
    config['outbounds'] = outbounds;
    config['_click2ray_aether'] = true;
    return jsonEncode(config);
  }
}
