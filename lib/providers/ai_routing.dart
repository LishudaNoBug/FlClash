import 'dart:async';

import 'package:collection/collection.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/core.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/ui/ui.dart' show BannerLevel;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'action.dart';
import 'ai_dual_track_prefs.dart';
import 'ai_live_telemetry.dart';
import 'app.dart';
import 'config.dart';
import 'core.dart';
import 'profile_preview.dart';
import 'proxy_group_prefs.dart';
import 'state.dart';

const aiPurityTieBreakThresholdMs = 35.0;
const aiStickyMaxHealthyDelayMs = 450.0;
const aiStickySevereDelayMs = 500.0;
const aiStickyFastCandidateMs = 300.0;
const aiStickySwitchDeltaMs = 150.0;
const aiStickyMaxHealthyLossPct = 30;
const aiStickyMaxHealthyJitterMs = 200;
const aiDefaultPurityTieBreakScore = 60;
const aiRoutingSettleDuration = Duration(milliseconds: 250);
const aiPatrolDefaultInterval = Duration(minutes: 10);
const aiPatrolDefaultCooldown = Duration(minutes: 30);
const aiPatrolRecheckDelay = Duration(seconds: 6);
const aiLiveTrafficMinNewConnDownloadBytes = 512;
const aiSwitchPopupDefaultTimeoutMs = 20000;

/// 5-minute sliding ring-buffer + PeakEWMA passive health tracker inspired by
/// `gpt-load` (orthogonal failure bucketing + immediate recovery on success)
/// and `Helicone` (PeakEWMA latency sensitivity with fail-open staleness).
class AiPassiveHealthTracker {
  static const int bucketCount = 5;
  static const Duration bucketWidth = Duration(minutes: 1);
  static const Duration stalenessThreshold = Duration(minutes: 10);
  static const double _ewmaDecaySeconds = 120.0;

  final Map<String, _PassiveNodeWindow> _windows = {};

  static String _key(AiRoutingTrack track, String proxyName) =>
      '${track.name}\x00$proxyName';

  void recordSuccess(
    AiRoutingTrack track,
    String proxyName, {
    int? delayMs,
    DateTime? now,
  }) {
    final ts = now ?? DateTime.now();
    final win = _windows.putIfAbsent(
      _key(track, proxyName),
      () => _PassiveNodeWindow(ts),
    );
    win.advance(ts);
    win.currentBucket.successes++;
    win.consecutiveFailures = 0;
    if (delayMs != null && delayMs > 0) {
      win.observeLatency(delayMs.toDouble(), ts);
    }
    win.lastUpdated = ts;
  }

  /// Records a transport/probe failure. Client-initiated cancellations are
  /// ignored so user aborts never pollute proxy node health scores.
  void recordFailure(
    AiRoutingTrack track,
    String proxyName, {
    bool isClientCancel = false,
    DateTime? now,
  }) {
    if (isClientCancel) {
      return;
    }
    final ts = now ?? DateTime.now();
    final win = _windows.putIfAbsent(
      _key(track, proxyName),
      () => _PassiveNodeWindow(ts),
    );
    win.advance(ts);
    win.currentBucket.failures++;
    win.consecutiveFailures++;
    win.lastUpdated = ts;
  }

  /// Returns an additive latency penalty in ms for unstable/failing nodes.
  /// Automatically decays to 0 once buckets age out (fail-open staleness).
  double penaltyMs(AiRoutingTrack track, String proxyName, {DateTime? now}) {
    final win = _windows[_key(track, proxyName)];
    if (win == null) return 0.0;
    final ts = now ?? DateTime.now();
    if (ts.difference(win.lastUpdated) > stalenessThreshold) {
      return 0.0;
    }
    win.advance(ts);
    var failures = 0;
    var successes = 0;
    for (final bucket in win.buckets) {
      failures += bucket.failures;
      successes += bucket.successes;
    }
    var penalty = 0.0;
    if (failures > 0) {
      final total = failures + successes;
      final failRate = total > 0 ? failures / total : 1.0;
      penalty += failRate * 320.0 + win.consecutiveFailures * 90.0;
    }
    // PeakEWMA spike excess above baseline (400ms) adds smooth penalty.
    final peak = win.decayedPeakEwmaMs(ts);
    if (peak > 400.0) {
      penalty += (peak - 400.0) * 0.35;
    }
    return penalty;
  }

  void clear() => _windows.clear();
}

class _PassiveBucket {
  int successes = 0;
  int failures = 0;

  void reset() {
    successes = 0;
    failures = 0;
  }
}

class _PassiveNodeWindow {
  _PassiveNodeWindow(DateTime now)
    : lastUpdated = now,
      _bucketEpochMinute = now.millisecondsSinceEpoch ~/ 60000,
      buckets = List.generate(
        AiPassiveHealthTracker.bucketCount,
        (_) => _PassiveBucket(),
      );

  final List<_PassiveBucket> buckets;
  DateTime lastUpdated;
  int _bucketEpochMinute;
  int _cursor = 0;
  int consecutiveFailures = 0;
  double _peakEwmaMs = 0.0;
  DateTime? _peakUpdatedAt;

  _PassiveBucket get currentBucket => buckets[_cursor];

  void advance(DateTime now) {
    final minute = now.millisecondsSinceEpoch ~/ 60000;
    final delta = minute - _bucketEpochMinute;
    if (delta <= 0) return;
    if (delta >= buckets.length) {
      for (final bucket in buckets) {
        bucket.reset();
      }
      _cursor = 0;
    } else {
      for (var i = 0; i < delta; i++) {
        _cursor = (_cursor + 1) % buckets.length;
        buckets[_cursor].reset();
      }
    }
    _bucketEpochMinute = minute;
  }

  void observeLatency(double rttMs, DateTime now) {
    final decayed = decayedPeakEwmaMs(now);
    // PeakEWMA: jump immediately on latency spikes, smooth decay on recovery.
    _peakEwmaMs = rttMs >= decayed ? rttMs : (decayed * 0.7 + rttMs * 0.3);
    _peakUpdatedAt = now;
  }

  double decayedPeakEwmaMs(DateTime now) {
    final prevAt = _peakUpdatedAt;
    if (prevAt == null || _peakEwmaMs <= 0) return 0.0;
    final dtSec = now.difference(prevAt).inMilliseconds / 1000.0;
    if (dtSec <= 0) return _peakEwmaMs;
    // Linear-safe approximation bounded in [0, 1] without importing dart:math.
    final decay =
        1.0 / (1.0 + dtSec / AiPassiveHealthTracker._ewmaDecaySeconds);
    return _peakEwmaMs * decay;
  }
}

@immutable
class AiConnectionSample {
  const AiConnectionSample({
    required this.id,
    required this.chains,
    required this.download,
  });

  final String id;
  final List<String> chains;
  final int download;
}

typedef AiActiveConnectionsReader = Future<List<AiConnectionSample>> Function();

List<AiConnectionSample> _sampleAiTrackConnections(
  List<TrackerInfo> connections,
) {
  final samples = <AiConnectionSample>[];
  for (final conn in connections) {
    if (conn.chains.any(aiDualTrackGroupNames.contains)) {
      samples.add(
        AiConnectionSample(
          id: conn.id,
          chains: List<String>.unmodifiable(conn.chains),
          download: conn.download,
        ),
      );
    }
  }
  return samples;
}

/// Returns `true` when real response traffic flowed through `(groupName,
/// proxyName)` between [before] and [after]: either an existing connection
/// received additional download bytes, or a newly opened connection received at
/// least [minNewConnDownloadBytes] bytes. Stale dead sockets with flat download
/// counters return `false`.
bool hasActiveAiTrackDownloadTraffic({
  required List<AiConnectionSample> before,
  required List<AiConnectionSample> after,
  required String groupName,
  required String proxyName,
  int minNewConnDownloadBytes = aiLiveTrafficMinNewConnDownloadBytes,
}) {
  final prevById = <String, int>{};
  for (final sample in before) {
    if (sample.chains.contains(groupName) &&
        sample.chains.contains(proxyName)) {
      prevById[sample.id] = sample.download;
    }
  }
  for (final sample in after) {
    if (!sample.chains.contains(groupName) ||
        !sample.chains.contains(proxyName)) {
      continue;
    }
    final prevDownload = prevById[sample.id];
    if (prevDownload != null) {
      if (sample.download > prevDownload) {
        return true;
      }
    } else if (sample.download >= minNewConnDownloadBytes) {
      return true;
    }
  }
  return false;
}

enum AiRoutingTrack { antigravity, gemini, openAi }

String aiGroupNameForTrack(AiRoutingTrack track) {
  return switch (track) {
    AiRoutingTrack.antigravity => aiAntigravityGroupName,
    AiRoutingTrack.gemini => aiGeminiGroupName,
    AiRoutingTrack.openAi => aiOpenAiGroupName,
  };
}

AiRoutingTrack? aiTrackForGroupName(String groupName) {
  return switch (groupName) {
    aiAntigravityGroupName => AiRoutingTrack.antigravity,
    aiGeminiGroupName => AiRoutingTrack.gemini,
    aiOpenAiGroupName => AiRoutingTrack.openAi,
    _ => null,
  };
}

enum AiSwitchSeverity { degraded, unavailable }

enum AiSwitchReason {
  noCandidates,
  keptSticky,
  keptManual,
  alreadyOptimal,
  initialLock,
  currentUnavailable,
  delayDegraded,
  forcedReoptimize,
}

@immutable
class AiTrackCandidate {
  const AiTrackCandidate({
    required this.proxyName,
    required this.delayMs,
    this.purityScore,
    this.isDualGreen = false,
  });

  final String proxyName;
  final double delayMs;
  final int? purityScore;
  final bool isDualGreen;
}

@immutable
class AiTrackDecision {
  const AiTrackDecision({
    required this.targetProxyName,
    required this.shouldSwitch,
    required this.reason,
    this.targetDelayMs,
    this.clearManual = false,
  });

  final String? targetProxyName;
  final bool shouldSwitch;
  final AiSwitchReason reason;
  final int? targetDelayMs;
  final bool clearManual;
}

@immutable
class AiTrackLock {
  const AiTrackLock({
    this.proxyName,
    this.delayMs,
    this.isManual = false,
    this.isLeafLocked = false,
  });

  final String? proxyName;
  final int? delayMs;
  final bool isManual;
  final bool isLeafLocked;

  AiTrackLock copyWith({
    String? proxyName,
    bool clearProxyName = false,
    int? delayMs,
    bool clearDelayMs = false,
    bool? isManual,
    bool? isLeafLocked,
  }) {
    return AiTrackLock(
      proxyName: clearProxyName ? null : (proxyName ?? this.proxyName),
      delayMs: clearDelayMs ? null : (delayMs ?? this.delayMs),
      isManual: isManual ?? this.isManual,
      isLeafLocked: isLeafLocked ?? this.isLeafLocked,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AiTrackLock &&
            other.proxyName == proxyName &&
            other.delayMs == delayMs &&
            other.isManual == isManual &&
            other.isLeafLocked == isLeafLocked;
  }

  @override
  int get hashCode => Object.hash(proxyName, delayMs, isManual, isLeafLocked);
}

@immutable
class AiSwitchSuggestion {
  const AiSwitchSuggestion({
    required this.id,
    required this.track,
    required this.groupName,
    required this.currentProxyName,
    required this.suggestedProxyName,
    required this.suggestedDelayMs,
    required this.severity,
    required this.createdAt,
    this.currentDelayMs,
    this.showInAppBanner = true,
  });

