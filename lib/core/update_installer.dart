import 'dart:io';

import 'package:apk_sideload/install_apk.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'update_checker.dart';

typedef UpdateDownloadProgress = void Function(int received, int total);

class Click2RayUpdateInstaller {
  static const int _maxApkBytes = 250 * 1024 * 1024;

  Future<File> downloadApk(
    Click2RayRelease release, {
    UpdateDownloadProgress? onProgress,
  }) async {
    final uri = Uri.tryParse(release.downloadUrl);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'github.com' ||
        !uri.path.contains('/releases/download/')) {
      throw const FormatException('نشانی فایل به‌روزرسانی معتبر نیست.');
    }

    final client = http.Client();
    File? output;
    try {
      final request = http.Request('GET', uri)
        ..headers['User-Agent'] = 'Click2Ray-Updater/1.0'
        ..headers['Accept'] = 'application/octet-stream';
      final response = await client.send(request).timeout(const Duration(seconds: 30));
      final finalUri = response.request?.url;
      const allowedHosts = {
        'github.com',
        'release-assets.githubusercontent.com',
        'objects.githubusercontent.com',
      };
      if (finalUri == null ||
          finalUri.scheme != 'https' ||
          !allowedHosts.contains(finalUri.host)) {
        throw const FormatException('مسیر نهایی دریافت فایل امن نیست.');
      }
      if (response.statusCode != 200) {
        throw HttpException('دریافت فایل ناموفق بود (HTTP ${response.statusCode}).');
      }

      final responseLength = response.contentLength;
      final total = responseLength != null && responseLength > 0
          ? responseLength
          : (release.sizeBytes ?? 0);
      if (total > _maxApkBytes) {
        throw const FormatException('حجم فایل به‌روزرسانی از حد مجاز بیشتر است.');
      }

      final directory = await getApplicationSupportDirectory();
      final safeVersion = release.version.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
      output = File('${directory.path}/click2ray-update-$safeVersion.apk');
      if (await output.exists()) await output.delete();

      final sink = output.openWrite();
      var received = 0;
      try {
        await for (final chunk in response.stream.timeout(const Duration(seconds: 45))) {
          received += chunk.length;
          if (received > _maxApkBytes) {
            throw const FormatException('حجم فایل دانلودشده از حد مجاز بیشتر است.');
          }
          sink.add(chunk);
          onProgress?.call(received, total);
        }
        await sink.flush();
        await sink.close();
      } catch (_) {
        await sink.close();
        rethrow;
      }

      if (received == 0 || (total > 0 && received != total)) {
        throw const FormatException('دانلود کامل نیست؛ لطفاً دوباره تلاش کنید.');
      }
      if (release.sizeBytes != null && release.sizeBytes! > 0 &&
          received != release.sizeBytes) {
        throw const FormatException('حجم فایل با اطلاعات انتشار رسمی مطابقت ندارد.');
      }

      final handle = await output.open();
      final signature = await handle.read(4);
      await handle.close();
      if (signature.length != 4 ||
          signature[0] != 0x50 ||
          signature[1] != 0x4B) {
        throw const FormatException('فایل دریافتی APK معتبر به نظر نمی‌رسد.');
      }

      if (release.sha256 != null) {
        final actual = await sha256.bind(output.openRead()).first;
        if (actual.toString().toLowerCase() != release.sha256!.toLowerCase()) {
          throw const FormatException('تأیید امنیتی فایل ناموفق بود؛ فایل نصب نشد.');
        }
      }
      return output;
    } catch (_) {
      if (output != null && await output.exists()) {
        await output.delete();
      }
      rethrow;
    } finally {
      client.close();
    }
  }

  Future<void> installApk(String filePath) async {
    final file = File(filePath);
    if (!await file.exists() || await file.length() < 4) {
      throw const FileSystemException('فایل نصب پیدا نشد یا ناقص است.');
    }
    await InstallApk().installApk(filePath);
  }
}
