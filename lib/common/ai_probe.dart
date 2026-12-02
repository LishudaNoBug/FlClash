import 'dart:math';

import 'package:fl_clash/common/ai_dual_track.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter/foundation.dart';

const antigravityProbeUrl =
    'https://daily-cloudcode-pa.googleapis.com/v1internal:loadCodeAssist';
const antigravityFallbackProbeUrl = 'https://cloudcode-pa.googleapis.com/';
const geminiApiProbeUrl =
    'https://generativelanguage.googleapis.com/v1beta/models?pageSize=1&key=FLCLASH_PROBE_INVALID';
const openAiTraceProbeUrl = 'https://chatgpt.com/cdn-cgi/trace';
const openAiModelsProbeUrl = 'https://api.openai.com/v1/models';
const openAiIosStatusProbeUrl =
    'https://ios.chat.openai.com/public-api/mobile/server_status/v1';
const codexWsProbeUrl = 'https://chatgpt.com/backend-api/codex/responses';
const geminiProbeUrl = 'https://gemini.google.com/';
const googlePoliciesRegionUrl = 'https://policies.google.com/terms?hl=en-US';
const notebookLmProbeUrl = 'https://notebooklm.google.com/';
const googleSearchDomainCheckUrl =
    'https://www.google.com/searchdomaincheck?format=domain';
const youtubeRegionFallbackUrl = 'https://www.youtube.com/';

/// Preset GDPR consent cookie so European exit nodes do not 302 to
/// `consent.google.com` and falsely fail Gemini region detection.
const geminiProbeHeaders = <String, String>{
  'Cookie':
      'SOCS=CAISOAgeEitib3FfaWRlbnRpdHlmcm9udGVuZHVpc2VydmVyXzIwMjQwODExLjA4X3AwGgJlbiACGgYIgOfvtQY',
};

const aiFastProbeTimeout = Duration(milliseconds: 2800);
const aiFastCutoffMs = 1500;
const aiFastBorderlineMaxMs = 2200;
const aiVerifyProbeTimeout = Duration(milliseconds: 5000);
const aiKeepAliveProbeTimeout = Duration(milliseconds: 8000);
const aiFallbackRegionTimeout = Duration(milliseconds: 3500);
const aiCalibrationTimeout = Duration(milliseconds: 3500);
const aiCalibrationTopLimit = 12;
const aiCalibrationPerGatewayQuota = 6;
const aiCalibrationExtraRounds = 2;
const aiCalibrationRoundGap = Duration(milliseconds: 150);
const aiCalibrationWarmSamples = 2;
const aiCalibrationWarmSampleGapMs = 80;
const aiFastRetryGap = Duration(milliseconds: 150);
const aiGeminiScanMaxBody = 1572864;
const aiYoutubeScanMaxBody = 262144;
const aiPoliciesScanMaxBody = 131072;
const aiGeminiRegionMarker = ',2,1,200,"';
const aiYoutubeRegionMarker = '"INNERTUBE_CONTEXT_GL"';

// Mirrors core/region.go iso3166Packed: 5 bytes per entry (alpha-3 + alpha-2),
// sorted by alpha-3 for binary search.
const _iso3166Packed =
    'ABWAWAFGAFAGOAOAIAAIALAAXALBALANDADAREAEARGARARMAMASMASATAAQ'
    'ATFTFATGAGAUSAUAUTATAZEAZBDIBIBELBEBENBJBESBQBFABFBGDBDBGRBG'
    'BHRBHBHSBSBIHBABLMBLBLRBYBLZBZBMUBMBOLBOBRABRBRBBBBRNBNBTNBT'
    'BVTBVBWABWCAFCFCANCACCKCCCHECHCHLCLCHNCNCIVCICMRCMCODCDCOGCG'
    'COKCKCOLCOCOMKMCPVCVCRICRCUBCUCUWCWCXRCXCYMKYCYPCYCZECZDEUDE'
    'DJIDJDMADMDNKDKDOMDODZADZECUECEGYEGERIERESHEHESPESESTEEETHET'
    'FINFIFJIFJFLKFKFRAFRFROFOFSMFMGABGAGBRGBGEOGEGGYGGGHAGHGIBGI'
    'GINGNGLPGPGMBGMGNBGWGNQGQGRCGRGRDGDGRLGLGTMGTGUFGFGUMGUGUYGY'
    'HKGHKHMDHMHNDHNHRVHRHTIHTHUNHUIDNIDIMNIMINDINIOTIOIRLIEIRNIR'
    'IRQIQISLISISRILITAITJAMJMJEYJEJORJOJPNJPKAZKZKENKEKGZKGKHMKH'
    'KIRKIKNAKNKORKRKWTKWLAOLALBNLBLBRLRLBYLYLCALCLIELILKALKLSOLS'
    'LTULTLUXLULVALVMACMOMAFMFMARMAMCOMCMDAMDMDGMGMDVMVMEXMXMHLMH'
    'MKDMKMLIMLMLTMTMMRMMMNEMEMNGMNMNPMPMOZMZMRTMRMSRMSMTQMQMUSMU'
    'MWIMWMYSMYMYTYTNAMNANCLNCNERNENFKNFNGANGNICNINIUNUNLDNLNORNO'
    'NPLNPNRUNRNZLNZOMNOMPAKPKPANPAPCNPNPERPEPHLPHPLWPWPNGPGPOLPL'
    'PRIPRPRKKPPRTPTPRYPYPSEPSPYFPFQATQAREUREROURORUSRURWARWSAUSA'
    'SDNSDSENSNSGPSGSGSGSSHNSHSJMSJSLBSBSLESLSLVSVSMRSMSOMSOSPMPM'
    'SRBRSSSDSSSTPSTSURSRSVKSKSVNSISWESESWZSZSXMSXSYCSCSYRSYTCATC'
    'TCDTDTGOTGTHATHTJKTJTKLTKTKMTMTLSTLTONTOTTOTTTUNTNTURTRTUVTV'
    'TWNTWTZATZUGAUGUKRUAUMIUMURYUYUSAUSUZBUZVATVAVCTVCVENVEVGBVG'
    'VIRVIVNMVNVUTVUWLFWFWSMWSYEMYEZAFZAZMBZMZWEZW';

final _geminiRegionPatterns = [
  RegExp(r',2,1,200,"([A-Za-z]{3})"'),
  RegExp(r'"countryCode"\s*:\s*"([A-Za-z]{2})"'),
];
final _policiesRegionPattern = RegExp(r'\d,\d,200,"([A-Za-z]{3})"');
final _youtubeRegionPatterns = [
  RegExp(r'"INNERTUBE_CONTEXT_GL"\s*:\s*"([A-Za-z]{2})"'),
  RegExp(r'"GL"\s*:\s*"([A-Za-z]{2})"'),
];

bool _isAsciiUpper(String value) {
  for (var i = 0; i < value.length; i++) {
    final c = value.codeUnitAt(i);
    if (c < 0x41 || c > 0x5A) return false;
  }
  return value.isNotEmpty;
}

/// Folds alpha-2 or alpha-3 ISO-3166-1 country codes into uppercase alpha-2.
String? normalizeIsoRegion(String? raw) {
  if (raw == null) return null;
  final code = raw.trim().toUpperCase();
  if (code.length == 2) {
    if (!_isAsciiUpper(code)) return null;
    return code == 'UK' ? 'GB' : code;
  }
  if (code.length == 3) {
    if (!_isAsciiUpper(code)) return null;
    var low = 0;
    var high = _iso3166Packed.length ~/ 5;
    while (low < high) {
      final mid = (low + high) >> 1;
      final entry = _iso3166Packed.substring(mid * 5, mid * 5 + 3);
      final cmp = entry.compareTo(code);
      if (cmp < 0) {
        low = mid + 1;
      } else if (cmp > 0) {
        high = mid;
      } else {
        return _iso3166Packed.substring(mid * 5 + 3, mid * 5 + 5);
      }
    }
  }
  return null;
}

String? extractCloudflareTraceField(String body, String key) {
  final prefix = '$key=';
  for (final line in body.split('\n')) {
    if (line.startsWith(prefix)) {
      final value = line.substring(prefix.length).trim();
      return value.isEmpty ? null : value;
    }
  }
  return null;
}

bool _containsWafChallenge(String lowerBody, HttpProbeResult res) {
  if (res.isCloudflareChallenged) return true;
  return lowerBody.contains('you have been blocked') ||
      lowerBody.contains('just a moment') ||
      lowerBody.contains('attention required') ||
      lowerBody.contains('checking your browser') ||
      lowerBody.contains('cf-chl') ||
      lowerBody.contains('disallowed isp') ||
      lowerBody.contains('access denied') ||
      lowerBody.contains('request blocked');
}

List<int> _extractPositiveSamples(HttpProbeResult res) {
  if (res.samples.isNotEmpty) {
    return [
      for (final ms in res.samples)
        if (ms > 0) ms else 1,
    ];
  }
  if (res.ok) {
    return [max(1, res.delay)];
  }
  return const [];
}

int _extractAttempts(HttpProbeResult res) {
  if (res.sampleAttempts > 0) return res.sampleAttempts;
  return res.ok ? 1 : 1;
}

enum AiGatewayProbeTarget { antigravity, gemini, codex, openAiExitIp }

/// Maps an AI dual-track group name to its dedicated batch probe target,
/// returning `null` for regular groups that should run full three-gateway checks.
AiGatewayProbeTarget? aiBatchProbeTargetForGroup(String groupName) {
  return switch (groupName) {
    aiAntigravityGroupName => AiGatewayProbeTarget.antigravity,
    aiGeminiGroupName => AiGatewayProbeTarget.gemini,
    aiOpenAiGroupName => AiGatewayProbeTarget.codex,
    _ => null,
  };
}

@immutable
class LatencyStabilityStats {
  const LatencyStabilityStats({
    this.medianMs,
    this.p95Ms,
    this.jitterMs,
    this.lossPct,
    this.sampleCount = 0,
  });

  final int? medianMs;
  final int? p95Ms;
  final int? jitterMs;
  final int? lossPct;
  final int sampleCount;
}

@immutable
class AntigravityEval {
  const AntigravityEval({
    required this.available,
    this.delayMs,
    this.sorryTriggered = false,
    this.status = AiGatewayStatus.unknown,
    this.h2Ok,
    this.handshakeMs,
    this.samples = const [],
    this.sampleAttempts = 0,
  });

  final bool available;
  final int? delayMs;
  final bool sorryTriggered;
  final AiGatewayStatus status;
  final bool? h2Ok;
  final int? handshakeMs;
  final List<int> samples;
  final int sampleAttempts;
}

@immutable
class GeminiApiEval {
  const GeminiApiEval({
    this.apiOk,
    this.status = AiGatewayStatus.unknown,
    this.delayMs,
    this.h2Ok,
    this.samples = const [],
    this.sampleAttempts = 0,
  });

  /// `true` when API gateway reached key check (400 API_KEY_INVALID / 200),
  /// `false` on explicit region block / 403 / 429, `null` when inconclusive.
  final bool? apiOk;
  final AiGatewayStatus status;
  final int? delayMs;
  final bool? h2Ok;
  final List<int> samples;
  final int sampleAttempts;
}

@immutable
class OpenAiTraceEval {
  const OpenAiTraceEval({
    required this.ok,
    required this.regionAllowed,
    this.region,
    this.exitIp,
    this.delayMs,
    this.isWarp = false,
    this.colo,
  });

  final bool ok;
  final bool regionAllowed;
  final String? region;
  final String? exitIp;
  final int? delayMs;
  final bool isWarp;
  final String? colo;
}

@immutable
class OpenAiEndpointEval {
  const OpenAiEndpointEval({
    required this.available,
    this.delayMs,
    this.status = AiGatewayStatus.unknown,
    this.samples = const [],
    this.sampleAttempts = 0,
  });

  final bool available;
  final int? delayMs;
  final AiGatewayStatus status;
  final List<int> samples;
  final int sampleAttempts;
}

@immutable
class CodexWsEval {
  const CodexWsEval({
    this.wsOk,
    this.status = AiGatewayStatus.unknown,
    this.delayMs,
  });

  /// `true` when proxy forwarded Upgrade cleanly (101 or JSON 401/403),
  /// `false` when CF challenged or relay dropped WS, `null` when inconclusive.
  final bool? wsOk;
  final AiGatewayStatus status;
  final int? delayMs;
}

