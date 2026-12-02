import 'dart:math';

import 'package:fl_clash/enum/enum.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'generated/ip_quality.freezed.dart';
part 'generated/ip_quality.g.dart';

const googleRestrictedRegions = {
  'CN',
  'HK',
  'MO',
  'RU',
  'BY',
  'CU',
  'IR',
  'KP',
  'SY',
};

const openAiRestrictedRegions = {
  'CN',
  'HK',
  'MO',
  'RU',
  'BY',
  'CU',
  'IR',
  'KP',
  'SY',
};

@freezed
abstract class IpQualitySourceReport with _$IpQualitySourceReport {
  const factory IpQualitySourceReport({
    required IpQualitySource source,
    IpType? type,
    String? organization,
    String? isp,
    String? countryCode,
    int? asn,
    @Default(false) bool isProxy,
    @Default(false) bool isVpn,
    @Default(false) bool isTor,
    @Default(false) bool isAbuser,
    @Default(false) bool isBlacklisted,
    @Default(false) bool isServer,
    int? riskScore,
  }) = _IpQualitySourceReport;

  factory IpQualitySourceReport.fromJson(Map<String, Object?> json) =>
      _$IpQualitySourceReportFromJson(json);
}

@freezed
abstract class IpQuality with _$IpQuality {
  const factory IpQuality({
    required String ip,
    required IpQualitySource source,
    required IpType type,
    String? organization,
    String? isp,
    String? countryCode,
    String? registeredCountry,
    int? asn,
    int? riskScore,
    int? scamalyticsScore,
    @Default(false) bool isProxy,
    @Default(false) bool isVpn,
    @Default(false) bool isTor,
    @Default(false) bool isAbuser,
    @Default(false) bool isBlacklisted,
    @Default(false) bool isServer,
    @Default([]) List<IpQualitySourceReport> sourceReports,
  }) = _IpQuality;

  factory IpQuality.fromJson(Map<String, Object?> json) =>
      _$IpQualityFromJson(json);
}

extension IpQualityExt on IpQuality {
  IpQualityLevel get level {
    if (isTor || isAbuser || isBlacklisted) {
      return IpQualityLevel.risky;
    }
    return switch (type) {
      IpType.residential ||
      IpType.mobile ||
      IpType.business => IpQualityLevel.good,
      IpType.hosting => IpQualityLevel.normal,
    };
  }

  /// Whether RIR registration country (from RDAP) matches the observed GeoIP
  /// exit country (`true` = native IP, `false` = broadcast IP, `null` = unknown).
  bool? get isNativeIp {
    final reg = registeredCountry?.trim().toUpperCase();
    final cc = countryCode?.trim().toUpperCase();
    if (reg == null || reg.isEmpty || cc == null || cc.isEmpty) {
      return null;
    }
    return reg == cc;
  }
}

@freezed
abstract class ProxyPurity with _$ProxyPurity {
  const factory ProxyPurity({
    @Default(0) int profileId,
    required String proxyName,
    String? exitIp,
    String? exitCountryCode,
    IpQuality? ipQuality,
    @Default(false) bool googleReachable,
    @Default(false) bool googleSearchBlocked,
    @Default(false) bool googleYoutubeBotCheck,
    String? googleRegion,
    bool? googleGeminiAvailable,
    bool? agAvailable,
    int? agDelayMs,
    AiGatewayStatus? agStatus,
    int? agJitterMs,
    int? agLossPct,
    int? agHandshakeMs,
    bool? agH2Ok,
    bool? gmAvailable,
    int? gmDelayMs,
    String? gmRegion,
    AiGatewayStatus? gmStatus,
    int? gmJitterMs,
    int? gmLossPct,
    bool? gmApiOk,
    @Default(false) bool googleStackSplit,
    bool? cxAvailable,
    int? cxDelayMs,
    String? cxRegion,
    String? cxExitIp,
    AiGatewayStatus? cxStatus,
    int? cxJitterMs,
    int? cxLossPct,
    bool? cxWsOk,
    @Default(false) bool cxWarp,
    @Default(false) bool isSlowFiltered,
    int? score,
    String? error,
    required DateTime checkedAt,
  }) = _ProxyPurity;

