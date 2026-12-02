import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

ProxyPurity _purity(
  String name, {
  String? country,
  bool googleReachable = true,
  bool googleSearchBlocked = false,
  String? googleRegion,
  bool? agAvailable,
  int? agDelayMs,
  bool? gmAvailable,
  int? gmDelayMs,
  String? gmRegion,
  bool? cxAvailable,
  int? cxDelayMs,
  String? cxRegion,
  int? score = 90,
}) {
  return ProxyPurity(
    proxyName: name,
    exitCountryCode: country,
    googleReachable: googleReachable,
    googleSearchBlocked: googleSearchBlocked,
    googleRegion: googleRegion,
    agAvailable: agAvailable,
    agDelayMs: agDelayMs,
    gmAvailable: gmAvailable,
    gmDelayMs: gmDelayMs,
    gmRegion: gmRegion,
    cxAvailable: cxAvailable,
    cxDelayMs: cxDelayMs,
    cxRegion: cxRegion,
    score: score,
    checkedAt: DateTime(2026, 11, 24),
  );
}

void main() {
  test('detectProxyCountryCode resolves purity, flag emoji, and keywords', () {
    expect(detectProxyCountryCode('🇺🇸 美国实验性 IEPL 专线 1'), 'US');
    expect(detectProxyCountryCode('🇯🇵 Tokyo 01'), 'JP');
    expect(detectProxyCountryCode('香港专线 02'), 'HK');
    expect(detectProxyCountryCode('UK London Node'), 'GB');
    expect(detectProxyCountryCode('Custom Plus Node'), isNull);

    final purity = _purity('Unknown Node', country: 'SG');
    expect(detectProxyCountryCode('Unknown Node', purity: purity), 'SG');
  });

  test('proxyCountryLabel formats flag and Chinese name', () {
    expect(proxyCountryLabel('US'), '🇺🇸 美国');
    expect(proxyCountryLabel('JP'), '🇯🇵 日本');
    expect(
      isLeafProxy(const Proxy(name: 'DIRECT', type: 'Direct'), const []),
      isFalse,
    );
    expect(
      isLeafProxy(const Proxy(name: 'US 1', type: 'Trojan'), const []),
      isTrue,
    );
  });

  test(
    'filterProxies combines AG, Gemini, Codex, country, and name with AND',
    () {
      const proxies = [
        Proxy(name: '🇺🇸 US All 1', type: 'Trojan'),
        Proxy(name: '🇺🇸 US AG+GM 2', type: 'Trojan'),
        Proxy(name: '🇯🇵 JP GM+CX 1', type: 'Trojan'),
        Proxy(name: '🇭🇰 HK Restricted 1', type: 'Trojan'),
      ];
      final purities = <String, ProxyPurity>{
        '🇺🇸 US All 1': _purity(
          '🇺🇸 US All 1',
          country: 'US',
          agAvailable: true,
          agDelayMs: 110,
          gmAvailable: true,
          gmDelayMs: 150,
          gmRegion: 'US',
          cxAvailable: true,
          cxDelayMs: 180,
          cxRegion: 'US',
        ),
        '🇺🇸 US AG+GM 2': _purity(
          '🇺🇸 US AG+GM 2',
          country: 'US',
          agAvailable: true,
          agDelayMs: 90,
          gmAvailable: true,
          gmDelayMs: 130,
          gmRegion: 'US',
          cxAvailable: false,
        ),
        '🇯🇵 JP GM+CX 1': _purity(
          '🇯🇵 JP GM+CX 1',
          country: 'JP',
          agAvailable: false,
          gmAvailable: true,
          gmDelayMs: 120,
          gmRegion: 'JP',
          cxAvailable: true,
          cxDelayMs: 140,
          cxRegion: 'JP',
        ),
        '🇭🇰 HK Restricted 1': _purity(
          '🇭🇰 HK Restricted 1',
          country: 'HK',
          agAvailable: true,
          gmAvailable: true,
          gmRegion: 'HK',
          cxAvailable: true,
          cxRegion: 'HK',
        ),
      };

      expect(
        filterProxies(
          proxies: proxies,
          searchQuery: SearchQuery(''),
          filter: const ProxyFilter(antigravityOnly: true),
          purityMap: purities,
        ).map((p) => p.name),
        ['🇺🇸 US All 1', '🇺🇸 US AG+GM 2'],
      );
      expect(
        filterProxies(
          proxies: proxies,
          searchQuery: SearchQuery(''),
          filter: const ProxyFilter(geminiOnly: true),
          purityMap: purities,
        ).map((p) => p.name),
        ['🇺🇸 US All 1', '🇺🇸 US AG+GM 2', '🇯🇵 JP GM+CX 1'],
      );
      expect(
        filterProxies(
          proxies: proxies,
          searchQuery: SearchQuery(''),
          filter: const ProxyFilter(codexOnly: true),
          purityMap: purities,
        ).map((p) => p.name),
        ['🇺🇸 US All 1', '🇯🇵 JP GM+CX 1'],
      );
      expect(
        filterProxies(
          proxies: proxies,
          searchQuery: SearchQuery(''),
          filter: const ProxyFilter(
            antigravityOnly: true,
            geminiOnly: true,
            codexOnly: true,
          ),
          purityMap: purities,
        ).map((p) => p.name),
        ['🇺🇸 US All 1'],
      );
      expect(
        filterProxies(
          proxies: proxies,
          searchQuery: SearchQuery('gm'),
          filter: const ProxyFilter(geminiOnly: true, countries: {'JP'}),
          purityMap: purities,
        ).map((p) => p.name),
        ['🇯🇵 JP GM+CX 1'],
      );
      expect(
        filterProxies(
          proxies: proxies,
          searchQuery: SearchQuery(''),
          filter: const ProxyFilter(countries: {'JP', 'HK'}),
          purityMap: purities,
        ).map((p) => p.name),
        ['🇯🇵 JP GM+CX 1', '🇭🇰 HK Restricted 1'],
      );
    },
  );
}
