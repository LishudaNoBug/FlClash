// GENERATED CODE - DO NOT MODIFY BY HAND

part of '../ip_quality.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_IpQualitySourceReport _$IpQualitySourceReportFromJson(
  Map<String, dynamic> json,
) => _IpQualitySourceReport(
  source: $enumDecode(_$IpQualitySourceEnumMap, json['source']),
  type: $enumDecodeNullable(_$IpTypeEnumMap, json['type']),
  organization: json['organization'] as String?,
  isp: json['isp'] as String?,
  countryCode: json['countryCode'] as String?,
  asn: (json['asn'] as num?)?.toInt(),
  isProxy: json['isProxy'] as bool? ?? false,
  isVpn: json['isVpn'] as bool? ?? false,
  isTor: json['isTor'] as bool? ?? false,
  isAbuser: json['isAbuser'] as bool? ?? false,
  isBlacklisted: json['isBlacklisted'] as bool? ?? false,
  isServer: json['isServer'] as bool? ?? false,
  riskScore: (json['riskScore'] as num?)?.toInt(),
);

Map<String, dynamic> _$IpQualitySourceReportToJson(
  _IpQualitySourceReport instance,
) => <String, dynamic>{
  'source': _$IpQualitySourceEnumMap[instance.source]!,
  'type': _$IpTypeEnumMap[instance.type],
  'organization': instance.organization,
  'isp': instance.isp,
  'countryCode': instance.countryCode,
  'asn': instance.asn,
  'isProxy': instance.isProxy,
  'isVpn': instance.isVpn,
  'isTor': instance.isTor,
  'isAbuser': instance.isAbuser,
  'isBlacklisted': instance.isBlacklisted,
  'isServer': instance.isServer,
  'riskScore': instance.riskScore,
};

const _$IpQualitySourceEnumMap = {
  IpQualitySource.identMe: 'identMe',
  IpQualitySource.ipApiCom: 'ipApiCom',
  IpQualitySource.ipQuery: 'ipQuery',
  IpQualitySource.ipLocate: 'ipLocate',
  IpQualitySource.proxyCheck: 'proxyCheck',
  IpQualitySource.ipApiIs: 'ipApiIs',
  IpQualitySource.scamalytics: 'scamalytics',
};

const _$IpTypeEnumMap = {
  IpType.residential: 'residential',
  IpType.mobile: 'mobile',
  IpType.business: 'business',
  IpType.hosting: 'hosting',
};

_IpQuality _$IpQualityFromJson(Map<String, dynamic> json) => _IpQuality(
  ip: json['ip'] as String,
  source: $enumDecode(_$IpQualitySourceEnumMap, json['source']),
  type: $enumDecode(_$IpTypeEnumMap, json['type']),
  organization: json['organization'] as String?,
  isp: json['isp'] as String?,
  countryCode: json['countryCode'] as String?,
  registeredCountry: json['registeredCountry'] as String?,
  asn: (json['asn'] as num?)?.toInt(),
  riskScore: (json['riskScore'] as num?)?.toInt(),
  scamalyticsScore: (json['scamalyticsScore'] as num?)?.toInt(),
  isProxy: json['isProxy'] as bool? ?? false,
  isVpn: json['isVpn'] as bool? ?? false,
  isTor: json['isTor'] as bool? ?? false,
  isAbuser: json['isAbuser'] as bool? ?? false,
  isBlacklisted: json['isBlacklisted'] as bool? ?? false,
  isServer: json['isServer'] as bool? ?? false,
  sourceReports:
      (json['sourceReports'] as List<dynamic>?)
          ?.map(
            (e) => IpQualitySourceReport.fromJson(e as Map<String, dynamic>),
          )
          .toList() ??
      const [],
);

Map<String, dynamic> _$IpQualityToJson(_IpQuality instance) =>
    <String, dynamic>{
      'ip': instance.ip,
      'source': _$IpQualitySourceEnumMap[instance.source]!,
      'type': _$IpTypeEnumMap[instance.type]!,
      'organization': instance.organization,
      'isp': instance.isp,
      'countryCode': instance.countryCode,
      'registeredCountry': instance.registeredCountry,
      'asn': instance.asn,
      'riskScore': instance.riskScore,
      'scamalyticsScore': instance.scamalyticsScore,
      'isProxy': instance.isProxy,
      'isVpn': instance.isVpn,
      'isTor': instance.isTor,
      'isAbuser': instance.isAbuser,
      'isBlacklisted': instance.isBlacklisted,
      'isServer': instance.isServer,
      'sourceReports': instance.sourceReports,
    };

