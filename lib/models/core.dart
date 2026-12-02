import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'generated/core.freezed.dart';
part 'generated/core.g.dart';

@freezed
abstract class SetupParams with _$SetupParams {
  const factory SetupParams({
    @JsonKey(includeIfNull: false) SetupBase? base,
    @JsonKey(name: 'selected-map') required Map<String, String> selectedMap,
    required CoreOptions options,
  }) = _SetupParams;

  factory SetupParams.fromJson(Map<String, dynamic> json) =>
      _$SetupParamsFromJson(json);
}

@freezed
abstract class CoreOptions with _$CoreOptions {
  const factory CoreOptions({
    @JsonKey(name: 'test-url') required String testUrl,
    @Default(false) @JsonKey(name: 'skip-cert-verify') bool skipCertVerify,
    @Default(defaultDelayTestTimeout)
    @JsonKey(name: 'delay-test-timeout')
    int delayTestTimeout,
    @Default(false) @JsonKey(name: 'mitm-capture') bool mitmCapture,
  }) = _CoreOptions;

  factory CoreOptions.fromJson(Map<String, Object?> json) =>
      _$CoreOptionsFromJson(json);
}

@freezed
abstract class SetupBase with _$SetupBase {
  const factory SetupBase({required String path, required String overlay}) =
      _SetupBase;

  factory SetupBase.fromJson(Map<String, dynamic> json) =>
      _$SetupBaseFromJson(json);
}

@freezed
abstract class PreviewProfileParams with _$PreviewProfileParams {
  const factory PreviewProfileParams({
    @JsonKey(name: 'profile-id') required int profileId,
    @JsonKey(includeIfNull: false) SetupBase? base,
    @JsonKey(includeIfNull: false) String? yaml,
  }) = _PreviewProfileParams;

  factory PreviewProfileParams.fromJson(Map<String, dynamic> json) =>
      _$PreviewProfileParamsFromJson(json);
}

@freezed
abstract class ProfileBase with _$ProfileBase {
  const factory ProfileBase({
    required Map<String, dynamic> config,
    required String digest,
    @Default([]) @JsonKey(name: 'match-rules') List<String> matchRules,
    @Default(0) int proxies,
    @Default(0) @JsonKey(name: 'proxy-groups') int proxyGroups,
    @Default(0) int rules,
  }) = _ProfileBase;

  factory ProfileBase.fromJson(Map<String, dynamic> json) =>
      _$ProfileBaseFromJson(json);
}

@freezed
abstract class UpdateParams with _$UpdateParams {
  const factory UpdateParams({
    @JsonKey(toJson: _tunCoreJson) required Tun tun,
    @JsonKey(name: 'mixed-port') required int mixedPort,
    @JsonKey(name: 'allow-lan') required bool allowLan,
    @JsonKey(name: 'find-process-mode')
    required FindProcessMode findProcessMode,
    required Mode mode,
    @JsonKey(name: 'log-level') required LogLevel logLevel,
    bool? ipv6,
    @JsonKey(name: 'tcp-concurrent') bool? tcpConcurrent,
    @JsonKey(name: 'external-controller')
    required ExternalControllerStatus externalController,
    @Default('') String secret,
    @JsonKey(name: 'unified-delay') bool? unifiedDelay,
    @Default([]) List<String> authentication,
    @Default(true) @JsonKey(name: 'geo-auto-update') bool geoAutoUpdate,
    @Default(24) @JsonKey(name: 'geo-update-interval') int geoUpdateInterval,
    @Default({}) @JsonKey(name: 'geox-url') Map<String, String> geoXUrl,
    required CoreOptions options,
  }) = _UpdateParams;

  factory UpdateParams.fromJson(Map<String, dynamic> json) =>
      _$UpdateParamsFromJson(json);
}

/// The CA the Core signs decrypted hosts' certificates with.
@freezed
abstract class MitmCertificate with _$MitmCertificate {
  const factory MitmCertificate({
    required String pem,
    required String fingerprint,
    required String subject,
    @JsonKey(name: 'not-before') required DateTime notBefore,
    @JsonKey(name: 'not-after') required DateTime notAfter,
  }) = _MitmCertificate;

  factory MitmCertificate.fromJson(Map<String, Object?> json) =>
      _$MitmCertificateFromJson(json);
}

