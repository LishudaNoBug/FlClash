import 'dart:async';

import 'package:collection/collection.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'action.dart';
import 'ai_routing.dart';
import 'app.dart';
import 'config.dart';

const aiAutoProbeDefaultIntervalMinutes = 30;
const aiAutoProbeMinIntervalMinutes = 5;
const aiAutoProbeMaxIntervalMinutes = 1440;
const aiAutoProbePresetMinutes = [10, 15, 30, 60, 120];
const aiAutoProbeOverdueSettleDuration = Duration(seconds: 2);

const _lastCheckedEquality = MapEquality<int, DateTime>();

int clampAiAutoProbeMinutes(int minutes) {
  return minutes.clamp(
    aiAutoProbeMinIntervalMinutes,
    aiAutoProbeMaxIntervalMinutes,
  );
}

final aiAutoProbeOverdueSettleProvider = Provider<Duration>(
  (ref) => aiAutoProbeOverdueSettleDuration,
);

@immutable
class AiAutoProbeState {
  const AiAutoProbeState({
    this.enabled = false,
    this.intervalMinutes = aiAutoProbeDefaultIntervalMinutes,
    this.lastCheckedByProfile = const <int, DateTime>{},
    this.isProbing = false,
  });

  final bool enabled;
  final int intervalMinutes;
  final Map<int, DateTime> lastCheckedByProfile;
  final bool isProbing;

  Duration get interval => Duration(minutes: intervalMinutes);

  DateTime? lastCheckedFor(int? profileId) {
    if (profileId == null) {
      return null;
    }
    return lastCheckedByProfile[profileId];
  }

  AiAutoProbeState copyWith({
    bool? enabled,
    int? intervalMinutes,
    Map<int, DateTime>? lastCheckedByProfile,
    bool? isProbing,
  }) {
    return AiAutoProbeState(
      enabled: enabled ?? this.enabled,
      intervalMinutes: intervalMinutes ?? this.intervalMinutes,
      lastCheckedByProfile: lastCheckedByProfile ?? this.lastCheckedByProfile,
      isProbing: isProbing ?? this.isProbing,
    );
  }

  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'intervalMinutes': intervalMinutes,
    if (lastCheckedByProfile.isNotEmpty)
      'lastCheckedByProfile': {
        for (final entry in lastCheckedByProfile.entries)
          '${entry.key}': entry.value.millisecondsSinceEpoch,
      },
  };

  factory AiAutoProbeState.fromJson(Map<String, Object?> json) {
    final rawEnabled = json['enabled'];
    final enabled = rawEnabled is bool ? rawEnabled : false;
    final rawInterval = json['intervalMinutes'];
    final intervalMinutes = rawInterval is num
        ? clampAiAutoProbeMinutes(rawInterval.round())
        : aiAutoProbeDefaultIntervalMinutes;
    final lastCheckedByProfile = <int, DateTime>{};
    final rawLastChecked = json['lastCheckedByProfile'];
    if (rawLastChecked is Map) {
      for (final entry in rawLastChecked.entries) {
        final id = int.tryParse(entry.key.toString());
        final rawMs = entry.value;
        if (id != null && rawMs is num && rawMs > 0) {
          lastCheckedByProfile[id] = DateTime.fromMillisecondsSinceEpoch(
            rawMs.round(),
          );
        }
      }
    }
    return AiAutoProbeState(
      enabled: enabled,
      intervalMinutes: intervalMinutes,
      lastCheckedByProfile: Map<int, DateTime>.unmodifiable(
        lastCheckedByProfile,
      ),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AiAutoProbeState &&
            other.enabled == enabled &&
            other.intervalMinutes == intervalMinutes &&
            other.isProbing == isProbing &&
            _lastCheckedEquality.equals(
              other.lastCheckedByProfile,
              lastCheckedByProfile,
            );
  }

  @override
  int get hashCode => Object.hash(
    enabled,
    intervalMinutes,
    isProbing,
    _lastCheckedEquality.hash(lastCheckedByProfile),
  );
}

class AiAutoProbeController extends Notifier<AiAutoProbeState> {
  Timer? _timer;
  bool _running = false;
  bool _pendingRetryWhenReady = false;

  @override
  AiAutoProbeState build() {
    ref.onDispose(_cancelTimer);

    ref.listen(coreStatusProvider, (prev, next) {
      if (prev == next) {
        return;
      }
      _syncTimer();
    });

    ref.listen(currentProfileIdProvider, (prev, next) {
      if (prev == next) {
        return;
      }
      _pendingRetryWhenReady = false;
      _syncTimer();
    });

    ref.listen(groupsProvider, (_, next) {
      if (_pendingRetryWhenReady && next.isNotEmpty) {
        _pendingRetryWhenReady = false;
        _syncTimer(immediateIfOverdue: true);
      }
    });

    void onProbeQueueChanged() {
      if (!_pendingRetryWhenReady) {
        return;
      }
      if (!_isAnyProbeRunning) {
        _pendingRetryWhenReady = false;
        _syncTimer(immediateIfOverdue: true);
      }
    }

    ref.listen(pendingPurityTestsProvider, (_, _) => onProbeQueueChanged());
    ref.listen(purityTestingGroupsProvider, (_, _) => onProbeQueueChanged());

    return const AiAutoProbeState();
  }

  bool get _isAnyProbeRunning =>
      ref.read(pendingPurityTestsProvider).isNotEmpty ||
      ref.read(purityTestingGroupsProvider).isNotEmpty;

  void _cancelTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void _persist() {
    unawaited(preferences.saveAiAutoProbePrefs(state.toJson()));
  }

  void seed(AiAutoProbeState initial) {
    state = initial.copyWith(isProbing: false);
    _syncTimer();
  }

