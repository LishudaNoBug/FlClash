import 'package:flutter/foundation.dart';

const defaultSpeedTestUrl = 'https://speed.cloudflare.com/__down';
const speedTestLandingAuto = '__auto__';

const speedTestDefaultSizeMb = 10;
const speedTestMinSizeMb = 1;
const speedTestMaxSizeMb = 100;
const speedTestPresetSizeMb = [1, 2, 3, 5, 10, 20, 50];

const speedTestDefaultPhaseTimeoutSeconds = 12;
const speedTestMinPhaseTimeoutSeconds = 3;
const speedTestMaxPhaseTimeoutSeconds = 60;
const speedTestPresetPhaseTimeoutSeconds = [6, 10, 12, 20];

const _bytesPerKb = 1024.0;
const _bytesPerMb = 1024.0 * 1024.0;
const _fastSpeedThresholdBps = 5.0 * _bytesPerMb;
const _mediumSpeedThresholdBps = 1.5 * _bytesPerMb;

enum SpeedTestPhase { queued, running }

enum SpeedTestTier { fast, medium, slow }

int clampSpeedTestSizeMb(int value) {
  return value.clamp(speedTestMinSizeMb, speedTestMaxSizeMb);
}

int clampSpeedTestPhaseTimeoutSeconds(int value) {
  return value.clamp(
    speedTestMinPhaseTimeoutSeconds,
    speedTestMaxPhaseTimeoutSeconds,
  );
}

String formatSpeedRate(double bps) {
  if (bps <= 0) {
    return '0 KB/s';
  }
  if (bps >= _bytesPerMb) {
    final mb = bps / _bytesPerMb;
    if (mb >= 100) {
      return '${mb.toStringAsFixed(0)} MB/s';
    }
    if (mb >= 10) {
      return '${mb.toStringAsFixed(1)} MB/s';
    }
    return '${mb.toStringAsFixed(2)} MB/s';
  }
  final kb = bps / _bytesPerKb;
  if (kb >= 10) {
    return '${kb.toStringAsFixed(0)} KB/s';
  }
  return '${kb.toStringAsFixed(1)} KB/s';
}

String formatSpeedCompact(double bps) {
  if (bps <= 0) {
    return '0';
  }
  if (bps >= _bytesPerMb) {
    final mb = bps / _bytesPerMb;
    if (mb >= 100) {
      return '${mb.toStringAsFixed(0)}M';
    }
    return '${mb.toStringAsFixed(1)}M';
  }
  final kb = bps / _bytesPerKb;
  return '${kb.toStringAsFixed(0)}K';
}

String formatTransferSize(int bytes) {
  if (bytes <= 0) {
    return '0 B';
  }
  if (bytes >= _bytesPerMb) {
    final mb = bytes / _bytesPerMb;
    return '${mb.toStringAsFixed(mb >= 10 ? 1 : 2)} MB';
  }
  final kb = bytes / _bytesPerKb;
  return '${kb.toStringAsFixed(kb >= 10 ? 0 : 1)} KB';
}

SpeedTestTier speedTierOf(double bps) {
  if (bps >= _fastSpeedThresholdBps) {
    return SpeedTestTier.fast;
  }
  if (bps >= _mediumSpeedThresholdBps) {
    return SpeedTestTier.medium;
  }
  return SpeedTestTier.slow;
}

@immutable
class SpeedTestConfig {
  const SpeedTestConfig({
    this.url = '',
    this.token = '',
    this.landingProxyName = speedTestLandingAuto,
    this.sizeMb = speedTestDefaultSizeMb,
    this.phaseTimeoutSeconds = speedTestDefaultPhaseTimeoutSeconds,
    this.testDownload = true,
    this.testUpload = true,
    this.skipCertVerify = false,
  });

  final String url;
  final String token;
  final String landingProxyName;
  final int sizeMb;
  final int phaseTimeoutSeconds;
  final bool testDownload;
  final bool testUpload;
  final bool skipCertVerify;

  String get normalizedUrl => url.trim();

  bool get isUsingBuiltInServer => normalizedUrl.isEmpty;

  String get effectiveUrl =>
      isUsingBuiltInServer ? defaultSpeedTestUrl : normalizedUrl;

  bool get isConfigured {
    if (isUsingBuiltInServer) {
      return true;
    }
    final parsed = Uri.tryParse(normalizedUrl);
    if (parsed == null) {
      return false;
    }
    final scheme = parsed.scheme.toLowerCase();
    return (scheme == 'http' || scheme == 'https') && parsed.host.isNotEmpty;
  }

