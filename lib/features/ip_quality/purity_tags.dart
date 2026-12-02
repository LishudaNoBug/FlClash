import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/ip_quality/labels.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';

String? formatCachedPuritySummary(BuildContext context, ProxyPurity purity) {
  final quality = purity.ipQuality;
  final score = purity.score;
  if (quality == null && score == null) {
    return null;
  }
  final parts = <String>[
    if (quality != null) quality.type.label(context),
    if (score != null) context.appLocalizations.purityScore(score),
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

String buildCompositeAiDelayTooltip(
  BuildContext context,
  int compositeAiDelay,
  ProxyPurity purity,
) {
  final breakdown = [
    if (purity.isAgUsable && purity.agDelayMs != null)
      'AG ${purity.agDelayMs}ms',
    if (purity.isGmUsable && purity.gmDelayMs != null)
      'GM ${purity.gmDelayMs}ms',
    if (purity.isCxUsable && purity.cxDelayMs != null)
      'CX ${purity.cxDelayMs}ms',
  ].join(' · ');
  return context.appLocalizations.aiCompositeDelayTooltip(
    compositeAiDelay,
    breakdown,
  );
}

class AiGatewayPillsRow extends StatelessWidget {
  const AiGatewayPillsRow({
    super.key,
    required this.purity,
    this.showServiceDelays = false,
    this.scaleDown = false,
    this.trailing,
  });

  final ProxyPurity purity;
  final bool showServiceDelays;
  final bool scaleDown;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final localizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final agStatus = purity.effectiveAgStatus;
    final gmStatus = purity.effectiveGmStatus;
    final cxStatus = purity.effectiveCxStatus;
    final agSlow = !purity.isAgUsable && purity.isSlowFiltered;
    final gmSlow =
        !purity.isGmUsable && purity.isSlowFiltered && purity.gmDelayMs == null;
    final cxSlow =
        !purity.isCxUsable && purity.isSlowFiltered && purity.cxDelayMs == null;
    final (agBg, agFg) = aiGatewayPillColors(
      context,
      available: purity.isAgUsable,
      delayMs: purity.agDelayMs,
      slowFiltered: agSlow,
      status: agStatus,
    );
    final agBorder = aiGatewayPillBorderColor(
      context,
      available: purity.isAgUsable,
      slowFiltered: agSlow,
      status: agStatus,
    );
    final gmRegion = purity.normalizedGoogleRegion;
    final gmLabel = gmRegion != null ? 'GM·$gmRegion' : 'GM';
    final (gmBg, gmFg) = aiGatewayPillColors(
      context,
      available: purity.isGmUsable,
      delayMs: purity.gmDelayMs,
      slowFiltered: gmSlow,
      status: gmStatus,
    );
    final gmBorder = aiGatewayPillBorderColor(
      context,
      available: purity.isGmUsable,
      slowFiltered: gmSlow,
      status: gmStatus,
    );
    final (cxBg, cxFg) = aiGatewayPillColors(
      context,
      available: purity.isCxUsable,
      delayMs: purity.cxDelayMs,
      slowFiltered: cxSlow,
      status: cxStatus,
    );
    final cxBorder = aiGatewayPillBorderColor(
      context,
      available: purity.isCxUsable,
      slowFiltered: cxSlow,
      status: cxStatus,
    );
    final agPillLabel =
        showServiceDelays &&
            purity.isAgUsable &&
            purity.agDelayMs != null &&
            purity.agDelayMs! > 0
        ? 'AG ${purity.agDelayMs}'
        : 'AG';
    final gmPillLabel =
        showServiceDelays &&
            purity.isGmUsable &&
            purity.gmDelayMs != null &&
            purity.gmDelayMs! > 0
        ? '$gmLabel ${purity.gmDelayMs}'
        : gmLabel;
    final cxPillLabel =
        showServiceDelays &&
            purity.isCxUsable &&
            purity.cxDelayMs != null &&
            purity.cxDelayMs! > 0
        ? 'CX ${purity.cxDelayMs}'
        : 'CX';

    String statusText({
      required bool usable,
      required AiGatewayStatus status,
      int? ms,
      String? region,
      int? jitterMs,
      int? lossPct,
      bool slowFiltered = false,
      List<String> extras = const [],
    }) {
      if (!usable) {
        final reason = switch (status) {
          AiGatewayStatus.regionBlocked => localizations.aiStatusRegionBlocked,
          AiGatewayStatus.wafBlocked => localizations.aiStatusWafBlocked,
          AiGatewayStatus.rateLimited => localizations.aiStatusRateLimited,
          AiGatewayStatus.slowFiltered => localizations.aiSlowFiltered,
          _ =>
            slowFiltered
                ? localizations.aiSlowFiltered
                : localizations.purityUnavailable,
        };
        return [
          ?region,
          reason,
          if (slowFiltered && ms != null) '${ms}ms',
        ].join(' · ');
      }
      return [
        ?region,
        if (ms != null) '${ms}ms' else localizations.aiAvailable,
        if (jitterMs != null && jitterMs > 0)
          localizations.aiJitterSummary(jitterMs),
        if (lossPct != null && lossPct > 0)
          localizations.aiLossSummary(lossPct),
        ...extras,
      ].join(' · ');
    }

    final pills = <Widget>[
      HoverTooltip(
        message: localizations.aiPillAgTooltip(
          statusText(
            usable: purity.isAgUsable,
            status: agStatus,
            ms: purity.agDelayMs,
            jitterMs: purity.agJitterMs,
            lossPct: purity.agLossPct,
            slowFiltered: agSlow,
            extras: [
              if (purity.agH2Ok == true) localizations.aiHttp2Tag,
              if (purity.googleStackSplit) localizations.aiStackSplitTag,
            ],
          ),
        ),
        child: PurityTag(
          label: agPillLabel,
          background: agBg,
          foreground: agFg,
          borderColor: agBorder,
        ),
      ),
      HoverTooltip(
        message: localizations.aiPillGmTooltip(
          statusText(
            usable: purity.isGmUsable,
            status: gmStatus,
            ms: purity.gmDelayMs,
            region: gmRegion,
            jitterMs: purity.gmJitterMs,
            lossPct: purity.gmLossPct,
            slowFiltered: gmSlow,
            extras: [
              if (purity.gmApiOk == true) localizations.aiApiOkTag,
              if (purity.googleStackSplit) localizations.aiStackSplitTag,
            ],
          ),
        ),
        child: PurityTag(
          label: gmPillLabel,
          background: gmBg,
          foreground: gmFg,
          borderColor: gmBorder,
        ),
      ),
      HoverTooltip(
        message: localizations.aiPillCxTooltip(
          statusText(
            usable: purity.isCxUsable,
            status: cxStatus,
            ms: purity.cxDelayMs,
            region: purity.normalizedCxRegion,
            jitterMs: purity.cxJitterMs,
            lossPct: purity.cxLossPct,
            slowFiltered: cxSlow,
            extras: [
              if (purity.cxWarp) localizations.aiWarpRiskTag,
              if (purity.cxWsOk == true) localizations.aiWsOkTag,
              if (purity.cxWsOk == false) localizations.aiWsUnsupportedTag,
            ],
          ),
        ),
        child: PurityTag(
          label: cxPillLabel,
          background: cxBg,
          foreground: cxFg,
          borderColor: cxBorder,
        ),
      ),
    ];

    if (scaleDown) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: pills,
          ),
        ),
      );
    }
    final effectiveTrailing =
        trailing ??
        (purity.isSlowFiltered && !showServiceDelays
            ? Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 2,
                  children: [
                    GlyphIcon(
                      AppGlyphs.clock,
                      size: 11,
                      color: colorScheme.warning,
                    ),
                    Flexible(
                      child: Text(
                        localizations.aiSlowSkippedShort,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.caption2
                            .of(context)
                            .copyWith(color: colorScheme.warning),
                      ),
                    ),
                  ],
                ),
              )
            : null);
    return Row(spacing: 4, children: [...pills, ?effectiveTrailing]);
  }
}

