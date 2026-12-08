import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

/// محدودکننده جست‌وجوی مخازن و فایل‌های اشتراک عمومی GitHub.
class GithubConfigHunter {
  GithubConfigHunter({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;
  static const _headers = {
    'Accept': 'application/vnd.github+json',
    'User-Agent': 'Click2Ray-ConfigHunter/1.0',
    'X-GitHub-Api-Version': '2022-11-28',
  };
  static final _supported = RegExp(
    r'^(vless|vmess|trojan|ss|hy2|hysteria2|tuic)://',
    caseSensitive: false,
  );

  Future<List<String>> discover({void Function(String)? onProgress}) async {
    final repositories = <String, String>{};
    const queries = [
      'v2ray subscription in:name,description',
      'vless config in:name,description',
    ];
    for (final query in queries) {
      onProgress?.call('جست‌وجوی GitHub: ' + query);
      final uri = Uri.https('api.github.com', '/search/repositories', {
        'q': query, 'sort': 'updated', 'order': 'desc', 'per_page': '5',
      });
      try {
        final response = await _client.get(uri, headers: _headers)
            .timeout(const Duration(seconds: 12));
        if (response.statusCode != 200) continue;
        final data = jsonDecode(response.body);
        if (data is! Map || data['items'] is! List) continue;
        for (final item in data['items'] as List) {
          if (item is! Map) continue;
          final fullName = item['full_name']?.toString();
          final branch = item['default_branch']?.toString();
          if (fullName != null && branch != null && fullName.contains('/')) {
            repositories[fullName] = branch;
          }
        }
      } catch (_) {}
    }

    final found = <String>{};
    var scanned = 0;
    for (final entry in repositories.entries.take(8)) {
      scanned++;
      onProgress?.call('بررسی مخزن ' + scanned.toString() + ' از ' +
          repositories.length.toString() + ': ' + entry.key);
      try {
        final treeUri = Uri.https(
          'api.github.com',
          '/repos/' + entry.key + '/git/trees/' +
              Uri.encodeComponent(entry.value),
          {'recursive': '1'},
        );
        final treeResponse = await _client.get(treeUri, headers: _headers)
            .timeout(const Duration(seconds: 12));
        if (treeResponse.statusCode != 200) continue;
        final treeData = jsonDecode(treeResponse.body);
        if (treeData is! Map || treeData['tree'] is! List) continue;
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
          final rawUri = Uri.https('raw.githubusercontent.com',
              '/' + entry.key + '/' + entry.value + '/' + path);
          try {
            final fileResponse = await _client.get(rawUri, headers: const {
              'User-Agent': 'Click2Ray-ConfigHunter/1.0',
            }).timeout(const Duration(seconds: 12));
            if (fileResponse.statusCode < 200 ||
                fileResponse.statusCode >= 300) continue;
            final body = fileResponse.body.trim();
            var decoded = body;
            if (!_supported.hasMatch(body)) {
              final compact = body.replaceAll(RegExp(r'\s+'), '');
              try {
                decoded = utf8.decode(
                  base64.decode(base64.normalize(compact)),
                  allowMalformed: true,
                );
              } catch (_) {}
            }
            for (final line in decoded.split(RegExp(r'\r?\n'))) {
              final value = line.trim();
              if (_supported.hasMatch(value)) found.add(value);
              if (found.length >= 250) return found.toList();
            }
          } catch (_) {}
        }
      } catch (_) {}
    }
    return found.toList();
  }

  void close() => _client.close();
}
