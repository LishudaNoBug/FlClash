import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';

const autoSelectDefaultIntervalMinutes = 60;
const autoSelectMinIntervalMinutes = 10;
const autoSelectMaxIntervalMinutes = 1440;
const autoSelectPresetIntervalMinutes = [30, 60, 120, 360];

const autoSelectDefaultSizeMb = 3;
const autoSelectMinSizeMb = 1;
const autoSelectMaxSizeMb = 50;
const autoSelectPresetSizeMb = [1, 2, 3, 5, 10];

const autoSelectDefaultTopCandidates = 6;
const autoSelectMinTopCandidates = 2;
const autoSelectMaxTopCandidates = 15;
const autoSelectPresetTopCandidates = [4, 6, 8, 10];

const autoSelectDefaultIdleThresholdKbps = 100;
const autoSelectMinIdleThresholdKbps = 20;
const autoSelectMaxIdleThresholdKbps = 5000;
const autoSelectPresetIdleThresholdKbps = [50, 100, 300, 500];

const autoSelectDefaultIdleWindowSeconds = 20;
const autoSelectMinIdleWindowSeconds = 5;
const autoSelectMaxIdleWindowSeconds = 30;
const autoSelectPresetIdleWindowSeconds = [10, 20, 30];

const autoSelectDefaultSwitchMargin = 12;
const autoSelectMinSwitchMargin = 5;
const autoSelectMaxSwitchMargin = 35;
const autoSelectPresetSwitchMargins = [8, 12, 18];

const autoSelectDefaultManualCooldownMinutes = 30;
const autoSelectPresetManualCooldownMinutes = [0, 15, 30, 60];

const autoSelectDefaultDelaySamples = 4;
const autoSelectDefaultPhaseTimeoutSeconds = 10;
const autoSelectMaxHistoryPerGroup = 5;
const autoSelectMinUsableDownloadBps = 500 * 1024.0;
const autoSelectHistoryMaxAgeMinutes = 360;
const autoSelectCheckpointMaxAgeMinutes = 15;

String autoSelectGroupKey(int? profileId, String groupName) =>
    '${profileId ?? 0}\x00$groupName';

int clampAutoSelectIntervalMinutes(int value) =>
    value.clamp(autoSelectMinIntervalMinutes, autoSelectMaxIntervalMinutes);

int clampAutoSelectSizeMb(int value) =>
    value.clamp(autoSelectMinSizeMb, autoSelectMaxSizeMb);

int clampAutoSelectTopCandidates(int value) =>
    value.clamp(autoSelectMinTopCandidates, autoSelectMaxTopCandidates);

int clampAutoSelectIdleThresholdKbps(int value) =>
    value.clamp(autoSelectMinIdleThresholdKbps, autoSelectMaxIdleThresholdKbps);

int clampAutoSelectIdleWindowSeconds(int value) =>
    value.clamp(autoSelectMinIdleWindowSeconds, autoSelectMaxIdleWindowSeconds);

int clampAutoSelectSwitchMargin(int value) =>
    value.clamp(autoSelectMinSwitchMargin, autoSelectMaxSwitchMargin);

int clampAutoSelectManualCooldownMinutes(int value) => value.clamp(0, 240);

enum AutoSelectPreference { lowLatency, balanced, highBandwidth }

enum AutoSelectPhase {
  idle,
  waitingIdle,
  delayScreening,
  speedTesting,
  yielded,
}

enum AutoSelectRunOutcome {
  switched,
  keptCurrent,
  currentUnavailableSwitched,
  allFailed,
  yielded,
  skippedManualCooldown,
  skippedNonWifi,
  skippedNoCandidates,
}

@immutable
class AutoSelectGroupConfig {
  const AutoSelectGroupConfig({
    this.enabled = false,
    this.intervalMinutes = autoSelectDefaultIntervalMinutes,
    this.preference = AutoSelectPreference.lowLatency,
    this.sizeMb = autoSelectDefaultSizeMb,
    this.testUpload = true,
    this.topCandidates = autoSelectDefaultTopCandidates,
    this.idleThresholdKbps = autoSelectDefaultIdleThresholdKbps,
    this.idleWindowSeconds = autoSelectDefaultIdleWindowSeconds,
    this.respectFilter = true,
    this.wifiOnly = true,
    this.switchScoreMargin = autoSelectDefaultSwitchMargin,
    this.manualCooldownMinutes = autoSelectDefaultManualCooldownMinutes,
    this.lastRunAt,
  });

