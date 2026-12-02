import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';

List<Group> computeSort({
  required List<Group> groups,
  ProxiesSortType sortType = ProxiesSortType.none,
  ProxiesSortType Function(String groupName)? sortTypeOfGroup,
  required DelayMap delayMap,
  Map<String, int> purityScoreMap = const {},
  Map<String, ProxyPurity> purityMap = const {},
  Map<String, SpeedTestResult> speedMap = const {},
  required Map<String, String> selectedMap,
  required String defaultTestUrl,
}) {
  List<Proxy> sortOfDelay({
    required List<Group> groups,
    required List<Proxy> proxies,
    required DelayMap delayMap,
    required Map<String, String> selectedMap,
    required String testUrl,
  }) {
    final delayStates = {
      for (final proxy in proxies)
        proxy.name: computeProxyDelayState(
          proxyName: proxy.name,
          testUrl: testUrl,
          groups: groups,
          selectedMap: selectedMap,
          delayMap: delayMap,
        ),
    };
    return List.of(proxies)
      ..sort((a, b) => delayStates[a.name]!.compareTo(delayStates[b.name]!));
  }

  List<Proxy> sortOfName(List<Proxy> proxies) {
    return List.of(proxies)..sort((a, b) => a.name.compareTo(b.name));
  }

  List<Proxy> sortOfPurity({
    required List<Group> groups,
    required List<Proxy> proxies,
    required Map<String, int> purityScoreMap,
    required DelayMap delayMap,
    required Map<String, String> selectedMap,
    required String testUrl,
  }) {
    final delayStates = {
      for (final proxy in proxies)
        proxy.name: computeProxyDelayState(
          proxyName: proxy.name,
          testUrl: testUrl,
          groups: groups,
          selectedMap: selectedMap,
          delayMap: delayMap,
        ),
    };
    return List.of(proxies)..sort((a, b) {
      final scoreA = purityScoreMap[a.name];
      final scoreB = purityScoreMap[b.name];
      if (scoreA != null && scoreB != null) {
        final byScore = scoreB.compareTo(scoreA);
        if (byScore != 0) return byScore;
        final byDelay = delayStates[a.name]!.compareTo(delayStates[b.name]!);
        if (byDelay != 0) return byDelay;
        return a.name.compareTo(b.name);
      }
      if (scoreA != null) return -1;
      if (scoreB != null) return 1;
      return 0;
    });
  }

  List<Proxy> sortOfAiGatewayDelay({
    required List<Group> groups,
    required List<Proxy> proxies,
    required Map<String, ProxyPurity> purityMap,
    required Map<String, int> purityScoreMap,
    required DelayMap delayMap,
    required Map<String, String> selectedMap,
    required String testUrl,
    required ProxiesSortType target,
  }) {
    final delayStates = {
      for (final proxy in proxies)
        proxy.name: computeProxyDelayState(
          proxyName: proxy.name,
          testUrl: testUrl,
          groups: groups,
          selectedMap: selectedMap,
          delayMap: delayMap,
        ),
    };
    ({int tier, int gatewayMs, int purityScore, DelayState delay}) rankOf(
      Proxy proxy,
    ) {
      final delayState = delayStates[proxy.name]!;
      final purity = purityMap[proxy.name];
      final rawScore = purity?.score ?? purityScoreMap[proxy.name];
      final delay = delayState.delay;

      final bool usable;
      final int? measuredMs;
      switch (target) {
        case ProxiesSortType.antigravityDelay:
          usable = purity?.isAgUsable == true;
          measuredMs = usable ? purity?.agDelayMs : null;
        case ProxiesSortType.geminiDelay:
          usable = purity?.isGmUsable == true;
          measuredMs = usable ? purity?.gmDelayMs : null;
        case ProxiesSortType.codexDelay:
          usable = purity?.isCxUsable == true;
          measuredMs = usable ? purity?.cxDelayMs : null;
        case ProxiesSortType.none ||
            ProxiesSortType.delay ||
            ProxiesSortType.downloadSpeed ||
            ProxiesSortType.uploadSpeed ||
            ProxiesSortType.name ||
            ProxiesSortType.purity:
          usable = false;
          measuredMs = null;
      }

      final int tier;
      if (usable) {
        tier = 2;
      } else if (purity == null || !purity.hasAiProbeData) {
        tier = delay < 0 ? 0 : 1;
      } else {
        tier = 0;
      }

      final effectiveGatewayMs = measuredMs != null && measuredMs > 0
          ? measuredMs
          : 1 << 30;

      return (
        tier: tier,
        gatewayMs: effectiveGatewayMs,
        purityScore: rawScore ?? -1,
        delay: delayState,
      );
    }

    final ranks = {for (final proxy in proxies) proxy.name: rankOf(proxy)};
    return List.of(proxies)..sort((a, b) {
      final rankA = ranks[a.name]!;
      final rankB = ranks[b.name]!;
      final byTier = rankB.tier.compareTo(rankA.tier);
      if (byTier != 0) return byTier;
      if (rankA.tier == 2) {
        final byMs = rankA.gatewayMs.compareTo(rankB.gatewayMs);
        if (byMs != 0) return byMs;
        final byPurity = rankB.purityScore.compareTo(rankA.purityScore);
        if (byPurity != 0) return byPurity;
      }
      final byDelay = rankA.delay.compareTo(rankB.delay);
      if (byDelay != 0) return byDelay;
      return a.name.compareTo(b.name);
    });
  }

  List<Proxy> sortOfSpeed({
    required List<Group> groups,
    required List<Proxy> proxies,
    required Map<String, SpeedTestResult> speedMap,
    required DelayMap delayMap,
    required Map<String, String> selectedMap,
    required String testUrl,
    required bool byUpload,
  }) {
    final delayStates = {
      for (final proxy in proxies)
        proxy.name: computeProxyDelayState(
          proxyName: proxy.name,
          testUrl: testUrl,
          groups: groups,
          selectedMap: selectedMap,
          delayMap: delayMap,
        ),
    };
    return List.of(proxies)..sort((a, b) {
      final resA = speedMap[a.name];
      final resB = speedMap[b.name];
      final primaryA = byUpload
          ? (resA?.uploadBps ?? 0)
          : (resA?.downloadBps ?? 0);
      final primaryB = byUpload
          ? (resB?.uploadBps ?? 0)
          : (resB?.downloadBps ?? 0);
      if (primaryA > 0 && primaryB > 0) {
        final byPrimary = primaryB.compareTo(primaryA);
        if (byPrimary != 0) return byPrimary;
        final secondaryA = byUpload
            ? (resA?.downloadBps ?? 0)
            : (resA?.uploadBps ?? 0);
        final secondaryB = byUpload
            ? (resB?.downloadBps ?? 0)
            : (resB?.uploadBps ?? 0);
        final bySecondary = secondaryB.compareTo(secondaryA);
        if (bySecondary != 0) return bySecondary;
        final byDelay = delayStates[a.name]!.compareTo(delayStates[b.name]!);
        if (byDelay != 0) return byDelay;
        return a.name.compareTo(b.name);
      }
      if (primaryA > 0) return -1;
      if (primaryB > 0) return 1;
      final byDelay = delayStates[a.name]!.compareTo(delayStates[b.name]!);
      if (byDelay != 0) return byDelay;
      return a.name.compareTo(b.name);
    });
  }

  return groups.map((group) {
    final groupSortType = sortTypeOfGroup?.call(group.name) ?? sortType;
    final proxies = group.all;
    final groupTestUrl = group.testUrl.takeFirstValid([defaultTestUrl]);
    final newProxies = switch (groupSortType) {
      ProxiesSortType.none => proxies,
      ProxiesSortType.antigravityDelay ||
      ProxiesSortType.geminiDelay ||
      ProxiesSortType.codexDelay => sortOfAiGatewayDelay(
        groups: groups,
        proxies: proxies,
        purityMap: purityMap,
        purityScoreMap: purityScoreMap,
        delayMap: delayMap,
        selectedMap: selectedMap,
        testUrl: groupTestUrl,
        target: groupSortType,
      ),
      ProxiesSortType.delay => sortOfDelay(
        groups: groups,
        proxies: proxies,
        delayMap: delayMap,
        selectedMap: selectedMap,
        testUrl: groupTestUrl,
      ),
      ProxiesSortType.downloadSpeed => sortOfSpeed(
        groups: groups,
        proxies: proxies,
        speedMap: speedMap,
        delayMap: delayMap,
        selectedMap: selectedMap,
        testUrl: groupTestUrl,
        byUpload: false,
      ),
      ProxiesSortType.uploadSpeed => sortOfSpeed(
        groups: groups,
        proxies: proxies,
        speedMap: speedMap,
        delayMap: delayMap,
        selectedMap: selectedMap,
        testUrl: groupTestUrl,
        byUpload: true,
      ),
      ProxiesSortType.name => sortOfName(proxies),
      ProxiesSortType.purity => sortOfPurity(
        groups: groups,
        proxies: proxies,
        purityScoreMap: purityScoreMap,
        delayMap: delayMap,
        selectedMap: selectedMap,
        testUrl: groupTestUrl,
      ),
    };
    return group.copyWith(all: newProxies);
  }).toList();
}

