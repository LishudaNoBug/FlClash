import 'package:drift/native.dart';
import 'package:fl_clash/database/database.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/traffic_statistics.dart';
import 'package:flutter_test/flutter_test.dart';

TrackerInfo _tracker(
  String id, {
  String host = 'example.com',
  String destinationIP = '93.184.216.34',
  String process = 'chrome.exe',
  List<String> chains = const ['HK-01', 'Proxy'],
  String rule = 'DOMAIN-SUFFIX',
  String rulePayload = 'example.com',
  int upload = 0,
  int download = 0,
  DateTime? start,
}) => TrackerInfo(
  id: id,
  upload: upload,
  download: download,
  start: start ?? DateTime(2026, 11, 24, 10),
  metadata: Metadata(
    host: host,
    destinationIP: destinationIP,
    process: process,
  ),
  chains: chains,
  rule: rule,
  rulePayload: rulePayload,
);

void main() {
  late Database db;

  setUp(() {
    db = Database(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'aggregates session traffic across all dimensions without double count',
    () {
      final now = DateTime(2026, 11, 24, 12);
      final store = TrafficStatisticsStore(
        daoResolver: () => db.trafficStatsDao,
        clock: () => now,
      );

      store.recordRequest(
        _tracker(
          'c1',
          host: 'video.example.com',
          process: 'chrome.exe',
          chains: const ['JP-01', 'Proxy'],
          rule: 'DOMAIN-SUFFIX',
          rulePayload: 'example.com',
          upload: 100,
          download: 500,
        ),
      );
      store.recordRequest(
        _tracker(
          'c2',
          host: 'api.example.com',
          process: 'code.exe',
          chains: const ['DIRECT'],
          rule: 'MATCH',
          rulePayload: '',
        ),
      );

      store.recordRequestTraffic({
        'c1': (upload: 300, download: 2500),
        'c2': (upload: 400, download: 600),
      });
      store.recordRequestTraffic({'c1': (upload: 300, download: 2500)});

      final snap = store.snapshot;
      expect(snap.sessionUpload, 700);
      expect(snap.sessionDownload, 3100);
      expect(snap.sessionConnections, 2);

      final byHost = store.rankedBy(TrafficStatsDimension.host);
      expect(byHost.map((e) => e.key), [
        'video.example.com',
        'api.example.com',
      ]);
      expect(byHost.first.total, 2800);
      expect(byHost.last.total, 1000);

      final byProcess = store.rankedBy(TrafficStatsDimension.process);
      expect(byProcess.map((e) => e.key), ['chrome.exe', 'code.exe']);

      final byProxy = store.rankedBy(TrafficStatsDimension.proxy);
      expect(byProxy.map((e) => e.key), ['JP-01', 'DIRECT']);

      final byRule = store.rankedBy(TrafficStatsDimension.rule);
      expect(byRule.map((e) => e.key), ['DOMAIN-SUFFIX(example.com)', 'MATCH']);

      final topConns = store.topConnections();
      expect(topConns.map((c) => c.id), ['c1', 'c2']);
      expect(topConns.first.download, 2500);
    },
  );

  test(
    'resetSession clears session rankings while preserving active baselines',
    () {
      final now = DateTime(2026, 11, 24, 12);
      final store = TrafficStatisticsStore(
        daoResolver: () => db.trafficStatsDao,
        clock: () => now,
      );

      store.recordRequest(_tracker('c1', host: 'a.com'));
      store.recordRequestTraffic({'c1': (upload: 1000, download: 5000)});

      store.resetSession();
      expect(store.snapshot.sessionTotal, 0);
      expect(store.rankedBy(TrafficStatsDimension.host), isEmpty);

      store.recordRequestTraffic({'c1': (upload: 1200, download: 5800)});
      expect(store.snapshot.sessionUpload, 200);
      expect(store.snapshot.sessionDownload, 800);
      expect(store.rankedBy(TrafficStatsDimension.host).single.total, 1000);
    },
  );

  test(
    'persists daily totals and top hosts and fills zero days in range',
    () async {
      var now = DateTime(2026, 11, 22, 10);
      final store = TrafficStatisticsStore(
        daoResolver: () => db.trafficStatsDao,
        clock: () => now,
      );

      store.recordRequest(_tracker('d1', host: 'cdn.alpha.test'));
      store.recordRequestTraffic({'d1': (upload: 1000, download: 9000)});
      await store.flush();

      now = DateTime(2026, 11, 24, 15);
      store.recordRequest(_tracker('d2', host: 'stream.beta.test'));
      store.recordRequest(_tracker('d3', host: 'small.gamma.test'));
      store.recordRequestTraffic({
        'd2': (upload: 2000, download: 18000),
        'd3': (upload: 100, download: 200),
      });

      final series = await store.loadDailySeries(3);
      expect(series.map((p) => p.day), [
        '2026-11-22',
        '2026-11-23',
        '2026-11-24',
      ]);
      expect(series[0].total, 10000);
      expect(series[1].total, 0);
      expect(series[2].total, 20300);

      final day24Hosts = await store.loadTopHostsForDay('2026-11-24');
      expect(day24Hosts.map((e) => e.key), [
        'stream.beta.test',
        'small.gamma.test',
      ]);
      expect(day24Hosts.first.download, 18000);

      final day22Hosts = await store.loadTopHostsForDay('2026-11-22');
      expect(day22Hosts.single.key, 'cdn.alpha.test');

      await store.clearDailyHistory();
      final cleared = await store.loadDailySeries(3);
      expect(cleared.every((p) => p.total == 0), isTrue);
    },
  );

  test(
    'recordTotalTraffic catches up missed background bytes without double count',
    () async {
      final now = DateTime(2026, 11, 24, 12);
      final store = TrafficStatisticsStore(
        daoResolver: () => db.trafficStatsDao,
        clock: () => now,
      );

      store.recordRequest(_tracker('c1', host: 'a.test'));
      store.recordRequestTraffic({'c1': (upload: 100, download: 500)});
      store.recordTotalTraffic(const Traffic(up: 100, down: 500));

      store.recordTotalTraffic(const Traffic(up: 350, down: 1500));

      final series = await store.loadDailySeries(1);
      expect(series.single.upload, 350);
      expect(series.single.download, 1500);
    },
  );

  test('bounds tracked connections and top connections maps', () {
    final store = TrafficStatisticsStore(
      daoResolver: () => null,
      maxTrackedConnections: 5,
      maxTopConnections: 3,
    );
    for (var i = 0; i < 10; i++) {
      store.recordRequest(
        _tracker('c$i', host: 'h$i.test', download: (i + 1) * 100),
      );
    }
    final top = store.topConnections();
    expect(top.length, lessThanOrEqualTo(6));
    expect(top.first.id, 'c9');
  });
}