@immutable
class GeminiEval {
  const GeminiEval({
    required this.available,
    this.delayMs,
    this.region,
    this.sorryTriggered = false,
    this.status = AiGatewayStatus.unknown,
  });

  final bool available;
  final int? delayMs;
  final String? region;
  final bool sorryTriggered;
  final AiGatewayStatus status;
}

/// Reusable heavy Google web/region verdict shared across nodes that resolve to
/// the exact same landing IP within a single batch probe, cutting Google page
/// fetches by 60–85% and avoiding `/sorry/` rate limits.
@immutable
class SharedExitIpGoogleVerdict {
  const SharedExitIpGoogleVerdict({
    required this.gmWebAvailable,
    this.gmWebDelayMs,
    this.gmRegion,
    this.sorryTriggered = false,
    this.googleStackSplit = false,
    this.gmStatus = AiGatewayStatus.unknown,
    this.googleReachable = false,
  });

  final bool gmWebAvailable;
  final int? gmWebDelayMs;
  final String? gmRegion;
  final bool sorryTriggered;
  final bool googleStackSplit;
  final AiGatewayStatus gmStatus;
  final bool googleReachable;
}

@immutable
class AiFastProbeResult {
  const AiFastProbeResult({
    required this.agAvailable,
    this.agDelayMs,
    this.agSorryTriggered = false,
    this.agStatus = AiGatewayStatus.unknown,
    this.agH2Ok,
    this.agHandshakeMs,
    this.agSamples = const [],
    this.agSampleAttempts = 0,
    required this.cxTraceOk,
    required this.cxTraceRegionAllowed,
    this.cxRegion,
    this.cxExitIp,
    this.cxTraceDelayMs,
    this.cxWarp = false,
    required this.passedFastFunnel,
  });

  final bool agAvailable;
  final int? agDelayMs;
  final bool agSorryTriggered;
  final AiGatewayStatus agStatus;
  final bool? agH2Ok;
  final int? agHandshakeMs;
  final List<int> agSamples;
  final int agSampleAttempts;
  final bool cxTraceOk;
  final bool cxTraceRegionAllowed;
  final String? cxRegion;
  final String? cxExitIp;
  final int? cxTraceDelayMs;
  final bool cxWarp;
  final bool passedFastFunnel;
}

@immutable
class AiVerifyProbeResult {
  const AiVerifyProbeResult({
    required this.agAvailable,
    this.agDelayMs,
    this.agStatus = AiGatewayStatus.unknown,
    this.agHandshakeMs,
    this.agH2Ok,
    this.agSamples = const [],
    this.agSampleAttempts = 0,
    required this.gmAvailable,
    this.gmDelayMs,
    this.gmRegion,
    this.gmStatus = AiGatewayStatus.unknown,
    this.gmApiOk,
    this.gmSamples = const [],
    this.gmSampleAttempts = 0,
    this.googleStackSplit = false,
    required this.cxAvailable,
    this.cxDelayMs,
    this.cxRegion,
    this.cxExitIp,
    this.cxStatus = AiGatewayStatus.unknown,
    this.cxWarp = false,
    this.cxWsOk,
    this.cxSamples = const [],
    this.cxSampleAttempts = 0,
    this.googleSearchBlocked = false,
    this.googleReachable = false,
  });

  final bool agAvailable;
  final int? agDelayMs;
  final AiGatewayStatus agStatus;
  final int? agHandshakeMs;
  final bool? agH2Ok;
  final List<int> agSamples;
  final int agSampleAttempts;
  final bool gmAvailable;
  final int? gmDelayMs;
  final String? gmRegion;
  final AiGatewayStatus gmStatus;
  final bool? gmApiOk;
  final List<int> gmSamples;
  final int gmSampleAttempts;
  final bool googleStackSplit;
  final bool cxAvailable;
  final int? cxDelayMs;
  final String? cxRegion;
  final String? cxExitIp;
  final AiGatewayStatus cxStatus;
  final bool cxWarp;
  final bool? cxWsOk;
  final List<int> cxSamples;
  final int cxSampleAttempts;
  final bool googleSearchBlocked;
  final bool googleReachable;
}

AntigravityEval evaluateAntigravityProbe(HttpProbeResult res) {
  if (!res.ok) {
    return const AntigravityEval(
      available: false,
      status: AiGatewayStatus.unknown,
      sampleAttempts: 1,
    );
  }
  final lowerLoc = res.location.toLowerCase();
  final lowerUrl = res.url.toLowerCase();
  final lowerBody = res.body.toLowerCase();
  final sorry =
      lowerLoc.contains('/sorry/') ||
      lowerUrl.contains('/sorry/') ||
      lowerBody.contains('/sorry/') ||
      lowerBody.contains('unusual traffic');
  if (sorry) {
    return const AntigravityEval(
      available: false,
      sorryTriggered: true,
      status: AiGatewayStatus.wafBlocked,
      sampleAttempts: 1,
    );
  }
  final regionBlocked =
      lowerLoc.contains('unsupported') ||
      lowerBody.contains('unsupported_location') ||
      lowerBody.contains('user location is not supported') ||
      lowerBody.contains('unsupported') ||
      lowerBody.contains('location_not_eligible');
  if (regionBlocked) {
    return const AntigravityEval(
      available: false,
      status: AiGatewayStatus.regionBlocked,
      sampleAttempts: 1,
    );
  }
  if (res.statusCode == 429) {
    return const AntigravityEval(
      available: false,
      status: AiGatewayStatus.rateLimited,
      sampleAttempts: 1,
    );
  }
  if (res.statusCode == 403 || res.isCloudflareChallenged) {
    return const AntigravityEval(
      available: false,
      status: AiGatewayStatus.wafBlocked,
      sampleAttempts: 1,
    );
  }
  // Only 200 / 401 / 404 prove the gateway answered without GFE risk block.
  // 403 and 429 are explicitly treated as unavailable above.
  final allowedStatus =
      res.statusCode == 200 || res.statusCode == 401 || res.statusCode == 404;
  if (!allowedStatus) {
    return const AntigravityEval(
      available: false,
      status: AiGatewayStatus.unknown,
      sampleAttempts: 1,
    );
  }
  return AntigravityEval(
    available: true,
    delayMs: max(1, res.delay),
    status: AiGatewayStatus.available,
    h2Ok: res.protocol.isEmpty ? null : res.isHttp2,
    handshakeMs: res.handshakeMs > 0 ? res.handshakeMs : null,
    samples: _extractPositiveSamples(res),
    sampleAttempts: _extractAttempts(res),
  );
}

/// Evaluates the zero-cost `generativelanguage.googleapis.com/v1beta/models?key=INVALID`
/// probe: Google validates exit location before API key validity.
GeminiApiEval evaluateGeminiApiProbe(HttpProbeResult res) {
  if (!res.ok) {
    return const GeminiApiEval(
      apiOk: null,
      status: AiGatewayStatus.unknown,
      sampleAttempts: 1,
    );
  }
  final lowerBody = res.body.toLowerCase();
  final lowerLoc = res.location.toLowerCase();
  if (lowerLoc.contains('/sorry/') ||
      lowerBody.contains('/sorry/') ||
      lowerBody.contains('unusual traffic')) {
    return const GeminiApiEval(
      apiOk: false,
      status: AiGatewayStatus.wafBlocked,
      sampleAttempts: 1,
    );
  }
  if (lowerBody.contains('user location is not supported') ||
      lowerBody.contains('unsupported_location') ||
      lowerBody.contains('not currently available in your location')) {
    return const GeminiApiEval(
      apiOk: false,
      status: AiGatewayStatus.regionBlocked,
      sampleAttempts: 1,
    );
  }
  if (res.statusCode == 429) {
    return const GeminiApiEval(
      apiOk: false,
      status: AiGatewayStatus.rateLimited,
      sampleAttempts: 1,
    );
  }
  if (res.statusCode == 403 || res.statusCode == 451) {
    return const GeminiApiEval(
      apiOk: false,
      status: AiGatewayStatus.wafBlocked,
      sampleAttempts: 1,
    );
  }
  final keyRejected =
      res.statusCode == 400 &&
      (lowerBody.contains('api_key_invalid') ||
          lowerBody.contains('api key not valid') ||
          lowerBody.contains('invalid api key') ||
          lowerBody.isEmpty);
  if (res.statusCode == 200 || keyRejected) {
    return GeminiApiEval(
      apiOk: true,
      status: AiGatewayStatus.available,
      delayMs: max(1, res.delay),
      h2Ok: res.protocol.isEmpty ? null : res.isHttp2,
      samples: _extractPositiveSamples(res),
      sampleAttempts: _extractAttempts(res),
    );
  }
  return const GeminiApiEval(
    apiOk: null,
    status: AiGatewayStatus.unknown,
    sampleAttempts: 1,
  );
}

OpenAiTraceEval evaluateOpenAiTraceProbe(HttpProbeResult res) {
  if (!res.ok || res.statusCode != 200) {
    return const OpenAiTraceEval(ok: false, regionAllowed: false);
  }
  final region = normalizeIsoRegion(
    extractCloudflareTraceField(res.body, 'loc'),
  );
  final exitIp = extractCloudflareTraceField(res.body, 'ip');
  final warpRaw = extractCloudflareTraceField(res.body, 'warp')?.toLowerCase();
  final isWarp = warpRaw == 'on' || warpRaw == 'plus';
  final colo = extractCloudflareTraceField(res.body, 'colo');
  final regionAllowed =
      region != null && !openAiRestrictedRegions.contains(region);
  return OpenAiTraceEval(
    ok: region != null,
    regionAllowed: regionAllowed,
    region: region,
    exitIp: exitIp,
    delayMs: max(1, res.delay),
    isWarp: isWarp,
    colo: colo,
  );
}

OpenAiEndpointEval evaluateOpenAiModelsProbe(HttpProbeResult res) {
  if (!res.ok) {
    return const OpenAiEndpointEval(
      available: false,
      status: AiGatewayStatus.unknown,
      sampleAttempts: 1,
    );
  }
  final lowerBody = res.body.toLowerCase();
  if (res.statusCode == 429) {
    return const OpenAiEndpointEval(
      available: false,
      status: AiGatewayStatus.rateLimited,
      sampleAttempts: 1,
    );
  }
  if (lowerBody.contains('unsupported_country') || res.statusCode == 451) {
    return const OpenAiEndpointEval(
      available: false,
      status: AiGatewayStatus.regionBlocked,
      sampleAttempts: 1,
    );
  }
  if (_containsWafChallenge(lowerBody, res)) {
    return const OpenAiEndpointEval(
      available: false,
      status: AiGatewayStatus.wafBlocked,
      sampleAttempts: 1,
    );
  }
  if (res.statusCode == 403) {
    return const OpenAiEndpointEval(
      available: false,
      status: AiGatewayStatus.wafBlocked,
      sampleAttempts: 1,
    );
  }
  final ok = res.statusCode == 401 || res.statusCode == 200;
  return OpenAiEndpointEval(
    available: ok,
    delayMs: ok ? max(1, res.delay) : null,
    status: ok ? AiGatewayStatus.available : AiGatewayStatus.unknown,
    samples: ok ? _extractPositiveSamples(res) : const [],
    sampleAttempts: _extractAttempts(res),
  );
}

OpenAiEndpointEval evaluateOpenAiIosStatusProbe(HttpProbeResult res) {
  if (!res.ok) {
    return const OpenAiEndpointEval(
      available: false,
      status: AiGatewayStatus.unknown,
      sampleAttempts: 1,
    );
  }
  final lowerBody = res.body.toLowerCase();
  if (res.statusCode == 429) {
    return const OpenAiEndpointEval(
      available: false,
      status: AiGatewayStatus.rateLimited,
      sampleAttempts: 1,
    );
  }
  if (lowerBody.contains('unsupported_country') || res.statusCode == 451) {
    return const OpenAiEndpointEval(
      available: false,
      status: AiGatewayStatus.regionBlocked,
      sampleAttempts: 1,
    );
  }
  if (_containsWafChallenge(lowerBody, res) ||
      lowerBody.contains('"vpn"') ||
      lowerBody.contains('vpn_detected') ||
      res.statusCode == 403) {
    return const OpenAiEndpointEval(
      available: false,
      status: AiGatewayStatus.wafBlocked,
      sampleAttempts: 1,
    );
  }
  if (res.statusCode != 200) {
    return const OpenAiEndpointEval(
      available: false,
      status: AiGatewayStatus.unknown,
      sampleAttempts: 1,
    );
  }
  return OpenAiEndpointEval(
    available: true,
    delayMs: max(1, res.delay),
    status: AiGatewayStatus.available,
    samples: _extractPositiveSamples(res),
    sampleAttempts: _extractAttempts(res),
  );
}