  int get bytesPerDirection => clampSpeedTestSizeMb(sizeMb) * 1024 * 1024;

  int get downloadBytes => testDownload ? bytesPerDirection : 0;

  int get uploadBytes => testUpload ? bytesPerDirection : 0;

  int get phaseTimeoutMs =>
      clampSpeedTestPhaseTimeoutSeconds(phaseTimeoutSeconds) * 1000;

  int get totalMbPerNode {
    var directions = 0;
    if (testDownload) directions++;
    if (testUpload) directions++;
    if (directions == 0) directions = 1;
    return clampSpeedTestSizeMb(sizeMb) * directions;
  }

  String get displayHost {
    if (isUsingBuiltInServer) {
      return 'Cloudflare';
    }
    final parsed = Uri.tryParse(normalizedUrl);
    if (parsed == null || parsed.host.isEmpty) {
      return normalizedUrl;
    }
    if (parsed.hasPort) {
      return '${parsed.host}:${parsed.port}';
    }
    return parsed.host;
  }

  SpeedTestConfig copyWith({
    String? url,
    String? token,
    String? landingProxyName,
    int? sizeMb,
    int? phaseTimeoutSeconds,
    bool? testDownload,
    bool? testUpload,
    bool? skipCertVerify,
  }) {
    return SpeedTestConfig(
      url: url ?? this.url,
      token: token ?? this.token,
      landingProxyName: landingProxyName ?? this.landingProxyName,
      sizeMb: sizeMb != null ? clampSpeedTestSizeMb(sizeMb) : this.sizeMb,
      phaseTimeoutSeconds: phaseTimeoutSeconds != null
          ? clampSpeedTestPhaseTimeoutSeconds(phaseTimeoutSeconds)
          : this.phaseTimeoutSeconds,
      testDownload: testDownload ?? this.testDownload,
      testUpload: testUpload ?? this.testUpload,
      skipCertVerify: skipCertVerify ?? this.skipCertVerify,
    );
  }

  Map<String, Object?> toJson() => {
    'url': url,
    'token': token,
    'landingProxyName': landingProxyName,
    'sizeMb': sizeMb,
    'phaseTimeoutSeconds': phaseTimeoutSeconds,
    'testDownload': testDownload,
    'testUpload': testUpload,
    'skipCertVerify': skipCertVerify,
  };

  factory SpeedTestConfig.fromJson(Map<String, Object?> json) {
    final rawUrl = json['url'];
    final rawToken = json['token'];
    final rawLanding = json['landingProxyName'];
    final rawSize = json['sizeMb'];
    final rawTimeout = json['phaseTimeoutSeconds'];
    final rawDownload = json['testDownload'];
    final rawUpload = json['testUpload'];
    final rawSkipCert = json['skipCertVerify'];
    final testDownload = rawDownload is bool ? rawDownload : true;
    final testUpload = rawUpload is bool ? rawUpload : true;
    return SpeedTestConfig(
      url: rawUrl is String ? rawUrl : '',
      token: rawToken is String ? rawToken : '',
      landingProxyName: rawLanding is String
          ? rawLanding
          : speedTestLandingAuto,
      sizeMb: rawSize is num
          ? clampSpeedTestSizeMb(rawSize.round())
          : speedTestDefaultSizeMb,
      phaseTimeoutSeconds: rawTimeout is num
          ? clampSpeedTestPhaseTimeoutSeconds(rawTimeout.round())
          : speedTestDefaultPhaseTimeoutSeconds,
      testDownload: testDownload || !testUpload,
      testUpload: testUpload,
      skipCertVerify: rawSkipCert is bool ? rawSkipCert : false,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is SpeedTestConfig &&
            other.url == url &&
            other.token == token &&
            other.landingProxyName == landingProxyName &&
            other.sizeMb == sizeMb &&
            other.phaseTimeoutSeconds == phaseTimeoutSeconds &&
            other.testDownload == testDownload &&
            other.testUpload == testUpload &&
            other.skipCertVerify == skipCertVerify;
  }

  @override
  int get hashCode => Object.hash(
    url,
    token,
    landingProxyName,
    sizeMb,
    phaseTimeoutSeconds,
    testDownload,
    testUpload,
    skipCertVerify,
  );
}

@immutable
class SpeedTestParams {
  const SpeedTestParams({
    required this.proxyName,
    required this.url,
    this.testId = '',
    this.groupName = '',
    this.landingProxyName = '',
    this.previewProfileId,
    this.token = '',
    this.downloadBytes = speedTestDefaultSizeMb * 1024 * 1024,
    this.uploadBytes = speedTestDefaultSizeMb * 1024 * 1024,
    this.phaseTimeout = speedTestDefaultPhaseTimeoutSeconds * 1000,
    this.skipCertVerify = false,
  });

