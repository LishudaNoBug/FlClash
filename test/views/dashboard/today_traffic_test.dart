import 'package:drift/native.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/database/database.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/dashboard/layout.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/views/dashboard/widgets/today_traffic.dart';
import 'package:fl_clash/views/dashboard/widgets/traffic_statistics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../helpers/host_scaffold.dart';
import '../../helpers/test_app.dart';

const _mib = 1024 * 1024;
final _today = DateTime(2026, 11, 24, 14);

TrackerInfo _tracker(
  String id, {
  required String host,
  int upload = 0,
  int download = 0,
}) => TrackerInfo(
  id: id,
  upload: upload,
  download: download,
  start: _today,
  metadata: Metadata(host: host, process: 'browser.exe'),
  chains: const ['SG-01', 'Proxy'],
  rule: 'DOMAIN',
  rulePayload: host,
);

class _FailingTrafficStatisticsNotifier extends TrafficStatisticsNotifier {
  _FailingTrafficStatisticsNotifier(super.store);

  @override
  Future<TodayTrafficOverview> loadTodayOverview({int limit = 3}) =>
      Future<TodayTrafficOverview>.error(StateError('db unavailable'));
}

void main() {
  late Database db;
  late ProviderContainer container;
  late TrafficStatisticsStore store;

  setUp(() {
    db = Database(NativeDatabase.memory());
    store = TrafficStatisticsStore(
      daoResolver: () => db.trafficStatsDao,
      clock: () => _today,
    );
    container = ProviderContainer(
      overrides: [
        trafficStatisticsProvider.overrideWith(
          () => TrafficStatisticsNotifier(store),
        ),
        viewSizeProvider.overrideWithBuild((_, _) => const Size(1200, 1000)),
      ],
    );
    globalState.container = container;
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Future<void> pumpCard(
    WidgetTester tester, {
    required double width,
    required double height,
    DashboardDensity density = DashboardDensity.standard,
    double textScale = 1,
    ProviderContainer? customContainer,
  }) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: customContainer ?? container,
        child: TestApp(
          child: HostScaffold(
            body: DashboardDensityScope(
              density: density,
              scale: textScale,
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: width,
                  height: height,
                  child: const TodayTrafficCard(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  test('TrafficStatisticsStore.loadTodayOverview merges pending delta, '
      'excludes zero-byte hosts, and respects limit', () async {
    await db.trafficStatsDao.addDelta(
      day: '2026-11-23',
      upload: 50 * _mib,
      download: 50 * _mib,
      hostDeltas: {
        'yesterday.example.com': (
          upload: 50 * _mib,
          download: 50 * _mib,
          connections: 5,
        ),
      },
    );
    await db.trafficStatsDao.addDelta(
      day: '2026-11-24',
      upload: _mib,
      download: 13 * _mib,
      hostDeltas: {
        'merged.example.com': (
          upload: _mib,
          download: 9 * _mib,
          connections: 2,
        ),
        'persisted-only.example.com': (
          upload: 0,
          download: 4 * _mib,
          connections: 1,
        ),
      },
    );

    store.recordRequest(
      _tracker(
        'c1',
        host: 'merged.example.com',
        upload: 2 * _mib,
        download: 8 * _mib,
      ),
    );
    store.recordRequest(
      _tracker(
        'c2',
        host: 'top.example.com',
        upload: 5 * _mib,
        download: 25 * _mib,
      ),
    );
    store.recordRequest(
      _tracker('c3', host: 'zero.example.com', upload: 0, download: 0),
    );
    store.recordRequest(
      _tracker('c4', host: 'small.example.com', upload: _mib, download: _mib),
    );

    final overview = await store.loadTodayOverview(limit: 3);

    expect(store.hasPendingDaily, isTrue);
    expect(overview.day, '2026-11-24');
    expect(overview.upload, 9 * _mib);
    expect(overview.download, 47 * _mib);
    expect(overview.total, 56 * _mib);
    expect(overview.topHosts.map((entry) => entry.key), [
      'top.example.com',
      'merged.example.com',
      'persisted-only.example.com',
    ]);
    expect(overview.topHosts[0].total, 30 * _mib);
    expect(overview.topHosts[1].upload, 3 * _mib);
    expect(overview.topHosts[1].download, 17 * _mib);
    expect(overview.topHosts[1].total, 20 * _mib);
    expect(overview.topHosts[2].total, 4 * _mib);
    expect(
      overview.topHosts.any((entry) => entry.key == 'zero.example.com'),
      isFalse,
    );
  });

  testWidgets(
    'shows empty state and 0 B total when no traffic recorded today',
    (tester) async {
      await pumpCard(tester, width: 340, height: 176);

      expect(find.text(currentAppLocalizations.todayTraffic), findsOneWidget);
      expect(find.text(currentAppLocalizations.noTrafficToday), findsOneWidget);
      expect(find.text('0 B'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'displays today total and top 3 hosts ordered by traffic and updates live '
    'after throttle interval',
    (tester) async {
      await db.trafficStatsDao.addDelta(
        day: '2026-11-24',
        upload: _mib,
        download: 11 * _mib,
        hostDeltas: {
          'persisted.example.com': (
            upload: _mib,
            download: 9 * _mib,
            connections: 2,
          ),
          'fourth.example.com': (upload: 0, download: 2 * _mib, connections: 1),
        },
      );
      store.recordRequest(
        _tracker(
          'c1',
          host: 'persisted.example.com',
          upload: _mib,
          download: 4 * _mib,
        ),
      );
      store.recordRequest(
        _tracker(
          'c2',
          host: 'video.example.com',
          upload: 2 * _mib,
          download: 28 * _mib,
        ),
      );
      store.recordRequest(
        _tracker(
          'c3',
          host: 'cdn.example.com',
          upload: _mib,
          download: 7 * _mib,
        ),
      );
      store.recordRequest(
        _tracker('c4', host: 'tiny.example.com', upload: 0, download: _mib),
      );

      await pumpCard(tester, width: 340, height: 176);

      expect(find.text(dashboardTraffic(56 * _mib)), findsOneWidget);
      expect(find.text('video.example.com'), findsOneWidget);
      expect(find.text('persisted.example.com'), findsOneWidget);
      expect(find.text('cdn.example.com'), findsOneWidget);
      expect(find.text('fourth.example.com'), findsNothing);
      expect(find.text('tiny.example.com'), findsNothing);

      final videoY = tester.getTopLeft(find.text('video.example.com')).dy;
      final persistedY = tester
          .getTopLeft(find.text('persisted.example.com'))
          .dy;
      final cdnY = tester.getTopLeft(find.text('cdn.example.com')).dy;
      expect(videoY, lessThan(persistedY));
      expect(persistedY, lessThan(cdnY));

      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Tooltip &&
              widget.message.contains('video.example.com') &&
              widget.message.contains(currentAppLocalizations.upload) &&
              widget.message.contains(currentAppLocalizations.download),
        ),
        findsOneWidget,
      );

      final notifier = container.read(trafficStatisticsProvider.notifier);
      // First revision triggers leading-edge reload and starts 2s cooldown.
      notifier.recordRequest(_tracker('live-1', host: 'boost.example.com'));
      await tester.pumpAndSettle();
      expect(find.text('boost.example.com'), findsNothing);

      // Second revision within 2s is queued behind the throttle timer.
      notifier.recordRequestTraffic({
        'live-1': (upload: 5 * _mib, download: 45 * _mib),
      });

      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('boost.example.com'), findsNothing);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(find.text(dashboardTraffic(106 * _mib)), findsOneWidget);
      expect(find.text('boost.example.com'), findsOneWidget);
      expect(find.text('video.example.com'), findsOneWidget);
      expect(find.text('persisted.example.com'), findsOneWidget);
      expect(find.text('cdn.example.com'), findsNothing);
      expect(
        tester.getTopLeft(find.text('boost.example.com')).dy,
        lessThan(tester.getTopLeft(find.text('video.example.com')).dy),
      );

      await notifier.flush();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'tapping details chevron opens traffic statistics sheet on daily tab',
    (tester) async {
      store.recordRequest(
        _tracker(
          'c1',
          host: 'video.example.com',
          upload: 2 * _mib,
          download: 20 * _mib,
        ),
      );

      await pumpCard(tester, width: 340, height: 176);

      final detailsButton = find.byTooltip(
        currentAppLocalizations.trafficStatistics,
      );
      expect(detailsButton, findsOneWidget);

      await tester.tap(detailsButton);
      await tester.pumpAndSettle();

      expect(find.byType(TrafficStatisticsSheet), findsOneWidget);
      expect(
        find.text(currentAppLocalizations.dailyTopHosts('2026-11-24')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('daily_traffic_chart')), findsOneWidget);
      expect(
        find.byTooltip(currentAppLocalizations.resetSessionTraffic),
        findsNothing,
      );
      expect(find.text('video.example.com'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'zero clipped lines and zero overflow at narrow 196px compact width and '
    '1.4x text scale',
    (tester) async {
      List<String> clipped() => [
        for (final paragraph in tester.renderObjectList<RenderParagraph>(
          find.byType(RichText),
        ))
          if (paragraph.getMaxIntrinsicHeight(paragraph.size.width) >
              paragraph.size.height + 0.5)
            paragraph.text.toPlainText(),
      ];

      // Empty state at narrow compact 196px + 1.4x text scale.
      await pumpCard(
        tester,
        width: 196,
        height: 152 * 1.4,
        density: DashboardDensity.compact,
        textScale: 1.4,
      );
      expect(clipped(), isEmpty);
      expect(tester.takeException(), isNull);

      // Populated top-3 state with long host names and large traffic figures.
      store.recordRequest(
        _tracker(
          'n1',
          host: 'very-long-streaming-cdn.subdomain.example.com',
          upload: 28 * _mib,
          download: 100 * _mib,
        ),
      );
      store.recordRequest(
        _tracker(
          'n2',
          host: 'api-gateway.production.internal.example.org',
          upload: 12 * _mib,
          download: 30 * _mib,
        ),
      );
      store.recordRequest(
        _tracker(
          'n3',
          host: 'media-assets-edge-node.example.net',
          upload: 3 * _mib,
          download: 6 * _mib,
        ),
      );

      for (final scale in const [1.0, 1.2, 1.4]) {
        await pumpCard(
          tester,
          width: 196,
          height: 152 * scale,
          density: DashboardDensity.compact,
          textScale: scale,
        );
        expect(clipped(), isEmpty, reason: 'compact 196px x$scale');
        expect(tester.takeException(), isNull, reason: 'compact 196px x$scale');
      }
    },
  );

  testWidgets('falls back to empty state gracefully when load fails', (
    tester,
  ) async {
    final failingContainer = ProviderContainer(
      overrides: [
        trafficStatisticsProvider.overrideWith(
          () => _FailingTrafficStatisticsNotifier(store),
        ),
        viewSizeProvider.overrideWithBuild((_, _) => const Size(1200, 1000)),
      ],
    );
    addTearDown(failingContainer.dispose);
    globalState.container = failingContainer;

    await pumpCard(
      tester,
      width: 340,
      height: 176,
      customContainer: failingContainer,
    );

    expect(find.text(currentAppLocalizations.noTrafficToday), findsOneWidget);
    expect(find.text('0 B'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