/// Evaluates an RFC 6455 WebSocket upgrade probe against Codex responses.
/// A clean relay passes Upgrade to OpenAI origin (101 or JSON 401/400/403
/// without Cloudflare challenge), whereas CF WAF returns 403+challenge and
/// broken relays drop or return 502/503/504.
CodexWsEval evaluateCodexWebSocketProbe(HttpProbeResult res) {
  if (!res.ok) {
    return const CodexWsEval(wsOk: null, status: AiGatewayStatus.unknown);
  }
  final lowerBody = res.body.toLowerCase();
  if (res.statusCode == 429) {
    return const CodexWsEval(wsOk: null, status: AiGatewayStatus.rateLimited);
  }
  if (lowerBody.contains('unsupported_country') || res.statusCode == 451) {
    return const CodexWsEval(
      wsOk: false,
      status: AiGatewayStatus.regionBlocked,
    );
  }
  if (_containsWafChallenge(lowerBody, res)) {
    return const CodexWsEval(wsOk: false, status: AiGatewayStatus.wafBlocked);
  }
  if (res.statusCode == 101 ||
      res.statusCode == 401 ||
      res.statusCode == 400 ||
      res.statusCode == 405 ||
      (res.statusCode == 403 && lowerBody.trimLeft().startsWith('{'))) {
    return CodexWsEval(
      wsOk: true,
      status: AiGatewayStatus.available,
      delayMs: max(1, res.delay),
    );
  }
  if (res.statusCode >= 500 || res.statusCode == 403) {
    return const CodexWsEval(wsOk: false, status: AiGatewayStatus.wafBlocked);
  }
  return const CodexWsEval(wsOk: null, status: AiGatewayStatus.unknown);
}

GeminiEval evaluateGeminiProbe(HttpProbeResult res) {
  if (!res.ok) {
    return const GeminiEval(available: false, status: AiGatewayStatus.unknown);
  }
  final lowerUrl = res.url.toLowerCase();
  final lowerLoc = res.location.toLowerCase();
  final lowerBody = res.body.toLowerCase();
  final sorry =
      lowerUrl.contains('/sorry/') ||
      lowerLoc.contains('/sorry/') ||
      lowerBody.contains('/sorry/') ||
      lowerBody.contains('unusual traffic');

  String? region;
  for (final pattern in _geminiRegionPatterns) {
    final match = pattern.firstMatch(res.body);
    final normalized = normalizeIsoRegion(match?.group(1));
    if (normalized != null) {
      region = normalized;
      break;
    }
  }
  final restricted = region != null && googleRestrictedRegions.contains(region);

  if (sorry) {
    return GeminiEval(
      available: false,
      delayMs: max(1, res.delay),
      region: region,
      sorryTriggered: true,
      status: AiGatewayStatus.wafBlocked,
    );
  }
  if (res.statusCode == 429) {
    return GeminiEval(
      available: false,
      delayMs: max(1, res.delay),
      region: region,
      status: AiGatewayStatus.rateLimited,
    );
  }
  final regionBlocked =
      restricted ||
      res.statusCode == 451 ||
      lowerUrl.contains('/faq') ||
      lowerUrl.contains('unsupported') ||
      lowerUrl.contains('not-available') ||
      lowerLoc.contains('/faq') ||
      lowerLoc.contains('unsupported') ||
      lowerLoc.contains('not-available') ||
      lowerBody.contains("gemini isn't currently supported") ||
      lowerBody.contains('not available in your country');
  if (regionBlocked) {
    return GeminiEval(
      available: false,
      delayMs: max(1, res.delay),
      region: region,
      status: AiGatewayStatus.regionBlocked,
    );
  }
  if (res.statusCode == 403) {
    return GeminiEval(
      available: false,
      delayMs: max(1, res.delay),
      region: region,
      status: AiGatewayStatus.wafBlocked,
    );
  }
  final okStatus = res.statusCode >= 200 && res.statusCode < 400;
  return GeminiEval(
    available: okStatus,
    delayMs: max(1, res.delay),
    region: region,
    status: okStatus ? AiGatewayStatus.available : AiGatewayStatus.unknown,
  );
}

/// Cookie-free, captcha-free Google region fallback (`policies.google.com/terms`).
String? evaluateGooglePoliciesRegion(HttpProbeResult res) {
  if (!res.ok || res.statusCode < 200 || res.statusCode >= 400) {
    return null;
  }
  final match = _policiesRegionPattern.firstMatch(res.body);
  return normalizeIsoRegion(match?.group(1));
}

/// 1-RTT HEAD check on `notebooklm.google.com/` to catch location=unsupported.
bool? evaluateNotebookLmRegionAllowed(HttpProbeResult res) {
  if (!res.ok) return null;
  final lowerLoc = res.location.toLowerCase();
  if (lowerLoc.contains('location=unsupported') ||
      lowerLoc.contains('unsupported')) {
    return false;
  }
  if (res.statusCode >= 200 && res.statusCode < 400) {
    return true;
  }
  return null;
}

/// Lightweight zero-captcha Google CN/HK drift check (`searchdomaincheck`).
/// Returns `true` when Google routes this exit to `.cn` or `hkredirect`.
bool evaluateGoogleSearchDomainDrift(HttpProbeResult res) {
  if (!res.ok || res.statusCode != 200) return false;
  final lower = res.body.trim().toLowerCase();
  return lower.contains('google.cn') ||
      lower.contains('hkredirect') ||
      lower.endsWith('.com.hk');
}

({String? region, bool sorryTriggered}) evaluateYoutubeRegionFallback(
  HttpProbeResult res,
) {
  if (!res.ok) {
    return (region: null, sorryTriggered: false);
  }
  final lowerUrl = res.url.toLowerCase();
  final lowerBody = res.body.toLowerCase();
  final sorry = lowerUrl.contains('/sorry/') || lowerBody.contains('/sorry/');
  for (final pattern in _youtubeRegionPatterns) {
    final match = pattern.firstMatch(res.body);
    if (match != null) {
      final code = normalizeIsoRegion(match.group(1));
      if (code != null) {
        return (region: code, sorryTriggered: sorry);
      }
    }
  }
  return (region: null, sorryTriggered: sorry);
}

Future<HttpProbeResult> _safeHttpProbe(
  CoreController core,
  HttpProbeParams params,
) {
  return core
      .httpProbe(params)
      .catchError((Object _) => const HttpProbeResult(error: 'failed'));
}

Future<AntigravityEval> _probeAntigravityWithFallback(
  CoreController core,
  String proxyName, {
  int? previewProfileId,
  required int timeoutMs,
  int warmSamples = 1,
  int warmSampleGapMs = 0,
}) async {
  final primaryRaw = await _safeHttpProbe(
    core,
    HttpProbeParams(
      proxyName: proxyName,
      url: antigravityProbeUrl,
      timeout: timeoutMs,
      maxBody: 2048,
      noRedirect: true,
      preferHttp2: true,
      previewProfileId: previewProfileId,
      warmSamples: warmSamples,
      warmSampleGapMs: warmSampleGapMs,
    ),
  );
  final primary = evaluateAntigravityProbe(primaryRaw);
  // Only fall back to legacy root endpoint if daily endpoint returned 405
  // (method mismatch) so explicit blocks/403/429/timeouts are never masked.
  if (!primary.available && primaryRaw.statusCode == 405) {
    final fallbackRaw = await _safeHttpProbe(
      core,
      HttpProbeParams(
        proxyName: proxyName,
        url: antigravityFallbackProbeUrl,
        timeout: timeoutMs,
        maxBody: 2048,
        noRedirect: true,
        preferHttp2: true,
        previewProfileId: previewProfileId,
        warmSamples: warmSamples,
        warmSampleGapMs: warmSampleGapMs,
      ),
    );
    return evaluateAntigravityProbe(fallbackRaw);
  }
  return primary;
}

Future<AiFastProbeResult> runAiFastStage(
  CoreController core,
  String proxyName, {
  int? previewProfileId,
  Duration timeout = aiFastProbeTimeout,
  int cutoffMs = aiFastCutoffMs,
  int warmSamples = 1,
}) async {
  final timeoutMs = timeout.inMilliseconds;
  final (ag, traceRaw) = await (
    _probeAntigravityWithFallback(
      core,
      proxyName,
      previewProfileId: previewProfileId,
      timeoutMs: timeoutMs,
      warmSamples: warmSamples,
    ),
    _safeHttpProbe(
      core,
      HttpProbeParams(
        proxyName: proxyName,
        url: openAiTraceProbeUrl,
        timeout: timeoutMs,
        maxBody: 4096,
        useUtls: true,
        previewProfileId: previewProfileId,
        warmSamples: warmSamples,
      ),
    ),
  ).wait;

  final trace = evaluateOpenAiTraceProbe(traceRaw);
  final agFastPass =
      ag.available && ag.delayMs != null && ag.delayMs! <= cutoffMs;
  final cxFastPass =
      trace.regionAllowed &&
      trace.delayMs != null &&
      trace.delayMs! <= cutoffMs;

  return AiFastProbeResult(
    agAvailable: ag.available,
    agDelayMs: ag.delayMs,
    agSorryTriggered: ag.sorryTriggered,
    agStatus: ag.status,
    agH2Ok: ag.h2Ok,
    agHandshakeMs: ag.handshakeMs,
    agSamples: ag.samples,
    agSampleAttempts: ag.sampleAttempts,
    cxTraceOk: trace.ok,
    cxTraceRegionAllowed: trace.regionAllowed,
    cxRegion: trace.region,
    cxExitIp: trace.exitIp,
    cxTraceDelayMs: trace.delayMs,
    cxWarp: trace.isWarp,
    passedFastFunnel: agFastPass || cxFastPass,
  );
}

/// Runs the heavy Google web + region fallback probe once per unique exit IP.
Future<SharedExitIpGoogleVerdict> runSharedGoogleWebVerdict(
  CoreController core,
  String proxyName, {
  int? previewProfileId,
  Duration timeout = aiVerifyProbeTimeout,
  int warmSamples = 1,
}) async {
  final timeoutMs = timeout.inMilliseconds;
  final (geminiRaw, driftRaw) = await (
    _safeHttpProbe(
      core,
      HttpProbeParams(
        proxyName: proxyName,
        url: geminiProbeUrl,
        headers: geminiProbeHeaders,
        timeout: timeoutMs,
        maxBody: aiGeminiScanMaxBody,
        noRedirect: false,
        useUtls: true,
        scanMarker: aiGeminiRegionMarker,
        previewProfileId: previewProfileId,
        preWarm: warmSamples > 0,
      ),
    ),
    _safeHttpProbe(
      core,
      HttpProbeParams(
        proxyName: proxyName,
        url: googleSearchDomainCheckUrl,
        timeout: aiFallbackRegionTimeout.inMilliseconds,
        maxBody: 256,
        noRedirect: true,
        previewProfileId: previewProfileId,
      ),
    ),
  ).wait;

  final gm = evaluateGeminiProbe(geminiRaw);
  var resolvedRegion = gm.region;
  var fallbackSorry = false;
  var notebookUnsupported = false;

  if (resolvedRegion == null && !gm.sorryTriggered && gm.available) {
    final (policiesRaw, nbRaw) = await (
      _safeHttpProbe(
        core,
        HttpProbeParams(
          proxyName: proxyName,
          url: googlePoliciesRegionUrl,
          timeout: aiFallbackRegionTimeout.inMilliseconds,
          maxBody: aiPoliciesScanMaxBody,
          noRedirect: false,
          previewProfileId: previewProfileId,
        ),
      ),
      _safeHttpProbe(
        core,
        HttpProbeParams(
          proxyName: proxyName,
          url: notebookLmProbeUrl,
          method: 'HEAD',
          timeout: aiFallbackRegionTimeout.inMilliseconds,
          noRedirect: true,
          previewProfileId: previewProfileId,
        ),
      ),
    ).wait;

    resolvedRegion = evaluateGooglePoliciesRegion(policiesRaw);
    if (evaluateNotebookLmRegionAllowed(nbRaw) == false) {
      notebookUnsupported = true;
    }
    if (resolvedRegion == null) {
      final ytRaw = await _safeHttpProbe(
        core,
        HttpProbeParams(
          proxyName: proxyName,
          url: youtubeRegionFallbackUrl,
          timeout: aiFallbackRegionTimeout.inMilliseconds,
          maxBody: aiYoutubeScanMaxBody,
          noRedirect: false,
          scanMarker: aiYoutubeRegionMarker,
          previewProfileId: previewProfileId,
        ),
      );
      final yt = evaluateYoutubeRegionFallback(ytRaw);
      resolvedRegion = yt.region;
      fallbackSorry = yt.sorryTriggered;
    }
  }

  final sorryTriggered = gm.sorryTriggered || fallbackSorry;
  final googleRestricted =
      (resolvedRegion != null &&
          googleRestrictedRegions.contains(resolvedRegion)) ||
      notebookUnsupported;
  final stackSplit =
      !googleRestricted && evaluateGoogleSearchDomainDrift(driftRaw);
  final webAvailable = gm.available && !googleRestricted && !sorryTriggered;
  final gmStatus = webAvailable
      ? AiGatewayStatus.available
      : (sorryTriggered
            ? AiGatewayStatus.wafBlocked
            : (googleRestricted ? AiGatewayStatus.regionBlocked : gm.status));

  return SharedExitIpGoogleVerdict(
    gmWebAvailable: webAvailable,
    gmWebDelayMs: gm.delayMs,
    gmRegion: resolvedRegion,
    sorryTriggered: sorryTriggered,
    googleStackSplit: stackSplit,
    gmStatus: gmStatus,
    googleReachable: webAvailable || geminiRaw.ok,
  );
}

