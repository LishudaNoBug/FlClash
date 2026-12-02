import 'dart:async';
import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/service_probe.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/features.dart';
import 'package:fl_clash/features/ip_quality/labels.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/ip_quality.dart';
import 'package:fl_clash/providers/outbound_ip.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/providers/routed_probe.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/layout.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/prism_ui.dart';

import 'card.dart';
import 'intranet_ip.dart';

const _ipMask = '*****';

class OutboundPurityCard extends ConsumerStatefulWidget {
  const OutboundPurityCard({super.key});

  @override
  ConsumerState<OutboundPurityCard> createState() => _OutboundPurityCardState();
}

class _OutboundPurityCardState extends ConsumerState<OutboundPurityCard> {
  late final OutboundIpProbe _probe;

  @override
  void initState() {
    super.initState();
    _probe = ref.read(outboundIpProbeProvider.notifier)..watch(routedOutbound);
  }

  @override
  void dispose() {
    _probe.unwatch(routedOutbound);
    super.dispose();
  }

  void _refresh(String? ip) {
    _probe.refresh(const [routedOutbound]);
    if (ip != null) {
      ref.invalidate(ipQualityProvider(ip));
    }
  }

  @override
  Widget build(BuildContext context) {
    final density = DashboardDensityScope.of(context);
    final compact = density.isCompact;
    final mobile = !density.isDesktop;
    final scale = DashboardDensityScope.scaleOf(context);
    final l10n = context.appLocalizations;
    final colorScheme = context.colorScheme;

    final entry = ref.watch(
      outboundIpProbeProvider.select((s) => s.entryOf(routedOutbound)),
    );
    final ipInfo = entry.value;
    final phase = entry.phase;
    final failed = phase == ProbePhase.failed && ipInfo == null;
    final qualityState = ipInfo == null
        ? null
        : ref.watch(ipQualityProvider(ipInfo.ip));
    final profileId = ref.watch(currentProfileIdProvider);
    final matchedPurity = ipInfo == null
        ? null
        : ref.watch(
            scopedPurityMapProvider(
              profileId,
            ).select((m) => latestPurityForIp(m.values, ipInfo.ip)),
          );
    final IpQuality? quality = qualityState?.value ?? matchedPurity?.ipQuality;
    final checking =
        phase == ProbePhase.probing ||
        (qualityState != null && qualityState.isLoading);
    final loading = ipInfo == null
        ? !failed
        : (quality == null && (qualityState?.isLoading ?? false));
    final hideIp = ref.watch(appSettingProvider.select((s) => s.hideIp));

    final figureStyle = compact ? AppTextStyle.headline : AppTextStyle.title3;
    final ipStyle = DashboardText.figure(
      context,
      figureStyle,
    ).copyWith(letterSpacing: 0);
    final labelStyle = DashboardText.label(context);
    final countryCode = resolveOutboundIpCountryCode(
      ipInfo?.countryCode,
      quality?.countryCode,
    );

    return DashboardCard(
      semanticLabel: l10n.outboundIp,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: mobile ? MainAxisSize.min : MainAxisSize.max,
        children: [
          DashboardCardHeader(
            glyph: AppGlyphs.verified,
            title: l10n.outboundIp,
            trailing: [
              Transform.translate(
                offset: const Offset(8, 0),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (checking)
                      const SizedBox.square(
                        dimension: DashboardIconButton.size,
                        child: Center(child: ActivityIndicator(size: 16)),
                      )
                    else
                      DashboardIconButton(
                        glyph: AppGlyphs.refresh,
                        tooltip: l10n.ipQualityRetry,
                        onPressed: () => _refresh(ipInfo?.ip),
                      ),
                    DashboardIconButton(
                      glyph: AppGlyphs.chevronForward,
                      tooltip: l10n.details(l10n.outboundIp),
                      onPressed: ipInfo == null
                          ? null
                          : () => unawaited(
                              showIpQualitySheet(context, ip: ipInfo.ip),
                            ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: compact ? 8 : 10),
          SizedBox(
            height: figureStyle.leading * scale,
            child: Row(
              spacing: 8,
              children: [
                buildOutboundIpCountryBadge(context, countryCode),
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: ipInfo != null
                        ? Tooltip(
                            message: '${l10n.outboundIp} · ${l10n.copy}',
                            child: FocusRing(
                              shape: AppShape.xs,
                              standsOff: true,
                              child: PressRegion(
                                shape: AppShape.xs,
                                overlay: PressRegion.hoverOverlay,
                                onTap: () => unawaited(
                                  copyToClipboard(context, ipInfo.ip),
                                ),
                                child: DashboardFitText(
                                  hideIp ? _ipMask : ipInfo.ip,
                                  style: ipStyle,
                                ),
                              ),
                            ),
                          )
                        : failed
                        ? Text(
                            l10n.serviceFailed,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ipStyle.copyWith(color: colorScheme.error),
                          )
                        : SkeletonText(width: 112, style: ipStyle),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          if (loading)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: SkeletonText(width: 92, style: labelStyle),
            )
          else
            Text(
              failed
                  ? l10n.tapIconToRetry
                  : (formatOutboundIpOrganization(quality) ?? '—'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: labelStyle,
            ),
          if (mobile) const SizedBox(height: 12) else const Spacer(),
          buildOutboundIpChips(
            context,
            quality,
            matchedPurity,
            loading,
            failed,
            scale,
          ),
        ],
      ),
    );
  }
}

Widget buildOutboundIpCountryBadge(BuildContext context, String? code) {
  final colors = context.colorScheme;
  return DecoratedBox(
    decoration: ShapeDecoration(
      color: DashboardColors.of(context).tone2,
      shape: AppShape.sm,
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: code != null
          ? Text(
              code,
              maxLines: 1,
              style: AppTextStyle.caption1
                  .of(context, emphasized: true)
                  .toTabular
                  .copyWith(color: colors.onSurface),
            )
          : SizedBox(
              height: AppTextStyle.caption1.leading,
              child: Center(
                child: GlyphIcon(
                  AppGlyphs.proxies,
                  size: 13,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
    ),
  );
}

Widget buildOutboundIpChips(
  BuildContext context,
  IpQuality? quality,
  ProxyPurity? purity,
  bool loading,
  bool failed,
  double scale,
) {
  final height = 24 * scale;
  if (failed) return SizedBox(height: height);
  final l10n = context.appLocalizations;
  final risk = quality == null ? null : _riskScoreOf(quality);
  final children = <Widget>[
    if (loading) ...[
      SkeletonPill(width: 46, height: height),
      SkeletonPill(width: 68, height: height),
    ] else if (quality != null) ...[
      DashboardChip(
        label: quality.type.label(context),
        tone: switch (quality.type) {
          IpType.residential || IpType.mobile => DashboardChipTone.ok,
          IpType.business || IpType.hosting => DashboardChipTone.idle,
        },
      ),
      _verdictChip(context, quality, purity?.score),
      if (risk != null)
        DashboardChip(
          label: l10n.purityRiskScore(risk),
          tone: risk >= 25 ? DashboardChipTone.warn : DashboardChipTone.ok,
        )
      else if (quality.isVpn)
        DashboardChip(label: l10n.ipFlagVpn)
      else if (quality.isProxy)
        DashboardChip(label: l10n.ipFlagProxy),
    ] else
      DashboardChip(label: l10n.ipTypeUnknown),
  ];
  return SizedBox(
    height: height,
    child: ClipRect(
      child: Wrap(spacing: 6, runSpacing: height, children: children),
    ),
  );
}

DashboardChip _verdictChip(BuildContext context, IpQuality q, int? score) {
  final l10n = context.appLocalizations;
  final (label, tone) = q.isBlacklisted
      ? (l10n.purityBlacklisted, DashboardChipTone.warn)
      : q.isTor
      ? (l10n.ipFlagTor, DashboardChipTone.warn)
      : q.isAbuser
      ? (l10n.ipFlagAbuser, DashboardChipTone.warn)
      : score != null
      ? (
          '${score >= 70
              ? l10n.purityClean
              : score >= 40
              ? l10n.ipQualityShort
              : l10n.ipQualityRisky} ${l10n.purityScore(score)}',
          score >= 70
              ? DashboardChipTone.ok
              : score >= 40
              ? DashboardChipTone.idle
              : DashboardChipTone.warn,
        )
      : (
          '${l10n.ipQualityShort} ${q.level.label(context)}',
          switch (q.level) {
            IpQualityLevel.good => DashboardChipTone.ok,
            IpQualityLevel.normal => DashboardChipTone.idle,
            IpQualityLevel.risky => DashboardChipTone.warn,
          },
        );
  return DashboardChip(label: label, tone: tone);
}

ProxyPurity? latestPurityForIp(Iterable<ProxyPurity> purities, String ip) {
  final target = ip.trim();
  if (target.isEmpty) return null;
  ProxyPurity? latest;
  for (final p in purities) {
    if (p.exitIp?.trim() == target &&
        (latest == null || p.checkedAt.isAfter(latest.checkedAt))) {
      latest = p;
    }
  }
  return latest;
}

String? resolveOutboundIpCountryCode(String? a, String? b) => [a, b]
    .map((s) => s?.trim())
    .firstWhere((s) => s != null && s.isNotEmpty, orElse: () => null)
    ?.toUpperCase();

String? formatOutboundIpOrganization(IpQuality? q) {
  if (q == null) return null;
  final name = [q.organization, q.isp]
      .map((s) => s?.trim())
      .firstWhere((s) => s != null && s.isNotEmpty, orElse: () => null);
  final asn = q.asn != null ? 'AS${q.asn}' : null;
  if (name == null) return asn;
  return asn == null || name.toUpperCase().contains(asn)
      ? name
      : '$name · $asn';
}

int? _riskScoreOf(IpQuality q) =>
    q.riskScore != null && q.scamalyticsScore != null
    ? math.max(q.riskScore!, q.scamalyticsScore!)
    : (q.riskScore ?? q.scamalyticsScore);