  final String id;
  final AiRoutingTrack track;
  final String groupName;
  final String currentProxyName;
  final int? currentDelayMs;
  final String suggestedProxyName;
  final int suggestedDelayMs;
  final AiSwitchSeverity severity;
  final DateTime createdAt;
  final bool showInAppBanner;

  AiSwitchSuggestion copyWith({bool? showInAppBanner}) {
    return AiSwitchSuggestion(
      id: id,
      track: track,
      groupName: groupName,
      currentProxyName: currentProxyName,
      currentDelayMs: currentDelayMs,
      suggestedProxyName: suggestedProxyName,
      suggestedDelayMs: suggestedDelayMs,
      severity: severity,
      createdAt: createdAt,
      showInAppBanner: showInAppBanner ?? this.showInAppBanner,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AiSwitchSuggestion &&
            other.id == id &&
            other.track == track &&
            other.groupName == groupName &&
            other.currentProxyName == currentProxyName &&
            other.currentDelayMs == currentDelayMs &&
            other.suggestedProxyName == suggestedProxyName &&
            other.suggestedDelayMs == suggestedDelayMs &&
            other.severity == severity &&
            other.createdAt == createdAt &&
            other.showInAppBanner == showInAppBanner;
  }

  @override
  int get hashCode => Object.hash(
    id,
    track,
    groupName,
    currentProxyName,
    currentDelayMs,
    suggestedProxyName,
    suggestedDelayMs,
    severity,
    createdAt,
    showInAppBanner,
  );
}

@immutable
class AiRoutingState {
  const AiRoutingState({
    this.antigravity = const AiTrackLock(),
    this.gemini = const AiTrackLock(),
    this.openAi = const AiTrackLock(),
    this.isEvaluating = false,
    this.pendingSuggestion,
  });

  final AiTrackLock antigravity;
  final AiTrackLock gemini;
  final AiTrackLock openAi;
  final bool isEvaluating;
  final AiSwitchSuggestion? pendingSuggestion;

  AiTrackLock lockFor(AiRoutingTrack track) {
    return switch (track) {
      AiRoutingTrack.antigravity => antigravity,
      AiRoutingTrack.gemini => gemini,
      AiRoutingTrack.openAi => openAi,
    };
  }

  AiRoutingState copyWith({
    AiTrackLock? antigravity,
    AiTrackLock? gemini,
    AiTrackLock? openAi,
    bool? isEvaluating,
    AiSwitchSuggestion? pendingSuggestion,
    bool clearPendingSuggestion = false,
  }) {
    return AiRoutingState(
      antigravity: antigravity ?? this.antigravity,
      gemini: gemini ?? this.gemini,
      openAi: openAi ?? this.openAi,
      isEvaluating: isEvaluating ?? this.isEvaluating,
      pendingSuggestion: clearPendingSuggestion
          ? null
          : (pendingSuggestion ?? this.pendingSuggestion),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AiRoutingState &&
            other.antigravity == antigravity &&
            other.gemini == gemini &&
            other.openAi == openAi &&
            other.isEvaluating == isEvaluating &&
            other.pendingSuggestion == pendingSuggestion;
  }

  @override
  int get hashCode =>
      Object.hash(antigravity, gemini, openAi, isEvaluating, pendingSuggestion);
}

class _SuggestionCooldown {
  const _SuggestionCooldown({
    required this.currentProxyName,
    required this.severity,
    required this.dismissedAt,
  });