@freezed
abstract class MitmScriptOutput with _$MitmScriptOutput {
  const factory MitmScriptOutput({
    @Default([]) List<String> logs,
    @Default('') String result,
    @Default('') String error,
  }) = _MitmScriptOutput;

  factory MitmScriptOutput.fromJson(Map<String, Object?> json) =>
      _$MitmScriptOutputFromJson(json);
}

typedef MitmCheck = ({
  Map<MitmList, Map<int, String>> issues,
  Map<MitmList, Map<int, MitmLineView>> views,
});

/// A MITM line as the Core reads it, from the same parse that applies it.
@Freezed(unionKey: 'type')
sealed class MitmLineView with _$MitmLineView {
  const factory MitmLineView.urlRewrite({
    required String pattern,
    required String action,
    String? replacement,
    String? requestHead,
  }) = MitmUrlRewriteView;

  const factory MitmLineView.headerRewrite({
    required String phase,
    required String pattern,
    String? requestHead,
    String? responseHead,
    required String action,
    String? name,
    String? value,
    String? regex,
    String? replacement,
  }) = MitmHeaderRewriteView;

  const factory MitmLineView.bodyRewrite({
    required String phase,
    required String pattern,
    String? requestHead,
    String? responseHead,
    @Default([]) List<MitmBodyReplacement> replacements,
    String? jq,
  }) = MitmBodyRewriteView;

  const factory MitmLineView.mapLocal({
    required String pattern,
    String? requestHead,
    required String dataType,
    @Default('') String data,
    int? status,
  }) = MitmMapLocalView;

  const factory MitmLineView.script({
    required String name,
    required String kind,
    String? pattern,
    String? cronexp,
    String? event,
  }) = MitmScriptView;

  const factory MitmLineView.hosts({@Default([]) List<MitmHostEntry> entries}) =
      MitmHostsView;

  const factory MitmLineView.sources({
    @Default([]) List<MitmSourceEntry> entries,
  }) = MitmSourcesView;

  factory MitmLineView.fromJson(Map<String, Object?> json) =>
      _$MitmLineViewFromJson(json);
}

@freezed
abstract class MitmBodyReplacement with _$MitmBodyReplacement {
  const factory MitmBodyReplacement({
    required String regex,
    required String replacement,
  }) = _MitmBodyReplacement;

  factory MitmBodyReplacement.fromJson(Map<String, Object?> json) =>
      _$MitmBodyReplacementFromJson(json);
}

@freezed
abstract class MitmHostEntry with _$MitmHostEntry {
  const factory MitmHostEntry({
    required String host,
    int? port,
    @Default(false) bool exclude,
  }) = _MitmHostEntry;

  factory MitmHostEntry.fromJson(Map<String, Object?> json) =>
      _$MitmHostEntryFromJson(json);
}

@freezed
abstract class MitmSourceEntry with _$MitmSourceEntry {
  const factory MitmSourceEntry({
    required String network,
    @Default(false) bool exclude,
  }) = _MitmSourceEntry;

  factory MitmSourceEntry.fromJson(Map<String, Object?> json) =>
      _$MitmSourceEntryFromJson(json);
}

/// Times are in milliseconds, sizes those of the client's bodies.
@freezed
abstract class MitmExchangeSummary with _$MitmExchangeSummary {
  const factory MitmExchangeSummary({
    required int id,
    required DateTime start,
    @Default(false) bool pending,
    @Default(0) int duration,
    @Default('') String method,
    @Default('') String url,
    @Default(0) int status,
    @Default(0) @JsonKey(name: 'request-size') int requestSize,
    @Default(0) @JsonKey(name: 'response-size') int responseSize,
    @Default('') String error,
  }) = _MitmExchangeSummary;

  factory MitmExchangeSummary.fromJson(Map<String, Object?> json) =>
      _$MitmExchangeSummaryFromJson(json);
}

/// Every request that started after [since] is still kept.
@freezed
abstract class MitmExchangeList with _$MitmExchangeList {
  const factory MitmExchangeList({
    @Default(false) bool capturing,
    DateTime? since,
    @Default([]) List<MitmExchangeSummary> exchanges,
    @Default(false) bool closed,
  }) = _MitmExchangeList;

