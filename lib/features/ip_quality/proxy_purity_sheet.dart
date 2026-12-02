import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/proxies/speed_badge.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'hide_ip_item.dart';
import 'ip_quality_text.dart';
import 'labels.dart';

Future<void> showProxyPuritySheet(
  BuildContext context, {
  required Proxy proxy,
  String groupName = '',
  int? profileId,
  bool isPreview = false,
}) {
  return showNestedSheet<void>(
    context,
    builder: (_) => _ProxyPuritySheet(
      proxy: proxy,
      groupName: groupName,
      profileId: profileId,
      isPreview: isPreview,
    ),
  );
}

class _ProxyPuritySheet extends ConsumerWidget {
  const _ProxyPuritySheet({
    required this.proxy,
    this.groupName = '',
    this.profileId,
    this.isPreview = false,
  });

  final Proxy proxy;
  final String groupName;
  final int? profileId;
  final bool isPreview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final localizations = context.appLocalizations;
    final effectiveProfileId = profileId ?? ref.watch(currentProfileIdProvider);
    final phase = ref.watch(
      scopedPurityTestPhaseProvider((
        proxyName: proxy.name,
        profileId: effectiveProfileId,
      )),
    );
    final isLoading = phase != null;
    final previewId = isPreview ? effectiveProfileId : null;
    return Scaffold(
      title: localizations.purityDetails,
      actions: [
        AppBarActionButton(
          data: IconButtonData(
            glyph: AppGlyphs.refresh,
            tooltip: localizations.ipQualityRetry,
            isLoading: isLoading,
            onPressed: () {
              ref
                  .read(proxiesActionProvider.notifier)
                  .proxyPurityTest(
                    proxy,
                    forceRefresh: true,
                    includeIpQuality: true,
                    previewProfileId: previewId,
                  );
            },
          ),
        ),
      ],
      body: _ProxyPurityBody(
        proxy: proxy,
        groupName: groupName,
        profileId: effectiveProfileId,
        previewProfileId: previewId,
      ),
    );
  }
}

class _ProxyPurityBody extends ConsumerStatefulWidget {
  const _ProxyPurityBody({
    required this.proxy,
    this.groupName = '',
    required this.profileId,
    required this.previewProfileId,
  });

  final Proxy proxy;
  final String groupName;
  final int? profileId;
  final int? previewProfileId;

  @override
  ConsumerState<_ProxyPurityBody> createState() => _ProxyPurityBodyState();
}

class _ProxyPurityBodyState extends ConsumerState<_ProxyPurityBody> {
  bool _purityExpanded = false;
  bool _requestedLazyIpQuality = false;
  final Set<AiGatewayProbeTarget> _testedTargets = {};

  @override
  void initState() {
    super.initState();
    _scheduleLazyIpQualityLoad();
  }

