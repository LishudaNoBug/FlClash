import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/proxies/ai_dual_track_bar.dart';
import 'package:fl_clash/views/proxies/list.dart';
import 'package:fl_clash/views/proxies/profiles_strip.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/host_scaffold.dart';
import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

class _MockCore extends Mock implements CoreHandlerInterface {}

class _RecordingProxiesAction extends ProxiesAction {
  final List<String> probedGroups = [];

  @override
  Future<void> purityTestPageGroup(
    String groupName, {
    bool matchSearch = true,
    int? previewProfileId,
  }) async {
    probedGroups.add(groupName);
  }
}

class _UnsupportedPopupPort extends AiSwitchPopupPort {
  const _UnsupportedPopupPort();

  @override
  bool get isSupported => false;

  @override
  Future<bool> show(
    AiSwitchPopupRequest request,
    void Function(AiSwitchPopupAction action) onAction,
  ) async => false;

  @override
  Future<void> dismiss(String id) async {}
}

void main() {
  setUpAll(() {
    registerFallbackValue(
      const ChangeProxyParams(
        groupName: aiAntigravityGroupName,
        proxyName: 'US-1',
      ),
    );
  });

  testWidgets(
    'puts AI toggle inside each profile card independently, hides top status bar, and shows reoptimize on all 3 AI group headers',
    (tester) async {
      tester.view.physicalSize = const Size(960, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final core = _MockCore();
      when(
        () => core.changeProxy(any()),
      ).thenAnswer((_) async => const ChangeProxyResult(changed: true));
      final recordingProxies = _RecordingProxiesAction();

      const longNode = '🇺🇸凤凰城3号超长名称测试节点-CN2-GIA-住宅原生';
      const openAiNode = '🇺🇸ai解锁';
      const groups = [
        Group(
          name: aiAntigravityGroupName,
          type: GroupType.Selector,
          now: longNode,
          all: [
            Proxy(name: 'Main', type: 'Selector'),
            Proxy(name: 'DIRECT', type: 'Direct'),
            Proxy(name: longNode, type: 'Trojan'),
            Proxy(name: openAiNode, type: 'Trojan'),
          ],
        ),
        Group(
          name: aiGeminiGroupName,
          type: GroupType.Selector,
          now: longNode,
          all: [
            Proxy(name: 'Main', type: 'Selector'),
            Proxy(name: 'DIRECT', type: 'Direct'),
            Proxy(name: longNode, type: 'Trojan'),
            Proxy(name: openAiNode, type: 'Trojan'),
          ],
        ),
        Group(
          name: aiOpenAiGroupName,
          type: GroupType.Selector,
          now: openAiNode,
          all: [
            Proxy(name: 'Main', type: 'Selector'),
            Proxy(name: 'DIRECT', type: 'Direct'),
            Proxy(name: longNode, type: 'Trojan'),
            Proxy(name: openAiNode, type: 'Trojan'),
          ],
        ),
        Group(
          name: 'Main',
          type: GroupType.Selector,
          now: longNode,
          all: [
            Proxy(name: longNode, type: 'Trojan'),
            Proxy(name: openAiNode, type: 'Trojan'),
          ],
        ),
      ];
      final profile1 = Profile.normal(label: 'Airport A').copyWith(
        id: 1,
        selectedMap: {
          aiAntigravityGroupName: longNode,
          aiGeminiGroupName: longNode,
          aiOpenAiGroupName: openAiNode,
        },
        unfoldSet: {'Main'},
      );
      final profile2 = Profile.normal(label: 'Airport B').copyWith(id: 2);

      final container = ProviderContainer(
        overrides: [
          coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
          aiRoutingSettleDurationProvider.overrideWithValue(Duration.zero),
          aiPatrolEnabledPlatformProvider.overrideWithValue(false),
          aiSwitchPopupPortProvider.overrideWithValue(
            const _UnsupportedPopupPort(),
          ),
          viewModeProvider.overrideWithValue(ViewMode.desktop),
          currentProfileIdProvider.overrideWithBuild((_, _) => profile1.id),
          profilesProvider.overrideWith(
            () => TestProfiles([profile1, profile2]),
          ),
          currentGroupsStateProvider.overrideWithValue(
            const GroupsState(value: groups),
          ),
          proxiesActionProvider.overrideWith(() => recordingProxies),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container.read(groupsProvider.notifier).value = groups;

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

      // Enabled by default on fresh config; top status bar is gone.
      expect(container.read(profileAiDualTrackEnabledProvider(1)), isTrue);
      expect(container.read(profileAiDualTrackEnabledProvider(2)), isTrue);
      expect(find.text('G:'), findsNothing);
      expect(find.text('O:'), findsNothing);
      expect(find.byType(AiSwitchSuggestionBanner), findsNothing);
      expect(
        tester.getRect(find.byType(ListHeader).first).top,
        tester.getRect(find.byType(ProfilesStrip)).bottom,
      );

      // Both subscription cards are visible side-by-side in narrow vertical cards.
      final card1Rect = tester.getRect(
        find.byKey(const ValueKey('strip_profile_1')),
      );
      final card2Rect = tester.getRect(
        find.byKey(const ValueKey('strip_profile_2')),
      );
      expect(card1Rect.top, card2Rect.top);
      expect(card1Rect.width, lessThan(220));
      expect(card1Rect.height, greaterThan(90));

      // Per-profile toggles live inside each subscription card.
      final toggle1 = find.byKey(const ValueKey('profile_ai_dual_track_1'));
      final toggle2 = find.byKey(const ValueKey('profile_ai_dual_track_2'));
      expect(toggle1, findsOneWidget);
      expect(toggle2, findsOneWidget);
      expect(
        find.byKey(const ValueKey('ai_reoptimize_$aiAntigravityGroupName')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('ai_reoptimize_$aiGeminiGroupName')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('ai_reoptimize_$aiOpenAiGroupName')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      // Toggling profile 1 OFF leaves profile 2 ON and hides reoptimize on active groups.
      await tester.tap(toggle1);
      await tester.pumpAndSettle();
      expect(container.read(profileAiDualTrackEnabledProvider(1)), isFalse);
      expect(container.read(profileAiDualTrackEnabledProvider(2)), isTrue);
      expect(container.read(effectiveViewedProfileIdProvider), profile1.id);
      expect(
        find.byKey(const ValueKey('ai_reoptimize_$aiAntigravityGroupName')),
        findsNothing,
      );

      // Toggling profile 2 OFF does not switch viewed profile away from profile 1.
      await tester.tap(toggle2);
      await tester.pumpAndSettle();
      expect(container.read(profileAiDualTrackEnabledProvider(2)), isFalse);
      expect(container.read(effectiveViewedProfileIdProvider), profile1.id);

      // Toggling profile 1 back ON restores reoptimize button on AI group headers.
      await tester.tap(toggle1);
      await tester.pumpAndSettle();
      expect(container.read(profileAiDualTrackEnabledProvider(1)), isTrue);
      expect(
        find.byKey(const ValueKey('ai_reoptimize_$aiAntigravityGroupName')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'shows in-app AI switch confirmation banner on non-Windows and switches on confirm',
    (tester) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final core = _MockCore();
      final switched = <ChangeProxyParams>[];
      when(() => core.changeProxy(any())).thenAnswer((invocation) async {
        switched.add(
          invocation.positionalArguments.single as ChangeProxyParams,
        );
        return const ChangeProxyResult(changed: true);
      });
      when(
        () => core.getProxies(),
      ).thenAnswer((_) async => const ProxiesData(proxies: {}, all: []));

      const groups = [
        Group(
          name: aiAntigravityGroupName,
          type: GroupType.Selector,
          now: 'US-Slow',
          all: [
            Proxy(name: 'US-Slow', type: 'Trojan'),
            Proxy(name: 'US-Fast', type: 'Trojan'),
          ],
        ),
        Group(
          name: aiGeminiGroupName,
          type: GroupType.Selector,
          now: 'US-Fast',
          all: [
            Proxy(name: 'US-Slow', type: 'Trojan'),
            Proxy(name: 'US-Fast', type: 'Trojan'),
          ],
        ),
        Group(
          name: aiOpenAiGroupName,
          type: GroupType.Selector,
          now: 'US-Fast',
          all: [
            Proxy(name: 'US-Slow', type: 'Trojan'),
            Proxy(name: 'US-Fast', type: 'Trojan'),
          ],
        ),
      ];
      final profile = Profile.normal().copyWith(
        id: 1,
        selectedMap: {
          aiAntigravityGroupName: 'US-Slow',
          aiGeminiGroupName: 'US-Fast',
          aiOpenAiGroupName: 'US-Fast',
        },
        unfoldSet: {aiAntigravityGroupName},
      );

      final container = ProviderContainer(
        overrides: [
          coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
          aiRoutingSettleDurationProvider.overrideWithValue(Duration.zero),
          aiPatrolEnabledPlatformProvider.overrideWithValue(false),
          aiSwitchPopupPortProvider.overrideWithValue(
            const _UnsupportedPopupPort(),
          ),
          viewModeProvider.overrideWithValue(ViewMode.mobile),
          currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
          profilesProvider.overrideWith(() => TestProfiles([profile])),
          currentGroupsStateProvider.overrideWithValue(
            const GroupsState(value: groups),
          ),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container.read(groupsProvider.notifier).value = groups;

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

      // Current locked node becomes unavailable while US-Fast is 140ms.
      container.read(purityDataSourceProvider.notifier).setPurities([
        ProxyPurity(
          profileId: 1,
          proxyName: 'US-Slow',
          agAvailable: false,
          gmAvailable: false,
          checkedAt: DateTime(2026, 11, 24),
        ),
        ProxyPurity(
          profileId: 1,
          proxyName: 'US-Fast',
          agAvailable: true,
          agDelayMs: 140,
          gmAvailable: true,
          gmDelayMs: 140,
          cxAvailable: true,
          cxDelayMs: 150,
          checkedAt: DateTime(2026, 11, 24),
        ),
      ]);
      await tester.pumpAndSettle();

      // Must NOT silently switch; shows confirmation banner instead.
      expect(switched, isEmpty);
      expect(find.byType(AiSwitchSuggestionBanner), findsOneWidget);
      expect(find.text('留在原地'), findsOneWidget);
      expect(find.text('切换过去'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('ai_switch_banner_switch')));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      debouncer.cancel(FunctionTag.updateGroups);

      expect(switched, [
        const ChangeProxyParams(
          groupName: aiAntigravityGroupName,
          proxyName: 'US-Fast',
        ),
      ]);
      expect(find.byType(AiSwitchSuggestionBanner), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
