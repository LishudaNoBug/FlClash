import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/layout.dart';
import 'package:fl_clash/views/dashboard/widgets/card.dart';
import 'package:fl_clash/views/dashboard/widgets/proxy_groups.dart';
import 'package:fl_clash/views/proxies/group_controls.dart';
import 'package:fl_clash/views/proxies/group_tabs.dart';
import 'package:fl_clash/views/proxies/proxies.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/glyph_finders.dart';
import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';
import '../../helpers/host_scaffold.dart';

class _RecordingRetestAction extends ProxiesAction {
  final List<List<String>> calls = [];
  final List<String> delayTests = [];

  @override
  Future<void> retestDisplayedGroupNodes(List<Group> displayedGroups) async {
    calls.add([for (final group in displayedGroups) group.name]);
  }

  @override
  Future<void> proxyDelayTest(
    Proxy proxy, [
    String? testUrl,
    int? previewProfileId,
  ]) async {
    delayTests.add(proxy.name);
  }
}

const _testUrl = 'https://test.example/generate_204';

Group _group(
  String name,
  List<String> proxies, {
  String? now,
  String proxyType = 'ss',
}) => Group(
  type: GroupType.Selector,
  name: name,
  hidden: false,
  now: now,
  testUrl: _testUrl,
  all: [for (final proxy in proxies) Proxy(name: proxy, type: proxyType)],
);

