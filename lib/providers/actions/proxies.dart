part of '../action.dart';

class _DelayTestTarget {
  const _DelayTestTarget({
    required this.proxyName,
    required this.testUrl,
    required this.key,
  });

  final String proxyName;
  final String testUrl;
  final String key;
}

typedef _DelayTestBatch = ({List<Proxy> proxies, String? testUrl});

class _DelayTestJob {
  _DelayTestJob(Iterable<String> keys, this.timeout, {this.previewProfileId})
    : held = keys.toSet();

  final Set<String> held;
  final Duration timeout;
  final int? previewProfileId;
  final Set<String> startedOnDispatch = {};
  bool cancelled = false;
}

class _PurityTestJob {
  _PurityTestJob(
    Iterable<String> keys, {
    required this.forceRefresh,
    required this.targetProfileId,
    this.previewProfileId,
  }) : held = keys.toSet();

  final Set<String> held;
  final bool forceRefresh;
  final int targetProfileId;
  final int? previewProfileId;
  final Set<String> startedOnDispatch = {};
  final CancelToken cancelToken = CancelToken();
  final Map<String, Future<IpQuality?>> ipLookups = {};
  final Map<String, Future<SharedExitIpGoogleVerdict>> exitIpGoogleVerdicts =
      {};
  final Map<String, List<int>> agStageSamples = {};
  final Map<String, int> agStageAttempts = {};
  final Map<String, List<int>> gmStageSamples = {};
  final Map<String, int> gmStageAttempts = {};
  final Map<String, List<int>> cxStageSamples = {};
  final Map<String, int> cxStageAttempts = {};
  bool cancelled = false;

  void cancel() {
    cancelled = true;
    held.clear();
    if (!cancelToken.isCancelled) {
      cancelToken.cancel('purity test cancelled');
    }
  }
}

class _PurityBackfillJob {
  _PurityBackfillJob({required this.targetProfileId, this.previewProfileId});

  final int targetProfileId;
  final int? previewProfileId;
  final CancelToken cancelToken = CancelToken();
  final Map<String, Future<IpQuality?>> ipLookups = {};
  Timer? _waitTimer;
  Completer<void>? _waitCompleter;
  bool cancelled = false;

  Future<void> waitInterval(Duration duration) {
    if (cancelled || duration <= Duration.zero) {
      return Future.value();
    }
    final completer = Completer<void>();
    _waitCompleter = completer;
    _waitTimer = Timer(duration, () {
      _waitTimer = null;
      _waitCompleter = null;
      if (!completer.isCompleted) {
        completer.complete();
      }
    });
    return completer.future;
  }

  void cancel() {
    cancelled = true;
    _waitTimer?.cancel();
    _waitTimer = null;
    final completer = _waitCompleter;
    _waitCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
    if (!cancelToken.isCancelled) {
      cancelToken.cancel('purity backfill cancelled');
    }
  }
}

class LoadingIpQualityNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void add(String key) {
    if (state.contains(key)) return;
    state = {...state, key};
  }

  void remove(String key) {
    if (!state.contains(key)) return;
    state = {...state}..remove(key);
  }

  void clear() {
    if (state.isEmpty) return;
    state = const {};
  }
}

final loadingIpQualityProvider =
    NotifierProvider<LoadingIpQualityNotifier, Set<String>>(
      LoadingIpQualityNotifier.new,
    );

String aiGatewayProbeKey(
  int? profileId,
  String proxyName,
  AiGatewayProbeTarget target,
) => '${purityTestKey(profileId, proxyName)}\x00${target.name}';

class LoadingAiGatewayProbesNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void add(String key) {
    if (state.contains(key)) return;
    state = {...state, key};
  }

  void remove(String key) {
    if (!state.contains(key)) return;
    state = {...state}..remove(key);
  }

  void removeProfile(int profileId) {
    final prefix = '$profileId\x00';
    final next = state.where((key) => !key.startsWith(prefix)).toSet();
    if (next.length == state.length) return;
    state = next;
  }

  void clear() {
    if (state.isEmpty) return;
    state = const {};
  }
}

final loadingAiGatewayProbesProvider =
    NotifierProvider<LoadingAiGatewayProbesNotifier, Set<String>>(
      LoadingAiGatewayProbesNotifier.new,
    );

const _skippedPurityProxyTypes = {
  'Direct',
  'Reject',
  'RejectDrop',
  'Pass',
  'PassRule',
  'Rematch',
  'Compatible',
  'Dns',
};

const _skippedPurityProxyNames = {
  'DIRECT',
  'REJECT',
  'REJECT-DROP',
  'PASS',
  'PASS-RULE',
  'COMPATIBLE',
};

bool isPurityTestableProxy(Proxy proxy, List<Group> groups) {
  if (_skippedPurityProxyNames.contains(proxy.name.toUpperCase())) {
    return false;
  }
  if (_skippedPurityProxyTypes.contains(proxy.type)) {
    return false;
  }
  if (GroupTypeExtension.getGroupType(proxy.type) != null) {
    return false;
  }
  if (groups.getGroup(proxy.name) != null) {
    return false;
  }
  return true;
}

class DashboardTopBarRetestingNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  bool start() {
    if (state) return false;
    state = true;
    return true;
  }

  void stop() {
    state = false;
  }
}

final dashboardTopBarRetestingProvider =
    NotifierProvider<DashboardTopBarRetestingNotifier, bool>(
      DashboardTopBarRetestingNotifier.new,
    );

@Riverpod(keepAlive: true)
class ProxiesAction extends _$ProxiesAction {
  CoreController get _core => ref.read(coreHandlerProvider);

  final TaskPool _delayTestPool = TaskPool(maxConcurrentDelayTests);

  final TaskPool _aiFastProbePool = TaskPool(maxConcurrentAiFastProbes);

  final TaskPool _aiVerifyProbePool = TaskPool(maxConcurrentAiVerifyProbes);

  final TaskPool _aiCalibrateProbePool = TaskPool(
    maxConcurrentAiCalibrateProbes,
  );

  final List<_DelayTestJob> _delayTestJobs = [];

  final List<_PurityTestJob> _purityTestJobs = [];

  _PurityBackfillJob? _purityBackfillJob;

  Future<void>? _purityBackfillFuture;

  @visibleForTesting
  Future<void>? get purityBackfillFuture => _purityBackfillFuture;

  final Map<String, Future<void>> _inFlightIpQualityLoads = {};

  final Map<String, Future<void>> _inFlightSingleAiProbes = {};

  final Map<String, int> _singleProbeEpochs = {};

  int _globalSingleProbeEpoch = 0;

  Duration purityBackfillInterval = topTierSPurityBackfillInterval;

  Duration fastProbeRetryGap = aiFastRetryGap;

  Duration calibrationRoundGap = aiCalibrationRoundGap;

  final List<Delay> _bufferedDelays = [];

  final Map<int, List<Delay>> _bufferedPreviewDelays = {};

  final List<String> _bufferedStarts = [];

  final List<String> _bufferedFinishes = [];

  Timer? _delayFlushTimer;

  final List<ProxyPurity> _bufferedPurities = [];

  final List<String> _bufferedPurityStarts = [];

  final List<String> _bufferedPurityFinishes = [];

  Timer? _purityFlushTimer;

  final Map<String, String> _pendingSelectedRollback = {};

  @override
  void build() {
    ref.onDispose(() {
      _delayFlushTimer?.cancel();
      _purityFlushTimer?.cancel();
      _cancelPurityBackfill();
      for (final job in _purityTestJobs) {
        job.cancel();
      }
    });
    ref.listen(coreStatusProvider, (_, next) {
      if (next != CoreStatus.connected) {
        cancelDelayTests();
        cancelPurityTests();
      }
    });
  }

  void _cancelPurityBackfill() {
    _purityBackfillJob?.cancel();
    _purityBackfillJob = null;
  }

  void cancelDelayTests() {
    for (final job in _delayTestJobs) {
      job.cancelled = true;
      job.held.clear();
    }
    _delayFlushTimer?.cancel();
    _delayFlushTimer = null;
    _bufferedDelays.clear();
    _bufferedPreviewDelays.clear();
    _bufferedStarts.clear();
    _bufferedFinishes.clear();
    ref.read(pendingDelayTestsProvider.notifier).clear();
  }

  void _bumpSingleProbeEpoch(String proxyKey) {
    _singleProbeEpochs[proxyKey] = (_singleProbeEpochs[proxyKey] ?? 0) + 1;
  }

  void _bumpProfileSingleProbeEpochs(int profileId) {
    final prefix = '$profileId\x00';
    final keys = <String>{
      ..._singleProbeEpochs.keys,
      for (final key in _inFlightSingleAiProbes.keys)
        if (key.lastIndexOf('\x00') case final sep when sep > 0)
          key.substring(0, sep),
    };
    for (final key in keys) {
      if (key.startsWith(prefix)) {
        _bumpSingleProbeEpoch(key);
      }
    }
    _inFlightSingleAiProbes.removeWhere((key, _) => key.startsWith(prefix));
  }

  void cancelPurityTests() {
    _cancelPurityBackfill();
    _globalSingleProbeEpoch++;
    _inFlightSingleAiProbes.clear();
    for (final job in _purityTestJobs) {
      job.cancel();
    }
    _purityFlushTimer?.cancel();
    _purityFlushTimer = null;
    _bufferedPurities.clear();
    _bufferedPurityStarts.clear();
    _bufferedPurityFinishes.clear();
    ref.read(pendingPurityTestsProvider.notifier).clear();
    ref.read(loadingIpQualityProvider.notifier).clear();
    ref.read(loadingAiGatewayProbesProvider.notifier).clear();
  }

  void cancelPreviewTests(int profileId) {
    final abandonedDelayStarted = <String>[];
    final abandonedDelayQueued = <String>[];
    for (final job in _delayTestJobs) {
      if (job.previewProfileId != profileId) {
        continue;
      }
      job.cancelled = true;
      for (final key in job.held) {
        if (job.startedOnDispatch.contains(key)) {
          abandonedDelayStarted.add(key);
        } else {
          abandonedDelayQueued.add(key);
        }
      }
      job.held.clear();
    }
    _bufferedPreviewDelays.remove(profileId);
    if (abandonedDelayStarted.isNotEmpty || abandonedDelayQueued.isNotEmpty) {
      ref
          .read(pendingDelayTestsProvider.notifier)
          .apply(
            finished: abandonedDelayStarted,
            released: abandonedDelayQueued,
          );
    }
    ref
        .read(previewDelayTestingGroupsProvider.notifier)
        .clearProfile(profileId);

    final abandonedPurityStarted = <String>[];
    final abandonedPurityQueued = <String>[];
    for (final job in _purityTestJobs) {
      if (job.previewProfileId != profileId) {
        continue;
      }
      for (final key in job.held) {
        if (job.startedOnDispatch.contains(key)) {
          abandonedPurityStarted.add(key);
        } else {
          abandonedPurityQueued.add(key);
        }
      }
      job.cancel();
    }
    if (abandonedPurityStarted.isNotEmpty || abandonedPurityQueued.isNotEmpty) {
      ref
          .read(pendingPurityTestsProvider.notifier)
          .apply(
            finished: abandonedPurityStarted,
            released: abandonedPurityQueued,
          );
    }
    _bumpProfileSingleProbeEpochs(profileId);
    ref.read(loadingAiGatewayProbesProvider.notifier).removeProfile(profileId);
    ref
        .read(previewPurityTestingGroupsProvider.notifier)
        .clearProfile(profileId);
  }

  void _schedulePurityFlush() {
    _purityFlushTimer ??= Timer(renderThrottleDuration, _flushPurityResults);
  }

  void _flushPurityResults() {
    _purityFlushTimer?.cancel();
    _purityFlushTimer = null;
    if (_bufferedPurities.isNotEmpty) {
      final purities = List.of(_bufferedPurities);
      _bufferedPurities.clear();
      ref.read(purityDataSourceProvider.notifier).setPurities(purities);
    }
    if (_bufferedPurityStarts.isNotEmpty ||
        _bufferedPurityFinishes.isNotEmpty) {
      final started = List.of(_bufferedPurityStarts);
      final finished = List.of(_bufferedPurityFinishes);
      _bufferedPurityStarts.clear();
      _bufferedPurityFinishes.clear();
      ref
          .read(pendingPurityTestsProvider.notifier)
          .apply(started: started, finished: finished);
    }
  }

  void _scheduleDelayFlush() {
    _delayFlushTimer ??= Timer(renderThrottleDuration, _flushDelayResults);
  }

  void _flushDelayResults() {
    _delayFlushTimer?.cancel();
    _delayFlushTimer = null;
    if (_bufferedDelays.isNotEmpty) {
      final delays = List.of(_bufferedDelays);
      _bufferedDelays.clear();
      ref.read(delayDataSourceProvider.notifier).setDelays(delays);
    }
    if (_bufferedPreviewDelays.isNotEmpty) {
      final batches = Map<int, List<Delay>>.of(_bufferedPreviewDelays);
      _bufferedPreviewDelays.clear();
      final previewNotifier = ref.read(previewDelayDataSourceProvider.notifier);
      for (final entry in batches.entries) {
        previewNotifier.setDelays(entry.key, entry.value);
      }
    }
    if (_bufferedStarts.isNotEmpty || _bufferedFinishes.isNotEmpty) {
      final started = List.of(_bufferedStarts);
      final finished = List.of(_bufferedFinishes);
      _bufferedStarts.clear();
      _bufferedFinishes.clear();
      ref
          .read(pendingDelayTestsProvider.notifier)
          .apply(started: started, finished: finished);
    }
  }

