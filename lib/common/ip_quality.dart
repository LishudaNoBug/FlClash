import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';

typedef IpQualityFailure = ({
  IpQualitySource source,
  IpQualitySourceStatus status,
});

class IpQualityLookupException implements Exception {
  const IpQualityLookupException(this.failures);

  final List<IpQualityFailure> failures;
}

class _SourceFailure implements Exception {
  const _SourceFailure(this.status);

  final IpQualitySourceStatus status;
}

typedef _Answer = ({IpQuality quality, bool inferred});

/// A later wave only starts while the earlier ones are still unanswered, so
/// the sources with the tightest free quotas are asked last and rarely.
const _waves = [
  [IpQualitySource.identMe, IpQualitySource.ipApiCom, IpQualitySource.ipQuery],
  [IpQualitySource.ipLocate],
  [IpQualitySource.ipApiIs],
  [IpQualitySource.proxyCheck],
];

Future<IpQuality> lookupIpQuality(
  Dio dio,
  String ip, {
  required CancelToken cancelToken,
  Duration timeout = const Duration(seconds: 8),
  Duration hedge = const Duration(seconds: 1),
}) {
  return _Lookup(dio, ip, cancelToken, timeout, hedge).run();
}

class _Lookup {
  _Lookup(this.dio, this.ip, this.cancelToken, this.timeout, this.hedge);

  final Dio dio;
  final String ip;
  final CancelToken cancelToken;
  final Duration timeout;
  final Duration hedge;

  final _completer = Completer<IpQuality>();
  final _failures = <IpQualityFailure>[];
  IpQuality? _fallback;
  int _wave = 0;
  int _inFlight = 0;
  Timer? _timer;

  Future<IpQuality> run() {
    _launch();
    return _completer.future;
  }

  void _launch() {
    _timer?.cancel();
    if (_completer.isCompleted) {
      return;
    }
    if (_wave == _waves.length) {
      _settle();
      return;
    }
    final sources = _waves[_wave++];
    _inFlight += sources.length;
    for (final source in sources) {
      unawaited(
        _query(
          dio,
          source,
          ip,
          cancelToken,
          timeout,
        ).then(_onAnswer, onError: (Object error) => _onError(source, error)),
      );
    }
    if (_wave < _waves.length) {
      _timer = Timer(hedge, _launch);
    }
  }

  void _onAnswer(_Answer answer) {
    _inFlight--;
    if (_completer.isCompleted) {
      return;
    }
    if (answer.inferred) {
      _fallback ??= answer.quality;
      _advance();
      return;
    }
    _timer?.cancel();
    _completer.complete(answer.quality);
    cancelToken.cancel();
  }

  void _onError(IpQualitySource source, Object error) {
    _inFlight--;
    if (_completer.isCompleted) {
      return;
    }
    _failures.add((source: source, status: _statusOf(error)));
    _advance();
  }

  void _advance() {
    if (_inFlight == 0) {
      _launch();
    }
  }

  void _settle() {
    if (_inFlight > 0) {
      return;
    }
    final fallback = _fallback;
    if (fallback != null) {
      _completer.complete(fallback);
      return;
    }
    _failures.sort((a, b) => a.source.index.compareTo(b.source.index));
    _completer.completeError(IpQualityLookupException(_failures));
  }
}

Future<_Answer> _query(
  Dio dio,
  IpQualitySource source,
  String ip,
  CancelToken cancelToken,
  Duration timeout,
) async {
  final response = await dio
      .get<String>(
        _urlOf(source, ip),
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.plain,
          validateStatus: (_) => true,
        ),
      )
      .timeout(timeout);
  if (response.statusCode == HttpStatus.tooManyRequests) {
    throw const _SourceFailure(IpQualitySourceStatus.rateLimited);
  }
  if (response.statusCode != HttpStatus.ok) {
    throw const _SourceFailure(IpQualitySourceStatus.failed);
  }
  final json = jsonDecode(response.data ?? '') as Map<String, dynamic>;
  final answer = _parse(source, ip, json);
  if (answer == null) {
    throw const _SourceFailure(IpQualitySourceStatus.noType);
  }
  return answer;
}

