import 'dart:async';
import 'dart:collection';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/method.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

String previewDelayTestKey(int profileId, String testUrl, String proxyName) =>
    'preview:$profileId\x00${delayTestKey(testUrl, proxyName)}';

String previewGroupTestingKey(int profileId, String groupName) =>
    '$profileId\x00$groupName';

class ViewedProfileIdNotifier extends Notifier<int?> {
  @override
  int? build() => null;

  void select(int? profileId) {
    state = profileId;
  }

  void followActive() {
    state = null;
  }
}

final viewedProfileIdProvider = NotifierProvider<ViewedProfileIdNotifier, int?>(
  ViewedProfileIdNotifier.new,
);

final effectiveViewedProfileIdProvider = Provider<int?>((ref) {
  final explicit = ref.watch(viewedProfileIdProvider);
  final activeId = ref.watch(currentProfileIdProvider);
  final profiles = ref.watch(profilesProvider);
  if (explicit != null && profiles.any((profile) => profile.id == explicit)) {
    return explicit;
  }
  if (activeId != null && profiles.any((profile) => profile.id == activeId)) {
    return activeId;
  }
  return profiles.isNotEmpty ? profiles.first.id : null;
});

final viewedProfileProvider = Provider<Profile?>((ref) {
  final profileId = ref.watch(effectiveViewedProfileIdProvider);
  if (profileId == null) {
    return null;
  }
  return ref.watch(
    profilesProvider.select((profiles) => profiles.getProfile(profileId)),
  );
});

final isPreviewingInactiveProfileProvider = Provider<bool>((ref) {
  final explicit = ref.watch(viewedProfileIdProvider);
  final activeId = ref.watch(currentProfileIdProvider);
  final profiles = ref.watch(profilesProvider);
  if (explicit != null && profiles.any((profile) => profile.id == explicit)) {
    return explicit != activeId;
  }
  if (activeId != null || profiles.isEmpty) {
    return false;
  }
  final hasActiveGroups = ref.watch(
    groupsProvider.select((groups) => groups.isNotEmpty),
  );
  return !hasActiveGroups;
});

class PreviewDelayDataSourceNotifier extends Notifier<Map<int, DelayMap>> {
  final Map<int, DelayMap> _owned = {};

  @override
  Map<int, DelayMap> build() => const <int, DelayMap>{};

  void setDelays(int profileId, Iterable<Delay> delays) {
    final delayMap = _owned.putIfAbsent(profileId, () => {});
    var changed = false;
    for (final delay in delays) {
      if (delayMap[delay.url]?[delay.name] == delay.value) {
        continue;
      }
      (delayMap[delay.url] ??= {})[delay.name] = delay.value;
      changed = true;
    }
    if (changed) {
      _publish();
    }
  }

  DelayMap? takeProfileDelays(int profileId) {
    final removed = _owned.remove(profileId);
    if (removed == null) {
      return null;
    }
    _publish();
    return {
      for (final entry in removed.entries) entry.key: {...entry.value},
    };
  }

  void removeProfile(int profileId) {
    if (_owned.remove(profileId) != null) {
      _publish();
    }
  }

  void clear() {
    if (_owned.isEmpty) {
      return;
    }
    _owned.clear();
    state = const <int, DelayMap>{};
  }

  void _publish() {
    state = UnmodifiableMapView({
      for (final entry in _owned.entries)
        entry.key: UnmodifiableMapView({
          for (final urlEntry in entry.value.entries)
            urlEntry.key: UnmodifiableMapView(urlEntry.value),
        }),
    });
  }
}

final previewDelayDataSourceProvider =
    NotifierProvider<PreviewDelayDataSourceNotifier, Map<int, DelayMap>>(
      PreviewDelayDataSourceNotifier.new,
    );

class PreviewTestingGroupsNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => const <String>{};

  bool start(int profileId, String groupName) {
    final key = previewGroupTestingKey(profileId, groupName);
    if (state.contains(key)) {
      return false;
    }
    state = {...state, key};
    return true;
  }

  void stop(int profileId, String groupName) {
    final key = previewGroupTestingKey(profileId, groupName);
    if (!state.contains(key)) {
      return;
    }
    state = {...state}..remove(key);
  }

  void clearProfile(int profileId) {
    final prefix = '$profileId\x00';
    if (!state.any((key) => key.startsWith(prefix))) {
      return;
    }
    state = {
      for (final key in state)
        if (!key.startsWith(prefix)) key,
    };
  }
}

