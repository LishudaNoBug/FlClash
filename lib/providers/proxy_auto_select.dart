import 'dart:async';
import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'action.dart';
import 'ai_auto_probe.dart';
import 'app.dart';
import 'config.dart';
import 'core.dart';
import 'proxy_group_prefs.dart';
import 'proxy_speed_test.dart';
import 'state.dart';

const _stage1Concurrency = 8;
const _stage1DelayTimeoutMs = 5000;
const _defaultSettleDuration = Duration(seconds: 60);
const _defaultSampleSpacing = Duration(milliseconds: 250);
const _waitingRetryInterval = Duration(seconds: 30);

@immutable
class NetworkConnectivitySnapshot {
  const NetworkConnectivitySnapshot({this.isWifi, this.lastChangedAt});

  final bool? isWifi;
  final DateTime? lastChangedAt;
}

class NetworkWifiNotifier extends Notifier<NetworkConnectivitySnapshot> {
  @override
  NetworkConnectivitySnapshot build() => const NetworkConnectivitySnapshot();

  void update({required bool isWifi, DateTime? at}) {
    final now = at ?? ref.read(autoSelectClockProvider)();
    state = NetworkConnectivitySnapshot(isWifi: isWifi, lastChangedAt: now);
  }
}

final networkWifiProvider =
    NotifierProvider<NetworkWifiNotifier, NetworkConnectivitySnapshot>(
      NetworkWifiNotifier.new,
    );

final autoSelectClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

final autoSelectSettleDurationProvider = Provider<Duration>(
  (ref) => _defaultSettleDuration,
);

final autoSelectDelaySampleSpacingProvider = Provider<Duration>(
  (ref) => _defaultSampleSpacing,
);

final autoSelectIsAndroidProvider = Provider<bool>((ref) => system.isAndroid);

class _ActiveAutoSelectRun {
  _ActiveAutoSelectRun({
    required this.generation,
    required this.groupKey,
    required this.profileId,
    required this.groupName,
    required this.bypassIdleCheck,
    required this.idleThresholdBytesPerSec,
  });

  final int generation;
  final String groupKey;
  final int profileId;
  final String groupName;
  final bool bypassIdleCheck;
  final int idleThresholdBytesPerSec;

  bool inSpeedTestPhase = false;
  bool yielded = false;
  String? activeSpeedTestId;
}

class _YieldCheckpoint {
  const _YieldCheckpoint({
    required this.profileId,
    required this.groupName,
    required this.createdAt,
    required this.screenedCount,
    required this.stage1Summaries,
    required this.remainingProxies,
    required this.speedResults,
    required this.totalSpeedTargets,
  });

  final int profileId;
  final String groupName;
  final DateTime createdAt;
  final int screenedCount;
  final Map<String, DelaySampleSummary> stage1Summaries;
  final List<String> remainingProxies;
  final Map<String, SpeedTestResult> speedResults;
  final int totalSpeedTargets;

  bool isFresh(DateTime now) {
    final age = now.difference(createdAt);
    return !age.isNegative &&
        age.inMinutes < autoSelectCheckpointMaxAgeMinutes &&
        remainingProxies.isNotEmpty;
  }
}

class ProxyAutoSelectController extends Notifier<AutoSelectState> {
  Timer? _scheduleTimer;
  Timer? _waitingCheckTimer;
  int _generation = 0;
  int _testSeq = 0;
  DateTime? _connectedAt;
  _ActiveAutoSelectRun? _activeRun;
  final Map<String, _YieldCheckpoint> _checkpoints = {};

  @override
  AutoSelectState build() {
    ref.onDispose(() {
      _cancelTimers();
      _abortActiveRun(clearCheckpoints: true);
    });

    if (ref.read(coreStatusProvider) == CoreStatus.connected) {
      _connectedAt = ref.read(autoSelectClockProvider)();
    }

    ref.listen(coreStatusProvider, (prev, next) {
      if (prev == next) {
        return;
      }
      if (next == CoreStatus.connected) {
        _connectedAt = ref.read(autoSelectClockProvider)();
        _syncSchedule();
      } else {
        _connectedAt = null;
        _abortActiveRun(clearCheckpoints: true);
        _cancelTimers();
      }
    });

    ref.listen(currentProfileIdProvider, (prev, next) {
      if (prev == next) {
        return;
      }
      _abortActiveRun(clearCheckpoints: true);
      _syncSchedule();
    });

    ref.listen(networkWifiProvider, (prev, next) {
      if (prev?.isWifi != next.isWifi ||
          prev?.lastChangedAt != next.lastChangedAt) {
        _syncSchedule();
      }
    });

    ref.listen(trafficsProvider, (_, next) {
      _onTrafficTick(next.list);
    });

    ref.listen(proxySpeedTestProvider.select((s) => s.isRunning), (prev, next) {
      if (next && prev != true) {
        // Always give priority to user-initiated manual speed tests.
        final active = _activeRun;
        if (active != null && !active.bypassIdleCheck) {
          _yieldActiveRun();
        }
      } else if (!next && prev == true) {
        _tryDispatchWaitingGroup();
      }
    });

    ref.listen(aiAutoProbeProvider.select((s) => s.isProbing), (prev, next) {
      if (next && prev != true) {
        final active = _activeRun;
        if (active != null && !active.bypassIdleCheck) {
          _yieldActiveRun();
        }
      } else if (!next && prev == true) {
        _tryDispatchWaitingGroup();
      }
    });

    ref.listen(pendingPurityTestsProvider.select((s) => s.isNotEmpty), (
      prev,
      next,
    ) {
      if (!next && prev == true) {
        _tryDispatchWaitingGroup();
      }
    });

    ref.listen(purityTestingGroupsProvider.select((s) => s.isNotEmpty), (
      prev,
      next,
    ) {
      if (!next && prev == true) {
        _tryDispatchWaitingGroup();
      }
    });

    ref.listen(pendingDelayTestsProvider.select((s) => s.isNotEmpty), (
      prev,
      next,
    ) {
      if (!next && prev == true) {
        _tryDispatchWaitingGroup();
      }
    });

    return const AutoSelectState();
  }

