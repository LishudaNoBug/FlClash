import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/ip_quality.dart';
import 'package:fl_clash/common/service_probe.dart' show routedOutbound;
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/ip_quality.dart';
import 'package:fl_clash/providers/outbound_ip.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/providers/routed_probe.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/layout.dart';
import 'package:fl_clash/views/dashboard/widgets/card.dart';
import 'package:fl_clash/views/dashboard/widgets/outbound_purity.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../helpers/glyph_finders.dart';
import '../../helpers/host_scaffold.dart';
import '../../helpers/test_app.dart';

const _ip = '203.0.113.42';

const _residentialQuality = IpQuality(
  ip: _ip,
  source: IpQualitySource.ipLocate,
  type: IpType.residential,
  organization: 'Example Broadband',
  countryCode: 'US',
  asn: 64500,
  riskScore: 10,
);

class _FakeOutboundIpProbe extends OutboundIpProbe {
  _FakeOutboundIpProbe(this._initial);

  final ProbeEntry<IpInfo> _initial;
  final List<String> watched = [];
  final List<String> unwatched = [];
  final List<List<String>> refreshed = [];

  @override
  RoutedProbeState<String, IpInfo> build() =>
      RoutedProbeState({routedOutbound: _initial});

  @override
  void watch(String target) {
    watched.add(target);
  }

  @override
  void unwatch(String target) {
    unwatched.add(target);
  }

  @override
  void refresh(Iterable<String> targets) {
    refreshed.add(targets.toList());
  }

  void setEntry(ProbeEntry<IpInfo> entry) {
    state = RoutedProbeState({routedOutbound: entry});
  }
}

DashboardChip _chip(WidgetTester tester, String label) =>
    tester.widget<DashboardChip>(
      find.ancestor(of: find.text(label), matching: find.byType(DashboardChip)),
    );

List<String> _clippedTexts(WidgetTester tester) => [
  for (final paragraph in tester.renderObjectList<RenderParagraph>(
    find.byType(RichText),
  ))
    if (paragraph.getMaxIntrinsicHeight(paragraph.size.width) >
        paragraph.size.height + 0.5)
      paragraph.text.toPlainText(),
];