Future<AiVerifyProbeResult> runAiVerifyStage(
  CoreController core,
  String proxyName,
  AiFastProbeResult fast, {
  int? previewProfileId,
  Duration timeout = aiVerifyProbeTimeout,
  bool keepAlive = false,
  int warmSamples = 1,
  Future<SharedExitIpGoogleVerdict> Function()? sharedGoogleVerdictLoader,
}) async {
  final timeoutMs = timeout.inMilliseconds;
  final (googleVerdict, gmApiRaw, modelsRaw, iosRaw) = await (
    sharedGoogleVerdictLoader != null
        ? sharedGoogleVerdictLoader()
        : runSharedGoogleWebVerdict(
            core,
            proxyName,
            previewProfileId: previewProfileId,
            timeout: timeout,
            warmSamples: warmSamples,
          ),
    _safeHttpProbe(
      core,
      HttpProbeParams(
        proxyName: proxyName,
        url: geminiApiProbeUrl,
        timeout: timeoutMs,
        maxBody: 2048,
        noRedirect: true,
        preferHttp2: true,
        previewProfileId: previewProfileId,
        warmSamples: warmSamples,
      ),
    ),
    _safeHttpProbe(
      core,
      HttpProbeParams(
        proxyName: proxyName,
        url: openAiModelsProbeUrl,
        timeout: timeoutMs,
        maxBody: 2048,
        noRedirect: true,
        previewProfileId: previewProfileId,
        warmSamples: warmSamples,
      ),
    ),
    _safeHttpProbe(
      core,
      HttpProbeParams(
        proxyName: proxyName,
        url: openAiIosStatusProbeUrl,
        timeout: timeoutMs,
        maxBody: 4096,
        noRedirect: true,
        useUtls: true,
        previewProfileId: previewProfileId,
        warmSamples: warmSamples,
      ),
    ),
  ).wait;

  final gmApi = evaluateGeminiApiProbe(gmApiRaw);
  final models = evaluateOpenAiModelsProbe(modelsRaw);
  final ios = evaluateOpenAiIosStatusProbe(iosRaw);

  final resolvedGoogleRegion = googleVerdict.gmRegion;
  final sorryTriggered =
      fast.agSorryTriggered ||
      googleVerdict.sorryTriggered ||
      gmApi.status == AiGatewayStatus.wafBlocked;
  final googleRestricted =
      (resolvedGoogleRegion != null &&
          googleRestrictedRegions.contains(resolvedGoogleRegion)) ||
      gmApi.status == AiGatewayStatus.regionBlocked;

  // Reject Gemini if either the web region check OR the direct API gate
  // explicitly blocks this exit (inconclusive API error keeps web decision).
  final gmApiHardBlocked = gmApi.apiOk == false;
  final finalGmAvailable =
      googleVerdict.gmWebAvailable &&
      !gmApiHardBlocked &&
      !googleRestricted &&
      !sorryTriggered;
  final finalAgAvailable =
      fast.agAvailable && !googleRestricted && !sorryTriggered;

  final AiGatewayStatus finalAgStatus;
  if (finalAgAvailable) {
    finalAgStatus = AiGatewayStatus.available;
  } else if (sorryTriggered) {
    finalAgStatus = AiGatewayStatus.wafBlocked;
  } else if (googleRestricted) {
    finalAgStatus = AiGatewayStatus.regionBlocked;
  } else {
    finalAgStatus = fast.agStatus;
  }

  final AiGatewayStatus finalGmStatus;
  if (finalGmAvailable) {
    finalGmStatus = AiGatewayStatus.available;
  } else if (gmApiHardBlocked) {
    finalGmStatus = gmApi.status;
  } else if (sorryTriggered) {
    finalGmStatus = AiGatewayStatus.wafBlocked;
  } else if (googleRestricted) {
    finalGmStatus = AiGatewayStatus.regionBlocked;
  } else {
    finalGmStatus = googleVerdict.gmStatus;
  }

  // Prefer the lightweight direct Gemini API RTT when available; fall back to
  // the pre-warmed web RTT (or blend when both exist).
  final int? gmDelayMs;
  if (!finalGmAvailable) {
    gmDelayMs = null;
  } else if (gmApi.delayMs != null && googleVerdict.gmWebDelayMs != null) {
    gmDelayMs = (gmApi.delayMs! * 0.65 + googleVerdict.gmWebDelayMs! * 0.35)
        .round();
  } else {
    gmDelayMs = gmApi.delayMs ?? googleVerdict.gmWebDelayMs;
  }

  // Stage 2 origin RTT only (never use Stage 1 cdn-cgi/trace edge delay).
  final bool cxAvailable;
  if (keepAlive) {
    final explicitlyRestricted = fast.cxTraceOk && !fast.cxTraceRegionAllowed;
    cxAvailable =
        !explicitlyRestricted &&
        (models.available || (fast.cxTraceRegionAllowed && ios.available));
  } else {
    cxAvailable =
        fast.cxTraceRegionAllowed && models.available && ios.available;
  }

  final AiGatewayStatus finalCxStatus;
  if (cxAvailable) {
    finalCxStatus = fast.cxWarp
        ? AiGatewayStatus.degraded
        : AiGatewayStatus.available;
  } else if ((fast.cxTraceOk && !fast.cxTraceRegionAllowed) ||
      models.status == AiGatewayStatus.regionBlocked ||
      ios.status == AiGatewayStatus.regionBlocked) {
    finalCxStatus = AiGatewayStatus.regionBlocked;
  } else if (models.status == AiGatewayStatus.rateLimited ||
      ios.status == AiGatewayStatus.rateLimited) {
    finalCxStatus = AiGatewayStatus.rateLimited;
  } else if (models.status == AiGatewayStatus.wafBlocked ||
      ios.status == AiGatewayStatus.wafBlocked) {
    finalCxStatus = AiGatewayStatus.wafBlocked;
  } else {
    finalCxStatus = AiGatewayStatus.unknown;
  }

  final int? cxDelayMs;
  if (models.delayMs != null && ios.delayMs != null) {
    cxDelayMs = ((models.delayMs! + ios.delayMs!) / 2).round();
  } else if (cxAvailable) {
    cxDelayMs = models.delayMs ?? ios.delayMs;
  } else {
    cxDelayMs = null;
  }

  final cxSamples = <int>[...models.samples, ...ios.samples];
  final cxAttempts = models.sampleAttempts + ios.sampleAttempts;

  return AiVerifyProbeResult(
    agAvailable: finalAgAvailable,
    agDelayMs: finalAgAvailable ? fast.agDelayMs : null,
    agStatus: finalAgStatus,
    agHandshakeMs: fast.agHandshakeMs,
    agH2Ok: fast.agH2Ok,
    agSamples: fast.agSamples,
    agSampleAttempts: fast.agSampleAttempts,
    gmAvailable: finalGmAvailable,
    gmDelayMs: gmDelayMs,
    gmRegion: resolvedGoogleRegion,
    gmStatus: finalGmStatus,
    gmApiOk: gmApi.apiOk,
    gmSamples: gmApi.samples.isNotEmpty ? gmApi.samples : [?gmDelayMs],
    gmSampleAttempts: gmApi.samples.isNotEmpty ? gmApi.sampleAttempts : 1,
    googleStackSplit: googleVerdict.googleStackSplit,
    cxAvailable: cxAvailable,
    cxDelayMs: cxDelayMs,
    cxRegion: fast.cxRegion,
    cxExitIp: fast.cxExitIp,
    cxStatus: finalCxStatus,
    cxWarp: fast.cxWarp,
    cxSamples: cxSamples,
    cxSampleAttempts: cxAttempts,
    googleSearchBlocked: sorryTriggered,
    googleReachable:
        finalAgAvailable ||
        finalGmAvailable ||
        googleVerdict.googleReachable ||
        gmApiRaw.ok,
  );
}

/// Returns `true` when a Stage-1 miss looks like a transient burst or
/// borderline slow response rather than a hard block or dead node.
bool shouldRetryAiFastStage(
  AiFastProbeResult fast, {
  int borderlineMaxMs = aiFastBorderlineMaxMs,
  bool hadGoodHistory = false,
}) {
  if (fast.passedFastFunnel || fast.agSorryTriggered) {
    return false;
  }
  final agBorderline =
      fast.agAvailable &&
      fast.agDelayMs != null &&
      fast.agDelayMs! <= borderlineMaxMs;
  final cxBorderline =
      fast.cxTraceRegionAllowed &&
      fast.cxTraceDelayMs != null &&
      fast.cxTraceDelayMs! <= borderlineMaxMs;
  if (agBorderline || cxBorderline) {
    return true;
  }
  if (fast.cxTraceOk && !fast.cxTraceRegionAllowed) {
    return false;
  }
  return hadGoodHistory;
}

/// Combines the initial Stage-1 attempt with a borderline rescue retry.
AiFastProbeResult mergeAiFastRetryResult(
  AiFastProbeResult first,
  AiFastProbeResult retry,
) {
  if (retry.passedFastFunnel || retry.agSorryTriggered) {
    return retry;
  }
  int? betterDelay(int? a, int? b) {
    if (a != null && b != null) return min(a, b);
    return b ?? a;
  }

  final agAvailable = first.agAvailable || retry.agAvailable;
  final cxTraceOk = first.cxTraceOk || retry.cxTraceOk;
  final cxTraceRegionAllowed = retry.cxTraceOk
      ? retry.cxTraceRegionAllowed
      : first.cxTraceRegionAllowed;

  return AiFastProbeResult(
    agAvailable: agAvailable,
    agDelayMs: agAvailable
        ? betterDelay(first.agDelayMs, retry.agDelayMs)
        : null,
    agSorryTriggered: first.agSorryTriggered || retry.agSorryTriggered,
    agStatus: agAvailable ? AiGatewayStatus.available : retry.agStatus,
    agH2Ok: retry.agH2Ok ?? first.agH2Ok,
    agHandshakeMs: retry.agHandshakeMs ?? first.agHandshakeMs,
    agSamples: [...first.agSamples, ...retry.agSamples],
    agSampleAttempts: first.agSampleAttempts + retry.agSampleAttempts,
    cxTraceOk: cxTraceOk,
    cxTraceRegionAllowed: cxTraceRegionAllowed,
    cxRegion: retry.cxRegion ?? first.cxRegion,
    cxExitIp: retry.cxExitIp ?? first.cxExitIp,
    cxTraceDelayMs: cxTraceOk
        ? betterDelay(first.cxTraceDelayMs, retry.cxTraceDelayMs)
        : null,
    cxWarp: retry.cxTraceOk ? retry.cxWarp : first.cxWarp,
    passedFastFunnel: false,
  );
}

