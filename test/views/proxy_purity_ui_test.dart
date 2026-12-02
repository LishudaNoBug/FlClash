import 'package:fl_clash/common/ai_probe.dart';
import 'package:fl_clash/common/ai_service_status.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/ip_quality/purity_tags.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/proxies/card.dart';
import 'package:fl_clash/views/proxies/list.dart';
import 'package:fl_clash/views/proxies/proxies.dart';
import 'package:fl_clash/widgets/widgets.dart'
    show ActivityIndicator, HoverTooltip;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/glyph_finders.dart';
import '../helpers/host_scaffold.dart';
import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

class _RecordingPurityAction extends ProxiesAction {
  static final List<String> groupTests = [];
  static final List<String> proxyTests = [];
  static final List<String> lazyIpQualityLoads = [];
  static final List<(String, AiGatewayProbeTarget)> singleAiProbes = [];

  @override
  Future<void> purityTestPageGroup(
    String groupName, {
    bool matchSearch = true,
    int? previewProfileId,
    AiGatewayProbeTarget? target,
  }) async {
    groupTests.add(groupName);
  }

  @override
  Future<void> proxyPurityTest(
    Proxy proxy, {
    bool forceRefresh = true,
    bool includeIpQuality = false,
    int? previewProfileId,
  }) async {
    proxyTests.add(proxy.name);
  }

  @override
  Future<void> probeSingleAiGateway(
    Proxy proxy,
    AiGatewayProbeTarget target, {
    int? previewProfileId,
  }) async {
    singleAiProbes.add((proxy.name, target));
  }

  @override
  Future<void> ensureProxyIpQuality(
    String proxyName, {
    bool forceRefresh = false,
    int? previewProfileId,
  }) async {
    lazyIpQualityLoads.add(proxyName);
  }
}