IpQualitySourceStatus _statusOf(Object error) {
  return switch (error) {
    _SourceFailure(:final status) => status,
    TimeoutException() => IpQualitySourceStatus.timeout,
    DioException(
      type: DioExceptionType.connectionTimeout ||
          DioExceptionType.sendTimeout ||
          DioExceptionType.receiveTimeout,
    ) =>
      IpQualitySourceStatus.timeout,
    _ => IpQualitySourceStatus.failed,
  };
}

String _urlOf(IpQualitySource source, String ip) {
  return switch (source) {
    IpQualitySource.identMe => 'https://ident.me/json',
    // ip-api.com serves HTTPS only on its paid plan.
    IpQualitySource.ipApiCom =>
      'http://ip-api.com/json/$ip?fields=status,isp,org,as,mobile,proxy,hosting',
    IpQualitySource.ipQuery => 'https://api.ipquery.io/$ip?format=json',
    IpQualitySource.ipLocate => 'https://iplocate.io/api/lookup/$ip',
    IpQualitySource.proxyCheck => 'https://proxycheck.io/v3/$ip',
    IpQualitySource.ipApiIs => 'https://api.ipapi.is/?q=$ip',
    IpQualitySource.scamalytics => 'https://scamalytics.com/ip/$ip',
  };
}

_Answer? _parse(IpQualitySource source, String ip, Map<String, dynamic> json) {
  return switch (source) {
    IpQualitySource.identMe => _fromIdentMe(ip, json),
    IpQualitySource.ipApiCom => _fromIpApiCom(ip, json),
    IpQualitySource.ipQuery => _fromIpQuery(ip, json),
    IpQualitySource.ipLocate => _fromIpLocate(ip, json),
    IpQualitySource.proxyCheck => _fromProxyCheck(ip, json),
    IpQualitySource.ipApiIs => _fromIpApiIs(ip, json),
    IpQualitySource.scamalytics => null,
  };
}

_Answer? _fromIdentMe(String ip, Map<String, dynamic> json) {
  if (json['ip'] != ip) {
    throw const _SourceFailure(IpQualitySourceStatus.ipMismatch);
  }
  return _quality(
    ip,
    IpQualitySource.identMe,
    _declaredType(json['type']),
    organization: _text(json['aso']),
    asn: _asn(json['asn']),
  );
}

_Answer? _fromIpApiCom(String ip, Map<String, dynamic> json) {
  if (json['status'] != 'success') {
    throw const _SourceFailure(IpQualitySourceStatus.failed);
  }
  final type = _pickType(
    hosting: _flag(json['hosting']),
    mobile: _flag(json['mobile']),
  );
  return _quality(
    ip,
    IpQualitySource.ipApiCom,
    type ?? IpType.residential,
    inferred: type == null,
    organization: _text(json['org']) ?? _text(json['isp']),
    asn: _asn(json['as']),
    isProxy: _flag(json['proxy']),
  );
}

_Answer? _fromIpQuery(String ip, Map<String, dynamic> json) {
  final risk = _object(json['risk']);
  final isp = _object(json['isp']);
  final type = _pickType(
    hosting: _flag(risk['is_datacenter']),
    mobile: _flag(risk['is_mobile']),
  );
  return _quality(
    ip,
    IpQualitySource.ipQuery,
    type ?? IpType.residential,
    inferred: type == null,
    organization: _text(isp['org']) ?? _text(isp['isp']),
    asn: _asn(isp['asn']),
    isProxy: _flag(risk['is_proxy']),
    isVpn: _flag(risk['is_vpn']),
    isTor: _flag(risk['is_tor']),
  );
}

