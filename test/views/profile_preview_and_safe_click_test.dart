import 'dart:async';

import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/proxies/profiles_strip.dart';
import 'package:fl_clash/views/proxies/proxies.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

class _MockCore extends Mock implements CoreHandlerInterface {}

class _RecordingSetupAction extends SetupAction {
  final Map<int, PreviewProfileParams> previewParamsById;

  _RecordingSetupAction(this.previewParamsById);

  @override
  Future<PreviewProfileParams> buildPreviewParams(int profileId) async {
    return previewParamsById[profileId] ??
        PreviewProfileParams(profileId: profileId, yaml: 'proxies: []\n');
  }
}

class _RecordingProxiesAction extends ProxiesAction {
  final List<(String, String)> activeChanges = [];
  final List<(String, int?)> delayTests = [];
  final List<(String, int?)> purityTests = [];

  @override
  void changeProxyDebounce(String groupName, String proxyName) {
    activeChanges.add((groupName, proxyName));
  }

  @override
  Future<void> proxyDelayTest(
    Proxy proxy, [
    String? testUrl,
    int? previewProfileId,
  ]) async {
    delayTests.add((proxy.name, previewProfileId));
  }

  @override
  Future<void> proxyPurityTest(
    Proxy proxy, {
    bool forceRefresh = true,
    bool includeIpQuality = false,
    int? previewProfileId,
  }) async {
    purityTests.add((proxy.name, previewProfileId));
  }

  @override
  Future<void> ensureProxyIpQuality(
    String proxyName, {
    bool forceRefresh = false,
    int? previewProfileId,
  }) async {}
}

class _RecordingProfilesAction extends ProfilesAction {
  final List<int> updatedProfileIds = [];
  final Map<int, Completer<void>> pendingById = {};

  @override
  Future<void> updateProfile(
    Profile profile, {
    bool showLoading = false,
  }) async {
    updatedProfileIds.add(profile.id);
    final operation = showLoading
        ? ref.read(updatingKeysProvider.notifier).start(profile.updatingKey)
        : null;
    try {
      final completer = pendingById[profile.id];
      if (completer != null) {
        await completer.future;
      }
    } finally {
      if (operation != null) {
        ref
            .read(updatingKeysProvider.notifier)
            .stop(profile.updatingKey, operation);
      }
    }
  }
}

