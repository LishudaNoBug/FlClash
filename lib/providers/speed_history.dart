import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' show join;

/// Speed trend granularities for the dashboard upload/download charts.
enum SpeedGranularity {
  realtime(label: '实时', stepSeconds: 1, defaultSlots: 30, rangeLabel: '近 30 秒'),
  sec30(label: '30秒', stepSeconds: 30, defaultSlots: 60, rangeLabel: '近 30 分钟'),
  min1(label: '1分', stepSeconds: 60, defaultSlots: 60, rangeLabel: '近 1 小时'),
  min5(label: '5分', stepSeconds: 300, defaultSlots: 72, rangeLabel: '近 6 小时');

  const SpeedGranularity({
    required this.label,
    required this.stepSeconds,
    required this.defaultSlots,
    required this.rangeLabel,
  });

  final String label;
  final int stepSeconds;
  final int defaultSlots;
  final String rangeLabel;

  bool get isRealtime => this == realtime;
}

/// One canonical natural 30-second bucket stored in memory and on disk.
class SpeedBucket {
  const SpeedBucket({
    required this.startEpochSec,
    required this.upBytes,
    required this.downBytes,
    required this.peakUp,
    required this.peakDown,
    required this.activeSeconds,
  });

  final int startEpochSec;
  final int upBytes;
  final int downBytes;
  final int peakUp;
  final int peakDown;
  final int activeSeconds;

  List<int> toCompactJson() => [
    startEpochSec,
    upBytes,
    downBytes,
    peakUp,
    peakDown,
    activeSeconds,
  ];

  static SpeedBucket? fromCompactJson(Object? raw) {
    if (raw is! List || raw.length < 6) {
      return null;
    }
    final start = _asInt(raw[0]);
    final up = _asInt(raw[1]);
    final down = _asInt(raw[2]);
    final peakUp = _asInt(raw[3]);
    final peakDown = _asInt(raw[4]);
    final active = _asInt(raw[5]);
    if (start == null ||
        up == null ||
        down == null ||
        peakUp == null ||
        peakDown == null ||
        active == null ||
        active <= 0) {
      return null;
    }
    return SpeedBucket(
      startEpochSec:
          (start ~/ SpeedHistoryStore.baseStepSeconds) *
          SpeedHistoryStore.baseStepSeconds,
      upBytes: math.max(0, up),
      downBytes: math.max(0, down),
      peakUp: math.max(0, peakUp),
      peakDown: math.max(0, peakDown),
      activeSeconds: active,
    );
  }

  static int? _asInt(Object? value) => switch (value) {
    final int v => v,
    final num v => v.round(),
    _ => null,
  };
}

/// One aggregated chart slot aligned to natural clock boundaries.
class SpeedTrendPoint {
  const SpeedTrendPoint({
    required this.startEpochSec,
    required this.stepSeconds,
    required this.avgBytesPerSec,
    required this.peakBytesPerSec,
    required this.volumeBytes,
    required this.activeSeconds,
    required this.isInProgress,
  });

  final int startEpochSec;
  final int stepSeconds;

  /// Null when no samples were recorded in this slot (app closed / stopped).
  final double? avgBytesPerSec;
  final int peakBytesPerSec;
  final int volumeBytes;
  final int activeSeconds;
  final bool isInProgress;

  bool get hasData => avgBytesPerSec != null;

  int get endEpochSec => startEpochSec + stepSeconds;
}

/// Natural-clock speed history store with 24-hour local persistence.
///
/// Aggregates 1-second traffic ticks into canonical 30-second natural buckets
/// (e.g., 10:00:00, 10:00:30), which cleanly compose into 30s, 1m, and 5m
/// views without drifting relative to app startup time.
class SpeedHistoryStore {
  SpeedHistoryStore({
    DateTime Function()? clock,
    Future<File?> Function()? fileResolver = _defaultFile,
  }) : _clock = clock ?? DateTime.now,
       _fileResolver = fileResolver;

  static const baseStepSeconds = 30;
  static const retentionSeconds = 24 * 3600;
  static const _fileName = 'speed_history.json';

  final DateTime Function() _clock;
  final Future<File?> Function()? _fileResolver;

  final Map<int, SpeedBucket> _buckets = {};
  int _revision = 0;
  int? _lastBucketStart;
  int _latestBucketStart = 0;
  bool _dirty = false;
  Future<void>? _activeLoad;
  Future<void>? _activeFlush;
  bool _loaded = false;

  int get revision => _revision;

  bool get isLoaded => _loaded;

  static Future<File?> _defaultFile() async {
    final homeDir = await appPath.homeDirPath;
    return File(join(homeDir, _fileName));
  }