  final bool enabled;
  final int intervalMinutes;
  final AutoSelectPreference preference;
  final int sizeMb;
  final bool testUpload;
  final int topCandidates;
  final int idleThresholdKbps;
  final int idleWindowSeconds;
  final bool respectFilter;
  final bool wifiOnly;
  final int switchScoreMargin;
  final int manualCooldownMinutes;
  final DateTime? lastRunAt;

  Duration get interval => Duration(minutes: intervalMinutes);

  int get idleThresholdBytesPerSec => idleThresholdKbps * 1024;

  int get downloadBytes => clampAutoSelectSizeMb(sizeMb) * 1024 * 1024;

  int get uploadBytes => testUpload ? downloadBytes : 0;

  int get totalMbPerNode =>
      clampAutoSelectSizeMb(sizeMb) * (testUpload ? 2 : 1);

  AutoSelectGroupConfig copyWith({
    bool? enabled,
    int? intervalMinutes,
    AutoSelectPreference? preference,
    int? sizeMb,
    bool? testUpload,
    int? topCandidates,
    int? idleThresholdKbps,
    int? idleWindowSeconds,
    bool? respectFilter,
    bool? wifiOnly,
    int? switchScoreMargin,
    int? manualCooldownMinutes,
    DateTime? lastRunAt,
    bool clearLastRunAt = false,
  }) {
    return AutoSelectGroupConfig(
      enabled: enabled ?? this.enabled,
      intervalMinutes: intervalMinutes != null
          ? clampAutoSelectIntervalMinutes(intervalMinutes)
          : this.intervalMinutes,
      preference: preference ?? this.preference,
      sizeMb: sizeMb != null ? clampAutoSelectSizeMb(sizeMb) : this.sizeMb,
      testUpload: testUpload ?? this.testUpload,
      topCandidates: topCandidates != null
          ? clampAutoSelectTopCandidates(topCandidates)
          : this.topCandidates,
      idleThresholdKbps: idleThresholdKbps != null
          ? clampAutoSelectIdleThresholdKbps(idleThresholdKbps)
          : this.idleThresholdKbps,
      idleWindowSeconds: idleWindowSeconds != null
          ? clampAutoSelectIdleWindowSeconds(idleWindowSeconds)
          : this.idleWindowSeconds,
      respectFilter: respectFilter ?? this.respectFilter,
      wifiOnly: wifiOnly ?? this.wifiOnly,
      switchScoreMargin: switchScoreMargin != null
          ? clampAutoSelectSwitchMargin(switchScoreMargin)
          : this.switchScoreMargin,
      manualCooldownMinutes: manualCooldownMinutes != null
          ? clampAutoSelectManualCooldownMinutes(manualCooldownMinutes)
          : this.manualCooldownMinutes,
      lastRunAt: clearLastRunAt ? null : (lastRunAt ?? this.lastRunAt),
    );
  }

  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'intervalMinutes': intervalMinutes,
    'preference': preference.name,
    'sizeMb': sizeMb,
    'testUpload': testUpload,
    'topCandidates': topCandidates,
    'idleThresholdKbps': idleThresholdKbps,
    'idleWindowSeconds': idleWindowSeconds,
    'respectFilter': respectFilter,
    'wifiOnly': wifiOnly,
    'switchScoreMargin': switchScoreMargin,
    'manualCooldownMinutes': manualCooldownMinutes,
    if (lastRunAt != null) 'lastRunAt': lastRunAt!.millisecondsSinceEpoch,
  };

  factory AutoSelectGroupConfig.fromJson(Map<String, Object?> json) {
    final rawPref = json['preference'];
    final preference = AutoSelectPreference.values.firstWhere(
      (item) => item.name == rawPref,
      orElse: () => AutoSelectPreference.lowLatency,
    );
    final rawLastRun = json['lastRunAt'];
    return AutoSelectGroupConfig(
      enabled: json['enabled'] is bool ? json['enabled']! as bool : false,
      intervalMinutes: json['intervalMinutes'] is num
          ? clampAutoSelectIntervalMinutes(
              (json['intervalMinutes']! as num).round(),
            )
          : autoSelectDefaultIntervalMinutes,
      preference: preference,
      sizeMb: json['sizeMb'] is num
          ? clampAutoSelectSizeMb((json['sizeMb']! as num).round())
          : autoSelectDefaultSizeMb,
      testUpload: json['testUpload'] is bool
          ? json['testUpload']! as bool
          : true,
      topCandidates: json['topCandidates'] is num
          ? clampAutoSelectTopCandidates(
              (json['topCandidates']! as num).round(),
            )
          : autoSelectDefaultTopCandidates,
      idleThresholdKbps: json['idleThresholdKbps'] is num
          ? clampAutoSelectIdleThresholdKbps(
              (json['idleThresholdKbps']! as num).round(),
            )
          : autoSelectDefaultIdleThresholdKbps,
      idleWindowSeconds: json['idleWindowSeconds'] is num
          ? clampAutoSelectIdleWindowSeconds(
              (json['idleWindowSeconds']! as num).round(),
            )
          : autoSelectDefaultIdleWindowSeconds,
      respectFilter: json['respectFilter'] is bool
          ? json['respectFilter']! as bool
          : true,
      wifiOnly: json['wifiOnly'] is bool ? json['wifiOnly']! as bool : true,
      switchScoreMargin: json['switchScoreMargin'] is num
          ? clampAutoSelectSwitchMargin(
              (json['switchScoreMargin']! as num).round(),
            )
          : autoSelectDefaultSwitchMargin,
      manualCooldownMinutes: json['manualCooldownMinutes'] is num
          ? clampAutoSelectManualCooldownMinutes(
              (json['manualCooldownMinutes']! as num).round(),
            )
          : autoSelectDefaultManualCooldownMinutes,
      lastRunAt: rawLastRun is num && rawLastRun > 0
          ? DateTime.fromMillisecondsSinceEpoch(rawLastRun.round())
          : null,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AutoSelectGroupConfig &&
            other.enabled == enabled &&
            other.intervalMinutes == intervalMinutes &&
            other.preference == preference &&
            other.sizeMb == sizeMb &&
            other.testUpload == testUpload &&
            other.topCandidates == topCandidates &&
            other.idleThresholdKbps == idleThresholdKbps &&
            other.idleWindowSeconds == idleWindowSeconds &&
            other.respectFilter == respectFilter &&
            other.wifiOnly == wifiOnly &&
            other.switchScoreMargin == switchScoreMargin &&
            other.manualCooldownMinutes == manualCooldownMinutes &&
            other.lastRunAt == lastRunAt;
  }

  @override
  int get hashCode => Object.hash(
    enabled,
    intervalMinutes,
    preference,
    sizeMb,
    testUpload,
    topCandidates,
    idleThresholdKbps,
    idleWindowSeconds,
    respectFilter,
    wifiOnly,
    switchScoreMargin,
    manualCooldownMinutes,
    lastRunAt,
  );
}