  void updateGroupsDebounce([Duration? duration]) {
    debouncer.call(FunctionTag.updateGroups, updateGroups, duration: duration);
  }

  void changeProxyDebounce(String groupName, String proxyName) {
    _pendingSelectedRollback.putIfAbsent(
      groupName,
      () => _currentSelectedName(groupName),
    );
    ref
        .read(profilesActionProvider.notifier)
        .updateCurrentSelectedMap(groupName, proxyName);
    if (aiDualTrackGroupNames.contains(groupName)) {
      ref
          .read(aiRoutingProvider.notifier)
          .recordManualSelection(groupName: groupName, proxyName: proxyName);
    }
    debouncer.call((FunctionTag.changeProxy, groupName), (
      String groupName,
      String proxyName,
    ) async {
      await changeProxy(groupName: groupName, proxyName: proxyName);
      updateGroupsDebounce();
    }, args: [groupName, proxyName]);
  }

  String _currentSelectedName(String groupName) {
    return ref.read(currentProfileProvider)?.selectedMap[groupName] ?? '';
  }

  Future<void> updateGroups() async {
    try {
      ref.read(groupsProvider.notifier).value = await retry(
        task: () async {
          final delayMap = ref.read(delayDataSourceProvider);
          final activeProfileId = ref.read(currentProfileIdProvider);
          final purityMap = purityMapForProfile(
            ref.read(purityDataSourceProvider),
            activeProfileId,
          );
          final purityScoreMap = {
            for (final entry in purityMap.entries)
              if (entry.value.score case final int score) entry.key: score,
          };
          final testUrl = ref.read(
            patchClashConfigProvider.select((state) => state.testUrl),
          );
          final selectedMap = ref.read(
            currentProfileProvider.select((state) => state?.selectedMap ?? {}),
          );
          try {
            return await _core.getProxiesGroups(
              selectedMap: selectedMap,
              sortType: ProxiesSortType.none,
              delayMap: delayMap,
              purityScoreMap: purityScoreMap,
              purityMap: purityMap,
              defaultTestUrl: testUrl,
            );
          } catch (e) {
            commonPrint.log(
              'updateGroups error: $e',
              logLevel: coreFailureLogLevel(e),
            );
            return [];
          }
        },
        retryIf: (res) => res.isEmpty,
      );
    } catch (e) {
      // The Core failure path already runs inside the retry task above; a
      // throw here only means ref.read hit a disposed container or the
      // groupsProvider write itself failed.
      commonPrint.log(
        'updateGroups failed: $e',
        logLevel: coreFailureLogLevel(e),
      );
    }
  }

  void updateCurrentGroupName(String groupName, {int? profileId}) {
    final profile = profileId != null
        ? ref.read(profilesProvider).getProfile(profileId)
        : ref.read(currentProfileProvider);
    if (profile == null || profile.currentGroupName == groupName) return;
    ref
        .read(profilesProvider.notifier)
        .put(profile.copyWith(currentGroupName: groupName));
  }

  void updateCurrentUnfoldSet(Set<String> value, {int? profileId}) {
    final profile = profileId != null
        ? ref.read(profilesProvider).getProfile(profileId)
        : ref.read(currentProfileProvider);
    if (profile == null) return;
    ref.read(profilesProvider.notifier).put(profile.copyWith(unfoldSet: value));
  }

  void setDelay(Delay delay) {
    _bufferedDelays.add(delay);
    _scheduleDelayFlush();
  }

  void _setPreviewDelay(int profileId, Delay delay) {
    (_bufferedPreviewDelays[profileId] ??= []).add(delay);
    _scheduleDelayFlush();
  }

  Future<void> changeProxy({
    required String groupName,
    required String proxyName,
    bool isManual = true,
    bool? closeConnectionsOverride,
  }) async {
    final profilesAction = ref.read(profilesActionProvider.notifier);
    final rollbackName =
        _pendingSelectedRollback.remove(groupName) ??
        _currentSelectedName(groupName);
    profilesAction.updateCurrentSelectedMap(groupName, proxyName);
    final ChangeProxyResult result;
    try {
      result = await _core.changeProxy(
        ChangeProxyParams(groupName: groupName, proxyName: proxyName),
      );
      if (result.message.isNotEmpty) {
        throw MessageException(result.message);
      }
    } catch (error) {
      commonPrint.log(
        'changeProxy($groupName -> $proxyName) failed: $error',
        logLevel: coreFailureLogLevel(error),
      );
      profilesAction.updateCurrentSelectedMap(groupName, rollbackName);
      if (aiDualTrackGroupNames.contains(groupName)) {
        ref.read(aiRoutingProvider.notifier).syncFromSelectedMap();
      }
      dialogs.showBanner(
        currentAppLocalizations.changeProxyFailedTip,
        level: BannerLevel.error,
      );
      return;
    }
    if (isManual) {
      if (aiDualTrackGroupNames.contains(groupName)) {
        ref
            .read(aiRoutingProvider.notifier)
            .recordManualSelection(groupName: groupName, proxyName: proxyName);
      }
      ref
          .read(proxyAutoSelectProvider.notifier)
          .recordManualSelection(
            ref.read(currentProfileIdProvider),
            groupName,
            proxyName,
          );
    }
    if (!result.changed) {
      return;
    }
    final shouldCloseConnections =
        closeConnectionsOverride ??
        ref.read(appSettingProvider).closeConnections;
    try {
      if (shouldCloseConnections) {
        await _core.closeGroupConnections(groupName);
      } else {
        await _core.resetConnections();
      }
    } catch (error) {
      commonPrint.log(
        'changeProxy($groupName -> $proxyName) connection reset failed: $error',
        logLevel: coreFailureLogLevel(error),
      );
    }
    // After the reset, which closes the probes out through the tunnel too.
    ref.read(routeTrackerProvider.notifier).markPicked();
  }

  Future<void> updateProvider(
    ExternalProvider provider, {
    bool showLoading = false,
  }) async {
    final operation = showLoading
        ? ref
              .read(updatingKeysProvider.notifier)
              .start(provider.updatingKey, scope: UpdatingScope.core)
        : null;
    try {
      final clashProvidersAction = ref.read(
        clashProvidersActionProvider.notifier,
      );
      final ruleSet = await clashProvidersAction.remoteProviderOf(provider);
      if (ruleSet != null && !await clashProvidersAction.syncRemote(ruleSet)) {
        return;
      }
      await _core.updateExternalProvider(provider.name);
      ref
          .read(providersProvider.notifier)
          .setProvider(await _core.getExternalProvider(provider.name));
    } finally {
      if (operation != null) {
        ref
            .read(updatingKeysProvider.notifier)
            .stop(provider.updatingKey, operation);
      }
    }
  }

  Future<void> sideLoadExternalProvider(
    ExternalProvider provider,
    String data, {
    bool showLoading = false,
  }) async {
    final operation = showLoading
        ? ref
              .read(updatingKeysProvider.notifier)
              .start(provider.updatingKey, scope: UpdatingScope.core)
        : null;
    try {
      await _core.sideLoadExternalProvider(
        providerName: provider.name,
        data: data,
      );
      ref
          .read(providersProvider.notifier)
          .setProvider(await _core.getExternalProvider(provider.name));
    } finally {
      if (operation != null) {
        ref
            .read(updatingKeysProvider.notifier)
            .stop(provider.updatingKey, operation);
      }
    }
  }

  Future<void> addToLocalProxies(String proxyName) async {
    final appLocalizations = currentAppLocalizations;
    final definition = await _core.getProxyDefinition(proxyName);
    if (definition == null) {
      throw MessageException(
        appLocalizations.customIssueMissingProxies(proxyName),
      );
    }
    final (proxies, groupNames) = await (
      database.customProxiesDao.query().get(),
      database.proxyGroupsDao.names().get(),
    ).wait;
    final (:name, :added) = importProxy(
      definition,
      existing: [for (final proxy in proxies) proxy.definition],
      groupNames: groupNames.toSet(),
    );
    if (added == null) {
      dialogs.showBanner(appLocalizations.alreadyInLocalProxies(name));
      return;
    }
    final order = indexing.generateKeyBetween(
      proxies.map((proxy) => proxy.order).nonNulls.lastOrNull,
      null,
    );
    await database.customProxies.put(
      CustomProxy.fromDefinition(added).copyWith(order: order).toCompanion(),
    );
    dialogs.showBanner(appLocalizations.addedToLocalProxies(name));
  }

  Future<void> proxyDelayTest(
    Proxy proxy, [
    String? testUrl,
    int? previewProfileId,
  ]) {
    return _runDelayTests([
      (proxies: [proxy], testUrl: testUrl),
    ], previewProfileId: previewProfileId);
  }

  Future<void> delayTest(
    List<Proxy> proxies, [
    String? testUrl,
    int? previewProfileId,
  ]) async {
    await _runDelayTests([
      (proxies: proxies, testUrl: testUrl),
    ], previewProfileId: previewProfileId);
    ref.read(sortNumProvider.notifier).add();
  }

  Future<void> delayTestGroups(List<Group> groups) async {
    await _runDelayTests([
      for (final group in groups) (proxies: group.all, testUrl: group.testUrl),
    ]);
    ref.read(sortNumProvider.notifier).add();
  }

  List<Proxy> _pageGroupTestTargets(
    Group group, {
    required bool matchSearch,
    required bool respectHideTimeout,
    int? previewProfileId,
  }) {
    if (!matchSearch) {
      return group.all;
    }
    final targetProfileId =
        previewProfileId ?? ref.read(currentProfileIdProvider);
    final groupPrefs = ref.read(proxyGroupPrefsProvider);
    final filter = groupPrefs.filterFor(targetProfileId, group.name);
    final groupQuery = ref
        .read(groupSearchProvider)
        .queryFor(targetProfileId, group.name);
    final query = SearchQuery(groupQuery);
    final purityMap = filter.isActive
        ? purityMapForProfile(
            ref.read(purityDataSourceProvider),
            targetProfileId,
          )
        : const <String, ProxyPurity>{};
    final filtered = filterProxies(
      proxies: group.all,
      searchQuery: query,
      filter: filter,
      purityMap: purityMap,
    );
    if (!respectHideTimeout || !filter.hideTimeout) {
      return filtered;
    }
    final allGroups = previewProfileId != null
        ? ref.read(profilePreviewProvider).groups
        : ref.read(groupsProvider);
    final delayMap = previewProfileId != null
        ? (ref.read(previewDelayDataSourceProvider)[previewProfileId] ??
              const {})
        : ref.read(delaysAtLastTestBatchProvider);
    final selectedMap = previewProfileId != null
        ? (ref
                  .read(profilesProvider)
                  .getProfile(previewProfileId)
                  ?.selectedMap ??
              const {})
        : ref.read(selectedMapProvider);
    final visible = computeHideTimeout(
      groups: [group.copyWith(all: filtered)],
      allGroups: allGroups,
      delayMap: delayMap,
      selectedMap: selectedMap,
      defaultTestUrl: ref.read(realTestUrlProvider()),
    );
    return visible.single.all;
  }

  Future<void> delayTestPageGroup(
    String groupName, {
    bool matchSearch = true,
    int? previewProfileId,
  }) async {
    final groups = previewProfileId != null
        ? ref.read(profilePreviewProvider).groups
        : ref.read(groupsProvider);
    final group = groups.getGroup(groupName);
    if (group == null) {
      return;
    }
    if (previewProfileId != null) {
      final testing = ref.read(previewDelayTestingGroupsProvider.notifier);
      if (!testing.start(previewProfileId, groupName)) {
        return;
      }
      try {
        final targets = _pageGroupTestTargets(
          group,
          matchSearch: matchSearch,
          respectHideTimeout: false,
          previewProfileId: previewProfileId,
        );
        if (targets.isEmpty) {
          return;
        }
        await delayTest(targets, group.testUrl, previewProfileId);
      } finally {
        testing.stop(previewProfileId, groupName);
      }
      return;
    }
    final testing = ref.read(delayTestingGroupsProvider.notifier);
    if (!testing.start(groupName)) {
      return;
    }
    try {
      final targets = _pageGroupTestTargets(
        group,
        matchSearch: matchSearch,
        respectHideTimeout: false,
      );
      if (targets.isEmpty) {
        return;
      }
      await delayTest(targets, group.testUrl);
    } finally {
      testing.stop(groupName);
    }
  }

