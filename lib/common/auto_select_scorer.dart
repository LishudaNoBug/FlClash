import 'dart:math' as math;

import 'package:fl_clash/models/auto_select.dart';
import 'package:fl_clash/models/common.dart';
import 'package:fl_clash/models/speed_test.dart';

const _bytesPerMb = 1024.0 * 1024.0;
const _minYieldThresholdBytesPerSec = 150 * 1024;

/// Summarizes repeated delay samples by dropping extreme outliers.
///
/// With 4+ valid samples, drops the single lowest and single highest sample and
/// averages the interior values (trimmed mean). With 3 valid samples, takes the
/// median. Also reports packet loss rate and jitter across valid samples.
DelaySampleSummary summarizeDelaySamples(
  String proxyName,
  List<int> rawDelays,
) {
  final attempts = rawDelays.length;
  final valid = [
    for (final value in rawDelays)
      if (value > 0) value,
  ]..sort();

  if (valid.isEmpty) {
    return DelaySampleSummary(
      proxyName: proxyName,
      attempts: attempts,
      validDelaysMs: const [],
      trimmedMeanMs: null,
      lossRate: attempts > 0 ? 1.0 : 0.0,
      jitterMs: 0.0,
    );
  }

  final double trimmedMean;
  if (valid.length >= 4) {
    final interior = valid.sublist(1, valid.length - 1);
    final sum = interior.fold<int>(0, (acc, value) => acc + value);
    trimmedMean = sum / interior.length;
  } else if (valid.length == 3) {
    trimmedMean = valid[1].toDouble();
  } else if (valid.length == 2) {
    trimmedMean = (valid[0] + valid[1]) / 2.0;
  } else {
    trimmedMean = valid[0].toDouble();
  }

  final lossRate = attempts > 0
      ? ((attempts - valid.length) / attempts).clamp(0.0, 1.0)
      : 0.0;
  final jitterMs = valid.length >= 2
      ? (valid.last - valid.first).toDouble()
      : 0.0;

  return DelaySampleSummary(
    proxyName: proxyName,
    attempts: attempts,
    validDelaysMs: List<int>.unmodifiable(valid),
    trimmedMeanMs: trimmedMean,
    lossRate: lossRate,
    jitterMs: jitterMs,
  );
}

/// Picks the top [topN] usable proxies for Stage 2 speed testing, always
/// retaining [currentProxyName] when present in [summaries] so the incumbent is
/// evaluated fairly against challengers.
List<String> selectStage2Candidates({
  required List<DelaySampleSummary> summaries,
  required int topN,
  String? currentProxyName,
}) {
  final usable = [
    for (final summary in summaries)
      if (summary.isUsable) summary,
  ];
  usable.sort((a, b) {
    final costCmp = a.screeningRankCost.compareTo(b.screeningRankCost);
    if (costCmp != 0) {
      return costCmp;
    }
    return (a.trimmedMeanMs ?? double.infinity).compareTo(
      b.trimmedMeanMs ?? double.infinity,
    );
  });

  final limit = math.max(1, topN);
  final selected = <String>[
    for (final summary in usable.take(limit)) summary.proxyName,
  ];

  if (currentProxyName != null &&
      currentProxyName.isNotEmpty &&
      !selected.contains(currentProxyName)) {
    final incumbentExists = summaries.any(
      (item) => item.proxyName == currentProxyName && item.isUsable,
    );
    if (incumbentExists) {
      selected.add(currentProxyName);
    }
  }
  return selected;
}

/// Smooth perceptual latency score in `[0, 100]`.
/// 50ms -> 100, 120ms -> ~89, 160ms -> ~80, 300ms -> 50, 600ms -> ~21.
double scoreLatencyMs(double effectiveMs) {
  if (effectiveMs <= 0) {
    return 0.0;
  }
  if (effectiveMs <= 50.0) {
    return 100.0;
  }
  final normalized = (effectiveMs - 50.0) / 250.0;
  final score = 100.0 / (1.0 + math.pow(normalized, 1.65));
  return score.clamp(0.0, 100.0);
}

