import 'package:fl_clash/common/ai_probe.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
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

  group('normalizeIsoRegion', () {
    test('normalizes alpha-3 and alpha-2 country codes', () {
      expect(normalizeIsoRegion('USA'), 'US');
      expect(normalizeIsoRegion('SGP'), 'SG');
      expect(normalizeIsoRegion('JPN'), 'JP');
      expect(normalizeIsoRegion('TWN'), 'TW');
      expect(normalizeIsoRegion('CHN'), 'CN');
      expect(normalizeIsoRegion('HKG'), 'HK');
      expect(normalizeIsoRegion('MAC'), 'MO');
      expect(normalizeIsoRegion('RUS'), 'RU');
      expect(normalizeIsoRegion('uk'), 'GB');
      expect(normalizeIsoRegion('us'), 'US');
      expect(normalizeIsoRegion('???'), isNull);
    });
  });

  group('evaluateAntigravityProbe', () {
    test('accepts only 200, 401, 404 and rejects 403 and 429', () {
      for (final code in [200, 401, 404]) {
        final eval = evaluateAntigravityProbe(
          HttpProbeResult(statusCode: code, delay: 110),
        );
        expect(eval.available, isTrue, reason: 'status $code should pass');
        expect(eval.delayMs, 110);
      }

      for (final code in [302, 403, 429, 500]) {
        final eval = evaluateAntigravityProbe(
          HttpProbeResult(statusCode: code, delay: 90),
        );
        expect(eval.available, isFalse, reason: 'status $code must fail');
      }
    });

    test('rejects Google /sorry/ redirect or unusual traffic body', () {
      final redirected = evaluateAntigravityProbe(
        const HttpProbeResult(
          statusCode: 401,
          delay: 100,
          location: 'https://www.google.com/sorry/index',
        ),
      );
      expect(redirected.available, isFalse);
      expect(redirected.sorryTriggered, isTrue);
    });
  });

  group('evaluateOpenAi probes', () {
    test('parses trace loc and ip and blocks restricted regions', () {
      final us = evaluateOpenAiTraceProbe(
        const HttpProbeResult(
          statusCode: 200,
          delay: 45,
          body: 'fl=1\nip=198.51.100.12\nloc=US\n',
        ),
      );
      expect(us.ok, isTrue);
      expect(us.regionAllowed, isTrue);
      expect(us.region, 'US');
      expect(us.exitIp, '198.51.100.12');

      final hk = evaluateOpenAiTraceProbe(
        const HttpProbeResult(
          statusCode: 200,
          delay: 25,
          body: 'ip=203.0.113.5\nloc=HK\n',
        ),
      );
      expect(hk.ok, isTrue);
      expect(hk.regionAllowed, isFalse);
      expect(hk.region, 'HK');
    });

    test('models endpoint accepts 401 and rejects 403 unsupported_country', () {
      expect(
        evaluateOpenAiModelsProbe(
          const HttpProbeResult(statusCode: 401, delay: 180, body: '{}'),
        ).available,
        isTrue,
      );
      expect(
        evaluateOpenAiModelsProbe(
          const HttpProbeResult(
            statusCode: 403,
            delay: 150,
            body: '{"error":{"code":"unsupported_country_region_territory"}}',
          ),
        ).available,
        isFalse,
      );
    });

    test('ios server_status endpoint requires 200 without block markers', () {
      expect(
        evaluateOpenAiIosStatusProbe(
          const HttpProbeResult(
            statusCode: 200,
            delay: 200,
            body: '{"status":"normal"}',
          ),
        ).available,
        isTrue,
      );
      expect(
        evaluateOpenAiIosStatusProbe(
          const HttpProbeResult(
            statusCode: 200,
            delay: 200,
            body: 'You may be connected to a disallowed ISP',
          ),
        ).available,
        isFalse,
      );
      expect(
        evaluateOpenAiIosStatusProbe(
          const HttpProbeResult(statusCode: 403, delay: 100),
        ).available,
        isFalse,
      );
    });
  });

  group('evaluateGeminiProbe', () {
    test('maps alpha-3 region marker and blocks restricted HKG/CHN', () {
      final us = evaluateGeminiProbe(
        const HttpProbeResult(
          statusCode: 200,
          delay: 175,
          url: 'https://gemini.google.com/app',
          body: '...foo,2,1,200,"USA"bar...',
        ),
      );
      expect(us.available, isTrue);
      expect(us.region, 'US');
      expect(us.delayMs, 175);

      final hk = evaluateGeminiProbe(
        const HttpProbeResult(
          statusCode: 200,
          delay: 60,
          url: 'https://gemini.google.com/app',
          body: '...foo,2,1,200,"HKG"bar...',
        ),
      );
      expect(hk.available, isFalse);
      expect(hk.region, 'HK');

      final faq = evaluateGeminiProbe(
        const HttpProbeResult(
          statusCode: 200,
          delay: 90,
          url: 'https://gemini.google.com/faq',
          body: '<html></html>',
        ),
      );
      expect(faq.available, isFalse);
    });
  });

  group('two-stage funnel integration', () {
    test(
      'prunes nodes slower than 1500ms in Stage 1, passes <=1500ms nodes, enables warm probing, and averages origin RTT for CX',
      () async {
        final core = _MockCore();
        final captured = <HttpProbeParams>[];
        when(() => core.httpProbe(any())).thenAnswer((invocation) async {
          final p = invocation.positionalArguments.single as HttpProbeParams;
          captured.add(p);
          if (p.url == antigravityProbeUrl) {
            final delay = switch (p.proxyName) {
              'slow' => 1650,
              'medium' => 1350,
              _ => 120,
            };
            return HttpProbeResult(statusCode: 401, delay: delay);
          }
          if (p.url == openAiTraceProbeUrl) {
            final delay = switch (p.proxyName) {
              'slow' => 1600,
              'medium' => 1400,
              _ => 35,
            };
            return HttpProbeResult(
              statusCode: 200,
              delay: delay,
              body: 'ip=198.51.100.77\nloc=US\n',
            );
          }
          if (p.url == geminiProbeUrl) {
            return const HttpProbeResult(
              statusCode: 200,
              delay: 160,
              url: 'https://gemini.google.com/app',
              body: ',2,1,200,"USA"',
            );
          }
          if (p.url == openAiModelsProbeUrl) {
            return const HttpProbeResult(statusCode: 401, delay: 200);
          }
          if (p.url == openAiIosStatusProbeUrl) {
            return const HttpProbeResult(
              statusCode: 200,
              delay: 240,
              body: '{"status":"normal"}',
            );
          }
          return const HttpProbeResult(error: 'failed');
        });

        final controller = CoreController.scoped(core);

        final slowFast = await runAiFastStage(controller, 'slow');
        expect(slowFast.passedFastFunnel, isFalse);

        final mediumFast = await runAiFastStage(controller, 'medium');
        expect(mediumFast.passedFastFunnel, isTrue);

        final fastFast = await runAiFastStage(controller, 'fast');
        expect(fastFast.passedFastFunnel, isTrue);

        final verified = await runAiVerifyStage(controller, 'fast', fastFast);
        expect(verified.agAvailable, isTrue);
        expect(verified.agDelayMs, 120);
        expect(verified.gmAvailable, isTrue);
        expect(verified.gmDelayMs, 160);
        expect(verified.gmRegion, 'US');
        expect(verified.cxAvailable, isTrue);
        // Must average Stage 2 origin RTTs (200 + 240) / 2 = 220, NOT trace 35ms.
        expect(verified.cxDelayMs, 220);
        expect(verified.cxExitIp, '198.51.100.77');

        final fastParams = captured.where((p) => p.proxyName == 'fast');
        expect(
          fastParams
              .where(
                (p) =>
                    p.url != geminiProbeUrl &&
                    p.url != googleSearchDomainCheckUrl,
              )
              .every((p) => p.warmSamples == 1),
          isTrue,
        );
        expect(
          fastParams.singleWhere((p) => p.url == geminiProbeUrl).preWarm,
          isTrue,
        );
      },
    );

    test(
      'invalidates AG when Stage 2 Google region is restricted (HK/CN)',
      () async {
        final core = _MockCore();
        when(() => core.httpProbe(any())).thenAnswer((invocation) async {
          final p = invocation.positionalArguments.single as HttpProbeParams;
          if (p.url == antigravityProbeUrl) {
            return const HttpProbeResult(statusCode: 401, delay: 50);
          }
          if (p.url == openAiTraceProbeUrl) {
            return const HttpProbeResult(
              statusCode: 200,
              delay: 30,
              body: 'ip=203.0.113.8\nloc=US\n',
            );
          }
          if (p.url == geminiProbeUrl) {
            return const HttpProbeResult(
              statusCode: 200,
              delay: 70,
              url: 'https://gemini.google.com/app',
              body: ',2,1,200,"HKG"',
            );
          }
          if (p.url == openAiModelsProbeUrl) {
            return const HttpProbeResult(statusCode: 401, delay: 190);
          }
          if (p.url == openAiIosStatusProbeUrl) {
            return const HttpProbeResult(
              statusCode: 200,
              delay: 210,
              body: '{"status":"normal"}',
            );
          }
          return const HttpProbeResult(error: 'failed');
        });

        final controller = CoreController.scoped(core);
        final fast = await runAiFastStage(controller, 'hk-split');
        final verified = await runAiVerifyStage(controller, 'hk-split', fast);

        expect(verified.gmRegion, 'HK');
        expect(verified.gmAvailable, isFalse);
        expect(verified.agAvailable, isFalse);
        expect(verified.cxAvailable, isTrue);
      },
    );

    test(
      'keepAlive mode tolerates single auxiliary OpenAI endpoint hiccup while still blocking restricted regions',
      () async {
        final core = _MockCore();
        when(() => core.httpProbe(any())).thenAnswer((invocation) async {
          final p = invocation.positionalArguments.single as HttpProbeParams;
          if (p.url == antigravityProbeUrl) {
            return const HttpProbeResult(statusCode: 401, delay: 120);
          }
          if (p.url == openAiTraceProbeUrl) {
            return switch (p.proxyName) {
              'trace-timeout' => const HttpProbeResult(error: 'timeout'),
              'hk-blocked' => const HttpProbeResult(
                statusCode: 200,
                delay: 30,
                body: 'ip=203.0.113.9\nloc=HK\n',
              ),
              _ => const HttpProbeResult(
                statusCode: 200,
                delay: 40,
                body: 'ip=198.51.100.88\nloc=US\n',
              ),
            };
          }
          if (p.url == geminiProbeUrl) {
            return const HttpProbeResult(
              statusCode: 200,
              delay: 150,
              url: 'https://gemini.google.com/app',
              body: ',2,1,200,"USA"',
            );
          }
          if (p.url == openAiModelsProbeUrl) {
            return p.proxyName == 'all-down'
                ? const HttpProbeResult(error: 'timeout')
                : const HttpProbeResult(statusCode: 401, delay: 768);
          }
          if (p.url == openAiIosStatusProbeUrl) {
            // Simulate ios.chat.openai.com transient timeout/429.
            return const HttpProbeResult(error: 'timeout');
          }
          return const HttpProbeResult(error: 'failed');
        });

        final controller = CoreController.scoped(core);

        // Strict mode fails when iOS status times out even though models passed.
        final iosHiccupFast = await runAiFastStage(controller, 'ios-hiccup');
        final strictRes = await runAiVerifyStage(
          controller,
          'ios-hiccup',
          iosHiccupFast,
          keepAlive: false,
        );
        expect(strictRes.cxAvailable, isFalse);

        // Keep-alive mode stays available on core models 768ms pass.
        final keepAliveRes = await runAiVerifyStage(
          controller,
          'ios-hiccup',
          iosHiccupFast,
          keepAlive: true,
        );
        expect(keepAliveRes.cxAvailable, isTrue);
        expect(keepAliveRes.cxDelayMs, 768);

        // Keep-alive also tolerates trace + ios hiccup when core models passes.
        final traceTimeoutFast = await runAiFastStage(
          controller,
          'trace-timeout',
        );
        final traceTimeoutKeepAlive = await runAiVerifyStage(
          controller,
          'trace-timeout',
          traceTimeoutFast,
          keepAlive: true,
        );
        expect(traceTimeoutKeepAlive.cxAvailable, isTrue);
        expect(traceTimeoutKeepAlive.cxDelayMs, 768);

        // Explicitly restricted region still fails even in keep-alive mode.
        final hkFast = await runAiFastStage(controller, 'hk-blocked');
        final hkKeepAlive = await runAiVerifyStage(
          controller,
          'hk-blocked',
          hkFast,
          keepAlive: true,
        );
        expect(hkKeepAlive.cxAvailable, isFalse);

        // Both models and ios failing fails in keep-alive mode.
        final downFast = await runAiFastStage(controller, 'all-down');
        final downKeepAlive = await runAiVerifyStage(
          controller,
          'all-down',
          downFast,
          keepAlive: true,
        );
        expect(downKeepAlive.cxAvailable, isFalse);
      },
    );
  });

  group('retry, aggregation, candidate selection, and queue ordering', () {
    test(
      'shouldRetryAiFastStage rescues borderline misses and skips hard blocks',
      () {
        expect(
          shouldRetryAiFastStage(
            const AiFastProbeResult(
              agAvailable: true,
              agDelayMs: 1750,
              cxTraceOk: false,
              cxTraceRegionAllowed: false,
              passedFastFunnel: false,
            ),
          ),
          isTrue,
        );
        expect(
          shouldRetryAiFastStage(
            const AiFastProbeResult(
              agAvailable: true,
              agDelayMs: 2500,
              cxTraceOk: false,
              cxTraceRegionAllowed: false,
              passedFastFunnel: false,
            ),
          ),
          isFalse,
        );
        expect(
          shouldRetryAiFastStage(
            const AiFastProbeResult(
              agAvailable: false,
              agSorryTriggered: true,
              cxTraceOk: true,
              cxTraceRegionAllowed: true,
              cxTraceDelayMs: 1650,
              passedFastFunnel: false,
            ),
            hadGoodHistory: true,
          ),
          isFalse,
        );
        expect(
          shouldRetryAiFastStage(
            const AiFastProbeResult(
              agAvailable: false,
              cxTraceOk: true,
              cxTraceRegionAllowed: false,
              cxRegion: 'HK',
              cxTraceDelayMs: 120,
              passedFastFunnel: false,
            ),
            hadGoodHistory: true,
          ),
          isFalse,
        );
        expect(
          shouldRetryAiFastStage(
            const AiFastProbeResult(
              agAvailable: false,
              cxTraceOk: false,
              cxTraceRegionAllowed: false,
              passedFastFunnel: false,
            ),
            hadGoodHistory: true,
          ),
          isTrue,
        );
      },
    );

    test(
      'aggregateLatencySamples drops single upward spikes and lucky flukes',
      () {
        expect(aggregateLatencySamples(const []), isNull);
        expect(aggregateLatencySamples(const [420]), 420);
        expect(aggregateLatencySamples(const [400, 500]), 450);
        expect(aggregateLatencySamples(const [1416, 390, 410]), 410);
        expect(aggregateLatencySamples(const [280, 910, 940]), 910);
        expect(aggregateLatencySamples(const [380, 400, 440, 1500]), 420);
      },
    );

    test(
      'selectAiCalibrationCandidates protects top CX/GM nodes even when AG spiked',
      () {
        final now = DateTime(2026, 11, 24);
        final pool = <ProxyPurity>[
          for (var i = 1; i <= 14; i++)
            ProxyPurity(
              proxyName: 'AG-$i',
              agAvailable: true,
              agDelayMs: 300 + i * 20,
              gmAvailable: true,
              gmDelayMs: 700 + i * 20,
              gmRegion: 'US',
              cxAvailable: true,
              cxDelayMs: 800 + i * 20,
              cxRegion: 'US',
              checkedAt: now,
            ),
          ProxyPurity(
            proxyName: 'US-06-SPIKED-AG',
            agAvailable: true,
            agDelayMs: 1416,
            gmAvailable: true,
            gmDelayMs: 1174,
            gmRegion: 'US',
            cxAvailable: true,
            cxDelayMs: 260,
            cxRegion: 'US',
            checkedAt: now,
          ),
        ];

        final picked = selectAiCalibrationCandidates(pool, maxCount: 12);
        expect(picked.length, 12);
        expect(picked.map((e) => e.proxyName), contains('US-06-SPIKED-AG'));
      },
    );

    test(
      'orderAiProbeTargets schedules selected, usable, and fast nodes before dead timeouts',
      () {
        final now = DateTime(2026, 11, 24);
        final ordered = orderAiProbeTargets(
          const [
            'DEAD-1',
            'UNKNOWN-1',
            'SLOW-1',
            'FAST-BASE',
            'USABLE-A',
            'SELECTED',
            'USABLE-S',
          ],
          selectedProxyName: 'SELECTED',
          baseDelayMap: const {
            'DEAD-1': -1,
            'FAST-BASE': 140,
            'UNKNOWN-1': null,
          },
          purityMap: {
            'USABLE-S': ProxyPurity(
              proxyName: 'USABLE-S',
              agAvailable: true,
              agDelayMs: 420,
              gmAvailable: true,
              gmDelayMs: 500,
              gmRegion: 'US',
              cxAvailable: true,
              cxDelayMs: 480,
              cxRegion: 'US',
              checkedAt: now,
            ),
            'USABLE-A': ProxyPurity(
              proxyName: 'USABLE-A',
              agAvailable: true,
              agDelayMs: 350,
              gmAvailable: false,
              cxAvailable: false,
              checkedAt: now,
            ),
            'SLOW-1': ProxyPurity(
              proxyName: 'SLOW-1',
              agAvailable: false,
              agDelayMs: 1800,
              isSlowFiltered: true,
              checkedAt: now,
            ),
          },
        );

        expect(ordered, const [
          'SELECTED',
          'USABLE-S',
          'USABLE-A',
          'FAST-BASE',
          'UNKNOWN-1',
          'SLOW-1',
          'DEAD-1',
        ]);
      },
    );

    test(
      'runAiCalibrationRound uses warm probes and maxBody 0 for Gemini',
      () async {
        final core = _MockCore();
        final calls = <HttpProbeParams>[];
        when(() => core.httpProbe(any())).thenAnswer((invocation) async {
          final p = invocation.positionalArguments.single as HttpProbeParams;
          calls.add(p);
          if (p.url == antigravityProbeUrl) {
            return const HttpProbeResult(statusCode: 401, delay: 390);
          }
          if (p.url == geminiProbeUrl) {
            return const HttpProbeResult(
              statusCode: 200,
              delay: 420,
              url: 'https://gemini.google.com/app',
            );
          }
          if (p.url == openAiModelsProbeUrl) {
            return const HttpProbeResult(statusCode: 401, delay: 300);
          }
          if (p.url == openAiIosStatusProbeUrl) {
            return const HttpProbeResult(
              statusCode: 200,
              delay: 340,
              body: '{"status":"normal"}',
            );
          }
          return const HttpProbeResult(error: 'failed');
        });

        final sample = await runAiCalibrationRound(
          CoreController.scoped(core),
          'US-1',
          probeAg: true,
          probeGm: true,
          probeCx: true,
        );

        expect(sample.agDelayMs, 390);
        expect(sample.gmDelayMs, 420);
        expect(sample.cxDelayMs, 320);

        final gmCall = calls.singleWhere((p) => p.url == geminiProbeUrl);
        expect(gmCall.maxBody, 0);
        expect(gmCall.preWarm, isTrue);
        expect(
          calls
              .where((p) => p.url != geminiProbeUrl)
              .every((p) => p.warmSamples == aiCalibrationWarmSamples),
          isTrue,
        );
      },
    );

    test(
      'single-target probe helpers hit only their target endpoints',
      () async {
        final core = _MockCore();
        final calls = <HttpProbeParams>[];
        when(() => core.httpProbe(any())).thenAnswer((invocation) async {
          final p = invocation.positionalArguments.single as HttpProbeParams;
          calls.add(p);
          if (p.url == antigravityProbeUrl) {
            return const HttpProbeResult(statusCode: 401, delay: 145);
          }
          if (p.url == geminiProbeUrl) {
            return const HttpProbeResult(
              statusCode: 200,
              delay: 190,
              url: 'https://gemini.google.com/app',
              body: '<html>ok</html>',
            );
          }
          if (p.url == youtubeRegionFallbackUrl) {
            return const HttpProbeResult(
              statusCode: 200,
              delay: 120,
              url: 'https://www.youtube.com/',
              body: '{"INNERTUBE_CONTEXT_GL":"JP"}',
            );
          }
          if (p.url == openAiTraceProbeUrl) {
            return const HttpProbeResult(
              statusCode: 200,
              delay: 40,
              body: 'ip=134.195.101.197\nloc=US\n',
            );
          }
          if (p.url == openAiModelsProbeUrl) {
            return const HttpProbeResult(statusCode: 401, delay: 210);
          }
          if (p.url == openAiIosStatusProbeUrl) {
            return const HttpProbeResult(
              statusCode: 200,
              delay: 250,
              body: '{"status":"normal"}',
            );
          }
          return const HttpProbeResult(error: 'failed');
        });

        final controller = CoreController.scoped(core);

        final ag = await runSingleAntigravityProbe(controller, 'Node-1');
        expect(ag.available, isTrue);
        expect(ag.delayMs, 145);
        expect(calls.map((c) => c.url), [antigravityProbeUrl]);

        calls.clear();
        final gm = await runSingleGeminiProbe(controller, 'Node-1');
        expect(gm.available, isTrue);
        expect(gm.delayMs, 190);
        expect(gm.region, 'JP');
        expect(
          calls.map((c) => c.url),
          containsAll([
            geminiProbeUrl,
            geminiApiProbeUrl,
            googlePoliciesRegionUrl,
            notebookLmProbeUrl,
            youtubeRegionFallbackUrl,
          ]),
        );
        expect(
          calls.firstWhere((c) => c.url == geminiProbeUrl).headers?['Cookie'],
          contains('SOCS='),
        );

        calls.clear();
        final cx = await runSingleCodexProbe(controller, 'Node-1');
        expect(cx.available, isTrue);
        expect(cx.delayMs, 230);
        expect(cx.region, 'US');
        expect(cx.exitIp, '134.195.101.197');
        expect(
          calls.map((c) => c.url),
          unorderedEquals([
            openAiTraceProbeUrl,
            openAiModelsProbeUrl,
            openAiIosStatusProbeUrl,
            codexWsProbeUrl,
          ]),
        );

        calls.clear();
        final exitIp = await runSingleOpenAiExitIpProbe(controller, 'Node-1');
        expect(exitIp.ok, isTrue);
        expect(exitIp.region, 'US');
        expect(exitIp.exitIp, '134.195.101.197');
        expect(calls.map((c) => c.url), [openAiTraceProbeUrl]);
      },
    );
  });

  group('V2 AI gateway evaluators, stability stats, and interleaving', () {
    test(
      'evaluateGeminiApiProbe distinguishes API_KEY_INVALID from location/403/429',
      () {
        final ok = evaluateGeminiApiProbe(
          const HttpProbeResult(
            statusCode: 400,
            delay: 95,
            protocol: 'HTTP/2.0',
            body:
                '{"error":{"status":"INVALID_ARGUMENT","message":"API key not valid."}}',
          ),
        );
        expect(ok.apiOk, isTrue);
        expect(ok.status, AiGatewayStatus.available);
        expect(ok.h2Ok, isTrue);
        expect(ok.delayMs, 95);

        final blocked = evaluateGeminiApiProbe(
          const HttpProbeResult(
            statusCode: 400,
            delay: 80,
            body:
                '{"error":{"message":"User location is not supported for the API use."}}',
          ),
        );
        expect(blocked.apiOk, isFalse);
        expect(blocked.status, AiGatewayStatus.regionBlocked);

        final waf = evaluateGeminiApiProbe(
          const HttpProbeResult(statusCode: 403, delay: 70),
        );
        expect(waf.apiOk, isFalse);
        expect(waf.status, AiGatewayStatus.wafBlocked);

        final rl = evaluateGeminiApiProbe(
          const HttpProbeResult(statusCode: 429, delay: 70),
        );
        expect(rl.apiOk, isFalse);
        expect(rl.status, AiGatewayStatus.rateLimited);
      },
    );

    test('evaluateOpenAiTraceProbe detects WARP and colo', () {
      final warp = evaluateOpenAiTraceProbe(
        const HttpProbeResult(
          statusCode: 200,
          delay: 40,
          body: 'ip=104.28.1.2\nloc=US\nwarp=plus\ncolo=SJC\n',
        ),
      );
      expect(warp.ok, isTrue);
      expect(warp.regionAllowed, isTrue);
      expect(warp.isWarp, isTrue);
      expect(warp.colo, 'SJC');
    });

    test(
      'evaluateCodexWebSocketProbe separates clean relay from CF challenge and 502 drop',
      () {
        expect(
          evaluateCodexWebSocketProbe(
            const HttpProbeResult(statusCode: 101, delay: 110),
          ).wsOk,
          isTrue,
        );
        expect(
          evaluateCodexWebSocketProbe(
            const HttpProbeResult(
              statusCode: 401,
              delay: 130,
              body: '{"detail":"Unauthorized"}',
            ),
          ).wsOk,
          isTrue,
        );
        final cf = evaluateCodexWebSocketProbe(
          const HttpProbeResult(
            statusCode: 403,
            delay: 90,
            cfMitigated: 'challenge',
            body: '<html>Just a moment...</html>',
          ),
        );
        expect(cf.wsOk, isFalse);
        expect(cf.status, AiGatewayStatus.wafBlocked);

        final relayDrop = evaluateCodexWebSocketProbe(
          const HttpProbeResult(statusCode: 502, delay: 200),
        );
        expect(relayDrop.wsOk, isFalse);
      },
    );

    test(
      'policies, notebooklm, and searchdomaincheck helpers parse accurately',
      () {
        expect(
          evaluateGooglePoliciesRegion(
            const HttpProbeResult(statusCode: 200, body: '...1,2,200,"JPN"...'),
          ),
          'JP',
        );
        expect(
          evaluateNotebookLmRegionAllowed(
            const HttpProbeResult(
              statusCode: 302,
              location: 'https://notebooklm.google.com/?location=unsupported',
            ),
          ),
          isFalse,
        );
        expect(
          evaluateGoogleSearchDomainDrift(
            const HttpProbeResult(statusCode: 200, body: '.google.com.hk'),
          ),
          isTrue,
        );
        expect(
          evaluateGoogleSearchDomainDrift(
            const HttpProbeResult(statusCode: 200, body: '.google.com'),
          ),
          isFalse,
        );
      },
    );

    test('aggregateLatencyStats computes median, P95, jitter, and loss%', () {
      final steady = aggregateLatencyStats([
        100,
        102,
        98,
        100,
      ], totalAttempts: 4);
      expect(steady.medianMs, 100);
      expect(steady.p95Ms, 102);
      expect(steady.jitterMs, lessThanOrEqualTo(2));
      expect(steady.lossPct, 0);

      final spiky = aggregateLatencyStats([100, 110, 600], totalAttempts: 4);
      expect(spiky.medianMs, 110);
      expect(spiky.p95Ms, 600);
      expect(spiky.jitterMs, greaterThan(200));
      expect(spiky.lossPct, 25);
    });

    test('interleaveAiProbeCluster spreads nodes across regional prefixes', () {
      final interleaved = interleaveAiProbeCluster([
        'US-01',
        'US-02',
        'US-03',
        'JP-01',
        'JP-02',
        'SG-01',
      ]);
      expect(interleaved, [
        'US-01',
        'JP-01',
        'SG-01',
        'US-02',
        'JP-02',
        'US-03',
      ]);
    });
  });
}
