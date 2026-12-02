part of 'database.dart';

@DataClassName('ProxyPurityRecord')
class ProxyPurities extends Table {
  @override
  String get tableName => 'proxy_purities';

  IntColumn get profileId => integer().withDefault(const Constant(0))();

  TextColumn get proxyName => text()();

  TextColumn get purity => text().map(const ProxyPurityConverter())();

  DateTimeColumn get checkedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {profileId, proxyName};
}

@DriftAccessor(tables: [ProxyPurities])
class ProxyPuritiesDao extends DatabaseAccessor<Database>
    with _$ProxyPuritiesDaoMixin {
  ProxyPuritiesDao(super.attachedDatabase);

  Expression<bool> _checkedWithin($ProxyPuritiesTable t, Duration maxAge) {
    final now = DateTime.now();
    return t.checkedAt.isBetweenValues(now.subtract(maxAge), now);
  }

  Future<List<ProxyPurity>> allFresh(Duration maxAge) async {
    final rows = await proxyPurities
        .readable((row) => row, where: (t) => _checkedWithin(t, maxAge))
        .get();
    return [
      for (final row in rows)
        row.purity.profileId == row.profileId
            ? row.purity
            : row.purity.copyWith(profileId: row.profileId),
    ];
  }

  Future<void> put(ProxyPurity purity, Duration maxAge) {
    return transaction(() async {
      await proxyPurities.remove((t) => _checkedWithin(t, maxAge).not());
      await proxyPurities.put(
        ProxyPuritiesCompanion.insert(
          profileId: Value(purity.profileId),
          proxyName: purity.proxyName,
          purity: purity,
          checkedAt: purity.checkedAt,
        ),
      );
    });
  }

  Future<void> deleteForProfile(int profileId) {
    return (delete(
      proxyPurities,
    )..where((t) => t.profileId.equals(profileId))).go();
  }

  Future<void> clear() => delete(proxyPurities).go();
}
