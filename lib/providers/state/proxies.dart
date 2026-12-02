part of '../state.dart';

@riverpod
GroupsState currentGroupsState(Ref ref) {
  final mode = ref.watch(
    patchClashConfigProvider.select((state) => state.mode),
  );
  final groups = ref.watch(groupsProvider);
  final shown = switch (mode) {
    Mode.direct => const <Group>[],
    Mode.global => groups,
    Mode.rule => groups.where((item) => item.hidden == false),
  };
  return GroupsState(value: shown.map(_withoutSelection).toList());
}

Group _withoutSelection(Group group) {
  final all = group.all.any(_hasSelection)
      ? [
          for (final proxy in group.all)
            _hasSelection(proxy) ? proxy.copyWith(now: '') : proxy,
        ]
      : group.all;
  return group.copyWith(now: '', all: all);
}

bool _hasSelection(Proxy proxy) => proxy.now?.isNotEmpty ?? false;

@riverpod
ProxyState proxyState(Ref ref) {
  final suspend = ref.watch(suspendProvider);
  final isStart = ref.watch(runTimeProvider.select((state) => state != null));
  final systemProxySelector = ref.watch(
    networkSettingProvider.select(
      (state) => SystemProxySelectorState(
        systemProxy: state.systemProxy,
        bypassDomain: state.bypassDomain,
        pacScript: state.pacMode ? state.pacScript : null,
      ),
    ),
  );
  final mixedPort = ref.watch(
    patchClashConfigProvider.select((state) => state.mixedPort),
  );
  final moduleBypass = ref.watch(mitmModuleNetworkProvider).value?.bypassDomain;
  return ProxyState(
    isStart: suspend ? false : isStart,
    systemProxy: systemProxySelector.systemProxy,
    bassDomain:
        moduleBypass?.applyTo(systemProxySelector.bypassDomain) ??
        systemProxySelector.bypassDomain,
    port: mixedPort,
    pacScript: systemProxySelector.pacScript,
  );
}

/// Watching the delay map instead would drop nodes one probe at a time, and
/// reading it on any other rebuild would drop them whenever something
/// unrelated changed mid-test.
@riverpod
DelayMap delaysAtLastTestBatch(Ref ref) {
  ref.watch(sortNumProvider);
  ref.watch(proxyGroupPrefsProvider.select((state) => state.sortVersion));
  ref.listen(delayDataSourceProvider.select((state) => state.isEmpty), (
    _,
    isEmpty,
  ) {
    if (isEmpty) ref.invalidateSelf();
  });
  return {
    for (final entry in ref.read(delayDataSourceProvider).entries)
      entry.key: {...entry.value},
  };
}

@riverpod
Map<String, ProxyPurity> puritiesAtLastTestBatch(Ref ref) {
  final profileId = ref.watch(currentProfileIdProvider);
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
}

@riverpod
Map<String, int> purityScoresAtLastTestBatch(Ref ref) {
  final purities = ref.watch(puritiesAtLastTestBatchProvider);
  return {
    for (final entry in purities.entries)
      if (entry.value.score case final int score) entry.key: score,
  };
}

GroupsState _sortGroups(Ref ref, GroupsState groups) {
  final profileId = ref.watch(currentProfileIdProvider);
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
  return groups.copyWith(
    value: computeSort(
      groups: groups.value,
      sortTypeOfGroup: (name) => groupPrefs.sortFor(profileId, name),
      delayMap: anyNeedsDelay
          ? ref.watch(delaysAtLastTestBatchProvider)
          : const {},
      purityScoreMap: anyNeedsPurity
          ? ref.watch(purityScoresAtLastTestBatchProvider)
          : const {},
      purityMap: anyNeedsAiSort
          ? ref.watch(puritiesAtLastTestBatchProvider)
          : const {},
      speedMap: anyNeedsSpeed
          ? ref.watch(speedResultsAtLastBatchProvider(profileId))
          : const {},
      selectedMap: ref.watch(selectedMapProvider),
      defaultTestUrl: ref.watch(realTestUrlProvider()),
    ),
  );
}

@riverpod
GroupsState visibleGroupsState(Ref ref) {
  return _sortGroups(
    ref,
    _hideTimeoutProxies(ref, ref.watch(currentGroupsStateProvider)),
  );
}