_ProxyPurity _$ProxyPurityFromJson(Map<String, dynamic> json) => _ProxyPurity(
  profileId: (json['profileId'] as num?)?.toInt() ?? 0,
  proxyName: json['proxyName'] as String,
  exitIp: json['exitIp'] as String?,
  exitCountryCode: json['exitCountryCode'] as String?,
  ipQuality: json['ipQuality'] == null
      ? null
      : IpQuality.fromJson(json['ipQuality'] as Map<String, dynamic>),
  googleReachable: json['googleReachable'] as bool? ?? false,
  googleSearchBlocked: json['googleSearchBlocked'] as bool? ?? false,
  googleYoutubeBotCheck: json['googleYoutubeBotCheck'] as bool? ?? false,
  googleRegion: json['googleRegion'] as String?,
  googleGeminiAvailable: json['googleGeminiAvailable'] as bool?,
  agAvailable: json['agAvailable'] as bool?,
  agDelayMs: (json['agDelayMs'] as num?)?.toInt(),
  agStatus: $enumDecodeNullable(_$AiGatewayStatusEnumMap, json['agStatus']),
  agJitterMs: (json['agJitterMs'] as num?)?.toInt(),
  agLossPct: (json['agLossPct'] as num?)?.toInt(),
  agHandshakeMs: (json['agHandshakeMs'] as num?)?.toInt(),
  agH2Ok: json['agH2Ok'] as bool?,
  gmAvailable: json['gmAvailable'] as bool?,
  gmDelayMs: (json['gmDelayMs'] as num?)?.toInt(),
  gmRegion: json['gmRegion'] as String?,
  gmStatus: $enumDecodeNullable(_$AiGatewayStatusEnumMap, json['gmStatus']),
  gmJitterMs: (json['gmJitterMs'] as num?)?.toInt(),
  gmLossPct: (json['gmLossPct'] as num?)?.toInt(),
  gmApiOk: json['gmApiOk'] as bool?,
  googleStackSplit: json['googleStackSplit'] as bool? ?? false,
  cxAvailable: json['cxAvailable'] as bool?,
  cxDelayMs: (json['cxDelayMs'] as num?)?.toInt(),
  cxRegion: json['cxRegion'] as String?,
  cxExitIp: json['cxExitIp'] as String?,
  cxStatus: $enumDecodeNullable(_$AiGatewayStatusEnumMap, json['cxStatus']),
  cxJitterMs: (json['cxJitterMs'] as num?)?.toInt(),
  cxLossPct: (json['cxLossPct'] as num?)?.toInt(),
  cxWsOk: json['cxWsOk'] as bool?,
  cxWarp: json['cxWarp'] as bool? ?? false,
  isSlowFiltered: json['isSlowFiltered'] as bool? ?? false,
  score: (json['score'] as num?)?.toInt(),
  error: json['error'] as String?,
  checkedAt: DateTime.parse(json['checkedAt'] as String),
);

Map<String, dynamic> _$ProxyPurityToJson(_ProxyPurity instance) =>
    <String, dynamic>{
      'profileId': instance.profileId,
      'proxyName': instance.proxyName,
      'exitIp': instance.exitIp,
      'exitCountryCode': instance.exitCountryCode,
      'ipQuality': instance.ipQuality,
      'googleReachable': instance.googleReachable,
      'googleSearchBlocked': instance.googleSearchBlocked,
      'googleYoutubeBotCheck': instance.googleYoutubeBotCheck,
      'googleRegion': instance.googleRegion,
      'googleGeminiAvailable': instance.googleGeminiAvailable,
      'agAvailable': instance.agAvailable,
      'agDelayMs': instance.agDelayMs,
      'agStatus': _$AiGatewayStatusEnumMap[instance.agStatus],
      'agJitterMs': instance.agJitterMs,
      'agLossPct': instance.agLossPct,
      'agHandshakeMs': instance.agHandshakeMs,
      'agH2Ok': instance.agH2Ok,
      'gmAvailable': instance.gmAvailable,
      'gmDelayMs': instance.gmDelayMs,
      'gmRegion': instance.gmRegion,
      'gmStatus': _$AiGatewayStatusEnumMap[instance.gmStatus],
      'gmJitterMs': instance.gmJitterMs,
      'gmLossPct': instance.gmLossPct,
      'gmApiOk': instance.gmApiOk,
      'googleStackSplit': instance.googleStackSplit,
      'cxAvailable': instance.cxAvailable,
      'cxDelayMs': instance.cxDelayMs,
      'cxRegion': instance.cxRegion,
      'cxExitIp': instance.cxExitIp,
      'cxStatus': _$AiGatewayStatusEnumMap[instance.cxStatus],
      'cxJitterMs': instance.cxJitterMs,
      'cxLossPct': instance.cxLossPct,
      'cxWsOk': instance.cxWsOk,
      'cxWarp': instance.cxWarp,
      'isSlowFiltered': instance.isSlowFiltered,
      'score': instance.score,
      'error': instance.error,
      'checkedAt': instance.checkedAt.toIso8601String(),
    };

const _$AiGatewayStatusEnumMap = {
  AiGatewayStatus.available: 'available',
  AiGatewayStatus.degraded: 'degraded',
  AiGatewayStatus.regionBlocked: 'regionBlocked',
  AiGatewayStatus.wafBlocked: 'wafBlocked',
  AiGatewayStatus.rateLimited: 'rateLimited',
  AiGatewayStatus.slowFiltered: 'slowFiltered',
  AiGatewayStatus.unknown: 'unknown',
};