  final String currentProxyName;
  final AiSwitchSeverity severity;
  final DateTime dismissedAt;
}

int? lookupNormalDelayMs({
  required String proxyName,
  required DelayMap delayMap,
  String? groupTestUrl,
  String? defaultTestUrl,
}) {
  if (groupTestUrl != null && groupTestUrl.isNotEmpty) {
    final hit = delayMap[groupTestUrl]?[proxyName];
    if (hit != null) return hit;
  }
  if (defaultTestUrl != null && defaultTestUrl.isNotEmpty) {
    final hit = delayMap[defaultTestUrl]?[proxyName];
    if (hit != null) return hit;
  }
  for (final bucket in delayMap.values) {
    final hit = bucket[proxyName];
    if (hit != null) return hit;
  }
  return null;
}

bool isNormalDelayTimedOut(int? normalDelay) =>
    normalDelay != null && normalDelay <= 0;

/// Strict per-group filter for AI dual-track candidate selection. Name search
/// is intentionally excluded so ephemeral display search never constrains AI
/// routing.
List<String> filterLeafCandidatesForGroup({
  required Group group,
  required List<Group> allGroups,
  required ProxyFilter filter,
  required Map<String, ProxyPurity> purityMap,
  required DelayMap delayMap,
  String? groupTestUrl,
  String? defaultTestUrl,
  bool includeAiFlags = true,
}) {
  final effectiveFilter = includeAiFlags
      ? filter
      : ProxyFilter(
          hideTimeout: filter.hideTimeout,
          countries: filter.countries,
        );
  final result = <String>[];
  for (final proxy in group.all) {
    if (!isLeafProxy(proxy, allGroups)) {
      continue;
    }
    if (effectiveFilter.isActive) {
      if (!proxyMatchesFilter(
        proxy,
        searchQuery: SearchQuery(''),
        filter: effectiveFilter,
        purityMap: purityMap,
      )) {
        continue;
      }
      if (effectiveFilter.hideTimeout) {
        final normalDelay = lookupNormalDelayMs(
          proxyName: proxy.name,
          delayMap: delayMap,
          groupTestUrl: groupTestUrl,
          defaultTestUrl: defaultTestUrl,
        );
        if (isNormalDelayTimedOut(normalDelay)) {
          continue;
        }
      }
    }
    result.add(proxy.name);
  }
  return result;
}

double? computeAntigravityTrackDelayMs(ProxyPurity purity) {
  return purity.agEffectiveMs ??
      ((purity.agDelayMs != null && purity.agDelayMs! > 0)
          ? purity.agDelayMs!.toDouble()
          : null);
}

double? computeGeminiTrackDelayMs(ProxyPurity purity) {
  return purity.gmEffectiveMs ??
      ((purity.gmDelayMs != null && purity.gmDelayMs! > 0)
          ? purity.gmDelayMs!.toDouble()
          : null);
}

double? computeOpenAiTrackDelayMs(ProxyPurity purity) {
  return purity.cxEffectiveMs ??
      ((purity.cxDelayMs != null && purity.cxDelayMs! > 0)
          ? purity.cxDelayMs!.toDouble()
          : null);
}

List<AiTrackCandidate> _sortAiTrackCandidates(
  List<AiTrackCandidate> candidates,
) {
  if (candidates.length <= 1) {
    return List<AiTrackCandidate>.unmodifiable(candidates);
  }
  final sorted = List<AiTrackCandidate>.of(candidates)
    ..sort((a, b) {
      final byDelay = a.delayMs.compareTo(b.delayMs);
      if (byDelay != 0) return byDelay;
      final scoreA = a.purityScore ?? aiDefaultPurityTieBreakScore;
      final scoreB = b.purityScore ?? aiDefaultPurityTieBreakScore;
      final byScore = scoreB.compareTo(scoreA);
      if (byScore != 0) return byScore;
      return a.proxyName.compareTo(b.proxyName);
    });

  // Within 35ms of the fastest candidate, prefer higher cached IP purity score
  // without breaking comparator transitivity.
  final minDelay = sorted.first.delayMs;
  final nearBest = <AiTrackCandidate>[];
  final rest = <AiTrackCandidate>[];
  for (final candidate in sorted) {
    if ((candidate.delayMs - minDelay) <= aiPurityTieBreakThresholdMs) {
      nearBest.add(candidate);
    } else {
      rest.add(candidate);
    }
  }
  nearBest.sort((a, b) {
    final scoreA = a.purityScore ?? aiDefaultPurityTieBreakScore;
    final scoreB = b.purityScore ?? aiDefaultPurityTieBreakScore;
    final byScore = scoreB.compareTo(scoreA);
    if (byScore != 0) return byScore;
    final byDelay = a.delayMs.compareTo(b.delayMs);
    if (byDelay != 0) return byDelay;
    return a.proxyName.compareTo(b.proxyName);
  });
  return List<AiTrackCandidate>.unmodifiable([...nearBest, ...rest]);
}

/// Ranks `AI-Antigravity` candidates where `isAgUsable` is true, sorted by
/// stability-adjusted `agEffectiveMs` (+ passive penalty) ascending with
/// `<= 35ms` cached purity tie-break.
List<AiTrackCandidate> rankAiAntigravityCandidates({
  required Iterable<String> candidateNames,
  required Map<String, ProxyPurity> purityMap,
  required DelayMap delayMap,
  String? groupTestUrl,
  String? defaultTestUrl,
  AiPassiveHealthTracker? passiveHealth,
  AiTelemetrySnapshot? liveTelemetry,
  DateTime? now,
}) {
  final eligible = <AiTrackCandidate>[];

  for (final name in candidateNames) {
    final purity = purityMap[name];
    if (purity == null || !purity.isAgUsable) {
      continue;
    }
    final normalDelay = lookupNormalDelayMs(
      proxyName: name,
      delayMap: delayMap,
      groupTestUrl: groupTestUrl,
      defaultTestUrl: defaultTestUrl,
    );
    if (isNormalDelayTimedOut(normalDelay)) {
      continue;
    }
    final baseDelayMs = computeAntigravityTrackDelayMs(purity);
    if (baseDelayMs == null || baseDelayMs <= 0) {
      continue;
    }
    final passivePenalty =
        passiveHealth?.penaltyMs(AiRoutingTrack.antigravity, name, now: now) ??
        0.0;
    final livePenalty =
        liveTelemetry
            ?.lookup(AiRoutingTrack.antigravity.name, name)
            ?.livePenaltyMs ??
        0.0;
    eligible.add(
      AiTrackCandidate(
        proxyName: name,
        delayMs: baseDelayMs + passivePenalty + livePenalty,
        purityScore: purity.score,
      ),
    );
  }

  return _sortAiTrackCandidates(eligible);
}

/// Ranks `AI-Gemini` candidates where `isGmUsable` is true, sorted by
/// stability-adjusted `gmEffectiveMs` (+ passive/live penalty) ascending with
/// `<= 35ms` cached purity tie-break.
List<AiTrackCandidate> rankAiGeminiCandidates({
  required Iterable<String> candidateNames,
  required Map<String, ProxyPurity> purityMap,
  required DelayMap delayMap,
  String? groupTestUrl,
  String? defaultTestUrl,
  AiPassiveHealthTracker? passiveHealth,
  AiTelemetrySnapshot? liveTelemetry,
  DateTime? now,
}) {
  final eligible = <AiTrackCandidate>[];

  for (final name in candidateNames) {
    final purity = purityMap[name];
    if (purity == null || !purity.isGmUsable) {
      continue;
    }
    final normalDelay = lookupNormalDelayMs(
      proxyName: name,
      delayMap: delayMap,
      groupTestUrl: groupTestUrl,
      defaultTestUrl: defaultTestUrl,
    );
    if (isNormalDelayTimedOut(normalDelay)) {
      continue;
    }
    final baseDelayMs = computeGeminiTrackDelayMs(purity);
    if (baseDelayMs == null || baseDelayMs <= 0) {
      continue;
    }
    final passivePenalty =
        passiveHealth?.penaltyMs(AiRoutingTrack.gemini, name, now: now) ?? 0.0;
    final livePenalty =
        liveTelemetry
            ?.lookup(AiRoutingTrack.gemini.name, name)
            ?.livePenaltyMs ??
        0.0;
    eligible.add(
      AiTrackCandidate(
        proxyName: name,
        delayMs: baseDelayMs + passivePenalty + livePenalty,
        purityScore: purity.score,
      ),
    );
  }

  return _sortAiTrackCandidates(eligible);
}

/// Ranks `AI-OpenAI` candidates where `cxAvailable == true`, sorted by
/// stability-adjusted `cxEffectiveMs` (+ passive/live penalty) ascending with
/// `<= 35ms` cached purity tie-break.
List<AiTrackCandidate> rankAiOpenAiCandidates({
  required Iterable<String> candidateNames,
  required Map<String, ProxyPurity> purityMap,
  required DelayMap delayMap,
  String? groupTestUrl,
  String? defaultTestUrl,
  AiPassiveHealthTracker? passiveHealth,
  AiTelemetrySnapshot? liveTelemetry,
  DateTime? now,
}) {
  final eligible = <AiTrackCandidate>[];

  for (final name in candidateNames) {
    final purity = purityMap[name];
    if (purity == null || !purity.isCxUsable) {
      continue;
    }
    final normalDelay = lookupNormalDelayMs(
      proxyName: name,
      delayMap: delayMap,
      groupTestUrl: groupTestUrl,
      defaultTestUrl: defaultTestUrl,
    );
    if (isNormalDelayTimedOut(normalDelay)) {
      continue;
    }
    final baseDelayMs = computeOpenAiTrackDelayMs(purity);
    if (baseDelayMs == null || baseDelayMs <= 0) {
      continue;
    }
    final passivePenalty =
        passiveHealth?.penaltyMs(AiRoutingTrack.openAi, name, now: now) ?? 0.0;
    final livePenalty =
        liveTelemetry
            ?.lookup(AiRoutingTrack.openAi.name, name)
            ?.livePenaltyMs ??
        0.0;
    eligible.add(
      AiTrackCandidate(
        proxyName: name,
        delayMs: baseDelayMs + passivePenalty + livePenalty,
        purityScore: purity.score,
      ),
    );
  }

  return _sortAiTrackCandidates(eligible);
}

int? _displayDelayForTrack({
  required AiRoutingTrack track,
  required ProxyPurity? purity,
  AiTrackCandidate? matchedCandidate,
}) {
  if (matchedCandidate != null) {
    return matchedCandidate.delayMs.round();
  }
  if (purity == null) return null;
  final raw = switch (track) {
    AiRoutingTrack.antigravity => computeAntigravityTrackDelayMs(purity),
    AiRoutingTrack.gemini => computeGeminiTrackDelayMs(purity),
    AiRoutingTrack.openAi => computeOpenAiTrackDelayMs(purity),
  };
  return raw?.round();
}

/// Assesses AI health of a currently locked leaf proxy. Normal URLTest
/// timeouts are intentionally ignored so transient generic speedtest failures
/// never trigger false AI unavailability alerts. Returns `null` when healthy.
AiSwitchSeverity? assessLockedTrackHealth({
  required AiRoutingTrack track,
  required String proxyName,
  required Map<String, ProxyPurity> purityMap,
}) {
  final purity = purityMap[proxyName];
  if (purity == null || !purity.hasAiProbeData) {
    return AiSwitchSeverity.unavailable;
  }
  final usable = switch (track) {
    AiRoutingTrack.antigravity => purity.isAgUsable,
    AiRoutingTrack.gemini => purity.isGmUsable,
    AiRoutingTrack.openAi => purity.isCxUsable,
  };
  if (!usable) {
    return AiSwitchSeverity.unavailable;
  }
  final delayMs = switch (track) {
    AiRoutingTrack.antigravity => computeAntigravityTrackDelayMs(purity),
    AiRoutingTrack.gemini => computeGeminiTrackDelayMs(purity),
    AiRoutingTrack.openAi => computeOpenAiTrackDelayMs(purity),
  };
  if (delayMs == null || delayMs <= 0) {
    return AiSwitchSeverity.unavailable;
  }
  final lossPct = switch (track) {
    AiRoutingTrack.antigravity => purity.agLossPct ?? 0,
    AiRoutingTrack.gemini => purity.gmLossPct ?? 0,
    AiRoutingTrack.openAi => purity.cxLossPct ?? 0,
  };
  final jitterMs = switch (track) {
    AiRoutingTrack.antigravity => purity.agJitterMs ?? 0,
    AiRoutingTrack.gemini => purity.gmJitterMs ?? 0,
    AiRoutingTrack.openAi => purity.cxJitterMs ?? 0,
  };
  final protocolOrRiskDegraded = switch (track) {
    AiRoutingTrack.antigravity => purity.googleStackSplit,
    AiRoutingTrack.gemini => purity.googleStackSplit,
    AiRoutingTrack.openAi => purity.cxWarp || purity.cxWsOk == false,
  };
  if (delayMs > aiStickySevereDelayMs ||
      lossPct >= aiStickyMaxHealthyLossPct ||
      jitterMs >= aiStickyMaxHealthyJitterMs ||
      protocolOrRiskDegraded) {
    return AiSwitchSeverity.degraded;
  }
  return null;
}

/// High-tolerance sticky routing evaluator for a single AI track.
AiTrackDecision decideStickyAiTrack({
  required AiRoutingTrack track,
  required List<AiTrackCandidate> rankedCandidates,
  required Set<String> availableLeafNames,
  Set<String>? allMemberNames,
  required Map<String, ProxyPurity> purityMap,
  required DelayMap delayMap,
  String? groupTestUrl,
  String? defaultTestUrl,
  String? currentProxyName,
  bool isManual = false,
  bool force = false,
}) {
  final current = currentProxyName?.trim();
  final hasCurrent = current != null && current.isNotEmpty;
  final members = allMemberNames ?? availableLeafNames;

  if (rankedCandidates.isEmpty) {
    return AiTrackDecision(
      targetProxyName: hasCurrent ? current : null,
      shouldSwitch: false,
      reason: AiSwitchReason.noCandidates,
      targetDelayMs: hasCurrent
          ? _displayDelayForTrack(track: track, purity: purityMap[current])
          : null,
    );
  }

  final best = rankedCandidates.first;
  if (force) {
    return AiTrackDecision(
      targetProxyName: best.proxyName,
      shouldSwitch: best.proxyName != current,
      reason: best.proxyName == current
          ? AiSwitchReason.alreadyOptimal
          : AiSwitchReason.forcedReoptimize,
      targetDelayMs: best.delayMs.round(),
      clearManual: true,
    );
  }

  if (!hasCurrent) {
    return AiTrackDecision(
      targetProxyName: best.proxyName,
      shouldSwitch: true,
      reason: AiSwitchReason.initialLock,
      targetDelayMs: best.delayMs.round(),
    );
  }

  final candidateByName = {
    for (final candidate in rankedCandidates) candidate.proxyName: candidate,
  };
  final currentCandidate = candidateByName[current];

  if (isManual) {
    final stillInGroup = members.contains(current);
    final isLeaf = availableLeafNames.contains(current);
    var manualInvalid = !stillInGroup;
    if (!manualInvalid && isLeaf) {
      final purity = purityMap[current];
      if (purity != null && purity.hasAiProbeData) {
        manualInvalid = switch (track) {
          AiRoutingTrack.antigravity => !purity.isAgUsable,
          AiRoutingTrack.gemini => !purity.isGmUsable,
          AiRoutingTrack.openAi => !purity.isCxUsable,
        };
      }
    }
    if (!manualInvalid) {
      return AiTrackDecision(
        targetProxyName: current,
        shouldSwitch: false,
        reason: AiSwitchReason.keptManual,
        targetDelayMs: _displayDelayForTrack(
          track: track,
          purity: purityMap[current],
          matchedCandidate: currentCandidate,
        ),
      );
    }
    return AiTrackDecision(
      targetProxyName: best.proxyName,
      shouldSwitch: true,
      reason: AiSwitchReason.currentUnavailable,
      targetDelayMs: best.delayMs.round(),
      clearManual: true,
    );
  }

  // Not locked onto a concrete leaf proxy yet (e.g. cold-start main-group fallback).
  if (!availableLeafNames.contains(current)) {
    return AiTrackDecision(
      targetProxyName: best.proxyName,
      shouldSwitch: true,
      reason: AiSwitchReason.initialLock,
      targetDelayMs: best.delayMs.round(),
    );
  }

  // If current leaf proxy is outside the user's current filter (not in
  // rankedCandidates), only treat it as unavailable when it actually fails
  // health check; otherwise stay put until the user clicks reoptimize.
  if (currentCandidate == null) {
    final health = assessLockedTrackHealth(
      track: track,
      proxyName: current,
      purityMap: purityMap,
    );
    if (health == AiSwitchSeverity.unavailable) {
      return AiTrackDecision(
        targetProxyName: best.proxyName,
        shouldSwitch: true,
        reason: AiSwitchReason.currentUnavailable,
        targetDelayMs: best.delayMs.round(),
      );
    }
    if (health == AiSwitchSeverity.degraded) {
      final currentDelay = _displayDelayForTrack(
        track: track,
        purity: purityMap[current],
      );
      if (currentDelay != null &&
          (currentDelay - best.delayMs >= aiStickySwitchDeltaMs ||
              best.delayMs < aiStickyFastCandidateMs)) {
        return AiTrackDecision(
          targetProxyName: best.proxyName,
          shouldSwitch: true,
          reason: AiSwitchReason.delayDegraded,
          targetDelayMs: best.delayMs.round(),
        );
      }
    }
    return AiTrackDecision(
      targetProxyName: current,
      shouldSwitch: false,
      reason: AiSwitchReason.keptSticky,
      targetDelayMs: _displayDelayForTrack(
        track: track,
        purity: purityMap[current],
      ),
    );
  }

  if (currentCandidate.proxyName == best.proxyName) {
    return AiTrackDecision(
      targetProxyName: current,
      shouldSwitch: false,
      reason: AiSwitchReason.alreadyOptimal,
      targetDelayMs: currentCandidate.delayMs.round(),
    );
  }

  final currentDelay = currentCandidate.delayMs;
  final bestDelay = best.delayMs;
  final delta = currentDelay - bestDelay;

  if (currentDelay <= aiStickyMaxHealthyDelayMs &&
      delta < aiStickySwitchDeltaMs) {
    return AiTrackDecision(
      targetProxyName: current,
      shouldSwitch: false,
      reason: AiSwitchReason.keptSticky,
      targetDelayMs: currentDelay.round(),
    );
  }

  final degraded =
      delta >= aiStickySwitchDeltaMs ||
      (currentDelay > aiStickySevereDelayMs &&
          bestDelay < aiStickyFastCandidateMs);
  if (degraded) {
    return AiTrackDecision(
      targetProxyName: best.proxyName,
      shouldSwitch: true,
      reason: AiSwitchReason.delayDegraded,
      targetDelayMs: bestDelay.round(),
    );
  }

  return AiTrackDecision(
    targetProxyName: current,
    shouldSwitch: false,
    reason: AiSwitchReason.keptSticky,
    targetDelayMs: currentDelay.round(),
  );
}

final aiRoutingSettleDurationProvider = Provider<Duration>(
  (ref) => aiRoutingSettleDuration,
);

final aiPatrolIntervalProvider = Provider<Duration>(
  (ref) => aiPatrolDefaultInterval,
);

final aiPatrolCooldownProvider = Provider<Duration>(
  (ref) => aiPatrolDefaultCooldown,
);

final aiPatrolRecheckDelayProvider = Provider<Duration>(
  (ref) => aiPatrolRecheckDelay,
);

final aiActiveConnectionsReaderProvider = Provider<AiActiveConnectionsReader?>(
  (ref) => null,
);

final aiPatrolEnabledPlatformProvider = Provider<bool>(
  (ref) => system.isWindows,
);

final aiSwitchPopupPortProvider = Provider<AiSwitchPopupPort>(
  (ref) => defaultAiSwitchPopupPort,
);

final aiClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

class AiRoutingController extends Notifier<AiRoutingState> {
  CoreController get _core => ref.read(coreHandlerProvider);

