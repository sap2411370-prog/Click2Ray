import 'dart:convert';

/// Builds an Xray outbound chain in traffic order (first = entry, last = exit).
class XrayProxyChainBuilder {
  const XrayProxyChainBuilder._();

  static String compose(List<String> configs) {
    if (configs.isEmpty) throw const FormatException('زنجیره پروکسی خالی است');
    if (configs.length == 1) return configs.single;

    final decoded = <Map<String, dynamic>>[];
    for (final raw in configs) {
      final value = jsonDecode(raw);
      if (value is! Map) throw const FormatException('ساختار کانفیگ زنجیره معتبر نیست');
      final config = Map<String, dynamic>.from(value);
      final outbounds = config['outbounds'];
      if (outbounds is! List || outbounds.isEmpty) {
        throw const FormatException('کانفیگ فاقد outbound است');
      }
      decoded.add(config);
    }

    final primaryOutbounds = <Map<String, dynamic>>[];
    for (var i = 0; i < decoded.length; i++) {
      final outbounds = decoded[i]['outbounds'] as List;
      Map<String, dynamic>? primary;
      for (final item in outbounds) {
        if (item is! Map) continue;
        final candidate = Map<String, dynamic>.from(item);
        final protocol = (candidate['protocol'] ?? '').toString().toLowerCase();
        if (!{'freedom', 'blackhole', 'dns', 'loopback'}.contains(protocol)) {
          primary = candidate;
          break;
        }
      }
      if (primary == null) {
        throw FormatException('کانفیگ شماره ' + (i + 1).toString() + ' پروکسی قابل استفاده ندارد');
      }
      primaryOutbounds.add(primary);
    }

    final firstTag = (primaryOutbounds.first['tag'] ?? '').toString().trim();
    final tags = List<String>.generate(
      primaryOutbounds.length,
      (i) => i == 0 && firstTag.isNotEmpty ? firstTag : 'click2ray-chain-$i',
    );
    for (var i = 0; i < primaryOutbounds.length; i++) {
      final outbound = primaryOutbounds[i];
      outbound['tag'] = tags[i];
      if (i + 1 < primaryOutbounds.length) {
        outbound['proxySettings'] = <String, dynamic>{'tag': tags[i + 1]};
      } else {
        outbound.remove('proxySettings');
      }
    }

    final first = decoded.first;
    final original = first['outbounds'] as List;
    final auxiliary = <Map<String, dynamic>>[];
    for (final item in original) {
      if (item is! Map) continue;
      final candidate = Map<String, dynamic>.from(item);
      final protocol = (candidate['protocol'] ?? '').toString().toLowerCase();
      if ({'freedom', 'blackhole', 'dns', 'loopback'}.contains(protocol)) {
        auxiliary.add(candidate);
      }
    }
    first['outbounds'] = <Map<String, dynamic>>[
      ...primaryOutbounds,
      ...auxiliary.where((item) => !tags.contains(item['tag'])),
    ];
    return jsonEncode(first);
  }
}