/// Log-saturation download score in `[0, 100]` with diminishing returns past
/// 35 MB/s so extreme peak throughput never overrides high latency.
double scoreDownloadBps(double bps) {
  if (bps <= 0) {
    return 0.0;
  }
  final mbPerSec = bps / _bytesPerMb;
  const alpha = 2.2;
  const refMb = 35.0;
  final denom = math.log(1.0 + refMb * alpha);
  final score = 100.0 * (math.log(1.0 + mbPerSec * alpha) / denom);
  return score.clamp(0.0, 100.0);
}

/// Log-saturation upload score in `[0, 100]` tuned for interactive coding and
/// git/asset uploads (saturates around 15 MB/s).
double scoreUploadBps(double bps) {
  if (bps <= 0) {
    return 0.0;
  }
  final mbPerSec = bps / _bytesPerMb;
  const alpha = 3.0;
  const refMb = 15.0;
  final denom = math.log(1.0 + refMb * alpha);
  final score = 100.0 * (math.log(1.0 + mbPerSec * alpha) / denom);
  return score.clamp(0.0, 100.0);
}

double scoreStability({
  required DelaySampleSummary delay,
  required SpeedTestResult speed,
}) {
  var score = 100.0;
  score -= delay.lossRate * 70.0;
  if (delay.jitterMs > 20.0) {
    score -= ((delay.jitterMs - 20.0) / 8.0).clamp(0.0, 25.0);
  }
  if (speed.downloadPartial) {
    score -= 15.0;
  }
  if (speed.uploadPartial) {
    score -= 10.0;
  }
  final meanDelay = delay.trimmedMeanMs;
  if (speed.ttfbMs > 0 &&
      meanDelay != null &&
      speed.ttfbMs > meanDelay * 2.5 + 180.0) {
    score -= 10.0;
  }
  return score.clamp(0.0, 100.0);
}

({double latency, double download, double upload, double stability})
autoSelectWeights(
  AutoSelectPreference preference, {
  required bool includeUpload,
}) {
  final base = switch (preference) {
    AutoSelectPreference.lowLatency => (
      latency: 0.50,
      download: 0.25,
      upload: 0.15,
      stability: 0.10,
    ),
    AutoSelectPreference.balanced => (
      latency: 0.40,
      download: 0.35,
      upload: 0.15,
      stability: 0.10,
    ),
    AutoSelectPreference.highBandwidth => (
      latency: 0.25,
      download: 0.50,
      upload: 0.15,
      stability: 0.10,
    ),
  };
  if (includeUpload) {
    return base;
  }
  return (
    latency: base.latency + 0.05,
    download: base.download + 0.10,
    upload: 0.0,
    stability: base.stability,
  );
}

double computeEffectiveLatencyMs({
  required DelaySampleSummary delay,
  required SpeedTestResult speed,
}) {
  final mean = delay.trimmedMeanMs;
  final ttfb = speed.ttfbMs;
  if (mean != null && ttfb > 0) {
    // Chained speed tests (front hop -> landing VPS) carry end-to-end TTFB;
    // weight TTFB slightly higher to capture full-chain responsiveness.
    final ttfbWeight = speed.landingProxyName.isNotEmpty ? 0.55 : 0.35;
    return mean * (1.0 - ttfbWeight) + ttfb * ttfbWeight;
  }
  if (mean != null) {
    return mean;
  }
  return ttfb > 0 ? ttfb.toDouble() : 0.0;
}