  Timer? _settleTimer;
  Timer? _patrolTimer;
  bool _pendingEvaluation = false;
  bool _forceOnNextEvaluation = false;
  bool _evaluating = false;
  bool _patrolling = false;
  bool _rescheduleAfterEval = false;
  int _suggestionSeq = 0;
  String? _activePopupId;
  AiSwitchPopupPort? _activePopupPort;
  final Map<AiRoutingTrack, _SuggestionCooldown> _cooldowns = {};
  final AiPassiveHealthTracker _passiveHealth = AiPassiveHealthTracker();

  @override
  AiRoutingState build() {
    ref.onDispose(() {
      _settleTimer?.cancel();
      _settleTimer = null;
      _patrolTimer?.cancel();
      _patrolTimer = null;
      final activeId = _activePopupId;
      final popupPort = _activePopupPort;
      _activePopupId = null;
      _activePopupPort = null;
      if (activeId != null && popupPort != null) {
        unawaited(popupPort.dismiss(activeId));
      }
    });

    ref.listen(activeAiDualTrackEnabledProvider, (prev, next) {
      if (prev == next) return;
      if (!next) {
        _cancelPending();
        _stopPatrolTimer();
        _clearPendingSuggestionAndCooldowns();
        state = const AiRoutingState();
      } else {
        _syncStateFromCurrentGroups();
        _syncPatrolTimer();
        _scheduleEvaluation();
      }
    });

    ref.listen(isStartProvider, (prev, next) {
      if (prev == next) return;
      _syncPatrolTimer();
    });

    ref.listen(currentProfileIdProvider, (prev, next) {
      if (prev == next) return;
      _cancelPending();
      _clearPendingSuggestionAndCooldowns();
      state = const AiRoutingState();
      _syncPatrolTimer();
    });

    ref.listen(groupsProvider, (_, next) {
      if (!ref.read(activeAiDualTrackEnabledProvider)) {
        return;
      }
      _syncStateFromCurrentGroups();
      if (_hasDualTrackGroups(next)) {
        _scheduleEvaluation();
      }
    });

    ref.listen(purityDataSourceProvider, (_, _) {
      if (!ref.read(activeAiDualTrackEnabledProvider) || _patrolling) {
        return;
      }
      _scheduleEvaluation();
    });

    ref.listen(delayDataSourceProvider, (_, _) {
      if (!ref.read(activeAiDualTrackEnabledProvider) || _patrolling) {
        return;
      }
      _scheduleEvaluation();
    });

    void onActiveTestsChanged() {
      if (!ref.read(activeAiDualTrackEnabledProvider) || _patrolling) {
        return;
      }
      if (_isProbeBatchRunning) {
        _settleTimer?.cancel();
        _settleTimer = null;
        return;
      }
      if (_pendingEvaluation || _forceOnNextEvaluation) {
        _scheduleEvaluation();
      }
    }

    ref.listen(pendingPurityTestsProvider, (_, _) => onActiveTestsChanged());
    ref.listen(purityTestingGroupsProvider, (_, _) => onActiveTestsChanged());
    ref.listen(pendingDelayTestsProvider, (_, _) => onActiveTestsChanged());
    ref.listen(delayTestingGroupsProvider, (_, _) => onActiveTestsChanged());

    final initial = _deriveInitialState();
    _syncPatrolTimer();
    return initial;
  }

  bool get _isProbeBatchRunning =>
      ref.read(pendingPurityTestsProvider).isNotEmpty ||
      ref.read(purityTestingGroupsProvider).isNotEmpty ||
      ref.read(pendingDelayTestsProvider).isNotEmpty ||
      ref.read(delayTestingGroupsProvider).isNotEmpty;

  bool _hasDualTrackGroups(List<Group> groups) =>
      aiDualTrackGroupNames.any((name) => groups.getGroup(name) != null);

  void _cancelPending() {
    _settleTimer?.cancel();
    _settleTimer = null;
    _pendingEvaluation = false;
    _forceOnNextEvaluation = false;
    _rescheduleAfterEval = false;
  }

  void _stopPatrolTimer() {
    _patrolTimer?.cancel();
    _patrolTimer = null;
  }

  void _syncPatrolTimer() {
    final shouldRun =
        ref.read(aiPatrolEnabledPlatformProvider) &&
        ref.read(activeAiDualTrackEnabledProvider) &&
        ref.read(isStartProvider);
    if (!shouldRun) {
      _stopPatrolTimer();
      return;
    }
    if (_patrolTimer != null) {
      return;
    }
    final interval = ref.read(aiPatrolIntervalProvider);
    if (interval <= Duration.zero) {
      return;
    }
    _patrolTimer = Timer.periodic(interval, (_) {
      unawaited(runPatrolTick());
    });
  }

  void _dismissTrackedPopup([String? id]) {
    final activeId = id ?? _activePopupId;
    if (activeId == null) {
      return;
    }
    final trackedPort = _activePopupPort;
    if (_activePopupId == activeId) {
      _activePopupId = null;
      _activePopupPort = null;
    }
    final AiSwitchPopupPort port =
        trackedPort ?? ref.read(aiSwitchPopupPortProvider);
    unawaited(port.dismiss(activeId));
  }

  void _clearPendingSuggestionAndCooldowns() {
    _cooldowns.clear();
    _passiveHealth.clear();
    _dismissTrackedPopup(state.pendingSuggestion?.id);
  }

  AiRoutingState _deriveInitialState() {
    if (!ref.read(activeAiDualTrackEnabledProvider)) {
      return const AiRoutingState();
    }
    return _snapshotLocks(
      antigravityManual: false,
      geminiManual: false,
      openAiManual: false,
      isEvaluating: false,
      pendingSuggestion: null,
    );
  }

  AiRoutingState _snapshotLocks({
    required bool antigravityManual,
    required bool geminiManual,
    required bool openAiManual,
    required bool isEvaluating,
    required AiSwitchSuggestion? pendingSuggestion,
  }) {
    final groups = ref.read(groupsProvider);
    final selectedMap = ref.read(selectedMapProvider);
    final profileId = ref.read(currentProfileIdProvider);
    final purityMap = purityMapForProfile(
      ref.read(purityDataSourceProvider),
      profileId,
    );
    return AiRoutingState(
      antigravity: _lockForGroup(
        track: AiRoutingTrack.antigravity,
        groupName: aiAntigravityGroupName,
        groups: groups,
        selectedMap: selectedMap,
        purityMap: purityMap,
        isManual: antigravityManual,
      ),
      gemini: _lockForGroup(
        track: AiRoutingTrack.gemini,
        groupName: aiGeminiGroupName,
        groups: groups,
        selectedMap: selectedMap,
        purityMap: purityMap,
        isManual: geminiManual,
      ),
      openAi: _lockForGroup(
        track: AiRoutingTrack.openAi,
        groupName: aiOpenAiGroupName,
        groups: groups,
        selectedMap: selectedMap,
        purityMap: purityMap,
        isManual: openAiManual,
      ),
      isEvaluating: isEvaluating,
      pendingSuggestion: pendingSuggestion,
    );
  }

  AiTrackLock _lockForGroup({
    required AiRoutingTrack track,
    required String groupName,
    required List<Group> groups,
    required Map<String, String> selectedMap,
    required Map<String, ProxyPurity> purityMap,
    required bool isManual,
  }) {
    final group = groups.getGroup(groupName);
    final rawSelected = selectedMap[groupName]?.trim();
    final selectedName = (rawSelected != null && rawSelected.isNotEmpty)
        ? rawSelected
        : group?.getCurrentSelectedName('');
    final normalized = selectedName?.trim();
    if (normalized == null || normalized.isEmpty) {
      return AiTrackLock(isManual: isManual);
    }
    final member = group?.all.firstWhereOrNull((p) => p.name == normalized);
    final isLeaf = member != null && isLeafProxy(member, groups);
    final delayMs = isLeaf
        ? _displayDelayForTrack(track: track, purity: purityMap[normalized])
        : null;
    return AiTrackLock(
      proxyName: normalized,
      delayMs: delayMs,
      isManual: isManual,
      isLeafLocked: isLeaf,
    );
  }

  void _syncStateFromCurrentGroups() {
    if (!ref.mounted) return;
    state = _snapshotLocks(
      antigravityManual: state.antigravity.isManual,
      geminiManual: state.gemini.isManual,
      openAiManual: state.openAi.isManual,
      isEvaluating: state.isEvaluating,
      pendingSuggestion: state.pendingSuggestion,
    );
  }

  /// Toggles persistent per-profile AI dual-track routing for [profileId].
  /// Applies immediately when [profileId] is active, or refreshes preview when
  /// [profileId] is being previewed.
  Future<void> setEnabledForProfile(int profileId, bool enabled) async {
    final current = ref.read(profileAiDualTrackEnabledProvider(profileId));
    if (current == enabled) {
      return;
    }
    ref
        .read(aiDualTrackProfilePrefsProvider.notifier)
        .setForProfile(profileId, enabled);
    final activeId = ref.read(currentProfileIdProvider);
    if (profileId == activeId) {
      if (ref.read(initProvider)) {
        debouncer.cancel(FunctionTag.applyProfile);
        await ref
            .read(setupActionProvider.notifier)
            .applyProfile(silence: true);
      }
    } else if (profileId == ref.read(effectiveViewedProfileIdProvider)) {
      await ref
          .read(profilePreviewProvider.notifier)
          .refreshIfPreviewing(profileId);
    }
  }

