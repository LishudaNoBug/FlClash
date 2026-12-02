import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/dashboard.dart';
import 'package:fl_clash/views/dashboard/layout.dart';
import 'package:fl_clash/views/dashboard/widgets/widgets.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/glyph_finders.dart';
import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';

void main() {
  test('the window picks the density', () {
    DashboardDensity of(double width, double height) =>
        DashboardDensity.of(Size(width, height));

    expect(of(1220, 900), DashboardDensity.standard);
    expect(of(1220, 824), DashboardDensity.standard);
    expect(of(1220, 823), DashboardDensity.compact);
    expect(of(1220, 500), DashboardDensity.compact);
    expect(of(1039, 900), DashboardDensity.compact);
    expect(of(860, 900), DashboardDensity.compact);
    expect(of(859, 900), DashboardDensity.standard);
    expect(of(640, 900), DashboardDensity.standard);
    expect(of(640, 823), DashboardDensity.compact);
    expect(of(639, 900), DashboardDensity.mobile);
    expect(dashboardColumnsOf(860), 4);
    expect(dashboardColumnsOf(859), 2);
  });

  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer(
      overrides: [profilesProvider.overrideWith(TestProfiles.new)],
    );
    globalState.container = container;
    container.listen(groupsProvider, (_, _) {});
  });

  void seedGroups(int count) {
    container.read(groupsProvider.notifier).value = [
      for (var index = 0; index < count; index++)
        Group(
          type: GroupType.Selector,
          name: 'G$index',
          hidden: false,
          all: [Proxy(name: 'N$index', type: 'ss')],
        ),
    ];
  }

  tearDown(() => container.dispose());

  Future<void> pumpDashboard(
    WidgetTester tester,
    Size size, {
    SupportPlatform platform = SupportPlatform.MacOS,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    container.read(viewSizeProvider.notifier).value = size;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(child: DashboardView(platform: platform)),
      ),
    );
    await tester.pump();
  }

  Future<void> teardown(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
  }

  Rect rectOf(WidgetTester tester, Type type) =>
      tester.getRect(find.byType(type).first);

  double scrollExtentOf(WidgetTester tester) => tester
      .state<ScrollableState>(find.byType(Scrollable).first)
      .position
      .maxScrollExtent;

  testWidgets('the desktop puts proxy groups across the top with no app bar '
      'and fills the bottom with the connections table', (tester) async {
    await pumpDashboard(tester, const Size(1220, 824));

    final groups = rectOf(tester, ProxyGroupsCard);
    final current = rectOf(tester, CurrentOutboundCard);
    final profile = rectOf(tester, ProfilesCard);
    final service = rectOf(tester, ServiceStatusCard);
    final mode = rectOf(tester, OutboundModeBar);
    final systemProxy = tester.getRect(find.byType(NetworkTakeoverTile).first);
    final tun = tester.getRect(find.byType(NetworkTakeoverTile).last);
    final upload = tester.getRect(find.byType(SpeedCard).first);
    final download = tester.getRect(find.byType(SpeedCard).last);
    final table = rectOf(tester, ConnectionsTableCard);

    expect(find.byType(LiveStatusButton), findsNothing);
    expect(find.byType(IntranetIpCard), findsNothing);
    expect(find.byType(MemoryInfo), findsNothing);
    expect(find.byType(OutboundPurityCard), findsNothing);
    expect(find.byType(TodayTrafficCard), findsNothing);
    expect(
      find.descendant(
        of: find.byType(CurrentOutboundCard),
        matching: find.text(currentAppLocalizations.outboundIp),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(ProfilesCard),
        matching: find.text(currentAppLocalizations.todayTraffic),
      ),
      findsOneWidget,
    );
    expect(find.text(currentAppLocalizations.dashboard), findsNothing);
    expect(groups.top, 16);
    expect(groups.height, 92);
    expect(groups.left, closeTo(current.left, 0.01));
    expect(groups.right, closeTo(service.right, 0.01));
    expect(current.top, groups.bottom + 16);
    expect(current.height, 188);
    expect(current.width, closeTo(profile.width * 2 + 16, 0.01));
    expect(profile.top, current.top);
    expect(profile.height, 188);
    expect(profile.left, closeTo(current.right + 16, 0.01));
    expect(service.top, current.top);
    expect(service.height, 188);
    expect(service.left, closeTo(profile.right + 16, 0.01));
    expect(service.width, closeTo(profile.width, 0.01));
    expect(
      tester.widget<ServiceStatusCard>(find.byType(ServiceStatusCard)).columns,
      1,
    );
    expect(mode.top, current.bottom + 16);
    expect(mode.height, 64);
    expect(mode.width, closeTo(current.width, 0.01));
    expect(systemProxy.left, closeTo(profile.left, 0.01));
    expect(tun.right, closeTo(service.right, 0.01));
    expect(upload.top, mode.bottom + 16);
    expect(upload.height, 176);
    expect(upload.left, closeTo(current.left, 0.01));
    expect(upload.width, closeTo(current.width, 0.01));
    expect(download.top, upload.top);
    expect(download.height, 176);
    expect(download.left, closeTo(upload.right + 16, 0.01));
    expect(download.width, closeTo(current.width, 0.01));
    expect(download.right, closeTo(service.right, 0.01));
    expect(table.top, upload.bottom + 16);
    expect(table.left, closeTo(current.left, 0.01));
    expect(table.right, closeTo(service.right, 0.01));
    expect(table.bottom, 824 - 24);
    expect(scrollExtentOf(tester), 0);
    expect(find.byType(OutboundModeCard), findsNothing);
    expect(tester.takeException(), isNull);

    await teardown(tester);
  });

  testWidgets('the table lines its text up with the column', (tester) async {
    seedGroups(3);
    for (final size in const [Size(1220, 824), Size(1000, 900)]) {
      await pumpDashboard(tester, size);

      expect(
        tester.getTopLeft(find.text(currentAppLocalizations.source)).dx,
        closeTo(tester.getTopLeft(find.byGlyph(AppGlyphs.status)).dx, 0.01),
      );

      await teardown(tester);
    }
  });

  testWidgets('desktop places profiles and services in the top row and wide '
      'upload/download trend cards across the middle row', (tester) async {
    for (final (size, expectedServiceColumns) in const [
      (Size(860, 900), 1),
      (Size(1000, 900), 1),
      (Size(1220, 824), 1),
      (Size(1440, 900), 2),
      (Size(2560, 1440), 2),
    ]) {
      await pumpDashboard(tester, size, platform: SupportPlatform.Windows);

      final current = rectOf(tester, CurrentOutboundCard);
      final profile = rectOf(tester, ProfilesCard);
      final service = rectOf(tester, ServiceStatusCard);
      final upload = tester.getRect(find.byType(SpeedCard).first);
      final download = tester.getRect(find.byType(SpeedCard).last);
      final gap = cardSpacingOf(
        tester.element(find.byType(CurrentOutboundCard)),
        container.read(viewModeProvider),
      );
      expect(find.byType(IntranetIpCard), findsNothing);
      expect(find.byType(MemoryInfo), findsNothing);
      expect(find.byType(OutboundPurityCard), findsNothing);
      expect(find.byType(TodayTrafficCard), findsNothing);
      expect(profile.top, current.top);
      expect(profile.left, closeTo(current.right + gap, 0.01));
      expect(service.top, profile.top);
      expect(service.left, closeTo(profile.right + gap, 0.01));
      expect(service.width, closeTo(profile.width, 0.01));
      expect(upload.left, closeTo(current.left, 0.01));
      expect(upload.width, closeTo(current.width, 0.01));
      expect(download.top, upload.top);
      expect(download.left, closeTo(upload.right + gap, 0.01));
      expect(download.width, closeTo(current.width, 0.01));
      expect(download.right, closeTo(service.right, 0.01));
      expect(
        tester
            .widget<ServiceStatusCard>(find.byType(ServiceStatusCard))
            .columns,
        expectedServiceColumns,
      );
      expect(tester.takeException(), isNull);

      await teardown(tester);
    }
  });

  testWidgets('the default window opens on four full columns beside the '
      'expanded sidebar and a title bar', (tester) async {
    const sidebar = 220.0;
    const titleBar = 32.0;
    await pumpDashboard(
      tester,
      Size(
        defaultWindowSize.width - sidebar,
        defaultWindowSize.height - titleBar,
      ),
    );

    expect(rectOf(tester, CurrentOutboundCard).height, 188);
    expect(find.byType(ConnectionsTableCard), findsOneWidget);
    expect(tester.takeException(), isNull);

    await teardown(tester);
  });

  testWidgets('a short window keeps the layout with compact rows', (
    tester,
  ) async {
    await pumpDashboard(tester, const Size(1220, 720));

    expect(rectOf(tester, CurrentOutboundCard).height, 160);
    expect(rectOf(tester, ProfilesCard).height, 160);
    expect(rectOf(tester, ServiceStatusCard).height, 160);
    expect(rectOf(tester, OutboundModeBar).height, 56);
    expect(rectOf(tester, SpeedCard).height, 152);
    expect(scrollExtentOf(tester), 0);
    expect(tester.takeException(), isNull);

    await teardown(tester);
  });

  testWidgets('a window too short for the tables gives their height to the '
      'summary card, with no list left to scroll inside the page', (
    tester,
  ) async {
    seedGroups(3);
    await pumpDashboard(tester, const Size(1000, 680));

    final groups = rectOf(tester, ProxyGroupsCard);
    final stats = rectOf(tester, ConnectionStatsCard);
    expect(find.byType(ConnectionsTableCard), findsNothing);
    expect(find.byType(ProxyGroupsSummaryCard), findsNothing);
    expect(stats.height, greaterThan(112));
    expect(stats.bottom, 680 - 24);
    expect(stats.width, closeTo(groups.width, 0.01));
    expect(scrollExtentOf(tester), 0);
    expect(find.byType(Scrollable), findsOneWidget);
    expect(tester.takeException(), isNull);

    await pumpDashboard(tester, const Size(1220, 700));
    expect(find.byType(ConnectionsTableCard), findsNothing);
    expect(find.byType(ConnectionStatsCard), findsOneWidget);

    await pumpDashboard(tester, const Size(1000, 560));
    expect(rectOf(tester, ConnectionStatsCard).height, 112);
    expect(scrollExtentOf(tester), greaterThan(0));
    expect(find.byType(Scrollable), findsOneWidget);
    expect(tester.takeException(), isNull);

    await teardown(tester);
  });

  testWidgets('the tables take the bottom row once it holds a few '
      'connections', (tester) async {
    await pumpDashboard(tester, const Size(924, 737));

    final table = rectOf(tester, ConnectionsTableCard);
    expect(table.height, lessThan(240));
    expect(
      table.height,
      greaterThanOrEqualTo(
        connectionsTableMinHeight(DashboardDensity.compact, 1),
      ),
    );
    expect(find.byType(ConnectionStatsCard), findsNothing);
    expect(tester.takeException(), isNull);

    await teardown(tester);
  });

  testWidgets('a wide window centres columns that stop growing', (
    tester,
  ) async {
    await pumpDashboard(tester, const Size(2560, 1440));

    final current = rectOf(tester, CurrentOutboundCard);
    final service = rectOf(tester, ServiceStatusCard);
    final gap = cardSpacingOf(
      tester.element(find.byType(CurrentOutboundCard)),
      container.read(viewModeProvider),
    );
    expect(rectOf(tester, ProfilesCard).width, 440);
    expect(service.width, 440);
    expect(rectOf(tester, SpeedCard).width, closeTo(440 * 2 + gap, 0.01));
    expect(current.left - 16, closeTo(2560 - 24 - service.right, 0.01));
    expect(rectOf(tester, ConnectionsTableCard).bottom, 1440 - 24);
    expect(tester.takeException(), isNull);

    await teardown(tester);
  });

  testWidgets('a resize lays the cards out for the new width in its first '
      'frame, before the view size catches up', (tester) async {
    await pumpDashboard(tester, const Size(1440, 900));

    tester.view.physicalSize = const Size(600, 800);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(OutboundModeCard), findsOneWidget);
    expect(find.byType(OutboundModeBar), findsNothing);

    tester.view.physicalSize = const Size(800, 900);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(rectOf(tester, OutboundModeBar).width, 800 - 16 - 24);

    tester.view.physicalSize = const Size(1440, 900);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(ConnectionsTableCard), findsOneWidget);

    await teardown(tester);
  });

  testWidgets('larger text grows the box of every line', (tester) async {
    const gib = 1024 * 1024 * 1024;
    final expiry = DateTime.now().add(const Duration(days: 30, hours: 1));
    container.listen(localIpProvider, (_, _) {});
    container.read(localIpProvider.notifier).value = '192.168.100.200';
    container.listen(currentProfileIdProvider, (_, _) {});
    container.read(profilesProvider.notifier)
      ..put(
        Profile(
          id: 1,
          label: 'Primary Subscription',
          type: ProfileType.url,
          url: 'https://sub.example.com/link',
          autoUpdateDuration: Duration.zero,
          lastUpdateDate: DateTime.now().subtract(const Duration(minutes: 5)),
          subscriptionInfo: SubscriptionInfo(
            upload: gib,
            download: 41 * gib,
            total: 100 * gib,
            expire: expiry.millisecondsSinceEpoch ~/ 1000,
          ),
        ),
      )
      ..put(
        const Profile(
          id: 2,
          label: 'Backup',
          type: ProfileType.file,
          autoUpdateDuration: Duration.zero,
        ),
      );
    container.read(currentProfileIdProvider.notifier).value = 1;
    List<String> clipped() => [
      for (final paragraph in tester.renderObjectList<RenderParagraph>(
        find.byType(RichText),
      ))
        if (paragraph.getMaxIntrinsicHeight(paragraph.size.width) >
            paragraph.size.height + 0.5)
          paragraph.text.toPlainText(),
    ];
    for (final (size, platform) in const [
      (Size(860, 900), SupportPlatform.Windows),
      (Size(1000, 1000), SupportPlatform.MacOS),
      (Size(1220, 824), SupportPlatform.Windows),
      (Size(1440, 900), SupportPlatform.MacOS),
      (Size(2560, 1440), SupportPlatform.Windows),
      (Size(1280, 800), SupportPlatform.Android),
      (Size(412, 915), SupportPlatform.Android),
    ]) {
      for (final textScale in const [1.0, 1.2, 1.4]) {
        await pumpDashboard(
          tester,
          size,
          platform: platform,
          textScale: textScale,
        );
        expect(clipped(), isEmpty, reason: '$size $platform x$textScale');
        expect(tester.takeException(), isNull);
      }
    }

    await teardown(tester);
  });

  testWidgets('a mid-width window stacks the same cards in two columns', (
    tester,
  ) async {
    await pumpDashboard(tester, const Size(800, 900));
    final gap = cardSpacingOf(
      tester.element(find.byType(CurrentOutboundCard)),
      ViewMode.laptop,
    );

    final current = rectOf(tester, CurrentOutboundCard);
    final mode = rectOf(tester, OutboundModeBar);
    final tun = tester.getRect(find.byType(NetworkTakeoverTile).last);
    final profile = rectOf(tester, ProfilesCard);
    final service = rectOf(tester, ServiceStatusCard);
    final upload = tester.getRect(find.byType(SpeedCard).first);
    final download = tester.getRect(find.byType(SpeedCard).last);

    expect(find.byType(IntranetIpCard), findsNothing);
    expect(find.byType(MemoryInfo), findsNothing);
    expect(find.byType(OutboundPurityCard), findsNothing);
    expect(find.byType(TodayTrafficCard), findsNothing);
    expect(
      find.descendant(
        of: find.byType(CurrentOutboundCard),
        matching: find.text(currentAppLocalizations.outboundIp),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(ProfilesCard),
        matching: find.text(currentAppLocalizations.todayTraffic),
      ),
      findsOneWidget,
    );
    expect(current.width, 800 - 16 - 24);
    expect(current.width, closeTo(profile.width * 2 + gap, 0.01));
    expect(mode.width, current.width);
    expect(tun.width, closeTo(profile.width, 0.01));
    expect(profile.top, tun.bottom + gap);
    expect(service.top, profile.top);
    expect(service.left, closeTo(profile.right + gap, 0.01));
    expect(service.width, closeTo(profile.width, 0.01));
    expect(upload.top, closeTo(profile.bottom + gap, 0.01));
    expect(upload.width, closeTo(current.width, 0.01));
    expect(download.top, closeTo(upload.bottom + gap, 0.01));
    expect(download.width, closeTo(current.width, 0.01));
    expect(
      tester.widget<ServiceStatusCard>(find.byType(ServiceStatusCard)).columns,
      2,
    );
    expect(find.byType(OutboundModeCard), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.scrollUntilVisible(
      find.byType(ConnectionStatsCard),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    final stats = rectOf(tester, ConnectionStatsCard);
    expect(stats.width, closeTo(current.width, 0.01));
    expect(find.byType(ProxyGroupsCard), findsOneWidget);
    expect(find.byType(ConnectionsTableCard), findsNothing);
    expect(find.byType(Scrollable), findsOneWidget);
    expect(tester.takeException(), isNull);

    await teardown(tester);
  });

  testWidgets('larger text grows the rows and narrows the grid', (
    tester,
  ) async {
    await pumpDashboard(tester, const Size(1400, 1000), textScale: 1.2);
    expect(
      rectOf(tester, CurrentOutboundCard).height,
      closeTo(188 * 1.2, 0.01),
    );
    expect(tester.takeException(), isNull);

    await pumpDashboard(tester, const Size(1000, 1000), textScale: 1.2);
    final current = rectOf(tester, CurrentOutboundCard);
    expect(current.width, 1000 - 16 - 24);
    expect(current.height, closeTo(188 * 1.2, 0.01));
    expect(tester.takeException(), isNull);

    await pumpDashboard(tester, const Size(760, 1000), textScale: 1.2);
    expect(find.byType(ConnectionsTableCard), findsNothing);
    expect(find.byType(OutboundModeBar), findsNothing);
    expect(rectOf(tester, CurrentOutboundCard).width, 560);

    await teardown(tester);
  });

  testWidgets('a narrow desktop window shows the phone cards in a centred '
      'column, takeover in place of the VPN', (tester) async {
    await pumpDashboard(tester, const Size(620, 700));

    final card = rectOf(tester, CurrentOutboundCard);
    expect(card.width, 560);
    expect(card.center.dx, closeTo(310, 0.01));
    expect(find.byType(NetworkTakeoverCard), findsOneWidget);
    expect(find.byType(VpnCard), findsNothing);
    expect(find.byType(OutboundModeCard), findsOneWidget);
    expect(find.byType(OutboundModeBar), findsNothing);

    await teardown(tester);
  });

  testWidgets('a phone shows the saved cards edge to edge', (tester) async {
    await pumpDashboard(
      tester,
      const Size(400, 900),
      platform: SupportPlatform.Android,
    );

    final card = rectOf(tester, CurrentOutboundCard);
    expect(card.left, 16);
    expect(card.right, 400 - 16);
    expect(find.byType(VpnCard), findsOneWidget);
    expect(find.byType(NetworkTakeoverCard), findsNothing);

    await teardown(tester);
  });

  testWidgets('a tablet or a landscape phone gets the same grid, keeping the '
      'VPN switch, intranet IP, and memory cards in the grid', (tester) async {
    for (final size in const [Size(1280, 800), Size(915, 412)]) {
      await pumpDashboard(tester, size, platform: SupportPlatform.Android);

      final mode = rectOf(tester, OutboundModeBar);
      final vpn = rectOf(tester, VpnTile);
      final upload = rectOf(tester, SpeedCard);
      final intranet = rectOf(tester, IntranetIpCard);
      final profile = rectOf(tester, ProfilesCard);
      final service = rectOf(tester, ServiceStatusCard);
      final memory = rectOf(tester, MemoryInfo);
      final gap = cardSpacingOf(
        tester.element(find.byType(CurrentOutboundCard)),
        container.read(viewModeProvider),
      );

      expect(vpn.width, closeTo(mode.width, 0.01));
      expect(vpn.height, mode.height);
      expect(find.byType(NetworkTakeoverTile), findsNothing);
      expect(find.byType(CurrentOutboundCard), findsOneWidget);
      expect(find.byType(NetworkSpeedCard), findsNothing);
      expect(intranet.top, closeTo(mode.bottom + gap, 0.01));
      expect(intranet.width, closeTo(upload.width, 0.01));
      expect(profile.top, intranet.top);
      expect(profile.left, closeTo(intranet.right + gap, 0.01));
      expect(service.top, intranet.top);
      expect(service.left, closeTo(profile.right + gap, 0.01));
      expect(service.width, closeTo(upload.width, 0.01));
      expect(memory.top, intranet.top);
      expect(memory.left, closeTo(service.right + gap, 0.01));
      expect(
        tester
            .widget<ServiceStatusCard>(find.byType(ServiceStatusCard))
            .columns,
        size.width >= 1280 ? 2 : 1,
      );
      expect(tester.takeException(), isNull);
    }

    await pumpDashboard(
      tester,
      const Size(800, 900),
      platform: SupportPlatform.Android,
    );
    final gap = cardSpacingOf(
      tester.element(find.byType(CurrentOutboundCard)),
      container.read(viewModeProvider),
    );
    final intranet = rectOf(tester, IntranetIpCard);
    final profile = rectOf(tester, ProfilesCard);
    final service = rectOf(tester, ServiceStatusCard);
    final memory = rectOf(tester, MemoryInfo);
    expect(profile.top, intranet.top);
    expect(profile.left, closeTo(intranet.right + gap, 0.01));
    expect(service.top, closeTo(intranet.bottom + gap, 0.01));
    expect(memory.top, service.top);
    expect(memory.left, closeTo(service.right + gap, 0.01));
    expect(tester.takeException(), isNull);

    await teardown(tester);
  });
}