@immutable
class AutoSelectHistoryEntry {
  const AutoSelectHistoryEntry({
    required this.timestamp,
    required this.outcome,
    this.fromProxy,
    this.toProxy,
    this.fromScore,
    this.toScore,
    this.toDelayMs,
    this.toDownloadBps,
    this.toUploadBps,
    this.screenedCount = 0,
    this.speedTestedCount = 0,
  });

  final DateTime timestamp;
  final AutoSelectRunOutcome outcome;
  final String? fromProxy;
  final String? toProxy;
  final double? fromScore;
  final double? toScore;
  final int? toDelayMs;
  final double? toDownloadBps;
  final double? toUploadBps;
  final int screenedCount;
  final int speedTestedCount;

  Map<String, Object?> toJson() => {
    'timestamp': timestamp.millisecondsSinceEpoch,
    'outcome': outcome.name,
    if (fromProxy != null) 'fromProxy': fromProxy,
    if (toProxy != null) 'toProxy': toProxy,
    if (fromScore != null) 'fromScore': fromScore,
    if (toScore != null) 'toScore': toScore,
    if (toDelayMs != null) 'toDelayMs': toDelayMs,
    if (toDownloadBps != null) 'toDownloadBps': toDownloadBps,
    if (toUploadBps != null) 'toUploadBps': toUploadBps,
    'screenedCount': screenedCount,
    'speedTestedCount': speedTestedCount,
  };