  factory ProxyPurity.fromJson(Map<String, Object?> json) =>
      _$ProxyPurityFromJson(json);
}

int computePurityScore({
  required IpQuality? ipQuality,
  required String? exitCountryCode,
  required bool googleReachable,
  required bool googleSearchBlocked,
  required bool googleYoutubeBotCheck,
  required String? googleRegion,
  required bool? googleGeminiAvailable,
}) {
  if (ipQuality == null && !googleReachable) {
    return 0;
  }
  var score = switch (ipQuality?.type) {
    IpType.residential => 100,
    IpType.mobile => 98,
    IpType.business => 92,
    IpType.hosting => 72,
    null => 75,
  };

  if (ipQuality != null) {
    if (ipQuality.isTor) score -= 45;
    if (ipQuality.isBlacklisted) score -= 30;
    if (ipQuality.isAbuser) score -= 25;
    if (ipQuality.isVpn) score -= 18;
    if (ipQuality.isProxy) score -= 15;
    if (ipQuality.isServer && ipQuality.type != IpType.hosting) score -= 8;
    if (ipQuality.isNativeIp == false) score -= 6;
    final risk = max(
      ipQuality.riskScore ?? 0,
      ipQuality.scamalyticsScore ?? 0,
    ).clamp(0, 100);
    if (risk > 0) {
      score -= min(35, (risk * 0.35).round());
    }
  }

  if (!googleReachable) {
    score -= 35;
  } else {
    if (googleSearchBlocked) score -= 25;
    if (googleYoutubeBotCheck) score -= 15;
    final normalizedGoogle = googleRegion?.toUpperCase() ?? '';
    if (normalizedGoogle.isNotEmpty &&
        googleRestrictedRegions.contains(normalizedGoogle)) {
      score -= 25;
    }
    final normalizedIpCountry =
        (ipQuality?.countryCode ?? exitCountryCode ?? '').toUpperCase();
    if (normalizedGoogle.isNotEmpty &&
        normalizedIpCountry.isNotEmpty &&
        normalizedGoogle != normalizedIpCountry) {
      score -= 10;
    }
    if (googleGeminiAvailable == false) {
      score -= 15;
    }
  }

  return score.clamp(0, 100);
}

extension ProxyPurityExt on ProxyPurity {
  IpQualityLevel get scoreLevel {
    final value = score;
    if (value == null) return IpQualityLevel.risky;
    if (value >= 80) return IpQualityLevel.good;
    if (value >= 55) return IpQualityLevel.normal;
    return IpQualityLevel.risky;
  }

  String? get effectiveCountryCode {
    final code = ipQuality?.countryCode ?? exitCountryCode;
    if (code == null || code.isEmpty) return null;
    return code.toUpperCase();
  }

  String? get normalizedGoogleRegion {
    final code = (gmRegion != null && gmRegion!.isNotEmpty)
        ? gmRegion
        : googleRegion;
    if (code == null || code.isEmpty) return null;
    return code.toUpperCase();
  }

  String? get normalizedCxRegion {
    final code = cxRegion;
    if (code == null || code.isEmpty) return null;
    return code.toUpperCase();
  }

  bool get isGoogleRegionRestricted {
    final region = normalizedGoogleRegion;
    return region != null && googleRestrictedRegions.contains(region);
  }

  bool get isCxRegionRestricted {
    final region = normalizedCxRegion;
    return region != null && openAiRestrictedRegions.contains(region);
  }

  bool? get resolvedGmAvailable =>
      gmAvailable ?? (isGoogleRegionRestricted ? false : googleGeminiAvailable);

  bool get isAgUsable =>
      agAvailable == true && !isGoogleRegionRestricted && !googleSearchBlocked;

  bool get isGmUsable =>
      resolvedGmAvailable == true && !isGoogleRegionRestricted;

  bool get isCxUsable => cxAvailable == true && !isCxRegionRestricted;