  /// Toggles persistent AI dual-track routing for the active profile (or the
  /// global default when no profile is active) and applies immediately.
  Future<void> setEnabled(bool enabled) async {
    final activeId = ref.read(currentProfileIdProvider);
    if (activeId != null) {
      await setEnabledForProfile(activeId, enabled);
      return;
    }
    final current = ref.read(appSettingProvider).aiDualTrackEnabled;
    if (current == enabled) {
      return;
    }
    ref
        .read(appSettingProvider.notifier)
        .update((s) => s.copyWith(aiDualTrackEnabled: enabled));
    if (ref.read(initProvider)) {
      debouncer.cancel(FunctionTag.applyProfile);
      await ref.read(setupActionProvider.notifier).applyProfile(silence: true);
    }
  }

  /// Records a manual proxy pick in `AI-Antigravity`, `AI-Gemini`, or
  /// `AI-OpenAI` so sticky routing respects the user's choice until the node
  /// fails or the user clicks re-optimize.
  void recordManualSelection({
    required String groupName,
    required String proxyName,
  }) {
    final track = aiTrackForGroupName(groupName);
    if (track == null) {
      return;
    }
    final normalized = proxyName.trim();
    final groups = ref.read(groupsProvider);
    final profileId = ref.read(currentProfileIdProvider);
    final purityMap = purityMapForProfile(
      ref.read(purityDataSourceProvider),
      profileId,
    );
    final group = groups.getGroup(groupName);
    final member = group?.all.firstWhereOrNull((p) => p.name == normalized);
    final isLeaf = member != null && isLeafProxy(member, groups);
    _cooldowns.remove(track);
    var clearPending = false;
    final pending = state.pendingSuggestion;
    if (pending != null && pending.track == track) {
      clearPending = true;
      unawaited(ref.read(aiSwitchPopupPortProvider).dismiss(pending.id));
    }
    final nextLock = AiTrackLock(
      proxyName: normalized.isEmpty ? null : normalized,
      delayMs: isLeaf
          ? _displayDelayForTrack(track: track, purity: purityMap[normalized])
          : null,
      isManual: true,
      isLeafLocked: isLeaf,
    );
    state = switch (track) {
      AiRoutingTrack.antigravity => state.copyWith(
        antigravity: nextLock,
        clearPendingSuggestion: clearPending,
      ),
      AiRoutingTrack.gemini => state.copyWith(
        gemini: nextLock,
        clearPendingSuggestion: clearPending,
      ),
      AiRoutingTrack.openAi => state.copyWith(
        openAi: nextLock,
        clearPendingSuggestion: clearPending,
      ),
    };
  }

  void syncFromSelectedMap() {
    if (!ref.read(activeAiDualTrackEnabledProvider)) {
      return;
    }
    _syncStateFromCurrentGroups();
  }

  /// Called when a batch probe finishes to trigger one converged evaluation.
  void onProbeBatchCompleted() {
    if (!ref.read(activeAiDualTrackEnabledProvider)) {
      return;
    }
    _scheduleEvaluation();
  }

  /// Forces an immediate re-selection strictly inside each AI group's active
  /// filter. If no filtered candidate has AI probe data yet, triggers probing
  /// on those candidates first.
  Future<void> reoptimize({String? preferredGroupName}) async {
    if (!ref.read(activeAiDualTrackEnabledProvider)) {
      return;
    }
    if (_isProbeBatchRunning) {
      _forceOnNextEvaluation = true;
      return;
    }
    final groups = ref.read(groupsProvider);
    final profileId = ref.read(currentProfileIdProvider);
    final purityMap = purityMapForProfile(
      ref.read(purityDataSourceProvider),
      profileId,
    );
    final delayMap = ref.read(delayDataSourceProvider);
    final defaultTestUrl = ref.read(
      patchClashConfigProvider.select((s) => s.testUrl),
    );
    final groupPrefs = ref.read(proxyGroupPrefsProvider);

    final probeTargets = <String>{};
    var hasAnyProbeDataInFilteredPools = false;
    var hasAnyFilteredPoolMember = false;

    for (final groupName in aiDualTrackGroupNames) {
      final group = groups.getGroup(groupName);
      if (group == null) continue;
      final filter = groupPrefs.filterFor(profileId, groupName);
      final groupTestUrl = group.testUrl.takeFirstValid([defaultTestUrl]);
      final probePool = filterLeafCandidatesForGroup(
        group: group,
        allGroups: groups,
        filter: filter,
        purityMap: purityMap,
        delayMap: delayMap,
        groupTestUrl: groupTestUrl,
        defaultTestUrl: defaultTestUrl,
        includeAiFlags: false,
      );
      if (probePool.isNotEmpty) {
        hasAnyFilteredPoolMember = true;
      }
      for (final name in probePool) {
        if (purityMap[name]?.hasAiProbeData == true) {
          hasAnyProbeDataInFilteredPools = true;
        }
        probeTargets.add(name);
      }
    }

    if (!hasAnyFilteredPoolMember) {
      _notifyNoFilteredCandidates();
      return;
    }

    if (!hasAnyProbeDataInFilteredPools) {
      final hasExplicitFilter = aiDualTrackGroupNames.any(
        (name) => groupPrefs.filterFor(profileId, name).isActive,
      );
      if (hasExplicitFilter && probeTargets.isNotEmpty) {
        _forceOnNextEvaluation = true;
        await ref
            .read(proxiesActionProvider.notifier)
            .probeAiProxies(
              probeTargets.toList(),
              enableFastFunnel: true,
              forceRefresh: false,
            );
        if (ref.mounted && _forceOnNextEvaluation) {
          _forceOnNextEvaluation = false;
          await evaluateAndApply(force: true, notifyEmptyCandidates: true);
        }
        return;
      }
      final targetGroup = _resolveProbeTargetGroup(
        groups,
        preferredGroupName: preferredGroupName,
      );
      if (targetGroup == null) {
        return;
      }
      _forceOnNextEvaluation = true;
      await ref
          .read(proxiesActionProvider.notifier)
          .purityTestPageGroup(targetGroup, matchSearch: false);
      return;
    }
    await evaluateAndApply(force: true, notifyEmptyCandidates: true);
  }

  void _notifyNoFilteredCandidates() {
    dialogs.showBanner(
      currentAppLocalizations.aiDualTrackNoFilteredCandidates,
      level: BannerLevel.warning,
    );
  }

  String? _resolveProbeTargetGroup(
    List<Group> groups, {
    String? preferredGroupName,
  }) {
    bool hasTestableLeaf(Group? group) =>
        group != null &&
        group.all.any((proxy) => isPurityTestableProxy(proxy, groups));

    if (preferredGroupName != null &&
        hasTestableLeaf(groups.getGroup(preferredGroupName))) {
      return preferredGroupName;
    }
    final currentGroupName = ref.read(currentProfileProvider)?.currentGroupName;
    if (currentGroupName != null &&
        hasTestableLeaf(groups.getGroup(currentGroupName))) {
      return currentGroupName;
    }
    for (final name in aiDualTrackGroupNames) {
      if (hasTestableLeaf(groups.getGroup(name))) {
        return name;
      }
    }
    return groups.firstWhereOrNull(hasTestableLeaf)?.name;
  }

  void _scheduleEvaluation() {
    if (!ref.mounted || !ref.read(activeAiDualTrackEnabledProvider)) {
      return;
    }
    _pendingEvaluation = true;
    // Never switch mid-batch while Stage 1 / Stage 2 AI probes or URLTests run.
    if (_isProbeBatchRunning) {
      _settleTimer?.cancel();
      _settleTimer = null;
      return;
    }
    _settleTimer?.cancel();
    final delay = ref.read(aiRoutingSettleDurationProvider);
    if (delay <= Duration.zero) {
      _settleTimer = Timer(Duration.zero, _drainScheduledEvaluation);
    } else {
      _settleTimer = Timer(delay, _drainScheduledEvaluation);
    }
  }

  void _drainScheduledEvaluation() {
    _settleTimer = null;
    if (!ref.mounted || !ref.read(activeAiDualTrackEnabledProvider)) {
      return;
    }
    if (_isProbeBatchRunning) {
      return;
    }
    if (!_pendingEvaluation && !_forceOnNextEvaluation) {
      return;
    }
    final force = _forceOnNextEvaluation;
    _pendingEvaluation = false;
    _forceOnNextEvaluation = false;
    unawaited(evaluateAndApply(force: force, notifyEmptyCandidates: force));
  }

  Future<List<AiConnectionSample>> _readAiTrackConnections() async {
    final overrideReader = ref.read(aiActiveConnectionsReaderProvider);
    if (overrideReader != null) {
      try {
        return await overrideReader();
      } catch (_) {
        return const [];
      }
    }
    try {
      return await _core.getConnectionsWith(_sampleAiTrackConnections);
    } catch (_) {
      return const [];
    }
  }

  bool _isStillLockedTo({
    required AiRoutingTrack track,
    required String groupName,
    required String expectedProxyName,
  }) {
    final groups = ref.read(groupsProvider);
    final group = groups.getGroup(groupName);
    if (group == null) {
      return false;
    }
    final current = _resolveCurrentSelection(
      group: group,
      groupName: groupName,
      selectedMap: ref.read(selectedMapProvider),
      currentLock: state.lockFor(track),
    );
    return current == expectedProxyName;
  }

  void _restoreTrackPurityAfterLiveTraffic({
    required AiRoutingTrack track,
    required String proxyName,
    required ProxyPurity? prePatrolPurity,
    required int? profileId,
  }) {
    if (prePatrolPurity == null) {
      return;
    }
    final wasUsable = switch (track) {
      AiRoutingTrack.antigravity => prePatrolPurity.isAgUsable,
      AiRoutingTrack.gemini => prePatrolPurity.isGmUsable,
      AiRoutingTrack.openAi => prePatrolPurity.isCxUsable,
    };
    if (!wasUsable) {
      return;
    }
    final latestMap = purityMapForProfile(
      ref.read(purityDataSourceProvider),
      profileId,
    );
    final latest = latestMap[proxyName];
    if (latest == null) {
      ref.read(purityDataSourceProvider.notifier).setPurities([
        prePatrolPurity,
      ]);
      return;
    }
    final restored = switch (track) {
      AiRoutingTrack.antigravity => latest.copyWith(
        agAvailable: prePatrolPurity.agAvailable,
        agDelayMs: prePatrolPurity.agDelayMs,
        googleRegion: prePatrolPurity.googleRegion,
        googleReachable: prePatrolPurity.googleReachable,
        googleSearchBlocked: prePatrolPurity.googleSearchBlocked,
        error: null,
      ),
      AiRoutingTrack.gemini => latest.copyWith(
        gmAvailable: prePatrolPurity.gmAvailable,
        gmDelayMs: prePatrolPurity.gmDelayMs,
        gmRegion: prePatrolPurity.gmRegion,
        googleGeminiAvailable: prePatrolPurity.googleGeminiAvailable,
        googleRegion: prePatrolPurity.googleRegion,
        googleReachable: prePatrolPurity.googleReachable,
        error: null,
      ),
      AiRoutingTrack.openAi => latest.copyWith(
        cxAvailable: prePatrolPurity.cxAvailable,
        cxDelayMs: prePatrolPurity.cxDelayMs,
        cxRegion: prePatrolPurity.cxRegion,
        cxExitIp: prePatrolPurity.cxExitIp,
        error: null,
      ),
    };
    ref.read(purityDataSourceProvider.notifier).setPurities([restored]);
  }