  @override
  void didUpdateWidget(covariant _ProxyPurityBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.proxy.name != widget.proxy.name ||
        oldWidget.profileId != widget.profileId) {
      _requestedLazyIpQuality = false;
      _testedTargets.clear();
      _scheduleLazyIpQualityLoad();
    }
  }

  void _handleSingleProbe(AiGatewayProbeTarget target) {
    unawaited(
      ref
          .read(proxiesActionProvider.notifier)
          .probeSingleAiGateway(
            widget.proxy,
            target,
            previewProfileId: widget.previewProfileId,
          )
          .then((_) {
            if (!mounted) return;
            setState(() {
              _testedTargets.add(target);
            });
          }),
    );
  }

  void _scheduleLazyIpQualityLoad() {
    if (_requestedLazyIpQuality) return;
    _requestedLazyIpQuality = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ref.read(coreStatusProvider) == CoreStatus.connected) {
        unawaited(ref.read(aiLiveTelemetryProvider.notifier).refresh());
        unawaited(ref.read(aiOfficialStatusProvider.notifier).refreshIfStale());
      }
      final purity = ref.read(
        scopedProxyPurityProvider((
          proxyName: widget.proxy.name,
          profileId: widget.profileId,
        )),
      );
      final missingPurity =
          purity == null ||
          purity.ipQuality == null ||
          (purity.exitIp?.isEmpty ?? true);
      if (!missingPurity) return;
      unawaited(
        ref
            .read(proxiesActionProvider.notifier)
            .ensureProxyIpQuality(
              widget.proxy.name,
              previewProfileId: widget.previewProfileId,
            ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final purity = ref.watch(
      scopedProxyPurityProvider((
        proxyName: widget.proxy.name,
        profileId: widget.profileId,
      )),
    );
    final phase = ref.watch(
      scopedPurityTestPhaseProvider((
        proxyName: widget.proxy.name,
        profileId: widget.profileId,
      )),
    );
    final loadingKey = purityTestKey(widget.profileId ?? 0, widget.proxy.name);
    final isLoadingIpQuality = ref.watch(
      loadingIpQualityProvider.select((keys) => keys.contains(loadingKey)),
    );
    final officialStatus = ref.watch(aiOfficialStatusProvider);
    final liveTelemetry = ref.watch(aiLiveTelemetryProvider);
    final deepState = ref.watch(aiDeepDiagnosticsProvider);
    final deepKey = AiDeepDiagnosticsNotifier.keyOf(
      widget.profileId,
      widget.proxy.name,
    );
    final deepRecord = deepState.records[deepKey];
    final isDeepLoading = deepState.loadingKeys.contains(deepKey);
    final liveStats = liveTelemetry.forProxy(widget.proxy.name);

    final aiSectionItems = _buildAiGatewayRows(
      context,
      purity: purity,
      phase: phase,
      liveStats: liveStats,
      deepRecord: deepRecord,
    );
    final purityDetailItems = _buildCollapsedPurityItems(
      context,
      purity: purity,
      isLoadingIpQuality: isLoadingIpQuality,
    );

    final outageBannerText = _officialOutageBannerText(context, officialStatus);

    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.symmetric(horizontal: 16).copyWith(
        bottom: 20 + context.bottomInset,
        top: context.contentTopPadding,
      ),
      children: [
        if (outageBannerText != null) ...[
          _AiGatewayBanner(
            label: outageBannerText,
            glyph: AppGlyphs.warning,
            backgroundColor: colorScheme.warningContainer,
            foregroundColor: colorScheme.onWarningContainer,
          ),
          const SizedBox(height: 12),
        ],
        if (purity?.isSplitUnlocked == true) ...[
          HoverTooltip(
            message: localizations.aiSplitUnlockedTooltip,
            child: _AiGatewayBanner(
              label: localizations.aiSplitUnlocked,
              glyph: AppGlyphs.sparkle,
              backgroundColor: colorScheme.successContainer,
              foregroundColor: colorScheme.onSuccessContainer,
            ),
          ),
          const SizedBox(height: 12),
        ],
        generateSection(
          title: localizations.aiGatewaySection,
          items: [
            DetailRow(
              title: localizations.name,
              copyText: widget.proxy.name,
              value: EmojiText(widget.proxy.name, maxLines: 2),
            ),
            DetailRow(
              title: localizations.protocol,
              value: Text(widget.proxy.type),
            ),
            ...aiSectionItems,
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            if (purity == null ||
                !purity.hasAiProbeData ||
                purity.isSlowFiltered)
              TonalButton(
                size: TonalButtonSize.bar,
                glyph: AppGlyphs.radar,
                label: localizations.aiProbeTest,
                onPressed: phase != null
                    ? null
                    : () {
                        ref
                            .read(proxiesActionProvider.notifier)
                            .proxyPurityTest(
                              widget.proxy,
                              forceRefresh: true,
                              includeIpQuality: false,
                              previewProfileId: widget.previewProfileId,
                            );
                      },
              ),
            HoverTooltip(
              message: localizations.aiDeepCheckTooltip,
              child: TonalButton(
                key: const ValueKey('ai_deep_stability_check'),
                size: TonalButtonSize.bar,
                glyph: AppGlyphs.bolt,
                label: isDeepLoading
                    ? localizations.aiDeepChecking
                    : localizations.aiDeepCheckButton,
                onPressed: (phase != null || isDeepLoading)
                    ? null
                    : () {
                        unawaited(
                          ref
                              .read(aiDeepDiagnosticsProvider.notifier)
                              .runDeepCheck(
                                proxyName: widget.proxy.name,
                                profileId: widget.profileId,
                                previewProfileId: widget.previewProfileId,
                              ),
                        );
                      },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ProxySpeedSection(
          proxy: widget.proxy,
          groupName: widget.groupName,
          profileId: widget.profileId,
          previewProfileId: widget.previewProfileId,
        ),
        generateSection(
          title: localizations.aiIpPuritySection,
          items: [
            HoverTooltip(
              message: localizations.aiIpPuritySectionTooltip,
              child: DecorationListItem(
                title: Text(
                  _purityExpanded
                      ? localizations.aiIpPurityCollapse
                      : localizations.aiIpPurityExpand,
                ),
                subtitle: isLoadingIpQuality
                    ? Row(
                        spacing: 6,
                        children: [
                          const ActivityIndicator(size: 12),
                          Flexible(
                            child: Text(
                              localizations.aiIpPurityLoading,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      )
                    : Text(
                        _purityCollapsedSummary(context, purity),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: colorScheme.onSurfaceVariant),
                      ),
                trailing: GlyphIcon(
                  _purityExpanded ? AppGlyphs.chevronUp : AppGlyphs.chevronDown,
                  size: 18,
                  color: colorScheme.onSurfaceVariant,
                ),
                onPressed: () {
                  setState(() {
                    _purityExpanded = !_purityExpanded;
                  });
                },
              ),
            ),
            if (_purityExpanded) ...purityDetailItems,
          ],
        ),
        generateSection(
          title: localizations.other,
          items: const [HideIpItem()],
        ),
      ],
    );
  }

  String? _officialOutageBannerText(
    BuildContext context,
    AiOfficialServiceStatus? status,
  ) {
    if (status == null || !status.hasAnyDisruption) return null;
    final localizations = context.appLocalizations;
    if (status.isOpenAiDisrupted && status.isGoogleDisrupted) {
      return localizations.aiOfficialOutageBoth;
    }
    if (status.isOpenAiDisrupted) {
      return localizations.aiOfficialOutageOpenAi;
    }
    return localizations.aiOfficialOutageGoogle;
  }

  List<Widget> _buildAiGatewayRows(
    BuildContext context, {
    required ProxyPurity? purity,
    required PurityTestPhase? phase,
    required List<AiNodeLiveStats> liveStats,
    required AiDeepDiagnosticRecord? deepRecord,
  }) {
    final localizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final isFullLoading = phase != null;
    if (isFullLoading && _testedTargets.isNotEmpty) {
      _testedTargets.clear();
    }

    bool isTargetLoading(AiGatewayProbeTarget target) {
      final key = aiGatewayProbeKey(
        widget.profileId,
        widget.proxy.name,
        target,
      );
      return ref.watch(
        loadingAiGatewayProbesProvider.select((keys) => keys.contains(key)),
      );
    }

    final agLoading = isTargetLoading(AiGatewayProbeTarget.antigravity);
    final gmLoading = isTargetLoading(AiGatewayProbeTarget.gemini);
    final cxLoading = isTargetLoading(AiGatewayProbeTarget.codex);
    final openAiIpLoading = isTargetLoading(AiGatewayProbeTarget.openAiExitIp);

    Color statusColor(
      bool usable,
      int? ms, {
      AiGatewayStatus? status,
      bool slowFiltered = false,
    }) {
      if (!usable) {
        if (status == AiGatewayStatus.regionBlocked ||
            status == AiGatewayStatus.wafBlocked ||
            status == AiGatewayStatus.rateLimited) {
          return colorScheme.error;
        }
        return slowFiltered
            ? colorScheme.warning
            : colorScheme.onSurfaceVariant;
      }
      if (status == AiGatewayStatus.degraded) return colorScheme.warning;
      if (ms == null || ms < 250) return colorScheme.success;
      return colorScheme.warning;
    }

    String formatStatus({
      required bool usable,
      required AiGatewayStatus status,
      int? delayMs,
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
        final parts = <String>[
          ?region,
          reason,
          if (slowFiltered && delayMs != null) '$delayMs ms',
        ];
        return parts.join(' · ');
      }
      final parts = <String>[
        ?region,
        if (delayMs != null) '$delayMs ms' else localizations.aiAvailable,
        if (jitterMs != null && jitterMs > 0)
          localizations.aiJitterSummary(jitterMs),
        if (lossPct != null && lossPct > 0)
          localizations.aiLossSummary(lossPct),
        ...extras,
      ];
      return parts.join(' · ');
    }

    final hasAgData =
        purity != null && (purity.agAvailable != null || purity.isSlowFiltered);
    final agSlow =
        hasAgData &&
        !purity.isAgUsable &&
        purity.isSlowFiltered &&
        !_testedTargets.contains(AiGatewayProbeTarget.antigravity);
    final agStatus = purity?.effectiveAgStatus ?? AiGatewayStatus.unknown;
    final agStatusText = hasAgData
        ? formatStatus(
            usable: purity.isAgUsable,
            status: agStatus,
            delayMs: purity.agDelayMs,
            jitterMs: purity.agJitterMs,
            lossPct: purity.agLossPct,
            slowFiltered: agSlow,
            extras: [
              if (purity.agHandshakeMs case final int hs when hs > 0)
                localizations.aiHandshakeSummary(hs),
              if (purity.agH2Ok == true) localizations.aiHttp2Tag,
              if (purity.googleStackSplit) localizations.aiStackSplitTag,
            ],
          )
        : (agLoading || isFullLoading
              ? localizations.purityTesting
              : localizations.purityNotTested);
    final agTextColor = hasAgData
        ? statusColor(
            purity.isAgUsable,
            purity.agDelayMs,
            status: agStatus,
            slowFiltered: agSlow,
          )
        : colorScheme.onSurfaceVariant;

    final hasGmData =
        purity != null &&
        (purity.resolvedGmAvailable != null || purity.isSlowFiltered);
    final gmSlow =
        hasGmData &&
        !purity.isGmUsable &&
        purity.isSlowFiltered &&
        purity.gmDelayMs == null &&
        !_testedTargets.contains(AiGatewayProbeTarget.gemini);
    final gmStatus = purity?.effectiveGmStatus ?? AiGatewayStatus.unknown;
    final gmStatusText = hasGmData
        ? formatStatus(
            usable: purity.isGmUsable,
            status: gmStatus,
            delayMs: purity.gmDelayMs,
            region: purity.normalizedGoogleRegion,
            jitterMs: purity.gmJitterMs,
            lossPct: purity.gmLossPct,
            slowFiltered: gmSlow,
            extras: [
              if (purity.gmApiOk == true) localizations.aiApiOkTag,
              if (purity.googleStackSplit) localizations.aiStackSplitTag,
            ],
          )
        : (gmLoading || isFullLoading
              ? localizations.purityTesting
              : localizations.purityNotTested);
    final gmTextColor = hasGmData
        ? (purity.isGoogleRegionRestricted
              ? colorScheme.error
              : statusColor(
                  purity.isGmUsable,
                  purity.gmDelayMs,
                  status: gmStatus,
                  slowFiltered: gmSlow,
                ))
        : colorScheme.onSurfaceVariant;

    final hasCxData =
        purity != null && (purity.cxAvailable != null || purity.isSlowFiltered);
    final cxSlow =
        hasCxData &&
        !purity.isCxUsable &&
        purity.isSlowFiltered &&
        purity.cxDelayMs == null &&
        !_testedTargets.contains(AiGatewayProbeTarget.codex);
    final cxStatus = purity?.effectiveCxStatus ?? AiGatewayStatus.unknown;
    final cxStatusText = hasCxData
        ? formatStatus(
            usable: purity.isCxUsable,
            status: cxStatus,
            delayMs: purity.cxDelayMs,
            region: purity.normalizedCxRegion,
            jitterMs: purity.cxJitterMs,
            lossPct: purity.cxLossPct,
            slowFiltered: cxSlow,
            extras: [
              if (purity.cxWarp) localizations.aiWarpRiskTag,
              if (purity.cxWsOk == true) localizations.aiWsOkTag,
              if (purity.cxWsOk == false) localizations.aiWsUnsupportedTag,
            ],
          )
        : (cxLoading || isFullLoading
              ? localizations.purityTesting
              : localizations.purityNotTested);
    final cxTextColor = hasCxData
        ? (purity.isCxRegionRestricted
              ? colorScheme.error
              : statusColor(
                  purity.isCxUsable,
                  purity.cxDelayMs,
                  status: cxStatus,
                  slowFiltered: cxSlow,
                ))
        : colorScheme.onSurfaceVariant;

    final cxExitIp = purity?.cxExitIp;
    final hasCxExitIp = cxExitIp != null && cxExitIp.isNotEmpty;
    final hasTestedOpenAiIp =
        _testedTargets.contains(AiGatewayProbeTarget.openAiExitIp) ||
        (purity != null &&
            (purity.cxAvailable != null || purity.isSlowFiltered));
    final Widget openAiExitIpValue = hasCxExitIp
        ? IpQualityText(ip: cxExitIp)
        : Text(
            openAiIpLoading || isFullLoading
                ? localizations.purityTesting
                : (hasTestedOpenAiIp
                      ? localizations.purityUnavailable
                      : localizations.purityNotTested),
            style: TextStyle(color: colorScheme.onSurfaceVariant),
          );

    return [
      _AiGatewayDetailRow(
        title: localizations.aiGatewayAntigravity,
        rowTooltip: localizations.aiPillAgTooltip(agStatusText),
        probeTooltip: localizations.aiProbeSingleTooltip(
          localizations.aiGatewayAntigravity,
        ),
        probeButtonKey: const ValueKey('ai_probe_single_antigravity'),
        isLoading: agLoading,
        onProbe: isFullLoading
            ? null
            : () => _handleSingleProbe(AiGatewayProbeTarget.antigravity),
        value: Text(agStatusText, style: TextStyle(color: agTextColor)),
      ),
      _AiGatewayDetailRow(
        title: localizations.aiGatewayGemini,
        rowTooltip: localizations.aiPillGmTooltip(gmStatusText),
        probeTooltip: localizations.aiProbeSingleTooltip(
          localizations.aiGatewayGemini,
        ),
        probeButtonKey: const ValueKey('ai_probe_single_gemini'),
        isLoading: gmLoading,
        onProbe: isFullLoading
            ? null
            : () => _handleSingleProbe(AiGatewayProbeTarget.gemini),
        value: Text(gmStatusText, style: TextStyle(color: gmTextColor)),
      ),
      _AiGatewayDetailRow(
        title: localizations.aiGatewayCodex,
        rowTooltip: localizations.aiPillCxTooltip(cxStatusText),
        probeTooltip: localizations.aiProbeSingleTooltip(
          localizations.aiGatewayCodex,
        ),
        probeButtonKey: const ValueKey('ai_probe_single_codex'),
        isLoading: cxLoading,
        onProbe: isFullLoading
            ? null
            : () => _handleSingleProbe(AiGatewayProbeTarget.codex),
        value: Text(cxStatusText, style: TextStyle(color: cxTextColor)),
      ),
      _AiGatewayDetailRow(
        title: localizations.aiOpenAiExitIp,
        rowTooltip: localizations.aiOpenAiExitIpTooltip,
        probeTooltip: localizations.aiProbeSingleTooltip(
          localizations.aiOpenAiExitIp,
        ),
        probeButtonKey: const ValueKey('ai_probe_single_openAiExitIp'),
        copyText: hasCxExitIp ? cxExitIp : null,
        isLoading: openAiIpLoading,
        onProbe: isFullLoading
            ? null
            : () => _handleSingleProbe(AiGatewayProbeTarget.openAiExitIp),
        value: openAiExitIpValue,
      ),
      if (liveStats.isNotEmpty) _buildLiveTelemetryRow(context, liveStats),
      if (deepRecord?.dualStack case final AiDualStackGoogleResult ds)
        _buildDualStackRow(context, ds),
      if (deepRecord?.sustained case final AiSustainedProbeResult sustained)
        _buildSustainedRow(context, sustained),
    ];
  }

  Widget _buildLiveTelemetryRow(
    BuildContext context,
    List<AiNodeLiveStats> stats,
  ) {
    final localizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    var healthy = 0;
    var aborted = 0;
    var maxRetrans = 0;
    var hasRetrans = false;
    var timeouts = 0;
    var rttSum = 0;
    var rttCount = 0;
    var degraded = false;
    for (final item in stats) {
      healthy += item.healthyConns;
      aborted += item.abortedConns;
      timeouts += item.timeoutEpisodes;
      if (item.hasRetrans) {
        hasRetrans = true;
        if (item.retransPct > maxRetrans) maxRetrans = item.retransPct;
      }
      if (item.tcpRttMs > 0) {
        rttSum += item.tcpRttMs;
        rttCount++;
      }
      if (item.isSeverelyDegraded) degraded = true;
    }
    final parts = <String>[
      if (healthy > 0) localizations.aiLiveTrafficHealthy(healthy),
      if (aborted > 0) localizations.aiLiveTrafficAborted(aborted),
      if (hasRetrans) localizations.aiLiveTrafficRetrans(maxRetrans),
      if (timeouts > 0) localizations.aiLiveTrafficTimeouts(timeouts),
      if (rttCount > 0)
        localizations.aiLiveTrafficRtt((rttSum / rttCount).round()),
    ];
    final color = degraded
        ? colorScheme.error
        : (aborted > 0 || (hasRetrans && maxRetrans >= 3)
              ? colorScheme.warning
              : colorScheme.success);
    return HoverTooltip(
      message: localizations.aiLiveTrafficTooltip,
      child: DetailRow(
        title: localizations.aiLiveTrafficLabel,
        value: Text(
          parts.isEmpty ? localizations.purityNormal : parts.join(' · '),
          style: TextStyle(color: color),
        ),
      ),
    );
  }

  Widget _buildDualStackRow(BuildContext context, AiDualStackGoogleResult ds) {
    final localizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final String text;
    final Color color;
    if (ds.isStackSplit) {
      text = localizations.aiDualStackSplit(
        ds.v4Region ?? '?',
        ds.v6Region ?? '?',
      );
      color = colorScheme.error;
    } else if (!ds.v6Reachable && ds.v4Region != null) {
      text = localizations.aiDualStackSafeNoV6(ds.v4Region!);
      color = colorScheme.success;
    } else if (ds.v4Region != null && ds.v6Region != null) {
      text = localizations.aiDualStackMatch(ds.v4Region!);
      color = colorScheme.success;
    } else {
      text = localizations.aiDualStackUnknown;
      color = colorScheme.onSurfaceVariant;
    }
    return DetailRow(
      title: localizations.aiDualStackLabel,
      value: Text(text, style: TextStyle(color: color)),
    );
  }

  Widget _buildSustainedRow(
    BuildContext context,
    AiSustainedProbeResult sustained,
  ) {
    final localizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    if (!sustained.ok) {
      return DetailRow(
        title: localizations.aiSustainedLabel,
        value: Text(
          localizations.aiSustainedFailed,
          style: TextStyle(color: colorScheme.error),
        ),
      );
    }
    final parts = <String>[
      sustained.keptAlive
          ? localizations.aiSustainedKeptAlive
          : localizations.aiSustainedRedialed,
      if (sustained.handshakeMs case final int hs)
        localizations.aiHandshakeSummary(hs),
      if (sustained.pureTtfbMs case final int ttfb)
        localizations.aiPureTtfbSummary(ttfb),
      if (sustained.jitterMs case final int j when j > 0)
        localizations.aiJitterSummary(j),
      if (sustained.lossPct case final int loss when loss > 0)
        localizations.aiLossSummary(loss),
      if (sustained.isHttp2) localizations.aiHttp2Tag,
    ];
    final hasIssue =
        !sustained.keptAlive ||
        (sustained.lossPct ?? 0) > 0 ||
        (sustained.jitterMs ?? 0) >= 150;
    return DetailRow(
      title: localizations.aiSustainedLabel,
      value: Text(
        parts.join(' · '),
        style: TextStyle(
          color: hasIssue ? colorScheme.warning : colorScheme.success,
        ),
      ),
    );
  }

  String _purityCollapsedSummary(BuildContext context, ProxyPurity? purity) {
    final localizations = context.appLocalizations;
    if (purity == null || (purity.ipQuality == null && purity.score == null)) {
      return localizations.purityNotTested;
    }
    final parts = <String>[
      if (purity.ipQuality case final IpQuality q) q.type.label(context),
      if (purity.score case final int score) localizations.purityScore(score),
      if (purity.effectiveCountryCode case final String cc) cc,
    ];
    return parts.isEmpty ? localizations.purityNotTested : parts.join(' · ');
  }

  List<Widget> _buildCollapsedPurityItems(
    BuildContext context, {
    required ProxyPurity? purity,
    required bool isLoadingIpQuality,
  }) {
    final localizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final quality = purity?.ipQuality;
    final score = purity?.score;
    final exitIp = purity?.exitIp;

    if (purity == null ||
        (quality == null && score == null && exitIp == null)) {
      return [
        DetailRow(
          title: localizations.purityScoreLabel,
          value: Text(
            isLoadingIpQuality
                ? localizations.aiIpPurityLoading
                : localizations.purityNotTested,
            style: TextStyle(color: colorScheme.onSurfaceVariant),
          ),
        ),
      ];
    }

    final scoreColor = switch (purity.scoreLevel) {
      IpQualityLevel.good => colorScheme.success,
      IpQualityLevel.normal => colorScheme.warning,
      IpQualityLevel.risky => colorScheme.error,
    };
    final flags = [
      if (quality?.isBlacklisted == true) localizations.purityBlacklisted,
      if (quality?.isTor == true) localizations.ipFlagTor,
      if (quality?.isAbuser == true) localizations.ipFlagAbuser,
      if (quality?.isVpn == true) localizations.ipFlagVpn,
      if (quality?.isProxy == true) localizations.ipFlagProxy,
      if (quality?.isServer == true) localizations.purityServer,
      if (purity.maxRiskScore case final int risk)
        localizations.purityRiskScore(risk),
    ];

    return [
      DetailRow(
        title: localizations.purityScoreLabel,
        value: Text(
          score != null
              ? localizations.purityScore(score)
              : localizations.purityNotTested,
          style: TextStyle(
            color: score != null ? scoreColor : colorScheme.onSurfaceVariant,
          ),
        ),
      ),
      if (exitIp != null && exitIp.isNotEmpty)
        DetailRow(
          title: localizations.ipAddress,
          copyText: exitIp,
          value: IpQualityText(ip: exitIp),
        ),
      DetailRow(
        title: localizations.ipType,
        value: Text(
          quality?.type.label(context) ?? localizations.ipTypeUnknown,
        ),
      ),
      if (quality?.isNativeIp case final bool isNative)
        DetailRow(
          title: localizations.ipOriginLabel,
          value: Text(
            isNative
                ? localizations.ipNativeLabel
                : localizations.ipBroadcastLabel(
                    quality?.registeredCountry ?? '',
                  ),
            style: TextStyle(
              color: isNative ? colorScheme.success : colorScheme.warning,
            ),
          ),
        ),
      DetailRow(
        title: localizations.ipFlags,
        value: flags.isEmpty
            ? Text(
                localizations.purityClean,
                style: TextStyle(color: colorScheme.success),
              )
            : Wrap(
                spacing: 6,
                runSpacing: 4,
                alignment: WrapAlignment.end,
                children: [for (final flag in flags) MetaChip(label: flag)],
              ),
      ),
      if (quality?.organization case final String org when org.isNotEmpty)
        DetailRow(
          title: localizations.ipOrganization,
          copyText: org,
          value: Text(org),
        ),
      if (quality?.asn case final int asn)
        DetailRow(
          title: localizations.ipAsn,
          copyText: 'AS$asn',
          value: Text('AS$asn'),
        ),
      if (quality != null && quality.sourceReports.isNotEmpty)
        for (final report in quality.sourceReports)
          DetailRow(
            title: report.source.label,
            value: Text(_sourceSummary(context, report)),
          ),
    ];
  }

  String _sourceSummary(BuildContext context, IpQualitySourceReport report) {
    final localizations = context.appLocalizations;
    final parts = <String>[
      if (report.type case final IpType type) type.label(context),
      if (report.isBlacklisted) localizations.purityBlacklisted,
      if (report.isTor) localizations.ipFlagTor,
      if (report.isAbuser) localizations.ipFlagAbuser,
      if (report.isVpn) localizations.ipFlagVpn,
      if (report.isProxy) localizations.ipFlagProxy,
      if (report.isServer) localizations.purityServer,
      if (report.riskScore case final int risk)
        localizations.purityRiskScore(risk),
    ];
    return parts.isEmpty ? localizations.purityClean : parts.join(' · ');
  }
}

class _AiGatewayDetailRow extends StatelessWidget {
  const _AiGatewayDetailRow({
    required this.title,
    required this.value,
    required this.rowTooltip,
    required this.probeTooltip,
    required this.probeButtonKey,
    required this.isLoading,
    required this.onProbe,
    this.copyText,
  });

  final String title;
  final Widget value;
  final String rowTooltip;
  final String probeTooltip;
  final Key probeButtonKey;
  final bool isLoading;
  final VoidCallback? onProbe;
  final String? copyText;

  Future<void> _copy(BuildContext context, String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    dialogs.showBanner(context.appLocalizations.copySuccess);
  }

  @override
  Widget build(BuildContext context) {
    final copyText = this.copyText;
    return DecorationListItem(
      contentPadding: const EdgeInsets.only(left: 16, right: 10),
      onPressed: copyText == null ? null : () => _copy(context, copyText),
      title: Row(
        spacing: 6,
        children: [
          Expanded(
            child: HoverTooltip(
              message: rowTooltip,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                spacing: 16,
                children: [
                  Text(title),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: DefaultTextStyle.merge(
                        textAlign: TextAlign.end,
                        style: AppTextStyle.subheadline
                            .of(context)
                            .copyWith(
                              color: context.colorScheme.onSurfaceVariant,
                            ),
                        child: value,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          _SingleProbeButton(
            key: probeButtonKey,
            tooltip: probeTooltip,
            isLoading: isLoading,
            onPressed: onProbe,
          ),
        ],
      ),
    );
  }
}

class _SingleProbeButton extends StatelessWidget {
  const _SingleProbeButton({
    super.key,
    required this.tooltip,
    required this.isLoading,
    required this.onPressed,
  });

  static const _size = 28.0;
  static const _glyphSize = 15.0;

  final String tooltip;
  final bool isLoading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _size,
      height: 22,
      child: OverflowBox(
        minWidth: _size,
        maxWidth: _size,
        minHeight: _size,
        maxHeight: _size,
        child: IconButton(
          tooltip: tooltip,
          padding: EdgeInsets.zero,
          iconSize: _glyphSize,
          style: ButtonStyle.from(
            minimumSize: const Size.square(_size),
            fixedSize: const Size.square(_size),
            tapTargetSize: TapTargetSize.shrinkWrap,
            foregroundColor: context.colorScheme.onSurfaceVariant,
          ),
          onPressed: isLoading ? null : onPressed,
          icon: isLoading
              ? const ActivityIndicator(size: _glyphSize)
              : const GlyphIcon(AppGlyphs.refresh, size: _glyphSize),
        ),
      ),
    );
  }
}

class _AiGatewayBanner extends StatelessWidget {
  const _AiGatewayBanner({
    required this.label,
    required this.glyph,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  final String label;
  final Glyph glyph;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(color: backgroundColor, shape: AppShape.md),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          spacing: 8,
          children: [
            GlyphIcon(glyph, size: 16, color: foregroundColor),
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.footnote
                    .of(context, emphasized: true)
                    .copyWith(color: foregroundColor),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
