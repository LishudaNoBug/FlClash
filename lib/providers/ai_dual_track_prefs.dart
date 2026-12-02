import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'config.dart';

/// Persisted per-profile overrides for AI dual-track routing (`profileId -> enabled`).
/// Profiles without an entry inherit [appSettingProvider]'s `aiDualTrackEnabled`
/// default (`true` on fresh installs).
class AiDualTrackProfilePrefsController extends Notifier<Map<int, bool>> {
  @override
  Map<int, bool> build() => const <int, bool>{};

  void seed(Map<int, bool> initial) {
    state = Map<int, bool>.unmodifiable(initial);
  }

  void setForProfile(int profileId, bool enabled) {
    if (state[profileId] == enabled) {
      return;
    }
    final next = Map<int, bool>.of(state)..[profileId] = enabled;
    state = Map<int, bool>.unmodifiable(next);
    unawaited(preferences.saveAiDualTrackProfilePrefs(next));
  }

  void removeProfile(int profileId) {
    if (!state.containsKey(profileId)) {
      return;
    }
    final next = Map<int, bool>.of(state)..remove(profileId);
    state = Map<int, bool>.unmodifiable(next);
    unawaited(preferences.saveAiDualTrackProfilePrefs(next));
  }
}

final aiDualTrackProfilePrefsProvider =
    NotifierProvider<AiDualTrackProfilePrefsController, Map<int, bool>>(
      AiDualTrackProfilePrefsController.new,
    );

/// Effective AI dual-track enabled state for a given [profileId].
final profileAiDualTrackEnabledProvider = Provider.family<bool, int?>((
  ref,
  profileId,
) {
  final defaultEnabled = ref.watch(
    appSettingProvider.select((state) => state.aiDualTrackEnabled),
  );
  if (profileId == null) {
    return defaultEnabled;
  }
  return ref.watch(
        aiDualTrackProfilePrefsProvider.select((map) => map[profileId]),
      ) ??
      defaultEnabled;
});

/// Effective AI dual-track enabled state for the currently active profile.
final activeAiDualTrackEnabledProvider = Provider<bool>((ref) {
  final activeId = ref.watch(currentProfileIdProvider);
  return ref.watch(profileAiDualTrackEnabledProvider(activeId));
});