  final String testId;
  final String proxyName;
  final String groupName;
  final String landingProxyName;
  final int? previewProfileId;
  final String url;
  final String token;
  final int downloadBytes;
  final int uploadBytes;
  final int phaseTimeout;
  final bool skipCertVerify;

  Map<String, Object?> toJson() => {
    if (testId.isNotEmpty) 'test-id': testId,
    'proxy-name': proxyName,
    if (groupName.isNotEmpty) 'group-name': groupName,
    if (landingProxyName.isNotEmpty) 'landing-proxy-name': landingProxyName,
    if (previewProfileId != null && previewProfileId! > 0)
      'preview-profile-id': previewProfileId,
    'url': url,
    if (token.isNotEmpty) 'token': token,
    'download-bytes': downloadBytes,
    'upload-bytes': uploadBytes,
    'phase-timeout': phaseTimeout,
    if (skipCertVerify) 'skip-cert-verify': true,
  };
}

@immutable
class SpeedTestResult {
  const SpeedTestResult({
    required this.proxyName,
    this.landingProxyName = '',
    required this.url,
    this.downloadBps = 0,
    this.downloadBytes = 0,
    this.downloadMs = 0,
    this.downloadPartial = false,
    this.downloadError = '',
    this.downloadMessage = '',
    this.uploadBps = 0,
    this.uploadBytes = 0,
    this.uploadMs = 0,
    this.uploadPartial = false,
    this.uploadError = '',
    this.uploadMessage = '',
    this.ttfbMs = 0,
    this.chains = const [],
    this.error = '',
    this.message = '',
    required this.testedAt,
  });

  final String proxyName;
  final String landingProxyName;
  final String url;
  final double downloadBps;
  final int downloadBytes;
  final int downloadMs;
  final bool downloadPartial;
  final String downloadError;
  final String downloadMessage;
  final double uploadBps;
  final int uploadBytes;
  final int uploadMs;
  final bool uploadPartial;
  final String uploadError;
  final String uploadMessage;
  final int ttfbMs;
  final List<String> chains;
  final String error;
  final String message;
  final DateTime testedAt;

  bool get hasDownload => downloadBps > 0;

  bool get hasUpload => uploadBps > 0;

  bool get hasAnySpeed => hasDownload || hasUpload;

  bool get isCancelled =>
      error == 'cancelled' ||
      downloadError == 'cancelled' ||
      uploadError == 'cancelled';

  bool get isAuthFailed =>
      downloadError == 'auth_failed' || uploadError == 'auth_failed';

  bool get isFailed => !hasAnySpeed && !isCancelled;

  double get primarySpeedBps => hasDownload ? downloadBps : uploadBps;

  SpeedTestTier get speedTier => speedTierOf(primarySpeedBps);

  factory SpeedTestResult.fromJson(Map<String, dynamic> json) {
    final rawChains = json['chains'];
    return SpeedTestResult(
      proxyName: (json['proxy-name'] as String?) ?? '',
      landingProxyName: (json['landing-proxy-name'] as String?) ?? '',
      url: (json['url'] as String?) ?? '',
      downloadBps: (json['download-bps'] as num?)?.toDouble() ?? 0,
      downloadBytes: (json['download-bytes'] as num?)?.toInt() ?? 0,
      downloadMs: (json['download-ms'] as num?)?.toInt() ?? 0,
      downloadPartial: (json['download-partial'] as bool?) ?? false,
      downloadError: (json['download-error'] as String?) ?? '',
      downloadMessage: (json['download-message'] as String?) ?? '',
      uploadBps: (json['upload-bps'] as num?)?.toDouble() ?? 0,
      uploadBytes: (json['upload-bytes'] as num?)?.toInt() ?? 0,
      uploadMs: (json['upload-ms'] as num?)?.toInt() ?? 0,
      uploadPartial: (json['upload-partial'] as bool?) ?? false,
      uploadError: (json['upload-error'] as String?) ?? '',
      uploadMessage: (json['upload-message'] as String?) ?? '',
      ttfbMs: (json['ttfb-ms'] as num?)?.toInt() ?? 0,
      chains: rawChains is List
          ? [for (final item in rawChains) item.toString()]
          : const [],
      error: (json['error'] as String?) ?? '',
      message: (json['message'] as String?) ?? '',
      testedAt: DateTime.now(),
    );
  }
}