  void _cancelTimers() {
    _scheduleTimer?.cancel();
    _scheduleTimer = null;
    _waitingCheckTimer?.cancel();
    _waitingCheckTimer = null;
  }

  void _persist() {
    unawaited(preferences.saveAutoSelectPrefs(state.toPersistedJson()));
  }

  void seed(AutoSelectState initial) {
    state = initial.copyWith(runtimes: const {}, clearActiveGroupKey: true);
    _syncSchedule();
  }

  void setEnabled(int? profileId, String groupName, bool enabled) {
    final current = state.configFor(profileId, groupName);
    if (current.enabled == enabled) {
      return;
    }
    updateGroupConfig(profileId, groupName, current.copyWith(enabled: enabled));
  }

  void setIntervalMinutes(
    int? profileId,
    String groupName,
    int minutes, {
    bool? enabled,
  }) {
    final current = state.configFor(profileId, groupName);
    updateGroupConfig(
      profileId,
      groupName,
      current.copyWith(
        intervalMinutes: minutes,
        enabled: enabled ?? current.enabled,
      ),
    );
  }

  void updateGroupConfig(
    int? profileId,
    String groupName,
    AutoSelectGroupConfig config,
  ) {
    if (profileId == null) {
      return;
    }
    final key = autoSelectGroupKey(profileId, groupName);
    final nextConfigs = Map<String, AutoSelectGroupConfig>.of(state.configs)
      ..[key] = config;
    final nextRuntimes = Map<String, AutoSelectGroupRuntime>.of(state.runtimes);
    if (!config.enabled) {
      _checkpoints.remove(key);
      if (_activeRun?.groupKey == key) {
        _abortActiveRun(clearCheckpoints: false);
      }
      final existing = nextRuntimes[key];
      if (existing != null) {
        nextRuntimes[key] = existing.copyWith(
          phase: AutoSelectPhase.idle,
          completed: 0,
          total: 0,
          clearCurrentProxyName: true,
          clearWaitingSince: true,
        );
      }
    }
    state = state.copyWith(
      configs: Map<String, AutoSelectGroupConfig>.unmodifiable(nextConfigs),
      runtimes: Map<String, AutoSelectGroupRuntime>.unmodifiable(nextRuntimes),
    );
    _persist();
    _syncSchedule();
  }

  void clearHistory(int? profileId, String groupName) {
    if (profileId == null) {
      return;
    }
    final key = autoSelectGroupKey(profileId, groupName);
    if (!state.histories.containsKey(key)) {
      return;
    }
    final nextHistories = Map<String, List<AutoSelectHistoryEntry>>.of(
      state.histories,
    )..remove(key);
    state = state.copyWith(
      histories: Map<String, List<AutoSelectHistoryEntry>>.unmodifiable(
        nextHistories,
      ),
    );
    _persist();
  }

  void removeProfile(int profileId) {
    final prefix = '$profileId\x00';
    final nextConfigs = {
      for (final entry in state.configs.entries)
        if (!entry.key.startsWith(prefix)) entry.key: entry.value,
    };
    final nextHistories = {
      for (final entry in state.histories.entries)
        if (!entry.key.startsWith(prefix)) entry.key: entry.value,
    };
    final nextScores = {
      for (final entry in state.historicalScores.entries)
        if (!entry.key.startsWith(prefix)) entry.key: entry.value,
    };
    final nextRuntimes = {
      for (final entry in state.runtimes.entries)
        if (!entry.key.startsWith(prefix)) entry.key: entry.value,
    };
    _checkpoints.removeWhere((key, _) => key.startsWith(prefix));
    if (_activeRun?.profileId == profileId) {
      _abortActiveRun(clearCheckpoints: false);
    }
    state = state.copyWith(
      configs: Map<String, AutoSelectGroupConfig>.unmodifiable(nextConfigs),
      histories: Map<String, List<AutoSelectHistoryEntry>>.unmodifiable(
        nextHistories,
      ),
      historicalScores:
          Map<String, Map<String, AutoSelectHistoricalScore>>.unmodifiable(
            nextScores,
          ),
      runtimes: Map<String, AutoSelectGroupRuntime>.unmodifiable(nextRuntimes),
    );
    _persist();
    _syncSchedule();
  }

  void recordManualSelection(
    int? profileId,
    String groupName,
    String proxyName,
  ) {
    if (profileId == null || proxyName.isEmpty) {
      return;
    }
    final config = state.configFor(profileId, groupName);
    if (!config.enabled || config.manualCooldownMinutes <= 0) {
      return;
    }
    final key = autoSelectGroupKey(profileId, groupName);
    final now = ref.read(autoSelectClockProvider)();
    final until = now.add(Duration(minutes: config.manualCooldownMinutes));
    _updateRuntime(
      key,
      (rt) => rt.copyWith(
        manualOverrideUntil: until,
        manualOverrideProxy: proxyName,
      ),
    );
  }

