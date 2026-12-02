import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

void main() {
  group('AI three-track rules and groups', () {
    test(
      'defines 5 QUIC block rules, 11 Antigravity rules, 11 Gemini rules, and 5 OpenAI rules',
      () {
        expect(aiQuicBlockRules, const [
          'AND,((NETWORK,UDP),(DST-PORT,443),(DOMAIN-SUFFIX,googleapis.com)),REJECT',
          'AND,((NETWORK,UDP),(DST-PORT,443),(DOMAIN-SUFFIX,google.com)),REJECT',
          'AND,((NETWORK,UDP),(DST-PORT,443),(DOMAIN-SUFFIX,antigravity.google)),REJECT',
          'AND,((NETWORK,UDP),(DST-PORT,443),(DOMAIN-SUFFIX,chatgpt.com)),REJECT',
          'AND,((NETWORK,UDP),(DST-PORT,443),(DOMAIN-SUFFIX,openai.com)),REJECT',
        ]);
        expect(aiAntigravityRoutingRules, hasLength(11));
        expect(
          aiAntigravityRoutingRules,
          everyElement(endsWith(',$aiAntigravityGroupName')),
        );
        expect(aiGeminiRoutingRules, hasLength(11));
        expect(
          aiGeminiRoutingRules,
          everyElement(endsWith(',$aiGeminiGroupName')),
        );
        expect(aiOpenAiRoutingRules, hasLength(5));
        expect(
          aiOpenAiRoutingRules,
          everyElement(endsWith(',$aiOpenAiGroupName')),
        );
        expect(aiDualTrackRules, hasLength(32));
        expect(aiDualTrackRules.take(5), aiQuicBlockRules);
      },
    );

    test(
      'extractPrimaryProxyGroupName prioritizes visible select then url-test',
      () {
        expect(
          extractPrimaryProxyGroupName([
            {'name': 'GLOBAL', 'type': 'select'},
            {'name': 'Hidden', 'type': 'select', 'hidden': true},
            {'name': 'Auto', 'type': 'url-test'},
            {'name': 'MainProxy', 'type': 'select'},
          ]),
          'MainProxy',
        );
        expect(
          extractPrimaryProxyGroupName([
            {'name': 'AI-Antigravity', 'type': 'select'},
            {'name': 'AI-Gemini', 'type': 'select'},
            {'name': 'AutoFast', 'type': 'url-test'},
          ]),
          'AutoFast',
        );
        expect(extractPrimaryProxyGroupName(const []), isNull);
      },
    );

    test(
      'prependAiDualTrackProxyGroups deduplicates by name and keeps original groups',
      () {
        final result = prependAiDualTrackProxyGroups([
          {
            'name': 'AI-Antigravity',
            'type': 'select',
            'proxies': ['CustomUS'],
          },
          {
            'name': 'Main',
            'type': 'select',
            'proxies': ['CustomUS'],
          },
        ]);

        expect(result, hasLength(4));
        expect(result[0]['name'], 'AI-Gemini');
        expect(result[0]['include-all'], isTrue);
        expect(result[0]['proxies'], ['Main', 'REJECT']);
        expect(result[1]['name'], 'AI-OpenAI');
        expect(result[1]['include-all'], isTrue);
        expect(result[1]['proxies'], ['Main', 'REJECT']);
        expect(result[2]['name'], 'AI-Antigravity');
        expect(result[2]['proxies'], ['CustomUS']);
        expect(result[3]['name'], 'Main');
      },
    );
  });

  group('makeRealProfileTask AI dual-track injection', () {
    test('leaves config untouched when aiDualTrackEnabled is false', () async {
      final res = await makeRealProfileTask(
        const MakeRealProfileState(
          profilesPath: '/profiles',
          profileId: 1,
          rawConfig: {
            'proxy-groups': [
              {
                'name': 'Main',
                'type': 'select',
                'proxies': ['US-1'],
              },
            ],
            'rules': ['MATCH,Main'],
          },
          realPatchConfig: PatchClashConfig(),
          appendSystemDns: false,
          proxyGroups: [],
          rules: [],
          addedRules: [],
          defaultUA: 'FlClash-Test',
          aiDualTrackEnabled: false,
        ),
      );
      final config = loadYaml(res.yaml) as YamlMap;
      final groups = config['proxy-groups'] as YamlList;
      final rules = config['rules'] as YamlList;

      expect(groups.map((g) => g['name']).toList(), ['Main']);
      expect(rules.toList(), ['MATCH,Main']);
    });

    test(
      'injects overlay groups and top rules for normal subscriptions',
      () async {
        final res = await makeRealProfileTask(
          const MakeRealProfileState(
            profilesPath: '/profiles',
            profileId: 2,
            rawConfig: {},
            realPatchConfig: PatchClashConfig(),
            appendSystemDns: false,
            proxyGroups: [],
            rules: [],
            addedRules: [
              Rule(
                ruleAction: RuleAction.DOMAIN,
                content: 'user.example',
                ruleTarget: 'DIRECT',
              ),
            ],
            defaultUA: 'FlClash-Test',
            aiDualTrackEnabled: true,
          ),
        );
        final config = loadYaml(res.yaml) as YamlMap;
        final groups = config['proxy-groups'] as YamlList;
        final rules = config['rules'] as YamlList;

        expect(groups.map((g) => g['name']).toList(), [
          aiAntigravityGroupName,
          aiGeminiGroupName,
          aiOpenAiGroupName,
        ]);
        for (final group in groups) {
          expect(group['type'], 'select');
          expect(group['include-all'], isTrue);
          expect(group['proxies'].toList(), ['REJECT']);
        }
        expect(rules.take(32).toList(), aiDualTrackRules);
        expect(rules.last, 'DOMAIN,user.example,DIRECT');
      },
    );

    test('injects groups with primary fallback for script profiles', () async {
      final res = await makeRealProfileTask(
        const MakeRealProfileState(
          profilesPath: '/profiles',
          profileId: 3,
          rawConfig: {
            'proxies': [
              {
                'name': 'US-1',
                'type': 'socks5',
                'server': '1.1.1.1',
                'port': 1080,
              },
            ],
            'proxy-groups': [
              {
                'name': '🚀 节点选择',
                'type': 'select',
                'proxies': ['US-1'],
              },
              {
                'name': '♻️ 自动选择',
                'type': 'url-test',
                'proxies': ['US-1'],
              },
            ],
            'rules': ['DOMAIN-SUFFIX,example.com,🚀 节点选择', 'MATCH,🚀 节点选择'],
          },
          realPatchConfig: PatchClashConfig(),
          appendSystemDns: false,
          proxyGroups: [],
          rules: [],
          addedRules: [],
          defaultUA: 'FlClash-Test',
          aiDualTrackEnabled: true,
        ),
      );
      final config = loadYaml(res.yaml) as YamlMap;
      final groups = config['proxy-groups'] as YamlList;
      final rules = config['rules'] as YamlList;

      expect(groups.map((g) => g['name']).toList(), [
        aiAntigravityGroupName,
        aiGeminiGroupName,
        aiOpenAiGroupName,
        '🚀 节点选择',
        '♻️ 自动选择',
      ]);
      expect(groups[0]['proxies'].toList(), ['🚀 节点选择', 'REJECT']);
      expect(groups[0]['include-all'], isTrue);
      expect(groups[1]['proxies'].toList(), ['🚀 节点选择', 'REJECT']);
      expect(groups[1]['include-all'], isTrue);
      expect(groups[2]['proxies'].toList(), ['🚀 节点选择', 'REJECT']);
      expect(groups[2]['include-all'], isTrue);
      expect(rules.take(32).toList(), aiDualTrackRules);
      expect(rules[32], 'DOMAIN-SUFFIX,example.com,🚀 节点选择');
    });

    test('injects groups with primary fallback for custom profiles', () async {
      final res = await makeRealProfileTask(
        const MakeRealProfileState(
          profilesPath: '/profiles',
          profileId: 4,
          rawConfig: {
            'proxies': [
              {
                'name': 'JP-1',
                'type': 'socks5',
                'server': '2.2.2.2',
                'port': 1080,
              },
            ],
          },
          realPatchConfig: PatchClashConfig(),
          appendSystemDns: false,
          proxyGroups: [
            ProxyGroup(
              id: 1,
              name: 'CustomMain',
              type: GroupType.Selector,
              proxies: ['JP-1'],
            ),
          ],
          rules: [
            Rule(
              ruleAction: RuleAction.MATCH,
              content: '',
              ruleTarget: 'CustomMain',
            ),
          ],
          addedRules: [],
          defaultUA: 'FlClash-Test',
          aiDualTrackEnabled: true,
        ),
      );
      final config = loadYaml(res.yaml) as YamlMap;
      final groups = config['proxy-groups'] as YamlList;
      final rules = config['rules'] as YamlList;

      expect(groups.map((g) => g['name']).toList(), [
        aiAntigravityGroupName,
        aiGeminiGroupName,
        aiOpenAiGroupName,
        'CustomMain',
      ]);
      expect(groups[0]['proxies'].toList(), ['CustomMain', 'REJECT']);
      expect(groups[0]['include-all'], isTrue);
      expect(groups[1]['proxies'].toList(), ['CustomMain', 'REJECT']);
      expect(groups[1]['include-all'], isTrue);
      expect(groups[2]['proxies'].toList(), ['CustomMain', 'REJECT']);
      expect(groups[2]['include-all'], isTrue);
      expect(rules.take(32).toList(), aiDualTrackRules);
      expect(rules.last, 'MATCH,CustomMain');
    });
  });
}
