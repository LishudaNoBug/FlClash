import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/desktop/model.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/core/method.dart';
import 'package:fl_clash/core/spill.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAutoSelectCore extends CoreHandlerInterface {
  _FakeAutoSelectCore({required this.onDelay, required this.onSpeedTest});

  final Future<Map<String, Object?>> Function(Map<String, Object?> args)
  onDelay;
  final Future<Map<String, Object?>> Function(Map<String, Object?> args)
  onSpeedTest;
  final List<String> cancelledTestIds = [];

  @override
  Future<CoreLifecycleResult> start() async => const CoreLifecycleResult(
    revision: 1,
    outcome: CoreLifecycleOutcome.applied,
  );

  @override
  Future<CoreLifecycleResult> restart() => start();

  @override
  Future<CoreLifecycleResult> stop() => start();

  @override
  Future<CoreLifecycleResult> close() => start();

  @override
  Future<Object?> invokeMethod({
    required CoreMethod method,
    Object? arguments,
    Duration? timeout,
    CoreResultModel? model,
  }) async {
    final result = switch (method) {
      CoreMethod.proxyTestDelay => await onDelay(
        Map<String, Object?>.from(arguments! as Map),
      ),
      CoreMethod.probeSpeedTest => await onSpeedTest(
        Map<String, Object?>.from(arguments! as Map),
      ),
      CoreMethod.probeCancelSpeedTest => () {
        final args = arguments is Map ? arguments : const {};
        cancelledTestIds.add((args['test-id'] as String?) ?? '');
        return null;
      }(),
      _ => null,
    };
    return model == null ? result : model(result);
  }
}

class _SwitchCall {
  const _SwitchCall({
    required this.groupName,
    required this.proxyName,
    required this.isManual,
    required this.closeConnectionsOverride,
  });

  final String groupName;
  final String proxyName;
  final bool isManual;
  final bool? closeConnectionsOverride;
}

class _RecordingProxiesAction extends ProxiesAction {
  final List<_SwitchCall> switches = [];
  final List<Delay> recordedDelays = [];

  @override
  void setDelay(Delay delay) {
    recordedDelays.add(delay);
  }

  @override
  Future<void> changeProxy({
    required String groupName,
    required String proxyName,
    bool isManual = true,
    bool? closeConnectionsOverride,
  }) async {
    switches.add(
      _SwitchCall(
        groupName: groupName,
        proxyName: proxyName,
        isManual: isManual,
        closeConnectionsOverride: closeConnectionsOverride,
      ),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await preferences.rebind();
  });

