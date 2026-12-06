import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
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
  String connectionInfo = 'در حال آماده‌سازی موتور اتصال…';
  String? selectedConfig;
  String info = 'برای دریافت سرورها، اشتراک‌ها را به‌روزرسانی کنید';

  @override
  void initState() {
    super.initState();
    v2ray = V2ray(onStatusChanged: (status) {
      if (!mounted) return;
      setState(() {
        final state = status.state.toString().toLowerCase();
        connected = state.contains('connected');
        connectionInfo = status.state.toString();
      });
    });
    _initializeEngine();
    _loadPersonalConfigs();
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
    final parsed = links.text.split(RegExp(r'\\r?\\n')).map((e) => e.trim())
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

  Future<void> toggleConnection() async {
    if (connected) {
      await v2ray.stopV2Ray();
      if (mounted) setState(() { connected = false; connectionInfo = 'اتصال قطع شد'; });
      return;
    }
    final link = selectedConfig;
    if (link == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ابتدا یک کانفیگ انتخاب کنید')),
      );
      return;
    }
    try {
      final parser = V2ray.parseFromURL(link);
      if (!await v2ray.requestPermission()) {
        setState(() => connectionInfo = 'مجوز VPN داده نشد');
        return;
      }
      await v2ray.startV2Ray(
        remark: parser.remark.isEmpty ? 'Click2Ray' : parser.remark,
        config: parser.getFullConfiguration(),
        blockedApps: null,
        bypassSubnets: null,
        proxyOnly: false,
      );
      if (mounted) setState(() => connectionInfo = 'درخواست اتصال ارسال شد…');
    } catch (e) {
      if (mounted) setState(() => connectionInfo = 'خطا در اتصال: $e');
    }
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
        for (final line in text.split(RegExp(r'\r?\n'))) {
          final item = line.trim();
          if (RegExp(r'^(vless|vmess|trojan|ss|hy2|hysteria2|tuic)://', caseSensitive: false).hasMatch(item)) {
            sourceNodes.add(item);
          }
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
      final total = grouped.values.fold<int>(0, (sum, list) => sum + list.length);
      info = total == 0 ? 'هیچ کانفیگی دریافت نشد' : '$total کانفیگ از ${grouped.length} منبع دریافت شد';
      if (errors.isNotEmpty) info += ' · ${errors.length} منبع ناموفق';
    });
    if (totalNodes > 0) await testAllConfigs();
  }

  int get totalNodes => nodesByFeed.values.fold<int>(0, (sum, list) => sum + list.length) +
    personalGroups.values.fold<int>(0, (sum, list) => sum + list.length);

  Future<void> testAllConfigs() async {
    if (testing || !engineReady) return;
    final all = <String>{};
    for (final list in nodesByFeed.values) { all.addAll(list); }
    for (final list in personalGroups.values) { all.addAll(list); }
    if (all.isEmpty) return;
    setState(() { testing = true; testedCount = 0; info = 'در حال آزمایش سرورها…'; });
    for (final link in all) {
      try {
        final parser = V2ray.parseFromURL(link);
        final delay = await v2ray.getServerDelay(config: parser.getFullConfiguration())
          .timeout(const Duration(seconds: 18));
        if (delay > 0) { delays[link] = delay; hiddenNodes.remove(link); }
        else { delays.remove(link); hiddenNodes.add(link); }
      } catch (_) { delays.remove(link); hiddenNodes.add(link); }
      if (mounted) setState(() => testedCount++);
    }
    if (mounted) setState(() {
      testing = false;
      final good = delays.length;
      info = '$good سرور سالم از ${all.length} سرور؛ مرتب‌شده بر اساس پینگ';
    });
  }

  List<String> sortedVisible(List<String> list) {
    final result = list.where((e) => !hiddenNodes.contains(e)).toList();
    result.sort((a,b) => (delays[a] ?? 999999).compareTo(delays[b] ?? 999999));
    return result;
  }

  String label(String uri, int index) {
    final u = Uri.tryParse(uri);
    final protocol = uri.split('://').first.toUpperCase();
    final host = u?.host ?? 'Server';
    final tag = u?.fragment;
    return tag != null && tag.isNotEmpty ? Uri.decodeComponent(tag) : '$protocol · $host · ${index + 1}';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Click2Ray', style: TextStyle(fontWeight: FontWeight.w800))),
    body: SafeArea(child: ListView(padding: const EdgeInsets.all(20), children: [
      const SizedBox(height: 24),
      Center(child: Container(width: 112, height: 112,
        decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [Color(0xFF22BCEB), Color(0xFF145CC0)])),
        child: const Icon(Icons.shield_rounded, size: 58, color: Colors.white))),
      const SizedBox(height: 18),
      const Center(child: Text('Click2Ray', style: TextStyle(fontSize: 27, fontWeight: FontWeight.bold))),
      const SizedBox(height: 8),
      Center(child: Text(info, textAlign: TextAlign.center, style: TextStyle(color: Colors.white.withOpacity(.68)))),
      const SizedBox(height: 24),
      SizedBox(height: 54, child: FilledButton.icon(
        onPressed: loading ? null : refreshFeeds,
        icon: loading ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.sync),
        label: Text(loading ? 'در حال دریافت…' : 'به‌روزرسانی اشتراک‌ها'))),
      const SizedBox(height: 18),
      Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('منابع پیش‌فرض', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        for (final feed in feeds) ListTile(dense: true, contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.rss_feed, color: Color(0xFF40BDEB)),
          title: Text(feed['name']!),
          subtitle: Text(feed['url']!, maxLines: 2, overflow: TextOverflow.ellipsis)),
      ]))),
      const SizedBox(height: 14),
      Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('سرورها · $totalNodes', style: const TextStyle(fontWeight: FontWeight.bold)),
        Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: testing ? null : testAllConfigs, icon: const Icon(Icons.speed), label: Text(testing ? 'تست $testedCount از $totalNodes' : 'تست مجدد همه'))),
        if (testing) const LinearProgressIndicator(),
        const SizedBox(height: 8),
        if (nodesByFeed.isEmpty) const Text('هنوز سروری دریافت نشده')
        else for (final feed in feeds)
          Builder(builder: (context) {
            final name = feed['name']!;
            final list = sortedVisible(nodesByFeed[name] ?? const <String>[]);
            return ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 8),
              leading: const Icon(Icons.dns_rounded, color: Color(0xFF40BDEB)),
              title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('${list.length} کانفیگ'),
              children: [
                if (list.isEmpty)
                  const ListTile(dense: true, title: Text('از این منبع کانفیگی دریافت نشد'))
                else
                  for (var i = 0; i < list.length; i++)
                    ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.only(right: 12, left: 4),
                      onTap: () => setState(() => selectedConfig = list[i]),
                      leading: Icon(selectedConfig == list[i] ? Icons.radio_button_checked : Icons.radio_button_unchecked, color: selectedConfig == list[i] ? Colors.lightBlueAccent : null),
                      title: Text(label(list[i], i), maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text('${list[i].split('://').first.toUpperCase()} · ${delays[list[i]] == null ? 'تست نشده' : '${delays[list[i]]} ms'}'),
                      trailing: IconButton(
                        tooltip: 'کپی کانفیگ',
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: list[i]));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('کانفیگ کپی شد'), duration: Duration(seconds: 1)),
                          );
                        },
                      ),
                    ),
              ],
            );
          }),
      ]))),
      for (final entry in personalGroups.entries)
        Card(child: ExpansionTile(
          leading: const Icon(Icons.folder_special, color: Colors.greenAccent),
          title: Text(entry.key),
          subtitle: Text('${sortedVisible(entry.value).length} سرور سالم · ${entry.value.where((e) => hiddenNodes.contains(e)).length} مخفی'),
          children: [
            for (final link in sortedVisible(entry.value))
              ListTile(
                leading: const Icon(Icons.dns),
                title: Text(label(link, entry.value.indexOf(link)), maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text('${delays[link] ?? '—'} ms'),
                trailing: IconButton(icon: const Icon(Icons.copy), onPressed: () => Clipboard.setData(ClipboardData(text: link))),
                onTap: () => setState(() => selectedConfig = link),
              ),
            for (final link in entry.value.where((e) => hiddenNodes.contains(e)))
              ListTile(title: Text(label(link, 0)), subtitle: const Text('مخفی؛ تست ناموفق'), trailing: TextButton(onPressed: () async { try { final p=V2ray.parseFromURL(link); final d=await v2ray.getServerDelay(config:p.getFullConfiguration()); setState(() { if(d>0){delays[link]=d;hiddenNodes.remove(link);} }); } catch (_) {} }, child: const Text('تست مجدد'))),
          ],
        )),
      const SizedBox(height: 8),
      OutlinedButton.icon(onPressed: addPersonalConfigs, icon: const Icon(Icons.add), label: const Text('افزودن کانفیگ تکی یا گروهی')),
      const SizedBox(height: 18),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(connectionInfo, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: engineReady ? toggleConnection : null,
              icon: Icon(connected ? Icons.stop_circle_outlined : Icons.power_settings_new),
              label: Text(connected ? 'قطع اتصال VPN' : 'اتصال به کانفیگ انتخاب‌شده'),
              style: FilledButton.styleFrom(
                backgroundColor: connected ? Colors.red.shade700 : null,
                minimumSize: const Size.fromHeight(52),
              ),
            ),
            if (selectedConfig != null)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('یک کانفیگ انتخاب شده است', textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.lightBlueAccent, fontSize: 12)),
              ),
          ]),
        ),
      ),
      const SizedBox(height: 18),
      const Text('موتور اتصال Xray/V2Ray برای پروتکل‌های پشتیبانی‌شده فعال شده است. پشتیبانی هر نوع کانفیگ به پروتکل و قابلیت‌های هسته وابسته است.',
        textAlign: TextAlign.center, style: TextStyle(color: Colors.orangeAccent, fontSize: 12)),
      const SizedBox(height: 12),
      Text('نسخه 1.0.0 · Android 7+', textAlign: TextAlign.center, style: TextStyle(color: Colors.white.withOpacity(.4), fontSize: 12)),
    ])),
  );
}