/// Built-in adapters whose delay probe always fails, so a timeout says nothing.
const _unprobeableProxyTypes = {
  'Reject',
  'RejectDrop',
  'Pass',
  'PassRule',
  'Rematch',
  'Compatible',
  'Dns',
};

List<Group> computeHideTimeout({
  required List<Group> groups,
  required List<Group> allGroups,
  required DelayMap delayMap,
  required Map<String, String> selectedMap,
  required String defaultTestUrl,
  bool Function(String groupName)? shouldHideTimeout,
}) {
  final realStates = <String, SelectedProxyState>{};
  final proxyTypes = {
    for (final group in allGroups)
      for (final proxy in group.all) proxy.name: proxy.type,
  };
  return groups.map((group) {
    if (shouldHideTimeout != null && !shouldHideTimeout(group.name)) {
      return group;
    }
    final groupTestUrl = group.testUrl.takeFirstValid([defaultTestUrl]);
    final groupWithNow = allGroups.getGroup(group.name) ?? group;
    final selectedName = groupWithNow.getCurrentSelectedName(
      selectedMap[group.name] ?? '',
    );
    final visible = group.all.where((proxy) {
      // A group's delay is its pick's, and hiding it would take away the only
      // way to choose the group where the mode does not show it on its own.
      if (proxy.name == selectedName ||
          allGroups.getGroup(proxy.name) != null) {
        return true;
      }
      final state = realStates.putIfAbsent(
        proxy.name,
        () => computeRealSelectedProxyState(
          proxy.name,
          groups: allGroups,
          selectedMap: selectedMap,
        ),
      );
      if (_unprobeableProxyTypes.contains(proxyTypes[state.proxyName])) {
        return true;
      }
      final testUrl = state.testUrl.takeFirstValid([groupTestUrl]);
      final delay = delayMap[testUrl]?[state.proxyName];
      return delay == null || delay > 0;
    }).toList();
    return group.copyWith(all: visible.isEmpty ? group.all : visible);
  }).toList();
}

