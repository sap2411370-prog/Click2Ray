/// Candidate metadata used by the one-tap connection planner.
class QuickConnectCandidate {
  const QuickConnectCandidate({
    required this.id,
    required this.structurallyValid,
    required this.score,
    this.pingMs,
    this.lastTestAt,
    this.lastConnectedAt,
    this.lastProbeSucceeded,
  });

  final String id;
  final bool structurallyValid;
  final double score;
  final int? pingMs;
  final DateTime? lastTestAt;
  final DateTime? lastConnectedAt;
  final bool? lastProbeSucceeded;
}

/// Builds a short, deterministic connection order from local observations.
///
/// A recently successful tunnel is preferred first. Otherwise, fresh
/// successful probes are ranked by the caller's quality score. A user-selected
/// valid profile is retained as a final fallback even when it has no probe
/// history. This planner never performs network requests.
class QuickConnectPlanner {
  const QuickConnectPlanner();

  List<String> rank(
    Iterable<QuickConnectCandidate> candidates, {
    required DateTime now,
    String? lastSuccessfulId,
    String? fallbackId,
    String? failedId,
    int limit = 3,
    Duration preferredSuccessAge = const Duration(hours: 12),
    Duration maxProbeAge = const Duration(hours: 72),
  }) {
    if (limit <= 0) return const <String>[];
    final byId = <String, QuickConnectCandidate>{};
    for (final candidate in candidates) {
      if (candidate.id.isEmpty ||
          !candidate.structurallyValid ||
          candidate.id == failedId) {
        continue;
      }
      byId[candidate.id] = candidate;
    }

    final ordered = <String>[];
    void add(String? id) {
      if (id == null || ordered.length >= limit || !byId.containsKey(id)) return;
      if (!ordered.contains(id)) ordered.add(id);
    }

    final lastSuccess = lastSuccessfulId == null ? null : byId[lastSuccessfulId];
    final successAt = lastSuccess?.lastConnectedAt;
    if (successAt != null) {
      final age = now.difference(successAt);
      final probeAt = lastSuccess?.lastTestAt;
      final failedAfterSuccess = lastSuccess != null &&
          (lastSuccess.lastProbeSucceeded == false ||
              (lastSuccess.pingMs ?? 0) <= 0) &&
          probeAt != null &&
          probeAt.isAfter(successAt);
      if (!failedAfterSuccess && !age.isNegative && age <= preferredSuccessAge) {
        add(lastSuccessfulId);
      }
    }

    final measured = byId.values.where((candidate) {
      final testedAt = candidate.lastTestAt;
      if ((candidate.pingMs ?? 0) <= 0 ||
          candidate.lastProbeSucceeded == false || testedAt == null) return false;
      final age = now.difference(testedAt);
      return !age.isNegative && age <= maxProbeAge;
    }).toList()
      ..sort((a, b) {
        final score = a.score.compareTo(b.score);
        if (score != 0) return score;
        return (a.pingMs ?? 1 << 30).compareTo(b.pingMs ?? 1 << 30);
      });
    for (final candidate in measured) {
      add(candidate.id);
      if (ordered.length >= limit) break;
    }

    // Preserve explicit user intent as the final safe fallback. Do not
    // randomly try every unmeasured public profile on a one-tap action.
    add(fallbackId);
    return List<String>.unmodifiable(ordered);
  }
}