  static AutoSelectHistoryEntry? fromJson(Object? raw) {
    if (raw is! Map) {
      return null;
    }
    final ts = raw['timestamp'];
    if (ts is! num || ts <= 0) {
      return null;
    }
    final rawOutcome = raw['outcome'];
    final outcome = AutoSelectRunOutcome.values.firstWhereOrNull(
      (item) => item.name == rawOutcome,
    );
    if (outcome == null) {
      return null;
    }
    return AutoSelectHistoryEntry(
      timestamp: DateTime.fromMillisecondsSinceEpoch(ts.round()),
      outcome: outcome,
      fromProxy: raw['fromProxy'] as String?,
      toProxy: raw['toProxy'] as String?,
      fromScore: (raw['fromScore'] as num?)?.toDouble(),
      toScore: (raw['toScore'] as num?)?.toDouble(),
      toDelayMs: (raw['toDelayMs'] as num?)?.round(),
      toDownloadBps: (raw['toDownloadBps'] as num?)?.toDouble(),
      toUploadBps: (raw['toUploadBps'] as num?)?.toDouble(),
      screenedCount: (raw['screenedCount'] as num?)?.round() ?? 0,
      speedTestedCount: (raw['speedTestedCount'] as num?)?.round() ?? 0,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AutoSelectHistoryEntry &&
            other.timestamp == timestamp &&
            other.outcome == outcome &&
            other.fromProxy == fromProxy &&
            other.toProxy == toProxy &&
            other.fromScore == fromScore &&
            other.toScore == toScore &&
            other.toDelayMs == toDelayMs &&
            other.toDownloadBps == toDownloadBps &&
            other.toUploadBps == toUploadBps &&
            other.screenedCount == screenedCount &&
            other.speedTestedCount == speedTestedCount;
  }

  @override
  int get hashCode => Object.hash(
    timestamp,
    outcome,
    fromProxy,
    toProxy,
    fromScore,
    toScore,
    toDelayMs,
    toDownloadBps,
    toUploadBps,
    screenedCount,
    speedTestedCount,
  );
}

@immutable
class AutoSelectHistoricalScore {
  const AutoSelectHistoricalScore({
    required this.score,
    required this.recordedAt,
  });

  final double score;
  final DateTime recordedAt;

  Map<String, Object?> toJson() => {
    'score': score,
    'recordedAt': recordedAt.millisecondsSinceEpoch,
  };

  static AutoSelectHistoricalScore? fromJson(Object? raw) {
    if (raw is! Map) {
      return null;
    }
    final score = raw['score'];
    final recordedAt = raw['recordedAt'];
    if (score is! num || recordedAt is! num || recordedAt <= 0) {
      return null;
    }
    return AutoSelectHistoricalScore(
      score: score.toDouble().clamp(0.0, 100.0),
      recordedAt: DateTime.fromMillisecondsSinceEpoch(recordedAt.round()),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AutoSelectHistoricalScore &&
            other.score == score &&
            other.recordedAt == recordedAt;
  }

  @override
  int get hashCode => Object.hash(score, recordedAt);
}

@immutable
class AutoSelectGroupRuntime {
  const AutoSelectGroupRuntime({
    this.phase = AutoSelectPhase.idle,
    this.completed = 0,
    this.total = 0,
    this.currentProxyName,
    this.waitingSince,
    this.manualOverrideUntil,
    this.manualOverrideProxy,
  });

  final AutoSelectPhase phase;
  final int completed;
  final int total;
  final String? currentProxyName;
  final DateTime? waitingSince;
  final DateTime? manualOverrideUntil;
  final String? manualOverrideProxy;

  bool get isRunning =>
      phase == AutoSelectPhase.delayScreening ||
      phase == AutoSelectPhase.speedTesting;

  bool get isWaiting =>
      phase == AutoSelectPhase.waitingIdle || phase == AutoSelectPhase.yielded;

  bool isManualCooldownActive(DateTime now, String? currentProxy) {
    final until = manualOverrideUntil;
    if (until == null || !now.isBefore(until)) {
      return false;
    }
    if (manualOverrideProxy == null || currentProxy == null) {
      return false;
    }
    return manualOverrideProxy == currentProxy;
  }

