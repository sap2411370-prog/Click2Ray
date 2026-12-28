import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:installed_apps/installed_apps.dart';
import 'package:flutter_v2ray_client/flutter_v2ray.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'config_text.dart';
import 'network_config.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const Click2RayApp());
}

class Click2RayApp extends StatelessWidget {
  const Click2RayApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Click2Ray',
    debugShowCheckedModeBanner: false,
    locale: const Locale('fa'),
    supportedLocales: const [Locale('fa'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF21B6D7), brightness: Brightness.dark, surface: const Color(0xFF0D1B29)),
      scaffoldBackgroundColor: const Color(0xFF07111D),
      appBarTheme: const AppBarTheme(backgroundColor: Color(0xFF07111D), foregroundColor: Color(0xFFEAF6FC), centerTitle: false, elevation: 0, scrolledUnderElevation: 0),
      cardTheme: CardThemeData(color: const Color(0xFF102233), elevation: 0, margin: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: Color(0xFF20384B)))),
      inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: const Color(0xFF102233), border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFF20384B))), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFF21B6D7), width: 1.4))),
      dividerColor: const Color(0xFF20384B),
    ),
    home: const HomePage(),
  );
}

class _QrScannerPage extends StatefulWidget {
  const _QrScannerPage();
  @override State<_QrScannerPage> createState() => _QrScannerPageState();
}

