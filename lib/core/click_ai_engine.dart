import 'dart:math' as math;

/// Local, deterministic decision engine. It does not send server data to a
/// cloud service and never changes VPN settings or connects on its own.
class ClickAiObservation {
  const ClickAiObservation({
    required this.id,
    required this.pingMs,
    required this.stabilityScore,
    required this.jitterMs,
    required this.sampleCount,
    required this.lastTestAt,
    this.downloadMbps,
    this.uploadMbps,
    this.serviceCompatibilityScore,
    this.instagramCompatibilityScore,
    this.sourceQualityPenalty = 0,
  });

  final String id;
  final int pingMs;
  final double stabilityScore;
  final double jitterMs;
  final int sampleCount;
  final DateTime? lastTestAt;
  final double? downloadMbps;
  final double? uploadMbps;
  final double? serviceCompatibilityScore;
  final double? instagramCompatibilityScore;
  final double sourceQualityPenalty;
}

class ClickAiDecision {
  const ClickAiDecision({
    required this.id,
    required this.cost,
    required this.confidence,
    required this.reason,
    required this.eligible,
  });

  final String id;
  final double cost;
  final double confidence;
  final String reason;
  final bool eligible;
}

/// Lightweight on-device adaptive ranking with freshness and confidence
/// penalties. Lower cost is better. Unknown measurements are treated as
/// uncertainty, not as proof that a server is good.
class ClickAiEngine {
  const ClickAiEngine();

  ClickAiDecision evaluate(ClickAiObservation item, {DateTime? now}) {
    final current = now ?? DateTime.now();
    final testedAt = item.lastTestAt;
    final age = testedAt == null
        ? const Duration(days: 3650)
        : current.difference(testedAt);
    final ageHours = age.isNegative ? 0.0 : age.inMinutes / 60.0;
    final freshnessPenalty = ageHours <= 0.25
        ? 0.0
        : ageHours <= 1
            ? 8.0
            : ageHours <= 6
                ? 22.0
                : ageHours <= 24
                    ? 55.0
                    : ageHours <= 72
                        ? 100.0
                        : 150.0;

    final hasPing = item.pingMs > 0;
    final reliabilityPenalty =
        (100 - item.stabilityScore.clamp(0.0, 100.0)) * 2.2;
    final jitterPenalty = math.max(0.0, item.jitterMs) * 0.4;
    final speedPenalty = item.downloadMbps == null
        ? 18.0
        : (18.0 / math.max(0.1, item.downloadMbps!))
            .clamp(0.0, 45.0)
            .toDouble();
    final uploadPenalty = item.uploadMbps == null
        ? 10.0
        : (12.0 / math.max(0.1, item.uploadMbps!))
            .clamp(0.0, 30.0)
            .toDouble();
    final compatibilityPenalty = item.serviceCompatibilityScore == null
        ? 18.0
        : (100 -
                item.serviceCompatibilityScore!.clamp(0.0, 100.0)) *
            0.7;
    final instagramPenalty = item.instagramCompatibilityScore == null
        ? 8.0
        : (100 - item.instagramCompatibilityScore!.clamp(0.0, 100.0)) * 0.45;
    final confidence = ((item.sampleCount.clamp(0, 5) / 5.0) * 55.0 +
            (testedAt == null
                ? 0.0
                : ageHours <= 6
                    ? 35.0
                    : ageHours <= 24
                        ? 25.0
                        : ageHours <= 72
                            ? 12.0
                            : 0.0) +
            (item.serviceCompatibilityScore == null ? 0.0 : 10.0) +
            (item.instagramCompatibilityScore == null ? 0.0 : 10.0))
        .clamp(0.0, 100.0)
        .toDouble();
    final eligible = hasPing && ageHours <= 72 && !age.isNegative;
    final cost = (hasPing
        ? item.pingMs +
            reliabilityPenalty +
            jitterPenalty +
            freshnessPenalty +
            speedPenalty +
            uploadPenalty +
            compatibilityPenalty +
            instagramPenalty +
            math.max(0.0, item.sourceQualityPenalty)
        : double.infinity).toDouble();

    final reason = !hasPing
        ? 'پینگ موفق ثبت نشده'
        : ageHours > 72
            ? 'آزمایش قدیمی است؛ برای تصمیم مطمئن دوباره تست شود'
            : item.instagramCompatibilityScore != null &&
                    item.instagramCompatibilityScore! < 45
                ? 'دسترسی آزمایشی اینستاگرام ضعیف است؛ مسیر جایگزین اولویت دارد'
            : confidence < 35
                ? 'داده کم است؛ رتبه موقت و با اطمینان پایین'
                : item.serviceCompatibilityScore != null &&
                        item.serviceCompatibilityScore! < 50
                    ? 'پینگ مناسب است اما سازگاری سرویس‌ها ضعیف است'
                    : 'ترکیب پینگ، پایداری، تازگی و سرعت مناسب است';

    return ClickAiDecision(
      id: item.id,
      cost: cost,
      confidence: confidence,
      reason: reason,
      eligible: eligible,
    );
  }

  List<ClickAiDecision> rank(
    Iterable<ClickAiObservation> observations, {
    DateTime? now,
  }) {
    final decisions = observations
        .map((item) => evaluate(item, now: now))
        .toList();
    decisions.sort((a, b) {
      if (a.eligible != b.eligible) return a.eligible ? -1 : 1;
      return a.cost.compareTo(b.cost);
    });
    return decisions;
  }

  List<ClickAiDecision> failoverCandidates(
    Iterable<ClickAiObservation> observations, {
    required String? failedId,
    int limit = 3,
    DateTime? now,
  }) {
    return rank(observations, now: now)
        .where((item) => item.eligible && item.id != failedId)
        .take(limit)
        .toList();
  }
}