  bool get isAgDegraded =>
      isAgUsable &&
      ((agLossPct ?? 0) >= 25 ||
          (agJitterMs ?? 0) >= 150 ||
          agH2Ok == false ||
          googleStackSplit ||
          (agDelayMs ?? 0) > 450);

  bool get isGmDegraded =>
      isGmUsable &&
      ((gmLossPct ?? 0) >= 25 ||
          (gmJitterMs ?? 0) >= 150 ||
          gmApiOk == false ||
          googleStackSplit ||
          (gmDelayMs ?? 0) > 450);

  bool get isCxDegraded =>
      isCxUsable &&
      (cxWarp ||
          cxWsOk == false ||
          (cxLossPct ?? 0) >= 25 ||
          (cxJitterMs ?? 0) >= 150 ||
          (cxDelayMs ?? 0) > 450);

  AiGatewayStatus get effectiveAgStatus {
    if (isAgUsable) {
      return isAgDegraded
          ? AiGatewayStatus.degraded
          : AiGatewayStatus.available;
    }
    if (agStatus != null && agStatus != AiGatewayStatus.available) {
      return agStatus!;
    }
    if (isGoogleRegionRestricted) return AiGatewayStatus.regionBlocked;
    if (googleSearchBlocked) return AiGatewayStatus.wafBlocked;
    if (isSlowFiltered) return AiGatewayStatus.slowFiltered;
    return AiGatewayStatus.unknown;
  }

  AiGatewayStatus get effectiveGmStatus {
    if (isGmUsable) {
      return isGmDegraded
          ? AiGatewayStatus.degraded
          : AiGatewayStatus.available;
    }
    if (gmStatus != null && gmStatus != AiGatewayStatus.available) {
      return gmStatus!;
    }
    if (isGoogleRegionRestricted) return AiGatewayStatus.regionBlocked;
    if (googleSearchBlocked) return AiGatewayStatus.wafBlocked;
    if (isSlowFiltered && gmDelayMs == null) {
      return AiGatewayStatus.slowFiltered;
    }
    return AiGatewayStatus.unknown;
  }

  AiGatewayStatus get effectiveCxStatus {
    if (isCxUsable) {
      return isCxDegraded
          ? AiGatewayStatus.degraded
          : AiGatewayStatus.available;
    }
    if (cxStatus != null && cxStatus != AiGatewayStatus.available) {
      return cxStatus!;
    }
    if (isCxRegionRestricted) return AiGatewayStatus.regionBlocked;
    if (isSlowFiltered && cxDelayMs == null) {
      return AiGatewayStatus.slowFiltered;
    }
    return AiGatewayStatus.unknown;
  }

  /// Stability-adjusted effective latency for Antigravity: penalizes jitter,
  /// probe loss, missing HTTP/2, and Google CN/dual-stack drift.
  double? get agEffectiveMs {
    final ms = agDelayMs;
    if (!isAgUsable || ms == null || ms <= 0) return null;
    var score = ms.toDouble();
    if ((agJitterMs ?? 0) > 0) score += agJitterMs! * 0.6;
    if ((agLossPct ?? 0) > 0) score += agLossPct! * 12.0;
    if (agH2Ok == false) score += 80.0;
    if (googleStackSplit) score += 180.0;
    return score;
  }

  /// Stability-adjusted effective latency for Gemini: penalizes jitter,
  /// probe loss, failed direct API gate, and Google CN/dual-stack drift.
  double? get gmEffectiveMs {
    final ms = gmDelayMs;
    if (!isGmUsable || ms == null || ms <= 0) return null;
    var score = ms.toDouble();
    if ((gmJitterMs ?? 0) > 0) score += gmJitterMs! * 0.6;
    if ((gmLossPct ?? 0) > 0) score += gmLossPct! * 12.0;
    if (gmApiOk == false) score += 160.0;
    if (googleStackSplit) score += 180.0;
    return score;
  }

