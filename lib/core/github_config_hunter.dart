import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

class InternetHunterReport {
  const InternetHunterReport({
    required this.configs,
    required this.configSources,
    required this.repositoriesFound,
    required this.repositoriesScanned,
    required this.filesScanned,
    required this.sourcesFound,
    required this.sourcesSucceeded,
    required this.errors,
  });

  final List<String> configs;
  final Map<String, String> configSources;
  final int repositoriesFound;
  final int repositoriesScanned;
  final int filesScanned;
  final int sourcesFound;
  final int sourcesSucceeded;
  final List<String> errors;

  bool get hadNetworkErrors => errors.isNotEmpty;
  String get summary =>
      'منابع اینترنتی: $sourcesSucceeded/$sourcesFound موفق، مخزن GitHub: $repositoriesScanned/$repositoriesFound، فایل: $filesScanned، کانفیگ یکتا: ${configs.length}، خطا: ${errors.length}';
}

// Kept as aliases so existing callers remain source-compatible.
typedef GithubHunterReport = InternetHunterReport;

class InternetConfigHunter {
  InternetConfigHunter({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _headers = {
    'User-Agent': 'Click2Ray-InternetHunter/2.0',
    'Accept': 'text/plain, application/json, */*',
  };
  static final _supported = RegExp(
    r'^(vless|vmess|trojan|ss|hy2|hysteria2|tuic)://',
    caseSensitive: false,
  );

  // Independent public aggregators and ready-made subscriptions. These are
  // fetched directly; they are not discovered by searching GitHub repositories.
  static const _publicFeeds = <({String name, String url})>[
    (name: 'HiddenIO · VLESS', url: 'https://hiddenio.com/sub/vless?format=raw&limit=100'),
    (name: 'HiddenIO · VMess', url: 'https://hiddenio.com/sub/vmess?format=raw&limit=100'),
    (name: 'HiddenIO · Trojan', url: 'https://hiddenio.com/sub/trojan?format=raw&limit=100'),
    (name: 'HiddenIO · Hysteria2', url: 'https://hiddenio.com/sub/hysteria2?format=raw&limit=100'),
    (name: 'HiddenIO · TUIC', url: 'https://hiddenio.com/sub/tuic?format=raw&limit=100'),
    (name: 'HiddenIO · Shadowsocks', url: 'https://hiddenio.com/sub/shadowsocks?format=raw&limit=100'),
    (name: 'Free Nodes Radar · Recommended V2Ray', url: 'https://radarhub.top/v2ray.txt'),
    (name: 'Free Nodes Radar · All nodes (Base64)', url: 'https://radarhub.top/all_base64.txt'),
    (name: 'Free Sub · Public list', url: 'https://parsabrg.github.io/free_sub/sub.txt'),
    (name: 'Morpheus · Best bundle', url: 'https://raw.githubusercontent.com/morpheusadam/v2ray-config/main/subs/bundles/best.txt'),
    (name: 'Morpheus · Iran bundle', url: 'https://raw.githubusercontent.com/morpheusadam/v2ray-config/main/subs/bundles/iran.txt'),
    (name: 'V2ray Tester · Secure list', url: 'https://raw.githubusercontent.com/funykaly/V2ray-Tester/refs/heads/main/configs/all_secure.txt'),
    (name: 'sNSub · Best 59', url: 'https://cdn.jsdelivr.net/gh/3000S-HTTP/sNSub@main/output/best59_base64.txt'),
  ];

  String _failure(String stage, Object error) {
    if (error is TimeoutException) return '$stage: زمان اتصال تمام شد';
    if (error is http.ClientException) return '$stage: خطای ارتباط HTTP';
    return '$stage: ${error.runtimeType}';
  }

  String _decodeBody(String body) {
    final trimmed = body.trim();
    if (_supported.hasMatch(trimmed)) return trimmed;
    final compact = trimmed.replaceAll(RegExp(r'\s+'), '');
    if (compact.isEmpty) return trimmed;
    try {
      final decoded = utf8.decode(
        base64.decode(base64.normalize(compact)),
        allowMalformed: true,
      );
      if (_supported.hasMatch(decoded.trim())) return decoded;
    } catch (_) {}
    return trimmed;
  }

  Future<({List<String> configs, bool success, String? error})> _fetchFeed(
    ({String name, String url}) feed,
  ) async {
    try {
      final response = await _client.get(Uri.parse(feed.url), headers: _headers)
          .timeout(const Duration(seconds: 14));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return (configs: <String>[], success: false, error: '${feed.name}: HTTP ${response.statusCode}');
      }
      final decoded = _decodeBody(response.body);
      final found = <String>{};
      for (final line in decoded.split(RegExp(r'\r?\n'))) {
        final value = line.trim();
        if (_supported.hasMatch(value)) found.add(value);
        if (found.length >= 2500) break;
      }
      if (found.isEmpty) {
        return (configs: <String>[], success: true, error: '${feed.name}: پاسخ دریافت شد اما کانفیگ قابل‌شناسایی نداشت');
      }
      return (configs: found.toList(), success: true, error: null);
    } catch (error) {
      return (configs: <String>[], success: false, error: _failure(feed.name, error));
    }
  }

  String _htmlDecode(String value) => value
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&nbsp;', ' ');

  bool _isPublicWebUri(Uri uri) {
    if ((uri.scheme != 'https' && uri.scheme != 'http') || uri.host.isEmpty) return false;
    final host = uri.host.toLowerCase();
    if (host == 'localhost' || host.endsWith('.local') ||
        host == '127.0.0.1' || host == '::1' ||
        host.startsWith('10.') || host.startsWith('192.168.') ||
        host.startsWith('172.16.') || host.startsWith('172.17.') ||
        host.startsWith('172.18.') || host.startsWith('172.19.') ||
        host.startsWith('172.2') || host.startsWith('172.30.') ||
        host.startsWith('172.31.')) return false;
    return true;
  }

  Future<({int pages, int configs, int searches, List<String> errors})> _discoverPublicWebPages(
    Set<String> found, Map<String, String> configSources, {
    void Function(String)? onProgress,
  }) async {
    const queries = [
      'site:t.me/s vless OR vmess OR trojan OR hysteria2',
      '"vless://" OR "vmess://" OR "trojan://" public subscription',
      '"vless://" OR "vmess://" free proxy nodes',
    ];
    final pageUris = <Uri>{};
    final errors = <String>[];
    var searchesSucceeded = 0;
    for (final query in queries) {
      onProgress?.call('جست‌وجوی وب و صفحات عمومی تلگرام…');
      try {
        final searchUri = Uri.https('www.bing.com', '/search', {
          'format': 'rss',
          'q': query,
        });
        final response = await _client.get(searchUri, headers: _headers)
            .timeout(const Duration(seconds: 12));
        if (response.statusCode < 200 || response.statusCode >= 300) {
          errors.add('جست‌وجوی وب: HTTP \${response.statusCode}');
          continue;
        }
        searchesSucceeded++;
        final body = _htmlDecode(response.body);
        for (final match in RegExp(
          r'(?:vless|vmess|trojan|ss|hy2|hysteria2|tuic)://[^\s<>"\x27]+',
          caseSensitive: false,
        ).allMatches(body)) {
          final config = match.group(0)!.replaceAll(RegExp(r'[),.;]+$'), '');
          found.add(config);
          configSources.putIfAbsent(config, () => 'جست‌وجوی وب');
        }
        for (final match in RegExp(r'<link>([\s\S]*?)</link>', caseSensitive: false).allMatches(body)) {
          final raw = _htmlDecode(match.group(1) ?? '').trim();
          final uri = Uri.tryParse(raw);
          if (uri != null && _isPublicWebUri(uri) &&
              !uri.host.contains('bing.com') && !uri.host.contains('microsoft.com')) {
            pageUris.add(uri);
          }
        }
      } catch (error) {
        errors.add(_failure('جست‌وجوی وب', error));
      }
    }

    var pagesScanned = 0;
    for (final uri in pageUris.take(8)) {
      pagesScanned++;
      onProgress?.call('بررسی صفحه عمومی $pagesScanned از \${pageUris.length}…');
      try {
        final response = await _client.get(uri, headers: _headers)
            .timeout(const Duration(seconds: 10));
        if (response.statusCode < 200 || response.statusCode >= 300) {
          errors.add('صفحه \${uri.host}: HTTP \${response.statusCode}');
          continue;
        }
        final body = _htmlDecode(response.body);
        for (final match in RegExp(
          r'(?:vless|vmess|trojan|ss|hy2|hysteria2|tuic)://[^\s<>"\x27]+',
          caseSensitive: false,
        ).allMatches(body)) {
          final config = match.group(0)!.replaceAll(RegExp(r'[),.;]+$'), '');
          found.add(config);
          configSources.putIfAbsent(config, () => uri.host);
          if (found.length >= 5000) break;
        }
      } catch (error) {
        errors.add(_failure('صفحه \${uri.host}', error));
      }
      if (found.length >= 5000) break;
    }
    return (pages: pagesScanned, configs: found.length, searches: searchesSucceeded, errors: errors);
  }

  Future<InternetHunterReport> discoverDetailed({
    void Function(String)? onProgress,
  }) async {
    final found = <String>{};
    final configSources = <String, String>{};
    final errors = <String>[];
    var sourceSuccess = 0;
    onProgress?.call('شکار در تجمیع‌کننده‌ها و فهرست‌های عمومی اینترنت…');

    // Fetch independent public feeds concurrently, with a bounded timeout per feed.
    final feedResults = await Future.wait(_publicFeeds.map(_fetchFeed));
    for (var i = 0; i < feedResults.length; i++) {
      final result = feedResults[i];
      if (result.success) sourceSuccess++;
      if (result.error != null) errors.add(result.error!);
      found.addAll(result.configs);
      for (final config in result.configs) {
        configSources.putIfAbsent(config, () => _publicFeeds[i].name);
      }
      onProgress?.call('منابع عمومی: ${i + 1} از ${_publicFeeds.length} · ${found.length} کانفیگ');
    }

    // Search public web pages and Telegram previews dynamically, in addition to fixed feeds.
    final webDiscovery = await _discoverPublicWebPages(found, configSources, onProgress: onProgress);
    errors.addAll(webDiscovery.errors);
    if (webDiscovery.searches > 0) sourceSuccess++;

    // Keep GitHub repository discovery as one additional source, not the only source.
    final repositories = <String, String>{};
    const queries = [
      'v2ray subscription in:name,description',
      'vless config in:name,description',
    ];
    for (final query in queries) {
      onProgress?.call('جست‌وجوی تکمیلی مخازن GitHub…');
      final uri = Uri.https('api.github.com', '/search/repositories', {
        'q': query, 'sort': 'updated', 'order': 'desc', 'per_page': '5',
      });
      try {
        final response = await _client.get(uri, headers: {
          ..._headers,
          'Accept': 'application/vnd.github+json',
          'X-GitHub-Api-Version': '2022-11-28',
        }).timeout(const Duration(seconds: 12));
        if (response.statusCode != 200) {
          errors.add('جست‌وجوی مخزن GitHub: HTTP ${response.statusCode}');
          continue;
        }
        final data = jsonDecode(response.body);
        if (data is! Map || data['items'] is! List) {
          errors.add('جست‌وجوی مخزن GitHub: پاسخ نامعتبر');
          continue;
        }
        for (final item in data['items'] as List) {
          if (item is! Map) continue;
          final fullName = item['full_name']?.toString();
          final branch = item['default_branch']?.toString();
          if (fullName != null && branch != null && fullName.contains('/')) {
            repositories[fullName] = branch;
          }
        }
      } catch (error) {
        errors.add(_failure('جست‌وجوی مخزن GitHub', error));
      }
    }

    var scanned = 0;
    var filesScanned = 0;
    for (final entry in repositories.entries.take(8)) {
      scanned++;
      onProgress?.call('بررسی تکمیلی GitHub: $scanned از ${repositories.length}');
      try {
        final treeUri = Uri.https(
          'api.github.com',
          '/repos/${entry.key}/git/trees/${Uri.encodeComponent(entry.value)}',
          {'recursive': '1'},
        );
        final treeResponse = await _client.get(treeUri, headers: {
          ..._headers,
          'Accept': 'application/vnd.github+json',
          'X-GitHub-Api-Version': '2022-11-28',
        }).timeout(const Duration(seconds: 12));
        if (treeResponse.statusCode != 200) {
          errors.add('${entry.key}: فهرست فایل‌ها HTTP ${treeResponse.statusCode}');
          continue;
        }
        final treeData = jsonDecode(treeResponse.body);
        if (treeData is! Map || treeData['tree'] is! List) {
          errors.add('${entry.key}: فهرست فایل‌ها نامعتبر است');
          continue;
        }
        final paths = <String>[];
        for (final node in treeData['tree'] as List) {
          if (node is! Map || node['type'] != 'blob') continue;
          final path = node['path']?.toString() ?? '';
          final size = node['size'] is num ? (node['size'] as num).toInt() : 0;
          final lower = path.toLowerCase();
          final likelyText = lower.endsWith('.txt') ||
              lower.endsWith('.yaml') || lower.endsWith('.yml') ||
              lower.endsWith('.json') || lower.endsWith('.sub') ||
              lower.contains('subscription') || lower.contains('config');
          if (likelyText && size > 0 && size <= 1500000) paths.add(path);
        }
        paths.sort((a, b) {
          final ar = a.toLowerCase().contains('sub') ? 0 : 1;
          final br = b.toLowerCase().contains('sub') ? 0 : 1;
          return ar.compareTo(br);
        });
        for (final path in paths.take(3)) {
          filesScanned++;
          final rawUri = Uri.https('raw.githubusercontent.com', '/${entry.key}/${entry.value}/$path');
          try {
            final response = await _client.get(rawUri, headers: _headers)
                .timeout(const Duration(seconds: 12));
            if (response.statusCode < 200 || response.statusCode >= 300) {
              errors.add('${entry.key}/$path: HTTP ${response.statusCode}');
              continue;
            }
            final decoded = _decodeBody(response.body);
            for (final line in decoded.split(RegExp(r'\r?\n'))) {
              final value = line.trim();
              if (_supported.hasMatch(value)) {
                found.add(value);
                configSources.putIfAbsent(value, () => entry.key);
              }
              if (found.length >= 5000) break;
            }
          } catch (error) {
            errors.add(_failure('${entry.key}/$path', error));
          }
          if (found.length >= 5000) break;
        }
      } catch (error) {
        errors.add(_failure(entry.key, error));
      }
      if (found.length >= 5000) break;
    }

    return InternetHunterReport(
      configs: found.toList(),
      configSources: configSources,
      repositoriesFound: repositories.length,
      repositoriesScanned: scanned,
      filesScanned: filesScanned,
      sourcesFound: _publicFeeds.length + 2,
      sourcesSucceeded: sourceSuccess + (repositories.isNotEmpty ? 1 : 0),
      errors: errors.take(30).toList(),
    );
  }

  Future<List<String>> discover({void Function(String)? onProgress}) async =>
      (await discoverDetailed(onProgress: onProgress)).configs;

  void close() => _client.close();
}

typedef GithubConfigHunter = InternetConfigHunter;
), '');
          found.add(config);
          configSources?.putIfAbsent(config, () => 'جست‌وجوی وب');
        }
        for (final match in RegExp(r'<link>([\s\S]*?)</link>', caseSensitive: false).allMatches(body)) {
          final raw = _htmlDecode(match.group(1) ?? '').trim();
          final uri = Uri.tryParse(raw);
          if (uri != null && _isPublicWebUri(uri) &&
              !uri.host.contains('bing.com') && !uri.host.contains('microsoft.com')) {
            pageUris.add(uri);
          }
        }
      } catch (error) {
        errors.add(_failure('جست‌وجوی وب', error));
      }
    }

    var pagesScanned = 0;
    for (final uri in pageUris.take(8)) {
      pagesScanned++;
      onProgress?.call('بررسی صفحه عمومی $pagesScanned از ${pageUris.length}…');
      try {
        final response = await _client.get(uri, headers: _headers)
            .timeout(const Duration(seconds: 10));
        if (response.statusCode < 200 || response.statusCode >= 300) {
          errors.add('صفحه ${uri.host}: HTTP ${response.statusCode}');
          continue;
        }
        final body = _htmlDecode(response.body);
        for (final match in RegExp(
          r'(?:vless|vmess|trojan|ss|hy2|hysteria2|tuic)://[^\s<>"\x27]+',
          caseSensitive: false,
        ).allMatches(body)) {
          found.add(match.group(0)!.replaceAll(RegExp(r'[),.;]+$'), ''));
          if (found.length >= 5000) break;
        }
      } catch (error) {
        errors.add(_failure('صفحه ${uri.host}', error));
      }
      if (found.length >= 5000) break;
    }
    return (pages: pagesScanned, configs: found.length, searches: searchesSucceeded, errors: errors);
  }

  Future<InternetHunterReport> discoverDetailed({
    void Function(String)? onProgress,
  }) async {
    final found = <String>{};
    final errors = <String>[];
    var sourceSuccess = 0;
    onProgress?.call('شکار در تجمیع‌کننده‌ها و فهرست‌های عمومی اینترنت…');

    // Fetch independent public feeds concurrently, with a bounded timeout per feed.
    final feedResults = await Future.wait(_publicFeeds.map(_fetchFeed));
    for (var i = 0; i < feedResults.length; i++) {
      final result = feedResults[i];
      if (result.success) sourceSuccess++;
      if (result.error != null) errors.add(result.error!);
      found.addAll(result.configs);
      onProgress?.call('منابع عمومی: ${i + 1} از ${_publicFeeds.length} · ${found.length} کانفیگ');
    }

    // Search public web pages and Telegram previews dynamically, in addition to fixed feeds.
    final webDiscovery = await _discoverPublicWebPages(found, onProgress: onProgress);
    errors.addAll(webDiscovery.errors);
    if (webDiscovery.searches > 0) sourceSuccess++;

    // Keep GitHub repository discovery as one additional source, not the only source.
    final repositories = <String, String>{};
    const queries = [
      'v2ray subscription in:name,description',
      'vless config in:name,description',
    ];
    for (final query in queries) {
      onProgress?.call('جست‌وجوی تکمیلی مخازن GitHub…');
      final uri = Uri.https('api.github.com', '/search/repositories', {
        'q': query, 'sort': 'updated', 'order': 'desc', 'per_page': '5',
      });
      try {
        final response = await _client.get(uri, headers: {
          ..._headers,
          'Accept': 'application/vnd.github+json',
          'X-GitHub-Api-Version': '2022-11-28',
        }).timeout(const Duration(seconds: 12));
        if (response.statusCode != 200) {
          errors.add('جست‌وجوی مخزن GitHub: HTTP ${response.statusCode}');
          continue;
        }
        final data = jsonDecode(response.body);
        if (data is! Map || data['items'] is! List) {
          errors.add('جست‌وجوی مخزن GitHub: پاسخ نامعتبر');
          continue;
        }
        for (final item in data['items'] as List) {
          if (item is! Map) continue;
          final fullName = item['full_name']?.toString();
          final branch = item['default_branch']?.toString();
          if (fullName != null && branch != null && fullName.contains('/')) {
            repositories[fullName] = branch;
          }
        }
      } catch (error) {
        errors.add(_failure('جست‌وجوی مخزن GitHub', error));
      }
    }

    var scanned = 0;
    var filesScanned = 0;
    for (final entry in repositories.entries.take(8)) {
      scanned++;
      onProgress?.call('بررسی تکمیلی GitHub: $scanned از ${repositories.length}');
      try {
        final treeUri = Uri.https(
          'api.github.com',
          '/repos/${entry.key}/git/trees/${Uri.encodeComponent(entry.value)}',
          {'recursive': '1'},
        );
        final treeResponse = await _client.get(treeUri, headers: {
          ..._headers,
          'Accept': 'application/vnd.github+json',
          'X-GitHub-Api-Version': '2022-11-28',
        }).timeout(const Duration(seconds: 12));
        if (treeResponse.statusCode != 200) {
          errors.add('${entry.key}: فهرست فایل‌ها HTTP ${treeResponse.statusCode}');
          continue;
        }
        final treeData = jsonDecode(treeResponse.body);
        if (treeData is! Map || treeData['tree'] is! List) {
          errors.add('${entry.key}: فهرست فایل‌ها نامعتبر است');
          continue;
        }
        final paths = <String>[];
        for (final node in treeData['tree'] as List) {
          if (node is! Map || node['type'] != 'blob') continue;
          final path = node['path']?.toString() ?? '';
          final size = node['size'] is num ? (node['size'] as num).toInt() : 0;
          final lower = path.toLowerCase();
          final likelyText = lower.endsWith('.txt') ||
              lower.endsWith('.yaml') || lower.endsWith('.yml') ||
              lower.endsWith('.json') || lower.endsWith('.sub') ||
              lower.contains('subscription') || lower.contains('config');
          if (likelyText && size > 0 && size <= 1500000) paths.add(path);
        }
        paths.sort((a, b) {
          final ar = a.toLowerCase().contains('sub') ? 0 : 1;
          final br = b.toLowerCase().contains('sub') ? 0 : 1;
          return ar.compareTo(br);
        });
        for (final path in paths.take(3)) {
          filesScanned++;
          final rawUri = Uri.https('raw.githubusercontent.com', '/${entry.key}/${entry.value}/$path');
          try {
            final response = await _client.get(rawUri, headers: _headers)
                .timeout(const Duration(seconds: 12));
            if (response.statusCode < 200 || response.statusCode >= 300) {
              errors.add('${entry.key}/$path: HTTP ${response.statusCode}');
              continue;
            }
            final decoded = _decodeBody(response.body);
            for (final line in decoded.split(RegExp(r'\r?\n'))) {
              final value = line.trim();
              if (_supported.hasMatch(value)) found.add(value);
              if (found.length >= 5000) break;
            }
          } catch (error) {
            errors.add(_failure('${entry.key}/$path', error));
          }
          if (found.length >= 5000) break;
        }
      } catch (error) {
        errors.add(_failure(entry.key, error));
      }
      if (found.length >= 5000) break;
    }

    return InternetHunterReport(
      configs: found.toList(),
      repositoriesFound: repositories.length,
      repositoriesScanned: scanned,
      filesScanned: filesScanned,
      sourcesFound: _publicFeeds.length + 2,
      sourcesSucceeded: sourceSuccess + (repositories.isNotEmpty ? 1 : 0),
      errors: errors.take(30).toList(),
    );
  }

  Future<List<String>> discover({void Function(String)? onProgress}) async =>
      (await discoverDetailed(onProgress: onProgress)).configs;

  void close() => _client.close();
}

