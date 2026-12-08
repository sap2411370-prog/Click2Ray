import 'dart:convert';

/// Composes profiles in user-visible order: first = entry, last = exit.
///
/// Xray's proxySettings is a transport dialer: the outbound whose
/// proxySettings names another outbound establishes its server connection
/// through that other outbound. Therefore the final/exit profile is the
/// default outbound, and each later hop is dialed through the previous hop.
class XrayProxyChainBuilder {
  const XrayProxyChainBuilder._();

  static String compose(List<String> configs) {
    if (configs.isEmpty) throw const FormatException('زنجیره پروکسی خالی است');
    if (configs.length == 1) return configs.single;

    final decoded = <Map<String, dynamic>>[];
    final primaryOutbounds = <Map<String, dynamic>>[];
    for (var i = 0; i < configs.length; i++) {
      final value = jsonDecode(configs[i]);
      if (value is! Map) throw const FormatException('ساختار کانفیگ زنجیره معتبر نیست');
      final config = Map<String, dynamic>.from(value);
      final raw = config['outbounds'];
      if (raw is! List || raw.isEmpty) {
        throw const FormatException('کانفیگ فاقد outbound است');
      }
      Map<String, dynamic>? primary;
      for (final item in raw) {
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
      decoded.add(config);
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
      if (i == 0) {
        outbound.remove('proxySettings');
      } else {
        outbound['proxySettings'] = <String, dynamic>{'tag': tags[i - 1]};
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

    // Xray's first outbound is the default route, so put the selected exit
    // profile first while preserving entry -> exit in the proxySettings links.
    final exitTag = tags.last;
    final routingRaw = first['routing'];
    if (routingRaw is Map) {
      final routing = Map<String, dynamic>.from(routingRaw);
      final rulesRaw = routing['rules'];
      if (rulesRaw is List) {
        routing['rules'] = rulesRaw.map((rawRule) {
          if (rawRule is! Map) return rawRule;
          final rule = Map<String, dynamic>.from(rawRule);
          final target = rule['outboundTag'];
          if (target is String && tags.contains(target)) {
            rule['outboundTag'] = exitTag;
          }
          return rule;
        }).toList();
      }
      first['routing'] = routing;
    }

    first['outbounds'] = <Map<String, dynamic>>[
      ...primaryOutbounds.reversed,
      ...auxiliary.where((item) => !tags.contains(item['tag'])),
    ];
    return jsonEncode(first);
  }
}