void _useTallView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  Future<({ProviderContainer container, _FakeOutboundIpProbe probe})> pumpCard(
    WidgetTester tester, {
    ProbeEntry<IpInfo> entry = const ProbeEntry(
      phase: ProbePhase.fresh,
      value: IpInfo(ip: _ip, countryCode: 'us'),
    ),
    Future<IpQuality> Function(Ref ref, String ip)? quality,
    bool hideIp = false,
    int? currentProfileId = 1,
    Map<int, Map<String, ProxyPurity>> purities = const {},
    DashboardDensity density = DashboardDensity.standard,
    double width = 340,
    double textScale = 1,
  }) async {
    final probe = _FakeOutboundIpProbe(entry);
    final container = ProviderContainer(
      overrides: [
        outboundIpProbeProvider.overrideWith(() => probe),
        ipQualityProvider.overrideWith(
          quality ?? (_, _) async => _residentialQuality,
        ),
        appSettingProvider.overrideWithBuild(
          (_, _) => AppSettingProps(hideIp: hideIp),
        ),
        currentProfileIdProvider.overrideWithBuild((_, _) => currentProfileId),
        purityDataSourceProvider.overrideWithBuild((_, _) => purities),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;

    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final height = (density.isCompact ? 152 : 176) * textScale;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      UncontrolledProviderScope(
        key: ValueKey(container),
        container: container,
        child: TestApp(
          child: HostScaffold(
            body: SizedBox(
              width: width,
              height: density.isDesktop ? height : null,
              child: DashboardDensityScope(
                density: density,
                scale: textScale,
                child: const OutboundPurityCard(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return (container: container, probe: probe);
  }

  testWidgets(
    'renders country, IP, organization/ASN, chips and copies IP on tap',
    (tester) async {
      String? copied;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      final result = await pumpCard(tester);
      final l10n = currentAppLocalizations;

      expect(result.probe.watched, [routedOutbound]);
      expect(find.text(l10n.outboundIp), findsOneWidget);
      expect(find.byGlyph(AppGlyphs.verified), findsOneWidget);
      expect(find.text('US'), findsOneWidget);
      expect(find.text(_ip), findsOneWidget);
      expect(find.text('Example Broadband · AS64500'), findsOneWidget);
      expect(_chip(tester, l10n.ipTypeResidential).tone, DashboardChipTone.ok);
      expect(
        _chip(tester, '${l10n.ipQualityShort} ${l10n.ipQualityGood}').tone,
        DashboardChipTone.ok,
      );
      expect(
        _chip(tester, l10n.purityRiskScore(10)).tone,
        DashboardChipTone.ok,
      );

      await tester.tap(find.text(_ip));
      await tester.pumpAndSettle();

      expect(copied, _ip);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      expect(result.probe.unwatched, [routedOutbound]);
    },
  );

  testWidgets('masks IP when hideIp is enabled while still copying real IP', (
    tester,
  ) async {
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await pumpCard(tester, hideIp: true);

    expect(find.text(_ip), findsNothing);
    expect(find.text('*****'), findsOneWidget);

    await tester.tap(find.text('*****'));
    await tester.pumpAndSettle();

    expect(copied, _ip);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'surfaces latest cached ProxyPurity score matching exitIp and tone buckets',
    (tester) async {
      final l10n = currentAppLocalizations;
      final older = ProxyPurity(
        profileId: 1,
        proxyName: 'OldNode',
        exitIp: _ip,
        ipQuality: _residentialQuality,
        score: 52,
        checkedAt: DateTime(2026, 1, 1, 10),
      );
      final newer = ProxyPurity(
        profileId: 1,
        proxyName: 'FreshNode',
        exitIp: _ip,
        ipQuality: _residentialQuality.copyWith(riskScore: 30),
        score: 92,
        checkedAt: DateTime(2026, 1, 1, 12),
      );

      await pumpCard(
        tester,
        quality: (_, _) => Completer<IpQuality>().future,
        purities: {
          1: {'OldNode': older, 'FreshNode': newer},
        },
      );

      expect(
        _chip(tester, '${l10n.purityClean} ${l10n.purityScore(92)}').tone,
        DashboardChipTone.ok,
      );
      expect(
        _chip(tester, l10n.purityRiskScore(30)).tone,
        DashboardChipTone.warn,
      );
      // Quality lookup is still in flight, so header shows checking spinner,
      // while cached purity prevents skeleton placeholders.
      expect(find.byType(ActivityIndicator), findsOneWidget);
      expect(find.byType(SkeletonPill), findsNothing);

      // Mid-range score (40..69) uses idle tone.
      await pumpCard(
        tester,
        purities: {
          1: {
            'MidNode': ProxyPurity(
              profileId: 1,
              proxyName: 'MidNode',
              exitIp: _ip,
              score: 55,
              checkedAt: DateTime(2026, 1, 2),
            ),
          },
        },
      );
      expect(
        _chip(tester, '${l10n.ipQualityShort} ${l10n.purityScore(55)}').tone,
        DashboardChipTone.idle,
      );

      // Low score (< 40) uses warn tone.
      await pumpCard(
        tester,
        purities: {
          1: {
            'LowNode': ProxyPurity(
              profileId: 1,
              proxyName: 'LowNode',
              exitIp: _ip,
              score: 28,
              checkedAt: DateTime(2026, 1, 3),
            ),
          },
        },
      );
      expect(
        _chip(tester, '${l10n.ipQualityRisky} ${l10n.purityScore(28)}').tone,
        DashboardChipTone.warn,
      );
    },
  );

  testWidgets('shows failed state and refreshes both probe and IP quality', (
    tester,
  ) async {
    final l10n = currentAppLocalizations;
    var qualityCalls = 0;

    final failedRun = await pumpCard(
      tester,
      entry: const ProbeEntry(phase: ProbePhase.failed),
      quality: (_, _) async {
        qualityCalls++;
        return _residentialQuality;
      },
    );

    expect(find.text(l10n.serviceFailed), findsOneWidget);
    expect(find.text(l10n.tapIconToRetry), findsOneWidget);
    expect(find.byType(DashboardChip), findsNothing);
    expect(find.byGlyph(AppGlyphs.proxies), findsOneWidget);

    final detailsButton = tester.widget<IconButton>(
      find.ancestor(
        of: find.byTooltip(l10n.details(l10n.outboundIp)),
        matching: find.byType(IconButton),
      ),
    );
    expect(detailsButton.onPressed, isNull);

    await tester.tap(find.byTooltip(l10n.ipQualityRetry));
    await tester.pump();
    expect(failedRun.probe.refreshed, [
      [routedOutbound],
    ]);

    // When IP is loaded, tapping refresh re-probes outbound IP AND invalidates
    // ipQualityProvider(ip).
    qualityCalls = 0;
    final loadedRun = await pumpCard(
      tester,
      quality: (_, _) async {
        qualityCalls++;
        return _residentialQuality;
      },
    );
    expect(qualityCalls, 1);

    await tester.tap(find.byTooltip(l10n.ipQualityRetry));
    await tester.pump();

    expect(loadedRun.probe.refreshed, [
      [routedOutbound],
    ]);
    expect(qualityCalls, 2);
  });

  testWidgets('tapping chevron opens the IP quality details sheet', (
    tester,
  ) async {
    _useTallView(tester);
    final l10n = currentAppLocalizations;
    await pumpCard(tester);

    await tester.tap(find.byTooltip(l10n.details(l10n.outboundIp)));
    await tester.pumpAndSettle();

    expect(find.text(l10n.basicInfo), findsOneWidget);
    expect(find.text(l10n.ipAddress), findsOneWidget);
    expect(find.text('Example Broadband'), findsOneWidget);
    expect(find.text('AS64500'), findsOneWidget);
    expect(find.text('iplocate.io'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'formats organization fallbacks, unknown type, and risk flags cleanly',
    (tester) async {
      final l10n = currentAppLocalizations;

      // ISP fallback + blacklisted + VPN 3rd chip (when riskScore is null).
      await pumpCard(
        tester,
        quality: (_, _) async => const IpQuality(
          ip: _ip,
          source: IpQualitySource.ipLocate,
          type: IpType.hosting,
          isp: 'AS13335 Cloudflare',
          asn: 13335,
          isBlacklisted: true,
          isVpn: true,
        ),
      );
      expect(find.text('AS13335 Cloudflare'), findsOneWidget);
      expect(_chip(tester, l10n.ipTypeHosting).tone, DashboardChipTone.idle);
      expect(
        _chip(tester, l10n.purityBlacklisted).tone,
        DashboardChipTone.warn,
      );
      expect(_chip(tester, l10n.ipFlagVpn).tone, DashboardChipTone.idle);

      // Unknown quality when lookup fails and no cached purity exists.
      await pumpCard(
        tester,
        quality: (_, _) async => throw const IpQualityLookupException([]),
      );
      expect(find.text('—'), findsOneWidget);
      expect(_chip(tester, l10n.ipTypeUnknown).tone, DashboardChipTone.idle);
    },
  );

  testWidgets(
    'has zero clipped lines and zero exceptions at 196px compact width and 1.4x text scale',
    (tester) async {
      for (final (density, width) in const [
        (DashboardDensity.compact, 196.0),
        (DashboardDensity.standard, 280.0),
        (DashboardDensity.standard, 440.0),
      ]) {
        for (final textScale in const [1.0, 1.2, 1.4]) {
          await pumpCard(
            tester,
            density: density,
            width: width,
            textScale: textScale,
            quality: (_, _) async => _residentialQuality.copyWith(
              organization: 'Very Long Upstream Telecommunications Provider',
              riskScore: 42,
            ),
          );
          expect(
            _clippedTexts(tester),
            isEmpty,
            reason: '$density width=$width scale=$textScale',
          );
          expect(tester.takeException(), isNull);
        }
      }

      // Also verify loading and failed states at tightest geometry.
      await pumpCard(
        tester,
        entry: const ProbeEntry(phase: ProbePhase.probing),
        density: DashboardDensity.compact,
        width: 196,
        textScale: 1.4,
      );
      expect(_clippedTexts(tester), isEmpty);
      expect(tester.takeException(), isNull);

      await pumpCard(
        tester,
        entry: const ProbeEntry(phase: ProbePhase.failed),
        density: DashboardDensity.compact,
        width: 196,
        textScale: 1.4,
      );
      expect(_clippedTexts(tester), isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
}