  /// Background patrol with multi-layer false-positive protection:
  /// 1. Keep-alive probe (lenient OpenAI endpoint check + longer timeout) on
  ///    locked nodes only.
  /// 2. Alerts ONLY on unavailability (ignores high-delay yellow states and
  ///    normal URLTest timeouts).
  /// 3. Suppresses alerts when live download traffic is actively flowing
  ///    through the locked AI track.
  /// 4. Requires a second consecutive keep-alive failure after a short recheck
  ///    delay before scanning replacement candidates and showing the popup.
  Future<void> runPatrolTick() async {
    if (!ref.mounted ||
        !ref.read(activeAiDualTrackEnabledProvider) ||
        !ref.read(isStartProvider) ||
        _patrolling ||
        _evaluating ||
        _isProbeBatchRunning) {
      return;
    }
    final groups = ref.read(groupsProvider);
    if (!_hasDualTrackGroups(groups)) {
      return;
    }
    final selectedMap = ref.read(selectedMapProvider);
    final lockedByTrack = <AiRoutingTrack, String>{};
    for (final track in AiRoutingTrack.values) {
      final groupName = aiGroupNameForTrack(track);
      final group = groups.getGroup(groupName);
      if (group == null) continue;
      final current = _resolveCurrentSelection(
        group: group,
        groupName: groupName,
        selectedMap: selectedMap,
        currentLock: state.lockFor(track),
      );
      if (current == null || current.isEmpty) continue;
      final member = group.all.firstWhereOrNull((p) => p.name == current);
      if (member != null && isLeafProxy(member, groups)) {
        lockedByTrack[track] = current;
      }
    }
    if (lockedByTrack.isEmpty) {
      return;
    }

    _patrolling = true;
    try {
      final profileId = ref.read(currentProfileIdProvider);
      final prePatrolPurityMap = Map<String, ProxyPurity>.of(
        purityMapForProfile(ref.read(purityDataSourceProvider), profileId),
      );
      final connBeforeStep1 = await _readAiTrackConnections();
      // Pull zero-overhead OS-level real-traffic TCP retransmission & early
      // drop stats from Go Core before evaluating locked tracks.
      final liveTelemetry = await ref
          .read(aiLiveTelemetryProvider.notifier)
          .refresh();
      if (!ref.mounted ||
          !ref.read(activeAiDualTrackEnabledProvider) ||
          !ref.read(isStartProvider)) {
        return;
      }

      // Step 1: Lenient keep-alive probe on currently locked leaf node(s).
      final lockedNodes = lockedByTrack.values.toSet().toList();
      await ref
          .read(proxiesActionProvider.notifier)
          .probeAiProxies(
            lockedNodes,
            enableFastFunnel: false,
            forceRefresh: true,
            keepAlive: true,
          );
      if (!ref.mounted ||
          !ref.read(activeAiDualTrackEnabledProvider) ||
          !ref.read(isStartProvider)) {
        return;
      }

      final connAfterStep1 = await _readAiTrackConnections();
      if (!ref.mounted ||
          !ref.read(activeAiDualTrackEnabledProvider) ||
          !ref.read(isStartProvider)) {
        return;
      }

      final step1PurityMap = purityMapForProfile(
        ref.read(purityDataSourceProvider),
        profileId,
      );

      final suspectedUnavailable =
          <({AiRoutingTrack track, String groupName, String current})>[];

      for (final entry in lockedByTrack.entries) {
        final track = entry.key;
        final current = entry.value;
        final groupName = aiGroupNameForTrack(track);
        if (!_isStillLockedTo(
          track: track,
          groupName: groupName,
          expectedProxyName: current,
        )) {
          continue;
        }
        final severity = assessLockedTrackHealth(
          track: track,
          proxyName: current,
          purityMap: step1PurityMap,
        );
        final now = ref.read(aiClockProvider)();
        final liveStats = liveTelemetry.lookup(track.name, current);
        if (liveStats != null && liveStats.isSeverelyDegraded) {
          _passiveHealth.recordFailure(track, current, now: now);
        }
        final officialStatus = ref.read(aiOfficialStatusProvider);
        if (ref.read(coreStatusProvider) == CoreStatus.connected) {
          unawaited(
            ref.read(aiOfficialStatusProvider.notifier).refreshIfStale(),
          );
        }
        // Suppress false proxy outage alerts and passive penalties while the
        // upstream vendor itself has an active major outage.
        if (severity == AiSwitchSeverity.unavailable &&
            officialStatus != null &&
            officialStatus.isOutageForTrack(track)) {
          continue;
        }
        if (severity == null) {
          final measuredMs = _displayDelayForTrack(
            track: track,
            purity: step1PurityMap[current],
          );
          _passiveHealth.recordSuccess(
            track,
            current,
            delayMs: measuredMs,
            now: now,
          );
        } else if (severity == AiSwitchSeverity.unavailable) {
          _passiveHealth.recordFailure(track, current, now: now);
        }
        // High delay (degraded / yellow) never interrupts the user.
        if (severity != AiSwitchSeverity.unavailable) {
          continue;
        }
        if (_isSuppressedByCooldown(
          track,
          current,
          AiSwitchSeverity.unavailable,
        )) {
          continue;
        }
        if (hasActiveAiTrackDownloadTraffic(
          before: connBeforeStep1,
          after: connAfterStep1,
          groupName: groupName,
          proxyName: current,
        )) {
          _restoreTrackPurityAfterLiveTraffic(
            track: track,
            proxyName: current,
            prePatrolPurity: prePatrolPurityMap[current],
            profileId: profileId,
          );
          continue;
        }
        suspectedUnavailable.add((
          track: track,
          groupName: groupName,
          current: current,
        ));
      }

      if (suspectedUnavailable.isEmpty) {
        _syncStateFromCurrentGroups();
        return;
      }

      // Recheck wait: smooth out brief network/CF hiccups and observe live
      // download traffic before running a second confirmation probe.
      final recheckDelay = ref.read(aiPatrolRecheckDelayProvider);
      if (recheckDelay > Duration.zero) {
        await Future<void>.delayed(recheckDelay);
      }
      if (!ref.mounted ||
          !ref.read(activeAiDualTrackEnabledProvider) ||
          !ref.read(isStartProvider)) {
        return;
      }

      final connAfterWait = await _readAiTrackConnections();
      if (!ref.mounted ||
          !ref.read(activeAiDualTrackEnabledProvider) ||
          !ref.read(isStartProvider)) {
        return;
      }

      final toRecheck =
          <({AiRoutingTrack track, String groupName, String current})>[];
      for (final item in suspectedUnavailable) {
        if (!_isStillLockedTo(
          track: item.track,
          groupName: item.groupName,
          expectedProxyName: item.current,
        )) {
          continue;
        }
        final hasLiveTraffic =
            hasActiveAiTrackDownloadTraffic(
              before: connBeforeStep1,
              after: connAfterWait,
              groupName: item.groupName,
              proxyName: item.current,
            ) ||
            hasActiveAiTrackDownloadTraffic(
              before: connAfterStep1,
              after: connAfterWait,
              groupName: item.groupName,
              proxyName: item.current,
            );
        if (hasLiveTraffic) {
          _restoreTrackPurityAfterLiveTraffic(
            track: item.track,
            proxyName: item.current,
            prePatrolPurity: prePatrolPurityMap[item.current],
            profileId: profileId,
          );
          continue;
        }
        toRecheck.add(item);
      }

      if (toRecheck.isEmpty) {
        _syncStateFromCurrentGroups();
        return;
      }

      // Step 1b: Second consecutive keep-alive probe to confirm genuine outage.
      final recheckNodes = {
        for (final item in toRecheck) item.current,
      }.toList();
      await ref
          .read(proxiesActionProvider.notifier)
          .probeAiProxies(
            recheckNodes,
            enableFastFunnel: false,
            forceRefresh: true,
            keepAlive: true,
          );
      if (!ref.mounted ||
          !ref.read(activeAiDualTrackEnabledProvider) ||
          !ref.read(isStartProvider)) {
        return;
      }

      final connAfterRecheck = await _readAiTrackConnections();
      if (!ref.mounted ||
          !ref.read(activeAiDualTrackEnabledProvider) ||
          !ref.read(isStartProvider)) {
        return;
      }

      final recheckPurityMap = purityMapForProfile(
        ref.read(purityDataSourceProvider),
        profileId,
      );

      final confirmedUnavailable =
          <({AiRoutingTrack track, String groupName, String current})>[];
      for (final item in toRecheck) {
        if (!_isStillLockedTo(
          track: item.track,
          groupName: item.groupName,
          expectedProxyName: item.current,
        )) {
          continue;
        }
        final hasLiveTraffic =
            hasActiveAiTrackDownloadTraffic(
              before: connBeforeStep1,
              after: connAfterRecheck,
              groupName: item.groupName,
              proxyName: item.current,
            ) ||
            hasActiveAiTrackDownloadTraffic(
              before: connAfterWait,
              after: connAfterRecheck,
              groupName: item.groupName,
              proxyName: item.current,
            );
        if (hasLiveTraffic) {
          _restoreTrackPurityAfterLiveTraffic(
            track: item.track,
            proxyName: item.current,
            prePatrolPurity: prePatrolPurityMap[item.current],
            profileId: profileId,
          );
          continue;
        }
        final severity = assessLockedTrackHealth(
          track: item.track,
          proxyName: item.current,
          purityMap: recheckPurityMap,
        );
        if (severity != AiSwitchSeverity.unavailable) {
          continue;
        }
        if (_isSuppressedByCooldown(
          item.track,
          item.current,
          AiSwitchSeverity.unavailable,
        )) {
          continue;
        }
        confirmedUnavailable.add(item);
      }

      if (confirmedUnavailable.isEmpty) {
        _syncStateFromCurrentGroups();
        return;
      }

      final latestGroups = ref.read(groupsProvider);
      final delayMap = ref.read(delayDataSourceProvider);
      final defaultTestUrl = ref.read(
        patchClashConfigProvider.select((s) => s.testUrl),
      );
      final groupPrefs = ref.read(proxyGroupPrefsProvider);

      // Step 2: strictly probe filtered replacement candidates only for
      // confirmed-unavailable track(s).
      final step2Candidates = <String>{};
      for (final item in confirmedUnavailable) {
        final group = latestGroups.getGroup(item.groupName);
        if (group == null) continue;
        final filter = groupPrefs.filterFor(profileId, item.groupName);
        final groupTestUrl = group.testUrl.takeFirstValid([defaultTestUrl]);
        final pool = filterLeafCandidatesForGroup(
          group: group,
          allGroups: latestGroups,
          filter: filter,
          purityMap: recheckPurityMap,
          delayMap: delayMap,
          groupTestUrl: groupTestUrl,
          defaultTestUrl: defaultTestUrl,
          includeAiFlags: false,
        );
        for (final name in pool) {
          if (name != item.current) {
            step2Candidates.add(name);
          }
        }
      }

      if (step2Candidates.isNotEmpty) {
        await ref
            .read(proxiesActionProvider.notifier)
            .probeAiProxies(
              step2Candidates.toList(),
              enableFastFunnel: true,
              forceRefresh: true,
              keepAlive: false,
            );
        if (!ref.mounted || !ref.read(activeAiDualTrackEnabledProvider)) {
          return;
        }
      }

      final step2PurityMap = purityMapForProfile(
        ref.read(purityDataSourceProvider),
        profileId,
      );
      final step2DelayMap = ref.read(delayDataSourceProvider);
      final latestPrefs = ref.read(proxyGroupPrefsProvider);

      for (final item in confirmedUnavailable) {
        if (!_isStillLockedTo(
          track: item.track,
          groupName: item.groupName,
          expectedProxyName: item.current,
        )) {
          continue;
        }
        final group = latestGroups.getGroup(item.groupName);
        if (group == null) continue;
        final filter = latestPrefs.filterFor(profileId, item.groupName);
        final groupTestUrl = group.testUrl.takeFirstValid([defaultTestUrl]);
        final strictPool = filterLeafCandidatesForGroup(
          group: group,
          allGroups: latestGroups,
          filter: filter,
          purityMap: step2PurityMap,
          delayMap: step2DelayMap,
          groupTestUrl: groupTestUrl,
          defaultTestUrl: defaultTestUrl,
        );
        final ranked = _rankTrack(
          track: item.track,
          candidateNames: strictPool,
          purityMap: step2PurityMap,
          delayMap: step2DelayMap,
          groupTestUrl: groupTestUrl,
          defaultTestUrl: defaultTestUrl,
        );
        final best = ranked.firstWhereOrNull(
          (candidate) => candidate.proxyName != item.current,
        );
        if (best == null) {
          continue;
        }
        await _presentSuggestion(
          _buildSuggestion(
            track: item.track,
            groupName: item.groupName,
            currentProxyName: item.current,
            currentDelayMs: null,
            suggestedProxyName: best.proxyName,
            suggestedDelayMs: best.delayMs.round(),
            severity: AiSwitchSeverity.unavailable,
          ),
          allowDesktopPopup: true,
        );
        // Present one popup at a time to avoid stacking multiple cards.
        break;
      }

      _syncStateFromCurrentGroups();
    } finally {
      _patrolling = false;
    }
  }

