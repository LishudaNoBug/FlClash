import 'dart:async';
import 'dart:collection';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'action.dart';
import 'core.dart';

String speedTestKey(int? profileId, String proxyName) =>
    '${profileId ?? 0}\x00$proxyName';

String speedTestGroupKey(int? profileId, String groupName) =>
    '${profileId ?? 0}\x00$groupName';

class SpeedTestConfigNotifier extends Notifier<SpeedTestConfig> {
  @override
  SpeedTestConfig build() => const SpeedTestConfig();

  void seed(SpeedTestConfig config) {
    state = config;
  }

  void updateConfig(SpeedTestConfig config) {
    final normalized = config.copyWith(
      url: config.url.trim(),
      token: config.token.trim(),
      landingProxyName: config.landingProxyName.trim(),
      testDownload: config.testDownload || !config.testUpload,
    );
    if (state == normalized) {
      return;
    }
    state = normalized;
    unawaited(preferences.saveSpeedTestConfig(normalized.toJson()));
  }

  void setLandingProxyName(String landingProxyName) {
    updateConfig(state.copyWith(landingProxyName: landingProxyName));
  }

  void setSizeMb(int sizeMb) {
    updateConfig(state.copyWith(sizeMb: sizeMb));
  }
}

final speedTestConfigProvider =
    NotifierProvider<SpeedTestConfigNotifier, SpeedTestConfig>(
      SpeedTestConfigNotifier.new,
    );

@immutable
class ProxySpeedTestState {
  const ProxySpeedTestState({
    this.results = const {},
    this.phases = const {},
    this.activeGroupKey,
    this.completedCount = 0,
    this.totalCount = 0,
    this.sortVersion = 0,
  });

  final Map<String, SpeedTestResult> results;
  final Map<String, SpeedTestPhase> phases;
  final String? activeGroupKey;
  final int completedCount;
  final int totalCount;
  final int sortVersion;

  bool get isRunning => phases.isNotEmpty || activeGroupKey != null;

  SpeedTestResult? resultFor(int? profileId, String proxyName) {
    return results[speedTestKey(profileId, proxyName)];
  }

  SpeedTestPhase? phaseFor(int? profileId, String proxyName) {
    return phases[speedTestKey(profileId, proxyName)];
  }

  bool isGroupRunning(int? profileId, String groupName) {
    return activeGroupKey == speedTestGroupKey(profileId, groupName);
  }

  bool hasAnyResultsForProfile(int? profileId) {
    final prefix = '${profileId ?? 0}\x00';
    return results.keys.any((key) => key.startsWith(prefix));
  }

  Map<String, SpeedTestResult> resultsForProfile(int? profileId) {
    final prefix = '${profileId ?? 0}\x00';
    final map = <String, SpeedTestResult>{};
    for (final entry in results.entries) {
      if (entry.key.startsWith(prefix)) {
        map[entry.key.substring(prefix.length)] = entry.value;
      }
    }
    return map;
  }

  ProxySpeedTestState copyWith({
    Map<String, SpeedTestResult>? results,
    Map<String, SpeedTestPhase>? phases,
    String? activeGroupKey,
    bool clearActiveGroupKey = false,
    int? completedCount,
    int? totalCount,
    int? sortVersion,
  }) {
    return ProxySpeedTestState(
      results: results ?? this.results,
      phases: phases ?? this.phases,
      activeGroupKey: clearActiveGroupKey
          ? null
          : (activeGroupKey ?? this.activeGroupKey),
      completedCount: completedCount ?? this.completedCount,
      totalCount: totalCount ?? this.totalCount,
      sortVersion: sortVersion ?? this.sortVersion,
    );
  }
}

class _SpeedTestTask {
  const _SpeedTestTask({
    required this.key,
    required this.proxyName,
    required this.groupName,
    required this.profileId,
    required this.previewProfileId,
    required this.generation,
    required this.fromGroupBatch,
  });

  final String key;
  final String proxyName;
  final String groupName;
  final int? profileId;
  final int? previewProfileId;
  final int generation;
  final bool fromGroupBatch;
}

class ProxySpeedTestNotifier extends Notifier<ProxySpeedTestState> {
  final Queue<_SpeedTestTask> _queue = Queue<_SpeedTestTask>();
  bool _pumping = false;
  int _generation = 0;
  int _testSeq = 0;
  String? _activeTestId;

  @override
  ProxySpeedTestState build() {
    ref.onDispose(() {
      _generation++;
      _queue.clear();
      final testId = _activeTestId;
      _activeTestId = null;
      if (testId != null) {
        unawaited(
          ref
              .read(coreHandlerProvider)
              .cancelSpeedTest(testId: testId)
              .catchError((Object _) {}),
        );
      }
    });
    return const ProxySpeedTestState();
  }