  group('Delay sampling & scoring math', () {
    test('drops min and max outliers from 4 samples and computes stats', () {
      final summary = summarizeDelaySamples('US-01', [420, 120, 130, 60]);
      expect(summary.isUsable, isTrue);
      expect(summary.trimmedMeanMs, 125.0);
      expect(summary.lossRate, 0.0);
      expect(summary.jitterMs, 360.0);

      final partial = summarizeDelaySamples('US-02', [-1, 150, 180, 140]);
      expect(partial.isUsable, isTrue);
      expect(partial.trimmedMeanMs, 150.0);
      expect(partial.lossRate, closeTo(0.25, 0.0001));

      final dead = summarizeDelaySamples('US-03', [-1, -1]);
      expect(dead.isUsable, isFalse);
      expect(dead.trimmedMeanMs, isNull);
      expect(dead.lossRate, 1.0);
    });

    test(
      'selectStage2Candidates picks top N by cost and retains incumbent',
      () {
        final summaries = [
          summarizeDelaySamples('Fast-1', [90, 95, 92, 94]),
          summarizeDelaySamples('Fast-2', [110, 115, 112, 114]),
          summarizeDelaySamples('Lossy', [80, -1, -1, 85]),
          summarizeDelaySamples('Current', [240, 245, 242, 244]),
          summarizeDelaySamples('Dead', [-1, -1]),
        ];
        final picked = selectStage2Candidates(
          summaries: summaries,
          topN: 2,
          currentProxyName: 'Current',
        );
        expect(picked, ['Fast-1', 'Fast-2', 'Current']);
      },
    );

    test(
      'low-latency preference favors snappy balanced node over high-latency giant',
      () {
        final now = DateTime(2026, 12, 2, 10, 0);
        const config = AutoSelectGroupConfig(
          preference: AutoSelectPreference.lowLatency,
          testUpload: true,
        );
        final snappy = scoreCandidate(
          delay: summarizeDelaySamples('Snappy', [115, 120, 118, 125]),
          speed: SpeedTestResult(
            proxyName: 'Snappy',
            url: defaultSpeedTestUrl,
            downloadBps: 15 * 1024 * 1024,
            uploadBps: 5 * 1024 * 1024,
            ttfbMs: 130,
            testedAt: now,
          ),
          config: config,
          now: now,
        );
        final highLatency = scoreCandidate(
          delay: summarizeDelaySamples('HighLat', [640, 660, 650, 655]),
          speed: SpeedTestResult(
            proxyName: 'HighLat',
            url: defaultSpeedTestUrl,
            downloadBps: 80 * 1024 * 1024,
            uploadBps: 20 * 1024 * 1024,
            ttfbMs: 700,
            testedAt: now,
          ),
          config: config,
          now: now,
        );
        expect(snappy.totalScore, greaterThan(highLatency.totalScore + 15));
      },
    );

    test(
      'upload speed breaks ties when latency and download are identical',
      () {
        final now = DateTime(2026, 12, 2, 10, 0);
        const config = AutoSelectGroupConfig(testUpload: true);
        final slowUp = scoreCandidate(
          delay: summarizeDelaySamples('SlowUp', [130, 130, 130, 130]),
          speed: SpeedTestResult(
            proxyName: 'SlowUp',
            url: defaultSpeedTestUrl,
            downloadBps: 10 * 1024 * 1024,
            uploadBps: 300 * 1024,
            ttfbMs: 135,
            testedAt: now,
          ),
          config: config,
          now: now,
        );
        final fastUp = scoreCandidate(
          delay: summarizeDelaySamples('FastUp', [130, 130, 130, 130]),
          speed: SpeedTestResult(
            proxyName: 'FastUp',
            url: defaultSpeedTestUrl,
            downloadBps: 10 * 1024 * 1024,
            uploadBps: 8 * 1024 * 1024,
            ttfbMs: 135,
            testedAt: now,
          ),
          config: config,
          now: now,
        );
        expect(fastUp.totalScore, greaterThan(slowUp.totalScore + 6));
      },
    );

    test(
      'decideAutoSelect enforces hysteresis margin, smooth switch, and dead failover',
      () {
        const config = AutoSelectGroupConfig(switchScoreMargin: 12);
        const currentOk = AutoSelectCandidateScore(
          proxyName: 'A',
          eligible: true,
          totalScore: 80,
          rawScore: 80,
          latencyScore: 80,
          downloadScore: 80,
          uploadScore: 80,
          stabilityScore: 80,
          effectiveDelayMs: 150,
          downloadBps: 10 * 1024 * 1024,
          uploadBps: 4 * 1024 * 1024,
        );
        const slightlyBetter = AutoSelectCandidateScore(
          proxyName: 'B',
          eligible: true,
          totalScore: 86,
          rawScore: 86,
          latencyScore: 86,
          downloadScore: 86,
          uploadScore: 86,
          stabilityScore: 86,
          effectiveDelayMs: 130,
          downloadBps: 12 * 1024 * 1024,
          uploadBps: 5 * 1024 * 1024,
        );
        const muchBetter = AutoSelectCandidateScore(
          proxyName: 'C',
          eligible: true,
          totalScore: 95,
          rawScore: 95,
          latencyScore: 95,
          downloadScore: 95,
          uploadScore: 95,
          stabilityScore: 95,
          effectiveDelayMs: 90,
          downloadBps: 20 * 1024 * 1024,
          uploadBps: 8 * 1024 * 1024,
        );

        final kept = decideAutoSelect(
          scores: const [currentOk, slightlyBetter],
          currentProxyName: 'A',
          config: config,
          manualCooldownActive: false,
        );
        expect(kept.shouldSwitch, isFalse);
        expect(kept.outcome, AutoSelectRunOutcome.keptCurrent);

        final switched = decideAutoSelect(
          scores: const [currentOk, muchBetter],
          currentProxyName: 'A',
          config: config,
          manualCooldownActive: false,
        );
        expect(switched.shouldSwitch, isTrue);
        expect(switched.targetProxyName, 'C');
        expect(switched.outcome, AutoSelectRunOutcome.switched);
        expect(switched.closeExistingConnections, isFalse);

        final blockedByCooldown = decideAutoSelect(
          scores: const [currentOk, muchBetter],
          currentProxyName: 'A',
          config: config,
          manualCooldownActive: true,
        );
        expect(blockedByCooldown.shouldSwitch, isFalse);
        expect(
          blockedByCooldown.outcome,
          AutoSelectRunOutcome.skippedManualCooldown,
        );

        const deadCurrent = AutoSelectCandidateScore(
          proxyName: 'A',
          eligible: false,
          totalScore: 0,
          rawScore: 0,
          latencyScore: 0,
          downloadScore: 0,
          uploadScore: 0,
          stabilityScore: 0,
          effectiveDelayMs: 0,
          downloadBps: 0,
          uploadBps: 0,
          disqualifyReason: 'speed_failed',
        );
        final failover = decideAutoSelect(
          scores: const [deadCurrent, slightlyBetter],
          currentProxyName: 'A',
          config: config,
          manualCooldownActive: true,
        );
        expect(failover.shouldSwitch, isTrue);
        expect(failover.targetProxyName, 'B');
        expect(
          failover.outcome,
          AutoSelectRunOutcome.currentUnavailableSwitched,
        );
        expect(failover.closeExistingConnections, isTrue);
      },
    );

    test('idle window and mid-test traffic yield behave accurately', () {
      final lowSamples = List.generate(
        20,
        (_) => const Traffic(up: 10 * 1024, down: 20 * 1024),
      );
      expect(
        isTrafficWindowIdle(
          lowSamples,
          thresholdBytesPerSec: 100 * 1024,
          windowSeconds: 20,
        ),
        isTrue,
      );

      final shortSamples = lowSamples.sublist(0, 10);
      expect(
        isTrafficWindowIdle(
          shortSamples,
          thresholdBytesPerSec: 100 * 1024,
          windowSeconds: 20,
        ),
        isFalse,
      );

      final spiky = [
        ...lowSamples.sublist(0, 19),
        const Traffic(up: 0, down: 250 * 1024),
      ];
      expect(
        isTrafficWindowIdle(
          spiky,
          thresholdBytesPerSec: 100 * 1024,
          windowSeconds: 20,
        ),
        isFalse,
      );

      // Single moderate spike does not yield; 2 consecutive ticks or 2x burst yields.
      expect(
        shouldYieldForTraffic(const [
          Traffic(up: 10 * 1024, down: 10 * 1024),
          Traffic(up: 0, down: 180 * 1024),
        ], idleThresholdBytesPerSec: 100 * 1024),
        isFalse,
      );
      expect(
        shouldYieldForTraffic(const [
          Traffic(up: 0, down: 180 * 1024),
          Traffic(up: 0, down: 190 * 1024),
        ], idleThresholdBytesPerSec: 100 * 1024),
        isTrue,
      );
      expect(
        shouldYieldForTraffic(const [
          Traffic(up: 0, down: 5 * 1024),
          Traffic(up: 0, down: 400 * 1024),
        ], idleThresholdBytesPerSec: 100 * 1024),
        isTrue,
      );
    });
  });

