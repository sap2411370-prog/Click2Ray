import 'dart:io';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'core/update_checker.dart';
import 'core/update_installer.dart';

class UpdatePage extends StatefulWidget {
  const UpdatePage({super.key});

  @override
  State<UpdatePage> createState() => _UpdatePageState();
}

class _UpdatePageState extends State<UpdatePage> {
  bool _checking = false;
  bool _downloading = false;
  double _progress = 0;
  String _status = 'برای دریافت وضعیت نسخه، در حال بررسی هستیم…';
  String _installedVersion = '…';
  Click2RayRelease? _release;
  String? _downloadedPath;

  bool get _hasUpdate => _release != null &&
      Click2RayUpdateChecker.compareVersions(_release!.version, _installedVersion) > 0;

  @override
  void initState() {
    super.initState();
    _checkForUpdates();
  }

  Future<void> _checkForUpdates() async {
    if (_checking || _downloading) return;
    setState(() {
      _checking = true;
      _release = null;
      _downloadedPath = null;
      _status = 'در حال بررسی آخرین نسخه رسمی…';
    });
    try {
      final values = await Future.wait([
        PackageInfo.fromPlatform(),
        const Click2RayUpdateChecker().checkLatest(),
      ]);
      final package = values[0] as PackageInfo;
      final release = values[1] as Click2RayRelease;
      if (!mounted) return;
      setState(() {
        _installedVersion = package.version;
        _release = release;
        _status = Click2RayUpdateChecker.compareVersions(release.version, package.version) > 0
            ? 'نسخه جدید ${release.version} آماده دریافت است.'
            : 'برنامه به‌روز است؛ نسخه نصب‌شده ${package.version}';
      });
    } catch (error) {
      if (mounted) setState(() {
        _status = 'بررسی نسخه انجام نشد: ${error is StateError ? error.message : error}';
      });
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _downloadAndInstall() async {
    final release = _release;
    if (release == null || !_hasUpdate || _downloading) return;
    setState(() {
      _downloading = true;
      _progress = 0;
      _status = 'در حال دریافت فایل نسخه ${release.version}…';
      _downloadedPath = null;
    });
    try {
      final file = await Click2RayUpdateInstaller().downloadApk(
        release,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _progress = total > 0 ? (received / total).clamp(0.0, 1.0).toDouble() : 0;
            final current = (received / (1024 * 1024)).toStringAsFixed(1);
            final maximum = total > 0 ? ' از ${(total / (1024 * 1024)).toStringAsFixed(1)} مگابایت' : ' مگابایت';
            _status = 'دریافت فایل: $current$maximum';
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _downloadedPath = file.path;
        _status = 'دانلود و بررسی امنیتی کامل شد؛ نصب‌کننده اندروید باز می‌شود.';
      });
      await _installDownloaded();
    } catch (error) {
      if (mounted) setState(() {
        _status = 'به‌روزرسانی انجام نشد: ${error is StateError ? error.message : error}';
      });
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _installDownloaded() async {
    final path = _downloadedPath;
    if (path == null) return;
    try {
      await Click2RayUpdateInstaller().installApk(path);
      if (mounted) setState(() {
        _status = 'درخواست نصب به اندروید ارسال شد. نصب را در پنجره سیستم تأیید کنید.';
      });
    } catch (error) {
      if (mounted) setState(() {
        _status = 'فایل دانلود شده؛ بازکردن نصب‌کننده ناموفق بود (${error.runtimeType}).';
      });
    }
  }

  Future<void> _openReleasePage() async {
    final url = _release?.releasePageUrl;
    if (url == null || url.isEmpty) return;
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https' || uri.host != 'github.com') return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final release = _release;
    return Scaffold(
      appBar: AppBar(title: const Text('به‌روزرسانی Click2Ray')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(children: [
                    Icon(Icons.system_update_alt_rounded, color: Color(0xFF48D8F0), size: 25),
                    SizedBox(width: 10),
                    Expanded(child: Text('نسخه برنامه', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900))),
                  ]),
                  const SizedBox(height: 18),
                  _versionRow('نسخه نصب‌شده', _installedVersion),
                  const SizedBox(height: 10),
                  _versionRow('آخرین نسخه رسمی', release?.version ?? 'هنوز بررسی نشده'),
                  const Divider(height: 26),
                  Text(_status, style: const TextStyle(fontSize: 13, height: 1.7, color: Colors.white70)),
                  if (_checking) ...[
                    const SizedBox(height: 14),
                    const LinearProgressIndicator(minHeight: 4),
                  ],
                  if (_downloading) ...[
                    const SizedBox(height: 14),
                    LinearProgressIndicator(value: _progress > 0 ? _progress : null, minHeight: 6),
                  ],
                  if (release != null && release.notes.trim().isNotEmpty) ...[
                    const SizedBox(height: 18),
                    const Text('تغییرات نسخه', style: TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 7),
                    Text(release.notes, maxLines: 8, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: Colors.white60, height: 1.5)),
                  ],
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _checking || _downloading ? null : _checkForUpdates,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('بررسی دوباره'),
                    ),
                  ),
                  if (_hasUpdate) ...[
                    const SizedBox(height: 9),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _downloading ? null : (_downloadedPath == null ? _downloadAndInstall : _installDownloaded),
                        icon: Icon(_downloadedPath == null ? Icons.download_rounded : Icons.install_mobile_rounded),
                        label: Text(_downloadedPath == null ? 'دانلود و نصب به‌روزرسانی' : 'تلاش دوباره برای نصب'),
                      ),
                    ),
                  ],
                  if (release != null) ...[
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: _openReleasePage,
                      icon: const Icon(Icons.open_in_new_rounded, size: 17),
                      label: const Text('مشاهده انتشار در GitHub'),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'برای نصب، اندروید پنجره تأیید را نمایش می‌دهد. ممکن است لازم باشد اجازه نصب برنامه از این منبع را در تنظیمات گوشی فعال کنید. اطلاعات و سرورهای ذخیره‌شده برنامه با به‌روزرسانی عادی پاک نمی‌شوند.',
            style: TextStyle(fontSize: 11, color: Colors.white54, height: 1.7),
          ),
        ],
      ),
    );
  }

  Widget _versionRow(String title, String value) => Row(
    children: [
      Expanded(child: Text(title, style: const TextStyle(color: Colors.white60, fontSize: 12))),
      Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
    ],
  );
}