  void stop({int? profileId, String? groupName}) {
    if (profileId != null && groupName != null) {
      final key = autoSelectGroupKey(profileId, groupName);
      _checkpoints.remove(key);
      if (_activeRun?.groupKey == key) {
        _abortActiveRun(clearCheckpoints: false);
      }
      _updateRuntime(
        key,
        (rt) => rt.copyWith(
          phase: AutoSelectPhase.idle,
          completed: 0,
          total: 0,
          clearCurrentProxyName: true,
          clearWaitingSince: true,
        ),
      );
      _syncSchedule();
      return;
    }
    _abortActiveRun(clearCheckpoints: true);
    _syncSchedule();
  }

  Future<void> runNow({
    required int? profileId,
    required String groupName,
    bool bypassIdleCheck = true,
  }) async {
    if (!ref.mounted || profileId == null) {
      return;
    }
    if (ref.read(coreStatusProvider) != CoreStatus.connected) {
      return;
    }
    if (ref.read(currentProfileIdProvider) != profileId) {
      return;
    }
    if (bypassIdleCheck) {
      // User explicitly clicked "run now": cancel any lower-priority run and
      // ignore stale yield checkpoints so we perform a full fresh pass.
      _abortActiveRun(clearCheckpoints: false);
      _checkpoints.remove(autoSelectGroupKey(profileId, groupName));
    }
    await _executeGroup(
      profileId: profileId,
      groupName: groupName,
      bypassIdleCheck: bypassIdleCheck,
    );
  }

  bool get _hasConflictingActivity {
    return ref.read(proxySpeedTestProvider).isRunning ||
        ref.read(aiAutoProbeProvider).isProbing ||
        ref.read(pendingPurityTestsProvider).isNotEmpty ||
        ref.read(purityTestingGroupsProvider).isNotEmpty ||
        ref.read(pendingDelayTestsProvider).isNotEmpty;
  }

  bool _isWithinSettleWindow(DateTime now) {
    final settle = ref.read(autoSelectSettleDurationProvider);
    if (settle <= Duration.zero) {
      return false;
    }
    final connectedAt = _connectedAt;
    if (connectedAt != null && now.difference(connectedAt) < settle) {
      return true;
    }
    final netChangedAt = ref.read(networkWifiProvider).lastChangedAt;
    if (netChangedAt != null && now.difference(netChangedAt) < settle) {
      return true;
    }
    return false;
  }

  bool _isBlockedByNonWifi(AutoSelectGroupConfig config) {
    if (!ref.read(autoSelectIsAndroidProvider) || !config.wifiOnly) {
      return false;
    }
    final isWifi = ref.read(networkWifiProvider).isWifi;
    return isWifi == false;
  }

  void _onTrafficTick(List<Traffic> samples) {
    if (!ref.mounted) {
      return;
    }
    final active = _activeRun;
    if (active != null &&
        !active.bypassIdleCheck &&
        active.inSpeedTestPhase &&
        !active.yielded) {
      if (shouldYieldForTraffic(
        samples,
        idleThresholdBytesPerSec: active.idleThresholdBytesPerSec,
      )) {
        _yieldActiveRun();
      }
      return;
    }
    if (_activeRun == null) {
      _tryDispatchWaitingGroup(trafficSamples: samples);
    }
  }

  void _yieldActiveRun() {
    final active = _activeRun;
    if (active == null || active.yielded) {
      return;
    }
    active.yielded = true;
    final testId = active.activeSpeedTestId;
    if (testId != null) {
      unawaited(
        ref
            .read(coreHandlerProvider)
            .cancelSpeedTest(testId: testId)
            .catchError((Object _) {}),
      );
    }
  }

  void _abortActiveRun({required bool clearCheckpoints}) {
    final active = _activeRun;
    _generation++;
    _activeRun = null;
    if (clearCheckpoints) {
      _checkpoints.clear();
    }
    if (active != null) {
      final testId = active.activeSpeedTestId;
      if (testId != null) {
        unawaited(
          ref
              .read(coreHandlerProvider)
              .cancelSpeedTest(testId: testId)
              .catchError((Object _) {}),
        );
      }
      if (ref.mounted) {
        _updateRuntime(
          active.groupKey,
          (rt) => rt.copyWith(
            phase: AutoSelectPhase.idle,
            completed: 0,
            total: 0,
            clearCurrentProxyName: true,
            clearWaitingSince: true,
          ),
          clearActiveGroupKey: state.activeGroupKey == active.groupKey,
        );
      }
    } else if (ref.mounted && state.activeGroupKey != null) {
      state = state.copyWith(clearActiveGroupKey: true);
    }
  }

