import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ai_routing.dart';
import 'app.dart';
import 'config.dart';
import 'core.dart';

const aiOfficialStatusCacheTtl = Duration(minutes: 5);

typedef AiOfficialStatusFetcher = Future<AiOfficialServiceStatus> Function();

final aiOfficialStatusFetcherProvider = Provider<AiOfficialStatusFetcher>(
  (ref) =>
      () => fetchAiOfficialServiceStatus(request.dio),
);

class AiOfficialStatusNotifier extends Notifier<AiOfficialServiceStatus?> {
  Future<AiOfficialServiceStatus?>? _inFlight;

  @override
  AiOfficialServiceStatus? build() => null;

  void seed(AiOfficialServiceStatus? status) {
    state = status;
  }

  bool get isFresh {
    final current = state;
    if (current == null) return false;
    final now = ref.read(aiClockProvider)();
    return now.difference(current.checkedAt) < aiOfficialStatusCacheTtl;
  }

  Future<AiOfficialServiceStatus?> refreshIfStale({bool force = false}) {
    if (!force && isFresh) {
      return Future.value(state);
    }
    final existing = _inFlight;
    if (existing != null) {
      return existing;
    }
    final fetcher = ref.read(aiOfficialStatusFetcherProvider);
    final run = () async {
      try {
        final next = await fetcher();
        if (ref.mounted) {
          state = next;
        }
        return next;
      } catch (_) {
        return state;
      } finally {
        _inFlight = null;
      }
    }();
    _inFlight = run;
    return run;
  }
}

final aiOfficialStatusProvider =
    NotifierProvider<AiOfficialStatusNotifier, AiOfficialServiceStatus?>(
      AiOfficialStatusNotifier.new,
    );

class AiLiveTelemetryNotifier extends Notifier<AiTelemetrySnapshot> {
  Future<AiTelemetrySnapshot>? _inFlight;

  @override
  AiTelemetrySnapshot build() => const AiTelemetrySnapshot();

  void seed(AiTelemetrySnapshot snapshot) {
    state = snapshot;
  }

  Future<AiTelemetrySnapshot> refresh() {
    final existing = _inFlight;
    if (existing != null) {
      return existing;
    }
    final run = () async {
      try {
        final snapshot = await ref.read(coreHandlerProvider).getAiTelemetry();
        if (ref.mounted) {
          state = snapshot;
        }
        return snapshot;
      } catch (_) {
        return state;
      } finally {
        _inFlight = null;
      }
    }();
    _inFlight = run;
    return run;
  }
}

final aiLiveTelemetryProvider =
    NotifierProvider<AiLiveTelemetryNotifier, AiTelemetrySnapshot>(
      AiLiveTelemetryNotifier.new,
    );

@immutable
class AiDeepDiagnosticRecord {
  const AiDeepDiagnosticRecord({this.dualStack, this.sustained});

  final AiDualStackGoogleResult? dualStack;
  final AiSustainedProbeResult? sustained;

  AiDeepDiagnosticRecord copyWith({
    AiDualStackGoogleResult? dualStack,
    AiSustainedProbeResult? sustained,
  }) {
    return AiDeepDiagnosticRecord(
      dualStack: dualStack ?? this.dualStack,
      sustained: sustained ?? this.sustained,
    );
  }
}

@immutable
class AiDeepDiagnosticsState {
  const AiDeepDiagnosticsState({
    this.records = const {},
    this.loadingKeys = const {},
  });

  final Map<String, AiDeepDiagnosticRecord> records;
  final Set<String> loadingKeys;

  AiDeepDiagnosticsState copyWith({
    Map<String, AiDeepDiagnosticRecord>? records,
    Set<String>? loadingKeys,
  }) {
    return AiDeepDiagnosticsState(
      records: records ?? this.records,
      loadingKeys: loadingKeys ?? this.loadingKeys,
    );
  }
}

class AiDeepDiagnosticsNotifier extends Notifier<AiDeepDiagnosticsState> {
  @override
  AiDeepDiagnosticsState build() => const AiDeepDiagnosticsState();

  static String keyOf(int? profileId, String proxyName) =>
      purityTestKey(profileId ?? 0, proxyName);

  /// Runs an on-demand deep check (forced IPv4/IPv6 dual-stack Google region
  /// verification + 4-second sustained HTTP/2 keep-alive stability check +
  /// live OS telemetry & official vendor status refresh).
  Future<AiDeepDiagnosticRecord?> runDeepCheck({
    required String proxyName,
    int? profileId,
    int? previewProfileId,
  }) async {
    final effectiveProfileId =
        previewProfileId ??
        profileId ??
        ref.read(currentProfileIdProvider) ??
        0;
    final key = keyOf(effectiveProfileId, proxyName);
    if (state.loadingKeys.contains(key)) {
      return state.records[key];
    }
    state = state.copyWith(loadingKeys: {...state.loadingKeys, key});
    try {
      final core = ref.read(coreHandlerProvider);
      final (dualStack, sustained, _, _) = await (
        runGoogleDualStackProbe(
          core,
          proxyName,
          previewProfileId: previewProfileId,
        ),
        runSustainedAiStabilityProbe(
          core,
          proxyName,
          previewProfileId: previewProfileId,
        ),
        ref.read(aiLiveTelemetryProvider.notifier).refresh(),
        ref.read(aiOfficialStatusProvider.notifier).refreshIfStale(),
      ).wait;
      if (!ref.mounted) {
        return null;
      }
      final record = AiDeepDiagnosticRecord(
        dualStack: dualStack,
        sustained: sustained,
      );
      final nextRecords = Map<String, AiDeepDiagnosticRecord>.of(state.records)
        ..[key] = record;
      state = state.copyWith(records: Map.unmodifiable(nextRecords));

      // Reflect verified STACK_SPLIT / sustained jitter & loss back into the
      // cached ProxyPurity entry so ranking immediately benefits.
      final existing = proxyPurityLookup(
        ref.read(purityDataSourceProvider),
        effectiveProfileId,
        proxyName,
      );
      if (existing != null) {
        final merged = existing.copyWith(
          googleStackSplit: dualStack.isStackSplit || existing.googleStackSplit,
          agHandshakeMs: sustained.handshakeMs ?? existing.agHandshakeMs,
          agJitterMs: sustained.jitterMs ?? existing.agJitterMs,
          agLossPct: sustained.lossPct ?? existing.agLossPct,
          agH2Ok: sustained.ok ? sustained.isHttp2 : existing.agH2Ok,
          checkedAt: DateTime.now(),
        );
        ref.read(purityDataSourceProvider.notifier).setPurities([merged]);
      }
      return record;
    } finally {
      if (ref.mounted) {
        final nextLoading = Set<String>.of(state.loadingKeys)..remove(key);
        state = state.copyWith(loadingKeys: Set.unmodifiable(nextLoading));
      }
    }
  }
}

final aiDeepDiagnosticsProvider =
    NotifierProvider<AiDeepDiagnosticsNotifier, AiDeepDiagnosticsState>(
      AiDeepDiagnosticsNotifier.new,
    );

extension AiOfficialServiceStatusTrackExt on AiOfficialServiceStatus {
  bool isOutageForTrack(AiRoutingTrack track) {
    return switch (track) {
      AiRoutingTrack.antigravity || AiRoutingTrack.gemini => isGoogleOutage,
      AiRoutingTrack.openAi => isOpenAiOutage,
    };
  }
}
