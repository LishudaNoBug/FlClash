import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/desktop/model.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/core/method.dart';
import 'package:fl_clash/core/spill.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeSpeedTestCore extends CoreHandlerInterface {
  _FakeSpeedTestCore({required this.onSpeedTest});

  final Future<Map<String, Object?>> Function(Map<String, Object?> args)
  onSpeedTest;
  final List<String> cancelledTestIds = [];

  @override
  Future<CoreLifecycleResult> start() async => const CoreLifecycleResult(
    revision: 1,
    outcome: CoreLifecycleOutcome.applied,
  );

  @override
  Future<CoreLifecycleResult> restart() => start();

  @override
  Future<CoreLifecycleResult> stop() => start();

  @override
  Future<CoreLifecycleResult> close() => start();

  @override
  Future<Object?> invokeMethod({
    required CoreMethod method,
    Object? arguments,
    Duration? timeout,
    CoreResultModel? model,
  }) async {
    final result = switch (method) {
      CoreMethod.probeSpeedTest => await onSpeedTest(
        Map<String, Object?>.from(arguments! as Map),
      ),
      CoreMethod.probeCancelSpeedTest => () {
        final args = arguments is Map ? arguments : const {};
        cancelledTestIds.add((args['test-id'] as String?) ?? '');
        return null;
      }(),
      _ => null,
    };
    return model == null ? result : model(result);
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await preferences.rebind();
  });

  test(
    'SpeedTestConfig defaults to zero-config Cloudflare + auto VPS landing',
    () {
      const config = SpeedTestConfig();
      expect(config.sizeMb, 10);
      expect(config.testDownload, isTrue);
      expect(config.testUpload, isTrue);
      expect(config.isConfigured, isTrue);
      expect(config.isUsingBuiltInServer, isTrue);
      expect(config.effectiveUrl, defaultSpeedTestUrl);
      expect(config.landingProxyName, speedTestLandingAuto);
      expect(config.displayHost, 'Cloudflare');
      expect(config.bytesPerDirection, 10 * 1024 * 1024);

      final updated = config.copyWith(
        url: 'https://speed.example.com:8443',
        token: 'my-secret',
        landingProxyName: 'MyVPS',
        sizeMb: 20,
        skipCertVerify: true,
      );
      expect(updated.isConfigured, isTrue);
      expect(updated.isUsingBuiltInServer, isFalse);
      expect(updated.displayHost, 'speed.example.com:8443');
      expect(updated.landingProxyName, 'MyVPS');
      expect(SpeedTestConfig.fromJson(updated.toJson()), updated);
    },
  );

  test('formatSpeedRate and formatSpeedCompact format MB/s and KB/s', () {
    expect(formatSpeedRate(1024 * 1024), '1.00 MB/s');
    expect(formatSpeedRate(12.4 * 1024 * 1024), '12.4 MB/s');
    expect(formatSpeedRate(512 * 1024), '512 KB/s');
    expect(formatSpeedCompact(12.4 * 1024 * 1024), '12.4M');
    expect(formatSpeedCompact(640 * 1024), '640K');
  });

  test('batch speedtest runs strictly serially and supports stop()', () async {
    var active = 0;
    var maxConcurrent = 0;
    final started = <String>[];
    final secondGate = Completer<void>();

    final fakeCore = _FakeSpeedTestCore(
      onSpeedTest: (args) async {
        final name = args['proxy-name']! as String;
        started.add(name);
        active++;
        if (active > maxConcurrent) {
          maxConcurrent = active;
        }
        try {
          if (name == 'US-2') {
            await secondGate.future;
          } else {
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
          return {
            'proxy-name': name,
            'url': args['url']!,
            'download-bps': name == 'US-1'
                ? 2.0 * 1024 * 1024
                : 8.0 * 1024 * 1024,
            'download-bytes': 10 * 1024 * 1024,
            'download-ms': 1000,
            'upload-bps': 4.0 * 1024 * 1024,
            'upload-bytes': 10 * 1024 * 1024,
            'upload-ms': 2500,
            'chains': [name],
          };
        } finally {
          active--;
        }
      },
    );

    final container = ProviderContainer(
      overrides: [
        coreHandlerProvider.overrideWithValue(CoreController.scoped(fakeCore)),
      ],
    );
    addTearDown(container.dispose);

    container
        .read(speedTestConfigProvider.notifier)
        .updateConfig(const SpeedTestConfig(url: 'https://speed.example.com'));
    container.read(speedTestConfigProvider.notifier).setSizeMb(3);
    expect(
      container.read(speedTestConfigProvider).bytesPerDirection,
      3 * 1024 * 1024,
    );

    const proxies = [
      Proxy(name: 'US-1', type: 'Vless'),
      Proxy(name: 'US-2', type: 'Vless'),
      Proxy(name: 'US-3', type: 'Vless'),
    ];
    final ok = container
        .read(proxySpeedTestProvider.notifier)
        .testGroup(
          groupName: 'Relay',
          proxies: proxies,
          allGroups: const [
            Group(name: 'Relay', type: GroupType.Fallback, all: proxies),
          ],
          profileId: 1,
        );
    expect(ok, isTrue);

    // Wait until US-2 starts running.
    for (var i = 0; i < 50 && !started.contains('US-2'); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(started, ['US-1', 'US-2']);
    expect(maxConcurrent, 1);
    expect(
      container.read(proxySpeedTestProvider).resultFor(1, 'US-1')?.downloadBps,
      2.0 * 1024 * 1024,
    );

    // Stop while US-2 is in flight -> cancels core and never starts US-3.
    container.read(proxySpeedTestProvider.notifier).stop();
    secondGate.complete();
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(fakeCore.cancelledTestIds, hasLength(1));
    expect(fakeCore.cancelledTestIds.first, isNotEmpty);
    expect(started, ['US-1', 'US-2']);
    expect(container.read(proxySpeedTestProvider).isRunning, isFalse);
  });

  test(
    'computeSort ranks nodes by downloadSpeed and uploadSpeed descending',
    () {
      const group = Group(
        name: 'Relay',
        type: GroupType.Fallback,
        all: [
          Proxy(name: 'slow', type: 'Vless'),
          Proxy(name: 'untested', type: 'Vless'),
          Proxy(name: 'fast-down', type: 'Vless'),
          Proxy(name: 'fast-up', type: 'Vless'),
        ],
      );
      final now = DateTime.now();
      final speedMap = {
        'slow': SpeedTestResult(
          proxyName: 'slow',
          url: 'https://speed.example.com',
          downloadBps: 1 * 1024 * 1024,
          uploadBps: 0.5 * 1024 * 1024,
          testedAt: now,
        ),
        'fast-down': SpeedTestResult(
          proxyName: 'fast-down',
          url: 'https://speed.example.com',
          downloadBps: 20 * 1024 * 1024,
          uploadBps: 3 * 1024 * 1024,
          testedAt: now,
        ),
        'fast-up': SpeedTestResult(
          proxyName: 'fast-up',
          url: 'https://speed.example.com',
          downloadBps: 8 * 1024 * 1024,
          uploadBps: 15 * 1024 * 1024,
          testedAt: now,
        ),
      };

      final byDown = computeSort(
        groups: const [group],
        sortType: ProxiesSortType.downloadSpeed,
        delayMap: const {},
        speedMap: speedMap,
        selectedMap: const {},
        defaultTestUrl: defaultTestUrl,
      );
      expect(byDown.single.all.map((p) => p.name).toList(), [
        'fast-down',
        'fast-up',
        'slow',
        'untested',
      ]);

      final byUp = computeSort(
        groups: const [group],
        sortType: ProxiesSortType.uploadSpeed,
        delayMap: const {},
        speedMap: speedMap,
        selectedMap: const {},
        defaultTestUrl: defaultTestUrl,
      );
      expect(byUp.single.all.map((p) => p.name).toList(), [
        'fast-up',
        'fast-down',
        'slow',
        'untested',
      ]);
    },
  );
}
