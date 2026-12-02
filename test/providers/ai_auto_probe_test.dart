import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingProxiesAction extends ProxiesAction {
  _RecordingProxiesAction({this.completeResult = true});

  bool completeResult;
  int probeCalls = 0;

  @override
  Future<bool> probeCurrentProfileAiGateways({bool forceRefresh = true}) async {
    probeCalls++;
    return completeResult;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('AiAutoProbeState serializes, restores, and clamps interval', () {
    final checkedAt = DateTime.fromMillisecondsSinceEpoch(1700000000000);
    final original = AiAutoProbeState(
      enabled: true,
      intervalMinutes: 45,
      lastCheckedByProfile: {1: checkedAt},
      isProbing: true,
    );

    final restored = AiAutoProbeState.fromJson(original.toJson());
    expect(restored.enabled, isTrue);
    expect(restored.intervalMinutes, 45);
    expect(restored.lastCheckedFor(1), checkedAt);
    expect(restored.isProbing, isFalse);

    final low = AiAutoProbeState.fromJson(const {'intervalMinutes': 1});
    expect(low.intervalMinutes, aiAutoProbeMinIntervalMinutes);

    final high = AiAutoProbeState.fromJson(const {'intervalMinutes': 9999});
    expect(high.intervalMinutes, aiAutoProbeMaxIntervalMinutes);
  });

  testWidgets('runs immediately when enabled overdue and repeats on interval', (
    tester,
  ) async {
    var now = DateTime(2026, 11, 25, 12, 0);
    final recording = _RecordingProxiesAction();
    const groups = [
      Group(
        name: 'Main',
        type: GroupType.Selector,
        all: [Proxy(name: 'JP-01', type: 'Vless')],
      ),
    ];
    final container = ProviderContainer(
      overrides: [
        aiClockProvider.overrideWithValue(() => now),
        aiAutoProbeOverdueSettleProvider.overrideWithValue(Duration.zero),
        proxiesActionProvider.overrideWith(() => recording),
        coreStatusProvider.overrideWithBuild((_, _) => CoreStatus.connected),
        currentProfileIdProvider.overrideWithBuild((_, _) => 1),
        groupsProvider.overrideWithBuild((_, _) => groups),
      ],
    );
    addTearDown(container.dispose);

    container
        .read(aiAutoProbeProvider.notifier)
        .setIntervalMinutes(15, enabled: true);
    await tester.pump(Duration.zero);

    expect(recording.probeCalls, 1);
    expect(container.read(aiAutoProbeProvider).lastCheckedFor(1), now);

    now = now.add(const Duration(minutes: 10));
    await tester.pump(const Duration(minutes: 10));
    expect(recording.probeCalls, 1);

    now = now.add(const Duration(minutes: 5));
    await tester.pump(const Duration(minutes: 5));
    expect(recording.probeCalls, 2);
    expect(container.read(aiAutoProbeProvider).lastCheckedFor(1), now);
  });

  testWidgets(
    'respects remaining time when switching profiles and cancels when disabled',
    (tester) async {
      var now = DateTime(2026, 11, 25, 12, 0);
      final recording = _RecordingProxiesAction();
      const groups = [
        Group(
          name: 'Main',
          type: GroupType.Selector,
          all: [Proxy(name: 'JP-01', type: 'Vless')],
        ),
      ];
      final container = ProviderContainer(
        overrides: [
          aiClockProvider.overrideWithValue(() => now),
          aiAutoProbeOverdueSettleProvider.overrideWithValue(
            const Duration(seconds: 2),
          ),
          proxiesActionProvider.overrideWith(() => recording),
          coreStatusProvider.overrideWithBuild((_, _) => CoreStatus.connected),
          currentProfileIdProvider.overrideWithBuild((_, _) => 1),
          groupsProvider.overrideWithBuild((_, _) => groups),
        ],
      );
      addTearDown(container.dispose);

      container
          .read(aiAutoProbeProvider.notifier)
          .seed(
            AiAutoProbeState(
              enabled: true,
              intervalMinutes: 30,
              lastCheckedByProfile: {
                1: now.subtract(const Duration(minutes: 5)),
                2: now.subtract(const Duration(minutes: 40)),
              },
            ),
          );
      await tester.pump(const Duration(seconds: 5));
      expect(recording.probeCalls, 0);

      // Switching to overdue profile 2 triggers after settle delay.
      container.read(currentProfileIdProvider.notifier).value = 2;
      now = now.add(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      expect(recording.probeCalls, 1);
      expect(container.read(aiAutoProbeProvider).lastCheckedFor(2), now);

      // Disabling cancels future scheduled probes.
      container.read(aiAutoProbeProvider.notifier).setEnabled(false);
      now = now.add(const Duration(minutes: 60));
      await tester.pump(const Duration(minutes: 60));
      expect(recording.probeCalls, 1);
    },
  );

  test('does not record lastCheckedAt when probe is cancelled', () async {
    final now = DateTime(2026, 11, 25, 12, 0);
    final recording = _RecordingProxiesAction(completeResult: false);
    const groups = [
      Group(
        name: 'Main',
        type: GroupType.Selector,
        all: [Proxy(name: 'JP-01', type: 'Vless')],
      ),
    ];
    final container = ProviderContainer(
      overrides: [
        aiClockProvider.overrideWithValue(() => now),
        proxiesActionProvider.overrideWith(() => recording),
        coreStatusProvider.overrideWithBuild((_, _) => CoreStatus.connected),
        currentProfileIdProvider.overrideWithBuild((_, _) => 1),
        groupsProvider.overrideWithBuild((_, _) => groups),
      ],
    );
    addTearDown(container.dispose);

    await container.read(aiAutoProbeProvider.notifier).runNow();
    expect(recording.probeCalls, 1);
    expect(container.read(aiAutoProbeProvider).lastCheckedFor(1), isNull);
  });

  test(
    'activeProfileAiLastCheckedAtProvider falls back to cached purity data',
    () {
      final dbTime = DateTime(2026, 11, 25, 11, 50);
      final recordedTime = DateTime(2026, 11, 25, 11, 58);
      final container = ProviderContainer(
        overrides: [currentProfileIdProvider.overrideWithBuild((_, _) => 7)],
      );
      addTearDown(container.dispose);

      expect(container.read(activeProfileAiLastCheckedAtProvider), isNull);

      container
          .read(purityDataSourceProvider.notifier)
          .setPurity(
            ProxyPurity(
              profileId: 7,
              proxyName: 'US-01',
              agAvailable: true,
              agDelayMs: 180,
              checkedAt: dbTime,
            ),
          );
      expect(container.read(activeProfileAiLastCheckedAtProvider), dbTime);

      container
          .read(aiAutoProbeProvider.notifier)
          .recordChecked(7, at: recordedTime);
      expect(
        container.read(activeProfileAiLastCheckedAtProvider),
        recordedTime,
      );

      container.read(aiAutoProbeProvider.notifier).removeProfile(7);
      expect(container.read(activeProfileAiLastCheckedAtProvider), dbTime);
    },
  );
}