/// Computes median, P95 tail latency, jitter (standard deviation), and probe
/// packet loss percentage across collected latency samples.
LatencyStabilityStats aggregateLatencyStats(
  Iterable<int> samples, {
  int? totalAttempts,
}) {
  final valid = [
    for (final ms in samples)
      if (ms > 0) ms,
  ]..sort();
  final attempts = totalAttempts != null && totalAttempts > 0
      ? max(totalAttempts, valid.length)
      : valid.length;
  final int? lossPct = attempts > 0
      ? (((attempts - valid.length) * 100) / attempts).round().clamp(0, 100)
      : null;
  if (valid.isEmpty) {
    return LatencyStabilityStats(lossPct: lossPct, sampleCount: 0);
  }
  final mid = valid.length ~/ 2;
  final median = valid.length.isOdd
      ? valid[mid]
      : ((valid[mid - 1] + valid[mid]) / 2).round();
  final p95Index = ((valid.length - 1) * 0.95).ceil().clamp(
    0,
    valid.length - 1,
  );
  final p95 = valid[p95Index];

  int? jitter;
  if (valid.length >= 2) {
    final mean = valid.reduce((a, b) => a + b) / valid.length;
    var variance = 0.0;
    for (final ms in valid) {
      final diff = ms - mean;
      variance += diff * diff;
    }
    jitter = sqrt(variance / valid.length).round();
  }

  return LatencyStabilityStats(
    medianMs: median,
    p95Ms: p95,
    jitterMs: jitter,
    lossPct: lossPct,
    sampleCount: valid.length,
  );
}

/// Aggregates multiple latency samples using a robust median (odd counts) or
/// middle-two mean (even counts) so a single spike or fluke cannot skew order.
int? aggregateLatencySamples(Iterable<int> samples) {
  return aggregateLatencyStats(samples).medianMs;
}

/// Selects up to [maxCount] usable nodes for multi-round stability calibration,
/// round-robin across AG, GM, and CX leaderboards first so a single spiked
/// gateway cannot hide a node that is fast on another service.
List<ProxyPurity> selectAiCalibrationCandidates(
  Iterable<ProxyPurity> results, {
  AiGatewayProbeTarget? target,
  int maxCount = aiCalibrationTopLimit,
  int perGatewayQuota = aiCalibrationPerGatewayQuota,
}) {
  if (maxCount <= 0) {
    return const [];
  }
  if (target != null) {
    final ranked = switch (target) {
      AiGatewayProbeTarget.antigravity =>
        [
          for (final item in results)
            if (item.isAgUsable && item.agEffectiveMs != null) item,
        ]..sort((a, b) {
          final cmp = a.agEffectiveMs!.compareTo(b.agEffectiveMs!);
          return cmp != 0 ? cmp : a.proxyName.compareTo(b.proxyName);
        }),
      AiGatewayProbeTarget.gemini =>
        [
          for (final item in results)
            if (item.isGmUsable && item.gmEffectiveMs != null) item,
        ]..sort((a, b) {
          final cmp = a.gmEffectiveMs!.compareTo(b.gmEffectiveMs!);
          return cmp != 0 ? cmp : a.proxyName.compareTo(b.proxyName);
        }),
      AiGatewayProbeTarget.codex || AiGatewayProbeTarget.openAiExitIp =>
        [
          for (final item in results)
            if (item.isCxUsable && item.cxEffectiveMs != null) item,
        ]..sort((a, b) {
          final cmp = a.cxEffectiveMs!.compareTo(b.cxEffectiveMs!);
          return cmp != 0 ? cmp : a.proxyName.compareTo(b.proxyName);
        }),
    };
    return ranked.length <= maxCount ? ranked : ranked.sublist(0, maxCount);
  }
  final usable = [
    for (final item in results)
      if (item.isAgUsable || item.isGmUsable || item.isCxUsable) item,
  ];
  if (usable.length <= maxCount) {
    return usable;
  }

  List<ProxyPurity> rankedBy(
    bool Function(ProxyPurity) eligible,
    num Function(ProxyPurity) metric,
  ) {
    return usable.where(eligible).toList()..sort((a, b) {
      final cmp = metric(a).compareTo(metric(b));
      return cmp != 0 ? cmp : a.proxyName.compareTo(b.proxyName);
    });
  }

  final leaderboards = [
    rankedBy((e) => e.agEffectiveMs != null, (e) => e.agEffectiveMs!),
    rankedBy((e) => e.gmEffectiveMs != null, (e) => e.gmEffectiveMs!),
    rankedBy((e) => e.cxEffectiveMs != null, (e) => e.cxEffectiveMs!),
  ];
  final cursors = List<int>.filled(leaderboards.length, 0);
  final pickedPerBoard = List<int>.filled(leaderboards.length, 0);
  final selectedNames = <String>{};
  final selected = <ProxyPurity>[];

  while (selected.length < maxCount) {
    var progressed = false;
    for (
      var i = 0;
      i < leaderboards.length && selected.length < maxCount;
      i++
    ) {
      final board = leaderboards[i];
      if (pickedPerBoard[i] >= perGatewayQuota) {
        continue;
      }
      while (cursors[i] < board.length) {
        final candidate = board[cursors[i]++];
        if (selectedNames.add(candidate.proxyName)) {
          selected.add(candidate);
          pickedPerBoard[i]++;
          progressed = true;
          break;
        }
      }
    }
    if (!progressed) {
      break;
    }
  }

  if (selected.length < maxCount) {
    final fallback = usable.toList()
      ..sort((a, b) {
        final tierA = a.aiTier == AiTier.s ? 0 : 1;
        final tierB = b.aiTier == AiTier.s ? 0 : 1;
        if (tierA != tierB) return tierA.compareTo(tierB);
        final msA = a.compositeAiMs ?? double.infinity;
        final msB = b.compositeAiMs ?? double.infinity;
        final byMs = msA.compareTo(msB);
        return byMs != 0 ? byMs : a.proxyName.compareTo(b.proxyName);
      });
    for (final candidate in fallback) {
      if (selected.length >= maxCount) {
        break;
      }
      if (selectedNames.add(candidate.proxyName)) {
        selected.add(candidate);
      }
    }
  }

  return selected;
}

String _serverClusterKey(String proxyName) {
  final trimmed = proxyName.trim();
  if (trimmed.isEmpty) return '';
  final stripped = trimmed.replaceAll(RegExp(r'[\d\s\-_#|.]+$'), '').trim();
  if (stripped.isEmpty) return trimmed.toLowerCase();
  final token = stripped.split(RegExp(r'[\s\-_|/]+')).first;
  return token.toLowerCase();
}

/// Spreads nodes sharing the same regional/provider prefix round-robin so
/// concurrent batch probes do not hammer one airport relay simultaneously.
List<String> interleaveAiProbeCluster(List<String> names) {
  if (names.length <= 2) return names;
  final groups = <String, List<String>>{};
  final order = <String>[];
  for (final name in names) {
    final key = _serverClusterKey(name);
    final bucket = groups[key];
    if (bucket == null) {
      order.add(key);
      groups[key] = [name];
    } else {
      bucket.add(name);
    }
  }
  if (order.length <= 1 || order.length == names.length) {
    return names;
  }
  final result = <String>[];
  final cursors = List<int>.filled(order.length, 0);
  while (result.length < names.length) {
    for (var i = 0; i < order.length; i++) {
      final list = groups[order[i]]!;
      if (cursors[i] < list.length) {
        result.add(list[cursors[i]++]);
      }
    }
  }
  return result;
}

/// Orders batch targets so active, previously AI-usable, and low-base-delay
/// nodes run first while known-timeout/unavailable nodes run last, reducing
/// early slot contention without skipping any target. Unmeasured tied nodes are
/// interleaved by prefix to avoid hammering one airport relay at once.
List<String> orderAiProbeTargets(
  List<String> targets, {
  Map<String, ProxyPurity> purityMap = const {},
  Map<String, int?> baseDelayMap = const {},
  String? selectedProxyName,
  AiGatewayProbeTarget? target,
}) {
  if (targets.length <= 1) {
    return List<String>.of(targets);
  }
  final indexed =
      <({String name, int index, int bucket, double primary, int secondary})>[];
  for (var i = 0; i < targets.length; i++) {
    final name = targets[i];
    final purity = purityMap[name];
    final baseDelay = baseDelayMap[name];
    final isSelected = selectedProxyName != null && name == selectedProxyName;
    final hasUsableAi = switch (target) {
      AiGatewayProbeTarget.antigravity => purity?.isAgUsable ?? false,
      AiGatewayProbeTarget.gemini => purity?.isGmUsable ?? false,
      AiGatewayProbeTarget.codex ||
      AiGatewayProbeTarget.openAiExitIp => purity?.isCxUsable ?? false,
      null =>
        purity != null &&
            (purity.isAgUsable || purity.isGmUsable || purity.isCxUsable),
    };
    final isKnownDead =
        (baseDelay != null && baseDelay < 0) || purity?.error == 'timeout';

    final int bucket;
    final double primary;
    final int secondary;

    if (isSelected) {
      bucket = 0;
      primary = 0;
      secondary = 0;
    } else if (hasUsableAi) {
      bucket = 1;
      primary = switch (target) {
        AiGatewayProbeTarget.antigravity =>
          purity!.agEffectiveMs ?? double.infinity,
        AiGatewayProbeTarget.gemini => purity!.gmEffectiveMs ?? double.infinity,
        AiGatewayProbeTarget.codex || AiGatewayProbeTarget.openAiExitIp =>
          purity!.cxEffectiveMs ?? double.infinity,
        null => purity!.compositeAiMs ?? double.infinity,
      };
      secondary = target != null ? 0 : (purity.aiTier == AiTier.s ? 0 : 1);
    } else if ((purity == null || !purity.hasAiProbeData) &&
        baseDelay != null &&
        baseDelay > 0) {
      bucket = 2;
      primary = baseDelay.toDouble();
      secondary = 0;
    } else if (!isKnownDead && (purity == null || !purity.hasAiProbeData)) {
      bucket = 3;
      primary = 0;
      secondary = 0;
    } else if (!isKnownDead) {
      bucket = 4;
      primary = (purity?.agDelayMs ?? (1 << 30)).toDouble();
      secondary = purity?.isSlowFiltered == true ? 0 : 1;
    } else {
      bucket = 5;
      primary = 0;
      secondary = 0;
    }

    indexed.add((
      name: name,
      index: i,
      bucket: bucket,
      primary: primary,
      secondary: secondary,
    ));
  }

  indexed.sort((a, b) {
    final byBucket = a.bucket.compareTo(b.bucket);
    if (byBucket != 0) return byBucket;
    final bySecondary = a.secondary.compareTo(b.secondary);
    if (bySecondary != 0) return bySecondary;
    final byPrimary = a.primary.compareTo(b.primary);
    if (byPrimary != 0) return byPrimary;
    return a.index.compareTo(b.index);
  });

  // Interleave unprobed/dead tied buckets (3 and 5) across regional prefixes so
  // concurrent workers spread across relays without disturbing sorted delays.
  final ordered = <String>[];
  var cursor = 0;
  while (cursor < indexed.length) {
    final bucket = indexed[cursor].bucket;
    var end = cursor + 1;
    while (end < indexed.length && indexed[end].bucket == bucket) {
      end++;
    }
    final slice = [for (var i = cursor; i < end; i++) indexed[i].name];
    if (bucket == 3 || bucket == 5) {
      ordered.addAll(interleaveAiProbeCluster(slice));
    } else {
      ordered.addAll(slice);
    }
    cursor = end;
  }

  return ordered;
}

@immutable
class AiCalibrationSample {
  const AiCalibrationSample({
    this.agDelayMs,
    this.agSorryTriggered = false,
    this.agSamples = const [],
    this.agAttempts = 0,
    this.agH2Ok,
    this.gmDelayMs,
    this.gmSorryTriggered = false,
    this.gmSamples = const [],
    this.gmAttempts = 0,
    this.gmApiOk,
    this.cxDelayMs,
    this.cxSamples = const [],
    this.cxAttempts = 0,
    this.cxWsOk,
  });