typedef GithubConfigHunter = InternetConfigHunter;
), '');
          found.add(config);
          configSources?.putIfAbsent(config, () => uri.host);
          if (found.length >= 5000) break;
        }
      } catch (error) {
        errors.add(_failure('صفحه ${uri.host}', error));
      }
      if (found.length >= 5000) break;
    }
    return (pages: pagesScanned, configs: found.length, searches: searchesSucceeded, errors: errors);
  }

  Future<InternetHunterReport> discoverDetailed({
    void Function(String)? onProgress,
  }) async {
    final found = <String>{};
    final errors = <String>[];
    var sourceSuccess = 0;
    onProgress?.call('شکار در تجمیع‌کننده‌ها و فهرست‌های عمومی اینترنت…');

    // Fetch independent public feeds concurrently, with a bounded timeout per feed.
    final feedResults = await Future.wait(_publicFeeds.map(_fetchFeed));
    for (var i = 0; i < feedResults.length; i++) {
      final result = feedResults[i];
      if (result.success) sourceSuccess++;
      if (result.error != null) errors.add(result.error!);
      found.addAll(result.configs);
      onProgress?.call('منابع عمومی: ${i + 1} از ${_publicFeeds.length} · ${found.length} کانفیگ');
    }

    // Search public web pages and Telegram previews dynamically, in addition to fixed feeds.
    final webDiscovery = await _discoverPublicWebPages(found, onProgress: onProgress);
    errors.addAll(webDiscovery.errors);
    if (webDiscovery.searches > 0) sourceSuccess++;

    // Keep GitHub repository discovery as one additional source, not the only source.
    final repositories = <String, String>{};
    const queries = [
      'v2ray subscription in:name,description',
      'vless config in:name,description',
    ];
    for (final query in queries) {
      onProgress?.call('جست‌وجوی تکمیلی مخازن GitHub…');
      final uri = Uri.https('api.github.com', '/search/repositories', {
        'q': query, 'sort': 'updated', 'order': 'desc', 'per_page': '5',
      });
      try {
        final response = await _client.get(uri, headers: {
          ..._headers,
          'Accept': 'application/vnd.github+json',
          'X-GitHub-Api-Version': '2022-11-28',
        }).timeout(const Duration(seconds: 12));
        if (response.statusCode != 200) {
          errors.add('جست‌وجوی مخزن GitHub: HTTP ${response.statusCode}');
          continue;
        }
        final data = jsonDecode(response.body);
        if (data is! Map || data['items'] is! List) {
          errors.add('جست‌وجوی مخزن GitHub: پاسخ نامعتبر');
          continue;
        }
        for (final item in data['items'] as List) {
          if (item is! Map) continue;
          final fullName = item['full_name']?.toString();
          final branch = item['default_branch']?.toString();
          if (fullName != null && branch != null && fullName.contains('/')) {
            repositories[fullName] = branch;
          }
        }
      } catch (error) {
        errors.add(_failure('جست‌وجوی مخزن GitHub', error));
      }
    }

    var scanned = 0;
    var filesScanned = 0;
    for (final entry in repositories.entries.take(8)) {
      scanned++;
      onProgress?.call('بررسی تکمیلی GitHub: $scanned از ${repositories.length}');
      try {
        final treeUri = Uri.https(
          'api.github.com',
          '/repos/${entry.key}/git/trees/${Uri.encodeComponent(entry.value)}',
          {'recursive': '1'},
        );
        final treeResponse = await _client.get(treeUri, headers: {
          ..._headers,
          'Accept': 'application/vnd.github+json',
          'X-GitHub-Api-Version': '2022-11-28',
        }).timeout(const Duration(seconds: 12));
        if (treeResponse.statusCode != 200) {
          errors.add('${entry.key}: فهرست فایل‌ها HTTP ${treeResponse.statusCode}');
          continue;
        }
        final treeData = jsonDecode(treeResponse.body);
        if (treeData is! Map || treeData['tree'] is! List) {
          errors.add('${entry.key}: فهرست فایل‌ها نامعتبر است');
          continue;
        }
        final paths = <String>[];
        for (final node in treeData['tree'] as List) {
          if (node is! Map || node['type'] != 'blob') continue;
          final path = node['path']?.toString() ?? '';
          final size = node['size'] is num ? (node['size'] as num).toInt() : 0;
          final lower = path.toLowerCase();
          final likelyText = lower.endsWith('.txt') ||
              lower.endsWith('.yaml') || lower.endsWith('.yml') ||
              lower.endsWith('.json') || lower.endsWith('.sub') ||
              lower.contains('subscription') || lower.contains('config');
          if (likelyText && size > 0 && size <= 1500000) paths.add(path);
        }
        paths.sort((a, b) {
          final ar = a.toLowerCase().contains('sub') ? 0 : 1;
          final br = b.toLowerCase().contains('sub') ? 0 : 1;
          return ar.compareTo(br);
        });
        for (final path in paths.take(3)) {
          filesScanned++;
          final rawUri = Uri.https('raw.githubusercontent.com', '/${entry.key}/${entry.value}/$path');
          try {
            final response = await _client.get(rawUri, headers: _headers)
                .timeout(const Duration(seconds: 12));
            if (response.statusCode < 200 || response.statusCode >= 300) {
              errors.add('${entry.key}/$path: HTTP ${response.statusCode}');
              continue;
            }
            final decoded = _decodeBody(response.body);
            for (final line in decoded.split(RegExp(r'\r?\n'))) {
              final value = line.trim();
              if (_supported.hasMatch(value)) found.add(value);
              if (found.length >= 5000) break;
            }
          } catch (error) {
            errors.add(_failure('${entry.key}/$path', error));
          }
          if (found.length >= 5000) break;
        }
      } catch (error) {
        errors.add(_failure(entry.key, error));
      }
      if (found.length >= 5000) break;
    }

    return InternetHunterReport(
      configs: found.toList(),
      repositoriesFound: repositories.length,
      repositoriesScanned: scanned,
      filesScanned: filesScanned,
      sourcesFound: _publicFeeds.length + 2,
      sourcesSucceeded: sourceSuccess + (repositories.isNotEmpty ? 1 : 0),
      errors: errors.take(30).toList(),
    );
  }

  Future<List<String>> discover({void Function(String)? onProgress}) async =>
      (await discoverDetailed(onProgress: onProgress)).configs;

  void close() => _client.close();
}