_Answer? _fromIpLocate(String ip, Map<String, dynamic> json) {
  final privacy = _object(json['privacy']);
  final company = _object(json['company']);
  final asn = _object(json['asn']);
  return _quality(
    ip,
    IpQualitySource.ipLocate,
    _pickType(
      hosting: _flag(privacy['is_hosting']),
      declared: _declaredType(company['type']) ?? _declaredType(asn['type']),
    ),
    organization: _text(company['name']) ?? _text(asn['name']),
    asn: _asn(asn['asn']),
    isProxy: _flag(privacy['is_proxy']),
    isVpn: _flag(privacy['is_vpn']),
    isTor: _flag(privacy['is_tor']),
    isAbuser: _flag(privacy['is_abuser']),
  );
}

_Answer? _fromProxyCheck(String ip, Map<String, dynamic> json) {
  final status = json['status'];
  if (status == 'denied') {
    throw const _SourceFailure(IpQualitySourceStatus.rateLimited);
  }
  if (status != 'ok' && status != 'warning') {
    throw const _SourceFailure(IpQualitySourceStatus.failed);
  }
  final result = _object(json[ip]);
  final network = _object(result['network']);
  final detections = _object(result['detections']);
  final networkType = network['type'];
  return _quality(
    ip,
    IpQualitySource.proxyCheck,
    _pickType(
      hosting: _flag(detections['hosting']) || networkType == 'Hosting',
      mobile: networkType == 'Wireless',
      declared: switch (networkType) {
        'Residential' => IpType.residential,
        'Business' => IpType.business,
        _ => null,
      },
    ),
    organization: _text(network['organisation']),
    asn: _asn(network['asn']),
    isProxy: _flag(detections['proxy']),
    isVpn: _flag(detections['vpn']),
    isTor: _flag(detections['tor']),
  );
}

_Answer? _fromIpApiIs(String ip, Map<String, dynamic> json) {
  final company = _object(json['company']);
  final asn = _object(json['asn']);
  return _quality(
    ip,
    IpQualitySource.ipApiIs,
    _pickType(
      hosting: _flag(json['is_datacenter']),
      mobile: _flag(json['is_mobile']),
      declared: _declaredType(company['type']) ?? _declaredType(asn['type']),
    ),
    organization: _text(company['name']) ?? _text(asn['org']),
    asn: _asn(asn['asn']),
    isProxy: _flag(json['is_proxy']),
    isVpn: _flag(json['is_vpn']),
    isTor: _flag(json['is_tor']),
    isAbuser: _flag(json['is_abuser']),
  );
}

/// An inferred type is the source's silence about hosting and mobile taken
/// as residential; it only stands in when no source states a type.
_Answer? _quality(
  String ip,
  IpQualitySource source,
  IpType? type, {
  bool inferred = false,
  String? organization,
  int? asn,
  bool isProxy = false,
  bool isVpn = false,
  bool isTor = false,
  bool isAbuser = false,
}) {
  if (type == null) {
    return null;
  }
  final quality = IpQuality(
    ip: ip,
    source: source,
    type: type,
    organization: organization,
    asn: asn,
    isProxy: isProxy,
    isVpn: isVpn,
    isTor: isTor,
    isAbuser: isAbuser,
  );
  return (quality: quality, inferred: inferred);
}

IpType? _pickType({
  required bool hosting,
  bool mobile = false,
  IpType? declared,
}) {
  if (hosting || declared == IpType.hosting) {
    return IpType.hosting;
  }
  if (mobile) {
    return IpType.mobile;
  }
  return declared;
}

IpType? _declaredType(Object? value) {
  return switch (value) {
    'isp' => IpType.residential,
    'business' || 'education' || 'government' || 'banking' => IpType.business,
    'hosting' => IpType.hosting,
    _ => null,
  };
}

Map<String, dynamic> _object(Object? value) {
  return value is Map<String, dynamic> ? value : const {};
}

bool _flag(Object? value) => value == true;

String? _text(Object? value) {
  return value is String && value.isNotEmpty ? value : null;
}