  void _syncSchedule() {
    _cancelTimers();
    if (!ref.mounted) {
      return;
    }
    if (ref.read(coreStatusProvider) != CoreStatus.connected) {
      return;
    }
    final profileId = ref.read(currentProfileIdProvider);
    if (profileId == null) {
      return;
    }
    final now = ref.read(autoSelectClockProvider)();
    final prefix = '$profileId\x00';
    Duration? soonestDelay;
    var hasWaiting = false;

    for (final entry in state.configs.entries) {
      if (!entry.key.startsWith(prefix)) {
        continue;
      }
      final config = entry.value;
      if (!config.enabled) {
        continue;
      }
      final groupName = entry.key.substring(prefix.length);
      final runtime = state.runtimeFor(profileId, groupName);
      if (runtime.isWaiting) {
        hasWaiting = true;
        continue;
      }
      final checkpoint = _checkpoints[entry.key];
      if (checkpoint != null && checkpoint.isFresh(now)) {
        hasWaiting = true;
        continue;
      }
      final lastRun = config.lastRunAt;
      final Duration delay;
      if (lastRun == null) {
        delay = Duration.zero;
      } else {
        final elapsed = now.difference(lastRun);
        delay = elapsed.isNegative
            ? config.interval
            : (elapsed >= config.interval
                  ? Duration.zero
                  : config.interval - elapsed);
      }
      if (soonestDelay == null || delay < soonestDelay) {
        soonestDelay = delay;
      }
    }

    if (soonestDelay != null) {
      _scheduleTimer = Timer(soonestDelay, () {
        _scheduleTimer = null;
        _scheduleDueGroups();
      });
    }
    if (hasWaiting) {
      _ensureWaitingTimer();
      _tryDispatchWaitingGroup();
    }
  }

  void _ensureWaitingTimer() {
    if (_waitingCheckTimer != null) {
      return;
    }
    _waitingCheckTimer = Timer.periodic(_waitingRetryInterval, (_) {
      _tryDispatchWaitingGroup();
    });
  }

  void _scheduleDueGroups() {
    if (!ref.mounted || ref.read(coreStatusProvider) != CoreStatus.connected) {
      return;
    }
    final profileId = ref.read(currentProfileIdProvider);
    if (profileId == null) {
      return;
    }
    final now = ref.read(autoSelectClockProvider)();
    final prefix = '$profileId\x00';
    var markedAny = false;
    for (final entry in state.configs.entries) {
      if (!entry.key.startsWith(prefix) || !entry.value.enabled) {
        continue;
      }
      final config = entry.value;
      final groupName = entry.key.substring(prefix.length);
      final runtime = state.runtimeFor(profileId, groupName);
      if (runtime.isRunning || runtime.isWaiting) {
        continue;
      }
      final isDue =
          config.lastRunAt == null ||
          now.difference(config.lastRunAt!) >= config.interval;
      if (!isDue) {
        continue;
      }
      _updateRuntime(
        entry.key,
        (rt) => rt.copyWith(
          phase: AutoSelectPhase.waitingIdle,
          waitingSince: rt.waitingSince ?? now,
        ),
      );
      markedAny = true;
    }
    if (markedAny) {
      _ensureWaitingTimer();
      _tryDispatchWaitingGroup();
    }
    _syncNextUpcomingTimer();
  }

  void _syncNextUpcomingTimer() {
    _scheduleTimer?.cancel();
    _scheduleTimer = null;
    if (!ref.mounted || ref.read(coreStatusProvider) != CoreStatus.connected) {
      return;
    }
    final profileId = ref.read(currentProfileIdProvider);
    if (profileId == null) {
      return;
    }
    final now = ref.read(autoSelectClockProvider)();
    final prefix = '$profileId\x00';
    Duration? soonest;
    for (final entry in state.configs.entries) {
      if (!entry.key.startsWith(prefix) || !entry.value.enabled) {
        continue;
      }
      final groupName = entry.key.substring(prefix.length);
      final runtime = state.runtimeFor(profileId, groupName);
      if (runtime.isRunning || runtime.isWaiting) {
        continue;
      }
      final lastRun = entry.value.lastRunAt;
      if (lastRun == null) {
        continue;
      }
      final remaining = entry.value.interval - now.difference(lastRun);
      final safeDelay = remaining.isNegative
          ? const Duration(seconds: 5)
          : remaining;
      if (soonest == null || safeDelay < soonest) {
        soonest = safeDelay;
      }
    }
    if (soonest != null) {
      _scheduleTimer = Timer(soonest, () {
        _scheduleTimer = null;
        _scheduleDueGroups();
      });
    }
  }

  void _tryDispatchWaitingGroup({List<Traffic>? trafficSamples}) {
    if (!ref.mounted || _activeRun != null) {
      return;
    }
    if (ref.read(coreStatusProvider) != CoreStatus.connected) {
      return;
    }
    final profileId = ref.read(currentProfileIdProvider);
    if (profileId == null) {
      return;
    }
    final now = ref.read(autoSelectClockProvider)();
    if (_isWithinSettleWindow(now) || _hasConflictingActivity) {
      return;
    }
    final samples = trafficSamples ?? ref.read(trafficsProvider).list;
    final prefix = '$profileId\x00';
    var stillWaiting = false;

    for (final entry in state.configs.entries) {
      if (!entry.key.startsWith(prefix) || !entry.value.enabled) {
        continue;
      }
      final config = entry.value;
      final groupName = entry.key.substring(prefix.length);
      final runtime = state.runtimeFor(profileId, groupName);
      if (!runtime.isWaiting) {
        continue;
      }
      stillWaiting = true;
      if (_isBlockedByNonWifi(config)) {
        continue;
      }
      final idle = isTrafficWindowIdle(
        samples,
        thresholdBytesPerSec: config.idleThresholdBytesPerSec,
        windowSeconds: config.idleWindowSeconds,
      );
      if (!idle) {
        continue;
      }
      unawaited(
        _executeGroup(
          profileId: profileId,
          groupName: groupName,
          bypassIdleCheck: false,
        ),
      );
      return;
    }

    if (!stillWaiting) {
      _waitingCheckTimer?.cancel();
      _waitingCheckTimer = null;
    }
  }

