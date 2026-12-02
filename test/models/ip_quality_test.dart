import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

IpQuality _quality(
  IpType type, {
  bool isProxy = false,
  bool isVpn = false,
  bool isTor = false,
  bool isAbuser = false,
}) {
  return IpQuality(
    ip: '203.0.113.9',
    source: IpQualitySource.ipLocate,
    type: type,
    isProxy: isProxy,
    isVpn: isVpn,
    isTor: isTor,
    isAbuser: isAbuser,
  );
}

void main() {
  group('IpQuality.level', () {
    test('rates residential, mobile and business addresses good', () {
      for (final type in [IpType.residential, IpType.mobile, IpType.business]) {
        expect(_quality(type).level, IpQualityLevel.good);
      }
    });

    test('rates data center addresses normal even when flagged as VPN', () {
      expect(_quality(IpType.hosting).level, IpQualityLevel.normal);
      expect(
        _quality(IpType.hosting, isProxy: true, isVpn: true).level,
        IpQualityLevel.normal,
      );
    });

    test('rates Tor exits and abusers risky whatever their type', () {
      expect(
        _quality(IpType.residential, isTor: true).level,
        IpQualityLevel.risky,
      );
      expect(
        _quality(IpType.business, isAbuser: true).level,
        IpQualityLevel.risky,
      );
    });
  });

  group('computePurityScore', () {
    test(
      'ranks residential above business above hosting and penalizes risks',
      () {
        final residential = computePurityScore(
          ipQuality: _quality(IpType.residential),
          exitCountryCode: 'US',
          googleReachable: true,
          googleSearchBlocked: false,
          googleYoutubeBotCheck: false,
          googleRegion: 'US',
          googleGeminiAvailable: true,
        );
        final cleanBusiness = computePurityScore(
          ipQuality: _quality(IpType.business),
          exitCountryCode: 'US',
          googleReachable: true,
          googleSearchBlocked: false,
          googleYoutubeBotCheck: false,
          googleRegion: 'US',
          googleGeminiAvailable: true,
        );
        final serverBusiness = computePurityScore(
          ipQuality: _quality(IpType.business).copyWith(isServer: true),
          exitCountryCode: 'US',
          googleReachable: true,
          googleSearchBlocked: false,
          googleYoutubeBotCheck: false,
          googleRegion: 'US',
          googleGeminiAvailable: true,
        );
        final vpnCaptcha = computePurityScore(
          ipQuality: _quality(IpType.business, isVpn: true),
          exitCountryCode: 'US',
          googleReachable: true,
          googleSearchBlocked: true,
          googleYoutubeBotCheck: false,
          googleRegion: 'US',
          googleGeminiAvailable: true,
        );
        final dirty = computePurityScore(
          ipQuality: _quality(
            IpType.hosting,
            isProxy: true,
            isVpn: true,
          ).copyWith(isBlacklisted: true, riskScore: 66),
          exitCountryCode: 'US',
          googleReachable: true,
          googleSearchBlocked: false,
          googleYoutubeBotCheck: true,
          googleRegion: 'HK',
          googleGeminiAvailable: false,
        );

        expect(residential, 100);
        expect(cleanBusiness, 92);
        expect(serverBusiness, 84);
        expect(vpnCaptcha, 49);
        expect(dirty, 0);
        expect(residential, greaterThan(cleanBusiness));
        expect(cleanBusiness, greaterThan(serverBusiness));
        expect(serverBusiness, greaterThan(vpnCaptcha));
        expect(vpnCaptcha, greaterThan(dirty));
      },
    );
  });
}
