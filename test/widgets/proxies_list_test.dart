import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/proxies/card.dart';
import 'package:fl_clash/views/proxies/list.dart';
import 'package:fl_clash/widgets/widgets.dart' hide ListHeader;
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';
import '../helpers/host_scaffold.dart';
import 'package:prism_ui/prism_ui.dart' hide ListHeader;

class _RecordingProxiesAction extends ProxiesAction {
  static final List<String> tested = [];

  @override
  Future<void> delayTestPageGroup(
    String groupName, {
    bool matchSearch = true,
    int? previewProfileId,
  }) async {
    tested.add(groupName);
  }
}

Group _group(String name, int count) => Group(
  type: GroupType.Selector,
  name: name,
  all: [for (var i = 0; i < count; i++) Proxy(name: '$name-$i', type: 'ss')],
);

void main() {
  late ProviderContainer container;

  Future<void> pumpList(
    WidgetTester tester, {
    Map<String, String> selectedMap = const {},
    ViewMode viewMode = ViewMode.mobile,
    List<Group>? groups,
    Set<String> unfoldSet = const {'G0', 'G1', 'G2'},
    ValueListenable<Brightness>? brightness,
  }) async {
    tester.view.physicalSize = const Size(900, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    groups ??= [_group('G0', 40), _group('G1', 30), _group('G2', 60)];
    final profile = Profile.normal().copyWith(
      selectedMap: selectedMap,
      unfoldSet: unfoldSet,
    );
    _RecordingProxiesAction.tested.clear();
    container = ProviderContainer(
      overrides: [
        viewModeProvider.overrideWithValue(viewMode),
        currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        currentGroupsStateProvider.overrideWithValue(
          GroupsState(value: groups),
        ),
        proxiesActionProvider.overrideWith(_RecordingProxiesAction.new),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(groupsProvider.notifier).value = groups;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          homeBuilder: (child) => HostScaffold(
            body: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(padding: const EdgeInsets.only(top: 64)),
                child: child,
              ),
            ),
          ),
          child: brightness == null
              ? const ProxiesListView()
              : ValueListenableBuilder(
                  valueListenable: brightness,
                  builder: (_, brightness, child) => Theme(
                    data: ThemeData(brightness: brightness),
                    child: child!,
                  ),
                  child: const ProxiesListView(),
                ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder headerOf(String groupName) => find.ancestor(
    of: find.text(groupName, findRichText: true),
    matching: find.byType(ListHeader),
  );

  Finder actionOf(String groupName, String tooltip) => find.descendant(
    of: headerOf(groupName),
    matching: find.byTooltip(tooltip),
  );

  Finder scrollable() => find
      .descendant(
        of: find.byType(CustomScrollView),
        matching: find.byType(Scrollable),
      )
      .first;

  Future<void> revealHeaderOf(WidgetTester tester, String groupName) async {
    await tester.scrollUntilVisible(
      actionOf(groupName, '滚动到已选'),
      200,
      scrollable: scrollable(),
    );
    await tester.pumpAndSettle();
  }

  ShapeDecoration surfaceOf(WidgetTester tester, String groupName) =>
      tester
              .widget<DecoratedBox>(
                find
                    .descendant(
                      of: headerOf(groupName),
                      matching: find.byType(DecoratedBox),
                    )
                    .first,
              )
              .decoration
          as ShapeDecoration;

  testWidgets('scroll to selected lands the row under the pinned header', (
    tester,
  ) async {
    await pumpList(tester, selectedMap: {'G1': 'G1-25'});
    await revealHeaderOf(tester, 'G1');

    await tester.tap(actionOf('G1', '滚动到已选'));
    await tester.pumpAndSettle();

    final header = tester.getRect(headerOf('G1'));
    final card = tester.getRect(find.byKey(const ValueKey('G1.G1-25')).first);
    expect(card.top, header.bottom);
  });

  testWidgets('folding a group leaves the cards of the others as they were', (
    tester,
  ) async {
    await pumpList(tester);
    final card = find.byKey(const ValueKey('G0.G0-0')).first;
    final before = tester.widget(card);

    container.read(proxiesActionProvider.notifier).updateCurrentUnfoldSet({
      'G0',
      'G1',
    });
    await tester.pump();

    expect(tester.widget(card), same(before));
  });

  testWidgets('a group unfolds its rows from under its header and folds them '
      'back', (tester) async {
    await pumpList(tester);
    container.read(proxiesActionProvider.notifier).updateCurrentUnfoldSet({
      'G1',
      'G2',
    });
    await tester.pumpAndSettle();
    final radius = AppCorner.xl.ap(tester.element(find.text('G0')));
    final unfolding = find.byType(UnfoldEntryTransition);
    final cards = find.byWidgetPredicate(
      (widget) => widget is ProxyCard && widget.groupName == 'G0',
    );
    BorderRadiusGeometry headerCorners() =>
        (surfaceOf(tester, 'G0').shape as RoundedSuperellipseBorder)
            .borderRadius;

    await tester.tap(find.text('G0'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(unfolding, findsWidgets);
    expect(headerCorners(), AppRadius.all(radius));

    await tester.pumpAndSettle();
    expect(unfolding, findsNothing);
    expect(cards, findsWidgets);
    expect(headerCorners(), AppRadius.vertical(top: radius));

    await tester.tap(find.text('G0'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(unfolding, findsWidgets);
    expect(headerCorners(), AppRadius.all(radius));

    await tester.pumpAndSettle();
    expect(cards, findsNothing);
  });

  testWidgets('the pinned header floats over its rows and leaves with the '
      'bottom of its group card', (tester) async {
    await pumpList(tester);
    expect(surfaceOf(tester, 'G0').shadows, isNull);

    final position = tester.state<ScrollableState>(scrollable()).position;
    position.jumpTo(460);
    await tester.pump();
    final floating = surfaceOf(tester, 'G0');
    expect(floating.shadows, isNotEmpty);
    expect(
      (floating.shape as RoundedSuperellipseBorder).borderRadius,
      AppRadius.all(AppCorner.xl.ap(tester.element(headerOf('G0')))),
    );

    final pinnedTop = tester.getRect(headerOf('G0')).top;
    while (headerOf('G1').evaluate().isEmpty) {
      position.jumpTo(position.pixels + 100);
      await tester.pump();
    }
    final nextTop = tester.getRect(headerOf('G1')).top;
    position.jumpTo(position.pixels + nextTop - pinnedTop - 20);
    await tester.pump();

    expect(
      tester.getRect(headerOf('G0')).bottom,
      tester.getRect(headerOf('G1')).top -
          cardSpacingOf(tester.element(headerOf('G1')), ViewMode.mobile),
    );
    expect(surfaceOf(tester, 'G0').shadows, isNull);
  });

  testWidgets('a folded pinned header takes the page color of a new theme', (
    tester,
  ) async {
    final brightness = ValueNotifier(Brightness.light);
    addTearDown(brightness.dispose);
    await pumpList(tester, unfoldSet: const {}, brightness: brightness);

    brightness.value = Brightness.dark;
    await tester.pumpAndSettle();

    final header = find.ancestor(
      of: headerOf('G0'),
      matching: find.byType(PinnedHeaderSliver),
    );
    final context = tester.element(header);
    final cover = tester.widget<ColoredBox>(
      find.descendant(of: header, matching: find.byType(ColoredBox)).first,
    );
    expect(context.colorScheme.brightness, Brightness.dark);
    expect(cover.color, context.surfaceLevel.colorOf(context.colorScheme));
  });

  testWidgets('the last row sits as far from the bottom of its group card as '
      'from its sides', (tester) async {
    await pumpList(tester);
    final lastCard = find.byWidgetPredicate(
      (widget) => widget is ProxyCard && widget.proxy.name == 'G0-39',
    );
    await tester.scrollUntilVisible(lastCard, 200, scrollable: scrollable());
    await tester.pumpAndSettle();

    final header = tester.getRect(headerOf('G0'));
    final card = tester.getRect(lastCard);
    final nextHeader = tester.getRect(headerOf('G1'));
    final sideInset = header.right - card.right;
    expect(
      nextHeader.top -
          cardSpacingOf(tester.element(headerOf('G1')), ViewMode.mobile) -
          card.bottom,
      sideInset,
    );
  });

  testWidgets('a desktop window stacks groups full-width in Clash Verge style '
      'and pins the header of an unfolded one', (tester) async {
    await pumpList(tester, viewMode: ViewMode.desktop);
    container.read(proxiesActionProvider.notifier).updateCurrentUnfoldSet({
      'G2',
    });
    await tester.pumpAndSettle();
    final first = tester.getRect(headerOf('G0'));
    final second = tester.getRect(headerOf('G1'));
    final third = tester.getRect(headerOf('G2'));

    expect(second.left, first.left);
    expect(second.width, first.width);
    expect(
      second.top - first.bottom,
      cardSpacingOf(tester.element(headerOf('G1')), ViewMode.desktop),
    );
    expect(third.left, first.left);
    expect(third.top, greaterThan(second.bottom));
    expect(
      find.descendant(of: headerOf('G0'), matching: find.text('40')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: headerOf('G0'), matching: find.text('Selector')),
      findsOneWidget,
    );

    final contentTop = tester.element(headerOf('G0')).contentTopPadding;
    final position = tester.state<ScrollableState>(scrollable()).position;
    position.jumpTo(third.top - contentTop + 200);
    await tester.pump();

    expect(tester.getRect(headerOf('G2')).top, contentTop);
  });

  testWidgets(
    'unified filter bar combines AG/Gemini/Codex/country/name independently from gateway, URLTest, and purity sorts',
    (tester) async {
      const usFast = Proxy(name: '🇺🇸 US IEPL 1', type: 'Trojan');
      const usBlocked = Proxy(name: '🇺🇸 US Standard 2', type: 'Trojan');
      const jpClean = Proxy(name: '🇯🇵 JP Clean 1', type: 'Trojan');
      await pumpList(
        tester,
        viewMode: ViewMode.desktop,
        unfoldSet: const {'Proxies'},
        groups: const [
          Group(
            name: 'Proxies',
            type: GroupType.Selector,
            all: [usFast, usBlocked, jpClean],
          ),
        ],
      );

      final testUrl = container.read(realTestUrlProvider());
      container.read(delayDataSourceProvider.notifier).setDelays([
        Delay(name: usFast.name, url: testUrl, value: 180),
        Delay(name: usBlocked.name, url: testUrl, value: 60),
        Delay(name: jpClean.name, url: testUrl, value: 120),
      ]);
      container.read(purityDataSourceProvider.notifier).setPurities([
        ProxyPurity(
          proxyName: usFast.name,
          exitCountryCode: 'US',
          agAvailable: true,
          agDelayMs: 90,
          gmAvailable: true,
          gmDelayMs: 210,
          gmRegion: 'US',
          cxAvailable: true,
          cxDelayMs: 250,
          cxRegion: 'US',
          score: 85,
          checkedAt: DateTime(2026, 11, 24),
        ),
        ProxyPurity(
          proxyName: usBlocked.name,
          exitCountryCode: 'US',
          agAvailable: false,
          gmAvailable: false,
          cxAvailable: true,
          cxDelayMs: 110,
          cxRegion: 'US',
          score: 40,
          checkedAt: DateTime(2026, 11, 24),
        ),
        ProxyPurity(
          proxyName: jpClean.name,
          exitCountryCode: 'JP',
          agAvailable: true,
          agDelayMs: 150,
          gmAvailable: true,
          gmDelayMs: 130,
          gmRegion: 'JP',
          cxAvailable: false,
          score: 98,
          checkedAt: DateTime(2026, 11, 24),
        ),
      ]);
      await tester.pumpAndSettle();

      final profileId = container.read(currentProfileIdProvider);

      // No global top filter/sort toolbar remains; controls live on each group.
      expect(find.text('场景'), findsNothing);
      expect(
        find.byKey(const ValueKey('group_filter_Proxies')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('group_sort_Proxies')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('group_search_toggle_Proxies')),
        findsOneWidget,
      );

      Future<void> pickSort(String label) async {
        await tester.tap(find.byKey(const ValueKey('group_sort_Proxies')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
      }

      Future<void> toggleFilter(String label) async {
        await tester.tap(find.byKey(const ValueKey('group_filter_Proxies')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
      }

      // Sort by Antigravity delay (usFast 90 < jpClean 150 < usBlocked unavailable)
      await pickSort('Antigravity 延迟');
      expect(
        container.read(proxyGroupPrefsProvider).sortFor(profileId, 'Proxies'),
        ProxiesSortType.antigravityDelay,
      );
      expect(
        container
            .read(proxiesListStateProvider)
            .groups
            .single
            .all
            .map((p) => p.name),
        [usFast.name, jpClean.name, usBlocked.name],
      );

      // Sort by Gemini delay (jpClean 130 < usFast 210 < usBlocked unavailable)
      await pickSort('Gemini 延迟');
      expect(
        container.read(proxyGroupPrefsProvider).sortFor(profileId, 'Proxies'),
        ProxiesSortType.geminiDelay,
      );
      expect(
        container
            .read(proxiesListStateProvider)
            .groups
            .single
            .all
            .map((p) => p.name),
        [jpClean.name, usFast.name, usBlocked.name],
      );

      // Sort by ChatGPT/Codex delay (usBlocked 110 < usFast 250 < jpClean unavailable)
      await pickSort('ChatGPT/Codex 延迟');
      expect(
        container.read(proxyGroupPrefsProvider).sortFor(profileId, 'Proxies'),
        ProxiesSortType.codexDelay,
      );
      expect(
        container
            .read(proxiesListStateProvider)
            .groups
            .single
            .all
            .map((p) => p.name),
        [usBlocked.name, usFast.name, jpClean.name],
      );

      // Sort by URLTest delay (usBlocked 60 < jpClean 120 < usFast 180)
      await pickSort('URLTest 延迟');
      expect(
        container.read(proxyGroupPrefsProvider).sortFor(profileId, 'Proxies'),
        ProxiesSortType.delay,
      );
      expect(
        container
            .read(proxiesListStateProvider)
            .groups
            .single
            .all
            .map((p) => p.name),
        [usBlocked.name, jpClean.name, usFast.name],
      );

      // Filtering Antigravity + Gemini does NOT override URLTest sort (jpClean 120 < usFast 180)!
      await toggleFilter('Antigravity');
      await toggleFilter('Gemini');
      expect(
        container
            .read(proxiesListStateProvider)
            .groups
            .single
            .all
            .map((p) => p.name),
        [jpClean.name, usFast.name],
      );
      expect(
        find.descendant(of: headerOf('Proxies'), matching: find.text('2/3')),
        findsOneWidget,
      );

      // Sort by purity while filters remain active (jpClean 98 > usFast 85)
      await pickSort('纯净度');
      expect(
        container.read(proxyGroupPrefsProvider).sortFor(profileId, 'Proxies'),
        ProxiesSortType.purity,
      );
      expect(
        container
            .read(proxiesListStateProvider)
            .groups
            .single
            .all
            .map((p) => p.name),
        [jpClean.name, usFast.name],
      );

      // Filter by country inside the per-group filter menu submenu.
      await tester.tap(find.byKey(const ValueKey('group_filter_Proxies')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('区域').last);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('美国').last);
      await tester.pumpAndSettle();
      expect(
        container
            .read(proxiesListStateProvider)
            .groups
            .single
            .all
            .map((p) => p.name),
        [usFast.name],
      );

      // Per-group inline search narrows to empty while keeping group header + clear button.
      await tester.tap(
        find.byKey(const ValueKey('group_search_toggle_Proxies')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('group_search_field_Proxies')),
        'nonexistent',
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: headerOf('Proxies'), matching: find.text('0/3')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('group_clear_filters_Proxies')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('group_clear_filters_Proxies')),
      );
      await tester.pumpAndSettle();
      expect(
        container.read(proxiesListStateProvider).groups.single.all,
        hasLength(3),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('scroll to selected stays put without a selection', (
    tester,
  ) async {
    await pumpList(tester);
    await revealHeaderOf(tester, 'G1');
    final before = tester.getRect(headerOf('G1'));

    await tester.tap(actionOf('G1', '滚动到已选'));
    await tester.pumpAndSettle();

    expect(tester.getRect(headerOf('G1')), before);
  });

  testWidgets('a group name too long for its header stays on one line', (
    tester,
  ) async {
    await pumpList(
      tester,
      groups: [_group('Streaming Media Very Long Group Name 流媒体服务分组 ' * 3, 4)],
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('the delay test button tests its own group only', (tester) async {
    await pumpList(tester);

    await tester.tap(actionOf('G0', '延迟测试'));
    await tester.pump();

    expect(_RecordingProxiesAction.tested, ['G0']);
  });

  testWidgets('a group under test spins its button and ignores taps', (
    tester,
  ) async {
    await pumpList(tester);

    container.read(delayTestingGroupsProvider.notifier).start('G0');
    await tester.pump();

    expect(
      find.descendant(
        of: headerOf('G0'),
        matching: find.byType(ActivityIndicator),
      ),
      findsOneWidget,
    );
    await tester.tap(actionOf('G0', '延迟测试'), warnIfMissed: false);
    await tester.pump();
    expect(_RecordingProxiesAction.tested, isEmpty);

    container.read(delayTestingGroupsProvider.notifier).stop('G0');
    await tester.pump();

    expect(find.byType(ActivityIndicator), findsNothing);
  });

  testWidgets(
    'AI groups only show their own AI delay sort and promote region filter onto the header bar',
    (tester) async {
      const usNode = Proxy(name: '🇺🇸 美国 01', type: 'vless');
      const jpNode = Proxy(name: '🇯🇵 日本 01', type: 'vless');
      final groups = [
        const Group(
          type: GroupType.Selector,
          name: aiGeminiGroupName,
          all: [usNode, jpNode],
        ),
        const Group(
          type: GroupType.Selector,
          name: aiOpenAiGroupName,
          all: [usNode, jpNode],
        ),
        const Group(
          type: GroupType.Selector,
          name: aiAntigravityGroupName,
          all: [usNode, jpNode],
        ),
      ];
      await pumpList(
        tester,
        groups: groups,
        unfoldSet: const {
          aiGeminiGroupName,
          aiOpenAiGroupName,
          aiAntigravityGroupName,
        },
      );

      final expectedOwnSort = {
        aiGeminiGroupName: 'Gemini 延迟',
        aiOpenAiGroupName: 'ChatGPT/Codex 延迟',
        aiAntigravityGroupName: 'Antigravity 延迟',
      };
      final allAiSorts = expectedOwnSort.values.toSet();

      for (final entry in expectedOwnSort.entries) {
        final groupName = entry.key;
        final ownSortLabel = entry.value;

        // Sort menu only shows this AI group's own AI delay sort.
        await tester.tap(find.byKey(ValueKey('group_sort_$groupName')));
        await tester.pumpAndSettle();
        final sortMenu = find.byType(PopupMenu);
        expect(
          find.descendant(of: sortMenu, matching: find.text(ownSortLabel)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: sortMenu, matching: find.text('URLTest 延迟')),
          findsOneWidget,
        );
        for (final other in allAiSorts.where((s) => s != ownSortLabel)) {
          expect(
            find.descendant(of: sortMenu, matching: find.text(other)),
            findsNothing,
          );
        }
        await tester.tapAt(Offset.zero);
        await tester.pumpAndSettle();

        // Filter button on header bar is promoted directly to Region filter.
        final regionButton = find.byKey(ValueKey('group_filter_$groupName'));
        expect(regionButton, findsOneWidget);
        expect(tester.widget<IconButton>(regionButton).tooltip, '区域');
        await tester.tap(regionButton);
        await tester.pumpAndSettle();
        final regionMenu = find.byType(PopupMenu);
        expect(
          find.descendant(of: regionMenu, matching: find.text('全部地区')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: regionMenu, matching: find.textContaining('美国')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: regionMenu, matching: find.text('Antigravity')),
          findsNothing,
        );
        expect(
          find.descendant(of: regionMenu, matching: find.text('Gemini')),
          findsNothing,
        );
        expect(
          find.descendant(of: regionMenu, matching: find.text('ChatGPT/Codex')),
          findsNothing,
        );
        expect(
          find.descendant(of: regionMenu, matching: find.text('隐藏超时代理')),
          findsNothing,
        );
        await tester.tapAt(Offset.zero);
        await tester.pumpAndSettle();
      }

      // Picking a region directly filters AI-Gemini without a submenu.
      await tester.tap(
        find.byKey(const ValueKey('group_filter_$aiGeminiGroupName')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('美国').last);
      await tester.pumpAndSettle();
      expect(
        container
            .read(proxiesListStateProvider)
            .groups
            .firstWhere((g) => g.name == aiGeminiGroupName)
            .all
            .map((p) => p.name),
        [usNode.name],
      );
      expect(
        tester
            .widget<IconButton>(
              find.byKey(const ValueKey('group_filter_$aiGeminiGroupName')),
            )
            .tooltip,
        contains('美国'),
      );
      expect(tester.takeException(), isNull);
    },
  );
}