  AutoSelectGroupRuntime copyWith({
    AutoSelectPhase? phase,
    int? completed,
    int? total,
    String? currentProxyName,
    bool clearCurrentProxyName = false,
    DateTime? waitingSince,
    bool clearWaitingSince = false,
    DateTime? manualOverrideUntil,
    bool clearManualOverride = false,
    String? manualOverrideProxy,
  }) {
    return AutoSelectGroupRuntime(
      phase: phase ?? this.phase,
      completed: completed ?? this.completed,
      total: total ?? this.total,
      currentProxyName: clearCurrentProxyName
          ? null
          : (currentProxyName ?? this.currentProxyName),
      waitingSince: clearWaitingSince
          ? null
          : (waitingSince ?? this.waitingSince),
      manualOverrideUntil: clearManualOverride
          ? null
          : (manualOverrideUntil ?? this.manualOverrideUntil),
      manualOverrideProxy: clearManualOverride
          ? null
          : (manualOverrideProxy ?? this.manualOverrideProxy),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AutoSelectGroupRuntime &&
            other.phase == phase &&
            other.completed == completed &&
            other.total == total &&
            other.currentProxyName == currentProxyName &&
            other.waitingSince == waitingSince &&
            other.manualOverrideUntil == manualOverrideUntil &&
            other.manualOverrideProxy == manualOverrideProxy;
  }

  @override
  int get hashCode => Object.hash(
    phase,
    completed,
    total,
    currentProxyName,
    waitingSince,
    manualOverrideUntil,
    manualOverrideProxy,
  );
}

@immutable
class DelaySampleSummary {
  const DelaySampleSummary({
    required this.proxyName,
    required this.attempts,
    required this.validDelaysMs,
    required this.trimmedMeanMs,
    required this.lossRate,
    required this.jitterMs,
  });

  final String proxyName;
  final int attempts;
  final List<int> validDelaysMs;
  final double? trimmedMeanMs;
  final double lossRate;
  final double jitterMs;

  bool get isUsable => validDelaysMs.isNotEmpty && trimmedMeanMs != null;

  /// Lower cost means better candidate for Stage 2 speed testing.
  double get screeningRankCost {
    final mean = trimmedMeanMs;
    if (mean == null) {
      return double.infinity;
    }
    return mean + lossRate * 450.0 + jitterMs * 0.45;
  }
}

@immutable
class AutoSelectCandidateScore {
  const AutoSelectCandidateScore({
    required this.proxyName,
    required this.eligible,
    required this.totalScore,
    required this.rawScore,
    required this.latencyScore,
    required this.downloadScore,
    required this.uploadScore,
    required this.stabilityScore,
    required this.effectiveDelayMs,
    required this.downloadBps,
    required this.uploadBps,
    this.disqualifyReason,
  });

  final String proxyName;
  final bool eligible;
  final double totalScore;
  final double rawScore;
  final double latencyScore;
  final double downloadScore;
  final double uploadScore;
  final double stabilityScore;
  final int effectiveDelayMs;
  final double downloadBps;
  final double uploadBps;
  final String? disqualifyReason;
}

@immutable
class AutoSelectDecision {
  const AutoSelectDecision({
    required this.outcome,
    required this.shouldSwitch,
    required this.closeExistingConnections,
    this.targetProxyName,
    this.currentScore,
    this.bestScore,
    this.ranked = const [],
  });

  final AutoSelectRunOutcome outcome;
  final bool shouldSwitch;
  final bool closeExistingConnections;
  final String? targetProxyName;
  final AutoSelectCandidateScore? currentScore;
  final AutoSelectCandidateScore? bestScore;
  final List<AutoSelectCandidateScore> ranked;
}

const _configsEquality = MapEquality<String, AutoSelectGroupConfig>();
const _historyEquality = DeepCollectionEquality();
const _scoresEquality = DeepCollectionEquality();
const _runtimeEquality = MapEquality<String, AutoSelectGroupRuntime>();

@immutable
class AutoSelectState {
  const AutoSelectState({
    this.configs = const {},
    this.histories = const {},
    this.historicalScores = const {},
    this.runtimes = const {},
    this.activeGroupKey,
  });

  final Map<String, AutoSelectGroupConfig> configs;
  final Map<String, List<AutoSelectHistoryEntry>> histories;
  final Map<String, Map<String, AutoSelectHistoricalScore>> historicalScores;
  final Map<String, AutoSelectGroupRuntime> runtimes;
  final String? activeGroupKey;

  AutoSelectGroupConfig configFor(int? profileId, String groupName) {
    return configs[autoSelectGroupKey(profileId, groupName)] ??
        const AutoSelectGroupConfig();
  }

  AutoSelectGroupRuntime runtimeFor(int? profileId, String groupName) {
    return runtimes[autoSelectGroupKey(profileId, groupName)] ??
        const AutoSelectGroupRuntime();
  }

  List<AutoSelectHistoryEntry> historyFor(int? profileId, String groupName) {
    return histories[autoSelectGroupKey(profileId, groupName)] ?? const [];
  }

  Map<String, AutoSelectHistoricalScore> scoresFor(
    int? profileId,
    String groupName,
  ) {
    return historicalScores[autoSelectGroupKey(profileId, groupName)] ??
        const {};
  }

