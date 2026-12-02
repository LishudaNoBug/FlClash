import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum ProxyTakeoverNoticeKind { tunConflict, noTakeover, notStarted }

ProxyTakeoverNoticeKind? resolveProxyTakeoverNoticeKind({
  required bool isWindows,
  required bool safeMode,
  required bool hasProfiles,
  required bool isStart,
  required bool systemProxy,
  required bool tunEnable,
  required List<String> tunConflicts,
  required bool showNotStarted,
}) {
  if (safeMode) {
    return null;
  }
  if (isWindows && tunEnable && tunConflicts.isNotEmpty) {
    return ProxyTakeoverNoticeKind.tunConflict;
  }
  if (isWindows && isStart && !systemProxy && !tunEnable) {
    return ProxyTakeoverNoticeKind.noTakeover;
  }
  if (showNotStarted && !isStart && hasProfiles) {
    return ProxyTakeoverNoticeKind.notStarted;
  }
  return null;
}

bool watchDashboardTakeoverNoticeVisible(WidgetRef ref) {
  final safeMode = ref.watch(safeModeProvider);
  final isStart = ref.watch(isStartProvider);
  final systemProxy = ref.watch(
    networkSettingProvider.select((state) => state.systemProxy),
  );
  final tunEnable = ref.watch(
    patchClashConfigProvider.select((state) => state.tun.enable),
  );
  final tunConflicts = ref.watch(externalTunConflictsProvider);
  return resolveProxyTakeoverNoticeKind(
        isWindows: system.isWindows,
        safeMode: safeMode,
        hasProfiles: true,
        isStart: isStart,
        systemProxy: systemProxy,
        tunEnable: tunEnable,
        tunConflicts: tunConflicts,
        showNotStarted: false,
      ) !=
      null;
}

class ProxyTakeoverNotice extends ConsumerStatefulWidget {
  const ProxyTakeoverNotice({
    super.key,
    this.showNotStarted = false,
    this.padding = EdgeInsets.zero,
  });

  final bool showNotStarted;
  final EdgeInsetsGeometry padding;

  @override
  ConsumerState<ProxyTakeoverNotice> createState() =>
      _ProxyTakeoverNoticeState();
}

class _ProxyTakeoverNoticeState extends ConsumerState<ProxyTakeoverNotice> {
  bool _rechecking = false;

  Future<void> _recheckConflicts() async {
    if (_rechecking) {
      return;
    }
    setState(() => _rechecking = true);
    try {
      await ref.read(externalTunConflictsProvider.notifier).refresh();
    } finally {
      if (mounted) {
        setState(() => _rechecking = false);
      }
    }
  }

