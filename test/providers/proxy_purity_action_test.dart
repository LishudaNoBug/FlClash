import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:fl_clash/common/ai_probe.dart';
import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/common/request.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/database/database.dart' as db;
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:riverpod/riverpod.dart';

class _MockCore extends Mock implements CoreHandlerInterface {}

class _IpLookupAdapter implements HttpClientAdapter {
  final List<Uri> requestedUris = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requestedUris.add(options.uri);
    final host = options.uri.host;
    if (host == 'api.ipapi.is') {
      return ResponseBody.fromString(
        jsonEncode({
          'ip': '23.132.124.130',
          'is_vpn': false,
          'is_proxy': false,
          'is_tor': false,
          'is_abuser': false,
          'is_datacenter': false,
          'company': {'name': 'AT&T Enterprises', 'type': 'isp'},
          'asn': {'asn': 7018, 'org': 'AT&T', 'type': 'isp'},
          'location': {'country_code': 'US'},
        }),
        200,
      );
    }
    if (host == 'proxycheck.io') {
      return ResponseBody.fromString(
        jsonEncode({
          'status': 'ok',
          '23.132.124.130': {
            'type': 'Residential',
            'proxy': 'no',
            'vpn': 'no',
            'risk': 0,
            'provider': 'AT&T Enterprises',
            'isocode': 'US',
          },
        }),
        200,
      );
    }
    return ResponseBody.fromString('', 503);
  }

  @override
  void close({bool force = false}) {}
}