  /// Stability-adjusted effective latency for ChatGPT/Codex: penalizes jitter,
  /// probe loss, Cloudflare WARP exit (high PoW degrade risk), and failed WS.
  double? get cxEffectiveMs {
    final ms = cxDelayMs;
    if (!isCxUsable || ms == null || ms <= 0) return null;
    var score = ms.toDouble();
    if ((cxJitterMs ?? 0) > 0) score += cxJitterMs! * 0.6;
    if ((cxLossPct ?? 0) > 0) score += cxLossPct! * 12.0;
    if (cxWarp) score += 220.0;
    if (cxWsOk == false) score += 200.0;
    return score;
  }

  bool get hasAiProbeData =>
      agAvailable != null ||
      gmAvailable != null ||
      cxAvailable != null ||
      isSlowFiltered;

  AiTier get aiTier {
    if (isAgUsable && isGmUsable && isCxUsable) {
      return AiTier.s;
    }
    if ((isAgUsable && isGmUsable) || isCxUsable) {
      return AiTier.a;
    }
    return AiTier.f;
  }

  double? get compositeAiMs {
    var weighted = 0.0;
    var totalWeight = 0.0;
    if (agEffectiveMs case final double agMs) {
      weighted += 0.5 * agMs;
      totalWeight += 0.5;
    }
    if (gmEffectiveMs case final double gmMs) {
      weighted += 0.25 * gmMs;
      totalWeight += 0.25;
    }
    if (cxEffectiveMs case final double cxMs) {
      weighted += 0.25 * cxMs;
      totalWeight += 0.25;
    }
    if (totalWeight <= 0) return null;
    return weighted / totalWeight;
  }

  int? aiDelayMsForSort(ProxiesSortType sortType) {
    return switch (sortType) {
      ProxiesSortType.antigravityDelay => agEffectiveMs?.round(),
      ProxiesSortType.geminiDelay => gmEffectiveMs?.round(),
      ProxiesSortType.codexDelay => cxEffectiveMs?.round(),
      ProxiesSortType.none ||
      ProxiesSortType.delay ||
      ProxiesSortType.downloadSpeed ||
      ProxiesSortType.uploadSpeed ||
      ProxiesSortType.name ||
      ProxiesSortType.purity => null,
    };
  }

  bool get isSplitUnlocked {
    final cxIp = cxExitIp?.trim();
    final normalIp = exitIp?.trim();
    return cxIp != null &&
        cxIp.isNotEmpty &&
        normalIp != null &&
        normalIp.isNotEmpty &&
        cxIp != normalIp;
  }

  bool get isGoogleAvailable =>
      (googleReachable || isAgUsable || isGmUsable) &&
      !googleSearchBlocked &&
      !isGoogleRegionRestricted;

  bool get isGoogleRegionMismatch {
    final region = normalizedGoogleRegion;
    final country = effectiveCountryCode;
    return region != null && country != null && region != country;
  }

  int? get maxRiskScore {
    final q = ipQuality;
    if (q == null) return null;
    final risk = max(q.riskScore ?? 0, q.scamalyticsScore ?? 0);
    return risk > 0 ? risk : null;
  }

  bool get hasRiskFlags {
    final q = ipQuality;
    if (q != null &&
        (q.isTor ||
            q.isBlacklisted ||
            q.isAbuser ||
            q.isVpn ||
            q.isProxy ||
            (maxRiskScore ?? 0) >= 25)) {
      return true;
    }
    return !googleReachable ||
        googleSearchBlocked ||
        googleYoutubeBotCheck ||
        isGoogleRegionRestricted ||
        googleGeminiAvailable == false;
  }

  String? get shortProvider {
    final raw = ipQuality?.isp ?? ipQuality?.organization;
    if (raw == null || raw.trim().isEmpty) return null;
    final cleaned = raw
        .replaceAll(
          RegExp(
            r',?\s*\b(LLC|Inc\.?|Ltd\.?|Corp\.?|Corporation|Limited|GmbH|Pty|Enterprises|Networks|Communications)\b',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return cleaned.isEmpty ? raw.trim() : cleaned;
  }
}