  factory MitmExchangeList.fromJson(Map<String, Object?> json) =>
      _$MitmExchangeListFromJson(json);
}

@freezed
abstract class MitmAction with _$MitmAction {
  const factory MitmAction({
    required String kind,
    @Default('') String phase,
    @Default('') String detail,
  }) = _MitmAction;

  factory MitmAction.fromJson(Map<String, Object?> json) =>
      _$MitmActionFromJson(json);
}

@freezed
abstract class MitmExchange with _$MitmExchange {
  const factory MitmExchange({
    required int id,
    required DateTime start,
    @Default(false) bool pending,
    @Default(0) int duration,
    @Default(0) int ttfb,
    @Default('') String method,
    @Default('') String url,
    @Default('') @JsonKey(name: 'original-url') String originalUrl,
    @Default('') String proto,
    @Default(0) int status,
    @Default(0) @JsonKey(name: 'request-size') int requestSize,
    @Default(0) @JsonKey(name: 'response-size') int responseSize,
    @Default('') String error,
    @Default('') String connection,
    @Default({})
    @JsonKey(name: 'request-header')
    Map<String, List<String>> requestHeader,
    @Default({})
    @JsonKey(name: 'response-header')
    Map<String, List<String>> responseHeader,
    @Default([]) List<MitmAction> actions,
  }) = _MitmExchange;

  factory MitmExchange.fromJson(Map<String, Object?> json) =>
      _$MitmExchangeFromJson(json);
}

/// One side of a request as kept, decoded unless [encoding] names the coding
/// the Core could not undo; [data] is Base64.
@freezed
abstract class MitmBody with _$MitmBody {
  const factory MitmBody({
    @Default('') String data,
    @Default(false) bool truncated,
    @Default('') String encoding,
  }) = _MitmBody;

  factory MitmBody.fromJson(Map<String, Object?> json) =>
      _$MitmBodyFromJson(json);
}

Map<String, Object?> _tunCoreJson(Tun tun) => tun.coreJson;

@freezed
abstract class VpnOptions with _$VpnOptions {
  const factory VpnOptions({
    required bool enable,
    required int port,
    required bool ipv6,
    required bool dnsHijacking,
    required AccessControlProps accessControlProps,
    required bool allowBypass,
    required bool systemProxy,
    required List<String> bypassDomain,
    required String stack,
    @Default([]) List<String> routeAddress,
    @Default(0) int mtu,
    @Default('') String congestionController,
  }) = _VpnOptions;

  factory VpnOptions.fromJson(Map<String, Object?> json) =>
      _$VpnOptionsFromJson(json);
}

extension VpnOptionsExt on VpnOptions {
  /// Only what `ServiceController.start` and `VpnService.handleStart` read.
  VpnOptions get effective {
    if (!enable) {
      return const VpnOptions(
        enable: false,
        port: 0,
        ipv6: false,
        dnsHijacking: false,
        accessControlProps: AccessControlProps(),
        allowBypass: false,
        systemProxy: false,
        bypassDomain: [],
        stack: '',
      );
    }
    final accessControl = accessControlProps;
    final accepts = accessControl.mode == AccessControlMode.acceptSelected;
    return copyWith(
      port: systemProxy ? port : 0,
      bypassDomain: systemProxy ? bypassDomain : const [],
      accessControlProps: accessControl.enable
          ? AccessControlProps(
              enable: true,
              mode: accessControl.mode,
              acceptList: accepts ? accessControl.acceptList : const [],
              rejectList: accepts ? const [] : accessControl.rejectList,
            )
          : const AccessControlProps(),
    );
  }
}

@freezed
abstract class InitParams with _$InitParams {
  const factory InitParams({
    @JsonKey(name: 'home-dir') required String homeDir,
    required int version,
  }) = _InitParams;

  factory InitParams.fromJson(Map<String, Object?> json) =>
      _$InitParamsFromJson(json);
}

@freezed
abstract class ChangeProxyParams with _$ChangeProxyParams {
  const factory ChangeProxyParams({
    @JsonKey(name: 'group-name') required String groupName,
    @JsonKey(name: 'proxy-name') required String proxyName,
  }) = _ChangeProxyParams;

  factory ChangeProxyParams.fromJson(Map<String, Object?> json) =>
      _$ChangeProxyParamsFromJson(json);
}