  List<_DelayTestTarget> _resolveDelayTestTargets(
    List<_DelayTestBatch> batches, {
    int? previewProfileId,
  }) {
    final groups = previewProfileId != null
        ? ref.read(profilePreviewProvider).groups
        : ref.read(groupsProvider);
    final selectedMap = previewProfileId != null
        ? (ref
                  .read(profilesProvider)
                  .getProfile(previewProfileId)
                  ?.selectedMap ??
              const {})
        : ref.read(
            currentProfileProvider.select((state) => state?.selectedMap ?? {}),
          );
    final seen = <String>{};
    final targets = <_DelayTestTarget>[];
    for (final batch in batches) {
      final fallbackTestUrl = ref.read(realTestUrlProvider(batch.testUrl));
      for (final proxy in batch.proxies) {
        final state = computeRealSelectedProxyState(
          proxy.name,
          groups: groups,
          selectedMap: selectedMap,
        );
        if (state.proxyName.isEmpty) {
          continue;
        }
        final currentTestUrl = state.testUrl.takeFirstValid([fallbackTestUrl]);
        final key = previewProfileId != null
            ? previewDelayTestKey(
                previewProfileId,
                currentTestUrl,
                state.proxyName,
              )
            : delayTestKey(currentTestUrl, state.proxyName);
        if (!seen.add(key)) {
          continue;
        }
        targets.add(
          _DelayTestTarget(
            proxyName: state.proxyName,
            testUrl: currentTestUrl,
            key: key,
          ),
        );
      }
    }
    return targets;
  }

  Future<void> _runDelayTests(
    List<_DelayTestBatch> batches, {
    int? previewProfileId,
  }) async {
    final targets = _resolveDelayTestTargets(
      batches,
      previewProfileId: previewProfileId,
    );
    if (targets.isEmpty) {
      return;
    }
    final pending = ref.read(pendingDelayTestsProvider.notifier);
    final job = _DelayTestJob(
      targets.map((target) => target.key),
      Duration(milliseconds: ref.read(appSettingProvider).delayTestTimeout),
      previewProfileId: previewProfileId,
    );
    _delayTestJobs.add(job);
    // TaskPool.run starts a task synchronously while it has an idle slot.
    job.startedOnDispatch.addAll(
      targets.take(_delayTestPool.idleSlots).map((target) => target.key),
    );
    pending.apply(acquired: job.held, started: job.startedOnDispatch);
    try {
      await Future.wait(
        targets.map(
          (target) => _delayTestPool.run(() => _runDelayTest(job, target)),
        ),
      );
    } finally {
      _delayTestJobs.remove(job);
      _flushDelayResults();
      final abandoned = job.held.toList();
      job.held.clear();
      pending.apply(
        finished: abandoned.where(job.startedOnDispatch.contains),
        released: abandoned.where(
          (key) => !job.startedOnDispatch.contains(key),
        ),
      );
    }
  }

  Future<void> _runDelayTest(_DelayTestJob job, _DelayTestTarget target) async {
    if (job.cancelled) {
      return;
    }
    if (!job.startedOnDispatch.contains(target.key)) {
      _bufferedStarts.add(target.key);
      _scheduleDelayFlush();
    }
    try {
      final delay = await _core.testDelay(
        TestDelayParams(
          proxyName: target.proxyName,
          testUrl: target.testUrl,
          timeout: job.timeout.inMilliseconds,
          previewProfileId: job.previewProfileId,
        ),
      );
      if (!job.cancelled) {
        if (job.previewProfileId case final previewId?) {
          _setPreviewDelay(previewId, delay);
        } else {
          setDelay(delay);
        }
      }
    } catch (error) {
      if (error is CoreMethodException && error.isCoreUnavailable) {
        job.cancelled = true;
      }
      commonPrint.log(
        'Delay test failed for ${target.proxyName}: $error',
        logLevel: coreFailureLogLevel(error),
      );
    } finally {
      if (job.held.remove(target.key)) {
        _bufferedFinishes.add(target.key);
        _scheduleDelayFlush();
      }
    }
  }

  Future<void> proxyPurityTest(
    Proxy proxy, {
    bool forceRefresh = true,
    bool includeIpQuality = false,
    int? previewProfileId,
  }) async {
    final groups = previewProfileId != null
        ? ref.read(profilePreviewProvider).groups
        : ref.read(groupsProvider);
    if (!isPurityTestableProxy(proxy, groups)) {
      return;
    }
    await _runPurityTests(
      [proxy.name],
      forceRefresh: forceRefresh,
      previewProfileId: previewProfileId,
      enableFastFunnel: false,
      enableCalibration: true,
      includeIpQuality: includeIpQuality,
      scheduleTopBackfill: false,
    );
    ref.read(sortNumProvider.notifier).add();
  }

  /// Probes a single AI gateway item (Antigravity, Gemini, ChatGPT/Codex, or
  /// OpenAI exit IP) for [proxy] and merges only that target's fields into the
  /// cached [ProxyPurity] record.
  Future<void> probeSingleAiGateway(
    Proxy proxy,
    AiGatewayProbeTarget target, {
    int? previewProfileId,
  }) {
    final groups = previewProfileId != null
        ? ref.read(profilePreviewProvider).groups
        : ref.read(groupsProvider);
    if (!isPurityTestableProxy(proxy, groups)) {
      return Future.value();
    }
    final targetProfileId =
        previewProfileId ?? ref.read(currentProfileIdProvider) ?? 0;
    final proxyKey = purityTestKey(targetProfileId, proxy.name);
    final probeKey = aiGatewayProbeKey(targetProfileId, proxy.name, target);
    final inFlight = _inFlightSingleAiProbes[probeKey];
    if (inFlight != null) {
      return inFlight;
    }

    final globalEpoch = _globalSingleProbeEpoch;
    final proxyEpoch = _singleProbeEpochs[proxyKey] ?? 0;
    final loading = ref.read(loadingAiGatewayProbesProvider.notifier);
    loading.add(probeKey);

    late final Future<void> run;
    run = () async {
      try {
        ProxyPurity? merged;
        switch (target) {
          case AiGatewayProbeTarget.antigravity:
            final ag = await runSingleAntigravityProbe(
              _core,
              proxy.name,
              previewProfileId: previewProfileId,
            );
            if (!ref.mounted ||
                _globalSingleProbeEpoch != globalEpoch ||
                (_singleProbeEpochs[proxyKey] ?? 0) != proxyEpoch) {
              return;
            }
            final base = _latestPurityOrEmpty(targetProfileId, proxy.name);
            final finalAgAvailable =
                ag.available &&
                !base.isGoogleRegionRestricted &&
                !ag.sorryTriggered;
            final nextSearchBlocked = ag.sorryTriggered
                ? true
                : (ag.available ? false : base.googleSearchBlocked);
            final nextGoogleReachable =
                finalAgAvailable || base.isGmUsable || base.googleReachable;
            final agStats = aggregateLatencyStats(
              ag.samples,
              totalAttempts: ag.sampleAttempts > 0 ? ag.sampleAttempts : null,
            );
            final nextAgStatus = finalAgAvailable
                ? AiGatewayStatus.available
                : (ag.sorryTriggered
                      ? AiGatewayStatus.wafBlocked
                      : (base.isGoogleRegionRestricted
                            ? AiGatewayStatus.regionBlocked
                            : ag.status));
            final nextError =
                finalAgAvailable ||
                    base.isGmUsable ||
                    base.isCxUsable ||
                    nextGoogleReachable ||
                    base.ipQuality != null
                ? null
                : base.error;
            merged = base.copyWith(
              profileId: targetProfileId,
              googleReachable: nextGoogleReachable,
              googleSearchBlocked: nextSearchBlocked,
              agAvailable: finalAgAvailable,
              agDelayMs: finalAgAvailable
                  ? (agStats.medianMs ?? ag.delayMs)
                  : null,
              agStatus: nextAgStatus,
              agJitterMs: finalAgAvailable ? agStats.jitterMs : null,
              agLossPct: finalAgAvailable ? agStats.lossPct : null,
              agHandshakeMs: ag.handshakeMs ?? base.agHandshakeMs,
              agH2Ok: ag.h2Ok ?? base.agH2Ok,
              error: nextError,
              checkedAt: DateTime.now(),
            );
          case AiGatewayProbeTarget.gemini:
            final gm = await runSingleGeminiProbe(
              _core,
              proxy.name,
              previewProfileId: previewProfileId,
            );
            if (!ref.mounted ||
                _globalSingleProbeEpoch != globalEpoch ||
                (_singleProbeEpochs[proxyKey] ?? 0) != proxyEpoch) {
              return;
            }
            final base = _latestPurityOrEmpty(targetProfileId, proxy.name);
            final resolvedRegion =
                gm.region ??
                (gm.available ? null : base.normalizedGoogleRegion);
            final nextSearchBlocked = gm.sorryTriggered
                ? true
                : (gm.available ? false : base.googleSearchBlocked);
            final nextGoogleReachable =
                gm.reachable ||
                base.agAvailable == true ||
                (base.ipQuality != null && base.googleReachable);
            final nextScore = base.ipQuality != null
                ? computePurityScore(
                    ipQuality: base.ipQuality,
                    exitCountryCode: base.exitCountryCode,
                    googleReachable: nextGoogleReachable,
                    googleSearchBlocked: nextSearchBlocked,
                    googleYoutubeBotCheck: base.googleYoutubeBotCheck,
                    googleRegion: resolvedRegion,
                    googleGeminiAvailable: gm.available,
                  )
                : base.score;
            final nextError =
                gm.available ||
                    base.isAgUsable ||
                    base.isCxUsable ||
                    nextGoogleReachable ||
                    base.ipQuality != null
                ? null
                : base.error;
            merged = base.copyWith(
              profileId: targetProfileId,
              googleReachable: nextGoogleReachable,
              googleSearchBlocked: nextSearchBlocked,
              googleRegion: resolvedRegion,
              googleGeminiAvailable: gm.available,
              gmAvailable: gm.available,
              gmDelayMs: gm.available ? gm.delayMs : null,
              gmRegion: resolvedRegion,
              gmStatus: gm.status,
              gmJitterMs: gm.available ? gm.jitterMs : null,
              gmLossPct: gm.available ? gm.lossPct : null,
              gmApiOk: gm.apiOk ?? base.gmApiOk,
              googleStackSplit: gm.googleStackSplit,
              score: nextScore,
              error: nextError,
              checkedAt: DateTime.now(),
            );
          case AiGatewayProbeTarget.codex:
            final cx = await runSingleCodexProbe(
              _core,
              proxy.name,
              previewProfileId: previewProfileId,
            );
            if (!ref.mounted ||
                _globalSingleProbeEpoch != globalEpoch ||
                (_singleProbeEpochs[proxyKey] ?? 0) != proxyEpoch) {
              return;
            }
            final base = _latestPurityOrEmpty(targetProfileId, proxy.name);
            final nextError =
                cx.available ||
                    base.isAgUsable ||
                    base.isGmUsable ||
                    base.googleReachable ||
                    base.ipQuality != null
                ? null
                : base.error;
            merged = base.copyWith(
              profileId: targetProfileId,
              cxAvailable: cx.available,
              cxDelayMs: cx.delayMs,
              cxRegion: cx.region ?? base.cxRegion,
              cxExitIp: (cx.exitIp?.isNotEmpty ?? false)
                  ? cx.exitIp
                  : base.cxExitIp,
              cxStatus: cx.status,
              cxJitterMs: cx.available ? cx.jitterMs : null,
              cxLossPct: cx.available ? cx.lossPct : null,
              cxWsOk: cx.wsOk ?? base.cxWsOk,
              cxWarp: cx.isWarp,
              error: nextError,
              checkedAt: DateTime.now(),
            );
          case AiGatewayProbeTarget.openAiExitIp:
            final trace = await runSingleOpenAiExitIpProbe(
              _core,
              proxy.name,
              previewProfileId: previewProfileId,
            );
            if (!ref.mounted ||
                _globalSingleProbeEpoch != globalEpoch ||
                (_singleProbeEpochs[proxyKey] ?? 0) != proxyEpoch) {
              return;
            }
            final base = _latestPurityOrEmpty(targetProfileId, proxy.name);
            final nextExitIp = (trace.exitIp?.isNotEmpty ?? false)
                ? trace.exitIp
                : null;
            final nextCxRegion = trace.region ?? base.cxRegion;
            final restrictedNow = trace.ok && !trace.regionAllowed;
            final nextCxAvailable = restrictedNow && base.cxAvailable != null
                ? false
                : base.cxAvailable;
            final nextCxDelayMs = nextCxAvailable == true
                ? base.cxDelayMs
                : null;
            merged = base.copyWith(
              profileId: targetProfileId,
              cxAvailable: nextCxAvailable,
              cxDelayMs: nextCxDelayMs,
              cxRegion: nextCxRegion,
              cxExitIp: nextExitIp,
              cxWarp: trace.ok ? trace.isWarp : base.cxWarp,
              cxStatus: restrictedNow
                  ? AiGatewayStatus.regionBlocked
                  : base.cxStatus,
              checkedAt: DateTime.now(),
            );
        }
        ref.read(purityDataSourceProvider.notifier).setPurities([merged]);
        unawaited(_persistPurity(merged));
        if (ref.mounted) {
          ref.read(sortNumProvider.notifier).add();
        }
      } catch (error) {
        commonPrint.log(
          'Single AI gateway probe ($target) failed for ${proxy.name}: $error',
          logLevel: coreFailureLogLevel(error),
        );
      } finally {
        if (identical(_inFlightSingleAiProbes[probeKey], run)) {
          unawaited(_inFlightSingleAiProbes.remove(probeKey));
          if (ref.mounted) {
            loading.remove(probeKey);
          }
        }
      }
    }();
    _inFlightSingleAiProbes[probeKey] = run;
    return run;
  }