  final int? agDelayMs;
  final bool agSorryTriggered;
  final List<int> agSamples;
  final int agAttempts;
  final bool? agH2Ok;
  final int? gmDelayMs;
  final bool gmSorryTriggered;
  final List<int> gmSamples;
  final int gmAttempts;
  final bool? gmApiOk;
  final int? cxDelayMs;
  final List<int> cxSamples;
  final int cxAttempts;
  final bool? cxWsOk;
}

/// Runs one lightweight warm-connection stability calibration round for the
/// gateways that already passed Stage 2 on [proxyName], returning full sample
/// arrays and attempt counts for jitter / P95 / loss analysis.
Future<AiCalibrationSample> runAiCalibrationRound(
  CoreController core,
  String proxyName, {
  required bool probeAg,
  required bool probeGm,
  required bool probeCx,
  bool preferGeminiApi = true,
  bool checkCodexWs = false,
  int? previewProfileId,
  Duration timeout = aiCalibrationTimeout,
  int warmSamples = aiCalibrationWarmSamples,
  int warmSampleGapMs = aiCalibrationWarmSampleGapMs,
}) async {
  final timeoutMs = timeout.inMilliseconds;
  final agFuture = probeAg
      ? _probeAntigravityWithFallback(
          core,
          proxyName,
          previewProfileId: previewProfileId,
          timeoutMs: timeoutMs,
          warmSamples: warmSamples,
          warmSampleGapMs: warmSampleGapMs,
        )
      : Future<AntigravityEval?>.value(null);
  final gmApiFuture = probeGm && preferGeminiApi
      ? _safeHttpProbe(
          core,
          HttpProbeParams(
            proxyName: proxyName,
            url: geminiApiProbeUrl,
            timeout: timeoutMs,
            maxBody: 2048,
            noRedirect: true,
            preferHttp2: true,
            previewProfileId: previewProfileId,
            warmSamples: warmSamples,
            warmSampleGapMs: warmSampleGapMs,
          ),
        )
      : Future<HttpProbeResult?>.value(null);
  final gmWebFuture = probeGm && !preferGeminiApi
      ? _safeHttpProbe(
          core,
          HttpProbeParams(
            proxyName: proxyName,
            url: geminiProbeUrl,
            headers: geminiProbeHeaders,
            timeout: timeoutMs,
            maxBody: 0,
            noRedirect: false,
            useUtls: true,
            previewProfileId: previewProfileId,
            preWarm: warmSamples > 0,
          ),
        )
      : Future<HttpProbeResult?>.value(null);
  final modelsFuture = probeCx
      ? _safeHttpProbe(
          core,
          HttpProbeParams(
            proxyName: proxyName,
            url: openAiModelsProbeUrl,
            timeout: timeoutMs,
            maxBody: 2048,
            noRedirect: true,
            previewProfileId: previewProfileId,
            warmSamples: warmSamples,
            warmSampleGapMs: warmSampleGapMs,
          ),
        )
      : Future<HttpProbeResult?>.value(null);
  final iosFuture = probeCx
      ? _safeHttpProbe(
          core,
          HttpProbeParams(
            proxyName: proxyName,
            url: openAiIosStatusProbeUrl,
            timeout: timeoutMs,
            maxBody: 4096,
            noRedirect: true,
            useUtls: true,
            previewProfileId: previewProfileId,
            warmSamples: warmSamples,
            warmSampleGapMs: warmSampleGapMs,
          ),
        )
      : Future<HttpProbeResult?>.value(null);
  final wsFuture = probeCx && checkCodexWs
      ? _safeHttpProbe(
          core,
          HttpProbeParams(
            proxyName: proxyName,
            url: codexWsProbeUrl,
            timeout: timeoutMs,
            maxBody: 2048,
            useUtls: true,
            checkWebSocket: true,
            previewProfileId: previewProfileId,
          ),
        )
      : Future<HttpProbeResult?>.value(null);

  final (ag, gmApiRaw, gmWebRaw, modelsRaw, iosRaw, wsRaw) = await (
    agFuture,
    gmApiFuture,
    gmWebFuture,
    modelsFuture,
    iosFuture,
    wsFuture,
  ).wait;

  final gmApi = gmApiRaw != null ? evaluateGeminiApiProbe(gmApiRaw) : null;
  // If direct API probe was inconclusive in mock/network edge cases, fall back
  // to lightweight web check so calibration still gathers a Gemini sample.
  GeminiEval? gmWeb = gmWebRaw != null ? evaluateGeminiProbe(gmWebRaw) : null;
  if (probeGm &&
      preferGeminiApi &&
      gmApi != null &&
      gmApi.apiOk == null &&
      gmWeb == null) {
    final fallbackRaw = await _safeHttpProbe(
      core,
      HttpProbeParams(
        proxyName: proxyName,
        url: geminiProbeUrl,
        headers: geminiProbeHeaders,
        timeout: timeoutMs,
        maxBody: 0,
        noRedirect: false,
        useUtls: true,
        previewProfileId: previewProfileId,
        preWarm: warmSamples > 0,
      ),
    );
    gmWeb = evaluateGeminiProbe(fallbackRaw);
  }

  final models = modelsRaw != null
      ? evaluateOpenAiModelsProbe(modelsRaw)
      : null;
  final ios = iosRaw != null ? evaluateOpenAiIosStatusProbe(iosRaw) : null;
  final ws = wsRaw != null ? evaluateCodexWebSocketProbe(wsRaw) : null;

  int? cxDelayMs;
  if (models?.delayMs != null && ios?.delayMs != null) {
    cxDelayMs = ((models!.delayMs! + ios!.delayMs!) / 2).round();
  } else {
    cxDelayMs = models?.delayMs ?? ios?.delayMs;
  }

  final gmDelayMs = gmApi?.apiOk == true
      ? gmApi?.delayMs
      : (gmWeb?.available == true ? gmWeb?.delayMs : null);
  final gmSamples = gmApi?.apiOk == true ? gmApi!.samples : [?gmDelayMs];
  final gmAttempts = probeGm
      ? (gmApi?.apiOk == true
            ? max(1, gmApi!.sampleAttempts)
            : max(1, gmDelayMs != null ? 1 : 1))
      : 0;
  final gmSorry =
      (gmApi?.status == AiGatewayStatus.wafBlocked) ||
      (gmWeb?.sorryTriggered ?? false);

  final cxSamples = <int>[
    if (models != null) ...models.samples,
    if (ios != null) ...ios.samples,
  ];
  final cxAttempts = probeCx
      ? (models?.sampleAttempts ?? 0) + (ios?.sampleAttempts ?? 0)
      : 0;

  return AiCalibrationSample(
    agDelayMs: ag?.available == true ? ag?.delayMs : null,
    agSorryTriggered: ag?.sorryTriggered ?? false,
    agSamples: ag?.available == true ? ag!.samples : const [],
    agAttempts: probeAg ? max(1, ag?.sampleAttempts ?? 1) : 0,
    agH2Ok: ag?.h2Ok,
    gmDelayMs: gmDelayMs,
    gmSorryTriggered: gmSorry,
    gmSamples: gmSamples,
    gmAttempts: gmAttempts,
    gmApiOk: gmApi?.apiOk,
    cxDelayMs: cxDelayMs,
    cxSamples: cxSamples,
    cxAttempts: cxAttempts,
    cxWsOk: ws?.wsOk,
  );
}

@immutable
class SingleGeminiProbeResult {
  const SingleGeminiProbeResult({
    required this.available,
    this.delayMs,
    this.region,
    this.sorryTriggered = false,
    this.reachable = false,
    this.status = AiGatewayStatus.unknown,
    this.apiOk,
    this.googleStackSplit = false,
    this.jitterMs,
    this.lossPct,
    this.samples = const [],
    this.sampleAttempts = 0,
  });

  final bool available;
  final int? delayMs;
  final String? region;
  final bool sorryTriggered;
  final bool reachable;
  final AiGatewayStatus status;
  final bool? apiOk;
  final bool googleStackSplit;
  final int? jitterMs;
  final int? lossPct;
  final List<int> samples;
  final int sampleAttempts;
}

@immutable
class SingleCodexProbeResult {
  const SingleCodexProbeResult({
    required this.available,
    this.delayMs,
    this.region,
    this.exitIp,
    this.status = AiGatewayStatus.unknown,
    this.isWarp = false,
    this.wsOk,
    this.jitterMs,
    this.lossPct,
    this.samples = const [],
    this.sampleAttempts = 0,
  });

  final bool available;
  final int? delayMs;
  final String? region;
  final String? exitIp;
  final AiGatewayStatus status;
  final bool isWarp;
  final bool? wsOk;
  final int? jitterMs;
  final int? lossPct;
  final List<int> samples;
  final int sampleAttempts;
}

Future<AntigravityEval> runSingleAntigravityProbe(
  CoreController core,
  String proxyName, {
  int? previewProfileId,
  Duration timeout = aiVerifyProbeTimeout,
  int warmSamples = 2,
}) {
  return _probeAntigravityWithFallback(
    core,
    proxyName,
    previewProfileId: previewProfileId,
    timeoutMs: timeout.inMilliseconds,
    warmSamples: warmSamples,
    warmSampleGapMs: aiCalibrationWarmSampleGapMs,
  );
}

Future<SingleGeminiProbeResult> runSingleGeminiProbe(
  CoreController core,
  String proxyName, {
  int? previewProfileId,
  Duration timeout = aiVerifyProbeTimeout,
  int warmSamples = 2,
}) async {
  final timeoutMs = timeout.inMilliseconds;
  final (verdict, gmApiRaw) = await (
    runSharedGoogleWebVerdict(
      core,
      proxyName,
      previewProfileId: previewProfileId,
      timeout: timeout,
      warmSamples: warmSamples,
    ),
    _safeHttpProbe(
      core,
      HttpProbeParams(
        proxyName: proxyName,
        url: geminiApiProbeUrl,
        timeout: timeoutMs,
        maxBody: 2048,
        noRedirect: true,
        preferHttp2: true,
        previewProfileId: previewProfileId,
        warmSamples: warmSamples,
        warmSampleGapMs: aiCalibrationWarmSampleGapMs,
      ),
    ),
  ).wait;

  final gmApi = evaluateGeminiApiProbe(gmApiRaw);
  final apiBlocked = gmApi.apiOk == false;
  final sorryTriggered =
      verdict.sorryTriggered || gmApi.status == AiGatewayStatus.wafBlocked;
  final googleRestricted =
      (verdict.gmRegion != null &&
          googleRestrictedRegions.contains(verdict.gmRegion)) ||
      gmApi.status == AiGatewayStatus.regionBlocked;
  final available =
      verdict.gmWebAvailable &&
      !apiBlocked &&
      !googleRestricted &&
      !sorryTriggered;

  final stats = aggregateLatencyStats(
    gmApi.samples,
    totalAttempts: gmApi.samples.isNotEmpty ? gmApi.sampleAttempts : null,
  );
  final int? delayMs;
  if (!available) {
    delayMs = null;
  } else if (gmApi.delayMs != null && verdict.gmWebDelayMs != null) {
    delayMs = (gmApi.delayMs! * 0.65 + verdict.gmWebDelayMs! * 0.35).round();
  } else {
    delayMs = gmApi.delayMs ?? verdict.gmWebDelayMs;
  }

  final AiGatewayStatus status;
  if (available) {
    status = verdict.googleStackSplit
        ? AiGatewayStatus.degraded
        : AiGatewayStatus.available;
  } else if (apiBlocked) {
    status = gmApi.status;
  } else if (sorryTriggered) {
    status = AiGatewayStatus.wafBlocked;
  } else if (googleRestricted) {
    status = AiGatewayStatus.regionBlocked;
  } else {
    status = verdict.gmStatus;
  }

  return SingleGeminiProbeResult(
    available: available,
    delayMs: delayMs,
    region: verdict.gmRegion,
    sorryTriggered: sorryTriggered,
    reachable: available || verdict.googleReachable || gmApiRaw.ok,
    status: status,
    apiOk: gmApi.apiOk,
    googleStackSplit: verdict.googleStackSplit,
    jitterMs: stats.jitterMs,
    lossPct: stats.lossPct,
  );
}

