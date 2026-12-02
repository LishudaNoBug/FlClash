import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'intranet_ip.dart';
import 'memory_info.dart';

const _pillHeight = 24.0;
const _iconSize = 13.0;
const _maxTextScaleFactor = 1.25;

class WindowHeaderStatus extends ConsumerWidget {
  const WindowHeaderStatus({
    super.key,
    this.compact = false,
    @visibleForTesting this.memoryReader,
  });

  final bool compact;
  final MemoryReader? memoryReader;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: _maxTextScaleFactor,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        spacing: 4,
        children: [
          _HeaderIntranetIp(compact: compact),
          _HeaderMemoryInfo(memoryReader: memoryReader),
        ],
      ),
    );
  }
}

class _HeaderIntranetIp extends ConsumerWidget {
  const _HeaderIntranetIp({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final localIp = ref.watch(localIpProvider);
    final allowLan = ref.watch(
      patchClashConfigProvider.select((state) => state.allowLan),
    );
    final port = ref.watch(
      patchClashConfigProvider.select((state) => state.mixedPort),
    );
    final address = localIp == null || localIp.isEmpty
        ? null
        : allowLan
        ? '$localIp:$port'
        : localIp;
    final ipLabel =
        address ?? (localIp == null ? '…' : appLocalizations.noNetwork);
    final ipTooltip = address != null
        ? '${appLocalizations.intranetIP} · ${appLocalizations.copy}'
        : appLocalizations.intranetIP;
    final lanFill = allowLan
        ? colorScheme.primaryContainer
        : Colors.transparent;
    final lanForeground = allowLan
        ? colorScheme.onPrimaryContainer
        : colorScheme.onSurfaceVariant;
    final lanTooltip = allowLan
        ? '${appLocalizations.allowLan} · ${appLocalizations.portValue(port)}'
        : '${appLocalizations.allowLan} · ${appLocalizations.disabled}';

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      spacing: 2,
      children: [
        Tooltip(
          message: ipTooltip,
          child: PressSurface(
            fill: Colors.transparent,
            foreground: colorScheme.onSurfaceVariant,
            shape: AppShape.full,
            minimum: const BoxConstraints(minHeight: _pillHeight),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            onPressed: address == null
                ? null
                : () {
                    unawaited(copyToClipboard(context, address));
                  },
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: [
                const GlyphIcon(AppGlyphs.devices, size: _iconSize),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: compact ? 160 : 200),
                  child: Text(
                    ipLabel,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.caption1
                        .of(context)
                        .toTabular
                        .copyWith(
                          color: address != null
                              ? colorScheme.onSurface
                              : colorScheme.onSurfaceVariant,
                        ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Semantics(
          toggled: allowLan,
          button: true,
          label: appLocalizations.allowLan,
          child: Tooltip(
            message: lanTooltip,
            child: PressSurface(
              fill: lanFill,
              foreground: lanForeground,
              shape: AppShape.full,
              minimum: const BoxConstraints(minHeight: _pillHeight),
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 6 : 8,
                vertical: 2,
              ),
              onPressed: () {
                ref
                    .read(patchClashConfigProvider.notifier)
                    .update((state) => state.copyWith(allowLan: !allowLan));
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  GlyphIcon(
                    AppGlyphs.wifi,
                    size: _iconSize,
                    fill: allowLan ? 1 : null,
                  ),
                  if (!compact)
                    Text(
                      appLocalizations.allowLan,
                      maxLines: 1,
                      softWrap: false,
                      style: AppTextStyle.caption1
                          .of(context, emphasized: allowLan)
                          .copyWith(color: lanForeground),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HeaderMemoryInfo extends ConsumerStatefulWidget {
  const _HeaderMemoryInfo({this.memoryReader});

  final MemoryReader? memoryReader;

  @override
  ConsumerState<_HeaderMemoryInfo> createState() => _HeaderMemoryInfoState();
}

class _HeaderMemoryInfoState extends ConsumerState<_HeaderMemoryInfo>
    with WidgetsBindingObserver, ActivePollingMixin<_HeaderMemoryInfo> {
  final _memoryStateNotifier = ValueNotifier<MemorySnapshot>(
    const MemorySnapshot(),
  );
  var _detailOpen = false;

  @override
  Duration get pollInterval => const Duration(seconds: 2);

  @override
  bool get canPoll => super.canPoll && !_detailOpen;

  @override
  void dispose() {
    _memoryStateNotifier.dispose();
    super.dispose();
  }

  @override
  Future<void> poll(PollGuard isCurrent) async {
    final memory = await readMemorySnapshot(ref, widget.memoryReader);
    if (memory == null || !isCurrent()) {
      return;
    }
    _memoryStateNotifier.value = memory;
  }

  Future<void> _showDetail() async {
    if (_detailOpen) {
      return;
    }
    // WindowHeader sits above the app Navigator, so open the sheet inside it.
    final sheetContext =
        globalState.navigatorKey.currentContext ??
        Navigator.maybeOf(context)?.context;
    if (sheetContext == null || !sheetContext.mounted) {
      return;
    }
    _detailOpen = true;
    stopPolling();
    try {
      await showNestedSheet<void>(
        sheetContext,
        builder: (_) => MemoryDetailSheet(
          initial: _memoryStateNotifier.value,
          memoryReader: widget.memoryReader,
        ),
      );
    } finally {
      if (mounted) {
        _detailOpen = false;
        restartPolling();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    return ValueListenableBuilder<MemorySnapshot>(
      valueListenable: _memoryStateNotifier,
      builder: (context, memory, _) {
        final total = memory.total.traffic;
        final appTraffic = memory.app.traffic;
        final coreTraffic = memory.coreTotal.traffic;
        final tooltip =
            '${appLocalizations.memoryInfo} · '
            '${appLocalizations.app} ${appTraffic.value} ${appTraffic.unit} / '
            '${appLocalizations.core} ${coreTraffic.value} ${coreTraffic.unit}';
        return Tooltip(
          message: tooltip,
          child: PressSurface(
            fill: Colors.transparent,
            foreground: colorScheme.onSurfaceVariant,
            shape: AppShape.full,
            minimum: const BoxConstraints(minHeight: _pillHeight),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            onPressed: () {
              unawaited(_showDetail());
            },
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: [
                const GlyphIcon(AppGlyphs.memory, size: _iconSize),
                Text(
                  '${total.value} ${total.unit}',
                  maxLines: 1,
                  softWrap: false,
                  style: AppTextStyle.caption1
                      .of(context)
                      .toTabular
                      .copyWith(color: colorScheme.onSurface),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
