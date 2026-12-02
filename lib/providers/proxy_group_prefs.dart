import 'dart:async';

import 'package:collection/collection.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _mapEquality = MapEquality<String, ProxyGroupViewPrefs>();
const _outerMapEquality = MapEquality<String, Map<String, ProxyGroupViewPrefs>>(
  values: _mapEquality,
);
const _queryMapEquality = MapEquality<String, String>();
const _openSetEquality = SetEquality<String>();

String proxyGroupProfileKey(int? profileId) => '${profileId ?? 0}';

String groupScopeKey(int? profileId, String groupName) =>
    '${proxyGroupProfileKey(profileId)}\u0000$groupName';

ProxiesSortType defaultSortForGroup(String groupName) {
  return switch (groupName) {
    aiAntigravityGroupName => ProxiesSortType.antigravityDelay,
    aiGeminiGroupName => ProxiesSortType.geminiDelay,
    aiOpenAiGroupName => ProxiesSortType.codexDelay,
    _ => ProxiesSortType.none,
  };
}

List<ProxiesSortType> availableSortTypesForGroup(String groupName) {
  final ownAiSort = switch (groupName) {
    aiAntigravityGroupName => ProxiesSortType.antigravityDelay,
    aiGeminiGroupName => ProxiesSortType.geminiDelay,
    aiOpenAiGroupName => ProxiesSortType.codexDelay,
    _ => null,
  };
  if (ownAiSort == null) {
    return ProxiesSortType.values;
  }
  return [
    for (final option in ProxiesSortType.values)
      if (!option.isAiDelaySort || option == ownAiSort) option,
  ];
}

@immutable
class ProxyGroupViewPrefs {
  const ProxyGroupViewPrefs({this.filter = const ProxyFilter(), this.sortType});

  final ProxyFilter filter;

  /// `null` means inherit [defaultSortForGroup]; an explicit value (including
  /// [ProxiesSortType.none]) overrides the group default.
  final ProxiesSortType? sortType;

  ProxiesSortType effectiveSort(String groupName) {
    final candidate = sortType;
    if (candidate == null ||
        !availableSortTypesForGroup(groupName).contains(candidate)) {
      return defaultSortForGroup(groupName);
    }
    return candidate;
  }

  bool get isDefault => filter.isEmpty && sortType == null;

  ProxyGroupViewPrefs copyWith({
    ProxyFilter? filter,
    ProxiesSortType? sortType,
    bool clearSortType = false,
  }) {
    return ProxyGroupViewPrefs(
      filter: filter ?? this.filter,
      sortType: clearSortType ? null : (sortType ?? this.sortType),
    );
  }

  Map<String, Object?> toJson() => {
    if (filter.isActive) 'filter': filter.toJson(),
    if (sortType != null) 'sortType': sortType!.name,
  };

  factory ProxyGroupViewPrefs.fromJson(Map<String, Object?> json) {
    final rawFilter = json['filter'];
    final filter = rawFilter is Map
        ? ProxyFilter.fromJson(rawFilter.cast<String, Object?>())
        : const ProxyFilter();
    final rawSort = json['sortType'];
    final sortType = rawSort is String
        ? proxiesSortTypeSafeFromJson(rawSort)
        : null;
    return ProxyGroupViewPrefs(filter: filter, sortType: sortType);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ProxyGroupViewPrefs &&
            other.filter == filter &&
            other.sortType == sortType;
  }

  @override
  int get hashCode => Object.hash(filter, sortType);
}

@immutable
class ProxyGroupPrefsState {
  const ProxyGroupPrefsState({
    this.byProfile = const <String, Map<String, ProxyGroupViewPrefs>>{},
    this.sortVersion = 0,
  });

  final Map<String, Map<String, ProxyGroupViewPrefs>> byProfile;
  final int sortVersion;

  ProxyGroupViewPrefs prefsFor(int? profileId, String groupName) {
    return byProfile[proxyGroupProfileKey(profileId)]?[groupName] ??
        const ProxyGroupViewPrefs();
  }

  ProxyFilter filterFor(int? profileId, String groupName) {
    final filter = prefsFor(profileId, groupName).filter;
    if (aiDualTrackGroupNames.contains(groupName) &&
        (filter.antigravityOnly ||
            filter.geminiOnly ||
            filter.codexOnly ||
            filter.hideTimeout)) {
      return ProxyFilter(countries: filter.countries);
    }
    return filter;
  }

  ProxiesSortType sortFor(int? profileId, String groupName) {
    return prefsFor(profileId, groupName).effectiveSort(groupName);
  }

  bool hideTimeoutFor(int? profileId, String groupName) {
    return filterFor(profileId, groupName).hideTimeout;
  }