void main() {
  setUp(() {
    _RecordingPurityAction.groupTests.clear();
    _RecordingPurityAction.proxyTests.clear();
    _RecordingPurityAction.lazyIpQualityLoads.clear();
    _RecordingPurityAction.singleAiProbes.clear();
  });

  testWidgets(
    'shows purity action beside bolt in list header and renders compact purity details in loose layout',
    (tester) async {
      tester.view.physicalSize = const Size(420, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const nested = Proxy(name: 'US', type: 'Selector');
      const cleanNode = Proxy(name: 'US Premium 1', type: 'Trojan');
      const dirtyNode = Proxy(name: 'US Standard 8', type: 'Trojan');
      const mainGroup = Group(
        name: 'Proxies',
        type: GroupType.Selector,
        all: [nested, cleanNode, dirtyNode],
      );
      const subGroup = Group(
        name: 'US',
        type: GroupType.Selector,
        all: [cleanNode],
      );
      final groups = [mainGroup, subGroup];
      final profile = Profile.normal().copyWith(unfoldSet: {'Proxies'});

      final container = ProviderContainer(
        overrides: [
          viewModeProvider.overrideWithValue(ViewMode.mobile),
          currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
          profilesProvider.overrideWith(() => TestProfiles([profile])),
          currentGroupsStateProvider.overrideWithValue(
            GroupsState(value: groups),
          ),
          proxiesActionProvider.overrideWith(_RecordingPurityAction.new),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container.read(groupsProvider.notifier).value = groups;
      container
          .read(proxiesStyleSettingProvider.notifier)
          .update(
            (state) => state.copyWith(
              type: ProxiesType.list,
              layout: ProxiesLayout.loose,
              cardType: ProxyCardType.compact,
            ),
          );
      container.read(purityDataSourceProvider.notifier).setPurities([
        ProxyPurity(
          proxyName: 'US Premium 1',
          exitIp: '23.132.124.130',
          exitCountryCode: 'US',
          ipQuality: const IpQuality(
            ip: '23.132.124.130',
            source: IpQualitySource.proxyCheck,
            type: IpType.residential,
            organization: 'AT&T Enterprises, LLC',
            isp: 'AT&T Enterprises, LLC',
            countryCode: 'US',
            asn: 7018,
          ),
          googleReachable: true,
          googleRegion: 'US',
          googleGeminiAvailable: true,
          score: 100,
          checkedAt: DateTime(2026, 11, 23),
        ),
        ProxyPurity(
          proxyName: 'US Standard 8',
          exitIp: '38.181.82.187',
          exitCountryCode: 'US',
          ipQuality: const IpQuality(
            ip: '38.181.82.187',
            source: IpQualitySource.scamalytics,
            type: IpType.hosting,
            organization: 'Stacks Inc',
            countryCode: 'US',
            isVpn: true,
            isBlacklisted: true,
            riskScore: 66,
          ),
          googleReachable: true,
          googleSearchBlocked: true,
          googleRegion: 'US',
          score: 0,
          checkedAt: DateTime(2026, 11, 23),
        ),
      ]);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TestApp(
            homeBuilder: (child) => HostScaffold(body: child),
            child: const ProxiesListView(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final purityButton = find.descendant(
        of: find.byType(ListHeader).first,
        matching: find.byGlyph(AppGlyphs.radar),
      );
      expect(purityButton, findsOneWidget);

      await tester.tap(purityButton);
      await tester.pump();
      expect(_RecordingPurityAction.groupTests, ['Proxies']);

      expect(find.text('100分'), findsOneWidget);
      expect(find.text('住宅'), findsOneWidget);
      expect(find.text('纯净'), findsOneWidget);
      expect(find.text('0分'), findsOneWidget);
      expect(find.text('黑名单'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('100分'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('展开明细'));
      await tester.tap(find.text('展开明细'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('23.132.124.130'));
      expect(find.text('23.132.124.130'), findsOneWidget);
      expect(find.text('AT&T Enterprises, LLC'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('tab view exposes purity action in app bar menu', (tester) async {
    tester.view.physicalSize = const Size(500, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const group = Group(
      name: 'Google',
      type: GroupType.Selector,
      all: [Proxy(name: 'US 1', type: 'Trojan')],
    );
    final profile = Profile.normal().copyWith(currentGroupName: 'Google');
    final container = ProviderContainer(
      overrides: [
        currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        currentGroupsStateProvider.overrideWithValue(
          const GroupsState(value: [group]),
        ),
        proxiesActionProvider.overrideWith(_RecordingPurityAction.new),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(groupsProvider.notifier).value = const [group];
    container
        .read(proxiesStyleSettingProvider.notifier)
        .update((state) => state.copyWith(type: ProxiesType.tab));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(child: ProxiesView()),
      ),
    );
    await tester.pumpAndSettle();

    final directPurityButton = find.byTooltip('纯净度检测');
    if (directPurityButton.evaluate().isNotEmpty) {
      await tester.tap(directPurityButton.first);
      await tester.pumpAndSettle();
    } else {
      await tester.tap(find.byGlyph(AppGlyphs.more));
      await tester.pumpAndSettle();
      final tabPurityItem = find.text('纯净度检测');
      expect(tabPurityItem, findsOneWidget);
      await tester.tap(tabPurityItem);
      await tester.pumpAndSettle();
    }
    expect(_RecordingPurityAction.groupTests, ['Google']);
  });

  testWidgets(
    'shows per-node purity button beside delay test in standard layout and opens details once scored',
    (tester) async {
      tester.view.physicalSize = const Size(500, 840);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const nested = Proxy(name: 'JP', type: 'Selector');
      const untestedNode = Proxy(name: 'JP Node 1', type: 'Trojan');
      const testedNode = Proxy(name: 'US Node 1', type: 'Trojan');
      const mainGroup = Group(
        name: 'Proxies',
        type: GroupType.Selector,
        all: [nested, untestedNode, testedNode],
      );
      const subGroup = Group(
        name: 'JP',
        type: GroupType.Selector,
        all: [untestedNode],
      );
      final groups = [mainGroup, subGroup];
      final profile = Profile.normal().copyWith(unfoldSet: {'Proxies'});

      final container = ProviderContainer(
        overrides: [
          viewModeProvider.overrideWithValue(ViewMode.mobile),
          currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
          profilesProvider.overrideWith(() => TestProfiles([profile])),
          currentGroupsStateProvider.overrideWithValue(
            GroupsState(value: groups),
          ),
          proxiesActionProvider.overrideWith(_RecordingPurityAction.new),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container.read(groupsProvider.notifier).value = groups;
      container
          .read(proxiesStyleSettingProvider.notifier)
          .update(
            (state) => state.copyWith(
              type: ProxiesType.list,
              layout: ProxiesLayout.standard,
              cardType: ProxyCardType.standard,
            ),
          );
      container.read(purityDataSourceProvider.notifier).setPurities([
        ProxyPurity(
          proxyName: 'US Node 1',
          exitIp: '23.132.124.130',
          exitCountryCode: 'US',
          ipQuality: const IpQuality(
            ip: '23.132.124.130',
            source: IpQualitySource.proxyCheck,
            type: IpType.residential,
            organization: 'AT&T Enterprises, LLC',
            countryCode: 'US',
          ),
          googleReachable: true,
          googleRegion: 'US',
          googleGeminiAvailable: true,
          score: 92,
          checkedAt: DateTime(2026, 11, 23),
        ),
      ]);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TestApp(
            homeBuilder: (child) => HostScaffold(body: child),
            child: const ProxiesListView(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final nodeRadarButtons = find.descendant(
        of: find.byType(ProxyCard),
        matching: find.byGlyph(AppGlyphs.radar),
      );
      expect(nodeRadarButtons, findsOneWidget);

      await tester.tap(nodeRadarButtons);
      await tester.pump();
      expect(_RecordingPurityAction.proxyTests, ['JP Node 1']);

      expect(find.text('92分'), findsOneWidget);
      await tester.tap(find.text('92分'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).last, const Offset(0, -300));
      await tester.pumpAndSettle();
      await tester.tap(find.text('展开明细'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).last, const Offset(0, -250));
      await tester.pumpAndSettle();
      expect(find.text('23.132.124.130'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'renders AI gateway pills in loose layout, compact 3-dot badge in standard layout, and split-unlock sheet with lazy purity load',
    (tester) async {
      tester.view.physicalSize = const Size(520, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const aiNode = Proxy(name: 'US AI Fast 1', type: 'Trojan');
      const mainGroup = Group(
        name: 'Proxies',
        type: GroupType.Selector,
        all: [aiNode],
      );
      final profile = Profile.normal().copyWith(unfoldSet: {'Proxies'});

      final container = ProviderContainer(
        overrides: [
          viewModeProvider.overrideWithValue(ViewMode.mobile),
          currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
          profilesProvider.overrideWith(() => TestProfiles([profile])),
          currentGroupsStateProvider.overrideWithValue(
            const GroupsState(value: [mainGroup]),
          ),
          proxiesActionProvider.overrideWith(_RecordingPurityAction.new),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container.read(groupsProvider.notifier).value = const [mainGroup];
      final testUrl = container.read(realTestUrlProvider());
      container.read(delayDataSourceProvider.notifier).setDelays([
        Delay(name: aiNode.name, url: testUrl, value: 88),
      ]);
      container
          .read(proxiesStyleSettingProvider.notifier)
          .update(
            (state) => state.copyWith(
              type: ProxiesType.list,
              layout: ProxiesLayout.loose,
              cardType: ProxyCardType.standard,
            ),
          );
      container
          .read(proxyGroupPrefsProvider.notifier)
          .setSortType(profile.id, 'Proxies', ProxiesSortType.antigravityDelay);
      container.read(purityDataSourceProvider.notifier).setPurities([
        ProxyPurity(
          proxyName: 'US AI Fast 1',
          exitIp: '203.0.113.10',
          agAvailable: true,
          agDelayMs: 110,
          gmAvailable: true,
          gmDelayMs: 160,
          gmRegion: 'US',
          cxAvailable: true,
          cxDelayMs: 210,
          cxRegion: 'US',
          cxExitIp: '198.51.100.99',
          checkedAt: DateTime(2026, 11, 24),
        ),
      ]);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TestApp(
            homeBuilder: (child) => HostScaffold(body: child),
            child: const ProxiesListView(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Loose layout renders AG / GM·US / CX pills and displays matching sort gateway delay (AG 110 ms).
      expect(find.text('AG'), findsOneWidget);
      expect(find.text('GM·US'), findsOneWidget);
      expect(find.text('CX'), findsOneWidget);
      expect(find.text('110 ms'), findsOneWidget);

      // Switching per-group sort switches card delay display to GM (160 ms), CX (210 ms), and URLTest (88 ms).
      Future<void> pickGroupSort(String label) async {
        await tester.tap(
          find.byKey(const ValueKey('group_compact_sort_Proxies')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
      }

      await pickGroupSort('Gemini 延迟');
      expect(find.text('160 ms'), findsOneWidget);
      await pickGroupSort('ChatGPT/Codex 延迟');
      expect(find.text('210 ms'), findsOneWidget);
      await pickGroupSort('URLTest 延迟');
      expect(find.text('88 ms'), findsOneWidget);

      // Per-group filter menu exposes Antigravity / Gemini / ChatGPT/Codex toggles.
      await tester.tap(
        find.byKey(const ValueKey('group_compact_filter_Proxies')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Antigravity'), findsOneWidget);
      expect(find.text('Gemini'), findsOneWidget);
      expect(find.text('ChatGPT/Codex'), findsOneWidget);
      // Dismiss filter menu before tapping card pills.
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();

      final agTooltip = tester.widget<HoverTooltip>(
        find.ancestor(of: find.text('AG'), matching: find.byType(HoverTooltip)),
      );
      expect(agTooltip.message, contains('cloudcode-pa.googleapis.com'));
      expect(tester.takeException(), isNull);

      // Tap card to open sheet -> AI section on top + split-unlock banner + lazy load.
      await tester.tap(find.text('GM·US'));
      await tester.pumpAndSettle();
      expect(find.text('已触发机场后端分流解锁'), findsOneWidget);
      expect(find.text('AI 网关实测'), findsOneWidget);
      expect(find.text('110 ms'), findsOneWidget);
      expect(find.text('US · 160 ms'), findsOneWidget);
      expect(find.text('US · 210 ms'), findsOneWidget);
      expect(_RecordingPurityAction.lazyIpQualityLoads, ['US AI Fast 1']);
      expect(tester.takeException(), isNull);

      // Pop sheet and switch to standard layout -> renders compact 3-dot badge with no overflow.
      Navigator.of(tester.element(find.text('AI 网关实测'))).pop();
      await tester.pumpAndSettle();
      container
          .read(proxiesStyleSettingProvider.notifier)
          .update((state) => state.copyWith(layout: ProxiesLayout.standard));
      await tester.pumpAndSettle();
      expect(find.byType(AiGatewayCompactBadge), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'visually differentiates slow-skipped nodes from unavailable nodes and offers retest in sheet',
    (tester) async {
      tester.view.physicalSize = const Size(520, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const slowNode = Proxy(name: 'US Slow 1', type: 'Trojan');
      const deadNode = Proxy(name: 'US Dead 2', type: 'Trojan');
      const mainGroup = Group(
        name: 'Proxies',
        type: GroupType.Selector,
        all: [slowNode, deadNode],
      );
      final profile = Profile.normal().copyWith(unfoldSet: {'Proxies'});

      final container = ProviderContainer(
        overrides: [
          viewModeProvider.overrideWithValue(ViewMode.mobile),
          currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
          profilesProvider.overrideWith(() => TestProfiles([profile])),
          currentGroupsStateProvider.overrideWithValue(
            const GroupsState(value: [mainGroup]),
          ),
          proxiesActionProvider.overrideWith(_RecordingPurityAction.new),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container.read(groupsProvider.notifier).value = const [mainGroup];
      container
          .read(proxiesStyleSettingProvider.notifier)
          .update(
            (state) => state.copyWith(
              type: ProxiesType.list,
              layout: ProxiesLayout.loose,
              cardType: ProxyCardType.standard,
            ),
          );
      container.read(purityDataSourceProvider.notifier).setPurities([
        ProxyPurity(
          profileId: profile.id,
          proxyName: 'US Slow 1',
          agAvailable: false,
          agDelayMs: 1120,
          gmAvailable: false,
          cxAvailable: false,
          isSlowFiltered: true,
          checkedAt: DateTime(2026, 11, 24),
        ),
        ProxyPurity(
          profileId: profile.id,
          proxyName: 'US Dead 2',
          agAvailable: false,
          gmAvailable: false,
          cxAvailable: false,
          isSlowFiltered: false,
          error: 'timeout',
          checkedAt: DateTime(2026, 11, 24),
        ),
      ]);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TestApp(
            homeBuilder: (child) => HostScaffold(body: child),
            child: const ProxiesListView(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Slow-skipped node renders the inline "延迟高跳过" label and bordered pills,
      // while the unavailable node renders plain flat grey pills without border.
      expect(find.text('延迟高跳过'), findsOneWidget);

      final slowCard = find.ancestor(
        of: find.text('US Slow 1'),
        matching: find.byType(ProxyCard),
      );
      final deadCard = find.ancestor(
        of: find.text('US Dead 2'),
        matching: find.byType(ProxyCard),
      );
      final slowAgTag = tester.widget<PurityTag>(
        find.descendant(of: slowCard, matching: find.byType(PurityTag)).first,
      );
      final deadAgTag = tester.widget<PurityTag>(
        find.descendant(of: deadCard, matching: find.byType(PurityTag)).first,
      );
      expect(slowAgTag.borderColor, isNotNull);
      expect(deadAgTag.borderColor, isNull);
      expect(slowAgTag.foreground, isNot(equals(deadAgTag.foreground)));

      // Tapping slow-skipped node opens sheet with explicit "重新实测" button.
      await tester.tap(find.text('延迟高跳过'));
      await tester.pumpAndSettle();
      expect(find.text('重新实测'), findsOneWidget);
      await tester.tap(find.text('重新实测'));
      await tester.pump();
      expect(_RecordingPurityAction.proxyTests, ['US Slow 1']);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'purity detail sheet exposes individual probe buttons for AG, Gemini, Codex, and OpenAI exit IP',
    (tester) async {
      tester.view.physicalSize = const Size(520, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const node = Proxy(name: 'US-06', type: 'Vless');
      const mainGroup = Group(
        name: 'Proxies',
        type: GroupType.Selector,
        all: [node],
      );
      final profile = Profile.normal().copyWith(unfoldSet: {'Proxies'});

      final container = ProviderContainer(
        overrides: [
          viewModeProvider.overrideWithValue(ViewMode.mobile),
          currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
          profilesProvider.overrideWith(() => TestProfiles([profile])),
          currentGroupsStateProvider.overrideWithValue(
            const GroupsState(value: [mainGroup]),
          ),
          proxiesActionProvider.overrideWith(_RecordingPurityAction.new),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container.read(groupsProvider.notifier).value = const [mainGroup];
      container
          .read(proxiesStyleSettingProvider.notifier)
          .update(
            (state) => state.copyWith(
              type: ProxiesType.list,
              layout: ProxiesLayout.loose,
              cardType: ProxyCardType.standard,
            ),
          );
      container.read(purityDataSourceProvider.notifier).setPurities([
        ProxyPurity(
          profileId: profile.id,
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

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TestApp(
            homeBuilder: (child) => HostScaffold(body: child),
            child: const ProxiesListView(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('AG'));
      await tester.pumpAndSettle();

      final agButton = find.byKey(
        const ValueKey('ai_probe_single_antigravity'),
      );
      final gmButton = find.byKey(const ValueKey('ai_probe_single_gemini'));
      final cxButton = find.byKey(const ValueKey('ai_probe_single_codex'));
      final ipButton = find.byKey(
        const ValueKey('ai_probe_single_openAiExitIp'),
      );
      expect(agButton, findsOneWidget);
      expect(gmButton, findsOneWidget);
      expect(cxButton, findsOneWidget);
      expect(ipButton, findsOneWidget);

      await tester.tap(agButton);
      await tester.tap(gmButton);
      await tester.tap(cxButton);
      await tester.tap(ipButton);
      await tester.pump();

      expect(_RecordingPurityAction.singleAiProbes, [
        ('US-06', AiGatewayProbeTarget.antigravity),
        ('US-06', AiGatewayProbeTarget.gemini),
        ('US-06', AiGatewayProbeTarget.codex),
        ('US-06', AiGatewayProbeTarget.openAiExitIp),
      ]);

      // Per-row loading spinner only replaces the active target's button icon.
      final gmKey = aiGatewayProbeKey(
        profile.id,
        node.name,
        AiGatewayProbeTarget.gemini,
      );
      container.read(loadingAiGatewayProbesProvider.notifier).add(gmKey);
      await tester.pump();
      expect(
        find.descendant(of: gmButton, matching: find.byType(ActivityIndicator)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: agButton, matching: find.byType(ActivityIndicator)),
        findsNothing,
      );

      container.read(loadingAiGatewayProbesProvider.notifier).remove(gmKey);
      await tester.pump();
      expect(
        find.descendant(of: gmButton, matching: find.byType(ActivityIndicator)),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'purity detail sheet shows official outage banner, live telemetry, handshake summary, and deep stability button',
    (tester) async {
      tester.view.physicalSize = const Size(520, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const node = Proxy(name: 'JP-Pro', type: 'Vless');
      const mainGroup = Group(
        name: 'Proxies',
        type: GroupType.Selector,
        all: [node],
      );
      final profile = Profile.normal().copyWith(unfoldSet: {'Proxies'});

      final container = ProviderContainer(
        overrides: [
          viewModeProvider.overrideWithValue(ViewMode.mobile),
          currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
          profilesProvider.overrideWith(() => TestProfiles([profile])),
          currentGroupsStateProvider.overrideWithValue(
            const GroupsState(value: [mainGroup]),
          ),
          proxiesActionProvider.overrideWith(_RecordingPurityAction.new),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container.read(groupsProvider.notifier).value = const [mainGroup];
      container
          .read(proxiesStyleSettingProvider.notifier)
          .update(
            (state) => state.copyWith(
              type: ProxiesType.list,
              layout: ProxiesLayout.loose,
              cardType: ProxyCardType.standard,
            ),
          );
      container.read(purityDataSourceProvider.notifier).setPurities([
        ProxyPurity(
          profileId: profile.id,
          proxyName: 'JP-Pro',
          exitIp: '203.0.113.55',
          agAvailable: true,
          agDelayMs: 120,
          agHandshakeMs: 185,
          agH2Ok: true,
          gmAvailable: true,
          gmDelayMs: 110,
          cxAvailable: true,
          cxDelayMs: 145,
          checkedAt: DateTime(2026, 11, 26),
        ),
      ]);
      container
          .read(aiOfficialStatusProvider.notifier)
          .seed(
            AiOfficialServiceStatus(
              openAiHealth: OfficialServiceHealth.outage,
              openAiDescription: 'Elevated error rates',
              googleHealth: OfficialServiceHealth.operational,
              checkedAt: DateTime(2026, 11, 26),
            ),
          );
      container
          .read(aiLiveTelemetryProvider.notifier)
          .seed(
            const AiTelemetrySnapshot(
              items: [
                AiNodeLiveStats(
                  proxyName: 'JP-Pro',
                  track: 'antigravity',
                  healthyConns: 9,
                  abortedConns: 1,
                  retransPct: 3,
                  hasRetrans: true,
                  tcpRttMs: 95,
                  timeoutEpisodes: 0,
                  lastSeenMs: 1700000000000,
                ),
              ],
            ),
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TestApp(
            homeBuilder: (child) => HostScaffold(body: child),
            child: const ProxiesListView(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('AG'));
      await tester.pumpAndSettle();

      expect(find.textContaining('OpenAI 官服当前存在服务异常'), findsOneWidget);
      expect(find.textContaining('握手 185ms'), findsOneWidget);
      expect(find.textContaining('重传 3%'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('ai_deep_stability_check')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
