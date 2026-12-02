import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/dashboard/widgets/network_takeover.dart';
import 'package:fl_clash/views/proxies/card.dart';
import 'package:fl_clash/views/proxies/list.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/host_scaffold.dart';
import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

class _RecordingCommonAction extends CommonAction {
  static int toggleCount = 0;

  @override
  void toggleRunning() {
    toggleCount++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    _RecordingCommonAction.toggleCount = 0;
  });

  testWidgets(
    'shows TUN conflict notice and switches to system proxy in one tap',
    (tester) async {
      tester.view.physicalSize = const Size(900, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final profile = Profile.normal();
      final container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(() => TestProfiles([profile])),
          currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
          networkInterfaceProbeProvider.overrideWithValue(
            () async => const [
              NetworkInterfaceSnapshot(
                name: 'Mihomo',
                addresses: ['198.18.0.1'],
              ),
            ],
          ),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith.tun(enable: true));
      container
          .read(networkSettingProvider.notifier)
          .update((state) => state.copyWith(systemProxy: false));

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TestApp(
            homeBuilder: (child) => HostScaffold(body: child),
            child: ListView(
              children: const [
                ProxyTakeoverNotice(showNotStarted: true),
                NetworkTakeoverCard(),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      if (system.isWindows) {
        expect(
          find.byKey(const ValueKey('proxy_takeover_notice_tunConflict')),
          findsOneWidget,
        );
        expect(find.textContaining('Mihomo'), findsAtLeastNWidgets(2));
        expect(
          find.text(currentAppLocalizations.tunConflictTileSubtitle('Mihomo')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey('takeover_notice_switch_system_proxy')),
        );
        await tester.pumpAndSettle();

        expect(container.read(patchClashConfigProvider).tun.enable, isFalse);
        expect(container.read(networkSettingProvider).systemProxy, isTrue);
        expect(
          find.byKey(const ValueKey('proxy_takeover_notice_tunConflict')),
          findsNothing,
        );
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'shows not-started notice on ProxiesListView and starts proxy on tap',
    (tester) async {
      tester.view.physicalSize = const Size(960, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const group = Group(
        name: 'Proxies',
        type: GroupType.Selector,
        all: [Proxy(name: 'US 07', type: 'Hysteria2')],
      );
      final profile = Profile.normal().copyWith(unfoldSet: {'Proxies'});
      final container = ProviderContainer(
        overrides: [
          viewModeProvider.overrideWithValue(ViewMode.desktop),
          profilesProvider.overrideWith(() => TestProfiles([profile])),
          currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
          currentGroupsStateProvider.overrideWithValue(
            const GroupsState(value: [group]),
          ),
          groupsProvider.overrideWithValue(const [group]),
          commonActionProvider.overrideWith(_RecordingCommonAction.new),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;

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

      expect(
        find.byKey(const ValueKey('proxy_not_started_chip')),
        findsOneWidget,
      );
      expect(
        find.text(currentAppLocalizations.proxyNotStartedChipLabel),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('proxy_not_started_chip')));
      await tester.pump();
      expect(_RecordingCommonAction.toggleCount, 1);

      // Once running with system proxy enabled, the chip disappears cleanly.
      container.read(runTimeProvider.notifier).value = 1000;
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('proxy_not_started_chip')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'shows no-takeover notice when running on Windows with both switches off',
    (tester) async {
      tester.view.physicalSize = const Size(900, 500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final profile = Profile.normal();
      final container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(() => TestProfiles([profile])),
          currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container.read(runTimeProvider.notifier).value = 2000;
      container
          .read(networkSettingProvider.notifier)
          .update((state) => state.copyWith(systemProxy: false));
      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith.tun(enable: false));

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TestApp(
            homeBuilder: (child) => HostScaffold(body: child),
            child: const ProxyTakeoverNotice(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      if (system.isWindows) {
        expect(
          find.byKey(const ValueKey('proxy_takeover_notice_noTakeover')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('takeover_notice_enable_system_proxy')),
        );
        await tester.pumpAndSettle();
        expect(container.read(networkSettingProvider).systemProxy, isTrue);
        expect(
          find.byKey(const ValueKey('proxy_takeover_notice_noTakeover')),
          findsNothing,
        );
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ProxyCard excludes volatile delay and purity rows from Windows semantics',
    (tester) async {
      const proxy = Proxy(name: 'US 07', type: 'Hysteria2');
      const group = Group(
        name: 'Proxies',
        type: GroupType.Selector,
        all: [proxy],
      );
      final profile = Profile.normal();
      final container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(() => TestProfiles([profile])),
          currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
          groupsProvider.overrideWithValue(const [group]),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(
            child: HostScaffold(
              body: SizedBox(
                width: 280,
                height: 110,
                child: ProxyCard(
                  groupName: 'Proxies',
                  testUrl: null,
                  proxy: proxy,
                  groupType: GroupType.Selector,
                  type: ProxyCardType.compact,
                  showPurity: true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final exclusions = tester
          .widgetList<ExcludeSemantics>(
            find.descendant(
              of: find.byType(ProxyCard),
              matching: find.byType(ExcludeSemantics),
            ),
          )
          .where((widget) => widget.excluding == system.isWindows)
          .toList();
      expect(exclusions.length, greaterThanOrEqualTo(2));
      expect(find.text('US 07'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