final previewDelayTestingGroupsProvider =
    NotifierProvider<PreviewTestingGroupsNotifier, Set<String>>(
      PreviewTestingGroupsNotifier.new,
    );

final previewPurityTestingGroupsProvider =
    NotifierProvider<PreviewTestingGroupsNotifier, Set<String>>(
      PreviewTestingGroupsNotifier.new,
    );

class ProfilePreviewState {
  const ProfilePreviewState({
    this.profileId,
    this.groups = const [],
    this.isLoading = false,
    this.error,
  });

  final int? profileId;
  final List<Group> groups;
  final bool isLoading;
  final String? error;
}

final _previewTargetProvider = Provider<({int? viewedId, int? activeId})>((
  ref,
) {
  return (
    viewedId: ref.watch(effectiveViewedProfileIdProvider),
    activeId: ref.watch(currentProfileIdProvider),
  );
});

class ProfilePreviewNotifier extends Notifier<ProfilePreviewState> {
  int _revision = 0;

  @override
  ProfilePreviewState build() {
    ref.listen(_previewTargetProvider, (prev, next) {
      if (prev == next) {
        return;
      }
      _syncTarget(viewedId: next.viewedId, activeId: next.activeId);
    });
    ref.listen(coreStatusProvider, (prev, next) {
      if (next == CoreStatus.connected && prev != CoreStatus.connected) {
        final viewedId = ref.read(effectiveViewedProfileIdProvider);
        final activeId = ref.read(currentProfileIdProvider);
        if (viewedId != null && viewedId != activeId) {
          unawaited(loadPreview(viewedId));
        }
      }
    });
    final viewedId = ref.read(effectiveViewedProfileIdProvider);
    final activeId = ref.read(currentProfileIdProvider);
    if (viewedId != null && viewedId != activeId) {
      Future.microtask(() => loadPreview(viewedId));
      return ProfilePreviewState(profileId: viewedId, isLoading: true);
    }
    return const ProfilePreviewState();
  }

  void _syncTarget({required int? viewedId, required int? activeId}) {
    if (viewedId == null || viewedId == activeId) {
      clearPreview();
      return;
    }
    unawaited(loadPreview(viewedId));
  }

  Future<void> loadPreview(int profileId) async {
    final revision = ++_revision;
    final previousId = state.profileId;
    if (previousId != null && previousId != profileId) {
      ref.read(proxiesActionProvider.notifier).cancelPreviewTests(previousId);
    }
    state = ProfilePreviewState(profileId: profileId, isLoading: true);
    try {
      final params = await ref
          .read(setupActionProvider.notifier)
          .buildPreviewParams(profileId);
      if (revision != _revision) {
        return;
      }
      final profile = ref.read(profilesProvider).getProfile(profileId);
      final delayMap =
          ref.read(previewDelayDataSourceProvider)[profileId] ?? const {};
      final purityMap = purityMapForProfile(
        ref.read(purityDataSourceProvider),
        profileId,
      );
      final purityScoreMap = {
        for (final entry in purityMap.entries)
          if (entry.value.score case final int score) entry.key: score,
      };
      final testUrl = ref.read(
        patchClashConfigProvider.select((state) => state.testUrl),
      );
      final groups = await ref
          .read(coreHandlerProvider)
          .getPreviewProxiesGroups(
            params: params,
            sortType: ProxiesSortType.none,
            delayMap: delayMap,
            purityScoreMap: purityScoreMap,
            purityMap: purityMap,
            selectedMap: profile?.selectedMap ?? const {},
            defaultTestUrl: testUrl,
          );
      if (revision != _revision) {
        return;
      }
      state = ProfilePreviewState(profileId: profileId, groups: groups);
    } catch (error) {
      if (revision != _revision) {
        return;
      }
      commonPrint.log(
        'loadPreview($profileId) error: $error',
        logLevel: coreFailureLogLevel(error),
      );
      state = ProfilePreviewState(
        profileId: profileId,
        error: compactError(error),
      );
    }
  }

