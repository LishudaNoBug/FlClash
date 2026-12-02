import 'dart:async';
import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/database/database.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum TrafficStatsDimension { host, process, proxy, rule, connection }

class TrafficAggregateEntry {
  const TrafficAggregateEntry({
    required this.key,
    required this.upload,
    required this.download,
    required this.connections,
  });

  final String key;
  final int upload;
  final int download;
  final int connections;

  int get total => upload + download;
}

class DailyTrafficPoint {
  const DailyTrafficPoint({
    required this.day,
    required this.date,
    required this.upload,
    required this.download,
  });

  final String day;
  final DateTime date;
  final int upload;
  final int download;

  int get total => upload + download;
}

class TodayTrafficOverview {
  const TodayTrafficOverview({
    required this.day,
    required this.upload,
    required this.download,
    required this.topHosts,
  });

  final String day;
  final int upload;
  final int download;
  final List<TrafficAggregateEntry> topHosts;

  int get total => upload + download;
}

class TrafficStatisticsState {
  const TrafficStatisticsState({
    this.revision = 0,
    this.sessionUpload = 0,
    this.sessionDownload = 0,
    this.sessionConnections = 0,
  });

  final int revision;
  final int sessionUpload;
  final int sessionDownload;
  final int sessionConnections;

  int get sessionTotal => sessionUpload + sessionDownload;
}

