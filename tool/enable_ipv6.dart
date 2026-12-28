import 'dart:convert';
import 'dart:io';

String replaceOnceOrAlreadyPatched(
  String source,
  String original,
  String patched,
  String description,
) {
  final originalCount = original.allMatches(source).length;
  final patchedCount = patched.allMatches(source).length;
  if (originalCount == 1 && patchedCount == 0) {
    return source.replaceFirst(original, patched);
  }
  if (originalCount == 0 && patchedCount == 1) return source;
  throw StateError(
    'Cannot safely apply IPv6 patch (' + description + '): ' +
    'found original=' + originalCount.toString() +
    ', patched=' + patchedCount.toString() + '.',
  );
}

Future<void> main() async {
  final packageConfigFile = File('.dart_tool/package_config.json');
  if (!await packageConfigFile.exists()) {
    throw StateError('Run flutter pub get before applying the IPv6 patch.');
  }
  final packageConfig = jsonDecode(await packageConfigFile.readAsString());
  if (packageConfig is! Map || packageConfig['packages'] is! List) {
    throw StateError('Invalid Dart package configuration.');
  }
  final packages = packageConfig['packages'] as List;
  Map<String, dynamic>? entry;
  for (final item in packages) {
    if (item is Map && item['name'] == 'flutter_v2ray_client') {
      entry = Map<String, dynamic>.from(item);
      break;
    }
  }
  if (entry == null || entry['rootUri'] is! String) {
    throw StateError('flutter_v2ray_client package was not resolved.');
  }

  final configUri = packageConfigFile.absolute.uri;
  final packageUri = configUri.resolve(entry['rootUri'] as String);
  final packageRoot = Directory.fromUri(packageUri);
  final pubspec = File(packageRoot.path + '/pubspec.yaml');
  final packageVersion = await pubspec.readAsString();
  if (!packageVersion.contains(RegExp(r'^version:\s*3\.5\.0\s*$', multiLine: true))) {
    throw StateError(
      'The IPv6 patch is reviewed for flutter_v2ray_client 3.5.0; ' +
      'resolved package version differs.',
    );
  }

  final vpnFile = File(
    packageRoot.path +
    '/android/src/main/java/dev/amirzr/flutter_v2ray_client/' +
    'v2ray/services/V2rayVPNService.java',
  );
  final utilitiesFile = File(
    packageRoot.path +
    '/android/src/main/java/dev/amirzr/flutter_v2ray_client/' +
    'v2ray/utils/Utilities.java',
  );
  if (!await vpnFile.exists() || !await utilitiesFile.exists()) {
    throw StateError('Expected Android source files were not found in the plugin.');
  }

  var vpn = await vpnFile.readAsString();
  const oldIpv6Block = '''
        // Force IPv4 path: sinkhole IPv6 so apps don't bypass a broken dual-stack route.
        try {
            builder.addAddress("fd00:1:fd00:1:fd00:1:fd00:1", 126);
            builder.addRoute("::", 0);
        } catch (Exception e) {
            Log.w("V2rayVPNService", "IPv6 sinkhole not supported", e);
        }
''';
  const newIpv6Block = '''
        // Assign an IPv6 address to the TUN. IPv6 routes are added alongside
        // IPv4 below, allowing global IPv6 through Xray while preserving LAN bypass.
        try {
            builder.addAddress("fd00:1:fd00:1:fd00:1:fd00:1", 126);
        } catch (Exception e) {
            Log.w("V2rayVPNService", "IPv6 TUN address is not supported", e);
        }
''';
  vpn = replaceOnceOrAlreadyPatched(
    vpn, oldIpv6Block, newIpv6Block, 'IPv6 TUN address',
  );

  const oldDefaultRoutes = '''
        if (v2rayConfig.BYPASS_SUBNETS == null || v2rayConfig.BYPASS_SUBNETS.isEmpty()) {
            builder.addRoute("0.0.0.0", 0);
        } else {
''';
  const newDefaultRoutes = '''
        if (v2rayConfig.BYPASS_SUBNETS == null || v2rayConfig.BYPASS_SUBNETS.isEmpty()) {
            builder.addRoute("0.0.0.0", 0);
            builder.addRoute("::", 0);
        } else {
''';
  vpn = replaceOnceOrAlreadyPatched(
    vpn, oldDefaultRoutes, newDefaultRoutes, 'dual-stack default routes',
  );
  await vpnFile.writeAsString(vpn);

  var utilities = await utilitiesFile.readAsString();
  const oldExistingTunMtu = '                    settings.put("MTU", mtu);';
  const newExistingTunMtu = '''                    settings.put("MTU", mtu);
                    settings.put("gateway", new JSONArray()
                            .put("26.26.26.1/30")
                            .put("fd00:1:fd00:1:fd00:1:fd00:1/126"));''';
  utilities = replaceOnceOrAlreadyPatched(
    utilities, oldExistingTunMtu, newExistingTunMtu, 'dual-stack TUN gateway addresses',
  );
  const oldNewTunSettings = '''                        .put("MTU", mtu)
                        .put("userLevel", 8));''';
  const newNewTunSettings = '''                        .put("MTU", mtu)
                        .put("gateway", new JSONArray()
                                .put("26.26.26.1/30")
                                .put("fd00:1:fd00:1:fd00:1:fd00:1/126"))
                        .put("userLevel", 8));''';
  utilities = replaceOnceOrAlreadyPatched(
    utilities, oldNewTunSettings, newNewTunSettings, 'new dual-stack TUN gateway addresses',
  );

  utilities = replaceOnceOrAlreadyPatched(
    utilities,
    'dns.put("queryStrategy", "UseIPv4");',
    'dns.put("queryStrategy", "UseIP");',
    'dual-stack DNS query strategy',
  );
  const oldFallbackDns = '''
                dns.put("servers", new JSONArray()
                        .put("1.1.1.1")
                        .put("8.8.8.8"));
''';
  const newFallbackDns = '''
                dns.put("servers", new JSONArray()
                        .put("1.1.1.1")
                        .put("8.8.8.8")
                        .put("2606:4700:4700::1111")
                        .put("2001:4860:4860::8888"));
''';
  utilities = replaceOnceOrAlreadyPatched(
    utilities, oldFallbackDns, newFallbackDns, 'fallback IPv4/IPv6 DNS',
  );
  const oldDnsRouting = '''
                                .put("8.8.8.8")
                                .put("8.8.4.4"))
''';
  const newDnsRouting = '''
                                .put("8.8.8.8")
                                .put("8.8.4.4")
                                .put("2606:4700:4700::1111")
                                .put("2001:4860:4860::8888"))
''';
  utilities = replaceOnceOrAlreadyPatched(
    utilities, oldDnsRouting, newDnsRouting, 'direct DNS resolver routes',
  );
  await utilitiesFile.writeAsString(utilities);

  stdout.writeln(
    'Dual-stack IPv4/IPv6 patch applied to flutter_v2ray_client 3.5.0.',
  );
}