void main() {
  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(
          () => TestProfiles([
            const Profile(
              id: 1,
              label: 'P1',
              autoUpdateDuration: Duration.zero,
            ),
          ]),
        ),
        coreStatusProvider.overrideWithBuild((_, _) => CoreStatus.connected),
      ],
    );
    globalState.container = container;
    container.listen(groupsProvider, (_, _) {});
    container.read(currentProfileIdProvider.notifier).value = 1;
    container.listen(proxiesStyleSettingProvider, (_, _) {});
    container
        .read(proxiesStyleSettingProvider.notifier)
        .update((state) => state.copyWith(type: ProxiesType.tab));
  });

  tearDown(() => container.dispose());

  Future<void> pumpCard(
    WidgetTester tester, {
    DashboardDensity density = DashboardDensity.standard,
    Size size = const Size(1200, 1000),
    double? width,
    double height = 92,
    Widget card = const ProxyGroupsCard(),
  }) async {
    container.read(viewSizeProvider.notifier).value = size;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final desktop = density.isDesktop;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          child: HostScaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width ?? (desktop ? 1000 : 360),
                height: desktop ? height : null,
                child: DashboardDensityScope(
                  density: density,
                  scale: 1,
                  child: card,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Finder name(String text) => find.text(text, findRichText: true);

  Finder inSheet(Finder finder) =>
      find.descendant(of: find.byType(ProxiesView), matching: finder);

  testWidgets('without groups both cards say why', (tester) async {
    await pumpCard(tester);
    expect(find.text('暂无策略组'), findsOneWidget);

    await pumpCard(tester, density: DashboardDensity.mobile);
    expect(find.text('暂无策略组'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the desktop summary says why in the main group\'s place', (
    tester,
  ) async {
    container.read(coreStatusProvider.notifier).value = CoreStatus.disconnected;
    await pumpCard(tester, height: 120, card: const ProxyGroupsSummaryCard());

    expect(find.text('内核未运行'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the desktop summary counts the groups instead of showing the '
      'main one', (tester) async {
    container.read(groupsProvider.notifier).value = [
      _group('Auto', ['HK-01', 'SG-01'], now: 'HK-01'),
      _group('Media', ['JP-01'], now: 'JP-01'),
    ];
    await pumpCard(
      tester,
      density: DashboardDensity.compact,
      height: 112,
      card: const ProxyGroupsSummaryCard(),
    );

    expect(find.text('2 个', findRichText: true), findsOneWidget);
    expect(name('HK-01'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('策略组'));
    await tester.pumpAndSettle();
    expect(inSheet(name('SG-01')), findsOneWidget);
  });

  testWidgets('the phone card counts the groups as the desktop summary does', (
    tester,
  ) async {
    container.read(groupsProvider.notifier).value = [
      _group('Auto', ['HK-01'], now: 'HK-01'),
      _group('Media', ['JP-01'], now: 'JP-01'),
    ];
    await pumpCard(
      tester,
      density: DashboardDensity.mobile,
      card: const ProxyGroupsSummaryCard(),
    );

    expect(find.text('2 个', findRichText: true), findsOneWidget);
    expect(name('Auto'), findsNothing);
    expect(name('HK-01'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byType(ProxyGroupsSummaryCard));
    await tester.pumpAndSettle();
    expect(inSheet(name('HK-01')), findsOneWidget);
  });

  testWidgets('a stopped Core is named instead of an empty list', (
    tester,
  ) async {
    container.read(coreStatusProvider.notifier).value = CoreStatus.disconnected;
    await pumpCard(tester);

    expect(find.text('内核未运行'), findsOneWidget);
  });

  testWidgets(
    'the desktop card omits the title and count chip and lists groups in one '
    'horizontal row',
    (tester) async {
      container.read(groupsProvider.notifier).value = [
        for (var index = 0; index < 3; index++)
          _group('G$index', ['N$index'], now: 'N$index'),
      ];
      container
          .read(appSettingProvider.notifier)
          .update(
            (state) => state.copyWith(
              dashboardProxyGroups: const {
                '1': ['G0', 'G1', 'G2'],
              },
            ),
          );
      await pumpCard(tester);

      expect(find.text('策略组'), findsNothing);
      expect(find.widgetWithText(DashboardChip, '3'), findsNothing);
      for (var index = 0; index < 3; index++) {
        expect(name('G$index'), findsWidgets);
        expect(name('N$index'), findsOneWidget);
      }
      expect(
        tester.getTopLeft(name('N1')).dy,
        tester.getTopLeft(name('N0')).dy,
      );
      expect(
        tester.getTopLeft(name('N2')).dy,
        tester.getTopLeft(name('N0')).dy,
      );
      expect(
        tester.getTopLeft(name('N1')).dx,
        greaterThan(tester.getTopLeft(name('N0')).dx),
      );
      expect(find.text('+2'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'desktop tiles inline the group badge while the mobile summary keeps stacked icons',
    (tester) async {
      container.read(groupsProvider.notifier).value = [
        _group('G0', ['N0'], now: 'N0'),
        _group('G1', ['N1'], now: 'N1'),
      ];
      container
          .read(appSettingProvider.notifier)
          .update(
            (state) => state.copyWith(
              dashboardProxyGroups: const {
                '1': ['G0', 'G1'],
              },
            ),
          );
      final inTiles = find.descendant(
        of: find.byType(DashboardBlock),
        matching: find.byType(GroupMonogram),
      );

      for (final style in ProxiesIconStyle.values) {
        container.read(proxiesStyleSettingProvider.notifier).value = container
            .read(proxiesStyleSettingProvider)
            .copyWith(iconStyle: style);

        await pumpCard(tester);
        expect(inTiles, findsNothing, reason: style.name);
        expect(name('G0'), findsOneWidget, reason: style.name);
        expect(name('G1'), findsOneWidget, reason: style.name);

        await pumpCard(tester, density: DashboardDensity.mobile);
        expect(
          find.byType(GroupMonogram),
          findsNWidgets(2),
          reason: style.name,
        );
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a narrow card keeps tiles in one horizontal scrolling row', (
    tester,
  ) async {
    container.read(groupsProvider.notifier).value = [
      for (var index = 0; index < 5; index++)
        _group('G$index', ['N$index'], now: 'N$index'),
    ];
    container
        .read(appSettingProvider.notifier)
        .update(
          (state) => state.copyWith(
            dashboardProxyGroups: const {
              '1': ['G0', 'G1', 'G2', 'G3', 'G4'],
            },
          ),
        );
    await pumpCard(tester, width: 640);
    await tester.pump();
    expect(find.byType(PrismListView), findsOneWidget);
    expect(tester.getTopLeft(name('N1')).dy, tester.getTopLeft(name('N0')).dy);
    expect(
      tester.getTopLeft(name('N1')).dx,
      greaterThan(tester.getTopLeft(name('N0')).dx),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('tiles show delay and timed out selections are counted in the '
      'header', (tester) async {
    container.read(groupsProvider.notifier).value = [
      _group('Auto', ['HK-01'], now: 'HK-01'),
      _group('Media', ['JP-01'], now: 'JP-01'),
    ];
    container
        .read(appSettingProvider.notifier)
        .update(
          (state) => state.copyWith(
            dashboardProxyGroups: const {
              '1': ['Auto', 'Media'],
            },
          ),
        );
    container.read(delayDataSourceProvider.notifier).value = {
      _testUrl: {'HK-01': 48, 'JP-01': -1},
    };
    await pumpCard(tester);

    expect(find.text('48 ms'), findsOneWidget);
    expect(find.text('1 超时'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a tile opens a bottom sheet showing only its group with filters',
    (tester) async {
      container.read(groupsProvider.notifier).value = [
        _group('Auto', ['HK-01']),
        _group('Media', ['JP-01', 'US-01'], now: 'JP-01'),
      ];
      container
          .read(appSettingProvider.notifier)
          .update(
            (state) => state.copyWith(
              dashboardProxyGroups: const {
                '1': ['Auto', 'Media'],
              },
            ),
          );
      await pumpCard(tester);

      await tester.tap(name('Media').first);
      await tester.pumpAndSettle();

      expect(find.byType(SideSheet), findsNothing);
      expect(
        SheetProvider.of(tester.element(find.byType(ProxiesView)))?.type,
        SheetType.bottomSheet,
      );
      expect(inSheet(find.byType(GroupCompactActionBar)), findsOneWidget);
      expect(inSheet(find.byType(GroupTabs)), findsNothing);
      expect(inSheet(name('Auto')), findsNothing);
      expect(inSheet(name('JP-01')), findsOneWidget);
      expect(inSheet(name('US-01')), findsOneWidget);
      expect(inSheet(name('HK-01')), findsNothing);
      expect(container.read(currentProfileProvider)!.currentGroupName, 'Media');
    },
  );

  testWidgets('the sheet switches groups and picks a proxy', (tester) async {
    container.read(groupsProvider.notifier).value = [
      _group('Auto', ['HK-01', 'SG-01'], now: 'HK-01'),
      _group('Media', ['JP-01', 'US-01'], now: 'JP-01'),
    ];
    await pumpCard(tester, density: DashboardDensity.mobile);

    await tester.tap(find.byType(ProxyGroupsSummaryCard));
    await tester.pumpAndSettle();
    expect(inSheet(name('HK-01')), findsOneWidget);

    await tester.tap(inSheet(name('Media')).first);
    await tester.pumpAndSettle();
    expect(inSheet(name('HK-01')), findsNothing);

    await tester.tap(
      inSheet(find.byKey(const ValueKey('proxy_select_Media_US-01'))),
    );
    await tester.pump();

    expect(container.read(currentProfileProvider)!.selectedMap, {
      'Media': 'US-01',
    });
    debouncer.cancel((FunctionTag.changeProxy, 'Media'));
  });

  testWidgets('the sheet searches apart from the proxies page', (tester) async {
    container.read(groupsProvider.notifier).value = [
      _group('Auto', ['HK-01', 'SG-01']),
    ];
    final query = queryProvider(QueryTag.proxies);
    container.listen(query, (_, _) {});
    container.read(query.notifier).value = 'HK';
    await pumpCard(tester);

    await tester.tap(name('Auto').first);
    await tester.pumpAndSettle();
    expect(inSheet(name('SG-01')), findsOneWidget);

    container.read(query.notifier).value = 'SG';
    Navigator.of(tester.element(find.byType(ProxiesView))).pop();
    await tester.pumpAndSettle();

    expect(find.byType(ProxiesView), findsNothing);
    expect(container.read(query), 'HK');
  });

  for (final (type, expected) in [
    (ProxiesType.list, ['关闭']),
    (ProxiesType.tab, ['关闭', '延迟测试']),
  ]) {
    testWidgets('the bottom sheet bar of the ${type.name} layout keeps '
        'close and delay test without duplicating search', (tester) async {
      container
          .read(proxiesStyleSettingProvider.notifier)
          .update((state) => state.copyWith(type: type));
      container.read(groupsProvider.notifier).value = [
        _group('Auto', ['HK-01', 'SG-01']),
      ];
      Iterable<String?> barButtons() => tester
          .widgetList<AppBarActionButton>(
            inSheet(find.byType(AppBarActionButton).hitTestable()),
          )
          .map((button) => button.data.tooltip);

      await pumpCard(tester);
      await tester.tap(name('Auto').first);
      await tester.pumpAndSettle();
      expect(barButtons(), unorderedEquals(expected));
      final compactSearch = inSheet(
        find.byKey(const ValueKey('group_compact_search_Auto')),
      );
      final headerSearch = inSheet(
        find.byKey(const ValueKey('group_search_toggle_Auto')),
      );
      final searchTrigger = compactSearch.evaluate().isNotEmpty
          ? compactSearch
          : headerSearch;
      expect(searchTrigger, findsOneWidget);
      await tester.tap(searchTrigger);
      await tester.pumpAndSettle();
      expect(inSheet(find.byType(SearchField)), findsOneWidget);

      Navigator.of(tester.element(find.byType(ProxiesView))).pop();
      await tester.pumpAndSettle();
      await pumpCard(
        tester,
        density: DashboardDensity.mobile,
        size: const Size(400, 860),
      );
      await tester.tap(find.byType(ProxyGroupsSummaryCard));
      await tester.pumpAndSettle();
      expect(barButtons(), expected);
      expect(inSheet(find.byType(SearchField)), findsOneWidget);
    });
  }

  testWidgets('the list in a bottom sheet starts below the sheet bar', (
    tester,
  ) async {
    container.read(groupsProvider.notifier).value = [
      _group('Auto', ['HK-01']),
      _group('Media', ['JP-01']),
    ];
    container.listen(proxiesStyleSettingProvider, (_, _) {});
    container
        .read(proxiesStyleSettingProvider.notifier)
        .update((state) => state.copyWith(type: ProxiesType.list));
    await pumpCard(
      tester,
      density: DashboardDensity.mobile,
      size: const Size(400, 860),
    );
    await tester.tap(find.byType(ProxyGroupsSummaryCard));
    await tester.pumpAndSettle();

    final barBottom = tester.getRect(inSheet(find.byType(AppBar))).bottom;
    expect(
      tester.getRect(inSheet(name('Auto'))).top,
      greaterThanOrEqualTo(barBottom),
    );
  });

  testWidgets('long names never overflow a tile', (tester) async {
    container.read(groupsProvider.notifier).value = [
      _group('Streaming-Services-Regional-Unlock-Fallback', [
        'VPS-HongKong-Premium-Dedicated-Line-01-Backup-Route',
      ], now: 'VPS-HongKong-Premium-Dedicated-Line-01-Backup-Route'),
    ];
    await pumpCard(tester);
    expect(tester.takeException(), isNull);

    await pumpCard(tester, density: DashboardDensity.mobile);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'default top bar displays AI split groups and the first subscription group without manage button',
    (tester) async {
      container.read(groupsProvider.notifier).value = [
        _group(aiAntigravityGroupName, ['US-01'], now: 'US-01'),
        _group(aiGeminiGroupName, ['US-03'], now: 'US-03'),
        _group(aiOpenAiGroupName, ['US-02'], now: 'US-02'),
        _group('节点选择', ['HK-01'], now: 'HK-01'),
        _group('自动选择', ['JP-01'], now: 'JP-01'),
        _group('漏网之鱼', ['SG-01'], now: 'SG-01'),
      ];
      await pumpCard(tester);

      expect(find.byTooltip('管理代理组'), findsNothing);
      expect(find.text('策略组'), findsNothing);
      expect(find.widgetWithText(DashboardChip, '4/6'), findsNothing);
      expect(name(aiAntigravityGroupName), findsOneWidget);
      expect(name(aiGeminiGroupName), findsOneWidget);
      expect(name(aiOpenAiGroupName), findsOneWidget);
      expect(name('节点选择'), findsOneWidget);
      expect(name('自动选择'), findsNothing);
      expect(name('漏网之鱼'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'without AI groups the default top bar displays only the first subscription group',
    (tester) async {
      container.read(groupsProvider.notifier).value = [
        _group('节点选择', ['HK-01'], now: 'HK-01'),
        _group('自动选择', ['JP-01'], now: 'JP-01'),
      ];
      await pumpCard(tester);

      expect(find.widgetWithText(DashboardChip, '1/2'), findsNothing);
      expect(name('节点选择'), findsOneWidget);
      expect(name('自动选择'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'empty selection shows a shortcut to the proxies page instead of a manage sheet',
    (tester) async {
      container.read(groupsProvider.notifier).value = [
        _group('Proxies', ['HK-01'], now: 'HK-01'),
        _group('YouTube', ['US-01'], now: 'US-01'),
      ];
      container
          .read(appSettingProvider.notifier)
          .update(
            (state) => state.copyWith(dashboardProxyGroups: const {'1': []}),
          );
      await pumpCard(tester);

      expect(find.text('未选择任何代理组'), findsOneWidget);
      expect(find.widgetWithText(DashboardChip, '0/2'), findsNothing);
      expect(find.byTooltip('管理代理组'), findsNothing);
      expect(name('HK-01'), findsNothing);

      await tester.tap(find.widgetWithText(TonalButton, '前往代理页'));
      await tester.pump();
      expect(container.read(currentPageLabelProvider), PageLabel.proxies);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('selected groups are stored per profile', (tester) async {
    container.read(groupsProvider.notifier).value = [
      _group(aiAntigravityGroupName, ['US-01'], now: 'US-01'),
      _group('Proxies', ['HK-01'], now: 'HK-01'),
      _group('YouTube', ['JP-01'], now: 'JP-01'),
    ];
    container
        .read(appSettingProvider.notifier)
        .update(
          (state) => state.copyWith(
            dashboardProxyGroups: const {
              '1': ['YouTube'],
            },
          ),
        );
    await pumpCard(tester);

    expect(name('YouTube'), findsOneWidget);
    expect(name('Proxies'), findsNothing);
    expect(name(aiAntigravityGroupName), findsNothing);

    container.read(currentProfileIdProvider.notifier).value = 2;
    await tester.pump();

    expect(name(aiAntigravityGroupName), findsOneWidget);
    expect(name('Proxies'), findsOneWidget);
    expect(name('YouTube'), findsNothing);
  });

  testWidgets(
    'tapping a tile shows only that group expanded in list mode while keeping filters and sort',
    (tester) async {
      container
          .read(proxiesStyleSettingProvider.notifier)
          .update((state) => state.copyWith(type: ProxiesType.list));
      container.read(groupsProvider.notifier).value = [
        _group('Group0', ['Node0'], now: 'Node0'),
        _group('Group1', ['Node1'], now: 'Node1'),
        _group('Google', ['US-Google-1', 'US-Google-2'], now: 'US-Google-1'),
      ];
      container
          .read(appSettingProvider.notifier)
          .update(
            (state) => state.copyWith(
              dashboardProxyGroups: const {
                '1': ['Group0', 'Google'],
              },
            ),
          );
      await pumpCard(tester, size: const Size(1200, 640));

      await tester.tap(name('Google').first);
      await tester.pumpAndSettle();

      expect(
        container.read(currentProfileProvider)!.unfoldSet,
        contains('Google'),
      );
      expect(inSheet(find.byType(GroupFilterMenuButton)), findsOneWidget);
      expect(inSheet(find.byType(GroupSortMenuButton)), findsOneWidget);
      expect(inSheet(find.byType(GroupSearchToggleButton)), findsOneWidget);
      expect(inSheet(name('Google')), findsOneWidget);
      expect(inSheet(name('US-Google-1')), findsWidgets);
      expect(inSheet(name('US-Google-2')), findsOneWidget);
      expect(inSheet(name('Group0')), findsNothing);
      expect(inSheet(name('Group1')), findsNothing);
      expect(inSheet(name('Node0')), findsNothing);
      expect(tester.takeException(), isNull);

      Navigator.of(tester.element(find.byType(ProxiesView))).pop();
      await tester.pumpAndSettle();

      // The chevron action opens all groups.
      await tester.tap(find.byTooltip('策略组'));
      await tester.pumpAndSettle();
      expect(inSheet(name('Group0')), findsOneWidget);
      expect(inSheet(name('Group1')), findsOneWidget);
      expect(inSheet(name('Google')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'top-bar tiles show delay, purity, residential type, flag IP and open details with org and hide-IP',
    (tester) async {
      container.read(groupsProvider.notifier).value = [
        _group('Proxies', ['US-01'], now: 'US-01'),
        const Group(
          type: GroupType.Selector,
          name: 'Google',
          hidden: false,
          now: 'Proxies',
          testUrl: _testUrl,
          all: [Proxy(name: 'Proxies', type: 'Selector')],
        ),
        _group('OpenAI', ['JP-01'], now: 'JP-01'),
      ];
      container
          .read(appSettingProvider.notifier)
          .update(
            (state) => state.copyWith(
              dashboardProxyGroups: const {
                '1': ['Proxies', 'Google', 'OpenAI'],
              },
            ),
          );
      container.read(delayDataSourceProvider.notifier).value = {
        _testUrl: {'US-01': 145},
      };
      container.read(purityDataSourceProvider.notifier).setPurities([
        ProxyPurity(
          proxyName: 'US-01',
          exitIp: '23.132.124.130',
          exitCountryCode: 'US',
          ipQuality: const IpQuality(
            ip: '23.132.124.130',
            source: IpQualitySource.proxyCheck,
            type: IpType.residential,
            organization: 'AT&T',
            countryCode: 'US',
          ),
          googleReachable: true,
          googleRegion: 'US',
          googleGeminiAvailable: true,
          score: 95,
          checkedAt: DateTime(2026, 11, 23),
        ),
      ]);
      await pumpCard(tester, width: 1120);

      expect(find.text('145 ms'), findsNWidgets(2));
      expect(find.text('95分'), findsNWidgets(2));
      expect(find.text('住宅'), findsNWidgets(2));
      expect(find.text('纯净'), findsNWidgets(2));
      expect(name('🇺🇸 23.132.124.130'), findsNWidgets(2));
      expect(find.text('AT&T'), findsNothing);
      expect(find.text('US'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(DashboardBlock),
          matching: find.byGlyph(AppGlyphs.radar),
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('95分').first);
      await tester.pumpAndSettle();

      expect(find.text('纯净度详情'), findsOneWidget);
      await tester.tap(find.text('展开明细'));
      await tester.pumpAndSettle();

      expect(find.text('23.132.124.130'), findsOneWidget);
      expect(find.text('AT&T'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('隐藏 IP'),
        100,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('隐藏 IP'));
      await tester.pumpAndSettle();

      expect(container.read(appSettingProvider).hideIp, isTrue);
      expect(name('🇺🇸 *****'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'top-bar tiles mirror proxy card AI layout and keep per-service delays in compact density',
    (tester) async {
      final action = _RecordingRetestAction();
      final scoped = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(
            () => TestProfiles([
              const Profile(
                id: 1,
                label: 'P1',
                autoUpdateDuration: Duration.zero,
              ),
            ]),
          ),
          coreStatusProvider.overrideWithBuild((_, _) => CoreStatus.connected),
          proxiesActionProvider.overrideWith(() => action),
        ],
      );
      addTearDown(scoped.dispose);
      globalState.container = scoped;
      scoped.listen(groupsProvider, (_, _) {});
      scoped.read(currentProfileIdProvider.notifier).value = 1;
      scoped.read(groupsProvider.notifier).value = [
        _group(
          '一分机场',
          ['🇺🇸美国ai解锁-0.1倍率'],
          now: '🇺🇸美国ai解锁-0.1倍率',
          proxyType: 'Hysteria2',
        ),
        _group(
          '备用组',
          ['🇺🇸高延迟节点'],
          now: '🇺🇸高延迟节点',
          proxyType: 'Shadowsocks',
        ),
      ];
      scoped
          .read(appSettingProvider.notifier)
          .update(
            (state) => state.copyWith(
              dashboardProxyGroups: const {
                '1': ['一分机场', '备用组'],
              },
            ),
          );
      scoped.read(delayDataSourceProvider.notifier).value = {
        _testUrl: {'🇺🇸美国ai解锁-0.1倍率': 175, '🇺🇸高延迟节点': 1703},
      };
      scoped.read(purityDataSourceProvider.notifier).setPurities([
        ProxyPurity(
          proxyName: '🇺🇸美国ai解锁-0.1倍率',
          exitIp: '203.0.113.10',
          ipQuality: const IpQuality(
            ip: '203.0.113.10',
            source: IpQualitySource.proxyCheck,
            type: IpType.hosting,
          ),
          score: 31,
          agAvailable: true,
          agDelayMs: 734,
          gmAvailable: true,
          gmDelayMs: 869,
          gmRegion: 'US',
          cxAvailable: true,
          cxDelayMs: 400,
          cxRegion: 'US',
          checkedAt: DateTime(2026, 11, 24),
        ),
        ProxyPurity(
          proxyName: '🇺🇸高延迟节点',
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

      Future<void> pumpScoped({
        required DashboardDensity density,
        required double height,
        double scale = 1,
      }) async {
        scoped.read(viewSizeProvider.notifier).value = const Size(1200, 900);
        tester.view.physicalSize = const Size(1200, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: scoped,
            child: TestApp(
              child: HostScaffold(
                body: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: 1000,
                    height: height * scale,
                    child: DashboardDensityScope(
                      density: density,
                      scale: scale,
                      child: const ProxyGroupsCard(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
      }

      await pumpScoped(density: DashboardDensity.standard, height: 92);

      // Row 1: inline group pill + node name on the same row.
      expect(name('一分机场'), findsOneWidget);
      expect(name('🇺🇸美国ai解锁-0.1倍率'), findsOneWidget);
      expect(
        tester.getCenter(name('一分机场')).dy,
        moreOrLessEquals(
          tester.getCenter(name('🇺🇸美国ai解锁-0.1倍率')).dy,
          epsilon: 2,
        ),
      );

      // Row 2: protocol + cached purity summary on the left, dual delays on the right.
      expect(
        find.text('Hysteria2 · 机房 · 31分', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('175'), findsOneWidget);
      expect(find.text('684ms'), findsOneWidget);

      // Row 3: AI gateway pills with per-service delays in standard density.
      expect(find.text('AG 734'), findsOneWidget);
      expect(find.text('GM·US 869'), findsOneWidget);
      expect(find.text('CX 400'), findsOneWidget);
      expect(find.text('AG 1120'), findsOneWidget);
      expect(find.text('GM·US 1480'), findsOneWidget);
      expect(find.text('CX 1890'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Tapping URLTest delay triggers a single-node delay test instead of opening sheets.
      await tester.tap(find.text('175'));
      await tester.pump();
      expect(action.delayTests, ['🇺🇸美国ai解锁-0.1倍率']);
      expect(find.byType(ProxiesView), findsNothing);

      // Tapping AI pills opens the purity details sheet.
      await tester.tap(find.text('AG 734'));
      await tester.pumpAndSettle();
      expect(find.text('纯净度详情'), findsOneWidget);
      Navigator.of(tester.element(find.text('纯净度详情'))).pop();
      await tester.pumpAndSettle();

      // Compact density still displays per-service delay numbers without overflow.
      await pumpScoped(density: DashboardDensity.compact, height: 76);
      expect(find.text('AG 734'), findsOneWidget);
      expect(find.text('GM·US 869'), findsOneWidget);
      expect(find.text('CX 400'), findsOneWidget);
      expect(find.text('AG 1120'), findsOneWidget);
      expect(find.text('GM·US 1480'), findsOneWidget);
      expect(find.text('CX 1890'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Large text scale (1.4x) still renders cleanly without overflow.
      await pumpScoped(
        density: DashboardDensity.standard,
        height: 92,
        scale: 1.4,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('re-check button retests only the displayed top-bar groups', (
    tester,
  ) async {
    final action = _RecordingRetestAction();
    final scoped = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(
          () => TestProfiles([
            const Profile(
              id: 1,
              label: 'P1',
              autoUpdateDuration: Duration.zero,
            ),
          ]),
        ),
        coreStatusProvider.overrideWithBuild((_, _) => CoreStatus.connected),
        proxiesActionProvider.overrideWith(() => action),
      ],
    );
    addTearDown(scoped.dispose);
    globalState.container = scoped;
    scoped.listen(groupsProvider, (_, _) {});
    scoped.read(currentProfileIdProvider.notifier).value = 1;
    scoped.read(groupsProvider.notifier).value = [
      _group('Proxies', ['US-01'], now: 'US-01'),
      _group('Google', ['JP-01'], now: 'JP-01'),
      _group('Other', ['HK-01'], now: 'HK-01'),
    ];
    scoped
        .read(appSettingProvider.notifier)
        .update(
          (state) => state.copyWith(
            dashboardProxyGroups: const {
              '1': ['Proxies', 'Google'],
            },
          ),
        );

    scoped.read(viewSizeProvider.notifier).value = const Size(1200, 1000);
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: scoped,
        child: const TestApp(
          child: HostScaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 1000,
                height: 92,
                child: DashboardDensityScope(
                  density: DashboardDensity.standard,
                  scale: 1,
                  child: ProxyGroupsCard(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('重测当前显示节点'));
    await tester.pump();

    expect(action.calls, [
      ['Proxies', 'Google'],
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'top-bar header shows current subscription name and switches profiles on tap',
    (tester) async {
      final scoped = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(
            () => TestProfiles([
              const Profile(
                id: 1,
                label: 'Flower_Time 旗舰订阅',
                autoUpdateDuration: Duration.zero,
              ),
              const Profile(
                id: 2,
                label: 'RioLU.443 精靈學院',
                autoUpdateDuration: Duration.zero,
              ),
            ]),
          ),
          coreStatusProvider.overrideWithBuild((_, _) => CoreStatus.connected),
        ],
      );
      addTearDown(scoped.dispose);
      globalState.container = scoped;
      scoped.listen(groupsProvider, (_, _) {});
      scoped.read(currentProfileIdProvider.notifier).value = 1;
      scoped.read(groupsProvider.notifier).value = [
        _group('一分机场', ['US-01'], now: 'US-01'),
      ];

      scoped.read(viewSizeProvider.notifier).value = const Size(1200, 900);
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: scoped,
          child: const TestApp(
            child: HostScaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 1000,
                  height: 92,
                  child: DashboardDensityScope(
                    density: DashboardDensity.standard,
                    scale: 1,
                    child: ProxyGroupsCard(),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('策略组'), findsNothing);
      expect(name('Flower_Time 旗舰订阅'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(name('Flower_Time 旗舰订阅'));
      await tester.pumpAndSettle();

      expect(name('RioLU.443 精靈學院'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
