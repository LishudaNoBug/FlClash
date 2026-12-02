import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await preferences.rebind();
  });

  group('ProxyGroupPrefsController', () {
    test(
      'provides smart AI group defaults and keeps filters/sorts isolated per profile and group',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final state = container.read(proxyGroupPrefsProvider);
        expect(
          state.sortFor(1, aiAntigravityGroupName),
          ProxiesSortType.antigravityDelay,
        );
        expect(
          state.sortFor(1, aiGeminiGroupName),
          ProxiesSortType.geminiDelay,
        );
        expect(state.sortFor(1, aiOpenAiGroupName), ProxiesSortType.codexDelay);
        expect(state.sortFor(1, 'Main'), ProxiesSortType.none);
        expect(state.filterFor(1, aiAntigravityGroupName).isEmpty, isTrue);

        final notifier = container.read(proxyGroupPrefsProvider.notifier);
        notifier.toggleAntigravity(1, 'Main');
        notifier.toggleHideTimeout(1, 'Main');
        notifier.toggleCountry(1, aiAntigravityGroupName, 'us');
        notifier.setSortType(1, aiAntigravityGroupName, ProxiesSortType.none);
        notifier.setSortType(1, 'Main', ProxiesSortType.delay);
        notifier.toggleCountry(2, aiOpenAiGroupName, 'jp');

        final updated = container.read(proxyGroupPrefsProvider);
        expect(updated.filterFor(1, 'Main').antigravityOnly, isTrue);
        expect(updated.filterFor(1, 'Main').hideTimeout, isTrue);
        expect(updated.filterFor(1, aiAntigravityGroupName).countries, {'US'});
        // Explicit ProxiesSortType.none overrides AI-Antigravity's default sort.
        expect(
          updated.sortFor(1, aiAntigravityGroupName),
          ProxiesSortType.none,
        );

        // Other group in same profile is unaffected.
        expect(updated.sortFor(1, 'Main'), ProxiesSortType.delay);

        // Same group name in another profile is isolated.
        expect(updated.filterFor(2, aiAntigravityGroupName).isEmpty, isTrue);
        expect(
          updated.sortFor(2, aiAntigravityGroupName),
          ProxiesSortType.antigravityDelay,
        );
        expect(
          updated.sortFor(2, aiGeminiGroupName),
          ProxiesSortType.geminiDelay,
        );
        expect(updated.filterFor(2, aiOpenAiGroupName).countries, {'JP'});

        // Wait for async SharedPreferences write and verify JSON round-trip.
        await Future<void>.delayed(const Duration(milliseconds: 20));
        final saved = await preferences.getProxyGroupViewPrefs();
        expect(saved, isNotNull);

        final restored = ProxyGroupPrefsState.fromJson(saved!);
        expect(restored.filterFor(1, 'Main').antigravityOnly, isTrue);
        expect(restored.filterFor(1, 'Main').hideTimeout, isTrue);
        expect(restored.filterFor(1, aiAntigravityGroupName).countries, {'US'});
        expect(
          restored.sortFor(1, aiAntigravityGroupName),
          ProxiesSortType.none,
        );
        expect(restored.sortFor(1, 'Main'), ProxiesSortType.delay);
        expect(restored.filterFor(2, aiOpenAiGroupName).countries, {'JP'});
      },
    );

    test(
      'restricts AI groups to their own AI delay sort and region-only filters',
      () {
        expect(availableSortTypesForGroup(aiGeminiGroupName), const [
          ProxiesSortType.none,
          ProxiesSortType.geminiDelay,
          ProxiesSortType.delay,
          ProxiesSortType.name,
          ProxiesSortType.purity,
        ]);
        expect(availableSortTypesForGroup(aiAntigravityGroupName), const [
          ProxiesSortType.none,
          ProxiesSortType.antigravityDelay,
          ProxiesSortType.delay,
          ProxiesSortType.name,
          ProxiesSortType.purity,
        ]);
        expect(availableSortTypesForGroup(aiOpenAiGroupName), const [
          ProxiesSortType.none,
          ProxiesSortType.codexDelay,
          ProxiesSortType.delay,
          ProxiesSortType.name,
          ProxiesSortType.purity,
        ]);
        expect(availableSortTypesForGroup('Main'), ProxiesSortType.values);

        // Legacy persisted non-country filters and foreign AI delay sorts are
        // sanitized when read on AI groups.
        final legacy = ProxyGroupPrefsState.fromJson({
          '1': {
            aiGeminiGroupName: {
              'sortType': ProxiesSortType.antigravityDelay.name,
              'filter': {
                'antigravityOnly': true,
                'geminiOnly': true,
                'codexOnly': true,
                'hideTimeout': true,
                'countries': ['US'],
              },
            },
          },
        });
        expect(
          legacy.sortFor(1, aiGeminiGroupName),
          ProxiesSortType.geminiDelay,
        );
        expect(
          legacy.filterFor(1, aiGeminiGroupName),
          const ProxyFilter(countries: {'US'}),
        );
        expect(legacy.hideTimeoutFor(1, aiGeminiGroupName), isFalse);
      },
    );

    test('GroupSearchController isolates ephemeral queries per group', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(groupSearchProvider.notifier);
      notifier.open(1, 'Main');
      notifier.setQuery(1, 'Main', 'HK');

      expect(container.read(groupSearchProvider).isOpen(1, 'Main'), isTrue);
      expect(container.read(groupSearchProvider).queryFor(1, 'Main'), 'HK');
      expect(
        container.read(groupSearchProvider).isOpen(1, aiAntigravityGroupName),
        isFalse,
      );
      expect(
        container.read(groupSearchProvider).queryFor(1, aiAntigravityGroupName),
        '',
      );

      notifier.close(1, 'Main');
      expect(container.read(groupSearchProvider).isOpen(1, 'Main'), isFalse);
      expect(container.read(groupSearchProvider).queryFor(1, 'Main'), '');
    });
  });
}