  ProxyPurity _latestPurityOrEmpty(int profileId, String proxyName) {
    return proxyPurityLookup(
          ref.read(purityDataSourceProvider),
          profileId,
          proxyName,
        ) ??
        ProxyPurity(
          profileId: profileId,
          proxyName: proxyName,
          checkedAt: DateTime.now(),
        );
  }

  /// Runs AI gateway probes on a specific subset of leaf proxies (used by
  /// AI dual-track strict-filter reoptimize and two-step background patrol).
  Future<void> probeAiProxies(
    List<String> proxyNames, {
    bool enableFastFunnel = true,
    bool forceRefresh = true,
    bool keepAlive = false,
  }) async {
    if (proxyNames.isEmpty) {
      return;
    }
    final targetProfileId = ref.read(currentProfileIdProvider) ?? 0;
    final orderedTargets = keepAlive
        ? proxyNames
        : _orderAiTargets(proxyNames, targetProfileId: targetProfileId);
    await _runPurityTests(
      orderedTargets,
      forceRefresh: forceRefresh,
      enableFastFunnel: enableFastFunnel,
      enableCalibration: !keepAlive,
      keepAlive: keepAlive,
      includeIpQuality: false,
      scheduleTopBackfill: false,
    );
    if (ref.mounted) {
      ref.read(sortNumProvider.notifier).add();
    }
  }

  /// Runs AI gateway availability probes across all unique testable leaf
  /// proxies in the currently active profile. Returns `true` when the probe
  /// batch completes without being cancelled.
  Future<bool> probeCurrentProfileAiGateways({bool forceRefresh = true}) async {
    final activeProfileId = ref.read(currentProfileIdProvider);
    if (activeProfileId == null) {
      return false;
    }
    final groups = ref.read(groupsProvider);
    if (groups.isEmpty) {
      return false;
    }
    final targets = <String>[];
    final seen = <String>{};
    for (final group in groups) {
      for (final proxy in group.all) {
        if (isPurityTestableProxy(proxy, groups) && seen.add(proxy.name)) {
          targets.add(proxy.name);
        }
      }
    }
    if (targets.isEmpty) {
      return false;
    }
    final orderedTargets = _orderAiTargets(
      targets,
      targetProfileId: activeProfileId,
    );
    final completed = await _runPurityTests(
      orderedTargets,
      forceRefresh: forceRefresh,
      enableFastFunnel: true,
      enableCalibration: true,
      includeIpQuality: false,
      scheduleTopBackfill: false,
    );
    if (completed && ref.mounted) {
      ref.read(sortNumProvider.notifier).add();
    }
    return completed;
  }

  /// Lazily fetches outbound IP + multi-source purity report for a single node
  /// (used on detail sheet open and by the Top-5 Tier S background backfill).
  Future<void> ensureProxyIpQuality(
    String proxyName, {
    bool forceRefresh = false,
    int? previewProfileId,
  }) {
    final targetProfileId =
        previewProfileId ?? ref.read(currentProfileIdProvider) ?? 0;
    final key = purityTestKey(targetProfileId, proxyName);
    if (!forceRefresh) {
      final existing = proxyPurityLookup(
        ref.read(purityDataSourceProvider),
        targetProfileId,
        proxyName,
      );
      if (existing != null &&
          existing.ipQuality != null &&
          (existing.exitIp?.isNotEmpty ?? false)) {
        return Future.value();
      }
    }
    return _inFlightIpQualityLoads.putIfAbsent(key, () async {
      final loading = ref.read(loadingIpQualityProvider.notifier);
      loading.add(key);
      final cancelToken = CancelToken();
      try {
        await _enrichNodeIpQuality(
          targetProfileId: targetProfileId,
          proxyName: proxyName,
          previewProfileId: previewProfileId,
          forceRefresh: forceRefresh,
          cancelToken: cancelToken,
          ipLookups: {},
        );
      } finally {
        unawaited(_inFlightIpQualityLoads.remove(key));
        if (ref.mounted) {
          loading.remove(key);
        }
      }
    });
  }

  Future<void> retestDisplayedGroupNodes(List<Group> displayedGroups) async {
    if (displayedGroups.isEmpty) {
      return;
    }
    final status = ref.read(dashboardTopBarRetestingProvider.notifier);
    if (!status.start()) {
      return;
    }
    try {
      final allGroups = ref.read(groupsProvider);
      final selectedMap = ref.read(selectedMapProvider);
      final proxyLookup = <String, Proxy>{
        for (final group in allGroups)
          for (final proxy in group.all) proxy.name: proxy,
      };
      final delayBatches = <_DelayTestBatch>[];
      final purityTargets = <String>[];
      final seenPurity = <String>{};
      for (final group in displayedGroups) {
        final resolved = computeRealSelectedProxyState(
          group.name,
          groups: allGroups,
          selectedMap: selectedMap,
        );
        if (resolved.proxyName.isEmpty) {
          continue;
        }
        final leaf = proxyLookup[resolved.proxyName];
        if (leaf == null) {
          continue;
        }
        final testUrl = (resolved.testUrl?.isNotEmpty ?? false)
            ? resolved.testUrl
            : group.testUrl;
        delayBatches.add((proxies: [leaf], testUrl: testUrl));
        if (isPurityTestableProxy(leaf, allGroups) &&
            seenPurity.add(leaf.name)) {
          purityTargets.add(leaf.name);
        }
      }
      if (delayBatches.isEmpty && purityTargets.isEmpty) {
        return;
      }
      await Future.wait([
        if (delayBatches.isNotEmpty) _runDelayTests(delayBatches),
        if (purityTargets.isNotEmpty)
          _runPurityTests(
            purityTargets,
            forceRefresh: true,
            enableFastFunnel: false,
            enableCalibration: true,
            includeIpQuality: false,
            scheduleTopBackfill: false,
          ),
      ]);
      ref.read(sortNumProvider.notifier).add();
    } finally {
      status.stop();
    }
  }

  Future<void> purityTestPageGroup(
    String groupName, {
    bool matchSearch = true,
    int? previewProfileId,
    AiGatewayProbeTarget? target,
  }) async {
    final resolvedTarget = target ?? aiBatchProbeTargetForGroup(groupName);
    final groups = previewProfileId != null
        ? ref.read(profilePreviewProvider).groups
        : ref.read(groupsProvider);
    final group = groups.getGroup(groupName);
    if (group == null) {
      return;
    }
    if (previewProfileId != null) {
      final testing = ref.read(previewPurityTestingGroupsProvider.notifier);
      if (!testing.start(previewProfileId, groupName)) {
        return;
      }
      try {
        final candidates = _pageGroupTestTargets(
          group,
          matchSearch: matchSearch,
          respectHideTimeout: true,
          previewProfileId: previewProfileId,
        );
        final targets = <String>[];
        final seen = <String>{};
        for (final proxy in candidates) {
          if (isPurityTestableProxy(proxy, groups) && seen.add(proxy.name)) {
            targets.add(proxy.name);
          }
        }
        if (targets.isEmpty) {
          return;
        }
        final previewSelectedMap =
            ref
                .read(profilesProvider)
                .getProfile(previewProfileId)
                ?.selectedMap ??
            const <String, String>{};
        final orderedTargets = _orderAiTargets(
          targets,
          targetProfileId: previewProfileId,
          previewProfileId: previewProfileId,
          testUrl: group.testUrl,
          selectedProxyName: group.getCurrentSelectedName(
            previewSelectedMap[group.name] ?? '',
          ),
          target: resolvedTarget,
        );
        await _runPurityTests(
          orderedTargets,
          forceRefresh: false,
          previewProfileId: previewProfileId,
          enableFastFunnel: true,
          enableCalibration: true,
          includeIpQuality: false,
          scheduleTopBackfill: resolvedTarget == null,
          target: resolvedTarget,
        );
        ref.read(sortNumProvider.notifier).add();
      } finally {
        testing.stop(previewProfileId, groupName);
      }
      return;
    }
    final testing = ref.read(purityTestingGroupsProvider.notifier);
    if (!testing.start(groupName)) {
      return;
    }
    try {
      final candidates = _pageGroupTestTargets(
        group,
        matchSearch: matchSearch,
        respectHideTimeout: true,
      );
      final targets = <String>[];
      final seen = <String>{};
      for (final proxy in candidates) {
        if (isPurityTestableProxy(proxy, groups) && seen.add(proxy.name)) {
          targets.add(proxy.name);
        }
      }
      if (targets.isEmpty) {
        return;
      }
      final activeProfileId = ref.read(currentProfileIdProvider) ?? 0;
      final selectedMap = ref.read(selectedMapProvider);
      final orderedTargets = _orderAiTargets(
        targets,
        targetProfileId: activeProfileId,
        testUrl: group.testUrl,
        selectedProxyName: group.getCurrentSelectedName(
          selectedMap[group.name] ?? '',
        ),
        target: resolvedTarget,
      );
      final completed = await _runPurityTests(
        orderedTargets,
        forceRefresh: false,
        enableFastFunnel: true,
        enableCalibration: true,
        includeIpQuality: false,
        scheduleTopBackfill: resolvedTarget == null,
        target: resolvedTarget,
      );
      if (completed &&
          resolvedTarget == null &&
          ref.mounted &&
          activeProfileId != 0 &&
          ref.read(currentProfileIdProvider) == activeProfileId) {
        ref.read(aiAutoProbeProvider.notifier).recordChecked(activeProfileId);
      }
      ref.read(sortNumProvider.notifier).add();
    } finally {
      testing.stop(groupName);
    }
  }

  List<String> _orderAiTargets(
    List<String> targets, {
    required int targetProfileId,
    int? previewProfileId,
    String? testUrl,
    String? selectedProxyName,
    AiGatewayProbeTarget? target,
  }) {
    if (targets.length <= 1) {
      return targets;
    }
    final purityMap = purityMapForProfile(
      ref.read(purityDataSourceProvider),
      targetProfileId,
    );
    final delayMap = previewProfileId != null
        ? (ref.read(previewDelayDataSourceProvider)[previewProfileId] ??
              const {})
        : ref.read(delayDataSourceProvider);
    final defaultUrl = ref.read(realTestUrlProvider());
    final primaryUrl = testUrl.takeFirstValid([defaultUrl]);
    final primaryDelays = delayMap[primaryUrl];
    final defaultDelays = delayMap[defaultUrl];
    final baseDelayMap = <String, int?>{
      for (final name in targets)
        name: primaryDelays?[name] ?? defaultDelays?[name],
    };
    return orderAiProbeTargets(
      targets,
      purityMap: purityMap,
      baseDelayMap: baseDelayMap,
      selectedProxyName: selectedProxyName,
      target: target,
    );
  }