int? _asn(Object? value) {
  final asn = switch (value) {
    final int number => number,
    final String text => int.tryParse(
      RegExp(r'\d+').firstMatch(text)?[0] ?? '',
    ),
    _ => null,
  };
  return asn == 0 ? null : asn;
}

const _purityPrimarySources = [
  IpQualitySource.ipApiCom,
  IpQualitySource.ipApiIs,
  IpQualitySource.proxyCheck,
  IpQualitySource.scamalytics,
];

const _purityFallbackSources = [
  IpQualitySource.ipLocate,
  IpQualitySource.ipQuery,
];

/// Sources with curated threat/VPN feeds whose single hit is trusted.
/// Noisy generic feeds (like `ip-api.com`) require multi-source confirmation
/// when multiple reports exist so clean residential nodes are not misflagged.
const _highConfidenceRiskSources = {
  IpQualitySource.ipApiIs,
  IpQualitySource.proxyCheck,
  IpQualitySource.scamalytics,
  IpQualitySource.ipLocate,
};

/// Fetches the RIR registration country from ARIN's public RDAP bootstrap
/// (which redirects to APNIC/RIPE/LACNIC/AFRINIC automatically) to distinguish
/// native IPs from broadcast IPs without any commercial API key.
Future<String?> fetchRdapRegisteredCountry(
  Dio dio,
  String ip, {
  required CancelToken cancelToken,
  Duration timeout = const Duration(seconds: 5),
}) async {
  try {
    final response = await dio
        .get<String>(
          'https://rdap.arin.net/registry/ip/$ip',
          cancelToken: cancelToken,
          options: Options(
            responseType: ResponseType.plain,
            validateStatus: (_) => true,
            headers: const {
              'Accept': 'application/rdap+json, application/json',
            },
          ),
        )
        .timeout(timeout);
    if (response.statusCode != HttpStatus.ok) {
      return null;
    }
    final decoded = jsonDecode(response.data ?? '');
    if (decoded is! Map<String, dynamic>) {
      return null;
    }
    return _countryCode(decoded['country']);
  } catch (_) {
    return null;
  }
}

Future<IpQuality?> lookupIpPurityReport(
  Dio dio,
  String ip, {
  required CancelToken cancelToken,
  Duration timeout = const Duration(seconds: 10),
}) async {
  final rdapFuture = fetchRdapRegisteredCountry(
    dio,
    ip,
    cancelToken: cancelToken,
    timeout: timeout < const Duration(seconds: 5)
        ? timeout
        : const Duration(seconds: 5),
  );
  final primary = await Future.wait([
    for (final source in _purityPrimarySources)
      _querySourceReport(dio, source, ip, cancelToken, timeout),
  ]);
  final reports = <IpQualitySourceReport>[...primary.nonNulls];
  if (reports.length < 2 && !cancelToken.isCancelled) {
    final fallback = await Future.wait([
      for (final source in _purityFallbackSources)
        _querySourceReport(dio, source, ip, cancelToken, timeout),
    ]);
    reports.addAll(fallback.nonNulls);
  }
  final registeredCountry = await rdapFuture;
  if (reports.isEmpty) {
    return null;
  }
  return mergeIpQualityReports(
    ip,
    reports,
    registeredCountry: registeredCountry,
  );
}

Future<IpQualitySourceReport?> _querySourceReport(
  Dio dio,
  IpQualitySource source,
  String ip,
  CancelToken cancelToken,
  Duration timeout,
) async {
  try {
    final response = await dio
        .get<String>(
          _purityUrlOf(source, ip),
          cancelToken: cancelToken,
          options: Options(
            responseType: ResponseType.plain,
            validateStatus: (_) => true,
            headers: const {
              'User-Agent':
                  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
            },
          ),
        )
        .timeout(timeout);
    if (response.statusCode != HttpStatus.ok) {
      return null;
    }
    final data = response.data ?? '';
    if (data.isEmpty) {
      return null;
    }
    if (source == IpQualitySource.scamalytics) {
      return parseScamalyticsReport(data);
    }
    final decoded = jsonDecode(data);
    if (decoded is! Map<String, dynamic>) {
      return null;
    }
    return _parseSourceReport(source, ip, decoded);
  } catch (_) {
    return null;
  }
}