  Future<void> refreshIfPreviewing(int profileId) async {
    final viewedId = ref.read(effectiveViewedProfileIdProvider);
    final activeId = ref.read(currentProfileIdProvider);
    if (viewedId == profileId && viewedId != activeId) {
      await loadPreview(profileId);
    }
  }

  void clearPreview() {
    _revision++;
    final previousId = state.profileId;
    if (previousId != null) {
      ref.read(proxiesActionProvider.notifier).cancelPreviewTests(previousId);
    }
    if (state.profileId != null ||
        state.groups.isNotEmpty ||
        state.isLoading ||
        state.error != null) {
      state = const ProfilePreviewState();
    }
    if (previousId != null) {
      unawaited(
        ref.read(coreHandlerProvider).clearPreview().catchError((Object _) {}),
      );
    }
  }

  void activateProfile(int profileId) {
    final activeId = ref.read(currentProfileIdProvider);
    ref.read(viewedProfileIdProvider.notifier).select(profileId);
    if (activeId == profileId) {
      return;
    }
    clearPreview();
    ref.read(currentProfileIdProvider.notifier).value = profileId;
  }

  void activateProfileWithProxy({
    required int profileId,
    required String groupName,
    required String proxyName,
  }) {
    ref
        .read(profilesActionProvider.notifier)
        .setSelection(profileId, groupName, proxyName);
    activateProfile(profileId);
  }
}

final profilePreviewProvider =
    NotifierProvider<ProfilePreviewNotifier, ProfilePreviewState>(
      ProfilePreviewNotifier.new,
    );

final scopedProfileIdProvider = Provider.family<int?, bool>((ref, activeOnly) {
  if (activeOnly) {
    return ref.watch(currentProfileIdProvider);
  }
  return ref.watch(effectiveViewedProfileIdProvider);
});

final scopedProfileProvider = Provider.family<Profile?, bool>((
  ref,
  activeOnly,
) {
  final profileId = ref.watch(scopedProfileIdProvider(activeOnly));
  if (profileId == null) {
    return null;
  }
  return ref.watch(
    profilesProvider.select((profiles) => profiles.getProfile(profileId)),
  );
});

final scopedIsPreviewProvider = Provider.family<bool, bool>((ref, activeOnly) {
  if (activeOnly) {
    return false;
  }
  return ref.watch(isPreviewingInactiveProfileProvider);
});

final scopedGroupsProvider = Provider.family<List<Group>, bool>((
  ref,
  activeOnly,
) {
  final isPreview = ref.watch(scopedIsPreviewProvider(activeOnly));
  if (isPreview) {
    return ref.watch(profilePreviewProvider.select((state) => state.groups));
  }
  return ref.watch(groupsProvider);
});

Group _stripSelection(Group group) {
  final all = group.all.any((proxy) => proxy.now?.isNotEmpty ?? false)
      ? [
          for (final proxy in group.all)
            (proxy.now?.isNotEmpty ?? false) ? proxy.copyWith(now: '') : proxy,
        ]
      : group.all;
  return group.copyWith(now: '', all: all);
}

final scopedCurrentGroupsProvider = Provider.family<GroupsState, bool>((
  ref,
  activeOnly,
) {
  final isPreview = ref.watch(scopedIsPreviewProvider(activeOnly));
  if (!isPreview) {
    return ref.watch(currentGroupsStateProvider);
  }
  final mode = ref.watch(
    patchClashConfigProvider.select((state) => state.mode),
  );
  final groups = ref.watch(scopedGroupsProvider(activeOnly));
  final shown = mode == Mode.global
      ? groups
      : groups.where((item) => item.hidden == false);
  return GroupsState(value: shown.map(_stripSelection).toList());
});

final scopedSelectedMapProvider = Provider.family<Map<String, String>, bool>((
  ref,
  activeOnly,
) {
  final isPreview = ref.watch(scopedIsPreviewProvider(activeOnly));
  if (!isPreview) {
    return ref.watch(selectedMapProvider);
  }
  return ref.watch(
    scopedProfileProvider(
      activeOnly,
    ).select((state) => state?.selectedMap ?? const <String, String>{}),
  );
});