Future<SingleCodexProbeResult> runSingleCodexProbe(
  CoreController core,
  String proxyName, {
  int? previewProfileId,
  Duration timeout = aiVerifyProbeTimeout,
  int warmSamples = 2,
}) async {
  final timeoutMs = timeout.inMilliseconds;
  final (traceRaw, modelsRaw, iosRaw, wsRaw) = await (
    _safeHttpProbe(
      core,
      HttpProbeParams(
        proxyName: proxyName,
        url: openAiTraceProbeUrl,
        timeout: timeoutMs,
        maxBody: 4096,
        useUtls: true,
        previewProfileId: previewProfileId,
        warmSamples: 1,
      ),
    ),
    _safeHttpProbe(
      core,
      HttpProbeParams(
        proxyName: proxyName,
        url: openAiModelsProbeUrl,
        timeout: timeoutMs,
        maxBody: 2048,
        noRedirect: true,
        previewProfileId: previewProfileId,
        warmSamples: warmSamples,
        warmSampleGapMs: aiCalibrationWarmSampleGapMs,
      ),
    ),
    _safeHttpProbe(
      core,
      HttpProbeParams(
        proxyName: proxyName,
        url: openAiIosStatusProbeUrl,
        timeout: timeoutMs,
        maxBody: 4096,
        noRedirect: true,
        useUtls: true,
        previewProfileId: previewProfileId,
        warmSamples: warmSamples,
        warmSampleGapMs: aiCalibrationWarmSampleGapMs,
      ),
    ),
    _safeHttpProbe(
      core,
      HttpProbeParams(
        proxyName: proxyName,
        url: codexWsProbeUrl,
        timeout: timeoutMs,
        maxBody: 2048,
        useUtls: true,
        checkWebSocket: true,
        previewProfileId: previewProfileId,
      ),
    ),
  ).wait;
  final trace = evaluateOpenAiTraceProbe(traceRaw);
  final models = evaluateOpenAiModelsProbe(modelsRaw);
  final ios = evaluateOpenAiIosStatusProbe(iosRaw);
  final ws = evaluateCodexWebSocketProbe(wsRaw);
  final available = trace.regionAllowed && models.available && ios.available;
  final int? delayMs;
  if (!available) {
    delayMs = null;
  } else if (models.delayMs != null && ios.delayMs != null) {
    delayMs = ((models.delayMs! + ios.delayMs!) / 2).round();
  } else {
    delayMs = models.delayMs ?? ios.delayMs;
  }
  final stats = aggregateLatencyStats([
    ...models.samples,
    ...ios.samples,
  ], totalAttempts: models.sampleAttempts + ios.sampleAttempts);
  final AiGatewayStatus status;
  if (available) {
    status = (trace.isWarp || ws.wsOk == false)
        ? AiGatewayStatus.degraded
        : AiGatewayStatus.available;
  } else if ((trace.ok && !trace.regionAllowed) ||
      models.status == AiGatewayStatus.regionBlocked ||
      ios.status == AiGatewayStatus.regionBlocked) {
    status = AiGatewayStatus.regionBlocked;
  } else if (models.status == AiGatewayStatus.rateLimited ||
      ios.status == AiGatewayStatus.rateLimited) {
    status = AiGatewayStatus.rateLimited;
  } else if (models.status == AiGatewayStatus.wafBlocked ||
      ios.status == AiGatewayStatus.wafBlocked) {
    status = AiGatewayStatus.wafBlocked;
  } else {
    status = AiGatewayStatus.unknown;
  }
  return SingleCodexProbeResult(
    available: available,
    delayMs: delayMs,
    region: trace.region,
    exitIp: trace.exitIp,
    status: status,
    isWarp: trace.isWarp,
    wsOk: ws.wsOk,
    jitterMs: stats.jitterMs,
    lossPct: stats.lossPct,
  );
}

Future<OpenAiTraceEval> runSingleOpenAiExitIpProbe(
  CoreController core,
  String proxyName, {
  int? previewProfileId,
  Duration timeout = aiVerifyProbeTimeout,
  int warmSamples = 1,
}) async {
  final raw = await _safeHttpProbe(
    core,
    HttpProbeParams(
      proxyName: proxyName,
      url: openAiTraceProbeUrl,
      timeout: timeout.inMilliseconds,
      maxBody: 4096,
      useUtls: true,
      previewProfileId: previewProfileId,
      warmSamples: warmSamples,
    ),
  );
  return evaluateOpenAiTraceProbe(raw);
}

@immutable
class AntigravityFastProbeResult {
  const AntigravityFastProbeResult({
    required this.eval,
    required this.passedFastFunnel,
  });

  final AntigravityEval eval;
  final bool passedFastFunnel;
}

Future<AntigravityFastProbeResult> runAntigravityFastStage(
  CoreController core,
  String proxyName, {
  int? previewProfileId,
  Duration timeout = aiFastProbeTimeout,
  int cutoffMs = aiFastCutoffMs,
  int warmSamples = 1,
}) async {
  final eval = await _probeAntigravityWithFallback(
    core,
    proxyName,
    previewProfileId: previewProfileId,
    timeoutMs: timeout.inMilliseconds,
    warmSamples: warmSamples,
  );
  final passed =
      eval.available && eval.delayMs != null && eval.delayMs! <= cutoffMs;
  return AntigravityFastProbeResult(eval: eval, passedFastFunnel: passed);
}

bool shouldRetryAntigravityFastStage(
  AntigravityFastProbeResult fast, {
  int borderlineMaxMs = aiFastBorderlineMaxMs,
  bool hadGoodHistory = false,
}) {
  if (fast.passedFastFunnel || fast.eval.sorryTriggered) {
    return false;
  }
  if (fast.eval.status == AiGatewayStatus.regionBlocked ||
      fast.eval.status == AiGatewayStatus.wafBlocked) {
    return false;
  }
  if (fast.eval.available &&
      fast.eval.delayMs != null &&
      fast.eval.delayMs! <= borderlineMaxMs) {
    return true;
  }
  return hadGoodHistory;
}

AntigravityFastProbeResult mergeAntigravityFastRetryResult(
  AntigravityFastProbeResult first,
  AntigravityFastProbeResult retry,
) {
  if (retry.passedFastFunnel || retry.eval.sorryTriggered) {
    return retry;
  }
  final available = first.eval.available || retry.eval.available;
  int? betterDelay(int? a, int? b) {
    if (a != null && b != null) return min(a, b);
    return b ?? a;
  }

  return AntigravityFastProbeResult(
    eval: AntigravityEval(
      available: available,
      delayMs: available
          ? betterDelay(first.eval.delayMs, retry.eval.delayMs)
          : null,
      sorryTriggered: first.eval.sorryTriggered || retry.eval.sorryTriggered,
      status: available ? AiGatewayStatus.available : retry.eval.status,
      h2Ok: retry.eval.h2Ok ?? first.eval.h2Ok,
      handshakeMs: retry.eval.handshakeMs ?? first.eval.handshakeMs,
      samples: [...first.eval.samples, ...retry.eval.samples],
      sampleAttempts: first.eval.sampleAttempts + retry.eval.sampleAttempts,
    ),
    passedFastFunnel: false,
  );
}

@immutable
class GeminiFastProbeResult {
  const GeminiFastProbeResult({
    required this.api,
    required this.rawOk,
    this.rawDelayMs,
    required this.passedFastFunnel,
  });

  final GeminiApiEval api;
  final bool rawOk;
  final int? rawDelayMs;
  final bool passedFastFunnel;
}

Future<GeminiFastProbeResult> runGeminiFastStage(
  CoreController core,
  String proxyName, {
  int? previewProfileId,
  Duration timeout = aiFastProbeTimeout,
  int cutoffMs = aiFastCutoffMs,
  int warmSamples = 1,
}) async {
  final raw = await _safeHttpProbe(
    core,
    HttpProbeParams(
      proxyName: proxyName,
      url: geminiApiProbeUrl,
      timeout: timeout.inMilliseconds,
      maxBody: 2048,
      noRedirect: true,
      preferHttp2: true,
      previewProfileId: previewProfileId,
      warmSamples: warmSamples,
    ),
  );
  final api = evaluateGeminiApiProbe(raw);
  final rawDelayMs = raw.ok ? max(1, raw.delay) : null;
  final apiPass =
      api.apiOk == true && api.delayMs != null && api.delayMs! <= cutoffMs;
  final inconclusiveFastPass =
      api.apiOk == null && rawDelayMs != null && rawDelayMs <= cutoffMs;
  return GeminiFastProbeResult(
    api: api,
    rawOk: raw.ok,
    rawDelayMs: rawDelayMs,
    passedFastFunnel: apiPass || inconclusiveFastPass,
  );
}

bool shouldRetryGeminiFastStage(
  GeminiFastProbeResult fast, {
  int borderlineMaxMs = aiFastBorderlineMaxMs,
  bool hadGoodHistory = false,
}) {
  if (fast.passedFastFunnel || fast.api.apiOk == false) {
    return false;
  }
  final delay = fast.api.delayMs ?? fast.rawDelayMs;
  if (delay != null && delay <= borderlineMaxMs) {
    return true;
  }
  return hadGoodHistory;
}

GeminiFastProbeResult mergeGeminiFastRetryResult(
  GeminiFastProbeResult first,
  GeminiFastProbeResult retry,
) {
  if (retry.passedFastFunnel || retry.api.apiOk == false) {
    return retry;
  }
  int? betterDelay(int? a, int? b) {
    if (a != null && b != null) return min(a, b);
    return b ?? a;
  }

  final apiOk = retry.api.apiOk ?? first.api.apiOk;
  final delayMs = apiOk == true
      ? betterDelay(first.api.delayMs, retry.api.delayMs)
      : null;
  return GeminiFastProbeResult(
    api: GeminiApiEval(
      apiOk: apiOk,
      status: apiOk == true ? AiGatewayStatus.available : retry.api.status,
      delayMs: delayMs,
      h2Ok: retry.api.h2Ok ?? first.api.h2Ok,
      samples: [...first.api.samples, ...retry.api.samples],
      sampleAttempts: first.api.sampleAttempts + retry.api.sampleAttempts,
    ),
    rawOk: first.rawOk || retry.rawOk,
    rawDelayMs: betterDelay(first.rawDelayMs, retry.rawDelayMs),
    passedFastFunnel: false,
  );
}

Future<SingleGeminiProbeResult> runGeminiVerifyStage(
  CoreController core,
  String proxyName,
  GeminiFastProbeResult fast, {
  int? previewProfileId,
  Duration timeout = aiVerifyProbeTimeout,
  int warmSamples = 1,
  Future<SharedExitIpGoogleVerdict> Function()? sharedGoogleVerdictLoader,
}) async {
  final verdict = sharedGoogleVerdictLoader != null
      ? await sharedGoogleVerdictLoader()
      : await runSharedGoogleWebVerdict(
          core,
          proxyName,
          previewProfileId: previewProfileId,
          timeout: timeout,
          warmSamples: warmSamples,
        );
  final gmApi = fast.api;
  final apiBlocked = gmApi.apiOk == false;
  final sorryTriggered =
      verdict.sorryTriggered || gmApi.status == AiGatewayStatus.wafBlocked;
  final googleRestricted =
      (verdict.gmRegion != null &&
          googleRestrictedRegions.contains(verdict.gmRegion)) ||
      gmApi.status == AiGatewayStatus.regionBlocked;
  final available =
      verdict.gmWebAvailable &&
      !apiBlocked &&
      !googleRestricted &&
      !sorryTriggered;
  final int? delayMs;
  if (!available) {
    delayMs = null;
  } else if (gmApi.delayMs != null && verdict.gmWebDelayMs != null) {
    delayMs = (gmApi.delayMs! * 0.65 + verdict.gmWebDelayMs! * 0.35).round();
  } else {
    delayMs = gmApi.delayMs ?? verdict.gmWebDelayMs;
  }
  final samples = gmApi.samples.isNotEmpty ? gmApi.samples : [?delayMs];
  final sampleAttempts = gmApi.samples.isNotEmpty ? gmApi.sampleAttempts : 1;
  final stats = aggregateLatencyStats(
    samples,
    totalAttempts: sampleAttempts > 0 ? sampleAttempts : null,
  );
  final AiGatewayStatus status;
  if (available) {
    status = verdict.googleStackSplit
        ? AiGatewayStatus.degraded
        : AiGatewayStatus.available;
  } else if (apiBlocked) {
    status = gmApi.status;
  } else if (sorryTriggered) {
    status = AiGatewayStatus.wafBlocked;
  } else if (googleRestricted) {
    status = AiGatewayStatus.regionBlocked;
  } else {
    status = verdict.gmStatus;
  }
  return SingleGeminiProbeResult(
    available: available,
    delayMs: delayMs,
    region: verdict.gmRegion,
    sorryTriggered: sorryTriggered,
    reachable: available || verdict.googleReachable || fast.rawOk,
    status: status,
    apiOk: gmApi.apiOk,
    googleStackSplit: verdict.googleStackSplit,
    jitterMs: available ? stats.jitterMs : null,
    lossPct: available ? stats.lossPct : null,
    samples: available ? samples : const [],
    sampleAttempts: sampleAttempts,
  );
}