@freezed
abstract class ChangeProxyResult with _$ChangeProxyResult {
  const factory ChangeProxyResult({
    @Default('') String message,
    @Default(false) bool changed,
  }) = _ChangeProxyResult;

  factory ChangeProxyResult.fromJson(Map<String, Object?> json) =>
      _$ChangeProxyResultFromJson(json);
}

@freezed
abstract class RouteSnapshot with _$RouteSnapshot {
  const factory RouteSnapshot({
    @JsonKey(name: 'core-epoch') @Default(0) int coreEpoch,
    @JsonKey(name: 'route-version') @Default(0) int routeVersion,
    @Default(false) bool running,
  }) = _RouteSnapshot;

  factory RouteSnapshot.fromJson(Map<String, Object?> json) =>
      _$RouteSnapshotFromJson(json);
}

/// [exit] is the Core's name for where a connection left, only compared whole.
@freezed
abstract class RouteHit with _$RouteHit {
  const factory RouteHit({
    @Default('') String host,
    @Default('') String proxy,
    @Default('') String exit,
  }) = _RouteHit;

  factory RouteHit.fromJson(Map<String, Object?> json) =>
      _$RouteHitFromJson(json);
}

@freezed
abstract class CheckRoutesParams with _$CheckRoutesParams {
  const factory CheckRoutesParams({@Default([]) List<List<RouteHit>> routes}) =
      _CheckRoutesParams;

  factory CheckRoutesParams.fromJson(Map<String, Object?> json) =>
      _$CheckRoutesParamsFromJson(json);
}

@freezed
abstract class RouteCheck with _$RouteCheck {
  const factory RouteCheck({
    @JsonKey(name: 'core-epoch') @Default(0) int coreEpoch,
    @JsonKey(name: 'route-version') @Default(0) int routeVersion,
    @Default([]) List<bool> held,
  }) = _RouteCheck;

  factory RouteCheck.fromJson(Map<String, Object?> json) =>
      _$RouteCheckFromJson(json);
}

@freezed
abstract class CoreEvent with _$CoreEvent {
  const factory CoreEvent({required CoreEventType type, dynamic data}) =
      _CoreEvent;

  factory CoreEvent.fromJson(Map<String, Object?> json) =>
      _$CoreEventFromJson(json);
}

@freezed
abstract class TestDelayParams with _$TestDelayParams {
  const factory TestDelayParams({
    @JsonKey(name: 'proxy-name') required String proxyName,
    @JsonKey(name: 'test-url') required String testUrl,
    required int timeout,
    @JsonKey(name: 'preview-profile-id', includeIfNull: false)
    int? previewProfileId,
  }) = _TestDelayParams;

  factory TestDelayParams.fromJson(Map<String, Object?> json) =>
      _$TestDelayParamsFromJson(json);
}

@freezed
abstract class Delay with _$Delay {
  const factory Delay({required String name, required String url, int? value}) =
      _Delay;

  factory Delay.fromJson(Map<String, Object?> json) => _$DelayFromJson(json);
}

@freezed
abstract class OutboundIpParams with _$OutboundIpParams {
  const factory OutboundIpParams({
    @JsonKey(name: 'proxy-name') @Default('') String proxyName,
    @Default([]) List<String> urls,
    required int timeout,
    @JsonKey(name: 'preview-profile-id', includeIfNull: false)
    int? previewProfileId,
  }) = _OutboundIpParams;

  factory OutboundIpParams.fromJson(Map<String, Object?> json) =>
      _$OutboundIpParamsFromJson(json);
}

@freezed
abstract class OutboundIpResult with _$OutboundIpResult {
  const factory OutboundIpResult({
    @Default('') String url,
    @Default('') String body,
    @Default(0) int delay,
    @Default([]) List<String> chains,
    String? error,
    @JsonKey(name: 'core-epoch') @Default(0) int coreEpoch,
    @JsonKey(name: 'route-version') @Default(0) int routeVersion,
    @Default([]) List<RouteHit> hits,
    @JsonKey(name: 'node-hits') @Default([]) List<RouteHit> nodeHits,
  }) = _OutboundIpResult;

  factory OutboundIpResult.fromJson(Map<String, Object?> json) =>
      _$OutboundIpResultFromJson(json);
}