  /// Evaluates `AI-Antigravity`, `AI-Gemini`, and `AI-OpenAI`. Only initial
  /// cold-start lock and explicit [force] (`reoptimize`) apply immediately; degradation or
  /// failure of an already-locked leaf node emits a user confirmation suggestion
  /// instead of silently rotating the exit IP.
  Future<void> evaluateAndApply({
    bool force = false,
    bool notifyEmptyCandidates = false,
  }) async {
    if (!ref.mounted || !ref.read(activeAiDualTrackEnabledProvider)) {
      return;
    }
    if (!force && _isProbeBatchRunning) {
      _pendingEvaluation = true;
      return;
    }
    if (_evaluating) {
      _rescheduleAfterEval = true;
      _forceOnNextEvaluation |= force;
      return;
    }
    _settleTimer?.cancel();
    _settleTimer = null;
    _pendingEvaluation = false;
    _evaluating = true;
    state = state.copyWith(isEvaluating: true);

    var anyChanged = false;
    var anyCandidateAvailable = false;
    AiSwitchSuggestion? nextSuggestion;
    try {
      final groups = ref.read(groupsProvider);
      final selectedMap = ref.read(selectedMapProvider);
      final delayMap = ref.read(delayDataSourceProvider);
      final defaultTestUrl = ref.read(
        patchClashConfigProvider.select((s) => s.testUrl),
      );
      final profileId = ref.read(currentProfileIdProvider);
      final purityMap = purityMapForProfile(
        ref.read(purityDataSourceProvider),
        profileId,
      );
      final groupPrefs = ref.read(proxyGroupPrefsProvider);

      final antigravityRes = await _evaluateAndApplySingleTrack(
        track: AiRoutingTrack.antigravity,
        groupName: aiAntigravityGroupName,
        groups: groups,
        selectedMap: selectedMap,
        purityMap: purityMap,
        delayMap: delayMap,
        defaultTestUrl: defaultTestUrl,
        filter: groupPrefs.filterFor(profileId, aiAntigravityGroupName),
        currentLock: state.antigravity,
        force: force,
      );
      if (!ref.mounted) return;
      anyChanged |= antigravityRes.changed;
      anyCandidateAvailable |= antigravityRes.hasCandidates;
      nextSuggestion ??= antigravityRes.suggestion;

      final geminiRes = await _evaluateAndApplySingleTrack(
        track: AiRoutingTrack.gemini,
        groupName: aiGeminiGroupName,
        groups: groups,
        selectedMap: selectedMap,
        purityMap: purityMap,
        delayMap: delayMap,
        defaultTestUrl: defaultTestUrl,
        filter: groupPrefs.filterFor(profileId, aiGeminiGroupName),
        currentLock: state.gemini,
        force: force,
      );
      if (!ref.mounted) return;
      anyChanged |= geminiRes.changed;
      anyCandidateAvailable |= geminiRes.hasCandidates;
      nextSuggestion ??= geminiRes.suggestion;

      final openAiRes = await _evaluateAndApplySingleTrack(
        track: AiRoutingTrack.openAi,
        groupName: aiOpenAiGroupName,
        groups: groups,
        selectedMap: selectedMap,
        purityMap: purityMap,
        delayMap: delayMap,
        defaultTestUrl: defaultTestUrl,
        filter: groupPrefs.filterFor(profileId, aiOpenAiGroupName),
        currentLock: state.openAi,
        force: force,
      );
      if (!ref.mounted) return;
      anyChanged |= openAiRes.changed;
      anyCandidateAvailable |= openAiRes.hasCandidates;
      nextSuggestion ??= openAiRes.suggestion;

      if (force) {
        _cooldowns.clear();
        final prev = state.pendingSuggestion;
        if (prev != null) {
          unawaited(ref.read(aiSwitchPopupPortProvider).dismiss(prev.id));
        }
      }

      state = AiRoutingState(
        antigravity: antigravityRes.lock,
        gemini: geminiRes.lock,
        openAi: openAiRes.lock,
        isEvaluating: false,
        pendingSuggestion: force ? null : state.pendingSuggestion,
      );
      if (anyChanged) {
        ref.read(proxiesActionProvider.notifier).updateGroupsDebounce();
      }
      if (notifyEmptyCandidates && !anyCandidateAvailable) {
        _notifyNoFilteredCandidates();
      }
      if (!force && nextSuggestion != null) {
        await _presentSuggestion(nextSuggestion, allowDesktopPopup: false);
      }
    } finally {
      _evaluating = false;
      if (ref.mounted && state.isEvaluating) {
        state = state.copyWith(isEvaluating: false);
      }
      if (ref.mounted && _rescheduleAfterEval) {
        _rescheduleAfterEval = false;
        _scheduleEvaluation();
      }
    }
  }

  List<AiTrackCandidate> _rankTrack({
    required AiRoutingTrack track,
    required Iterable<String> candidateNames,
    required Map<String, ProxyPurity> purityMap,
    required DelayMap delayMap,
    required String? groupTestUrl,
    required String defaultTestUrl,
  }) {
    final now = ref.read(aiClockProvider)();
    final liveTelemetry = ref.read(aiLiveTelemetryProvider);
    return switch (track) {
      AiRoutingTrack.antigravity => rankAiAntigravityCandidates(
        candidateNames: candidateNames,
        purityMap: purityMap,
        delayMap: delayMap,
        groupTestUrl: groupTestUrl,
        defaultTestUrl: defaultTestUrl,
        passiveHealth: _passiveHealth,
        liveTelemetry: liveTelemetry,
        now: now,
      ),
      AiRoutingTrack.gemini => rankAiGeminiCandidates(
        candidateNames: candidateNames,
        purityMap: purityMap,
        delayMap: delayMap,
        groupTestUrl: groupTestUrl,
        defaultTestUrl: defaultTestUrl,
        passiveHealth: _passiveHealth,
        liveTelemetry: liveTelemetry,
        now: now,
      ),
      AiRoutingTrack.openAi => rankAiOpenAiCandidates(
        candidateNames: candidateNames,
        purityMap: purityMap,
        delayMap: delayMap,
        groupTestUrl: groupTestUrl,
        defaultTestUrl: defaultTestUrl,
        passiveHealth: _passiveHealth,
        liveTelemetry: liveTelemetry,
        now: now,
      ),
    };
  }

  String? _resolveCurrentSelection({
    required Group group,
    required String groupName,
    required Map<String, String> selectedMap,
    required AiTrackLock currentLock,
  }) {
    final rawSelected = selectedMap[groupName]?.trim();
    if (rawSelected != null && rawSelected.isNotEmpty) {
      return rawSelected;
    }
    if (currentLock.proxyName?.isNotEmpty == true) {
      return currentLock.proxyName;
    }
    return group.getCurrentSelectedName('');
  }

