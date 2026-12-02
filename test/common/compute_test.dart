import 'package:fl_clash/common/compute.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:test/test.dart';

void main() {
  group('computeRealSelectedProxyState', () {
    test('returns state unchanged when proxyName is empty', () {
      final state = computeRealSelectedProxyState(
        '',
        groups: [],
        selectedMap: {},
      );
      expect(state.proxyName, '');
      expect(state.group, false);
    });

    test('resolves to leaf proxy not in any group', () {
      final state = computeRealSelectedProxyState(
        'proxy-a',
        groups: [],
        selectedMap: {},
      );
      expect(state.proxyName, 'proxy-a');
      expect(state.group, true);
    });

    test('resolves single-hop chain via selectedMap', () {
      final groups = [
        const Group(
          name: 'auto',
          type: GroupType.URLTest,
          all: [
            Proxy(name: 'proxy-a', type: 'ss'),
            Proxy(name: 'proxy-b', type: 'ss'),
          ],
        ),
      ];
      final selectedMap = {'auto': 'proxy-a'};
      final state = computeRealSelectedProxyState(
        'auto',
        groups: groups,
        selectedMap: selectedMap,
      );
      expect(state.proxyName, 'proxy-a');
      expect(state.group, true);
      expect(state.testUrl, isNull);
    });

    test('resolves multi-hop chain', () {
      final groups = [
        const Group(
          name: 'group-a',
          type: GroupType.Selector,
          testUrl: 'http://test-a.com',
          all: [
            Proxy(name: 'group-b', type: 'ss'),
            Proxy(name: 'proxy-x', type: 'ss'),
          ],
        ),
        const Group(
          name: 'group-b',
          type: GroupType.URLTest,
          testUrl: 'http://test-b.com',
          all: [Proxy(name: 'proxy-leaf', type: 'ss')],
        ),
      ];
      final selectedMap = {'group-a': 'group-b', 'group-b': 'proxy-leaf'};
      final state = computeRealSelectedProxyState(
        'group-a',
        groups: groups,
        selectedMap: selectedMap,
      );
      expect(state.proxyName, 'proxy-leaf');
      expect(state.group, true);
      expect(state.testUrl, 'http://test-b.com');
    });

    test('stops at group when selectedMap has no entry', () {
      final groups = [
        const Group(
          name: 'group-a',
          type: GroupType.Selector,
          all: [Proxy(name: 'proxy-a', type: 'ss')],
        ),
      ];
      final state = computeRealSelectedProxyState(
        'group-a',
        groups: groups,
        selectedMap: {},
      );
      expect(state.proxyName, 'group-a');
      expect(state.group, true);
    });

    test('URLTest group prefers realNow over selectedMap value', () {
      final groups = [
        const Group(
          name: 'auto',
          type: GroupType.URLTest,
          now: 'proxy-fast',
          all: [
            Proxy(name: 'proxy-fast', type: 'ss'),
            Proxy(name: 'proxy-slow', type: 'ss'),
          ],
        ),
      ];
      final state = computeRealSelectedProxyState(
        'auto',
        groups: groups,
        selectedMap: {'auto': 'proxy-slow'},
      );
      expect(state.proxyName, 'proxy-fast');
    });

    test('Selector group prefers selectedMap value over realNow', () {
      final groups = [
        const Group(
          name: 'selector',
          type: GroupType.Selector,
          now: 'proxy-a',
          all: [
            Proxy(name: 'proxy-a', type: 'ss'),
            Proxy(name: 'proxy-b', type: 'ss'),
          ],
        ),
      ];
      final state = computeRealSelectedProxyState(
        'selector',
        groups: groups,
        selectedMap: {'selector': 'proxy-b'},
      );
      expect(state.proxyName, 'proxy-b');
    });
  });

  group('computeProxyDelayState', () {
    test('returns delay from delayMap for resolved proxy', () {
      final groups = [
        const Group(
          name: 'auto',
          type: GroupType.URLTest,
          all: [Proxy(name: 'proxy-a', type: 'ss')],
        ),
      ];
      final delayMap = <String, Map<String, int?>>{
        'http://test.com': {'proxy-a': 120},
      };
      final state = computeProxyDelayState(
        proxyName: 'auto',
        testUrl: 'http://test.com',
        groups: groups,
        selectedMap: {'auto': 'proxy-a'},
        delayMap: delayMap,
      );
      expect(state.delay, 120);
      expect(state.group, true);
    });

    test('returns delay 0 when proxy not found in delayMap', () {
      final state = computeProxyDelayState(
        proxyName: 'proxy-x',
        testUrl: 'http://test.com',
        groups: [],
        selectedMap: {},
        delayMap: {},
      );
      expect(state.delay, 0);
    });

    test('uses group testUrl over default when available', () {
      final groups = [
        const Group(
          name: 'auto',
          type: GroupType.URLTest,
          testUrl: 'http://group-test.com',
          all: [Proxy(name: 'proxy-a', type: 'ss')],
        ),
      ];
      final delayMap = <String, Map<String, int?>>{
        'http://group-test.com': {'proxy-a': 50},
      };
      final state = computeProxyDelayState(
        proxyName: 'auto',
        testUrl: 'http://default.com',
        groups: groups,
        selectedMap: {'auto': 'proxy-a'},
        delayMap: delayMap,
      );
      expect(state.delay, 50);
    });

    test('falls back to default testUrl when group has no testUrl', () {
      final groups = [
        const Group(
          name: 'auto',
          type: GroupType.URLTest,
          all: [Proxy(name: 'proxy-a', type: 'ss')],
        ),
      ];
      final delayMap = <String, Map<String, int?>>{
        'http://default.com': {'proxy-a': 80},
      };
      final state = computeProxyDelayState(
        proxyName: 'auto',
        testUrl: 'http://default.com',
        groups: groups,
        selectedMap: {'auto': 'proxy-a'},
        delayMap: delayMap,
      );
      expect(state.delay, 80);
    });
  });

  group('computeSort', () {
    late List<Group> groups;
    late DelayMap delayMap;

    setUp(() {
      groups = [
        const Group(
          name: 'proxies',
          type: GroupType.Selector,
          all: [
            Proxy(name: 'proxy-c', type: 'ss'),
            Proxy(name: 'proxy-a', type: 'ss'),
            Proxy(name: 'proxy-b', type: 'ss'),
          ],
        ),
      ];
      delayMap = <String, Map<String, int?>>{
        'http://test.com': {'proxy-a': 100, 'proxy-b': 50, 'proxy-c': 0},
      };
    });

    test('ProxiesSortType.none preserves original order', () {
      final result = computeSort(
        groups: groups,
        sortType: ProxiesSortType.none,
        delayMap: delayMap,
        selectedMap: {},
        defaultTestUrl: 'http://test.com',
      );
      expect(result[0].all.map((p) => p.name).toList(), [
        'proxy-c',
        'proxy-a',
        'proxy-b',
      ]);
    });

    test('ProxiesSortType.name sorts alphabetically', () {
      final result = computeSort(
        groups: groups,
        sortType: ProxiesSortType.name,
        delayMap: delayMap,
        selectedMap: {},
        defaultTestUrl: 'http://test.com',
      );
      expect(result[0].all.map((p) => p.name).toList(), [
        'proxy-a',
        'proxy-b',
        'proxy-c',
      ]);
    });

    test('ProxiesSortType.delay sorts by delay value', () {
      final result = computeSort(
        groups: groups,
        sortType: ProxiesSortType.delay,
        delayMap: delayMap,
        selectedMap: {},
        defaultTestUrl: 'http://test.com',
      );
      final names = result[0].all.map((p) => p.name).toList();
      expect(names.indexOf('proxy-b'), lessThan(names.indexOf('proxy-a')));
    });

    test(
      'ProxiesSortType.purity sorts by descending purity score then delay',
      () {
        final result = computeSort(
          groups: groups,
          sortType: ProxiesSortType.purity,
          delayMap: delayMap,
          purityScoreMap: {'proxy-a': 85, 'proxy-b': 85, 'proxy-c': 96},
          selectedMap: {},
          defaultTestUrl: 'http://test.com',
        );
        expect(result[0].all.map((p) => p.name).toList(), [
          'proxy-c',
          'proxy-b',
          'proxy-a',
        ]);
      },
    );

    test(
      'ProxiesSortType.purity places unscored proxies after scored ones',
      () {
        final result = computeSort(
          groups: groups,
          sortType: ProxiesSortType.purity,
          delayMap: delayMap,
          purityScoreMap: {'proxy-b': 72},
          selectedMap: {},
          defaultTestUrl: 'http://test.com',
        );
        expect(result[0].all.map((p) => p.name).toList(), [
          'proxy-b',
          'proxy-c',
          'proxy-a',
        ]);
      },
    );

    test(
      'AI gateway delay sorts rank usable nodes strictly by each gateway ms, then untested, then unavailable/timed-out',
      () {
        const aiGroup = Group(
          name: 'proxies',
          type: GroupType.Selector,
          all: [
            Proxy(name: 'unavail-clean100', type: 'ss'),
            Proxy(name: 'untested-fast', type: 'ss'),
            Proxy(name: 'untested-timeout', type: 'ss'),
            Proxy(name: 'hk-restricted', type: 'ss'),
            Proxy(name: 'ag-fast-cx-slow', type: 'ss'),
            Proxy(name: 'gm-fast-ag-mid', type: 'ss'),
            Proxy(name: 'cx-fast-ag-slow', type: 'ss'),
          ],
        );
        final now = DateTime(2026, 11, 24);
        final purities = <String, ProxyPurity>{
          'unavail-clean100': ProxyPurity(
            proxyName: 'unavail-clean100',
            agAvailable: false,
            gmAvailable: false,
            cxAvailable: false,
            score: 100,
            checkedAt: now,
          ),
          'hk-restricted': ProxyPurity(
            proxyName: 'hk-restricted',
            agAvailable: true,
            agDelayMs: 50,
            gmAvailable: true,
            gmDelayMs: 50,
            gmRegion: 'HK',
            cxAvailable: true,
            cxDelayMs: 50,
            cxRegion: 'HK',
            checkedAt: now,
          ),
          'ag-fast-cx-slow': ProxyPurity(
            proxyName: 'ag-fast-cx-slow',
            agAvailable: true,
            agDelayMs: 110,
            gmAvailable: true,
            gmDelayMs: 220,
            gmRegion: 'US',
            cxAvailable: true,
            cxDelayMs: 310,
            cxRegion: 'US',
            score: 20,
            checkedAt: now,
          ),
          'gm-fast-ag-mid': ProxyPurity(
            proxyName: 'gm-fast-ag-mid',
            agAvailable: true,
            agDelayMs: 130,
            gmAvailable: true,
            gmDelayMs: 120,
            gmRegion: 'US',
            cxAvailable: true,
            cxDelayMs: 240,
            cxRegion: 'US',
            score: 100,
            checkedAt: now,
          ),
          'cx-fast-ag-slow': ProxyPurity(
            proxyName: 'cx-fast-ag-slow',
            agAvailable: true,
            agDelayMs: 260,
            gmAvailable: false,
            cxAvailable: true,
            cxDelayMs: 95,
            cxRegion: 'JP',
            score: 80,
            checkedAt: now,
          ),
        };
        final delays = <String, Map<String, int?>>{
          'http://test.com': {
            'untested-fast': 70,
            'untested-timeout': -1,
            'unavail-clean100': 40,
            'hk-restricted': 50,
            'ag-fast-cx-slow': 180,
            'gm-fast-ag-mid': 160,
            'cx-fast-ag-slow': 140,
          },
        };

        // Antigravity delay: strict ms ascending (110 < 130 < 260), no 35ms purity jump!
        final agSorted = computeSort(
          groups: [aiGroup],
          sortType: ProxiesSortType.antigravityDelay,
          delayMap: delays,
          purityMap: purities,
          selectedMap: const {},
          defaultTestUrl: 'http://test.com',
        );
        expect(agSorted.single.all.map((p) => p.name).toList(), [
          'ag-fast-cx-slow',
          'gm-fast-ag-mid',
          'cx-fast-ag-slow',
          'untested-fast',
          'unavail-clean100',
          'hk-restricted',
          'untested-timeout',
        ]);

        // Gemini delay: only gm-fast-ag-mid (120) and ag-fast-cx-slow (220) are usable.
        final gmSorted = computeSort(
          groups: [aiGroup],
          sortType: ProxiesSortType.geminiDelay,
          delayMap: delays,
          purityMap: purities,
          selectedMap: const {},
          defaultTestUrl: 'http://test.com',
        );
        expect(gmSorted.single.all.map((p) => p.name).toList(), [
          'gm-fast-ag-mid',
          'ag-fast-cx-slow',
          'untested-fast',
          'unavail-clean100',
          'hk-restricted',
          'cx-fast-ag-slow',
          'untested-timeout',
        ]);

        // Codex delay: cx-fast-ag-slow (95) < gm-fast-ag-mid (240) < ag-fast-cx-slow (310).
        final cxSorted = computeSort(
          groups: [aiGroup],
          sortType: ProxiesSortType.codexDelay,
          delayMap: delays,
          purityMap: purities,
          selectedMap: const {},
          defaultTestUrl: 'http://test.com',
        );
        expect(cxSorted.single.all.map((p) => p.name).toList(), [
          'cx-fast-ag-slow',
          'gm-fast-ag-mid',
          'ag-fast-cx-slow',
          'untested-fast',
          'unavail-clean100',
          'hk-restricted',
          'untested-timeout',
        ]);
      },
    );

    test('preserves group count in result', () {
      final multiGroups = [
        ...groups,
        const Group(
          name: 'other',
          type: GroupType.Selector,
          all: [Proxy(name: 'p1', type: 'ss')],
        ),
      ];
      final result = computeSort(
        groups: multiGroups,
        sortType: ProxiesSortType.none,
        delayMap: {},
        selectedMap: {},
        defaultTestUrl: '',
      );
      expect(result.length, 2);
    });
  });

  group('Group.getCurrentSelectedName', () {
    test('URLTest group returns realNow when non-empty', () {
      const group = Group(
        name: 'auto',
        type: GroupType.URLTest,
        now: 'proxy-fast',
      );
      expect(group.getCurrentSelectedName('proxy-input'), 'proxy-fast');
    });

    test('URLTest group falls back to proxyName when now is null', () {
      const group = Group(name: 'auto', type: GroupType.URLTest);
      expect(group.getCurrentSelectedName('proxy-input'), 'proxy-input');
    });

    test('URLTest group returns empty when both now and proxyName empty', () {
      const group = Group(name: 'auto', type: GroupType.URLTest);
      expect(group.getCurrentSelectedName(''), '');
    });

    test('Selector group returns proxyName when non-empty', () {
      const group = Group(
        name: 'sel',
        type: GroupType.Selector,
        now: 'proxy-now',
      );
      expect(group.getCurrentSelectedName('proxy-selected'), 'proxy-selected');
    });

    test('Selector group falls back to realNow when proxyName empty', () {
      const group = Group(
        name: 'sel',
        type: GroupType.Selector,
        now: 'proxy-now',
      );
      expect(group.getCurrentSelectedName(''), 'proxy-now');
    });

    test('Selector group falls back to realNow when the pick left it', () {
      const group = Group(
        name: 'sel',
        type: GroupType.Selector,
        now: 'proxy-renamed',
        all: [Proxy(name: 'proxy-renamed', type: 'ss')],
      );
      expect(group.getCurrentSelectedName('proxy-old'), 'proxy-renamed');
    });

    test('Selector group returns empty when both empty', () {
      const group = Group(name: 'sel', type: GroupType.Selector);
      expect(group.getCurrentSelectedName(''), '');
    });
  });

  group('computeHideTimeout', () {
    const defaultTestUrl = 'https://default.test';

    List<Group> hide({
      required List<Group> groups,
      required DelayMap delayMap,
      Map<String, String> selectedMap = const {},
    }) {
      return computeHideTimeout(
        groups: groups,
        allGroups: groups,
        delayMap: delayMap,
        selectedMap: selectedMap,
        defaultTestUrl: defaultTestUrl,
      );
    }

    const group = Group(
      name: 'sel',
      type: GroupType.Selector,
      all: [
        Proxy(name: 'fast', type: 'ss'),
        Proxy(name: 'slow', type: 'ss'),
        Proxy(name: 'untested', type: 'ss'),
      ],
    );

    test('drops the proxies whose last probe timed out', () {
      final groups = hide(
        groups: [group],
        delayMap: {
          defaultTestUrl: {'fast': 120, 'slow': -1},
        },
      );
      expect(groups.single.all.map((proxy) => proxy.name), [
        'fast',
        'untested',
      ]);
    });

    test('keeps a timed-out proxy while it is the selected one', () {
      final groups = hide(
        groups: [group],
        delayMap: {
          defaultTestUrl: {'slow': -1},
        },
        selectedMap: {'sel': 'slow'},
      );
      expect(groups.single.all.map((proxy) => proxy.name), [
        'fast',
        'slow',
        'untested',
      ]);
    });

    test('keeps built-in adapters a delay probe cannot reach', () {
      const withBuiltins = Group(
        name: 'sel',
        type: GroupType.Selector,
        all: [
          Proxy(name: 'slow', type: 'ss'),
          Proxy(name: 'REJECT', type: 'Reject'),
          Proxy(name: 'PASS', type: 'Pass'),
          Proxy(name: 'blocked', type: 'Selector'),
        ],
      );
      const blocked = Group(
        name: 'blocked',
        type: GroupType.Selector,
        all: [Proxy(name: 'REJECT', type: 'Reject')],
      );
      final groups = hide(
        groups: [withBuiltins, blocked],
        delayMap: {
          defaultTestUrl: {'slow': -1, 'REJECT': -1, 'PASS': -1},
        },
      );
      expect(groups.first.all.map((proxy) => proxy.name), [
        'REJECT',
        'PASS',
        'blocked',
      ]);
    });

    test("reads a group's own test url", () {
      const withTestUrl = Group(
        name: 'sel',
        type: GroupType.Selector,
        testUrl: 'https://group.test',
        all: [
          Proxy(name: 'fast', type: 'ss'),
          Proxy(name: 'slow', type: 'ss'),
        ],
      );
      expect(
        hide(
          groups: [withTestUrl],
          delayMap: {
            defaultTestUrl: {'slow': -1},
          },
        ).single.all,
        hasLength(2),
      );
      expect(
        hide(
          groups: [withTestUrl],
          delayMap: {
            'https://group.test': {'slow': -1},
          },
        ).single.all.map((proxy) => proxy.name),
        ['fast'],
      );
    });
  });
}