  Map<String, Object?> toJson() {
    final result = <String, Object?>{};
    for (final profileEntry in byProfile.entries) {
      final groupsJson = <String, Object?>{};
      for (final groupEntry in profileEntry.value.entries) {
        if (!groupEntry.value.isDefault) {
          groupsJson[groupEntry.key] = groupEntry.value.toJson();
        }
      }
      if (groupsJson.isNotEmpty) {
        result[profileEntry.key] = groupsJson;
      }
    }
    return result;
  }

  factory ProxyGroupPrefsState.fromJson(Map<String, Object?> json) {
    final byProfile = <String, Map<String, ProxyGroupViewPrefs>>{};
    for (final profileEntry in json.entries) {
      final rawGroups = profileEntry.value;
      if (rawGroups is! Map) {
        continue;
      }
      final groups = <String, ProxyGroupViewPrefs>{};
      for (final groupEntry in rawGroups.entries) {
        if (groupEntry.key is! String || groupEntry.value is! Map) {
          continue;
        }
        final prefs = ProxyGroupViewPrefs.fromJson(
          (groupEntry.value as Map).cast<String, Object?>(),
        );
        if (!prefs.isDefault) {
          groups[groupEntry.key as String] = prefs;
        }
      }
      if (groups.isNotEmpty) {
        byProfile[profileEntry.key] =
            Map<String, ProxyGroupViewPrefs>.unmodifiable(groups);
      }
    }
    return ProxyGroupPrefsState(
      byProfile: Map<String, Map<String, ProxyGroupViewPrefs>>.unmodifiable(
        byProfile,
      ),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ProxyGroupPrefsState &&
            other.sortVersion == sortVersion &&
            _outerMapEquality.equals(other.byProfile, byProfile);
  }

  @override
  int get hashCode =>
      Object.hash(sortVersion, _outerMapEquality.hash(byProfile));
}

class ProxyGroupPrefsController extends Notifier<ProxyGroupPrefsState> {
  @override
  ProxyGroupPrefsState build() {
    return const ProxyGroupPrefsState();
  }

  void seed(ProxyGroupPrefsState initial) {
    state = initial;
  }

  void _updateGroup(
    int? profileId,
    String groupName,
    ProxyGroupViewPrefs Function(ProxyGroupViewPrefs current) updater, {
    bool bumpSortVersion = false,
  }) {
    final pKey = proxyGroupProfileKey(profileId);
    final currentGroup = state.prefsFor(profileId, groupName);
    final nextGroup = updater(currentGroup);
    if (nextGroup == currentGroup) {
      return;
    }
    final nextByProfile = <String, Map<String, ProxyGroupViewPrefs>>{
      for (final entry in state.byProfile.entries)
        entry.key: Map<String, ProxyGroupViewPrefs>.of(entry.value),
    };
    final profileGroups = nextByProfile.putIfAbsent(
      pKey,
      () => <String, ProxyGroupViewPrefs>{},
    );
    if (nextGroup.isDefault) {
      profileGroups.remove(groupName);
      if (profileGroups.isEmpty) {
        nextByProfile.remove(pKey);
      }
    } else {
      profileGroups[groupName] = nextGroup;
    }
    state = ProxyGroupPrefsState(
      byProfile: Map<String, Map<String, ProxyGroupViewPrefs>>.unmodifiable({
        for (final entry in nextByProfile.entries)
          entry.key: Map<String, ProxyGroupViewPrefs>.unmodifiable(entry.value),
      }),
      sortVersion: bumpSortVersion ? state.sortVersion + 1 : state.sortVersion,
    );
    unawaited(preferences.saveProxyGroupViewPrefs(state.toJson()));
  }

  void toggleAntigravity(int? profileId, String groupName) {
    _updateGroup(
      profileId,
      groupName,
      (current) => current.copyWith(
        filter: current.filter.copyWith(
          antigravityOnly: !current.filter.antigravityOnly,
        ),
      ),
    );
  }

  void toggleGemini(int? profileId, String groupName) {
    _updateGroup(
      profileId,
      groupName,
      (current) => current.copyWith(
        filter: current.filter.copyWith(geminiOnly: !current.filter.geminiOnly),
      ),
    );
  }

  void toggleCodex(int? profileId, String groupName) {
    _updateGroup(
      profileId,
      groupName,
      (current) => current.copyWith(
        filter: current.filter.copyWith(codexOnly: !current.filter.codexOnly),
      ),
    );
  }

  void toggleHideTimeout(int? profileId, String groupName) {
    _updateGroup(
      profileId,
      groupName,
      (current) => current.copyWith(
        filter: current.filter.copyWith(
          hideTimeout: !current.filter.hideTimeout,
        ),
      ),
      bumpSortVersion: true,
    );
  }