final scopedUnfoldSetProvider = Provider.family<Set<String>, bool>((
  ref,
  activeOnly,
) {
  final isPreview = ref.watch(scopedIsPreviewProvider(activeOnly));
  if (!isPreview) {
    return ref.watch(unfoldSetProvider);
  }
  return ref.watch(
    scopedProfileProvider(
      activeOnly,
    ).select((state) => state?.unfoldSet ?? const <String>{}),
  );
});

final scopedDelaysAtLastTestBatchProvider = Provider.family<DelayMap, bool>((
  ref,
  activeOnly,
) {
  final isPreview = ref.watch(scopedIsPreviewProvider(activeOnly));
  if (!isPreview) {
    return ref.watch(delaysAtLastTestBatchProvider);
  }
  final profileId = ref.watch(scopedProfileIdProvider(activeOnly));
  if (profileId == null) {
    return const {};
  }
  ref.watch(sortNumProvider);
  ref.watch(proxyGroupPrefsProvider.select((state) => state.sortVersion));
  final map = ref.read(previewDelayDataSourceProvider)[profileId];
  if (map == null) {
    return const {};
  }
  return {
    for (final entry in map.entries) entry.key: {...entry.value},
  };
});

final scopedPurityMapProvider = Provider.family<Map<String, ProxyPurity>, int?>(
  (ref, profileId) {
    final store = ref.watch(purityDataSourceProvider);
    return purityMapForProfile(store, profileId);
  },
);

final scopedPuritiesAtLastTestBatchProvider =
    Provider.family<Map<String, ProxyPurity>, bool>((ref, activeOnly) {
      final isPreview = ref.watch(scopedIsPreviewProvider(activeOnly));
      if (!isPreview) {
        return ref.watch(puritiesAtLastTestBatchProvider);
      }
      final profileId = ref.watch(scopedProfileIdProvider(activeOnly));
      ref.watch(sortNumProvider);
      ref.watch(proxyGroupPrefsProvider.select((state) => state.sortVersion));
      ref.listen(purityDataSourceProvider, (_, _) {
        if (ref.read(pendingPurityTestsProvider).isEmpty) {
          ref.invalidateSelf();
        }
      });
      return Map.of(
        purityMapForProfile(ref.read(purityDataSourceProvider), profileId),
      );
    });

GroupsState _sortScopedGroups(
  Ref ref,
  GroupsState groups, {
  required bool activeOnly,
}) {
  final profileId = ref.watch(scopedProfileIdProvider(activeOnly));
  final groupPrefs = ref.watch(proxyGroupPrefsProvider);
  var anySorted = false;
  var anyNeedsDelay = false;
  var anyNeedsPurity = false;
  var anyNeedsAiSort = false;
  var anyNeedsSpeed = false;
  for (final group in groups.value) {
    final sortType = groupPrefs.sortFor(profileId, group.name);
    if (sortType == ProxiesSortType.none) {
      continue;
    }
    anySorted = true;
    final isAi = sortType.isAiDelaySort;
    if (isAi) {
      anyNeedsAiSort = true;
      anyNeedsPurity = true;
      anyNeedsDelay = true;
    } else if (sortType.isSpeedSort) {
      anyNeedsSpeed = true;
      anyNeedsDelay = true;
    } else if (sortType == ProxiesSortType.purity) {
      anyNeedsPurity = true;
      anyNeedsDelay = true;
    } else if (sortType == ProxiesSortType.delay) {
      anyNeedsDelay = true;
    }
  }
  if (!anySorted) {
    return groups;
  }
  final purities = anyNeedsPurity
      ? ref.watch(scopedPuritiesAtLastTestBatchProvider(activeOnly))
      : const <String, ProxyPurity>{};
  final purityScores = anyNeedsPurity
      ? {
          for (final entry in purities.entries)
            if (entry.value.score case final int score) entry.key: score,
        }
      : const <String, int>{};
  return groups.copyWith(
    value: computeSort(
      groups: groups.value,
      sortTypeOfGroup: (name) => groupPrefs.sortFor(profileId, name),
      delayMap: anyNeedsDelay
          ? ref.watch(scopedDelaysAtLastTestBatchProvider(activeOnly))
          : const {},
      purityScoreMap: purityScores,
      purityMap: anyNeedsAiSort ? purities : const {},
      speedMap: anyNeedsSpeed
          ? ref.watch(speedResultsAtLastBatchProvider(profileId))
          : const {},
      selectedMap: ref.watch(scopedSelectedMapProvider(activeOnly)),
      defaultTestUrl: ref.watch(realTestUrlProvider()),
    ),
  );
}