  Future<void> _executeGroup({
    required int profileId,
    required String groupName,
    required bool bypassIdleCheck,
  }) async {
    if (!ref.mounted || _activeRun != null) {
      return;
    }
    final key = autoSelectGroupKey(profileId, groupName);
    final config = state.configFor(profileId, groupName);
    final now = ref.read(autoSelectClockProvider)();

    if (!bypassIdleCheck && _isBlockedByNonWifi(config)) {
      _recordRunOutcome(
        profileId: profileId,
        groupName: groupName,
        entry: AutoSelectHistoryEntry(
          timestamp: now,
          outcome: AutoSelectRunOutcome.skippedNonWifi,
        ),
        updateLastRunAt: false,
      );
      return;
    }

    final allGroups = ref.read(groupsProvider);
    final group = allGroups.getGroup(groupName);
    if (group == null) {
      _resetRuntimeIdle(key);
      return;
    }

    final candidates = _collectCandidates(
      profileId: profileId,
      group: group,
      allGroups: allGroups,
      respectFilter: config.respectFilter,
    );
    if (candidates.isEmpty) {
      _recordRunOutcome(
        profileId: profileId,
        groupName: groupName,
        entry: AutoSelectHistoryEntry(
          timestamp: now,
          outcome: AutoSelectRunOutcome.skippedNoCandidates,
        ),
        updateLastRunAt: true,
      );
      _resetRuntimeIdle(key);
      return;
    }

    final gen = ++_generation;
    final run = _ActiveAutoSelectRun(
      generation: gen,
      groupKey: key,
      profileId: profileId,
      groupName: groupName,
      bypassIdleCheck: bypassIdleCheck,
      idleThresholdBytesPerSec: config.idleThresholdBytesPerSec,
    );
    _activeRun = run;

    final selectedMap = ref.read(currentProfileProvider)?.selectedMap ?? {};
    final currentProxyName = group.getCurrentSelectedName(
      selectedMap[groupName] ?? '',
    );

    try {
      final existingCheckpoint = _checkpoints.remove(key);
      final useCheckpoint =
          !bypassIdleCheck &&
          existingCheckpoint != null &&
          existingCheckpoint.isFresh(now);

      Map<String, DelaySampleSummary> stage1Summaries;
      List<String> stage2Queue;
      Map<String, SpeedTestResult> speedResults;
      int screenedCount;
      int totalSpeedTargets;

      if (useCheckpoint) {
        stage1Summaries = Map<String, DelaySampleSummary>.of(
          existingCheckpoint.stage1Summaries,
        );
        stage2Queue = List<String>.of(existingCheckpoint.remainingProxies);
        speedResults = Map<String, SpeedTestResult>.of(
          existingCheckpoint.speedResults,
        );
        screenedCount = existingCheckpoint.screenedCount;
        totalSpeedTargets = existingCheckpoint.totalSpeedTargets;
      } else {
        // Stage 1: Multi-sample delay screening (4 samples, trimmed mean).
        _updateRuntime(
          key,
          (rt) => rt.copyWith(
            phase: AutoSelectPhase.delayScreening,
            completed: 0,
            total: candidates.length,
            clearCurrentProxyName: true,
            clearWaitingSince: true,
          ),
          activeGroupKey: key,
        );

        final testUrl = ref.read(realTestUrlProvider(group.testUrl));
        stage1Summaries = await _runStage1DelayScreening(
          run: run,
          candidates: candidates,
          testUrl: testUrl,
        );
        if (!_isRunCurrent(run)) {
          return;
        }
        screenedCount = candidates.length;
        stage2Queue = selectStage2Candidates(
          summaries: stage1Summaries.values.toList(),
          topN: config.topCandidates,
          currentProxyName: currentProxyName,
        );
        speedResults = <String, SpeedTestResult>{};
        totalSpeedTargets = stage2Queue.length;
      }

      if (stage2Queue.isEmpty && speedResults.isEmpty) {
        _finishRunWithAllFailed(
          profileId: profileId,
          groupName: groupName,
          screenedCount: screenedCount,
          speedTestedCount: 0,
          showBanner: bypassIdleCheck,
        );
        return;
      }

      // Stage 2: Serial lightweight speed tests with real-time traffic yield.
      run.inSpeedTestPhase = true;
      final speedConfig = ref.read(speedTestConfigProvider);
      final phaseTimeoutMs = math.min(
        speedConfig.phaseTimeoutMs,
        autoSelectDefaultPhaseTimeoutSeconds * 1000,
      );

      final remaining = List<String>.of(stage2Queue);
      while (remaining.isNotEmpty) {
        if (!_isRunCurrent(run)) {
          return;
        }
        if (run.yielded) {
          _saveYieldCheckpoint(
            key: key,
            profileId: profileId,
            groupName: groupName,
            screenedCount: screenedCount,
            stage1Summaries: stage1Summaries,
            remainingProxies: remaining,
            speedResults: speedResults,
            totalSpeedTargets: totalSpeedTargets,
          );
          return;
        }

        final proxyName = remaining.first;
        _updateRuntime(
          key,
          (rt) => rt.copyWith(
            phase: AutoSelectPhase.speedTesting,
            completed: speedResults.length,
            total: totalSpeedTargets,
            currentProxyName: proxyName,
            clearWaitingSince: true,
          ),
          activeGroupKey: key,
        );

        final testId = 'auto-st-${++_testSeq}';
        run.activeSpeedTestId = testId;
        SpeedTestResult result;
        try {
          result = await ref
              .read(coreHandlerProvider)
              .speedTest(
                SpeedTestParams(
                  testId: testId,
                  proxyName: proxyName,
                  groupName: groupName,
                  landingProxyName: speedConfig.landingProxyName,
                  url: speedConfig.effectiveUrl,
                  token: speedConfig.isUsingBuiltInServer
                      ? ''
                      : speedConfig.token.trim(),
                  downloadBytes: config.downloadBytes,
                  uploadBytes: config.uploadBytes,
                  phaseTimeout: phaseTimeoutMs,
                  skipCertVerify: speedConfig.skipCertVerify,
                ),
              );
        } catch (error) {
          result = SpeedTestResult(
            proxyName: proxyName,
            url: speedConfig.effectiveUrl,
            error: 'failed',
            message: compactError(error),
            testedAt: ref.read(autoSelectClockProvider)(),
          );
        } finally {
          if (run.activeSpeedTestId == testId) {
            run.activeSpeedTestId = null;
          }
        }

        if (!_isRunCurrent(run)) {
          return;
        }
        if (run.yielded || result.isCancelled) {
          _saveYieldCheckpoint(
            key: key,
            profileId: profileId,
            groupName: groupName,
            screenedCount: screenedCount,
            stage1Summaries: stage1Summaries,
            remainingProxies: remaining,
            speedResults: speedResults,
            totalSpeedTargets: totalSpeedTargets,
          );
          return;
        }

        remaining.removeAt(0);
        speedResults[proxyName] = result;
        ref
            .read(proxySpeedTestProvider.notifier)
            .recordExternalResult(
              profileId: profileId,
              result: result,
              bumpSort: remaining.isEmpty,
            );
      }

      run.inSpeedTestPhase = false;
      if (!_isRunCurrent(run)) {
        return;
      }

      // Stage 3: Composite scoring, historical smoothing & anti-flapping switch.
      final completedAt = ref.read(autoSelectClockProvider)();
      final previousScores = state.scoresFor(profileId, groupName);
      final candidateScores = <AutoSelectCandidateScore>[];
      final nextHistoricalScores = Map<String, AutoSelectHistoricalScore>.of(
        previousScores,
      );

      for (final entry in speedResults.entries) {
        final summary =
            stage1Summaries[entry.key] ??
            summarizeDelaySamples(entry.key, const []);
        final scored = scoreCandidate(
          delay: summary,
          speed: entry.value,
          config: config,
          historical: previousScores[entry.key],
          now: completedAt,
        );
        candidateScores.add(scored);
        if (scored.eligible) {
          nextHistoricalScores[entry.key] = AutoSelectHistoricalScore(
            score: scored.totalScore,
            recordedAt: completedAt,
          );
        }
      }

      // Prune stale historical scores older than max age.
      nextHistoricalScores.removeWhere(
        (_, value) =>
            completedAt.difference(value.recordedAt).inMinutes >=
            autoSelectHistoryMaxAgeMinutes,
      );

      final runtime = state.runtimeFor(profileId, groupName);
      final manualCooldownActive =
          !bypassIdleCheck &&
          runtime.isManualCooldownActive(completedAt, currentProxyName);

      final decision = decideAutoSelect(
        scores: candidateScores,
        currentProxyName: currentProxyName,
        config: config,
        manualCooldownActive: manualCooldownActive,
      );

      if (decision.shouldSwitch && decision.targetProxyName != null) {
        await ref
            .read(proxiesActionProvider.notifier)
            .changeProxy(
              groupName: groupName,
              proxyName: decision.targetProxyName!,
              isManual: false,
              closeConnectionsOverride: decision.closeExistingConnections,
            );
      }

      final target = decision.bestScore;
      final current = decision.currentScore;
      final historyEntry = AutoSelectHistoryEntry(
        timestamp: completedAt,
        outcome: decision.outcome,
        fromProxy: currentProxyName.isNotEmpty ? currentProxyName : null,
        toProxy: decision.targetProxyName,
        fromScore: current?.totalScore,
        toScore: target?.totalScore,
        toDelayMs: target?.effectiveDelayMs,
        toDownloadBps: target?.downloadBps,
        toUploadBps: target?.uploadBps,
        screenedCount: screenedCount,
        speedTestedCount: speedResults.length,
      );

      _recordRunOutcome(
        profileId: profileId,
        groupName: groupName,
        entry: historyEntry,
        updateLastRunAt: true,
        updatedScores: nextHistoricalScores,
      );
      _notifyResult(
        groupName: groupName,
        decision: decision,
        fromProxy: currentProxyName,
        showAlways: bypassIdleCheck,
      );
    } finally {
      if (_activeRun == run) {
        _activeRun = null;
        if (ref.mounted) {
          final currentPhase = state.runtimeFor(profileId, groupName).phase;
          if (currentPhase != AutoSelectPhase.yielded) {
            _resetRuntimeIdle(key);
          } else {
            state = state.copyWith(clearActiveGroupKey: true);
          }
          _syncSchedule();
        }
      }
    }
  }

