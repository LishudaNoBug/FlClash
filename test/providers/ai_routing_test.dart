import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:riverpod/riverpod.dart';

import '../helpers/test_profiles.dart';

class _MockCore extends Mock implements CoreHandlerInterface {}

class _RecordingProxiesAction extends ProxiesAction {
  final List<String> purityTestedGroups = [];
  final List<List<String>> probedBatches = [];
  final List<bool> probedKeepAliveFlags = [];
  void Function(List<String> proxyNames, {bool keepAlive})? onProbeBatch;

  @override
  Future<void> purityTestPageGroup(
    String groupName, {
    bool matchSearch = true,
    int? previewProfileId,
  }) async {
    purityTestedGroups.add(groupName);
  }

  @override
  Future<void> probeAiProxies(
    List<String> proxyNames, {
    bool enableFastFunnel = true,
    bool forceRefresh = true,
    bool keepAlive = false,
  }) async {
    probedBatches.add(List<String>.of(proxyNames));
    probedKeepAliveFlags.add(keepAlive);
    onProbeBatch?.call(proxyNames, keepAlive: keepAlive);
  }
}

class _FakePopupPort extends AiSwitchPopupPort {
  _FakePopupPort({this.supported = true, this.showReturns = true});

  final bool supported;
  final bool showReturns;
  final List<AiSwitchPopupRequest> shown = [];
  final List<String> dismissed = [];
  final Map<String, void Function(AiSwitchPopupAction)> _callbacks = {};

  @override
  bool get isSupported => supported;

  @override
  Future<bool> show(
    AiSwitchPopupRequest request,
    void Function(AiSwitchPopupAction action) onAction,
  ) async {
    shown.add(request);
    if (!showReturns) {
      return false;
    }
    _callbacks[request.id] = onAction;
    return true;
  }

  @override
  Future<void> dismiss(String id) async {
    dismissed.add(id);
    _callbacks.remove(id);
  }

  void respond(String id, AiSwitchPopupAction action) {
    final cb = _callbacks.remove(id);
    cb?.call(action);
  }
}

ProxyPurity _purity(
  String name, {
  int profileId = 1,
  bool? agAvailable,
  int? agDelayMs,
  bool? gmAvailable,
  int? gmDelayMs,
  String? gmRegion,
  bool? cxAvailable,
  int? cxDelayMs,
  String? cxRegion,
  int? score,
  bool googleSearchBlocked = false,
}) {
  return ProxyPurity(
    profileId: profileId,
    proxyName: name,
    agAvailable: agAvailable,
    agDelayMs: agDelayMs,
    gmAvailable: gmAvailable,
    gmDelayMs: gmDelayMs,
    gmRegion: gmRegion,
    cxAvailable: cxAvailable,
    cxDelayMs: cxDelayMs,
    cxRegion: cxRegion,
    score: score,
    googleSearchBlocked: googleSearchBlocked,
    checkedAt: DateTime(2026, 11, 24),
  );
}

