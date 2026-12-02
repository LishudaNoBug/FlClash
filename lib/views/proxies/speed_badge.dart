import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/proxies/ai_auto_probe_button.dart';
import 'package:fl_clash/views/proxies/speed_test_sheet.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

(Color bg, Color fg) _speedTierColors(
  ColorScheme colorScheme,
  SpeedTestTier tier,
) {
  return switch (tier) {
    SpeedTestTier.fast => (
      colorScheme.successContainer,
      colorScheme.onSuccessContainer,
    ),
    SpeedTestTier.medium => (
      colorScheme.warningContainer,
      colorScheme.onWarningContainer,
    ),
    SpeedTestTier.slow => (
      colorScheme.errorContainer,
      colorScheme.onErrorContainer,
    ),
  };
}

Color _speedTierTextColor(ColorScheme colorScheme, SpeedTestTier tier) {
  return switch (tier) {
    SpeedTestTier.fast => colorScheme.success,
    SpeedTestTier.medium => colorScheme.warning,
    SpeedTestTier.slow => colorScheme.error,
  };
}

String _formatDurationSeconds(int ms) {
  if (ms <= 0) {
    return '0s';
  }
  final seconds = ms / 1000.0;
  return '${seconds.toStringAsFixed(seconds >= 10 ? 0 : 1)}s';
}

String _buildSpeedTooltip(
  AppLocalizations l,
  SpeedTestResult result,
  DateTime now,
) {
  final lines = <String>[];
  if (result.hasDownload) {
    final partial = result.downloadPartial ? ' · ${l.speedTestPartialTag}' : '';
    lines.add(
      '${l.speedTestDownloadLabel}：${formatSpeedRate(result.downloadBps)}'
      '（${formatTransferSize(result.downloadBytes)} / '
      '${_formatDurationSeconds(result.downloadMs)}$partial）',
    );
  } else if (result.downloadError.isNotEmpty) {
    lines.add(
      '${l.speedTestDownloadLabel}：${_errorLabel(l, result.downloadError, result.downloadMessage)}',
    );
  }
  if (result.hasUpload) {
    final partial = result.uploadPartial ? ' · ${l.speedTestPartialTag}' : '';
    lines.add(
      '${l.speedTestUploadLabel}：${formatSpeedRate(result.uploadBps)}'
      '（${formatTransferSize(result.uploadBytes)} / '
      '${_formatDurationSeconds(result.uploadMs)}$partial）',
    );
  } else if (result.uploadError.isNotEmpty) {
    lines.add(
      '${l.speedTestUploadLabel}：${_errorLabel(l, result.uploadError, result.uploadMessage)}',
    );
  }
  if (result.landingProxyName.isNotEmpty) {
    lines.add(
      '${l.speedTestChainLabel}：${result.proxyName} → ${result.landingProxyName}',
    );
  }
  if (result.ttfbMs > 0) {
    lines.add('${l.speedTestTtfbLabel}：${result.ttfbMs} ms');
  }
  if (result.error.isNotEmpty && lines.isEmpty) {
    lines.add(_errorLabel(l, result.error, result.message));
  }
  final ago = formatAiAutoProbeLastChecked(l, result.testedAt, now: now);
  final host = Uri.tryParse(result.url)?.host ?? result.url;
  if (host.isNotEmpty) {
    lines.add('$host · $ago');
  } else {
    lines.add(ago);
  }
  return lines.join('\n');
}

String _errorLabel(AppLocalizations l, String code, String message) {
  return switch (code) {
    'auth_failed' => l.speedTestAuthFailedShort,
    'unsupported' => l.speedTestUploadUnsupported,
    'timeout' => l.timeout,
    _ =>
      message.isNotEmpty ? '${l.speedTestFailed}（$message）' : l.speedTestFailed,
  };
}

String _compactBadgeText(AppLocalizations l, SpeedTestResult result) {
  if (result.hasDownload && result.hasUpload) {
    return '↓${formatSpeedCompact(result.downloadBps)} ↑${formatSpeedCompact(result.uploadBps)}';
  }
  if (result.hasDownload) {
    return '↓${formatSpeedRate(result.downloadBps)}';
  }
  if (result.hasUpload) {
    return '↑${formatSpeedRate(result.uploadBps)}';
  }
  if (result.isAuthFailed) {
    return l.speedTestAuthFailedShort;
  }
  return l.speedTestFailed;
}