  List<Proxy> _collectCandidates({
    required int profileId,
    required Group group,
    required List<Group> allGroups,
    required bool respectFilter,
  }) {
    var proxies = group.all;
    if (respectFilter) {
      final filter = ref
          .read(proxyGroupPrefsProvider)
          .filterFor(profileId, group.name);
      if (filter.isActive) {
        final purityMap = purityMapForProfile(
          ref.read(purityDataSourceProvider),
          profileId,
        );
        proxies = filterProxies(
          proxies: proxies,
          searchQuery: SearchQuery(''),
          filter: filter,
          purityMap: purityMap,
        );
      }
    }
    final seen = <String>{};
    return [
      for (final proxy in proxies)
        if (isPurityTestableProxy(proxy, allGroups) && seen.add(proxy.name))
          proxy,
    ];
  }

  Future<Map<String, DelaySampleSummary>> _runStage1DelayScreening({
    required _ActiveAutoSelectRun run,
    required List<Proxy> candidates,
    required String testUrl,
  }) async {
    final pool = TaskPool(_stage1Concurrency);
    final results = <String, DelaySampleSummary>{};
    final spacing = ref.read(autoSelectDelaySampleSpacingProvider);
    var completed = 0;

    final futures = <Future<void>>[];
    for (final proxy in candidates) {
      futures.add(
        pool.run(() async {
          if (!_isRunCurrent(run)) {
            return;
          }
          final samples = <int>[];
          for (var i = 0; i < autoSelectDefaultDelaySamples; i++) {
            if (!_isRunCurrent(run)) {
              return;
            }
            int delayValue = delayTimedOutValue;
            try {
              final delay = await ref
                  .read(coreHandlerProvider)
                  .testDelay(
                    TestDelayParams(
                      proxyName: proxy.name,
                      testUrl: testUrl,
                      timeout: _stage1DelayTimeoutMs,
                    ),
                  );
              delayValue = delay.value ?? delayTimedOutValue;
            } catch (_) {
              delayValue = delayTimedOutValue;
            }
            samples.add(delayValue);
            // Early exit: if the first 2 probes both fail, skip remaining ones.
            if (i == 1 && samples.every((v) => v <= 0)) {
              break;
            }
            if (i + 1 < autoSelectDefaultDelaySamples &&
                spacing > Duration.zero) {
              await Future<void>.delayed(spacing);
            }
          }
          if (!_isRunCurrent(run)) {
            return;
          }
          final summary = summarizeDelaySamples(proxy.name, samples);
          results[proxy.name] = summary;
          ref
              .read(proxiesActionProvider.notifier)
              .setDelay(
                Delay(
                  name: proxy.name,
                  url: testUrl,
                  value: summary.trimmedMeanMs?.round() ?? delayTimedOutValue,
                ),
              );
          completed++;
          _updateRuntime(
            run.groupKey,
            (rt) => rt.copyWith(completed: completed, total: candidates.length),
          );
        }),
      );
    }

    await Future.wait(futures);
    return results;
  }

