import 'dart:async';
import 'dart:io';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/dashboard/widgets/speed_trend_chart.dart';
import 'package:fl_clash/views/dashboard/widgets/traffic.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/host_scaffold.dart';
import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';

class _MockCore extends Mock implements CoreHandlerInterface {}

const _size = Size(400, 800);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _MockCore core;
  late ProviderContainer container;

  setUp(() {
    core = _MockCore();
    container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(TestProfiles.new),
        coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
        coreStatusProvider.overrideWithBuild((_, _) => CoreStatus.connected),
      ],
    );
    globalState.container = container;
  });

  tearDown(() => container.dispose());

  Future<void> pumpCard(WidgetTester tester, Widget card) async {
    container.read(viewSizeProvider.notifier).value = _size;
    tester.view.physicalSize = _size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          child: HostScaffold(body: ListView(children: [card])),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> teardownCard(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  }

  void addTraffic(Traffic traffic) =>
      container.read(trafficsProvider.notifier).addTraffic(traffic);

  Finder tileOf(String label) => find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate(
      (widget) => widget.runtimeType.toString() == '_SpeedTile',
    ),
  );

  testWidgets('reads each direction\'s speed and session total', (
    tester,
  ) async {
    addTraffic(const Traffic(up: 2048, down: 4096));
    addTraffic(const Traffic(up: 1024, down: 3072));
    container.read(totalTrafficProvider.notifier).value = const Traffic(
      up: 5120,
      down: 6144,
    );

    await pumpCard(tester, const NetworkSpeedCard());

    final upload = tileOf('上传');
    final download = tileOf('下载');
    Finder inTile(Finder tile, String text) =>
        find.descendant(of: tile, matching: find.textContaining(text));
    expect(inTile(upload, '1 KB/s'), findsOneWidget);
    expect(inTile(upload, '累计 ${_traffic(5120)}'), findsOneWidget);
    expect(inTile(download, '3 KB/s'), findsOneWidget);
    expect(inTile(download, '累计 ${_traffic(6144)}'), findsOneWidget);
    expect(find.textContaining('4 KB/s'), findsNothing);

    await teardownCard(tester);
  });

  testWidgets('formats speeds as rounded whole KB/s across all ranges', (
    tester,
  ) async {
    // 511 B/s -> 0 KB/s (no B/s), 512 B/s -> 1 KB/s (half-up rounding)
    addTraffic(const Traffic(up: 511, down: 512));
    await pumpCard(tester, const NetworkSpeedCard());

    final upload = tileOf('上传');
    final download = tileOf('下载');
    Finder inTile(Finder tile, String text) =>
        find.descendant(of: tile, matching: find.textContaining(text));
    expect(inTile(upload, '0 KB/s'), findsOneWidget);
    expect(inTile(download, '1 KB/s'), findsOneWidget);
    expect(find.textContaining(' B/s'), findsNothing);

    // 45.7 KB/s -> 46 KB/s, 1.5 KB/s -> 2 KB/s
    addTraffic(const Traffic(up: 46797, down: 1536));
    await tester.pump();
    expect(inTile(upload, '46 KB/s'), findsOneWidget);
    expect(inTile(download, '2 KB/s'), findsOneWidget);

    await teardownCard(tester);
  });

  testWidgets('a phone tile keeps its ratio and charts under its title', (
    tester,
  ) async {
    await pumpCard(tester, const NetworkSpeedCard());

    for (final label in ['上传', '下载']) {
      final tile = tileOf(label);
      final rect = tester.getRect(tile);
      expect(rect.height, closeTo(rect.width / 1.45, 0.5));

      final chart = tester.getRect(
        find.descendant(of: tile, matching: find.byType(LineChart)),
      );
      final title = tester.getRect(
        find.descendant(of: tile, matching: find.text(label)),
      );
      expect(chart.top, greaterThanOrEqualTo(title.bottom));
      expect(chart.bottom, greaterThanOrEqualTo(rect.bottom));
    }

    await teardownCard(tester);
  });

  testWidgets('a phone tile grows rather than clip a scaled up total', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await pumpCard(tester, const NetworkSpeedCard());

    final rect = tester.getRect(tileOf('上传'));
    expect(rect.height, greaterThan(rect.width / 1.45 + 1));
    final total = tester.getRect(find.textContaining('累计').first);
    expect(total.bottom, lessThanOrEqualTo(rect.bottom));
    expect(tester.takeException(), isNull);

    await teardownCard(tester);
  });

  testWidgets('a desktop card keeps its peak to the window it charts', (
    tester,
  ) async {
    container
        .read(speedChartGranularityProvider.notifier)
        .select(SpeedGranularity.realtime);
    addTraffic(const Traffic(up: 1 << 20));
    for (var i = 0; i < trafficSampleLength; i++) {
      addTraffic(const Traffic(up: 2048));
    }

    await pumpCard(
      tester,
      const SizedBox(
        height: 176,
        child: SpeedCard(direction: TrafficDirection.upload),
      ),
    );

    expect(find.textContaining('1024 KB/s'), findsNothing);
    expect(find.textContaining('2 KB/s'), findsWidgets);
    expect(find.textContaining('峰值 2 KB/s'), findsOneWidget);

    await teardownCard(tester);
  });

  testWidgets(
    'a desktop card formats speed and peak in rounded KB/s while keeping total unit',
    (tester) async {
      container
          .read(speedChartGranularityProvider.notifier)
          .select(SpeedGranularity.realtime);
      // 4.2 MB/s (4404019 B/s -> 4300.8 KB/s -> 4301 KB/s) peak,
      // 45.7 KB/s (46797 B/s -> 46 KB/s) current, 9.1 GB cumulative total.
      addTraffic(const Traffic(up: 4404019));
      addTraffic(const Traffic(up: 46797));
      container.read(totalTrafficProvider.notifier).value = Traffic(
        up: (9.1 * 1024 * 1024 * 1024).round(),
      );

      await pumpCard(
        tester,
        const SizedBox(
          height: 176,
          child: SpeedCard(direction: TrafficDirection.upload),
        ),
      );

      expect(find.textContaining('峰值 4301 KB/s'), findsOneWidget);
      expect(find.textContaining('46 KB/s'), findsOneWidget);
      expect(find.textContaining('累计 9.1 GB'), findsOneWidget);
      expect(find.textContaining('MB/s'), findsNothing);
      expect(find.textContaining(' B/s'), findsNothing);

      await teardownCard(tester);
    },
  );

  testWidgets('switching granularity syncs upload and download cards', (
    tester,
  ) async {
    await pumpCard(
      tester,
      const Column(
        spacing: 12,
        children: [
          SizedBox(
            height: 176,
            child: SpeedCard(direction: TrafficDirection.upload),
          ),
          SizedBox(
            height: 176,
            child: SpeedCard(direction: TrafficDirection.download),
          ),
        ],
      ),
    );

    expect(find.text('近 1 小时'), findsNWidgets(2));
    await tester.tap(find.text('5分').first);
    await tester.pump();
    expect(find.text('近 6 小时'), findsNWidgets(2));
    expect(
      container.read(speedChartGranularityProvider),
      SpeedGranularity.min5,
    );

    await tester.tap(find.text('30秒').last);
    await tester.pump();
    expect(find.text('近 30 分钟'), findsNWidgets(2));

    await teardownCard(tester);
  });

  testWidgets('tapping the trend chart inspects average, peak, and volume', (
    tester,
  ) async {
    final now = DateTime.now();
    final nowSlot = (now.millisecondsSinceEpoch ~/ 1000 ~/ 30) * 30;
    container.read(speedHistoryProvider.notifier).seedBuckets([
      SpeedBucket(
        startEpochSec: nowSlot,
        upBytes: 102400,
        downBytes: 204800,
        peakUp: 81920,
        peakDown: 163840,
        activeSeconds: 2,
      ),
    ]);

    await pumpCard(
      tester,
      const SizedBox(
        height: 176,
        child: SpeedCard(direction: TrafficDirection.download),
      ),
    );

    final chartRect = tester.getRect(find.byType(SpeedTrendChart));
    // Tap at the rightmost slot (current in-progress minute).
    await tester.tapAt(Offset(chartRect.right - 1, chartRect.center.dy));
    await tester.pump();

    expect(find.text('均值 100 KB/s · 峰值 160 KB/s · 200 KB'), findsOneWidget);
    expect(find.textContaining('进行中'), findsOneWidget);

    // Tap at the leftmost empty slot (no data gap).
    await tester.tapAt(Offset(chartRect.left + 1, chartRect.center.dy));
    await tester.pump();
    expect(find.text('无记录'), findsOneWidget);

    await teardownCard(tester);
  });

  group('SpeedHistoryStore', () {
    test('aggregates natural clock buckets, gaps, and in-progress averages', () {
      final now = DateTime.utc(2026, 11, 29, 10, 12, 10);
      final store = SpeedHistoryStore(clock: () => now, fileResolver: null);

      // 10:10:05 and 10:10:40 fall into two 30s buckets inside natural 10:10-10:11 minute.
      store.record(
        const Traffic(up: 10240, down: 20480),
        at: DateTime.utc(2026, 11, 29, 10, 10, 5),
      );
      store.record(
        const Traffic(up: 30720, down: 40960),
        at: DateTime.utc(2026, 11, 29, 10, 10, 40),
      );
      // Skip 10:11 completely (offline gap).
      // Record 2 samples inside current in-progress 10:12 minute.
      store.record(
        const Traffic(up: 4096, down: 8192),
        at: DateTime.utc(2026, 11, 29, 10, 12, 2),
      );
      store.record(
        const Traffic(up: 6144, down: 12288),
        at: DateTime.utc(2026, 11, 29, 10, 12, 3),
      );

      final min1 = store.querySeries(
        granularity: SpeedGranularity.min1,
        isUpload: true,
        at: now,
      );
      expect(min1.length, 60);
      final slot1010 = min1[min1.length - 3];
      final slot1011 = min1[min1.length - 2];
      final slot1012 = min1[min1.length - 1];

      expect(slot1010.startEpochSec % 60, 0);
      expect(slot1010.avgBytesPerSec, closeTo(20480, 0.01));
      expect(slot1010.peakBytesPerSec, 30720);
      expect(slot1010.volumeBytes, 40960);
      expect(slot1010.isInProgress, isFalse);

      expect(slot1011.hasData, isFalse);
      expect(slot1011.avgBytesPerSec, isNull);

      // In-progress slot averages over active seconds (2), never diluted by 60s.
      expect(slot1012.isInProgress, isTrue);
      expect(slot1012.avgBytesPerSec, closeTo(5120, 0.01));
      expect(slot1012.peakBytesPerSec, 6144);

      // Natural 5-minute bucket 10:10-10:15 combines all 4 samples.
      final min5 = store.querySeries(
        granularity: SpeedGranularity.min5,
        isUpload: true,
        at: now,
      );
      final current5m = min5.last;
      expect(current5m.startEpochSec % 300, 0);
      expect(current5m.isInProgress, isTrue);
      expect(current5m.avgBytesPerSec, closeTo((40960 + 10240) / 4, 0.01));
      expect(current5m.peakBytesPerSec, 30720);
    });

    test('persists and reloads 24-hour history from disk', () async {
      final dir = await Directory.systemTemp.createTemp('speed_hist_test_');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/speed_history.json');
      final now = DateTime.utc(2026, 11, 29, 12, 0, 15);

      final writer = SpeedHistoryStore(
        clock: () => now,
        fileResolver: () async => file,
      );
      writer.record(
        const Traffic(up: 2048, down: 8192),
        at: now.subtract(const Duration(minutes: 50)),
      );
      writer.record(
        const Traffic(up: 1024, down: 4096),
        at: now.subtract(const Duration(hours: 25)),
      );
      await writer.flush();

      final reader = SpeedHistoryStore(
        clock: () => now,
        fileResolver: () async => file,
      );
      await reader.load();

      final series = reader.querySeries(
        granularity: SpeedGranularity.min1,
        isUpload: false,
        at: now,
      );
      final fiftyMinAgo = series[series.length - 51];
      expect(fiftyMinAgo.avgBytesPerSec, closeTo(8192, 0.01));
      expect(reader.maxPanOffsetSlots(SpeedGranularity.min1, at: now), 0);
    });

    test('flush waits for an in-flight load before writing disk', () async {
      final dir = await Directory.systemTemp.createTemp('speed_hist_race_');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/speed_history.json');
      final now = DateTime.utc(2026, 11, 29, 12, 0, 15);

      final seed = SpeedHistoryStore(
        clock: () => now,
        fileResolver: () async => file,
      );
      seed.record(
        const Traffic(up: 1024, down: 4096),
        at: now.subtract(const Duration(minutes: 10)),
      );
      await seed.flush();

      final gate = Completer<File?>();
      final store = SpeedHistoryStore(
        clock: () => now,
        fileResolver: () => gate.future,
      );
      final loading = store.load();
      store.record(const Traffic(up: 2048, down: 8192), at: now);
      final flushing = store.flush();

      gate.complete(file);
      await Future.wait([loading, flushing]);

      final verified = SpeedHistoryStore(
        clock: () => now,
        fileResolver: () async => file,
      );
      await verified.load();
      final series = verified.querySeries(
        granularity: SpeedGranularity.min1,
        isUpload: false,
        at: now,
      );
      expect(series[series.length - 11].avgBytesPerSec, closeTo(4096, 0.01));
      expect(series.last.avgBytesPerSec, closeTo(8192, 0.01));
    });
  });
}

String _traffic(num bytes) {
  final show = bytes.traffic;
  return '${show.value} ${show.unit}';
}