  /// Records a single 1-second traffic sample into its natural 30-second slot.
  void record(Traffic traffic, {DateTime? at}) {
    final nowSec = (at ?? _clock()).millisecondsSinceEpoch ~/ 1000;
    final slotStart = (nowSec ~/ baseStepSeconds) * baseStepSeconds;
    final up = math.max(0, traffic.up.round());
    final down = math.max(0, traffic.down.round());
    final existing = _buckets[slotStart];
    if (existing == null) {
      _buckets[slotStart] = SpeedBucket(
        startEpochSec: slotStart,
        upBytes: up,
        downBytes: down,
        peakUp: up,
        peakDown: down,
        activeSeconds: 1,
      );
    } else {
      _buckets[slotStart] = SpeedBucket(
        startEpochSec: slotStart,
        upBytes: existing.upBytes + up,
        downBytes: existing.downBytes + down,
        peakUp: math.max(existing.peakUp, up),
        peakDown: math.max(existing.peakDown, down),
        activeSeconds: existing.activeSeconds + 1,
      );
    }
    _latestBucketStart = math.max(_latestBucketStart, slotStart);
    _prune(_latestBucketStart);
    _dirty = true;
    _revision++;
    final previous = _lastBucketStart;
    _lastBucketStart = slotStart;
    if (previous != null && previous != slotStart) {
      unawaited(flush());
    }
  }

  /// Replaces or merges buckets directly (primarily for testing).
  void seedBuckets(Iterable<SpeedBucket> buckets) {
    _buckets.clear();
    for (final bucket in buckets) {
      _buckets[bucket.startEpochSec] = bucket;
    }
    _revision++;
  }

  void _prune(int referenceSlotStart) {
    final cutoff = referenceSlotStart - retentionSeconds;
    _buckets.removeWhere((start, _) => start < cutoff);
  }

  /// Maximum backward pan offset (in slots) that still reaches recorded data.
  int maxPanOffsetSlots(SpeedGranularity granularity, {DateTime? at}) {
    if (granularity.isRealtime || _buckets.isEmpty) {
      return 0;
    }
    final nowSec = (at ?? _clock()).millisecondsSinceEpoch ~/ 1000;
    final step = granularity.stepSeconds;
    final currentSlotStart = (nowSec ~/ step) * step;
    final defaultFirstSlot =
        currentSlotStart - (granularity.defaultSlots - 1) * step;
    var earliest = _buckets.keys.first;
    for (final key in _buckets.keys) {
      if (key < earliest) {
        earliest = key;
      }
    }
    final earliestAligned = (earliest ~/ step) * step;
    if (earliestAligned >= defaultFirstSlot) {
      return 0;
    }
    final needed = (defaultFirstSlot - earliestAligned) ~/ step;
    final hardMax = math.max(
      0,
      (retentionSeconds ~/ step) - granularity.defaultSlots,
    );
    return math.min(needed, hardMax);
  }

  /// Queries an ordered series of natural-clock slots for [granularity].
  List<SpeedTrendPoint> querySeries({
    required SpeedGranularity granularity,
    required bool isUpload,
    int offsetSlots = 0,
    DateTime? at,
  }) {
    final nowSec = (at ?? _clock()).millisecondsSinceEpoch ~/ 1000;
    final step = granularity.stepSeconds;
    final count = granularity.defaultSlots;
    final currentSlotStart = (nowSec ~/ step) * step;
    final safeOffset = math.max(0, offsetSlots);
    final endSlotStart = currentSlotStart - safeOffset * step;
    final startSlotStart = endSlotStart - (count - 1) * step;
    final points = <SpeedTrendPoint>[];
    for (var i = 0; i < count; i++) {
      final slotStart = startSlotStart + i * step;
      final slotEnd = slotStart + step;
      var totalBytes = 0;
      var peak = 0;
      var activeSeconds = 0;
      for (
        var bStart = slotStart;
        bStart < slotEnd;
        bStart += baseStepSeconds
      ) {
        final bucket = _buckets[bStart];
        if (bucket == null) {
          continue;
        }
        totalBytes += isUpload ? bucket.upBytes : bucket.downBytes;
        peak = math.max(peak, isUpload ? bucket.peakUp : bucket.peakDown);
        activeSeconds += bucket.activeSeconds;
      }
      final inProgress = slotStart == currentSlotStart;
      points.add(
        SpeedTrendPoint(
          startEpochSec: slotStart,
          stepSeconds: step,
          avgBytesPerSec: activeSeconds > 0 ? totalBytes / activeSeconds : null,
          peakBytesPerSec: peak,
          volumeBytes: totalBytes,
          activeSeconds: activeSeconds,
          isInProgress: inProgress,
        ),
      );
    }
    return points;
  }

  Future<void> load() {
    final existing = _activeLoad;
    if (existing != null) {
      return existing;
    }
    final future = _loadOnce();
    _activeLoad = future;
    return future.whenComplete(() {
      if (identical(_activeLoad, future)) {
        _activeLoad = null;
      }
    });
  }