GroupsState _hideScopedTimeoutProxies(
  Ref ref,
  GroupsState groups, {
  required bool activeOnly,
}) {
  final profileId = ref.watch(scopedProfileIdProvider(activeOnly));
  final groupPrefs = ref.watch(proxyGroupPrefsProvider);
  final hasAnyHideTimeout = groups.value.any(
    (group) => groupPrefs.hideTimeoutFor(profileId, group.name),
  );
  if (!hasAnyHideTimeout) {
    return groups;
  }
  return groups.copyWith(
    value: computeHideTimeout(
      groups: groups.value,
      allGroups: ref.watch(scopedGroupsProvider(activeOnly)),
      delayMap: ref.watch(scopedDelaysAtLastTestBatchProvider(activeOnly)),
      selectedMap: ref.watch(scopedSelectedMapProvider(activeOnly)),
      defaultTestUrl: ref.watch(realTestUrlProvider()),
      shouldHideTimeout: (name) => groupPrefs.hideTimeoutFor(profileId, name),
    ),
  );
}

final scopedFilterGroupsProvider =
    Provider.family<GroupsState, ({String query, bool activeOnly})>((
      ref,
      args,
    ) {
      final isPreview = ref.watch(scopedIsPreviewProvider(args.activeOnly));
      if (!isPreview) {
        return ref.watch(filterGroupsStateProvider(args.query));
      }
      final profileId = ref.watch(scopedProfileIdProvider(args.activeOnly));
      final groupPrefs = ref.watch(proxyGroupPrefsProvider);
      final groupSearch = ref.watch(groupSearchProvider);
      final fallbackQuery = SearchQuery(args.query);
      final currentGroups = ref.watch(
        scopedCurrentGroupsProvider(args.activeOnly),
      );
      final needsPurity = currentGroups.value.any((group) {
        final filter = groupPrefs.filterFor(profileId, group.name);
        return filter.antigravityOnly ||
            filter.geminiOnly ||
            filter.codexOnly ||
            filter.countries.isNotEmpty;
      });
      final purityMap = needsPurity
          ? ref.watch(scopedPurityMapProvider(profileId))
          : const <String, ProxyPurity>{};
      final groups = currentGroups.value.map((group) {
        final filter = groupPrefs.filterFor(profileId, group.name);
        final rawGroupQuery = groupSearch.queryFor(profileId, group.name);
        final effectiveQuery = rawGroupQuery.isNotEmpty
            ? SearchQuery(rawGroupQuery)
            : fallbackQuery;
        final hasNonTimeoutFilter =
            filter.antigravityOnly ||
            filter.geminiOnly ||
            filter.codexOnly ||
            filter.countries.isNotEmpty;
        if (!hasNonTimeoutFilter && effectiveQuery.isEmpty) {
          return group;
        }
        return group.copyWith(
          all: [
            for (final proxy in group.all)
              if (proxyMatchesFilter(
                proxy,
                searchQuery: effectiveQuery,
                filter: filter,
                purityMap: purityMap,
              ))
                proxy,
          ],
        );
      }).toList();
      return _sortScopedGroups(
        ref,
        _hideScopedTimeoutProxies(
          ref,
          currentGroups.copyWith(value: groups),
          activeOnly: args.activeOnly,
        ),
        activeOnly: args.activeOnly,
      );
    });