String _purityUrlOf(IpQualitySource source, String ip) {
  return switch (source) {
    IpQualitySource.ipApiCom =>
      'http://ip-api.com/json/$ip?fields=status,countryCode,isp,org,as,mobile,proxy,hosting',
    IpQualitySource.proxyCheck =>
      'https://proxycheck.io/v2/$ip?vpn=1&asn=1&risk=1',
    _ => _urlOf(source, ip),
  };
}

IpQualitySourceReport? _parseSourceReport(
  IpQualitySource source,
  String ip,
  Map<String, dynamic> json,
) {
  return switch (source) {
    IpQualitySource.ipApiCom => _reportFromIpApiCom(json),
    IpQualitySource.ipApiIs => _reportFromIpApiIs(json),
    IpQualitySource.proxyCheck => _reportFromProxyCheck(ip, json),
    IpQualitySource.ipLocate => _reportFromIpLocate(json),
    IpQualitySource.ipQuery => _reportFromIpQuery(json),
    _ => null,
  };
}

IpQualitySourceReport? _reportFromIpApiCom(Map<String, dynamic> json) {
  if (json['status'] != 'success') return null;
  final type = _pickType(
    hosting: _flag(json['hosting']),
    mobile: _flag(json['mobile']),
  );
  return IpQualitySourceReport(
    source: IpQualitySource.ipApiCom,
    type: type,
    organization: _text(json['org']) ?? _text(json['isp']),
    isp: _text(json['isp']),
    countryCode: _countryCode(json['countryCode']),
    asn: _asn(json['as']),
    isProxy: _flag(json['proxy']),
  );
}

IpQualitySourceReport? _reportFromIpApiIs(Map<String, dynamic> json) {
  final company = _object(json['company']);
  final asn = _object(json['asn']);
  final location = _object(json['location']);
  final type = _pickType(
    hosting: _flag(json['is_datacenter']),
    mobile: _flag(json['is_mobile']),
    declared: _declaredType(company['type']) ?? _declaredType(asn['type']),
  );
  return IpQualitySourceReport(
    source: IpQualitySource.ipApiIs,
    type: type,
    organization: _text(company['name']) ?? _text(asn['org']),
    isp: _text(asn['org']) ?? _text(company['name']),
    countryCode: _countryCode(location['country_code']),
    asn: _asn(asn['asn']),
    isProxy: _flag(json['is_proxy']),
    isVpn: _flag(json['is_vpn']),
    isTor: _flag(json['is_tor']),
    isAbuser: _flag(json['is_abuser']),
  );
}

IpQualitySourceReport? _reportFromProxyCheck(
  String ip,
  Map<String, dynamic> json,
) {
  final status = json['status'];
  if (status != 'ok' && status != 'warning') return null;
  final result = _object(json[ip]);
  if (result.isEmpty) return null;
  if (result.containsKey('network') || result.containsKey('detections')) {
    final network = _object(result['network']);
    final detections = _object(result['detections']);
    final networkType = network['type'];
    return IpQualitySourceReport(
      source: IpQualitySource.proxyCheck,
      type: _pickType(
        hosting: _flag(detections['hosting']) || networkType == 'Hosting',
        mobile: networkType == 'Wireless',
        declared: switch (networkType) {
          'Residential' => IpType.residential,
          'Business' => IpType.business,
          _ => null,
        },
      ),
      organization:
          _text(network['organisation']) ?? _text(network['provider']),
      isp: _text(network['provider']) ?? _text(network['organisation']),
      countryCode: _countryCode(_object(result['location'])['country_code']),
      asn: _asn(network['asn']),
      isProxy: _flag(detections['proxy']),
      isVpn: _flag(detections['vpn']),
      isTor: _flag(detections['tor']),
      riskScore: _intScore(detections['risk']),
    );
  }
  final rawType = _text(result['type']) ?? '';
  final isYes = result['proxy'] == 'yes' || result['proxy'] == true;
  final lowerType = rawType.toLowerCase();
  final type = switch (lowerType) {
    'residential' => IpType.residential,
    'business' => IpType.business,
    'wireless' => IpType.mobile,
    'hosting' => IpType.hosting,
    _ => null,
  };
  return IpQualitySourceReport(
    source: IpQualitySource.proxyCheck,
    type: type,
    organization: _text(result['organisation']) ?? _text(result['provider']),
    isp: _text(result['provider']) ?? _text(result['organisation']),
    countryCode: _countryCode(result['isocode']),
    asn: _asn(result['asn']),
    isProxy: isYes && lowerType != 'vpn',
    isVpn: isYes && lowerType == 'vpn',
    isTor: lowerType == 'tor',
    riskScore: _intScore(result['risk']),
  );
}

