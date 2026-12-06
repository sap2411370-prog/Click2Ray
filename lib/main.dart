import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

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
  bool loading = false;
  String info = 'برای دریافت سرورها، اشتراک‌ها را به‌روزرسانی کنید';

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
  }

  int get totalNodes => nodesByFeed.values.fold<int>(0, (sum, list) => sum + list.length);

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
        const SizedBox(height: 8),
        if (nodesByFeed.isEmpty) const Text('هنوز سروری دریافت نشده')
        else for (final feed in feeds)
          Builder(builder: (context) {
            final name = feed['name']!;
            final list = nodesByFeed[name] ?? const <String>[];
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
                      leading: CircleAvatar(
                        radius: 14,
                        child: Text('${i + 1}', style: const TextStyle(fontSize: 11)),
                      ),
                      title: Text(label(list[i], i), maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(list[i].split('://').first.toUpperCase()),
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
      const SizedBox(height: 18),
      const Text('توجه: این بیلد اولیه فقط دریافت اشتراک و نمایش کانفیگ‌ها را انجام می‌دهد. اتصال VPN و موتور sing-box هنوز به برنامه متصل نشده‌اند.',
        textAlign: TextAlign.center, style: TextStyle(color: Colors.orangeAccent, fontSize: 12)),
      const SizedBox(height: 12),
      Text('نسخه 1.0.0 · Android 7+', textAlign: TextAlign.center, style: TextStyle(color: Colors.white.withOpacity(.4), fontSize: 12)),
    ])),
  );
}