List<ProxyCountryCount> _computeProxyCountryCounts(
  List<Group> groups, {
  required List<Group> allGroups,
  required Map<String, ProxyPurity> purityMap,
}) {
  final seen = <String>{};
  final counts = <String, int>{};
  for (final group in groups) {
    for (final proxy in group.all) {
      if (!seen.add(proxy.name)) {
        continue;
      }
      if (!isLeafProxy(proxy, allGroups)) {
        continue;
      }
      final code = detectProxyCountryCode(
        proxy.name,
        purity: purityMap[proxy.name],
      );
      if (code != null) {
        counts[code] = (counts[code] ?? 0) + 1;
      }
    }
  }
  return [
    for (final entry in counts.entries) (code: entry.key, count: entry.value),
  ]..sort((a, b) {
    final byCount = b.count.compareTo(a.count);
    return byCount != 0 ? byCount : a.code.compareTo(b.code);
  });
}

final scopedProxyCountryCountsProvider =
    Provider.family<List<ProxyCountryCount>, bool>((ref, activeOnly) {
      final isPreview = ref.watch(scopedIsPreviewProvider(activeOnly));
      if (!isPreview) {
        return ref.watch(proxyCountryCountsProvider);
      }
      final groups = ref.watch(scopedCurrentGroupsProvider(activeOnly)).value;
      final allGroups = ref.watch(scopedGroupsProvider(activeOnly));
      final profileId = ref.watch(scopedProfileIdProvider(activeOnly));
      final purityMap = ref.watch(scopedPurityMapProvider(profileId));
      return _computeProxyCountryCounts(
        groups,
        allGroups: allGroups,
        purityMap: purityMap,
      );
    });

final scopedGroupCountryCountsProvider =
    Provider.family<
      List<ProxyCountryCount>,
      ({bool activeOnly, String? groupName})
    >((ref, args) {
      final groupName = args.groupName;
      if (groupName == null) {
        return ref.watch(scopedProxyCountryCountsProvider(args.activeOnly));
      }
      final groups = ref
          .watch(scopedCurrentGroupsProvider(args.activeOnly))
          .value;
      final allGroups = ref.watch(scopedGroupsProvider(args.activeOnly));
      final profileId = ref.watch(scopedProfileIdProvider(args.activeOnly));
      final purityMap = ref.watch(scopedPurityMapProvider(profileId));
      return _computeProxyCountryCounts(
        [
          for (final group in groups)
            if (group.name == groupName) group,
        ],
        allGroups: allGroups,
        purityMap: purityMap,
      );
    });

final scopedGroupTotalCountProvider =
    Provider.family<int, ({String groupName, bool activeOnly})>((ref, args) {
      final isPreview = ref.watch(scopedIsPreviewProvider(args.activeOnly));
      if (!isPreview) {
        return ref.watch(groupTotalCountProvider(args.groupName));
      }
      return ref.watch(
        scopedCurrentGroupsProvider(args.activeOnly).select(
          (state) => state.value.getGroup(args.groupName)?.all.length ?? 0,
        ),
      );
    });

final scopedProxiesListStateProvider = Provider.family<ProxiesListState, bool>((
  ref,
  activeOnly,
) {
  final isPreview = ref.watch(scopedIsPreviewProvider(activeOnly));
  if (!isPreview) {
    return ref.watch(proxiesListStateProvider);
  }
  final query = ref.watch(queryProvider(QueryTag.proxies));
  final currentGroups = ref.watch(
    scopedFilterGroupsProvider((query: query, activeOnly: activeOnly)),
  );
  final currentUnfoldSet = ref.watch(scopedUnfoldSetProvider(activeOnly));
  final cardType = ref.watch(
    proxiesStyleSettingProvider.select((state) => state.cardType),
  );
  return ProxiesListState(
    groups: currentGroups.value,
    currentUnfoldSet: currentUnfoldSet,
    proxyCardType: cardType,
  );
});

final scopedProxiesTabStateProvider = Provider.family<ProxiesTabState, bool>((
  ref,
  activeOnly,
) {
  final isPreview = ref.watch(scopedIsPreviewProvider(activeOnly));
  if (!isPreview) {
    return ref.watch(proxiesTabStateProvider);
  }
  final query = ref.watch(queryProvider(QueryTag.proxies));
  final currentGroups = ref.watch(
    scopedFilterGroupsProvider((query: query, activeOnly: activeOnly)),
  );
  final currentGroupName = ref.watch(
    scopedProfileProvider(
      activeOnly,
    ).select((state) => state?.currentGroupName),
  );
  final cardType = ref.watch(
    proxiesStyleSettingProvider.select((state) => state.cardType),
  );
  return ProxiesTabState(
    groups: currentGroups.value,
    currentGroupName: currentGroupName,
    proxyCardType: cardType,
  );
});