AutoSelectCandidateScore scoreCandidate({
  required DelaySampleSummary delay,
  required SpeedTestResult speed,
  required AutoSelectGroupConfig config,
  AutoSelectHistoricalScore? historical,
  required DateTime now,
}) {
  final effectiveDelay = computeEffectiveLatencyMs(delay: delay, speed: speed);
  if (!delay.isUsable || speed.isFailed || speed.downloadBps <= 0) {
    return AutoSelectCandidateScore(
      proxyName: delay.proxyName,
      eligible: false,
      totalScore: 0.0,
      rawScore: 0.0,
      latencyScore: 0.0,
      downloadScore: 0.0,
      uploadScore: 0.0,
      stabilityScore: 0.0,
      effectiveDelayMs: effectiveDelay.round(),
      downloadBps: speed.downloadBps,
      uploadBps: speed.uploadBps,
      disqualifyReason: speed.isFailed ? 'speed_failed' : 'delay_failed',
    );
  }

  final uploadUnsupported = speed.uploadError == 'unsupported';
  final includeUpload = config.testUpload && !uploadUnsupported;
  final weights = autoSelectWeights(
    config.preference,
    includeUpload: includeUpload,
  );

  final latencyScore = scoreLatencyMs(effectiveDelay);
  final downloadScore = scoreDownloadBps(speed.downloadBps);
  final uploadScore = includeUpload ? scoreUploadBps(speed.uploadBps) : 0.0;
  final stabilityScore = scoreStability(delay: delay, speed: speed);

  var rawScore =
      latencyScore * weights.latency +
      downloadScore * weights.download +
      uploadScore * weights.upload +
      stabilityScore * weights.stability;

  if (includeUpload && !speed.hasUpload) {
    rawScore = math.max(0.0, rawScore - 6.0);
  }

  var blended = rawScore;
  if (historical != null) {
    final ageMinutes = now.difference(historical.recordedAt).inMinutes;
    if (ageMinutes >= 0 && ageMinutes < autoSelectHistoryMaxAgeMinutes) {
      final histWeight =
          0.30 * (1.0 - ageMinutes / autoSelectHistoryMaxAgeMinutes);
      blended = rawScore * (1.0 - histWeight) + historical.score * histWeight;
    }
  }

  return AutoSelectCandidateScore(
    proxyName: delay.proxyName,
    eligible: true,
    totalScore: blended.clamp(0.0, 100.0),
    rawScore: rawScore.clamp(0.0, 100.0),
    latencyScore: latencyScore,
    downloadScore: downloadScore,
    uploadScore: uploadScore,
    stabilityScore: stabilityScore,
    effectiveDelayMs: effectiveDelay.round(),
    downloadBps: speed.downloadBps,
    uploadBps: speed.uploadBps,
  );
}