@immutable
class CodexFastProbeResult {
  const CodexFastProbeResult({
    required this.trace,
    required this.passedFastFunnel,
  });

  final OpenAiTraceEval trace;
  final bool passedFastFunnel;
}

Future<CodexFastProbeResult> runCodexFastStage(
  CoreController core,
  String proxyName, {
  int? previewProfileId,
  Duration timeout = aiFastProbeTimeout,
  int cutoffMs = aiFastCutoffMs,
  int warmSamples = 1,
}) async {
  final traceRaw = await _safeHttpProbe(
    core,
    HttpProbeParams(
      proxyName: proxyName,
      url: openAiTraceProbeUrl,
      timeout: timeout.inMilliseconds,
      maxBody: 4096,
      useUtls: true,
      previewProfileId: previewProfileId,
      warmSamples: warmSamples,
    ),
  );
  final trace = evaluateOpenAiTraceProbe(traceRaw);
  final passed =
      trace.regionAllowed &&
      trace.delayMs != null &&
      trace.delayMs! <= cutoffMs;
  return CodexFastProbeResult(trace: trace, passedFastFunnel: passed);
}

bool shouldRetryCodexFastStage(
  CodexFastProbeResult fast, {
  int borderlineMaxMs = aiFastBorderlineMaxMs,
  bool hadGoodHistory = false,
}) {
  if (fast.passedFastFunnel) {
    return false;
  }
  if (fast.trace.ok && !fast.trace.regionAllowed) {
    return false;
  }
  if (fast.trace.regionAllowed &&
      fast.trace.delayMs != null &&
      fast.trace.delayMs! <= borderlineMaxMs) {
    return true;
  }
  return hadGoodHistory;
}

CodexFastProbeResult mergeCodexFastRetryResult(
  CodexFastProbeResult first,
  CodexFastProbeResult retry,
) {
  if (retry.passedFastFunnel) {
    return retry;
  }
  int? betterDelay(int? a, int? b) {
    if (a != null && b != null) return min(a, b);
    return b ?? a;
  }

  final ok = first.trace.ok || retry.trace.ok;
  final regionAllowed = retry.trace.ok
      ? retry.trace.regionAllowed
      : first.trace.regionAllowed;
  return CodexFastProbeResult(
    trace: OpenAiTraceEval(
      ok: ok,
      regionAllowed: regionAllowed,
      region: retry.trace.region ?? first.trace.region,
      exitIp: retry.trace.exitIp ?? first.trace.exitIp,
      delayMs: ok
          ? betterDelay(first.trace.delayMs, retry.trace.delayMs)
          : null,
      isWarp: retry.trace.ok ? retry.trace.isWarp : first.trace.isWarp,
      colo: retry.trace.colo ?? first.trace.colo,
    ),
    passedFastFunnel: false,
  );
}

Future<SingleCodexProbeResult> runCodexVerifyStage(
  CoreController core,
  String proxyName,
  CodexFastProbeResult fast, {
  int? previewProfileId,
  Duration timeout = aiVerifyProbeTimeout,
  int warmSamples = 1,
}) async {
  final timeoutMs = timeout.inMilliseconds;
  final (modelsRaw, iosRaw) = await (
    _safeHttpProbe(
      core,
      HttpProbeParams(
        proxyName: proxyName,
        url: openAiModelsProbeUrl,
        timeout: timeoutMs,
        maxBody: 2048,
        noRedirect: true,
        previewProfileId: previewProfileId,
        warmSamples: warmSamples,
      ),
    ),
    _safeHttpProbe(
      core,
      HttpProbeParams(
        proxyName: proxyName,
        url: openAiIosStatusProbeUrl,
        timeout: timeoutMs,
        maxBody: 4096,
        noRedirect: true,
        useUtls: true,
        previewProfileId: previewProfileId,
        warmSamples: warmSamples,
      ),
    ),
  ).wait;

  final trace = fast.trace;
  final models = evaluateOpenAiModelsProbe(modelsRaw);
  final ios = evaluateOpenAiIosStatusProbe(iosRaw);
  final available = trace.regionAllowed && models.available && ios.available;
  final int? delayMs;
  if (!available) {
    delayMs = null;
  } else if (models.delayMs != null && ios.delayMs != null) {
    delayMs = ((models.delayMs! + ios.delayMs!) / 2).round();
  } else {
    delayMs = models.delayMs ?? ios.delayMs;
  }
  final samples = <int>[...models.samples, ...ios.samples];
  final sampleAttempts = models.sampleAttempts + ios.sampleAttempts;
  final stats = aggregateLatencyStats(
    samples,
    totalAttempts: sampleAttempts > 0 ? sampleAttempts : null,
  );
  final AiGatewayStatus status;
  if (available) {
    status = trace.isWarp
        ? AiGatewayStatus.degraded
        : AiGatewayStatus.available;
  } else if ((trace.ok && !trace.regionAllowed) ||
      models.status == AiGatewayStatus.regionBlocked ||
      ios.status == AiGatewayStatus.regionBlocked) {
    status = AiGatewayStatus.regionBlocked;
  } else if (models.status == AiGatewayStatus.rateLimited ||
      ios.status == AiGatewayStatus.rateLimited) {
    status = AiGatewayStatus.rateLimited;
  } else if (models.status == AiGatewayStatus.wafBlocked ||
      ios.status == AiGatewayStatus.wafBlocked) {
    status = AiGatewayStatus.wafBlocked;
  } else {
    status = AiGatewayStatus.unknown;
  }
  return SingleCodexProbeResult(
    available: available,
    delayMs: delayMs,
    region: trace.region,
    exitIp: trace.exitIp,
    status: status,
    isWarp: trace.isWarp,
    jitterMs: available ? stats.jitterMs : null,
    lossPct: available ? stats.lossPct : null,
    samples: available ? samples : const [],
    sampleAttempts: sampleAttempts,
  );
}

@immutable
class AiDualStackGoogleResult {
  const AiDualStackGoogleResult({
    this.v4Region,
    this.v6Region,
    this.v6Reachable = false,
    this.isStackSplit = false,
    required this.checkedAt,
  });

  final String? v4Region;
  final String? v6Region;
  final bool v6Reachable;
  final bool isStackSplit;
  final DateTime checkedAt;
}

/// Explicitly probes Google's cookie-free region endpoint over forced literal
/// IPv4 and forced literal IPv6 through [proxyName] to verify whether IPv6
/// exits diverge into a restricted or different country (`STACK_SPLIT`).
Future<AiDualStackGoogleResult> runGoogleDualStackProbe(
  CoreController core,
  String proxyName, {
  int? previewProfileId,
  Duration timeout = aiFallbackRegionTimeout,
  DateTime? now,
}) async {
  final timeoutMs = timeout.inMilliseconds;
  final (v4Raw, v6Raw) = await (
    _safeHttpProbe(
      core,
      HttpProbeParams(
        proxyName: proxyName,
        url: googlePoliciesRegionUrl,
        timeout: timeoutMs,
        maxBody: aiPoliciesScanMaxBody,
        noRedirect: false,
        ipVersion: 'ipv4',
        previewProfileId: previewProfileId,
      ),
    ),
    _safeHttpProbe(
      core,
      HttpProbeParams(
        proxyName: proxyName,
        url: googlePoliciesRegionUrl,
        timeout: timeoutMs,
        maxBody: aiPoliciesScanMaxBody,
        noRedirect: false,
        ipVersion: 'ipv6',
        previewProfileId: previewProfileId,
      ),
    ),
  ).wait;

  final v4Region = evaluateGooglePoliciesRegion(v4Raw);
  final v6Region = evaluateGooglePoliciesRegion(v6Raw);
  final v6Reachable = v6Raw.ok;
  final v6Restricted =
      v6Region != null && googleRestrictedRegions.contains(v6Region);
  final regionMismatch =
      v4Region != null && v6Region != null && v4Region != v6Region;
  return AiDualStackGoogleResult(
    v4Region: v4Region,
    v6Region: v6Region,
    v6Reachable: v6Reachable,
    isStackSplit: v6Restricted || regionMismatch,
    checkedAt: now ?? DateTime.now(),
  );
}

@immutable
class AiSustainedProbeResult {
  const AiSustainedProbeResult({
    required this.ok,
    this.handshakeMs,
    this.pureTtfbMs,
    this.medianMs,
    this.p95Ms,
    this.jitterMs,
    this.lossPct,
    this.reusedSamples = 0,
    this.totalAttempts = 0,
    this.isHttp2 = false,
    this.keptAlive = false,
    required this.checkedAt,
  });

  final bool ok;
  final int? handshakeMs;
  final int? pureTtfbMs;
  final int? medianMs;
  final int? p95Ms;
  final int? jitterMs;
  final int? lossPct;
  final int reusedSamples;
  final int totalAttempts;
  final bool isHttp2;
  final bool keptAlive;
  final DateTime checkedAt;
}

/// Runs an on-demand ~4-second sustained HTTP/2 keep-alive check (4 warm
/// samples spaced 1 second apart) to measure cold handshake vs pure TTFB,
/// connection reuse stability, jitter, and mid-stream drop rate.
Future<AiSustainedProbeResult> runSustainedAiStabilityProbe(
  CoreController core,
  String proxyName, {
  int? previewProfileId,
  Duration timeout = const Duration(seconds: 12),
  int warmSamples = 4,
  int warmSampleGapMs = 1000,
  DateTime? now,
}) async {
  var raw = await _safeHttpProbe(
    core,
    HttpProbeParams(
      proxyName: proxyName,
      url: antigravityProbeUrl,
      timeout: timeout.inMilliseconds,
      maxBody: 2048,
      noRedirect: true,
      preferHttp2: true,
      warmSamples: warmSamples,
      warmSampleGapMs: warmSampleGapMs,
      previewProfileId: previewProfileId,
    ),
  );
  if (!raw.ok || raw.statusCode == 405) {
    raw = await _safeHttpProbe(
      core,
      HttpProbeParams(
        proxyName: proxyName,
        url: geminiApiProbeUrl,
        timeout: timeout.inMilliseconds,
        maxBody: 2048,
        noRedirect: true,
        preferHttp2: true,
        warmSamples: warmSamples,
        warmSampleGapMs: warmSampleGapMs,
        previewProfileId: previewProfileId,
      ),
    );
  }
  final ts = now ?? DateTime.now();
  if (!raw.ok || raw.statusCode == 403 || raw.statusCode == 429) {
    return AiSustainedProbeResult(ok: false, checkedAt: ts);
  }
  final samples = _extractPositiveSamples(raw);
  final attempts = _extractAttempts(raw);
  final stats = aggregateLatencyStats(samples, totalAttempts: attempts);
  final keptAlive = raw.reusedSamples >= max(1, warmSamples - 1);
  return AiSustainedProbeResult(
    ok: true,
    handshakeMs: raw.handshakeMs > 0 ? raw.handshakeMs : null,
    pureTtfbMs: raw.ttfbMs > 0 ? raw.ttfbMs : null,
    medianMs: stats.medianMs ?? max(1, raw.delay),
    p95Ms: stats.p95Ms,
    jitterMs: stats.jitterMs,
    lossPct: stats.lossPct,
    reusedSamples: raw.reusedSamples,
    totalAttempts: attempts,
    isHttp2: raw.isHttp2,
    keptAlive: keptAlive,
    checkedAt: ts,
  );
}
