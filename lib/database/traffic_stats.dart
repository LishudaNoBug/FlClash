part of 'database.dart';

typedef DailyHostDelta = ({int upload, int download, int connections});

@DataClassName('DailyTrafficRecord')
class DailyTraffics extends Table {
  @override
  String get tableName => 'daily_traffics';

  TextColumn get day => text()();

  IntColumn get upload => integer().withDefault(const Constant(0))();

  IntColumn get download => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {day};
}

@DataClassName('DailyDomainTrafficRecord')
class DailyDomainTraffics extends Table {
  @override
  String get tableName => 'daily_domain_traffics';

  TextColumn get day => text()();

  TextColumn get host => text()();

  IntColumn get upload => integer().withDefault(const Constant(0))();

  IntColumn get download => integer().withDefault(const Constant(0))();

  IntColumn get connections => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {day, host};
}

@DriftAccessor(tables: [DailyTraffics, DailyDomainTraffics])
class TrafficStatsDao extends DatabaseAccessor<Database>
    with _$TrafficStatsDaoMixin {
  TrafficStatsDao(super.attachedDatabase);

  static const maxHostsPerDay = 200;
  static const retentionDays = 365;

  Future<void> addDelta({
    required String day,
    int upload = 0,
    int download = 0,
    Map<String, DailyHostDelta> hostDeltas = const {},
    String? oldestKeptDay,
  }) {
    if (upload <= 0 && download <= 0 && hostDeltas.isEmpty) {
      return Future<void>.value();
    }
    return transaction(() async {
      if (upload > 0 || download > 0) {
        await into(dailyTraffics).insert(
          DailyTrafficsCompanion.insert(
            day: day,
            upload: Value(upload),
            download: Value(download),
          ),
          onConflict: DoUpdate(
            (old) => DailyTrafficsCompanion.custom(
              upload: old.upload + Variable(upload),
              download: old.download + Variable(download),
            ),
          ),
        );
      }
      if (hostDeltas.isNotEmpty) {
        await batch((b) {
          for (final MapEntry(key: host, value: delta) in hostDeltas.entries) {
            if (delta.upload <= 0 &&
                delta.download <= 0 &&
                delta.connections <= 0) {
              continue;
            }
            b.insert(
              dailyDomainTraffics,
              DailyDomainTrafficsCompanion.insert(
                day: day,
                host: host,
                upload: Value(delta.upload),
                download: Value(delta.download),
                connections: Value(delta.connections),
              ),
              onConflict:
                  DoUpdate<$DailyDomainTrafficsTable, DailyDomainTrafficRecord>(
                    (old) => DailyDomainTrafficsCompanion.custom(
                      upload: old.upload + Variable(delta.upload),
                      download: old.download + Variable(delta.download),
                      connections:
                          old.connections + Variable(delta.connections),
                    ),
                  ),
            );
          }
        });
        await _trimDayHosts(day);
      }
      if (oldestKeptDay != null) {
        await (delete(
          dailyTraffics,
        )..where((t) => t.day.isSmallerThanValue(oldestKeptDay))).go();
        await (delete(
          dailyDomainTraffics,
        )..where((t) => t.day.isSmallerThanValue(oldestKeptDay))).go();
      }
    });
  }

  Future<void> _trimDayHosts(String day) async {
    final excess =
        await (select(dailyDomainTraffics)
              ..where((t) => t.day.equals(day))
              ..orderBy([
                (t) => OrderingTerm.desc(t.upload + t.download),
                (t) => OrderingTerm.asc(t.host),
              ])
              ..limit(maxHostsPerDay, offset: maxHostsPerDay))
            .get();
    if (excess.isEmpty) {
      return;
    }
    final dropHosts = [for (final row in excess) row.host];
    await (delete(
      dailyDomainTraffics,
    )..where((t) => t.day.equals(day) & t.host.isIn(dropHosts))).go();
  }

  Future<List<DailyTrafficRecord>> queryDailyRange(
    String startDay,
    String endDay,
  ) {
    return (select(dailyTraffics)
          ..where((t) => t.day.isBetweenValues(startDay, endDay))
          ..orderBy([(t) => OrderingTerm.asc(t.day)]))
        .get();
  }

  Future<List<DailyDomainTrafficRecord>> queryTopHostsForDay(
    String day, {
    int limit = 50,
  }) {
    return (select(dailyDomainTraffics)
          ..where((t) => t.day.equals(day))
          ..orderBy([
            (t) => OrderingTerm.desc(t.upload + t.download),
            (t) => OrderingTerm.asc(t.host),
          ])
          ..limit(limit))
        .get();
  }

  Future<void> clearAll() {
    return transaction(() async {
      await delete(dailyDomainTraffics).go();
      await delete(dailyTraffics).go();
    });
  }
}