  void toggleCountry(int? profileId, String groupName, String countryCode) {
    final normalized = countryCode.trim().toUpperCase();
    if (normalized.isEmpty) {
      return;
    }
    _updateGroup(profileId, groupName, (current) {
      final next = Set<String>.from(current.filter.countries);
      if (!next.remove(normalized)) {
        next.add(normalized);
      }
      return current.copyWith(
        filter: current.filter.copyWith(countries: Set.unmodifiable(next)),
      );
    });
  }

  void clearCountries(int? profileId, String groupName) {
    _updateGroup(profileId, groupName, (current) {
      if (current.filter.countries.isEmpty) {
        return current;
      }
      return current.copyWith(
        filter: current.filter.copyWith(countries: const <String>{}),
      );
    });
  }

  void clearFilter(int? profileId, String groupName) {
    _updateGroup(profileId, groupName, (current) {
      if (current.filter.isEmpty) {
        return current;
      }
      return current.copyWith(filter: const ProxyFilter());
    }, bumpSortVersion: true);
  }

  void setSortType(int? profileId, String groupName, ProxiesSortType sortType) {
    _updateGroup(
      profileId,
      groupName,
      (current) => current.copyWith(sortType: sortType),
      bumpSortVersion: true,
    );
  }
}

final proxyGroupPrefsProvider =
    NotifierProvider<ProxyGroupPrefsController, ProxyGroupPrefsState>(
      ProxyGroupPrefsController.new,
    );

@immutable
class GroupSearchState {
  const GroupSearchState({
    this.queries = const <String, String>{},
    this.openKeys = const <String>{},
  });

  final Map<String, String> queries;
  final Set<String> openKeys;

  String queryFor(int? profileId, String groupName) =>
      queries[groupScopeKey(profileId, groupName)] ?? '';

  bool isOpen(int? profileId, String groupName) =>
      openKeys.contains(groupScopeKey(profileId, groupName));

  bool hasQuery(int? profileId, String groupName) =>
      queryFor(profileId, groupName).trim().isNotEmpty;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is GroupSearchState &&
            _queryMapEquality.equals(other.queries, queries) &&
            _openSetEquality.equals(other.openKeys, openKeys);
  }

  @override
  int get hashCode => Object.hash(
    _queryMapEquality.hash(queries),
    _openSetEquality.hash(openKeys),
  );
}

class GroupSearchController extends Notifier<GroupSearchState> {
  @override
  GroupSearchState build() => const GroupSearchState();

  void open(int? profileId, String groupName) {
    final key = groupScopeKey(profileId, groupName);
    if (state.openKeys.contains(key)) {
      return;
    }
    state = GroupSearchState(
      queries: state.queries,
      openKeys: Set<String>.unmodifiable({...state.openKeys, key}),
    );
  }

  void close(int? profileId, String groupName) {
    final key = groupScopeKey(profileId, groupName);
    if (!state.openKeys.contains(key) && !state.queries.containsKey(key)) {
      return;
    }
    final nextOpen = Set<String>.of(state.openKeys)..remove(key);
    final nextQueries = Map<String, String>.of(state.queries)..remove(key);
    state = GroupSearchState(
      queries: Map<String, String>.unmodifiable(nextQueries),
      openKeys: Set<String>.unmodifiable(nextOpen),
    );
  }

  void toggle(int? profileId, String groupName) {
    if (state.isOpen(profileId, groupName)) {
      close(profileId, groupName);
    } else {
      open(profileId, groupName);
    }
  }

  void setQuery(int? profileId, String groupName, String query) {
    final key = groupScopeKey(profileId, groupName);
    if ((state.queries[key] ?? '') == query) {
      return;
    }
    final nextQueries = Map<String, String>.of(state.queries);
    if (query.isEmpty) {
      nextQueries.remove(key);
    } else {
      nextQueries[key] = query;
    }
    state = GroupSearchState(
      queries: Map<String, String>.unmodifiable(nextQueries),
      openKeys: state.openKeys,
    );
  }

  void clear(int? profileId, String groupName) {
    final key = groupScopeKey(profileId, groupName);
    if (!state.queries.containsKey(key)) {
      return;
    }
    final nextQueries = Map<String, String>.of(state.queries)..remove(key);
    state = GroupSearchState(
      queries: Map<String, String>.unmodifiable(nextQueries),
      openKeys: state.openKeys,
    );
  }
}

final groupSearchProvider =
    NotifierProvider<GroupSearchController, GroupSearchState>(
      GroupSearchController.new,
    );
