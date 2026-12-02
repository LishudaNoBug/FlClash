import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/proxies/list.dart';
import 'package:fl_clash/views/proxies/proxies.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/glyph_finders.dart';
import '../helpers/host_scaffold.dart';
import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

const _testUrl = 'https://www.gstatic.com/generate_204';

class _RecordingProxyAction extends ProxiesAction {
  static final List<String> delayTests = [];

  @override
  Future<void> proxyDelayTest(
    Proxy proxy, [
    String? testUrl,
    int? previewProfileId,
  ]) async {
    delayTests.add(proxy.name);
  }
}

void main() {
  setUp(() {
    _RecordingProxyAction.delayTests.clear();
  });

  testWidgets(
    'Windows loose + compact card displays AG/GM/CX delays, composite AI delay, URLTest delay, and purity summary without overflow',
    (tester) async {
      // 1300px wide -> 5 columns in loose layout (~250px/card, matching desktop screenshot).
      tester.view.physicalSize = const Size(1300, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const node1 = Proxy(name: 'US AI Fast 1', type: 'Hysteria2');
      const node2 = Proxy(name: 'US Long Proto 4-Digit', type: 'Shadowsocks');
      const mainGroup = Group(
        name: 'Proxies',
        type: GroupType.Selector,
        testUrl: _testUrl,
        all: [node1, node2],
      );
      final profile = Profile.normal().copyWith(unfoldSet: {'Proxies'});

      final container = ProviderContainer(
        overrides: [
          viewModeProvider.overrideWithValue(ViewMode.desktop),
          currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
          profilesProvider.overrideWith(() => TestProfiles([profile])),
          currentGroupsStateProvider.overrideWithValue(
            const GroupsState(value: [mainGroup]),
          ),
          proxiesActionProvider.overrideWith(_RecordingProxyAction.new),
          delayDataSourceProvider.overrideWithBuild(
            (_, _) => {
              _testUrl: {'US AI Fast 1': 88, 'US Long Proto 4-Digit': 1703},
            },
          ),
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
              cardType: ProxyCardType.compact,
            ),
          );
      container.read(purityDataSourceProvider.notifier).setPurities([
        ProxyPurity(
          proxyName: 'US AI Fast 1',
          exitIp: '203.0.113.10',
          ipQuality: const IpQuality(
            ip: '203.0.113.10',
            source: IpQualitySource.proxyCheck,
            type: IpType.hosting,
          ),
          score: 31,
          agAvailable: true,
          agDelayMs: 110,
          gmAvailable: true,
          gmDelayMs: 160,
          gmRegion: 'US',
          cxAvailable: true,
          cxDelayMs: 210,
          cxRegion: 'US',
          checkedAt: DateTime(2026, 11, 24),
        ),
        ProxyPurity(
          proxyName: 'US Long Proto 4-Digit',
          exitIp: '203.0.113.11',
          ipQuality: const IpQuality(
            ip: '203.0.113.11',
            source: IpQualitySource.proxyCheck,
            type: IpType.residential,
          ),
          score: 92,
          agAvailable: true,
          agDelayMs: 1120,
          gmAvailable: true,
          gmDelayMs: 1480,
          gmRegion: 'US',
          cxAvailable: true,
          cxDelayMs: 1890,
          cxRegion: 'US',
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

      // Node 1: all 3 per-service delays, URLTest delay (88), AI composite delay (148ms), purity summary.
      expect(find.text('AG 110'), findsOneWidget);
      expect(find.text('GM·US 160'), findsOneWidget);
      expect(find.text('CX 210'), findsOneWidget);
      expect(find.text('88'), findsOneWidget);
      expect(find.text('148ms'), findsOneWidget);
      expect(find.text('机房 · 31分'), findsOneWidget);

      // Node 2: 4-digit delays + long protocol name still render cleanly with zero overflow.
      expect(find.text('AG 1120'), findsOneWidget);
      expect(find.text('GM·US 1480'), findsOneWidget);
      expect(find.text('CX 1890'), findsOneWidget);
      expect(find.text('1703'), findsOneWidget);
      expect(find.text('1403ms'), findsOneWidget);
      expect(find.text('住宅 · 92分'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Tapping the URLTest delay triggers URLTest delay re-check.
      await tester.tap(find.text('88'));
      await tester.pump();
      expect(_RecordingProxyAction.delayTests, ['US AI Fast 1']);

      // Switching cardType to standard disables full-info compact mode.
      container
          .read(proxiesStyleSettingProvider.notifier)
          .update((state) => state.copyWith(cardType: ProxyCardType.standard));
      await tester.pumpAndSettle();

      expect(find.text('AG 110'), findsNothing);
      expect(find.text('AG'), findsWidgets);
      expect(find.text('148ms'), findsNothing);
      expect(find.text('88 ms'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Windows proxies menu marks loose + compact as best full-info layout and applies it in one tap',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const group = Group(
        name: 'Proxies',
        type: GroupType.Selector,
        all: [Proxy(name: 'US 1', type: 'Trojan')],
      );
      final profile = Profile.normal().copyWith(currentGroupName: 'Proxies');
      final container = ProviderContainer(
        overrides: [
          viewModeProvider.overrideWithValue(ViewMode.desktop),
          currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
          profilesProvider.overrideWith(() => TestProfiles([profile])),
          currentGroupsStateProvider.overrideWithValue(
            const GroupsState(value: [group]),
          ),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container.read(groupsProvider.notifier).value = const [group];
      container
          .read(proxiesStyleSettingProvider.notifier)
          .update(
            (state) => state.copyWith(
              layout: ProxiesLayout.standard,
              cardType: ProxyCardType.standard,
            ),
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(child: ProxiesView()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byGlyph(AppGlyphs.more));
      await tester.pumpAndSettle();

      expect(find.text('最佳全信息布局'), findsOneWidget);
      expect(find.text('宽松布局 + 紧凑尺寸（显示最全推荐）'), findsOneWidget);

      await tester.tap(find.text('最佳全信息布局'));
      await tester.pumpAndSettle();

      final updated = container.read(proxiesStyleSettingProvider);
      expect(updated.layout, ProxiesLayout.loose);
      expect(updated.cardType, ProxyCardType.compact);
      expect(tester.takeException(), isNull);
    },
  );
}
