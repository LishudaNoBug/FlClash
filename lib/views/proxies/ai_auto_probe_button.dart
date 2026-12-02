import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

String formatAiAutoProbeLastChecked(
  AppLocalizations l,
  DateTime? lastCheckedAt, {
  required DateTime now,
}) {
  if (lastCheckedAt == null) {
    return l.aiAutoProbeNeverChecked;
  }
  final diff = now.difference(lastCheckedAt);
  if (diff.isNegative || diff.inSeconds < 60) {
    return l.justNow;
  }
  final minutes = diff.inMinutes;
  if (minutes < 60) {
    return l.aiAutoProbeMinutesAgo(minutes);
  }
  final hours = diff.inHours;
  if (hours < 24) {
    return l.hoursAgo(hours);
  }
  return l.daysAgo(diff.inDays);
}

class AiAutoProbeButton extends ConsumerWidget {
  const AiAutoProbeButton({super.key});

  Future<void> _pickCustomInterval(
    BuildContext context,
    WidgetRef ref,
    int currentMinutes,
  ) async {
    final l = context.appLocalizations;
    final raw = await dialogs.showCommonDialog<String>(
      context: context,
      child: InputDialog(
        title: l.aiAutoProbeCustomIntervalTitle,
        labelText: l.aiAutoProbeCustomIntervalHint,
        suffixText: l.minutes,
        value: '$currentMinutes',
        keyboardType: TextInputType.number,
        selectAll: true,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(4),
        ],
        validator: (value) {
          final parsed = int.tryParse(value?.trim() ?? '');
          if (parsed == null ||
              parsed < aiAutoProbeMinIntervalMinutes ||
              parsed > aiAutoProbeMaxIntervalMinutes) {
            return l.aiAutoProbeCustomIntervalInvalid;
          }
          return null;
        },
      ),
    );
    if (raw == null) {
      return;
    }
    final minutes = int.tryParse(raw.trim());
    if (minutes == null) {
      return;
    }
    ref
        .read(aiAutoProbeProvider.notifier)
        .setIntervalMinutes(minutes, enabled: true);
  }

  List<PopupMenuItem> _buildMenuItems(
    BuildContext context,
    WidgetRef ref, {
    required AiAutoProbeState state,
    required String lastCheckedDesc,
    required bool canRunNow,
  }) {
    final l = context.appLocalizations;
    final controller = ref.read(aiAutoProbeProvider.notifier);
    final isCustom = !aiAutoProbePresetMinutes.contains(state.intervalMinutes);
    return [
      PopupMenuItem(
        glyph: AppGlyphs.radar,
        label: state.enabled ? l.aiAutoProbeToggleOff : l.aiAutoProbeToggleOn,
        subtitle: l.aiAutoProbeLastChecked(lastCheckedDesc),
        checked: state.enabled,
        onPressed: () => controller.setEnabled(!state.enabled),
      ),
      for (final minutes in aiAutoProbePresetMinutes)
        PopupMenuItem(
          label: l.aiAutoProbeEveryMinutes(minutes),
          checked: state.enabled && state.intervalMinutes == minutes,
          section: minutes == aiAutoProbePresetMinutes.first
              ? const PopupMenuSection()
              : null,
          onPressed: () =>
              controller.setIntervalMinutes(minutes, enabled: true),
        ),
      PopupMenuItem(
        glyph: AppGlyphs.clock,
        label: l.aiAutoProbeCustomInterval,
        subtitle: isCustom
            ? l.aiAutoProbeCurrentCustom(state.intervalMinutes)
            : null,
        checked: state.enabled && isCustom,
        onPressed: () {
          unawaited(_pickCustomInterval(context, ref, state.intervalMinutes));
        },
      ),
      PopupMenuItem(
        glyph: AppGlyphs.refresh,
        label: l.aiAutoProbeNow,
        section: const PopupMenuSection(),
        onPressed: canRunNow ? () => unawaited(controller.runNow()) : null,
      ),
    ];
  }

  String _pillLabel(
    AppLocalizations l, {
    required AiAutoProbeState state,
    required DateTime? lastCheckedAt,
    required String agoText,
  }) {
    if (state.isProbing) {
      return l.aiAutoProbeProbing;
    }
    if (state.enabled) {
      final intervalShort = l.aiAutoProbeIntervalShort(state.intervalMinutes);
      return '${l.aiAutoProbeShort} $intervalShort · $agoText';
    }
    if (lastCheckedAt != null) {
      return '${l.aiAutoProbeShort} · $agoText';
    }
    return l.aiAutoProbe;
  }

  Widget _buildPill(
    BuildContext context,
    WidgetRef ref, {
    required AiAutoProbeState state,
    required DateTime? lastCheckedAt,
    required bool isBusy,
    required bool isCoreConnected,
    required DateTime now,
  }) {
    final l = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final isMobile = ViewScope.isMobileOf(context);
    final agoText = formatAiAutoProbeLastChecked(l, lastCheckedAt, now: now);
    final lastCheckedSummary = l.aiAutoProbeLastChecked(agoText);
    final tooltip = state.enabled
        ? l.aiAutoProbeTooltipEnabled(state.intervalMinutes, lastCheckedSummary)
        : l.aiAutoProbeTooltipDisabled(lastCheckedSummary);
    final label = _pillLabel(
      l,
      state: state,
      lastCheckedAt: lastCheckedAt,
      agoText: agoText,
    );
    final fill = state.enabled
        ? colorScheme.primary
        : context.raisedSurfaceLevel.colorOf(colorScheme);
    final foreground = state.enabled
        ? colorScheme.onPrimary
        : colorScheme.onSurfaceVariant;
    final canRunNow = !isBusy && isCoreConnected;

    return PopupAnchor(
      targetBuilder: (open) => HoverTooltip(
        message: tooltip,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: TonalButtonSize.section.button,
            maxWidth: isMobile ? 168 : 260,
          ),
          child: PressSurface(
            key: const ValueKey('ai_auto_probe_button'),
            fill: fill,
            foreground: foreground,
            shape: AppShape.full,
            minimum: BoxConstraints(minHeight: TonalButtonSize.section.button),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            onPressed: open,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 5,
              children: [
                if (state.isProbing)
                  ActivityIndicator(size: 14, color: foreground)
                else
                  GlyphIcon(
                    AppGlyphs.radar,
                    size: 15,
                    fill: state.enabled ? 1 : 0,
                    color: foreground,
                  ),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.caption1
                        .of(context, emphasized: true)
                        .copyWith(color: foreground),
                  ),
                ),
                GlyphIcon(AppGlyphs.caretDown, size: 12, color: foreground),
              ],
            ),
          ),
        ),
      ),
      popupBuilder: (_) => PopupMenu(
        maxVisibleItems: 10,
        items: _buildMenuItems(
          context,
          ref,
          state: state,
          lastCheckedDesc: agoText,
          canRunNow: canRunNow,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(aiAutoProbeProvider);
    final lastCheckedAt = ref.watch(activeProfileAiLastCheckedAtProvider);
    final isBusy =
        state.isProbing ||
        ref.watch(pendingPurityTestsProvider.select((s) => s.isNotEmpty)) ||
        ref.watch(purityTestingGroupsProvider.select((s) => s.isNotEmpty));
    final isCoreConnected = ref.watch(
      coreStatusProvider.select((status) => status == CoreStatus.connected),
    );
    final clock = ref.watch(aiClockProvider);

    if (lastCheckedAt == null) {
      return _buildPill(
        context,
        ref,
        state: state,
        lastCheckedAt: null,
        isBusy: isBusy,
        isCoreConnected: isCoreConnected,
        now: clock(),
      );
    }
    return TickBuilder(
      duration: const Duration(minutes: 1),
      builder: (context, _) => _buildPill(
        context,
        ref,
        state: state,
        lastCheckedAt: lastCheckedAt,
        isBusy: isBusy,
        isCoreConnected: isCoreConnected,
        now: clock(),
      ),
    );
  }
}
