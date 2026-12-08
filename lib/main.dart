import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:installed_apps/installed_apps.dart';
import 'package:flutter_v2ray_client/flutter_v2ray.dart';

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
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF18A8DB), brightness: Brightness.dark),
      scaffoldBackgroundColor: const Color(0xFF071521),
    ),
    home: const HomePage(),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const feeds = <Map<String, String>>[
    {'name':'Raydikalx · Top 100','url':'https://raw.githubusercontent.com/0xRadikal/Free-v2ray-Configs/main/top100.txt'},
    {'name':'VlessForu · Working Configs','url':'https://sub.vlessfo.ru/vlessforu/working_configs.txt'},
  ];
  Map<String, List<String>> nodesByFeed = {};
  final Map<String, int> delays = {};
  final Set<String> hiddenNodes = {};
  final Map<String, List<String>> personalGroups = {};
  bool testing = false;
  int testedCount = 0;
  bool loading = false;
  late final V2ray v2ray;
  bool engineReady = false;
  bool connected = false;
  bool connectionBusy = false;
  String connectionInfo = 'در حال آماده‌سازی موتور اتصال…';
  String? selectedConfig;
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
      setState(() {
        final state = status.state.toString().toLowerCase();
        connected = state.contains('connected') || state.contains('running');
        if (state.contains('disconnected') || state.contains('stopped')) connected = false;
        connectionInfo = status.state.toString();
      });
    });
    _initializeEngine();
    _loadPersonalConfigs();
    _loadSavedFeeds();
    _loadExcludedApps();
    _loadNetworkSettings();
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
        if (selectedConfig == null && all.isNotEmpty) selectedConfig = all.first;
        info = '${all.length} کانفیگ ذخیره‌شده بارگذاری شد';
      });
    } catch (_) {}
  }

  Future<void> _saveAllConfigs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('click2ray_subscription_groups', jsonEncode(nodesByFeed));
    await prefs.setString('click2ray_selected_config', selectedConfig ?? '');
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
      await v2ray.initialize(
        notificationIconResourceType: 'mipmap',
        notificationIconResourceName: 'ic_launcher',
      );
      if (mounted) setState(() {
        engineReady = true;
        connectionInfo = 'موتور اتصال آماده است';
      });
    } catch (e) {
      if (mounted) setState(() => connectionInfo = 'راه‌اندازی موتور ناموفق بود: $e');
    }
  }


  Future<void> _loadNetworkSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      bypassLan = prefs.getBool('click2ray_bypass_lan') ?? true;
      dnsMode = prefs.getString('click2ray_dns_mode') ?? 'cloudflare';
      customDns = prefs.getString('click2ray_custom_dns') ?? '1.1.1.1';
    });
  }

  Future<void> _saveNetworkSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('click2ray_bypass_lan', bypassLan);
    await prefs.setString('click2ray_dns_mode', dnsMode);
    await prefs.setString('click2ray_custom_dns', customDns);
  }

  String _runtimeConfig(String source) {
    try {
      final config = jsonDecode(source);
      if (config is Map<String, dynamic>) {
        config['dns'] = {'servers': [activeDns]};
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
      final restoredDns = ['cloudflare', 'google', 'custom'].contains(data['dnsMode']) ? data['dnsMode'] as String : 'cloudflare';
      final restoredCustomDns = data['customDns'] is String ? data['customDns'] as String : '1.1.1.1';
      final restoredLan = data['bypassLan'] == true;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('click2ray_subscription_groups', jsonEncode(restoredFeeds));
      await prefs.setString('click2ray_personal_groups', jsonEncode(restoredPersonal));
      await prefs.setStringList('click2ray_excluded_apps', restoredApps.toList());
      await prefs.setBool('click2ray_bypass_lan', restoredLan);
      await prefs.setString('click2ray_dns_mode', restoredDns);
      await prefs.setString('click2ray_custom_dns', restoredCustomDns);
      await prefs.setString('click2ray_selected_config', restoredSelected ?? '');
      if (!mounted) return;
      setState(() {
        nodesByFeed = restoredFeeds;
        personalGroups..clear()..addAll(restoredPersonal);
        excludedApps = restoredApps;
        bypassLan = restoredLan;
        dnsMode = restoredDns;
        customDns = restoredCustomDns;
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

  Future<void> _showNetworkSettings() async {
    var lan = bypassLan;
    var dns = dnsMode;
    final custom = TextEditingController(text: customDns);
    final ok = await showDialog<bool>(context: context, builder: (ctx) =>
      StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
        title: const Text('تنظیمات شبکه'),
        content: SizedBox(width: 420, child: Column(mainAxisSize: MainAxisSize.min, children: [
          SwitchListTile(contentPadding: EdgeInsets.zero, value: lan,
            title: const Text('عبور شبکه محلی از VPN'),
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
          const Text('پس از ذخیره، اتصال را قطع و دوباره برقرار کنید.', style: TextStyle(fontSize: 11, color: Colors.white60)),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ذخیره')),
        ],
      )));
    if (ok != true) return;
    final address = custom.text.trim();
    if (dns == 'custom' && !RegExp(r'^[0-9]{1,3}([.][0-9]{1,3}){3}$').hasMatch(address)) {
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

  Future<void> toggleConnection() async {
    if (connectionBusy) return;
    if (connected) {
      setState(() { connectionBusy = true; connectionInfo = 'در حال قطع اتصال…'; });
      try {
        await v2ray.stopV2Ray().timeout(const Duration(seconds: 12));
      } catch (e) {
        if (mounted) setState(() => connectionInfo = 'خطا در قطع اتصال: $e');
      } finally {
        if (mounted) setState(() {
          connected = false;
          connectionBusy = false;
          connectionInfo = 'اتصال قطع شد';
        });
      }
      return;
    }
    final link = selectedConfig;
    if (link == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ابتدا یک کانفیگ انتخاب کنید')));
      return;
    }
    setState(() { connectionBusy = true; connectionInfo = 'در حال برقراری اتصال…'; });
    try {
      final parser = V2ray.parseFromURL(link);
      if (!await v2ray.requestPermission()) {
        if (mounted) setState(() => connectionInfo = 'مجوز VPN داده نشد');
        return;
      }
      await v2ray.startV2Ray(
        remark: parser.remark.isEmpty ? 'Click2Ray' : parser.remark,
        config: _runtimeConfig(parser.getFullConfiguration()),
        blockedApps: excludedApps.toList(),
        bypassSubnets: bypassLan ? const ['10.0.0.0/8', '172.16.0.0/12', '192.168.0.0/16'] : null,
        proxyOnly: false,
      );
      if (mounted) setState(() => connectionInfo = 'درخواست اتصال ارسال شد؛ در انتظار وضعیت موتور…');
    } catch (e) {
      if (mounted) setState(() { connected = false; connectionInfo = 'خطا در اتصال: $e'; });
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

  Future<void> refreshFeeds() async {
    setState(() { loading = true; info = 'در حال دریافت اشتراک‌ها…'; });
    final grouped = <String, List<String>>{};
    final errors = <String>[];
    for (final feed in feeds) {
      try {
        final response = await http.get(
          Uri.parse(feed['url']!),
          headers: const {'User-Agent': 'Click2Ray/1.0', 'Accept': 'text/plain,*/*'},
        ).timeout(const Duration(seconds: 25));
        if (response.statusCode < 200 || response.statusCode >= 300) {
          errors.add('${feed['name']}: HTTP ${response.statusCode}');
          continue;
        }
        final body = response.body.trim();
        var text = body;
        if (!body.contains('://')) {
          try {
            final compact = body.replaceAll(RegExp(r'\s+'), '');
            text = utf8.decode(base64.decode(base64.normalize(compact)), allowMalformed: true);
          } catch (_) {
            errors.add('${feed['name']}: قالب اشتراک قابل‌شناسایی نیست');
            continue;
          }
        }
        final sourceNodes = <String>{};
        final isSecondSource = feed['url'] == feeds[1]['url'];
        for (final line in text.split(RegExp(r'\r?\n'))) {
          final item = line.trim();
          if (!RegExp(r'^(vless|vmess|trojan|ss|hy2|hysteria2|tuic)://', caseSensitive: false).hasMatch(item)) continue;
          // منبع اول بدون فیلتر کشور باقی می‌ماند؛ منبع دوم فقط پنج کشور و حداکثر ۱۰۰ کانفیگ.
          if (isSecondSource && _allowedCountry(item) == null) continue;
          sourceNodes.add(item);
          if (isSecondSource && sourceNodes.length >= 100) break;
        }
        grouped[feed['name']!] = sourceNodes.toList();
        if (sourceNodes.isEmpty) errors.add('${feed['name']}: کانفیگ معتبری در پاسخ پیدا نشد');
      } catch (e) {
        errors.add('${feed['name']}: دریافت ناموفق (اتصال یا مهلت پاسخ)');
      }
    }
    if (!mounted) return;
    setState(() {
      nodesByFeed = grouped;
      loading = false;
      final available = grouped.values.expand((e) => e).toList();
      if (selectedConfig == null && available.isNotEmpty) selectedConfig = available.first;
      final total = grouped.values.fold<int>(0, (sum, list) => sum + list.length);
      info = total == 0 ? 'هیچ کانفیگی دریافت نشد' : '$total کانفیگ از ${grouped.length} منبع دریافت شد';
      if (errors.isNotEmpty) info += ' · ${errors.length} منبع ناموفق';
    });
    await _saveAllConfigs();
    if (totalNodes > 0) await testAllConfigs();
  }

  int get totalNodes => nodesByFeed.values.fold<int>(0, (sum, list) => sum + list.length) +
    personalGroups.values.fold<int>(0, (sum, list) => sum + list.length);

  Future<void> testAllConfigs() async {
    if (testing || !engineReady) return;
    final groups = <String, List<String>>{
      for (final feed in feeds) feed['name']!: (nodesByFeed[feed['name']!] ?? <String>[]),
      ...personalGroups,
    };
    final all = <String>{...groups.values.expand((e) => e)};
    if (all.isEmpty) return;
    setState(() { testing = true; testedCount = 0; info = 'آزمایش همه منابع و گروه‌ها…'; });
    // تست هم‌زمان ۱۲ سرور؛ تعادل سرعت بالا با جلوگیری از فشار بیش از حد به موتور VPN.
    const batchSize = 12;
    for (final groupEntry in groups.entries) {
      final items = groupEntry.value.toSet().toList();
      for (var start = 0; start < items.length; start += batchSize) {
        final batch = items.skip(start).take(batchSize).toList();
      final results = await Future.wait(batch.map((link) async {
        try {
          final parser = V2ray.parseFromURL(link);
          final delay = await v2ray.getServerDelay(config: parser.getFullConfiguration()).timeout(const Duration(seconds: 4));
          return MapEntry(link, delay > 0 ? delay : -1);
        } catch (_) { return MapEntry(link, -1); }
      }));
        if (!mounted) return;
        setState(() {
          for (final result in results) {
            if (result.value > 0) {
              delays[result.key] = result.value;
              hiddenNodes.remove(result.key);
            } else {
              // سرور ناموفق به‌طور کامل از منبع/گروه مربوط حذف می‌شود.
              delays.remove(result.key);
              hiddenNodes.remove(result.key);
              for (final list in nodesByFeed.values) { list.remove(result.key); }
              for (final list in personalGroups.values) { list.remove(result.key); }
              if (selectedConfig == result.key) selectedConfig = null;
            }
          }
          testedCount += batch.length;
          info = 'در حال تست ${groupEntry.key} · $testedCount از ${all.length}';
        });
      }
    }
    await _savePersonalConfigs();
    await _saveAllConfigs();
    if (mounted) setState(() { testing = false; info = '${delays.length} سرور سالم از ${all.length} · سرورهای ناموفق حذف شدند'; });
  }
  List<String> sortedVisible(List<String> list) {
    final q = searchQuery.trim().toLowerCase();
    final result = list.where((e) => !hiddenNodes.contains(e) && (q.isEmpty || label(e, 0).toLowerCase().contains(q) || e.toLowerCase().contains(q) || (_allowedCountry(e) ?? '').contains(q))).toList();
    result.sort((a,b) => (delays[a] ?? 999999).compareTo(delays[b] ?? 999999));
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
    appBar: AppBar(title: const Text('Click2Ray', style: TextStyle(fontWeight: FontWeight.w900)),
      actions: [
        IconButton(tooltip: 'وارد کردن کانفیگ از حافظه کپی', onPressed: importFromClipboard, icon: const Icon(Icons.content_paste_rounded)),
        IconButton(tooltip: 'آزمایش همه سرورها', onPressed: testing ? null : testAllConfigs, icon: const Icon(Icons.speed_rounded)),
        IconButton(tooltip: 'به‌روزرسانی اشتراک‌ها', onPressed: loading ? null : refreshFeeds, icon: const Icon(Icons.sync_rounded)),
        const SizedBox(width: 6),
      ]),
    drawer: Drawer(backgroundColor: const Color(0xFF0B1D2B), child: SafeArea(child: ListView(padding: EdgeInsets.zero, children: [
      const DrawerHeader(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.end, children: [Icon(Icons.shield_rounded, size: 38, color: Color(0xFF54C9F4)), SizedBox(height: 10), Text('Click2Ray', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)), Text('مدیریت اتصال و سرورها', style: TextStyle(color: Colors.white60))])),
      ListTile(leading: const Icon(Icons.home_rounded), title: const Text('صفحه اصلی'), onTap: () => Navigator.pop(context)),
      ListTile(leading: const Icon(Icons.tune_rounded), title: const Text('تنظیمات شبکه'), subtitle: Text('DNS: ' + activeDns), onTap: () { Navigator.pop(context); _showNetworkSettings(); }),
      ListTile(leading: const Icon(Icons.route_rounded), title: const Text('مسیریابی'), subtitle: const Text('DNS و عبور شبکه محلی'), onTap: () { Navigator.pop(context); _showNetworkSettings(); }),
      ListTile(leading: const Icon(Icons.apps_rounded), title: const Text('تونل برنامه‌ها'), subtitle: Text('${excludedApps.length} برنامه مستثنا از VPN'), onTap: () { Navigator.pop(context); _showAppExclusions(); }),
      ListTile(leading: const Icon(Icons.backup_rounded), title: const Text('پشتیبان‌گیری و بازیابی'), onTap: () { Navigator.pop(context); _showBackupOptions(); }),
    ]))),
    body: SafeArea(child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 18), children: [
      Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF123D5A), Color(0xFF0B2438), Color(0xFF102C45)]),
        border: Border.all(color: Color(0xFF2C9BC8))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 48, height: 48, decoration: BoxDecoration(color: Color(0xFF1BA6D8).withOpacity(.18), borderRadius: BorderRadius.circular(16)), child: const Icon(Icons.shield_rounded, color: Color(0xFF54C9F4), size: 29)),
            const SizedBox(width: 12),
            const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('اتصال امن و سریع', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)), SizedBox(height: 3), Text('مدیریت سرورها و اشتراک‌ها', style: TextStyle(color: Colors.white70, fontSize: 12))])),
            if (connected) const Icon(Icons.check_circle_rounded, color: Color(0xFF48D597), size: 26),
          ]),
          const SizedBox(height: 14),
          SizedBox(width: double.infinity, height: 48, child: FilledButton.icon(onPressed: loading ? null : refreshFeeds, icon: loading ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.sync_rounded), label: Text(loading ? 'در حال به‌روزرسانی…' : 'به‌روزرسانی کانفیگ‌ها'), style: FilledButton.styleFrom(backgroundColor: const Color(0xFF087FAE), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))))),
          const SizedBox(height: 12),
          Text(info, style: const TextStyle(color: Colors.white70, fontSize: 12)),
          if (testing) ...[const SizedBox(height: 10), ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: totalNodes == 0 ? null : testedCount / totalNodes, minHeight: 6)), const SizedBox(height: 5), Text('تست $testedCount از $totalNodes', style: const TextStyle(fontSize: 11, color: Colors.white60))],
        ])),
      const SizedBox(height: 14),
      Row(children: [Expanded(child: _summaryTile('کل سرورها', '$totalNodes', Icons.dns_rounded)), const SizedBox(width: 9), Expanded(child: _summaryTile('سالم', '${delays.length}', Icons.check_circle_outline, tint: const Color(0xFF48D597)))]),
      const SizedBox(height: 20),
      Row(children: [const Expanded(child: Text('گروه‌های سرور', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))), TextButton.icon(onPressed: testing ? null : testAllConfigs, icon: const Icon(Icons.speed_rounded, size: 18), label: const Text('تست همه'))]),
      TextField(onChanged: (value) => setState(() => searchQuery = value), decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: 'جست‌وجوی سرور، کشور یا نام کانفیگ', filled: true, fillColor: const Color(0xFF102536), border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none), contentPadding: const EdgeInsets.symmetric(vertical: 12))),
      const SizedBox(height: 10),
      if (loading) const LinearProgressIndicator(minHeight: 2),
      for (final feed in feeds) _sourceCard(title: feed['name']!, icon: Icons.cloud_download_rounded, nodes: nodesByFeed[feed['name']!] ?? const <String>[], color: const Color(0xFF45BCEB)),
      for (final entry in personalGroups.entries) _sourceCard(title: entry.key, icon: Icons.folder_special_rounded, nodes: entry.value, color: const Color(0xFF48D597), personal: true),
      const SizedBox(height: 10),
      OutlinedButton.icon(onPressed: addPersonalConfigs, icon: const Icon(Icons.add_circle_outline_rounded), label: const Text('افزودن کانفیگ شخصی یا گروه جدید'), style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)))),
      const SizedBox(height: 20),
      const Center(child: Text('طراحی شده توسط : کافی نت کلیک (نکا)', textAlign: TextAlign.center, style: TextStyle(color: Colors.white54, fontSize: 11, fontWeight: FontWeight.w600))),
      const SizedBox(height: 12),
    ])),
    bottomNavigationBar: SafeArea(top: false, child: Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(color: const Color(0xFF0B1D2B), border: Border(top: BorderSide(color: Colors.white10)), boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 18, offset: Offset(0, -5))]),
      child: Row(children: [
        Expanded(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(connected ? 'اتصال برقرار است' : 'سرور انتخاب‌شده', style: TextStyle(fontSize: 12, color: connected ? const Color(0xFF48D597) : Colors.white70, fontWeight: FontWeight.w700)),
          const SizedBox(height: 3),
          Text(selectedConfig == null ? 'ابتدا یک سرور انتخاب کنید' : label(selectedConfig!, 0), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Colors.white54)),
        ])),
        const SizedBox(width: 12),
        SizedBox(height: 52, child: FilledButton.icon(onPressed: engineReady && !connectionBusy ? toggleConnection : null, icon: connectionBusy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(connected ? Icons.stop_rounded : Icons.power_settings_new_rounded), label: Text(connectionBusy ? 'لطفاً صبر کنید' : connected ? 'قطع اتصال' : 'اتصال'), style: FilledButton.styleFrom(backgroundColor: connected ? const Color(0xFFB83D4A) : const Color(0xFF087FAE), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), padding: const EdgeInsets.symmetric(horizontal: 20)))),
      ]),
    )),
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
        subtitle: Text('${visible.length} سرور فعال  ·  ${failed.length} سرور مخفی', style: const TextStyle(fontSize: 11, color: Colors.white54)),
        children: [
          if (visible.isEmpty) const Padding(padding: EdgeInsets.all(14), child: Text('سرور فعالی در این گروه وجود ندارد؛ در صورت نیاز تست مجدد را بزنید.', style: TextStyle(color: Colors.white54, fontSize: 12))),
          for (var i = 0; i < visible.length; i++) Container(margin: const EdgeInsets.only(bottom: 6), decoration: BoxDecoration(color: selectedConfig == visible[i] ? const Color(0xFF123C54) : const Color(0xFF0B1D2B), borderRadius: BorderRadius.circular(13), border: Border.all(color: selectedConfig == visible[i] ? color.withOpacity(.65) : Colors.white10)),
            child: ListTile(dense: true, onTap: () async { final chosen = visible[i]; setState(() => selectedConfig = chosen); final prefs = await SharedPreferences.getInstance(); await prefs.setString('click2ray_selected_config', chosen); },
              leading: Icon(selectedConfig == visible[i] ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: selectedConfig == visible[i] ? color : Colors.white38),
              title: Text(label(visible[i], i), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              subtitle: Text('${visible[i].split('://').first.toUpperCase()}  ·  ${delays[visible[i]] == null ? 'در انتظار تست' : '${delays[visible[i]]} ms'}', style: const TextStyle(fontSize: 10, color: Colors.white54)),
              trailing: IconButton(tooltip: 'کپی', icon: const Icon(Icons.copy_rounded, size: 17, color: Colors.white54), onPressed: () { Clipboard.setData(ClipboardData(text: visible[i])); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('کانفیگ کپی شد'), duration: Duration(seconds: 1))); }),
            )),
          if (failed.isNotEmpty) ExpansionTile(tilePadding: EdgeInsets.zero, title: Text('سرورهای مخفی و ناموفق (${failed.length})', style: const TextStyle(fontSize: 12, color: Colors.orangeAccent)),
            children: [for (final link in failed) ListTile(dense: true, title: Text(label(link, 0), maxLines: 1, overflow: TextOverflow.ellipsis), trailing: TextButton(onPressed: testing ? null : () async {
              try { final p = V2ray.parseFromURL(link); final d = await v2ray.getServerDelay(config: p.getFullConfiguration()).timeout(const Duration(seconds: 8)); if (!mounted) return; setState(() { if (d > 0) { delays[link] = d; hiddenNodes.remove(link); } }); } catch (_) {}
            }, child: const Text('دوباره تست')))],
          ),
        ],
      ),
    );
  }
}).hasMatch(address)) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('آدرس IPv4 معتبر وارد کنید')));
      return;
    }
    if (!mounted) return;
    setState(() { bypassLan = lan; dnsMode = dns; if (dns == 'custom') customDns = address; });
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

  Future<void> toggleConnection() async {
    if (connectionBusy) return;
    if (connected) {
      setState(() { connectionBusy = true; connectionInfo = 'در حال قطع اتصال…'; });
      try {
        await v2ray.stopV2Ray().timeout(const Duration(seconds: 12));
      } catch (e) {
        if (mounted) setState(() => connectionInfo = 'خطا در قطع اتصال: $e');
      } finally {
        if (mounted) setState(() {
          connected = false;
          connectionBusy = false;
          connectionInfo = 'اتصال قطع شد';
        });
      }
      return;
    }
    final link = selectedConfig;
    if (link == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ابتدا یک کانفیگ انتخاب کنید')));
      return;
    }
    setState(() { connectionBusy = true; connectionInfo = 'در حال برقراری اتصال…'; });
    try {
      final parser = V2ray.parseFromURL(link);
      if (!await v2ray.requestPermission()) {
        if (mounted) setState(() => connectionInfo = 'مجوز VPN داده نشد');
        return;
      }
      await v2ray.startV2Ray(
        remark: parser.remark.isEmpty ? 'Click2Ray' : parser.remark,
        config: parser.getFullConfiguration(),
        blockedApps: excludedApps.toList(),
        bypassSubnets: null,
        proxyOnly: false,
      );
      if (mounted) setState(() => connectionInfo = 'درخواست اتصال ارسال شد؛ در انتظار وضعیت موتور…');
    } catch (e) {
      if (mounted) setState(() { connected = false; connectionInfo = 'خطا در اتصال: $e'; });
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

  Future<void> refreshFeeds() async {
    setState(() { loading = true; info = 'در حال دریافت اشتراک‌ها…'; });
    final grouped = <String, List<String>>{};
    final errors = <String>[];
    for (final feed in feeds) {
      try {
        final response = await http.get(
          Uri.parse(feed['url']!),
          headers: const {'User-Agent': 'Click2Ray/1.0', 'Accept': 'text/plain,*/*'},
        ).timeout(const Duration(seconds: 25));
        if (response.statusCode < 200 || response.statusCode >= 300) {
          errors.add('${feed['name']}: HTTP ${response.statusCode}');
          continue;
        }
        final body = response.body.trim();
        var text = body;
        if (!body.contains('://')) {
          try {
            final compact = body.replaceAll(RegExp(r'\s+'), '');
            text = utf8.decode(base64.decode(base64.normalize(compact)), allowMalformed: true);
          } catch (_) {
            errors.add('${feed['name']}: قالب اشتراک قابل‌شناسایی نیست');
            continue;
          }
        }
        final sourceNodes = <String>{};
        final isSecondSource = feed['url'] == feeds[1]['url'];
        for (final line in text.split(RegExp(r'\r?\n'))) {
          final item = line.trim();
          if (!RegExp(r'^(vless|vmess|trojan|ss|hy2|hysteria2|tuic)://', caseSensitive: false).hasMatch(item)) continue;
          // منبع اول بدون فیلتر کشور باقی می‌ماند؛ منبع دوم فقط پنج کشور و حداکثر ۱۰۰ کانفیگ.
          if (isSecondSource && _allowedCountry(item) == null) continue;
          sourceNodes.add(item);
          if (isSecondSource && sourceNodes.length >= 100) break;
        }
        grouped[feed['name']!] = sourceNodes.toList();
        if (sourceNodes.isEmpty) errors.add('${feed['name']}: کانفیگ معتبری در پاسخ پیدا نشد');
      } catch (e) {
        errors.add('${feed['name']}: دریافت ناموفق (اتصال یا مهلت پاسخ)');
      }
    }
    if (!mounted) return;
    setState(() {
      nodesByFeed = grouped;
      loading = false;
      final available = grouped.values.expand((e) => e).toList();
      if (selectedConfig == null && available.isNotEmpty) selectedConfig = available.first;
      final total = grouped.values.fold<int>(0, (sum, list) => sum + list.length);
      info = total == 0 ? 'هیچ کانفیگی دریافت نشد' : '$total کانفیگ از ${grouped.length} منبع دریافت شد';
      if (errors.isNotEmpty) info += ' · ${errors.length} منبع ناموفق';
    });
    await _saveAllConfigs();
    if (totalNodes > 0) await testAllConfigs();
  }

  int get totalNodes => nodesByFeed.values.fold<int>(0, (sum, list) => sum + list.length) +
    personalGroups.values.fold<int>(0, (sum, list) => sum + list.length);

  Future<void> testAllConfigs() async {
    if (testing || !engineReady) return;
    final groups = <String, List<String>>{
      for (final feed in feeds) feed['name']!: (nodesByFeed[feed['name']!] ?? <String>[]),
      ...personalGroups,
    };
    final all = <String>{...groups.values.expand((e) => e)};
    if (all.isEmpty) return;
    setState(() { testing = true; testedCount = 0; info = 'آزمایش همه منابع و گروه‌ها…'; });
    // تست هم‌زمان ۱۲ سرور؛ تعادل سرعت بالا با جلوگیری از فشار بیش از حد به موتور VPN.
    const batchSize = 12;
    for (final groupEntry in groups.entries) {
      final items = groupEntry.value.toSet().toList();
      for (var start = 0; start < items.length; start += batchSize) {
        final batch = items.skip(start).take(batchSize).toList();
      final results = await Future.wait(batch.map((link) async {
        try {
          final parser = V2ray.parseFromURL(link);
          final delay = await v2ray.getServerDelay(config: parser.getFullConfiguration()).timeout(const Duration(seconds: 4));
          return MapEntry(link, delay > 0 ? delay : -1);
        } catch (_) { return MapEntry(link, -1); }
      }));
        if (!mounted) return;
        setState(() {
          for (final result in results) {
            if (result.value > 0) {
              delays[result.key] = result.value;
              hiddenNodes.remove(result.key);
            } else {
              // سرور ناموفق به‌طور کامل از منبع/گروه مربوط حذف می‌شود.
              delays.remove(result.key);
              hiddenNodes.remove(result.key);
              for (final list in nodesByFeed.values) { list.remove(result.key); }
              for (final list in personalGroups.values) { list.remove(result.key); }
              if (selectedConfig == result.key) selectedConfig = null;
            }
          }
          testedCount += batch.length;
          info = 'در حال تست ${groupEntry.key} · $testedCount از ${all.length}';
        });
      }
    }
    await _savePersonalConfigs();
    await _saveAllConfigs();
    if (mounted) setState(() { testing = false; info = '${delays.length} سرور سالم از ${all.length} · سرورهای ناموفق حذف شدند'; });
  }
  List<String> sortedVisible(List<String> list) {
    final q = searchQuery.trim().toLowerCase();
    final result = list.where((e) => !hiddenNodes.contains(e) && (q.isEmpty || label(e, 0).toLowerCase().contains(q) || e.toLowerCase().contains(q) || (_allowedCountry(e) ?? '').contains(q))).toList();
    result.sort((a,b) => (delays[a] ?? 999999).compareTo(delays[b] ?? 999999));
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
    appBar: AppBar(title: const Text('Click2Ray', style: TextStyle(fontWeight: FontWeight.w900)),
      actions: [
        IconButton(tooltip: 'وارد کردن کانفیگ از حافظه کپی', onPressed: importFromClipboard, icon: const Icon(Icons.content_paste_rounded)),
        IconButton(tooltip: 'آزمایش همه سرورها', onPressed: testing ? null : testAllConfigs, icon: const Icon(Icons.speed_rounded)),
        IconButton(tooltip: 'به‌روزرسانی اشتراک‌ها', onPressed: loading ? null : refreshFeeds, icon: const Icon(Icons.sync_rounded)),
        const SizedBox(width: 6),
      ]),
    drawer: Drawer(backgroundColor: const Color(0xFF0B1D2B), child: SafeArea(child: ListView(padding: EdgeInsets.zero, children: [
      const DrawerHeader(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.end, children: [Icon(Icons.shield_rounded, size: 38, color: Color(0xFF54C9F4)), SizedBox(height: 10), Text('Click2Ray', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)), Text('مدیریت اتصال و سرورها', style: TextStyle(color: Colors.white60))])),
      ListTile(leading: const Icon(Icons.home_rounded), title: const Text('صفحه اصلی'), onTap: () => Navigator.pop(context)),
      ListTile(leading: const Icon(Icons.tune_rounded), title: const Text('تنظیمات'), onTap: () { Navigator.pop(context); showDialog(context: context, builder: (ctx) => AlertDialog(title: const Text('تنظیمات Click2Ray'), content: const Text('تنظیمات مسیریابی و تونل برنامه‌ها در حال آماده‌سازی است.'), actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('بستن'))])); }),
      ListTile(leading: const Icon(Icons.route_rounded), title: const Text('مسیریابی'), onTap: () { Navigator.pop(context); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تنظیمات مسیریابی در نسخه بعدی فعال می‌شود'))); }),
      ListTile(leading: const Icon(Icons.apps_rounded), title: const Text('تونل برنامه‌ها'), subtitle: Text('${excludedApps.length} برنامه مستثنا از VPN'), onTap: () { Navigator.pop(context); _showAppExclusions(); }),
      ListTile(leading: const Icon(Icons.backup_rounded), title: const Text('پشتیبان‌گیری کانفیگ‌ها'), onTap: () async { Navigator.pop(context); await _saveAllConfigs(); await _savePersonalConfigs(); if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('کانفیگ‌ها ذخیره شدند'))); }),
    ]))),
    body: SafeArea(child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 18), children: [
      Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF123D5A), Color(0xFF0B2438), Color(0xFF102C45)]),
        border: Border.all(color: Color(0xFF2C9BC8))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 48, height: 48, decoration: BoxDecoration(color: Color(0xFF1BA6D8).withOpacity(.18), borderRadius: BorderRadius.circular(16)), child: const Icon(Icons.shield_rounded, color: Color(0xFF54C9F4), size: 29)),
            const SizedBox(width: 12),
            const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('اتصال امن و سریع', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)), SizedBox(height: 3), Text('مدیریت سرورها و اشتراک‌ها', style: TextStyle(color: Colors.white70, fontSize: 12))])),
            if (connected) const Icon(Icons.check_circle_rounded, color: Color(0xFF48D597), size: 26),
          ]),
          const SizedBox(height: 14),
          SizedBox(width: double.infinity, height: 48, child: FilledButton.icon(onPressed: loading ? null : refreshFeeds, icon: loading ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.sync_rounded), label: Text(loading ? 'در حال به‌روزرسانی…' : 'به‌روزرسانی کانفیگ‌ها'), style: FilledButton.styleFrom(backgroundColor: const Color(0xFF087FAE), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))))),
          const SizedBox(height: 12),
          Text(info, style: const TextStyle(color: Colors.white70, fontSize: 12)),
          if (testing) ...[const SizedBox(height: 10), ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: totalNodes == 0 ? null : testedCount / totalNodes, minHeight: 6)), const SizedBox(height: 5), Text('تست $testedCount از $totalNodes', style: const TextStyle(fontSize: 11, color: Colors.white60))],
        ])),
      const SizedBox(height: 14),
      Row(children: [Expanded(child: _summaryTile('کل سرورها', '$totalNodes', Icons.dns_rounded)), const SizedBox(width: 9), Expanded(child: _summaryTile('سالم', '${delays.length}', Icons.check_circle_outline, tint: const Color(0xFF48D597)))]),
      const SizedBox(height: 20),
      Row(children: [const Expanded(child: Text('گروه‌های سرور', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))), TextButton.icon(onPressed: testing ? null : testAllConfigs, icon: const Icon(Icons.speed_rounded, size: 18), label: const Text('تست همه'))]),
      TextField(onChanged: (value) => setState(() => searchQuery = value), decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: 'جست‌وجوی سرور، کشور یا نام کانفیگ', filled: true, fillColor: const Color(0xFF102536), border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none), contentPadding: const EdgeInsets.symmetric(vertical: 12))),
      const SizedBox(height: 10),
      if (loading) const LinearProgressIndicator(minHeight: 2),
      for (final feed in feeds) _sourceCard(title: feed['name']!, icon: Icons.cloud_download_rounded, nodes: nodesByFeed[feed['name']!] ?? const <String>[], color: const Color(0xFF45BCEB)),
      for (final entry in personalGroups.entries) _sourceCard(title: entry.key, icon: Icons.folder_special_rounded, nodes: entry.value, color: const Color(0xFF48D597), personal: true),
      const SizedBox(height: 10),
      OutlinedButton.icon(onPressed: addPersonalConfigs, icon: const Icon(Icons.add_circle_outline_rounded), label: const Text('افزودن کانفیگ شخصی یا گروه جدید'), style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)))),
      const SizedBox(height: 20),
      const Center(child: Text('طراحی شده توسط : کافی نت کلیک (نکا)', textAlign: TextAlign.center, style: TextStyle(color: Colors.white54, fontSize: 11, fontWeight: FontWeight.w600))),
      const SizedBox(height: 12),
    ])),
    bottomNavigationBar: SafeArea(top: false, child: Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(color: const Color(0xFF0B1D2B), border: Border(top: BorderSide(color: Colors.white10)), boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 18, offset: Offset(0, -5))]),
      child: Row(children: [
        Expanded(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(connected ? 'اتصال برقرار است' : 'سرور انتخاب‌شده', style: TextStyle(fontSize: 12, color: connected ? const Color(0xFF48D597) : Colors.white70, fontWeight: FontWeight.w700)),
          const SizedBox(height: 3),
          Text(selectedConfig == null ? 'ابتدا یک سرور انتخاب کنید' : label(selectedConfig!, 0), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Colors.white54)),
        ])),
        const SizedBox(width: 12),
        SizedBox(height: 52, child: FilledButton.icon(onPressed: engineReady && !connectionBusy ? toggleConnection : null, icon: connectionBusy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(connected ? Icons.stop_rounded : Icons.power_settings_new_rounded), label: Text(connectionBusy ? 'لطفاً صبر کنید' : connected ? 'قطع اتصال' : 'اتصال'), style: FilledButton.styleFrom(backgroundColor: connected ? const Color(0xFFB83D4A) : const Color(0xFF087FAE), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), padding: const EdgeInsets.symmetric(horizontal: 20)))),
      ]),
    )),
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
        subtitle: Text('${visible.length} سرور فعال  ·  ${failed.length} سرور مخفی', style: const TextStyle(fontSize: 11, color: Colors.white54)),
        children: [
          if (visible.isEmpty) const Padding(padding: EdgeInsets.all(14), child: Text('سرور فعالی در این گروه وجود ندارد؛ در صورت نیاز تست مجدد را بزنید.', style: TextStyle(color: Colors.white54, fontSize: 12))),
          for (var i = 0; i < visible.length; i++) Container(margin: const EdgeInsets.only(bottom: 6), decoration: BoxDecoration(color: selectedConfig == visible[i] ? const Color(0xFF123C54) : const Color(0xFF0B1D2B), borderRadius: BorderRadius.circular(13), border: Border.all(color: selectedConfig == visible[i] ? color.withOpacity(.65) : Colors.white10)),
            child: ListTile(dense: true, onTap: () async { final chosen = visible[i]; setState(() => selectedConfig = chosen); final prefs = await SharedPreferences.getInstance(); await prefs.setString('click2ray_selected_config', chosen); },
              leading: Icon(selectedConfig == visible[i] ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: selectedConfig == visible[i] ? color : Colors.white38),
              title: Text(label(visible[i], i), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              subtitle: Text('${visible[i].split('://').first.toUpperCase()}  ·  ${delays[visible[i]] == null ? 'در انتظار تست' : '${delays[visible[i]]} ms'}', style: const TextStyle(fontSize: 10, color: Colors.white54)),
              trailing: IconButton(tooltip: 'کپی', icon: const Icon(Icons.copy_rounded, size: 17, color: Colors.white54), onPressed: () { Clipboard.setData(ClipboardData(text: visible[i])); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('کانفیگ کپی شد'), duration: Duration(seconds: 1))); }),
            )),
          if (failed.isNotEmpty) ExpansionTile(tilePadding: EdgeInsets.zero, title: Text('سرورهای مخفی و ناموفق (${failed.length})', style: const TextStyle(fontSize: 12, color: Colors.orangeAccent)),
            children: [for (final link in failed) ListTile(dense: true, title: Text(label(link, 0), maxLines: 1, overflow: TextOverflow.ellipsis), trailing: TextButton(onPressed: testing ? null : () async {
              try { final p = V2ray.parseFromURL(link); final d = await v2ray.getServerDelay(config: p.getFullConfiguration()).timeout(const Duration(seconds: 8)); if (!mounted) return; setState(() { if (d > 0) { delays[link] = d; hiddenNodes.remove(link); } }); } catch (_) {}
            }, child: const Text('دوباره تست')))],
          ),
        ],
      ),
    );
  }
}