GroupsState _hideTimeoutProxies(Ref ref, GroupsState groups) {
  final profileId = ref.watch(currentProfileIdProvider);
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
      allGroups: ref.watch(groupsProvider),
      delayMap: ref.watch(delaysAtLastTestBatchProvider),
      selectedMap: ref.watch(selectedMapProvider),
      defaultTestUrl: ref.watch(realTestUrlProvider()),
      shouldHideTimeout: (name) => groupPrefs.hideTimeoutFor(profileId, name),
    ),
  );
}

/// Applies per-group filter, per-group search, per-group timeout hiding, and
/// per-group sorting while preserving every group header even when its own
/// filter/search narrows it to zero matches.
@riverpod
GroupsState filterGroupsState(Ref ref, String query) {
  final currentGroups = ref.watch(currentGroupsStateProvider);
  final activeProfileId = ref.watch(currentProfileIdProvider);
  final groupPrefs = ref.watch(proxyGroupPrefsProvider);
  final groupSearch = ref.watch(groupSearchProvider);
  final fallbackQuery = SearchQuery(query);
  final needsPurity = currentGroups.value.any((group) {
    final filter = groupPrefs.filterFor(activeProfileId, group.name);
    return filter.antigravityOnly ||
        filter.geminiOnly ||
        filter.codexOnly ||
        filter.countries.isNotEmpty;
  });
  final purityMap = needsPurity
      ? purityMapForProfile(
          ref.watch(purityDataSourceProvider),
          activeProfileId,
        )
      : const <String, ProxyPurity>{};

  final groups = currentGroups.value
      .map((group) {
        final filter = groupPrefs.filterFor(activeProfileId, group.name);
        final rawGroupQuery = groupSearch.queryFor(activeProfileId, group.name);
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
      })
      .where((group) => fallbackQuery.isEmpty || group.all.isNotEmpty)
      .toList();

  return _sortGroups(
    ref,
    _hideTimeoutProxies(ref, currentGroups.copyWith(value: groups)),
  );
}