@freezed
abstract class ServiceCheckParams with _$ServiceCheckParams {
  const factory ServiceCheckParams({
    @JsonKey(name: 'proxy-name') @Default('') String proxyName,
    @Default([]) List<String> names,
    required int timeout,
  }) = _ServiceCheckParams;

  factory ServiceCheckParams.fromJson(Map<String, Object?> json) =>
      _$ServiceCheckParamsFromJson(json);
}

@freezed
abstract class ServiceCheckItem with _$ServiceCheckItem {
  const factory ServiceCheckItem({
    @Default('') String name,
    @Default('') String status,
    @Default('') String region,
    @Default(0) int delay,
    @Default([]) List<String> chains,
    @JsonKey(name: 'checked-at') @Default(0) int checkedAt,
    @JsonKey(name: 'core-epoch') @Default(0) int coreEpoch,
    @JsonKey(name: 'route-version') @Default(0) int routeVersion,
    @Default([]) List<RouteHit> hits,
  }) = _ServiceCheckItem;

  factory ServiceCheckItem.fromJson(Map<String, Object?> json) =>
      _$ServiceCheckItemFromJson(json);
}

@freezed
abstract class GooglePurityParams with _$GooglePurityParams {
  const factory GooglePurityParams({
    @JsonKey(name: 'proxy-name') @Default('') String proxyName,
    required int timeout,
    @JsonKey(name: 'preview-profile-id', includeIfNull: false)
    int? previewProfileId,
  }) = _GooglePurityParams;

  factory GooglePurityParams.fromJson(Map<String, Object?> json) =>
      _$GooglePurityParamsFromJson(json);
}

@freezed
abstract class GooglePurityResult with _$GooglePurityResult {
  const factory GooglePurityResult({
    @Default(false) bool reachable,
    @JsonKey(name: 'search-blocked') @Default(false) bool searchBlocked,
    @JsonKey(name: 'youtube-bot-check') @Default(false) bool youtubeBotCheck,
    @JsonKey(name: 'google-region') @Default('') String googleRegion,
    @JsonKey(name: 'gemini-available') bool? geminiAvailable,
    @Default(0) int delay,
    @Default([]) List<String> chains,
    String? error,
  }) = _GooglePurityResult;

  factory GooglePurityResult.fromJson(Map<String, Object?> json) =>
      _$GooglePurityResultFromJson(json);
}

@immutable
class HttpProbeParams {
  const HttpProbeParams({
    this.proxyName = '',
    required this.url,
    this.method,
    this.headers,
    required this.timeout,
    this.maxBody,
    this.noRedirect = false,
    this.useUtls = false,
    this.scanMarker,
    this.previewProfileId,
    this.warmSamples = 0,
    this.warmSampleGapMs = 0,
    this.preWarm = false,
    this.disableKeepAlives = false,
    this.preferHttp2 = false,
    this.checkWebSocket = false,
    this.ipVersion,
  });

  final String proxyName;
  final String url;
  final String? method;
  final Map<String, String>? headers;
  final int timeout;
  final int? maxBody;
  final bool noRedirect;
  final bool useUtls;
  final String? scanMarker;
  final int? previewProfileId;
  final int warmSamples;
  final int warmSampleGapMs;
  final bool preWarm;
  final bool disableKeepAlives;
  final bool preferHttp2;
  final bool checkWebSocket;
  final String? ipVersion;

  Map<String, Object?> toJson() => {
    'proxy-name': proxyName,
    'url': url,
    if (method != null && method!.isNotEmpty) 'method': method,
    if (headers != null && headers!.isNotEmpty) 'headers': headers,
    'timeout': timeout,
    if (maxBody != null && maxBody! > 0) 'max-body': maxBody,
    if (noRedirect) 'no-redirect': true,
    if (useUtls) 'use-utls': true,
    if (scanMarker != null && scanMarker!.isNotEmpty) 'scan-marker': scanMarker,
    if (previewProfileId != null) 'preview-profile-id': previewProfileId,
    if (warmSamples > 0) 'warm-samples': warmSamples,
    if (warmSampleGapMs > 0) 'warm-sample-gap-ms': warmSampleGapMs,
    if (preWarm) 'pre-warm': true,
    if (disableKeepAlives) 'disable-keep-alives': true,
    if (preferHttp2) 'prefer-http2': true,
    if (checkWebSocket) 'check-websocket': true,
    if (ipVersion != null && ipVersion!.isNotEmpty) 'ip-version': ipVersion,
  };
}