(Color background, Color foreground) aiGatewayPillColors(
  BuildContext context, {
  required bool available,
  int? delayMs,
  bool slowFiltered = false,
  AiGatewayStatus? status,
}) {
  final colorScheme = context.colorScheme;
  if (!available) {
    if (slowFiltered || status == AiGatewayStatus.slowFiltered) {
      return (
        colorScheme.warningContainer.withValues(alpha: 0.22),
        colorScheme.warning,
      );
    }
    if (status == AiGatewayStatus.wafBlocked ||
        status == AiGatewayStatus.rateLimited) {
      return (
        colorScheme.errorContainer.withValues(alpha: 0.65),
        colorScheme.onErrorContainer,
      );
    }
    return (
      context.raisedSurfaceLevel.colorOf(colorScheme),
      colorScheme.onSurfaceVariant.opacity60,
    );
  }
  if (status == AiGatewayStatus.degraded) {
    return (colorScheme.warningContainer, colorScheme.onWarningContainer);
  }
  if (delayMs == null || delayMs < 250) {
    return (colorScheme.successContainer, colorScheme.onSuccessContainer);
  }
  if (delayMs <= 450) {
    return (colorScheme.warningContainer, colorScheme.onWarningContainer);
  }
  return (
    colorScheme.warningContainer.withValues(alpha: 0.65),
    colorScheme.onWarningContainer,
  );
}

