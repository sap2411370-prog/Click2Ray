import 'package:flutter/material.dart';
import '../theme/click2ray_theme.dart';

/// Shared visual shell for the two independent smart-configuration tools.
class SmartToolPage extends StatelessWidget {
  const SmartToolPage({
    super.key,
    required this.title,
    required this.subtitle,
    required this.description,
    required this.icon,
    required this.accent,
    required this.busy,
    required this.status,
    required this.actionLabel,
    required this.onRun,
    this.onStop,
    required this.capabilities,
    required this.notice,
  });

  final String title;
  final String subtitle;
  final String description;
  final IconData icon;
  final Color accent;
  final bool busy;
  final String status;
  final String actionLabel;
  final VoidCallback? onRun;
  final VoidCallback? onStop;
  final List<String> capabilities;
  final String notice;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
    children: [
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [accent.withOpacity(.22), const Color(0xFF102536), const Color(0xFF091725)],
          ),
          border: Border.all(color: accent.withOpacity(.38)),
          boxShadow: [BoxShadow(color: accent.withOpacity(.09), blurRadius: 24, offset: const Offset(0, 8))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 54, height: 54,
              decoration: BoxDecoration(
                color: accent.withOpacity(.13),
                borderRadius: BorderRadius.circular(17),
                border: Border.all(color: accent.withOpacity(.35)),
              ),
              child: Icon(icon, color: accent, size: 29),
            ),
            const SizedBox(width: 13),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              Text(subtitle, style: TextStyle(fontSize: 10, color: accent, fontWeight: FontWeight.w800, letterSpacing: .5)),
            ])),
            if (busy) SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2, color: accent)),
          ]),
          const SizedBox(height: 16),
          Text(description, style: const TextStyle(fontSize: 12, color: Colors.white70, height: 1.65)),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: busy ? null : onRun,
              icon: busy
                  ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Icon(icon, size: 19),
              label: Text(busy ? 'در حال اجرا…' : actionLabel, style: const TextStyle(fontWeight: FontWeight.w800)),
              style: FilledButton.styleFrom(
                backgroundColor: accent.withOpacity(.88),
                foregroundColor: const Color(0xFF06131E),
                disabledBackgroundColor: accent.withOpacity(.22),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
              ),
            ),
          ),
          if (busy && onStop != null) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onStop,
                icon: const Icon(Icons.stop_circle_outlined, size: 18),
                label: const Text('توقف عملیات'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.orangeAccent,
                  side: BorderSide(color: Colors.orangeAccent.withOpacity(.45)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ],
        ]),
      ),
      const SizedBox(height: 13),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('قابلیت‌های این بخش', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
            const SizedBox(height: 10),
            for (final item in capabilities)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.check_circle_outline_rounded, size: 17, color: accent),
                  const SizedBox(width: 9),
                  Expanded(child: Text(item, style: const TextStyle(fontSize: 11, color: Colors.white70, height: 1.45))),
                ]),
              ),
          ]),
        ),
      ),
      const SizedBox(height: 13),
      Card(
        color: const Color(0xFF0D2030),
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.monitor_heart_outlined, color: accent, size: 19),
              const SizedBox(width: 8),
              const Text('وضعیت و آخرین گزارش', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
            ]),
            const SizedBox(height: 9),
            if (busy) LinearProgressIndicator(minHeight: 3, color: accent, backgroundColor: Colors.white10),
            if (busy) const SizedBox(height: 9),
            Text(status, style: const TextStyle(fontSize: 11, color: Colors.white70, height: 1.6)),
          ]),
        ),
      ),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: const Color(0xFF102536),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withOpacity(.06)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.info_outline_rounded, color: accent, size: 18),
          const SizedBox(width: 9),
          Expanded(child: Text(notice, style: const TextStyle(fontSize: 10, color: Colors.white60, height: 1.55))),
        ]),
      ),
    ],
  );
}
