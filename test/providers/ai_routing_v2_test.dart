import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/ai_routing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Stability-aware AI candidate ranking', () {
    test('prefers steady low-jitter node over faster jittery/lossy node', () {
      final purities = {
        'Spiky-US': ProxyPurity(
          proxyName: 'Spiky-US',
          agAvailable: true,
          agDelayMs: 120,
          agJitterMs: 180,
          agLossPct: 25,
          checkedAt: DateTime(2026, 11, 26),
        ),
        'Steady-US': ProxyPurity(
          proxyName: 'Steady-US',
          agAvailable: true,
          agDelayMs: 170,
          agJitterMs: 8,
          agLossPct: 0,
          agH2Ok: true,
          checkedAt: DateTime(2026, 11, 26),
        ),
      };

      final ranked = rankAiAntigravityCandidates(
        candidateNames: ['Spiky-US', 'Steady-US'],
        purityMap: purities,
        delayMap: const {},
      );
      expect(ranked.map((e) => e.proxyName).toList(), [
        'Steady-US',
        'Spiky-US',
      ]);
    });

    test(
      'demotes WARP and broken-WS OpenAI nodes below clean native nodes',
      () {
        final purities = {
          'Warp-US': ProxyPurity(
            proxyName: 'Warp-US',
            cxAvailable: true,
            cxDelayMs: 120,
            cxRegion: 'US',
            cxWarp: true,
            checkedAt: DateTime(2026, 11, 26),
          ),
          'NoWs-US': ProxyPurity(
            proxyName: 'NoWs-US',
            cxAvailable: true,
            cxDelayMs: 130,
            cxRegion: 'US',
            cxWsOk: false,
            checkedAt: DateTime(2026, 11, 26),
          ),
          'Clean-US': ProxyPurity(
            proxyName: 'Clean-US',
            cxAvailable: true,
            cxDelayMs: 190,
            cxRegion: 'US',
            cxWarp: false,
            cxWsOk: true,
            checkedAt: DateTime(2026, 11, 26),
          ),
        };

        final ranked = rankAiOpenAiCandidates(
          candidateNames: ['Warp-US', 'NoWs-US', 'Clean-US'],
          purityMap: purities,
          delayMap: const {},
        );
        expect(ranked.first.proxyName, 'Clean-US');
      },
    );

    test(
      'assessLockedTrackHealth flags severe loss, jitter, WARP, or broken WS as degraded',
      () {
        final purities = {
          'Lossy': ProxyPurity(
            proxyName: 'Lossy',
            agAvailable: true,
            agDelayMs: 140,
            agLossPct: 33,
            checkedAt: DateTime(2026, 11, 26),
          ),
          'WarpCx': ProxyPurity(
            proxyName: 'WarpCx',
            cxAvailable: true,
            cxDelayMs: 150,
            cxRegion: 'US',
            cxWarp: true,
            checkedAt: DateTime(2026, 11, 26),
          ),
          'Healthy': ProxyPurity(
            proxyName: 'Healthy',
            agAvailable: true,
            agDelayMs: 140,
            agJitterMs: 10,
            agLossPct: 0,
            checkedAt: DateTime(2026, 11, 26),
          ),
        };

        expect(
          assessLockedTrackHealth(
            track: AiRoutingTrack.antigravity,
            proxyName: 'Lossy',
            purityMap: purities,
          ),
          AiSwitchSeverity.degraded,
        );
        expect(
          assessLockedTrackHealth(
            track: AiRoutingTrack.openAi,
            proxyName: 'WarpCx',
            purityMap: purities,
          ),
          AiSwitchSeverity.degraded,
        );
        expect(
          assessLockedTrackHealth(
            track: AiRoutingTrack.antigravity,
            proxyName: 'Healthy',
            purityMap: purities,
          ),
          isNull,
        );
      },
    );
  });

  group('AiPassiveHealthTracker', () {
    test(
      'penalizes transport failures, ignores client cancels, recovers on success, and expires stale windows',
      () {
        final tracker = AiPassiveHealthTracker();
        final t0 = DateTime(2026, 11, 26, 10, 0);

        // Client cancellations must never pollute node health.
        tracker.recordFailure(
          AiRoutingTrack.antigravity,
          'US-1',
          isClientCancel: true,
          now: t0,
        );
        expect(
          tracker.penaltyMs(AiRoutingTrack.antigravity, 'US-1', now: t0),
          0.0,
        );

        // Transport failure adds significant penalty.
        tracker.recordFailure(AiRoutingTrack.antigravity, 'US-1', now: t0);
        final afterFail = tracker.penaltyMs(
          AiRoutingTrack.antigravity,
          'US-1',
          now: t0,
        );
        expect(afterFail, greaterThan(200.0));

        // Immediate success resets consecutive failure streak and lowers penalty.
        tracker.recordSuccess(
          AiRoutingTrack.antigravity,
          'US-1',
          delayMs: 140,
          now: t0.add(const Duration(seconds: 20)),
        );
        final afterRecovery = tracker.penaltyMs(
          AiRoutingTrack.antigravity,
          'US-1',
          now: t0.add(const Duration(seconds: 20)),
        );
        expect(afterRecovery, lessThan(afterFail));

        // After staleness threshold, stale history fails open to 0 penalty.
        expect(
          tracker.penaltyMs(
            AiRoutingTrack.antigravity,
            'US-1',
            now: t0.add(const Duration(minutes: 15)),
          ),
          0.0,
        );
      },
    );
  });
}