  /// Starts a single-node speedtest. Returns `false` only if a custom URL is
  /// malformed so the caller can prompt to fix it.
  bool testSingle({
    required Proxy proxy,
    String groupName = '',
    required int? profileId,
    int? previewProfileId,
  }) {
    final config = ref.read(speedTestConfigProvider);
    if (!config.isConfigured) {
      return false;
    }
    final key = speedTestKey(profileId, proxy.name);
    if (state.phases.containsKey(key)) {
      return true;
    }
    final nextPhases = Map<String, SpeedTestPhase>.of(state.phases)
      ..[key] = SpeedTestPhase.queued;
    state = state.copyWith(phases: Map.unmodifiable(nextPhases));
    _queue.add(
      _SpeedTestTask(
        key: key,
        proxyName: proxy.name,
        groupName: groupName,
        profileId: profileId,
        previewProfileId: previewProfileId,
        generation: _generation,
        fromGroupBatch: false,
      ),
    );
    _ensurePump();
    return true;
  }

  /// Starts a strictly serial batch speedtest for [proxies] in [groupName].
  bool testGroup({
    required String groupName,
    required List<Proxy> proxies,
    required List<Group> allGroups,
    required int? profileId,
    int? previewProfileId,
    int? limit,
  }) {
    final config = ref.read(speedTestConfigProvider);
    if (!config.isConfigured) {
      return false;
    }
    stop();

    final seen = <String>{};
    final targets = <Proxy>[];
    for (final proxy in proxies) {
      if (!isPurityTestableProxy(proxy, allGroups)) {
        continue;
      }
      if (!seen.add(proxy.name)) {
        continue;
      }
      targets.add(proxy);
      if (limit != null && limit > 0 && targets.length >= limit) {
        break;
      }
    }
    if (targets.isEmpty) {
      return true;
    }

    final gen = _generation;
    final nextPhases = <String, SpeedTestPhase>{};
    for (final proxy in targets) {
      final key = speedTestKey(profileId, proxy.name);
      nextPhases[key] = SpeedTestPhase.queued;
      _queue.add(
        _SpeedTestTask(
          key: key,
          proxyName: proxy.name,
          groupName: groupName,
          profileId: profileId,
          previewProfileId: previewProfileId,
          generation: gen,
          fromGroupBatch: true,
        ),
      );
    }
    state = state.copyWith(
      phases: Map.unmodifiable(nextPhases),
      activeGroupKey: speedTestGroupKey(profileId, groupName),
      completedCount: 0,
      totalCount: targets.length,
    );
    _ensurePump();
    return true;
  }

  void stop() {
    final activeId = _activeTestId;
    final hadWork = _queue.isNotEmpty || state.isRunning || activeId != null;
    if (!hadWork) {
      return;
    }
    _generation++;
    _queue.clear();
    _activeTestId = null;
    state = state.copyWith(
      phases: const {},
      clearActiveGroupKey: true,
      completedCount: 0,
      totalCount: 0,
      sortVersion: state.sortVersion + 1,
    );
    if (activeId != null) {
      unawaited(
        ref
            .read(coreHandlerProvider)
            .cancelSpeedTest(testId: activeId)
            .catchError((Object _) {}),
      );
    }
  }

  void clearResults({int? profileId}) {
    if (profileId == null) {
      if (state.results.isEmpty) {
        return;
      }
      state = state.copyWith(
        results: const {},
        sortVersion: state.sortVersion + 1,
      );
      return;
    }
    final prefix = '$profileId\x00';
    final next = {
      for (final entry in state.results.entries)
        if (!entry.key.startsWith(prefix)) entry.key: entry.value,
    };
    if (next.length == state.results.length) {
      return;
    }
    state = state.copyWith(
      results: Map.unmodifiable(next),
      sortVersion: state.sortVersion + 1,
    );
  }

  /// Records a speed test result produced by background auto-select so proxy
  /// cards display the fresh throughput without mutating manual batch state.
  void recordExternalResult({
    required int? profileId,
    required SpeedTestResult result,
    bool bumpSort = false,
  }) {
    if (result.isCancelled) {
      return;
    }
    final key = speedTestKey(profileId, result.proxyName);
    final nextResults = Map<String, SpeedTestResult>.of(state.results)
      ..[key] = result;
    state = state.copyWith(
      results: Map<String, SpeedTestResult>.unmodifiable(nextResults),
      sortVersion: bumpSort ? state.sortVersion + 1 : state.sortVersion,
    );
  }

  void _ensurePump() {
    if (_pumping) {
      return;
    }
    _pumping = true;
    unawaited(_pumpLoop());
  }