class ProxySpeedBadge extends ConsumerWidget {
  const ProxySpeedBadge({
    super.key,
    required this.proxy,
    this.groupName = '',
    required this.profileId,
    required this.previewProfileId,
    this.onTapResult,
  });

  final Proxy proxy;
  final String groupName;
  final int? profileId;
  final int? previewProfileId;
  final VoidCallback? onTapResult;

  Future<void> _triggerTest(BuildContext context, WidgetRef ref) async {
    final ready = await ensureSpeedTestConfigured(context, ref);
    if (!ready) {
      return;
    }
    ref
        .read(proxySpeedTestProvider.notifier)
        .testSingle(
          proxy: proxy,
          groupName: groupName,
          profileId: profileId,
          previewProfileId: previewProfileId,
        );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phase = ref.watch(
      scopedProxySpeedPhaseProvider((
        profileId: profileId,
        proxyName: proxy.name,
      )),
    );
    final result = ref.watch(
      scopedProxySpeedResultProvider((
        profileId: profileId,
        proxyName: proxy.name,
      )),
    );
    if (phase == null && result == null) {
      return const SizedBox.shrink();
    }

    final l = context.appLocalizations;
    final colorScheme = context.colorScheme;

    if (phase != null) {
      final isRunning = phase == SpeedTestPhase.running;
      return HoverTooltip(
        message: isRunning ? l.speedTestStop : l.speedTestQueued,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: isRunning
              ? () => ref.read(proxySpeedTestProvider.notifier).stop()
              : null,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: colorScheme.surfaceContainerHighest,
              shape: AppShape.xs,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  if (isRunning)
                    const ActivityIndicator(size: 10)
                  else
                    GlyphIcon(
                      AppGlyphs.clock,
                      size: 10,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  Text(
                    isRunning ? l.speedTestRunning : l.speedTestQueued,
                    maxLines: 1,
                    style: AppTextStyle.caption2
                        .of(context, emphasized: true)
                        .copyWith(color: colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final speedResult = result!;
    final (bg, fg) = speedResult.hasAnySpeed
        ? _speedTierColors(colorScheme, speedResult.speedTier)
        : (colorScheme.errorContainer, colorScheme.onErrorContainer);
    final label = _compactBadgeText(l, speedResult);
    final tooltip = _buildSpeedTooltip(l, speedResult, DateTime.now());

    return HoverTooltip(
      message: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: speedResult.isFailed
            ? () => unawaited(_triggerTest(context, ref))
            : onTapResult,
        child: DecoratedBox(
          decoration: ShapeDecoration(color: bg, shape: AppShape.xs),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.caption2
                  .of(context, emphasized: true)
                  .toTabular
                  .copyWith(color: fg),
            ),
          ),
        ),
      ),
    );
  }
}

class ProxySpeedSection extends ConsumerWidget {
  const ProxySpeedSection({
    super.key,
    required this.proxy,
    this.groupName = '',
    required this.profileId,
    required this.previewProfileId,
  });

  final Proxy proxy;
  final String groupName;
  final int? profileId;
  final int? previewProfileId;

  Future<void> _startSingleTest(BuildContext context, WidgetRef ref) async {
    final ready = await ensureSpeedTestConfigured(context, ref);
    if (!ready) {
      return;
    }
    ref
        .read(proxySpeedTestProvider.notifier)
        .testSingle(
          proxy: proxy,
          groupName: groupName,
          profileId: profileId,
          previewProfileId: previewProfileId,
        );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final config = ref.watch(speedTestConfigProvider);
    final phase = ref.watch(
      scopedProxySpeedPhaseProvider((
        profileId: profileId,
        proxyName: proxy.name,
      )),
    );
    final result = ref.watch(
      scopedProxySpeedResultProvider((
        profileId: profileId,
        proxyName: proxy.name,
      )),
    );
    final isBusy = phase != null;

    final items = <Widget>[];
    if (result != null) {
      if (result.hasDownload || result.downloadError.isNotEmpty) {
        final partial = result.downloadPartial
            ? ' · ${l.speedTestPartialTag}'
            : '';
        items.add(
          DetailRow(
            title: l.speedTestDownloadLabel,
            value: result.hasDownload
                ? Text(
                    '${formatSpeedRate(result.downloadBps)}（${formatTransferSize(result.downloadBytes)} / ${_formatDurationSeconds(result.downloadMs)}$partial）',
                    style: AppTextStyle.body
                        .of(context, emphasized: true)
                        .toTabular
                        .copyWith(
                          color: _speedTierTextColor(
                            colorScheme,
                            speedTierOf(result.downloadBps),
                          ),
                        ),
                  )
                : Text(
                    _errorLabel(
                      l,
                      result.downloadError,
                      result.downloadMessage,
                    ),
                    style: AppTextStyle.body
                        .of(context)
                        .copyWith(color: colorScheme.error),
                  ),
          ),
        );
      }
      if (result.hasUpload || result.uploadError.isNotEmpty) {
        final partial = result.uploadPartial
            ? ' · ${l.speedTestPartialTag}'
            : '';
        items.add(
          DetailRow(
            title: l.speedTestUploadLabel,
            value: result.hasUpload
                ? Text(
                    '${formatSpeedRate(result.uploadBps)}（${formatTransferSize(result.uploadBytes)} / ${_formatDurationSeconds(result.uploadMs)}$partial）',
                    style: AppTextStyle.body
                        .of(context, emphasized: true)
                        .toTabular
                        .copyWith(
                          color: _speedTierTextColor(
                            colorScheme,
                            speedTierOf(result.uploadBps),
                          ),
                        ),
                  )
                : Text(
                    _errorLabel(l, result.uploadError, result.uploadMessage),
                    style: AppTextStyle.body
                        .of(context)
                        .copyWith(color: colorScheme.error),
                  ),
          ),
        );
      }
      if (result.landingProxyName.isNotEmpty) {
        items.add(
          DetailRow(
            title: l.speedTestChainLabel,
            value: EmojiText(
              '${result.proxyName} → ${result.landingProxyName}',
              maxLines: 2,
            ),
          ),
        );
      }
      if (result.ttfbMs > 0) {
        items.add(
          DetailRow(
            title: l.speedTestTtfbLabel,
            value: Text('${result.ttfbMs} ms'),
          ),
        );
      }
      if (items.isEmpty && result.error.isNotEmpty) {
        items.add(
          DetailRow(
            title: l.speedTest,
            value: Text(
              _errorLabel(l, result.error, result.message),
              style: AppTextStyle.body
                  .of(context)
                  .copyWith(color: colorScheme.error),
            ),
          ),
        );
      }
      final ago = formatAiAutoProbeLastChecked(
        l,
        result.testedAt,
        now: DateTime.now(),
      );
      final host = Uri.tryParse(result.url)?.host ?? result.url;
      items.add(
        DetailRow(
          title: l.speedTestTargetLabel,
          value: Text(host.isNotEmpty ? '$host · $ago' : ago),
        ),
      );
    } else {
      items.add(
        ListItem(
          title: Text(
            '${l.speedTestConfigSummary(config.displayHost, config.sizeMb, speedTestDirectionsLabel(l, config))} · ${speedTestLandingDisplay(l, config.landingProxyName)}',
          ),
          subtitle: Text(l.speedTestNotTestedHint),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        generateSection(title: l.speedTestSection, items: items),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            TonalButton(
              key: const ValueKey('proxy_detail_speed_test_button'),
              size: TonalButtonSize.bar,
              glyph: isBusy ? AppGlyphs.close : AppGlyphs.speed,
              label: isBusy
                  ? l.speedTestStop
                  : (result != null ? l.speedTestRetest : l.speedTest),
              onPressed: isBusy
                  ? () => ref.read(proxySpeedTestProvider.notifier).stop()
                  : () => unawaited(_startSingleTest(context, ref)),
            ),
            TonalButton(
              key: const ValueKey('proxy_detail_speed_settings_button'),
              size: TonalButtonSize.bar,
              glyph: AppGlyphs.settings,
              label: l.speedTestSettings,
              onPressed: () => unawaited(showSpeedTestConfigSheet(context)),
            ),
          ],
        ),
      ],
    );
  }
}