String trafficDayKey(DateTime time) {
  final local = time.toLocal();
  final y = local.year.toString().padLeft(4, '0');
  final m = local.month.toString().padLeft(2, '0');
  final d = local.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

DateTime parseTrafficDayKey(String day) {
  final parts = day.split('-');
  return DateTime(
    int.parse(parts[0]),
    int.parse(parts[1]),
    int.parse(parts[2]),
  );
}

class _MutableAggregate {
  int upload = 0;
  int download = 0;
  int connections = 0;

  void add(int up, int down, [int count = 0]) {
    upload += up;
    download += down;
    connections += count;
  }
}

class _TrackedConnection {
  _TrackedConnection({
    required this.host,
    required this.process,
    required this.proxy,
    required this.rule,
    required this.upload,
    required this.download,
  });

  final String host;
  final String process;
  final String proxy;
  final String rule;
  int upload;
  int download;
}

class _PendingDay {
  int upload = 0;
  int download = 0;
  final hosts = <String, _MutableAggregate>{};

  bool get isEmpty => upload == 0 && download == 0 && hosts.isEmpty;
}

class TrafficStatisticsStore {
  TrafficStatisticsStore({
    TrafficStatsDao? Function()? daoResolver,
    DateTime Function()? clock,
    this.maxTrackedConnections = 4096,
    this.maxTopConnections = 300,
  }) : _daoResolver = daoResolver ?? _defaultDao,
       _clock = clock ?? DateTime.now;

  static TrafficStatsDao? _defaultDao() {
    try {
      return database.trafficStatsDao;
    } catch (_) {
      return null;
    }
  }

  final TrafficStatsDao? Function() _daoResolver;
  final DateTime Function() _clock;
  final int maxTrackedConnections;
  final int maxTopConnections;

  final _tracked = <String, _TrackedConnection>{};
  final _byHost = <String, _MutableAggregate>{};
  final _byProcess = <String, _MutableAggregate>{};
  final _byProxy = <String, _MutableAggregate>{};
  final _byRule = <String, _MutableAggregate>{};
  final _connections = <String, TrackerInfo>{};
  final _pendingDaily = <String, _PendingDay>{};

  int _revision = 0;
  int _sessionUpload = 0;
  int _sessionDownload = 0;
  int _sessionConnections = 0;

  Traffic? _lastCoreTotal;
  int _trackedUpSinceCore = 0;
  int _trackedDownSinceCore = 0;
  String? _activeDay;
  Future<void>? _flushInFlight;

  TrafficStatisticsState get snapshot => TrafficStatisticsState(
    revision: _revision,
    sessionUpload: _sessionUpload,
    sessionDownload: _sessionDownload,
    sessionConnections: _sessionConnections,
  );

  bool get hasPendingDaily =>
      _pendingDaily.values.any((pending) => !pending.isEmpty);

  void recordRequest(TrackerInfo info) {
    final host = info.title.trim();
    final process = info.metadata.process.trim();
    final proxy = (info.chains.firstOrNull ?? '').trim();
    final rule = info.ruleText.trim();
    final up = math.max(0, info.upload);
    final down = math.max(0, info.download);

    _tracked.remove(info.id);
    _tracked[info.id] = _TrackedConnection(
      host: host,
      process: process,
      proxy: proxy,
      rule: rule,
      upload: up,
      download: down,
    );
    while (_tracked.length > maxTrackedConnections) {
      _tracked.remove(_tracked.keys.first);
    }

    _connections[info.id] = info;
    if (_connections.length > maxTopConnections * 2) {
      _pruneConnections();
    }

    _sessionConnections++;
    _sessionUpload += up;
    _sessionDownload += down;
    _trackedUpSinceCore += up;
    _trackedDownSinceCore += down;

    _addTo(_byHost, host, up, down, 1);
    _addTo(_byProcess, process, up, down, 1);
    _addTo(_byProxy, proxy, up, down, 1);
    _addTo(_byRule, rule, up, down, 1);

    final day = _currentDay();
    final pending = _pendingDaily.putIfAbsent(day, _PendingDay.new);
    pending.upload += up;
    pending.download += down;
    if (host.isNotEmpty) {
      _addTo(pending.hosts, host, up, down, 1);
    }
    _revision++;
  }

  void recordRequestTraffic(Map<String, RequestTraffic> traffic) {
    if (traffic.isEmpty) {
      return;
    }
    final day = _currentDay();
    var changed = false;
    for (final MapEntry(key: id, value: item) in traffic.entries) {
      final tracked = _tracked.remove(id);
      if (tracked == null) {
        continue;
      }
      _tracked[id] = tracked;
      final du = math.max(0, item.upload - tracked.upload);
      final dd = math.max(0, item.download - tracked.download);
      tracked.upload = math.max(tracked.upload, item.upload);
      tracked.download = math.max(tracked.download, item.download);
      if (_connections[id] case final existing?) {
        _connections[id] = existing.copyWith(
          upload: tracked.upload,
          download: tracked.download,
        );
      }
      if (du == 0 && dd == 0) {
        continue;
      }
      changed = true;
      _sessionUpload += du;
      _sessionDownload += dd;
      _trackedUpSinceCore += du;
      _trackedDownSinceCore += dd;

      _addTo(_byHost, tracked.host, du, dd);
      _addTo(_byProcess, tracked.process, du, dd);
      _addTo(_byProxy, tracked.proxy, du, dd);
      _addTo(_byRule, tracked.rule, du, dd);

      final pending = _pendingDaily.putIfAbsent(day, _PendingDay.new);
      pending.upload += du;
      pending.download += dd;
      if (tracked.host.isNotEmpty) {
        _addTo(pending.hosts, tracked.host, du, dd);
      }
    }
    if (changed) {
      _revision++;
    }
  }

  /// Credits daily totals transferred while no request listener was attached.
  void recordTotalTraffic(Traffic total) {
    final prev = _lastCoreTotal;
    _lastCoreTotal = total;
    final int coreDu;
    final int coreDd;
    if (prev == null) {
      coreDu = math.max(0, total.up.toInt());
      coreDd = math.max(0, total.down.toInt());
    } else if (total.up >= prev.up && total.down >= prev.down) {
      coreDu = (total.up - prev.up).toInt();
      coreDd = (total.down - prev.down).toInt();
    } else {
      coreDu = math.max(0, total.up.toInt());
      coreDd = math.max(0, total.down.toInt());
    }
    final missedUp = math.max(0, coreDu - _trackedUpSinceCore);
    final missedDown = math.max(0, coreDd - _trackedDownSinceCore);
    _trackedUpSinceCore = 0;
    _trackedDownSinceCore = 0;
    if (missedUp == 0 && missedDown == 0) {
      return;
    }
    final day = _currentDay();
    final pending = _pendingDaily.putIfAbsent(day, _PendingDay.new);
    pending.upload += missedUp;
    pending.download += missedDown;
    _revision++;
  }

  void resetSession({bool resetCoreBaseline = false}) {
    _byHost.clear();
    _byProcess.clear();
    _byProxy.clear();
    _byRule.clear();
    _connections.clear();
    _sessionUpload = 0;
    _sessionDownload = 0;
    _sessionConnections = 0;
    if (resetCoreBaseline) {
      _tracked.clear();
      _lastCoreTotal = null;
      _trackedUpSinceCore = 0;
      _trackedDownSinceCore = 0;
    }
    _revision++;
  }

  List<TrafficAggregateEntry> rankedBy(TrafficStatsDimension dimension) {
    final source = switch (dimension) {
      TrafficStatsDimension.host => _byHost,
      TrafficStatsDimension.process => _byProcess,
      TrafficStatsDimension.proxy => _byProxy,
      TrafficStatsDimension.rule => _byRule,
      TrafficStatsDimension.connection => const <String, _MutableAggregate>{},
    };
    final entries = [
      for (final MapEntry(:key, :value) in source.entries)
        TrafficAggregateEntry(
          key: key,
          upload: value.upload,
          download: value.download,
          connections: value.connections,
        ),
    ];
    entries.sort((a, b) {
      final byTotal = b.total.compareTo(a.total);
      if (byTotal != 0) {
        return byTotal;
      }
      final byCount = b.connections.compareTo(a.connections);
      if (byCount != 0) {
        return byCount;
      }
      return a.key.compareTo(b.key);
    });
    return entries;
  }

  List<TrackerInfo> topConnections() {
    final items = _connections.values.toList();
    items.sort((a, b) {
      final byTotal = (b.upload + b.download).compareTo(a.upload + a.download);
      if (byTotal != 0) {
        return byTotal;
      }
      return b.start.compareTo(a.start);
    });
    return items;
  }

  Future<void> flush() async {
    final active = _flushInFlight;
    if (active != null) {
      await active;
      if (!hasPendingDaily) {
        return;
      }
    }
    final operation = _flushOnce();
    _flushInFlight = operation;
    try {
      await operation;
    } finally {
      if (identical(_flushInFlight, operation)) {
        _flushInFlight = null;
      }
    }
  }

  Future<void> _flushOnce() async {
    final dao = _daoResolver();
    if (dao == null || !hasPendingDaily) {
      return;
    }
    final batch = Map<String, _PendingDay>.from(_pendingDaily);
    _pendingDaily.clear();
    final cutoff = trafficDayKey(
      _clock().subtract(const Duration(days: TrafficStatsDao.retentionDays)),
    );
    try {
      for (final MapEntry(key: day, value: pending) in batch.entries) {
        if (pending.isEmpty) {
          continue;
        }
        await dao.addDelta(
          day: day,
          upload: pending.upload,
          download: pending.download,
          hostDeltas: {
            for (final MapEntry(key: host, value: agg) in pending.hosts.entries)
              host: (
                upload: agg.upload,
                download: agg.download,
                connections: agg.connections,
              ),
          },
          oldestKeptDay: cutoff,
        );
      }
    } catch (error) {
      for (final MapEntry(key: day, value: pending) in batch.entries) {
        final target = _pendingDaily.putIfAbsent(day, _PendingDay.new);
        target.upload += pending.upload;
        target.download += pending.download;
        for (final MapEntry(key: host, value: agg) in pending.hosts.entries) {
          _addTo(target.hosts, host, agg.upload, agg.download, agg.connections);
        }
      }
      commonPrint.log(
        'Traffic statistics flush failed: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
    }
  }

  Future<List<DailyTrafficPoint>> loadDailySeries(int days) async {
    await flush();
    final today = _clock().toLocal();
    final endDate = DateTime(today.year, today.month, today.day);
    final startDate = endDate.subtract(Duration(days: days - 1));
    final startKey = trafficDayKey(startDate);
    final endKey = trafficDayKey(endDate);

    final byDay = <String, ({int upload, int download})>{};
    final dao = _daoResolver();
    if (dao != null) {
      final rows = await dao.queryDailyRange(startKey, endKey);
      for (final row in rows) {
        byDay[row.day] = (upload: row.upload, download: row.download);
      }
    }
    for (final MapEntry(key: day, value: pending) in _pendingDaily.entries) {
      if (day.compareTo(startKey) < 0 || day.compareTo(endKey) > 0) {
        continue;
      }
      final existing = byDay[day];
      byDay[day] = (
        upload: (existing?.upload ?? 0) + pending.upload,
        download: (existing?.download ?? 0) + pending.download,
      );
    }

    return [
      for (var i = 0; i < days; i++)
        () {
          final date = startDate.add(Duration(days: i));
          final key = trafficDayKey(date);
          final totals = byDay[key];
          return DailyTrafficPoint(
            day: key,
            date: date,
            upload: totals?.upload ?? 0,
            download: totals?.download ?? 0,
          );
        }(),
    ];
  }

  Future<List<TrafficAggregateEntry>> loadTopHostsForDay(
    String day, {
    int limit = 50,
  }) async {
    await flush();
    final merged = <String, _MutableAggregate>{};
    final dao = _daoResolver();
    if (dao != null) {
      final rows = await dao.queryTopHostsForDay(day, limit: limit);
      for (final row in rows) {
        _addTo(merged, row.host, row.upload, row.download, row.connections);
      }
    }
    if (_pendingDaily[day] case final pending?) {
      for (final MapEntry(key: host, value: agg) in pending.hosts.entries) {
        _addTo(merged, host, agg.upload, agg.download, agg.connections);
      }
    }
    final entries = [
      for (final MapEntry(:key, :value) in merged.entries)
        TrafficAggregateEntry(
          key: key,
          upload: value.upload,
          download: value.download,
          connections: value.connections,
        ),
    ];
    entries.sort((a, b) {
      final byTotal = b.total.compareTo(a.total);
      if (byTotal != 0) {
        return byTotal;
      }
      return a.key.compareTo(b.key);
    });
    if (entries.length > limit) {
      return entries.sublist(0, limit);
    }
    return entries;
  }

  /// Reads today's total and top hosts without forcing a SQLite write flush,
  /// merging persisted rows with live in-memory deltas.
  Future<TodayTrafficOverview> loadTodayOverview({int limit = 3}) async {
    final day = trafficDayKey(_clock());
    var upload = 0;
    var download = 0;
    final merged = <String, _MutableAggregate>{};
    final dao = _daoResolver();
    if (dao != null) {
      final dailyRows = await dao.queryDailyRange(day, day);
      for (final row in dailyRows) {
        upload += row.upload;
        download += row.download;
      }
      final hostRows = await dao.queryTopHostsForDay(
        day,
        limit: math.max(limit * 4, 20),
      );
      for (final row in hostRows) {
        _addTo(merged, row.host, row.upload, row.download, row.connections);
      }
    }
    if (_pendingDaily[day] case final pending?) {
      upload += pending.upload;
      download += pending.download;
      for (final MapEntry(key: host, value: agg) in pending.hosts.entries) {
        _addTo(merged, host, agg.upload, agg.download, agg.connections);
      }
    }
    final entries = [
      for (final MapEntry(:key, :value) in merged.entries)
        if (value.upload + value.download > 0)
          TrafficAggregateEntry(
            key: key,
            upload: value.upload,
            download: value.download,
            connections: value.connections,
          ),
    ];
    entries.sort((a, b) {
      final byTotal = b.total.compareTo(a.total);
      if (byTotal != 0) {
        return byTotal;
      }
      final byConnections = b.connections.compareTo(a.connections);
      if (byConnections != 0) {
        return byConnections;
      }
      return a.key.compareTo(b.key);
    });
    return TodayTrafficOverview(
      day: day,
      upload: upload,
      download: download,
      topHosts: entries.length > limit ? entries.sublist(0, limit) : entries,
    );
  }

  Future<void> clearDailyHistory() async {
    _pendingDaily.clear();
    final dao = _daoResolver();
    if (dao != null) {
      await dao.clearAll();
    }
    _revision++;
  }

  String _currentDay() {
    final day = trafficDayKey(_clock());
    final previous = _activeDay;
    _activeDay = day;
    if (previous != null && previous != day && hasPendingDaily) {
      unawaited(flush());
    }
    return day;
  }

  void _addTo(
    Map<String, _MutableAggregate> target,
    String key,
    int up,
    int down, [
    int count = 0,
  ]) {
    final aggregate = target.putIfAbsent(key, _MutableAggregate.new);
    aggregate.add(up, down, count);
  }

  void _pruneConnections() {
    final ranked = topConnections();
    _connections
      ..clear()
      ..addEntries(
        ranked
            .take(maxTopConnections)
            .map((entry) => MapEntry(entry.id, entry)),
      );
  }
}

const _dailyFlushInterval = Duration(seconds: 30);

class TrafficStatisticsNotifier extends Notifier<TrafficStatisticsState> {
  TrafficStatisticsNotifier([TrafficStatisticsStore? store])
    : _store = store ?? TrafficStatisticsStore();

  final TrafficStatisticsStore _store;
  Timer? _flushTimer;

  @override
  TrafficStatisticsState build() {
    ref.onDispose(() {
      _flushTimer?.cancel();
      _flushTimer = null;
    });
    return _store.snapshot;
  }

  void _scheduleFlush() {
    if (_flushTimer != null || !_store.hasPendingDaily) {
      return;
    }
    _flushTimer = Timer(_dailyFlushInterval, () {
      _flushTimer = null;
      if (_store.hasPendingDaily) {
        unawaited(_store.flush());
      }
    });
  }

  void recordRequest(TrackerInfo info) {
    _store.recordRequest(info);
    _scheduleFlush();
    _publish();
  }

  void recordRequestTraffic(Map<String, RequestTraffic> traffic) {
    final prev = _store.snapshot.revision;
    _store.recordRequestTraffic(traffic);
    if (_store.snapshot.revision != prev) {
      _scheduleFlush();
      _publish();
    }
  }

  void recordTotalTraffic(Traffic total) {
    final prev = _store.snapshot.revision;
    _store.recordTotalTraffic(total);
    if (_store.snapshot.revision != prev) {
      _scheduleFlush();
      _publish();
    }
  }

  void resetSession({bool resetCoreBaseline = false}) {
    _store.resetSession(resetCoreBaseline: resetCoreBaseline);
    _publish();
  }

  Future<void> flush() {
    _flushTimer?.cancel();
    _flushTimer = null;
    return _store.flush();
  }

  List<TrafficAggregateEntry> rankedBy(TrafficStatsDimension dimension) =>
      _store.rankedBy(dimension);

  List<TrackerInfo> topConnections() => _store.topConnections();

  Future<List<DailyTrafficPoint>> loadDailySeries(int days) {
    _flushTimer?.cancel();
    _flushTimer = null;
    return _store.loadDailySeries(days);
  }

  Future<List<TrafficAggregateEntry>> loadTopHostsForDay(
    String day, {
    int limit = 50,
  }) => _store.loadTopHostsForDay(day, limit: limit);

  Future<TodayTrafficOverview> loadTodayOverview({int limit = 3}) =>
      _store.loadTodayOverview(limit: limit);

  Future<void> clearDailyHistory() async {
    _flushTimer?.cancel();
    _flushTimer = null;
    await _store.clearDailyHistory();
    _publish();
  }

  void _publish() {
    if (!ref.mounted) {
      return;
    }
    state = _store.snapshot;
  }
}

final trafficStatisticsProvider =
    NotifierProvider<TrafficStatisticsNotifier, TrafficStatisticsState>(
      TrafficStatisticsNotifier.new,
    );