List<Group> _sampleGroups({
  String antigravityNow = 'Main',
  String geminiNow = 'Main',
  String openAiNow = 'Main',
}) {
  const leafNodes = [
    Proxy(name: 'US-1', type: 'Trojan'),
    Proxy(name: 'US-2', type: 'Trojan'),
    Proxy(name: 'JP-1', type: 'Trojan'),
  ];
  return [
    Group(
      name: aiAntigravityGroupName,
      type: GroupType.Selector,
      now: antigravityNow,
      all: const [
        Proxy(name: 'Main', type: 'Selector'),
        Proxy(name: 'DIRECT', type: 'Direct'),
        ...leafNodes,
      ],
    ),
    Group(
      name: aiGeminiGroupName,
      type: GroupType.Selector,
      now: geminiNow,
      all: const [
        Proxy(name: 'Main', type: 'Selector'),
        Proxy(name: 'DIRECT', type: 'Direct'),
        ...leafNodes,
      ],
    ),
    Group(
      name: aiOpenAiGroupName,
      type: GroupType.Selector,
      now: openAiNow,
      all: const [
        Proxy(name: 'Main', type: 'Selector'),
        Proxy(name: 'DIRECT', type: 'Direct'),
        ...leafNodes,
      ],
    ),
    const Group(
      name: 'Main',
      type: GroupType.Selector,
      now: 'US-1',
      all: leafNodes,
    ),
  ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(
      const ChangeProxyParams(
        groupName: aiAntigravityGroupName,
        proxyName: 'US-1',
      ),
    );
  });

  group('candidate ranking', () {
    test(
      'AI-Antigravity and AI-Gemini rank independently by AG and GM latency',
      () {
        final purityMap = {
          'AG-Fast-GM-Slow': _purity(
            'AG-Fast-GM-Slow',
            agAvailable: true,
            agDelayMs: 90,
            gmAvailable: true,
            gmDelayMs: 650,
          ),
          'AG-Only': _purity(
            'AG-Only',
            agAvailable: true,
            agDelayMs: 140,
            gmAvailable: false,
          ),
          'GM-Fast-AG-Off': _purity(
            'GM-Fast-AG-Off',
            agAvailable: false,
            gmAvailable: true,
            gmDelayMs: 110,
          ),
          'TimedOut': _purity(
            'TimedOut',
            agAvailable: true,
            agDelayMs: 60,
            gmAvailable: true,
            gmDelayMs: 60,
          ),
        };
        final delayMap = {
          defaultTestUrl: {
            'TimedOut': -1,
            'AG-Fast-GM-Slow': 120,
            'GM-Fast-AG-Off': 130,
          },
        };

        final agRanked = rankAiAntigravityCandidates(
          candidateNames: purityMap.keys,
          purityMap: purityMap,
          delayMap: delayMap,
          defaultTestUrl: defaultTestUrl,
        );
        expect(agRanked.map((c) => c.proxyName).toList(), [
          'AG-Fast-GM-Slow',
          'AG-Only',
        ]);
        expect(agRanked.first.delayMs, 90);

        final gmRanked = rankAiGeminiCandidates(
          candidateNames: purityMap.keys,
          purityMap: purityMap,
          delayMap: delayMap,
          defaultTestUrl: defaultTestUrl,
        );
        expect(gmRanked.map((c) => c.proxyName).toList(), [
          'GM-Fast-AG-Off',
          'AG-Fast-GM-Slow',
        ]);
        expect(gmRanked.first.delayMs, 110);
      },
    );

    test(
      'applies <=35ms cached purity tie-breaker without promoting risky IP over uncached node',
      () {
        final purityMap = {
          'Fast-DC': _purity(
            'Fast-DC',
            cxAvailable: true,
            cxDelayMs: 150,
            score: 70,
          ),
          'SlightlySlower-Res': _purity(
            'SlightlySlower-Res',
            cxAvailable: true,
            cxDelayMs: 180, // +30ms <= 35ms
            score: 98,
          ),
          'TooSlow-Res': _purity(
            'TooSlow-Res',
            cxAvailable: true,
            cxDelayMs: 200, // +50ms > 35ms
            score: 100,
          ),
        };
        final ranked = rankAiOpenAiCandidates(
          candidateNames: purityMap.keys,
          purityMap: purityMap,
          delayMap: const {},
        );
        expect(ranked.map((c) => c.proxyName).toList(), [
          'SlightlySlower-Res',
          'Fast-DC',
          'TooSlow-Res',
        ]);

        // Risky IP (score 20) within 35ms must NOT beat an uncached node.
        final riskyMap = {
          'Fast-Uncached': _purity(
            'Fast-Uncached',
            cxAvailable: true,
            cxDelayMs: 150,
          ),
          'Slower-Risky': _purity(
            'Slower-Risky',
            cxAvailable: true,
            cxDelayMs: 170,
            score: 20,
          ),
        };
        final riskyRanked = rankAiOpenAiCandidates(
          candidateNames: riskyMap.keys,
          purityMap: riskyMap,
          delayMap: const {},
        );
        expect(riskyRanked.first.proxyName, 'Fast-Uncached');
      },
    );
  });

  group('decideStickyAiTrack', () {
    test('keeps current locked when healthy and <150ms slower than best', () {
      final purityMap = {
        'A': _purity('A', cxAvailable: true, cxDelayMs: 290),
        'B': _purity('B', cxAvailable: true, cxDelayMs: 150), // delta = 140ms
      };
      final ranked = rankAiOpenAiCandidates(
        candidateNames: purityMap.keys,
        purityMap: purityMap,
        delayMap: const {},
      );
      final decision = decideStickyAiTrack(
        track: AiRoutingTrack.openAi,
        rankedCandidates: ranked,
        availableLeafNames: {'A', 'B'},
        purityMap: purityMap,
        delayMap: const {},
        currentProxyName: 'A',
      );
      expect(decision.shouldSwitch, isFalse);
      expect(decision.targetProxyName, 'A');
      expect(decision.reason, AiSwitchReason.keptSticky);
    });

    test('switches when current is >=150ms slower than best', () {
      final purityMap = {
        'A': _purity('A', cxAvailable: true, cxDelayMs: 300),
        'B': _purity('B', cxAvailable: true, cxDelayMs: 150), // delta = 150ms
      };
      final ranked = rankAiOpenAiCandidates(
        candidateNames: purityMap.keys,
        purityMap: purityMap,
        delayMap: const {},
      );
      final decision = decideStickyAiTrack(
        track: AiRoutingTrack.openAi,
        rankedCandidates: ranked,
        availableLeafNames: {'A', 'B'},
        purityMap: purityMap,
        delayMap: const {},
        currentProxyName: 'A',
      );
      expect(decision.shouldSwitch, isTrue);
      expect(decision.targetProxyName, 'B');
      expect(decision.reason, AiSwitchReason.delayDegraded);
    });

    test(
      'switches when current >500ms and best <300ms, keeps if both slow',
      () {
        final severeMap = {
          'A': _purity('A', cxAvailable: true, cxDelayMs: 520),
          'B': _purity('B', cxAvailable: true, cxDelayMs: 280),
        };
        final severeDecision = decideStickyAiTrack(
          track: AiRoutingTrack.openAi,
          rankedCandidates: rankAiOpenAiCandidates(
            candidateNames: severeMap.keys,
            purityMap: severeMap,
            delayMap: const {},
          ),
          availableLeafNames: {'A', 'B'},
          purityMap: severeMap,
          delayMap: const {},
          currentProxyName: 'A',
        );
        expect(severeDecision.shouldSwitch, isTrue);
        expect(severeDecision.targetProxyName, 'B');

        final bothSlowMap = {
          'A': _purity('A', cxAvailable: true, cxDelayMs: 520),
          'B': _purity(
            'B',
            cxAvailable: true,
            cxDelayMs: 420,
          ), // delta 100ms, best >=300
        };
        final bothSlowDecision = decideStickyAiTrack(
          track: AiRoutingTrack.openAi,
          rankedCandidates: rankAiOpenAiCandidates(
            candidateNames: bothSlowMap.keys,
            purityMap: bothSlowMap,
            delayMap: const {},
          ),
          availableLeafNames: {'A', 'B'},
          purityMap: bothSlowMap,
          delayMap: const {},
          currentProxyName: 'A',
        );
        expect(bothSlowDecision.shouldSwitch, isFalse);
        expect(bothSlowDecision.targetProxyName, 'A');
      },
    );

    test(
      'switches when AI probe is unavailable, but normal URLTest timeout never falsely marks locked node unavailable',
      () {
        final unavailableMap = {
          'A': _purity('A', cxAvailable: false),
          'B': _purity('B', cxAvailable: true, cxDelayMs: 180),
        };
        final unavailableDecision = decideStickyAiTrack(
          track: AiRoutingTrack.openAi,
          rankedCandidates: rankAiOpenAiCandidates(
            candidateNames: unavailableMap.keys,
            purityMap: unavailableMap,
            delayMap: const {},
          ),
          availableLeafNames: {'A', 'B'},
          purityMap: unavailableMap,
          delayMap: const {},
          currentProxyName: 'A',
        );
        expect(unavailableDecision.shouldSwitch, isTrue);
        expect(unavailableDecision.targetProxyName, 'B');
        expect(unavailableDecision.reason, AiSwitchReason.currentUnavailable);

        final timeoutMap = {
          'A': _purity('A', cxAvailable: true, cxDelayMs: 120),
          'B': _purity('B', cxAvailable: true, cxDelayMs: 220),
        };
        final delayMap = {
          defaultTestUrl: {'A': -1, 'B': 180},
        };
        final rankedWithTimeout = rankAiOpenAiCandidates(
          candidateNames: timeoutMap.keys,
          purityMap: timeoutMap,
          delayMap: delayMap,
          defaultTestUrl: defaultTestUrl,
        );
        // Normal URLTest timeout still excludes A from new candidate rankings,
        // but must NOT falsely mark already-locked AI-usable A as unavailable.
        expect(rankedWithTimeout.map((c) => c.proxyName).toList(), ['B']);
        final timeoutDecision = decideStickyAiTrack(
          track: AiRoutingTrack.openAi,
          rankedCandidates: rankedWithTimeout,
          availableLeafNames: {'A', 'B'},
          purityMap: timeoutMap,
          delayMap: delayMap,
          defaultTestUrl: defaultTestUrl,
          currentProxyName: 'A',
        );
        expect(timeoutDecision.shouldSwitch, isFalse);
        expect(timeoutDecision.targetProxyName, 'A');
        expect(timeoutDecision.reason, AiSwitchReason.keptSticky);
      },
    );

    test('switches from cold-start fallback group to best leaf candidate', () {
      final purityMap = {
        'US-1': _purity(
          'US-1',
          agAvailable: true,
          agDelayMs: 160,
          gmAvailable: true,
          gmDelayMs: 190,
        ),
      };
      final decision = decideStickyAiTrack(
        track: AiRoutingTrack.antigravity,
        rankedCandidates: rankAiAntigravityCandidates(
          candidateNames: const ['US-1'],
          purityMap: purityMap,
          delayMap: const {},
        ),
        availableLeafNames: {'US-1'},
        allMemberNames: {'Main', 'DIRECT', 'US-1'},
        purityMap: purityMap,
        delayMap: const {},
        currentProxyName: 'Main',
      );
      expect(decision.shouldSwitch, isTrue);
      expect(decision.targetProxyName, 'US-1');
      expect(decision.reason, AiSwitchReason.initialLock);
    });

    test('respects manual node until failure or forced reoptimize', () {
      final purityMap = {
        'Manual-JP': _purity('Manual-JP', cxAvailable: true, cxDelayMs: 420),
        'Fast-US': _purity('Fast-US', cxAvailable: true, cxDelayMs: 140),
      };
      final ranked = rankAiOpenAiCandidates(
        candidateNames: purityMap.keys,
        purityMap: purityMap,
        delayMap: const {},
      );

      final keptManual = decideStickyAiTrack(
        track: AiRoutingTrack.openAi,
        rankedCandidates: ranked,
        availableLeafNames: {'Manual-JP', 'Fast-US'},
        purityMap: purityMap,
        delayMap: const {},
        currentProxyName: 'Manual-JP',
        isManual: true,
      );
      expect(keptManual.shouldSwitch, isFalse);
      expect(keptManual.targetProxyName, 'Manual-JP');
      expect(keptManual.reason, AiSwitchReason.keptManual);

      final forced = decideStickyAiTrack(
        track: AiRoutingTrack.openAi,
        rankedCandidates: ranked,
        availableLeafNames: {'Manual-JP', 'Fast-US'},
        purityMap: purityMap,
        delayMap: const {},
        currentProxyName: 'Manual-JP',
        isManual: true,
        force: true,
      );
      expect(forced.shouldSwitch, isTrue);
      expect(forced.targetProxyName, 'Fast-US');
      expect(forced.clearManual, isTrue);
      expect(forced.reason, AiSwitchReason.forcedReoptimize);

      final failedManualMap = {
        'Manual-JP': _purity('Manual-JP', cxAvailable: false),
        'Fast-US': _purity('Fast-US', cxAvailable: true, cxDelayMs: 140),
      };
      final failover = decideStickyAiTrack(
        track: AiRoutingTrack.openAi,
        rankedCandidates: rankAiOpenAiCandidates(
          candidateNames: failedManualMap.keys,
          purityMap: failedManualMap,
          delayMap: const {},
        ),
        availableLeafNames: {'Manual-JP', 'Fast-US'},
        purityMap: failedManualMap,
        delayMap: const {},
        currentProxyName: 'Manual-JP',
        isManual: true,
      );
      expect(failover.shouldSwitch, isTrue);
      expect(failover.targetProxyName, 'Fast-US');
      expect(failover.clearManual, isTrue);
      expect(failover.reason, AiSwitchReason.currentUnavailable);
    });
  });

  group('AiRoutingController', () {
    late _MockCore core;
    late List<ChangeProxyParams> changeCalls;

    setUp(() {
      core = _MockCore();
      changeCalls = [];
      when(() => core.changeProxy(any())).thenAnswer((invocation) async {
        changeCalls.add(
          invocation.positionalArguments.single as ChangeProxyParams,
        );
        return const ChangeProxyResult(changed: true);
      });
      when(() => core.closeConnections()).thenAnswer((_) async {});
      when(() => core.resetConnections()).thenAnswer((_) async {});
      when(
        () => core.getProxies(),
      ).thenAnswer((_) async => const ProxiesData(proxies: {}, all: []));
    });

    Future<void> flushMicrotasks() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }

    test(
      'never switches mid-batch during AI probing and switches once after batch completes',
      () async {
        final profile = Profile.normal().copyWith(id: 1);
        final container = ProviderContainer(
          overrides: [
            coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
            aiRoutingSettleDurationProvider.overrideWithValue(Duration.zero),
            appSettingProvider.overrideWithBuild(
              (_, _) => const AppSettingProps(aiDualTrackEnabled: true),
            ),
            currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
            profilesProvider.overrideWith(() => TestProfiles([profile])),
          ],
        );
        addTearDown(container.dispose);

        container.read(aiRoutingProvider.notifier);
        container.read(groupsProvider.notifier).value = _sampleGroups();
        await flushMicrotasks();
        expect(changeCalls, isEmpty);

        // Start batch probe.
        container.read(purityTestingGroupsProvider.notifier).start('Main');
        container
            .read(pendingPurityTestsProvider.notifier)
            .apply(
              acquired: [purityTestKey(1, 'US-1'), purityTestKey(1, 'US-2')],
              started: [purityTestKey(1, 'US-1')],
            );

        // Stream Stage 1 / Stage 2 updates mid-batch: must NOT call changeProxy!
        container.read(purityDataSourceProvider.notifier).setPurities([
          _purity(
            'US-1',
            agAvailable: true,
            agDelayMs: 220,
            gmAvailable: true,
            gmDelayMs: 220,
            cxAvailable: true,
            cxDelayMs: 240,
          ),
        ]);
        await flushMicrotasks();
        expect(changeCalls, isEmpty);

        container.read(purityDataSourceProvider.notifier).setPurities([
          _purity(
            'US-2',
            agAvailable: true,
            agDelayMs: 140,
            gmAvailable: true,
            gmDelayMs: 160,
            cxAvailable: true,
            cxDelayMs: 150,
          ),
        ]);
        await flushMicrotasks();
        expect(changeCalls, isEmpty);

        // Finish batch probe -> triggers one unified switch per track.
        container.read(pendingPurityTestsProvider.notifier).clear();
        container.read(purityTestingGroupsProvider.notifier).stop('Main');
        await flushMicrotasks();

        expect(changeCalls, [
          const ChangeProxyParams(
            groupName: aiAntigravityGroupName,
            proxyName: 'US-2',
          ),
          const ChangeProxyParams(
            groupName: aiGeminiGroupName,
            proxyName: 'US-2',
          ),
          const ChangeProxyParams(
            groupName: aiOpenAiGroupName,
            proxyName: 'US-2',
          ),
        ]);
        verifyNever(() => core.closeConnections());
        verifyNever(() => core.resetConnections());

        final routingState = container.read(aiRoutingProvider);
        expect(routingState.antigravity.proxyName, 'US-2');
        expect(routingState.antigravity.delayMs, 140);
        expect(routingState.gemini.proxyName, 'US-2');
        expect(routingState.gemini.delayMs, 160);
        expect(routingState.openAi.proxyName, 'US-2');
        expect(routingState.openAi.delayMs, 150);

        // Next update with JP-1 only 60ms faster (<150ms) stays locked on US-2.
        changeCalls.clear();
        container.read(purityDataSourceProvider.notifier).setPurities([
          _purity(
            'JP-1',
            agAvailable: true,
            agDelayMs: 90,
            gmAvailable: true,
            gmDelayMs: 90,
            cxAvailable: true,
            cxDelayMs: 95,
          ),
        ]);
        await flushMicrotasks();
        expect(changeCalls, isEmpty);
      },
    );

    test(
      'syncs manual selection from ProxiesAction and forces re-selection on reoptimize',
      () async {
        final profile = Profile.normal().copyWith(id: 1);
        final container = ProviderContainer(
          overrides: [
            coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
            aiRoutingSettleDurationProvider.overrideWithValue(Duration.zero),
            appSettingProvider.overrideWithBuild(
              (_, _) => const AppSettingProps(aiDualTrackEnabled: true),
            ),
            currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
            profilesProvider.overrideWith(() => TestProfiles([profile])),
          ],
        );
        addTearDown(container.dispose);

        container.read(aiRoutingProvider.notifier);
        container.read(groupsProvider.notifier).value = _sampleGroups();
        container.read(purityDataSourceProvider.notifier).setPurities([
          _purity(
            'US-1',
            agAvailable: true,
            agDelayMs: 120,
            gmAvailable: true,
            gmDelayMs: 120,
            cxAvailable: true,
            cxDelayMs: 130,
          ),
          _purity(
            'JP-1',
            agAvailable: true,
            agDelayMs: 360,
            gmAvailable: true,
            gmDelayMs: 360,
            cxAvailable: true,
            cxDelayMs: 350,
          ),
        ]);
        await flushMicrotasks();
        expect(container.read(aiRoutingProvider).antigravity.proxyName, 'US-1');

        // User manually selects JP-1 in AI-Antigravity.
        changeCalls.clear();
        await container
            .read(proxiesActionProvider.notifier)
            .changeProxy(groupName: aiAntigravityGroupName, proxyName: 'JP-1');
        expect(container.read(aiRoutingProvider).antigravity.proxyName, 'JP-1');
        expect(container.read(aiRoutingProvider).antigravity.isManual, isTrue);

        // Even though US-1 is 240ms faster, auto-evaluation respects manual JP-1.
        changeCalls.clear();
        await container.read(aiRoutingProvider.notifier).evaluateAndApply();
        expect(changeCalls, isEmpty);
        expect(container.read(aiRoutingProvider).antigravity.proxyName, 'JP-1');

        // Clicking reoptimize forces selection back to optimal US-1.
        await container.read(aiRoutingProvider.notifier).reoptimize();
        expect(changeCalls, [
          const ChangeProxyParams(
            groupName: aiAntigravityGroupName,
            proxyName: 'US-1',
          ),
        ]);
        expect(container.read(aiRoutingProvider).antigravity.proxyName, 'US-1');
        expect(container.read(aiRoutingProvider).antigravity.isManual, isFalse);
      },
    );

    test(
      'reoptimize triggers AI probe on current group when no probe data exists',
      () async {
        final recordingProxies = _RecordingProxiesAction();
        final profile = Profile.normal().copyWith(
          id: 1,
          currentGroupName: 'Main',
        );
        final container = ProviderContainer(
          overrides: [
            coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
            aiRoutingSettleDurationProvider.overrideWithValue(Duration.zero),
            appSettingProvider.overrideWithBuild(
              (_, _) => const AppSettingProps(aiDualTrackEnabled: true),
            ),
            currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
            profilesProvider.overrideWith(() => TestProfiles([profile])),
            proxiesActionProvider.overrideWith(() => recordingProxies),
          ],
        );
        addTearDown(container.dispose);

        container.read(aiRoutingProvider.notifier);
        container.read(groupsProvider.notifier).value = _sampleGroups();
        await container.read(aiRoutingProvider.notifier).reoptimize();

        expect(recordingProxies.purityTestedGroups, ['Main']);
      },
    );

    test(
      'reoptimize strictly honors per-group filter, ignores name search, and never falls back when 0 match',
      () async {
        final profile = Profile.normal().copyWith(
          id: 1,
          selectedMap: {
            aiAntigravityGroupName: '🇺🇸 US-1',
            aiGeminiGroupName: '🇺🇸 US-1',
            aiOpenAiGroupName: '🇺🇸 US-1',
          },
        );
        const groups = [
          Group(
            name: aiAntigravityGroupName,
            type: GroupType.Selector,
            now: '🇺🇸 US-1',
            all: [
              Proxy(name: '🇺🇸 US-1', type: 'Trojan'),
              Proxy(name: '🇯🇵 JP-1', type: 'Trojan'),
              Proxy(name: '🇯🇵 JP-2', type: 'Trojan'),
            ],
          ),
          Group(
            name: aiGeminiGroupName,
            type: GroupType.Selector,
            now: '🇺🇸 US-1',
            all: [
              Proxy(name: '🇺🇸 US-1', type: 'Trojan'),
              Proxy(name: '🇯🇵 JP-1', type: 'Trojan'),
              Proxy(name: '🇯🇵 JP-2', type: 'Trojan'),
            ],
          ),
          Group(
            name: aiOpenAiGroupName,
            type: GroupType.Selector,
            now: '🇺🇸 US-1',
            all: [
              Proxy(name: '🇺🇸 US-1', type: 'Trojan'),
              Proxy(name: '🇯🇵 JP-1', type: 'Trojan'),
            ],
          ),
        ];
        final container = ProviderContainer(
          overrides: [
            coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
            aiRoutingSettleDurationProvider.overrideWithValue(Duration.zero),
            aiPatrolEnabledPlatformProvider.overrideWithValue(false),
            aiSwitchPopupPortProvider.overrideWithValue(
              _FakePopupPort(supported: false),
            ),
            appSettingProvider.overrideWithBuild(
              (_, _) => const AppSettingProps(aiDualTrackEnabled: true),
            ),
            currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
            profilesProvider.overrideWith(() => TestProfiles([profile])),
          ],
        );
        addTearDown(container.dispose);

        container.read(aiRoutingProvider.notifier);
        container.read(groupsProvider.notifier).value = groups;
        container.read(purityDataSourceProvider.notifier).setPurities([
          _purity(
            '🇺🇸 US-1',
            agAvailable: true,
            agDelayMs: 90,
            gmAvailable: true,
            gmDelayMs: 90,
            cxAvailable: true,
            cxDelayMs: 90,
          ),
          _purity(
            '🇯🇵 JP-1',
            agAvailable: true,
            agDelayMs: 180,
            gmAvailable: true,
            gmDelayMs: 180,
            cxAvailable: true,
            cxDelayMs: 180,
          ),
          _purity(
            '🇯🇵 JP-2',
            agAvailable: true,
            agDelayMs: 140,
            gmAvailable: true,
            gmDelayMs: 140,
          ),
        ]);
        await flushMicrotasks();

        // Restrict AI-Antigravity strictly to JP; changing filter must NOT auto-switch.
        changeCalls.clear();
        container
            .read(proxyGroupPrefsProvider.notifier)
            .toggleCountry(profile.id, aiAntigravityGroupName, 'JP');
        // Ephemeral name search must NOT restrict AI optimization.
        container
            .read(groupSearchProvider.notifier)
            .setQuery(profile.id, aiAntigravityGroupName, 'US-1');
        await flushMicrotasks();
        expect(changeCalls, isEmpty);

        // Clicking reoptimize picks fastest JP node (JP-2) despite US-1 being faster.
        await container.read(aiRoutingProvider.notifier).reoptimize();
        expect(changeCalls, [
          const ChangeProxyParams(
            groupName: aiAntigravityGroupName,
            proxyName: '🇯🇵 JP-2',
          ),
        ]);

        // Strict mode: filtering to SG (0 matches) keeps current selection untouched.
        changeCalls.clear();
        container
            .read(proxyGroupPrefsProvider.notifier)
            .clearCountries(profile.id, aiAntigravityGroupName);
        container
            .read(proxyGroupPrefsProvider.notifier)
            .toggleCountry(profile.id, aiAntigravityGroupName, 'SG');
        await container.read(aiRoutingProvider.notifier).reoptimize();
        expect(changeCalls, isEmpty);
        expect(
          container.read(aiRoutingProvider).antigravity.proxyName,
          '🇯🇵 JP-2',
        );
      },
    );

    test(
      'hasActiveAiTrackDownloadTraffic distinguishes live flow from stale dead sockets',
      () {
        const staleBefore = [
          AiConnectionSample(
            id: 'conn-1',
            chains: ['US-1', aiOpenAiGroupName],
            download: 120000,
          ),
        ];
        // Flat download counter -> stale dead socket, must NOT suppress alert.
        expect(
          hasActiveAiTrackDownloadTraffic(
            before: staleBefore,
            after: staleBefore,
            groupName: aiOpenAiGroupName,
            proxyName: 'US-1',
          ),
          isFalse,
        );
        // Existing connection receiving more bytes -> actively flowing.
        expect(
          hasActiveAiTrackDownloadTraffic(
            before: staleBefore,
            after: const [
              AiConnectionSample(
                id: 'conn-1',
                chains: ['US-1', aiOpenAiGroupName],
                download: 128000,
              ),
            ],
            groupName: aiOpenAiGroupName,
            proxyName: 'US-1',
          ),
          isTrue,
        );
        // Newly opened connection with >= 512 bytes downloaded -> actively flowing.
        expect(
          hasActiveAiTrackDownloadTraffic(
            before: const [],
            after: const [
              AiConnectionSample(
                id: 'conn-2',
                chains: ['US-1', aiOpenAiGroupName],
                download: 2048,
              ),
            ],
            groupName: aiOpenAiGroupName,
            proxyName: 'US-1',
          ),
          isTrue,
        );
        // Newly opened stuck connection with 0 bytes -> NOT flowing.
        expect(
          hasActiveAiTrackDownloadTraffic(
            before: const [],
            after: const [
              AiConnectionSample(
                id: 'conn-3',
                chains: ['US-1', aiOpenAiGroupName],
                download: 0,
              ),
            ],
            groupName: aiOpenAiGroupName,
            proxyName: 'US-1',
          ),
          isFalse,
        );
        // Traffic on a different group (Main) does not count for AI-OpenAI.
        expect(
          hasActiveAiTrackDownloadTraffic(
            before: const [],
            after: const [
              AiConnectionSample(
                id: 'conn-4',
                chains: ['US-1', 'Main'],
                download: 50000,
              ),
            ],
            groupName: aiOpenAiGroupName,
            proxyName: 'US-1',
          ),
          isFalse,
        );
      },
    );

    test(
      'patrol ignores high delay, filters transient single-shot failure via recheck, suppresses alert during live traffic, and confirms genuine outage',
      () async {
        var now = DateTime(2026, 11, 24, 12, 0);
        final popup = _FakePopupPort(supported: true, showReturns: true);
        final recordingProxies = _RecordingProxiesAction();
        var connSnapshots = <List<AiConnectionSample>>[];
        var connIndex = 0;
        final profile = Profile.normal().copyWith(
          id: 1,
          selectedMap: {
            aiAntigravityGroupName: 'US-1',
            aiGeminiGroupName: 'US-1',
            aiOpenAiGroupName: 'US-1',
          },
        );
        final container = ProviderContainer(
          overrides: [
            coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
            aiRoutingSettleDurationProvider.overrideWithValue(Duration.zero),
            aiPatrolEnabledPlatformProvider.overrideWithValue(false),
            aiPatrolRecheckDelayProvider.overrideWithValue(Duration.zero),
            aiActiveConnectionsReaderProvider.overrideWithValue(() async {
              if (connSnapshots.isEmpty) return const [];
              final idx = connIndex < connSnapshots.length
                  ? connIndex++
                  : connSnapshots.length - 1;
              return connSnapshots[idx];
            }),
            aiSwitchPopupPortProvider.overrideWithValue(popup),
            aiClockProvider.overrideWithValue(() => now),
            isStartProvider.overrideWithValue(true),
            appSettingProvider.overrideWithBuild(
              (_, _) => const AppSettingProps(aiDualTrackEnabled: true),
            ),
            currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
            profilesProvider.overrideWith(() => TestProfiles([profile])),
            proxiesActionProvider.overrideWith(() => recordingProxies),
          ],
        );
        addTearDown(container.dispose);

        container.read(aiRoutingProvider.notifier);
        container.read(groupsProvider.notifier).value = _sampleGroups(
          antigravityNow: 'US-1',
          geminiNow: 'US-1',
          openAiNow: 'US-1',
        );
        container.read(purityDataSourceProvider.notifier).setPurities([
          _purity(
            'US-1',
            agAvailable: true,
            agDelayMs: 180,
            gmAvailable: true,
            gmDelayMs: 180,
            cxAvailable: true,
            cxDelayMs: 190,
          ),
          _purity(
            'US-2',
            agAvailable: true,
            agDelayMs: 120,
            gmAvailable: true,
            gmDelayMs: 120,
            cxAvailable: true,
            cxDelayMs: 120,
          ),
        ]);
        await flushMicrotasks();

        // 1. Healthy -> Step 1 keepAlive probe only, skips Step 2, zero popup.
        await container.read(aiRoutingProvider.notifier).runPatrolTick();
        expect(recordingProxies.probedBatches, [
          ['US-1'],
        ]);
        expect(recordingProxies.probedKeepAliveFlags, [true]);
        expect(popup.shown, isEmpty);
        expect(changeCalls, isEmpty);

        // 2. High delay (768ms yellow usable) -> NO recheck, NO Step 2, NO popup.
        recordingProxies.probedBatches.clear();
        recordingProxies.probedKeepAliveFlags.clear();
        recordingProxies.onProbeBatch = (batch, {bool keepAlive = false}) {
          if (batch.contains('US-1')) {
            container.read(purityDataSourceProvider.notifier).setPurities([
              _purity(
                'US-1',
                agAvailable: true,
                agDelayMs: 620,
                gmAvailable: true,
                gmDelayMs: 620,
                cxAvailable: true,
                cxDelayMs: 768,
              ),
            ]);
          }
        };
        await container.read(aiRoutingProvider.notifier).runPatrolTick();
        expect(recordingProxies.probedBatches, [
          ['US-1'],
        ]);
        expect(popup.shown, isEmpty);

        // 3. Transient single-shot OpenAI failure -> recovers to 768ms on Step 1b recheck -> NO Step 2, NO popup.
        recordingProxies.probedBatches.clear();
        recordingProxies.probedKeepAliveFlags.clear();
        var probeCount = 0;
        recordingProxies.onProbeBatch = (batch, {bool keepAlive = false}) {
          if (batch.contains('US-1')) {
            probeCount += 1;
            container.read(purityDataSourceProvider.notifier).setPurities([
              _purity(
                'US-1',
                agAvailable: true,
                agDelayMs: 180,
                gmAvailable: true,
                gmDelayMs: 180,
                cxAvailable: probeCount > 1,
                cxDelayMs: probeCount > 1 ? 768 : null,
              ),
            ]);
          }
        };
        await container.read(aiRoutingProvider.notifier).runPatrolTick();
        expect(recordingProxies.probedBatches, [
          ['US-1'],
          ['US-1'],
        ]);
        expect(recordingProxies.probedKeepAliveFlags, [true, true]);
        expect(popup.shown, isEmpty);

        // 4. Probe fails while live Codex download traffic is flowing -> skips recheck/Step 2/popup and restores usable purity.
        recordingProxies.probedBatches.clear();
        recordingProxies.probedKeepAliveFlags.clear();
        connIndex = 0;
        connSnapshots = [
          const [
            AiConnectionSample(
              id: 'codex-1',
              chains: ['US-1', aiOpenAiGroupName],
              download: 50000,
            ),
          ],
          const [
            AiConnectionSample(
              id: 'codex-1',
              chains: ['US-1', aiOpenAiGroupName],
              download: 82000,
            ),
          ],
        ];
        recordingProxies.onProbeBatch = (batch, {bool keepAlive = false}) {
          if (batch.contains('US-1')) {
            container.read(purityDataSourceProvider.notifier).setPurities([
              _purity(
                'US-1',
                agAvailable: true,
                agDelayMs: 180,
                gmAvailable: true,
                gmDelayMs: 180,
                cxAvailable: false,
              ),
            ]);
          }
        };
        await container.read(aiRoutingProvider.notifier).runPatrolTick();
        expect(recordingProxies.probedBatches, [
          ['US-1'],
        ]);
        expect(popup.shown, isEmpty);
        final restored = purityMapForProfile(
          container.read(purityDataSourceProvider),
          1,
        )['US-1'];
        expect(restored?.isCxUsable, isTrue);

        // 5. Genuine outage (two consecutive failures + stale flat socket) -> runs strict Step 2 & pops up urgently.
        recordingProxies.probedBatches.clear();
        recordingProxies.probedKeepAliveFlags.clear();
        connIndex = 0;
        connSnapshots = [
          const [
            AiConnectionSample(
              id: 'codex-dead',
              chains: ['US-1', aiOpenAiGroupName],
              download: 82000,
            ),
          ],
        ];
        recordingProxies.onProbeBatch = (batch, {bool keepAlive = false}) {
          if (batch.contains('US-1')) {
            container.read(purityDataSourceProvider.notifier).setPurities([
              _purity(
                'US-1',
                agAvailable: true,
                agDelayMs: 180,
                gmAvailable: true,
                gmDelayMs: 180,
                cxAvailable: false,
              ),
            ]);
          }
        };
        await container.read(aiRoutingProvider.notifier).runPatrolTick();
        expect(recordingProxies.probedBatches.length, 3);
        expect(recordingProxies.probedBatches[0], ['US-1']);
        expect(recordingProxies.probedBatches[1], ['US-1']);
        expect(
          recordingProxies.probedBatches[2],
          containsAll(['US-2', 'JP-1']),
        );
        expect(recordingProxies.probedKeepAliveFlags, [true, true, false]);
        expect(popup.shown, hasLength(1));
        expect(popup.shown.single.isUrgent, isTrue);
        expect(changeCalls, isEmpty);

        // User chooses Stay -> starts 30-min cooldown; 10 min later suppressed.
        popup.respond(popup.shown.single.id, AiSwitchPopupAction.stay);
        await flushMicrotasks();
        expect(changeCalls, isEmpty);
        expect(container.read(aiRoutingProvider).pendingSuggestion, isNull);

        now = now.add(const Duration(minutes: 10));
        recordingProxies.probedBatches.clear();
        await container.read(aiRoutingProvider.notifier).runPatrolTick();
        expect(recordingProxies.probedBatches, [
          ['US-1'],
        ]);
        expect(popup.shown, hasLength(1));

        // After 30-min cooldown expires -> alerts again and hot-switches on confirm.
        now = now.add(const Duration(minutes: 25));
        recordingProxies.probedBatches.clear();
        await container.read(aiRoutingProvider.notifier).runPatrolTick();
        expect(popup.shown, hasLength(2));
        popup.respond(popup.shown.last.id, AiSwitchPopupAction.switchNode);
        await flushMicrotasks();
        expect(changeCalls, [
          const ChangeProxyParams(
            groupName: aiOpenAiGroupName,
            proxyName: 'US-2',
          ),
        ]);
        expect(container.read(aiRoutingProvider).openAi.proxyName, 'US-2');
      },
    );

    test(
      'single-shot evaluateAndApply never triggers desktop popup on unavailable node',
      () async {
        final popup = _FakePopupPort(supported: true, showReturns: true);
        final profile = Profile.normal().copyWith(
          id: 1,
          selectedMap: {
            aiAntigravityGroupName: 'US-1',
            aiGeminiGroupName: 'US-1',
            aiOpenAiGroupName: 'US-1',
          },
        );
        final container = ProviderContainer(
          overrides: [
            coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
            aiRoutingSettleDurationProvider.overrideWithValue(Duration.zero),
            aiPatrolEnabledPlatformProvider.overrideWithValue(false),
            aiSwitchPopupPortProvider.overrideWithValue(popup),
            appSettingProvider.overrideWithBuild(
              (_, _) => const AppSettingProps(aiDualTrackEnabled: true),
            ),
            currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
            profilesProvider.overrideWith(() => TestProfiles([profile])),
          ],
        );
        addTearDown(container.dispose);

        container.read(aiRoutingProvider.notifier);
        container.read(groupsProvider.notifier).value = _sampleGroups(
          antigravityNow: 'US-1',
          geminiNow: 'US-1',
          openAiNow: 'US-1',
        );
        container.read(purityDataSourceProvider.notifier).setPurities([
          _purity(
            'US-1',
            agAvailable: true,
            agDelayMs: 180,
            gmAvailable: true,
            gmDelayMs: 180,
            cxAvailable: false,
          ),
          _purity(
            'US-2',
            agAvailable: true,
            agDelayMs: 140,
            gmAvailable: true,
            gmDelayMs: 140,
            cxAvailable: true,
            cxDelayMs: 160,
          ),
        ]);
        await flushMicrotasks();

        // Must NOT fire desktop popup from unverified single-shot batch data.
        expect(popup.shown, isEmpty);
        expect(
          container.read(aiRoutingProvider).pendingSuggestion?.showInAppBanner,
          isTrue,
        );
      },
    );
  });
}