AutoSelectDecision decideAutoSelect({
  required List<AutoSelectCandidateScore> scores,
  required String? currentProxyName,
  required AutoSelectGroupConfig config,
  required bool manualCooldownActive,
}) {
  final hasAboveFloor = scores.any(
    (item) =>
        item.eligible && item.downloadBps >= autoSelectMinUsableDownloadBps,
  );
  final adjusted = <AutoSelectCandidateScore>[
    for (final item in scores)
      if (item.eligible &&
          hasAboveFloor &&
          item.downloadBps < autoSelectMinUsableDownloadBps)
        AutoSelectCandidateScore(
          proxyName: item.proxyName,
          eligible: false,
          totalScore: item.totalScore,
          rawScore: item.rawScore,
          latencyScore: item.latencyScore,
          downloadScore: item.downloadScore,
          uploadScore: item.uploadScore,
          stabilityScore: item.stabilityScore,
          effectiveDelayMs: item.effectiveDelayMs,
          downloadBps: item.downloadBps,
          uploadBps: item.uploadBps,
          disqualifyReason: 'too_slow',
        )
      else
        item,
  ];

  final eligible = [
    for (final item in adjusted)
      if (item.eligible) item,
  ];
  eligible.sort((a, b) {
    final scoreCmp = b.totalScore.compareTo(a.totalScore);
    if (scoreCmp != 0) {
      return scoreCmp;
    }
    final delayCmp = a.effectiveDelayMs.compareTo(b.effectiveDelayMs);
    if (delayCmp != 0) {
      return delayCmp;
    }
    return b.downloadBps.compareTo(a.downloadBps);
  });

  if (eligible.isEmpty) {
    return AutoSelectDecision(
      outcome: AutoSelectRunOutcome.allFailed,
      shouldSwitch: false,
      closeExistingConnections: false,
      ranked: List<AutoSelectCandidateScore>.unmodifiable(adjusted),
    );
  }

  final best = eligible.first;
  AutoSelectCandidateScore? current;
  if (currentProxyName != null && currentProxyName.isNotEmpty) {
    for (final item in adjusted) {
      if (item.proxyName == currentProxyName) {
        current = item;
        break;
      }
    }
  }

  if (current == null || !current.eligible) {
    final shouldSwitch = best.proxyName != currentProxyName;
    return AutoSelectDecision(
      outcome: shouldSwitch
          ? AutoSelectRunOutcome.currentUnavailableSwitched
          : AutoSelectRunOutcome.keptCurrent,
      shouldSwitch: shouldSwitch,
      closeExistingConnections: shouldSwitch,
      targetProxyName: best.proxyName,
      currentScore: current,
      bestScore: best,
      ranked: List<AutoSelectCandidateScore>.unmodifiable(eligible),
    );
  }

  if (best.proxyName == current.proxyName) {
    return AutoSelectDecision(
      outcome: AutoSelectRunOutcome.keptCurrent,
      shouldSwitch: false,
      closeExistingConnections: false,
      targetProxyName: current.proxyName,
      currentScore: current,
      bestScore: best,
      ranked: List<AutoSelectCandidateScore>.unmodifiable(eligible),
    );
  }

  if (manualCooldownActive) {
    return AutoSelectDecision(
      outcome: AutoSelectRunOutcome.skippedManualCooldown,
      shouldSwitch: false,
      closeExistingConnections: false,
      targetProxyName: current.proxyName,
      currentScore: current,
      bestScore: best,
      ranked: List<AutoSelectCandidateScore>.unmodifiable(eligible),
    );
  }

  final margin = best.totalScore - current.totalScore;
  if (margin >= config.switchScoreMargin) {
    return AutoSelectDecision(
      outcome: AutoSelectRunOutcome.switched,
      shouldSwitch: true,
      closeExistingConnections: false,
      targetProxyName: best.proxyName,
      currentScore: current,
      bestScore: best,
      ranked: List<AutoSelectCandidateScore>.unmodifiable(eligible),
    );
  }

  return AutoSelectDecision(
    outcome: AutoSelectRunOutcome.keptCurrent,
    shouldSwitch: false,
    closeExistingConnections: false,
    targetProxyName: current.proxyName,
    currentScore: current,
    bestScore: best,
    ranked: List<AutoSelectCandidateScore>.unmodifiable(eligible),
  );
}

/// Returns `true` only when at least [windowSeconds] consecutive 1-second
/// traffic samples exist and every sample's combined up+down rate stays within
/// [thresholdBytesPerSec].
bool isTrafficWindowIdle(
  List<Traffic> samples, {
  required int thresholdBytesPerSec,
  required int windowSeconds,
}) {
  final requiredSamples = windowSeconds.clamp(1, 30);
  if (samples.length < requiredSamples) {
    return false;
  }
  final start = samples.length - requiredSamples;
  for (var i = start; i < samples.length; i++) {
    final total = samples[i].up + samples[i].down;
    if (total > thresholdBytesPerSec) {
      return false;
    }
  }
  return true;
}

/// Detects real user network activity surging during an active background
/// speed test so the runner can yield immediately without competing for
/// bandwidth.
bool shouldYieldForTraffic(
  List<Traffic> samples, {
  required int idleThresholdBytesPerSec,
}) {
  if (samples.isEmpty) {
    return false;
  }
  final yieldThreshold = math.max(
    _minYieldThresholdBytesPerSec,
    (idleThresholdBytesPerSec * 1.5).round(),
  );
  final latest = samples.last.up + samples.last.down;
  if (latest >= yieldThreshold * 2) {
    return true;
  }
  if (samples.length < 2) {
    return false;
  }
  final previous =
      samples[samples.length - 2].up + samples[samples.length - 2].down;
  return latest > yieldThreshold && previous > yieldThreshold;
}
