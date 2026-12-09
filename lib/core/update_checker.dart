import 'dart:convert';
import 'package:http/http.dart' as http;

class Click2RayRelease {
  const Click2RayRelease({
    required this.version,
    required this.downloadUrl,
    required this.releasePageUrl,
    required this.notes,
    this.sha256,
    this.sizeBytes,
  });

  final String version;
  final String downloadUrl;
  final String releasePageUrl;
  final String notes;
  final String? sha256;
  final int? sizeBytes;
}

class Click2RayUpdateChecker {
  const Click2RayUpdateChecker();

  static const _releaseApi =
      'https://api.github.com/repos/sap2411370-prog/Click2Ray/releases/latest';

  Future<Click2RayRelease> checkLatest() async {
    final response = await http.get(
      Uri.parse(_releaseApi),
      headers: const {
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'Click2Ray-UpdateChecker/1.0',
        'X-GitHub-Api-Version': '2022-11-28',
      },
    ).timeout(const Duration(seconds: 15));

    if (response.statusCode == 404) {
      throw StateError('هنوز نسخه رسمی در بخش انتشارهای GitHub ثبت نشده است.');
    }
    if (response.statusCode != 200) {
      throw StateError('دریافت اطلاعات نسخه ناموفق بود (HTTP ${response.statusCode}).');
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map) throw const FormatException('پاسخ انتشار معتبر نیست.');
    final tag = decoded['tag_name']?.toString().trim() ?? '';
    final version = _extractVersion(tag);
    final page = decoded['html_url']?.toString() ?? '';
    final assets = decoded['assets'];
    if (version.isEmpty || assets is! List) {
      throw const FormatException('اطلاعات نسخه یا فایل‌های انتشار ناقص است.');
    }

    String? apkUrl;
    String? apkSha256;
    int? apkSize;
    for (final item in assets) {
      if (item is! Map) continue;
      final name = item['name']?.toString().toLowerCase() ?? '';
      final url = item['browser_download_url']?.toString() ?? '';
      final parsed = Uri.tryParse(url);
      if (name.endsWith('.apk') && parsed != null && parsed.scheme == 'https') {
        apkUrl = url;
        final digest = item['digest']?.toString() ?? '';
        if (digest.startsWith('sha256:') && RegExp(r'^sha256:[a-fA-F0-9]{64}
      }
    }
    if (apkUrl == null) {
      throw StateError('نسخه $version منتشر شده، اما فایل APK در انتشار آن پیدا نشد.');
    }

    return Click2RayRelease(
      version: version,
      downloadUrl: apkUrl,
      releasePageUrl: page,
      notes: decoded['body']?.toString().trim() ?? '',
      sha256: apkSha256,
      sizeBytes: apkSize,
    );
  }

  static String _extractVersion(String value) {
    final match = RegExp(r'(?:^|[^0-9])[vV]?(\d+(?:\.\d+){1,3})(?:$|[^0-9])')
        .firstMatch(value);
    return match?.group(1) ?? '';
  }

  /// Compares numeric release components; returns -1, 0, or 1.
  static int compareVersions(String left, String right) {
    List<int> parts(String value) => _extractVersion(value)
        .split('.')
        .where((part) => part.isNotEmpty)
        .map((part) => int.tryParse(part) ?? 0)
        .toList();

    final a = parts(left);
    final b = parts(right);
    if (a.isEmpty || b.isEmpty) return 0;
    for (var i = 0; i < 3; i++) {
      final av = i < a.length ? a[i] : 0;
      final bv = i < b.length ? b[i] : 0;
      if (av < bv) return -1;
      if (av > bv) return 1;
    }
    return 0;
  }
}
).hasMatch(digest)) {
          apkSha256 = digest.substring(7).toLowerCase();
        }
        apkSize = int.tryParse(item['size']?.toString() ?? '');
        break;
      }
    }
    if (apkUrl == null) {
      throw StateError('نسخه $version منتشر شده، اما فایل APK در انتشار آن پیدا نشد.');
    }

    return Click2RayRelease(
      version: version,
      downloadUrl: apkUrl,
      releasePageUrl: page,
      notes: decoded['body']?.toString().trim() ?? '',
    );
  }

  static String _extractVersion(String value) {
    final match = RegExp(r'(?:^|[^0-9])[vV]?(\d+(?:\.\d+){1,3})(?:$|[^0-9])')
        .firstMatch(value);
    return match?.group(1) ?? '';
  }

  /// Compares numeric release components; returns -1, 0, or 1.
  static int compareVersions(String left, String right) {
    List<int> parts(String value) => _extractVersion(value)
        .split('.')
        .where((part) => part.isNotEmpty)
        .map((part) => int.tryParse(part) ?? 0)
        .toList();

    final a = parts(left);
    final b = parts(right);
    if (a.isEmpty || b.isEmpty) return 0;
    for (var i = 0; i < 3; i++) {
      final av = i < a.length ? a[i] : 0;
      final bv = i < b.length ? b[i] : 0;
      if (av < bv) return -1;
      if (av > bv) return 1;
    }
    return 0;
  }
}
