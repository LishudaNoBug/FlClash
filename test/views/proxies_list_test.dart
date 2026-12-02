import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/proxies/ai_dual_track_bar.dart';
import 'package:fl_clash/views/proxies/card.dart';
import 'package:fl_clash/views/proxies/list.dart';
import 'package:fl_clash/views/proxies/profiles_strip.dart';
import 'package:fl_clash/views/views.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/context.dart';
import 'package:prism_ui/popup.dart';
import 'package:prism_ui/scaffold.dart';

import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

void main() {
  testWidgets('the list scrolls its rows under the bar, pinning the header '
      'at its foot', (tester) async {
    tester.view.physicalSize = const Size(500, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final profile = Profile.normal().copyWith(
      currentGroupName: 'Selector',
      selectedMap: {'Selector': 'Proxy 1'},
      unfoldSet: {'Selector'},
    );
    final group = Group(
      name: 'Selector',
      type: GroupType.Selector,
      hidden: false,
      now: 'Proxy 1',
      all: List.generate(
        160,
        (index) => Proxy(name: 'Proxy $index', type: 'Direct'),
      ),
    );
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
        currentGroupsStateProvider.overrideWithValue(
          GroupsState(value: [group]),
        ),
        groupsProvider.overrideWithValue([group]),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container
        .read(viewSizeProvider.notifier)
        .update((_) => const Size(500, 1000));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(child: ProxiesView()),
      ),
    );
    container
        .read(proxiesStyleSettingProvider.notifier)
        .update((state) => state.copyWith(type: ProxiesType.list));
    await tester.pump();

    final barRect = tester.getRect(find.byType(AppBar));
    final barBottom = barRect.bottom;
    expect(barRect.height, lessThanOrEqualTo(52));
    expect(find.text('配置'), findsNothing);
    final contentTop = tester
        .element(find.byType(ListHeader))
        .contentTopPadding;
    expect(tester.getRect(find.byType(ProfilesStrip)).top, contentTop);
    expect(find.byType(AiSwitchSuggestionBanner), findsNothing);
    expect(
      tester.getRect(find.byType(ListHeader)).top,
      tester.getRect(find.byType(ProfilesStrip)).bottom,
    );

    await tester.drag(find.byType(ProxyCard).first, const Offset(0, -640));
    await tester.pump();

    expect(tester.getRect(find.byType(ListHeader)).top, contentTop);
    expect(
      find
          .byType(ProxyCard)
          .evaluate()
          .map((element) => tester.getRect(find.byWidget(element.widget))),
      contains(
        predicate<Rect>(
          (rect) => rect.top < barBottom && rect.bottom > 0,
          'a card under the bar',
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('builds only the headers near the view and pins a far one '
      'once its rows reach the bar', (tester) async {
    tester.view.physicalSize = const Size(500, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final profile = Profile.normal().copyWith(unfoldSet: {'Far'});
    final groups = [
      for (var index = 0; index < 40; index++)
        Group(name: 'G$index', type: GroupType.Selector, hidden: false),
      Group(
        name: 'Far',
        type: GroupType.Selector,
        hidden: false,
        all: List.generate(
          160,
          (index) => Proxy(name: 'Proxy $index', type: 'Direct'),
        ),
      ),
    ];
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
        currentGroupsStateProvider.overrideWithValue(
          GroupsState(value: groups),
        ),
        groupsProvider.overrideWithValue(groups),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container
        .read(viewSizeProvider.notifier)
        .update((_) => const Size(500, 1000));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(child: ProxiesView()),
      ),
    );
    container
        .read(proxiesStyleSettingProvider.notifier)
        .update((state) => state.copyWith(type: ProxiesType.list));
    await tester.pump();

    expect(
      find.byType(ListHeader, skipOffstage: false).evaluate().length,
      lessThan(groups.length ~/ 2),
    );

    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    position.jumpTo(position.maxScrollExtent - 1000);
    await tester.pump();

    final far = find.ancestor(
      of: find.text('Far'),
      matching: find.byType(ListHeader),
    );
    expect(tester.getRect(far).top, tester.element(far).contentTopPadding);
    expect(find.text('G0', skipOffstage: false), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'each proxy group header toggles whether it appears in the dashboard top bar',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const profile = Profile(
        id: 7,
        label: 'P7',
        autoUpdateDuration: Duration.zero,
      );
      const groups = [
        Group(
          name: aiAntigravityGroupName,
          type: GroupType.Selector,
          hidden: false,
          all: [Proxy(name: 'US-01', type: 'ss')],
        ),
        Group(
          name: '节点选择',
          type: GroupType.Selector,
          hidden: false,
          all: [Proxy(name: 'HK-01', type: 'ss')],
        ),
        Group(
          name: '自动选择',
          type: GroupType.URLTest,
          hidden: false,
          all: [Proxy(name: 'JP-01', type: 'ss')],
        ),
      ];
      final container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(() => TestProfiles([profile])),
          currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
          currentGroupsStateProvider.overrideWithValue(
            const GroupsState(value: groups),
          ),
          groupsProvider.overrideWithValue(groups),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container
          .read(viewSizeProvider.notifier)
          .update((_) => const Size(900, 1000));

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(child: ProxiesView()),
        ),
      );
      container
          .read(proxiesStyleSettingProvider.notifier)
          .update((state) => state.copyWith(type: ProxiesType.list));
      await tester.pump();

      final autoToggle = find.byKey(
        const ValueKey('group_dashboard_toggle_自动选择'),
      );
      final aiToggle = find.byKey(
        const ValueKey('group_dashboard_toggle_$aiAntigravityGroupName'),
      );
      expect(autoToggle, findsOneWidget);
      expect(aiToggle, findsOneWidget);

      // Enable a non-default group on the dashboard top bar.
      await tester.tap(autoToggle);
      await tester.pump();
      expect(container.read(appSettingProvider).dashboardProxyGroups['7'], [
        aiAntigravityGroupName,
        '节点选择',
        '自动选择',
      ]);

      // Disable a default AI group.
      await tester.tap(aiToggle);
      await tester.pump();
      expect(container.read(appSettingProvider).dashboardProxyGroups['7'], [
        '节点选择',
        '自动选择',
      ]);

      // Re-enabling AI and disabling Auto restores the clean default override.
      await tester.tap(aiToggle);
      await tester.pump();
      await tester.tap(autoToggle);
      await tester.pump();
      expect(
        container
            .read(appSettingProvider)
            .dashboardProxyGroups
            .containsKey('7'),
        isFalse,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('tab mode exposes a dashboard top-bar toggle chip per group', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const profile = Profile(
      id: 9,
      label: 'P9',
      currentGroupName: '自动选择',
      autoUpdateDuration: Duration.zero,
    );
    const groups = [
      Group(
        name: '节点选择',
        type: GroupType.Selector,
        hidden: false,
        all: [Proxy(name: 'HK-01', type: 'ss')],
      ),
      Group(
        name: '自动选择',
        type: GroupType.URLTest,
        hidden: false,
        all: [Proxy(name: 'JP-01', type: 'ss')],
      ),
    ];
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
        currentGroupsStateProvider.overrideWithValue(
          const GroupsState(value: groups),
        ),
        groupsProvider.overrideWithValue(groups),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container
        .read(viewSizeProvider.notifier)
        .update((_) => const Size(900, 1000));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(child: ProxiesView()),
      ),
    );
    container
        .read(proxiesStyleSettingProvider.notifier)
        .update((state) => state.copyWith(type: ProxiesType.tab));
    await tester.pumpAndSettle();

    final tabToggle = find.byKey(
      const ValueKey('group_compact_dashboard_toggle_自动选择'),
    );
    expect(tabToggle, findsOneWidget);

    await tester.tap(tabToggle);
    await tester.pump();
    expect(container.read(appSettingProvider).dashboardProxyGroups['9'], [
      '节点选择',
      '自动选择',
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'country filter popup stays open across multi-select taps and updates checkmarks live',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const profile = Profile(
        id: 11,
        label: 'P11',
        currentGroupName: 'AI-Antigravity',
        unfoldSet: {'AI-Antigravity'},
        autoUpdateDuration: Duration.zero,
      );
      const groups = [
        Group(
          name: 'AI-Antigravity',
          type: GroupType.Selector,
          hidden: false,
          all: [
            Proxy(name: '🇸🇬 新加坡01', type: 'VLESS'),
            Proxy(name: '🇯🇵 日本01', type: 'VLESS'),
            Proxy(name: '🇺🇸 美国01', type: 'VLESS'),
          ],
        ),
      ];
      final container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(() => TestProfiles([profile])),
          currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
          currentGroupsStateProvider.overrideWithValue(
            const GroupsState(value: groups),
          ),
          groupsProvider.overrideWithValue(groups),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container
          .read(viewSizeProvider.notifier)
          .update((_) => const Size(900, 1000));

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(child: ProxiesView()),
        ),
      );
      container
          .read(proxiesStyleSettingProvider.notifier)
          .update((state) => state.copyWith(type: ProxiesType.list));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('group_filter_AI-Antigravity')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PopupMenu), findsOneWidget);

      Finder inPopup(Finder matching) =>
          find.descendant(of: find.byType(PopupMenu), matching: matching);
      Finder checkedRows() => inPopup(
        find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.checked == true,
        ),
      );

      expect(checkedRows(), findsOneWidget);

      await tester.tap(inPopup(find.textContaining('新加坡')));
      await tester.pumpAndSettle();
      expect(find.byType(PopupMenu), findsOneWidget);
      expect(
        container
            .read(proxyGroupPrefsProvider)
            .filterFor(profile.id, 'AI-Antigravity')
            .countries,
        {'SG'},
      );
      expect(checkedRows(), findsOneWidget);

      await tester.tap(inPopup(find.textContaining('日本')));
      await tester.pumpAndSettle();
      expect(find.byType(PopupMenu), findsOneWidget);
      expect(
        container
            .read(proxyGroupPrefsProvider)
            .filterFor(profile.id, 'AI-Antigravity')
            .countries,
        {'SG', 'JP'},
      );
      expect(checkedRows(), findsNWidgets(2));

      await tester.tap(inPopup(find.text('全部地区')));
      await tester.pumpAndSettle();
      expect(find.byType(PopupMenu), findsOneWidget);
      expect(
        container
            .read(proxyGroupPrefsProvider)
            .filterFor(profile.id, 'AI-Antigravity')
            .countries,
        isEmpty,
      );
      expect(checkedRows(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