  Future<void> _loadOnce() async {
    _loaded = true;
    final resolver = _fileResolver;
    if (resolver == null) {
      return;
    }
    try {
      final file = await resolver();
      if (file == null || !await file.exists()) {
        return;
      }
      final rawText = await file.readAsString();
      if (rawText.trim().isEmpty) {
        return;
      }
      final decoded = jsonDecode(rawText);
      if (decoded is! List) {
        return;
      }
      final nowSec = _clock().millisecondsSinceEpoch ~/ 1000;
      final cutoff =
          ((nowSec ~/ baseStepSeconds) * baseStepSeconds) - retentionSeconds;
      var changed = false;
      for (final item in decoded) {
        final bucket = SpeedBucket.fromCompactJson(item);
        if (bucket == null || bucket.startEpochSec < cutoff) {
          continue;
        }
        final existing = _buckets[bucket.startEpochSec];
        if (existing == null) {
          _buckets[bucket.startEpochSec] = bucket;
        } else {
          // Merge loaded historical samples with any ticks recorded before load finished.
          _buckets[bucket.startEpochSec] = SpeedBucket(
            startEpochSec: bucket.startEpochSec,
            upBytes: existing.upBytes + bucket.upBytes,
            downBytes: existing.downBytes + bucket.downBytes,
            peakUp: math.max(existing.peakUp, bucket.peakUp),
            peakDown: math.max(existing.peakDown, bucket.peakDown),
            activeSeconds: existing.activeSeconds + bucket.activeSeconds,
          );
        }
        changed = true;
      }
      if (changed) {
        _revision++;
      }
    } catch (error) {
      commonPrint.log(
        'Failed to load speed history: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
    }
  }

  Future<void> flush() async {
    final inFlightLoad = _activeLoad;
    if (inFlightLoad != null) {
      await inFlightLoad;
    }
    final resolver = _fileResolver;
    if (resolver == null) {
      _dirty = false;
      return;
    }
    while (true) {
      final inFlight = _activeFlush;
      if (inFlight != null) {
        await inFlight;
        if (!_dirty) {
          return;
        }
        continue;
      }
      if (!_dirty) {
        return;
      }
      final future = _writeSnapshot(resolver);
      _activeFlush = future;
      try {
        await future;
      } finally {
        if (identical(_activeFlush, future)) {
          _activeFlush = null;
        }
      }
      if (!_dirty) {
        return;
      }
    }
  }

  Future<void> _writeSnapshot(Future<File?> Function() resolver) async {
    final snapshotRevision = _revision;
    try {
      final file = await resolver();
      if (file == null) {
        _dirty = false;
        return;
      }
      final keys = _buckets.keys.toList()..sort();
      final payload = [for (final key in keys) _buckets[key]!.toCompactJson()];
      await file.parent.create(recursive: true);
      final tempFile = File('${file.path}.tmp');
      await tempFile.writeAsString(jsonEncode(payload));
      await tempFile.rename(file.path);
      if (_revision == snapshotRevision) {
        _dirty = false;
      }
    } catch (error) {
      commonPrint.log(
        'Failed to save speed history: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
      _dirty = false;
    }
  }
}

class SpeedHistoryNotifier extends Notifier<int> {
  SpeedHistoryNotifier([SpeedHistoryStore? store])
    : _store = store ?? SpeedHistoryStore();

  final SpeedHistoryStore _store;

  SpeedHistoryStore get store => _store;

  @override
  int build() => _store.revision;

  void record(Traffic traffic, {DateTime? at}) {
    _store.record(traffic, at: at);
    state = _store.revision;
  }

  void seedBuckets(Iterable<SpeedBucket> buckets) {
    _store.seedBuckets(buckets);
    state = _store.revision;
  }

  int maxPanOffsetSlots(SpeedGranularity granularity, {DateTime? at}) =>
      _store.maxPanOffsetSlots(granularity, at: at);

  List<SpeedTrendPoint> querySeries({
    required SpeedGranularity granularity,
    required bool isUpload,
    int offsetSlots = 0,
    DateTime? at,
  }) => _store.querySeries(
    granularity: granularity,
    isUpload: isUpload,
    offsetSlots: offsetSlots,
    at: at,
  );

  Future<void> load() async {
    await _store.load();
    if (!ref.mounted) {
      return;
    }
    state = _store.revision;
  }

  Future<void> flush() => _store.flush();
}

final speedHistoryProvider = NotifierProvider<SpeedHistoryNotifier, int>(
  SpeedHistoryNotifier.new,
);

class SpeedChartGranularityNotifier extends Notifier<SpeedGranularity> {
  @override
  SpeedGranularity build() => SpeedGranularity.min1;

  void select(SpeedGranularity granularity) {
    if (state == granularity) {
      return;
    }
    state = granularity;
    ref.read(speedChartPanOffsetProvider.notifier).reset();
  }
}

final speedChartGranularityProvider =
    NotifierProvider<SpeedChartGranularityNotifier, SpeedGranularity>(
      SpeedChartGranularityNotifier.new,
    );

class SpeedChartPanOffsetNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void setOffset(int offset, {required int maxOffset}) {
    final upper = math.max(0, maxOffset);
    final clamped = offset < 0 ? 0 : (offset > upper ? upper : offset);
    if (state != clamped) {
      state = clamped;
    }
  }

  void panBy(int deltaSlots, {required int maxOffset}) {
    setOffset(state + deltaSlots, maxOffset: maxOffset);
  }

  void reset() {
    if (state != 0) {
      state = 0;
    }
  }
}

final speedChartPanOffsetProvider =
    NotifierProvider<SpeedChartPanOffsetNotifier, int>(
      SpeedChartPanOffsetNotifier.new,
    );