  Future<void> _pumpLoop() async {
    var updatedAny = false;
    try {
      while (_queue.isNotEmpty) {
        final task = _queue.removeFirst();
        if (task.generation != _generation) {
          continue;
        }
        final config = ref.read(speedTestConfigProvider);
        if (!config.isConfigured) {
          stop();
          return;
        }

        final runningPhases = Map<String, SpeedTestPhase>.of(state.phases)
          ..[task.key] = SpeedTestPhase.running;
        state = state.copyWith(phases: Map.unmodifiable(runningPhases));

        final testId = 'st-${++_testSeq}';
        _activeTestId = testId;

        SpeedTestResult? result;
        try {
          result = await ref
              .read(coreHandlerProvider)
              .speedTest(
                SpeedTestParams(
                  testId: testId,
                  proxyName: task.proxyName,
                  groupName: task.groupName,
                  landingProxyName: config.landingProxyName,
                  previewProfileId: task.previewProfileId,
                  url: config.effectiveUrl,
                  token: config.isUsingBuiltInServer ? '' : config.token.trim(),
                  downloadBytes: config.downloadBytes,
                  uploadBytes: config.uploadBytes,
                  phaseTimeout: config.phaseTimeoutMs,
                  skipCertVerify: config.skipCertVerify,
                ),
              );
        } catch (error) {
          if (task.generation != _generation) {
            return;
          }
          result = SpeedTestResult(
            proxyName: task.proxyName,
            url: config.effectiveUrl,
            error: 'failed',
            message: compactError(error),
            testedAt: DateTime.now(),
          );
        } finally {
          if (_activeTestId == testId) {
            _activeTestId = null;
          }
        }

        if (task.generation != _generation) {
          return;
        }

        final afterPhases = Map<String, SpeedTestPhase>.of(state.phases)
          ..remove(task.key);
        final nextResults = Map<String, SpeedTestResult>.of(state.results);
        if (!result.isCancelled) {
          nextResults[task.key] = result;
          updatedAny = true;
        }

        final nextCompleted = task.fromGroupBatch
            ? state.completedCount + 1
            : state.completedCount;

        state = state.copyWith(
          results: Map.unmodifiable(nextResults),
          phases: Map.unmodifiable(afterPhases),
          completedCount: nextCompleted,
        );

        if (result.isAuthFailed) {
          dialogs.showBanner(
            currentAppLocalizations.speedTestAuthFailedBanner,
            level: BannerLevel.warning,
          );
          if (task.fromGroupBatch) {
            stop();
            return;
          }
        }
      }
    } finally {
      _pumping = false;
      if (_queue.isEmpty) {
        final shouldClearGroup = state.activeGroupKey != null;
        if (shouldClearGroup || updatedAny) {
          state = state.copyWith(
            clearActiveGroupKey: shouldClearGroup,
            completedCount: shouldClearGroup ? 0 : state.completedCount,
            totalCount: shouldClearGroup ? 0 : state.totalCount,
            sortVersion: updatedAny ? state.sortVersion + 1 : state.sortVersion,
          );
        }
      }
    }
  }
}

final proxySpeedTestProvider =
    NotifierProvider<ProxySpeedTestNotifier, ProxySpeedTestState>(
      ProxySpeedTestNotifier.new,
    );

final scopedProxySpeedResultProvider =
    Provider.family<SpeedTestResult?, ({int? profileId, String proxyName})>((
      ref,
      arg,
    ) {
      final key = speedTestKey(arg.profileId, arg.proxyName);
      return ref.watch(
        proxySpeedTestProvider.select((state) => state.results[key]),
      );
    });

final scopedProxySpeedPhaseProvider =
    Provider.family<SpeedTestPhase?, ({int? profileId, String proxyName})>((
      ref,
      arg,
    ) {
      final key = speedTestKey(arg.profileId, arg.proxyName);
      return ref.watch(
        proxySpeedTestProvider.select((state) => state.phases[key]),
      );
    });

final scopedGroupSpeedTestProgressProvider =
    Provider.family<
      ({bool isRunning, int completed, int total}),
      ({int? profileId, String groupName})
    >((ref, arg) {
      final groupKey = speedTestGroupKey(arg.profileId, arg.groupName);
      return ref.watch(
        proxySpeedTestProvider.select(
          (state) => state.activeGroupKey == groupKey
              ? (
                  isRunning: true,
                  completed: state.completedCount,
                  total: state.totalCount,
                )
              : (isRunning: false, completed: 0, total: 0),
        ),
      );
    });

final speedResultsAtLastBatchProvider =
    Provider.family<Map<String, SpeedTestResult>, int?>((ref, profileId) {
      ref.watch(proxySpeedTestProvider.select((state) => state.sortVersion));
      return ref.read(proxySpeedTestProvider).resultsForProfile(profileId);
    });