  void setEnabled(bool enabled) {
    if (state.enabled == enabled) {
      return;
    }
    state = state.copyWith(enabled: enabled);
    _persist();
    _pendingRetryWhenReady = false;
    _syncTimer(immediateIfOverdue: enabled);
  }

  void setIntervalMinutes(int minutes, {bool? enabled}) {
    final clamped = clampAiAutoProbeMinutes(minutes);
    final nextEnabled = enabled ?? state.enabled;
    if (state.intervalMinutes == clamped && state.enabled == nextEnabled) {
      return;
    }
    state = state.copyWith(enabled: nextEnabled, intervalMinutes: clamped);
    _persist();
    _pendingRetryWhenReady = false;
    _syncTimer(immediateIfOverdue: nextEnabled);
  }

  void recordChecked(int profileId, {DateTime? at}) {
    final checkedAt = at ?? ref.read(aiClockProvider)();
    final nextMap = Map<int, DateTime>.of(state.lastCheckedByProfile)
      ..[profileId] = checkedAt;
    state = state.copyWith(
      lastCheckedByProfile: Map<int, DateTime>.unmodifiable(nextMap),
    );
    _persist();
    if (!_running) {
      _syncTimer();
    }
  }

  void removeProfile(int profileId) {
    if (!state.lastCheckedByProfile.containsKey(profileId)) {
      return;
    }
    final nextMap = Map<int, DateTime>.of(state.lastCheckedByProfile)
      ..remove(profileId);
    state = state.copyWith(
      lastCheckedByProfile: Map<int, DateTime>.unmodifiable(nextMap),
    );
    _persist();
  }

  Future<void> runNow() async {
    if (!ref.mounted || _running) {
      return;
    }
    if (ref.read(coreStatusProvider) != CoreStatus.connected) {
      return;
    }
    final profileId = ref.read(currentProfileIdProvider);
    if (profileId == null) {
      return;
    }
    final groups = ref.read(groupsProvider);
    if (groups.isEmpty || _isAnyProbeRunning) {
      _pendingRetryWhenReady = state.enabled;
      return;
    }
    _running = true;
    _pendingRetryWhenReady = false;
    _cancelTimer();
    state = state.copyWith(isProbing: true);
    try {
      final completed = await ref
          .read(proxiesActionProvider.notifier)
          .probeCurrentProfileAiGateways(forceRefresh: true);
      if (completed &&
          ref.mounted &&
          ref.read(currentProfileIdProvider) == profileId &&
          ref.read(coreStatusProvider) == CoreStatus.connected) {
        final checkedAt = ref.read(aiClockProvider)();
        final nextMap = Map<int, DateTime>.of(state.lastCheckedByProfile)
          ..[profileId] = checkedAt;
        state = state.copyWith(
          lastCheckedByProfile: Map<int, DateTime>.unmodifiable(nextMap),
        );
        _persist();
      }
    } finally {
      _running = false;
      if (ref.mounted) {
        state = state.copyWith(isProbing: false);
        _syncTimer();
      }
    }
  }

  DateTime? _effectiveLastCheckedFor(int profileId) {
    final recorded = state.lastCheckedFor(profileId);
    if (recorded != null) {
      return recorded;
    }
    final map = purityMapForProfile(
      ref.read(purityDataSourceProvider),
      profileId,
    );
    DateTime? latest;
    for (final purity in map.values) {
      if (!purity.hasAiProbeData) {
        continue;
      }
      if (latest == null || purity.checkedAt.isAfter(latest)) {
        latest = purity.checkedAt;
      }
    }
    return latest;
  }

  void _syncTimer({bool immediateIfOverdue = false}) {
    _cancelTimer();
    if (!ref.mounted || !state.enabled || _running) {
      return;
    }
    if (ref.read(coreStatusProvider) != CoreStatus.connected) {
      return;
    }
    final profileId = ref.read(currentProfileIdProvider);
    if (profileId == null) {
      return;
    }
    final now = ref.read(aiClockProvider)();
    final lastChecked = _effectiveLastCheckedFor(profileId);
    final interval = state.interval;
    final Duration delay;
    if (lastChecked == null) {
      delay = immediateIfOverdue
          ? Duration.zero
          : ref.read(aiAutoProbeOverdueSettleProvider);
    } else {
      final elapsed = now.difference(lastChecked);
      if (elapsed.isNegative) {
        delay = interval;
      } else if (elapsed >= interval) {
        delay = immediateIfOverdue
            ? Duration.zero
            : ref.read(aiAutoProbeOverdueSettleProvider);
      } else {
        delay = interval - elapsed;
      }
    }
    _timer = Timer(delay, () {
      _timer = null;
      unawaited(runNow());
    });
  }
}

final aiAutoProbeProvider =
    NotifierProvider<AiAutoProbeController, AiAutoProbeState>(
      AiAutoProbeController.new,
    );

/// Latest known AI gateway check timestamp for the active profile.
/// Prefers the controller's recorded full-check timestamp and falls back to
/// the newest AI-probed purity entry cached for that profile.
final activeProfileAiLastCheckedAtProvider = Provider<DateTime?>((ref) {
  final profileId = ref.watch(currentProfileIdProvider);
  if (profileId == null) {
    return null;
  }
  final recorded = ref.watch(
    aiAutoProbeProvider.select((state) => state.lastCheckedFor(profileId)),
  );
  if (recorded != null) {
    return recorded;
  }
  final purityStore = ref.watch(purityDataSourceProvider);
  final map = purityMapForProfile(purityStore, profileId);
  DateTime? latest;
  for (final purity in map.values) {
    if (!purity.hasAiProbeData) {
      continue;
    }
    if (latest == null || purity.checkedAt.isAfter(latest)) {
      latest = purity.checkedAt;
    }
  }
  return latest;
});