  Future<bool> _runPurityTests(
    List<String> proxyNames, {
    required bool forceRefresh,
    int? previewProfileId,
    bool enableFastFunnel = true,
    bool enableCalibration = false,
    bool keepAlive = false,
    bool includeIpQuality = false,
    bool scheduleTopBackfill = false,
    AiGatewayProbeTarget? target,
  }) async {
    if (proxyNames.isEmpty) {
      return false;
    }
    if (scheduleTopBackfill) {
      _cancelPurityBackfill();
    }
    final targetProfileId =
        previewProfileId ?? ref.read(currentProfileIdProvider) ?? 0;
    final keys = [
      for (final name in proxyNames) purityTestKey(targetProfileId, name),
    ];
    for (final key in keys) {
      _bumpSingleProbeEpoch(key);
    }
    final pending = ref.read(pendingPurityTestsProvider.notifier);
    final job = _PurityTestJob(
      keys,
      forceRefresh: forceRefresh,
      targetProfileId: targetProfileId,
      previewProfileId: previewProfileId,
    );
    _purityTestJobs.add(job);
    job.startedOnDispatch.addAll(keys.take(_aiFastProbePool.idleSlots));
    pending.apply(acquired: job.held, started: job.startedOnDispatch);
    final completedResults = <String, ProxyPurity>{};
    try {
      switch (target) {
        case AiGatewayProbeTarget.antigravity:
          await Future.wait(
            proxyNames.map(
              (name) => _aiFastProbePool.run(
                () => _runAntigravityBatchProbeForNode(
                  job,
                  name,
                  enableFastFunnel: enableFastFunnel,
                  completedResults: completedResults,
                ),
              ),
            ),
          );
        case AiGatewayProbeTarget.gemini:
          final stage1Outputs = await Future.wait(
            proxyNames.map(
              (name) => _aiFastProbePool.run(
                () => _runGeminiFastProbeForNode(
                  job,
                  name,
                  enableFastFunnel: enableFastFunnel,
                  completedResults: completedResults,
                ),
              ),
            ),
          );
          if (job.cancelled) {
            return false;
          }
          final survivors = [for (final item in stage1Outputs) ?item];
          if (survivors.isNotEmpty) {
            await Future.wait(
              survivors.map(
                (entry) => _aiVerifyProbePool.run(
                  () => _runGeminiVerifyProbeForNode(
                    job,
                    entry.proxyName,
                    entry.fast,
                    completedResults: completedResults,
                  ),
                ),
              ),
            );
          }
        case AiGatewayProbeTarget.codex || AiGatewayProbeTarget.openAiExitIp:
          final stage1Outputs = await Future.wait(
            proxyNames.map(
              (name) => _aiFastProbePool.run(
                () => _runCodexFastProbeForNode(
                  job,
                  name,
                  enableFastFunnel: enableFastFunnel,
                  completedResults: completedResults,
                ),
              ),
            ),
          );
          if (job.cancelled) {
            return false;
          }
          final survivors = [for (final item in stage1Outputs) ?item];
          if (survivors.isNotEmpty) {
            await Future.wait(
              survivors.map(
                (entry) => _aiVerifyProbePool.run(
                  () => _runCodexVerifyProbeForNode(
                    job,
                    entry.proxyName,
                    entry.fast,
                    completedResults: completedResults,
                  ),
                ),
              ),
            );
          }
        case null:
          // Stage 1: Wider warm fast screen (AG + ChatGPT trace) with 1500ms
          // cutoff and automatic borderline rescue retry.
          final stage1Outputs = await Future.wait(
            proxyNames.map(
              (name) => _aiFastProbePool.run(
                () => _runAiFastProbeForNode(
                  job,
                  name,
                  enableFastFunnel: enableFastFunnel,
                  keepAlive: keepAlive,
                  completedResults: completedResults,
                ),
              ),
            ),
          );
          if (job.cancelled) {
            return false;
          }
          final survivors = [for (final item in stage1Outputs) ?item];
          // Stage 2: Full verification (Gemini + OpenAI Models + iOS Status)
          // only for surviving fast nodes.
          if (survivors.isNotEmpty) {
            await Future.wait(
              survivors.map(
                (entry) => _aiVerifyProbePool.run(
                  () => _runAiVerifyProbeForNode(
                    job,
                    entry.proxyName,
                    entry.fast,
                    keepAlive: keepAlive,
                    includeIpQuality: includeIpQuality,
                    completedResults: completedResults,
                  ),
                ),
              ),
            );
          }
      }
      if (job.cancelled) {
        return false;
      }
      // Stage 3: Multi-round warm calibration on the Top-12 usable candidates
      // to suppress transient jitter and settle final rankings via median.
      if (enableCalibration && completedResults.isNotEmpty) {
        final calibrationTargets = selectAiCalibrationCandidates(
          completedResults.values,
          target: target,
        );
        if (calibrationTargets.isNotEmpty) {
          _flushPurityResults();
          if (ref.mounted) {
            ref.read(sortNumProvider.notifier).add();
          }
          await _runAiCalibrationStage(
            job,
            calibrationTargets,
            completedResults: completedResults,
            target: target,
          );
        }
      }
    } finally {
      _purityTestJobs.remove(job);
      _flushPurityResults();
      final abandoned = job.held.toList();
      job.held.clear();
      pending.apply(
        finished: abandoned.where(job.startedOnDispatch.contains),
        released: abandoned.where(
          (key) => !job.startedOnDispatch.contains(key),
        ),
      );
    }

    if (!job.cancelled && scheduleTopBackfill && ref.mounted) {
      _scheduleTopTierSPurityBackfill(
        targetProfileId: targetProfileId,
        previewProfileId: previewProfileId,
        results: completedResults.values,
      );
    }
    return !job.cancelled;
  }

  Future<({String proxyName, AiFastProbeResult fast})?> _runAiFastProbeForNode(
    _PurityTestJob job,
    String proxyName, {
    required bool enableFastFunnel,
    bool keepAlive = false,
    required Map<String, ProxyPurity> completedResults,
  }) async {
    if (job.cancelled) {
      return null;
    }
    final pendingKey = purityTestKey(job.targetProfileId, proxyName);
    if (!job.startedOnDispatch.contains(pendingKey)) {
      _bufferedPurityStarts.add(pendingKey);
      _schedulePurityFlush();
    }
    try {
      final timeout = keepAlive
          ? aiKeepAliveProbeTimeout
          : (enableFastFunnel ? aiFastProbeTimeout : aiVerifyProbeTimeout);
      final existing = proxyPurityLookup(
        ref.read(purityDataSourceProvider),
        job.targetProfileId,
        proxyName,
      );
      final hadGoodHistory =
          existing != null &&
          (existing.isAgUsable || existing.isGmUsable || existing.isCxUsable);
      var fast = await runAiFastStage(
        _core,
        proxyName,
        previewProfileId: job.previewProfileId,
        timeout: timeout,
        cutoffMs: aiFastCutoffMs,
      );
      if (job.cancelled) {
        return null;
      }
      if (enableFastFunnel &&
          !fast.passedFastFunnel &&
          shouldRetryAiFastStage(fast, hadGoodHistory: hadGoodHistory)) {
        if (fastProbeRetryGap > Duration.zero) {
          await Future<void>.delayed(fastProbeRetryGap);
          if (job.cancelled) {
            return null;
          }
        }
        final retry = await runAiFastStage(
          _core,
          proxyName,
          previewProfileId: job.previewProfileId,
          timeout: timeout,
          cutoffMs: aiFastCutoffMs,
        );
        if (job.cancelled) {
          return null;
        }
        fast = mergeAiFastRetryResult(fast, retry);
      }
      if (enableFastFunnel && !fast.passedFastFunnel) {
        final pruned = _buildPrunedPurity(
          profileId: job.targetProfileId,
          proxyName: proxyName,
          fast: fast,
          existing: existing,
        );
        completedResults[proxyName] = pruned;
        _bufferedPurities.add(pruned);
        _schedulePurityFlush();
        unawaited(_persistPurity(pruned));
        if (job.held.remove(pendingKey)) {
          _bufferedPurityFinishes.add(pendingKey);
          _schedulePurityFlush();
        }
        return null;
      }
      // Show preliminary Stage-1 speed on card while Stage 2 runs.
      final preliminary = ProxyPurity(
        profileId: job.targetProfileId,
        proxyName: proxyName,
        exitIp: existing?.exitIp,
        exitCountryCode: existing?.exitCountryCode,
        ipQuality: existing?.ipQuality,
        googleReachable: fast.agAvailable,
        googleSearchBlocked: fast.agSorryTriggered,
        googleYoutubeBotCheck: existing?.googleYoutubeBotCheck ?? false,
        googleRegion: existing?.googleRegion,
        googleGeminiAvailable: existing?.googleGeminiAvailable,
        agAvailable: fast.agAvailable,
        agDelayMs: fast.agDelayMs,
        gmAvailable: existing?.gmAvailable,
        gmDelayMs: existing?.gmDelayMs,
        gmRegion: existing?.gmRegion,
        cxAvailable: existing?.cxAvailable,
        cxDelayMs: existing?.cxDelayMs,
        cxRegion: fast.cxRegion ?? existing?.cxRegion,
        cxExitIp: fast.cxExitIp ?? existing?.cxExitIp,
        isSlowFiltered: false,
        score: existing?.score,
        checkedAt: DateTime.now(),
      );
      _bufferedPurities.add(preliminary);
      _schedulePurityFlush();
      return (proxyName: proxyName, fast: fast);
    } catch (error) {
      if (error is CoreMethodException && error.isCoreUnavailable) {
        job.cancel();
      }
      commonPrint.log(
        'AI fast probe failed for $proxyName: $error',
        logLevel: coreFailureLogLevel(error),
      );
      if (job.held.remove(pendingKey)) {
        _bufferedPurityFinishes.add(pendingKey);
        _schedulePurityFlush();
      }
      return null;
    }
  }

  Future<void> _runAiVerifyProbeForNode(
    _PurityTestJob job,
    String proxyName,
    AiFastProbeResult fast, {
    bool keepAlive = false,
    required bool includeIpQuality,
    required Map<String, ProxyPurity> completedResults,
  }) async {
    final pendingKey = purityTestKey(job.targetProfileId, proxyName);
    try {
      if (job.cancelled) {
        return;
      }
      final existing = proxyPurityLookup(
        ref.read(purityDataSourceProvider),
        job.targetProfileId,
        proxyName,
      );
      final verifyTimeout = keepAlive
          ? aiKeepAliveProbeTimeout
          : aiVerifyProbeTimeout;
      // Deduplicate heavy Google web/region checks across nodes sharing the
      // same landing IP and regional cluster within one batch, preventing
      // redundant 1.5MB page downloads and `/sorry/` rate-limit triggers.
      Future<SharedExitIpGoogleVerdict> Function()? sharedGoogleLoader;
      if (!keepAlive) {
        final ipKey = (existing?.exitIp?.isNotEmpty ?? false)
            ? existing!.exitIp!.trim()
            : fast.cxExitIp?.trim();
        if (ipKey != null && ipKey.isNotEmpty) {
          final countryHint =
              detectProxyCountryCode(proxyName, purity: existing) ?? '';
          final dedupeKey = '$ipKey|$countryHint';
          sharedGoogleLoader = () => job.exitIpGoogleVerdicts.putIfAbsent(
            dedupeKey,
            () => runSharedGoogleWebVerdict(
              _core,
              proxyName,
              previewProfileId: job.previewProfileId,
              timeout: verifyTimeout,
            ),
          );
        }
      }

      final verified = await runAiVerifyStage(
        _core,
        proxyName,
        fast,
        previewProfileId: job.previewProfileId,
        timeout: verifyTimeout,
        keepAlive: keepAlive,
        sharedGoogleVerdictLoader: sharedGoogleLoader,
      );
      if (job.cancelled) {
        return;
      }

      var exitIp = existing?.exitIp;
      var exitCountry = existing?.exitCountryCode;
      var ipQuality = existing?.ipQuality;

      if (includeIpQuality) {
        final outboundResult = await lookupOutboundIp(
          _core,
          proxyName,
          timeout: purityTestTimeoutDuration,
          previewProfileId: job.previewProfileId,
        ).catchError((Object _) => const OutboundIpResult(error: 'failed'));
        if (job.cancelled) {
          return;
        }
        final ipInfo = parseOutboundIp(outboundResult);
        if (ipInfo != null && ipInfo.ip.isNotEmpty) {
          exitIp = ipInfo.ip;
          if (ipInfo.countryCode.isNotEmpty) {
            exitCountry = ipInfo.countryCode;
          }
          ipQuality = await _lookupCachedOrFreshIpQuality(
            ip: exitIp,
            forceRefresh: job.forceRefresh,
            cancelToken: job.cancelToken,
            ipLookups: job.ipLookups,
          );
        }
      }
      if (job.cancelled) {
        return;
      }

      final score = ipQuality != null
          ? computePurityScore(
              ipQuality: ipQuality,
              exitCountryCode: exitCountry,
              googleReachable: verified.googleReachable,
              googleSearchBlocked: verified.googleSearchBlocked,
              googleYoutubeBotCheck: existing?.googleYoutubeBotCheck ?? false,
              googleRegion: verified.gmRegion,
              googleGeminiAvailable: verified.gmAvailable,
            )
          : existing?.score;

      final hasAnyUsable =
          verified.agAvailable || verified.gmAvailable || verified.cxAvailable;

      // Three-state anti-false-kill: on transient unknown failures preserve
      // historical region tags instead of erasing them.
      final preserveGmRegion =
          keepAlive || verified.gmStatus == AiGatewayStatus.unknown;
      final preserveCxRegion =
          keepAlive || verified.cxStatus == AiGatewayStatus.unknown;
      final resolvedGmRegion =
          verified.gmRegion ?? (preserveGmRegion ? existing?.gmRegion : null);
      final resolvedCxRegion =
          verified.cxRegion ?? (preserveCxRegion ? existing?.cxRegion : null);
      final resolvedCxExitIp =
          verified.cxExitIp ?? (preserveCxRegion ? existing?.cxExitIp : null);

      final agStats = aggregateLatencyStats(
        verified.agSamples,
        totalAttempts: verified.agSampleAttempts > 0
            ? verified.agSampleAttempts
            : null,
      );
      final gmStats = aggregateLatencyStats(
        verified.gmSamples,
        totalAttempts: verified.gmSampleAttempts > 0
            ? verified.gmSampleAttempts
            : null,
      );
      final cxStats = aggregateLatencyStats(
        verified.cxSamples,
        totalAttempts: verified.cxSampleAttempts > 0
            ? verified.cxSampleAttempts
            : null,
      );

      if (verified.agSamples.isNotEmpty) {
        job.agStageSamples[proxyName] = List<int>.of(verified.agSamples);
        job.agStageAttempts[proxyName] = verified.agSampleAttempts;
      }
      if (verified.gmSamples.isNotEmpty) {
        job.gmStageSamples[proxyName] = List<int>.of(verified.gmSamples);
        job.gmStageAttempts[proxyName] = verified.gmSampleAttempts;
      }
      if (verified.cxSamples.isNotEmpty) {
        job.cxStageSamples[proxyName] = List<int>.of(verified.cxSamples);
        job.cxStageAttempts[proxyName] = verified.cxSampleAttempts;
      }

      final purity = ProxyPurity(
        profileId: job.targetProfileId,
        proxyName: proxyName,
        exitIp: exitIp,
        exitCountryCode: exitCountry,
        ipQuality: ipQuality,
        googleReachable: verified.googleReachable,
        googleSearchBlocked: verified.googleSearchBlocked,
        googleYoutubeBotCheck: existing?.googleYoutubeBotCheck ?? false,
        googleRegion: resolvedGmRegion,
        googleGeminiAvailable: verified.gmAvailable,
        agAvailable: verified.agAvailable,
        agDelayMs: verified.agDelayMs,
        agStatus: verified.agStatus,
        agJitterMs: verified.agAvailable ? agStats.jitterMs : null,
        agLossPct: verified.agAvailable ? agStats.lossPct : null,
        agHandshakeMs: verified.agHandshakeMs ?? existing?.agHandshakeMs,
        agH2Ok: verified.agH2Ok ?? existing?.agH2Ok,
        gmAvailable: verified.gmAvailable,
        gmDelayMs: verified.gmDelayMs,
        gmRegion: resolvedGmRegion,
        gmStatus: verified.gmStatus,
        gmJitterMs: verified.gmAvailable ? gmStats.jitterMs : null,
        gmLossPct: verified.gmAvailable ? gmStats.lossPct : null,
        gmApiOk: verified.gmApiOk ?? existing?.gmApiOk,
        googleStackSplit: verified.googleStackSplit,
        cxAvailable: verified.cxAvailable,
        cxDelayMs: verified.cxDelayMs,
        cxRegion: resolvedCxRegion,
        cxExitIp: resolvedCxExitIp,
        cxStatus: verified.cxStatus,
        cxJitterMs: verified.cxAvailable ? cxStats.jitterMs : null,
        cxLossPct: verified.cxAvailable ? cxStats.lossPct : null,
        cxWsOk: verified.cxWsOk ?? existing?.cxWsOk,
        cxWarp: verified.cxWarp,
        isSlowFiltered: false,
        score: score,
        error: hasAnyUsable || verified.googleReachable || ipQuality != null
            ? null
            : 'failed',
        checkedAt: DateTime.now(),
      );

      completedResults[proxyName] = purity;
      _bufferedPurities.add(purity);
      _schedulePurityFlush();
      unawaited(_persistPurity(purity));
    } catch (error) {
      if (error is CoreMethodException && error.isCoreUnavailable) {
        job.cancel();
      }
      commonPrint.log(
        'AI verify probe failed for $proxyName: $error',
        logLevel: coreFailureLogLevel(error),
      );
    } finally {
      if (job.held.remove(pendingKey)) {
        _bufferedPurityFinishes.add(pendingKey);
        _schedulePurityFlush();
      }
    }
  }

