import 'dart:convert';

/// Adds Aether's loopback SOCKS5 listener as an outer transport relay for the
/// first selected Xray hop. Existing Xray proxy chains remain intact; the last
/// selected Xray profile remains the actual destination/exit proxy.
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
    final existingProxySettings = finalProxy['proxySettings'];
    if (existingProxySettings is Map && existingProxySettings.isNotEmpty) {
      throw const FormatException('این کانفیگ از قبل زنجیره داخلی دارد و با مسیر آزمایشی Aether قابل ترکیب نیست');
    }
    final streamRaw = finalProxy['streamSettings'];
    if (streamRaw is Map) {
      final sockoptRaw = streamRaw['sockopt'];
      if (sockoptRaw is Map && (sockoptRaw['dialerProxy']?.toString().isNotEmpty ?? false)) {
        throw const FormatException('این کانفیگ از dialerProxy استفاده می‌کند و با مسیر آزمایشی Aether تداخل دارد');
      }
    }
    finalProxy['proxySettings'] = <String, dynamic>{'tag': 'click2ray-aether'};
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
    return jsonEncode(config);
  }
}