  void _switchToSystemProxy() {
    ref
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith.tun(enable: false));
    ref
        .read(networkSettingProvider.notifier)
        .update((state) => state.copyWith(systemProxy: true));
  }

  void _enableSystemProxy() {
    ref
        .read(networkSettingProvider.notifier)
        .update((state) => state.copyWith(systemProxy: true));
  }

  void _startProxy() {
    ref.read(commonActionProvider.notifier).toggleRunning();
  }

  @override
  Widget build(BuildContext context) {
    final safeMode = ref.watch(safeModeProvider);
    final isStart = ref.watch(isStartProvider);
    final hasProfiles = ref.watch(
      profilesProvider.select((profiles) => profiles.isNotEmpty),
    );
    final systemProxy = ref.watch(
      networkSettingProvider.select((state) => state.systemProxy),
    );
    final tunEnable = ref.watch(
      patchClashConfigProvider.select((state) => state.tun.enable),
    );
    final tunConflicts = ref.watch(externalTunConflictsProvider);

    final kind = resolveProxyTakeoverNoticeKind(
      isWindows: system.isWindows,
      safeMode: safeMode,
      hasProfiles: hasProfiles,
      isStart: isStart,
      systemProxy: systemProxy,
      tunEnable: tunEnable,
      tunConflicts: tunConflicts,
      showNotStarted: widget.showNotStarted,
    );
    if (kind == null) {
      return const SizedBox.shrink();
    }

    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final surfaceLevel = context.raisedSurfaceLevel;

    final String message;
    final List<Widget> actions;
    switch (kind) {
      case ProxyTakeoverNoticeKind.tunConflict:
        message = appLocalizations.tunConflictNotice(tunConflicts.join(' / '));
        actions = [
          TonalButton(
            key: const ValueKey('takeover_notice_switch_system_proxy'),
            size: TonalButtonSize.compact,
            glyph: AppGlyphs.shuffle,
            label: appLocalizations.switchToSystemProxy,
            onPressed: _switchToSystemProxy,
          ),
          TonalButton(
            key: const ValueKey('takeover_notice_recheck_tun'),
            size: TonalButtonSize.compact,
            glyph: AppGlyphs.refresh,
            label: appLocalizations.recheck,
            onPressed: _rechecking ? null : _recheckConflicts,
          ),
        ];
      case ProxyTakeoverNoticeKind.noTakeover:
        message = appLocalizations.proxyNoTakeoverNotice;
        actions = [
          TonalButton(
            key: const ValueKey('takeover_notice_enable_system_proxy'),
            size: TonalButtonSize.compact,
            glyph: AppGlyphs.shuffle,
            label: appLocalizations.enableSystemProxyNow,
            onPressed: _enableSystemProxy,
          ),
        ];
      case ProxyTakeoverNoticeKind.notStarted:
        message = appLocalizations.proxyNotStartedNotice;
        actions = [
          TonalButton(
            key: const ValueKey('takeover_notice_start_now'),
            size: TonalButtonSize.compact,
            glyph: AppGlyphs.bolt,
            label: appLocalizations.startNow,
            onPressed: _startProxy,
          ),
        ];
    }

    return Padding(
      padding: widget.padding,
      child: DecoratedBox(
        key: ValueKey('proxy_takeover_notice_${kind.name}'),
        decoration: ShapeDecoration(
          color: surfaceLevel.colorOf(colorScheme),
          shape: AppShape.xl,
        ),
        child: SurfaceScope(
          level: surfaceLevel,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final narrow = constraints.maxWidth < 520;
                final icon = DecoratedBox(
                  decoration: ShapeDecoration(
                    color: colorScheme.warningContainer,
                    shape: AppShape.circle,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: GlyphIcon(
                      AppGlyphs.warning,
                      size: 16,
                      color: colorScheme.onWarningContainer,
                    ),
                  ),
                );
                final text = Text(
                  message,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.footnote
                      .of(context, emphasized: true)
                      .copyWith(color: colorScheme.onSurface),
                );
                final actionsRow = Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: actions,
                );
                if (narrow) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 8,
                    children: [
                      Row(
                        spacing: 10,
                        children: [
                          icon,
                          Expanded(child: text),
                        ],
                      ),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: actionsRow,
                      ),
                    ],
                  );
                }
                return Row(
                  spacing: 10,
                  children: [
                    icon,
                    Expanded(child: text),
                    actionsRow,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact inline pill shown in the Proxies header while the proxy is stopped,
/// clarifying that delay/GM probes do not mean browser traffic is proxied yet.
class ProxyNotStartedChip extends ConsumerWidget {
  const ProxyNotStartedChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isStart = ref.watch(isStartProvider);
    final safeMode = ref.watch(safeModeProvider);
    final hasProfiles = ref.watch(
      profilesProvider.select((profiles) => profiles.isNotEmpty),
    );
    if (isStart || safeMode || !hasProfiles) {
      return const SizedBox.shrink();
    }
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    return HoverTooltip(
      message: appLocalizations.proxyNotStartedNotice,
      child: PressSurface(
        key: const ValueKey('proxy_not_started_chip'),
        fill: colorScheme.warningContainer,
        foreground: colorScheme.onWarningContainer,
        shape: AppShape.full,
        minimum: const BoxConstraints(minHeight: 24),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        onPressed: () {
          ref.read(commonActionProvider.notifier).toggleRunning();
        },
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 5,
          children: [
            GlyphIcon(
              AppGlyphs.warning,
              size: 13,
              color: colorScheme.onWarningContainer,
            ),
            Flexible(
              child: Text(
                appLocalizations.proxyNotStartedChipLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.caption1
                    .of(context, emphasized: true)
                    .copyWith(color: colorScheme.onWarningContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