@riverpod
List<ProxyCountryCount> proxyCountryCounts(Ref ref) {
  final groups = ref.watch(currentGroupsStateProvider).value;
  final allGroups = ref.watch(groupsProvider);
  final activeProfileId = ref.watch(currentProfileIdProvider);
  final purityMap = purityMapForProfile(
    ref.watch(purityDataSourceProvider),
    activeProfileId,
  );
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

@riverpod
int groupTotalCount(Ref ref, String groupName) {
  return ref.watch(
    currentGroupsStateProvider.select(
      (state) => state.value.getGroup(groupName)?.all.length ?? 0,
    ),
  );
}

@riverpod
ProxiesListState proxiesListState(Ref ref) {
  final query = ref.watch(queryProvider(QueryTag.proxies));
  final currentGroups = ref.watch(filterGroupsStateProvider(query));
  final currentUnfoldSet = ref.watch(unfoldSetProvider);
  final cardType = ref.watch(
    proxiesStyleSettingProvider.select((state) => state.cardType),
  );
  return ProxiesListState(
    groups: currentGroups.value,
    currentUnfoldSet: currentUnfoldSet,
    proxyCardType: cardType,
  );
}

@riverpod
ProxiesTabState proxiesTabState(Ref ref) {
  final query = ref.watch(queryProvider(QueryTag.proxies));
  final currentGroups = ref.watch(filterGroupsStateProvider(query));
  final currentGroupName = ref.watch(
    currentProfileProvider.select((state) => state?.currentGroupName),
  );
  final cardType = ref.watch(
    proxiesStyleSettingProvider.select((state) => state.cardType),
  );
  return ProxiesTabState(
    groups: currentGroups.value,
    currentGroupName: currentGroupName,
    proxyCardType: cardType,
  );
}

@riverpod
bool isStart(Ref ref) {
  return ref.watch(runTimeProvider.select((state) => state != null));
}

@riverpod
ProxiesTabControllerState proxiesTabControllerState(Ref ref) {
  return ref.watch(
    proxiesTabStateProvider.select(
      (state) => ProxiesTabControllerState(
        groupNames: state.groups.map((group) => group.name).toList(),
        currentGroupName: state.currentGroupName,
      ),
    ),
  );
}

@riverpod
bool currentGroupDelayTesting(Ref ref) {
  final currentGroupName = ref.watch(
    proxiesTabControllerStateProvider.select((state) => state.currentGroupName),
  );
  return ref.watch(
    delayTestingGroupsProvider.select(
      (state) => state.contains(currentGroupName),
    ),
  );
}

@riverpod
bool currentGroupPurityTesting(Ref ref) {
  final currentGroupName = ref.watch(
    proxiesTabControllerStateProvider.select((state) => state.currentGroupName),
  );
  return ref.watch(
    purityTestingGroupsProvider.select(
      (state) => state.contains(currentGroupName),
    ),
  );
}

@riverpod
ProxyPurity? proxyPurity(Ref ref, String proxyName) {
  final profileId = ref.watch(currentProfileIdProvider);
  return ref.watch(
    purityDataSourceProvider.select(
      (store) => proxyPurityLookup(store, profileId, proxyName),
    ),
  );
}

@riverpod
PurityTestPhase? purityTestPhase(Ref ref, String proxyName) {
  final profileId = ref.watch(currentProfileIdProvider);
  final key = purityTestKey(profileId, proxyName);
  return ref.watch(pendingPurityTestsProvider.select((state) => state[key]));
}

@riverpod
String realTestUrl(Ref ref, [String? testUrl]) {
  final currentTestUrl = ref.watch(
    patchClashConfigProvider.select((state) => state.testUrl),
  );
  return testUrl.takeFirstValid([currentTestUrl]);
}

@riverpod
int? delay(Ref ref, {required String proxyName, String? testUrl}) {
  final currentTestUrl = ref.watch(realTestUrlProvider(testUrl));
  final proxyState = ref.watch(realSelectedProxyStateProvider(proxyName));
  final effectiveTestUrl = proxyState.testUrl.takeFirstValid([currentTestUrl]);
  final effectiveProxyName = proxyState.proxyName;
  return ref.watch(
    delayDataSourceProvider.select(
      (state) => state[effectiveTestUrl]?[effectiveProxyName],
    ),
  );
}

@riverpod
DelayTestPhase? delayTestPhase(
  Ref ref, {
  required String proxyName,
  String? testUrl,
}) {
  final currentTestUrl = ref.watch(realTestUrlProvider(testUrl));
  final proxyState = ref.watch(realSelectedProxyStateProvider(proxyName));
  final effectiveTestUrl = proxyState.testUrl.takeFirstValid([currentTestUrl]);
  final key = delayTestKey(effectiveTestUrl, proxyState.proxyName);
  return ref.watch(pendingDelayTestsProvider.select((state) => state[key]));
}

@riverpod
Map<String, String> selectedMap(Ref ref) {
  final selectedMap = ref.watch(
    currentProfileProvider.select((state) => state?.selectedMap ?? {}),
  );
  return selectedMap;
}

@riverpod
Set<String> unfoldSet(Ref ref) {
  final unfoldSet = ref.watch(
    currentProfileProvider.select((state) => state?.unfoldSet ?? {}),
  );
  return unfoldSet;
}

@riverpod
SelectedProxyState realSelectedProxyState(Ref ref, String proxyName) {
  final groups = ref.watch(groupsProvider);
  final selectedMap = ref.watch(selectedMapProvider);
  return computeRealSelectedProxyState(
    proxyName,
    groups: groups,
    selectedMap: selectedMap,
  );
}

@riverpod
String? proxyName(Ref ref, String groupName) {
  final proxyName = ref.watch(
    selectedMapProvider.select((state) => state[groupName]),
  );
  return proxyName;
}

@riverpod
String? selectedProxyName(Ref ref, String groupName) {
  final proxyName = ref.watch(proxyNameProvider(groupName));
  final group = ref.watch(
    groupsProvider.select((state) => state.getGroup(groupName)),
  );
  return group?.getCurrentSelectedName(proxyName ?? '');
}

@riverpod
({bool isProxies, int sortNum, ProxiesSortType sortType}) needUpdateGroups(
  Ref ref,
) {
  final isProxies = ref.watch(
    currentPageLabelProvider.select((state) => state == PageLabel.proxies),
  );
  final sortNum = ref.watch(sortNumProvider);
  final sortType = ref.watch(
    proxiesStyleSettingProvider.select((state) => state.sortType),
  );
  return (isProxies: isProxies, sortNum: sortNum, sortType: sortType);
}