typedef GithubConfigHunter = InternetConfigHunter;
), '');
          found.add(config);
          configSources?.putIfAbsent(config, () => 'جست‌وجوی وب');
        }
        for (final match in RegExp(r'<link>([\s\S]*?)</link>', caseSensitive: false).allMatches(body)) {
          final raw = _htmlDecode(match.group(1) ?? '').trim();
          final uri = Uri.tryParse(raw);
          if (uri != null && _isPublicWebUri(uri) &&
              !uri.host.contains('bing.com') && !uri.host.contains('microsoft.com')) {
            pageUris.add(uri);
          }
        }
      } catch (error) {
        errors.add(_failure('جست‌وجوی وب', error));
      }
    }

    var pagesScanned = 0;
    for (final uri in pageUris.take(8)) {
      pagesScanned++;
      onProgress?.call('بررسی صفحه عمومی $pagesScanned از ${pageUris.length}…');
      try {
        final response = await _client.get(uri, headers: _headers)
            .timeout(const Duration(seconds: 10));
        if (response.statusCode < 200 || response.statusCode >= 300) {
          errors.add('صفحه ${uri.host}: HTTP ${response.statusCode}');
          continue;
        }
        final body = _htmlDecode(response.body);
        for (final match in RegExp(
          r'(?:vless|vmess|trojan|ss|hy2|hysteria2|tuic)://[^\s<>"\x27]+',
          caseSensitive: false,
        ).allMatches(body)) {
          found.add(match.group(0)!.replaceAll(RegExp(r'[),.;]+$'), ''));
          if (found.length >= 5000) break;
        }
      } catch (error) {
        errors.add(_failure('صفحه ${uri.host}', error));
      }
      if (found.length >= 5000) break;
    }
    return (pages: pagesScanned, configs: found.length, searches: searchesSucceeded, errors: errors);
  }

  Future<InternetHunterReport> discoverDetailed({
    void Function(String)? onProgress,
  }) async {
    final found = <String>{};
    final errors = <String>[];
    var sourceSuccess = 0;
    onProgress?.call('شکار در تجمیع‌کننده‌ها و فهرست‌های عمومی اینترنت…');

    // Fetch independent public feeds concurrently, with a bounded timeout per feed.
    final feedResults = await Future.wait(_publicFeeds.map(_fetchFeed));
    for (var i = 0; i < feedResults.length; i++) {
      final result = feedResults[i];
      if (result.success) sourceSuccess++;
      if (result.error != null) errors.add(result.error!);
      found.addAll(result.configs);
      onProgress?.call('منابع عمومی: ${i + 1} از ${_publicFeeds.length} · ${found.length} کانفیگ');
    }

    // Search public web pages and Telegram previews dynamically, in addition to fixed feeds.
    final webDiscovery = await _discoverPublicWebPages(found, onProgress: onProgress);
    errors.addAll(webDiscovery.errors);
    if (webDiscovery.searches > 0) sourceSuccess++;

    // Keep GitHub repository discovery as one additional source, not the only source.
    final repositories = <String, String>{};
    const queries = [
      'v2ray subscription in:name,description',
      'vless config in:name,description',
    ];
    for (final query in queries) {
      onProgress?.call('جست‌وجوی تکمیلی مخازن GitHub…');
      final uri = Uri.https('api.github.com', '/search/repositories', {
        'q': query, 'sort': 'updated', 'order': 'desc', 'per_page': '5',
      });
      try {
        final response = await _client.get(uri, headers: {
          ..._headers,
          'Accept': 'application/vnd.github+json',
          'X-GitHub-Api-Version': '2022-11-28',
        }).timeout(const Duration(seconds: 12));
        if (response.statusCode != 200) {
          errors.add('جست‌وجوی مخزن GitHub: HTTP ${response.statusCode}');
          continue;
        }
        final data = jsonDecode(response.body);
        if (data is! Map || data['items'] is! List) {
          errors.add('جست‌وجوی مخزن GitHub: پاسخ نامعتبر');
          continue;
        }
        for (final item in data['items'] as List) {
          if (item is! Map) continue;
          final fullName = item['full_name']?.toString();
          final branch = item['default_branch']?.toString();
          if (fullName != null && branch != null && fullName.contains('/')) {
            repositories[fullName] = branch;
          }
        }
      } catch (error) {
        errors.add(_failure('جست‌وجوی مخزن GitHub', error));
      }
    }

    var scanned = 0;
    var filesScanned = 0;
    for (final entry in repositories.entries.take(8)) {
      scanned++;
      onProgress?.call('بررسی تکمیلی GitHub: $scanned از ${repositories.length}');
      try {
        final treeUri = Uri.https(
          'api.github.com',
          '/repos/${entry.key}/git/trees/${Uri.encodeComponent(entry.value)}',
          {'recursive': '1'},
        );
        final treeResponse = await _client.get(treeUri, headers: {
          ..._headers,
          'Accept': 'application/vnd.github+json',
          'X-GitHub-Api-Version': '2022-11-28',
        }).timeout(const Duration(seconds: 12));
        if (treeResponse.statusCode != 200) {
          errors.add('${entry.key}: فهرست فایل‌ها HTTP ${treeResponse.statusCode}');
          continue;
        }
        final treeData = jsonDecode(treeResponse.body);
        if (treeData is! Map || treeData['tree'] is! List) {
          errors.add('${entry.key}: فهرست فایل‌ها نامعتبر است');
          continue;
        }
        final paths = <String>[];
        for (final node in treeData['tree'] as List) {
          if (node is! Map || node['type'] != 'blob') continue;
          final path = node['path']?.toString() ?? '';
          final size = node['size'] is num ? (node['size'] as num).toInt() : 0;
          final lower = path.toLowerCase();
          final likelyText = lower.endsWith('.txt') ||
              lower.endsWith('.yaml') || lower.endsWith('.yml') ||
              lower.endsWith('.json') || lower.endsWith('.sub') ||
              lower.contains('subscription') || lower.contains('config');
          if (likelyText && size > 0 && size <= 1500000) paths.add(path);
        }
        paths.sort((a, b) {
          final ar = a.toLowerCase().contains('sub') ? 0 : 1;
          final br = b.toLowerCase().contains('sub') ? 0 : 1;
          return ar.compareTo(br);
        });
        for (final path in paths.take(3)) {
          filesScanned++;
          final rawUri = Uri.https('raw.githubusercontent.com', '/${entry.key}/${entry.value}/$path');
          try {
            final response = await _client.get(rawUri, headers: _headers)
                .timeout(const Duration(seconds: 12));
            if (response.statusCode < 200 || response.statusCode >= 300) {
              errors.add('${entry.key}/$path: HTTP ${response.statusCode}');
              continue;
            }
            final decoded = _decodeBody(response.body);
            for (final line in decoded.split(RegExp(r'\r?\n'))) {
              final value = line.trim();
              if (_supported.hasMatch(value)) found.add(value);
              if (found.length >= 5000) break;
            }
          } catch (error) {
            errors.add(_failure('${entry.key}/$path', error));
          }
          if (found.length >= 5000) break;
        }
      } catch (error) {
        errors.add(_failure(entry.key, error));
      }
      if (found.length >= 5000) break;
    }

    return InternetHunterReport(
      configs: found.toList(),
      repositoriesFound: repositories.length,
      repositoriesScanned: scanned,
      filesScanned: filesScanned,
      sourcesFound: _publicFeeds.length + 2,
      sourcesSucceeded: sourceSuccess + (repositories.isNotEmpty ? 1 : 0),
      errors: errors.take(30).toList(),
    );
  }

  Future<List<String>> discover({void Function(String)? onProgress}) async =>
      (await discoverDetailed(onProgress: onProgress)).configs;

  void close() => _client.close();
}

typedef GithubConfigHunter = InternetConfigHunter;