  Future<void> _runAntigravityBatchProbeForNode(
    _PurityTestJob job,
    String proxyName, {
    required bool enableFastFunnel,
    required Map<String, ProxyPurity> completedResults,
  }) async {
    if (job.cancelled) {
      return;
    }
    final pendingKey = purityTestKey(job.targetProfileId, proxyName);
    if (!job.startedOnDispatch.contains(pendingKey)) {
      _bufferedPurityStarts.add(pendingKey);
      _schedulePurityFlush();
    }
    try {
      final timeout = enableFastFunnel
          ? aiFastProbeTimeout
          : aiVerifyProbeTimeout;
      final existing = proxyPurityLookup(
        ref.read(purityDataSourceProvider),
        job.targetProfileId,
        proxyName,
      );
      final hadGoodHistory = existing?.isAgUsable ?? false;
      var fast = await runAntigravityFastStage(
        _core,
        proxyName,
        previewProfileId: job.previewProfileId,
        timeout: timeout,
        cutoffMs: aiFastCutoffMs,
      );
      if (job.cancelled) {
        return;
      }
      if (enableFastFunnel &&
          !fast.passedFastFunnel &&
          shouldRetryAntigravityFastStage(
            fast,
            hadGoodHistory: hadGoodHistory,
          )) {
        if (fastProbeRetryGap > Duration.zero) {
          await Future<void>.delayed(fastProbeRetryGap);
          if (job.cancelled) {
            return;
          }
        }
        final retry = await runAntigravityFastStage(
          _core,
          proxyName,
          previewProfileId: job.previewProfileId,
          timeout: timeout,
          cutoffMs: aiFastCutoffMs,
        );
        if (job.cancelled) {
          return;
        }
        fast = mergeAntigravityFastRetryResult(fast, retry);
      }
      final base = _latestPurityOrEmpty(job.targetProfileId, proxyName);
      final ag = fast.eval;
      final slowFiltered =
          enableFastFunnel && !fast.passedFastFunnel && ag.available;
      final finalAgAvailable =
          ag.available &&
          !slowFiltered &&
          !base.isGoogleRegionRestricted &&
          !ag.sorryTriggered;
      final agStats = aggregateLatencyStats(
        ag.samples,
        totalAttempts: ag.sampleAttempts > 0 ? ag.sampleAttempts : null,
      );
      final nextAgStatus = finalAgAvailable
          ? AiGatewayStatus.available
          : (slowFiltered
                ? AiGatewayStatus.slowFiltered
                : (ag.sorryTriggered
                      ? AiGatewayStatus.wafBlocked
                      : (base.isGoogleRegionRestricted
                            ? AiGatewayStatus.regionBlocked
                            : ag.status)));
      final nextSearchBlocked = ag.sorryTriggered
          ? true
          : (finalAgAvailable ? false : base.googleSearchBlocked);
      final nextGoogleReachable =
          finalAgAvailable || base.isGmUsable || base.googleReachable;
      final nextError =
          finalAgAvailable ||
              base.isGmUsable ||
              base.isCxUsable ||
              nextGoogleReachable ||
              base.ipQuality != null
          ? null
          : (ag.delayMs == null ? 'timeout' : base.error);
      if (finalAgAvailable && ag.samples.isNotEmpty) {
        job.agStageSamples[proxyName] = List<int>.of(ag.samples);
        job.agStageAttempts[proxyName] = ag.sampleAttempts;
      }
      final merged = base.copyWith(
        profileId: job.targetProfileId,
        googleReachable: nextGoogleReachable,
        googleSearchBlocked: nextSearchBlocked,
        agAvailable: finalAgAvailable,
        agDelayMs: finalAgAvailable
            ? (agStats.medianMs ?? ag.delayMs)
            : (slowFiltered ? ag.delayMs : null),
        agStatus: nextAgStatus,
        agJitterMs: finalAgAvailable ? agStats.jitterMs : null,
        agLossPct: finalAgAvailable ? agStats.lossPct : null,
        agHandshakeMs: ag.handshakeMs ?? base.agHandshakeMs,
        agH2Ok: ag.h2Ok ?? base.agH2Ok,
        isSlowFiltered: slowFiltered && !base.isGmUsable && !base.isCxUsable,
        error: nextError,
        checkedAt: DateTime.now(),
      );
      completedResults[proxyName] = merged;
      _bufferedPurities.add(merged);
      _schedulePurityFlush();
      unawaited(_persistPurity(merged));
    } catch (error) {
      if (error is CoreMethodException && error.isCoreUnavailable) {
        job.cancel();
      }
      commonPrint.log(
        'Antigravity batch probe failed for $proxyName: $error',
        logLevel: coreFailureLogLevel(error),
      );
    } finally {
      if (job.held.remove(pendingKey)) {
        _bufferedPurityFinishes.add(pendingKey);
        _schedulePurityFlush();
      }
    }
  }

  Future<({String proxyName, GeminiFastProbeResult fast})?>
  _runGeminiFastProbeForNode(
    _PurityTestJob job,
    String proxyName, {
    required bool enableFastFunnel,
    required Map<String, ProxyPurity> completedResults,
  }) async {
    if (job.cancelled) {
      return null;
    }
    final pendingKey = purityTestKey(job.targetProfileId, proxyName);
    if (!job.startedOnDispatch.contains(pendingKey)) {
      _bufferedPurityStarts.add(pendingKey);
      _schedulePurityFlush();
    }
    try {
      final timeout = enableFastFunnel
          ? aiFastProbeTimeout
          : aiVerifyProbeTimeout;
      final existing = proxyPurityLookup(
        ref.read(purityDataSourceProvider),
        job.targetProfileId,
        proxyName,
      );
      final hadGoodHistory = existing?.isGmUsable ?? false;
      var fast = await runGeminiFastStage(
        _core,
        proxyName,
        previewProfileId: job.previewProfileId,
        timeout: timeout,
        cutoffMs: aiFastCutoffMs,
      );
      if (job.cancelled) {
        return null;
      }
      if (enableFastFunnel &&
          !fast.passedFastFunnel &&
          shouldRetryGeminiFastStage(fast, hadGoodHistory: hadGoodHistory)) {
        if (fastProbeRetryGap > Duration.zero) {
          await Future<void>.delayed(fastProbeRetryGap);
          if (job.cancelled) {
            return null;
          }
        }
        final retry = await runGeminiFastStage(
          _core,
          proxyName,
          previewProfileId: job.previewProfileId,
          timeout: timeout,
          cutoffMs: aiFastCutoffMs,
        );
        if (job.cancelled) {
          return null;
        }
        fast = mergeGeminiFastRetryResult(fast, retry);
      }
      if (enableFastFunnel && !fast.passedFastFunnel) {
        final base = _latestPurityOrEmpty(job.targetProfileId, proxyName);
        final slowFiltered = fast.api.apiOk == true || fast.rawOk;
        final gmStatus = fast.api.apiOk == false
            ? fast.api.status
            : (slowFiltered
                  ? AiGatewayStatus.slowFiltered
                  : AiGatewayStatus.unknown);
        final sorryTriggered = gmStatus == AiGatewayStatus.wafBlocked;
        final nextSearchBlocked = sorryTriggered
            ? true
            : base.googleSearchBlocked;
        final nextGoogleReachable =
            base.isAgUsable || fast.rawOk || base.googleReachable;
        final nextError =
            base.isAgUsable ||
                base.isCxUsable ||
                nextGoogleReachable ||
                base.ipQuality != null
            ? null
            : (fast.rawOk ? null : 'timeout');
        final pruned = base.copyWith(
          profileId: job.targetProfileId,
          googleReachable: nextGoogleReachable,
          googleSearchBlocked: nextSearchBlocked,
          googleGeminiAvailable: false,
          gmAvailable: false,
          gmDelayMs: null,
          gmStatus: gmStatus,
          gmJitterMs: null,
          gmLossPct: null,
          gmApiOk: fast.api.apiOk ?? base.gmApiOk,
          isSlowFiltered: slowFiltered && !base.isAgUsable && !base.isCxUsable,
          error: nextError,
          checkedAt: DateTime.now(),
        );
        completedResults[proxyName] = pruned;
        _bufferedPurities.add(pruned);
        _schedulePurityFlush();
        unawaited(_persistPurity(pruned));
        if (job.held.remove(pendingKey)) {
          _bufferedPurityFinishes.add(pendingKey);
          _schedulePurityFlush();
        }
        return null;
      }
      return (proxyName: proxyName, fast: fast);
    } catch (error) {
      if (error is CoreMethodException && error.isCoreUnavailable) {
        job.cancel();
      }
      commonPrint.log(
        'Gemini fast probe failed for $proxyName: $error',
        logLevel: coreFailureLogLevel(error),
      );
      if (job.held.remove(pendingKey)) {
        _bufferedPurityFinishes.add(pendingKey);
        _schedulePurityFlush();
      }
      return null;
    }
  }