  group('ProxyAutoSelectController integration', () {
    test('persists and restores AutoSelectState with clamping', () {
      final ts = DateTime(2026, 12, 2, 12, 0);
      final original = AutoSelectState(
        configs: {
          autoSelectGroupKey(1, 'Relay'): AutoSelectGroupConfig(
            enabled: true,
            intervalMinutes: 120,
            preference: AutoSelectPreference.balanced,
            sizeMb: 5,
            testUpload: true,
            topCandidates: 8,
            idleThresholdKbps: 300,
            lastRunAt: ts,
          ),
        },
        histories: {
          autoSelectGroupKey(1, 'Relay'): [
            AutoSelectHistoryEntry(
              timestamp: ts,
              outcome: AutoSelectRunOutcome.switched,
              fromProxy: 'A',
              toProxy: 'B',
              fromScore: 70,
              toScore: 91,
              toDelayMs: 120,
              toDownloadBps: 15 * 1024 * 1024,
              toUploadBps: 6 * 1024 * 1024,
              screenedCount: 10,
              speedTestedCount: 6,
            ),
          ],
        },
      );
      final restored = AutoSelectState.fromPersistedJson(
        original.toPersistedJson(),
      );
      expect(restored.configFor(1, 'Relay'), original.configFor(1, 'Relay'));
      expect(restored.historyFor(1, 'Relay'), original.historyFor(1, 'Relay'));
    });

    test(
      'runs 4-sample delay screening with early exit, serial bidirectional speed test, and smooth switch',
      () async {
        final now = DateTime(2026, 12, 2, 14, 0);
        final delayAttempts = <String, int>{};
        final speedArgs = <Map<String, Object?>>[];
        final recording = _RecordingProxiesAction();

        final fakeCore = _FakeAutoSelectCore(
          onDelay: (args) async {
            final name = args['proxy-name']! as String;
            final count = (delayAttempts[name] ?? 0) + 1;
            delayAttempts[name] = count;
            final val = switch (name) {
              'Dead' => -1,
              'Old' => 380,
              'Fast' => switch (count) {
                1 => 420,
                2 => 100,
                3 => 110,
                _ => 60,
              },
              _ => 220,
            };
            return {'name': name, 'url': args['test-url'], 'value': val};
          },
          onSpeedTest: (args) async {
            speedArgs.add(args);
            final name = args['proxy-name']! as String;
            if (name == 'Fast') {
              return {
                'proxy-name': name,
                'url': args['url'],
                'download-bps': 20 * 1024 * 1024,
                'upload-bps': 8 * 1024 * 1024,
                'ttfb-ms': 110,
              };
            }
            return {
              'proxy-name': name,
              'url': args['url'],
              'download-bps': 2 * 1024 * 1024,
              'upload-bps': 512 * 1024,
              'ttfb-ms': 400,
            };
          },
        );

        const profile = Profile(
          id: 1,
          selectedMap: {'Relay': 'Old'},
          autoUpdateDuration: Duration(days: 1),
        );
        const groups = [
          Group(
            name: 'Relay',
            type: GroupType.Fallback,
            now: 'Old',
            all: [
              Proxy(name: 'Old', type: 'Vless'),
              Proxy(name: 'Fast', type: 'Vless'),
              Proxy(name: 'Dead', type: 'Vless'),
            ],
          ),
        ];

        final container = ProviderContainer(
          overrides: [
            coreHandlerProvider.overrideWithValue(
              CoreController.scoped(fakeCore),
            ),
            autoSelectClockProvider.overrideWithValue(() => now),
            autoSelectSettleDurationProvider.overrideWithValue(Duration.zero),
            autoSelectDelaySampleSpacingProvider.overrideWithValue(
              Duration.zero,
            ),
            autoSelectIsAndroidProvider.overrideWithValue(false),
            proxiesActionProvider.overrideWith(() => recording),
            coreStatusProvider.overrideWithBuild(
              (_, _) => CoreStatus.connected,
            ),
            currentProfileIdProvider.overrideWithBuild((_, _) => 1),
            profilesProvider.overrideWithBuild((_, _) => [profile]),
            groupsProvider.overrideWithBuild((_, _) => groups),
          ],
        );
        addTearDown(container.dispose);

        await container
            .read(proxyAutoSelectProvider.notifier)
            .runNow(profileId: 1, groupName: 'Relay', bypassIdleCheck: true);

        // Dead exits early after 2 timeouts; live nodes take 4 samples.
        expect(delayAttempts['Dead'], 2);
        expect(delayAttempts['Fast'], 4);
        expect(delayAttempts['Old'], 4);

        // Speed test tested Fast & Old with default 3MB download + 3MB upload.
        expect(speedArgs.map((a) => a['proxy-name']).toSet(), {'Fast', 'Old'});
        for (final args in speedArgs) {
          expect(args['download-bytes'], 3 * 1024 * 1024);
          expect(args['upload-bytes'], 3 * 1024 * 1024);
        }

        // Smooth switch to Fast without forcibly closing existing connections.
        expect(recording.switches, hasLength(1));
        expect(recording.switches.single.proxyName, 'Fast');
        expect(recording.switches.single.isManual, isFalse);
        expect(recording.switches.single.closeConnectionsOverride, isFalse);

        // Speed badges were also written back to proxySpeedTestProvider.
        expect(
          container
              .read(proxySpeedTestProvider)
              .resultFor(1, 'Fast')
              ?.hasUpload,
          isTrue,
        );
        final history = container
            .read(proxyAutoSelectProvider)
            .historyFor(1, 'Relay');
        expect(history, hasLength(1));
        expect(history.single.outcome, AutoSelectRunOutcome.switched);
        expect(history.single.toProxy, 'Fast');
      },
    );

    test(
      'waits while busy, runs when idle window clears, and yields mid-test on traffic surge',
      () async {
        final now = DateTime(2026, 12, 2, 15, 0);
        final secondNodeGate = Completer<void>();
        final testedOrder = <String>[];
        final recording = _RecordingProxiesAction();

        final fakeCore = _FakeAutoSelectCore(
          onDelay: (args) async {
            final name = args['proxy-name']! as String;
            return {
              'name': name,
              'url': args['test-url'],
              'value': name == 'A' ? 100 : 120,
            };
          },
          onSpeedTest: (args) async {
            final name = args['proxy-name']! as String;
            testedOrder.add(name);
            if (name == 'B' && !secondNodeGate.isCompleted) {
              await secondNodeGate.future;
              return {
                'proxy-name': name,
                'url': args['url'],
                'error': 'cancelled',
              };
            }
            return {
              'proxy-name': name,
              'url': args['url'],
              'download-bps': name == 'A' ? 18 * 1024 * 1024 : 10 * 1024 * 1024,
              'upload-bps': 6 * 1024 * 1024,
              'ttfb-ms': 110,
            };
          },
        );

        const profile = Profile(
          id: 1,
          selectedMap: {'Relay': 'B'},
          autoUpdateDuration: Duration(days: 1),
        );
        const groups = [
          Group(
            name: 'Relay',
            type: GroupType.Selector,
            now: 'B',
            all: [
              Proxy(name: 'A', type: 'Vless'),
              Proxy(name: 'B', type: 'Vless'),
            ],
          ),
        ];

        final container = ProviderContainer(
          overrides: [
            coreHandlerProvider.overrideWithValue(
              CoreController.scoped(fakeCore),
            ),
            autoSelectClockProvider.overrideWithValue(() => now),
            autoSelectSettleDurationProvider.overrideWithValue(Duration.zero),
            autoSelectDelaySampleSpacingProvider.overrideWithValue(
              Duration.zero,
            ),
            autoSelectIsAndroidProvider.overrideWithValue(false),
            proxiesActionProvider.overrideWith(() => recording),
            coreStatusProvider.overrideWithBuild(
              (_, _) => CoreStatus.connected,
            ),
            currentProfileIdProvider.overrideWithBuild((_, _) => 1),
            profilesProvider.overrideWithBuild((_, _) => [profile]),
            groupsProvider.overrideWithBuild((_, _) => groups),
          ],
        );
        addTearDown(container.dispose);

        final notifier = container.read(proxyAutoSelectProvider.notifier);
        notifier.updateGroupConfig(
          1,
          'Relay',
          const AutoSelectGroupConfig(
            enabled: true,
            idleThresholdKbps: 100,
            idleWindowSeconds: 5,
          ),
        );

        // Allow Timer(Duration.zero) to mark group as waitingIdle.
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(
          container.read(proxyAutoSelectProvider).runtimeFor(1, 'Relay').phase,
          AutoSelectPhase.waitingIdle,
        );
        expect(testedOrder, isEmpty);

        // Feed busy traffic -> must remain waitingIdle.
        final trafficNotifier = container.read(trafficsProvider.notifier);
        for (var i = 0; i < 5; i++) {
          trafficNotifier.addTraffic(const Traffic(up: 0, down: 300 * 1024));
        }
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(testedOrder, isEmpty);

        // Feed 5 consecutive idle seconds -> starts running!
        for (var i = 0; i < 5; i++) {
          trafficNotifier.addTraffic(const Traffic(up: 0, down: 10 * 1024));
        }
        await Future<void>.delayed(const Duration(milliseconds: 50));

        // Node A finished, Node B is currently blocked in speedtest.
        expect(testedOrder, ['A', 'B']);

        // User traffic suddenly bursts -> controller yields & cancels Node B!
        trafficNotifier.addTraffic(const Traffic(up: 0, down: 500 * 1024));
        secondNodeGate.complete();
        await Future<void>.delayed(const Duration(milliseconds: 50));

        expect(fakeCore.cancelledTestIds, isNotEmpty);
        expect(
          container.read(proxyAutoSelectProvider).runtimeFor(1, 'Relay').phase,
          AutoSelectPhase.yielded,
        );

        // Network returns to idle (5 quiet ticks) -> resumes ONLY Node B!
        for (var i = 0; i < 5; i++) {
          trafficNotifier.addTraffic(const Traffic(up: 0, down: 5 * 1024));
        }
        await Future<void>.delayed(const Duration(milliseconds: 60));

        // A was not re-tested; only B resumed from checkpoint!
        expect(testedOrder, ['A', 'B', 'B']);
        expect(
          container.read(proxyAutoSelectProvider).runtimeFor(1, 'Relay').phase,
          AutoSelectPhase.idle,
        );
      },
    );
  });
}