class _QrScannerPageState extends State<_QrScannerPage> {
  bool handled = false;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('اسکن QR کانفیگ یا اشتراک')),
    body: Stack(children: [
      MobileScanner(onDetect: (capture) {
        if (handled) return;
        final value = capture.barcodes
          .map((barcode) => barcode.rawValue)
          .whereType<String>()
          .firstWhere((value) => value.trim().isNotEmpty, orElse: () => '');
        if (value.trim().isEmpty) return;
        handled = true;
        Navigator.of(context).pop(value.trim());
      }),
      Align(alignment: Alignment.bottomCenter, child: Container(
        margin: const EdgeInsets.all(20), padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.black.withOpacity(.7),
          borderRadius: BorderRadius.circular(14)),
        child: const Text('QR کد کانفیگ یا لینک اشتراک را داخل کادر دوربین قرار دهید.',
          textAlign: TextAlign.center, style: TextStyle(color: Colors.white)),
      )),
    ]),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const feeds = <Map<String, String>>[
    {'name':'RadarHub','url':'https://radarhub.top/v2ray.txt'},
    {'name':'Verified Iran','url':'https://raw.githubusercontent.com/morpheusadam/v2ray-config/main/subs/bundles/verified-iran.txt'},
    {'name':'Mixed Iran','url':'https://raw.githubusercontent.com/miladtahanian/Config-Collector/main/mixed_iran.txt'},
  ];
  Map<String, List<String>> nodesByFeed = {};
  final Map<String, int> delays = {};
  final Set<String> hiddenNodes = {};
  final Map<String, DateTime> _testedAt = {};
  bool cancelTesting = false;
  int testedCount = 0;
  int testTotalCount = 0;
  final Map<String, List<String>> personalGroups = {};
  bool testing = false;
  bool loading = false;
  int _connectionAttempt = 0;
  late final V2ray v2ray;
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();
  late final Future<void> _startupLoad;
  bool engineReady = false;
  String coreVersion = 'در حال بررسی…';
  bool connected = false;
  bool connectionBusy = false;
  bool connectionPending = false;
  bool failoverInProgress = false;
  bool _userRequestedDisconnect = true;
  bool _autoReconnectScheduled = false;
  int _automaticReconnectAttempts = 0;
  String connectionInfo = 'در حال آماده‌سازی موتور اتصال…';
  String? selectedConfig;
  String? previousConfig;
  String searchQuery = '';
  String info = 'برای دریافت سرورها، اشتراک‌ها را به‌روزرسانی کنید';
  List<AppInfo> installedApps = [];
  Set<String> excludedApps = {};
  bool appsLoading = false;
  bool bypassLan = true;
  String dnsMode = 'cloudflare';
  String customDns = '1.1.1.1';
  String get activeDns => dnsMode == 'google' ? '8.8.8.8' : dnsMode == 'custom' ? customDns : '1.1.1.1';

  @override
  void initState() {
    super.initState();
    v2ray = V2ray(onStatusChanged: (status) {
      if (!mounted) return;
      var unexpectedDisconnect = false;
      setState(() {
        final wasConnected = connected;
        final state = status.state.toString().toLowerCase();
        final isDisconnected = state.contains('disconnected') || state.contains('stopped');
        connected = !isDisconnected &&
            (state.contains('connected') || state.contains('running'));
        if (connected || isDisconnected) {
          connectionPending = false;
          connectionBusy = false;
        }
        if (connected) {
          _userRequestedDisconnect = false;
          _automaticReconnectAttempts = 0;
          _autoReconnectScheduled = false;
        } else if (isDisconnected && wasConnected &&
            !_userRequestedDisconnect && !failoverInProgress) {
          final failedLink = selectedConfig;
          if (failedLink != null) {
            delays[failedLink] = -1;
            _testedAt[failedLink] = DateTime.now();
          }
          unexpectedDisconnect = true;
        }
        connectionInfo = status.state.toString();
      });
      if (unexpectedDisconnect) {
        _saveTestCache().catchError((_) {});
        _scheduleAutomaticReconnect();
      }
    });
    _initializeEngine();
    _startupLoad = _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    try {
      await _loadHiddenNodes();
      await Future.wait<void>([
        _loadPersonalConfigs(),
        _loadTestCache(),
        _loadSavedFeeds(),
        _loadExcludedApps(),
        _loadNetworkSettings(),
      ]);
      if (!mounted) return;
      final savedSelected = await _readSecureValue('click2ray_selected_config');
      final savedPrevious = await _readSecureValue('click2ray_previous_config');
      if (!mounted) return;
      final available = <String>{
        ...nodesByFeed.values.expand((items) => items),
        ...personalGroups.values.expand((items) => items),
      }.where((link) => !hiddenNodes.contains(link)).toSet();
      setState(() {
        selectedConfig = savedSelected != null && available.contains(savedSelected)
            ? savedSelected
            : available.isEmpty ? null : available.first;
        previousConfig = savedPrevious != null && available.contains(savedPrevious)
            ? savedPrevious : null;
      });
    } catch (e) {
      if (mounted) setState(() {
        connectionInfo = 'بارگذاری تنظیمات امن ناموفق بود: $e';
      });
    }
  }

  Future<String?> _readSecureValue(String key) async {
    final secureValue = await _secureStorage.read(key: key);
    if (secureValue != null) return secureValue;
    final prefs = await SharedPreferences.getInstance();
    final legacyValue = prefs.getString(key);
    if (legacyValue != null) {
      await _secureStorage.write(key: key, value: legacyValue);
      await prefs.remove(key);
    }
    return legacyValue;
  }

  Future<List<String>> _readSecureList(String key) async {
    final secureValue = await _secureStorage.read(key: key);
    if (secureValue != null) {
      try {
        final decoded = jsonDecode(secureValue);
        return decoded is List ? decoded.whereType<String>().toList() : <String>[];
      } catch (_) {
        return <String>[];
      }
    }
    final prefs = await SharedPreferences.getInstance();
    final legacyValue = prefs.getStringList(key);
    if (legacyValue != null) {
      await _secureStorage.write(key: key, value: jsonEncode(legacyValue));
      await prefs.remove(key);
    }
    return legacyValue ?? <String>[];
  }

  Future<void> _writeSecureValue(String key, String value) async {
    await _secureStorage.write(key: key, value: value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }

  Future<void> _loadHiddenNodes() async {
    hiddenNodes.addAll(await _readSecureList('click2ray_hidden_nodes'));
  }
  Future<void> _saveHiddenNodes() async {
    await _writeSecureValue('click2ray_hidden_nodes', jsonEncode(hiddenNodes.toList()));
  }
  Future<void> _loadTestCache() async {
    try {
      final raw = await _readSecureValue('click2ray_test_cache');
      if (raw == null) return;
      final data = jsonDecode(raw);
      if (data is! Map) return;
      for (final e in data.entries) {
        if (e.value is! Map) continue;
        final d = e.value['delay'];
        final t = DateTime.tryParse(e.value['testedAt']?.toString() ?? '');
        if (d is int && t != null) { delays[e.key.toString()] = d; _testedAt[e.key.toString()] = t; }
      }
    } catch (_) {}
  }
  Future<void> _saveTestCache() async {
    final data = <String, dynamic>{};
    for (final e in delays.entries) { final t = _testedAt[e.key]; if (t != null) data[e.key] = {'delay': e.value, 'testedAt': t.toIso8601String()}; }
    await _writeSecureValue('click2ray_test_cache', jsonEncode(data));
  }
  bool _isValidConfig(String link) { try { V2ray.parseFromURL(link); return true; } catch (_) { return false; } }

  String _personalGroupName(String requested) {
    final base = requested.trim().isEmpty ? 'کانفیگ‌های شخصی' : requested.trim();
    if (!feeds.any((feed) => feed['name'] == base)) return base;
    var suffix = 2;
    var candidate = '$base (شخصی)';
    while (feeds.any((feed) => feed['name'] == candidate)) {
      candidate = '$base (شخصی $suffix)';
      suffix++;
    }
    return candidate;
  }

  Future<void> _loadPersonalConfigs() async {
    final raw = await _readSecureValue('click2ray_personal_groups');
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        decoded.forEach((key, value) {
          if (value is List) {
            final links = value.whereType<String>().where(_isValidConfig).toSet().toList();
            if (key.toString().trim().isNotEmpty && links.isNotEmpty) {
              personalGroups[key.toString()] = links;
            }
          }
        });
      });
    } catch (_) {}
  }

  Future<void> _loadSavedFeeds() async {
    final raw = await _readSecureValue('click2ray_subscription_groups');
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        for (final feed in feeds) {
          final saved = decoded[feed['name']];
          if (saved is List) {
            nodesByFeed[feed['name']!] = saved.whereType<String>()
                .where(_isValidConfig).toSet().toList();
          }
        }
        final all = nodesByFeed.values.expand((e) => e)
            .where((link) => !hiddenNodes.contains(link)).toList();
        if (selectedConfig == null && all.isNotEmpty) selectedConfig = all.first;
        info = '${all.length} کانفیگ ذخیره‌شده بارگذاری شد';
      });
    } catch (_) {}
  }

  Future<void> _saveAllConfigs() async {
    await _writeSecureValue('click2ray_subscription_groups', jsonEncode(nodesByFeed));
    await _writeSecureValue('click2ray_selected_config', selectedConfig ?? '');
    await _writeSecureValue('click2ray_previous_config', previousConfig ?? '');
  }

  Future<void> _savePersonalConfigs() async {
    await _writeSecureValue('click2ray_personal_groups', jsonEncode(personalGroups));
  }

  Future<void> scanQrAndImport() async {
    final scanned = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const _QrScannerPage()),
    );
    if (scanned == null || scanned.trim().isEmpty || !mounted) return;
    final raw = scanned.trim();
    final links = <String>{};
    if (ConfigText.hasSupportedScheme(raw) && _isValidConfig(raw)) {
      links.add(raw);
    } else if (raw.startsWith('http://') || raw.startsWith('https://')) {
      try {
        if (!raw.startsWith('https://')) throw Exception('لینک اشتراک باید HTTPS باشد');
        final body = ConfigText.decodeSubscription(
          await _fetchSubscriptionBody(Uri.parse(raw)),
        );
        for (final item in ConfigText.extractLinks(body)) {
          if (_isValidConfig(item)) links.add(item);
        }
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خواندن اشتراک QR ناموفق بود: $e')));
        return;
      }
    } else {
      for (final item in ConfigText.extractLinks(raw)) {
        if (_isValidConfig(item)) links.add(item);
      }
    }
    if (links.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('QR اسکن شد، اما کانفیگ یا لینک اشتراک معتبری نداشت.')));
      return;
    }
    final name = TextEditingController(text: links.length == 1 ? 'کانفیگ QR' : 'گروه QR');
    final groupName = await showDialog<String>(context: context, builder: (ctx) =>
      AlertDialog(
        title: Text(links.length == 1 ? 'ذخیره کانفیگ QR' : 'افزودن گروه از QR'),
        content: TextField(controller: name, autofocus: true,
          decoration: const InputDecoration(labelText: 'نام گروه')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(ctx, name.text.trim()),
            child: const Text('ذخیره')),
        ],
      ));
    if (groupName == null || !mounted) return;
    final key = _personalGroupName(groupName.isEmpty ? 'کانفیگ‌های QR' : groupName);
    setState(() {
      personalGroups.putIfAbsent(key, () => <String>[]);
      for (final link in links) {
        if (!personalGroups[key]!.contains(link)) personalGroups[key]!.add(link);
      }
    });
    await _savePersonalConfigs();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${links.length} کانفیگ به گروه «$key» اضافه شد.')));
  }

  Future<void> _deleteGroup(String title, {required bool personal}) async {
    if (!personal || feeds.any((feed) => feed['name'] == title)) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('سه منبع اصلی قابل حذف نیستند.'))); return; }
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('حذف گروه'),
      content: Text('گروه «$title» و تمام کانفیگ‌های داخل آن حذف شود؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('انصراف')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true),
          style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
          child: const Text('حذف گروه')),
      ],
    ));
    if (ok != true) return;
    setState(() {
      final removed = personalGroups.remove(title) ?? <String>[];
      if (removed.contains(selectedConfig)) {
        selectedConfig = null;
        final remaining = <String>{
          ...nodesByFeed.values.expand((items) => items),
          ...personalGroups.values.expand((items) => items),
        }.where((link) => !hiddenNodes.contains(link));
        if (remaining.isNotEmpty) selectedConfig = remaining.first;
      }
      if (removed.contains(previousConfig)) previousConfig = null;
      for (final link in removed) {
        delays.remove(link);
        _testedAt.remove(link);
      }
    });
    if (personal) await _savePersonalConfigs();
    await _saveTestCache();
    await _saveAllConfigs();
  }

  Future<void> _deleteConfig(String group, String link, {required bool personal}) async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('حذف کانفیگ'),
      content: const Text('این کانفیگ از فهرست این گروه پنهان شود؟ در صورت نیاز می‌توانید بعداً آن را دوباره آزمایش و بازیابی کنید.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('انصراف')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true),
          style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
          child: const Text('حذف')),
      ],
    ));
    if (ok != true) return;
    setState(() {
      final list = personal ? personalGroups[group] : nodesByFeed[group];
      if (personal) list?.remove(link);
      if (!personal) hiddenNodes.add(link);
      if (selectedConfig == link) {
        selectedConfig = null;
        final remaining = <String>{
          ...nodesByFeed.values.expand((items) => items),
          ...personalGroups.values.expand((items) => items),
        }.where((item) => !hiddenNodes.contains(item) && item != link);
        if (remaining.isNotEmpty) selectedConfig = remaining.first;
      }
      if (previousConfig == link) previousConfig = null;
      delays.remove(link);
      _testedAt.remove(link);
    });
    if (personal) await _savePersonalConfigs();
    await _saveHiddenNodes();
    await _saveTestCache();
    await _saveAllConfigs();
  }

  Future<void> addPersonalConfigs() async {
    final name = TextEditingController(text: 'کانفیگ‌های شخصی');
    final links = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('افزودن کانفیگ شخصی'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: name, decoration: const InputDecoration(labelText: 'نام گروه')),
        const SizedBox(height: 10),
        TextField(controller: links, minLines: 4, maxLines: 8,
          decoration: const InputDecoration(labelText: 'لینک‌ها؛ هر خط یک کانفیگ')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('انصراف')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('افزودن')),
      ],
    ));
    if (ok != true) return;
    final parsed = ConfigText.extractLinks(links.text)
      .where(_isValidConfig).toList();
    if (parsed.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('لینک معتبری پیدا نشد')));
      return;
    }
    final group = _personalGroupName(name.text);
    setState(() {
      personalGroups.putIfAbsent(group, () => []);
      for (final item in parsed) {
        if (!personalGroups[group]!.contains(item)) personalGroups[group]!.add(item);
      }
    });
    await _savePersonalConfigs();
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${parsed.length} کانفیگ اضافه شد؛ برای تست دکمه تست سرورها را بزنید.')));
  }

  void _scheduleAutomaticReconnect() {
    if (_autoReconnectScheduled || _automaticReconnectAttempts >= 2 ||
        _userRequestedDisconnect || failoverInProgress) return;
    _autoReconnectScheduled = true;
    _automaticReconnectAttempts++;
    Future.delayed(const Duration(seconds: 3), () async {
      _autoReconnectScheduled = false;
      if (!mounted || connected || _userRequestedDisconnect ||
          failoverInProgress || connectionBusy || connectionPending) return;
      setState(() {
        connectionInfo = 'اتصال ناخواسته قطع شد؛ تلاش مجدد $_automaticReconnectAttempts از ۲…';
      });
      await connectToBestServer();
      if (mounted && !connected && !_userRequestedDisconnect &&
          _automaticReconnectAttempts < 2) {
        _scheduleAutomaticReconnect();
      }
    });
  }

  Future<void> _initializeEngine() async {
    try {
      await v2ray.initialize(
        notificationIconResourceType: 'mipmap',
        notificationIconResourceName: 'ic_launcher',
      );
      var detectedVersion = 'نامشخص';
      try { detectedVersion = await v2ray.getCoreVersion(); } catch (_) {}
      if (mounted) setState(() {
        engineReady = true;
        coreVersion = detectedVersion;
        connectionInfo = 'موتور اتصال آماده است';
      });
    } catch (e) {
      if (mounted) setState(() => connectionInfo = 'راه‌اندازی موتور ناموفق بود: $e');
    }
  }


  Future<void> _showEngineDiagnostics() async {
    List<String> logs = const [];
    String errorText = '';
    try { logs = await v2ray.getLogs(); } catch (e) { errorText = e.toString(); }
    if (!mounted) return;
    await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('گزارش و اطلاعات موتور'),
      content: SizedBox(width: 520, height: 420, child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('نسخه هسته Xray: $coreVersion', style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text('وضعیت: $connectionInfo', style: const TextStyle(color: Colors.white70, fontSize: 12)),
          const Divider(height: 18),
          Expanded(child: SingleChildScrollView(child: SelectableText(
            errorText.isNotEmpty ? 'دریافت گزارش ناموفق بود: $errorText' : logs.isEmpty ? 'گزارشی در دسترس نیست.' : logs.join('\n'),
            style: const TextStyle(fontFamily: 'monospace', fontSize: 10),
          ))),
        ],
      )),
      actions: [
        TextButton(onPressed: () async {
          try { await v2ray.clearLogs(); if (ctx.mounted) Navigator.pop(ctx); if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('گزارش موتور پاک شد'))); }
          catch (e) { if (ctx.mounted) ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('پاک‌کردن گزارش ناموفق بود: $e'))); }
        }, child: const Text('پاک‌کردن گزارش')),
        FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('بستن')),
      ],
    ));
  }

  Future<void> _loadNetworkSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      bypassLan = prefs.getBool('click2ray_bypass_lan') ?? true;
      final savedDnsMode = prefs.getString('click2ray_dns_mode') ?? 'cloudflare';
      dnsMode = ['cloudflare', 'google', 'custom'].contains(savedDnsMode)
          ? savedDnsMode : 'cloudflare';
      final savedCustomDns = prefs.getString('click2ray_custom_dns') ?? '1.1.1.1';
      customDns = _isValidIpv4(savedCustomDns) ? savedCustomDns : '1.1.1.1';
    });
  }

  Future<void> _saveNetworkSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('click2ray_bypass_lan', bypassLan);
    await prefs.setString('click2ray_dns_mode', dnsMode);
    await prefs.setString('click2ray_custom_dns', customDns);
  }

  // The plugin's own API documents DNS as a top-level Xray config section.
  // Preserve every other parser-generated field and only replace DNS servers.
  String _runtimeConfig(String source) =>
      NetworkConfig.withDns(source, activeDns);

  static const List<String> _bypassLanSubnets =
      NetworkConfig.bypassLanSubnets;

  Future<void> _validateSubscriptionUri(Uri uri) async {
    final host = uri.host.toLowerCase().replaceFirst(RegExp(r'\\.

  bool _isValidIpv4(String value) => NetworkConfig.isValidIpv4(value);

  Future<void> _exportBackup() async {
    final backup = <String, dynamic>{
      'format': 'click2ray-backup',
      'version': 1,
      'createdAt': DateTime.now().toIso8601String(),
      'subscriptionGroups': nodesByFeed,
      'personalGroups': personalGroups,
      'selectedConfig': selectedConfig,
      'hiddenNodes': hiddenNodes.toList(),
      'excludedApps': excludedApps.toList(),
      'bypassLan': bypassLan,
      'dnsMode': dnsMode,
      'customDns': customDns,
    };
    await Clipboard.setData(ClipboardData(text: const JsonEncoder.withIndent('  ').convert(backup)));
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('پشتیبان JSON کپی شد؛ آن را در یک فایل ذخیره کنید.')));
  }

  Future<void> _restoreBackup() async {
    final raw = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    try {
      final data = jsonDecode(raw);
      if (data is! Map || data['format'] != 'click2ray-backup' || data['version'] != 1) {
        throw const FormatException('قالب پشتیبان Click2Ray معتبر نیست');
      }
      final restoredFeeds = <String, List<String>>{};
      final sourceData = data['subscriptionGroups'];
      if (sourceData is Map) {
        for (final feed in feeds) {
          final values = sourceData[feed['name']];
          if (values is List) {
            restoredFeeds[feed['name']!] = values.whereType<String>()
                .where(_isValidConfig).toSet().toList();
          }
        }
      }
      final restoredPersonal = <String, List<String>>{};
      final personalData = data['personalGroups'];
      if (personalData is Map) {
        for (final entry in personalData.entries) {
          if (entry.value is List) {
            final valid = (entry.value as List).whereType<String>()
                .where(_isValidConfig).toSet().toList();
            if (entry.key.toString().trim().isNotEmpty && valid.isNotEmpty) {
              restoredPersonal[entry.key.toString()] = valid;
            }
          }
        }
      }
      final restoredApps = data['excludedApps'] is List
          ? (data['excludedApps'] as List).whereType<String>().toSet()
          : <String>{};
      final requestedSelected = data['selectedConfig'] is String ? data['selectedConfig'] as String : null;
      final restoredHidden = data['hiddenNodes'] is List ? (data['hiddenNodes'] as List).whereType<String>().toSet() : <String>{};
      final restoredDns = ['cloudflare', 'google', 'custom'].contains(data['dnsMode']) ? data['dnsMode'] as String : 'cloudflare';
      final requestedCustomDns = data['customDns'] is String ? data['customDns'] as String : '1.1.1.1';
      final restoredCustomDns = _isValidIpv4(requestedCustomDns) ? requestedCustomDns : '1.1.1.1';
      final restoredLan = data['bypassLan'] == true;
      final restoredAvailable = <String>{
        ...restoredFeeds.values.expand((items) => items),
        ...restoredPersonal.values.expand((items) => items),
      }.where((link) => !restoredHidden.contains(link)).toSet();
      final restoredSelected = requestedSelected != null && restoredAvailable.contains(requestedSelected)
          ? requestedSelected
          : restoredAvailable.isEmpty ? null : restoredAvailable.first;
      final prefs = await SharedPreferences.getInstance();
      await _writeSecureValue('click2ray_subscription_groups', jsonEncode(restoredFeeds));
      await _writeSecureValue('click2ray_personal_groups', jsonEncode(restoredPersonal));
      await prefs.setStringList('click2ray_excluded_apps', restoredApps.toList());
      await prefs.setBool('click2ray_bypass_lan', restoredLan);
      await prefs.setString('click2ray_dns_mode', restoredDns);
      await prefs.setString('click2ray_custom_dns', restoredCustomDns);
      await _writeSecureValue('click2ray_selected_config', restoredSelected ?? '');
      await _writeSecureValue('click2ray_hidden_nodes', jsonEncode(restoredHidden.toList()));
      if (!mounted) return;
      setState(() {
        nodesByFeed = restoredFeeds;
        personalGroups..clear()..addAll(restoredPersonal);
        excludedApps = restoredApps;
        bypassLan = restoredLan;
        dnsMode = restoredDns;
        customDns = restoredCustomDns;
        selectedConfig = restoredSelected;
        hiddenNodes..clear()..addAll(restoredHidden);
        delays.clear();
        _testedAt.clear();
      });
      await _saveTestCache();
      await _saveAllConfigs();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('پشتیبان بازیابی شد؛ برای بررسی سرورها «تست همه» را اجرا کنید.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('بازیابی انجام نشد: $e')));
    }
  }

  Future<void> _showBackupOptions() async {
    await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('پشتیبان‌گیری و بازیابی'),
      content: const Text('پشتیبان شامل کانفیگ‌ها، گروه‌ها، سرور انتخاب‌شده، برنامه‌های مستثنا و تنظیمات شبکه است.'),
      actions: [
        TextButton(onPressed: () { Navigator.pop(ctx); _restoreBackup(); }, child: const Text('بازیابی از حافظه کپی')),
        FilledButton(onPressed: () { Navigator.pop(ctx); _exportBackup(); }, child: const Text('کپی پشتیبان')),
      ],
    ));
  }

  Future<void> _showNetworkSettings() async {
    var lan = bypassLan;
    var dns = dnsMode;
    final custom = TextEditingController(text: customDns);
    final ok = await showDialog<bool>(context: context, builder: (ctx) =>
      StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
        title: const Text('تنظیمات شبکه'),
        content: SizedBox(width: 420, child: Column(mainAxisSize: MainAxisSize.min, children: [
          SwitchListTile(contentPadding: EdgeInsets.zero, value: lan,
            title: const Text('مستثنا کردن شبکه محلی از VPN'),
            subtitle: const Text('دسترسی مستقیم به مودم و دستگاه‌های شبکه داخلی'),
            onChanged: (v) => refresh(() => lan = v)),
          const Divider(),
          DropdownButtonFormField<String>(value: dns, isExpanded: true,
            decoration: const InputDecoration(labelText: 'DNS', border: OutlineInputBorder()),
            items: const [
              DropdownMenuItem(value: 'cloudflare', child: Text('Cloudflare · 1.1.1.1')),
              DropdownMenuItem(value: 'google', child: Text('Google · 8.8.8.8')),
              DropdownMenuItem(value: 'custom', child: Text('DNS دلخواه')),
            ],
            onChanged: (v) => refresh(() => dns = v ?? 'cloudflare')),
          if (dns == 'custom') ...[
            const SizedBox(height: 10),
            TextField(controller: custom, decoration: const InputDecoration(labelText: 'IPv4 DNS', border: OutlineInputBorder())),
          ],
          const SizedBox(height: 8),
          const Text('DNS در پیکربندی Xray اعمال می‌شود و عبور LAN از مسیرهای VPN مستثنا می‌شود.', style: TextStyle(fontSize: 11, color: Colors.white60)),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ذخیره')),
        ],
      )));
    if (ok != true) return;
    final address = custom.text.trim();
    if (dns == 'custom' && !_isValidIpv4(address)) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('آدرس IPv4 معتبر وارد کنید')));
      return;
    }
    if (!mounted) return;
    setState(() {
      bypassLan = lan;
      dnsMode = dns;
      if (dns == 'custom') customDns = address;
    });
    await _saveNetworkSettings();
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تنظیمات ذخیره شد؛ در اتصال بعدی اعمال می‌شود')));
  }

  Future<void> _loadExcludedApps() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList('click2ray_excluded_apps') ?? <String>[];
    if (mounted) setState(() => excludedApps = saved.toSet());
  }

  Future<void> _showAppExclusions() async {
    if (appsLoading) return;
    if (installedApps.isEmpty) {
      setState(() => appsLoading = true);
      try {
        final apps = await InstalledApps.getInstalledApps(
          excludeSystemApps: false,
          excludeNonLaunchableApps: true,
          withIcon: false,
          detectPlatformType: false,
        );
        apps.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        if (mounted) setState(() => installedApps = apps);
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('دریافت فهرست برنامه‌ها ناموفق بود: $e')),
        );
      } finally {
        if (mounted) setState(() => appsLoading = false);
      }
    }
    if (!mounted) return;
    final draft = Set<String>.from(excludedApps);
    final result = await showDialog<Set<String>>(
      context: context,
      builder: (ctx) {
        String query = '';
        return StatefulBuilder(builder: (ctx, refreshDialog) {
          final filtered = installedApps.where((app) {
            final q = query.trim().toLowerCase();
            return q.isEmpty || app.name.toLowerCase().contains(q) ||
                app.packageName.toLowerCase().contains(q);
          }).toList();
          return AlertDialog(
            title: const Text('استثنا از تونل VPN'),
            content: SizedBox(
              width: 440,
              height: 520,
              child: Column(children: [
                const Text(
                  'همه برنامه‌ها از VPN عبور می‌کنند؛ برنامه‌های علامت‌خورده از VPN مستثنا هستند و از اینترنت مستقیم استفاده می‌کنند.',
                  style: TextStyle(fontSize: 12, color: Colors.white70),
                ),
                const SizedBox(height: 12),
                TextField(
                  onChanged: (v) => refreshDialog(() => query = v),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search_rounded),
                    hintText: 'جست‌وجوی نام یا شناسه برنامه',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text('انتخاب‌شده: ${draft.length}', style: const TextStyle(fontSize: 12, color: Colors.white70)),
                ),
                const SizedBox(height: 4),
                Expanded(
                  child: filtered.isEmpty
                    ? const Center(child: Text('برنامه‌ای پیدا نشد'))
                    : ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (_, i) {
                          final app = filtered[i];
                          return CheckboxListTile(
                            dense: true,
                            value: draft.contains(app.packageName),
                            title: Text(app.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(app.packageName, maxLines: 1, overflow: TextOverflow.ellipsis),
                            onChanged: (value) => refreshDialog(() {
                              if (value == true) {
                                draft.add(app.packageName);
                              } else {
                                draft.remove(app.packageName);
                              }
                            }),
                          );
                        },
                      ),
                ),
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('انصراف')),
              TextButton(onPressed: () => refreshDialog(() => draft.clear()), child: const Text('پاک‌کردن انتخاب‌ها')),
              FilledButton(onPressed: () => Navigator.pop(ctx, draft), child: const Text('ذخیره')),
            ],
          );
        });
      },
    );
    if (result == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('click2ray_excluded_apps', result.toList()..sort());
    if (!mounted) return;
    setState(() => excludedApps = result);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('${excludedApps.length} برنامه برای عبور مستقیم انتخاب شد. این تغییر در اتصال بعدی اعمال می‌شود.'),
    ));
  }

  bool _hasFreshTest(String link) {
    final testedAt = _testedAt[link];
    if (testedAt == null) return false;
    final age = DateTime.now().difference(testedAt);
    return !age.isNegative && age <= const Duration(minutes: 10);
  }

  String _delayLabel(String link) {
    final delay = delays[link];
    if (delay == null) return 'در انتظار تست';
    if (!_hasFreshTest(link)) return 'نیاز به تست مجدد';
    return delay > 0 ? '$delay ms' : 'پاسخ‌گو نیست';
  }

  List<String> _healthyServersBySpeed() {
    final all = <String>{...nodesByFeed.values.expand((items) => items), ...personalGroups.values.expand((items) => items)}
        .where((link) => !hiddenNodes.contains(link));
    final healthy = all.where((link) => (delays[link] ?? -1) > 0 && _hasFreshTest(link)).toList();
    healthy.sort((a, b) => delays[a]!.compareTo(delays[b]!));
    return healthy;
  }

  Future<void> connectToBestServer() async {
    await _startupLoad;
    if (!mounted || connected || connectionBusy || connectionPending || testing || failoverInProgress) return;
    if (!engineReady) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('موتور اتصال هنوز آماده نشده است.')),
      );
      return;
    }
    var ranked = _healthyServersBySpeed();
    if (ranked.isEmpty) {
      await testAllConfigs(force: true);
      if (!mounted) return;
      ranked = _healthyServersBySpeed();
    }
    if (ranked.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('در تست سریع سرور پاسخ‌گو پیدا نشد؛ «تست کامل» را اجرا کنید.')),
      );
      return;
    }
    final originalSelection = selectedConfig;
    final originalPrevious = previousConfig;
    final candidates = ranked.take(3).toList();
    setState(() => failoverInProgress = true);
    try {
    for (var index = 0; index < candidates.length; index++) {
      if (!mounted) return;
      final candidate = candidates[index];
      setState(() {
        selectedConfig = candidate;
        connectionInfo = 'تلاش ${index + 1} از ${candidates.length} · سرور با تأخیر ${delays[candidate]} ms';
      });
      await _saveAllConfigs();
      await toggleConnection(fromFailover: true);
      if (!mounted) return;
      if (connectionInfo == 'مجوز VPN داده نشد') break;
      final connectedInTime = await _waitForConnectionConfirmation();
      if (connectedInTime) {
        if (originalSelection != null && originalSelection != candidate) {
          previousConfig = originalSelection;
          await _saveAllConfigs();
        }
        return;
      }
      _connectionAttempt++;
      try {
        await v2ray.stopV2Ray().timeout(const Duration(seconds: 8));
      } catch (_) {}
      if (!mounted) return;
      if (index < candidates.length - 1) {
        setState(() {
          connected = false;
          connectionPending = false;
          connectionBusy = false;
          connectionInfo = 'این سرور اتصال را تأیید نکرد؛ سرور بعدی آزمایش می‌شود…';
        });
      }
    }
    if (!mounted) return;
    setState(() {
      selectedConfig = originalSelection;
      previousConfig = originalPrevious;
      connected = false;
      connectionPending = false;
      connectionBusy = false;
      if (connectionInfo != 'مجوز VPN داده نشد') {
        connectionInfo = 'اتصال به سه سرور برتر ناموفق بود؛ تست کامل سرورها را اجرا کنید.';
      }
    });
    await _saveAllConfigs();
    if (connectionInfo != 'مجوز VPN داده نشد') {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('سه سرور سریع اول متصل نشدند؛ می‌توانید تست کامل را اجرا کنید.'),
      ));
    }
    } finally {
      if (mounted) setState(() => failoverInProgress = false);
    }
  }

  Future<bool> _waitForConnectionConfirmation() async {
    final startedAt = DateTime.now();
    final deadline = startedAt.add(const Duration(seconds: 16));
    while (mounted && DateTime.now().isBefore(deadline)) {
      if (connected) return true;
      if (connectionInfo == 'مجوز VPN داده نشد' ||
          connectionInfo.startsWith('خطا در اتصال:')) {
        return false;
      }
      if (!connectionPending && !connectionBusy &&
          DateTime.now().difference(startedAt) >= const Duration(seconds: 5)) {
        return false;
      }
      await Future.delayed(const Duration(milliseconds: 250));
    }
    return mounted && connected;
  }

  Future<void> restorePreviousServer() async {
    await _startupLoad;
    if (!mounted || connected || connectionBusy || connectionPending || previousConfig == null) return;
    final all = <String>{...nodesByFeed.values.expand((items) => items), ...personalGroups.values.expand((items) => items)}
        .where((link) => !hiddenNodes.contains(link));
    if (!all.contains(previousConfig)) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('سرور قبلی دیگر در فهرست موجود نیست.')));
      return;
    }
    final current = selectedConfig;
    setState(() {
      selectedConfig = previousConfig;
      previousConfig = current;
      connectionInfo = 'سرور قبلی بازیابی شد';
    });
    await _saveAllConfigs();
  }

  Future<void> toggleConnection({bool fromFailover = false}) async {
    await _startupLoad;
    if (!mounted || connectionBusy || connectionPending ||
        (failoverInProgress && !fromFailover)) return;
    if (connected) {
      _userRequestedDisconnect = true;
      _connectionAttempt++;
      setState(() {
        connectionBusy = true;
        connectionPending = false;
        connectionInfo = 'در حال قطع اتصال…';
      });
      var stopped = false;
      try {
        await v2ray.stopV2Ray().timeout(const Duration(seconds: 12));
        stopped = true;
      } on TimeoutException {
        if (mounted) setState(() => connectionInfo = 'پاسخ موتور برای قطع اتصال دیر شد؛ وضعیت را بررسی کنید');
      } catch (e) {
        if (mounted) setState(() => connectionInfo = 'خطا در قطع اتصال: $e');
      } finally {
        if (mounted) setState(() {
          if (stopped) connected = false;
          connectionBusy = false;
          if (stopped) connectionInfo = 'اتصال قطع شد';
        });
      }
      return;
    }
    final link = selectedConfig;
    if (link == null || hiddenNodes.contains(link)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ابتدا یک کانفیگ معتبر و قابل‌نمایش انتخاب کنید')));
      return;
    }
    setState(() {
      connectionBusy = true;
      connectionPending = false;
      connectionInfo = 'در حال برقراری اتصال…';
    });
    try {
      final parser = V2ray.parseFromURL(link);
      _userRequestedDisconnect = false;
      final permission = await v2ray.requestPermission().timeout(const Duration(seconds: 20));
      if (!permission) {
        _userRequestedDisconnect = true;
        if (mounted) setState(() => connectionInfo = 'مجوز VPN داده نشد');
        return;
      }
      final attempt = ++_connectionAttempt;
      if (mounted) setState(() => connectionPending = true);
      await v2ray.startV2Ray(
        remark: parser.remark.isEmpty ? 'Click2Ray' : parser.remark,
        config: _runtimeConfig(parser.getFullConfiguration()),
        blockedApps: excludedApps.toList(),
        // The plugin's documented subnet list includes public routes and
        // leaves private LAN ranges outside the VPN tunnel.
        bypassSubnets: bypassLan ? _bypassLanSubnets : null,
        proxyOnly: false,
      ).timeout(const Duration(seconds: 25));
      if (mounted) setState(() => connectionInfo = 'درخواست اتصال ارسال شد؛ در انتظار وضعیت موتور…');
      Future.delayed(const Duration(seconds: 20), () async {
        if (!mounted || attempt != _connectionAttempt || connected || !connectionPending) return;
        // A missing status callback must not leave a possibly-started native
        // VPN service running while the UI permits another start attempt.
        try {
          await v2ray.stopV2Ray().timeout(const Duration(seconds: 8));
        } catch (_) {
          // The service may already have stopped; still release this attempt.
        }
        if (!mounted || attempt != _connectionAttempt || connected || !connectionPending) return;
        setState(() {
          connectionPending = false;
          connectionBusy = false;
          connectionInfo = 'موتور اتصال را تأیید نکرد؛ تلاش ناموفق پاک‌سازی شد. دوباره تلاش کنید.';
        });
      });
    } on TimeoutException {
      // A stalled platform-channel call must not leave the UI permanently busy.
      // Ask the native service to stop in case startup partially succeeded.
      try {
        await v2ray.stopV2Ray().timeout(const Duration(seconds: 8));
      } catch (_) {}
      if (mounted) setState(() {
        connected = false;
        connectionPending = false;
        connectionInfo = 'راه‌اندازی موتور بیش از حد طول کشید؛ اتصال لغو شد';
      });
    } catch (e) {
      if (mounted) setState(() {
        connected = false;
        connectionPending = false;
        connectionInfo = 'خطا در اتصال: $e';
      });
    } finally {
      if (mounted && !connectionPending) {
        setState(() => connectionBusy = false);
      }
    }
  }

  // کشور فقط از نام سرور/remark تشخیص داده می‌شود؛ از جست‌وجوی کد کشور در IP/UUID اجتناب می‌کنیم.
  String? _allowedCountry(String link) {
    final parts = <String>[];
    final uri = Uri.tryParse(link);
    if (uri?.fragment.isNotEmpty == true) {
      try { parts.add(Uri.decodeComponent(uri!.fragment)); } catch (_) { parts.add(uri!.fragment); }
    }
    if (link.toLowerCase().startsWith('vmess://')) {
      try {
        final raw = link.substring(8).split('#').first
            .replaceAll('-', '+').replaceAll('_', '/');
        final decoded = utf8.decode(base64.decode(base64.normalize(raw)), allowMalformed: true);
        final data = jsonDecode(decoded);
        if (data is Map && data['ps'] != null) parts.add(data['ps'].toString());
      } catch (_) {}
    }
    final value = parts.join(' ').toLowerCase();
    final checks = <String, List<RegExp>>{
      'آلمان': [RegExp(r'🇩🇪'), RegExp(r'(^|[^a-z])(germany|deutschland)([^a-z]|$)')],
      'فرانسه': [RegExp(r'🇫🇷'), RegExp(r'(^|[^a-z])france([^a-z]|$)')],
      'انگلیس': [RegExp(r'🇬🇧'), RegExp(r'(^|[^a-z])(united kingdom|great britain|britain|england)([^a-z]|$)')],
      'آمریکا': [RegExp(r'🇺🇸'), RegExp(r'(^|[^a-z])(united states|usa|america)([^a-z]|$)')],
      'سوئد': [RegExp(r'🇸🇪'), RegExp(r'(^|[^a-z])(sweden|sverige)([^a-z]|$)')],
      'هلند': [RegExp(r'🇳🇱'), RegExp(r'(^|[^a-z])(netherlands|holland)([^a-z]|$)')],
      'ترکیه': [RegExp(r'🇹🇷'), RegExp(r'(^|[^a-z])(turkey|türkiye)([^a-z]|$)')],
      'کانادا': [RegExp(r'🇨🇦'), RegExp(r'(^|[^a-z])canada([^a-z]|$)')],
      'سوئیس': [RegExp(r'🇨🇭'), RegExp(r'(^|[^a-z])(switzerland|swiss)([^a-z]|$)')],
      'ایتالیا': [RegExp(r'🇮🇹'), RegExp(r'(^|[^a-z])italy([^a-z]|$)')],
      'اسپانیا': [RegExp(r'🇪🇸'), RegExp(r'(^|[^a-z])spain([^a-z]|$)')],
      'لهستان': [RegExp(r'🇵🇱'), RegExp(r'(^|[^a-z])poland([^a-z]|$)')],
      'فنلاند': [RegExp(r'🇫🇮'), RegExp(r'(^|[^a-z])finland([^a-z]|$)')],
      'نروژ': [RegExp(r'🇳🇴'), RegExp(r'(^|[^a-z])norway([^a-z]|$)')],
      'ژاپن': [RegExp(r'🇯🇵'), RegExp(r'(^|[^a-z])japan([^a-z]|$)')],
      'سنگاپور': [RegExp(r'🇸🇬'), RegExp(r'(^|[^a-z])singapore([^a-z]|$)')],
      'روسیه': [RegExp(r'🇷🇺'), RegExp(r'(^|[^a-z])russia([^a-z]|$)')],
      'اوکراین': [RegExp(r'🇺🇦'), RegExp(r'(^|[^a-z])ukraine([^a-z]|$)')],
      'اتریش': [RegExp(r'🇦🇹'), RegExp(r'(^|[^a-z])austria([^a-z]|$)')],
      'بلژیک': [RegExp(r'🇧🇪'), RegExp(r'(^|[^a-z])belgium([^a-z]|$)')],
      'چک': [RegExp(r'🇨🇿'), RegExp(r'(^|[^a-z])(czech|czechia)([^a-z]|$)')],
      'رومانی': [RegExp(r'🇷🇴'), RegExp(r'(^|[^a-z])romania([^a-z]|$)')],
      'هند': [RegExp(r'🇮🇳'), RegExp(r'(^|[^a-z])india([^a-z]|$)')],
      'امارات': [RegExp(r'🇦🇪'), RegExp(r'(^|[^a-z])(uae|united arab emirates)([^a-z]|$)')],
      'هنگ‌کنگ': [RegExp(r'🇭🇰'), RegExp(r'(^|[^a-z])hong kong([^a-z]|$)')],
      'کره جنوبی': [RegExp(r'🇰🇷'), RegExp(r'(^|[^a-z])(south korea|korea)([^a-z]|$)')],
    };
    for (final entry in checks.entries) {
      if (entry.value.any((pattern) => pattern.hasMatch(value))) return entry.key;
    }
    return null;
  }

  Future<void> importFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final raw = data?.text ?? '';
    final parsed = ConfigText.extractLinks(raw)
      .where(_isValidConfig).toList();
    if (parsed.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('کانفیگ معتبری در حافظه کپی پیدا نشد')));
      return;
    }
    const group = 'کانفیگ‌های واردشده';
    setState(() {
      personalGroups.putIfAbsent(group, () => []);
      for (final link in parsed) {
        if (!personalGroups[group]!.contains(link)) personalGroups[group]!.add(link);
      }
    });
    await _savePersonalConfigs();
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${parsed.length} کانفیگ وارد شد')));
  }

  Future<void> refreshFeeds() async {
    await _startupLoad;
    if (!mounted || loading) return;
    setState(() { loading = true; info = 'در حال دریافت اشتراک‌ها…'; });
    final grouped = <String, List<String>>{ for (final feed in feeds) feed['name']!: List<String>.from(nodesByFeed[feed['name']!] ?? const <String>[]) };
    final errors = <String>[];
    await Future.wait(feeds.map((feed) async {
      try {
        final text = ConfigText.decodeSubscription(
          await _fetchSubscriptionBody(Uri.parse(feed['url']!)),
        );
        final sourceNodes = ConfigText.extractLinks(text)
            .where(_isValidConfig).toSet();
        if (sourceNodes.isEmpty) {
          errors.add('${feed['name']}: کانفیگ معتبری در پاسخ پیدا نشد؛ داده قبلی حفظ شد');
          return;
        }
        grouped[feed['name']!] = sourceNodes.toList();
      } catch (e) {
        errors.add('${feed['name']}: دریافت ناموفق (اتصال، مهلت پاسخ یا قالب اشتراک)');
      }
    }));
    if (!mounted) return;
    // Keep deleted feed entries hidden even if a source temporarily removes
    // them and later republishes the same share link.
    try {
      await _saveHiddenNodes();
    } catch (_) {
      errors.add('ذخیره فهرست کانفیگ‌های حذف‌شده ناموفق بود');
    }
    final activeLinks = <String>{
      ...grouped.values.expand((items) => items),
      ...personalGroups.values.expand((items) => items),
    }.difference(hiddenNodes);
    delays.removeWhere((link, _) => !activeLinks.contains(link));
    _testedAt.removeWhere((link, _) => !activeLinks.contains(link));
    setState(() {
      nodesByFeed = grouped;
      loading = false;
      final available = <String>{...grouped.values.expand((e) => e), ...personalGroups.values.expand((e) => e)}
          .where((link) => !hiddenNodes.contains(link)).toSet();
      if (selectedConfig == null || !available.contains(selectedConfig)) {
        selectedConfig = available.isEmpty ? null : available.first;
      }
      if (previousConfig != null && !available.contains(previousConfig)) previousConfig = null;
      final total = grouped.values.fold<int>(0, (sum, list) => sum + list.length);
      info = total == 0 ? 'هیچ کانفیگی دریافت نشد' : '$total کانفیگ از ${grouped.length} منبع دریافت شد';
      if (errors.isNotEmpty) info += ' · ${errors.length} منبع ناموفق';
    });
    await _saveAllConfigs();
    await _saveTestCache();
    if (mounted && errors.isNotEmpty) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${errors.length} منبع ناموفق بود؛ داده قبلی حفظ شد.')));
  }

  int get totalNodes => <String>{...nodesByFeed.values.expand((list) => list), ...personalGroups.values.expand((list) => list)}.length;
  int get healthyNodes => <String>{...nodesByFeed.values.expand((list) => list), ...personalGroups.values.expand((list) => list)}
      .where((link) => !hiddenNodes.contains(link) && (delays[link] ?? -1) > 0 && _hasFreshTest(link)).length;

  Future<void> testAllConfigs({bool fullScan = false, bool force = false}) async {
    await _startupLoad;
    if (!mounted || testing || !engineReady || connectionBusy || connectionPending) return;
    final groups = <List<String>>[
      ...nodesByFeed.values,
      ...personalGroups.values,
    ];
    final interleaved = <String>[];
    for (var index = 0; groups.any((group) => index < group.length); index++) {
      for (final group in groups) {
        if (index < group.length && !hiddenNodes.contains(group[index])) {
          interleaved.add(group[index]);
        }
      }
    }
    final all = interleaved.toSet().toList();
    if (all.isEmpty) return;
    final now = DateTime.now();
    final pending = (fullScan || force)
        ? all
        : all.where((link) {
            final at = _testedAt[link];
            if (at == null) return true;
            final age = now.difference(at);
            return age.isNegative ||
                ((delays[link] ?? -1) > 0
                    ? age > const Duration(minutes: 10)
                    : age > const Duration(minutes: 2));
          }).toList();
    if (pending.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('نتایج تست هنوز تازه هستند.')));
      return;
    }
    final queue = fullScan ? pending : pending.take(6).toList();
    cancelTesting = false;
    setState(() { testing = true; testedCount = 0; testTotalCount = queue.length; info = fullScan ? 'آزمایش کامل سرورها…' : 'آزمایش سریع ۶ سرور…'; });
    const concurrency = 3;
    for (var offset = 0; offset < queue.length; offset += concurrency) {
      if (cancelTesting || !mounted) break;
      final batch = queue.skip(offset).take(concurrency).toList();
      await Future.wait(batch.map((link) async {
        try {
          final p = V2ray.parseFromURL(link);
          final d = await v2ray.getServerDelay(
            config: _runtimeConfig(p.getFullConfiguration()),
            url: 'https://cp.cloudflare.com/generate_204',
          ).timeout(const Duration(seconds: 4));
          if (!mounted) return;
          setState(() { delays[link] = d > 0 ? d : -1; _testedAt[link] = DateTime.now(); });
        } catch (_) {
          if (!mounted) return;
          setState(() { delays[link] = -1; _testedAt[link] = DateTime.now(); });
        }
      }));
      if (!mounted) return;
      setState(() { testedCount = (offset + batch.length).clamp(0, queue.length).toInt(); info = 'در حال تست · $testedCount از ${queue.length}'; });
    }
    if (!mounted) return;
    setState(() {
      testing = false;
      final healthy = queue.where((link) => (delays[link] ?? -1) > 0).length;
      final remaining = pending.length - queue.length;
      info = cancelTesting ? 'آزمایش متوقف شد · $testedCount از ${queue.length}' : 'تست پایان یافت · $healthy سرور پاسخ‌گو؛ ${fullScan ? 'بررسی کامل' : '$remaining سرور در نوبت تست کامل'}';
    });
    await _saveTestCache();
    await _saveAllConfigs();
  }
  List<String> sortedVisible(List<String> list) {
    final q = searchQuery.trim().toLowerCase();
    final result = list.where((e) => !hiddenNodes.contains(e) && (q.isEmpty || label(e, 0).toLowerCase().contains(q) || e.toLowerCase().contains(q) || (_allowedCountry(e) ?? '').contains(q))).toList();
    result.sort((a, b) {
      final x = _hasFreshTest(a) ? delays[a] ?? -1 : -1;
      final y = _hasFreshTest(b) ? delays[b] ?? -1 : -1;
      final rx = x > 0 ? x : 2000000;
      final ry = y > 0 ? y : 2000000;
      return rx.compareTo(ry);
    });
    return result;
  }

  String label(String uri, int index) {
    final u = Uri.tryParse(uri);
    final protocol = uri.split('://').first.toUpperCase();
    final host = u?.host ?? 'Server';
    final tag = u?.fragment;
    final country = _allowedCountry(uri) ?? '';
    var decodedTag = tag ?? '';
    if (tag != null && tag.isNotEmpty) {
      try { decodedTag = Uri.decodeComponent(tag); } catch (_) {}
    }
    final name = decodedTag.isNotEmpty ? decodedTag : '$protocol · $host · ${index + 1}';
    return country.isEmpty ? name : '$country · $name';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Row(children: [
        Container(width: 36, height: 36, decoration: BoxDecoration(color: const Color(0xFF21B6D7).withOpacity(.14), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.bolt_rounded, color: Color(0xFF48D8F0), size: 23)),
        const SizedBox(width: 10),
        const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Click2Ray', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
          Text('اتصال امن و مدیریت سرورها', style: TextStyle(fontSize: 10, color: Colors.white54)),
        ]),
      ]),
      actions: [
        IconButton(tooltip: 'وارد کردن از حافظه کپی', onPressed: importFromClipboard, icon: const Icon(Icons.content_paste_rounded)),
        IconButton(tooltip: 'تست سرورها', onPressed: testing ? null : testAllConfigs, icon: const Icon(Icons.speed_rounded)),
        IconButton(tooltip: 'به‌روزرسانی اشتراک‌ها', onPressed: loading ? null : refreshFeeds, icon: const Icon(Icons.sync_rounded)),
      ],
    ),
    drawer: Drawer(backgroundColor: const Color(0xFF0D1B29), child: SafeArea(child: ListView(padding: EdgeInsets.zero, children: [
      Padding(padding: const EdgeInsets.fromLTRB(20, 26, 20, 20), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(width: 54, height: 54, decoration: BoxDecoration(color: const Color(0xFF21B6D7).withOpacity(.14), borderRadius: BorderRadius.circular(18)), child: const Icon(Icons.bolt_rounded, color: Color(0xFF48D8F0), size: 34)),
        const SizedBox(height: 12),
        const Text('Click2Ray', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
        const Text('مدیریت اتصال و سرورها', style: TextStyle(color: Colors.white60, fontSize: 12)),
        const SizedBox(height: 10),
        Text('Xray $coreVersion', style: const TextStyle(color: Colors.white38, fontSize: 11)),
      ])),
      const Divider(height: 1),
      ListTile(leading: const Icon(Icons.home_rounded), title: const Text('صفحه اصلی'), onTap: () => Navigator.pop(context)),
      ListTile(leading: const Icon(Icons.tune_rounded), title: const Text('تنظیمات شبکه'), subtitle: Text('DNS: $activeDns'), onTap: () { Navigator.pop(context); _showNetworkSettings(); }),
      ListTile(leading: const Icon(Icons.route_rounded), title: const Text('مسیریابی'), subtitle: const Text('DNS و عبور شبکه محلی'), onTap: () { Navigator.pop(context); _showNetworkSettings(); }),
      ListTile(leading: const Icon(Icons.apps_rounded), title: const Text('تونل برنامه‌ها'), subtitle: Text('${excludedApps.length} برنامه مستثنا از VPN'), onTap: () { Navigator.pop(context); _showAppExclusions(); }),
      ListTile(leading: const Icon(Icons.monitor_heart_rounded), title: const Text('گزارش و اطلاعات موتور'), subtitle: Text('Xray $coreVersion'), onTap: () { Navigator.pop(context); _showEngineDiagnostics(); }),
      ListTile(leading: const Icon(Icons.backup_rounded), title: const Text('پشتیبان‌گیری و بازیابی'), onTap: () { Navigator.pop(context); _showBackupOptions(); }),
    ]))),
    body: SafeArea(child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 18), children: [
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF123B53), Color(0xFF0D2639), Color(0xFF0C1C2B)]),
          border: Border.all(color: const Color(0xFF24516A)),
          boxShadow: const [BoxShadow(color: Color(0x3310A9D0), blurRadius: 22, offset: Offset(0, 8))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 44, height: 44, decoration: BoxDecoration(color: const Color(0xFF20B9D8).withOpacity(.16), borderRadius: BorderRadius.circular(15)), child: Icon(connected ? Icons.shield_rounded : Icons.shield_outlined, color: connected ? const Color(0xFF54E0B0) : const Color(0xFF53D5F2), size: 27)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(connected ? 'اتصال برقرار است' : connectionBusy ? 'در حال اتصال…' : 'آماده اتصال', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: connected ? const Color(0xFF6CE3B5) : Colors.white)),
              const SizedBox(height: 3),
              Text(connectionInfo, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white60, fontSize: 11)),
            ])),
            Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), decoration: BoxDecoration(color: (connected ? const Color(0xFF37C994) : const Color(0xFF8A9AAA)).withOpacity(.13), borderRadius: BorderRadius.circular(20)), child: Text(connected ? 'ONLINE' : 'OFFLINE', style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: .6))),
          ]),
          const SizedBox(height: 16),
          Container(width: double.infinity, padding: const EdgeInsets.all(13), decoration: BoxDecoration(color: Colors.black.withOpacity(.16), borderRadius: BorderRadius.circular(17)), child: Row(children: [
            const Icon(Icons.dns_rounded, color: Color(0xFF59CDE8), size: 20),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('سرور انتخاب‌شده', style: TextStyle(fontSize: 10, color: Colors.white54)),
              const SizedBox(height: 3),
              Text(selectedConfig == null ? 'هنوز سروری انتخاب نشده' : label(selectedConfig!, 0), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            ])),
            if (selectedConfig != null && (delays[selectedConfig!] ?? -1) > 0) Text('${delays[selectedConfig!]} ms', style: const TextStyle(color: Color(0xFF70DDB8), fontWeight: FontWeight.w800, fontSize: 11)),
          ])),
          const SizedBox(height: 13),
          SizedBox(width: double.infinity, height: 50, child: FilledButton.icon(
            onPressed: engineReady && !connectionBusy && !connectionPending && !failoverInProgress ? toggleConnection : null,
            icon: connectionBusy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(connected ? Icons.stop_circle_rounded : Icons.power_settings_new_rounded),
            label: Text(connectionBusy ? 'لطفاً صبر کنید' : connected ? 'قطع اتصال' : 'اتصال به VPN', style: const TextStyle(fontWeight: FontWeight.w800)),
            style: FilledButton.styleFrom(backgroundColor: connected ? const Color(0xFFB63D50) : const Color(0xFF087FAE), disabledBackgroundColor: Colors.white12, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))),
          )),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: OutlinedButton.icon(
              onPressed: !connected && !connectionBusy && !connectionPending && !testing && !failoverInProgress ? connectToBestServer : null,
              icon: const Icon(Icons.auto_awesome_rounded, size: 17),
              label: const Text('اتصال به بهترین سرور'),
            )),
            if (previousConfig != null) ...[
              const SizedBox(width: 8),
              IconButton(tooltip: 'بازگشت به سرور قبلی', onPressed: !connected && !connectionBusy ? restorePreviousServer : null, icon: const Icon(Icons.history_rounded)),
            ],
          ]),
          const SizedBox(height: 10),
          Row(children: [
            const Icon(Icons.memory_rounded, size: 14, color: Colors.white38),
            const SizedBox(width: 6),
            Text('موتور Xray · $coreVersion', style: const TextStyle(fontSize: 10, color: Colors.white54)),
            const Spacer(),
            if (!engineReady) const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.5)),
          ]),
          if (testing) ...[
            const SizedBox(height: 12),
            ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: testTotalCount == 0 ? null : testedCount / testTotalCount, minHeight: 5)),
            const SizedBox(height: 5),
            Text('آزمایش $testedCount از $testTotalCount سرور', style: const TextStyle(fontSize: 10, color: Colors.white60)),
          ],
        ]),
      ),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(child: _summaryTile('همه سرورها', '$totalNodes', Icons.dns_rounded)),
        const SizedBox(width: 9),
        Expanded(child: _summaryTile('سرورهای سالم', '$healthyNodes', Icons.check_circle_outline_rounded, tint: const Color(0xFF48D597))),
        const SizedBox(width: 9),
        Expanded(child: _summaryTile('گروه‌ها', '${feeds.length + personalGroups.length}', Icons.folder_copy_outlined, tint: const Color(0xFFF0B967))),
      ]),
      const SizedBox(height: 20),
      Row(children: [
        const Expanded(child: Text('سرورها و اشتراک‌ها', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900))),
        TextButton.icon(onPressed: testing ? () => setState(() => cancelTesting = true) : () => testAllConfigs(), icon: Icon(testing ? Icons.stop_circle_outlined : Icons.speed_rounded, size: 18), label: Text(testing ? 'توقف تست' : 'تست سریع')),
        if (!testing) TextButton(onPressed: () => testAllConfigs(fullScan: true), child: const Text('تست کامل')),
      ]),
      TextField(onChanged: (value) => setState(() => searchQuery = value), decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'جست‌وجوی سرور، کشور یا پروتکل', contentPadding: EdgeInsets.symmetric(vertical: 12))),
      const SizedBox(height: 10),
      if (loading) const LinearProgressIndicator(minHeight: 2),
      for (final feed in feeds) _sourceCard(title: feed['name']!, icon: Icons.cloud_download_rounded, nodes: nodesByFeed[feed['name']!] ?? const <String>[], color: const Color(0xFF45BCEB)),
      for (final entry in personalGroups.entries) _sourceCard(title: entry.key, icon: Icons.folder_special_rounded, nodes: entry.value, color: const Color(0xFF48D597), personal: true),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: OutlinedButton.icon(onPressed: addPersonalConfigs, icon: const Icon(Icons.add_rounded), label: const Text('افزودن دستی'))),
        const SizedBox(width: 8),
        Expanded(child: OutlinedButton.icon(onPressed: scanQrAndImport, icon: const Icon(Icons.qr_code_scanner_rounded), label: const Text('افزودن با QR'))),
      ]),
      const SizedBox(height: 18),
      const Center(child: Text('Click2Ray · کافی‌نت کلیک', style: TextStyle(color: Colors.white38, fontSize: 10, fontWeight: FontWeight.w600))),
    ])),
    bottomNavigationBar: null,
  );

  Widget _summaryTile(String title, String value, IconData icon, {Color tint = const Color(0xFF55C8F1)}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
    decoration: BoxDecoration(color: const Color(0xFF102536), borderRadius: BorderRadius.circular(17), border: Border.all(color: Colors.white10)),
    child: Column(children: [Icon(icon, color: tint, size: 19), const SizedBox(height: 7), Text(value, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)), const SizedBox(height: 2), Text(title, style: const TextStyle(fontSize: 10, color: Colors.white60))]),
  );

  Widget _sourceCard({required String title, required IconData icon, required List<String> nodes, required Color color, bool personal = false}) {
    final visible = sortedVisible(nodes);
    final failed = nodes.where((e) => hiddenNodes.contains(e)).toList();
    return Card(margin: const EdgeInsets.only(bottom: 10), color: const Color(0xFF102536), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: Colors.white10)),
      child: ExpansionTile(key: PageStorageKey('group-$title'), tilePadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 5), childrenPadding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
        leading: Container(width: 40, height: 40, decoration: BoxDecoration(color: color.withOpacity(.14), borderRadius: BorderRadius.circular(13)), child: Icon(icon, color: color)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          Text('${visible.length}', style: const TextStyle(color: Colors.white54, fontSize: 11)),
          if (personal) IconButton(tooltip: 'حذف گروه', icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent), onPressed: () => _deleteGroup(title, personal: true)),
          const Icon(Icons.expand_more_rounded),
        ]),
        subtitle: Text('${visible.length} سرور فعال  ·  ${failed.length} سرور مخفی', style: const TextStyle(fontSize: 11, color: Colors.white54)),
        children: [
          if (visible.isEmpty) const Padding(padding: EdgeInsets.all(14), child: Text('سرور فعالی در این گروه وجود ندارد؛ در صورت نیاز تست مجدد را بزنید.', style: TextStyle(color: Colors.white54, fontSize: 12))),
          for (var i = 0; i < visible.length; i++) Container(margin: const EdgeInsets.only(bottom: 6), decoration: BoxDecoration(color: selectedConfig == visible[i] ? const Color(0xFF123C54) : const Color(0xFF0B1D2B), borderRadius: BorderRadius.circular(13), border: Border.all(color: selectedConfig == visible[i] ? color.withOpacity(.65) : Colors.white10)),
            child: ListTile(dense: true, onTap: () async { final chosen = visible[i]; setState(() => selectedConfig = chosen); await _writeSecureValue('click2ray_selected_config', chosen); },
              leading: Icon(selectedConfig == visible[i] ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: selectedConfig == visible[i] ? color : Colors.white38),
              title: Text(label(visible[i], i), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              subtitle: Text('${visible[i].split('://').first.toUpperCase()}  ·  ${_delayLabel(visible[i])}', style: const TextStyle(fontSize: 10, color: Colors.white54)),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(tooltip: 'کپی', icon: const Icon(Icons.copy_rounded, size: 17, color: Colors.white54), onPressed: () { Clipboard.setData(ClipboardData(text: visible[i])); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('کانفیگ کپی شد'), duration: Duration(seconds: 1))); }),
                IconButton(tooltip: 'حذف کانفیگ', icon: const Icon(Icons.delete_outline_rounded, size: 19, color: Colors.redAccent),
                  onPressed: () => _deleteConfig(title, visible[i], personal: personal)),
              ]),
            )),
          if (failed.isNotEmpty) ExpansionTile(tilePadding: EdgeInsets.zero, title: Text('سرورهای حذف‌شده از فهرست (${failed.length})', style: const TextStyle(fontSize: 12, color: Colors.orangeAccent)),
            children: [for (final link in failed) ListTile(dense: true, title: Text(label(link, 0), maxLines: 1, overflow: TextOverflow.ellipsis), trailing: TextButton(onPressed: testing ? null : () async {
              try {
                final p = V2ray.parseFromURL(link);
                final d = await v2ray.getServerDelay(
                  config: _runtimeConfig(p.getFullConfiguration()),
                  url: 'https://cp.cloudflare.com/generate_204',
                ).timeout(const Duration(seconds: 8));
                if (!mounted) return;
                setState(() {
                  delays[link] = d > 0 ? d : -1;
                  _testedAt[link] = DateTime.now();
                  if (d > 0) hiddenNodes.remove(link);
                });
                await _saveHiddenNodes();
                await _saveTestCache();
                if (d <= 0 && mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('این سرور هنوز پاسخ‌گو نیست')),
                  );
                }
              } catch (_) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('تست مجدد این سرور ناموفق بود')),
                );
              }
              }, child: const Text('دوباره تست')))],
          ),
        ],
      ),
    );
  }
}
), '');
    if (uri.scheme.toLowerCase() != 'https' || host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        host == 'localhost' || host.endsWith('.localhost') ||
        host.endsWith('.local') || host.endsWith('.lan') ||
        host.endsWith('.internal') || host.endsWith('.home.arpa')) {
      throw const FormatException('آدرس اشتراک باید HTTPS و دارای میزبان عمومی باشد');
    }
    final literal = InternetAddress.tryParse(host);
    final addresses = literal == null
        ? await InternetAddress.lookup(host).timeout(const Duration(seconds: 8))
        : <InternetAddress>[literal];
    if (addresses.isEmpty ||
        addresses.any((address) =>
            !NetworkConfig.isPublicInternetAddress(address.address))) {
      throw const FormatException('دسترسی به آدرس‌های محلی یا خصوصی مجاز نیست');
    }
  }

  Future<String> _fetchSubscriptionBody(Uri uri) async {
    final client = http.Client();
    try {
      var currentUri = uri;
      http.StreamedResponse response;
      for (var redirect = 0; ; redirect++) {
        await _validateSubscriptionUri(currentUri);
        final request = http.Request('GET', currentUri)
          ..followRedirects = false
          ..headers.addAll(const {
            'User-Agent': 'Click2Ray/1.0',
            'Accept': 'text/plain,*/*',
          });
        response = await client.send(request)
            .timeout(const Duration(seconds: 25));
        const redirectCodes = {301, 302, 303, 307, 308};
        if (!redirectCodes.contains(response.statusCode)) break;
        final location = response.headers['location'];
        await response.stream.drain<void>();
        if (location == null || location.trim().isEmpty || redirect >= 5) {
          throw const FormatException('تغییر مسیر اشتراک معتبر نیست یا بیش از حد مجاز است');
        }
        currentUri = currentUri.resolve(location);
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw FormatException('HTTP ${response.statusCode}');
      }
      if (response.contentLength != null &&
          response.contentLength! > ConfigText.maxSubscriptionBytes) {
        throw const FormatException('حجم اشتراک بیشتر از ۲ مگابایت است');
      }
      final deadline = DateTime.now().add(const Duration(seconds: 40));
      final bytes = <int>[];
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 25),
      )) {
        if (DateTime.now().isAfter(deadline)) {
          throw TimeoutException('دریافت اشتراک بیش از حد طول کشید');
        }
        if (bytes.length + chunk.length > ConfigText.maxSubscriptionBytes) {
          throw const FormatException('حجم اشتراک بیشتر از ۲ مگابایت است');
        }
        bytes.addAll(chunk);
      }
      return utf8.decode(bytes, allowMalformed: true);
    } finally {
      client.close();
    }
  }

  bool _isValidIpv4(String value) => NetworkConfig.isValidIpv4(value);

  Future<void> _exportBackup() async {
    final backup = <String, dynamic>{
      'format': 'click2ray-backup',
      'version': 1,
      'createdAt': DateTime.now().toIso8601String(),
      'subscriptionGroups': nodesByFeed,
      'personalGroups': personalGroups,
      'selectedConfig': selectedConfig,
      'hiddenNodes': hiddenNodes.toList(),
      'excludedApps': excludedApps.toList(),
      'bypassLan': bypassLan,
      'dnsMode': dnsMode,
      'customDns': customDns,
    };
    await Clipboard.setData(ClipboardData(text: const JsonEncoder.withIndent('  ').convert(backup)));
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('پشتیبان JSON کپی شد؛ آن را در یک فایل ذخیره کنید.')));
  }

  Future<void> _restoreBackup() async {
    final raw = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    try {
      final data = jsonDecode(raw);
      if (data is! Map || data['format'] != 'click2ray-backup' || data['version'] != 1) {
        throw const FormatException('قالب پشتیبان Click2Ray معتبر نیست');
      }
      final restoredFeeds = <String, List<String>>{};
      final sourceData = data['subscriptionGroups'];
      if (sourceData is Map) {
        for (final feed in feeds) {
          final values = sourceData[feed['name']];
          if (values is List) {
            restoredFeeds[feed['name']!] = values.whereType<String>()
                .where(_isValidConfig).toSet().toList();
          }
        }
      }
      final restoredPersonal = <String, List<String>>{};
      final personalData = data['personalGroups'];
      if (personalData is Map) {
        for (final entry in personalData.entries) {
          if (entry.value is List) {
            final valid = (entry.value as List).whereType<String>()
                .where(_isValidConfig).toSet().toList();
            if (entry.key.toString().trim().isNotEmpty && valid.isNotEmpty) {
              restoredPersonal[entry.key.toString()] = valid;
            }
          }
        }
      }
      final restoredApps = data['excludedApps'] is List
          ? (data['excludedApps'] as List).whereType<String>().toSet()
          : <String>{};
      final requestedSelected = data['selectedConfig'] is String ? data['selectedConfig'] as String : null;
      final restoredHidden = data['hiddenNodes'] is List ? (data['hiddenNodes'] as List).whereType<String>().toSet() : <String>{};
      final restoredDns = ['cloudflare', 'google', 'custom'].contains(data['dnsMode']) ? data['dnsMode'] as String : 'cloudflare';
      final requestedCustomDns = data['customDns'] is String ? data['customDns'] as String : '1.1.1.1';
      final restoredCustomDns = _isValidIpv4(requestedCustomDns) ? requestedCustomDns : '1.1.1.1';
      final restoredLan = data['bypassLan'] == true;
      final restoredAvailable = <String>{
        ...restoredFeeds.values.expand((items) => items),
        ...restoredPersonal.values.expand((items) => items),
      }.where((link) => !restoredHidden.contains(link)).toSet();
      final restoredSelected = requestedSelected != null && restoredAvailable.contains(requestedSelected)
          ? requestedSelected
          : restoredAvailable.isEmpty ? null : restoredAvailable.first;
      final prefs = await SharedPreferences.getInstance();
      await _writeSecureValue('click2ray_subscription_groups', jsonEncode(restoredFeeds));
      await _writeSecureValue('click2ray_personal_groups', jsonEncode(restoredPersonal));
      await prefs.setStringList('click2ray_excluded_apps', restoredApps.toList());
      await prefs.setBool('click2ray_bypass_lan', restoredLan);
      await prefs.setString('click2ray_dns_mode', restoredDns);
      await prefs.setString('click2ray_custom_dns', restoredCustomDns);
      await _writeSecureValue('click2ray_selected_config', restoredSelected ?? '');
      await _writeSecureValue('click2ray_hidden_nodes', jsonEncode(restoredHidden.toList()));
      if (!mounted) return;
      setState(() {
        nodesByFeed = restoredFeeds;
        personalGroups..clear()..addAll(restoredPersonal);
        excludedApps = restoredApps;
        bypassLan = restoredLan;
        dnsMode = restoredDns;
        customDns = restoredCustomDns;
        selectedConfig = restoredSelected;
        hiddenNodes..clear()..addAll(restoredHidden);
        delays.clear();
        _testedAt.clear();
      });
      await _saveTestCache();
      await _saveAllConfigs();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('پشتیبان بازیابی شد؛ برای بررسی سرورها «تست همه» را اجرا کنید.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('بازیابی انجام نشد: $e')));
    }
  }

  Future<void> _showBackupOptions() async {
    await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('پشتیبان‌گیری و بازیابی'),
      content: const Text('پشتیبان شامل کانفیگ‌ها، گروه‌ها، سرور انتخاب‌شده، برنامه‌های مستثنا و تنظیمات شبکه است.'),
      actions: [
        TextButton(onPressed: () { Navigator.pop(ctx); _restoreBackup(); }, child: const Text('بازیابی از حافظه کپی')),
        FilledButton(onPressed: () { Navigator.pop(ctx); _exportBackup(); }, child: const Text('کپی پشتیبان')),
      ],
    ));
  }

  Future<void> _showNetworkSettings() async {
    var lan = bypassLan;
    var dns = dnsMode;
    final custom = TextEditingController(text: customDns);
    final ok = await showDialog<bool>(context: context, builder: (ctx) =>
      StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
        title: const Text('تنظیمات شبکه'),
        content: SizedBox(width: 420, child: Column(mainAxisSize: MainAxisSize.min, children: [
          SwitchListTile(contentPadding: EdgeInsets.zero, value: lan,
            title: const Text('مستثنا کردن شبکه محلی از VPN'),
            subtitle: const Text('دسترسی مستقیم به مودم و دستگاه‌های شبکه داخلی'),
            onChanged: (v) => refresh(() => lan = v)),
          const Divider(),
          DropdownButtonFormField<String>(value: dns, isExpanded: true,
            decoration: const InputDecoration(labelText: 'DNS', border: OutlineInputBorder()),
            items: const [
              DropdownMenuItem(value: 'cloudflare', child: Text('Cloudflare · 1.1.1.1')),
              DropdownMenuItem(value: 'google', child: Text('Google · 8.8.8.8')),
              DropdownMenuItem(value: 'custom', child: Text('DNS دلخواه')),
            ],
            onChanged: (v) => refresh(() => dns = v ?? 'cloudflare')),
          if (dns == 'custom') ...[
            const SizedBox(height: 10),
            TextField(controller: custom, decoration: const InputDecoration(labelText: 'IPv4 DNS', border: OutlineInputBorder())),
          ],
          const SizedBox(height: 8),
          const Text('DNS در پیکربندی Xray اعمال می‌شود و عبور LAN از مسیرهای VPN مستثنا می‌شود.', style: TextStyle(fontSize: 11, color: Colors.white60)),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ذخیره')),
        ],
      )));
    if (ok != true) return;
    final address = custom.text.trim();
    if (dns == 'custom' && !_isValidIpv4(address)) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('آدرس IPv4 معتبر وارد کنید')));
      return;
    }
    if (!mounted) return;
    setState(() {
      bypassLan = lan;
      dnsMode = dns;
      if (dns == 'custom') customDns = address;
    });
    await _saveNetworkSettings();
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تنظیمات ذخیره شد؛ در اتصال بعدی اعمال می‌شود')));
  }

  Future<void> _loadExcludedApps() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList('click2ray_excluded_apps') ?? <String>[];
    if (mounted) setState(() => excludedApps = saved.toSet());
  }

  Future<void> _showAppExclusions() async {
    if (appsLoading) return;
    if (installedApps.isEmpty) {
      setState(() => appsLoading = true);
      try {
        final apps = await InstalledApps.getInstalledApps(
          excludeSystemApps: false,
          excludeNonLaunchableApps: true,
          withIcon: false,
          detectPlatformType: false,
        );
        apps.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        if (mounted) setState(() => installedApps = apps);
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('دریافت فهرست برنامه‌ها ناموفق بود: $e')),
        );
      } finally {
        if (mounted) setState(() => appsLoading = false);
      }
    }
    if (!mounted) return;
    final draft = Set<String>.from(excludedApps);
    final result = await showDialog<Set<String>>(
      context: context,
      builder: (ctx) {
        String query = '';
        return StatefulBuilder(builder: (ctx, refreshDialog) {
          final filtered = installedApps.where((app) {
            final q = query.trim().toLowerCase();
            return q.isEmpty || app.name.toLowerCase().contains(q) ||
                app.packageName.toLowerCase().contains(q);
          }).toList();
          return AlertDialog(
            title: const Text('استثنا از تونل VPN'),
            content: SizedBox(
              width: 440,
              height: 520,
              child: Column(children: [
                const Text(
                  'همه برنامه‌ها از VPN عبور می‌کنند؛ برنامه‌های علامت‌خورده از VPN مستثنا هستند و از اینترنت مستقیم استفاده می‌کنند.',
                  style: TextStyle(fontSize: 12, color: Colors.white70),
                ),
                const SizedBox(height: 12),
                TextField(
                  onChanged: (v) => refreshDialog(() => query = v),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search_rounded),
                    hintText: 'جست‌وجوی نام یا شناسه برنامه',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text('انتخاب‌شده: ${draft.length}', style: const TextStyle(fontSize: 12, color: Colors.white70)),
                ),
                const SizedBox(height: 4),
                Expanded(
                  child: filtered.isEmpty
                    ? const Center(child: Text('برنامه‌ای پیدا نشد'))
                    : ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (_, i) {
                          final app = filtered[i];
                          return CheckboxListTile(
                            dense: true,
                            value: draft.contains(app.packageName),
                            title: Text(app.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(app.packageName, maxLines: 1, overflow: TextOverflow.ellipsis),
                            onChanged: (value) => refreshDialog(() {
                              if (value == true) {
                                draft.add(app.packageName);
                              } else {
                                draft.remove(app.packageName);
                              }
                            }),
                          );
                        },
                      ),
                ),
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('انصراف')),
              TextButton(onPressed: () => refreshDialog(() => draft.clear()), child: const Text('پاک‌کردن انتخاب‌ها')),
              FilledButton(onPressed: () => Navigator.pop(ctx, draft), child: const Text('ذخیره')),
            ],
          );
        });
      },
    );
    if (result == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('click2ray_excluded_apps', result.toList()..sort());
    if (!mounted) return;
    setState(() => excludedApps = result);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('${excludedApps.length} برنامه برای عبور مستقیم انتخاب شد. این تغییر در اتصال بعدی اعمال می‌شود.'),
    ));
  }

  bool _hasFreshTest(String link) {
    final testedAt = _testedAt[link];
    if (testedAt == null) return false;
    final age = DateTime.now().difference(testedAt);
    return !age.isNegative && age <= const Duration(minutes: 10);
  }

  String _delayLabel(String link) {
    final delay = delays[link];
    if (delay == null) return 'در انتظار تست';
    if (!_hasFreshTest(link)) return 'نیاز به تست مجدد';
    return delay > 0 ? '$delay ms' : 'پاسخ‌گو نیست';
  }

  List<String> _healthyServersBySpeed() {
    final all = <String>{...nodesByFeed.values.expand((items) => items), ...personalGroups.values.expand((items) => items)}
        .where((link) => !hiddenNodes.contains(link));
    final healthy = all.where((link) => (delays[link] ?? -1) > 0 && _hasFreshTest(link)).toList();
    healthy.sort((a, b) => delays[a]!.compareTo(delays[b]!));
    return healthy;
  }

  Future<void> connectToBestServer() async {
    await _startupLoad;
    if (!mounted || connected || connectionBusy || connectionPending || testing || failoverInProgress) return;
    if (!engineReady) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('موتور اتصال هنوز آماده نشده است.')),
      );
      return;
    }
    var ranked = _healthyServersBySpeed();
    if (ranked.isEmpty) {
      await testAllConfigs(force: true);
      if (!mounted) return;
      ranked = _healthyServersBySpeed();
    }
    if (ranked.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('در تست سریع سرور پاسخ‌گو پیدا نشد؛ «تست کامل» را اجرا کنید.')),
      );
      return;
    }
    final originalSelection = selectedConfig;
    final originalPrevious = previousConfig;
    final candidates = ranked.take(3).toList();
    setState(() => failoverInProgress = true);
    try {
    for (var index = 0; index < candidates.length; index++) {
      if (!mounted) return;
      final candidate = candidates[index];
      setState(() {
        selectedConfig = candidate;
        connectionInfo = 'تلاش ${index + 1} از ${candidates.length} · سرور با تأخیر ${delays[candidate]} ms';
      });
      await _saveAllConfigs();
      await toggleConnection(fromFailover: true);
      if (!mounted) return;
      if (connectionInfo == 'مجوز VPN داده نشد') break;
      final connectedInTime = await _waitForConnectionConfirmation();
      if (connectedInTime) {
        if (originalSelection != null && originalSelection != candidate) {
          previousConfig = originalSelection;
          await _saveAllConfigs();
        }
        return;
      }
      _connectionAttempt++;
      try {
        await v2ray.stopV2Ray().timeout(const Duration(seconds: 8));
      } catch (_) {}
      if (!mounted) return;
      if (index < candidates.length - 1) {
        setState(() {
          connected = false;
          connectionPending = false;
          connectionBusy = false;
          connectionInfo = 'این سرور اتصال را تأیید نکرد؛ سرور بعدی آزمایش می‌شود…';
        });
      }
    }
    if (!mounted) return;
    setState(() {
      selectedConfig = originalSelection;
      previousConfig = originalPrevious;
      connected = false;
      connectionPending = false;
      connectionBusy = false;
      if (connectionInfo != 'مجوز VPN داده نشد') {
        connectionInfo = 'اتصال به سه سرور برتر ناموفق بود؛ تست کامل سرورها را اجرا کنید.';
      }
    });
    await _saveAllConfigs();
    if (connectionInfo != 'مجوز VPN داده نشد') {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('سه سرور سریع اول متصل نشدند؛ می‌توانید تست کامل را اجرا کنید.'),
      ));
    }
    } finally {
      if (mounted) setState(() => failoverInProgress = false);
    }
  }

  Future<bool> _waitForConnectionConfirmation() async {
    final startedAt = DateTime.now();
    final deadline = startedAt.add(const Duration(seconds: 16));
    while (mounted && DateTime.now().isBefore(deadline)) {
      if (connected) return true;
      if (connectionInfo == 'مجوز VPN داده نشد' ||
          connectionInfo.startsWith('خطا در اتصال:')) {
        return false;
      }
      if (!connectionPending && !connectionBusy &&
          DateTime.now().difference(startedAt) >= const Duration(seconds: 5)) {
        return false;
      }
      await Future.delayed(const Duration(milliseconds: 250));
    }
    return mounted && connected;
  }

  Future<void> restorePreviousServer() async {
    await _startupLoad;
    if (!mounted || connected || connectionBusy || connectionPending || previousConfig == null) return;
    final all = <String>{...nodesByFeed.values.expand((items) => items), ...personalGroups.values.expand((items) => items)}
        .where((link) => !hiddenNodes.contains(link));
    if (!all.contains(previousConfig)) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('سرور قبلی دیگر در فهرست موجود نیست.')));
      return;
    }
    final current = selectedConfig;
    setState(() {
      selectedConfig = previousConfig;
      previousConfig = current;
      connectionInfo = 'سرور قبلی بازیابی شد';
    });
    await _saveAllConfigs();
  }

  Future<void> toggleConnection({bool fromFailover = false}) async {
    await _startupLoad;
    if (!mounted || connectionBusy || connectionPending ||
        (failoverInProgress && !fromFailover)) return;
    if (connected) {
      _userRequestedDisconnect = true;
      _connectionAttempt++;
      setState(() {
        connectionBusy = true;
        connectionPending = false;
        connectionInfo = 'در حال قطع اتصال…';
      });
      var stopped = false;
      try {
        await v2ray.stopV2Ray().timeout(const Duration(seconds: 12));
        stopped = true;
      } on TimeoutException {
        if (mounted) setState(() => connectionInfo = 'پاسخ موتور برای قطع اتصال دیر شد؛ وضعیت را بررسی کنید');
      } catch (e) {
        if (mounted) setState(() => connectionInfo = 'خطا در قطع اتصال: $e');
      } finally {
        if (mounted) setState(() {
          if (stopped) connected = false;
          connectionBusy = false;
          if (stopped) connectionInfo = 'اتصال قطع شد';
        });
      }
      return;
    }
    final link = selectedConfig;
    if (link == null || hiddenNodes.contains(link)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ابتدا یک کانفیگ معتبر و قابل‌نمایش انتخاب کنید')));
      return;
    }
    setState(() {
      connectionBusy = true;
      connectionPending = false;
      connectionInfo = 'در حال برقراری اتصال…';
    });
    try {
      final parser = V2ray.parseFromURL(link);
      _userRequestedDisconnect = false;
      final permission = await v2ray.requestPermission().timeout(const Duration(seconds: 20));
      if (!permission) {
        _userRequestedDisconnect = true;
        if (mounted) setState(() => connectionInfo = 'مجوز VPN داده نشد');
        return;
      }
      final attempt = ++_connectionAttempt;
      if (mounted) setState(() => connectionPending = true);
      await v2ray.startV2Ray(
        remark: parser.remark.isEmpty ? 'Click2Ray' : parser.remark,
        config: _runtimeConfig(parser.getFullConfiguration()),
        blockedApps: excludedApps.toList(),
        // The plugin's documented subnet list includes public routes and
        // leaves private LAN ranges outside the VPN tunnel.
        bypassSubnets: bypassLan ? _bypassLanSubnets : null,
        proxyOnly: false,
      ).timeout(const Duration(seconds: 25));
      if (mounted) setState(() => connectionInfo = 'درخواست اتصال ارسال شد؛ در انتظار وضعیت موتور…');
      Future.delayed(const Duration(seconds: 20), () async {
        if (!mounted || attempt != _connectionAttempt || connected || !connectionPending) return;
        // A missing status callback must not leave a possibly-started native
        // VPN service running while the UI permits another start attempt.
        try {
          await v2ray.stopV2Ray().timeout(const Duration(seconds: 8));
        } catch (_) {
          // The service may already have stopped; still release this attempt.
        }
        if (!mounted || attempt != _connectionAttempt || connected || !connectionPending) return;
        setState(() {
          connectionPending = false;
          connectionBusy = false;
          connectionInfo = 'موتور اتصال را تأیید نکرد؛ تلاش ناموفق پاک‌سازی شد. دوباره تلاش کنید.';
        });
      });
    } on TimeoutException {
      // A stalled platform-channel call must not leave the UI permanently busy.
      // Ask the native service to stop in case startup partially succeeded.
      try {
        await v2ray.stopV2Ray().timeout(const Duration(seconds: 8));
      } catch (_) {}
      if (mounted) setState(() {
        connected = false;
        connectionPending = false;
        connectionInfo = 'راه‌اندازی موتور بیش از حد طول کشید؛ اتصال لغو شد';
      });
    } catch (e) {
      if (mounted) setState(() {
        connected = false;
        connectionPending = false;
        connectionInfo = 'خطا در اتصال: $e';
      });
    } finally {
      if (mounted && !connectionPending) {
        setState(() => connectionBusy = false);
      }
    }
  }

  // کشور فقط از نام سرور/remark تشخیص داده می‌شود؛ از جست‌وجوی کد کشور در IP/UUID اجتناب می‌کنیم.
  String? _allowedCountry(String link) {
    final parts = <String>[];
    final uri = Uri.tryParse(link);
    if (uri?.fragment.isNotEmpty == true) {
      try { parts.add(Uri.decodeComponent(uri!.fragment)); } catch (_) { parts.add(uri!.fragment); }
    }
    if (link.toLowerCase().startsWith('vmess://')) {
      try {
        final raw = link.substring(8).split('#').first
            .replaceAll('-', '+').replaceAll('_', '/');
        final decoded = utf8.decode(base64.decode(base64.normalize(raw)), allowMalformed: true);
        final data = jsonDecode(decoded);
        if (data is Map && data['ps'] != null) parts.add(data['ps'].toString());
      } catch (_) {}
    }
    final value = parts.join(' ').toLowerCase();
    final checks = <String, List<RegExp>>{
      'آلمان': [RegExp(r'🇩🇪'), RegExp(r'(^|[^a-z])(germany|deutschland)([^a-z]|$)')],
      'فرانسه': [RegExp(r'🇫🇷'), RegExp(r'(^|[^a-z])france([^a-z]|$)')],
      'انگلیس': [RegExp(r'🇬🇧'), RegExp(r'(^|[^a-z])(united kingdom|great britain|britain|england)([^a-z]|$)')],
      'آمریکا': [RegExp(r'🇺🇸'), RegExp(r'(^|[^a-z])(united states|usa|america)([^a-z]|$)')],
      'سوئد': [RegExp(r'🇸🇪'), RegExp(r'(^|[^a-z])(sweden|sverige)([^a-z]|$)')],
      'هلند': [RegExp(r'🇳🇱'), RegExp(r'(^|[^a-z])(netherlands|holland)([^a-z]|$)')],
      'ترکیه': [RegExp(r'🇹🇷'), RegExp(r'(^|[^a-z])(turkey|türkiye)([^a-z]|$)')],
      'کانادا': [RegExp(r'🇨🇦'), RegExp(r'(^|[^a-z])canada([^a-z]|$)')],
      'سوئیس': [RegExp(r'🇨🇭'), RegExp(r'(^|[^a-z])(switzerland|swiss)([^a-z]|$)')],
      'ایتالیا': [RegExp(r'🇮🇹'), RegExp(r'(^|[^a-z])italy([^a-z]|$)')],
      'اسپانیا': [RegExp(r'🇪🇸'), RegExp(r'(^|[^a-z])spain([^a-z]|$)')],
      'لهستان': [RegExp(r'🇵🇱'), RegExp(r'(^|[^a-z])poland([^a-z]|$)')],
      'فنلاند': [RegExp(r'🇫🇮'), RegExp(r'(^|[^a-z])finland([^a-z]|$)')],
      'نروژ': [RegExp(r'🇳🇴'), RegExp(r'(^|[^a-z])norway([^a-z]|$)')],
      'ژاپن': [RegExp(r'🇯🇵'), RegExp(r'(^|[^a-z])japan([^a-z]|$)')],
      'سنگاپور': [RegExp(r'🇸🇬'), RegExp(r'(^|[^a-z])singapore([^a-z]|$)')],
      'روسیه': [RegExp(r'🇷🇺'), RegExp(r'(^|[^a-z])russia([^a-z]|$)')],
      'اوکراین': [RegExp(r'🇺🇦'), RegExp(r'(^|[^a-z])ukraine([^a-z]|$)')],
      'اتریش': [RegExp(r'🇦🇹'), RegExp(r'(^|[^a-z])austria([^a-z]|$)')],
      'بلژیک': [RegExp(r'🇧🇪'), RegExp(r'(^|[^a-z])belgium([^a-z]|$)')],
      'چک': [RegExp(r'🇨🇿'), RegExp(r'(^|[^a-z])(czech|czechia)([^a-z]|$)')],
      'رومانی': [RegExp(r'🇷🇴'), RegExp(r'(^|[^a-z])romania([^a-z]|$)')],
      'هند': [RegExp(r'🇮🇳'), RegExp(r'(^|[^a-z])india([^a-z]|$)')],
      'امارات': [RegExp(r'🇦🇪'), RegExp(r'(^|[^a-z])(uae|united arab emirates)([^a-z]|$)')],
      'هنگ‌کنگ': [RegExp(r'🇭🇰'), RegExp(r'(^|[^a-z])hong kong([^a-z]|$)')],
      'کره جنوبی': [RegExp(r'🇰🇷'), RegExp(r'(^|[^a-z])(south korea|korea)([^a-z]|$)')],
    };
    for (final entry in checks.entries) {
      if (entry.value.any((pattern) => pattern.hasMatch(value))) return entry.key;
    }
    return null;
  }

  Future<void> importFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final raw = data?.text ?? '';
    final parsed = ConfigText.extractLinks(raw)
      .where(_isValidConfig).toList();
    if (parsed.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('کانفیگ معتبری در حافظه کپی پیدا نشد')));
      return;
    }
    const group = 'کانفیگ‌های واردشده';
    setState(() {
      personalGroups.putIfAbsent(group, () => []);
      for (final link in parsed) {
        if (!personalGroups[group]!.contains(link)) personalGroups[group]!.add(link);
      }
    });
    await _savePersonalConfigs();
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${parsed.length} کانفیگ وارد شد')));
  }

  Future<void> refreshFeeds() async {
    await _startupLoad;
    if (!mounted || loading) return;
    setState(() { loading = true; info = 'در حال دریافت اشتراک‌ها…'; });
    final grouped = <String, List<String>>{ for (final feed in feeds) feed['name']!: List<String>.from(nodesByFeed[feed['name']!] ?? const <String>[]) };
    final errors = <String>[];
    await Future.wait(feeds.map((feed) async {
      try {
        final text = ConfigText.decodeSubscription(
          await _fetchSubscriptionBody(Uri.parse(feed['url']!)),
        );
        final sourceNodes = ConfigText.extractLinks(text)
            .where(_isValidConfig).toSet();
        if (sourceNodes.isEmpty) {
          errors.add('${feed['name']}: کانفیگ معتبری در پاسخ پیدا نشد؛ داده قبلی حفظ شد');
          return;
        }
        grouped[feed['name']!] = sourceNodes.toList();
      } catch (e) {
        errors.add('${feed['name']}: دریافت ناموفق (اتصال، مهلت پاسخ یا قالب اشتراک)');
      }
    }));
    if (!mounted) return;
    // Keep deleted feed entries hidden even if a source temporarily removes
    // them and later republishes the same share link.
    try {
      await _saveHiddenNodes();
    } catch (_) {
      errors.add('ذخیره فهرست کانفیگ‌های حذف‌شده ناموفق بود');
    }
    final activeLinks = <String>{
      ...grouped.values.expand((items) => items),
      ...personalGroups.values.expand((items) => items),
    }.difference(hiddenNodes);
    delays.removeWhere((link, _) => !activeLinks.contains(link));
    _testedAt.removeWhere((link, _) => !activeLinks.contains(link));
    setState(() {
      nodesByFeed = grouped;
      loading = false;
      final available = <String>{...grouped.values.expand((e) => e), ...personalGroups.values.expand((e) => e)}
          .where((link) => !hiddenNodes.contains(link)).toSet();
      if (selectedConfig == null || !available.contains(selectedConfig)) {
        selectedConfig = available.isEmpty ? null : available.first;
      }
      if (previousConfig != null && !available.contains(previousConfig)) previousConfig = null;
      final total = grouped.values.fold<int>(0, (sum, list) => sum + list.length);
      info = total == 0 ? 'هیچ کانفیگی دریافت نشد' : '$total کانفیگ از ${grouped.length} منبع دریافت شد';
      if (errors.isNotEmpty) info += ' · ${errors.length} منبع ناموفق';
    });
    await _saveAllConfigs();
    await _saveTestCache();
    if (mounted && errors.isNotEmpty) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${errors.length} منبع ناموفق بود؛ داده قبلی حفظ شد.')));
  }

  int get totalNodes => <String>{...nodesByFeed.values.expand((list) => list), ...personalGroups.values.expand((list) => list)}.length;
  int get healthyNodes => <String>{...nodesByFeed.values.expand((list) => list), ...personalGroups.values.expand((list) => list)}
      .where((link) => !hiddenNodes.contains(link) && (delays[link] ?? -1) > 0 && _hasFreshTest(link)).length;

  Future<void> testAllConfigs({bool fullScan = false, bool force = false}) async {
    await _startupLoad;
    if (!mounted || testing || !engineReady || connectionBusy || connectionPending) return;
    final groups = <List<String>>[
      ...nodesByFeed.values,
      ...personalGroups.values,
    ];
    final interleaved = <String>[];
    for (var index = 0; groups.any((group) => index < group.length); index++) {
      for (final group in groups) {
        if (index < group.length && !hiddenNodes.contains(group[index])) {
          interleaved.add(group[index]);
        }
      }
    }
    final all = interleaved.toSet().toList();
    if (all.isEmpty) return;
    final now = DateTime.now();
    final pending = (fullScan || force)
        ? all
        : all.where((link) {
            final at = _testedAt[link];
            if (at == null) return true;
            final age = now.difference(at);
            return age.isNegative ||
                ((delays[link] ?? -1) > 0
                    ? age > const Duration(minutes: 10)
                    : age > const Duration(minutes: 2));
          }).toList();
    if (pending.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('نتایج تست هنوز تازه هستند.')));
      return;
    }
    final queue = fullScan ? pending : pending.take(6).toList();
    cancelTesting = false;
    setState(() { testing = true; testedCount = 0; testTotalCount = queue.length; info = fullScan ? 'آزمایش کامل سرورها…' : 'آزمایش سریع ۶ سرور…'; });
    const concurrency = 3;
    for (var offset = 0; offset < queue.length; offset += concurrency) {
      if (cancelTesting || !mounted) break;
      final batch = queue.skip(offset).take(concurrency).toList();
      await Future.wait(batch.map((link) async {
        try {
          final p = V2ray.parseFromURL(link);
          final d = await v2ray.getServerDelay(
            config: _runtimeConfig(p.getFullConfiguration()),
            url: 'https://cp.cloudflare.com/generate_204',
          ).timeout(const Duration(seconds: 4));
          if (!mounted) return;
          setState(() { delays[link] = d > 0 ? d : -1; _testedAt[link] = DateTime.now(); });
        } catch (_) {
          if (!mounted) return;
          setState(() { delays[link] = -1; _testedAt[link] = DateTime.now(); });
        }
      }));
      if (!mounted) return;
      setState(() { testedCount = (offset + batch.length).clamp(0, queue.length).toInt(); info = 'در حال تست · $testedCount از ${queue.length}'; });
    }
    if (!mounted) return;
    setState(() {
      testing = false;
      final healthy = queue.where((link) => (delays[link] ?? -1) > 0).length;
      final remaining = pending.length - queue.length;
      info = cancelTesting ? 'آزمایش متوقف شد · $testedCount از ${queue.length}' : 'تست پایان یافت · $healthy سرور پاسخ‌گو؛ ${fullScan ? 'بررسی کامل' : '$remaining سرور در نوبت تست کامل'}';
    });
    await _saveTestCache();
    await _saveAllConfigs();
  }
  List<String> sortedVisible(List<String> list) {
    final q = searchQuery.trim().toLowerCase();
    final result = list.where((e) => !hiddenNodes.contains(e) && (q.isEmpty || label(e, 0).toLowerCase().contains(q) || e.toLowerCase().contains(q) || (_allowedCountry(e) ?? '').contains(q))).toList();
    result.sort((a, b) {
      final x = _hasFreshTest(a) ? delays[a] ?? -1 : -1;
      final y = _hasFreshTest(b) ? delays[b] ?? -1 : -1;
      final rx = x > 0 ? x : 2000000;
      final ry = y > 0 ? y : 2000000;
      return rx.compareTo(ry);
    });
    return result;
  }

  String label(String uri, int index) {
    final u = Uri.tryParse(uri);
    final protocol = uri.split('://').first.toUpperCase();
    final host = u?.host ?? 'Server';
    final tag = u?.fragment;
    final country = _allowedCountry(uri) ?? '';
    var decodedTag = tag ?? '';
    if (tag != null && tag.isNotEmpty) {
      try { decodedTag = Uri.decodeComponent(tag); } catch (_) {}
    }
    final name = decodedTag.isNotEmpty ? decodedTag : '$protocol · $host · ${index + 1}';
    return country.isEmpty ? name : '$country · $name';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Row(children: [
        Container(width: 36, height: 36, decoration: BoxDecoration(color: const Color(0xFF21B6D7).withOpacity(.14), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.bolt_rounded, color: Color(0xFF48D8F0), size: 23)),
        const SizedBox(width: 10),
        const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Click2Ray', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
          Text('اتصال امن و مدیریت سرورها', style: TextStyle(fontSize: 10, color: Colors.white54)),
        ]),
      ]),
      actions: [
        IconButton(tooltip: 'وارد کردن از حافظه کپی', onPressed: importFromClipboard, icon: const Icon(Icons.content_paste_rounded)),
        IconButton(tooltip: 'تست سرورها', onPressed: testing ? null : testAllConfigs, icon: const Icon(Icons.speed_rounded)),
        IconButton(tooltip: 'به‌روزرسانی اشتراک‌ها', onPressed: loading ? null : refreshFeeds, icon: const Icon(Icons.sync_rounded)),
      ],
    ),
    drawer: Drawer(backgroundColor: const Color(0xFF0D1B29), child: SafeArea(child: ListView(padding: EdgeInsets.zero, children: [
      Padding(padding: const EdgeInsets.fromLTRB(20, 26, 20, 20), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(width: 54, height: 54, decoration: BoxDecoration(color: const Color(0xFF21B6D7).withOpacity(.14), borderRadius: BorderRadius.circular(18)), child: const Icon(Icons.bolt_rounded, color: Color(0xFF48D8F0), size: 34)),
        const SizedBox(height: 12),
        const Text('Click2Ray', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
        const Text('مدیریت اتصال و سرورها', style: TextStyle(color: Colors.white60, fontSize: 12)),
        const SizedBox(height: 10),
        Text('Xray $coreVersion', style: const TextStyle(color: Colors.white38, fontSize: 11)),
      ])),
      const Divider(height: 1),
      ListTile(leading: const Icon(Icons.home_rounded), title: const Text('صفحه اصلی'), onTap: () => Navigator.pop(context)),
      ListTile(leading: const Icon(Icons.tune_rounded), title: const Text('تنظیمات شبکه'), subtitle: Text('DNS: $activeDns'), onTap: () { Navigator.pop(context); _showNetworkSettings(); }),
      ListTile(leading: const Icon(Icons.route_rounded), title: const Text('مسیریابی'), subtitle: const Text('DNS و عبور شبکه محلی'), onTap: () { Navigator.pop(context); _showNetworkSettings(); }),
      ListTile(leading: const Icon(Icons.apps_rounded), title: const Text('تونل برنامه‌ها'), subtitle: Text('${excludedApps.length} برنامه مستثنا از VPN'), onTap: () { Navigator.pop(context); _showAppExclusions(); }),
      ListTile(leading: const Icon(Icons.monitor_heart_rounded), title: const Text('گزارش و اطلاعات موتور'), subtitle: Text('Xray $coreVersion'), onTap: () { Navigator.pop(context); _showEngineDiagnostics(); }),
      ListTile(leading: const Icon(Icons.backup_rounded), title: const Text('پشتیبان‌گیری و بازیابی'), onTap: () { Navigator.pop(context); _showBackupOptions(); }),
    ]))),
    body: SafeArea(child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 18), children: [
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF123B53), Color(0xFF0D2639), Color(0xFF0C1C2B)]),
          border: Border.all(color: const Color(0xFF24516A)),
          boxShadow: const [BoxShadow(color: Color(0x3310A9D0), blurRadius: 22, offset: Offset(0, 8))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 44, height: 44, decoration: BoxDecoration(color: const Color(0xFF20B9D8).withOpacity(.16), borderRadius: BorderRadius.circular(15)), child: Icon(connected ? Icons.shield_rounded : Icons.shield_outlined, color: connected ? const Color(0xFF54E0B0) : const Color(0xFF53D5F2), size: 27)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(connected ? 'اتصال برقرار است' : connectionBusy ? 'در حال اتصال…' : 'آماده اتصال', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: connected ? const Color(0xFF6CE3B5) : Colors.white)),
              const SizedBox(height: 3),
              Text(connectionInfo, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white60, fontSize: 11)),
            ])),
            Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), decoration: BoxDecoration(color: (connected ? const Color(0xFF37C994) : const Color(0xFF8A9AAA)).withOpacity(.13), borderRadius: BorderRadius.circular(20)), child: Text(connected ? 'ONLINE' : 'OFFLINE', style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: .6))),
          ]),
          const SizedBox(height: 16),
          Container(width: double.infinity, padding: const EdgeInsets.all(13), decoration: BoxDecoration(color: Colors.black.withOpacity(.16), borderRadius: BorderRadius.circular(17)), child: Row(children: [
            const Icon(Icons.dns_rounded, color: Color(0xFF59CDE8), size: 20),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('سرور انتخاب‌شده', style: TextStyle(fontSize: 10, color: Colors.white54)),
              const SizedBox(height: 3),
              Text(selectedConfig == null ? 'هنوز سروری انتخاب نشده' : label(selectedConfig!, 0), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            ])),
            if (selectedConfig != null && (delays[selectedConfig!] ?? -1) > 0) Text('${delays[selectedConfig!]} ms', style: const TextStyle(color: Color(0xFF70DDB8), fontWeight: FontWeight.w800, fontSize: 11)),
          ])),
          const SizedBox(height: 13),
          SizedBox(width: double.infinity, height: 50, child: FilledButton.icon(
            onPressed: engineReady && !connectionBusy && !connectionPending && !failoverInProgress ? toggleConnection : null,
            icon: connectionBusy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(connected ? Icons.stop_circle_rounded : Icons.power_settings_new_rounded),
            label: Text(connectionBusy ? 'لطفاً صبر کنید' : connected ? 'قطع اتصال' : 'اتصال به VPN', style: const TextStyle(fontWeight: FontWeight.w800)),
            style: FilledButton.styleFrom(backgroundColor: connected ? const Color(0xFFB63D50) : const Color(0xFF087FAE), disabledBackgroundColor: Colors.white12, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))),
          )),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: OutlinedButton.icon(
              onPressed: !connected && !connectionBusy && !connectionPending && !testing && !failoverInProgress ? connectToBestServer : null,
              icon: const Icon(Icons.auto_awesome_rounded, size: 17),
              label: const Text('اتصال به بهترین سرور'),
            )),
            if (previousConfig != null) ...[
              const SizedBox(width: 8),
              IconButton(tooltip: 'بازگشت به سرور قبلی', onPressed: !connected && !connectionBusy ? restorePreviousServer : null, icon: const Icon(Icons.history_rounded)),
            ],
          ]),
          const SizedBox(height: 10),
          Row(children: [
            const Icon(Icons.memory_rounded, size: 14, color: Colors.white38),
            const SizedBox(width: 6),
            Text('موتور Xray · $coreVersion', style: const TextStyle(fontSize: 10, color: Colors.white54)),
            const Spacer(),
            if (!engineReady) const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.5)),
          ]),
          if (testing) ...[
            const SizedBox(height: 12),
            ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: testTotalCount == 0 ? null : testedCount / testTotalCount, minHeight: 5)),
            const SizedBox(height: 5),
            Text('آزمایش $testedCount از $testTotalCount سرور', style: const TextStyle(fontSize: 10, color: Colors.white60)),
          ],
        ]),
      ),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(child: _summaryTile('همه سرورها', '$totalNodes', Icons.dns_rounded)),
        const SizedBox(width: 9),
        Expanded(child: _summaryTile('سرورهای سالم', '$healthyNodes', Icons.check_circle_outline_rounded, tint: const Color(0xFF48D597))),
        const SizedBox(width: 9),
        Expanded(child: _summaryTile('گروه‌ها', '${feeds.length + personalGroups.length}', Icons.folder_copy_outlined, tint: const Color(0xFFF0B967))),
      ]),
      const SizedBox(height: 20),
      Row(children: [
        const Expanded(child: Text('سرورها و اشتراک‌ها', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900))),
        TextButton.icon(onPressed: testing ? () => setState(() => cancelTesting = true) : () => testAllConfigs(), icon: Icon(testing ? Icons.stop_circle_outlined : Icons.speed_rounded, size: 18), label: Text(testing ? 'توقف تست' : 'تست سریع')),
        if (!testing) TextButton(onPressed: () => testAllConfigs(fullScan: true), child: const Text('تست کامل')),
      ]),
      TextField(onChanged: (value) => setState(() => searchQuery = value), decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'جست‌وجوی سرور، کشور یا پروتکل', contentPadding: EdgeInsets.symmetric(vertical: 12))),
      const SizedBox(height: 10),
      if (loading) const LinearProgressIndicator(minHeight: 2),
      for (final feed in feeds) _sourceCard(title: feed['name']!, icon: Icons.cloud_download_rounded, nodes: nodesByFeed[feed['name']!] ?? const <String>[], color: const Color(0xFF45BCEB)),
      for (final entry in personalGroups.entries) _sourceCard(title: entry.key, icon: Icons.folder_special_rounded, nodes: entry.value, color: const Color(0xFF48D597), personal: true),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: OutlinedButton.icon(onPressed: addPersonalConfigs, icon: const Icon(Icons.add_rounded), label: const Text('افزودن دستی'))),
        const SizedBox(width: 8),
        Expanded(child: OutlinedButton.icon(onPressed: scanQrAndImport, icon: const Icon(Icons.qr_code_scanner_rounded), label: const Text('افزودن با QR'))),
      ]),
      const SizedBox(height: 18),
      const Center(child: Text('Click2Ray · کافی‌نت کلیک', style: TextStyle(color: Colors.white38, fontSize: 10, fontWeight: FontWeight.w600))),
    ])),
    bottomNavigationBar: null,
  );

  Widget _summaryTile(String title, String value, IconData icon, {Color tint = const Color(0xFF55C8F1)}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
    decoration: BoxDecoration(color: const Color(0xFF102536), borderRadius: BorderRadius.circular(17), border: Border.all(color: Colors.white10)),
    child: Column(children: [Icon(icon, color: tint, size: 19), const SizedBox(height: 7), Text(value, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)), const SizedBox(height: 2), Text(title, style: const TextStyle(fontSize: 10, color: Colors.white60))]),
  );

  Widget _sourceCard({required String title, required IconData icon, required List<String> nodes, required Color color, bool personal = false}) {
    final visible = sortedVisible(nodes);
    final failed = nodes.where((e) => hiddenNodes.contains(e)).toList();
    return Card(margin: const EdgeInsets.only(bottom: 10), color: const Color(0xFF102536), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: Colors.white10)),
      child: ExpansionTile(key: PageStorageKey('group-$title'), tilePadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 5), childrenPadding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
        leading: Container(width: 40, height: 40, decoration: BoxDecoration(color: color.withOpacity(.14), borderRadius: BorderRadius.circular(13)), child: Icon(icon, color: color)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          Text('${visible.length}', style: const TextStyle(color: Colors.white54, fontSize: 11)),
          if (personal) IconButton(tooltip: 'حذف گروه', icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent), onPressed: () => _deleteGroup(title, personal: true)),
          const Icon(Icons.expand_more_rounded),
        ]),
        subtitle: Text('${visible.length} سرور فعال  ·  ${failed.length} سرور مخفی', style: const TextStyle(fontSize: 11, color: Colors.white54)),
        children: [
          if (visible.isEmpty) const Padding(padding: EdgeInsets.all(14), child: Text('سرور فعالی در این گروه وجود ندارد؛ در صورت نیاز تست مجدد را بزنید.', style: TextStyle(color: Colors.white54, fontSize: 12))),
          for (var i = 0; i < visible.length; i++) Container(margin: const EdgeInsets.only(bottom: 6), decoration: BoxDecoration(color: selectedConfig == visible[i] ? const Color(0xFF123C54) : const Color(0xFF0B1D2B), borderRadius: BorderRadius.circular(13), border: Border.all(color: selectedConfig == visible[i] ? color.withOpacity(.65) : Colors.white10)),
            child: ListTile(dense: true, onTap: () async { final chosen = visible[i]; setState(() => selectedConfig = chosen); await _writeSecureValue('click2ray_selected_config', chosen); },
              leading: Icon(selectedConfig == visible[i] ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: selectedConfig == visible[i] ? color : Colors.white38),
              title: Text(label(visible[i], i), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              subtitle: Text('${visible[i].split('://').first.toUpperCase()}  ·  ${_delayLabel(visible[i])}', style: const TextStyle(fontSize: 10, color: Colors.white54)),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(tooltip: 'کپی', icon: const Icon(Icons.copy_rounded, size: 17, color: Colors.white54), onPressed: () { Clipboard.setData(ClipboardData(text: visible[i])); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('کانفیگ کپی شد'), duration: Duration(seconds: 1))); }),
                IconButton(tooltip: 'حذف کانفیگ', icon: const Icon(Icons.delete_outline_rounded, size: 19, color: Colors.redAccent),
                  onPressed: () => _deleteConfig(title, visible[i], personal: personal)),
              ]),
            )),
          if (failed.isNotEmpty) ExpansionTile(tilePadding: EdgeInsets.zero, title: Text('سرورهای حذف‌شده از فهرست (${failed.length})', style: const TextStyle(fontSize: 12, color: Colors.orangeAccent)),
            children: [for (final link in failed) ListTile(dense: true, title: Text(label(link, 0), maxLines: 1, overflow: TextOverflow.ellipsis), trailing: TextButton(onPressed: testing ? null : () async {
              try {
                final p = V2ray.parseFromURL(link);
                final d = await v2ray.getServerDelay(
                  config: _runtimeConfig(p.getFullConfiguration()),
                  url: 'https://cp.cloudflare.com/generate_204',
                ).timeout(const Duration(seconds: 8));
                if (!mounted) return;
                setState(() {
                  delays[link] = d > 0 ? d : -1;
                  _testedAt[link] = DateTime.now();
                  if (d > 0) hiddenNodes.remove(link);
                });
                await _saveHiddenNodes();
                await _saveTestCache();
                if (d <= 0 && mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('این سرور هنوز پاسخ‌گو نیست')),
                  );
                }
              } catch (_) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('تست مجدد این سرور ناموفق بود')),
                );
              }
              }, child: const Text('دوباره تست')))],
          ),
        ],
      ),
    );
  }
}