  Future<void> _runGeminiVerifyProbeForNode(
    _PurityTestJob job,
    String proxyName,
    GeminiFastProbeResult fast, {
    required Map<String, ProxyPurity> completedResults,
  }) async {
    final pendingKey = purityTestKey(job.targetProfileId, proxyName);
    try {
      if (job.cancelled) {
        return;
      }
      final existing = proxyPurityLookup(
        ref.read(purityDataSourceProvider),
        job.targetProfileId,
        proxyName,
      );
      Future<SharedExitIpGoogleVerdict> Function()? sharedGoogleLoader;
      final ipKey = (existing?.exitIp?.isNotEmpty ?? false)
          ? existing!.exitIp!.trim()
          : existing?.cxExitIp?.trim();
      if (ipKey != null && ipKey.isNotEmpty) {
        final countryHint =
            detectProxyCountryCode(proxyName, purity: existing) ?? '';
        final dedupeKey = '$ipKey|$countryHint';
        sharedGoogleLoader = () => job.exitIpGoogleVerdicts.putIfAbsent(
          dedupeKey,
          () => runSharedGoogleWebVerdict(
            _core,
            proxyName,
            previewProfileId: job.previewProfileId,
            timeout: aiVerifyProbeTimeout,
          ),
        );
      }
      final gm = await runGeminiVerifyStage(
        _core,
        proxyName,
        fast,
        previewProfileId: job.previewProfileId,
        timeout: aiVerifyProbeTimeout,
        sharedGoogleVerdictLoader: sharedGoogleLoader,
      );
      if (job.cancelled) {
        return;
      }
      final base = _latestPurityOrEmpty(job.targetProfileId, proxyName);
      final preserveGmRegion = gm.status == AiGatewayStatus.unknown;
      final resolvedRegion =
          gm.region ?? (preserveGmRegion ? base.normalizedGoogleRegion : null);
      final nextSearchBlocked = gm.sorryTriggered
          ? true
          : (gm.available ? false : base.googleSearchBlocked);
      final nextGoogleReachable =
          gm.reachable ||
          base.isAgUsable ||
          (base.ipQuality != null && base.googleReachable);
      final nextScore = base.ipQuality != null
          ? computePurityScore(
              ipQuality: base.ipQuality,
              exitCountryCode: base.exitCountryCode,
              googleReachable: nextGoogleReachable,
              googleSearchBlocked: nextSearchBlocked,
              googleYoutubeBotCheck: base.googleYoutubeBotCheck,
              googleRegion: resolvedRegion,
              googleGeminiAvailable: gm.available,
            )
          : base.score;
      final nextError =
          gm.available ||
              base.isAgUsable ||
              base.isCxUsable ||
              nextGoogleReachable ||
              base.ipQuality != null
          ? null
          : 'failed';
      if (gm.available && gm.samples.isNotEmpty) {
        job.gmStageSamples[proxyName] = List<int>.of(gm.samples);
        job.gmStageAttempts[proxyName] = gm.sampleAttempts;
      }
      final merged = base.copyWith(
        profileId: job.targetProfileId,
        googleReachable: nextGoogleReachable,
        googleSearchBlocked: nextSearchBlocked,
        googleRegion: resolvedRegion,
        googleGeminiAvailable: gm.available,
        gmAvailable: gm.available,
        gmDelayMs: gm.available ? gm.delayMs : null,
        gmRegion: resolvedRegion,
        gmStatus: gm.status,
        gmJitterMs: gm.available ? gm.jitterMs : null,
        gmLossPct: gm.available ? gm.lossPct : null,
        gmApiOk: gm.apiOk ?? base.gmApiOk,
        googleStackSplit: gm.googleStackSplit,
        isSlowFiltered: false,
        score: nextScore,
        error: nextError,
        checkedAt: DateTime.now(),
      );
      completedResults[proxyName] = merged;
      _bufferedPurities.add(merged);
      _schedulePurityFlush();
      unawaited(_persistPurity(merged));
    } catch (error) {
      if (error is CoreMethodException && error.isCoreUnavailable) {
        job.cancel();
      }
      commonPrint.log(
        'Gemini verify probe failed for $proxyName: $error',
        logLevel: coreFailureLogLevel(error),
      );
    } finally {
      if (job.held.remove(pendingKey)) {
        _bufferedPurityFinishes.add(pendingKey);
        _schedulePurityFlush();
      }
    }
  }

  Future<({String proxyName, CodexFastProbeResult fast})?>
  _runCodexFastProbeForNode(
    _PurityTestJob job,
    String proxyName, {
    required bool enableFastFunnel,
    required Map<String, ProxyPurity> completedResults,
  }) async {
    if (job.cancelled) {
      return null;
    }
    final pendingKey = purityTestKey(job.targetProfileId, proxyName);
    if (!job.startedOnDispatch.contains(pendingKey)) {
      _bufferedPurityStarts.add(pendingKey);
      _schedulePurityFlush();
    }
    try {
      final timeout = enableFastFunnel
          ? aiFastProbeTimeout
          : aiVerifyProbeTimeout;
      final existing = proxyPurityLookup(
        ref.read(purityDataSourceProvider),
        job.targetProfileId,
        proxyName,
      );
      final hadGoodHistory = existing?.isCxUsable ?? false;
      var fast = await runCodexFastStage(
        _core,
        proxyName,
        previewProfileId: job.previewProfileId,
        timeout: timeout,
        cutoffMs: aiFastCutoffMs,
      );
      if (job.cancelled) {
        return null;
      }
      if (enableFastFunnel &&
          !fast.passedFastFunnel &&
          shouldRetryCodexFastStage(fast, hadGoodHistory: hadGoodHistory)) {
        if (fastProbeRetryGap > Duration.zero) {
          await Future<void>.delayed(fastProbeRetryGap);
          if (job.cancelled) {
            return null;
          }
        }
        final retry = await runCodexFastStage(
          _core,
          proxyName,
          previewProfileId: job.previewProfileId,
          timeout: timeout,
          cutoffMs: aiFastCutoffMs,
        );
        if (job.cancelled) {
          return null;
        }
        fast = mergeCodexFastRetryResult(fast, retry);
      }
      if (enableFastFunnel && !fast.passedFastFunnel) {
        final base = _latestPurityOrEmpty(job.targetProfileId, proxyName);
        final trace = fast.trace;
        final slowFiltered = trace.regionAllowed;
        final cxStatus = trace.ok && !trace.regionAllowed
            ? AiGatewayStatus.regionBlocked
            : (slowFiltered
                  ? AiGatewayStatus.slowFiltered
                  : AiGatewayStatus.unknown);
        final nextError =
            base.isAgUsable ||
                base.isGmUsable ||
                base.googleReachable ||
                base.ipQuality != null
            ? null
            : (trace.delayMs == null ? 'timeout' : null);
        final pruned = base.copyWith(
          profileId: job.targetProfileId,
          cxAvailable: false,
          cxDelayMs: null,
          cxRegion: trace.region ?? base.cxRegion,
          cxExitIp: (trace.exitIp?.isNotEmpty ?? false)
              ? trace.exitIp
              : base.cxExitIp,
          cxStatus: cxStatus,
          cxJitterMs: null,
          cxLossPct: null,
          cxWarp: trace.ok ? trace.isWarp : base.cxWarp,
          isSlowFiltered: slowFiltered && !base.isAgUsable && !base.isGmUsable,
          error: nextError,
          checkedAt: DateTime.now(),
        );
        completedResults[proxyName] = pruned;
        _bufferedPurities.add(pruned);
        _schedulePurityFlush();
        unawaited(_persistPurity(pruned));
        if (job.held.remove(pendingKey)) {
          _bufferedPurityFinishes.add(pendingKey);
          _schedulePurityFlush();
        }
        return null;
      }
      return (proxyName: proxyName, fast: fast);
    } catch (error) {
      if (error is CoreMethodException && error.isCoreUnavailable) {
        job.cancel();
      }
      commonPrint.log(
        'Codex fast probe failed for $proxyName: $error',
        logLevel: coreFailureLogLevel(error),
      );
      if (job.held.remove(pendingKey)) {
        _bufferedPurityFinishes.add(pendingKey);
        _schedulePurityFlush();
      }
      return null;
    }
  }

  Future<void> _runCodexVerifyProbeForNode(
    _PurityTestJob job,
    String proxyName,
    CodexFastProbeResult fast, {
    required Map<String, ProxyPurity> completedResults,
  }) async {
    final pendingKey = purityTestKey(job.targetProfileId, proxyName);
    try {
      if (job.cancelled) {
        return;
      }
      final cx = await runCodexVerifyStage(
        _core,
        proxyName,
        fast,
        previewProfileId: job.previewProfileId,
        timeout: aiVerifyProbeTimeout,
      );
      if (job.cancelled) {
        return;
      }
      final base = _latestPurityOrEmpty(job.targetProfileId, proxyName);
      final preserveCxRegion = cx.status == AiGatewayStatus.unknown;
      final resolvedRegion =
          cx.region ?? (preserveCxRegion ? base.cxRegion : null);
      final resolvedExitIp = (cx.exitIp?.isNotEmpty ?? false)
          ? cx.exitIp
          : (preserveCxRegion ? base.cxExitIp : null);
      final nextError =
          cx.available ||
              base.isAgUsable ||
              base.isGmUsable ||
              base.googleReachable ||
              base.ipQuality != null
          ? null
          : 'failed';
      if (cx.available && cx.samples.isNotEmpty) {
        job.cxStageSamples[proxyName] = List<int>.of(cx.samples);
        job.cxStageAttempts[proxyName] = cx.sampleAttempts;
      }
      final merged = base.copyWith(
        profileId: job.targetProfileId,
        cxAvailable: cx.available,
        cxDelayMs: cx.available ? cx.delayMs : null,
        cxRegion: resolvedRegion,
        cxExitIp: resolvedExitIp,
        cxStatus: cx.status,
        cxJitterMs: cx.available ? cx.jitterMs : null,
        cxLossPct: cx.available ? cx.lossPct : null,
        cxWarp: cx.isWarp,
        isSlowFiltered: false,
        error: nextError,
        checkedAt: DateTime.now(),
      );
      completedResults[proxyName] = merged;
      _bufferedPurities.add(merged);
      _schedulePurityFlush();
      unawaited(_persistPurity(merged));
    } catch (error) {
      if (error is CoreMethodException && error.isCoreUnavailable) {
        job.cancel();
      }
      commonPrint.log(
        'Codex verify probe failed for $proxyName: $error',
        logLevel: coreFailureLogLevel(error),
      );
    } finally {
      if (job.held.remove(pendingKey)) {
        _bufferedPurityFinishes.add(pendingKey);
        _schedulePurityFlush();
      }
    }
  }