  Future<
    ({
      AiTrackLock lock,
      bool changed,
      bool hasCandidates,
      AiSwitchSuggestion? suggestion,
    })
  >
  _evaluateAndApplySingleTrack({
    required AiRoutingTrack track,
    required String groupName,
    required List<Group> groups,
    required Map<String, String> selectedMap,
    required Map<String, ProxyPurity> purityMap,
    required DelayMap delayMap,
    required String defaultTestUrl,
    required ProxyFilter filter,
    required AiTrackLock currentLock,
    required bool force,
  }) async {
    final group = groups.getGroup(groupName);
    if (group == null) {
      return (
        lock: currentLock,
        changed: false,
        hasCandidates: false,
        suggestion: null,
      );
    }
    final allMembers = <String>{for (final proxy in group.all) proxy.name};
    final allLeafNames = <String>{
      for (final proxy in group.all)
        if (isLeafProxy(proxy, groups)) proxy.name,
    };
    final groupTestUrl = group.testUrl.takeFirstValid([defaultTestUrl]);
    final filteredLeafNames = filterLeafCandidatesForGroup(
      group: group,
      allGroups: groups,
      filter: filter,
      purityMap: purityMap,
      delayMap: delayMap,
      groupTestUrl: groupTestUrl,
      defaultTestUrl: defaultTestUrl,
    );
    final ranked = _rankTrack(
      track: track,
      candidateNames: filteredLeafNames,
      purityMap: purityMap,
      delayMap: delayMap,
      groupTestUrl: groupTestUrl,
      defaultTestUrl: defaultTestUrl,
    );

    final effectiveCurrent = _resolveCurrentSelection(
      group: group,
      groupName: groupName,
      selectedMap: selectedMap,
      currentLock: currentLock,
    );

    final decision = decideStickyAiTrack(
      track: track,
      rankedCandidates: ranked,
      availableLeafNames: allLeafNames,
      allMemberNames: allMembers,
      purityMap: purityMap,
      delayMap: delayMap,
      groupTestUrl: groupTestUrl,
      defaultTestUrl: defaultTestUrl,
      currentProxyName: effectiveCurrent,
      isManual: currentLock.isManual,
      force: force,
    );

    final nextManual = decision.clearManual ? false : currentLock.isManual;
    if (!decision.shouldSwitch || decision.targetProxyName == null) {
      final keptName = decision.targetProxyName;
      return (
        lock: AiTrackLock(
          proxyName: keptName,
          delayMs: decision.targetDelayMs,
          isManual: nextManual,
          isLeafLocked: keptName != null && allLeafNames.contains(keptName),
        ),
        changed: false,
        hasCandidates: ranked.isNotEmpty,
        suggestion: null,
      );
    }

    final shouldAutoApply =
        force || decision.reason == AiSwitchReason.initialLock;

    if (!shouldAutoApply &&
        effectiveCurrent != null &&
        effectiveCurrent.isNotEmpty) {
      final isUnavailable =
          decision.reason == AiSwitchReason.currentUnavailable;
      final currentDelay = isUnavailable
          ? null
          : _displayDelayForTrack(
              track: track,
              purity: purityMap[effectiveCurrent],
            );
      // High-delay (yellow usable) states never nag the user; only emit a
      // switch suggestion when the locked node is actually unavailable.
      final suggestion = isUnavailable
          ? _buildSuggestion(
              track: track,
              groupName: groupName,
              currentProxyName: effectiveCurrent,
              currentDelayMs: null,
              suggestedProxyName: decision.targetProxyName!,
              suggestedDelayMs: decision.targetDelayMs ?? 0,
              severity: AiSwitchSeverity.unavailable,
            )
          : null;
      return (
        lock: AiTrackLock(
          proxyName: effectiveCurrent,
          delayMs: currentDelay,
          isManual: currentLock.isManual,
          isLeafLocked: allLeafNames.contains(effectiveCurrent),
        ),
        changed: false,
        hasCandidates: ranked.isNotEmpty,
        suggestion: suggestion,
      );
    }

    final targetProxy = decision.targetProxyName!;
    final applied = await _hotSwitchGroupProxy(
      groupName: groupName,
      proxyName: targetProxy,
    );
    if (!applied) {
      return (
        lock: currentLock,
        changed: false,
        hasCandidates: ranked.isNotEmpty,
        suggestion: null,
      );
    }
    return (
      lock: AiTrackLock(
        proxyName: targetProxy,
        delayMs: decision.targetDelayMs,
        isManual: false,
        isLeafLocked: allLeafNames.contains(targetProxy),
      ),
      changed: true,
      hasCandidates: ranked.isNotEmpty,
      suggestion: null,
    );
  }

  AiSwitchSuggestion _buildSuggestion({
    required AiRoutingTrack track,
    required String groupName,
    required String currentProxyName,
    required int? currentDelayMs,
    required String suggestedProxyName,
    required int suggestedDelayMs,
    required AiSwitchSeverity severity,
  }) {
    _suggestionSeq += 1;
    return AiSwitchSuggestion(
      id: 'ai_switch_$_suggestionSeq',
      track: track,
      groupName: groupName,
      currentProxyName: currentProxyName,
      currentDelayMs: currentDelayMs,
      suggestedProxyName: suggestedProxyName,
      suggestedDelayMs: suggestedDelayMs,
      severity: severity,
      createdAt: ref.read(aiClockProvider)(),
    );
  }

  bool _isSuppressedByCooldown(
    AiRoutingTrack track,
    String currentProxyName,
    AiSwitchSeverity severity,
  ) {
    final entry = _cooldowns[track];
    if (entry == null) {
      return false;
    }
    if (entry.currentProxyName != currentProxyName) {
      return false;
    }
    final now = ref.read(aiClockProvider)();
    final cooldown = ref.read(aiPatrolCooldownProvider);
    if (now.difference(entry.dismissedAt) >= cooldown) {
      _cooldowns.remove(track);
      return false;
    }
    // Severity escalation from degraded -> unavailable breaks cooldown.
    if (severity == AiSwitchSeverity.unavailable &&
        entry.severity == AiSwitchSeverity.degraded) {
      return false;
    }
    return true;
  }

  Future<void> _presentSuggestion(
    AiSwitchSuggestion suggestion, {
    bool allowDesktopPopup = true,
  }) async {
    if (!ref.mounted) {
      return;
    }
    if (_isSuppressedByCooldown(
      suggestion.track,
      suggestion.currentProxyName,
      suggestion.severity,
    )) {
      return;
    }
    final existing = state.pendingSuggestion;
    if (existing != null &&
        existing.track == suggestion.track &&
        existing.currentProxyName == suggestion.currentProxyName &&
        existing.suggestedProxyName == suggestion.suggestedProxyName &&
        existing.severity == suggestion.severity) {
      return;
    }
    if (existing != null) {
      unawaited(ref.read(aiSwitchPopupPortProvider).dismiss(existing.id));
    }

    final popupPort = ref.read(aiSwitchPopupPortProvider);
    final canShowDesktopPopup =
        allowDesktopPopup &&
        popupPort.isSupported &&
        suggestion.severity == AiSwitchSeverity.unavailable;
    if (canShowDesktopPopup) {
      final request = _buildPopupRequest(suggestion);
      final shown = await popupPort.show(request, (action) {
        if (!ref.mounted) {
          return;
        }
        switch (action) {
          case AiSwitchPopupAction.switchNode:
            unawaited(acceptSuggestion(suggestion.id));
          case AiSwitchPopupAction.stay:
          case AiSwitchPopupAction.timeout:
            dismissSuggestion(suggestion.id);
        }
      });
      if (!ref.mounted) {
        return;
      }
      if (shown) {
        _activePopupId = suggestion.id;
        _activePopupPort = popupPort;
      }
      state = state.copyWith(
        pendingSuggestion: suggestion.copyWith(showInAppBanner: !shown),
      );
      return;
    }

    state = state.copyWith(
      pendingSuggestion: suggestion.copyWith(showInAppBanner: true),
    );
  }

  AiSwitchPopupRequest _buildPopupRequest(AiSwitchSuggestion suggestion) {
    final l = currentAppLocalizations;
    final isUrgent = suggestion.severity == AiSwitchSeverity.unavailable;
    final title = isUrgent
        ? l.aiSwitchSuggestionUnavailableTitle(suggestion.groupName)
        : l.aiSwitchSuggestionDegradedTitle(suggestion.groupName);
    final currentDetail = isUrgent || suggestion.currentDelayMs == null
        ? l.aiSwitchStatusUnavailable
        : l.aiSwitchStatusDelay(suggestion.currentDelayMs!);
    final themeProps = ref.read(themeSettingProvider);
    final isDark = ref.read(currentBrightnessProvider) == Brightness.dark;
    final primaryColorArgb =
        themeProps.primaryColor ??
        ref.read(dynamicColorProvider).accentColor.toARGB32();
    return AiSwitchPopupRequest(
      id: suggestion.id,
      title: title,
      currentLabel: l.aiSwitchSuggestionCurrentLabel(
        suggestion.currentProxyName,
        currentDetail,
      ),
      suggestedLabel: l.aiSwitchSuggestionTargetLabel(
        suggestion.suggestedProxyName,
        suggestion.suggestedDelayMs,
      ),
      stayLabel: l.aiSwitchStay,
      switchLabel: l.aiSwitchNow,
      isUrgent: isUrgent,
      isDark: isDark,
      primaryColorArgb: primaryColorArgb,
      timeoutMs: aiSwitchPopupDefaultTimeoutMs,
    );
  }

  /// User confirmed switching to the suggested replacement proxy.
  Future<void> acceptSuggestion([String? id]) async {
    final pending = state.pendingSuggestion;
    if (pending == null || (id != null && pending.id != id)) {
      return;
    }
    _dismissTrackedPopup(pending.id);
    _cooldowns.remove(pending.track);
    final applied = await _hotSwitchGroupProxy(
      groupName: pending.groupName,
      proxyName: pending.suggestedProxyName,
    );
    if (!ref.mounted) {
      return;
    }
    if (!applied) {
      state = state.copyWith(clearPendingSuggestion: true);
      return;
    }
    final nextLock = AiTrackLock(
      proxyName: pending.suggestedProxyName,
      delayMs: pending.suggestedDelayMs,
      isManual: false,
      isLeafLocked: true,
    );
    state = switch (pending.track) {
      AiRoutingTrack.antigravity => state.copyWith(
        antigravity: nextLock,
        clearPendingSuggestion: true,
      ),
      AiRoutingTrack.gemini => state.copyWith(
        gemini: nextLock,
        clearPendingSuggestion: true,
      ),
      AiRoutingTrack.openAi => state.copyWith(
        openAi: nextLock,
        clearPendingSuggestion: true,
      ),
    };
    ref.read(proxiesActionProvider.notifier).updateGroupsDebounce();
  }

  /// User chose to stay on the current node (or popup timed out). Starts the
  /// anti-nag cooldown for this track/node/severity.
  void dismissSuggestion([String? id]) {
    final pending = state.pendingSuggestion;
    if (pending == null || (id != null && pending.id != id)) {
      return;
    }
    _dismissTrackedPopup(pending.id);
    _cooldowns[pending.track] = _SuggestionCooldown(
      currentProxyName: pending.currentProxyName,
      severity: pending.severity,
      dismissedAt: ref.read(aiClockProvider)(),
    );
    state = state.copyWith(clearPendingSuggestion: true);
  }

  /// Zero-reload hot switch via `core.changeProxy` only (does not close
  /// unrelated connections or reload config).
  Future<bool> _hotSwitchGroupProxy({
    required String groupName,
    required String proxyName,
  }) async {
    try {
      final result = await _core.changeProxy(
        ChangeProxyParams(groupName: groupName, proxyName: proxyName),
      );
      if (result.message.isNotEmpty) {
        commonPrint.log(
          'AI routing changeProxy($groupName -> $proxyName) rejected: ${result.message}',
          logLevel: LogLevel.warning,
        );
        return false;
      }
      if (!ref.mounted) {
        return false;
      }
      ref
          .read(profilesActionProvider.notifier)
          .updateCurrentSelectedMap(groupName, proxyName);
      return true;
    } catch (error) {
      commonPrint.log(
        'AI routing changeProxy($groupName -> $proxyName) failed: $error',
        logLevel: coreFailureLogLevel(error),
      );
      return false;
    }
  }
}

final aiRoutingProvider = NotifierProvider<AiRoutingController, AiRoutingState>(
  AiRoutingController.new,
);