Color? aiGatewayPillBorderColor(
  BuildContext context, {
  required bool available,
  bool slowFiltered = false,
  AiGatewayStatus? status,
}) {
  if (!available && (slowFiltered || status == AiGatewayStatus.slowFiltered)) {
    return context.colorScheme.warning.withValues(alpha: 0.55);
  }
  return null;
}

Color aiGatewayDotColor(
  BuildContext context, {
  required bool available,
  int? delayMs,
  bool slowFiltered = false,
  AiGatewayStatus? status,
}) {
  final colorScheme = context.colorScheme;
  if (!available) {
    if (slowFiltered || status == AiGatewayStatus.slowFiltered) {
      return colorScheme.warning.withValues(alpha: 0.85);
    }
    if (status == AiGatewayStatus.wafBlocked ||
        status == AiGatewayStatus.rateLimited) {
      return colorScheme.error.withValues(alpha: 0.8);
    }
    return colorScheme.onSurfaceVariant.withValues(alpha: 0.28);
  }
  if (status == AiGatewayStatus.degraded) {
    return colorScheme.warning;
  }
  if (delayMs == null || delayMs < 250) {
    return colorScheme.success;
  }
  if (delayMs <= 450) {
    return colorScheme.warning;
  }
  return colorScheme.warning.withValues(alpha: 0.72);
}

class AiGatewayCompactBadge extends StatelessWidget {
  const AiGatewayCompactBadge({
    super.key,
    required this.purity,
    required this.height,
  });

  final ProxyPurity purity;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final agSlow = !purity.isAgUsable && purity.isSlowFiltered;
    final gmSlow =
        !purity.isGmUsable && purity.isSlowFiltered && purity.gmDelayMs == null;
    final cxSlow =
        !purity.isCxUsable && purity.isSlowFiltered && purity.cxDelayMs == null;
    final agColor = aiGatewayDotColor(
      context,
      available: purity.isAgUsable,
      delayMs: purity.agDelayMs,
      slowFiltered: agSlow,
      status: purity.effectiveAgStatus,
    );
    final gmColor = aiGatewayDotColor(
      context,
      available: purity.isGmUsable,
      delayMs: purity.gmDelayMs,
      slowFiltered: gmSlow,
      status: purity.effectiveGmStatus,
    );
    final cxColor = aiGatewayDotColor(
      context,
      available: purity.isCxUsable,
      delayMs: purity.cxDelayMs,
      slowFiltered: cxSlow,
      status: purity.effectiveCxStatus,
    );
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: context.raisedSurfaceLevel.colorOf(colorScheme),
        shape: AppShape.full,
      ),
      child: SizedBox(
        height: height,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 3,
            children: [
              _StatusDot(color: agColor, hollow: agSlow),
              _StatusDot(color: gmColor, hollow: gmSlow),
              _StatusDot(color: cxColor, hollow: cxSlow),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.color, this.hollow = false});

  final Color color;
  final bool hollow;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 6,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: hollow ? null : color,
          shape: hollow
              ? CircleBorder(side: BorderSide(color: color, width: 1.2))
              : AppShape.circle,
        ),
      ),
    );
  }
}

(Color background, Color foreground) purityScoreColors(
  ColorScheme colorScheme,
  IpQualityLevel level,
) {
  return switch (level) {
    IpQualityLevel.good => (
      colorScheme.successContainer,
      colorScheme.onSuccessContainer,
    ),
    IpQualityLevel.normal => (
      colorScheme.warningContainer,
      colorScheme.onWarningContainer,
    ),
    IpQualityLevel.risky => (
      colorScheme.errorContainer,
      colorScheme.onErrorContainer,
    ),
  };
}

