import 'package:drift/native.dart';
import 'package:fl_clash/database/database.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/dashboard/layout.dart';
import 'package:fl_clash/views/dashboard/widgets/profiles.dart';
import 'package:fl_clash/views/dashboard/widgets/traffic_statistics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/host_scaffold.dart';
import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';

const _gib = 1024 * 1024 * 1024;
const _mib = 1024 * 1024;

TrackerInfo _tracker(
  String id, {
  required String host,
  required String process,
  required String proxy,
  required String rule,
  int upload = 0,
  int download = 0,
}) => TrackerInfo(
  id: id,
  upload: upload,
  download: download,
  start: DateTime(2026, 11, 24, 12),
  metadata: Metadata(host: host, process: process),
  chains: [proxy, 'Proxy'],
  rule: rule,
  rulePayload: host,
);

void main() {
  late Database db;
  late ProviderContainer container;
  late TrafficStatisticsStore store;

  setUp(() {
    db = Database(NativeDatabase.memory());
    store = TrafficStatisticsStore(
      daoResolver: () => db.trafficStatsDao,
      clock: () => DateTime(2026, 11, 24, 14),
    );
    container = ProviderContainer(
      overrides: [
        trafficStatisticsProvider.overrideWith(
          () => TrafficStatisticsNotifier(store),
        ),
        profilesProvider.overrideWith(
          () => TestProfiles(const [
            Profile(
              id: 1,
              label: 'Sub',
              type: ProfileType.url,
              url: 'https://sub.example.com/link',
              autoUpdateDuration: Duration.zero,
              subscriptionInfo: SubscriptionInfo(
                upload: _gib,
                download: 41 * _gib,
                total: 100 * _gib,
              ),
            ),
          ]),
        ),
        viewSizeProvider.overrideWithBuild((_, _) => const Size(1200, 1000)),
      ],
    );
    globalState.container = container;
    container.listen(currentProfileIdProvider, (_, _) {});
    container.read(currentProfileIdProvider.notifier).value = 1;
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  testWidgets('profile usage meter button opens traffic statistics sheet', (
    tester,
  ) async {
    store.recordRequest(
      _tracker(
        'c1',
        host: 'video.example.com',
        process: 'browser.exe',
        proxy: 'SG-01',
        rule: 'DOMAIN',
        upload: 2 * _mib,
        download: 20 * _mib,
      ),
    );
    store.recordRequest(
      _tracker(
        'c2',
        host: 'sync.example.com',
        process: 'sync.exe',
        proxy: 'DIRECT',
        rule: 'MATCH',
        upload: _mib,
        download: 4 * _mib,
      ),
    );

    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(
          child: HostScaffold(
            body: DashboardDensityScope(
              density: DashboardDensity.standard,
              scale: 1,
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(width: 340, height: 176, child: ProfilesCard()),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final button = find.byTooltip('Traffic statistics');
    expect(button, findsOneWidget);

    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(find.byType(TrafficStatisticsSheet), findsOneWidget);
    expect(find.text('video.example.com'), findsOneWidget);
    expect(find.text('sync.example.com'), findsOneWidget);

    await tester.tap(find.text('Process'));
    await tester.pumpAndSettle();
    expect(find.text('browser.exe'), findsOneWidget);

    await tester.tap(find.text('Proxy'));
    await tester.pumpAndSettle();
    expect(find.text('SG-01'), findsOneWidget);

    await db.trafficStatsDao.addDelta(
      day: '2026-11-18',
      upload: _mib,
      download: 9 * _mib,
      hostDeltas: {
        'archive.example.com': (
          upload: _mib,
          download: 9 * _mib,
          connections: 3,
        ),
      },
    );

    await tester.tap(find.text('Daily trend'));
    await tester.pumpAndSettle();
    expect(find.text('Top hosts on 2026-11-24'), findsOneWidget);
    expect(find.text('video.example.com'), findsOneWidget);

    final chart = find.byKey(const ValueKey('daily_traffic_chart'));
    final rect = tester.getRect(chart);
    await tester.tapAt(Offset(rect.left + 50, rect.center.dy));
    await tester.pumpAndSettle();
    expect(find.text('Top hosts on 2026-11-18'), findsOneWidget);
    expect(find.text('archive.example.com'), findsOneWidget);

    await tester.tap(find.text('30 days'));
    await tester.pumpAndSettle();
    expect(find.text('Top hosts on 2026-11-18'), findsOneWidget);
  });
}
