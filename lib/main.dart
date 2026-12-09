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
import 'package:openvpn_flutter/openvpn_flutter.dart';
import 'core/xray_proxy_chain.dart';
import 'core/aether_bridge.dart';
import 'core/xray_aether_router.dart';
import 'core/core_engine.dart';
import 'core/github_config_hunter.dart';
import 'core/config_forge.dart';
import 'core/connection_quality_monitor.dart';
import 'core/vpngate_catalog.dart';
import 'core/config_validation.dart';
import 'core/network_security_audit.dart';
import 'core/network_endpoint_diagnostics.dart';
import 'core/media_asset_diagnostics.dart';
import 'core/instagram_diagnostics.dart';
import 'core/network_profiles.dart';
import 'core/click_ai_engine.dart';
import 'core/latency_aggregate.dart';
import 'core/quick_connect_planner.dart';
import 'core/update_checker.dart';
import 'core/update_installer.dart';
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
  final QuickConnectPlanner _quickConnectPlanner = const QuickConnectPlanner();
  late final OpenVPN _openVpn;
  String _activeVpnEngine = 'xray';
  bool _vpnGateLoading = false;
  List<VpnGateServer> _vpnGateServers = <VpnGateServer>[];
  DateTime? _vpnGateFetchedAt;
  String _vpnGateStatus = 'برای دریافت فهرست عمومی VPN Gate آماده است';
  Future<void> _quickConnectDataReady = Future<void>.value();
  String? _lastSuccessfulConfig;
  int? _lastSuccessfulAtMs;
  String? _lastSuccessfulNetworkProfileKey;
  bool _quickConnectInProgress = false;
  bool _backgroundHunterRunning = false;
  bool _instagramQuickProbeBusy = false;
  bool _sessionQualityProbeBusy = false;
  Timer? _qualityMonitorTimer;
  final ConnectionQualityMonitor _connectionQualityMonitor = ConnectionQualityMonitor();
  bool _instagramFailoverRequested = false;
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
  bool _tunnelTrafficVerified = false;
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
  bool _aetherFallbackActive = false;
  bool get _activeUsesAether => connected && useAetherEngine && !_aetherFallbackActive;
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
  bool updateDownloadBusy = false;
  double updateDownloadProgress = 0;
  String updateDownloadStatus = '';
  String? downloadedApkPath;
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
    _openVpn = OpenVPN(
      onVpnStageChanged: (stage, raw) {
        if (!mounted || _activeVpnEngine != 'openvpn') return;
        final wasConnected = connected;
        final nowConnected = stage.isConnected;
        setState(() {
          connected = nowConnected;
          _tunnelTrafficVerified = false;
          connectionInfo = 'OpenVPN · $stage';
          if (stage.isDisconnected) connected = false;
        });
        if (!wasConnected && nowConnected) {
          unawaited(_beginSessionTracking());
          unawaited(_verifyOpenVpnTraffic());
        } else if (wasConnected && stage.isDisconnected) {
          unawaited(_finishSessionTracking());
        }
      },
    );
    _openVpn.initialize();
    v2ray = V2ray(onStatusChanged: (status) {
      if (!mounted) return;
      final state = status.state.toString().toLowerCase();
      final wasConnected = connected;
      final nowConnected = (state.contains('connected') || state.contains('running')) &&
          !state.contains('disconnected');
      final isStopped = state.contains('disconnected') || state.contains('stopped');
      if (isStopped && _activeVpnEngine == 'xray') {
        _qualityMonitorTimer?.cancel();
        _qualityMonitorTimer = null;
        _connectionQualityMonitor.resetSession();
        _trafficProbeToken++;
        _aetherFallbackActive = false;
      }
      setState(() {
        connected = nowConnected;
        if (!nowConnected || isStopped) _tunnelTrafficVerified = false;
        if (isStopped) connected = false;
        connectionInfo = status.state.toString();
      });
      if (!wasConnected && nowConnected) {
        unawaited(_beginSessionTracking());
        unawaited(_verifyTunnelTraffic());
        Future<void>.delayed(const Duration(seconds: 8), () {
          if (mounted && connected && !_activeUsesAether) {
            unawaited(_runBackgroundHunterDiscovery());
          }
        });
      } else if (wasConnected && isStopped) {
        unawaited(_finishSessionTracking());
      }
      if (wasConnected && isStopped && autoSwitchEnabled &&
          !_networkChangePending && !manualDisconnectRequested &&
          !_quickConnectInProgress && !autoSwitchInProgress) {
        Future<void>.delayed(const Duration(milliseconds: 350), _recoverWithNextServer);
      }
    });
    coreEngine = XrayPluginEngine(v2ray);
    _initializeEngine();
    _quickConnectDataReady = _loadQuickConnectData();
    _loadExcludedApps();
    _loadSessionHistory();
    _loadHunterSourceQuality();
    _startNetworkMonitoring();
  }

  @override
  void dispose() {
    _networkSubscription?.cancel();
    _qualityMonitorTimer?.cancel();
    _openVpn.dispose();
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
      await _toggleConnectionSingleAttempt();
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

  Future<void> _loadQuickConnectData() async {
    // Load local history and saved profiles before the first one-tap decision.
    await Future.wait<void>([
      _loadPersonalConfigs(),
      _loadSavedFeeds(),
      _loadNetworkSettings(),
      _loadLatencyHistory(),
      _loadServiceCompatibility(),
      _loadServerLifecycle(),
      _loadServerSpeeds(),
    ]);
    try {
      _networkSignature = _usableNetworkSignature(
          await Connectivity().checkConnectivity());
    } catch (_) {}
    await _loadLastSuccessfulConfig();
  }

  Future<void> _loadLastSuccessfulConfig() async {
    final prefs = await SharedPreferences.getInstance();
    _lastSuccessfulConfig = prefs.getString('click2ray_last_successful_config');
    _lastSuccessfulAtMs = prefs.getInt('click2ray_last_successful_at');
    _lastSuccessfulNetworkProfileKey =
        prefs.getString('click2ray_last_successful_network_profile');
  }

  Future<void> _rememberSuccessfulConfig(String config) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    _lastSuccessfulConfig = config;
    _lastSuccessfulAtMs = now;
    _lastSuccessfulNetworkProfileKey = _activeNetworkProfile.storageKey;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('click2ray_last_successful_config', config);
      await prefs.setInt('click2ray_last_successful_at', now);
      await prefs.setString('click2ray_last_successful_network_profile',
          _lastSuccessfulNetworkProfileKey!);
    } catch (_) {
      // The active VPN session must not depend on persistence availability.
    }
  }

  List<String> _planQuickConnectCandidates() {
    final configs = <String>{
      ...nodesByFeed.values.expand((items) => items),
      ...personalGroups.values.expand((items) => items),
      if (_lastSuccessfulConfig != null) _lastSuccessfulConfig!,
      if (selectedConfig != null) selectedConfig!,
    };
    final now = DateTime.now();
    final candidates = configs.map((link) {
      final preflight = const ConfigPreflightValidator().validate(link);
      final testedAtMs = lastTestAtMs[link];
      final sameNetworkProfile =
          _lastSuccessfulNetworkProfileKey == _activeNetworkProfile.storageKey;
      final lastConnectedAt = link == _lastSuccessfulConfig &&
              _lastSuccessfulAtMs != null && sameNetworkProfile
          ? DateTime.fromMillisecondsSinceEpoch(_lastSuccessfulAtMs!)
          : null;
      return QuickConnectCandidate(
        id: link,
        structurallyValid: preflight.valid,
        score: _serverRankCost(link),
        pingMs: _medianLatency(link) ?? delays[link],
        lastTestAt: testedAtMs == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(testedAtMs),
        lastConnectedAt: lastConnectedAt,
        lastProbeSucceeded: latencyHistory[link]?.isNotEmpty == true
            ? latencyHistory[link]!.last > 0
            : (delays[link] == null ? null : delays[link]! > 0),
      );
    }).toList();
    // A changed manual selection takes precedence over the remembered tunnel.
    final preferredLastSuccess =
        (selectedConfig == null || selectedConfig == _lastSuccessfulConfig) &&
                _lastSuccessfulNetworkProfileKey == _activeNetworkProfile.storageKey
            ? _lastSuccessfulConfig
            : null;
    return _quickConnectPlanner.rank(
      candidates,
      now: now,
      lastSuccessfulId: preferredLastSuccess,
      fallbackId: selectedConfig,
      limit: 3,
    );
  }

  bool _hasFreshQuickProbe(Iterable<String> links) {
    final now = DateTime.now();
    return links.any((link) {
      final testedAt = lastTestAtMs[link];
      final ping = _medianLatency(link) ?? delays[link] ?? -1;
      final latestProbe = latencyHistory[link]?.isNotEmpty == true
          ? latencyHistory[link]!.last
          : (delays[link] ?? ping);
      if (testedAt == null || ping <= 0 || latestProbe <= 0) return false;
      final age = now.difference(DateTime.fromMillisecondsSinceEpoch(testedAt));
      return !age.isNegative && age <= const Duration(hours: 72);
    });
  }

  Future<void> _probeQuickConnectCandidates(List<String> links) async {
    final targets = links.take(5).toList();
    final results = await Future.wait(targets.map((link) async {
      try {
        final parsed = V2ray.parseFromURL(link);
        final delay = await coreEngine.getServerDelay(
          config: parsed.getFullConfiguration(),
        ).timeout(const Duration(milliseconds: 4000));
        return MapEntry(link, delay > 0 ? delay : -1);
      } catch (_) {
        return MapEntry(link, -1);
      }
    }));
    for (final result in results) {
      delays[result.key] = result.value;
      _recordLatencySample(result.key, result.value);
    }
    await _saveLatencyHistory();
  }

  bool _hasRecentSuccessfulTunnel() {
    if (_lastSuccessfulConfig == null || _lastSuccessfulAtMs == null ||
        _lastSuccessfulNetworkProfileKey != _activeNetworkProfile.storageKey) {
      return false;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final age = now - _lastSuccessfulAtMs!;
    final lastProbeAt = lastTestAtMs[_lastSuccessfulConfig!];
    final latestProbe = latencyHistory[_lastSuccessfulConfig!]?.isNotEmpty == true
        ? latencyHistory[_lastSuccessfulConfig!]!.last
        : (delays[_lastSuccessfulConfig!] ?? -1);
    final latestProbeFailed = lastProbeAt != null &&
        lastProbeAt > _lastSuccessfulAtMs! && latestProbe <= 0;
    return !latestProbeFailed && age >= 0 &&
        age <= const Duration(hours: 12).inMilliseconds &&
        const ConfigPreflightValidator().validate(_lastSuccessfulConfig!).valid;
  }

  Future<List<String>> _prepareQuickConnectCandidates() async {
    if (proxyChainConfigs.isNotEmpty) {
      return <String>[selectedConfig ?? proxyChainConfigs.first];
    }
    var candidates = _planQuickConnectCandidates();
    if (_hasRecentSuccessfulTunnel() || _hasFreshQuickProbe(candidates)) return candidates;

    var allConfigs = <String>{
      ...nodesByFeed.values.expand((items) => items),
      ...personalGroups.values.expand((items) => items),
      if (_lastSuccessfulConfig != null) _lastSuccessfulConfig!,
      if (selectedConfig != null) selectedConfig!,
    };
    allConfigs.removeWhere((link) =>
        !const ConfigPreflightValidator().validate(link).valid);

    if (allConfigs.isEmpty) {
      if (mounted) setState(() => connectionInfo = 'سرور آماده‌ای ذخیره نشده؛ در حال پیدا کردن مسیرهای اولیه…');
      final hunter = InternetConfigHunter();
      try {
        final report = await hunter.discoverQuick(onProgress: (message) {
          if (mounted && _quickConnectInProgress) {
            setState(() => connectionInfo = 'پیدا کردن مسیر اولیه: $message');
          }
        }).timeout(const Duration(seconds: 5));
        if (!mounted) return const <String>[];
        final group = personalGroups.putIfAbsent('شکار خودکار', () => <String>[]);
        for (final raw in report.configs) {
          final link = raw.trim();
          if (link.isEmpty || allConfigs.contains(link) || allConfigs.length >= 18) continue;
          if (!const ConfigPreflightValidator().validate(link).valid) continue;
          try {
            V2ray.parseFromURL(link).getFullConfiguration();
            allConfigs.add(link);
            group.add(link);
            configSourceByLink[link] = report.configSources[link] ?? 'منبع عمومی';
          } catch (_) {}
        }
        if (group.isNotEmpty) await _savePersonalConfigs();
      } on TimeoutException {
        if (mounted) {
          setState(() => connectionInfo =
              'جست‌وجوی اولیه طول کشید؛ برای اتصال سریع‌تر، ابتدا فهرست سرورها را دریافت کنید.');
        }
        return const <String>[];
      } finally {
        hunter.close();
      }
    }

    if (allConfigs.isNotEmpty) {
      final ordered = <String>[
        if (selectedConfig != null && allConfigs.contains(selectedConfig)) selectedConfig!,
        if (_lastSuccessfulConfig != null && allConfigs.contains(_lastSuccessfulConfig!))
          _lastSuccessfulConfig!,
        ...allConfigs,
      ].toSet().toList();
      if (mounted) setState(() => connectionInfo =
          'در حال بررسی سریع چند سرور آماده…');
      await _probeQuickConnectCandidates(ordered);
    }
    candidates = _planQuickConnectCandidates();
    return candidates;
  }

  Future<void> _quickConnectAndConnect() async {
    if (!mounted || connectionBusy || connected || _quickConnectInProgress) return;
    _quickConnectInProgress = true;
    manualDisconnectRequested = false;
    if (mounted) setState(() => connectionInfo = 'در حال انتخاب سریع بهترین مسیر…');
    try {
      await _quickConnectDataReady;
      if (!mounted || connected) return;

      // Proxy chains are user-configured sequences; preserve them exactly.
      final candidates = await _prepareQuickConnectCandidates();
      if (candidates.isEmpty) {
        if (mounted) {
          setState(() => connectionInfo = 'هنوز سرور معتبری آماده نیست؛ فهرست سرورها را به‌روزرسانی کنید.');
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('سرور آماده‌ای پیدا نشد. ابتدا سرورها را دریافت کنید.'),
          ));
        }
        return;
      }

      final attemptOrder = autoSwitchEnabled
          ? candidates.take(2).toList()
          : candidates.take(1).toList();
      for (var candidateIndex = 0; candidateIndex < attemptOrder.length; candidateIndex++) {
        if (!mounted || manualDisconnectRequested || connected) break;
        final candidate = attemptOrder[candidateIndex];
        selectedConfig = candidate;
        await _saveAllConfigs();
        if (mounted) {
          setState(() => connectionInfo = candidateIndex == 0
              ? 'در حال اتصال به بهترین مسیر آماده…'
              : 'مسیر قبلی پاسخ نداد؛ در حال امتحان گزینه ${candidateIndex + 1} از ${attemptOrder.length}…');
        }

        await _toggleConnectionSingleAttempt();
        if (connectionInfo.contains('مجوز VPN داده نشد') ||
            connectionInfo.contains('بیش از حد طول کشید')) {
          break;
        }
        final statusDeadline = DateTime.now().add(const Duration(seconds: 3));
        while (mounted && !connected && DateTime.now().isBefore(statusDeadline) &&
            !manualDisconnectRequested) {
          await Future<void>.delayed(const Duration(milliseconds: 250));
        }
        final verificationDeadline = DateTime.now().add(const Duration(seconds: 11));
        while (mounted && connected && !_activeUsesAether &&
            !_tunnelTrafficVerified && DateTime.now().isBefore(verificationDeadline) &&
            !manualDisconnectRequested) {
          await Future<void>.delayed(const Duration(milliseconds: 250));
        }
        if (connected && (_activeUsesAether || _tunnelTrafficVerified)) {
          if (mounted && !_activeUsesAether) {
            setState(() => connectionInfo = 'اتصال برقرار شد؛ حالا می‌توانید از اینترنت استفاده کنید.');
          }
          return;
        }

        // A core status alone is not enough: verify real tunnel traffic before
        // accepting an Xray profile. Suppress the generic disconnect failover
        // while this quick-connect loop selects its next candidate.
        manualDisconnectRequested = true;
        _trafficProbeToken++;
        try { await coreEngine.stop().timeout(const Duration(seconds: 6)); } catch (_) {}
        if (useAetherEngine) {
          try { await AetherBridge.stop().timeout(const Duration(seconds: 5)); } catch (_) {}
        }
        if (mounted) setState(() {
          connected = false;
          _tunnelTrafficVerified = false;
          _aetherFallbackActive = false;
        });
        manualDisconnectRequested = false;
      }

      if (mounted && !connected && !manualDisconnectRequested) {
        setState(() =>
            connectionInfo = 'اتصال برقرار نشد؛ مسیرهای آماده پاسخ ندادند. بعداً دوباره تلاش کنید.');
      }
    } catch (error) {
      if (mounted) setState(() =>
          connectionInfo = 'آماده‌سازی اتصال سریع ناموفق بود: ${error.runtimeType}');
    } finally {
      _quickConnectInProgress = false;
      if (mounted) setState(() {});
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

  Future<void> _runAutomaticInstagramProbe(String link) async {
    if (!mounted || !connected || !_tunnelTrafficVerified || _activeUsesAether ||
        _instagramQuickProbeBusy || selectedConfig != link) return;
    final networkKey = _activeNetworkProfile.storageKey;
    final compatibilityKey = _compatibilityKey(link);
    final existing = serviceCompatibility[compatibilityKey];
    final previousAt = existing?['instagramAutoTestedAt'] as int? ?? 0;
    final age = DateTime.now().millisecondsSinceEpoch - previousAt;
    if (existing != null &&
        (existing['networkProfile'] ?? '') == networkKey &&
        age >= 0 && age < const Duration(hours: 6).inMilliseconds) return;

    _instagramQuickProbeBusy = true;
    try {
      final results = await InstagramDiagnostics.run();
      if (!mounted || !connected || !_tunnelTrafficVerified ||
          _activeUsesAether || selectedConfig != link ||
          _activeNetworkProfile.storageKey != networkKey) return;
      final score = InstagramCompatibilityScore.from(results);
      final sample = Map<String, dynamic>.from(
        serviceCompatibility[compatibilityKey] ?? <String, dynamic>{},
      );
      sample
        ..['instagramAutoScore'] = score.score
        ..['instagramAutoPassed'] = score.passed
        ..['instagramAutoTotal'] = score.total
        ..['instagramAutoMedianMs'] = score.medianLatencyMs ?? -1
        ..['instagramAutoTestedAt'] = DateTime.now().millisecondsSinceEpoch
        ..['networkProfile'] = networkKey;
      serviceCompatibility[compatibilityKey] = sample;
      if (mounted) setState(() {});
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          'click2ray_service_compatibility',
          jsonEncode(serviceCompatibility),
        );
      } catch (_) {
        // Keep the live ranking update even if persistence is unavailable.
      }
      if (score.score < 40 && autoSwitchEnabled && !useAetherEngine &&
          mounted && connected && selectedConfig == link) {
        final candidates = <String>{
          ...nodesByFeed.values.expand((items) => items),
          ...personalGroups.values.expand((items) => items),
        }..remove(link);
        final hasKnownGoodAlternative = candidates.any((candidate) {
          final alternative = serviceCompatibility[_compatibilityKey(candidate)];
          final alternativeScore = alternative?['instagramAutoScore'] as num?;
          final alternativeAt = alternative?['instagramAutoTestedAt'] as int? ?? 0;
          final alternativeAge = DateTime.now().millisecondsSinceEpoch - alternativeAt;
          return alternativeScore != null && alternativeScore >= 60 &&
              alternativeAge >= 0 && alternativeAge <= const Duration(hours: 72).inMilliseconds &&
              (alternative?['networkProfile'] ?? '') == networkKey &&
              (_medianLatency(candidate) ?? delays[candidate] ?? -1) > 0;
        });
        if (hasKnownGoodAlternative) {
          _instagramFailoverRequested = true;
          await _toggleConnectionSingleAttempt();
          if (mounted && !connected && manualDisconnectRequested) {
            manualDisconnectRequested = false;
            await _recoverWithNextServer();
          } else {
            _instagramFailoverRequested = false;
            manualDisconnectRequested = false;
          }
        }
      }
    } catch (_) {
      // A diagnostic failure must never interrupt the active VPN session.
    } finally {
      _instagramQuickProbeBusy = false;
    }
  }

  void _startSessionQualityMonitor() {
    _qualityMonitorTimer?.cancel();
    _connectionQualityMonitor.resetSession();
    // A small two-endpoint probe runs only every 15 minutes while verified Xray
    // traffic is active. It never runs in Aether mode or during user disconnect.
    _qualityMonitorTimer = Timer.periodic(const Duration(minutes: 15), (_) {
      unawaited(_runSessionQualityProbe());
    });
  }

  Future<void> _runSessionQualityProbe() async {
    final link = selectedConfig;
    if (!mounted || link == null || !connected || !_tunnelTrafficVerified ||
        _activeUsesAether || _sessionQualityProbeBusy || connectionBusy ||
        manualDisconnectRequested || !autoSwitchEnabled ||
        proxyChainConfigs.length > 1) return;

    final networkKey = _activeNetworkProfile.storageKey;
    _sessionQualityProbeBusy = true;
    try {
      final results = await InstagramDiagnostics.run();
      if (!mounted || !connected || !_tunnelTrafficVerified ||
          _activeUsesAether || selectedConfig != link ||
          _activeNetworkProfile.storageKey != networkKey ||
          manualDisconnectRequested || !autoSwitchEnabled) return;

      final score = InstagramCompatibilityScore.from(results);
      final compatibilityKey = _compatibilityKey(link);
      final sample = Map<String, dynamic>.from(
        serviceCompatibility[compatibilityKey] ?? <String, dynamic>{},
      );
      sample
        ..['instagramAutoScore'] = score.score
        ..['instagramAutoPassed'] = score.passed
        ..['instagramAutoTotal'] = score.total
        ..['instagramAutoMedianMs'] = score.medianLatencyMs ?? -1
        ..['instagramAutoTestedAt'] = DateTime.now().millisecondsSinceEpoch
        ..['networkProfile'] = networkKey;
      serviceCompatibility[compatibilityKey] = sample;
      if (mounted) setState(() {});
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          'click2ray_service_compatibility',
          jsonEncode(serviceCompatibility),
        );
      } catch (_) {}

      final candidates = <String>{
        ...nodesByFeed.values.expand((items) => items),
        ...personalGroups.values.expand((items) => items),
      }..remove(link);
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final hasKnownGoodAlternative = candidates.any((candidate) {
        final alternative = serviceCompatibility[_compatibilityKey(candidate)];
        final alternativeScore = alternative?['instagramAutoScore'] as num?;
        final testedAt = alternative?['instagramAutoTestedAt'] as int? ?? 0;
        final age = nowMs - testedAt;
        return alternativeScore != null && alternativeScore >= 60 &&
            age >= 0 && age <= const Duration(hours: 72).inMilliseconds &&
            (alternative?['networkProfile'] ?? '') == networkKey &&
            (_medianLatency(candidate) ?? delays[candidate] ?? -1) > 0;
      });

      final shouldFailover = _connectionQualityMonitor.observe(
        score: score.score,
        hasKnownGoodAlternative: hasKnownGoodAlternative,
        now: DateTime.now(),
      );
      if (!shouldFailover || !mounted || !connected ||
          selectedConfig != link || manualDisconnectRequested ||
          !autoSwitchEnabled || _activeUsesAether) return;

      _instagramFailoverRequested = true;
      await _toggleConnectionSingleAttempt();
      if (mounted && !connected && manualDisconnectRequested) {
        manualDisconnectRequested = false;
        await _recoverWithNextServer();
      } else {
        _instagramFailoverRequested = false;
        manualDisconnectRequested = false;
      }
    } catch (_) {
      // A failed observation is not enough evidence to interrupt a live tunnel.
    } finally {
      _sessionQualityProbeBusy = false;
    }
  }

  String _serviceCompatibilityLabel(String link) {
    final sample = serviceCompatibility[_compatibilityKey(link)];
    if (sample == null) return 'سازگاری سرویس تست نشده';
    if ((sample['networkProfile'] ?? '') != _activeNetworkProfile.storageKey) {
      return 'برای این نوع شبکه آزمایش نشده';
    }
    final autoScore = sample['instagramAutoScore'] as num?;
    final autoAt = sample['instagramAutoTestedAt'] as int? ?? 0;
    final autoAge = DateTime.now().millisecondsSinceEpoch - autoAt;
    if (autoScore != null && autoAge >= 0 && autoAge <= const Duration(hours: 72).inMilliseconds) {
      return 'سازگاری آزمایشی اینستاگرام: ${autoScore.round()} از ۱۰۰';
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
    final autoScore = sample['instagramAutoScore'] as num?;
    final autoAt = sample['instagramAutoTestedAt'] as int? ?? 0;
    final autoAge = DateTime.now().millisecondsSinceEpoch - autoAt;
    final autoPenalty = autoScore != null && autoAge >= 0 &&
            autoAge <= const Duration(hours: 72).inMilliseconds
        ? (100 - autoScore.clamp(0, 100)) * 0.45
        : 0.0;
    final testedAt = sample['testedAt'] ?? 0;
    final age = DateTime.now().millisecondsSinceEpoch - testedAt;
    if (age > const Duration(hours: 72).inMilliseconds || age < 0) return 20.0 + autoPenalty;
    final igTotal = sample['instagramTotal'] ?? 0;
    final tgTotal = sample['telegramTotal'] ?? 0;
    if (igTotal <= 0 || tgTotal <= 0) return 25.0 + autoPenalty;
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
    return ((((igFailure * 55) + (tgFailure * 15) +
        (igMediaFailure * 110) + (tgMediaFailure * 35)) * freshness) +
        autoPenalty).toDouble();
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
    double? instagramScore;
    final autoScore = sample?['instagramAutoScore'] as num?;
    final autoAt = sample?['instagramAutoTestedAt'] as int? ?? 0;
    final autoAge = DateTime.now().millisecondsSinceEpoch - autoAt;
    if (autoScore != null &&
        (sample?['networkProfile'] ?? '') == _activeNetworkProfile.storageKey &&
        autoAge >= 0 && autoAge <= const Duration(hours: 72).inMilliseconds) {
      instagramScore = autoScore.toDouble();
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
      instagramCompatibilityScore: instagramScore,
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
                metric('سازگاری آزمایشی سرویس‌ها', _serviceCompatibilityLabel(link)),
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
    if (!connected || connectionBusy || speedTestBusy) return;
    // Aether mode excludes the app UID from Android's VPN. A probe from this
    // process would bypass both Xray and Aether, so never report it as VPN speed.
    if (_activeUsesAether) {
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
      await downloadResponse.stream
          .timeout(const Duration(seconds: 25))
          .forEach((chunk) { received += chunk.length; })
          .timeout(const Duration(seconds: 35));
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
        serverUploadMbps[testedServer] = uploadMbps;
        serverSpeedTestAtMs[testedServer] = DateTime.now().millisecondsSinceEpoch;
      });
      try { await _saveServerSpeeds(); } catch (_) {}
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('دانلود: ${_formatMbps(measuredDownloadMbps)} Mbps · آپلود: ${_formatMbps(uploadMbps)} Mbps'),
        duration: const Duration(seconds: 4),
      ));
    } catch (error) {
      downloadWatch.stop();
      uploadWatch.stop();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(downloadMbps == null
            ? 'تست سرعت انجام نشد: ${error.runtimeType}'
            : 'دانلود ${_formatMbps(downloadMbps!)} Mbps موفق بود؛ آزمون آپلود ناموفق شد: ${error.runtimeType}'),
        duration: const Duration(seconds: 5),
      ));
    } finally {
      client.close();
      if (mounted) setState(() => speedTestBusy = false);
    }
  }

  Future<void> _loadSessionHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('click2ray_session_history');
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List && mounted) {
        setState(() => _sessionHistory = decoded
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList());
      }
    } catch (_) {}
  }

  Future<Map<String, int>?> _readUidTrafficStats() async {
    try {
      final raw = await _systemVpnChannel.invokeMapMethod<String, dynamic>(
          'readUidTrafficStats');
      if (raw == null || raw['rxBytes'] is! num || raw['txBytes'] is! num) {
        return null;
      }
      final rx = (raw['rxBytes'] as num).toInt();
      final tx = (raw['txBytes'] as num).toInt();
      if (rx < 0 || tx < 0) return null;
      return {'rx': rx, 'tx': tx};
    } catch (_) {
      return null;
    }
  }

  Future<void> _beginSessionTracking() async {
    if (_sessionStartedAt != null || !mounted || !connected) return;
    final started = DateTime.now();
    final link = selectedConfig;
    _sessionStartedAt = started;
    _sessionTrafficStart = null;
    _sessionServerLabel = link == null
        ? 'سرور نامشخص'
        : proxyChainConfigs.length > 1
            ? 'زنجیره ${proxyChainConfigs.length} مرحله‌ای'
            : label(link, 0);
    if (_activeUsesAether) {
      _sessionServerLabel = '$_sessionServerLabel · Aether';
    }
    final startTraffic = await _readUidTrafficStats();
    // A disconnect may arrive while the native counter request is pending.
    // Do not attach a late snapshot to a newer session.
    if (_sessionStartedAt == started) {
      _sessionTrafficStart = startTraffic;
    }
  }

  Future<void> _finishSessionTracking() async {
    final started = _sessionStartedAt;
    if (started == null) return;
    final trafficStart = _sessionTrafficStart;
    final server = _sessionServerLabel ?? 'سرور نامشخص';
    _sessionStartedAt = null;
    _sessionTrafficStart = null;
    _sessionServerLabel = null;

    final trafficEnd = await _readUidTrafficStats();
    int? rx;
    int? tx;
    if (trafficStart != null && trafficEnd != null &&
        trafficEnd['rx']! >= trafficStart['rx']! &&
        trafficEnd['tx']! >= trafficStart['tx']!) {
      rx = trafficEnd['rx']! - trafficStart['rx']!;
      tx = trafficEnd['tx']! - trafficStart['tx']!;
    }
    final ended = DateTime.now();
    final record = <String, dynamic>{
      'server': server,
      'startedAt': started.toIso8601String(),
      'endedAt': ended.toIso8601String(),
      'durationSeconds': ended.difference(started).inSeconds,
      'rxBytes': rx,
      'txBytes': tx,
      'trafficScope': 'app_uid',
    };
    _sessionHistory.insert(0, record);
    if (_sessionHistory.length > 100) {
      _sessionHistory = _sessionHistory.take(100).toList();
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('click2ray_session_history', jsonEncode(_sessionHistory));
    if (mounted) setState(() {});
  }

  String _formatSessionDuration(int seconds) {
    final duration = Duration(seconds: seconds < 0 ? 0 : seconds);
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final secs = duration.inSeconds.remainder(60);
    if (hours > 0) return '${hours}س ${minutes}د';
    if (minutes > 0) return '${minutes}د ${secs}ث';
    return '${secs}ث';
  }

  String _formatTrafficBytes(dynamic value) {
    if (value is! num || value < 0) return 'نامشخص';
    final bytes = value.toDouble();
    if (bytes < 1024) return '${bytes.toStringAsFixed(0)} B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  Future<void> _showUsageReport() async {
    final activeSeconds = _sessionStartedAt == null
        ? 0 : DateTime.now().difference(_sessionStartedAt!).inSeconds;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('گزارش مصرف و مدت اتصال'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_sessionStartedAt != null) ...[
                  const Text('نشست فعال', style: TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 5),
                  Text(_sessionServerLabel ?? 'سرور نامشخص'),
                  Text('مدت اتصال: ${_formatSessionDuration(activeSeconds)}',
                      style: const TextStyle(color: Color(0xFF70DDB8))),
                  const Divider(height: 20),
                ],
                const Text('سابقه نشست‌ها', style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                if (_sessionHistory.isEmpty)
                  const Text('هنوز نشست ثبت‌شده‌ای وجود ندارد.',
                      style: TextStyle(color: Colors.white60, fontSize: 12)),
                for (final item in _sessionHistory) ...[
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text((item['server'] ?? 'سرور نامشخص').toString(),
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      '${item['startedAt'] == null ? '' : DateTime.tryParse(item['startedAt'].toString())?.toLocal().toString().substring(0, 16) ?? ''}\n'
                      'مدت: ${_formatSessionDuration((item['durationSeconds'] as num?)?.toInt() ?? 0)}',
                      style: const TextStyle(fontSize: 10, color: Colors.white60)),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('دریافت ${_formatTrafficBytes(item['rxBytes'])}',
                            style: const TextStyle(fontSize: 9)),
                        Text('ارسال ${_formatTrafficBytes(item['txBytes'])}',
                            style: const TextStyle(fontSize: 9)),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                ],
                const SizedBox(height: 10),
                const Text(
                  'مهم: مدت اتصال به سرور انتخاب‌شده ثبت می‌شود. حجم دریافت/ارسال از شمارنده ترافیک UID خود برنامه اندروید محاسبه می‌شود؛ این عدد ترافیک همه برنامه‌های عبوری از VPN نیست و ممکن است شامل ارتباطات پس‌زمینه Click2Ray باشد. بنابراین آمار حجمی تقریبی است، نه مصرف دقیق تونل یا هر سرور.',
                  style: TextStyle(fontSize: 10, color: Colors.orangeAccent),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('بستن')),
          if (_sessionHistory.isNotEmpty)
            TextButton(
              onPressed: () async {
                final prefs = await SharedPreferences.getInstance();
                await prefs.remove('click2ray_session_history');
                _sessionHistory.clear();
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) setState(() {});
              },
              child: const Text('پاک‌کردن سوابق'),
            ),
        ],
      ),
    );
  }

  Future<void> _showKillSwitchGuide() async {
    Map<String, dynamic>? status;
    String? statusError;
    try {
      status = await _systemVpnChannel.invokeMapMethod<String, dynamic>('getKillSwitchStatus');
    } catch (e) {
      statusError = e.toString();
    }
    if (!mounted) return;
    final alwaysOn = status?['alwaysOnForThisApp'] == true;
    final lockdown = status?['lockdownEnabled'] == true;
    final fullyEnabled = status?['fullyEnabled'] == true;
    final statusText = statusError != null
        ? 'خواندن وضعیت از اندروید ممکن نشد. تنظیمات VPN را باز کنید و وضعیت را دستی بررسی کنید.'
        : fullyEnabled
            ? 'محافظت کامل فعال است؛ Click2Ray به‌عنوان VPN همیشه‌فعال انتخاب شده و مسدودسازی اتصال خارج از VPN روشن است.'
            : 'محافظت کامل فعال نیست. برای فعال‌شدن آن، هر دو گزینه زیر باید برای Click2Ray روشن باشند.';
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(children: [
          Icon(Icons.shield_rounded, color: Click2RayTheme.cyanBright),
          SizedBox(width: 8),
          Expanded(child: Text('محافظت هنگام قطع VPN')),
        ]),
        content: SingleChildScrollView(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(statusText, style: TextStyle(
              color: fullyEnabled ? Colors.lightGreenAccent : Colors.orangeAccent,
              fontWeight: FontWeight.w700,
            )),
            const SizedBox(height: 12),
            _killSwitchStatusRow('VPN همیشه‌فعال برای Click2Ray', alwaysOn),
            const SizedBox(height: 6),
            _killSwitchStatusRow('مسدودسازی اتصال بدون VPN', lockdown),
            const SizedBox(height: 14),
            const Text('برای فعال‌سازی: در تنظیمات اندروید وارد بخش VPN شوید، چرخ‌دنده Click2Ray را باز کنید، «VPN همیشه‌فعال» و سپس «مسدودکردن اتصال‌ها بدون VPN» را روشن کنید.'),
            const SizedBox(height: 10),
            const Text('توجه: گزینه مسدودسازی ممکن است هنگام قطع VPN اینترنت همه برنامه‌ها را ببندد. این برنامه فقط وضعیت را می‌خواند و بدون اجازه شما تنظیمات امنیتی سیستم را تغییر نمی‌دهد.', style: TextStyle(fontSize: 12, color: Colors.white70)),
          ],
        )),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('بستن')),
          FilledButton.icon(
            onPressed: () async {
              try {
                await _systemVpnChannel.invokeMethod<bool>('openVpnSettings');
                if (ctx.mounted) Navigator.pop(ctx);
              } catch (e) {
                if (ctx.mounted) ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(content: Text('بازکردن تنظیمات VPN ناموفق بود: $e')),
                );
              }
            },
            icon: const Icon(Icons.settings_rounded),
            label: const Text('تنظیمات VPN اندروید'),
          ),
        ],
      ),
    );
  }

  Widget _killSwitchStatusRow(String label, bool enabled) => Row(
    children: [
      Icon(enabled ? Icons.check_circle_rounded : Icons.cancel_rounded,
        color: enabled ? Colors.lightGreenAccent : Colors.orangeAccent, size: 18),
      const SizedBox(width: 8),
      Expanded(child: Text(label, style: const TextStyle(fontSize: 12))),
      Text(enabled ? 'روشن' : 'خاموش',
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800,
          color: enabled ? Colors.lightGreenAccent : Colors.orangeAccent)),
    ],
  );

  Future<void> _showEngineDiagnostics() async {
    List<String> logs = const [];
    String errorText = '';
    try { logs = await coreEngine.getLogs(); } catch (e) { errorText = e.toString(); }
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
          try { await coreEngine.clearLogs(); if (ctx.mounted) Navigator.pop(ctx); if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('گزارش موتور پاک شد'))); }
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
      ipv6Enabled = prefs.getBool('click2ray_ipv6_enabled') ?? true;
      smartRoutingEnabled = prefs.getBool('click2ray_smart_routing') ?? true;
      useAetherEngine = prefs.getBool('click2ray_use_aether') ?? false;
      autoSwitchEnabled = prefs.getBool('click2ray_auto_switch') ?? true;
      clickAiEnabled = prefs.getBool('click2ray_ai_enabled') ?? true;
      autoReconnectOnNetworkChange = prefs.getBool('click2ray_auto_reconnect_network') ?? true;
      dnsMode = prefs.getString('click2ray_dns_mode') ?? 'cloudflare';
      customDns = prefs.getString('click2ray_custom_dns') ?? '1.1.1.1';
      dnsQueryStrategy = prefs.getString('click2ray_dns_query_strategy') ?? 'UseIP';
      domainStrategy = prefs.getString('click2ray_domain_strategy') ?? 'IPIfNonMatch';
      proxyChainConfigs = prefs.getStringList('click2ray_proxy_chain') ?? <String>[];
      selectedCarrier = CarrierProfile.fromCode(prefs.getInt('click2ray_carrier_profile'));
    });
  }

  Future<void> _saveNetworkSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('click2ray_bypass_lan', bypassLan);
    await prefs.setBool('click2ray_ipv6_enabled', ipv6Enabled);
    await prefs.setBool('click2ray_smart_routing', smartRoutingEnabled);
    await prefs.setBool('click2ray_use_aether', useAetherEngine);
    await prefs.setBool('click2ray_auto_switch', autoSwitchEnabled);
    await prefs.setBool('click2ray_ai_enabled', clickAiEnabled);
    await prefs.setBool('click2ray_auto_reconnect_network', autoReconnectOnNetworkChange);
    await prefs.setString('click2ray_dns_mode', dnsMode);
    await prefs.setString('click2ray_custom_dns', customDns);
    await prefs.setString('click2ray_dns_query_strategy', dnsQueryStrategy);
    await prefs.setString('click2ray_domain_strategy', domainStrategy);
    await prefs.setStringList('click2ray_proxy_chain', proxyChainConfigs);
    await prefs.setInt('click2ray_carrier_profile', selectedCarrier.code);
  }

  String _runtimeConfig(String source) {
    try {
      final decoded = jsonDecode(source);
      if (decoded is Map<String, dynamic>) {
        final config = Map<String, dynamic>.from(decoded);
        final rawDns = config['dns'];
        final dns = rawDns is Map
            ? Map<String, dynamic>.from(rawDns)
            : <String, dynamic>{};
        final rawServers = dns['servers'];
        final servers = rawServers is List
            ? List<dynamic>.from(rawServers)
            : <dynamic>[];
        // Keep server-specific/domain-based DNS entries intact. Add the
        // user's selected resolver as a fallback instead of replacing them.
        if (!servers.any((server) =>
            server is String && server.trim() == activeDns)) {
          servers.add(activeDns);
        }
        dns['servers'] = servers;
        // Select DNS address families to match the native TUN interface.
        dns['queryStrategy'] = ipv6Enabled ? dnsQueryStrategy : 'UseIPv4';
        if (ipv6Enabled && !servers.any((server) => server is String && server.trim() == '2606:4700:4700::1111')) {
          servers.add('2606:4700:4700::1111');
        }
        dns['servers'] = servers;
        config['dns'] = dns;
        // Consumed by the Android plugin patch before Xray parses the config.
        config['_click2ray_ipv6'] = ipv6Enabled;

        // The native VpnService treats bypassSubnets as INCLUDED routes,
        // not exclusions. Keep a full-device tunnel and bypass private LAN
        // destinations inside Xray routing instead.
        final routingRaw = config['routing'];
        final routing = routingRaw is Map
            ? Map<String, dynamic>.from(routingRaw)
            : <String, dynamic>{};
        final rulesRaw = routing['rules'];
        final rules = rulesRaw is List
            ? List<dynamic>.from(rulesRaw)
            : <dynamic>[];
        if (bypassLan) {
          const privateLanCidrs = <String>[
            '10.0.0.0/8',
            '172.16.0.0/12',
            '192.168.0.0/16',
            '169.254.0.0/16',
            'fc00::/7',
            'fe80::/10',
          ];
          rules.insert(0, <String, dynamic>{
            'type': 'field',
            'ip': privateLanCidrs,
            'outboundTag': 'direct',
          });
        }
        routing['domainStrategy'] = smartRoutingEnabled ? domainStrategy : 'AsIs';
        routing['rules'] = rules;
        config['routing'] = routing;
        return jsonEncode(config);
      }
    } catch (_) {}
    return source;
  }

  Future<void> _exportBackup() async {
    final backup = <String, dynamic>{
      'format': 'click2ray-backup',
      'version': 1,
      'createdAt': DateTime.now().toIso8601String(),
      'subscriptionGroups': nodesByFeed,
      'personalGroups': personalGroups,
      'selectedConfig': selectedConfig,
      'excludedApps': excludedApps.toList(),
      'bypassLan': bypassLan,
      'ipv6Enabled': ipv6Enabled,
      'smartRoutingEnabled': smartRoutingEnabled,
      'useAetherEngine': useAetherEngine,
      'autoSwitchEnabled': autoSwitchEnabled,
      'autoReconnectOnNetworkChange': autoReconnectOnNetworkChange,
      'dnsMode': dnsMode,
      'customDns': customDns,
      'dnsQueryStrategy': dnsQueryStrategy,
      'domainStrategy': domainStrategy,
      'proxyChainConfigs': proxyChainConfigs,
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
          if (values is List) restoredFeeds[feed['name']!] = values.whereType<String>().toList();
        }
      }
      final restoredPersonal = <String, List<String>>{};
      final personalData = data['personalGroups'];
      if (personalData is Map) {
        for (final entry in personalData.entries) {
          if (entry.value is List) restoredPersonal[entry.key.toString()] = (entry.value as List).whereType<String>().toList();
        }
      }
      final restoredApps = data['excludedApps'] is List
          ? (data['excludedApps'] as List).whereType<String>().toSet()
          : <String>{};
      final restoredSelected = data['selectedConfig'] is String ? data['selectedConfig'] as String : null;
      final restoredDns = [
        'cloudflare', 'google', 'cloudflare_doh', 'google_doh', 'quad9_doh', 'custom',
      ].contains(data['dnsMode']) ? data['dnsMode'] as String : 'cloudflare';
      final restoredCustomDns = data['customDns'] is String ? data['customDns'] as String : '1.1.1.1';
      final restoredDnsStrategy = ['UseIP', 'UseIPv4', 'UseIPv6'].contains(data['dnsQueryStrategy']) ? data['dnsQueryStrategy'] as String : 'UseIP';
      final restoredDomainStrategy = ['AsIs', 'IPIfNonMatch', 'IPOnDemand'].contains(data['domainStrategy']) ? data['domainStrategy'] as String : 'IPIfNonMatch';
      final restoredChain = data['proxyChainConfigs'] is List ? (data['proxyChainConfigs'] as List).whereType<String>().take(4).toList() : <String>[];
      final restoredLan = data['bypassLan'] == true;
      final restoredIpv6 = data['ipv6Enabled'] != false;
      final restoredSmartRouting = data['smartRoutingEnabled'] != false;
      final restoredAether = data['useAetherEngine'] == true;
      final restoredAutoSwitch = data['autoSwitchEnabled'] != false;
      final restoredAutoReconnect = data['autoReconnectOnNetworkChange'] != false;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('click2ray_subscription_groups', jsonEncode(restoredFeeds));
      await prefs.setString('click2ray_personal_groups', jsonEncode(restoredPersonal));
      await prefs.setStringList('click2ray_excluded_apps', restoredApps.toList());
      await prefs.setBool('click2ray_bypass_lan', restoredLan);
      await prefs.setBool('click2ray_ipv6_enabled', restoredIpv6);
      await prefs.setBool('click2ray_smart_routing', restoredSmartRouting);
      await prefs.setBool('click2ray_use_aether', restoredAether);
      await prefs.setBool('click2ray_auto_switch', restoredAutoSwitch);
      await prefs.setBool('click2ray_auto_reconnect_network', restoredAutoReconnect);
      await prefs.setString('click2ray_dns_mode', restoredDns);
      await prefs.setString('click2ray_custom_dns', restoredCustomDns);
      await prefs.setString('click2ray_dns_query_strategy', restoredDnsStrategy);
      await prefs.setString('click2ray_domain_strategy', restoredDomainStrategy);
      await prefs.setStringList('click2ray_proxy_chain', restoredChain);
      await prefs.setString('click2ray_selected_config', restoredSelected ?? '');
      if (!mounted) return;
      setState(() {
        nodesByFeed = restoredFeeds;
        personalGroups..clear()..addAll(restoredPersonal);
        excludedApps = restoredApps;
        bypassLan = restoredLan;
        ipv6Enabled = restoredIpv6;
        smartRoutingEnabled = restoredSmartRouting;
        useAetherEngine = restoredAether;
        autoSwitchEnabled = restoredAutoSwitch;
        autoReconnectOnNetworkChange = restoredAutoReconnect;
        dnsMode = restoredDns;
        customDns = restoredCustomDns;
        dnsQueryStrategy = restoredDnsStrategy;
        domainStrategy = restoredDomainStrategy;
        proxyChainConfigs = restoredChain;
        selectedConfig = restoredSelected;
        delays.clear();
      });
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

  List<String> _availableServerConfigs() => {
    ...nodesByFeed.values.expand((items) => items),
    ...personalGroups.values.expand((items) => items),
  }.toList();

  Future<bool> _showProxyChainSettings() async {
    if (connected || connectionBusy) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('برای تغییر زنجیره ابتدا اتصال را قطع کنید')));
      return false;
    }
    final available = _availableServerConfigs();
    if (available.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('برای ساخت زنجیره، دست‌کم دو سرور وارد کنید')));
      return false;
    }
    final testedHealthy = available.where((link) => (delays[link] ?? -1) > 0).toList()
      ..sort((a, b) => _serverRankCost(a).compareTo(_serverRankCost(b)));
    if (testedHealthy.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('برای انتخاب زنجیره، ابتدا «تست سریع همه» را اجرا کنید تا حداقل دو سرور سالم مشخص شوند.'),
        duration: Duration(seconds: 4),
      ));
      return false;
    }
    final failedOrUntested = available.where((link) => (delays[link] ?? -1) <= 0).toList();
    final ordered = <String>[...testedHealthy, ...failedOrUntested];
    var draft = proxyChainConfigs.where((link) => testedHealthy.contains(link)).toList();
    final saved = await showDialog<bool>(context: context, builder: (ctx) =>
      StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
        title: const Text('پروکسی زنجیره‌ای'),
        content: SizedBox(width: 460, height: 460, child: Column(children: [
          const Text('فقط سرورهای تست‌شده و پاسخ‌گو قابل انتخاب‌اند. ترتیب انتخاب مهم است: اولی ورودی و آخری خروجی نهایی است؛ حداکثر ۴ مرحله.', style: TextStyle(fontSize: 12, color: Colors.white70)),
          const SizedBox(height: 8),
          Expanded(child: ListView.builder(itemCount: ordered.length, itemBuilder: (context, index) {
            final link = ordered[index];
            final ping = delays[link] ?? -1;
            final healthy = ping > 0;
            final selected = draft.contains(link);
            return CheckboxListTile(
              dense: true, value: selected,
              title: Text(label(link, index), maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                healthy ? '${Uri.tryParse(link)?.host ?? 'Server'} · ${ping} ms · سالم'
                    : '${Uri.tryParse(link)?.host ?? 'Server'} · ${ping < 0 ? 'بدون پاسخ / تست‌نشده' : 'ناموفق'}',
                maxLines: 1, style: TextStyle(fontSize: 10,
                  color: healthy ? const Color(0xFF70DDB8) : Colors.orangeAccent),
              ),
              onChanged: !healthy ? null : (value) => refresh(() {
                if (value == true && draft.length < 4 && !draft.contains(link)) {
                  draft.add(link);
                } else if (value == false) {
                  draft.remove(link);
                }
              }),
            );
          })),
          if (draft.isNotEmpty) Align(alignment: Alignment.centerRight, child: Text('ترتیب: ' + draft.map((link) => label(link, ordered.indexOf(link))).join(' ← '), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Color(0xFF67D8EE)))),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('انصراف')),
          TextButton(onPressed: () => refresh(() => draft.clear()), child: const Text('پاک‌کردن زنجیره')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ذخیره')),
        ],
      )));
    if (saved != true || !mounted) return false;
    if (draft.length == 1) draft.clear();
    setState(() => proxyChainConfigs = draft);
    await _saveNetworkSettings();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(draft.length > 1 ? 'زنجیره ' + draft.length.toString() + ' مرحله‌ای ذخیره شد' : 'زنجیره غیرفعال شد')));
    return true;
  }

  Future<void> _showNetworkSettings() async {
    var lan = bypassLan;
    var ipv6 = ipv6Enabled;
    var smartRouting = smartRoutingEnabled;
    var dnsStrategy = dnsQueryStrategy;
    var routeStrategy = domainStrategy;
    var dns = dnsMode;
    final custom = TextEditingController(text: customDns);
    final ok = await showDialog<bool>(context: context, builder: (ctx) =>
      StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
        title: const Text('تنظیمات شبکه'),
        content: SizedBox(width: 420, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          SwitchListTile(contentPadding: EdgeInsets.zero, value: lan,
            title: const Text('عبور شبکه محلی از VPN'),
            subtitle: const Text('دسترسی مستقیم به مودم و دستگاه‌های شبکه داخلی'),
            onChanged: (v) => refresh(() => lan = v)),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: ipv6,
            title: const Text('پشتیبانی IPv6'),
            subtitle: const Text('تونل دوگانه IPv4 و IPv6 همراه با محافظت در صورت ناسازگاری دستگاه'),
            onChanged: (v) => refresh(() => ipv6 = v)),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: smartRouting,
            title: const Text('مسیریابی هوشمند دامنه'),
            subtitle: const Text('تشخیص IP برای دامنه‌ها هنگام نیاز به تطبیق قوانین مسیریابی'),
            onChanged: (v) => refresh(() => smartRouting = v)),
          const Divider(),
          DropdownButtonFormField<String>(value: dns, isExpanded: true,
            decoration: const InputDecoration(labelText: 'DNS', border: OutlineInputBorder()),
            items: const [
              DropdownMenuItem(value: 'cloudflare', child: Text('Cloudflare · 1.1.1.1')),
              DropdownMenuItem(value: 'google', child: Text('Google · 8.8.8.8')),
              DropdownMenuItem(value: 'cloudflare_doh', child: Text('Cloudflare · DNS over HTTPS')),
              DropdownMenuItem(value: 'google_doh', child: Text('Google · DNS over HTTPS')),
              DropdownMenuItem(value: 'quad9_doh', child: Text('Quad9 · DNS over HTTPS')),
              DropdownMenuItem(value: 'custom', child: Text('DNS دلخواه (IP یا HTTPS')),
            ],
            onChanged: (v) => refresh(() => dns = v ?? 'cloudflare')),
          if (dns == 'custom') ...[
            const SizedBox(height: 10),
            TextField(controller: custom, decoration: const InputDecoration(labelText: 'IP یا نشانی DoH', border: OutlineInputBorder())),
          ],
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(value: dnsStrategy, isExpanded: true,
            decoration: const InputDecoration(labelText: 'راهبرد پاسخ DNS', border: OutlineInputBorder()),
            items: const [
              DropdownMenuItem(value: 'UseIP', child: Text('IPv4 و IPv6 (UseIP)')),
              DropdownMenuItem(value: 'UseIPv4', child: Text('فقط IPv4')),
              DropdownMenuItem(value: 'UseIPv6', child: Text('فقط IPv6')),
            ], onChanged: (v) => refresh(() => dnsStrategy = v ?? 'UseIP')),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(value: routeStrategy, isExpanded: true,
            decoration: const InputDecoration(labelText: 'راهبرد تشخیص IP دامنه', border: OutlineInputBorder()),
            items: const [
              DropdownMenuItem(value: 'AsIs', child: Text('بدون Resolve (AsIs)')),
              DropdownMenuItem(value: 'IPIfNonMatch', child: Text('Resolve هنگام عدم تطبیق')),
              DropdownMenuItem(value: 'IPOnDemand', child: Text('Resolve در صورت نیاز')),
            ], onChanged: (v) => refresh(() => routeStrategy = v ?? 'IPIfNonMatch')),
          const SizedBox(height: 10),
          OutlinedButton.icon(onPressed: () async {
            await _showProxyChainSettings();
            if (ctx.mounted) refresh(() {});
          }, icon: const Icon(Icons.account_tree_rounded),
            label: Text(proxyChainConfigs.isEmpty ? 'تنظیم پروکسی زنجیره‌ای' : 'زنجیره فعال: ' + proxyChainConfigs.length.toString() + ' سرور')),
          const SizedBox(height: 8),
          const Text('پس از ذخیره، اتصال را قطع و دوباره برقرار کنید.', style: TextStyle(fontSize: 11, color: Colors.white60)),
        ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ذخیره')),
        ],
      )));
    if (ok != true) return;
    final address = custom.text.trim();
    if (dns == 'custom' && InternetAddress.tryParse(address) == null && !address.startsWith('https://')) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('آدرس IP معتبر وارد کنید')));
      return;
    }
    if (dns == 'custom' && !ipv6 && InternetAddress.tryParse(address)?.type == InternetAddressType.IPv6) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('برای استفاده از DNS مبتنی بر IPv6، ابتدا پشتیبانی IPv6 را فعال کنید')));
      return;
    }
    if (!mounted) return;
    setState(() {
      bypassLan = lan;
      ipv6Enabled = ipv6;
      smartRoutingEnabled = smartRouting;
      dnsQueryStrategy = dnsStrategy;
      domainStrategy = routeStrategy;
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

  List<String> _healthyServersBySpeed() {
    final all = <String>{...nodesByFeed.values.expand((items) => items), ...personalGroups.values.expand((items) => items)};
    final healthy = all.where((link) =>
        (delays[link] ?? -1) > 0 &&
        (!clickAiEnabled || _clickAiEngine.evaluate(_clickAiObservation(link)).eligible)
    ).toList();
    healthy.sort((a, b) => _serverRankCost(a).compareTo(_serverRankCost(b)));
    return healthy;
  }

  Future<void> connectOneTap() async {
    if (connected || connectionBusy || testing) return;
    if (_healthyServersBySpeed().isEmpty) {
      if (!engineReady) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('موتور اتصال هنوز آماده نیست.')),
        );
        return;
      }
      await testAllConfigs();
    }
    if (!mounted || connected || connectionBusy) return;
    if (_healthyServersBySpeed().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('سرور پاسخ‌گویی پیدا نشد؛ اشتراک‌ها را به‌روزرسانی کنید.')),
      );
      return;
    }
    await connectToBestServer();
  }

  Future<void> connectToBestServer() async {
    if (connected || connectionBusy) return;
    if (proxyChainConfigs.length > 1) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('برای اتصال به بهترین سرور، ابتدا زنجیره پروکسی را غیرفعال کنید.')));
      return;
    }
    final ranked = _healthyServersBySpeed();
    if (ranked.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ابتدا «تست همه» را اجرا کنید تا بهترین سرور مشخص شود.')));
      return;
    }
    final best = ranked.first;
    final old = selectedConfig;
    if (old != null && old != best) previousConfig = old;
    setState(() {
      selectedConfig = best;
      connectionInfo = 'بهترین سرور هوشمند · ${delays[best]} ms · Jitter ${_jitterMs(best).toStringAsFixed(0)} ms · ${_stabilityLabel(best)}';
    });
    await _saveAllConfigs();
    await _toggleConnectionSingleAttempt();
  }

  Future<void> restorePreviousServer() async {
    if (connected || connectionBusy || previousConfig == null) return;
    final all = <String>{...nodesByFeed.values.expand((items) => items), ...personalGroups.values.expand((items) => items)};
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

  Future<void> _recoverWithNextServer() async {
    if (!mounted || !autoSwitchEnabled || autoSwitchInProgress ||
        manualDisconnectRequested || connectionBusy || connected) {
      _instagramFailoverRequested = false;
      return;
    }
    if (proxyChainConfigs.length > 1) {
      if (mounted) setState(() => connectionInfo = 'اتصال زنجیره‌ای قطع شد؛ تعویض خودکار برای زنجیره غیرفعال است');
      _instagramFailoverRequested = false;
      return;
    }
    final failed = selectedConfig;
    final allCandidates = <String>{
      ...nodesByFeed.values.expand((items) => items),
      ...personalGroups.values.expand((items) => items),
    };
    final recoveryPool = _instagramFailoverRequested
        ? allCandidates.where((link) {
            if (link == failed) return false;
            final sample = serviceCompatibility[_compatibilityKey(link)];
            final score = sample?['instagramAutoScore'] as num?;
            final testedAt = sample?['instagramAutoTestedAt'] as int? ?? 0;
            final age = DateTime.now().millisecondsSinceEpoch - testedAt;
            return score != null && score >= 60 && age >= 0 &&
                age <= const Duration(hours: 72).inMilliseconds &&
                (sample?['networkProfile'] ?? '') == _activeNetworkProfile.storageKey &&
                (_medianLatency(link) ?? delays[link] ?? -1) > 0;
          }).toSet()
        : allCandidates;
    final ranked = clickAiEnabled
        ? _clickAiEngine.failoverCandidates(
            recoveryPool.map(_clickAiObservation),
            failedId: failed,
            limit: 3,
          ).map((decision) => decision.id).toList()
        : _healthyServersBySpeed()
            .where((link) => recoveryPool.contains(link) && link != failed)
            .take(3)
            .toList();
    if (ranked.isEmpty) {
      if (mounted) setState(() => connectionInfo = 'اتصال قطع شد؛ سرور جایگزین تست‌شده‌ای موجود نیست');
      _instagramFailoverRequested = false;
      return;
    }

    autoSwitchInProgress = true;
    try {
      for (var index = 0; index < ranked.length; index++) {
        if (!mounted || manualDisconnectRequested || !autoSwitchEnabled) break;
        final candidate = ranked[index];
        if (mounted) setState(() {
          connectionBusy = false;
          connectionInfo = 'اتصال قطع شد؛ تلاش برای سرور جایگزین ${index + 1} از ${ranked.length}…';
          previousConfig = failed;
          selectedConfig = candidate;
        });
        await _saveAllConfigs();
        try {
          await coreEngine.stop().timeout(const Duration(seconds: 8));
        } catch (_) {}
        if (useAetherEngine) {
          try { await AetherBridge.stop().timeout(const Duration(seconds: 6)); } catch (_) {}
        }
        if (!mounted || manualDisconnectRequested || !autoSwitchEnabled) break;
        await _toggleConnectionSingleAttempt();
        final deadline = DateTime.now().add(const Duration(seconds: 16));
        while (mounted && DateTime.now().isBefore(deadline) &&
            (!connected || (!_activeUsesAether && !_tunnelTrafficVerified)) &&
            !manualDisconnectRequested) {
          await Future<void>.delayed(const Duration(milliseconds: 300));
        }
        if (connected && (_activeUsesAether || _tunnelTrafficVerified)) {
          if (mounted) setState(() => connectionInfo =
              'اتصال خودکار برقرار شد · مسیر جایگزین تأیید شد');
          return;
        }
        try { await coreEngine.stop().timeout(const Duration(seconds: 6)); } catch (_) {}
        if (useAetherEngine) {
          try { await AetherBridge.stop().timeout(const Duration(seconds: 5)); } catch (_) {}
        }
        if (mounted) setState(() => connected = false);
      }
      if (mounted && !connected && !manualDisconnectRequested) {
        setState(() => connectionInfo = 'اتصال خودکار موفق نبود؛ لطفاً سرور دیگری انتخاب کنید');
      }
    } finally {
      autoSwitchInProgress = false;
      _instagramFailoverRequested = false;
    }
  }

  String _redactDiagnosticText(String value) {
    var safe = value;
    safe = safe.replaceAll(
      RegExp(r'(?:vless|vmess|trojan|ss|socks|http)://[^\s]+', caseSensitive: false),
      '[CONFIG_REDACTED]',
    );
    safe = safe.replaceAll(
      RegExp(r'\b[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-5][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}\b'),
      '[ID_REDACTED]',
    );
    safe = safe.replaceAll(
      RegExp(r'\b(?:[0-9]{1,3}\.){3}[0-9]{1,3}\b'),
      '[IP_REDACTED]',
    );
    return safe;
  }

  Future<void> _copyConnectionDiagnostics() async {
    var running = 'unavailable';
    var nativeLog = 'No native log available';
    try {
      running = (await AetherBridge.isRunning().timeout(const Duration(seconds: 4))).toString();
    } catch (error) {
      running = 'diagnostic error: ${error.runtimeType}';
    }
    try {
      final log = await AetherBridge.lastLog().timeout(const Duration(seconds: 4));
      if (log.trim().isNotEmpty) nativeLog = _redactDiagnosticText(log);
    } catch (error) {
      nativeLog = 'diagnostic error: ${error.runtimeType}';
    }
    final report = [
      'Click2Ray connection diagnostic',
      'Time: ${DateTime.now().toIso8601String()}',
      'Platform: ${Platform.operatingSystem}',
      'Xray: $coreVersion',
      'Engine: ${_activeUsesAether ? 'Aether + Xray' : (_aetherFallbackActive ? 'Xray fallback' : 'Xray')}',
      'IPv6 enabled: $ipv6Enabled',
      'Aether running: $running',
      '',
      'Connection status:',
      _redactDiagnosticText(connectionInfo),
      '',
      'Aether native log:',
      nativeLog,
    ].join('\n');
    await Clipboard.setData(ClipboardData(text: report));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('گزارش تشخیصی کپی شد؛ قبل از ارسال آن را مرور کنید.')),
      );
    }
  }

  Future<void> _requestNotificationPermissionIfNeeded() async {
    try {
      final status = await Permission.notification.status;
      if (status.isDenied) {
        final requested = await Permission.notification.request();
        if (!requested.isGranted && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('اعلان اتصال غیرفعال ماند؛ ممکن است اعلان دائمی VPN در نوار اعلان‌ها نمایش داده نشود.'),
          ));
        }
      }
    } catch (_) {
      // Notification permission is optional; VPN connection must remain available.
    }
  }

  Future<void> _verifyTunnelTraffic() async {
    final token = ++_trafficProbeToken;
    if (_activeUsesAether) {
      if (mounted) setState(() {
        _tunnelTrafficVerified = false;
        connectionInfo = 'هسته اتصال فعال است؛ آزمون عبور ترافیک برنامه در حالت Aether قابل انتساب به تونل نیست.';
      });
      return;
    }
    if (mounted) setState(() => connectionInfo = 'مرحله ۴/۴ · بررسی درخواست واقعی از مسیر تونل…');
    try {
      String? verifiedIp;
      Object? lastProbeError;
      final endpoints = <Uri>[
        Uri.parse('https://api.ipify.org?format=json'),
        Uri.parse('https://www.cloudflare.com/cdn-cgi/trace'),
      ];
      for (final endpoint in endpoints) {
        try {
          final response = await http.get(
            endpoint,
            headers: const {
              'Accept': 'application/json,text/plain,*/*',
              'Cache-Control': 'no-cache',
            },
          ).timeout(const Duration(seconds: 5));
          if (response.statusCode != 200) {
            throw HttpException('HTTP ${response.statusCode}');
          }
          String? candidateIp;
          if (endpoint.host == 'api.ipify.org') {
            final decoded = jsonDecode(response.body);
            if (decoded is Map && decoded['ip'] is String) {
              candidateIp = decoded['ip'] as String;
            }
          } else {
            for (final line in response.body.split(RegExp(r'\r?\n'))) {
              if (line.startsWith('ip=')) {
                candidateIp = line.substring(3).trim();
                break;
              }
            }
          }
          if (candidateIp == null ||
              InternetAddress.tryParse(candidateIp) == null) {
            throw const FormatException('پاسخ مسیرسنج معتبر نبود');
          }
          verifiedIp = candidateIp;
          break;
        } catch (error) {
          lastProbeError = error;
        }
      }
      if (token != _trafficProbeToken || !mounted || !connected) return;
      if (verifiedIp == null) {
        throw lastProbeError ?? const FormatException('هیچ مقصد HTTPS پاسخ معتبر نداد');
      }
      setState(() {
        _tunnelTrafficVerified = true;
        connectionInfo = 'تونل فعال است · درخواست واقعی HTTPS موفق شد · IP خروجی دریافت شد';
      });
      final successfulConfig = selectedConfig;
      if (successfulConfig != null) {
        unawaited(_rememberSuccessfulConfig(successfulConfig));
        unawaited(_runAutomaticInstagramProbe(successfulConfig));
        _startSessionQualityMonitor();
      }
    } catch (error) {
      if (token != _trafficProbeToken || !mounted || !connected) return;
      setState(() {
        _tunnelTrafficVerified = false;
        connectionInfo = 'موتور VPN متصل گزارش شده، اما عبور ترافیک هنوز تأیید نشد: ${error.runtimeType}';
      });
    }
  }

  Future<void> toggleConnection() async {
    if (connectionBusy || _quickConnectInProgress) return;
    if (connected) {
      await _toggleConnectionSingleAttempt();
      return;
    }
    await _quickConnectAndConnect();
  }

  Future<void> _toggleConnectionSingleAttempt() async {
    if (connectionBusy) return;
    if (connected) {
      _trafficProbeToken++;
      manualDisconnectRequested = true;
      setState(() { connectionBusy = true; connectionInfo = 'در حال قطع اتصال…'; });
      var stopped = false;
      try {
        if (_activeVpnEngine == 'openvpn') {
          await _openVpn.disconnect().timeout(const Duration(seconds: 12));
        } else {
          await coreEngine.stop().timeout(const Duration(seconds: 12));
          if (useAetherEngine) await AetherBridge.stop().timeout(const Duration(seconds: 8));
        }
        stopped = true;
      } on TimeoutException {
        if (mounted) setState(() => connectionInfo = 'پاسخ موتور برای قطع اتصال دیر شد؛ وضعیت را بررسی کنید');
      } catch (e) {
        if (mounted) setState(() => connectionInfo = 'خطا در قطع اتصال: $e');
      } finally {
        if (mounted) setState(() {
          if (stopped) {
            connected = false;
            _tunnelTrafficVerified = false;
            _aetherFallbackActive = false;
            _activeVpnEngine = 'xray';
          }
          connectionBusy = false;
          if (stopped) connectionInfo = 'اتصال قطع شد';
        });
      }
      return;
    }
    manualDisconnectRequested = false;
    final link = selectedConfig;
    if (link == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ابتدا یک کانفیگ انتخاب کنید')));
      return;
    }
    setState(() { connectionBusy = true; connectionInfo = 'مرحله ۱/۴ · اعتبارسنجی ساختاری کانفیگ…'; });
    try {
      final preflight = const ConfigPreflightValidator().validate(link);
      if (!preflight.valid) {
        if (mounted) setState(() => connectionInfo = 'کانفیگ رد شد: ${preflight.reason}');
        return;
      }
      if (mounted) setState(() => connectionInfo = 'مرحله ۲/۴ · آماده‌سازی مجوز VPN…');
      final chainLinks = proxyChainConfigs.isEmpty ? <String>[link] : proxyChainConfigs;
      for (final chainLink in chainLinks) {
        final chainCheck = const ConfigPreflightValidator().validate(chainLink);
        if (!chainCheck.valid) {
          if (mounted) setState(() => connectionInfo = 'کانفیگ زنجیره رد شد: ${chainCheck.reason}');
          return;
        }
      }
      final chainJson = chainLinks.map((item) => V2ray.parseFromURL(item).getFullConfiguration()).toList();
      final xrayConfig = _runtimeConfig(XrayProxyChainBuilder.compose(chainJson));
      var effectiveConfig = xrayConfig;
      var aetherStarted = false;
      _aetherFallbackActive = false;
      final parser = V2ray.parseFromURL(link);
      final xrayRemark = chainLinks.length > 1
          ? 'Click2Ray · زنجیره ${chainLinks.length} مرحله‌ای'
          : (parser.remark.isEmpty ? 'Click2Ray' : parser.remark);
      final permission = await coreEngine.requestPermission().timeout(const Duration(seconds: 20));
      if (!permission) {
        if (mounted) setState(() => connectionInfo = 'مجوز VPN داده نشد');
        return;
      }
      await _requestNotificationPermissionIfNeeded();
      if (useAetherEngine) {
        try {
          effectiveConfig = XrayAetherRouter.attach(xrayConfig);
          if (mounted) setState(() => connectionInfo = 'مرحله ۳/۴ · راه‌اندازی پل Native Aether…');
          await AetherBridge.start(ipv6Enabled: ipv6Enabled).timeout(const Duration(seconds: 18));
          aetherStarted = true;
        } catch (aetherError) {
          try { await AetherBridge.stop().timeout(const Duration(seconds: 8)); } catch (_) {}
          _aetherFallbackActive = true;
          effectiveConfig = xrayConfig;
          if (mounted) setState(() => connectionInfo =
              'Aether آماده نشد؛ ادامه اتصال با موتور Xray: ${aetherError.runtimeType}');
        }
      }
      if (mounted) setState(() => connectionInfo = aetherStarted
          ? 'مرحله ۳/۴ · راه‌اندازی Xray روی پل Aether…'
          : (_aetherFallbackActive ? 'مرحله ۳/۴ · راه‌اندازی Xray جایگزین…' : 'مرحله ۳/۴ · راه‌اندازی هسته VPN و تونل…'));

      Future<bool> startEngine(String config, String remark) {
        return coreEngine.start(
          remark: remark,
          config: config,
          blockedApps: excludedApps.toList(),
        ).timeout(const Duration(seconds: 15));
      }

      var started = false;
      _activeVpnEngine = 'xray';
      try {
        started = await startEngine(
          effectiveConfig,
          aetherStarted ? 'Click2Ray · Aether + Xray' : xrayRemark,
        );
      } catch (_) {
        if (!aetherStarted) rethrow;
        try { await coreEngine.stop().timeout(const Duration(seconds: 8)); } catch (_) {}
        try { await AetherBridge.stop().timeout(const Duration(seconds: 8)); } catch (_) {}
        aetherStarted = false;
        _aetherFallbackActive = true;
        effectiveConfig = xrayConfig;
        if (mounted) setState(() => connectionInfo =
            'راه‌اندازی Xray روی Aether ناموفق بود؛ تلاش با Xray مستقل…');
        started = await startEngine(xrayConfig, xrayRemark);
      }
      if (!started && aetherStarted) {
        try { await coreEngine.stop().timeout(const Duration(seconds: 8)); } catch (_) {}
        try { await AetherBridge.stop().timeout(const Duration(seconds: 8)); } catch (_) {}
        aetherStarted = false;
        _aetherFallbackActive = true;
        effectiveConfig = xrayConfig;
        if (mounted) setState(() => connectionInfo =
            'Aether نتوانست تونل Xray را راه‌اندازی کند؛ تلاش با Xray مستقل…');
        started = await startEngine(xrayConfig, xrayRemark);
      }
      if (!started) throw StateError('موتور Xray نتوانست تونل VPN را راه‌اندازی کند.');
      if (mounted) setState(() => connectionInfo = _aetherFallbackActive
          ? 'Aether در دسترس نبود؛ موتور Xray راه‌اندازی شد و در انتظار وضعیت تونل است.'
          : 'هسته راه‌اندازی شد؛ در انتظار تأیید وضعیت تونل…');
    } on TimeoutException catch (error) {
      var timeoutDetail = error.toString();
      if (useAetherEngine) {
        try {
          final running = await AetherBridge.isRunning().timeout(const Duration(seconds: 3));
          final log = await AetherBridge.lastLog().timeout(const Duration(seconds: 3));
          timeoutDetail += '\nAether running: $running';
          if (log.trim().isNotEmpty) timeoutDetail += '\nAether log: $log';
        } catch (diagnosticError) {
          timeoutDetail += '\nAether diagnostics unavailable: $diagnosticError';
        }
        try { await AetherBridge.stop(); } catch (_) {}
      }
      // A stalled platform-channel call must not leave the UI permanently busy.
      try {
        await coreEngine.stop().timeout(const Duration(seconds: 8));
      } catch (_) {}
      if (mounted) setState(() {
        connected = false;
        _aetherFallbackActive = false;
        connectionInfo = 'راه‌اندازی موتور بیش از حد طول کشید؛ اتصال لغو شد: $timeoutDetail';
      });
    } catch (e) {
      var detail = e.toString();
      if (useAetherEngine) {
        try {
          final running = await AetherBridge.isRunning().timeout(const Duration(seconds: 3));
          final log = await AetherBridge.lastLog().timeout(const Duration(seconds: 3));
          detail += '\nAether running: $running';
          if (log.trim().isNotEmpty) detail += '\nAether log: $log';
        } catch (diagnosticError) {
          detail += '\nAether diagnostics unavailable: $diagnosticError';
        }
        try { await AetherBridge.stop(); } catch (_) {}
      }
      if (mounted) setState(() { connected = false; _aetherFallbackActive = false; connectionInfo = 'خطا در اتصال: $detail'; });
    } finally {
      if (mounted) setState(() => connectionBusy = false);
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
        final raw = link.substring(8).split('#').first;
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
    };
    for (final entry in checks.entries) {
      if (entry.value.any((pattern) => pattern.hasMatch(value))) return entry.key;
    }
    return null;
  }

  Future<void> importFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final raw = data?.text ?? '';
    final parsed = raw.split(RegExp(r'\r?\n'))
      .map((e) => e.trim())
      .where((e) => RegExp(r'^(vless|vmess|trojan|ss|hy2|hysteria2|tuic)://', caseSensitive: false).hasMatch(e))
      .toSet().toList();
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

  void stopGithubHunter() {
    if (!githubHunterBusy || !hunterStopAvailable || hunterStopRequested) return;
    hunterStopRequested = true;
    _activeHunter?.close();
    if (mounted) setState(() => githubHunterStatus = 'درخواست توقف ثبت شد؛ عملیات جاری در حال پایان است…');
  }

  Future<void> _runBackgroundHunterDiscovery() async {
    if (!mounted || !connected || _activeUsesAether || connectionBusy ||
        _quickConnectInProgress || autoSwitchInProgress || githubHunterBusy ||
        _backgroundHunterRunning || testing || loading) {
      return;
    }
    _backgroundHunterRunning = true;
    InternetConfigHunter? hunter;
    try {
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now().millisecondsSinceEpoch;
      final lastRun = prefs.getInt('click2ray_background_hunter_at') ?? 0;
      if (now - lastRun < const Duration(hours: 6).inMilliseconds) return;
      await prefs.setInt('click2ray_background_hunter_at', now);

      hunter = InternetConfigHunter();
      final report = await hunter.discoverDetailed();
      if (!mounted || !connected || _activeUsesAether) return;

      final existing = <String>{
        ...nodesByFeed.values.expand((items) => items),
        ...personalGroups.values.expand((items) => items),
      };
      final group = personalGroups.putIfAbsent('شکار خودکار', () => <String>[]);
      final newCandidates = <String>[];
      for (final raw in report.configs) {
        final link = raw.trim();
        if (link.isEmpty || existing.contains(link) || newCandidates.length >= 18) continue;
        final preflight = const ConfigPreflightValidator().validate(link);
        if (!preflight.valid) continue;
        try {
          V2ray.parseFromURL(link).getFullConfiguration();
          newCandidates.add(link);
          existing.add(link);
          configSourceByLink[link] = report.configSources[link] ?? 'منبع عمومی';
        } catch (_) {}
      }
      if (newCandidates.isEmpty) return;

      group.addAll(newCandidates);
      await _savePersonalConfigs();
      if (mounted) setState(() => githubHunterStatus =
          'شکار پس‌زمینه: ${newCandidates.length} کانفیگ تازه پیدا شد؛ در حال بررسی اولیه…');

      // Keep background work deliberately small so it does not compete with
      // the user's active traffic. Only a handful of candidates are probed.
      final probeCandidates = newCandidates.take(6).toList();
      final results = await Future.wait(probeCandidates.map((link) async {
        try {
          final parsed = V2ray.parseFromURL(link);
          final delay = await coreEngine.getServerDelay(
            config: parsed.getFullConfiguration(),
          ).timeout(const Duration(seconds: 5));
          return MapEntry(link, delay > 0 ? delay : -1);
        } catch (_) {
          return MapEntry(link, -1);
        }
      }));
      if (!mounted || !connected || _activeUsesAether) return;
      for (final result in results) {
        delays[result.key] = result.value;
        _recordLatencySample(result.key, result.value);
        _recordHunterSourceOutcome(
          configSourceByLink[result.key] ?? '',
          result.value > 0,
        );
      }
      await _savePersonalConfigs();
      await _saveLatencyHistory();
      await _saveHunterSourceQuality();
      if (mounted) setState(() => githubHunterStatus =
          'شکار پس‌زمینه کامل شد؛ ${newCandidates.length} کانفیگ ذخیره و ${results.where((item) => item.value > 0).length} مورد پاسخ‌گو بودند.');
    } catch (_) {
      // Background discovery is opportunistic and must never interrupt VPN use.
    } finally {
      hunter?.close();
      _backgroundHunterRunning = false;
    }
  }

  Future<void> runGithubHunter() async {
    if (githubHunterBusy || loading || testing || connectionBusy || !engineReady) return;
    if (_activeUsesAether) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('شکارچی در حالت Aether هنوز به پراکسی محلی Aether متصل نیست؛ برای جست‌وجوی قابل‌انتساب، موتور Xray را انتخاب کنید.'),
        duration: Duration(seconds: 5),
      ));
      return;
    }
    setState(() {
      githubHunterBusy = true;
      hunterStopAvailable = true;
      githubHunterStatus = 'در حال آماده‌سازی جست‌وجوی چندمنبعی…';
      info = 'شکارچی هوشمند در حال بررسی منابع عمومی اینترنت و GitHub است';
    });
    final hunter = InternetConfigHunter();
    _activeHunter = hunter;
    hunterStopRequested = false;
    try {
      final report = await hunter.discoverDetailed(onProgress: (message) {
        if (!hunterStopRequested && mounted) setState(() => githubHunterStatus = message);
      });
      if (hunterStopRequested) {
        if (mounted) setState(() { githubHunterStatus = 'جست‌وجو به درخواست کاربر متوقف شد.'; info = githubHunterStatus; });
        return;
      }
      if (mounted) setState(() => githubHunterStatus = report.summary);
      final existing = <String>{
        ...nodesByFeed.values.expand((items) => items),
        ...personalGroups.values.expand((items) => items),
      };
      final candidates = <String>[];
      final candidateSources = <String, String>{};
      for (final rawLink in report.configs) {
        final link = rawLink.trim();
        if (link.isEmpty || existing.contains(link)) continue;
        try {
          final parsed = V2ray.parseFromURL(link);
          parsed.getFullConfiguration();
          candidates.add(link);
          final source = report.configSources[link] ?? 'منبع عمومی';
          candidateSources[link] = source;
          configSourceByLink[link] = source;
        } catch (_) {}
        if (candidates.length >= 36) break;
      }
      if (candidates.isEmpty) {
        if (mounted) {
          setState(() {
            githubHunterStatus = report.hadNetworkErrors
                ? 'جست‌وجو کامل نشد؛ ${report.summary}\n${report.errors.take(3).join(' | ')}'
                : 'کانفیگ جدید و قابل‌استفاده‌ای پیدا نشد؛ ${report.summary}';
            info = githubHunterStatus;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(report.hadNetworkErrors
                ? 'برخی منابع اینترنتی در دسترس نبودند. جزئیات در گزارش شکارچی آمده است.'
                : 'کانفیگ جدید و قابل‌استفاده‌ای پیدا نشد.')),
          );
        }
        return;
      }

      final measured = <String>[];
      for (var start = 0; start < candidates.length; start += 12) {
        if (hunterStopRequested) break;
        final batch = candidates.skip(start).take(12).toList();
        if (mounted) setState(() => githubHunterStatus =
            'آزمون تأخیر اولیه: ${measured.length} از ${candidates.length}');
        final results = await Future.wait(batch.map((link) async {
          try {
            final parsed = V2ray.parseFromURL(link);
            final delay = await coreEngine.getServerDelay(
              config: parsed.getFullConfiguration(),
            ).timeout(const Duration(seconds: 7));
            return MapEntry(link, delay > 0 ? delay : -1);
          } catch (_) {
            return MapEntry(link, -1);
          }
        }));
        for (final result in results) {
          delays[result.key] = result.value;
          _recordLatencySample(result.key, result.value);
          final source = candidateSources[result.key] ?? '';
          _recordHunterSourceOutcome(source, result.value > 0);
          if (result.value > 0) measured.add(result.key);
        }
      }
      if (hunterStopRequested) {
        if (mounted) setState(() { githubHunterStatus = 'آزمون کانفیگ‌ها به درخواست کاربر متوقف شد.'; info = githubHunterStatus; });
        return;
      }

      // Recheck the strongest initial responders twice more; one ping is not a stability result.
      measured.sort((a, b) => _serverRankCost(a).compareTo(_serverRankCost(b)));
      final stabilityCandidates = measured.take(12).toList();
      for (var round = 2; round <= 3 && stabilityCandidates.isNotEmpty; round++) {
        if (hunterStopRequested) break;
        if (mounted) setState(() => githubHunterStatus =
            'بازآزمایی پایداری دور ${round} از ۳ · ${stabilityCandidates.length} سرور برتر');
        final results = await Future.wait(stabilityCandidates.map((link) async {
          try {
            final parsed = V2ray.parseFromURL(link);
            final delay = await coreEngine.getServerDelay(
              config: parsed.getFullConfiguration(),
            ).timeout(const Duration(seconds: 7));
            return MapEntry(link, delay > 0 ? delay : -1);
          } catch (_) {
            return MapEntry(link, -1);
          }
        }));
        for (final result in results) {
          delays[result.key] = result.value;
          _recordLatencySample(result.key, result.value);
          final source = candidateSources[result.key] ?? '';
          _recordHunterSourceOutcome(source, result.value > 0);
        }
      }
      if (hunterStopRequested) {
        if (mounted) setState(() { githubHunterStatus = 'بازآزمایی پایداری به درخواست کاربر متوقف شد.'; info = githubHunterStatus; });
        return;
      }
      await _saveLatencyHistory();
      await _saveHunterSourceQuality();
      measured.sort((a, b) => _serverRankCost(a).compareTo(_serverRankCost(b)));
      if (!mounted) return;
      setState(() {
        githubHunterStatus = '${measured.length} کانفیگ پاسخ‌گو در آزمون تأخیر از ${candidates.length} مورد · ${report.sourcesSucceeded}/${report.sourcesFound} منبع موفق';
      });
      if (measured.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('کانفیگ پیدا شد، اما هیچ‌کدام در آزمون اولیه تأخیر پاسخ ندادند.')),
        );
        return;
      }

      hunterStopAvailable = false;
      if (mounted) setState(() {});
      final selected = <String>{};
      final chosen = await showDialog<List<String>>(
        context: context,
        builder: (ctx) => StatefulBuilder(builder: (ctx, refreshDialog) =>
          AlertDialog(
            title: const Text('نتایج شکارچی هوشمند'),
            content: SizedBox(
              width: 520,
              height: 440,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${measured.length} کانفیگ در آزمون اولیه پاسخ دادند؛ ۱۲ مورد برتر در مجموع تا سه دور بازآزمایی شدند. این نتیجه اتصال واقعی تونل یا عبور ترافیک را تضمین نمی‌کند. پس از اتصال، تست تلگرام و اینستاگرام را اجرا کنید.',
                    style: const TextStyle(fontSize: 11, color: Colors.white60)),
                  const SizedBox(height: 8),
                  Expanded(child: ListView.builder(
                    itemCount: measured.length,
                    itemBuilder: (ctx, index) {
                      final link = measured[index];
                      final delay = _medianLatency(link) ?? delays[link] ?? -1;
                      return CheckboxListTile(
                        dense: true,
                        value: selected.contains(link),
                        onChanged: (value) => refreshDialog(() {
                          if (value == true) { selected.add(link); }
                          else { selected.remove(link); }
                        }),
                        title: Text(label(link, index), maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12)),
                        subtitle: Text('${link.split('://').first.toUpperCase()} · ${delay} ms · ${candidateSources[link] ?? 'منبع نامشخص'}',
                          style: const TextStyle(fontSize: 10, color: Colors.white54)),
                        controlAffinity: ListTileControlAffinity.leading,
                      );
                    },
                  )),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx),
                child: const Text('فعلاً نه')),
              TextButton(onPressed: () => refreshDialog(() {
                selected
                  ..clear()
                  ..addAll(measured.take(10));
              }), child: const Text('انتخاب ۱۰ مورد برتر')),
              FilledButton(
                onPressed: selected.isEmpty ? null : () => Navigator.pop(ctx, selected.toList()),
                child: Text('افزودن انتخاب‌شده‌ها (${selected.length})'),
              ),
            ],
          ),
        ),
      );
      if (chosen == null || chosen.isEmpty || !mounted) return;
      const groupName = 'کانفیگ‌های برتر اینترنت';
      setState(() {
        personalGroups.putIfAbsent(groupName, () => []);
        for (final link in chosen) {
          if (!personalGroups[groupName]!.contains(link)) {
            personalGroups[groupName]!.add(link);
          }
        }
        if (selectedConfig == null) selectedConfig = chosen.first;
        info = '${chosen.length} کانفیگ از شکارچی اینترنت به گروه اختصاصی اضافه شد';
        githubHunterStatus = info;
      });
      await _savePersonalConfigs();
      await _saveAllConfigs();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${chosen.length} کانفیگ به گروه «کانفیگ‌های برتر اینترنت» اضافه شد.')),
      );
    } catch (e) {
      if (mounted) {
        setState(() => githubHunterStatus = hunterStopRequested ? 'جست‌وجو به درخواست کاربر متوقف شد.' : 'جست‌وجو ناموفق بود: $e');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('شکارچی چندمنبعی ناموفق بود: $e')),
        );
      }
    } finally {
      hunter.close();
      if (identical(_activeHunter, hunter)) _activeHunter = null;
      hunterStopAvailable = false;
      if (mounted) setState(() => githubHunterBusy = false);
    }
  }


  /// Creates TLS fingerprint variants from configurations already saved by the user.
  /// It never discovers endpoints or fabricates server credentials.
  Future<void> runConfigForge() async {
    if (configForgeBusy || githubHunterBusy || loading || testing || !engineReady) return;
    final sourceConfigs = <String>{
      ...nodesByFeed.values.expand((items) => items),
      ...personalGroups.values.expand((items) => items),
    }.toList();
    if (sourceConfigs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ابتدا کانفیگ وارد کنید یا از شکارچی کانفیگ بگیرید.')),
      );
      return;
    }
    final forgeInputs = sourceConfigs.where((config) {
      final uri = Uri.tryParse(config);
      final security = (uri?.queryParameters['security'] ?? '').toLowerCase();
      return uri?.scheme.toLowerCase() == 'vless' &&
          (security == 'tls' || security == 'reality');
    }).toList();
    if (forgeInputs.isEmpty) {
      setState(() => configForgeStatus = 'کانفیگ VLESS با TLS یا Reality برای ساخت fingerprint پیدا نشد.');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('سازنده فعلاً فقط می‌تواند از کانفیگ‌های VLESS دارای TLS یا Reality پروفایل جایگزین بسازد.')),
      );
      return;
    }
    setState(() { configForgeBusy = true; configForgeStatus = 'در حال بررسی و ساخت پروفایل‌های جایگزین…'; });
    try {
      final sourceMap = <String, String>{
        for (final config in forgeInputs) config: configSourceByLink[config] ?? 'کانفیگ‌های ذخیره‌شده',
      };
      final result = const ClickConfigForge().forge(forgeInputs, sourceByConfig: sourceMap, maxCandidates: 180);
      final generated = <ConfigForgeCandidate>[];
      for (final candidate in result.candidates.where((item) => item.generated)) {
        try {
          final parsed = V2ray.parseFromURL(candidate.config);
          parsed.getFullConfiguration();
          generated.add(candidate);
        } catch (_) {}
      }
      if (!mounted) return;
      if (generated.isEmpty) {
        setState(() => configForgeStatus = 'پروفایل جایگزین جدیدی ساخته نشد · ${result.rejectedInputs} ورودی نامعتبر');
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('از کانفیگ‌های موجود، پروفایل TLS جایگزین قابل‌ساختی پیدا نشد.')));
        return;
      }
      if (mounted) setState(() => configForgeStatus = '${generated.length} پروفایل جایگزین ساخته شد؛ منتظر انتخاب شما');
      final selected = <String>{};
      final chosen = await showDialog<List<String>>(
        context: context,
        builder: (ctx) => StatefulBuilder(builder: (ctx, refreshDialog) => AlertDialog(
          title: const Text('پروفایل‌های ساخته‌شده'),
          content: SizedBox(width: 520, height: 420, child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${generated.length} پروفایل TLS از کانفیگ‌های موجود ساخته شد. آدرس سرور، پورت و اطلاعات احراز هویت تغییر نکرده‌اند. ساخت پروفایل به معنی تأیید اتصال یا عبور ترافیک نیست.',
                style: const TextStyle(fontSize: 11, color: Colors.white60)),
              const SizedBox(height: 8),
              Expanded(child: ListView.builder(
                itemCount: generated.length,
                itemBuilder: (ctx, index) {
                  final item = generated[index];
                  return CheckboxListTile(
                    dense: true,
                    value: selected.contains(item.config),
                    onChanged: (value) => refreshDialog(() {
                      if (value == true) { selected.add(item.config); } else { selected.remove(item.config); }
                    }),
                    title: Text(item.strategy, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    subtitle: Text('${item.config.split('://').first.toUpperCase()} · منبع: ${item.source}',
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: Colors.white54)),
                    controlAffinity: ListTileControlAffinity.leading,
                  );
                },
              )),
            ],
          )),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('انصراف')),
            TextButton(onPressed: () => refreshDialog(() { selected..clear()..addAll(generated.map((item) => item.config)); }), child: const Text('انتخاب همه')),
            FilledButton(onPressed: selected.isEmpty ? null : () => Navigator.pop(ctx, selected.toList()),
              child: Text('ذخیره انتخاب‌شده‌ها (${selected.length})')),
          ],
        )),
      );
      if (chosen == null || chosen.isEmpty || !mounted) return;
      const groupName = 'پروفایل‌های ساخته‌شده';
      setState(() {
        personalGroups.putIfAbsent(groupName, () => []);
        for (final config in chosen) {
          if (!personalGroups[groupName]!.contains(config)) personalGroups[groupName]!.add(config);
          configSourceByLink[config] = 'Click Config Forge · TLS fingerprint';
        }
        configForgeStatus = '${chosen.length} پروفایل در گروه اختصاصی ذخیره شد';
        info = configForgeStatus;
      });
      await _savePersonalConfigs();
      await _saveAllConfigs();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${chosen.length} پروفایل در گروه «پروفایل‌های ساخته‌شده» ذخیره شد.')));
    } catch (e) {
      if (mounted) setState(() => configForgeStatus = 'ساخت پروفایل ناموفق بود: $e');
    } finally {
      if (mounted) setState(() => configForgeBusy = false);
    }
  }

  Future<void> _showHealthCenter() async {
    final healthy = delays.values.where((value) => value > 0).length;
    final total = _uniqueNodeCount;
    var auditBusy = false;
    Map<String, dynamic> auditResults = {};
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refreshDialog) {
          Future<void> runAudit() async {
            if (!connected || auditBusy || _activeUsesAether) return;
            refreshDialog(() {
              auditBusy = true;
              auditResults = {};
            });
            final result = await NetworkSecurityAudit.run();
            if (!ctx.mounted) return;
            refreshDialog(() {
              auditResults = result;
              auditBusy = false;
            });
          }

          Widget auditRow(String title, String value, {bool warning = false}) =>
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  warning ? Icons.warning_amber_rounded : Icons.verified_outlined,
                  color: warning ? Colors.orangeAccent : Colors.lightGreenAccent,
                ),
                title: Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                subtitle: Text(value, style: const TextStyle(fontSize: 11)),
              );

          final dns = auditResults['dns'] is Map
              ? Map<String, dynamic>.from(auditResults['dns'] as Map)
              : <String, dynamic>{};
          final verdict = dns['verdict'] is Map
              ? Map<String, dynamic>.from(dns['verdict'] as Map)
              : <String, dynamic>{};
          final client = dns['client'] is Map
              ? Map<String, dynamic>.from(dns['client'] as Map)
              : <String, dynamic>{};
          final resolvers = dns['resolvers'] is List
              ? (dns['resolvers'] as List).whereType<Map>().toList()
              : <Map>[];
          final status = (verdict['status'] ?? '').toString();
          final dnsStatus = switch (status) {
            'no_leak' => 'مسیر DNS یکپارچه مشاهده شد؛ نشت تفکیکی در این نوبت دیده نشد',
            'split' => 'چند مسیر/Resolver مشاهده شد؛ احتمال نشت یا مسیر DNS ناهمگون وجود دارد',
            'inconclusive' => 'نتیجه قطعی نیست؛ این وضعیت به معنی امن‌بودن نیست',
            '' => (auditResults['dnsError'] ?? 'آزمون DNS اجرا نشده').toString(),
            _ => 'وضعیت ناشناخته: $status',
          };
          final resolverGroups = dns['groups'] is List
              ? (dns['groups'] as List).whereType<Map>().toList()
              : <Map>[];
          final resolverLines = resolverGroups.isNotEmpty
              ? resolverGroups.take(5).map((entry) {
                  final name = (entry['label'] ?? entry['operator'] ?? 'Resolver ناشناس').toString();
                  final members = entry['members'] is List ? (entry['members'] as List).length : 0;
                  final state = (entry['status'] ?? '').toString();
                  return [name, '$members نشانی', state].where((part) => part.isNotEmpty).join(' · ');
                }).toList()
              : resolvers.take(5).map((entry) {
                  final operatorName = (entry['operator'] ?? entry['hostname'] ?? 'Resolver ناشناس').toString();
                  final ip = (entry['ip'] ?? entry['ip_address'] ?? '').toString();
                  final country = (entry['country'] ?? '').toString();
                  return [operatorName, ip, country].where((part) => part.isNotEmpty).join(' · ');
                }).toList();

          return AlertDialog(
            title: const Text('مرکز سلامت و امنیت'),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'آزمون IP و DNS از داخل مسیر برنامه انجام می‌شود. در حالت Xray، ترافیک خود Click2Ray نیز وارد تونل می‌شود تا نتیجه، مسیر VPN را اندازه‌گیری کند.',
                      style: TextStyle(fontSize: 11, color: Colors.white60),
                    ),
                    const SizedBox(height: 10),
                    auditRow('موتور Xray', engineReady ? 'آماده · $coreVersion' : 'آماده نیست', warning: !engineReady),
                    auditRow('وضعیت VPN', connected ? 'اتصال برقرار' : 'متصل نیست', warning: !connected),
                    auditRow('IPv6 در تنظیمات', ipv6Enabled ? 'فعال' : 'غیرفعال', warning: !ipv6Enabled),
                    auditRow('DNS انتخابی', activeDns),
                    auditRow('سرورهای پاسخ‌گو', '$healthy از $total', warning: healthy == 0),
                    auditRow('Aether', _activeUsesAether ? 'فعال · آزمایشی' : (_aetherFallbackActive ? 'ناموفق · Xray جایگزین' : 'غیرفعال'), warning: _activeUsesAether || _aetherFallbackActive),
                    const Divider(),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text('آزمون زنده IP و نشت DNS', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(height: 6),
                    if (_activeUsesAether)
                      const Text(
                        'برای جلوگیری از حلقه مسیریابی، ترافیک خود برنامه در حالت Aether از VPN مستثنا است؛ بنابراین آزمون داخل برنامه نمی‌تواند مسیر Aether را معتبر اندازه‌گیری کند. برای این حالت فعلاً آزمون را اجرا نکنید.',
                        style: TextStyle(fontSize: 11, color: Colors.amberAccent),
                      )
                    else if (auditResults.isEmpty && !auditBusy)
                      const Text('هنگام اتصال Xray، آزمون را اجرا کنید تا IP خروجی و Resolverهای پاسخ‌گو شناسایی شوند.',
                        style: TextStyle(fontSize: 11, color: Colors.white60))
                    else ...[
                      if (auditBusy)
                        const Padding(
                          padding: EdgeInsets.all(12),
                          child: Row(children: [
                            SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                            SizedBox(width: 10),
                            Text('در حال اجرای آزمون IPv4، IPv6 و DNS…', style: TextStyle(fontSize: 11)),
                          ]),
                        ),
                      if (auditResults.containsKey('telegram'))
                        auditRow('دسترسی HTTPS تلگرام', auditResults['telegram'].toString(),
                          warning: auditResults['telegram'].toString().contains('ناموفق')),
                      if (auditResults.containsKey('ipv4'))
                        auditRow('IP خروجی تونل IPv4', auditResults['ipv4'].toString(),
                          warning: auditResults['ipv4'].toString().startsWith('نامشخص')),
                      if (auditResults.containsKey('ipv6'))
                        auditRow('IP خروجی تونل IPv6', auditResults['ipv6'].toString(),
                          warning: auditResults['ipv6'].toString().startsWith('در دسترس نیست')),
                      if (dns.isNotEmpty) ...[
                        auditRow('نتیجه نشت DNS', dnsStatus, warning: status != 'no_leak'),
                        if (client.isNotEmpty)
                          auditRow('IP دیده‌شده توسط آزمون DNS',
                            [client['ip'], client['org'], client['country']].where((v) => v != null && v.toString().isNotEmpty).join(' · ')),
                        auditRow('تعداد پرس‌وجوهای مشاهده‌شده',
                          '${dns['lookups'] ?? 'نامشخص'} از ${auditResults['dnsRequested'] ?? 'نامشخص'} نام آزمایشی'),
                        for (final line in resolverLines)
                          auditRow('Resolver مشاهده‌شده', line, warning: status == 'split'),
                        if (resolverLines.isEmpty)
                          auditRow('Resolverها', 'هیچ Resolver قابل‌شناسایی گزارش نشد', warning: true),
                        if (verdict['detail'] != null)
                          auditRow('توضیح سرویس آزمون', verdict['detail'].toString()),
                      ],
                      if (auditResults['dnsError'] != null)
                        auditRow('خطای آزمون DNS', auditResults['dnsError'].toString(), warning: true),
                    ],
                    const SizedBox(height: 8),
                    const Text(
                      'حریم خصوصی: برای آزمون DNS نام‌های یکتای آزمایشی به dnsleak.dev فرستاده می‌شوند. این سرویس IP عمومی و Resolverهای درخواست را می‌بیند و طبق مستندات، نتیجه آزمون را حدود ۱۰ دقیقه نگه می‌دارد. نتیجه فقط وضعیت همین اتصال و همین لحظه است.',
                      style: TextStyle(fontSize: 10, color: Colors.amberAccent),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: !connected || auditBusy || _activeUsesAether ? null : runAudit,
                child: Text(auditBusy ? 'در حال بررسی…' : 'اجرای آزمون شبکه'),
              ),
              TextButton(
                onPressed: () { Navigator.pop(ctx); _showEngineDiagnostics(); },
                child: const Text('گزارش موتور'),
              ),
              FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('بستن')),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showEndpointDiagnostics() async {
    var busy = false;
    var progress = 'پروفایل شبکه: ${_activeNetworkProfile.label} · برای بررسی DNS و HTTPS آزمون را اجرا کنید.';
    List<EndpointProbeResult> results = [];
    List<EndpointProbeResult> serviceResults = [];
    List<MediaAssetProbeResult> mediaResults = [];
    bool serviceBusy = false;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, updateDialog) => AlertDialog(
          title: const Text('آزمایشگاه سازگاری شبکه'),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(progress, style: const TextStyle(fontSize: 12, color: Colors.white70)),
                const SizedBox(height: 10),
                if (busy || serviceBusy) const LinearProgressIndicator(minHeight: 3),
                const Text(
                  'اگر Xray متصل باشد، آزمون مسیر VPN همین برنامه را می‌سنجد؛ در حالت قطع اتصال، مسیر اینترنت عادی بررسی می‌شود. هنگام اتصال Aether، آزمون‌های قابل‌انتساب به تونل غیرفعال‌اند. نتیجه نیز تضمین‌کننده بارگذاری واقعی داخل تلگرام یا اینستاگرام نیست.',
                  style: TextStyle(fontSize: 10, color: Colors.white60, height: 1.4),
                ),
                const SizedBox(height: 8),
                if (serviceResults.isNotEmpty || mediaResults.isNotEmpty) ...[
                  Card(
                    color: const Color(0xFF123044),
                    child: Padding(
                      padding: const EdgeInsets.all(9),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('سازگاری مسیر سرویس‌ها', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
                          const SizedBox(height: 4),
                          Text(
                            'بخش تصویر، دریافت واقعی فایل تصویری کوچک از CDN عمومی را می‌سنجد؛ این آزمون معادل بارگذاری فید، ورود یا پخش ویدئو نیست.',
                            style: const TextStyle(fontSize: 10, color: Colors.white70),
                          ),
                        ],
                      ),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 300),
                    child: ListView(
                      shrinkWrap: true,
                      children: serviceResults.map((item) => ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(item.name, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                        subtitle: Text(
                          'DNS: ${item.dns}\nHTTPS: ${item.tlsHttp}',
                          style: const TextStyle(fontSize: 10, color: Colors.white70),
                        ),
                        trailing: Text('${item.elapsed.inMilliseconds} ms', style: const TextStyle(fontSize: 10)),
                      )).toList(),
                    ),
                  ),
                ],
                if (mediaResults.isNotEmpty) ...[
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 150),
                    child: ListView(shrinkWrap: true, children: mediaResults.map((item) => ListTile(
                      dense: true, contentPadding: EdgeInsets.zero,
                      title: Text(item.name, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                      subtitle: Text('${item.statusLabel} · ${item.contentType.isEmpty ? 'نوع محتوا نامشخص' : item.contentType}${item.error == null ? '' : '\\n${item.error}'}', style: const TextStyle(fontSize: 10, color: Colors.white70)),
                      trailing: Text('${item.elapsed.inMilliseconds} ms', style: const TextStyle(fontSize: 10)),
                    )).toList()),
                  ),
                ],
                if (results.isNotEmpty) ...[
                  Card(
                    color: const Color(0xFF123044),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(NetworkDiagnosticSummary.from(results).title,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
                          const SizedBox(height: 5),
                          Text(NetworkDiagnosticSummary.from(results).detail,
                            style: const TextStyle(fontSize: 10, color: Colors.white70, height: 1.5)),
                          const SizedBox(height: 5),
                          Text('پروفایل هنگام اجرا: ${_activeNetworkProfile.label}',
                            style: const TextStyle(fontSize: 10, color: Colors.cyanAccent)),
                        ],
                      ),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 420),
                    child: ListView(
                      shrinkWrap: true,
                      children: results.map((item) => ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(item.name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                        subtitle: Text(
                          'DNS: ${item.dns}\nHTTPS: ${item.tlsHttp}\n${item.diagnosis}${item.detail.isEmpty ? '' : '\nجزئیات: ${item.detail}'}',
                          style: const TextStyle(fontSize: 10, color: Colors.white70),
                        ),
                        trailing: Text('${item.elapsed.inMilliseconds} ms', style: const TextStyle(fontSize: 10)),
                      )).toList(),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy || serviceBusy || !connected || _activeUsesAether || selectedConfig == null ? null : () async {
                updateDialog(() {
                  serviceBusy = true;
                  serviceResults = [];
                  mediaResults = [];
                  progress = 'آزمون HTTPS و دریافت تصویر از CDNهای تلگرام و اینستاگرام…';
                });
                try {
                  final testedProfile = selectedConfig;
                  final found = await NetworkEndpointDiagnostics.run(
                    targets: NetworkEndpointDiagnostics.serviceEndpoints,
                    onProgress: (message) {
                      if (dialogContext.mounted) updateDialog(() => progress = message);
                    },
                  );
                  final mediaFound = await MediaAssetDiagnostics.run(onProgress: (message) {
                    if (dialogContext.mounted) updateDialog(() => progress = message);
                  });
                  if (testedProfile != null) await _recordServiceCompatibility(testedProfile, found, mediaResults: mediaFound);
                  if (dialogContext.mounted) updateDialog(() {
                    serviceResults = found;
                    mediaResults = mediaFound;
                    serviceBusy = false;
                    progress = testedProfile == null
                        ? 'نتیجه نمایش داده شد؛ سرور برای ثبت امتیاز مشخص نبود.'
                        : 'نتیجه HTTPS و دریافت تصویر برای همین پروفایل شبکه ذخیره شد.';
                  });
                } catch (error) {
                  if (dialogContext.mounted) updateDialog(() {
                    serviceBusy = false;
                    progress = 'آزمون سرویس‌ها ناموفق بود: ${error.runtimeType}';
                  });
                }
              },
              child: Text(serviceBusy ? 'در حال بررسی سرویس‌ها…' : 'تست تلگرام و اینستاگرام'),
            ),
            TextButton(
              onPressed: busy || serviceBusy || connectionBusy || _activeUsesAether ? null : () async {
                updateDialog(() {
                  busy = true;
                  results = [];
                  progress = 'شبکه فعلی: ${_networkTypeLabel()} · آزمون DNS و TLS برای ۶ مقصد شروع شد…';
                });
                try {
                  final found = await NetworkEndpointDiagnostics.run(
                    onProgress: (message) {
                      if (dialogContext.mounted) updateDialog(() => progress = message);
                    },
                  );
                  if (dialogContext.mounted) updateDialog(() {
                    results = found;
                    busy = false;
                    progress = 'آزمون کامل شد. پاسخ HTTP حتی با کد 4xx/5xx نیز یعنی ارتباط TLS برقرار شده است.';
                  });
                } catch (error) {
                  if (dialogContext.mounted) updateDialog(() {
                    busy = false;
                    progress = 'اجرای آزمون ناموفق بود: ${error.runtimeType}';
                  });
                }
              },
              child: Text(busy ? 'در حال بررسی…' : 'شروع آزمون'),
            ),
            TextButton(
              onPressed: busy || serviceBusy || (results.isEmpty && serviceResults.isEmpty) ? null : () {
                final report = [
                  'Click2Ray DNS / HTTPS diagnostic',
                  'Time: ${DateTime.now().toIso8601String()}',
                  'Network type: ${_networkTypeLabel()}',
                  'Selected profile: ${selectedConfig == null ? 'unknown' : label(selectedConfig!, 0)}',
                  if (results.isNotEmpty) ...[
                    'General summary: ${NetworkDiagnosticSummary.from(results).title}',
                    NetworkDiagnosticSummary.from(results).detail,
                    'General endpoints:',
                    results.map((item) => item.toReportLine()).join('\n'),
                  ],
                  if (serviceResults.isNotEmpty) ...[
                    'Service route checks (DNS/HTTPS only; not app UI tests):',
                    serviceResults.map((item) => item.toReportLine()).join('\n'),
                  ],
                ].join('\n\n');
                Clipboard.setData(ClipboardData(text: report));
                ScaffoldMessenger.of(this.context).showSnackBar(
                  const SnackBar(content: Text('گزارش آزمون کپی شد')),
                );
              },
              child: const Text('کپی گزارش'),
            ),
            TextButton(
              onPressed: busy || serviceBusy ? null : () => Navigator.pop(dialogContext),
              child: const Text('بستن'),
            ),
          ],
        ),
      ),
    );
  }

  String _feedErrorLabel(Object error) {
    if (error is TimeoutException) return 'مهلت پاسخ تمام شد';
    if (error is SocketException) return 'خطای شبکه یا DNS';
    if (error is HandshakeException) return 'خطای TLS یا گواهی امنیتی';
    if (error is HttpException) return error.message;
    if (error is FormatException) return 'قالب پاسخ نامعتبر است';
    return 'خطای دریافت (${error.runtimeType})';
  }

  void _showAetherDirectProbeNotice() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('در حالت Aether، این عملیات از مسیر مستقیم برنامه عبور می‌کند و به تونل قابل انتساب نیست؛ برای آزمون دقیق، موتور Xray را انتخاب کنید.'),
    ));
  }

  Future<void> refreshFeeds() async {
    if (_activeUsesAether) { _showAetherDirectProbeNotice(); return; }
    if (loading || connectionBusy) return;
    setState(() {
      loading = true;
      info = 'در حال دریافت اشتراک‌ها؛ اطلاعات قبلی تا دریافت موفق حفظ می‌شوند…';
      for (final feed in feeds) {
        feedStatus[feed['name']!] = 'در صف دریافت';
      }
    });

    var successCount = 0;
    var failedCount = 0;
    for (final feed in feeds) {
      final name = feed['name']!;
      final previousNodes = List<String>.from(nodesByFeed[name] ?? const <String>[]);
      var completed = false;
      var lastError = 'پاسخ معتبر دریافت نشد';

      for (var attempt = 0; attempt < 2 && !completed; attempt++) {
        if (!mounted) return;
        setState(() {
          feedStatus[name] = attempt == 0
              ? 'در حال دریافت…'
              : 'تلاش مجدد پس از خطای شبکه…';
          info = 'دریافت منبع $name (${attempt + 1} از 2)…';
        });

        try {
          final response = await http.get(
            Uri.parse(feed['url']!),
            headers: const {
              'User-Agent': 'Click2Ray/1.0',
              'Accept': 'text/plain,*/*',
              'Cache-Control': 'no-cache',
            },
          ).timeout(const Duration(seconds: 18));

          if (response.statusCode < 200 || response.statusCode >= 300) {
            lastError = 'HTTP ${response.statusCode}';
            final retryable = response.statusCode == 429 || response.statusCode >= 500;
            if (retryable && attempt == 0) {
              await Future<void>.delayed(const Duration(milliseconds: 1200));
              continue;
            }
            break;
          }

          final body = response.body.trim();
          var decodedText = body;
          if (!body.contains('://')) {
            try {
              final compact = body.replaceAll(RegExp(r'\s+'), '');
              decodedText = utf8.decode(
                base64.decode(base64.normalize(compact)),
                allowMalformed: true,
              );
            } on FormatException {
              throw const FormatException('قالب اشتراک قابل‌شناسایی نیست');
            }
          }

          final sourceNodes = <String>{};
          final sourceIndex = feeds.indexOf(feed);
          for (final line in decodedText.split(RegExp(r'\r?\n'))) {
            final item = line.trim();
            if (!RegExp(
              r'^(vless|vmess|trojan|ss|hy2|hysteria2|tuic)://',
              caseSensitive: false,
            ).hasMatch(item)) continue;
            if ((sourceIndex == 1 || sourceIndex == 2) &&
                sourceNodes.length >= 100) break;
            sourceNodes.add(item);
          }

          if (sourceNodes.isEmpty) {
            throw const FormatException('کانفیگ معتبری در پاسخ پیدا نشد');
          }

          if (!mounted) return;
          setState(() {
            nodesByFeed[name] = sourceNodes.toList();
            feedStatus[name] = 'به‌روزرسانی موفق · ${sourceNodes.length} کانفیگ جدید';
          });
          successCount++;
          completed = true;
        } on TimeoutException catch (error) {
          lastError = _feedErrorLabel(error);
          if (attempt == 0) {
            await Future<void>.delayed(const Duration(milliseconds: 1200));
          }
        } on SocketException catch (error) {
          lastError = _feedErrorLabel(error);
          if (attempt == 0) {
            await Future<void>.delayed(const Duration(milliseconds: 1200));
          }
        } on HandshakeException catch (error) {
          lastError = _feedErrorLabel(error);
          if (attempt == 0) {
            await Future<void>.delayed(const Duration(milliseconds: 1200));
          }
        } catch (error) {
          lastError = _feedErrorLabel(error);
          break;
        }
      }

      if (!completed) {
        failedCount++;
        if (mounted) {
          setState(() {
            nodesByFeed[name] = previousNodes;
            feedStatus[name] = previousNodes.isEmpty
                ? 'ناموفق · $lastError · داده ذخیره‌شده‌ای موجود نیست'
                : 'ناموفق · $lastError · ${previousNodes.length} کانفیگ قبلی حفظ شد';
          });
        }
      }
    }

    if (!mounted) return;
    setState(() {
      loading = false;
      final total = nodesByFeed.values.fold<int>(0, (sum, list) => sum + list.length);
      final cachedCount = feedStatus.values.where((status) => status.contains('حفظ شد')).length;
      info = '$successCount منبع به‌روز شد · $failedCount منبع ناموفق · $total کانفیگ در دسترس';
      if (cachedCount > 0) info += ' · داده قبلی $cachedCount منبع حفظ شد';
      final allAvailable = <String>{
        ...nodesByFeed.values.expand((items) => items),
        ...personalGroups.values.expand((items) => items),
      };
      if (selectedConfig == null || !allAvailable.contains(selectedConfig)) {
        selectedConfig = allAvailable.isEmpty ? null : allAvailable.first;
      }
    });
    await _saveAllConfigs();
    if (totalNodes > 0) await testAllConfigs();
  }

  int get healthyNodeCount => <String>{
    ...nodesByFeed.values.expand((items) => items),
    ...personalGroups.values.expand((items) => items),
  }.where((link) => (delays[link] ?? -1) > 0).length;

  int get totalNodes => nodesByFeed.values.fold<int>(0, (sum, list) => sum + list.length) +
    personalGroups.values.fold<int>(0, (sum, list) => sum + list.length);

  int get _uniqueNodeCount => <String>{
    ...nodesByFeed.values.expand((items) => items),
    ...personalGroups.values.expand((items) => items),
  }.length;

  Future<void> testAllConfigs() async {
    if (_activeUsesAether) { _showAetherDirectProbeNotice(); return; }
    if (testing || testingGroups.isNotEmpty || testingSingleConfigs.isNotEmpty || connectionBusy || !engineReady) return;
    final all = <String>{
      ...nodesByFeed.values.expand((items) => items),
      ...personalGroups.values.expand((items) => items),
    }.toList();
    if (all.isEmpty) return;
    setState(() { testing = true; stopTestingRequested = false; testWasCancelled = false; testedCount = 0; info = 'شروع تست پرسرعت همه سرورها…'; });
    Object? persistenceError;
    try {
      // حالت حداکثر سرعت: ۱۲ تست موازی؛ نتایج هر بسته بلافاصله در هر دو صفحه نمایش داده می‌شود.
      const batchSize = 12;
      for (var start = 0; start < all.length && !stopTestingRequested; start += batchSize) {
        final batch = all.skip(start).take(batchSize).toList();
        final results = await Future.wait(batch.map((link) async {
          try {
            final parser = V2ray.parseFromURL(link);
            final delay = await coreEngine.getServerDelay(
              config: parser.getFullConfiguration(),
            ).timeout(const Duration(seconds: 7));
            return MapEntry(link, delay > 0 ? delay : -1);
          } catch (_) {
            return MapEntry(link, -1);
          }
        }));
        if (!mounted) return;
        setState(() {
          for (final result in results) {
            delays[result.key] = result.value;
            _recordLatencySample(result.key, result.value);
            hiddenNodes.remove(result.key);
          }
          testedCount += batch.length;
          info = 'تست سرورها · $testedCount از ${all.length}';
        });
      }
      // A local persistence failure must not leave the test controls locked.
      try { await _savePersonalConfigs(); } catch (error) { persistenceError ??= error; }
      try { await _saveAllConfigs(); } catch (error) { persistenceError ??= error; }
      try { await _saveLatencyHistory(); } catch (error) { persistenceError ??= error; }
    } catch (error) {
      persistenceError ??= error;
    } finally {
      if (mounted) setState(() {
        testing = false;
        final wasStopped = stopTestingRequested;
        testWasCancelled = wasStopped;
        final healthy = all.where((link) => (delays[link] ?? -1) > 0).length;
        final failed = all.length - healthy;
        info = wasStopped
            ? 'تست متوقف شد · $testedCount از ${all.length} سرور بررسی شد · $healthy سالم'
            : '$healthy سرور پاسخ‌گو از ${all.length} · $failed سرور بدون پاسخ (بدون حذف از فهرست)';
        if (persistenceError != null) info += ' · ذخیره نتایج با خطا مواجه شد';
        stopTestingRequested = false;
      });
    }
  }
  Future<void> testStabilityAllConfigs() async {
    if (_activeUsesAether) { _showAetherDirectProbeNotice(); return; }
    if (stabilityTestBusy || testing || testingGroups.isNotEmpty || testingSingleConfigs.isNotEmpty || connectionBusy || !engineReady || _uniqueNodeCount == 0) return;
    setState(() => stabilityTestBusy = true);
    try {
      // Three quick rounds provide enough samples for a first reliability score.
      for (var round = 0; round < 3; round++) {
        if (!mounted || testWasCancelled) break;
        await testAllConfigs();
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(testWasCancelled
              ? 'آزمون پایداری متوقف شد؛ نتایج دورهای تکمیل‌شده حفظ شدند.'
              : 'آزمون سه‌مرحله‌ای پایداری کامل شد؛ رتبه سرورها به‌روزرسانی شد.')),
        );
      }
    } finally {
      if (mounted) setState(() => stabilityTestBusy = false);
    }
  }

  void _openServerSection(String mode) {
    setState(() {
      serverListMode = mode;
      selectedTab = 1;
    });
  }

  Future<void> _selectAndTestConfig(String link) async {
    if (_activeUsesAether) { _showAetherDirectProbeNotice(); return; }
    setState(() => selectedConfig = link);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('click2ray_selected_config', link);
    if (!mounted || !engineReady || testing || testingGroups.isNotEmpty ||
        testingSingleConfigs.contains(link)) return;

    setState(() => testingSingleConfigs.add(link));
    try {
      final parser = V2ray.parseFromURL(link);
      final delay = await coreEngine.getServerDelay(
        config: parser.getFullConfiguration(),
      ).timeout(const Duration(seconds: 8));
      if (!mounted) return;
      setState(() {
        delays[link] = delay > 0 ? delay : -1;
        _recordLatencySample(link, delay > 0 ? delay : -1);
        if (delay > 0) {
          hiddenNodes.remove(link);
        } else {
          hiddenNodes.add(link);
        }
      });
      await _saveLatencyHistory();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(delay > 0 ? 'تست سرور موفق بود · $delay ms' : 'این سرور پاسخ‌گو نبود'),
          duration: const Duration(seconds: 1),
        ));
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          delays[link] = -1;
          hiddenNodes.add(link);
          _recordLatencySample(link, -1);
        });
        await _saveLatencyHistory();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تست این سرور ناموفق بود'), duration: Duration(seconds: 1)),
        );
      }
    } finally {
      if (mounted) setState(() => testingSingleConfigs.remove(link));
    }
  }

  Future<void> testGroupConfigs(String title, List<String> nodes) async {
    if (_activeUsesAether) { _showAetherDirectProbeNotice(); return; }
    if (!engineReady || connectionBusy || testing || testingGroups.isNotEmpty || testingSingleConfigs.isNotEmpty || nodes.isEmpty) return;
    setState(() => testingGroups.add(title));
    var tested = 0;
    try {
      const batchSize = 8;
      for (var start = 0; start < nodes.length; start += batchSize) {
        final batch = nodes.skip(start).take(batchSize).toList();
        final results = await Future.wait(batch.map((link) async {
          try {
            final parser = V2ray.parseFromURL(link);
            final delay = await coreEngine.getServerDelay(
              config: parser.getFullConfiguration(),
            ).timeout(const Duration(seconds: 7));
            return MapEntry(link, delay > 0 ? delay : -1);
          } catch (_) {
            return MapEntry(link, -1);
          }
        }));
        if (!mounted) return;
        setState(() {
          for (final result in results) {
            delays[result.key] = result.value;
            _recordLatencySample(result.key, result.value);
            if (result.value > 0) {
              hiddenNodes.remove(result.key);
            } else {
              hiddenNodes.add(result.key);
            }
          }
          tested += batch.length;
          info = 'تست گروه $title · $tested از ${nodes.length}';
        });
      }
      await _saveLatencyHistory();
      if (mounted) {
        final healthy = nodes.where((link) => (delays[link] ?? -1) > 0).length;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('تست گروه $title تمام شد · $healthy سرور سالم از ${nodes.length} · مرتب‌سازی بر اساس امتیاز هوشمند کیفیت'),
          duration: const Duration(seconds: 2),
        ));
      }
    } finally {
      if (mounted) setState(() => testingGroups.remove(title));
    }
  }

  List<String> sortedVisible(List<String> list) {
    final q = searchQuery.trim().toLowerCase();
    final result = list.where((e) => !hiddenNodes.contains(e) &&
        (q.isEmpty || label(e, 0).toLowerCase().contains(q) ||
         e.toLowerCase().contains(q) || (_allowedCountry(e) ?? '').contains(q))).toList();
    result.sort((a, b) {
      final aHealthy = (delays[a] ?? -1) > 0;
      final bHealthy = (delays[b] ?? -1) > 0;
      if (aHealthy != bHealthy) return aHealthy ? -1 : 1;
      if (aHealthy && bHealthy) return _serverRankCost(a).compareTo(_serverRankCost(b));
      // Untested/failed entries remain visible, but are consistently placed last.
      return a.compareTo(b);
    });
    return result;
  }

  String label(String uri, int index) {
    final u = Uri.tryParse(uri);
    final protocol = uri.split('://').first.toUpperCase();
    final host = u?.host ?? 'Server';
    final tag = u?.fragment;
    final country = _allowedCountry(uri) ?? '';
    final name = tag != null && tag.isNotEmpty ? Uri.decodeComponent(tag) : '$protocol · $host · ${index + 1}';
    return country.isEmpty ? name : '$country · $name';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      toolbarHeight: 68,
      backgroundColor: const Color(0xEE07111D),
      title: Row(children: [
        const Click2RayBrandMark(size: 42, glow: true),
        const SizedBox(width: 12),
        const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Click2Ray', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, letterSpacing: .2)),
          SizedBox(height: 2),
          Text('SECURE CONNECTION', style: TextStyle(fontSize: 8, color: Color(0xFF75D9E8), letterSpacing: 1.4, fontWeight: FontWeight.w800)),
        ]),
      ]),
      actions: [
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 8),
          child: IconButton.filledTonal(
            tooltip: 'وارد کردن از حافظه کپی',
            style: IconButton.styleFrom(backgroundColor: const Color(0x2221B6D7), foregroundColor: Click2RayTheme.cyanBright),
            onPressed: importFromClipboard,
            icon: const Icon(Icons.content_paste_rounded),
          ),
        ),
      ],
    ),
    drawer: Drawer(
      width: 304,
      backgroundColor: const Color(0xFF091725),
      child: SafeArea(child: ListView(padding: EdgeInsets.zero, children: [
      Container(
        margin: const EdgeInsets.fromLTRB(12, 12, 12, 14),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF16445A), Color(0xFF0D2639), Color(0xFF0A1928)]),
          border: Border.all(color: const Color(0x5548D8F0)),
          boxShadow: const [BoxShadow(color: Color(0x2221B6D7), blurRadius: 18, offset: Offset(0, 7))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Click2RayBrandMark(size: 60),
          const SizedBox(height: 14),
          const Text('Click2Ray', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900, letterSpacing: .3)),
          const SizedBox(height: 3),
          const Text('SMART • PRIVATE • CONNECTED', style: TextStyle(color: Color(0xFF75D9E8), fontSize: 8, letterSpacing: 1.1, fontWeight: FontWeight.w800)),
          const SizedBox(height: 13),
          Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7), decoration: BoxDecoration(color: Colors.black.withOpacity(.16), borderRadius: BorderRadius.circular(12)), child: Row(children: [
            const Icon(Icons.memory_rounded, color: Click2RayTheme.cyanBright, size: 15),
            const SizedBox(width: 7),
            Text('موتور Xray $coreVersion', style: const TextStyle(color: Colors.white70, fontSize: 10)),
          ])),
        ]),
      ),
      const Divider(height: 1),
      ListTile(leading: const Icon(Icons.home_rounded), title: const Text('صفحه اصلی'), onTap: () {
        Navigator.pop(context);
        setState(() => selectedTab = 0);
      }),
      ListTile(leading: const Icon(Icons.radar_rounded), title: const Text('شکارچی هوشمند کانفیگ'), onTap: () {
        Navigator.pop(context);
        setState(() => selectedTab = 2);
      }),
      ListTile(leading: const Icon(Icons.auto_fix_high_rounded), title: const Text('سازنده هوشمند کانفیگ'), onTap: () {
        Navigator.pop(context);
        setState(() => selectedTab = 3);
      }),
      ListTile(leading: const Icon(Icons.tune_rounded), title: const Text('تنظیمات شبکه'), subtitle: Text('DNS: $activeDns · IPv6: ${ipv6Enabled ? 'روشن' : 'خاموش'}'), onTap: () { Navigator.pop(context); _showNetworkSettings(); }),
      ListTile(leading: const Icon(Icons.route_rounded), title: const Text('مسیریابی'), subtitle: const Text('DNS و عبور شبکه محلی'), onTap: () { Navigator.pop(context); _showNetworkSettings(); }),
      ListTile(leading: const Icon(Icons.account_tree_rounded), title: const Text('پروکسی زنجیره‌ای'), subtitle: Text(proxyChainConfigs.length > 1 ? proxyChainConfigs.length.toString() + ' مرحله فعال' : 'اتصال چندمرحله‌ای'), onTap: () { Navigator.pop(context); _showProxyChainSettings(); }),
      ListTile(leading: const Icon(Icons.apps_rounded), title: const Text('تونل برنامه‌ها'), subtitle: Text('${excludedApps.length} برنامه مستثنا از VPN'), onTap: () { Navigator.pop(context); _showAppExclusions(); }),
      ListTile(leading: const Icon(Icons.data_usage_rounded), title: const Text('گزارش مصرف و مدت اتصال'), subtitle: const Text('سابقه نشست‌ها و آمار تقریبی ترافیک برنامه'), onTap: () { Navigator.pop(context); _showUsageReport(); }),
      ListTile(leading: const Icon(Icons.monitor_heart_rounded), title: const Text('گزارش و اطلاعات موتور'), subtitle: Text('Xray $coreVersion'), onTap: () { Navigator.pop(context); _showEngineDiagnostics(); }),
      ListTile(leading: const Icon(Icons.backup_rounded), title: const Text('پشتیبان‌گیری و بازیابی'), onTap: () { Navigator.pop(context); _showBackupOptions(); }),
    ]))),
    body: SafeArea(child: Click2RayAmbientBackground(child: IndexedStack(index: selectedTab, children: [
      _buildDashboardPage(),
      _buildServersPage(),
      SmartToolPage(
        title: 'شکارچی هوشمند کانفیگ',
        subtitle: 'CONFIG HUNTER · INTERNET DISCOVERY',
        description: 'منابع عمومی اینترنت، فهرست‌های اشتراک و مخازن GitHub را به‌صورت دستی بررسی می‌کند؛ سپس کانفیگ‌های پیدا‌شده را از نظر ساختار و پاسخ‌گویی اولیه غربال می‌کند.',
        icon: Icons.radar_rounded,
        accent: const Color(0xFF62DDF0),
        busy: githubHunterBusy,
        status: githubHunterStatus,
        onStop: hunterStopAvailable ? stopGithubHunter : null,
        actionLabel: 'شروع شکار هوشمند',
        onRun: loading || testing || configForgeBusy || connectionBusy || _activeUsesAether || !engineReady ? null : runGithubHunter,
        capabilities: const [
          'جست‌وجو در چند منبع عمومی، نه فقط GitHub',
          'حذف موارد تکراری و ورودی‌های با ساختار نامعتبر',
          'آزمون تأخیر اولیه و مرتب‌سازی نتایج پاسخ‌گو',
          'انتخاب دستی و ذخیره در گروه کانفیگ‌های برتر اینترنت',
        ],
        notice: _activeUsesAether ? 'در حالت Aether، درخواست‌های شکارچی هنوز از پراکسی Aether عبور داده نمی‌شوند. برای جست‌وجو و آزمون قابل‌انتساب، موتور Xray را انتخاب کنید. پاسخ‌گویی اولیه نیز تضمین اتصال کامل تونل نیست.' : 'این ابزار فقط با فشردن دکمه اجرا می‌شود. پاسخ‌گویی در آزمون تأخیر، تضمین اتصال کامل تونل یا عبور ترافیک نیست.',
      ),
      SmartToolPage(
        title: 'سازنده هوشمند کانفیگ',
        subtitle: 'CONFIG FORGE · PROFILE GENERATION',
        description: 'از کانفیگ‌های VLESS دارای TLS یا Reality در اشتراک‌ها و گروه‌های شخصی، پروفایل‌های جایگزین TLS Fingerprint می‌سازد و پس از اعتبارسنجی، امکان انتخاب و ذخیره آن‌ها را می‌دهد.',
        icon: Icons.auto_fix_high_rounded,
        accent: const Color(0xFF54E0B0),
        busy: configForgeBusy,
        status: configForgeStatus,
        actionLabel: 'ساخت پروفایل‌های جایگزین',
        onRun: loading || testing || githubHunterBusy || !engineReady ? null : runConfigForge,
        capabilities: const [
          'استفاده از کانفیگ‌های واقعی ذخیره‌شده',
          'ساخت پروفایل‌های TLS با fingerprintهای Chrome، Firefox و Safari برای VLESS TLS/Reality',
          'حفظ آدرس سرور، پورت و اطلاعات احراز هویت',
          'اعتبارسنجی، انتخاب دستی و ذخیره در گروه مستقل',
        ],
        notice: 'در این نسخه فقط VLESS دارای TLS یا Reality پشتیبانی می‌شود. سازنده سرور، UUID، کلید Reality یا اطلاعات ورود جعلی تولید نمی‌کند؛ تغییر fingerprint نیز تضمین بهبود اتصال نیست.',
      ),
      _buildSettingsPage(),
    ]))),
    bottomNavigationBar: NavigationBar(
      backgroundColor: const Color(0xF2091725),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      selectedIndex: selectedTab,
      onDestinationSelected: (index) => setState(() => selectedTab = index),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'خانه'),
        NavigationDestination(icon: Icon(Icons.dns_outlined), selectedIcon: Icon(Icons.dns_rounded), label: 'سرورها'),
        NavigationDestination(icon: Icon(Icons.radar_outlined), selectedIcon: Icon(Icons.radar_rounded), label: 'شکارچی'),
        NavigationDestination(icon: Icon(Icons.auto_fix_high_outlined), selectedIcon: Icon(Icons.auto_fix_high_rounded), label: 'سازنده'),
        NavigationDestination(icon: Icon(Icons.tune_outlined), selectedIcon: Icon(Icons.tune_rounded), label: 'تنظیمات'),
      ],
    ),
  );


  Widget _buildDashboardPage() => ListView(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 22),
    children: [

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
            Container(width: 44, height: 44, alignment: Alignment.center, decoration: BoxDecoration(color: const Color(0xFF20B9D8).withOpacity(.10), borderRadius: BorderRadius.circular(15), border: Border.all(color: const Color(0xFF3ACBE8).withOpacity(.28))), child: Click2RayBrandMark(size: 32, glow: connected)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(connected ? 'اتصال برقرار است' : connectionBusy ? 'در حال اتصال…' : 'آماده اتصال', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: connected ? const Color(0xFF6CE3B5) : Colors.white)),
              const SizedBox(height: 3),
              Text(connectionInfo, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white60, fontSize: 11)),
              if (useAetherEngine && !connected && !connectionBusy &&
                  (connectionInfo.contains('خطا') || connectionInfo.contains('لغو شد') || connectionInfo.toLowerCase().contains('timeout')))
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _copyConnectionDiagnostics,
                    icon: const Icon(Icons.copy_rounded, size: 15),
                    label: const Text('کپی گزارش خطای Aether', style: TextStyle(fontSize: 11)),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFF70DDB8),
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    ),
                  ),
                ),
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
          const SizedBox(height: 4),
          Center(child: Column(children: [
            Container(
              width: 94,
              height: 94,
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: connected
                    ? [const Color(0xFF54E0B0), const Color(0xFF147B75)]
                    : [const Color(0xFF48D8F0), const Color(0xFF087FAE)],
                ),
                boxShadow: [
                  BoxShadow(
                    color: (connected ? const Color(0xFF54E0B0) : const Color(0xFF21B6D7)).withOpacity(.25),
                    blurRadius: 28,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: Container(
                decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF0A1B2A)),
                child: IconButton(
                  tooltip: connected ? 'قطع اتصال VPN' : 'اتصال به VPN',
                  onPressed: engineReady && !connectionBusy && !_quickConnectInProgress ? toggleConnection : null,
                  icon: connectionBusy || _quickConnectInProgress
                    ? const SizedBox(width: 29, height: 29, child: CircularProgressIndicator(strokeWidth: 2.5, color: Color(0xFF62DDF0)))
                    : Icon(connected ? Icons.power_settings_new_rounded : Icons.power_settings_new_rounded, size: 39,
                        color: connected ? const Color(0xFF54E0B0) : const Color(0xFF62DDF0)),
                  style: IconButton.styleFrom(
                    disabledForegroundColor: Colors.white24,
                    shape: const CircleBorder(),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 9),
            Text(
              connectionBusy ? 'در حال برقراری اتصال…' : connected ? 'برای قطع اتصال لمس کنید' : 'برای اتصال لمس کنید',
              style: const TextStyle(fontSize: 11, color: Colors.white60, fontWeight: FontWeight.w700),
            ),
          ])),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: OutlinedButton.icon(
              onPressed: !connected && !connectionBusy && !testing ? connectOneTap : null,
              icon: const Icon(Icons.auto_awesome_rounded, size: 17),
              label: const Text('اتصال یک‌ضرب'),
            )),
            if (previousConfig != null) ...[
              const SizedBox(width: 8),
              IconButton(tooltip: 'بازگشت به سرور قبلی', onPressed: !connected && !connectionBusy ? restorePreviousServer : null, icon: const Icon(Icons.history_rounded)),
            ],
          ]),
          const SizedBox(height: 9),
          const SizedBox(height: 8),
          SizedBox(width: double.infinity, child: OutlinedButton.icon(
            onPressed: githubHunterBusy || configForgeBusy || loading || testing || connectionBusy || _activeUsesAether || !engineReady ? null : runGithubHunter,
            icon: githubHunterBusy
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.radar_rounded, size: 18),
            label: Text(githubHunterBusy ? githubHunterStatus : 'شکارچی هوشمند کانفیگ',
              maxLines: 1, overflow: TextOverflow.ellipsis),
          )),
          const SizedBox(height: 8),
          SizedBox(width: double.infinity, child: OutlinedButton.icon(
            onPressed: configForgeBusy || githubHunterBusy || loading || testing || !engineReady ? null : runConfigForge,
            icon: configForgeBusy
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.auto_fix_high_rounded, size: 18),
            label: Text(configForgeBusy ? configForgeStatus : 'سازنده هوشمند کانفیگ',
              maxLines: 1, overflow: TextOverflow.ellipsis),
          )),
          OutlinedButton.icon(
            onPressed: loading ? null : _showEndpointDiagnostics,
            icon: const Icon(Icons.travel_explore_rounded, size: 17),
            label: const Text('آزمون دسترسی اینترنت و GitHub'),
          ),
          Row(children: [
            Expanded(child: OutlinedButton.icon(
              onPressed: loading || connectionBusy || _activeUsesAether ? null : refreshFeeds,
              icon: loading
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.system_update_alt_rounded, size: 17),
              label: const Text('آپدیت سرورها'),
            )),
            const SizedBox(width: 9),
            Expanded(child: FilledButton.icon(
              onPressed: !engineReady || connectionBusy || _activeUsesAether ? null : testing
                  ? () => setState(() => stopTestingRequested = true)
                  : testAllConfigs,
              icon: testing
                  ? const Icon(Icons.stop_circle_outlined, size: 18)
                  : const Icon(Icons.speed_rounded, size: 17),
              label: Text(testing ? 'توقف تست' : 'تست سرعت'),
            )),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            const Icon(Icons.memory_rounded, size: 14, color: Colors.white38),
            const SizedBox(width: 6),
            Text('موتور Xray · $coreVersion', style: const TextStyle(fontSize: 10, color: Colors.white54)),
            const Spacer(),
            if (!engineReady) const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.5)),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 7, runSpacing: 7, children: [
            _featurePill('IPv6 دوگانه', ipv6Enabled, Icons.public_rounded),
            _featurePill('Click AI', clickAiEnabled, Icons.psychology_rounded),
            _featurePill('مسیریابی هوشمند', smartRoutingEnabled, Icons.route_rounded),
            _featurePill('محافظت نشت IPv6', true, Icons.shield_rounded),
            _featurePill('زنجیره ' + proxyChainConfigs.length.toString() + ' مرحله‌ای', proxyChainConfigs.length > 1, Icons.account_tree_rounded),
          ]),
          if (testing) ...[
            const SizedBox(height: 12),
            ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: _uniqueNodeCount == 0 ? null : testedCount / _uniqueNodeCount, minHeight: 5)),
            const SizedBox(height: 5),
            Text('آزمایش $testedCount از $_uniqueNodeCount سرور', style: const TextStyle(fontSize: 10, color: Colors.white60)),
          ],
        ]),
      ),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(child: _summaryTile('همه سرورها', '$totalNodes', Icons.dns_rounded, onTap: () => _openServerSection('all'))),
        const SizedBox(width: 9),
        Expanded(child: _summaryTile('سرورهای سالم', '$healthyNodeCount', Icons.check_circle_outline_rounded, tint: const Color(0xFF48D597), onTap: () => _openServerSection('healthy'))),
        const SizedBox(width: 9),
        Expanded(child: _summaryTile('گروه‌ها', '${feeds.length + personalGroups.length}', Icons.folder_copy_outlined, tint: const Color(0xFFF0B967), onTap: () => _openServerSection('groups'))),
      ]),
    ],
  );

  Future<void> _loadVpnGateCatalog() async {
    if (_vpnGateLoading || connectionBusy) return;
    setState(() {
      _vpnGateLoading = true;
      _vpnGateStatus = 'در حال دریافت فهرست رسمی VPN Gate…';
    });
    final catalog = VpnGateCatalog();
    try {
      final report = await catalog.fetch();
      if (!mounted) return;
      setState(() {
        _vpnGateServers = report.servers;
        _vpnGateFetchedAt = report.fetchedAt;
        _vpnGateStatus = '${report.servers.length} سرور دریافت شد · مرتب‌شده بر اساس پینگ';
      });
      if (report.servers.isNotEmpty) _showVpnGateServers();
    } catch (error) {
      if (mounted) setState(() => _vpnGateStatus =
          'دریافت فهرست ناموفق بود: ${error.runtimeType}');
    } finally {
      catalog.close();
      if (mounted) setState(() => _vpnGateLoading = false);
    }
  }

  void _showVpnGateServers() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('سرورهای VPN Gate · OpenVPN'),
        content: SizedBox(
          width: 520,
          height: 480,
          child: _vpnGateServers.isEmpty
              ? const Center(child: Text('سروری دریافت نشده است'))
              : ListView.separated(
                  itemCount: math.min(_vpnGateServers.length, 60),
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final server = _vpnGateServers[index];
                    return ListTile(
                      dense: true,
                      leading: const Icon(Icons.public_rounded, color: Click2RayTheme.cyanBright),
                      title: Text(server.displayName,
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                      subtitle: Text(
                        '${server.ip} · پینگ ${server.pingMs > 0 ? '${server.pingMs} ms' : 'نامشخص'} · ${server.speedMbps.toStringAsFixed(1)} Mbps',
                        style: const TextStyle(fontSize: 10, color: Colors.white60)),
                      trailing: const Icon(Icons.chevron_left_rounded),
                      onTap: server.supportsOpenVpn ? () {
                        Navigator.pop(dialogContext);
                        unawaited(_connectVpnGateServer(server));
                      } : null,
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('بستن'),
          ),
        ],
      ),
    );
  }

  String _vpnGateOpenVpnConfig(VpnGateServer server) {
    return server.openVpnConfig.replaceAllMapped(
      RegExp(r'(?m)^remote\\s+\\S+(\\s+\\d+(?:\\s+.*)?)\\s*
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 22),
    children: [
      Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF12364B), Color(0xFF0C1D2B)]),
          border: Border.all(color: const Color(0x3348D8F0)),
        ),
        child: Row(children: [
          const Click2RayBrandMark(size: 42),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('مرکز مدیریت سرورها', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
            Text('$totalNodes سرور · $healthyNodeCount سرور سالم', style: const TextStyle(fontSize: 10, color: Colors.white60)),
          ])),
          const Icon(Icons.dns_rounded, color: Click2RayTheme.cyanBright, size: 22),
        ]),
      ),
      Row(children: [
        Expanded(child: Text(
          serverListMode == 'healthy' ? 'سرورهای سالم' : serverListMode == 'groups' ? 'گروه‌های سرور' : 'سرورها و اشتراک‌ها',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
        )),
        TextButton.icon(
          onPressed: !engineReady || connectionBusy || _activeUsesAether ? null : testing
              ? () => setState(() => stopTestingRequested = true)
              : testAllConfigs,
          icon: Icon(testing ? Icons.stop_circle_outlined : Icons.speed_rounded, size: 18),
          label: Text(testing ? 'توقف تست' : 'تست سریع همه'),
        ),
      ]),
      const SizedBox(height: 4),
      OutlinedButton.icon(
        onPressed: stabilityTestBusy || testing || connectionBusy || _activeUsesAether || !engineReady ? null : testStabilityAllConfigs,
        icon: stabilityTestBusy
            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.health_and_safety_rounded),
        label: Text(stabilityTestBusy ? 'در حال آزمون پایداری سه‌مرحله‌ای…' : 'آزمون پایداری دقیق (۳ دور)'),
      ),
      const SizedBox(height: 6),
      OutlinedButton.icon(
        onPressed: !connected || connectionBusy || speedTestBusy || testing || stabilityTestBusy || _activeUsesAether ? null : _runDownloadSpeedTest,
        icon: speedTestBusy
            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.network_check_rounded),
        label: Text(speedTestBusy ? 'در حال اندازه‌گیری دانلود و آپلود…' : 'تست دانلود و آپلود از مسیر تونل'),
      ),
      if (_activeUsesAether) const Padding(
        padding: EdgeInsets.only(top: 5),
        child: Text('در حالت Aether، آزمون سرعت داخل برنامه از مسیر تونل قابل انتساب نیست.',
          style: TextStyle(fontSize: 10, color: Colors.amberAccent)),
      ),
      if (lastDownloadMbps != null || lastUploadMbps != null) Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          'دانلود: ${lastDownloadMbps == null ? '—' : _formatMbps(lastDownloadMbps!)} Mbps · آپلود: ${lastUploadMbps == null ? '—' : _formatMbps(lastUploadMbps!)} Mbps · ${lastSpeedTestServer ?? ''}${lastSpeedTestAt == null ? '' : ' · ${lastSpeedTestAt!.toLocal().toString().substring(11, 16)}'}',
          style: const TextStyle(fontSize: 11, color: Color(0xFF70DDB8)),
          maxLines: 2, overflow: TextOverflow.ellipsis,
        ),
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: githubHunterBusy || configForgeBusy || loading || testing || connectionBusy || _activeUsesAether || !engineReady ? null : runGithubHunter,
        icon: githubHunterBusy
          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.radar_rounded),
        label: Text(githubHunterBusy ? githubHunterStatus : 'شکارچی هوشمند کانفیگ',
          maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      const SizedBox(height: 7),
      OutlinedButton.icon(
        onPressed: configForgeBusy || githubHunterBusy || loading || testing || !engineReady ? null : runConfigForge,
        icon: configForgeBusy
          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.auto_fix_high_rounded),
        label: Text(configForgeBusy ? configForgeStatus : 'سازنده هوشمند کانفیگ',
          maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      if (testing) ...[
        ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: _uniqueNodeCount == 0 ? null : testedCount / _uniqueNodeCount, minHeight: 5)),
        const SizedBox(height: 5),
        Text('در حال تست: $testedCount از $_uniqueNodeCount سرور', style: const TextStyle(fontSize: 11, color: Color(0xFF70DDB8))),
      ],
      Text(info, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: Colors.white54)),
      if (feedStatus.isNotEmpty) Card(
        margin: const EdgeInsets.only(top: 8, bottom: 8),
        color: const Color(0xFF102536),
        child: ExpansionTile(
          initiallyExpanded: loading || feedStatus.values.any((status) => status.contains('ناموفق')),
          leading: const Icon(Icons.cloud_sync_rounded, color: Click2RayTheme.cyanBright),
          title: const Text('وضعیت منابع اشتراک', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          subtitle: Text(
            loading ? 'در حال بررسی منابع…' : '${feedStatus.values.where((status) => status.startsWith('به‌روزرسانی موفق')).length} منبع موفق از ${feeds.length}',
            style: const TextStyle(fontSize: 11, color: Colors.white60),
          ),
          children: [
            for (final feed in feeds)
              ListTile(
                dense: true,
                leading: Icon(
                  (feedStatus[feed['name']!] ?? '').startsWith('به‌روزرسانی موفق')
                      ? Icons.check_circle_outline_rounded
                      : (feedStatus[feed['name']!] ?? '').contains('ناموفق')
                          ? Icons.warning_amber_rounded
                          : Icons.hourglass_empty_rounded,
                  color: (feedStatus[feed['name']!] ?? '').startsWith('به‌روزرسانی موفق')
                      ? const Color(0xFF70DDB8)
                      : (feedStatus[feed['name']!] ?? '').contains('ناموفق')
                          ? Colors.orangeAccent
                          : Colors.white54,
                ),
                title: Text(feed['name']!, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                subtitle: Text(
                  feedStatus[feed['name']!] ?? 'هنوز بررسی نشده',
                  style: const TextStyle(fontSize: 10, color: Colors.white60),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      TextField(onChanged: (value) => setState(() => searchQuery = value), decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'جست‌وجوی سرور، کشور یا پروتکل', contentPadding: EdgeInsets.symmetric(vertical: 12))),
      const SizedBox(height: 10),
      if (loading) const LinearProgressIndicator(minHeight: 2),
      if (serverListMode == 'groups') const Text('برای بررسی هر گروه، دکمه تست همان کارت را بزنید؛ پس از تست، سرورها بر اساس کمترین پینگ مرتب می‌شوند.', style: TextStyle(fontSize: 11, color: Colors.white54)),
      SizedBox(
        height: 430,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 6),
          children: [
            for (final feed in feeds)
              if (serverListMode != 'healthy' || (nodesByFeed[feed['name']!] ?? const <String>[]).any((node) => (delays[node] ?? -1) > 0))
                _sourceCard(
                  title: feed['name']!,
                  icon: Icons.cloud_download_rounded,
                  nodes: serverListMode == 'healthy'
                      ? (nodesByFeed[feed['name']!] ?? const <String>[]).where((node) => (delays[node] ?? -1) > 0).toList()
                      : nodesByFeed[feed['name']!] ?? const <String>[],
                  color: const Color(0xFF45BCEB),
                ),
            for (final entry in personalGroups.entries)
              if (serverListMode != 'healthy' || entry.value.any((node) => (delays[node] ?? -1) > 0))
                _sourceCard(
                  title: entry.key,
                  icon: Icons.folder_special_rounded,
                  nodes: serverListMode == 'healthy'
                      ? entry.value.where((node) => (delays[node] ?? -1) > 0).toList()
                      : entry.value,
                  color: const Color(0xFF48D597),
                  personal: true,
                ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(onPressed: addPersonalConfigs, icon: const Icon(Icons.add_rounded), label: const Text('افزودن سرور یا گروه شخصی'), style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)))),
      const SizedBox(height: 18),
      const Center(child: Text('Click2Ray · کافی‌نت کلیک', style: TextStyle(color: Colors.white38, fontSize: 10, fontWeight: FontWeight.w600))),
    ],
  );


  Future<void> _checkForUpdates() async {
    if (updateCheckBusy || connectionBusy) return;
    if (_activeUsesAether) {
      setState(() => updateStatus =
          'در حالت Aether، بررسی API از مسیر مستقیم برنامه انجام می‌شود؛ برای دریافت نسخه، صفحه انتشارها را در مرورگر باز کنید.');
      return;
    }
    setState(() {
      updateCheckBusy = true;
      latestRelease = null;
      installedVersion = 'نامشخص';
      updateStatus = 'در حال بررسی آخرین انتشار رسمی…';
    });
    try {
      final package = await PackageInfo.fromPlatform();
      if (mounted) setState(() => installedVersion = package.version);
      final release = await const Click2RayUpdateChecker().checkLatest();
      final comparison = Click2RayUpdateChecker.compareVersions(release.version, package.version);
      if (!mounted) return;
      setState(() {
        installedVersion = package.version;
        latestRelease = release;
        updateStatus = comparison > 0
            ? 'نسخه جدید ${release.version} آماده دریافت است.'
            : 'برنامه به‌روز است · نسخه نصب‌شده ${package.version}';
      });
    } catch (error) {
      if (mounted) setState(() => updateStatus = 'بررسی نسخه انجام نشد: ${error is StateError ? error.message : error}');
    } finally {
      if (mounted) setState(() => updateCheckBusy = false);
    }
  }

  Future<void> _openLatestReleasePage() async {
    final url = latestRelease?.releasePageUrl.isNotEmpty == true
        ? latestRelease!.releasePageUrl
        : 'https://github.com/sap2411370-prog/Click2Ray/releases/latest';
    try {
      final opened = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('بازکردن صفحه انتشارها ممکن نشد.')),
        );
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('بازکردن صفحه انتشارها ناموفق بود: ${error.runtimeType}')),
      );
    }
  }

  Future<void> _downloadAndInstallUpdate() async {
    final release = latestRelease;
    if (release == null ||
        Click2RayUpdateChecker.compareVersions(release.version, installedVersion) <= 0 ||
        updateDownloadBusy || _activeUsesAether) return;

    setState(() {
      updateDownloadBusy = true;
      updateDownloadProgress = 0;
      updateDownloadStatus = 'در حال دریافت فایل نصب نسخه ${release.version}…';
      downloadedApkPath = null;
    });
    try {
      final file = await Click2RayUpdateInstaller().downloadApk(
        release,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            updateDownloadProgress = total > 0
                ? (received / total).clamp(0.0, 1.0)
                : 0;
            final receivedMb = (received / (1024 * 1024)).toStringAsFixed(1);
            final totalMb = total > 0
                ? ' از ${(total / (1024 * 1024)).toStringAsFixed(1)} مگابایت'
                : ' مگابایت';
            updateDownloadStatus = 'دریافت فایل: $receivedMb$totalMb';
          });
        },
      );
      if (!mounted) return;
      setState(() {
        downloadedApkPath = file.path;
        updateDownloadStatus = 'دانلود و بررسی فایل کامل شد؛ در حال بازکردن نصب‌کننده اندروید…';
      });
      await _installDownloadedUpdate();
    } catch (error) {
      if (mounted) {
        setState(() => updateDownloadStatus =
            'به‌روزرسانی انجام نشد: ${error is StateError ? error.message : error}');
      }
    } finally {
      if (mounted) setState(() => updateDownloadBusy = false);
    }
  }

  Future<void> _installDownloadedUpdate() async {
    final path = downloadedApkPath;
    if (path == null) return;
    try {
      await Click2RayUpdateInstaller().installApk(path);
      if (mounted) {
        setState(() => updateDownloadStatus =
            'درخواست نصب به اندروید ارسال شد؛ مراحل نصب را در پنجره سیستم تأیید کنید.');
      }
    } catch (error) {
      if (mounted) {
        setState(() => updateDownloadStatus =
            'فایل دانلود شده است؛ برای نصب دوباره تلاش کنید. (${error.runtimeType})');
      }
    }
  }

  Widget _buildSettingsPage() => ListView(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 22),
    children: [
      Container(
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF143D52), Color(0xFF0B1D2C)]),
          border: Border.all(color: const Color(0x4448D8F0)),
        ),
        child: Row(children: [
          const Click2RayBrandMark(size: 46),
          const SizedBox(width: 12),
          const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('تنظیمات Click2Ray', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            SizedBox(height: 4),
            Text('مدیریت موتور، حریم خصوصی و رفتار شبکه', style: TextStyle(fontSize: 10, color: Colors.white60)),
          ])),
          const Icon(Icons.settings_suggest_rounded, color: Click2RayTheme.cyanBright, size: 25),
        ]),
      ),
      const SizedBox(height: 14),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.system_update_alt_rounded, color: Click2RayTheme.cyanBright, size: 22),
              const SizedBox(width: 9),
              const Expanded(child: Text('بررسی نسخه جدید', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900))),
              if (updateCheckBusy) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            ]),
            const SizedBox(height: 8),
            Text(updateStatus, style: const TextStyle(fontSize: 11, color: Colors.white70, height: 1.5)),
            if (updateDownloadBusy) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: updateDownloadProgress > 0 ? updateDownloadProgress : null,
                  minHeight: 6,
                ),
              ),
              const SizedBox(height: 5),
              Text(updateDownloadStatus,
                  style: const TextStyle(fontSize: 10, color: Click2RayTheme.cyanBright)),
            ] else if (updateDownloadStatus.isNotEmpty) ...[
              const SizedBox(height: 7),
              Text(updateDownloadStatus,
                  style: const TextStyle(fontSize: 10, color: Colors.white70, height: 1.45)),
            ],
            if (latestRelease != null) ...[
              const SizedBox(height: 5),
              Text('نسخه نصب‌شده: $installedVersion · آخرین نسخه: ${latestRelease!.version}',
                style: const TextStyle(fontSize: 10, color: Colors.white54)),
              if (latestRelease!.notes.isNotEmpty) ...[
                const SizedBox(height: 7),
                Text(latestRelease!.notes, maxLines: 5, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10, color: Colors.white60, height: 1.45)),
              ],
            ],
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: OutlinedButton.icon(
                onPressed: updateCheckBusy || updateDownloadBusy || connectionBusy || _activeUsesAether ? null : _checkForUpdates,
                icon: const Icon(Icons.refresh_rounded, size: 17),
                label: const Text('بررسی نسخه جدید'),
              )),
              if (latestRelease != null &&
                  Click2RayUpdateChecker.compareVersions(latestRelease!.version, installedVersion) > 0) ...[
                const SizedBox(width: 8),
                Expanded(child: FilledButton.icon(
                  onPressed: updateDownloadBusy || _activeUsesAether
                      ? null
                      : downloadedApkPath != null
                          ? _installDownloadedUpdate
                          : _downloadAndInstallUpdate,
                  icon: Icon(downloadedApkPath != null
                      ? Icons.install_mobile_rounded
                      : Icons.download_for_offline_rounded, size: 17),
                  label: Text(downloadedApkPath != null
                      ? 'نصب فایل دریافت‌شده'
                      : 'دانلود و نصب'),
                )),
              ],
            ]),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _openLatestReleasePage,
                icon: const Icon(Icons.open_in_new_rounded, size: 15),
                label: const Text('مشاهده صفحه انتشارها'),
              ),
            ),
            const SizedBox(height: 5),
            const Text('بررسی نسخه با درخواست شما انجام می‌شود؛ فایل APK داخل برنامه دریافت و اعتبارسنجی می‌شود. نصب نهایی با تأیید اندروید انجام خواهد شد.',
              style: TextStyle(fontSize: 9, color: Colors.white38)),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('پروفایل اپراتور برای رتبه‌بندی سرورها', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
          const SizedBox(height: 5),
          Text('شبکه فعلی: ${_networkTypeLabel()} · نتیجه‌ها جداگانه برای اپراتور و نوع اتصال نگهداری می‌شوند.', style: const TextStyle(fontSize: 10, color: Colors.white60)),
          const SizedBox(height: 8),
          DropdownButtonFormField<CarrierProfile>(
            value: selectedCarrier,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'اپراتور / نوع اینترنت', border: OutlineInputBorder()),
            items: CarrierProfile.values.map((item) => DropdownMenuItem(value: item, child: Text(item.label))).toList(),
            onChanged: (value) async {
              if (value == null) return;
              setState(() => selectedCarrier = value);
              await _saveNetworkSettings();
            },
          ),
          const SizedBox(height: 4),
          const Text('انتخاب دستی است؛ برنامه به شماره تلفن یا اطلاعات سیم‌کارت دسترسی نمی‌گیرد.', style: TextStyle(fontSize: 10, color: Colors.white54)),
        ],
      ))),
      _settingsAction(Icons.tune_rounded, 'تنظیمات پیشرفته شبکه', 'DNS، IPv6 و مسیریابی هوشمند', _showNetworkSettings),
      _settingsAction(Icons.shield_rounded, 'محافظت هنگام قطع VPN (Kill Switch)', 'راهنمای فعال‌سازی قفل سراسری اندروید', _showKillSwitchGuide),
      Card(child: SwitchListTile(
        value: clickAiEnabled,
        onChanged: (value) async {
          setState(() => clickAiEnabled = value);
          await _saveNetworkSettings();
        },
        secondary: const Icon(Icons.psychology_rounded, color: Click2RayTheme.cyanBright),
        title: const Text('مغز هوشمند Click AI', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
        subtitle: const Text('رتبه‌بندی محلی با پینگ، پایداری، جیتر، تازگی تست، سرعت و سازگاری تلگرام/اینستاگرام؛ بدون ارسال داده به سرور خارجی.', style: TextStyle(fontSize: 11, color: Colors.white60)),
      )),
      Card(child: SwitchListTile(
        value: autoSwitchEnabled,
        onChanged: (value) async {
          setState(() => autoSwitchEnabled = value);
          await _saveNetworkSettings();
        },
        secondary: const Icon(Icons.swap_horiz_rounded, color: Click2RayTheme.cyanBright),
        title: const Text('تعویض خودکار سرور', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
        subtitle: const Text('پس از قطع ناخواسته اتصال، حداکثر سه سرور جایگزین آزمایش‌شده را امتحان می‌کند؛ در اتصال زنجیره‌ای غیرفعال است.', style: TextStyle(fontSize: 11, color: Colors.white60)),
      )),
      Card(child: SwitchListTile(
        value: autoReconnectOnNetworkChange,
        onChanged: (value) async {
          setState(() => autoReconnectOnNetworkChange = value);
          await _saveNetworkSettings();
        },
        secondary: const Icon(Icons.wifi_find_rounded, color: Click2RayTheme.cyanBright),
        title: const Text('بازیابی اتصال هنگام تغییر شبکه', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
        subtitle: const Text('با جابه‌جایی Wi‑Fi و اینترنت همراه، همان سرور یا زنجیره انتخابی را دوباره راه‌اندازی می‌کند؛ مستقل از تعویض خودکار سرور.', style: TextStyle(fontSize: 11, color: Colors.white60)),
      )),
      Card(child: SwitchListTile(
        value: useAetherEngine,
        onChanged: connected || connectionBusy ? null : (value) async {
          setState(() => useAetherEngine = value);
          await _saveNetworkSettings();
        },
        secondary: const Icon(Icons.hub_rounded, color: Click2RayTheme.cyanBright),
        title: const Text('مسیر انتقال Aether (آزمایشی)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
        subtitle: const Text('Xray رابط VPN را نگه می‌دارد و اتصال شبکه‌ای سرورهای Xray را از SOCKS5 موتور Aether عبور می‌دهد. خروجی نهایی همچنان سرور انتخابی Xray است.', style: TextStyle(fontSize: 11, color: Colors.white60)),
      )),
      _settingsAction(Icons.account_tree_rounded, 'پروکسی زنجیره‌ای', proxyChainConfigs.length > 1 ? proxyChainConfigs.length.toString() + ' مرحله فعال' : 'ساخت اتصال چندمرحله‌ای', () async { await _showProxyChainSettings(); }),
      _settingsAction(Icons.apps_rounded, 'تونل برنامه‌ها', excludedApps.length.toString() + ' برنامه مستثنا از VPN', _showAppExclusions),
      _settingsAction(Icons.health_and_safety_rounded, 'مرکز سلامت و امنیت', 'وضعیت موتور، DNS، IPv6 و سرورها', _showHealthCenter),
      _settingsAction(Icons.monitor_heart_rounded, 'گزارش و اطلاعات موتور', 'Xray ' + coreVersion, _showEngineDiagnostics),
      _settingsAction(Icons.backup_rounded, 'پشتیبان‌گیری و بازیابی', 'ذخیره یا بازیابی سرورها و تنظیمات', _showBackupOptions),
      const SizedBox(height: 18),
      Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('موتور اتصال', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        const SizedBox(height: 8),
        Row(children: [
          const Icon(Icons.memory_rounded, color: Click2RayTheme.cyanBright),
          const SizedBox(width: 8),
          Expanded(child: Text(_aetherFallbackActive ? 'Xray جایگزین · ' + coreVersion : (useAetherEngine ? 'Xray + Aether · ' + coreVersion : 'Xray · ' + coreVersion))),
          Text(_aetherFallbackActive ? 'Xray جایگزین' : (useAetherEngine ? 'آزمایشی' : 'پایدار'), style: TextStyle(color: _aetherFallbackActive ? Click2RayTheme.mint : (useAetherEngine ? Colors.amber : Click2RayTheme.mint), fontSize: 11, fontWeight: FontWeight.w800)),
        ]),
        const SizedBox(height: 8),
        Text(_aetherFallbackActive
          ? 'Aether در راه‌اندازی یا اتصال موفق نبود؛ این نشست با موتور Xray ادامه پیدا کرده است. پس از بررسی گزارش می‌توانید دوباره Aether را امتحان کنید.'
          : (useAetherEngine
              ? 'Aether به‌صورت Native و از طریق SOCKS5 به‌عنوان مسیر انتقال اتصال سرور Xray اجرا می‌شود؛ خروجی نهایی همچنان سرور Xray است. برای جلوگیری از حلقه، ترافیک خود برنامه از TUN خارج می‌ماند و ابزارهای تشخیصی داخل برنامه در این حالت اجرا نمی‌شوند. این مسیر آزمایشی است.'
              : 'Xray موتور پایدار و پیش‌فرض Click2Ray است. Aether فقط با فعال‌کردن دستی گزینه آزمایشی اجرا می‌شود.'),
          style: const TextStyle(fontSize: 12, color: Colors.white60, height: 1.5)),
      ]))),
      const SizedBox(height: 18),
      const Center(child: Text('Click2Ray · هویت اختصاصی کلیک', style: TextStyle(color: Colors.white38, fontSize: 10, fontWeight: FontWeight.w600))),
    ],
  );

  Widget _settingsAction(IconData icon, String title, String subtitle, Future<void> Function() action) => Card(
    margin: const EdgeInsets.only(bottom: 9),
    child: ListTile(
      leading: Container(width: 42, height: 42, decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0x2221B6D7), Color(0x1054E0B0)]),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0x3348D8F0)),
        boxShadow: const [BoxShadow(color: Color(0x1421B6D7), blurRadius: 10)],
      ), child: Icon(icon, color: Click2RayTheme.cyanBright)),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 11, color: Colors.white60)),
      trailing: const Icon(Icons.chevron_left_rounded),
      onTap: action,
    ),
  );

  Widget _featurePill(String title, bool enabled, IconData icon) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: enabled ? const Color(0xFF123B3C) : Colors.white.withOpacity(.05),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: enabled ? const Color(0xFF287B70) : Colors.white12),
    ),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 13, color: enabled ? const Color(0xFF70DDB8) : Colors.white38),
      const SizedBox(width: 5),
      Text(title, style: TextStyle(fontSize: 10, color: enabled ? const Color(0xFFB8F2DD) : Colors.white54, fontWeight: FontWeight.w600)),
      const SizedBox(width: 5),
      Icon(enabled ? Icons.check_circle_rounded : Icons.remove_circle_outline, size: 11, color: enabled ? const Color(0xFF70DDB8) : Colors.white38),
    ]),
  );

  Widget _summaryTile(String title, String value, IconData icon, {Color tint = const Color(0xFF55C8F1), VoidCallback? onTap}) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(17),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
        decoration: BoxDecoration(
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF142E42), Color(0xFF0C1D2B)]),
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: const Color(0x3348D8F0)),
          boxShadow: const [BoxShadow(color: Color(0x1421B6D7), blurRadius: 12, offset: Offset(0, 4))],
        ),
        child: Column(children: [Icon(icon, color: tint, size: 19), const SizedBox(height: 7), Text(value, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)), const SizedBox(height: 2), Text(title, style: const TextStyle(fontSize: 10, color: Colors.white60))]),
      ),
    ),
  );

  Widget _sourceCard({required String title, required IconData icon, required List<String> nodes, required Color color, bool personal = false}) {
    final visible = sortedVisible(nodes);
    final failed = nodes.where((link) => hiddenNodes.contains(link)).toList();
    final groupBusy = testingGroups.contains(title);
    return SizedBox(
      width: 310,
      height: 420,
      child: Card(
        margin: const EdgeInsets.only(left: 5, right: 5, bottom: 8, top: 2),
        color: const Color(0xFF102536),
        shadowColor: color.withOpacity(.12),
        elevation: 1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: color.withOpacity(.24)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(color: color.withOpacity(.14), borderRadius: BorderRadius.circular(12)),
                  child: Icon(icon, color: color),
                ),
                const SizedBox(width: 9),
                Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                    Text('${visible.length} سرور قابل نمایش · ${failed.length} ناموفق', style: const TextStyle(fontSize: 10, color: Colors.white54)),
                  ],
                )),
              ]),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: !engineReady || connectionBusy || _activeUsesAether || testing || testingGroups.isNotEmpty || testingSingleConfigs.isNotEmpty || nodes.isEmpty
                    ? null
                    : () => testGroupConfigs(title, nodes),
                icon: groupBusy
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.speed_rounded, size: 16),
                label: Text(groupBusy ? 'در حال تست گروه…' : 'تست همین گروه'),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(vertical: 7),
                ),
              ),
              const Divider(height: 14, color: Colors.white12),
              Expanded(
                child: visible.isEmpty && failed.isEmpty
                    ? const Center(child: Text('در این گروه سروری وجود ندارد.', style: TextStyle(color: Colors.white54, fontSize: 11)))
                    : ListView(
                        padding: EdgeInsets.zero,
                        children: [
                          for (var i = 0; i < visible.length; i++)
                            Container(
                              margin: const EdgeInsets.only(bottom: 5),
                              decoration: BoxDecoration(
                                color: selectedConfig == visible[i] ? const Color(0xFF123C54) : const Color(0xFF0B1D2B),
                                borderRadius: BorderRadius.circular(11),
                                border: Border.all(color: selectedConfig == visible[i] ? color.withOpacity(.65) : Colors.white10),
                              ),
                              child: ListTile(
                                dense: true,
                                visualDensity: VisualDensity.compact,
                                onTap: _activeUsesAether || connectionBusy ? null : () => _selectAndTestConfig(visible[i]),
                                leading: testingSingleConfigs.contains(visible[i])
                                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                                    : Icon(
                                        selectedConfig == visible[i] ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                                        color: selectedConfig == visible[i] ? color : Colors.white38,
                                        size: 18,
                                      ),
                                title: Text(label(visible[i], i), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                subtitle: Text(
                                  '${delays[visible[i]] == null ? 'در انتظار تست' : delays[visible[i]]! > 0 ? '${delays[visible[i]]} ms' : 'بدون پاسخ'} · ${_stabilityLabel(visible[i])} · ${_serverHealthLabel(visible[i])} · ${_serviceCompatibilityLabel(visible[i])}',
                                  style: const TextStyle(fontSize: 9, color: Colors.white54),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: 'دلیل رتبه‌بندی این سرور',
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(Icons.insights_rounded, size: 17, color: Color(0xFF48D8F0)),
                                      onPressed: () => _showServerRankingDetails(visible[i]),
                                    ),
                                    IconButton(
                                      tooltip: 'کپی',
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(Icons.copy_rounded, size: 15, color: Colors.white54),
                                      onPressed: () {
                                        Clipboard.setData(ClipboardData(text: visible[i]));
                                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('کانفیگ کپی شد'), duration: Duration(seconds: 1)));
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          if (failed.isNotEmpty)
                            ExpansionTile(
                              tilePadding: EdgeInsets.zero,
                              title: Text('سرورهای ناموفق (${failed.length})', style: const TextStyle(fontSize: 11, color: Colors.orangeAccent)),
                              children: [
                                for (final link in failed)
                                  ListTile(
                                    dense: true,
                                    title: Text(label(link, 0), maxLines: 1, overflow: TextOverflow.ellipsis),
                                    trailing: TextButton(
                                      onPressed: testing || groupBusy || connectionBusy || _activeUsesAether ? null : () => _selectAndTestConfig(link),
                                      child: const Text('تست'),
                                    ),
                                  ),
                              ],
                            ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
),
      (match) => 'remote ${server.ip}${match.group(1)}',
    );
  }

  Future<void> _connectVpnGateServer(VpnGateServer server) async {
    if (connectionBusy || _vpnGateLoading || !server.supportsOpenVpn) return;
    setState(() {
      connectionBusy = true;
      connectionInfo = 'در حال آماده‌سازی موتور مستقل OpenVPN…';
    });
    manualDisconnectRequested = false;
    try {
      if (connected) {
        if (_activeVpnEngine == 'openvpn') {
          await _openVpn.disconnect().timeout(const Duration(seconds: 12));
        } else {
          await coreEngine.stop().timeout(const Duration(seconds: 12));
          if (_activeUsesAether) {
            await AetherBridge.stop().timeout(const Duration(seconds: 8));
          }
        }
        if (mounted) setState(() {
          connected = false;
          _tunnelTrafficVerified = false;
          _qualityMonitorTimer?.cancel();
          _connectionQualityMonitor.resetSession();
        });
      }
      await _requestNotificationPermissionIfNeeded();
      _activeVpnEngine = 'openvpn';
      if (mounted) setState(() => connectionInfo =
          'در حال اتصال به ${server.country} · ${server.ip} با OpenVPN…');
      final started = await _openVpn.connect(
        _vpnGateOpenVpnConfig(server),
        'Click2Ray · ${server.country} · VPN Gate',
        username: 'vpn',
        password: 'vpn',
      ).timeout(const Duration(seconds: 25));
      if (!started) throw StateError('مجوز VPN یا شروع موتور OpenVPN تأیید نشد');
      var stage = _openVpn.currentStage;
      if (!stage.isConnected && !stage.isDisconnected) {
        stage = await _openVpn.stageStream.firstWhere(
          (value) => value.isConnected || value.isDisconnected,
        ).timeout(const Duration(seconds: 45));
      }
      if (!stage.isConnected) {
        final reason = await _openVpn.lastError();
        throw StateError(reason?.toString().isNotEmpty == true
            ? reason.toString() : 'سرور اتصال را کامل نکرد');
      }
      if (mounted) setState(() {
        connected = true;
        connectionBusy = false;
        connectionInfo = 'OpenVPN متصل شد؛ در حال بررسی عبور واقعی ترافیک…';
      });
      await _verifyOpenVpnTraffic();
    } catch (error) {
      try { await _openVpn.disconnect().timeout(const Duration(seconds: 6)); } catch (_) {}
      if (mounted) setState(() {
        connected = false;
        _tunnelTrafficVerified = false;
        connectionInfo = 'اتصال OpenVPN ناموفق بود: ${error.runtimeType}';
      });
      _activeVpnEngine = 'xray';
    } finally {
      if (mounted) setState(() => connectionBusy = false);
    }
  }

  Future<void> _verifyOpenVpnTraffic() async {
    try {
      final response = await http.get(
        Uri.parse('https://api.ipify.org?format=json'),
        headers: const {'Cache-Control': 'no-cache'},
      ).timeout(const Duration(seconds: 7));
      if (response.statusCode != 200) throw HttpException('HTTP ${response.statusCode}');
      final decoded = jsonDecode(response.body);
      final ip = decoded is Map ? decoded['ip'] : null;
      if (ip is! String || InternetAddress.tryParse(ip) == null) {
        throw const FormatException('پاسخ IP معتبر نیست');
      }
      if (!mounted || !connected || _activeVpnEngine != 'openvpn') return;
      setState(() {
        _tunnelTrafficVerified = true;
        connectionInfo = 'OpenVPN فعال است · درخواست HTTPS موفق · IP خروجی دریافت شد';
      });
    } catch (error) {
      if (!mounted || !connected || _activeVpnEngine != 'openvpn') return;
      setState(() {
        _tunnelTrafficVerified = false;
        connectionInfo = 'OpenVPN متصل گزارش شده؛ عبور واقعی ترافیک هنوز تأیید نشده است: ${error.runtimeType}';
      });
    }
  }

  Widget _buildServersPage() => ListView(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 22),
    children: [
      Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF12364B), Color(0xFF0C1D2B)]),
          border: Border.all(color: const Color(0x3348D8F0)),
        ),
        child: Row(children: [
          const Click2RayBrandMark(size: 42),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('مرکز مدیریت سرورها', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
            Text('$totalNodes سرور · $healthyNodeCount سرور سالم', style: const TextStyle(fontSize: 10, color: Colors.white60)),
          ])),
          const Icon(Icons.dns_rounded, color: Click2RayTheme.cyanBright, size: 22),
        ]),
      ),
      Card(
        color: const Color(0xFF102536),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const Icon(Icons.public_rounded, color: Click2RayTheme.cyanBright),
              const SizedBox(width: 8),
              const Expanded(child: Text('سرورهای عمومی VPN Gate', style: TextStyle(fontWeight: FontWeight.w900))),
              TextButton.icon(
                onPressed: _vpnGateLoading || connectionBusy ? null : _loadVpnGateCatalog,
                icon: _vpnGateLoading ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.download_rounded, size: 17),
                label: Text(_vpnGateLoading ? 'دریافت…' : 'دریافت سرورها'),
              ),
            ]),
            Text(_vpnGateStatus, style: const TextStyle(fontSize: 10, color: Colors.white60)),
            const SizedBox(height: 4),
            const Text('اتصال VPN Gate در این مرحله از طریق OpenVPN فعال است. موتورهای SoftEther، SSTP و L2TP/IPsec جداگانه اضافه می‌شوند.',
              style: TextStyle(fontSize: 10, color: Colors.amberAccent)),
            if (_vpnGateServers.isNotEmpty)
              Align(alignment: Alignment.centerLeft, child: TextButton(
                onPressed: _showVpnGateServers,
                child: Text('نمایش ${_vpnGateServers.length} سرور دریافت‌شده'),
              )),
          ]),
        ),
      ),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: Text(
          serverListMode == 'healthy' ? 'سرورهای سالم' : serverListMode == 'groups' ? 'گروه‌های سرور' : 'سرورها و اشتراک‌ها',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
        )),
        TextButton.icon(
          onPressed: !engineReady || connectionBusy || _activeUsesAether ? null : testing
              ? () => setState(() => stopTestingRequested = true)
              : testAllConfigs,
          icon: Icon(testing ? Icons.stop_circle_outlined : Icons.speed_rounded, size: 18),
          label: Text(testing ? 'توقف تست' : 'تست سریع همه'),
        ),
      ]),
      const SizedBox(height: 4),
      OutlinedButton.icon(
        onPressed: stabilityTestBusy || testing || connectionBusy || _activeUsesAether || !engineReady ? null : testStabilityAllConfigs,
        icon: stabilityTestBusy
            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.health_and_safety_rounded),
        label: Text(stabilityTestBusy ? 'در حال آزمون پایداری سه‌مرحله‌ای…' : 'آزمون پایداری دقیق (۳ دور)'),
      ),
      const SizedBox(height: 6),
      OutlinedButton.icon(
        onPressed: !connected || connectionBusy || speedTestBusy || testing || stabilityTestBusy || _activeUsesAether ? null : _runDownloadSpeedTest,
        icon: speedTestBusy
            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.network_check_rounded),
        label: Text(speedTestBusy ? 'در حال اندازه‌گیری دانلود و آپلود…' : 'تست دانلود و آپلود از مسیر تونل'),
      ),
      if (_activeUsesAether) const Padding(
        padding: EdgeInsets.only(top: 5),
        child: Text('در حالت Aether، آزمون سرعت داخل برنامه از مسیر تونل قابل انتساب نیست.',
          style: TextStyle(fontSize: 10, color: Colors.amberAccent)),
      ),
      if (lastDownloadMbps != null || lastUploadMbps != null) Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          'دانلود: ${lastDownloadMbps == null ? '—' : _formatMbps(lastDownloadMbps!)} Mbps · آپلود: ${lastUploadMbps == null ? '—' : _formatMbps(lastUploadMbps!)} Mbps · ${lastSpeedTestServer ?? ''}${lastSpeedTestAt == null ? '' : ' · ${lastSpeedTestAt!.toLocal().toString().substring(11, 16)}'}',
          style: const TextStyle(fontSize: 11, color: Color(0xFF70DDB8)),
          maxLines: 2, overflow: TextOverflow.ellipsis,
        ),
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: githubHunterBusy || configForgeBusy || loading || testing || connectionBusy || _activeUsesAether || !engineReady ? null : runGithubHunter,
        icon: githubHunterBusy
          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.radar_rounded),
        label: Text(githubHunterBusy ? githubHunterStatus : 'شکارچی هوشمند کانفیگ',
          maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      const SizedBox(height: 7),
      OutlinedButton.icon(
        onPressed: configForgeBusy || githubHunterBusy || loading || testing || !engineReady ? null : runConfigForge,
        icon: configForgeBusy
          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.auto_fix_high_rounded),
        label: Text(configForgeBusy ? configForgeStatus : 'سازنده هوشمند کانفیگ',
          maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      if (testing) ...[
        ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: _uniqueNodeCount == 0 ? null : testedCount / _uniqueNodeCount, minHeight: 5)),
        const SizedBox(height: 5),
        Text('در حال تست: $testedCount از $_uniqueNodeCount سرور', style: const TextStyle(fontSize: 11, color: Color(0xFF70DDB8))),
      ],
      Text(info, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: Colors.white54)),
      if (feedStatus.isNotEmpty) Card(
        margin: const EdgeInsets.only(top: 8, bottom: 8),
        color: const Color(0xFF102536),
        child: ExpansionTile(
          initiallyExpanded: loading || feedStatus.values.any((status) => status.contains('ناموفق')),
          leading: const Icon(Icons.cloud_sync_rounded, color: Click2RayTheme.cyanBright),
          title: const Text('وضعیت منابع اشتراک', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          subtitle: Text(
            loading ? 'در حال بررسی منابع…' : '${feedStatus.values.where((status) => status.startsWith('به‌روزرسانی موفق')).length} منبع موفق از ${feeds.length}',
            style: const TextStyle(fontSize: 11, color: Colors.white60),
          ),
          children: [
            for (final feed in feeds)
              ListTile(
                dense: true,
                leading: Icon(
                  (feedStatus[feed['name']!] ?? '').startsWith('به‌روزرسانی موفق')
                      ? Icons.check_circle_outline_rounded
                      : (feedStatus[feed['name']!] ?? '').contains('ناموفق')
                          ? Icons.warning_amber_rounded
                          : Icons.hourglass_empty_rounded,
                  color: (feedStatus[feed['name']!] ?? '').startsWith('به‌روزرسانی موفق')
                      ? const Color(0xFF70DDB8)
                      : (feedStatus[feed['name']!] ?? '').contains('ناموفق')
                          ? Colors.orangeAccent
                          : Colors.white54,
                ),
                title: Text(feed['name']!, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                subtitle: Text(
                  feedStatus[feed['name']!] ?? 'هنوز بررسی نشده',
                  style: const TextStyle(fontSize: 10, color: Colors.white60),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      TextField(onChanged: (value) => setState(() => searchQuery = value), decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'جست‌وجوی سرور، کشور یا پروتکل', contentPadding: EdgeInsets.symmetric(vertical: 12))),
      const SizedBox(height: 10),
      if (loading) const LinearProgressIndicator(minHeight: 2),
      if (serverListMode == 'groups') const Text('برای بررسی هر گروه، دکمه تست همان کارت را بزنید؛ پس از تست، سرورها بر اساس کمترین پینگ مرتب می‌شوند.', style: TextStyle(fontSize: 11, color: Colors.white54)),
      SizedBox(
        height: 430,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 6),
          children: [
            for (final feed in feeds)
              if (serverListMode != 'healthy' || (nodesByFeed[feed['name']!] ?? const <String>[]).any((node) => (delays[node] ?? -1) > 0))
                _sourceCard(
                  title: feed['name']!,
                  icon: Icons.cloud_download_rounded,
                  nodes: serverListMode == 'healthy'
                      ? (nodesByFeed[feed['name']!] ?? const <String>[]).where((node) => (delays[node] ?? -1) > 0).toList()
                      : nodesByFeed[feed['name']!] ?? const <String>[],
                  color: const Color(0xFF45BCEB),
                ),
            for (final entry in personalGroups.entries)
              if (serverListMode != 'healthy' || entry.value.any((node) => (delays[node] ?? -1) > 0))
                _sourceCard(
                  title: entry.key,
                  icon: Icons.folder_special_rounded,
                  nodes: serverListMode == 'healthy'
                      ? entry.value.where((node) => (delays[node] ?? -1) > 0).toList()
                      : entry.value,
                  color: const Color(0xFF48D597),
                  personal: true,
                ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(onPressed: addPersonalConfigs, icon: const Icon(Icons.add_rounded), label: const Text('افزودن سرور یا گروه شخصی'), style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)))),
      const SizedBox(height: 18),
      const Center(child: Text('Click2Ray · کافی‌نت کلیک', style: TextStyle(color: Colors.white38, fontSize: 10, fontWeight: FontWeight.w600))),
    ],
  );


  Future<void> _checkForUpdates() async {
    if (updateCheckBusy || connectionBusy) return;
    if (_activeUsesAether) {
      setState(() => updateStatus =
          'در حالت Aether، بررسی API از مسیر مستقیم برنامه انجام می‌شود؛ برای دریافت نسخه، صفحه انتشارها را در مرورگر باز کنید.');
      return;
    }
    setState(() {
      updateCheckBusy = true;
      latestRelease = null;
      installedVersion = 'نامشخص';
      updateStatus = 'در حال بررسی آخرین انتشار رسمی…';
    });
    try {
      final package = await PackageInfo.fromPlatform();
      if (mounted) setState(() => installedVersion = package.version);
      final release = await const Click2RayUpdateChecker().checkLatest();
      final comparison = Click2RayUpdateChecker.compareVersions(release.version, package.version);
      if (!mounted) return;
      setState(() {
        installedVersion = package.version;
        latestRelease = release;
        updateStatus = comparison > 0
            ? 'نسخه جدید ${release.version} آماده دریافت است.'
            : 'برنامه به‌روز است · نسخه نصب‌شده ${package.version}';
      });
    } catch (error) {
      if (mounted) setState(() => updateStatus = 'بررسی نسخه انجام نشد: ${error is StateError ? error.message : error}');
    } finally {
      if (mounted) setState(() => updateCheckBusy = false);
    }
  }

  Future<void> _openLatestReleasePage() async {
    final url = latestRelease?.releasePageUrl.isNotEmpty == true
        ? latestRelease!.releasePageUrl
        : 'https://github.com/sap2411370-prog/Click2Ray/releases/latest';
    try {
      final opened = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('بازکردن صفحه انتشارها ممکن نشد.')),
        );
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('بازکردن صفحه انتشارها ناموفق بود: ${error.runtimeType}')),
      );
    }
  }

  Future<void> _downloadAndInstallUpdate() async {
    final release = latestRelease;
    if (release == null ||
        Click2RayUpdateChecker.compareVersions(release.version, installedVersion) <= 0 ||
        updateDownloadBusy || _activeUsesAether) return;

    setState(() {
      updateDownloadBusy = true;
      updateDownloadProgress = 0;
      updateDownloadStatus = 'در حال دریافت فایل نصب نسخه ${release.version}…';
      downloadedApkPath = null;
    });
    try {
      final file = await Click2RayUpdateInstaller().downloadApk(
        release,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            updateDownloadProgress = total > 0
                ? (received / total).clamp(0.0, 1.0)
                : 0;
            final receivedMb = (received / (1024 * 1024)).toStringAsFixed(1);
            final totalMb = total > 0
                ? ' از ${(total / (1024 * 1024)).toStringAsFixed(1)} مگابایت'
                : ' مگابایت';
            updateDownloadStatus = 'دریافت فایل: $receivedMb$totalMb';
          });
        },
      );
      if (!mounted) return;
      setState(() {
        downloadedApkPath = file.path;
        updateDownloadStatus = 'دانلود و بررسی فایل کامل شد؛ در حال بازکردن نصب‌کننده اندروید…';
      });
      await _installDownloadedUpdate();
    } catch (error) {
      if (mounted) {
        setState(() => updateDownloadStatus =
            'به‌روزرسانی انجام نشد: ${error is StateError ? error.message : error}');
      }
    } finally {
      if (mounted) setState(() => updateDownloadBusy = false);
    }
  }

  Future<void> _installDownloadedUpdate() async {
    final path = downloadedApkPath;
    if (path == null) return;
    try {
      await Click2RayUpdateInstaller().installApk(path);
      if (mounted) {
        setState(() => updateDownloadStatus =
            'درخواست نصب به اندروید ارسال شد؛ مراحل نصب را در پنجره سیستم تأیید کنید.');
      }
    } catch (error) {
      if (mounted) {
        setState(() => updateDownloadStatus =
            'فایل دانلود شده است؛ برای نصب دوباره تلاش کنید. (${error.runtimeType})');
      }
    }
  }

  Widget _buildSettingsPage() => ListView(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 22),
    children: [
      Container(
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF143D52), Color(0xFF0B1D2C)]),
          border: Border.all(color: const Color(0x4448D8F0)),
        ),
        child: Row(children: [
          const Click2RayBrandMark(size: 46),
          const SizedBox(width: 12),
          const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('تنظیمات Click2Ray', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            SizedBox(height: 4),
            Text('مدیریت موتور، حریم خصوصی و رفتار شبکه', style: TextStyle(fontSize: 10, color: Colors.white60)),
          ])),
          const Icon(Icons.settings_suggest_rounded, color: Click2RayTheme.cyanBright, size: 25),
        ]),
      ),
      const SizedBox(height: 14),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.system_update_alt_rounded, color: Click2RayTheme.cyanBright, size: 22),
              const SizedBox(width: 9),
              const Expanded(child: Text('بررسی نسخه جدید', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900))),
              if (updateCheckBusy) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            ]),
            const SizedBox(height: 8),
            Text(updateStatus, style: const TextStyle(fontSize: 11, color: Colors.white70, height: 1.5)),
            if (updateDownloadBusy) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: updateDownloadProgress > 0 ? updateDownloadProgress : null,
                  minHeight: 6,
                ),
              ),
              const SizedBox(height: 5),
              Text(updateDownloadStatus,
                  style: const TextStyle(fontSize: 10, color: Click2RayTheme.cyanBright)),
            ] else if (updateDownloadStatus.isNotEmpty) ...[
              const SizedBox(height: 7),
              Text(updateDownloadStatus,
                  style: const TextStyle(fontSize: 10, color: Colors.white70, height: 1.45)),
            ],
            if (latestRelease != null) ...[
              const SizedBox(height: 5),
              Text('نسخه نصب‌شده: $installedVersion · آخرین نسخه: ${latestRelease!.version}',
                style: const TextStyle(fontSize: 10, color: Colors.white54)),
              if (latestRelease!.notes.isNotEmpty) ...[
                const SizedBox(height: 7),
                Text(latestRelease!.notes, maxLines: 5, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10, color: Colors.white60, height: 1.45)),
              ],
            ],
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: OutlinedButton.icon(
                onPressed: updateCheckBusy || updateDownloadBusy || connectionBusy || _activeUsesAether ? null : _checkForUpdates,
                icon: const Icon(Icons.refresh_rounded, size: 17),
                label: const Text('بررسی نسخه جدید'),
              )),
              if (latestRelease != null &&
                  Click2RayUpdateChecker.compareVersions(latestRelease!.version, installedVersion) > 0) ...[
                const SizedBox(width: 8),
                Expanded(child: FilledButton.icon(
                  onPressed: updateDownloadBusy || _activeUsesAether
                      ? null
                      : downloadedApkPath != null
                          ? _installDownloadedUpdate
                          : _downloadAndInstallUpdate,
                  icon: Icon(downloadedApkPath != null
                      ? Icons.install_mobile_rounded
                      : Icons.download_for_offline_rounded, size: 17),
                  label: Text(downloadedApkPath != null
                      ? 'نصب فایل دریافت‌شده'
                      : 'دانلود و نصب'),
                )),
              ],
            ]),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _openLatestReleasePage,
                icon: const Icon(Icons.open_in_new_rounded, size: 15),
                label: const Text('مشاهده صفحه انتشارها'),
              ),
            ),
            const SizedBox(height: 5),
            const Text('بررسی نسخه با درخواست شما انجام می‌شود؛ فایل APK داخل برنامه دریافت و اعتبارسنجی می‌شود. نصب نهایی با تأیید اندروید انجام خواهد شد.',
              style: TextStyle(fontSize: 9, color: Colors.white38)),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('پروفایل اپراتور برای رتبه‌بندی سرورها', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
          const SizedBox(height: 5),
          Text('شبکه فعلی: ${_networkTypeLabel()} · نتیجه‌ها جداگانه برای اپراتور و نوع اتصال نگهداری می‌شوند.', style: const TextStyle(fontSize: 10, color: Colors.white60)),
          const SizedBox(height: 8),
          DropdownButtonFormField<CarrierProfile>(
            value: selectedCarrier,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'اپراتور / نوع اینترنت', border: OutlineInputBorder()),
            items: CarrierProfile.values.map((item) => DropdownMenuItem(value: item, child: Text(item.label))).toList(),
            onChanged: (value) async {
              if (value == null) return;
              setState(() => selectedCarrier = value);
              await _saveNetworkSettings();
            },
          ),
          const SizedBox(height: 4),
          const Text('انتخاب دستی است؛ برنامه به شماره تلفن یا اطلاعات سیم‌کارت دسترسی نمی‌گیرد.', style: TextStyle(fontSize: 10, color: Colors.white54)),
        ],
      ))),
      _settingsAction(Icons.tune_rounded, 'تنظیمات پیشرفته شبکه', 'DNS، IPv6 و مسیریابی هوشمند', _showNetworkSettings),
      _settingsAction(Icons.shield_rounded, 'محافظت هنگام قطع VPN (Kill Switch)', 'راهنمای فعال‌سازی قفل سراسری اندروید', _showKillSwitchGuide),
      Card(child: SwitchListTile(
        value: clickAiEnabled,
        onChanged: (value) async {
          setState(() => clickAiEnabled = value);
          await _saveNetworkSettings();
        },
        secondary: const Icon(Icons.psychology_rounded, color: Click2RayTheme.cyanBright),
        title: const Text('مغز هوشمند Click AI', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
        subtitle: const Text('رتبه‌بندی محلی با پینگ، پایداری، جیتر، تازگی تست، سرعت و سازگاری تلگرام/اینستاگرام؛ بدون ارسال داده به سرور خارجی.', style: TextStyle(fontSize: 11, color: Colors.white60)),
      )),
      Card(child: SwitchListTile(
        value: autoSwitchEnabled,
        onChanged: (value) async {
          setState(() => autoSwitchEnabled = value);
          await _saveNetworkSettings();
        },
        secondary: const Icon(Icons.swap_horiz_rounded, color: Click2RayTheme.cyanBright),
        title: const Text('تعویض خودکار سرور', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
        subtitle: const Text('پس از قطع ناخواسته اتصال، حداکثر سه سرور جایگزین آزمایش‌شده را امتحان می‌کند؛ در اتصال زنجیره‌ای غیرفعال است.', style: TextStyle(fontSize: 11, color: Colors.white60)),
      )),
      Card(child: SwitchListTile(
        value: autoReconnectOnNetworkChange,
        onChanged: (value) async {
          setState(() => autoReconnectOnNetworkChange = value);
          await _saveNetworkSettings();
        },
        secondary: const Icon(Icons.wifi_find_rounded, color: Click2RayTheme.cyanBright),
        title: const Text('بازیابی اتصال هنگام تغییر شبکه', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
        subtitle: const Text('با جابه‌جایی Wi‑Fi و اینترنت همراه، همان سرور یا زنجیره انتخابی را دوباره راه‌اندازی می‌کند؛ مستقل از تعویض خودکار سرور.', style: TextStyle(fontSize: 11, color: Colors.white60)),
      )),
      Card(child: SwitchListTile(
        value: useAetherEngine,
        onChanged: connected || connectionBusy ? null : (value) async {
          setState(() => useAetherEngine = value);
          await _saveNetworkSettings();
        },
        secondary: const Icon(Icons.hub_rounded, color: Click2RayTheme.cyanBright),
        title: const Text('مسیر انتقال Aether (آزمایشی)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
        subtitle: const Text('Xray رابط VPN را نگه می‌دارد و اتصال شبکه‌ای سرورهای Xray را از SOCKS5 موتور Aether عبور می‌دهد. خروجی نهایی همچنان سرور انتخابی Xray است.', style: TextStyle(fontSize: 11, color: Colors.white60)),
      )),
      _settingsAction(Icons.account_tree_rounded, 'پروکسی زنجیره‌ای', proxyChainConfigs.length > 1 ? proxyChainConfigs.length.toString() + ' مرحله فعال' : 'ساخت اتصال چندمرحله‌ای', () async { await _showProxyChainSettings(); }),
      _settingsAction(Icons.apps_rounded, 'تونل برنامه‌ها', excludedApps.length.toString() + ' برنامه مستثنا از VPN', _showAppExclusions),
      _settingsAction(Icons.health_and_safety_rounded, 'مرکز سلامت و امنیت', 'وضعیت موتور، DNS، IPv6 و سرورها', _showHealthCenter),
      _settingsAction(Icons.monitor_heart_rounded, 'گزارش و اطلاعات موتور', 'Xray ' + coreVersion, _showEngineDiagnostics),
      _settingsAction(Icons.backup_rounded, 'پشتیبان‌گیری و بازیابی', 'ذخیره یا بازیابی سرورها و تنظیمات', _showBackupOptions),
      const SizedBox(height: 18),
      Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('موتور اتصال', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        const SizedBox(height: 8),
        Row(children: [
          const Icon(Icons.memory_rounded, color: Click2RayTheme.cyanBright),
          const SizedBox(width: 8),
          Expanded(child: Text(_aetherFallbackActive ? 'Xray جایگزین · ' + coreVersion : (useAetherEngine ? 'Xray + Aether · ' + coreVersion : 'Xray · ' + coreVersion))),
          Text(_aetherFallbackActive ? 'Xray جایگزین' : (useAetherEngine ? 'آزمایشی' : 'پایدار'), style: TextStyle(color: _aetherFallbackActive ? Click2RayTheme.mint : (useAetherEngine ? Colors.amber : Click2RayTheme.mint), fontSize: 11, fontWeight: FontWeight.w800)),
        ]),
        const SizedBox(height: 8),
        Text(_aetherFallbackActive
          ? 'Aether در راه‌اندازی یا اتصال موفق نبود؛ این نشست با موتور Xray ادامه پیدا کرده است. پس از بررسی گزارش می‌توانید دوباره Aether را امتحان کنید.'
          : (useAetherEngine
              ? 'Aether به‌صورت Native و از طریق SOCKS5 به‌عنوان مسیر انتقال اتصال سرور Xray اجرا می‌شود؛ خروجی نهایی همچنان سرور Xray است. برای جلوگیری از حلقه، ترافیک خود برنامه از TUN خارج می‌ماند و ابزارهای تشخیصی داخل برنامه در این حالت اجرا نمی‌شوند. این مسیر آزمایشی است.'
              : 'Xray موتور پایدار و پیش‌فرض Click2Ray است. Aether فقط با فعال‌کردن دستی گزینه آزمایشی اجرا می‌شود.'),
          style: const TextStyle(fontSize: 12, color: Colors.white60, height: 1.5)),
      ]))),
      const SizedBox(height: 18),
      const Center(child: Text('Click2Ray · هویت اختصاصی کلیک', style: TextStyle(color: Colors.white38, fontSize: 10, fontWeight: FontWeight.w600))),
    ],
  );

  Widget _settingsAction(IconData icon, String title, String subtitle, Future<void> Function() action) => Card(
    margin: const EdgeInsets.only(bottom: 9),
    child: ListTile(
      leading: Container(width: 42, height: 42, decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0x2221B6D7), Color(0x1054E0B0)]),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0x3348D8F0)),
        boxShadow: const [BoxShadow(color: Color(0x1421B6D7), blurRadius: 10)],
      ), child: Icon(icon, color: Click2RayTheme.cyanBright)),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 11, color: Colors.white60)),
      trailing: const Icon(Icons.chevron_left_rounded),
      onTap: action,
    ),
  );

  Widget _featurePill(String title, bool enabled, IconData icon) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: enabled ? const Color(0xFF123B3C) : Colors.white.withOpacity(.05),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: enabled ? const Color(0xFF287B70) : Colors.white12),
    ),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 13, color: enabled ? const Color(0xFF70DDB8) : Colors.white38),
      const SizedBox(width: 5),
      Text(title, style: TextStyle(fontSize: 10, color: enabled ? const Color(0xFFB8F2DD) : Colors.white54, fontWeight: FontWeight.w600)),
      const SizedBox(width: 5),
      Icon(enabled ? Icons.check_circle_rounded : Icons.remove_circle_outline, size: 11, color: enabled ? const Color(0xFF70DDB8) : Colors.white38),
    ]),
  );

  Widget _summaryTile(String title, String value, IconData icon, {Color tint = const Color(0xFF55C8F1), VoidCallback? onTap}) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(17),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
        decoration: BoxDecoration(
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF142E42), Color(0xFF0C1D2B)]),
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: const Color(0x3348D8F0)),
          boxShadow: const [BoxShadow(color: Color(0x1421B6D7), blurRadius: 12, offset: Offset(0, 4))],
        ),
        child: Column(children: [Icon(icon, color: tint, size: 19), const SizedBox(height: 7), Text(value, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)), const SizedBox(height: 2), Text(title, style: const TextStyle(fontSize: 10, color: Colors.white60))]),
      ),
    ),
  );

  Widget _sourceCard({required String title, required IconData icon, required List<String> nodes, required Color color, bool personal = false}) {
    final visible = sortedVisible(nodes);
    final failed = nodes.where((link) => hiddenNodes.contains(link)).toList();
    final groupBusy = testingGroups.contains(title);
    return SizedBox(
      width: 310,
      height: 420,
      child: Card(
        margin: const EdgeInsets.only(left: 5, right: 5, bottom: 8, top: 2),
        color: const Color(0xFF102536),
        shadowColor: color.withOpacity(.12),
        elevation: 1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: color.withOpacity(.24)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(color: color.withOpacity(.14), borderRadius: BorderRadius.circular(12)),
                  child: Icon(icon, color: color),
                ),
                const SizedBox(width: 9),
                Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                    Text('${visible.length} سرور قابل نمایش · ${failed.length} ناموفق', style: const TextStyle(fontSize: 10, color: Colors.white54)),
                  ],
                )),
              ]),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: !engineReady || connectionBusy || _activeUsesAether || testing || testingGroups.isNotEmpty || testingSingleConfigs.isNotEmpty || nodes.isEmpty
                    ? null
                    : () => testGroupConfigs(title, nodes),
                icon: groupBusy
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.speed_rounded, size: 16),
                label: Text(groupBusy ? 'در حال تست گروه…' : 'تست همین گروه'),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(vertical: 7),
                ),
              ),
              const Divider(height: 14, color: Colors.white12),
              Expanded(
                child: visible.isEmpty && failed.isEmpty
                    ? const Center(child: Text('در این گروه سروری وجود ندارد.', style: TextStyle(color: Colors.white54, fontSize: 11)))
                    : ListView(
                        padding: EdgeInsets.zero,
                        children: [
                          for (var i = 0; i < visible.length; i++)
                            Container(
                              margin: const EdgeInsets.only(bottom: 5),
                              decoration: BoxDecoration(
                                color: selectedConfig == visible[i] ? const Color(0xFF123C54) : const Color(0xFF0B1D2B),
                                borderRadius: BorderRadius.circular(11),
                                border: Border.all(color: selectedConfig == visible[i] ? color.withOpacity(.65) : Colors.white10),
                              ),
                              child: ListTile(
                                dense: true,
                                visualDensity: VisualDensity.compact,
                                onTap: _activeUsesAether || connectionBusy ? null : () => _selectAndTestConfig(visible[i]),
                                leading: testingSingleConfigs.contains(visible[i])
                                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                                    : Icon(
                                        selectedConfig == visible[i] ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                                        color: selectedConfig == visible[i] ? color : Colors.white38,
                                        size: 18,
                                      ),
                                title: Text(label(visible[i], i), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                subtitle: Text(
                                  '${delays[visible[i]] == null ? 'در انتظار تست' : delays[visible[i]]! > 0 ? '${delays[visible[i]]} ms' : 'بدون پاسخ'} · ${_stabilityLabel(visible[i])} · ${_serverHealthLabel(visible[i])} · ${_serviceCompatibilityLabel(visible[i])}',
                                  style: const TextStyle(fontSize: 9, color: Colors.white54),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: 'دلیل رتبه‌بندی این سرور',
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(Icons.insights_rounded, size: 17, color: Color(0xFF48D8F0)),
                                      onPressed: () => _showServerRankingDetails(visible[i]),
                                    ),
                                    IconButton(
                                      tooltip: 'کپی',
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(Icons.copy_rounded, size: 15, color: Colors.white54),
                                      onPressed: () {
                                        Clipboard.setData(ClipboardData(text: visible[i]));
                                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('کانفیگ کپی شد'), duration: Duration(seconds: 1)));
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          if (failed.isNotEmpty)
                            ExpansionTile(
                              tilePadding: EdgeInsets.zero,
                              title: Text('سرورهای ناموفق (${failed.length})', style: const TextStyle(fontSize: 11, color: Colors.orangeAccent)),
                              children: [
                                for (final link in failed)
                                  ListTile(
                                    dense: true,
                                    title: Text(label(link, 0), maxLines: 1, overflow: TextOverflow.ellipsis),
                                    trailing: TextButton(
                                      onPressed: testing || groupBusy || connectionBusy || _activeUsesAether ? null : () => _selectAndTestConfig(link),
                                      child: const Text('تست'),
                                    ),
                                  ),
                              ],
                            ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
