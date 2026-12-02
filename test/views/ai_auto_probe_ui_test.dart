import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/proxies/proxies.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

class _RecordingProxiesAction extends ProxiesAction {
  int probeCalls = 0;

  @override
  Future<bool> probeCurrentProfileAiGateways({bool forceRefresh = true}) async {
    probeCalls++;
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'shows single AI auto-probe switch in Proxies top bar with last-checked time and interval menu',
    (tester) async {
      tester.view.physicalSize = const Size(1024, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime(2026, 11, 25, 12, 30);
      final nineMinutesAgo = now.subtract(const Duration(minutes: 9));
      final recording = _RecordingProxiesAction();
      final profile = Profile.normal(label: 'Airport A').copyWith(id: 1);
      const groups = [
        Group(
          name: 'Main',
          type: GroupType.Selector,
          now: 'JP-01',
          all: [Proxy(name: 'JP-01', type: 'Vless')],
        ),
      ];

      final container = ProviderContainer(
        overrides: [
          aiClockProvider.overrideWithValue(() => now),
          aiPatrolEnabledPlatformProvider.overrideWithValue(false),
          aiAutoProbeOverdueSettleProvider.overrideWithValue(
            const Duration(minutes: 10),
          ),
          viewModeProvider.overrideWithValue(ViewMode.desktop),
          coreStatusProvider.overrideWithBuild((_, _) => CoreStatus.connected),
          currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
          profilesProvider.overrideWith(() => TestProfiles([profile])),
          groupsProvider.overrideWithBuild((_, _) => groups),
          currentGroupsStateProvider.overrideWithValue(
            const GroupsState(value: groups),
          ),
          proxiesActionProvider.overrideWith(() => recording),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;

      container
          .read(purityDataSourceProvider.notifier)
          .setPurity(
            ProxyPurity(
              profileId: profile.id,
              proxyName: 'JP-01',
              agAvailable: true,
              agDelayMs: 165,
              checkedAt: nineMinutesAgo,
            ),
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(child: ProxiesView()),
        ),
      );
      await tester.pumpAndSettle();

      final buttonFinder = find.byKey(const ValueKey('ai_auto_probe_button'));
      expect(buttonFinder, findsOneWidget);
      expect(find.textContaining('9 分钟前'), findsOneWidget);

      // Open menu and enable 15-minute preset (already checked 9 mins ago so
      // it schedules for 6 mins later without immediate re-probe).
      await tester.tap(buttonFinder);
      await tester.pumpAndSettle();

      expect(
        find.text(currentAppLocalizations.aiAutoProbeEveryMinutes(15)),
        findsOneWidget,
      );
      await tester.tap(
        find.text(currentAppLocalizations.aiAutoProbeEveryMinutes(15)),
      );
      await tester.pumpAndSettle();

      expect(container.read(aiAutoProbeProvider).enabled, isTrue);
      expect(container.read(aiAutoProbeProvider).intervalMinutes, 15);
      expect(find.textContaining('15分'), findsOneWidget);

      // Trigger immediate check from menu.
      await tester.tap(buttonFinder);
      await tester.pumpAndSettle();
      await tester.tap(find.text(currentAppLocalizations.aiAutoProbeNow));
      await tester.pumpAndSettle();

      expect(recording.probeCalls, 1);
      expect(
        find.textContaining(currentAppLocalizations.justNow),
        findsOneWidget,
      );

      // Set a custom interval (45 minutes) via dialog.
      await tester.tap(buttonFinder);
      await tester.pumpAndSettle();
      await tester.tap(
        find.text(currentAppLocalizations.aiAutoProbeCustomInterval),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), '45');
      await tester.tap(find.text(currentAppLocalizations.submit));
      await tester.pumpAndSettle();

      expect(container.read(aiAutoProbeProvider).enabled, isTrue);
      expect(container.read(aiAutoProbeProvider).intervalMinutes, 45);
      expect(find.textContaining('45分'), findsOneWidget);

      // Toggle off from menu.
      await tester.tap(buttonFinder);
      await tester.pumpAndSettle();
      await tester.tap(find.text(currentAppLocalizations.aiAutoProbeToggleOff));
      await tester.pumpAndSettle();

      expect(container.read(aiAutoProbeProvider).enabled, isFalse);
      expect(container.read(aiAutoProbeProvider).intervalMinutes, 45);
      expect(tester.takeException(), isNull);
    },
  );
}