final scopedProxiesTabControllerStateProvider =
    Provider.family<ProxiesTabControllerState, bool>((ref, activeOnly) {
      final isPreview = ref.watch(scopedIsPreviewProvider(activeOnly));
      if (!isPreview) {
        return ref.watch(proxiesTabControllerStateProvider);
      }
      return ref.watch(
        scopedProxiesTabStateProvider(activeOnly).select(
          (state) => ProxiesTabControllerState(
            groupNames: state.groups.map((group) => group.name).toList(),
            currentGroupName: state.currentGroupName,
          ),
        ),
      );
    });

final scopedRealSelectedProxyStateProvider =
    Provider.family<SelectedProxyState, ({String proxyName, bool activeOnly})>((
      ref,
      args,
    ) {
      final isPreview = ref.watch(scopedIsPreviewProvider(args.activeOnly));
      if (!isPreview) {
        return ref.watch(realSelectedProxyStateProvider(args.proxyName));
      }
      final groups = ref.watch(scopedGroupsProvider(args.activeOnly));
      final selectedMap = ref.watch(scopedSelectedMapProvider(args.activeOnly));
      return computeRealSelectedProxyState(
        args.proxyName,
        groups: groups,
        selectedMap: selectedMap,
      );
    });

final scopedProxyNameProvider =
    Provider.family<String?, ({String groupName, bool activeOnly})>((
      ref,
      args,
    ) {
      final isPreview = ref.watch(scopedIsPreviewProvider(args.activeOnly));
      if (!isPreview) {
        return ref.watch(proxyNameProvider(args.groupName));
      }
      return ref.watch(
        scopedSelectedMapProvider(
          args.activeOnly,
        ).select((state) => state[args.groupName]),
      );
    });

final scopedSelectedProxyNameProvider =
    Provider.family<String?, ({String groupName, bool activeOnly})>((
      ref,
      args,
    ) {
      final isPreview = ref.watch(scopedIsPreviewProvider(args.activeOnly));
      if (!isPreview) {
        return ref.watch(selectedProxyNameProvider(args.groupName));
      }
      final proxyName = ref.watch(scopedProxyNameProvider(args));
      final group = ref.watch(
        scopedGroupsProvider(
          args.activeOnly,
        ).select((state) => state.getGroup(args.groupName)),
      );
      return group?.getCurrentSelectedName(proxyName ?? '');
    });

final scopedDelayProvider =
    Provider.family<
      int?,
      ({String proxyName, String? testUrl, bool activeOnly})
    >((ref, args) {
      final isPreview = ref.watch(scopedIsPreviewProvider(args.activeOnly));
      if (!isPreview) {
        return ref.watch(
          delayProvider(proxyName: args.proxyName, testUrl: args.testUrl),
        );
      }
      final profileId = ref.watch(scopedProfileIdProvider(args.activeOnly));
      if (profileId == null) {
        return null;
      }
      final currentTestUrl = ref.watch(realTestUrlProvider(args.testUrl));
      final proxyState = ref.watch(
        scopedRealSelectedProxyStateProvider((
          proxyName: args.proxyName,
          activeOnly: args.activeOnly,
        )),
      );
      final effectiveTestUrl = proxyState.testUrl.takeFirstValid([
        currentTestUrl,
      ]);
      final effectiveProxyName = proxyState.proxyName;
      return ref.watch(
        previewDelayDataSourceProvider.select(
          (state) => state[profileId]?[effectiveTestUrl]?[effectiveProxyName],
        ),
      );
    });