  bool get isAnyRunning => activeGroupKey != null;

  AutoSelectState copyWith({
    Map<String, AutoSelectGroupConfig>? configs,
    Map<String, List<AutoSelectHistoryEntry>>? histories,
    Map<String, Map<String, AutoSelectHistoricalScore>>? historicalScores,
    Map<String, AutoSelectGroupRuntime>? runtimes,
    String? activeGroupKey,
    bool clearActiveGroupKey = false,
  }) {
    return AutoSelectState(
      configs: configs ?? this.configs,
      histories: histories ?? this.histories,
      historicalScores: historicalScores ?? this.historicalScores,
      runtimes: runtimes ?? this.runtimes,
      activeGroupKey: clearActiveGroupKey
          ? null
          : (activeGroupKey ?? this.activeGroupKey),
    );
  }

  Map<String, Object?> toPersistedJson() {
    return {
      if (configs.isNotEmpty)
        'configs': {
          for (final entry in configs.entries) entry.key: entry.value.toJson(),
        },
      if (histories.isNotEmpty)
        'histories': {
          for (final entry in histories.entries)
            if (entry.value.isNotEmpty)
              entry.key: [for (final item in entry.value) item.toJson()],
        },
      if (historicalScores.isNotEmpty)
        'historicalScores': {
          for (final entry in historicalScores.entries)
            if (entry.value.isNotEmpty)
              entry.key: {
                for (final scoreEntry in entry.value.entries)
                  scoreEntry.key: scoreEntry.value.toJson(),
              },
        },
    };
  }

  factory AutoSelectState.fromPersistedJson(Map<String, Object?> json) {
    final configs = <String, AutoSelectGroupConfig>{};
    final rawConfigs = json['configs'];
    if (rawConfigs is Map) {
      for (final entry in rawConfigs.entries) {
        final value = entry.value;
        if (value is Map) {
          configs[entry.key.toString()] = AutoSelectGroupConfig.fromJson(
            value.cast<String, Object?>(),
          );
        }
      }
    }
    final histories = <String, List<AutoSelectHistoryEntry>>{};
    final rawHistories = json['histories'];
    if (rawHistories is Map) {
      for (final entry in rawHistories.entries) {
        final rawList = entry.value;
        if (rawList is List) {
          final parsed = <AutoSelectHistoryEntry>[];
          for (final item in rawList) {
            final parsedItem = AutoSelectHistoryEntry.fromJson(item);
            if (parsedItem != null) {
              parsed.add(parsedItem);
            }
          }
          if (parsed.isNotEmpty) {
            histories[entry.key
                .toString()] = List<AutoSelectHistoryEntry>.unmodifiable(
              parsed.take(autoSelectMaxHistoryPerGroup),
            );
          }
        }
      }
    }
    final historicalScores = <String, Map<String, AutoSelectHistoricalScore>>{};
    final rawScores = json['historicalScores'];
    if (rawScores is Map) {
      for (final entry in rawScores.entries) {
        final rawMap = entry.value;
        if (rawMap is Map) {
          final parsedMap = <String, AutoSelectHistoricalScore>{};
          for (final sub in rawMap.entries) {
            final parsedScore = AutoSelectHistoricalScore.fromJson(sub.value);
            if (parsedScore != null) {
              parsedMap[sub.key.toString()] = parsedScore;
            }
          }
          if (parsedMap.isNotEmpty) {
            historicalScores[entry.key.toString()] =
                Map<String, AutoSelectHistoricalScore>.unmodifiable(parsedMap);
          }
        }
      }
    }
    return AutoSelectState(
      configs: Map<String, AutoSelectGroupConfig>.unmodifiable(configs),
      histories: Map<String, List<AutoSelectHistoryEntry>>.unmodifiable(
        histories,
      ),
      historicalScores:
          Map<String, Map<String, AutoSelectHistoricalScore>>.unmodifiable(
            historicalScores,
          ),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AutoSelectState &&
            other.activeGroupKey == activeGroupKey &&
            _configsEquality.equals(other.configs, configs) &&
            _historyEquality.equals(other.histories, histories) &&
            _scoresEquality.equals(other.historicalScores, historicalScores) &&
            _runtimeEquality.equals(other.runtimes, runtimes);
  }

  @override
  int get hashCode => Object.hash(
    activeGroupKey,
    _configsEquality.hash(configs),
    _historyEquality.hash(histories),
    _scoresEquality.hash(historicalScores),
    _runtimeEquality.hash(runtimes),
  );
}
