import 'dart:convert';

/// Composes profiles in user-visible order: first = entry, last = exit.
///
/// Xray 26.9.9 removed the legacy outbound proxySettings field. Chaining is
/// expressed with streamSettings.sockopt.dialerProxy. The exit profile is the
/// default outbound and is dialed through the previous hop, recursively.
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
      final streamRaw = outbound['streamSettings'];
      final stream = streamRaw is Map
          ? Map<String, dynamic>.from(streamRaw)
          : <String, dynamic>{};
      final sockoptRaw = stream['sockopt'];
      final sockopt = sockoptRaw is Map
          ? Map<String, dynamic>.from(sockoptRaw)
          : <String, dynamic>{};
      // Remove legacy field: Xray 26.9.9 rejects it at startup.
      outbound.remove('proxySettings');
      if (i == 0) {
        sockopt.remove('dialerProxy');
      } else {
        sockopt['dialerProxy'] = tags[i - 1];
      }
      if (sockopt.isNotEmpty) {
        stream['sockopt'] = sockopt;
      } else {
        stream.remove('sockopt');
      }
      if (stream.isNotEmpty) {
        outbound['streamSettings'] = stream;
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