void main() {
  setUpAll(() {
    registerFallbackValue(
      const PreviewProfileParams(profileId: 1, yaml: 'proxies: []\n'),
    );
  });

  testWidgets(
    'tapping a node card opens purity details without switching, while the corner circle switches',
    (tester) async {
      tester.view.physicalSize = const Size(1100, 820);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final active = Profile.normal(label: 'Airport A').copyWith(
        selectedMap: {'Proxy': 'US-1'},
        unfoldSet: {'Proxy'},
        currentGroupName: 'Proxy',
      );
      const group = Group(
        type: GroupType.Selector,
        name: 'Proxy',
        now: 'US-1',
        hidden: false,
        all: [
          Proxy(name: 'US-1', type: 'Trojan'),
          Proxy(name: 'JP-1', type: 'Trojan'),
        ],
      );
      final proxiesAction = _RecordingProxiesAction();
      final container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(() => TestProfiles([active])),
          currentProfileIdProvider.overrideWithBuild((_, _) => active.id),
          groupsProvider.overrideWithValue([group]),
          proxiesActionProvider.overrideWith(() => proxiesAction),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container
          .read(viewSizeProvider.notifier)
          .update((_) => const Size(1100, 820));
      container
          .read(proxiesStyleSettingProvider.notifier)
          .update(
            (state) => state.copyWith(
              type: ProxiesType.list,
              layout: ProxiesLayout.loose,
            ),
          );
      container.read(purityDataSourceProvider.notifier).setPurities([
        ProxyPurity(
          profileId: active.id,
          proxyName: 'JP-1',
          exitIp: '203.0.113.10',
          score: 96,
          googleReachable: true,
          checkedAt: DateTime.now(),
        ),
      ]);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(child: ProxiesView()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('JP-1'));
      await tester.pumpAndSettle();

      expect(proxiesAction.activeChanges, isEmpty);
      expect(find.text('AI 网关实测'), findsOneWidget);
      await tester.drag(find.byType(ListView).last, const Offset(0, -300));
      await tester.pumpAndSettle();
      await tester.tap(find.text('展开明细'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).last, const Offset(0, -250));
      await tester.pumpAndSettle();
      expect(find.text('203.0.113.10'), findsOneWidget);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      final selectBtn = find.byKey(const ValueKey('proxy_select_Proxy_JP-1'));
      expect(selectBtn, findsOneWidget);
      await tester.tap(selectBtn);
      await tester.pumpAndSettle();

      expect(proxiesAction.activeChanges, [('Proxy', 'JP-1')]);
    },
  );

  testWidgets(
    'tapping an inactive profile previews its nodes without activating, pre-selects safely, and activates on button click',
    (tester) async {
      tester.view.physicalSize = const Size(1100, 820);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final active = Profile.normal(label: 'Airport A').copyWith(
        selectedMap: {'Proxy': 'Shared HK'},
        unfoldSet: {'Proxy'},
        currentGroupName: 'Proxy',
      );
      final inactive = Profile.normal(label: 'Airport B').copyWith(
        selectedMap: const {},
        unfoldSet: {'BGroup'},
        currentGroupName: 'BGroup',
      );

      final mockCore = _MockCore();
      when(() => mockCore.clearPreview()).thenAnswer((_) async {});
      when(() => mockCore.previewProfile(any())).thenAnswer(
        (_) async => const ProxiesData(
          all: ['BGroup'],
          proxies: {
            'BGroup': {
              'name': 'BGroup',
              'type': 'Selector',
              'hidden': false,
              'all': ['Shared HK', 'B-Clean-US'],
              'now': 'Shared HK',
            },
            'Shared HK': {'name': 'Shared HK', 'type': 'Trojan'},
            'B-Clean-US': {'name': 'B-Clean-US', 'type': 'Trojan'},
          },
        ),
      );

      final proxiesAction = _RecordingProxiesAction();
      final container = ProviderContainer(
        overrides: [
          coreHandlerProvider.overrideWithValue(
            CoreController.scoped(mockCore),
          ),
          profilesProvider.overrideWith(() => TestProfiles([active, inactive])),
          currentProfileIdProvider.overrideWithBuild((_, _) => active.id),
          groupsProvider.overrideWithValue(const [
            Group(
              type: GroupType.Selector,
              name: 'Proxy',
              now: 'Shared HK',
              hidden: false,
              all: [Proxy(name: 'Shared HK', type: 'Trojan')],
            ),
          ]),
          setupActionProvider.overrideWith(
            () => _RecordingSetupAction({
              inactive.id: PreviewProfileParams(
                profileId: inactive.id,
                yaml: 'proxies: []\n',
              ),
            }),
          ),
          proxiesActionProvider.overrideWith(() => proxiesAction),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container
          .read(viewSizeProvider.notifier)
          .update((_) => const Size(1100, 820));
      container
          .read(proxiesStyleSettingProvider.notifier)
          .update(
            (state) => state.copyWith(
              type: ProxiesType.list,
              layout: ProxiesLayout.loose,
            ),
          );
      container.read(purityDataSourceProvider.notifier).setPurities([
        ProxyPurity(
          profileId: active.id,
          proxyName: 'Shared HK',
          score: 40,
          googleReachable: true,
          checkedAt: DateTime.now(),
        ),
        ProxyPurity(
          profileId: inactive.id,
          proxyName: 'Shared HK',
          score: 98,
          googleReachable: true,
          checkedAt: DateTime.now(),
        ),
      ]);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(child: ProxiesView()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('40分'), findsOneWidget);
      expect(find.byType(ProfilePreviewBanner), findsNothing);

      await tester.tap(find.text('Airport B'));
      await tester.pump();
      await tester.runAsync(() async {
        for (var i = 0; i < 40; i++) {
          if (!container.read(profilePreviewProvider).isLoading &&
              container.read(profilePreviewProvider).groups.isNotEmpty) {
            break;
          }
          await Future<void>.delayed(const Duration(milliseconds: 25));
        }
      });
      await tester.pumpAndSettle();

      expect(container.read(currentProfileIdProvider), active.id);
      expect(container.read(effectiveViewedProfileIdProvider), inactive.id);
      expect(find.byType(ProfilePreviewBanner), findsOneWidget);
      expect(find.text('B-Clean-US'), findsOneWidget);
      expect(find.text('98分'), findsOneWidget);

      final preselectBtn = find.byKey(
        const ValueKey('proxy_select_BGroup_B-Clean-US'),
      );
      expect(preselectBtn, findsOneWidget);
      await tester.tap(preselectBtn);
      await tester.pumpAndSettle();

      expect(proxiesAction.activeChanges, isEmpty);
      expect(container.read(currentProfileIdProvider), active.id);
      expect(
        container
            .read(profilesProvider)
            .getProfile(inactive.id)
            ?.selectedMap['BGroup'],
        'B-Clean-US',
      );

      final activateBannerBtn = find.descendant(
        of: find.byType(ProfilePreviewBanner),
        matching: find.text('启用此配置'),
      );
      expect(activateBannerBtn, findsOneWidget);
      await tester.tap(activateBannerBtn);
      await tester.pumpAndSettle();

      expect(container.read(currentProfileIdProvider), inactive.id);
      expect(container.read(effectiveViewedProfileIdProvider), inactive.id);
      expect(find.byType(ProfilePreviewBanner), findsNothing);
    },
  );

  testWidgets(
    'top sync button updates all URL subscriptions while each card button updates only its own subscription',
    (tester) async {
      tester.view.physicalSize = const Size(1100, 820);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final urlA = Profile.normal(
        label: 'Airport A',
        url: 'https://example.com/a.yaml',
      ).copyWith(currentGroupName: 'Proxy', unfoldSet: {'Proxy'});
      final urlB = Profile.normal(
        label: 'Airport B',
        url: 'https://example.com/b.yaml',
      );
      final localFile = Profile.normal(label: 'Local Profile');

      final profilesAction = _RecordingProfilesAction();
      final pendingB = Completer<void>();
      profilesAction.pendingById[urlB.id] = pendingB;

      final container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(
            () => TestProfiles([urlA, urlB, localFile]),
          ),
          currentProfileIdProvider.overrideWithBuild((_, _) => urlA.id),
          groupsProvider.overrideWithValue(const [
            Group(
              type: GroupType.Selector,
              name: 'Proxy',
              now: 'US-1',
              hidden: false,
              all: [Proxy(name: 'US-1', type: 'Trojan')],
            ),
          ]),
          profilesActionProvider.overrideWith(() => profilesAction),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container
          .read(viewSizeProvider.notifier)
          .update((_) => const Size(1100, 820));

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(child: ProxiesView()),
        ),
      );
      await tester.pumpAndSettle();

      // Top toolbar button uses "更新全部订阅" tooltip.
      final updateAllButton = find.byTooltip('更新全部订阅');
      expect(updateAllButton, findsOneWidget);

      // URL profile cards have their own update buttons; local profile card does not.
      final updateBtnA = find.byKey(ValueKey('profile_update_${urlA.id}'));
      final updateBtnB = find.byKey(ValueKey('profile_update_${urlB.id}'));
      final updateBtnLocal = find.byKey(
        ValueKey('profile_update_${localFile.id}'),
      );
      expect(updateBtnA, findsOneWidget);
      expect(updateBtnB, findsOneWidget);
      expect(updateBtnLocal, findsNothing);

      // Tapping B's card button updates only B without previewing or activating B.
      await tester.tap(updateBtnB);
      await tester.pump();

      expect(profilesAction.updatedProfileIds, [urlB.id]);
      expect(container.read(currentProfileIdProvider), urlA.id);
      expect(container.read(effectiveViewedProfileIdProvider), urlA.id);
      expect(
        find.descendant(
          of: updateBtnB,
          matching: find.byType(ActivityIndicator),
        ),
        findsOneWidget,
      );

      // Tapping while updating does not duplicate updates or switch preview.
      await tester.tap(updateBtnB);
      await tester.pump();
      expect(profilesAction.updatedProfileIds, [urlB.id]);
      expect(container.read(effectiveViewedProfileIdProvider), urlA.id);

      pendingB.complete();
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: updateBtnB,
          matching: find.byType(ActivityIndicator),
        ),
        findsNothing,
      );

      // Tapping the top "更新全部订阅" button updates all URL profiles only.
      profilesAction.updatedProfileIds.clear();
      profilesAction.pendingById.clear();
      await tester.tap(updateAllButton);
      await tester.pumpAndSettle();

      expect(profilesAction.updatedProfileIds, [urlA.id, urlB.id]);
    },
  );
}
