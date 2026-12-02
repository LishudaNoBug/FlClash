import 'package:fl_clash/common/ai_probe.dart';
import 'package:fl_clash/common/ai_service_status.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/ai_live_telemetry.dart';
import 'package:fl_clash/providers/ai_routing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockCore extends Mock implements CoreHandlerInterface {}

void main() {
  setUpAll(() {
    registerFallbackValue(
      const HttpProbeParams(
        proxyName: 'P',
        url: 'https://example.com',
        timeout: 1000,
      ),
    );
  });

  group('Official vendor outage parsing', () {
    test('parseOpenAiStatusJson classifies none, minor, major, critical', () {
      expect(
        parseOpenAiStatusJson({
          'status': {
            'indicator': 'none',
            'description': 'All Systems Operational',
          },
        }).health,
        OfficialServiceHealth.operational,
      );
      expect(
        parseOpenAiStatusJson({
          'status': {'indicator': 'minor', 'description': 'Partial outage'},
        }).health,
        OfficialServiceHealth.degraded,
      );
      expect(
        parseOpenAiStatusJson({
          'status': {'indicator': 'major', 'description': 'Major API outage'},
        }).health,
        OfficialServiceHealth.outage,
      );
      expect(
        parseOpenAiStatusJson({
          'status': {'indicator': 'critical'},
        }).health,
        OfficialServiceHealth.outage,
      );
    });

    test(
      'parseGoogleCloudIncidentsJson catches active Gemini/Vertex outages and ignores closed or unrelated incidents',
      () {
        final operational = parseGoogleCloudIncidentsJson([
          {
            'end': '2026-11-25T10:00:00Z',
            'severity': 'high',
            'external_desc': 'Gemini API outage',
            'affected_products': [
              {'title': 'Vertex AI'},
            ],
          },
          {
            'end': null,
            'severity': 'high',
            'external_desc': 'Cloud Spanner issue',
            'affected_products': [
              {'title': 'Cloud Spanner'},
            ],
          },
        ]);
        expect(operational.health, OfficialServiceHealth.operational);

        final outage = parseGoogleCloudIncidentsJson([
          {
            'end': null,
            'severity': 'high',
            'status_impact': 'SERVICE_OUTAGE',
            'external_desc': 'Elevated errors on Gemini API',
            'affected_products': [
              {'title': 'Vertex AI Gemini API'},
            ],
          },
        ]);
        expect(outage.health, OfficialServiceHealth.outage);
        expect(outage.description, contains('Gemini'));

        final status = AiOfficialServiceStatus(
          openAiHealth: OfficialServiceHealth.operational,
          googleHealth: OfficialServiceHealth.outage,
          checkedAt: DateTime(2026, 11, 26),
        );
        expect(status.isOutageForTrack(AiRoutingTrack.antigravity), isTrue);
        expect(status.isOutageForTrack(AiRoutingTrack.gemini), isTrue);
        expect(status.isOutageForTrack(AiRoutingTrack.openAi), isFalse);
      },
    );
  });

  group('Forced IPv4/IPv6 dual-stack Google probe', () {
    test('detects STACK_SPLIT when IPv4 is US and IPv6 is HK', () async {
      final core = _MockCore();
      when(() => core.httpProbe(any())).thenAnswer((invocation) async {
        final p = invocation.positionalArguments.single as HttpProbeParams;
        if (p.ipVersion == 'ipv4') {
          return const HttpProbeResult(
            statusCode: 200,
            delay: 90,
            body: '...1,2,200,"USA"...',
          );
        }
        if (p.ipVersion == 'ipv6') {
          return const HttpProbeResult(
            statusCode: 200,
            delay: 85,
            body: '...1,2,200,"HKG"...',
          );
        }
        return const HttpProbeResult(error: 'failed');
      });

      final res = await runGoogleDualStackProbe(
        CoreController.scoped(core),
        'US-Dual',
      );
      expect(res.v4Region, 'US');
      expect(res.v6Region, 'HK');
      expect(res.v6Reachable, isTrue);
      expect(res.isStackSplit, isTrue);
    });

    test('marks safe when proxy has no IPv6 exit', () async {
      final core = _MockCore();
      when(() => core.httpProbe(any())).thenAnswer((invocation) async {
        final p = invocation.positionalArguments.single as HttpProbeParams;
        if (p.ipVersion == 'ipv4') {
          return const HttpProbeResult(
            statusCode: 200,
            delay: 90,
            body: '...1,2,200,"JPN"...',
          );
        }
        return const HttpProbeResult(error: 'failed');
      });

      final res = await runGoogleDualStackProbe(
        CoreController.scoped(core),
        'JP-V4Only',
      );
      expect(res.v4Region, 'JP');
      expect(res.v6Reachable, isFalse);
      expect(res.isStackSplit, isFalse);
    });
  });

  group('Sustained keep-alive probe and live OS TCP telemetry ranking', () {
    test(
      'runSustainedAiStabilityProbe splits cold handshake, pure TTFB, and reuse state',
      () async {
        final core = _MockCore();
        when(() => core.httpProbe(any())).thenAnswer((invocation) async {
          final p = invocation.positionalArguments.single as HttpProbeParams;
          expect(p.warmSamples, 4);
          expect(p.warmSampleGapMs, 1000);
          expect(p.preferHttp2, isTrue);
          return const HttpProbeResult(
            statusCode: 401,
            delay: 115,
            handshakeMs: 210,
            ttfbMs: 110,
            samples: [110, 115, 118, 120],
            sampleAttempts: 4,
            reusedSamples: 4,
            protocol: 'HTTP/2.0',
          );
        });

        final res = await runSustainedAiStabilityProbe(
          CoreController.scoped(core),
          'US-Steady',
        );
        expect(res.ok, isTrue);
        expect(res.handshakeMs, 210);
        expect(res.pureTtfbMs, 110);
        expect(res.keptAlive, isTrue);
        expect(res.isHttp2, isTrue);
        expect(res.lossPct, 0);
      },
    );

    test(
      'live OS TCP retransmission and early aborts demote a fast-looking proxy',
      () {
        final purities = {
          'Retrans-US': ProxyPurity(
            proxyName: 'Retrans-US',
            agAvailable: true,
            agDelayMs: 110,
            checkedAt: DateTime(2026, 11, 26),
          ),
          'Clean-US': ProxyPurity(
            proxyName: 'Clean-US',
            agAvailable: true,
            agDelayMs: 180,
            checkedAt: DateTime(2026, 11, 26),
          ),
        };
        const telemetry = AiTelemetrySnapshot(
          items: [
            AiNodeLiveStats(
              track: 'antigravity',
              proxyName: 'Retrans-US',
              healthyConns: 1,
              abortedConns: 2,
              hasRetrans: true,
              retransPct: 12,
              timeoutEpisodes: 2,
            ),
            AiNodeLiveStats(
              track: 'antigravity',
              proxyName: 'Clean-US',
              healthyConns: 8,
              abortedConns: 0,
              hasRetrans: true,
              retransPct: 0,
            ),
          ],
        );

        final ranked = rankAiAntigravityCandidates(
          candidateNames: ['Retrans-US', 'Clean-US'],
          purityMap: purities,
          delayMap: const {},
          liveTelemetry: telemetry,
        );
        expect(ranked.first.proxyName, 'Clean-US');
      },
    );
  });
}