IpQualitySourceReport? _reportFromIpLocate(Map<String, dynamic> json) {
  final privacy = _object(json['privacy']);
  final company = _object(json['company']);
  final asn = _object(json['asn']);
  return IpQualitySourceReport(
    source: IpQualitySource.ipLocate,
    type: _pickType(
      hosting: _flag(privacy['is_hosting']),
      declared: _declaredType(company['type']) ?? _declaredType(asn['type']),
    ),
    organization: _text(company['name']) ?? _text(asn['name']),
    isp: _text(asn['name']) ?? _text(company['name']),
    countryCode: _countryCode(json['country_code']),
    asn: _asn(asn['asn']),
    isProxy: _flag(privacy['is_proxy']),
    isVpn: _flag(privacy['is_vpn']),
    isTor: _flag(privacy['is_tor']),
    isAbuser: _flag(privacy['is_abuser']),
  );
}

IpQualitySourceReport? _reportFromIpQuery(Map<String, dynamic> json) {
  final risk = _object(json['risk']);
  final isp = _object(json['isp']);
  final location = _object(json['location']);
  return IpQualitySourceReport(
    source: IpQualitySource.ipQuery,
    type: _pickType(
      hosting: _flag(risk['is_datacenter']),
      mobile: _flag(risk['is_mobile']),
    ),
    organization: _text(isp['org']) ?? _text(isp['isp']),
    isp: _text(isp['isp']) ?? _text(isp['org']),
    countryCode: _countryCode(location['country_code']),
    asn: _asn(isp['asn']),
    isProxy: _flag(risk['is_proxy']),
    isVpn: _flag(risk['is_vpn']),
    isTor: _flag(risk['is_tor']),
    riskScore: _intScore(risk['risk_score']),
  );
}

IpQualitySourceReport? parseScamalyticsReport(String html) {
  final scoreMatch = RegExp(r'Fraud Score:\s*(\d+)').firstMatch(html);
  if (scoreMatch == null) {
    return null;
  }
  final score = int.tryParse(scoreMatch.group(1) ?? '');
  final blacklistedMatch = RegExp(
    r'"is_blacklisted_external"\s*:\s*(true|false)',
  ).firstMatch(html);
  final isBlacklisted = blacklistedMatch?.group(1) == 'true';
  String? cell(String label) {
    final match = RegExp(
      '<th>${RegExp.escape(label)}</th>\\s*<td[^>]*>(.*?)</td>',
      dotAll: true,
    ).firstMatch(html);
    if (match == null) return null;
    final clean = match.group(1)!.replaceAll(RegExp(r'<[^>]+>'), '').trim();
    return clean.isEmpty || clean.toLowerCase() == 'n/a' ? null : clean;
  }

  bool isYes(String label) => cell(label)?.toLowerCase() == 'yes';

  final isVpn = isYes('Anonymizing VPN');
  final isServer = isYes('Server');
  final isProxy = isYes('Public Proxy') || isYes('Web Proxy');
  final isTor = isYes('Tor Exit Node');
  return IpQualitySourceReport(
    source: IpQualitySource.scamalytics,
    organization: cell('Organization Name') ?? cell('ISP Name'),
    isp: cell('ISP Name') ?? cell('Organization Name'),
    isProxy: isProxy,
    isVpn: isVpn,
    isTor: isTor,
    isBlacklisted: isBlacklisted,
    isServer: isServer,
    riskScore: score,
  );
}