@immutable
class HttpProbeResult {
  const HttpProbeResult({
    this.statusCode = 0,
    this.delay = 0,
    this.handshakeMs = 0,
    this.ttfbMs = 0,
    this.samples = const [],
    this.sampleAttempts = 0,
    this.reusedSamples = 0,
    this.protocol = '',
    this.cfMitigated = '',
    this.retryAfter = '',
    this.location = '',
    this.body = '',
    this.url = '',
    this.chains = const [],
    this.error,
    this.message,
  });

  factory HttpProbeResult.fromJson(Map<String, Object?> json) {
    final rawChains = json['chains'];
    final rawSamples = json['samples'];
    return HttpProbeResult(
      statusCode: (json['status-code'] as num?)?.toInt() ?? 0,
      delay: (json['delay'] as num?)?.toInt() ?? 0,
      handshakeMs: (json['handshake-ms'] as num?)?.toInt() ?? 0,
      ttfbMs: (json['ttfb-ms'] as num?)?.toInt() ?? 0,
      samples: rawSamples is List
          ? [
              for (final item in rawSamples)
                if (item is num) item.toInt(),
            ]
          : const [],
      sampleAttempts: (json['sample-attempts'] as num?)?.toInt() ?? 0,
      reusedSamples: (json['reused-samples'] as num?)?.toInt() ?? 0,
      protocol: json['protocol'] as String? ?? '',
      cfMitigated: json['cf-mitigated'] as String? ?? '',
      retryAfter: json['retry-after'] as String? ?? '',
      location: json['location'] as String? ?? '',
      body: json['body'] as String? ?? '',
      url: json['url'] as String? ?? '',
      chains: rawChains is List
          ? [for (final item in rawChains) item.toString()]
          : const [],
      error: json['error'] as String?,
      message: json['message'] as String?,
    );
  }

  final int statusCode;
  final int delay;
  final int handshakeMs;
  final int ttfbMs;
  final List<int> samples;
  final int sampleAttempts;
  final int reusedSamples;
  final String protocol;
  final String cfMitigated;
  final String retryAfter;
  final String location;
  final String body;
  final String url;
  final List<String> chains;
  final String? error;
  final String? message;

  bool get ok => (error == null || error!.isEmpty) && statusCode > 0;

  bool get isHttp2 => protocol.toUpperCase().startsWith('HTTP/2');

  bool get isCloudflareChallenged =>
      cfMitigated.toLowerCase().contains('challenge');
}

@immutable
class AiNodeLiveStats {
  const AiNodeLiveStats({
    required this.track,
    required this.proxyName,
    this.healthyConns = 0,
    this.abortedConns = 0,
    this.activeConns = 0,
    this.retransPct = 0,
    this.hasRetrans = false,
    this.tcpRttMs = 0,
    this.timeoutEpisodes = 0,
    this.lastSeenMs = 0,
  });

  factory AiNodeLiveStats.fromJson(Map<String, Object?> json) {
    return AiNodeLiveStats(
      track: json['track'] as String? ?? '',
      proxyName: json['proxy-name'] as String? ?? '',
      healthyConns: (json['healthy-conns'] as num?)?.toInt() ?? 0,
      abortedConns: (json['aborted-conns'] as num?)?.toInt() ?? 0,
      activeConns: (json['active-conns'] as num?)?.toInt() ?? 0,
      retransPct: (json['retrans-pct'] as num?)?.toInt() ?? 0,
      hasRetrans: json['has-retrans'] == true,
      tcpRttMs: (json['tcp-rtt-ms'] as num?)?.toInt() ?? 0,
      timeoutEpisodes: (json['timeout-episodes'] as num?)?.toInt() ?? 0,
      lastSeenMs: (json['last-seen-ms'] as num?)?.toInt() ?? 0,
    );
  }

  final String track;
  final String proxyName;
  final int healthyConns;
  final int abortedConns;
  final int activeConns;
  final int retransPct;
  final bool hasRetrans;
  final int tcpRttMs;
  final int timeoutEpisodes;
  final int lastSeenMs;