SelectedProxyState getRealSelectedProxyState(
  SelectedProxyState state, {
  required List<Group> groups,
  required Map<String, String> selectedMap,
}) {
  if (state.proxyName.isEmpty) return state;
  final group = groups.getGroup(state.proxyName);
  final newState = state.copyWith(group: true);
  if (group == null) return newState;
  final currentSelectedName = group.getCurrentSelectedName(
    selectedMap[newState.proxyName] ?? '',
  );
  if (currentSelectedName.isEmpty) {
    return newState;
  }
  return getRealSelectedProxyState(
    newState.copyWith(proxyName: currentSelectedName, testUrl: group.testUrl),
    groups: groups,
    selectedMap: selectedMap,
  );
}

SelectedProxyState computeRealSelectedProxyState(
  String proxyName, {
  required List<Group> groups,
  required Map<String, String> selectedMap,
}) {
  return getRealSelectedProxyState(
    SelectedProxyState(proxyName: proxyName),
    groups: groups,
    selectedMap: selectedMap,
  );
}

String delayTestKey(String testUrl, String proxyName) {
  return '$testUrl\u0000$proxyName';
}

DelayState computeProxyDelayState({
  required String proxyName,
  required String testUrl,
  required List<Group> groups,
  required Map<String, String> selectedMap,
  required DelayMap delayMap,
}) {
  final state = computeRealSelectedProxyState(
    proxyName,
    groups: groups,
    selectedMap: selectedMap,
  );
  final currentDelayMap =
      delayMap[state.testUrl.takeFirstValid([testUrl])] ?? {};
  final delay = currentDelayMap[state.proxyName];
  return DelayState(delay: delay ?? 0, group: state.group);
}