  Future<void> _runAiCalibrationStage(
    _PurityTestJob job,
    List<ProxyPurity> candidates, {
    required Map<String, ProxyPurity> completedResults,
    AiGatewayProbeTarget? target,
  }) async {
    final allowAg =
        target == null || target == AiGatewayProbeTarget.antigravity;
    final allowGm = target == null || target == AiGatewayProbeTarget.gemini;
    final allowCx =
        target == null ||
        target == AiGatewayProbeTarget.codex ||
        target == AiGatewayProbeTarget.openAiExitIp;
    final agSamples = <String, List<int>>{};
    final agAttempts = <String, int>{};
    final gmSamples = <String, List<int>>{};
    final gmAttempts = <String, int>{};
    final cxSamples = <String, List<int>>{};
    final cxAttempts = <String, int>{};
    final googleBlocked = <String>{};
    final updatedNames = <String>{};

    for (final item in candidates) {
      final name = item.proxyName;
      final priorAg = job.agStageSamples[name];
      agSamples[name] = priorAg != null && priorAg.isNotEmpty
          ? List<int>.of(priorAg)
          : [if (item.isAgUsable && (item.agDelayMs ?? 0) > 0) item.agDelayMs!];
      agAttempts[name] = job.agStageAttempts[name] ?? agSamples[name]!.length;

      final priorGm = job.gmStageSamples[name];
      gmSamples[name] = priorGm != null && priorGm.isNotEmpty
          ? List<int>.of(priorGm)
          : [if (item.isGmUsable && (item.gmDelayMs ?? 0) > 0) item.gmDelayMs!];
      gmAttempts[name] = job.gmStageAttempts[name] ?? gmSamples[name]!.length;

      final priorCx = job.cxStageSamples[name];
      cxSamples[name] = priorCx != null && priorCx.isNotEmpty
          ? List<int>.of(priorCx)
          : [if (item.isCxUsable && (item.cxDelayMs ?? 0) > 0) item.cxDelayMs!];
      cxAttempts[name] = job.cxStageAttempts[name] ?? cxSamples[name]!.length;
    }

    for (var round = 0; round < aiCalibrationExtraRounds; round++) {
      if (job.cancelled || !ref.mounted) {
        return;
      }
      if (round > 0 &&
          candidates.length <= maxConcurrentAiCalibrateProbes &&
          calibrationRoundGap > Duration.zero) {
        await Future<void>.delayed(calibrationRoundGap);
        if (job.cancelled || !ref.mounted) {
          return;
        }
      }
      await Future.wait(
        candidates.map(
          (candidate) => _aiCalibrateProbePool.run(() async {
            if (job.cancelled || !ref.mounted) {
              return;
            }
            final name = candidate.proxyName;
            final probeAg =
                allowAg &&
                candidate.isAgUsable &&
                !googleBlocked.contains(name);
            final probeGm =
                allowGm &&
                candidate.isGmUsable &&
                !googleBlocked.contains(name);
            final probeCx = allowCx && candidate.isCxUsable;
            if (!probeAg && !probeGm && !probeCx) {
              return;
            }
            try {
              final sample = await runAiCalibrationRound(
                _core,
                name,
                probeAg: probeAg,
                probeGm: probeGm,
                probeCx: probeCx,
                preferGeminiApi: candidate.gmApiOk != false,
                checkCodexWs: round == 0 && probeCx,
                previewProfileId: job.previewProfileId,
              );
              if (job.cancelled || !ref.mounted) {
                return;
              }
              if (probeAg) {
                agAttempts[name] = (agAttempts[name] ?? 0) + sample.agAttempts;
              }
              if (probeGm) {
                gmAttempts[name] = (gmAttempts[name] ?? 0) + sample.gmAttempts;
              }
              if (probeCx) {
                cxAttempts[name] = (cxAttempts[name] ?? 0) + sample.cxAttempts;
              }

              if (sample.agSorryTriggered || sample.gmSorryTriggered) {
                googleBlocked.add(name);
              } else {
                if (sample.agSamples.isNotEmpty) {
                  agSamples[name]!.addAll(sample.agSamples);
                } else if (sample.agDelayMs case final ms?) {
                  agSamples[name]!.add(ms);
                }
                if (sample.gmSamples.isNotEmpty) {
                  gmSamples[name]!.addAll(sample.gmSamples);
                } else if (sample.gmDelayMs case final ms?) {
                  gmSamples[name]!.add(ms);
                }
              }
              if (sample.cxSamples.isNotEmpty) {
                cxSamples[name]!.addAll(sample.cxSamples);
              } else if (sample.cxDelayMs case final ms?) {
                cxSamples[name]!.add(ms);
              }

              final latest = completedResults[name] ?? candidate;
              final blocked = googleBlocked.contains(name);
              final nextAgAvailable = allowAg
                  ? (blocked ? false : latest.agAvailable)
                  : latest.agAvailable;
              final nextGmAvailable = allowGm
                  ? (blocked ? false : latest.gmAvailable)
                  : latest.gmAvailable;
              final agStats = aggregateLatencyStats(
                agSamples[name]!,
                totalAttempts: agAttempts[name],
              );
              final gmStats = aggregateLatencyStats(
                gmSamples[name]!,
                totalAttempts: gmAttempts[name],
              );
              final cxStats = aggregateLatencyStats(
                cxSamples[name]!,
                totalAttempts: cxAttempts[name],
              );
              final updated = latest.copyWith(
                googleSearchBlocked: (allowAg || allowGm)
                    ? (latest.googleSearchBlocked || blocked)
                    : latest.googleSearchBlocked,
                googleGeminiAvailable: allowGm
                    ? (blocked ? false : latest.googleGeminiAvailable)
                    : latest.googleGeminiAvailable,
                agAvailable: nextAgAvailable,
                agDelayMs: allowAg
                    ? (nextAgAvailable == true
                          ? agStats.medianMs ?? latest.agDelayMs
                          : null)
                    : latest.agDelayMs,
                agStatus: allowAg
                    ? (blocked ? AiGatewayStatus.wafBlocked : latest.agStatus)
                    : latest.agStatus,
                agJitterMs: allowAg
                    ? (nextAgAvailable == true ? agStats.jitterMs : null)
                    : latest.agJitterMs,
                agLossPct: allowAg
                    ? (nextAgAvailable == true ? agStats.lossPct : null)
                    : latest.agLossPct,
                agH2Ok: allowAg
                    ? (sample.agH2Ok ?? latest.agH2Ok)
                    : latest.agH2Ok,
                gmAvailable: nextGmAvailable,
                gmDelayMs: allowGm
                    ? (nextGmAvailable == true
                          ? gmStats.medianMs ?? latest.gmDelayMs
                          : null)
                    : latest.gmDelayMs,
                gmStatus: allowGm
                    ? (blocked ? AiGatewayStatus.wafBlocked : latest.gmStatus)
                    : latest.gmStatus,
                gmJitterMs: allowGm
                    ? (nextGmAvailable == true ? gmStats.jitterMs : null)
                    : latest.gmJitterMs,
                gmLossPct: allowGm
                    ? (nextGmAvailable == true ? gmStats.lossPct : null)
                    : latest.gmLossPct,
                gmApiOk: allowGm
                    ? (sample.gmApiOk ?? latest.gmApiOk)
                    : latest.gmApiOk,
                cxDelayMs: allowCx
                    ? (latest.cxAvailable == true
                          ? cxStats.medianMs ?? latest.cxDelayMs
                          : null)
                    : latest.cxDelayMs,
                cxJitterMs: allowCx
                    ? (latest.cxAvailable == true ? cxStats.jitterMs : null)
                    : latest.cxJitterMs,
                cxLossPct: allowCx
                    ? (latest.cxAvailable == true ? cxStats.lossPct : null)
                    : latest.cxLossPct,
                cxWsOk: allowCx
                    ? (sample.cxWsOk ?? latest.cxWsOk)
                    : latest.cxWsOk,
                checkedAt: DateTime.now(),
              );
              completedResults[name] = updated;
              updatedNames.add(name);
              _bufferedPurities.add(updated);
              _schedulePurityFlush();
            } catch (error) {
              if (error is CoreMethodException && error.isCoreUnavailable) {
                job.cancel();
              }
              commonPrint.log(
                'AI calibration probe failed for $name: $error',
                logLevel: coreFailureLogLevel(error),
              );
            }
          }),
        ),
      );
    }

    if (job.cancelled || !ref.mounted) {
      return;
    }
    for (final name in updatedNames) {
      final latest = completedResults[name];
      if (latest != null) {
        unawaited(_persistPurity(latest));
      }
    }
  }

  ProxyPurity _buildPrunedPurity({
    required int profileId,
    required String proxyName,
    required AiFastProbeResult fast,
    required ProxyPurity? existing,
  }) {
    final googleRegion = existing?.gmRegion ?? existing?.googleRegion;
    final slowFiltered = fast.agAvailable || fast.cxTraceRegionAllowed;
    final agStatus = slowFiltered
        ? AiGatewayStatus.slowFiltered
        : (fast.agSorryTriggered ? AiGatewayStatus.wafBlocked : fast.agStatus);
    final gmStatus = slowFiltered
        ? AiGatewayStatus.slowFiltered
        : (fast.agSorryTriggered
              ? AiGatewayStatus.wafBlocked
              : AiGatewayStatus.unknown);
    final cxStatus = slowFiltered
        ? AiGatewayStatus.slowFiltered
        : (fast.cxTraceOk && !fast.cxTraceRegionAllowed
              ? AiGatewayStatus.regionBlocked
              : AiGatewayStatus.unknown);
    return ProxyPurity(
      profileId: profileId,
      proxyName: proxyName,
      exitIp: existing?.exitIp,
      exitCountryCode: existing?.exitCountryCode,
      ipQuality: existing?.ipQuality,
      googleReachable: false,
      googleSearchBlocked: fast.agSorryTriggered,
      googleYoutubeBotCheck: existing?.googleYoutubeBotCheck ?? false,
      googleRegion: googleRegion,
      googleGeminiAvailable: false,
      agAvailable: false,
      agDelayMs: fast.agDelayMs,
      agStatus: agStatus,
      agHandshakeMs: fast.agHandshakeMs ?? existing?.agHandshakeMs,
      agH2Ok: fast.agH2Ok ?? existing?.agH2Ok,
      gmAvailable: false,
      gmDelayMs: null,
      gmRegion: existing?.gmRegion,
      gmStatus: gmStatus,
      cxAvailable: false,
      cxDelayMs: null,
      cxRegion: fast.cxRegion ?? existing?.cxRegion,
      cxExitIp: fast.cxExitIp ?? existing?.cxExitIp,
      cxStatus: cxStatus,
      cxWarp: fast.cxTraceOk ? fast.cxWarp : (existing?.cxWarp ?? false),
      isSlowFiltered: slowFiltered,
      score: existing?.score,
      error: fast.agDelayMs == null && fast.cxTraceDelayMs == null
          ? 'timeout'
          : null,
      checkedAt: DateTime.now(),
    );
  }

  void _scheduleTopTierSPurityBackfill({
    required int targetProfileId,
    required int? previewProfileId,
    required Iterable<ProxyPurity> results,
  }) {
    final candidates =
        results
            .where((item) => item.aiTier == AiTier.s && item.ipQuality == null)
            .toList()
          ..sort((a, b) {
            final msA = a.compositeAiMs ?? double.infinity;
            final msB = b.compositeAiMs ?? double.infinity;
            return msA.compareTo(msB);
          });
    if (candidates.isEmpty) {
      return;
    }
    final topNames = [
      for (final item in candidates.take(topTierSPurityBackfillLimit))
        item.proxyName,
    ];
    _cancelPurityBackfill();
    final backfillJob = _PurityBackfillJob(
      targetProfileId: targetProfileId,
      previewProfileId: previewProfileId,
    );
    _purityBackfillJob = backfillJob;
    final future = _runTopTierSPurityBackfill(backfillJob, topNames);
    _purityBackfillFuture = future;
    unawaited(future);
  }

  Future<void> _runTopTierSPurityBackfill(
    _PurityBackfillJob job,
    List<String> proxyNames,
  ) async {
    try {
      for (var i = 0; i < proxyNames.length; i++) {
        if (job.cancelled || !ref.mounted) {
          return;
        }
        if (i > 0) {
          await job.waitInterval(purityBackfillInterval);
          if (job.cancelled || !ref.mounted) {
            return;
          }
        }
        final updated = await _enrichNodeIpQuality(
          targetProfileId: job.targetProfileId,
          proxyName: proxyNames[i],
          previewProfileId: job.previewProfileId,
          forceRefresh: false,
          cancelToken: job.cancelToken,
          ipLookups: job.ipLookups,
        );
        if (updated && !job.cancelled && ref.mounted) {
          ref.read(sortNumProvider.notifier).add();
        }
      }
    } finally {
      if (identical(_purityBackfillJob, job)) {
        _purityBackfillJob = null;
        _purityBackfillFuture = null;
      }
    }
  }

  Future<bool> _enrichNodeIpQuality({
    required int targetProfileId,
    required String proxyName,
    required int? previewProfileId,
    required bool forceRefresh,
    required CancelToken cancelToken,
    required Map<String, Future<IpQuality?>> ipLookups,
  }) async {
    try {
      final outboundResult = await lookupOutboundIp(
        _core,
        proxyName,
        timeout: purityTestTimeoutDuration,
        previewProfileId: previewProfileId,
      ).catchError((Object _) => const OutboundIpResult(error: 'failed'));
      if (cancelToken.isCancelled || !ref.mounted) {
        return false;
      }
      final ipInfo = parseOutboundIp(outboundResult);
      final exitIp = ipInfo?.ip;
      if (exitIp == null || exitIp.isEmpty) {
        return false;
      }
      final exitCountry = ipInfo?.countryCode;
      final ipQuality = await _lookupCachedOrFreshIpQuality(
        ip: exitIp,
        forceRefresh: forceRefresh,
        cancelToken: cancelToken,
        ipLookups: ipLookups,
      );
      if (cancelToken.isCancelled || !ref.mounted) {
        return false;
      }
      final latest = proxyPurityLookup(
        ref.read(purityDataSourceProvider),
        targetProfileId,
        proxyName,
      );
      final googleReachable = latest?.googleReachable ?? false;
      final googleSearchBlocked = latest?.googleSearchBlocked ?? false;
      final googleYoutubeBotCheck = latest?.googleYoutubeBotCheck ?? false;
      final googleRegion = latest?.normalizedGoogleRegion;
      final googleGeminiAvailable = latest?.resolvedGmAvailable;
      final score = ipQuality != null || googleReachable
          ? computePurityScore(
              ipQuality: ipQuality,
              exitCountryCode: exitCountry ?? latest?.exitCountryCode,
              googleReachable: googleReachable,
              googleSearchBlocked: googleSearchBlocked,
              googleYoutubeBotCheck: googleYoutubeBotCheck,
              googleRegion: googleRegion,
              googleGeminiAvailable: googleGeminiAvailable,
            )
          : latest?.score;

      final merged =
          (latest ??
                  ProxyPurity(
                    profileId: targetProfileId,
                    proxyName: proxyName,
                    checkedAt: DateTime.now(),
                  ))
              .copyWith(
                exitIp: exitIp,
                exitCountryCode: exitCountry ?? latest?.exitCountryCode,
                ipQuality: ipQuality ?? latest?.ipQuality,
                score: score,
                error: ipQuality != null ? null : latest?.error,
              );
      ref.read(purityDataSourceProvider.notifier).setPurities([merged]);
      unawaited(_persistPurity(merged));
      return true;
    } catch (error) {
      commonPrint.log(
        'Lazy IP quality lookup failed for $proxyName: $error',
        logLevel: coreFailureLogLevel(error),
      );
      return false;
    }
  }

  Future<IpQuality?> _lookupCachedOrFreshIpQuality({
    required String ip,
    required bool forceRefresh,
    required CancelToken cancelToken,
    required Map<String, Future<IpQuality?>> ipLookups,
  }) {
    return ipLookups.putIfAbsent(ip, () async {
      final maxAge = ref.read(ipQualityMaxAgeProvider);
      if (!forceRefresh) {
        try {
          final cached = await database.ipQualitiesDao.fresh(ip, maxAge);
          if (cached != null && cached.quality.sourceReports.isNotEmpty) {
            return cached.quality;
          }
        } catch (_) {}
      }
      final fresh = await lookupIpPurityReport(
        request.dio,
        ip,
        cancelToken: cancelToken,
        timeout: purityTestTimeoutDuration,
      );
      if (fresh != null) {
        try {
          await database.ipQualitiesDao.put(fresh, DateTime.now(), maxAge);
        } catch (_) {}
      }
      return fresh;
    });
  }

  Future<void> _persistPurity(ProxyPurity purity) async {
    try {
      final maxAge = ref.read(ipQualityMaxAgeProvider);
      await database.proxyPuritiesDao.put(purity, maxAge);
    } catch (_) {}
  }
}