  /// Translates real-traffic early aborts, OS-level TCP retransmission, and
  /// TCP timeout episodes into an additive latency penalty for AI ranking.
  double get livePenaltyMs {
    var penalty = 0.0;
    if (abortedConns > 0) {
      final total = abortedConns + healthyConns;
      final abortRate = total > 0 ? abortedConns / total : 1.0;
      final cappedAborts = abortedConns > 5 ? 5 : abortedConns;
      penalty += abortRate * 360.0 + cappedAborts * 60.0;
    }
    if (hasRetrans && retransPct >= 2) {
      penalty += (retransPct - 1) * 28.0;
    }
    if (timeoutEpisodes > 0) {
      final cappedTimeouts = timeoutEpisodes > 5 ? 5 : timeoutEpisodes;
      penalty += cappedTimeouts * 90.0;
    }
    return penalty;
  }

  bool get isSeverelyDegraded =>
      (hasRetrans && retransPct >= 10) ||
      timeoutEpisodes >= 2 ||
      (abortedConns >= 2 && abortedConns > healthyConns);
}

@immutable
class AiTelemetrySnapshot {
  const AiTelemetrySnapshot({this.items = const []});

  factory AiTelemetrySnapshot.fromJson(Map<String, Object?> json) {
    final raw = json['items'];
    if (raw is! List) return const AiTelemetrySnapshot();
    return AiTelemetrySnapshot(
      items: [
        for (final entry in raw)
          if (entry is Map)
            AiNodeLiveStats.fromJson(Map<String, Object?>.from(entry)),
      ],
    );
  }

  final List<AiNodeLiveStats> items;

  AiNodeLiveStats? lookup(String trackName, String proxyName) {
    for (final item in items) {
      if (item.track == trackName && item.proxyName == proxyName) {
        return item;
      }
    }
    return null;
  }

  List<AiNodeLiveStats> forProxy(String proxyName) {
    return [
      for (final item in items)
        if (item.proxyName == proxyName) item,
    ];
  }
}

@freezed
abstract class CoreMemoryStats with _$CoreMemoryStats {
  const factory CoreMemoryStats({
    @Default(0) int rss,
    @Default(0) @JsonKey(name: 'heap-inuse') int heapInuse,
    @Default(0) @JsonKey(name: 'heap-idle') int heapIdle,
    @Default(0) @JsonKey(name: 'stack-inuse') int stackInuse,
    @Default(0) @JsonKey(name: 'runtime-other') int runtimeOther,
  }) = _CoreMemoryStats;

  factory CoreMemoryStats.fromJson(Map<String, Object?> json) =>
      _$CoreMemoryStatsFromJson(json);
}

extension CoreMemoryStatsExt on CoreMemoryStats {
  int get runtimeTotal => heapInuse + heapIdle + stackInuse + runtimeOther;
}

SubscriptionInfo? subscriptionInfoFormCore(Map<String, Object?>? json) {
  if (json == null) return null;
  return SubscriptionInfo(
    upload: (json['Upload'] as num?)?.toInt() ?? 0,
    download: (json['Download'] as num?)?.toInt() ?? 0,
    total: (json['Total'] as num?)?.toInt() ?? 0,
    expire: (json['Expire'] as num?)?.toInt() ?? 0,
  );
}

@freezed
abstract class ExternalProvider with _$ExternalProvider {
  const factory ExternalProvider({
    required String name,
    required String type,
    String? path,
    required int count,
    @JsonKey(name: 'subscription-info', fromJson: subscriptionInfoFormCore)
    SubscriptionInfo? subscriptionInfo,
    @JsonKey(name: 'vehicle-type') required String vehicleType,
    @JsonKey(name: 'update-at') required DateTime updateAt,
  }) = _ExternalProvider;

  factory ExternalProvider.fromJson(Map<String, Object?> json) =>
      _$ExternalProviderFromJson(json);
}

extension ExternalProviderExt on ExternalProvider {
  String get updatingKey => 'provider_$name';
}

@freezed
abstract class ProxiesData with _$ProxiesData {
  const factory ProxiesData({
    required Map<String, dynamic> proxies,
    required List<String> all,
  }) = _ProxiesData;

  factory ProxiesData.fromJson(Map<String, Object?> json) =>
      _$ProxiesDataFromJson(json);
}