final scopedDelayTestPhaseProvider =
    Provider.family<
      DelayTestPhase?,
      ({String proxyName, String? testUrl, bool activeOnly})
    >((ref, args) {
      final isPreview = ref.watch(scopedIsPreviewProvider(args.activeOnly));
      if (!isPreview) {
        return ref.watch(
          delayTestPhaseProvider(
            proxyName: args.proxyName,
            testUrl: args.testUrl,
          ),
        );
      }
      final profileId = ref.watch(scopedProfileIdProvider(args.activeOnly));
      if (profileId == null) {
        return null;
      }
      final currentTestUrl = ref.watch(realTestUrlProvider(args.testUrl));
      final proxyState = ref.watch(
        scopedRealSelectedProxyStateProvider((
          proxyName: args.proxyName,
          activeOnly: args.activeOnly,
        )),
      );
      final effectiveTestUrl = proxyState.testUrl.takeFirstValid([
        currentTestUrl,
      ]);
      final key = previewDelayTestKey(
        profileId,
        effectiveTestUrl,
        proxyState.proxyName,
      );
      return ref.watch(pendingDelayTestsProvider.select((state) => state[key]));
    });

final scopedProxyPurityProvider =
    Provider.family<ProxyPurity?, ({String proxyName, int? profileId})>((
      ref,
      args,
    ) {
      return ref.watch(
        purityDataSourceProvider.select(
          (store) => proxyPurityLookup(store, args.profileId, args.proxyName),
        ),
      );
    });

final scopedPurityTestPhaseProvider =
    Provider.family<PurityTestPhase?, ({String proxyName, int? profileId})>((
      ref,
      args,
    ) {
      final key = purityTestKey(args.profileId, args.proxyName);
      return ref.watch(
        pendingPurityTestsProvider.select((state) => state[key]),
      );
    });

final scopedGroupDelayTestingProvider =
    Provider.family<bool, ({String groupName, bool activeOnly})>((ref, args) {
      final isPreview = ref.watch(scopedIsPreviewProvider(args.activeOnly));
      if (!isPreview) {
        return ref.watch(
          delayTestingGroupsProvider.select(
            (state) => state.contains(args.groupName),
          ),
        );
      }
      final profileId = ref.watch(scopedProfileIdProvider(args.activeOnly));
      if (profileId == null) {
        return false;
      }
      final key = previewGroupTestingKey(profileId, args.groupName);
      return ref.watch(
        previewDelayTestingGroupsProvider.select(
          (state) => state.contains(key),
        ),
      );
    });

final scopedGroupPurityTestingProvider =
    Provider.family<bool, ({String groupName, bool activeOnly})>((ref, args) {
      final isPreview = ref.watch(scopedIsPreviewProvider(args.activeOnly));
      if (!isPreview) {
        return ref.watch(
          purityTestingGroupsProvider.select(
            (state) => state.contains(args.groupName),
          ),
        );
      }
      final profileId = ref.watch(scopedProfileIdProvider(args.activeOnly));
      if (profileId == null) {
        return false;
      }
      final key = previewGroupTestingKey(profileId, args.groupName);
      return ref.watch(
        previewPurityTestingGroupsProvider.select(
          (state) => state.contains(key),
        ),
      );
    });

final scopedCurrentGroupDelayTestingProvider = Provider.family<bool, bool>((
  ref,
  activeOnly,
) {
  final isPreview = ref.watch(scopedIsPreviewProvider(activeOnly));
  if (!isPreview) {
    return ref.watch(currentGroupDelayTestingProvider);
  }
  final currentGroupName = ref.watch(
    scopedProxiesTabControllerStateProvider(
      activeOnly,
    ).select((state) => state.currentGroupName),
  );
  if (currentGroupName == null || currentGroupName.isEmpty) {
    return false;
  }
  return ref.watch(
    scopedGroupDelayTestingProvider((
      groupName: currentGroupName,
      activeOnly: activeOnly,
    )),
  );
});

final scopedCurrentGroupPurityTestingProvider = Provider.family<bool, bool>((
  ref,
  activeOnly,
) {
  final isPreview = ref.watch(scopedIsPreviewProvider(activeOnly));
  if (!isPreview) {
    return ref.watch(currentGroupPurityTestingProvider);
  }
  final currentGroupName = ref.watch(
    scopedProxiesTabControllerStateProvider(
      activeOnly,
    ).select((state) => state.currentGroupName),
  );
  if (currentGroupName == null || currentGroupName.isEmpty) {
    return false;
  }
  return ref.watch(
    scopedGroupPurityTestingProvider((
      groupName: currentGroupName,
      activeOnly: activeOnly,
    )),
  );
});
