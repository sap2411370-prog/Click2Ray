import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:installed_apps/installed_apps.dart';
import 'package:flutter_v2ray_client/flutter_v2ray.dart';
import 'core/xray_proxy_chain.dart';
import 'core/aether_bridge.dart';
import 'core/xray_aether_router.dart';
import 'core/core_engine.dart';
import 'core/github_config_hunter.dart';
import 'core/config_forge.dart';
import 'core/config_validation.dart';
import 'core/network_security_audit.dart';
import 'core/network_endpoint_diagnostics.dart';
import 'core/media_asset_diagnostics.dart';
import 'core/network_profiles.dart';
import 'core/click_ai_engine.dart';
import 'core/latency_aggregate.dart';
import 'core/update_checker.dart';
import 'theme/click2ray_theme.dart';
import 'widgets/brand_visuals.dart';
import 'widgets/smart_tool_page.dart';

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
    theme: Click2RayTheme.dark,
    home: const HomePage(),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final ClickAiEngine _clickAiEngine = const ClickAiEngine();
  bool clickAiEnabled = true;
  static const MethodChannel _systemVpnChannel = MethodChannel('com.click2ray/system_vpn');
  static const feeds = <Map<String, String>>[
    {'name':'Raydikalx · Top 100','url':'https://raw.githubusercontent.com/0xRadikal/Free-v2ray-Configs/main/top100.txt'},
    {'name':'VlessForu · Working Configs','url':'https://sub.vlessfo.ru/vlessforu/working_configs.txt'},
    {'name':'MatinGhanbari · Super Sub','url':'https://raw.githubusercontent.com/MatinGhanbari/v2ray-configs/main/subscriptions/v2ray/super-sub.txt'},
  ];
  Map<String, List<String>> nodesByFeed = {};
  final Map<String, String> feedStatus = {};
  final Map<String, int> delays = {};
  final Map<String, List<int>> latencyHistory = {};
  final Map<String, int> lastTestAtMs = {};
  // Local observation timestamps; they do not claim the server's real creation date.
  final Map<String, Map<String, int>> serverLifecycle = {};
  final Map<String, double> serverDownloadMbps = {};
  final Map<String, double> serverUploadMbps = {};
  final Map<String, int> serverSpeedTestAtMs = {};
  // Per-profile service probes collected while that profile is connected.
  final Map<String, Map<String, dynamic>> serviceCompatibility = {};
  CarrierProfile selectedCarrier = CarrierProfile.unknown;
  final Map<String, String> configSourceByLink = {};
  final Map<String, List<int>> sourceQualityHistory = {};
  double? lastDownloadMbps;
  double? lastUploadMbps;
  String? lastSpeedTestServer;
  DateTime? lastSpeedTestAt;
  bool speedTestBusy = false;
  bool stabilityTestBusy = false;
  final Set<String> hiddenNodes = {};
  final Map<String, List<String>> personalGroups = {};
  int selectedTab = 0;
  bool testing = false;
  bool stopTestingRequested = false;
  bool testWasCancelled = false;
  final Set<String> testingGroups = {};
  final Set<String> testingSingleConfigs = {};
  String serverListMode = 'all';
  int testedCount = 0;
  bool loading = false;
  late final V2ray v2ray;
  late final Click2RayCoreEngine coreEngine;
  bool engineReady = false;
  String coreVersion = 'در حال بررسی…';
  bool connected = false;
  bool connectionBusy = false;
  String connectionInfo = 'در حال آماده‌سازی موتور اتصال…';
  int _trafficProbeToken = 0;
  String? selectedConfig;
  String? previousConfig;
  String searchQuery = '';
  String info = 'برای دریافت سرورها، اشتراک‌ها را به‌روزرسانی کنید';
  List<AppInfo> installedApps = [];
  Set<String> excludedApps = {};
  bool appsLoading = false;
  bool bypassLan = true;
  bool ipv6Enabled = true;
  bool smartRoutingEnabled = true;
  bool useAetherEngine = false;
  String dnsMode = 'cloudflare';
  String customDns = '1.1.1.1';
  String dnsQueryStrategy = 'UseIP';
  String domainStrategy = 'IPIfNonMatch';
  List<String> proxyChainConfigs = [];
  bool githubHunterBusy = false;
  bool hunterStopRequested = false;
  bool hunterStopAvailable = false;
  InternetConfigHunter? _activeHunter;
  bool configForgeBusy = false;
  bool autoSwitchEnabled = true;
  bool autoReconnectOnNetworkChange = true;
  bool _networkChangePending = false;
  bool autoSwitchInProgress = false;
  bool manualDisconnectRequested = false;
  StreamSubscription<List<ConnectivityResult>>? _networkSubscription;
  String _networkSignature = '';
  int _networkChangeToken = 0;
  bool _networkRecoveryInProgress = false;
  DateTime? _sessionStartedAt;
  Map<String, int>? _sessionTrafficStart;
  String? _sessionServerLabel;
  List<Map<String, dynamic>> _sessionHistory = [];
  String githubHunterStatus = 'آماده جست‌وجو در منابع عمومی اینترنت';
  String configForgeStatus = 'آماده ساخت پروفایل از کانفیگ‌های موجود';
  bool updateCheckBusy = false;
  String installedVersion = 'نامشخص';
  String updateStatus = 'برای بررسی نسخه جدید، دکمه زیر را بزنید.';
  Click2RayRelease? latestRelease;
  String get activeDns => switch (dnsMode) {
    'google' => '8.8.8.8', 'custom' => customDns,
    'cloudflare_doh' => 'https://cloudflare-dns.com/dns-query',
    'google_doh' => 'https://dns.google/dns-query',
    'quad9_doh' => 'https://dns.quad9.net/dns-query', _ => '1.1.1.1',
  };

  @override
  void initState() {
    super.initState();
    v2ray = V2ray(onStatusChanged: (status) {
      if (!mounted) return;
      final state = status.state.toString().toLowerCase();
      final wasConnected = connected;
      final nowConnected = (state.contains('connected') || state.contains('running')) &&
          !state.contains('disconnected');
      final isStopped = state.contains('disconnected') || state.contains('stopped');
      if (isStopped) _trafficProbeToken++;
      setState(() {
        connected = nowConnected;
        if (isStopped) connected = false;
        connectionInfo = status.state.toString();
      });
      if (!wasConnected && nowConnected) {
        unawaited(_beginSessionTracking());
        unawaited(_verifyTunnelTraffic());
      } else if (wasConnected && isStopped) {
        unawaited(_finishSessionTracking());
      }
      if (wasConnected && isStopped && autoSwitchEnabled &&
          !_networkChangePending && !manualDisconnectRequested && !autoSwitchInProgress) {
        Future<void>.delayed(const Duration(milliseconds: 350), _recoverWithNextServer);
      }
    });
    coreEngine = XrayPluginEngine(v2ray);
    _initializeEngine();
    _loadPersonalConfigs();
    _loadSavedFeeds();
    _loadExcludedApps();
    _loadNetworkSettings();
    _loadSessionHistory();
    _loadLatencyHistory();
    _loadServiceCompatibility();
    _loadServerLifecycle();
    _loadHunterSourceQuality();
    _loadServerSpeeds();
    _startNetworkMonitoring();
  }

  @override
  void dispose() {
    _networkSubscription?.cancel();
    super.dispose();
  }

  void _startNetworkMonitoring() {
    _networkSubscription = Connectivity().onConnectivityChanged.listen(
      _onConnectivityChanged,
      onError: (_) {},
    );
    Connectivity().checkConnectivity().then((results) {
      _networkSignature = _usableNetworkSignature(results);
    }).catchError((_) {});
  }

  String _usableNetworkSignature(List<ConnectivityResult> results) {
    final usable = results
        .where((item) => item != ConnectivityResult.none && item != ConnectivityResult.vpn)
        .map((item) => item.name)
        .toSet()
        .toList()..sort();
    return usable.join(',');
  }

  String _networkTypeLabel() {
    final types = _networkSignature.split(',').where((value) => value.isNotEmpty).toSet();
    if (types.isEmpty) return 'نوع شبکه نامشخص';
    final labels = <String>[];
    if (types.contains('wifi')) labels.add('Wi‑Fi');
    if (types.contains('mobile')) labels.add('اینترنت همراه');
    if (types.contains('ethernet')) labels.add('Ethernet');
    if (types.contains('bluetooth')) labels.add('Bluetooth');
    if (types.contains('other')) labels.add('شبکه دیگر');
    return labels.isEmpty ? types.join(' + ') : labels.join(' + ');
  }

  int _networkAccessTypeCode() {
    final types = _networkSignature.split(',').toSet();
    if (types.contains('mobile')) return 1;
    if (types.contains('wifi')) return 2;
    if (types.contains('ethernet')) return 3;
    return 0;
  }

  NetworkProfile get _activeNetworkProfile => NetworkProfile(
    carrier: selectedCarrier, accessType: _networkAccessTypeCode());

  String _compatibilityKey(String link) => '$link::${_activeNetworkProfile.storageKey}';

  void _onConnectivityChanged(List<ConnectivityResult> results) {
    final next = _usableNetworkSignature(results);
    if (next.isEmpty || next == _networkSignature) return;
    final previous = _networkSignature;
    _networkSignature = next;
    if (previous.isEmpty || !connected || manualDisconnectRequested ||
        !autoReconnectOnNetworkChange || _networkRecoveryInProgress) return;
    _networkChangePending = true;
    final token = ++_networkChangeToken;
    Future<void>.delayed(const Duration(milliseconds: 1800), () {
      if (!mounted || token != _networkChangeToken) return;
      _recoverAfterNetworkChange();
    });
  }

  Future<void> _recoverAfterNetworkChange({int retry = 0}) async {
    if (!mounted || !autoReconnectOnNetworkChange || manualDisconnectRequested ||
        _networkRecoveryInProgress) {
      _networkChangePending = false;
      return;
    }
    if (connectionBusy) {
      if (retry < 5) {
        Future<void>.delayed(const Duration(seconds: 1),
            () => _recoverAfterNetworkChange(retry: retry + 1));
      } else {
        _networkChangePending = false;
      }
      return;
    }
    _networkRecoveryInProgress = true;
    autoSwitchInProgress = true;
    final keepConfig = selectedConfig;
    try {
      if (mounted) setState(() => connectionInfo = 'تغییر شبکه شناسایی شد؛ در حال بازیابی همان سرور…');
      manualDisconnectRequested = true;
      await coreEngine.stop().timeout(const Duration(seconds: 10));
      if (useAetherEngine) await AetherBridge.stop().timeout(const Duration(seconds: 6));
      if (!mounted) return;
      setState(() => connected = false);
      selectedConfig = keepConfig;
      manualDisconnectRequested = false;
      await toggleConnection();
      final deadline = DateTime.now().add(const Duration(seconds: 18));
      while (mounted && DateTime.now().isBefore(deadline) && !connected) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
      if (mounted && !connected) {
        setState(() => connectionInfo = 'شبکه تغییر کرد؛ اتصال خودکار برقرار نشد. سرور انتخابی حفظ شد.');
      } else if (mounted) {
        setState(() => connectionInfo = 'اتصال پس از تغییر شبکه بازیابی شد');
      }
    } catch (error) {
      manualDisconnectRequested = false;
      if (mounted) setState(() {
        connected = false;
        connectionInfo = 'بازیابی پس از تغییر شبکه ناموفق بود: $error';
      });
    } finally {
      manualDisconnectRequested = false;
      autoSwitchInProgress = false;
      _networkRecoveryInProgress = false;
      _networkChangePending = false;
    }
  }

    Future<void> _loadPersonalConfigs() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('click2ray_personal_groups');
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        decoded.forEach((key, value) {
          personalGroups[key] = (value as List).cast<String>();
        });
      });
    } catch (_) {}
  }

  Future<void> _loadSavedFeeds() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('click2ray_subscription_groups');
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        for (final feed in feeds) {
          final saved = decoded[feed['name']];
          if (saved is List) nodesByFeed[feed['name']!] = saved.cast<String>();
        }
        final all = nodesByFeed.values.expand((e) => e).toList();
        final savedSelected = prefs.getString('click2ray_selected_config');
        if (savedSelected != null && all.contains(savedSelected)) selectedConfig = savedSelected;
        final savedPrevious = prefs.getString('click2ray_previous_config');
        if (savedPrevious != null && all.contains(savedPrevious)) previousConfig = savedPrevious;
        if (selectedConfig == null && all.isNotEmpty) selectedConfig = all.first;
        info = '${all.length} کانفیگ ذخیره‌شده بارگذاری شد';
      });
    } catch (_) {}
  }

  Future<void> _saveAllConfigs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('click2ray_subscription_groups', jsonEncode(nodesByFeed));
    await prefs.setString('click2ray_selected_config', selectedConfig ?? '');
    await prefs.setString('click2ray_previous_config', previousConfig ?? '');
  }

  Future<void> _savePersonalConfigs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('click2ray_personal_groups', jsonEncode(personalGroups));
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
    final parsed = links.text.split(RegExp(r'\r?\n')).map((e) => e.trim())
      .where((e) => RegExp(r'^(vless|vmess|trojan|ss|hy2|hysteria2|tuic)://', caseSensitive: false).hasMatch(e)).toSet().toList();
    if (parsed.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('لینک معتبری پیدا نشد')));
      return;
    }
    final group = name.text.trim().isEmpty ? 'کانفیگ‌های شخصی' : name.text.trim();
    setState(() {
      personalGroups.putIfAbsent(group, () => []);
      for (final item in parsed) {
        if (!personalGroups[group]!.contains(item)) personalGroups[group]!.add(item);
      }
    });
    await _savePersonalConfigs();
    await testAllConfigs();
  }

  Future<void> _initializeEngine() async {
    try {
      await coreEngine.initialize();
      var detectedVersion = 'نامشخص';
      try { detectedVersion = await coreEngine.getVersion(); } catch (_) {}
      if (mounted) setState(() {
        engineReady = true;
        coreVersion = detectedVersion;
        connectionInfo = 'موتور اتصال آماده است';
      });
    } catch (e) {
      if (mounted) setState(() => connectionInfo = 'راه‌اندازی موتور ناموفق بود: $e');
    }
  }


  Future<void> _loadServerSpeeds() async {
    final prefs = await SharedPreferences.getInstance();
    final rawDownload = prefs.getString('click2ray_server_download_speeds');
    final rawUpload = prefs.getString('click2ray_server_upload_speeds');
    final rawTimes = prefs.getString('click2ray_server_speed_test_at');
    if (rawDownload == null && rawUpload == null && rawTimes == null) return;
    try {
      final decodedDownload = rawDownload == null ? null : jsonDecode(rawDownload);
      final decodedUpload = rawUpload == null ? null : jsonDecode(rawUpload);
      final decodedTimes = rawTimes == null ? null : jsonDecode(rawTimes);
      if (mounted && (decodedDownload is Map || decodedUpload is Map || decodedTimes is Map)) {
        setState(() {
          if (decodedDownload is Map) {
            for (final entry in decodedDownload.entries) {
              if (entry.value is num && (entry.value as num) > 0) {
                serverDownloadMbps[entry.key.toString()] = (entry.value as num).toDouble();
              }
            }
          }
          if (decodedUpload is Map) {
            for (final entry in decodedUpload.entries) {
              if (entry.value is num && (entry.value as num) > 0) {
                serverUploadMbps[entry.key.toString()] = (entry.value as num).toDouble();
              }
            }
          }
          if (decodedTimes is Map) {
            for (final entry in decodedTimes.entries) {
              if (entry.value is num) {
                serverSpeedTestAtMs[entry.key.toString()] = (entry.value as num).toInt();
              }
            }
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _saveServerSpeeds() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('click2ray_server_download_speeds', jsonEncode(serverDownloadMbps));
    await prefs.setString('click2ray_server_upload_speeds', jsonEncode(serverUploadMbps));
    await prefs.setString('click2ray_server_speed_test_at', jsonEncode(serverSpeedTestAtMs));
  }


  double? _freshServerSpeed(Map<String, double> source, String link) {
    final value = source[link];
    final testedAt = serverSpeedTestAtMs[link];
    if (value == null || testedAt == null) return null;
    final age = DateTime.now().millisecondsSinceEpoch - testedAt;
    if (age < 0 || age > const Duration(hours: 72).inMilliseconds) return null;
    return value;
  }

  Future<void> _loadLatencyHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final rawHistory = prefs.getString('click2ray_latency_history');
    final rawTimes = prefs.getString('click2ray_last_test_at');
    Map<dynamic, dynamic>? decodedHistory;
    Map<dynamic, dynamic>? decodedTimes;
    // Load timestamps independently: a missing/corrupt history must not erase
    // the freshness information used by server ranking.
    try {
      final value = rawHistory == null ? null : jsonDecode(rawHistory);
      if (value is Map) decodedHistory = value;
    } catch (_) {}
    try {
      final value = rawTimes == null ? null : jsonDecode(rawTimes);
      if (value is Map) decodedTimes = value;
    } catch (_) {}
    if (!mounted || (decodedHistory == null && decodedTimes == null)) return;
    setState(() {
      if (decodedHistory != null) {
        for (final entry in decodedHistory!.entries) {
          if (entry.value is List) {
            latencyHistory[entry.key.toString()] =
                (entry.value as List).whereType<num>().map((v) => v.toInt()).toList();
          }
        }
      }
      if (decodedTimes != null) {
        for (final entry in decodedTimes!.entries) {
          if (entry.value is num) {
            lastTestAtMs[entry.key.toString()] = (entry.value as num).toInt();
          }
        }
      }
    });
  }

  Future<void> _loadServiceCompatibility() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('click2ray_service_compatibility');
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map || !mounted) return;
      setState(() {
        for (final entry in decoded.entries) {
          if (entry.value is! Map) continue;
          final values = <String, dynamic>{};
          for (final field in (entry.value as Map).entries) {
            if (field.value is num || field.value is String) values[field.key.toString()] = field.value;
          }
          if (values.isNotEmpty) serviceCompatibility[entry.key.toString()] = values;
        }
      });
    } catch (_) {}
  }

  Future<void> _recordServiceCompatibility(
    String link,
    List<EndpointProbeResult> results, {
    List<MediaAssetProbeResult> mediaResults = const [],
  }) async {
    final instagram = results.where((item) => item.name.startsWith('Instagram')).toList();
    final telegram = results.where((item) => item.name.startsWith('Telegram')).toList();
    final now = DateTime.now().millisecondsSinceEpoch;
    serviceCompatibility[_compatibilityKey(link)] = <String, dynamic>{
      'instagramPassed': instagram.where((item) => item.httpsSucceeded).length,
      'instagramTotal': instagram.length,
      'telegramPassed': telegram.where((item) => item.httpsSucceeded).length,
      'telegramTotal': telegram.length,
      'instagramMediaPassed': mediaResults.where((item) => item.name.startsWith('Instagram') && item.passed).length,
      'instagramMediaTotal': mediaResults.where((item) => item.name.startsWith('Instagram')).length,
      'telegramMediaPassed': mediaResults.where((item) => item.name.startsWith('Telegram') && item.passed).length,
      'telegramMediaTotal': mediaResults.where((item) => item.name.startsWith('Telegram')).length,
      'networkProfile': _activeNetworkProfile.storageKey,
      'testedAt': now,
    };
    if (mounted) setState(() {});
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('click2ray_service_compatibility', jsonEncode(serviceCompatibility));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('نتیجه تست در حافظه برنامه ثبت شد، اما ذخیره دائمی آن ناموفق بود.')),
        );
      }
    }
  }

  String _serviceCompatibilityLabel(String link) {
    final sample = serviceCompatibility[_compatibilityKey(link)];
    if (sample == null) return 'سازگاری سرویس تست نشده';
    if ((sample['networkProfile'] ?? '') != _activeNetworkProfile.storageKey) {
      return 'برای این نوع شبکه آزمایش نشده';
    }
    final testedAt = sample['testedAt'] ?? 0;
    final age = DateTime.now().millisecondsSinceEpoch - testedAt;
    if (age > const Duration(hours: 72).inMilliseconds) return 'نتیجه سازگاری قدیمی';
    final igTotal = sample['instagramTotal'] ?? 0;
    final tgTotal = sample['telegramTotal'] ?? 0;
    if (igTotal == 0 || tgTotal == 0) return 'داده سازگاری ناقص';
    final ig = (sample['instagramPassed'] ?? 0) / igTotal;
    final tg = (sample['telegramPassed'] ?? 0) / tgTotal;
    final igMediaTotal = sample['instagramMediaTotal'] as int? ?? 0;
    final tgMediaTotal = sample['telegramMediaTotal'] as int? ?? 0;
    final mediaScore = igMediaTotal + tgMediaTotal == 0 ? null :
      (((sample['instagramMediaPassed'] as int? ?? 0) / (igMediaTotal == 0 ? 1 : igMediaTotal)) * 75 +
       ((sample['telegramMediaPassed'] as int? ?? 0) / (tgMediaTotal == 0 ? 1 : tgMediaTotal)) * 25);
    final score = mediaScore == null ? (ig * 75) + (tg * 25) : ((ig * 75 + tg * 25) * 0.5) + (mediaScore * 0.5);
    if (score >= 85) return 'سازگاری سرویس خوب';
    if (score >= 60) return 'سازگاری سرویس متوسط';
    return 'سازگاری سرویس ضعیف';
  }

  double _serviceCompatibilityPenalty(String link) {
    final sample = serviceCompatibility[_compatibilityKey(link)];
    // Unknown or stale compatibility is not treated as proven-good.
    // The small uncertainty penalty is equal for all untested profiles.
    if (sample == null) return 25.0;
    if ((sample['networkProfile'] ?? '') != _activeNetworkProfile.storageKey) return 25.0;
    final testedAt = sample['testedAt'] ?? 0;
    final age = DateTime.now().millisecondsSinceEpoch - testedAt;
    if (age > const Duration(hours: 72).inMilliseconds || age < 0) return 20.0;
    final igTotal = sample['instagramTotal'] ?? 0;
    final tgTotal = sample['telegramTotal'] ?? 0;
    if (igTotal <= 0 || tgTotal <= 0) return 25.0;
    final igFailure = (1 - ((sample['instagramPassed'] ?? 0) / igTotal).clamp(0.0, 1.0)).toDouble();
    final tgFailure = (1 - ((sample['telegramPassed'] ?? 0) / tgTotal).clamp(0.0, 1.0)).toDouble();
    final igMediaTotal = sample['instagramMediaTotal'] as int? ?? 0;
    final tgMediaTotal = sample['telegramMediaTotal'] as int? ?? 0;
    final igMediaFailure = igMediaTotal == 0 ? 0.0 :
        (1 - ((sample['instagramMediaPassed'] as int? ?? 0) / igMediaTotal).clamp(0.0, 1.0));
    final tgMediaFailure = tgMediaTotal == 0 ? 0.0 :
        (1 - ((sample['telegramMediaPassed'] as int? ?? 0) / tgMediaTotal).clamp(0.0, 1.0));
    final freshness = age <= const Duration(hours: 6).inMilliseconds
        ? 1.0
        : age <= const Duration(hours: 24).inMilliseconds ? 0.75 : 0.4;
    // Real image retrieval is weighted more heavily than a generic HTTPS response.
    return (((igFailure * 55) + (tgFailure * 15) +
        (igMediaFailure * 110) + (tgMediaFailure * 35)) * freshness).toDouble();
  }

  Future<void> _loadHunterSourceQuality() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final rawSources = prefs.getString('click2ray_config_sources');
      final rawQuality = prefs.getString('click2ray_source_quality');
      final sources = rawSources == null ? null : jsonDecode(rawSources);
      final quality = rawQuality == null ? null : jsonDecode(rawQuality);
      if (!mounted) return;
      setState(() {
        if (sources is Map) {
          for (final entry in sources.entries) {
            configSourceByLink[entry.key.toString()] = entry.value.toString();
          }
        }
        if (quality is Map) {
          for (final entry in quality.entries) {
            if (entry.value is List) {
              sourceQualityHistory[entry.key.toString()] =
                  (entry.value as List).whereType<num>().map((v) => v.toInt()).toList();
            }
          }
        }
      });
    } catch (_) {}
  }

  void _recordHunterSourceOutcome(String source, bool success) {
    if (source.isEmpty) return;
    final samples = sourceQualityHistory.putIfAbsent(source, () => <int>[]);
    samples.add(success ? 1 : -1);
    if (samples.length > 30) samples.removeAt(0);
  }

  double _sourceQualityPenalty(String link) {
    final source = configSourceByLink[link];
    if (source == null) return 0;
    final samples = sourceQualityHistory[source] ?? const <int>[];
    if (samples.isEmpty) return 0;
    final successes = samples.where((value) => value > 0).length;
    final rate = successes / samples.length;
    // Keep source reputation a modest tie-breaker; local server tests dominate.
    return ((1 - rate) * 35).clamp(0.0, 35.0).toDouble();
  }

  Future<void> _saveHunterSourceQuality() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('click2ray_config_sources', jsonEncode(configSourceByLink));
    await prefs.setString('click2ray_source_quality', jsonEncode(sourceQualityHistory));
  }

  void _recordLatencySample(String link, int delay) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final samples = latencyHistory.putIfAbsent(link, () => <int>[]);
    samples.add(delay);
    if (samples.length > 5) samples.removeAt(0);
    lastTestAtMs[link] = now;
    final lifecycle = serverLifecycle.putIfAbsent(link, () => <String, int>{});
    lifecycle.putIfAbsent('firstSeenAt', () => now);
    if (delay > 0) {
      lifecycle['lastSuccessAt'] = now;
    } else {
      lifecycle['lastFailureAt'] = now;
    }
  }

  Future<void> _loadServerLifecycle() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('click2ray_server_lifecycle');
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map || !mounted) return;
      setState(() {
        for (final entry in decoded.entries) {
          if (entry.value is! Map) continue;
          final values = <String, int>{};
          for (final field in (entry.value as Map).entries) {
            if (field.value is num) values[field.key.toString()] = (field.value as num).toInt();
          }
          if (values.isNotEmpty) serverLifecycle[entry.key.toString()] = values;
        }
      });
    } catch (_) {}
  }

  Future<void> _saveServerLifecycle() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('click2ray_server_lifecycle', jsonEncode(serverLifecycle));
  }

  String _serverObservedAgeLabel(String link) {
    final firstSeen = serverLifecycle[link]?['firstSeenAt'];
    if (firstSeen == null) return 'هنوز سابقه مشاهده ندارد';
    final age = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(firstSeen));
    if (age.isNegative) return 'زمان مشاهده نامعتبر';
    if (age.inMinutes < 1) return 'کمتر از یک دقیقه';
    if (age.inHours < 1) return '${age.inMinutes} دقیقه';
    if (age.inDays < 1) return '${age.inHours} ساعت';
    return '${age.inDays} روز';
  }

  double _serverHealthScore(String link) {
    final samples = latencyHistory[link] ?? const <int>[];
    if (samples.isEmpty) return 0;
    final successes = samples.where((value) => value > 0).length;
    final successRate = successes / samples.length;
    final lastSuccess = serverLifecycle[link]?['lastSuccessAt'];
    final freshness = lastSuccess == null
        ? 0.0
        : (1 - (DateTime.now().millisecondsSinceEpoch - lastSuccess) /
            const Duration(hours: 24).inMilliseconds).clamp(0.0, 1.0);
    // Health reflects recent local observations, not the server's claimed uptime.
    return (successRate * 75 + freshness * 25).clamp(0.0, 100.0).toDouble();
  }

  String _serverHealthLabel(String link) {
    final samples = latencyHistory[link] ?? const <int>[];
    if (samples.isEmpty) return 'سلامت نامشخص';
    if (samples.length < 3) return 'داده سلامت ناکافی';
    final score = _serverHealthScore(link);
    if (score >= 85) return 'سالم';
    if (score >= 65) return 'قابل‌قبول';
    if (score >= 40) return 'ناپایدار';
    return 'ناسالم';
  }

  Future<void> _saveLatencyHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('click2ray_latency_history', jsonEncode(latencyHistory));
    await prefs.setString('click2ray_last_test_at', jsonEncode(lastTestAtMs));
    await _saveServerLifecycle();
  }

  LatencyAggregate _latencyAggregate(String link) =>
      LatencyAggregate.from(latencyHistory[link] ?? const <int>[]);

  double _jitterMs(String link) => _latencyAggregate(link).jitterMs;

  int? _medianLatency(String link) => _latencyAggregate(link).medianMs;

  double _lastTestAgePenalty(String link) {
    final testedAt = lastTestAtMs[link];
    if (testedAt == null) return 90;
    final age = DateTime.now().millisecondsSinceEpoch - testedAt;
    if (age <= const Duration(minutes: 15).inMilliseconds) return 0;
    if (age <= const Duration(hours: 1).inMilliseconds) return 15;
    if (age <= const Duration(hours: 6).inMilliseconds) return 40;
    if (age <= const Duration(hours: 24).inMilliseconds) return 85;
    return 150;
  }

  double _stabilityScore(String link) {
    final aggregate = _latencyAggregate(link);
    if (aggregate.totalSamples == 0) return 35;
    final successRate = aggregate.successRatio * 100;
    final median = aggregate.medianMs ?? 1;
    final jitterPenalty = aggregate.successfulSamples.length < 2
        ? 0.0
        : ((aggregate.jitterMs / median) * 35).clamp(0.0, 35.0).toDouble();
    // Few rounds lower confidence rather than being mistaken for proven stability.
    final confidencePenalty = aggregate.totalSamples < 3
        ? (3 - aggregate.totalSamples) * 8.0 : 0.0;
    return (successRate - jitterPenalty - confidencePenalty)
        .clamp(0.0, 100.0).toDouble();
  }

  ClickAiObservation _clickAiObservation(String link) {
    final sample = serviceCompatibility[_compatibilityKey(link)];
    double? serviceScore;
    if (sample != null &&
        (sample['networkProfile'] ?? '') == _activeNetworkProfile.storageKey) {
      final testedAt = sample['testedAt'] ?? 0;
      final age = DateTime.now().millisecondsSinceEpoch - testedAt;
      final isFresh = age >= 0 && age <= const Duration(hours: 72).inMilliseconds;
      final igTotal = sample['instagramTotal'] ?? 0;
      final tgTotal = sample['telegramTotal'] ?? 0;
      if (isFresh && igTotal > 0 && tgTotal > 0) {
        final ig = ((sample['instagramPassed'] ?? 0) / igTotal).clamp(0.0, 1.0);
        final tg = ((sample['telegramPassed'] ?? 0) / tgTotal).clamp(0.0, 1.0);
        final igMediaTotal = sample['instagramMediaTotal'] as int? ?? 0;
        final tgMediaTotal = sample['telegramMediaTotal'] as int? ?? 0;
        final mediaTotal = igMediaTotal + tgMediaTotal;
        final mediaScore = mediaTotal == 0 ? null :
          (((sample['instagramMediaPassed'] as int? ?? 0) / (igMediaTotal == 0 ? 1 : igMediaTotal)) * 75 +
           ((sample['telegramMediaPassed'] as int? ?? 0) / (tgMediaTotal == 0 ? 1 : tgMediaTotal)) * 25);
        serviceScore = mediaScore == null ? (ig * 75 + tg * 25).toDouble() :
          (((ig * 75 + tg * 25) * 0.5) + (mediaScore * 0.5)).toDouble();
      }
    }
    final testedAt = lastTestAtMs[link];
    return ClickAiObservation(
      id: link,
      pingMs: _medianLatency(link) ?? delays[link] ?? -1,
      stabilityScore: _stabilityScore(link),
      jitterMs: _jitterMs(link),
      sampleCount: (latencyHistory[link] ?? const <int>[]).length,
      lastTestAt: testedAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(testedAt),
      downloadMbps: _freshServerSpeed(serverDownloadMbps, link),
      uploadMbps: _freshServerSpeed(serverUploadMbps, link),
      serviceCompatibilityScore: serviceScore,
      sourceQualityPenalty: _sourceQualityPenalty(link),
    );
  }

  double _serverRankCost(String link) {
    if (!clickAiEnabled) {
      final delay = _medianLatency(link) ?? delays[link] ?? -1;
      if (delay <= 0) return 1000000000;
      final reliabilityPenalty = (100 - _stabilityScore(link)) * 2.5;
      final jitterPenalty = _jitterMs(link) * 0.35;
      final freshnessPenalty = _lastTestAgePenalty(link);
      final measuredSpeed = _freshServerSpeed(serverDownloadMbps, link);
      final measuredUpload = _freshServerSpeed(serverUploadMbps, link);
      final speedPenalty = measuredSpeed == null
          ? 20.0
          : (15.0 / measuredSpeed).clamp(0.0, 45.0).toDouble();
      final uploadPenalty = measuredUpload == null
          ? 10.0
          : (12.0 / measuredUpload).clamp(0.0, 30.0).toDouble();
      return delay + reliabilityPenalty + jitterPenalty +
          freshnessPenalty + speedPenalty + uploadPenalty + _sourceQualityPenalty(link) +
          _serviceCompatibilityPenalty(link);
    }
    return _clickAiEngine.evaluate(_clickAiObservation(link)).cost;
  }

  String _stabilityLabel(String link) {
    final samples = latencyHistory[link] ?? const <int>[];
    if (samples.length < 3) return 'داده پایداری ناکافی';
    final score = _stabilityScore(link);
    if (score >= 85) return 'پایداری عالی';
    if (score >= 65) return 'پایداری خوب';
    if (score >= 40) return 'پایداری متوسط';
    return 'ناپایدار';
  }

  String _lastTestAgeLabel(String link) {
    final testedAt = lastTestAtMs[link];
    if (testedAt == null) return 'هنوز تست نشده';
    final age = DateTime.now().difference(
      DateTime.fromMillisecondsSinceEpoch(testedAt),
    );
    if (age.isNegative) return 'زمان ثبت تست نامعتبر است';
    if (age.inMinutes < 1) return 'همین الان';
    if (age.inHours < 1) return '${age.inMinutes} دقیقه پیش';
    if (age.inDays < 1) return '${age.inHours} ساعت پیش';
    return '${age.inDays} روز پیش';
  }

  Future<void> _showServerRankingDetails(String link) async {
    final samples = latencyHistory[link] ?? const <int>[];
    final successful = samples.where((value) => value > 0).length;
    final successRate = samples.isEmpty ? 0.0 : successful / samples.length * 100;
    final delay = _medianLatency(link) ?? delays[link] ?? -1;
    final jitter = _jitterMs(link);
    final stability = _stabilityScore(link);
    final measuredSpeed = _freshServerSpeed(serverDownloadMbps, link);
    final measuredUpload = _freshServerSpeed(serverUploadMbps, link);
    final freshnessPenalty = _lastTestAgePenalty(link);
    final reliabilityPenalty = (100 - stability) * 2.5;
    final jitterPenalty = jitter * 0.35;
    final speedPenalty = measuredSpeed == null
        ? 20.0
        : (15.0 / measuredSpeed).clamp(0.0, 45.0).toDouble();
    final uploadPenalty = measuredUpload == null
        ? 10.0
        : (12.0 / measuredUpload).clamp(0.0, 30.0).toDouble();
    final servicePenalty = _serviceCompatibilityPenalty(link);
    final rankCost = _serverRankCost(link);

    Widget metric(String title, String value, {Color? color}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        Expanded(child: Text(title, style: const TextStyle(fontSize: 12, color: Colors.white70))),
        Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: color ?? Colors.white)),
      ]),
    );

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('چرا این سرور این رتبه را دارد؟'),
        content: SizedBox(
          width: 430,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(label(link, 0), maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                metric('پینگ آخرین تست', delay > 0 ? '$delay ms' : 'ناموفق / تست‌نشده',
                  color: delay > 0 ? Colors.lightGreenAccent : Colors.orangeAccent),
                metric('امتیاز پایداری', '${stability.toStringAsFixed(0)} از ۱۰۰'),
                metric('جیتر (نوسان پینگ)', samples.where((v) => v > 0).length < 2
                    ? 'داده کافی نیست' : '${jitter.toStringAsFixed(1)} ms'),
                metric('موفقیت نمونه‌ها', samples.isEmpty
                    ? 'بدون نمونه' : '${successful} از ${samples.length} · ${successRate.toStringAsFixed(0)}٪'),
                metric('سن مشاهده در برنامه', _serverObservedAgeLabel(link)),
                metric('وضعیت سلامت سرور', _serverHealthLabel(link)),
                metric('امتیاز سلامت بر پایه تست‌های محلی', '${_serverHealthScore(link).toStringAsFixed(0)} از ۱۰۰'),
                metric('آخرین آزمایش', _lastTestAgeLabel(link)),
                metric('سازگاری تلگرام و اینستاگرام', _serviceCompatibilityLabel(link)),
                metric('جریمه ناسازگاری سرویس‌ها', serviceCompatibility.containsKey(_compatibilityKey(link))
                    ? servicePenalty.toStringAsFixed(1) : 'هنوز آزمایش نشده'),
                metric('سرعت دانلود ثبت‌شده', measuredSpeed == null
                    ? 'اندازه‌گیری نشده / قدیمی' : '${_formatMbps(measuredSpeed)} Mbps'),
                metric('سرعت آپلود ثبت‌شده', measuredUpload == null
                    ? 'اندازه‌گیری نشده / قدیمی' : '${_formatMbps(measuredUpload)} Mbps'),
                const Divider(height: 18, color: Colors.white24),
                if (!clickAiEnabled) ...[
                  const Text('اجزای امتیاز رتبه‌بندی', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 4),
                  metric('جریمه ناپایداری', '${reliabilityPenalty.toStringAsFixed(1)}'),
                  metric('جریمه جیتر', '${jitterPenalty.toStringAsFixed(1)}'),
                  metric('جریمه قدیمی بودن تست', '${freshnessPenalty.toStringAsFixed(1)}'),
                  metric('جریمه سرعت دانلود', '${speedPenalty.toStringAsFixed(1)}'),
                  metric('جریمه سرعت آپلود', '${uploadPenalty.toStringAsFixed(1)}'),
                  metric('جریمه سازگاری برنامه‌ها', '${servicePenalty.toStringAsFixed(1)}'),
                ] else ...[
                  const Text('تحلیل Click AI', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 4),
                  metric('اطمینان تصمیم', '${_clickAiEngine.evaluate(_clickAiObservation(link)).confidence.toStringAsFixed(0)}٪'),
                  metric('تحلیل', _clickAiEngine.evaluate(_clickAiObservation(link)).reason),
                ],
                metric('امتیاز نهایی رتبه‌بندی',
                  rankCost >= 1000000000 ? 'فعلاً رتبه ندارد' : rankCost.toStringAsFixed(1),
                  color: const Color(0xFF48D8F0)),
                const SizedBox(height: 8),
                const Text(
                  'عدد نهایی یک هزینه رتبه‌بندی داخلی است و هرچه کمتر باشد، سرور بالاتر قرار می‌گیرد. نتیجه سازگاری از آزمون DNS و HTTPS همین برنامه هنگام اتصال ثبت می‌شود و جای تست واقعی رابط کاربری اینستاگرام و تلگرام را نمی‌گیرد. داده قدیمی پس از ۷۲ ساعت از جریمه رتبه‌بندی کنار گذاشته می‌شود.',
                  style: TextStyle(fontSize: 10, color: Colors.white60, height: 1.5),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('بستن')),
          if (delay <= 0)
            FilledButton(
              onPressed: testing || testingGroups.isNotEmpty || testingSingleConfigs.isNotEmpty
                  ? null : () {
                    Navigator.pop(ctx);
                    _selectAndTestConfig(link);
                  },
              child: const Text('تست این سرور'),
            ),
        ],
      ),
    );
  }

  String _formatMbps(double value) => value >= 100
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1);

  Future<void> _runDownloadSpeedTest() async {
    if (!connected || speedTestBusy) return;
    // Aether mode excludes the app UID from Android's VPN. A probe from this
    // process would bypass both Xray and Aether, so never report it as VPN speed.
    if (useAetherEngine) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('در حالت Aether، آزمون سرعت این برنامه از مسیر تونل قابل‌اندازه‌گیری نیست.'),
      ));
      return;
    }
    final testedServer = selectedConfig;
    if (testedServer == null) return;
    setState(() {
      speedTestBusy = true;
      lastDownloadMbps = null;
      lastUploadMbps = null;
      lastSpeedTestServer = label(testedServer, 0);
      lastSpeedTestAt = null;
    });
    final client = http.Client();
    final downloadWatch = Stopwatch();
    final uploadWatch = Stopwatch();
    double? downloadMbps;
    try {
      final downloadUri = Uri.parse('https://speed.cloudflare.com/__down?bytes=5000000');
      final downloadRequest = http.Request('GET', downloadUri)
        ..headers.addAll(const {
          'Cache-Control': 'no-cache, no-store',
          'Pragma': 'no-cache',
        });
      final downloadResponse = await client.send(downloadRequest)
          .timeout(const Duration(seconds: 25));
      if (downloadResponse.statusCode != 200) {
        throw HttpException('دریافت داده آزمون دانلود کامل نشد (HTTP ${downloadResponse.statusCode})');
      }
      // Start after response headers so DNS/TLS setup does not dominate download throughput.
      downloadWatch.start();
      var received = 0;
      await for (final chunk in downloadResponse.stream.timeout(const Duration(seconds: 25))) {
        received += chunk.length;
      }
      downloadWatch.stop();
      if (received < 500000) {
        throw const FormatException('حجم داده دانلودشده برای محاسبه سرعت کافی نبود');
      }
      final downloadSeconds = downloadWatch.elapsedMicroseconds / 1000000;
      if (downloadSeconds <= 0) throw const FormatException('زمان‌سنج دانلود معتبر نیست');
      final measuredDownloadMbps = received * 8 / downloadSeconds / 1000000;
      downloadMbps = measuredDownloadMbps;
      serverDownloadMbps[testedServer] = measuredDownloadMbps;
      serverUploadMbps.remove(testedServer);
      serverSpeedTestAtMs[testedServer] = DateTime.now().millisecondsSinceEpoch;
      if (mounted) setState(() {
        lastDownloadMbps = measuredDownloadMbps;
        lastSpeedTestAt = DateTime.now();
      });
      try { await _saveServerSpeeds(); } catch (_) {}

      // Cloudflare's measurement endpoint accepts a bounded POST body.
      const uploadBytes = 5000000;
      final uploadUri = Uri.parse('https://speed.cloudflare.com/__up?bytes=$uploadBytes');
      final uploadRequest = http.Request('POST', uploadUri)
        ..headers.addAll(const {
          'Content-Type': 'application/octet-stream',
          'Cache-Control': 'no-cache, no-store',
          'Pragma': 'no-cache',
        })
        ..bodyBytes = Uint8List(uploadBytes);
      uploadWatch.start();
      final uploadResponse = await client.send(uploadRequest)
          .timeout(const Duration(seconds: 35));
      if (uploadResponse.statusCode != 200) {
        throw HttpException('پذیرش داده آزمون آپلود کامل نشد (HTTP ${uploadResponse.statusCode})');
      }
      await uploadResponse.stream.drain<void>().timeout(const Duration(seconds: 8));
      uploadWatch.stop();
      final uploadSeconds = uploadWatch.elapsedMicroseconds / 1000000;
      if (uploadSeconds <= 0) throw const FormatException('زمان‌سنج آپلود معتبر نیست');
      final uploadMbps = uploadBytes * 8 / uploadSeconds / 1000000;
      if (!mounted) return;
      setState(() {
        lastUploadMbps = uploadMbps;
        lastSpeedTestAt = DateTime.now();
        lastSpeedTestServer = label(testedServer, 0);
        serverDownloadMbps[testedServer] = measuredDownloadMbps;
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:installed_apps/installed_apps.dart';
import 'package:flutter_v2ray_client/flutter_v2ray.dart';
import 'core/xray_proxy_chain.dart';
import 'core/aether_bridge.dart';
import 'core/xray_aether_router.dart';
import 'core/core_engine.dart';
import 'core/github_config_hunter.dart';
import 'core/config_forge.dart';
import 'core/config_validation.dart';
import 'core/network_security_audit.dart';
import 'core/network_endpoint_diagnostics.dart';
import 'core/media_asset_diagnostics.dart';
import 'core/network_profiles.dart';
import 'core/click_ai_engine.dart';
import 'core/latency_aggregate.dart';
import 'core/update_checker.dart';
import 'theme/click2ray_theme.dart';
import 'widgets/brand_visuals.dart';
import 'widgets/smart_tool_page.dart';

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
    theme: Click2RayTheme.dark,
    home: const HomePage(),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final ClickAiEngine _clickAiEngine = const ClickAiEngine();
  bool clickAiEnabled = true;
  static const MethodChannel _systemVpnChannel = MethodChannel('com.click2ray/system_vpn');
  static const feeds = <Map<String, String>>[
    {'name':'Raydikalx · Top 100','url':'https://raw.githubusercontent.com/0xRadikal/Free-v2ray-Configs/main/top100.txt'},
    {'name':'VlessForu · Working Configs','url':'https://sub.vlessfo.ru/vlessforu/working_configs.txt'},
    {'name':'MatinGhanbari · Super Sub','url':'https://raw.githubusercontent.com/MatinGhanbari/v2ray-configs/main/subscriptions/v2ray/super-sub.txt'},
  ];
  Map<String, List<String>> nodesByFeed = {};
  final Map<String, String> feedStatus = {};
  final Map<String, int> delays = {};
  final Map<String, List<int>> latencyHistory = {};
  final Map<String, int> lastTestAtMs = {};
  // Local observation timestamps; they do not claim the server's real creation date.
  final Map<String, Map<String, int>> serverLifecycle = {};
  final Map<String, double> serverDownloadMbps = {};
  final Map<String, double> serverUploadMbps = {};
  final Map<String, int> serverSpeedTestAtMs = {};
  // Per-profile service probes collected while that profile is connected.
  final Map<String, Map<String, dynamic>> serviceCompatibility = {};
  CarrierProfile selectedCarrier = CarrierProfile.unknown;
  final Map<String, String> configSourceByLink = {};
  final Map<String, List<int>> sourceQualityHistory = {};
  double? lastDownloadMbps;
  double? lastUploadMbps;
  String? lastSpeedTestServer;
  DateTime? lastSpeedTestAt;
  bool speedTestBusy = false;
  bool stabilityTestBusy = false;
  final Set<String> hiddenNodes = {};
  final Map<String, List<String>> personalGroups = {};
  int selectedTab = 0;
  bool testing = false;
  bool stopTestingRequested = false;
  bool testWasCancelled = false;
  final Set<String> testingGroups = {};
  final Set<String> testingSingleConfigs = {};
  String serverListMode = 'all';
  int testedCount = 0;
  bool loading = false;
  late final V2ray v2ray;
  late final Click2RayCoreEngine coreEngine;
  bool engineReady = false;
  String coreVersion = 'در حال بررسی…';
  bool connected = false;
  bool connectionBusy = false;
  String connectionInfo = 'در حال آماده‌سازی موتور اتصال…';
  int _trafficProbeToken = 0;
  String? selectedConfig;
  String? previousConfig;
  String searchQuery = '';
  String info = 'برای دریافت سرورها، اشتراک‌ها را به‌روزرسانی کنید';
  List<AppInfo> installedApps = [];
  Set<String> excludedApps = {};
  bool appsLoading = false;
  bool bypassLan = true;
  bool ipv6Enabled = true;
  bool smartRoutingEnabled = true;
  bool useAetherEngine = false;
  String dnsMode = 'cloudflare';
  String customDns = '1.1.1.1';
  String dnsQueryStrategy = 'UseIP';
  String domainStrategy = 'IPIfNonMatch';
  List<String> proxyChainConfigs = [];
  bool githubHunterBusy = false;
  bool hunterStopRequested = false;
  bool hunterStopAvailable = false;
  InternetConfigHunter? _activeHunter;
  bool configForgeBusy = false;
  bool autoSwitchEnabled = true;
  bool autoReconnectOnNetworkChange = true;
  bool _networkChangePending = false;
  bool autoSwitchInProgress = false;
  bool manualDisconnectRequested = false;
  StreamSubscription<List<ConnectivityResult>>? _networkSubscription;
  String _networkSignature = '';
  int _networkChangeToken = 0;
  bool _networkRecoveryInProgress = false;
  DateTime? _sessionStartedAt;
  Map<String, int>? _sessionTrafficStart;
  String? _sessionServerLabel;
  List<Map<String, dynamic>> _sessionHistory = [];
  String githubHunterStatus = 'آماده جست‌وجو در منابع عمومی اینترنت';
  String configForgeStatus = 'آماده ساخت پروفایل از کانفیگ‌های موجود';
  bool updateCheckBusy = false;
  String installedVersion = 'نامشخص';
  String updateStatus = 'برای بررسی نسخه جدید، دکمه زیر را بزنید.';
  Click2RayRelease? latestRelease;
  String get activeDns => switch (dnsMode) {
    'google' => '8.8.8.8', 'custom' => customDns,
    'cloudflare_doh' => 'https://cloudflare-dns.com/dns-query',
    'google_doh' => 'https://dns.google/dns-query',
    'quad9_doh' => 'https://dns.quad9.net/dns-query', _ => '1.1.1.1',
  };

  @override
  void initState() {
    super.initState();
    v2ray = V2ray(onStatusChanged: (status) {
      if (!mounted) return;
      final state = status.state.toString().toLowerCase();
      final wasConnected = connected;
      final nowConnected = (state.contains('connected') || state.contains('running')) &&
          !state.contains('disconnected');
      final isStopped = state.contains('disconnected') || state.contains('stopped');
      if (isStopped) _trafficProbeToken++;
      setState(() {
        connected = nowConnected;
        if (isStopped) connected = false;
        connectionInfo = status.state.toString();
      });
      if (!wasConnected && nowConnected) {
        unawaited(_beginSessionTracking());
        unawaited(_verifyTunnelTraffic());
      } else if (wasConnected && isStopped) {
        unawaited(_finishSessionTracking());
      }
      if (wasConnected && isStopped && autoSwitchEnabled &&
          !_networkChangePending && !manualDisconnectRequested && !autoSwitchInProgress) {
        Future<void>.delayed(const Duration(milliseconds: 350), _recoverWithNextServer);
      }
    });
    coreEngine = XrayPluginEngine(v2ray);
    _initializeEngine();
    _loadPersonalConfigs();
    _loadSavedFeeds();
    _loadExcludedApps();
    _loadNetworkSettings();
    _loadSessionHistory();
    _loadLatencyHistory();
    _loadServiceCompatibility();
    _loadServerLifecycle();
    _loadHunterSourceQuality();
    _loadServerSpeeds();
    _startNetworkMonitoring();
  }

  @override
  void dispose() {
    _networkSubscription?.cancel();
    super.dispose();
  }

  void _startNetworkMonitoring() {
    _networkSubscription = Connectivity().onConnectivityChanged.listen(
      _onConnectivityChanged,
      onError: (_) {},
    );
    Connectivity().checkConnectivity().then((results) {
      _networkSignature = _usableNetworkSignature(results);
    }).catchError((_) {});
  }

  String _usableNetworkSignature(List<ConnectivityResult> results) {
    final usable = results
        .where((item) => item != ConnectivityResult.none && item != ConnectivityResult.vpn)
        .map((item) => item.name)
        .toSet()
        .toList()..sort();
    return usable.join(',');
  }

  String _networkTypeLabel() {
    final types = _networkSignature.split(',').where((value) => value.isNotEmpty).toSet();
    if (types.isEmpty) return 'نوع شبکه نامشخص';
    final labels = <String>[];
    if (types.contains('wifi')) labels.add('Wi‑Fi');
    if (types.contains('mobile')) labels.add('اینترنت همراه');
    if (types.contains('ethernet')) labels.add('Ethernet');
    if (types.contains('bluetooth')) labels.add('Bluetooth');
    if (types.contains('other')) labels.add('شبکه دیگر');
    return labels.isEmpty ? types.join(' + ') : labels.join(' + ');
  }

  int _networkAccessTypeCode() {
    final types = _networkSignature.split(',').toSet();
    if (types.contains('mobile')) return 1;
    if (types.contains('wifi')) return 2;
    if (types.contains('ethernet')) return 3;
    return 0;
  }

  NetworkProfile get _activeNetworkProfile => NetworkProfile(
    carrier: selectedCarrier, accessType: _networkAccessTypeCode());

  String _compatibilityKey(String link) => '$link::${_activeNetworkProfile.storageKey}';

  void _onConnectivityChanged(List<ConnectivityResult> results) {
    final next = _usableNetworkSignature(results);
    if (next.isEmpty || next == _networkSignature) return;
    final previous = _networkSignature;
    _networkSignature = next;
    if (previous.isEmpty || !connected || manualDisconnectRequested ||
        !autoReconnectOnNetworkChange || _networkRecoveryInProgress) return;
    _networkChangePending = true;
    final token = ++_networkChangeToken;
    Future<void>.delayed(const Duration(milliseconds: 1800), () {
      if (!mounted || token != _networkChangeToken) return;
      _recoverAfterNetworkChange();
    });
  }

  Future<void> _recoverAfterNetworkChange({int retry = 0}) async {
    if (!mounted || !autoReconnectOnNetworkChange || manualDisconnectRequested ||
        _networkRecoveryInProgress) {
      _networkChangePending = false;
      return;
    }
    if (connectionBusy) {
      if (retry < 5) {
        Future<void>.delayed(const Duration(seconds: 1),
            () => _recoverAfterNetworkChange(retry: retry + 1));
      } else {
        _networkChangePending = false;
      }
      return;
    }
    _networkRecoveryInProgress = true;
    autoSwitchInProgress = true;
    final keepConfig = selectedConfig;
    try {
      if (mounted) setState(() => connectionInfo = 'تغییر شبکه شناسایی شد؛ در حال بازیابی همان سرور…');
      manualDisconnectRequested = true;
      await coreEngine.stop().timeout(const Duration(seconds: 10));
      if (useAetherEngine) await AetherBridge.stop().timeout(const Duration(seconds: 6));
      if (!mounted) return;
      setState(() => connected = false);
      selectedConfig = keepConfig;
      manualDisconnectRequested = false;
      await toggleConnection();
      final deadline = DateTime.now().add(const Duration(seconds: 18));
      while (mounted && DateTime.now().isBefore(deadline) && !connected) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
      if (mounted && !connected) {
        setState(() => connectionInfo = 'شبکه تغییر کرد؛ اتصال خودکار برقرار نشد. سرور انتخابی حفظ شد.');
      } else if (mounted) {
        setState(() => connectionInfo = 'اتصال پس از تغییر شبکه بازیابی شد');
      }
    } catch (error) {
      manualDisconnectRequested = false;
      if (mounted) setState(() {
        connected = false;
        connectionInfo = 'بازیابی پس از تغییر شبکه ناموفق بود: $error';
      });
    } finally {
      manualDisconnectRequested = false;
      autoSwitchInProgress = false;
      _networkRecoveryInProgress = false;
      _networkChangePending = false;
    }
  }

    Future<void> _loadPersonalConfigs() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('click2ray_personal_groups');
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        decoded.forEach((key, value) {
          personalGroups[key] = (value as List).cast<String>();
        });
      });
    } catch (_) {}
  }

  Future<void> _loadSavedFeeds() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('click2ray_subscription_groups');
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        for (final feed in feeds) {
          final saved = decoded[feed['name']];
          if (saved is List) nodesByFeed[feed['name']!] = saved.cast<String>();
        }
        final all = nodesByFeed.values.expand((e) => e).toList();
        final savedSelected = prefs.getString('click2ray_selected_config');
        if (savedSelected != null && all.contains(savedSelected)) selectedConfig = savedSelected;
        final savedPrevious = prefs.getString('click2ray_previous_config');
        if (savedPrevious != null && all.contains(savedPrevious)) previousConfig = savedPrevious;
        if (selectedConfig == null && all.isNotEmpty) selectedConfig = all.first;
        info = '${all.length} کانفیگ ذخیره‌شده بارگذاری شد';
      });
    } catch (_) {}
  }

  Future<void> _saveAllConfigs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('click2ray_subscription_groups', jsonEncode(nodesByFeed));
    await prefs.setString('click2ray_selected_config', selectedConfig ?? '');
    await prefs.setString('click2ray_previous_config', previousConfig ?? '');
  }

  Future<void> _savePersonalConfigs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('click2ray_personal_groups', jsonEncode(personalGroups));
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
    final parsed = links.text.split(RegExp(r'\r?\n')).map((e) => e.trim())
      .where((e) => RegExp(r'^(vless|vmess|trojan|ss|hy2|hysteria2|tuic)://', caseSensitive: false).hasMatch(e)).toSet().toList();
    if (parsed.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('لینک معتبری پیدا نشد')));
      return;
    }
    final group = name.text.trim().isEmpty ? 'کانفیگ‌های شخصی' : name.text.trim();
    setState(() {
      personalGroups.putIfAbsent(group, () => []);
      for (final item in parsed) {
        if (!personalGroups[group]!.contains(item)) personalGroups[group]!.add(item);
      }
    });
    await _savePersonalConfigs();
    await testAllConfigs();
  }

  Future<void> _initializeEngine() async {
    try {
      await coreEngine.initialize();
      var detectedVersion = 'نامشخص';
      try { detectedVersion = await coreEngine.getVersion(); } catch (_) {}
      if (mounted) setState(() {
        engineReady = true;
        coreVersion = detectedVersion;
        connectionInfo = 'موتور اتصال آماده است';
      });
    } catch (e) {
      if (mounted) setState(() => connectionInfo = 'راه‌اندازی موتور ناموفق بود: $e');
    }
  }


  Future<void> _loadServerSpeeds() async {
    final prefs = await SharedPreferences.getInstance();
    final rawDownload = prefs.getString('click2ray_server_download_speeds');
    final rawUpload = prefs.getString('click2ray_server_upload_speeds');
    final rawTimes = prefs.getString('click2ray_server_speed_test_at');
    if (rawDownload == null && rawUpload == null && rawTimes == null) return;
    try {
      final decodedDownload = rawDownload == null ? null : jsonDecode(rawDownload);
      final decodedUpload = rawUpload == null ? null : jsonDecode(rawUpload);
      final decodedTimes = rawTimes == null ? null : jsonDecode(rawTimes);
      if (mounted && (decodedDownload is Map || decodedUpload is Map || decodedTimes is Map)) {
        setState(() {
          if (decodedDownload is Map) {
            for (final entry in decodedDownload.entries) {
              if (entry.value is num && (entry.value as num) > 0) {
                serverDownloadMbps[entry.key.toString()] = (entry.value as num).toDouble();
              }
            }
          }
          if (decodedUpload is Map) {
            for (final entry in decodedUpload.entries) {
              if (entry.value is num && (entry.value as num) > 0) {
                serverUploadMbps[entry.key.toString()] = (entry.value as num).toDouble();
              }
            }
          }
          if (decodedTimes is Map) {
            for (final entry in decodedTimes.entries) {
              if (entry.value is num) {
                serverSpeedTestAtMs[entry.key.toString()] = (entry.value as num).toInt();
              }
            }
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _saveServerSpeeds() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('click2ray_server_download_speeds', jsonEncode(serverDownloadMbps));
    await prefs.setString('click2ray_server_upload_speeds', jsonEncode(serverUploadMbps));
    await prefs.setString('click2ray_server_speed_test_at', jsonEncode(serverSpeedTestAtMs));
  }


  double? _freshServerSpeed(Map<String, double> source, String link) {
    final value = source[link];
    final testedAt = serverSpeedTestAtMs[link];
    if (value == null || testedAt == null) return null;
    final age = DateTime.now().millisecondsSinceEpoch - testedAt;
    if (age < 0 || age > const Duration(hours: 72).inMilliseconds) return null;
    return value;
  }

  Future<void> _loadLatencyHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final rawHistory = prefs.getString('click2ray_latency_history');
    final rawTimes = prefs.getString('click2ray_last_test_at');
    Map<dynamic, dynamic>? decodedHistory;
    Map<dynamic, dynamic>? decodedTimes;
    // Load timestamps independently: a missing/corrupt history must not erase
    // the freshness information used by server ranking.
    try {
      final value = rawHistory == null ? null : jsonDecode(rawHistory);
      if (value is Map) decodedHistory = value;
    } catch (_) {}
    try {
      final value = rawTimes == null ? null : jsonDecode(rawTimes);
      if (value is Map) decodedTimes = value;
    } catch (_) {}
    if (!mounted || (decodedHistory == null && decodedTimes == null)) return;
    setState(() {
      if (decodedHistory != null) {
        for (final entry in decodedHistory!.entries) {
          if (entry.value is List) {
            latencyHistory[entry.key.toString()] =
                (entry.value as List).whereType<num>().map((v) => v.toInt()).toList();
          }
        }
      }
      if (decodedTimes != null) {
        for (final entry in decodedTimes!.entries) {
          if (entry.value is num) {
            lastTestAtMs[entry.key.toString()] = (entry.value as num).toInt();
          }
        }
      }
    });
  }

  Future<void> _loadServiceCompatibility() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('click2ray_service_compatibility');
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map || !mounted) return;
      setState(() {
        for (final entry in decoded.entries) {
          if (entry.value is! Map) continue;
          final values = <String, dynamic>{};
          for (final field in (entry.value as Map).entries) {
            if (field.value is num || field.value is String) values[field.key.toString()] = field.value;
          }
          if (values.isNotEmpty) serviceCompatibility[entry.key.toString()] = values;
        }
      });
    } catch (_) {}
  }

  Future<void> _recordServiceCompatibility(
    String link,
    List<EndpointProbeResult> results, {
    List<MediaAssetProbeResult> mediaResults = const [],
  }) async {
    final instagram = results.where((item) => item.name.startsWith('Instagram')).toList();
    final telegram = results.where((item) => item.name.startsWith('Telegram')).toList();
    final now = DateTime.now().millisecondsSinceEpoch;
    serviceCompatibility[_compatibilityKey(link)] = <String, dynamic>{
      'instagramPassed': instagram.where((item) => item.httpsSucceeded).length,
      'instagramTotal': instagram.length,
      'telegramPassed': telegram.where((item) => item.httpsSucceeded).length,
      'telegramTotal': telegram.length,
      'instagramMediaPassed': mediaResults.where((item) => item.name.startsWith('Instagram') && item.passed).length,
      'instagramMediaTotal': mediaResults.where((item) => item.name.startsWith('Instagram')).length,
      'telegramMediaPassed': mediaResults.where((item) => item.name.startsWith('Telegram') && item.passed).length,
      'telegramMediaTotal': mediaResults.where((item) => item.name.startsWith('Telegram')).length,
      'networkProfile': _activeNetworkProfile.storageKey,
      'testedAt': now,
    };
    if (mounted) setState(() {});
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('click2ray_service_compatibility', jsonEncode(serviceCompatibility));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('نتیجه تست در حافظه برنامه ثبت شد، اما ذخیره دائمی آن ناموفق بود.')),
        );
      }
    }
  }

  String _serviceCompatibilityLabel(String link) {
    final sample = serviceCompatibility[_compatibilityKey(link)];
    if (sample == null) return 'سازگاری سرویس تست نشده';
    if ((sample['networkProfile'] ?? '') != _activeNetworkProfile.storageKey) {
      return 'برای این نوع شبکه آزمایش نشده';
    }
    final testedAt = sample['testedAt'] ?? 0;
    final age = DateTime.now().millisecondsSinceEpoch - testedAt;
    if (age > const Duration(hours: 72).inMilliseconds) return 'نتیجه سازگاری قدیمی';
    final igTotal = sample['instagramTotal'] ?? 0;
    final tgTotal = sample['telegramTotal'] ?? 0;
    if (igTotal == 0 || tgTotal == 0) return 'داده سازگاری ناقص';
    final ig = (sample['instagramPassed'] ?? 0) / igTotal;
    final tg = (sample['telegramPassed'] ?? 0) / tgTotal;
    final igMediaTotal = sample['instagramMediaTotal'] as int? ?? 0;
    final tgMediaTotal = sample['telegramMediaTotal'] as int? ?? 0;
    final mediaScore = igMediaTotal + tgMediaTotal == 0 ? null :
      (((sample['instagramMediaPassed'] as int? ?? 0) / (igMediaTotal == 0 ? 1 : igMediaTotal)) * 75 +
       ((sample['telegramMediaPassed'] as int? ?? 0) / (tgMediaTotal == 0 ? 1 : tgMediaTotal)) * 25);
    final score = mediaScore == null ? (ig * 75) + (tg * 25) : ((ig * 75 + tg * 25) * 0.5) + (mediaScore * 0.5);
    if (score >= 85) return 'سازگاری سرویس خوب';
    if (score >= 60) return 'سازگاری سرویس متوسط';
    return 'سازگاری سرویس ضعیف';
  }

  double _serviceCompatibilityPenalty(String link) {
    final sample = serviceCompatibility[_compatibilityKey(link)];
    // Unknown or stale compatibility is not treated as proven-good.
    // The small uncertainty penalty is equal for all untested profiles.
    if (sample == null) return 25.0;
    if ((sample['networkProfile'] ?? '') != _activeNetworkProfile.storageKey) return 25.0;
    final testedAt = sample['testedAt'] ?? 0;
    final age = DateTime.now().millisecondsSinceEpoch - testedAt;
    if (age > const Duration(hours: 72).inMilliseconds || age < 0) return 20.0;
    final igTotal = sample['instagramTotal'] ?? 0;
    final tgTotal = sample['telegramTotal'] ?? 0;
    if (igTotal <= 0 || tgTotal <= 0) return 25.0;
    final igFailure = (1 - ((sample['instagramPassed'] ?? 0) / igTotal).clamp(0.0, 1.0)).toDouble();
    final tgFailure = (1 - ((sample['telegramPassed'] ?? 0) / tgTotal).clamp(0.0, 1.0)).toDouble();
    final igMediaTotal = sample['instagramMediaTotal'] as int? ?? 0;
    final tgMediaTotal = sample['telegramMediaTotal'] as int? ?? 0;
    final igMediaFailure = igMediaTotal == 0 ? 0.0 :
        (1 - ((sample['instagramMediaPassed'] as int? ?? 0) / igMediaTotal).clamp(0.0, 1.0));
    final tgMediaFailure = tgMediaTotal == 0 ? 0.0 :
        (1 - ((sample['telegramMediaPassed'] as int? ?? 0) / tgMediaTotal).clamp(0.0, 1.0));
    final freshness = age <= const Duration(hours: 6).inMilliseconds
        ? 1.0
        : age <= const Duration(hours: 24).inMilliseconds ? 0.75 : 0.4;
    // Real image retrieval is weighted more heavily than a generic HTTPS response.
    return (((igFailure * 55) + (tgFailure * 15) +
        (igMediaFailure * 110) + (tgMediaFailure * 35)) * freshness).toDouble();
  }

  Future<void> _loadHunterSourceQuality() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final rawSources = prefs.getString('click2ray_config_sources');
      final rawQuality = prefs.getString('click2ray_source_quality');
      final sources = rawSources == null ? null : jsonDecode(rawSources);
      final quality = rawQuality == null ? null : jsonDecode(rawQuality);
      if (!mounted) return;
      setState(() {
        if (sources is Map) {
          for (final entry in sources.entries) {
            configSourceByLink[entry.key.toString()] = entry.value.toString();
          }
        }
        if (quality is Map) {
          for (final entry in quality.entries) {
            if (entry.value is List) {
              sourceQualityHistory[entry.key.toString()] =
                  (entry.value as List).whereType<num>().map((v) => v.toInt()).toList();
            }
          }
        }
      });
    } catch (_) {}
  }

  void _recordHunterSourceOutcome(String source, bool success) {
    if (source.isEmpty) return;
    final samples = sourceQualityHistory.putIfAbsent(source, () => <int>[]);
    samples.add(success ? 1 : -1);
    if (samples.length > 30) samples.removeAt(0);
  }

  double _sourceQualityPenalty(String link) {
    final source = configSourceByLink[link];
    if (source == null) return 0;
    final samples = sourceQualityHistory[source] ?? const <int>[];
    if (samples.isEmpty) return 0;
    final successes = samples.where((value) => value > 0).length;
    final rate = successes / samples.length;
    // Keep source reputation a modest tie-breaker; local server tests dominate.
    return ((1 - rate) * 35).clamp(0.0, 35.0).toDouble();
  }

  Future<void> _saveHunterSourceQuality() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('click2ray_config_sources', jsonEncode(configSourceByLink));
    await prefs.setString('click2ray_source_quality', jsonEncode(sourceQualityHistory));
  }

  void _recordLatencySample(String link, int delay) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final samples = latencyHistory.putIfAbsent(link, () => <int>[]);
    samples.add(delay);
    if (samples.length > 5) samples.removeAt(0);
    lastTestAtMs[link] = now;
    final lifecycle = serverLifecycle.putIfAbsent(link, () => <String, int>{});
    lifecycle.putIfAbsent('firstSeenAt', () => now);
    if (delay > 0) {
      lifecycle['lastSuccessAt'] = now;
    } else {
      lifecycle['lastFailureAt'] = now;
    }
  }

  Future<void> _loadServerLifecycle() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('click2ray_server_lifecycle');
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map || !mounted) return;
      setState(() {
        for (final entry in decoded.entries) {
          if (entry.value is! Map) continue;
          final values = <String, int>{};
          for (final field in (entry.value as Map).entries) {
            if (field.value is num) values[field.key.toString()] = (field.value as num).toInt();
          }
          if (values.isNotEmpty) serverLifecycle[entry.key.toString()] = values;
        }
      });
    } catch (_) {}
  }

  Future<void> _saveServerLifecycle() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('click2ray_server_lifecycle', jsonEncode(serverLifecycle));
  }

  String _serverObservedAgeLabel(String link) {
    final firstSeen = serverLifecycle[link]?['firstSeenAt'];
    if (firstSeen == null) return 'هنوز سابقه مشاهده ندارد';
    final age = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(firstSeen));
    if (age.isNegative) return 'زمان مشاهده نامعتبر';
    if (age.inMinutes < 1) return 'کمتر از یک دقیقه';
    if (age.inHours < 1) return '${age.inMinutes} دقیقه';
    if (age.inDays < 1) return '${age.inHours} ساعت';
    return '${age.inDays} روز';
  }

  double _serverHealthScore(String link) {
    final samples = latencyHistory[link] ?? const <int>[];
    if (samples.isEmpty) return 0;
    final successes = samples.where((value) => value > 0).length;
    final successRate = successes / samples.length;
    final lastSuccess = serverLifecycle[link]?['lastSuccessAt'];
    final freshness = lastSuccess == null
        ? 0.0
        : (1 - (DateTime.now().millisecondsSinceEpoch - lastSuccess) /
            const Duration(hours: 24).inMilliseconds).clamp(0.0, 1.0);
    // Health reflects recent local observations, not the server's claimed uptime.
    return (successRate * 75 + freshness * 25).clamp(0.0, 100.0).toDouble();
  }

  String _serverHealthLabel(String link) {
    final samples = latencyHistory[link] ?? const <int>[];
    if (samples.isEmpty) return 'سلامت نامشخص';
    if (samples.length < 3) return 'داده سلامت ناکافی';
    final score = _serverHealthScore(link);
    if (score >= 85) return 'سالم';
    if (score >= 65) return 'قابل‌قبول';
    if (score >= 40) return 'ناپایدار';
    return 'ناسالم';
  }

  Future<void> _saveLatencyHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('click2ray_latency_history', jsonEncode(latencyHistory));
    await prefs.setString('click2ray_last_test_at', jsonEncode(lastTestAtMs));
    await _saveServerLifecycle();
  }

  LatencyAggregate _latencyAggregate(String link) =>
      LatencyAggregate.from(latencyHistory[link] ?? const <int>[]);

  double _jitterMs(String link) => _latencyAggregate(link).jitterMs;

  int? _medianLatency(String link) => _latencyAggregate(link).medianMs;

  double _lastTestAgePenalty(String link) {
    final testedAt = lastTestAtMs[link];
    if (testedAt == null) return 90;
    final age = DateTime.now().millisecondsSinceEpoch - testedAt;
    if (age <= const Duration(minutes: 15).inMilliseconds) return 0;
    if (age <= const Duration(hours: 1).inMilliseconds) return 15;
    if (age <= const Duration(hours: 6).inMilliseconds) return 40;
    if (age <= const Duration(hours: 24).inMilliseconds) return 85;
    return 150;
  }

  double _stabilityScore(String link) {
    final aggregate = _latencyAggregate(link);
    if (aggregate.totalSamples == 0) return 35;
    final successRate = aggregate.successRatio * 100;
    final median = aggregate.medianMs ?? 1;
    final jitterPenalty = aggregate.successfulSamples.length < 2
        ? 0.0
        : ((aggregate.jitterMs / median) * 35).clamp(0.0, 35.0).toDouble();
    // Few rounds lower confidence rather than being mistaken for proven stability.
    final confidencePenalty = aggregate.totalSamples < 3
        ? (3 - aggregate.totalSamples) * 8.0 : 0.0;
    return (successRate - jitterPenalty - confidencePenalty)
        .clamp(0.0, 100.0).toDouble();
  }

  ClickAiObservation _clickAiObservation(String link) {
    final sample = serviceCompatibility[_compatibilityKey(link)];
    double? serviceScore;
    if (sample != null &&
        (sample['networkProfile'] ?? '') == _activeNetworkProfile.storageKey) {
      final testedAt = sample['testedAt'] ?? 0;
      final age = DateTime.now().millisecondsSinceEpoch - testedAt;
      final isFresh = age >= 0 && age <= const Duration(hours: 72).inMilliseconds;
      final igTotal = sample['instagramTotal'] ?? 0;
      final tgTotal = sample['telegramTotal'] ?? 0;
      if (isFresh && igTotal > 0 && tgTotal > 0) {
        final ig = ((sample['instagramPassed'] ?? 0) / igTotal).clamp(0.0, 1.0);
        final tg = ((sample['telegramPassed'] ?? 0) / tgTotal).clamp(0.0, 1.0);
        final igMediaTotal = sample['instagramMediaTotal'] as int? ?? 0;
        final tgMediaTotal = sample['telegramMediaTotal'] as int? ?? 0;
        final mediaTotal = igMediaTotal + tgMediaTotal;
        final mediaScore = mediaTotal == 0 ? null :
          (((sample['instagramMediaPassed'] as int? ?? 0) / (igMediaTotal == 0 ? 1 : igMediaTotal)) * 75 +
           ((sample['telegramMediaPassed'] as int? ?? 0) / (tgMediaTotal == 0 ? 1 : tgMediaTotal)) * 25);
        serviceScore = mediaScore == null ? (ig * 75 + tg * 25).toDouble() :
          (((ig * 75 + tg * 25) * 0.5) + (mediaScore * 0.5)).toDouble();
      }
    }
    final testedAt = lastTestAtMs[link];
    return ClickAiObservation(
      id: link,
      pingMs: _medianLatency(link) ?? delays[link] ?? -1,
      stabilityScore: _stabilityScore(link),
      jitterMs: _jitterMs(link),
      sampleCount: (latencyHistory[link] ?? const <int>[]).length,
      lastTestAt: testedAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(testedAt),
      downloadMbps: _freshServerSpeed(serverDownloadMbps, link),
      uploadMbps: _freshServerSpeed(serverUploadMbps, link),
      serviceCompatibilityScore: serviceScore,
      sourceQualityPenalty: _sourceQualityPenalty(link),
    );
  }

  double _serverRankCost(String link) {
    if (!clickAiEnabled) {
      final delay = _medianLatency(link) ?? delays[link] ?? -1;
      if (delay <= 0) return 1000000000;
      final reliabilityPenalty = (100 - _stabilityScore(link)) * 2.5;
      final jitterPenalty = _jitterMs(link) * 0.35;
      final freshnessPenalty = _lastTestAgePenalty(link);
      final measuredSpeed = _freshServerSpeed(serverDownloadMbps, link);
      final measuredUpload = _freshServerSpeed(serverUploadMbps, link);
      final speedPenalty = measuredSpeed == null
          ? 20.0
          : (15.0 / measuredSpeed).clamp(0.0, 45.0).toDouble();
      final uploadPenalty = measuredUpload == null
          ? 10.0
          : (12.0 / measuredUpload).clamp(0.0, 30.0).toDouble();
      return delay + reliabilityPenalty + jitterPenalty +
          freshnessPenalty + speedPenalty + uploadPenalty + _sourceQualityPenalty(link) +
          _serviceCompatibilityPenalty(link);
    }
    return _clickAiEngine.evaluate(_clickAiObservation(link)).cost;
  }

  String _stabilityLabel(String link) {
    final samples = latencyHistory[link] ?? const <int>[];
    if (samples.length < 3) return 'داده پایداری ناکافی';
    final score = _stabilityScore(link);
    if (score >= 85) return 'پایداری عالی';
    if (score >= 65) return 'پایداری خوب';
    if (score >= 40) return 'پایداری متوسط';
    return 'ناپایدار';
  }

  String _lastTestAgeLabel(String link) {
    final testedAt = lastTestAtMs[link];
    if (testedAt == null) return 'هنوز تست نشده';
    final age = DateTime.now().difference(
      DateTime.fromMillisecondsSinceEpoch(testedAt),
    );
    if (age.isNegative) return 'زمان ثبت تست نامعتبر است';
    if (age.inMinutes < 1) return 'همین الان';
    if (age.inHours < 1) return '${age.inMinutes} دقیقه پیش';
    if (age.inDays < 1) return '${age.inHours} ساعت پیش';
    return '${age.inDays} روز پیش';
  }

  Future<void> _showServerRankingDetails(String link) async {
    final samples = latencyHistory[link] ?? const <int>[];
    final successful = samples.where((value) => value > 0).length;
    final successRate = samples.isEmpty ? 0.0 : successful / samples.length * 100;
    final delay = _medianLatency(link) ?? delays[link] ?? -1;
    final jitter = _jitterMs(link);
    final stability = _stabilityScore(link);
    final measuredSpeed = _freshServerSpeed(serverDownloadMbps, link);
    final measuredUpload = _freshServerSpeed(serverUploadMbps, link);
    final freshnessPenalty = _lastTestAgePenalty(link);
    final reliabilityPenalty = (100 - stability) * 2.5;
    final jitterPenalty = jitter * 0.35;
    final speedPenalty = measuredSpeed == null
        ? 20.0
        : (15.0 / measuredSpeed).clamp(0.0, 45.0).toDouble();
    final uploadPenalty = measuredUpload == null
        ? 10.0
        : (12.0 / measuredUpload).clamp(0.0, 30.0).toDouble();
    final servicePenalty = _serviceCompatibilityPenalty(link);
    final rankCost = _serverRankCost(link);

    Widget metric(String title, String value, {Color? color}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        Expanded(child: Text(title, style: const TextStyle(fontSize: 12, color: Colors.white70))),
        Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: color ?? Colors.white)),
      ]),
    );

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('چرا این سرور این رتبه را دارد؟'),
        content: SizedBox(
          width: 430,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(label(link, 0), maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                metric('پینگ آخرین تست', delay > 0 ? '$delay ms' : 'ناموفق / تست‌نشده',
                  color: delay > 0 ? Colors.lightGreenAccent : Colors.orangeAccent),
                metric('امتیاز پایداری', '${stability.toStringAsFixed(0)} از ۱۰۰'),
                metric('جیتر (نوسان پینگ)', samples.where((v) => v > 0).length < 2
                    ? 'داده کافی نیست' : '${jitter.toStringAsFixed(1)} ms'),
                metric('موفقیت نمونه‌ها', samples.isEmpty
                    ? 'بدون نمونه' : '${successful} از ${samples.length} · ${successRate.toStringAsFixed(0)}٪'),
                metric('سن مشاهده در برنامه', _serverObservedAgeLabel(link)),
                metric('وضعیت سلامت سرور', _serverHealthLabel(link)),
                metric('امتیاز سلامت بر پایه تست‌های محلی', '${_serverHealthScore(link).toStringAsFixed(0)} از ۱۰۰'),
                metric('آخرین آزمایش', _lastTestAgeLabel(link)),
                metric('سازگاری تلگرام و اینستاگرام', _serviceCompatibilityLabel(link)),
                metric('جریمه ناسازگاری سرویس‌ها', serviceCompatibility.containsKey(_compatibilityKey(link))
                    ? servicePenalty.toStringAsFixed(1) : 'هنوز آزمایش نشده'),
                metric('سرعت دانلود ثبت‌شده', measuredSpeed == null
                    ? 'اندازه‌گیری نشده / قدیمی' : '${_formatMbps(measuredSpeed)} Mbps'),
                metric('سرعت آپلود ثبت‌شده', measuredUpload == null
                    ? 'اندازه‌گیری نشده / قدیمی' : '${_formatMbps(measuredUpload)} Mbps'),
                const Divider(height: 18, color: Colors.white24),
                if (!clickAiEnabled) ...[
                  const Text('اجزای امتیاز رتبه‌بندی', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 4),
                  metric('جریمه ناپایداری', '${reliabilityPenalty.toStringAsFixed(1)}'),
                  metric('جریمه جیتر', '${jitterPenalty.toStringAsFixed(1)}'),
                  metric('جریمه قدیمی بودن تست', '${freshnessPenalty.toStringAsFixed(1)}'),
                  metric('جریمه سرعت دانلود', '${speedPenalty.toStringAsFixed(1)}'),
                  metric('جریمه سرعت آپلود', '${uploadPenalty.toStringAsFixed(1)}'),
                  metric('جریمه سازگاری برنامه‌ها', '${servicePenalty.toStringAsFixed(1)}'),
                ] else ...[
                  const Text('تحلیل Click AI', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 4),
                  metric('اطمینان تصمیم', '${_clickAiEngine.evaluate(_clickAiObservation(link)).confidence.toStringAsFixed(0)}٪'),
                  metric('تحلیل', _clickAiEngine.evaluate(_clickAiObservation(link)).reason),
                ],
                metric('امتیاز نهایی رتبه‌بندی',
                  rankCost >= 1000000000 ? 'فعلاً رتبه ندارد' : rankCost.toStringAsFixed(1),
                  color: const Color(0xFF48D8F0)),
                const SizedBox(height: 8),
                const Text(
                  'عدد نهایی یک هزینه رتبه‌بندی داخلی است و هرچه کمتر باشد، سرور بالاتر قرار می‌گیرد. نتیجه سازگاری از آزمون DNS و HTTPS همین برنامه هنگام اتصال ثبت می‌شود و جای تست واقعی رابط کاربری اینستاگرام و تلگرام را نمی‌گیرد. داده قدیمی پس از ۷۲ ساعت از جریمه رتبه‌بندی کنار گذاشته می‌شود.',
                  style: TextStyle(fontSize: 10, color: Colors.white60, height: 1.5),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('بستن')),
          if (delay <= 0)
            FilledButton(
              onPressed: testing || testingGroups.isNotEmpty || testingSingleConfigs.isNotEmpty
                  ? null : () {
                    Navigator.pop(ctx);
                    _selectAndTestConfig(link);
                  },
              child: const Text('تست این سرور'),
            ),
        ],
      ),
    );
  }

  String _formatMbps(double value) => value >= 100
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1);

  Future<void> _runDownloadSpeedTest() async {
    if (!connected || speedTestBusy) return;
    // Aether mode excludes the app UID from Android's VPN. A probe from this
    // process would bypass both Xray and Aether, so never report it as VPN speed.
    if (useAetherEngine) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('در حالت Aether، آزمون سرعت این برنامه از مسیر تونل قابل‌اندازه‌گیری نیست.'),
      ));
      return;
    }
    final testedServer = selectedConfig;
    if (testedServer == null) return;
    setState(() {
      speedTestBusy = true;
      lastDownloadMbps = null;
      lastUploadMbps = null;
      lastSpeedTestServer = label(testedServer, 0);
      lastSpeedTestAt = null;
    });
    final client = http.Client();
    final downloadWatch = Stopwatch();
    final uploadWatch = Stopwatch();
    double? downloadMbps;
    try {
      final downloadUri = Uri.parse('https://speed.cloudflare.com/__down?bytes=5000000');
      final downloadRequest = http.Request('GET', downloadUri)
        ..headers.addAll(const {
          'Cache-Control': 'no-cache, no-store',
          'Pragma': 'no-cache',
        });
      final downloadResponse = await client.send(downloadRequest)
          .timeout(const Duration(seconds: 25));
      if (downloadResponse.statusCode != 200) {
        throw HttpException('دریافت داده آزمون دانلود کامل نشد (HTTP ${downloadResponse.statusCode})');
      }
      // Start after response headers so DNS/TLS setup does not dominate download throughput.
      downloadWatch.start();
      var received = 0;
      await for (final chunk in downloadResponse.stream.timeout(const Duration(seconds: 25))) {
        received += chunk.length;
      }
      downloadWatch.stop();
      if (received < 500000) {
        throw const FormatException('حجم داده دانلودشده برای محاسبه سرعت کافی نبود');
      }
      final downloadSeconds = downloadWatch.elapsedMicroseconds / 1000000;
      if (downloadSeconds <= 0) throw const FormatException('زمان‌سنج دانلود معتبر نیست');
      final measuredDownloadMbps = received * 8 / downloadSeconds / 1000000;
      downloadMbps = measuredDownloadMbps;
      serverDownloadMbps[testedServer] = measuredDownloadMbps;
      serverUploadMbps.remove(testedServer);
      serverSpeedTestAtMs[testedServer] = DateTime.now().millisecondsSinceEpoch;
      if (mounted) setState(() {
        lastDownloadMbps = measuredDownloadMbps;
        lastSpeedTestAt = DateTime.now();
      });
      try { await _saveServerSpeeds(); } catch (_) {}

      // Cloudflare's measurement endpoint accepts a bounded POST body.
      const uploadBytes = 5000000;
      final uploadUri = Uri.parse('https://speed.cloudflare.com/__up?bytes=$uploadBytes');
      final uploadRequest = http.Request('POST', uploadUri)
        ..headers.addAll(const {
          'Content-Type': 'application/octet-stream',
          'Cache-Control': 'no-cache, no-store',
          'Pragma': 'no-cache',
        })
        ..bodyBytes = Uint8List(uploadBytes);
      uploadWatch.start();
      final uploadResponse = await client.send(uploadRequest)
          .timeout(const Duration(seconds: 35));
      if (uploadResponse.statusCode != 200) {
        throw HttpException('پذیرش داده آزمون آپلود کامل نشد (HTTP ${uploadResponse.statusCode})');
      }
      await uploadResponse.stream.drain<void>().timeout(const Duration(seconds: 8));
      uploadWatch.stop();
      final uploadSeconds = uploadWatch.elapsedMicroseconds / 1000000;
      if (uploadSeconds <= 0) throw const FormatException('زمان‌سنج آپلود معتبر نیست');
      final uploadMbps = uploadBytes * 8 / uploadSeconds / 1000000;
      if (!mounted) return;
      setState(() {
        lastUploadMbps = uploadMbps;
        lastSpeedTestAt = DateTime.now();
        lastSpeedTestServer = label(testedServer, 0);
        serverDownloadMbps[testedServer] = measuredDownloadMbps;