  void _saveYieldCheckpoint({
    required String key,
    required int profileId,
    required String groupName,
    required int screenedCount,
    required Map<String, DelaySampleSummary> stage1Summaries,
    required List<String> remainingProxies,
    required Map<String, SpeedTestResult> speedResults,
    required int totalSpeedTargets,
  }) {
    final now = ref.read(autoSelectClockProvider)();
    _checkpoints[key] = _YieldCheckpoint(
      profileId: profileId,
      groupName: groupName,
      createdAt: now,
      screenedCount: screenedCount,
      stage1Summaries: Map<String, DelaySampleSummary>.unmodifiable(
        stage1Summaries,
      ),
      remainingProxies: List<String>.unmodifiable(remainingProxies),
      speedResults: Map<String, SpeedTestResult>.unmodifiable(speedResults),
      totalSpeedTargets: totalSpeedTargets,
    );
    _recordRunOutcome(
      profileId: profileId,
      groupName: groupName,
      entry: AutoSelectHistoryEntry(
        timestamp: now,
        outcome: AutoSelectRunOutcome.yielded,
        screenedCount: screenedCount,
        speedTestedCount: speedResults.length,
      ),
      updateLastRunAt: false,
    );
    _updateRuntime(
      key,
      (rt) => rt.copyWith(
        phase: AutoSelectPhase.yielded,
        completed: speedResults.length,
        total: totalSpeedTargets,
        clearCurrentProxyName: true,
        waitingSince: now,
      ),
      clearActiveGroupKey: true,
    );
    _ensureWaitingTimer();
  }

  void _finishRunWithAllFailed({
    required int profileId,
    required String groupName,
    required int screenedCount,
    required int speedTestedCount,
    required bool showBanner,
  }) {
    final now = ref.read(autoSelectClockProvider)();
    _recordRunOutcome(
      profileId: profileId,
      groupName: groupName,
      entry: AutoSelectHistoryEntry(
        timestamp: now,
        outcome: AutoSelectRunOutcome.allFailed,
        screenedCount: screenedCount,
        speedTestedCount: speedTestedCount,
      ),
      updateLastRunAt: true,
    );
    if (showBanner) {
      dialogs.showBanner(
        currentAppLocalizations.autoSelectAllFailedBanner(groupName),
        level: BannerLevel.warning,
      );
    }
  }