void _stubAiProbeSuccess(
  _MockCore core, {
  Set<String> slowNodes = const {},
  Set<String> hkNodes = const {},
  Set<String> deadNodes = const {},
}) {
  when(() => core.httpProbe(any())).thenAnswer((invocation) async {
    final p = invocation.positionalArguments.single as HttpProbeParams;
    if (deadNodes.contains(p.proxyName)) {
      return const HttpProbeResult(error: 'timeout');
    }
    final slow = slowNodes.contains(p.proxyName);
    final isHk = hkNodes.contains(p.proxyName);
    if (p.url == antigravityProbeUrl) {
      return HttpProbeResult(statusCode: 401, delay: slow ? 2350 : 120);
    }
    if (p.url == openAiTraceProbeUrl) {
      return HttpProbeResult(
        statusCode: 200,
        delay: slow ? 2300 : 35,
        body: 'ip=198.51.100.20\nloc=${isHk ? 'HK' : 'US'}\n',
      );
    }
    if (p.url == geminiProbeUrl) {
      return HttpProbeResult(
        statusCode: 200,
        delay: 160,
        url: 'https://gemini.google.com/app',
        body: ',2,1,200,"${isHk ? 'HKG' : 'USA'}"',
      );
    }
    if (p.url == openAiModelsProbeUrl) {
      return HttpProbeResult(statusCode: isHk ? 403 : 401, delay: 200);
    }
    if (p.url == openAiIosStatusProbeUrl) {
      return HttpProbeResult(
        statusCode: isHk ? 403 : 200,
        delay: 240,
        body: isHk ? 'unsupported_country' : '{"status":"normal"}',
      );
    }
    return const HttpProbeResult(error: 'failed');
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _MockCore core;
  late HttpClientAdapter originalAdapter;
  late db.Database testDatabase;

  setUpAll(() {
    registerFallbackValue(
      const OutboundIpParams(proxyName: 'P', urls: [], timeout: 1000),
    );
    registerFallbackValue(
      const GooglePurityParams(proxyName: 'P', timeout: 1000),
    );
    registerFallbackValue(
      const HttpProbeParams(
        proxyName: 'P',
        url: 'https://example.com',
        timeout: 1000,
      ),
    );
    registerFallbackValue(
      const TestDelayParams(
        proxyName: 'P',
        testUrl: 'https://www.gstatic.com/generate_204',
        timeout: 1000,
      ),
    );
  });

  setUp(() {
    core = _MockCore();
    originalAdapter = request.dio.httpClientAdapter;
    testDatabase = db.Database(NativeDatabase.memory());
    db.database = testDatabase;
  });

  tearDown(() async {
    request.dio.httpClientAdapter = originalAdapter;
    await testDatabase.close();
  });

  test('isPurityTestableProxy skips nested groups and built-in outbounds', () {
    const groups = [
      Group(
        name: 'US',
        type: GroupType.Selector,
        all: [Proxy(name: 'US-1', type: 'Trojan')],
      ),
    ];

    expect(
      isPurityTestableProxy(const Proxy(name: 'US', type: 'Selector'), groups),
      isFalse,
    );
    expect(
      isPurityTestableProxy(const Proxy(name: 'Auto', type: 'URLTest'), groups),
      isFalse,
    );
    expect(
      isPurityTestableProxy(
        const Proxy(name: 'DIRECT', type: 'Direct'),
        groups,
      ),
      isFalse,
    );
    expect(
      isPurityTestableProxy(
        const Proxy(name: 'REJECT', type: 'Reject'),
        groups,
      ),
      isFalse,
    );
    expect(
      isPurityTestableProxy(const Proxy(name: 'US-1', type: 'Trojan'), groups),
      isTrue,
    );
  });

  test(
    'purityTestPageGroup runs wider AI funnel, prunes >2200ms slow nodes and dead nodes, calibrates top candidates, and backfills Top-5 Tier S serially',
    () async {
      final adapter = _IpLookupAdapter();
      request.dio.httpClientAdapter = adapter;

      _stubAiProbeSuccess(
        core,
        slowNodes: {'SLOW-1'},
        hkNodes: {'HK-1'},
        deadNodes: {'DEAD-1'},
      );
      when(() => core.outboundIp(any())).thenAnswer(
        (_) async => OutboundIpResult(
          url: 'https://ident.me/json',
          body: jsonEncode({
            'ip': '23.132.124.130',
            'cc': 'US',
            'country': 'United States',
          }),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
        ],
      );
      addTearDown(container.dispose);

      // Speed up serial intervals for deterministic test verification.
      final notifier = container.read(proxiesActionProvider.notifier);
      notifier.purityBackfillInterval = Duration.zero;
      notifier.fastProbeRetryGap = Duration.zero;
      notifier.calibrationRoundGap = Duration.zero;

      const nested = Proxy(name: 'SubGroup', type: 'Selector');
      const direct = Proxy(name: 'DIRECT', type: 'Direct');
      const fastNode = Proxy(name: 'US-1', type: 'Trojan');
      const slowNode = Proxy(name: 'SLOW-1', type: 'Trojan');
      const hkNode = Proxy(name: 'HK-1', type: 'Trojan');
      const deadNode = Proxy(name: 'DEAD-1', type: 'Trojan');
      container.read(groupsProvider.notifier).value = const [
        Group(
          name: 'Proxies',
          type: GroupType.Selector,
          all: [nested, direct, fastNode, slowNode, hkNode, deadNode],
        ),
        Group(name: 'SubGroup', type: GroupType.Selector, all: [fastNode]),
      ];

      final sortBefore = container.read(sortNumProvider);
      await notifier.purityTestPageGroup('Proxies');

      final capturedProbes = verify(
        () => core.httpProbe(captureAny()),
      ).captured.cast<HttpProbeParams>();
      // SLOW-1 (>2200ms) must be pruned at Stage 1 without retry or Stage 2.
      expect(
        capturedProbes.where((p) => p.proxyName == 'SLOW-1').map((p) => p.url),
        unorderedEquals([antigravityProbeUrl, openAiTraceProbeUrl]),
      );
      // US-1 runs Stage 1 (2) + Stage 2 (5: web + drift + gmApi + models + ios)
      // + 2 calibration rounds (including Codex WS check on round 0).
      final us1Probes = capturedProbes
          .where((p) => p.proxyName == 'US-1')
          .toList();
      expect(
        us1Probes.map((p) => p.url).toSet(),
        containsAll([
          antigravityProbeUrl,
          openAiTraceProbeUrl,
          geminiProbeUrl,
          geminiApiProbeUrl,
          googleSearchDomainCheckUrl,
          openAiModelsProbeUrl,
          openAiIosStatusProbeUrl,
          codexWsProbeUrl,
        ]),
      );

      final purities = purityMapForProfile(
        container.read(purityDataSourceProvider),
        container.read(currentProfileIdProvider),
      );
      expect(purities['US-1']?.aiTier, AiTier.s);
      expect(purities['US-1']?.agDelayMs, 120);
      expect(purities['US-1']?.gmDelayMs, 160);
      expect(purities['US-1']?.gmRegion, 'US');
      expect(purities['US-1']?.cxDelayMs, 220);
      expect(purities['SLOW-1']?.isSlowFiltered, isTrue);
      expect(purities['SLOW-1']?.aiTier, AiTier.f);
      expect(purities['DEAD-1']?.isSlowFiltered, isFalse);
      expect(purities['DEAD-1']?.error, 'timeout');
      expect(purities['DEAD-1']?.hasAiProbeData, isTrue);
      expect(purities['HK-1']?.isAgUsable, isFalse);
      expect(purities['HK-1']?.isGmUsable, isFalse);
      expect(purities['HK-1']?.isCxUsable, isFalse);
      expect(purities.containsKey('SubGroup'), isFalse);
      expect(purities.containsKey('DIRECT'), isFalse);
      expect(container.read(sortNumProvider), greaterThan(sortBefore));

      // Await Top-5 Tier S background serial backfill deterministically.
      await notifier.purityBackfillFuture;
      final capturedOutbound = verify(
        () => core.outboundIp(captureAny()),
      ).captured.cast<OutboundIpParams>();
      expect(capturedOutbound.map((p) => p.proxyName), ['US-1']);

      final enriched = purityMapForProfile(
        container.read(purityDataSourceProvider),
        container.read(currentProfileIdProvider),
      )['US-1'];
      expect(enriched?.ipQuality?.type, IpType.residential);
      expect(enriched?.isSplitUnlocked, isTrue);

      final saved = await testDatabase.proxyPuritiesDao.allFresh(
        const Duration(days: 3),
      );
      expect(
        saved.map((p) => p.proxyName),
        unorderedEquals(['US-1', 'SLOW-1', 'HK-1', 'DEAD-1']),
      );
    },
  );

  test(
    'ensureProxyIpQuality lazily loads purity on demand for detail sheet',
    () async {
      final adapter = _IpLookupAdapter();
      request.dio.httpClientAdapter = adapter;

      when(() => core.outboundIp(any())).thenAnswer(
        (_) async => OutboundIpResult(
          url: 'https://ident.me/json',
          body: jsonEncode({
            'ip': '23.132.124.130',
            'cc': 'US',
            'country': 'United States',
          }),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
        ],
      );
      addTearDown(container.dispose);

      container.read(purityDataSourceProvider.notifier).setPurities([
        ProxyPurity(
          proxyName: 'Node-A',
          agAvailable: true,
          agDelayMs: 100,
          gmAvailable: true,
          gmDelayMs: 140,
          gmRegion: 'US',
          cxAvailable: true,
          cxDelayMs: 190,
          cxRegion: 'US',
          cxExitIp: '198.51.100.88',
          checkedAt: DateTime(2026, 11, 24),
        ),
      ]);

      await container
          .read(proxiesActionProvider.notifier)
          .ensureProxyIpQuality('Node-A');

      final updated = purityMapForProfile(
        container.read(purityDataSourceProvider),
        container.read(currentProfileIdProvider),
      )['Node-A'];
      expect(updated?.exitIp, '23.132.124.130');
      expect(updated?.ipQuality?.type, IpType.residential);
      expect(updated?.isSplitUnlocked, isTrue);
      // Existing AI fields must be preserved untouched.
      expect(updated?.agDelayMs, 100);
      expect(updated?.cxDelayMs, 190);
    },
  );

  test(
    'purityTestPageGroup and delayTestPageGroup only probe filtered proxies',
    () async {
      _stubAiProbeSuccess(core);
      when(
        () => core.outboundIp(any()),
      ).thenAnswer((_) async => const OutboundIpResult(error: 'failed'));
      when(() => core.testDelay(any())).thenAnswer((invocation) async {
        final params = invocation.positionalArguments.single as TestDelayParams;
        return Delay(name: params.proxyName, url: params.testUrl, value: 42);
      });

      final container = ProviderContainer(
        overrides: [
          coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(proxiesActionProvider.notifier);
      notifier.purityBackfillInterval = Duration.zero;
      notifier.fastProbeRetryGap = Duration.zero;
      notifier.calibrationRoundGap = Duration.zero;

      const usNode = Proxy(name: '🇺🇸 US IEPL 1', type: 'Trojan');
      const jpNode = Proxy(name: '🇯🇵 JP IEPL 1', type: 'Trojan');
      const hkNode = Proxy(name: '🇭🇰 HK Direct 1', type: 'Trojan');
      container.read(groupsProvider.notifier).value = const [
        Group(
          name: 'Proxies',
          type: GroupType.Selector,
          all: [usNode, jpNode, hkNode],
        ),
      ];
      container
          .read(proxyGroupPrefsProvider.notifier)
          .toggleCountry(null, 'Proxies', 'US');

      await container
          .read(proxiesActionProvider.notifier)
          .purityTestPageGroup('Proxies');
      final capturedPurity = verify(
        () => core.httpProbe(captureAny()),
      ).captured.cast<HttpProbeParams>();
      expect(capturedPurity.map((p) => p.proxyName).toSet(), {
        '🇺🇸 US IEPL 1',
      });

      await container
          .read(proxiesActionProvider.notifier)
          .delayTestPageGroup('Proxies');
      final capturedDelay = verify(
        () => core.testDelay(captureAny()),
      ).captured.cast<TestDelayParams>();
      expect(capturedDelay.map((p) => p.proxyName), ['🇺🇸 US IEPL 1']);
    },
  );

  test(
    'retestDisplayedGroupNodes probes displayed leaf nodes and deduplicates shared leaves',
    () async {
      _stubAiProbeSuccess(core);
      when(() => core.testDelay(any())).thenAnswer((invocation) async {
        final params = invocation.positionalArguments.single as TestDelayParams;
        return Delay(name: params.proxyName, url: params.testUrl, value: 145);
      });

      final container = ProviderContainer(
        overrides: [
          coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
        ],
      );
      addTearDown(container.dispose);

      const us1 = Proxy(name: 'US-1', type: 'Trojan');
      const us2 = Proxy(name: 'US-2', type: 'Trojan');
      const jp1 = Proxy(name: 'JP-1', type: 'Trojan');
      const hk1 = Proxy(name: 'HK-1', type: 'Trojan');
      const proxiesGroup = Group(
        name: 'Proxies',
        type: GroupType.Selector,
        now: 'US-1',
        all: [us1, us2],
      );
      const googleGroup = Group(
        name: 'Google',
        type: GroupType.Selector,
        now: 'JP-1',
        all: [jp1, hk1],
      );
      const openAiGroup = Group(
        name: 'OpenAI',
        type: GroupType.Selector,
        now: 'Proxies',
        all: [
          Proxy(name: 'Proxies', type: 'Selector'),
          hk1,
        ],
      );
      const hiddenGroup = Group(
        name: 'Other',
        type: GroupType.Selector,
        now: 'HK-1',
        all: [hk1],
      );
      container.read(groupsProvider.notifier).value = const [
        proxiesGroup,
        googleGroup,
        openAiGroup,
        hiddenGroup,
      ];

      await container
          .read(proxiesActionProvider.notifier)
          .retestDisplayedGroupNodes(const [
            proxiesGroup,
            googleGroup,
            openAiGroup,
          ]);

      final capturedDelay = verify(
        () => core.testDelay(captureAny()),
      ).captured.cast<TestDelayParams>();
      expect(
        capturedDelay.map((p) => p.proxyName),
        unorderedEquals(['US-1', 'JP-1']),
      );

      final capturedHttp = verify(
        () => core.httpProbe(captureAny()),
      ).captured.cast<HttpProbeParams>();
      expect(capturedHttp.map((p) => p.proxyName).toSet(), {'US-1', 'JP-1'});
      expect(container.read(dashboardTopBarRetestingProvider), isFalse);
      final purities = purityMapForProfile(
        container.read(purityDataSourceProvider),
        container.read(currentProfileIdProvider),
      );
      expect(purities.containsKey('US-1'), isTrue);
      expect(purities.containsKey('JP-1'), isTrue);
      expect(purities.containsKey('US-2'), isFalse);
      expect(purities.containsKey('HK-1'), isFalse);
    },
  );

  test(
    'preview purity and delay tests pass previewProfileId and isolate results from active profile',
    () async {
      _stubAiProbeSuccess(core);
      when(
        () => core.outboundIp(any()),
      ).thenAnswer((_) async => const OutboundIpResult(error: 'failed'));
      when(() => core.testDelay(any())).thenAnswer((invocation) async {
        final params = invocation.positionalArguments.first as TestDelayParams;
        return Delay(name: params.proxyName, url: params.testUrl, value: 88);
      });

      final container = ProviderContainer(
        overrides: [
          coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(proxiesActionProvider.notifier);
      notifier.purityBackfillInterval = Duration.zero;
      notifier.fastProbeRetryGap = Duration.zero;
      notifier.calibrationRoundGap = Duration.zero;

      container
          .read(profilePreviewProvider.notifier)
          .state = const ProfilePreviewState(
        profileId: 99,
        groups: [
          Group(
            type: GroupType.Selector,
            name: 'PreviewGroup',
            hidden: false,
            all: [Proxy(name: 'US-1', type: 'Trojan')],
          ),
        ],
      );

      final action = container.read(proxiesActionProvider.notifier);
      await action.delayTestPageGroup('PreviewGroup', previewProfileId: 99);
      await action.purityTestPageGroup('PreviewGroup', previewProfileId: 99);

      final capturedDelay = verify(
        () => core.testDelay(captureAny()),
      ).captured.cast<TestDelayParams>();
      expect(capturedDelay.single.previewProfileId, 99);

      final capturedHttp = verify(
        () => core.httpProbe(captureAny()),
      ).captured.cast<HttpProbeParams>();
      expect(capturedHttp.every((p) => p.previewProfileId == 99), isTrue);

      expect(container.read(delayDataSourceProvider), isEmpty);
      expect(container.read(previewDelayDataSourceProvider)[99], isNotEmpty);

      final previewPurities = purityMapForProfile(
        container.read(purityDataSourceProvider),
        99,
      );
      expect(previewPurities['US-1']?.profileId, 99);
      expect(previewPurities['US-1']?.aiTier, AiTier.s);
      expect(
        purityMapForProfile(container.read(purityDataSourceProvider), 1),
        isEmpty,
      );
    },
  );

  test(
    'purityTestPageGroup rescues borderline Stage-1 spikes and calibrates Top-12 median',
    () async {
      final agCalls = <String, int>{};
      final gmCalls = <String, int>{};
      final stage1DispatchOrder = <String>[];

      when(
        () => core.outboundIp(any()),
      ).thenAnswer((_) async => const OutboundIpResult(error: 'failed'));
      when(() => core.httpProbe(any())).thenAnswer((invocation) async {
        final p = invocation.positionalArguments.single as HttpProbeParams;
        if (p.url == antigravityProbeUrl) {
          final attempt = (agCalls[p.proxyName] ?? 0) + 1;
          agCalls[p.proxyName] = attempt;
          if (attempt == 1) {
            stage1DispatchOrder.add(p.proxyName);
          }
          if (p.proxyName == 'RESCUE-1') {
            // Attempt 1 hits borderline 1750ms; retry succeeds at 340ms;
            // calibration rounds measure 310ms and 330ms -> median 330ms.
            final delay = switch (attempt) {
              1 => 1750,
              2 => 340,
              3 => 310,
              _ => 330,
            };
            return HttpProbeResult(statusCode: 401, delay: delay);
          }
          if (p.proxyName == 'SPIKED-1') {
            // Stage 1 AG spiked to 1416ms while CX trace passed; calibration
            // settles AG to median([1416, 390, 410]) = 410ms.
            final delay = switch (attempt) {
              1 => 1416,
              2 => 390,
              _ => 410,
            };
            return HttpProbeResult(statusCode: 401, delay: delay);
          }
          if (p.proxyName == 'DEAD-LAST') {
            return const HttpProbeResult(error: 'timeout');
          }
          return const HttpProbeResult(statusCode: 401, delay: 500);
        }
        if (p.url == openAiTraceProbeUrl) {
          if (p.proxyName == 'DEAD-LAST') {
            return const HttpProbeResult(error: 'timeout');
          }
          if (p.proxyName == 'RESCUE-1') {
            final attempt = agCalls['RESCUE-1'] ?? 1;
            return HttpProbeResult(
              statusCode: 200,
              delay: attempt == 1 ? 1800 : 90,
              body: 'ip=198.51.100.30\nloc=US\n',
            );
          }
          return const HttpProbeResult(
            statusCode: 200,
            delay: 80,
            body: 'ip=198.51.100.31\nloc=US\n',
          );
        }
        if (p.url == geminiProbeUrl) {
          final attempt = (gmCalls[p.proxyName] ?? 0) + 1;
          gmCalls[p.proxyName] = attempt;
          final delay = p.proxyName == 'SPIKED-1'
              ? switch (attempt) {
                  1 => 1180,
                  2 => 440,
                  _ => 460,
                }
              : 450;
          return HttpProbeResult(
            statusCode: 200,
            delay: delay,
            url: 'https://gemini.google.com/app',
            body: p.maxBody == 0 ? '' : ',2,1,200,"USA"',
          );
        }
        if (p.url == openAiModelsProbeUrl) {
          return const HttpProbeResult(statusCode: 401, delay: 300);
        }
        if (p.url == openAiIosStatusProbeUrl) {
          return const HttpProbeResult(
            statusCode: 200,
            delay: 320,
            body: '{"status":"normal"}',
          );
        }
        return const HttpProbeResult(error: 'failed');
      });

      final container = ProviderContainer(
        overrides: [
          coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(proxiesActionProvider.notifier);
      notifier.purityBackfillInterval = Duration.zero;
      notifier.fastProbeRetryGap = Duration.zero;
      notifier.calibrationRoundGap = Duration.zero;

      container.read(delayDataSourceProvider.notifier).setDelays([
        const Delay(name: 'DEAD-LAST', url: defaultTestUrl, value: -1),
        const Delay(name: 'RESCUE-1', url: defaultTestUrl, value: 180),
        const Delay(name: 'SPIKED-1', url: defaultTestUrl, value: 120),
      ]);
      container.read(groupsProvider.notifier).value = const [
        Group(
          name: 'Proxy',
          type: GroupType.Selector,
          all: [
            Proxy(name: 'DEAD-LAST', type: 'Vless'),
            Proxy(name: 'RESCUE-1', type: 'Hysteria2'),
            Proxy(name: 'SPIKED-1', type: 'Hysteria2'),
          ],
        ),
      ];

      await notifier.purityTestPageGroup('Proxy');
      await notifier.purityBackfillFuture;

      // Smart queue must dispatch fast base-delay nodes before DEAD-LAST.
      expect(stage1DispatchOrder.last, 'DEAD-LAST');
      expect(stage1DispatchOrder.first, 'SPIKED-1');

      final purities = purityMapForProfile(
        container.read(purityDataSourceProvider),
        container.read(currentProfileIdProvider),
      );
      // RESCUE-1 survived borderline Stage-1 miss via automatic retry and
      // settled to median([340, 310, 330]) = 330ms.
      expect(purities['RESCUE-1']?.aiTier, AiTier.s);
      expect(purities['RESCUE-1']?.agDelayMs, 330);

      // SPIKED-1 dropped its initial 1416ms AG and 1180ms GM spikes via median.
      expect(purities['SPIKED-1']?.aiTier, AiTier.s);
      expect(purities['SPIKED-1']?.agDelayMs, 410);
      expect(purities['SPIKED-1']?.gmDelayMs, 460);
      expect(purities['SPIKED-1']?.cxDelayMs, 310);
    },
  );

  test(
    'probeSingleAiGateway updates only the requested target, tracks loading per item, and preserves concurrent results',
    () async {
      final gmCompleter = Completer<HttpProbeResult>();
      final calls = <String>[];
      when(() => core.httpProbe(any())).thenAnswer((invocation) async {
        final p = invocation.positionalArguments.single as HttpProbeParams;
        calls.add(p.url);
        if (p.url == antigravityProbeUrl) {
          return const HttpProbeResult(statusCode: 401, delay: 135);
        }
        if (p.url == geminiProbeUrl) {
          return gmCompleter.future;
        }
        if (p.url == openAiTraceProbeUrl) {
          return const HttpProbeResult(
            statusCode: 200,
            delay: 42,
            body: 'ip=198.51.100.77\nloc=US\n',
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

      final container = ProviderContainer(
        overrides: [
          coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
        ],
      );
      addTearDown(container.dispose);

      const node = Proxy(name: 'US-06', type: 'Vless');
      container.read(groupsProvider.notifier).value = const [
        Group(name: 'Proxies', type: GroupType.Selector, all: [node]),
      ];
      container.read(purityDataSourceProvider.notifier).setPurities([
        ProxyPurity(
          proxyName: 'US-06',
          exitIp: '203.0.113.10',
          agAvailable: true,
          agDelayMs: 302,
          gmAvailable: false,
          cxAvailable: false,
          cxRegion: 'US',
          cxExitIp: '134.195.101.197',
          checkedAt: DateTime(2026, 11, 25),
        ),
      ]);

      final notifier = container.read(proxiesActionProvider.notifier);
      final gmKey = aiGatewayProbeKey(
        container.read(currentProfileIdProvider),
        node.name,
        AiGatewayProbeTarget.gemini,
      );

      // Start Gemini probe (kept in flight) and run OpenAI exit IP probe concurrently.
      final gmFuture = notifier.probeSingleAiGateway(
        node,
        AiGatewayProbeTarget.gemini,
      );
      expect(container.read(loadingAiGatewayProbesProvider), contains(gmKey));

      await notifier.probeSingleAiGateway(
        node,
        AiGatewayProbeTarget.openAiExitIp,
      );
      var current = purityMapForProfile(
        container.read(purityDataSourceProvider),
        container.read(currentProfileIdProvider),
      )['US-06']!;
      expect(current.cxExitIp, '198.51.100.77');
      // Existing AG / GM / CX fields stay untouched by OpenAI exit IP probe.
      expect(current.agDelayMs, 302);
      expect(current.gmAvailable, isFalse);
      expect(current.cxAvailable, isFalse);

      // Complete Gemini probe and ensure OpenAI exit IP update is preserved.
      gmCompleter.complete(
        const HttpProbeResult(
          statusCode: 200,
          delay: 185,
          url: 'https://gemini.google.com/app',
          body: ',2,1,200,"USA"',
        ),
      );
      await gmFuture;
      expect(
        container.read(loadingAiGatewayProbesProvider),
        isNot(contains(gmKey)),
      );
      current = purityMapForProfile(
        container.read(purityDataSourceProvider),
        container.read(currentProfileIdProvider),
      )['US-06']!;
      expect(current.isGmUsable, isTrue);
      expect(current.gmDelayMs, 185);
      expect(current.gmRegion, 'US');
      expect(current.cxExitIp, '198.51.100.77');
      expect(current.agDelayMs, 302);

      // Probe Codex alone and Antigravity alone.
      calls.clear();
      await notifier.probeSingleAiGateway(node, AiGatewayProbeTarget.codex);
      expect(
        calls,
        unorderedEquals([
          openAiTraceProbeUrl,
          openAiModelsProbeUrl,
          openAiIosStatusProbeUrl,
          codexWsProbeUrl,
        ]),
      );
      current = purityMapForProfile(
        container.read(purityDataSourceProvider),
        container.read(currentProfileIdProvider),
      )['US-06']!;
      expect(current.isCxUsable, isTrue);
      expect(current.cxDelayMs, 230);
      expect(current.gmDelayMs, 185);

      calls.clear();
      await notifier.probeSingleAiGateway(
        node,
        AiGatewayProbeTarget.antigravity,
      );
      expect(calls, [antigravityProbeUrl]);
      current = purityMapForProfile(
        container.read(purityDataSourceProvider),
        container.read(currentProfileIdProvider),
      )['US-06']!;
      expect(current.isAgUsable, isTrue);
      expect(current.agDelayMs, 135);
      expect(current.gmDelayMs, 185);
      expect(current.cxDelayMs, 230);
    },
  );

  test(
    'Stage 2 deduplicates heavy gemini.google.com web scans across nodes sharing the same exit IP and region',
    () async {
      var geminiWebHits = 0;
      when(() => core.httpProbe(any())).thenAnswer((invocation) async {
        final p = invocation.positionalArguments.single as HttpProbeParams;
        if (p.url == antigravityProbeUrl) {
          return const HttpProbeResult(
            statusCode: 401,
            delay: 110,
            protocol: 'HTTP/2.0',
          );
        }
        if (p.url == openAiTraceProbeUrl) {
          return const HttpProbeResult(
            statusCode: 200,
            delay: 35,
            body: 'ip=198.51.100.88\nloc=US\nwarp=off\n',
          );
        }
        if (p.url == geminiProbeUrl) {
          geminiWebHits++;
          return const HttpProbeResult(
            statusCode: 200,
            delay: 165,
            url: 'https://gemini.google.com/app',
            body: ',2,1,200,"USA"',
          );
        }
        if (p.url == geminiApiProbeUrl) {
          return const HttpProbeResult(
            statusCode: 400,
            delay: 95,
            protocol: 'HTTP/2.0',
            body: '{"error":{"message":"API key not valid."}}',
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
        if (p.url == codexWsProbeUrl) {
          return const HttpProbeResult(statusCode: 101, delay: 140);
        }
        if (p.url == googleSearchDomainCheckUrl) {
          return const HttpProbeResult(statusCode: 200, body: '.google.com');
        }
        return const HttpProbeResult(error: 'failed');
      });

      final container = ProviderContainer(
        overrides: [
          coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
          currentProfileIdProvider.overrideWithBuild((_, _) => 77),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(proxiesActionProvider.notifier);
      notifier.calibrationRoundGap = Duration.zero;
      await notifier.probeAiProxies(
        ['US-1', 'US-2', 'US-3'],
        enableFastFunnel: true,
        forceRefresh: true,
      );

      // All 3 US nodes share exit IP 198.51.100.88 -> heavy Gemini web page
      // must be fetched only ONCE instead of 3 times!
      expect(geminiWebHits, 1);

      final purities = purityMapForProfile(
        container.read(purityDataSourceProvider),
        77,
      );
      for (final name in ['US-1', 'US-2', 'US-3']) {
        final item = purities[name]!;
        expect(item.isAgUsable, isTrue);
        expect(item.isGmUsable, isTrue);
        expect(item.isCxUsable, isTrue);
        expect(item.gmRegion, 'US');
        expect(item.gmApiOk, isTrue);
        expect(item.agH2Ok, isTrue);
        expect(item.cxWsOk, isTrue);
        expect(item.cxWarp, isFalse);
      }
    },
  );

  test(
    'purityTestPageGroup on AI-Antigravity probes only Antigravity and preserves cached GM/CX',
    () async {
      final calledUrls = <String>{};
      when(() => core.httpProbe(any())).thenAnswer((invocation) async {
        final p = invocation.positionalArguments.single as HttpProbeParams;
        calledUrls.add(p.url);
        if (p.url == antigravityProbeUrl) {
          return const HttpProbeResult(
            statusCode: 401,
            delay: 88,
            protocol: 'HTTP/2.0',
          );
        }
        return const HttpProbeResult(error: 'unexpected');
      });

      const groups = [
        Group(
          name: 'AI-Antigravity',
          type: GroupType.Selector,
          hidden: false,
          all: [Proxy(name: 'US-01', type: 'VLESS')],
        ),
      ];
      final container = ProviderContainer(
        overrides: [
          coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
          currentProfileIdProvider.overrideWithBuild((_, _) => 81),
          groupsProvider.overrideWithValue(groups),
        ],
      );
      addTearDown(container.dispose);

      container.read(purityDataSourceProvider.notifier).setPurities([
        ProxyPurity(
          profileId: 81,
          proxyName: 'US-01',
          agAvailable: false,
          gmAvailable: true,
          gmDelayMs: 175,
          gmRegion: 'US',
          googleRegion: 'US',
          googleGeminiAvailable: true,
          cxAvailable: true,
          cxDelayMs: 210,
          cxRegion: 'US',
          checkedAt: DateTime(2026),
        ),
      ]);

      final notifier = container.read(proxiesActionProvider.notifier);
      notifier.calibrationRoundGap = Duration.zero;
      notifier.fastProbeRetryGap = Duration.zero;
      await notifier.purityTestPageGroup('AI-Antigravity');

      expect(calledUrls, {antigravityProbeUrl});
      final result = purityMapForProfile(
        container.read(purityDataSourceProvider),
        81,
      )['US-01']!;
      expect(result.isAgUsable, isTrue);
      expect(result.agDelayMs, 88);
      expect(result.isGmUsable, isTrue);
      expect(result.gmDelayMs, 175);
      expect(result.gmRegion, 'US');
      expect(result.isCxUsable, isTrue);
      expect(result.cxDelayMs, 210);
      expect(result.cxRegion, 'US');
    },
  );

  test(
    'purityTestPageGroup on AI-Gemini probes only Gemini and preserves cached AG/CX',
    () async {
      final calledUrls = <String>{};
      when(() => core.httpProbe(any())).thenAnswer((invocation) async {
        final p = invocation.positionalArguments.single as HttpProbeParams;
        calledUrls.add(p.url);
        if (p.url == geminiApiProbeUrl) {
          return const HttpProbeResult(
            statusCode: 400,
            delay: 90,
            protocol: 'HTTP/2.0',
            body: '{"error":{"message":"API key not valid."}}',
          );
        }
        if (p.url == geminiProbeUrl) {
          return const HttpProbeResult(
            statusCode: 200,
            delay: 150,
            url: 'https://gemini.google.com/app',
            body: ',2,1,200,"USA"',
          );
        }
        if (p.url == googleSearchDomainCheckUrl) {
          return const HttpProbeResult(statusCode: 200, body: '.google.com');
        }
        return const HttpProbeResult(error: 'unexpected');
      });

      const groups = [
        Group(
          name: 'AI-Gemini',
          type: GroupType.Selector,
          hidden: false,
          all: [Proxy(name: 'US-02', type: 'VLESS')],
        ),
      ];
      final container = ProviderContainer(
        overrides: [
          coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
          currentProfileIdProvider.overrideWithBuild((_, _) => 82),
          groupsProvider.overrideWithValue(groups),
        ],
      );
      addTearDown(container.dispose);

      container.read(purityDataSourceProvider.notifier).setPurities([
        ProxyPurity(
          profileId: 82,
          proxyName: 'US-02',
          agAvailable: true,
          agDelayMs: 66,
          cxAvailable: true,
          cxDelayMs: 195,
          cxRegion: 'SG',
          checkedAt: DateTime(2026),
        ),
      ]);

      final notifier = container.read(proxiesActionProvider.notifier);
      notifier.calibrationRoundGap = Duration.zero;
      notifier.fastProbeRetryGap = Duration.zero;
      await notifier.purityTestPageGroup('AI-Gemini');

      expect(calledUrls.contains(antigravityProbeUrl), isFalse);
      expect(calledUrls.contains(openAiTraceProbeUrl), isFalse);
      expect(calledUrls.contains(openAiModelsProbeUrl), isFalse);
      expect(calledUrls.contains(geminiApiProbeUrl), isTrue);
      expect(calledUrls.contains(geminiProbeUrl), isTrue);

      final result = purityMapForProfile(
        container.read(purityDataSourceProvider),
        82,
      )['US-02']!;
      expect(result.isGmUsable, isTrue);
      expect(result.gmRegion, 'US');
      expect(result.isAgUsable, isTrue);
      expect(result.agDelayMs, 66);
      expect(result.isCxUsable, isTrue);
      expect(result.cxDelayMs, 195);
      expect(result.cxRegion, 'SG');
    },
  );

  test(
    'purityTestPageGroup on AI-OpenAI probes only OpenAI and preserves cached AG/GM',
    () async {
      final calledUrls = <String>{};
      when(() => core.httpProbe(any())).thenAnswer((invocation) async {
        final p = invocation.positionalArguments.single as HttpProbeParams;
        calledUrls.add(p.url);
        if (p.url == openAiTraceProbeUrl) {
          return const HttpProbeResult(
            statusCode: 200,
            delay: 40,
            body: 'ip=198.51.100.33\nloc=JP\nwarp=off\n',
          );
        }
        if (p.url == openAiModelsProbeUrl) {
          return const HttpProbeResult(statusCode: 401, delay: 140);
        }
        if (p.url == openAiIosStatusProbeUrl) {
          return const HttpProbeResult(
            statusCode: 200,
            delay: 160,
            body: '{"status":"normal"}',
          );
        }
        if (p.url == codexWsProbeUrl) {
          return const HttpProbeResult(statusCode: 101, delay: 120);
        }
        return const HttpProbeResult(error: 'unexpected');
      });

      const groups = [
        Group(
          name: 'AI-OpenAI',
          type: GroupType.Selector,
          hidden: false,
          all: [Proxy(name: 'JP-01', type: 'VLESS')],
        ),
      ];
      final container = ProviderContainer(
        overrides: [
          coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
          currentProfileIdProvider.overrideWithBuild((_, _) => 83),
          groupsProvider.overrideWithValue(groups),
        ],
      );
      addTearDown(container.dispose);

      container.read(purityDataSourceProvider.notifier).setPurities([
        ProxyPurity(
          profileId: 83,
          proxyName: 'JP-01',
          agAvailable: true,
          agDelayMs: 72,
          gmAvailable: true,
          gmDelayMs: 118,
          gmRegion: 'JP',
          googleRegion: 'JP',
          googleGeminiAvailable: true,
          checkedAt: DateTime(2026),
        ),
      ]);

      final notifier = container.read(proxiesActionProvider.notifier);
      notifier.calibrationRoundGap = Duration.zero;
      notifier.fastProbeRetryGap = Duration.zero;
      await notifier.purityTestPageGroup('AI-OpenAI');

      expect(calledUrls.contains(antigravityProbeUrl), isFalse);
      expect(calledUrls.contains(geminiProbeUrl), isFalse);
      expect(calledUrls.contains(geminiApiProbeUrl), isFalse);
      expect(calledUrls.contains(openAiTraceProbeUrl), isTrue);
      expect(calledUrls.contains(openAiModelsProbeUrl), isTrue);
      expect(calledUrls.contains(openAiIosStatusProbeUrl), isTrue);

      final result = purityMapForProfile(
        container.read(purityDataSourceProvider),
        83,
      )['JP-01']!;
      expect(result.isCxUsable, isTrue);
      expect(result.cxRegion, 'JP');
      expect(result.cxWsOk, isTrue);
      expect(result.isAgUsable, isTrue);
      expect(result.agDelayMs, 72);
      expect(result.isGmUsable, isTrue);
      expect(result.gmDelayMs, 118);
      expect(result.gmRegion, 'JP');
    },
  );
}