(Color background, Color foreground) purityIpTypeColors(
  BuildContext context,
  IpType? ipType,
) {
  final colorScheme = context.colorScheme;
  return switch (ipType) {
    IpType.residential || IpType.mobile => (
      colorScheme.successContainer,
      colorScheme.onSuccessContainer,
    ),
    IpType.business => (
      context.raisedSurfaceLevel.colorOf(colorScheme),
      colorScheme.onSurface,
    ),
    IpType.hosting || null => (
      context.raisedSurfaceLevel.colorOf(colorScheme),
      colorScheme.onSurfaceVariant,
    ),
  };
}

Widget buildPrimaryPurityStatusTag(BuildContext context, ProxyPurity purity) {
  final localizations = context.appLocalizations;
  final colorScheme = context.colorScheme;
  final q = purity.ipQuality;
  if (q?.isBlacklisted == true) {
    return PurityTag(
      label: localizations.purityBlacklisted,
      background: colorScheme.errorContainer,
      foreground: colorScheme.onErrorContainer,
    );
  }
  if (q?.isTor == true) {
    return PurityTag(
      label: localizations.ipFlagTor,
      background: colorScheme.errorContainer,
      foreground: colorScheme.onErrorContainer,
    );
  }
  if (q?.isAbuser == true) {
    return PurityTag(
      label: localizations.ipFlagAbuser,
      background: colorScheme.errorContainer,
      foreground: colorScheme.onErrorContainer,
    );
  }
  if (!purity.googleReachable) {
    return PurityTag(
      label: localizations.purityGoogleUnreachable,
      background: colorScheme.errorContainer,
      foreground: colorScheme.onErrorContainer,
    );
  }
  if (purity.googleSearchBlocked) {
    return PurityTag(
      label: localizations.purityGoogleCaptcha,
      background: colorScheme.errorContainer,
      foreground: colorScheme.onErrorContainer,
    );
  }
  if (purity.isGoogleRegionRestricted) {
    return PurityTag(
      label: localizations.purityGoogleRestricted,
      background: colorScheme.errorContainer,
      foreground: colorScheme.onErrorContainer,
    );
  }
  if (purity.googleGeminiAvailable == false) {
    return PurityTag(
      label: localizations.purityGeminiBlocked,
      background: colorScheme.warningContainer,
      foreground: colorScheme.onWarningContainer,
    );
  }
  if (purity.googleYoutubeBotCheck) {
    return PurityTag(
      label: localizations.purityGoogleBot,
      background: colorScheme.warningContainer,
      foreground: colorScheme.onWarningContainer,
    );
  }
  if (q?.isVpn == true) {
    return PurityTag(
      label: localizations.ipFlagVpn,
      background: colorScheme.warningContainer,
      foreground: colorScheme.onWarningContainer,
    );
  }
  if (q?.isProxy == true) {
    return PurityTag(
      label: localizations.ipFlagProxy,
      background: colorScheme.warningContainer,
      foreground: colorScheme.onWarningContainer,
    );
  }
  if (purity.maxRiskScore case final int risk when risk >= 25) {
    return PurityTag(
      label: localizations.purityRiskScore(risk),
      background: colorScheme.warningContainer,
      foreground: colorScheme.onWarningContainer,
    );
  }
  if (purity.isGoogleRegionMismatch) {
    return PurityTag(
      label: localizations.purityGoogleMismatch(purity.normalizedGoogleRegion!),
      background: colorScheme.warningContainer,
      foreground: colorScheme.onWarningContainer,
    );
  }
  if (q?.isServer == true && q?.type != IpType.hosting) {
    return PurityTag(
      label: localizations.purityServer,
      background: context.raisedSurfaceLevel.colorOf(colorScheme),
      foreground: colorScheme.onSurfaceVariant,
    );
  }
  return PurityTag(
    label: localizations.purityClean,
    background: colorScheme.successContainer,
    foreground: colorScheme.onSuccessContainer,
  );
}

class PurityTag extends StatelessWidget {
  const PurityTag({
    super.key,
    required this.label,
    required this.background,
    required this.foreground,
    this.borderColor,
  });

  final String label;
  final Color background;
  final Color foreground;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: background,
        shape: borderColor != null
            ? RoundedSuperellipseBorder(
                borderRadius: AppRadius.xs,
                side: BorderSide(color: borderColor!),
              )
            : AppShape.xs,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.caption2
              .of(context, emphasized: true)
              .toTabular
              .copyWith(color: foreground),
        ),
      ),
    );
  }
}