  void _notifyResult({
    required String groupName,
    required AutoSelectDecision decision,
    required String fromProxy,
    required bool showAlways,
  }) {
    final l = currentAppLocalizations;
    final best = decision.bestScore;
    if (decision.shouldSwitch && best != null) {
      final downText = formatSpeedCompact(best.downloadBps);
      final upText = best.uploadBps > 0
          ? ' ↑${formatSpeedCompact(best.uploadBps)}'
          : '';
      final scoreText = best.totalScore.round();
      final oldScore = decision.currentScore?.totalScore.round();
      final msg = oldScore != null && fromProxy.isNotEmpty
          ? l.autoSelectSwitchedBannerWithOld(
              groupName,
              best.proxyName,
              scoreText,
              best.effectiveDelayMs,
              '↓$downText$upText',
              oldScore,
            )
          : l.autoSelectSwitchedBanner(
              groupName,
              best.proxyName,
              scoreText,
              best.effectiveDelayMs,
              '↓$downText$upText',
            );
      dialogs.showBanner(msg, level: BannerLevel.info);
      return;
    }
    if (!showAlways) {
      return;
    }
    if (decision.outcome == AutoSelectRunOutcome.allFailed) {
      dialogs.showBanner(
        l.autoSelectAllFailedBanner(groupName),
        level: BannerLevel.warning,
      );
    } else if (decision.outcome == AutoSelectRunOutcome.keptCurrent &&
        decision.targetProxyName != null) {
      final score = (decision.currentScore ?? decision.bestScore)?.totalScore
          .round();
      dialogs.showBanner(
        l.autoSelectKeptCurrentBanner(
          groupName,
          decision.targetProxyName!,
          score ?? 0,
        ),
        level: BannerLevel.info,
      );
    }
  }

  void _recordRunOutcome({
    required int profileId,
    required String groupName,
    required AutoSelectHistoryEntry entry,
    required bool updateLastRunAt,
    Map<String, AutoSelectHistoricalScore>? updatedScores,
  }) {
    if (!ref.mounted) {
      return;
    }
    final key = autoSelectGroupKey(profileId, groupName);
    final nextConfigs = Map<String, AutoSelectGroupConfig>.of(state.configs);
    if (updateLastRunAt) {
      final current = state.configFor(profileId, groupName);
      nextConfigs[key] = current.copyWith(lastRunAt: entry.timestamp);
    }
    final currentHistory = state.historyFor(profileId, groupName);
    final nextHistoryList = [
      entry,
      ...currentHistory,
    ].take(autoSelectMaxHistoryPerGroup).toList(growable: false);
    final nextHistories = Map<String, List<AutoSelectHistoryEntry>>.of(
      state.histories,
    )..[key] = List<AutoSelectHistoryEntry>.unmodifiable(nextHistoryList);

    var nextScores = state.historicalScores;
    if (updatedScores != null) {
      final copy =
          Map<String, Map<String, AutoSelectHistoricalScore>>.of(
              state.historicalScores,
            )
            ..[key] = Map<String, AutoSelectHistoricalScore>.unmodifiable(
              updatedScores,
            );
      nextScores =
          Map<String, Map<String, AutoSelectHistoricalScore>>.unmodifiable(
            copy,
          );
    }

    state = state.copyWith(
      configs: Map<String, AutoSelectGroupConfig>.unmodifiable(nextConfigs),
      histories: Map<String, List<AutoSelectHistoryEntry>>.unmodifiable(
        nextHistories,
      ),
      historicalScores: nextScores,
    );
    _persist();
  }

  bool _isRunCurrent(_ActiveAutoSelectRun run) {
    return ref.mounted &&
        _activeRun == run &&
        _generation == run.generation &&
        ref.read(coreStatusProvider) == CoreStatus.connected &&
        ref.read(currentProfileIdProvider) == run.profileId;
  }

  void _resetRuntimeIdle(String key) {
    _updateRuntime(
      key,
      (rt) => rt.copyWith(
        phase: AutoSelectPhase.idle,
        completed: 0,
        total: 0,
        clearCurrentProxyName: true,
        clearWaitingSince: true,
      ),
      clearActiveGroupKey: state.activeGroupKey == key,
    );
  }

  void _updateRuntime(
    String key,
    AutoSelectGroupRuntime Function(AutoSelectGroupRuntime current) updater, {
    String? activeGroupKey,
    bool clearActiveGroupKey = false,
  }) {
    if (!ref.mounted) {
      return;
    }
    final current = state.runtimes[key] ?? const AutoSelectGroupRuntime();
    final updated = updater(current);
    final nextRuntimes = Map<String, AutoSelectGroupRuntime>.of(state.runtimes)
      ..[key] = updated;
    state = state.copyWith(
      runtimes: Map<String, AutoSelectGroupRuntime>.unmodifiable(nextRuntimes),
      activeGroupKey: activeGroupKey,
      clearActiveGroupKey: clearActiveGroupKey,
    );
  }
}

final proxyAutoSelectProvider =
    NotifierProvider<ProxyAutoSelectController, AutoSelectState>(
      ProxyAutoSelectController.new,
    );

final groupAutoSelectConfigProvider =
    Provider.family<
      AutoSelectGroupConfig,
      ({int? profileId, String groupName})
    >((ref, arg) {
      final key = autoSelectGroupKey(arg.profileId, arg.groupName);
      return ref.watch(
        proxyAutoSelectProvider.select(
          (state) => state.configs[key] ?? const AutoSelectGroupConfig(),
        ),
      );
    });

final groupAutoSelectRuntimeProvider =
    Provider.family<
      AutoSelectGroupRuntime,
      ({int? profileId, String groupName})
    >((ref, arg) {
      final key = autoSelectGroupKey(arg.profileId, arg.groupName);
      return ref.watch(
        proxyAutoSelectProvider.select(
          (state) => state.runtimes[key] ?? const AutoSelectGroupRuntime(),
        ),
      );
    });

final groupAutoSelectHistoryProvider =
    Provider.family<
      List<AutoSelectHistoryEntry>,
      ({int? profileId, String groupName})
    >((ref, arg) {
      final key = autoSelectGroupKey(arg.profileId, arg.groupName);
      return ref.watch(
        proxyAutoSelectProvider.select(
          (state) => state.histories[key] ?? const [],
        ),
      );
    });