IpQuality mergeIpQualityReports(
  String ip,
  List<IpQualitySourceReport> reports, {
  String? registeredCountry,
}) {
  const priorityOrder = [
    IpQualitySource.ipApiIs,
    IpQualitySource.proxyCheck,
    IpQualitySource.ipApiCom,
    IpQualitySource.ipLocate,
    IpQualitySource.scamalytics,
    IpQualitySource.ipQuery,
    IpQualitySource.identMe,
  ];
  final sorted = List<IpQualitySourceReport>.of(reports)
    ..sort(
      (a, b) => priorityOrder
          .indexOf(a.source)
          .compareTo(priorityOrder.indexOf(b.source)),
    );

  final types = [for (final r in sorted) ?r.type];
  final IpType resolvedType;
  if (types.contains(IpType.hosting)) {
    resolvedType = IpType.hosting;
  } else if (types.contains(IpType.mobile)) {
    resolvedType = IpType.mobile;
  } else if (types.contains(IpType.residential)) {
    resolvedType = IpType.residential;
  } else if (types.contains(IpType.business)) {
    resolvedType = IpType.business;
  } else if (sorted.any((r) => r.isServer)) {
    resolvedType = IpType.hosting;
  } else {
    resolvedType = IpType.residential;
  }

  String? firstNonEmpty(String? Function(IpQualitySourceReport) pick) {
    for (final r in sorted) {
      final value = pick(r);
      if (value != null && value.isNotEmpty) return value;
    }
    return null;
  }

  int? firstAsn() {
    for (final r in sorted) {
      if (r.asn != null) return r.asn;
    }
    return null;
  }

  bool consensusFlag(bool Function(IpQualitySourceReport) pick) {
    final hits = [
      for (final r in sorted)
        if (pick(r)) r,
    ];
    if (hits.isEmpty) return false;
    if (sorted.length == 1 || hits.length >= 2) return true;
    return _highConfidenceRiskSources.contains(hits.single.source);
  }

  int? maxRisk;
  int? scamalyticsScore;
  for (final r in sorted) {
    if (r.source == IpQualitySource.scamalytics && r.riskScore != null) {
      scamalyticsScore = r.riskScore;
    }
    if (r.riskScore != null) {
      maxRisk = maxRisk == null ? r.riskScore : math.max(maxRisk, r.riskScore!);
    }
  }

  return IpQuality(
    ip: ip,
    source: sorted.first.source,
    type: resolvedType,
    organization: firstNonEmpty((r) => r.organization),
    isp: firstNonEmpty((r) => r.isp),
    countryCode: firstNonEmpty((r) => r.countryCode),
    registeredCountry: _countryCode(registeredCountry),
    asn: firstAsn(),
    riskScore: maxRisk,
    scamalyticsScore: scamalyticsScore,
    isProxy: consensusFlag((r) => r.isProxy),
    isVpn: consensusFlag((r) => r.isVpn),
    isTor: consensusFlag((r) => r.isTor),
    isAbuser: sorted.any((r) => r.isAbuser),
    isBlacklisted: sorted.any((r) => r.isBlacklisted),
    isServer: sorted.any((r) => r.isServer),
    sourceReports: sorted,
  );
}

String? _countryCode(Object? value) {
  final text = _text(value)?.trim().toUpperCase();
  if (text == null || text.length != 2) return null;
  return text;
}

int? _intScore(Object? value) {
  return switch (value) {
    final int n => n.clamp(0, 100),
    final num n => n.round().clamp(0, 100),
    final String s => int.tryParse(s)?.clamp(0, 100),
    _ => null,
  };
}
