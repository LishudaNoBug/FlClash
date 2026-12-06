import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/form/form.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:fl_clash/views/proxies/ai_auto_probe_button.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

bool canAutoSelectGroup(Group group, List<Group> allGroups) {
  if (aiDualTrackGroupNames.contains(group.name)) {
    return false;
  }
  final supportsSelect =
      group.type == GroupType.Selector ||
      group.type == GroupType.Fallback ||
      group.type == GroupType.URLTest;
  if (!supportsSelect) {
    return false;
  }
  final fullGroup = allGroups.getGroup(group.name) ?? group;
  var testable = 0;
  for (final proxy in fullGroup.all) {
    if (isPurityTestableProxy(proxy, allGroups)) {
      testable++;
      if (testable >= 2) {
        return true;
      }
    }
  }
  return false;
}

String autoSelectPreferenceLabel(
  AppLocalizations l,
  AutoSelectPreference preference,
) {
  return switch (preference) {
    AutoSelectPreference.lowLatency => l.autoSelectPrefLowLatency,
    AutoSelectPreference.balanced => l.autoSelectPrefBalanced,
    AutoSelectPreference.highBandwidth => l.autoSelectPrefHighBandwidth,
  };
}

String autoSelectPreferenceDesc(
  AppLocalizations l,
  AutoSelectPreference preference,
) {
  return switch (preference) {
    AutoSelectPreference.lowLatency => l.autoSelectPrefLowLatencyDesc,
    AutoSelectPreference.balanced => l.autoSelectPrefBalancedDesc,
    AutoSelectPreference.highBandwidth => l.autoSelectPrefHighBandwidthDesc,
  };
}

String _historyOutcomeTitle(AppLocalizations l, AutoSelectHistoryEntry entry) {
  return switch (entry.outcome) {
    AutoSelectRunOutcome.switched =>
      entry.toProxy != null
          ? '${l.autoSelectOutcomeSwitched} → ${entry.toProxy}'
          : l.autoSelectOutcomeSwitched,
    AutoSelectRunOutcome.currentUnavailableSwitched =>
      entry.toProxy != null
          ? '${l.autoSelectOutcomeUnavailableSwitched} → ${entry.toProxy}'
          : l.autoSelectOutcomeUnavailableSwitched,
    AutoSelectRunOutcome.keptCurrent =>
      entry.toProxy != null
          ? '${l.autoSelectOutcomeKeptCurrent}（${entry.toProxy}）'
          : l.autoSelectOutcomeKeptCurrent,
    AutoSelectRunOutcome.allFailed => l.autoSelectOutcomeAllFailed,
    AutoSelectRunOutcome.yielded => l.autoSelectOutcomeYielded,
    AutoSelectRunOutcome.skippedManualCooldown =>
      l.autoSelectOutcomeManualCooldown,
    AutoSelectRunOutcome.skippedNonWifi => l.autoSelectOutcomeNonWifi,
    AutoSelectRunOutcome.skippedNoCandidates => l.autoSelectOutcomeNoCandidates,
  };
}

String _historyOutcomeSubtitle(
  AppLocalizations l,
  AutoSelectHistoryEntry entry,
  DateTime now,
) {
  final parts = <String>[
    formatAiAutoProbeLastChecked(l, entry.timestamp, now: now),
  ];
  if (entry.toScore != null) {
    final scorePart =
        entry.fromScore != null &&
            (entry.outcome == AutoSelectRunOutcome.switched ||
                entry.outcome ==
                    AutoSelectRunOutcome.currentUnavailableSwitched)
        ? '${entry.fromScore!.round()}→${entry.toScore!.round()}分'
        : l.autoSelectScoreBadge(entry.toScore!.round());
    parts.add(scorePart);
  }
  if (entry.toDelayMs != null && entry.toDelayMs! > 0) {
    parts.add('${entry.toDelayMs}ms');
  }
  if (entry.toDownloadBps != null && entry.toDownloadBps! > 0) {
    final down = '↓${formatSpeedCompact(entry.toDownloadBps!)}';
    final up = entry.toUploadBps != null && entry.toUploadBps! > 0
        ? ' ↑${formatSpeedCompact(entry.toUploadBps!)}'
        : '';
    parts.add('$down$up');
  }
  return parts.join(' · ');
}

Future<void> _pickCustomIntervalMinutes(
  BuildContext context,
  WidgetRef ref, {
  required int? profileId,
  required String groupName,
  required int currentMinutes,
}) async {
  final l = context.appLocalizations;
  final raw = await dialogs.showCommonDialog<String>(
    context: context,
    child: InputDialog(
      title: l.autoSelectCustomIntervalTitle,
      labelText: l.autoSelectCustomIntervalHint,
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
            parsed < autoSelectMinIntervalMinutes ||
            parsed > autoSelectMaxIntervalMinutes) {
          return l.autoSelectCustomIntervalInvalid;
        }
        return null;
      },
    ),
  );
  if (raw == null) {
    return;
  }
  final parsed = int.tryParse(raw.trim());
  if (parsed == null) {
    return;
  }
  ref
      .read(proxyAutoSelectProvider.notifier)
      .setIntervalMinutes(profileId, groupName, parsed, enabled: true);
}

List<PopupMenuItem> buildGroupAutoSelectMenuItems(
  BuildContext context,
  WidgetRef ref, {
  required Group group,
  required int? profileId,
  required List<Group> allGroups,
  required int? previewId,
}) {
  if (previewId != null ||
      profileId == null ||
      !canAutoSelectGroup(group, allGroups)) {
    return const [];
  }
  final l = context.appLocalizations;
  final config = ref
      .read(proxyAutoSelectProvider)
      .configFor(profileId, group.name);
  final runtime = ref
      .read(proxyAutoSelectProvider)
      .runtimeFor(profileId, group.name);
  final controller = ref.read(proxyAutoSelectProvider.notifier);
  final isCustom = !autoSelectPresetIntervalMinutes.contains(
    config.intervalMinutes,
  );
  final summarySubtitle = config.enabled
      ? l.autoSelectEnabledSummary(
          l.autoSelectEveryMinutes(config.intervalMinutes),
          autoSelectPreferenceLabel(l, config.preference),
        )
      : l.autoSelectDisabledSummary;

  return [
    PopupMenuItem(
      glyph: AppGlyphs.sparkle,
      label: config.enabled ? l.autoSelectToggleOff : l.autoSelectToggleOn,
      subtitle: summarySubtitle,
      checked: config.enabled,
      onPressed: () =>
          controller.setEnabled(profileId, group.name, !config.enabled),
    ),
    PopupMenuItem(
      glyph: AppGlyphs.clock,
      label: l.autoSelectIntervalLabel,
      subtitle: l.autoSelectEveryMinutes(config.intervalMinutes),
      subItems: [
        for (final minutes in autoSelectPresetIntervalMinutes)
          PopupMenuItem(
            label: l.autoSelectEveryMinutes(minutes),
            checked: config.enabled && config.intervalMinutes == minutes,
            onPressed: () => controller.setIntervalMinutes(
              profileId,
              group.name,
              minutes,
              enabled: true,
            ),
          ),
        PopupMenuItem(
          glyph: AppGlyphs.edit,
          label: l.autoSelectCustomInterval,
          subtitle: isCustom
              ? l.autoSelectEveryMinutes(config.intervalMinutes)
              : null,
          checked: config.enabled && isCustom,
          section: const PopupMenuSection(),
          onPressed: () {
            unawaited(
              _pickCustomIntervalMinutes(
                context,
                ref,
                profileId: profileId,
                groupName: group.name,
                currentMinutes: config.intervalMinutes,
              ),
            );
          },
        ),
      ],
    ),
    if (runtime.isRunning)
      PopupMenuItem(
        glyph: AppGlyphs.close,
        label: l.autoSelectStop,
        onPressed: () =>
            controller.stop(profileId: profileId, groupName: group.name),
      )
    else
      PopupMenuItem(
        glyph: AppGlyphs.refresh,
        label: l.autoSelectRunNow,
        onPressed: () => unawaited(
          controller.runNow(
            profileId: profileId,
            groupName: group.name,
            bypassIdleCheck: true,
          ),
        ),
      ),
    PopupMenuItem(
      glyph: AppGlyphs.sliders,
      label: l.autoSelectSettings,
      onPressed: () => unawaited(
        showAutoSelectConfigSheet(
          context,
          profileId: profileId,
          groupName: group.name,
        ),
      ),
    ),
  ];
}

Future<bool> showAutoSelectConfigSheet(
  BuildContext context, {
  required int? profileId,
  required String groupName,
}) async {
  if (profileId == null) {
    return false;
  }
  final saved = await showFormSheet<bool>(
    context: context,
    builder: (_) =>
        _AutoSelectConfigForm(profileId: profileId, groupName: groupName),
  );
  return saved == true;
}

class _AutoSelectConfigForm extends ConsumerStatefulWidget {
  const _AutoSelectConfigForm({
    required this.profileId,
    required this.groupName,
  });

  final int profileId;
  final String groupName;

  @override
  ConsumerState<_AutoSelectConfigForm> createState() =>
      _AutoSelectConfigFormState();
}

class _AutoSelectConfigFormState extends ConsumerState<_AutoSelectConfigForm> {
  late bool _enabled;
  late final TextEditingController _intervalController;
  late AutoSelectPreference _preference;
  late int _topCandidates;
  late int _sizeMb;
  late bool _testUpload;
  late bool _respectFilter;
  late int _idleThresholdKbps;
  late int _idleWindowSeconds;
  late int _switchScoreMargin;
  late int _manualCooldownMinutes;
  late bool _wifiOnly;

  @override
  void initState() {
    super.initState();
    final current = ref
        .read(proxyAutoSelectProvider)
        .configFor(widget.profileId, widget.groupName);
    _enabled = current.enabled;
    _intervalController = TextEditingController(
      text: '${current.intervalMinutes}',
    );
    _preference = current.preference;
    _topCandidates = current.topCandidates;
    _sizeMb = current.sizeMb;
    _testUpload = current.testUpload;
    _respectFilter = current.respectFilter;
    _idleThresholdKbps = current.idleThresholdKbps;
    _idleWindowSeconds = current.idleWindowSeconds;
    _switchScoreMargin = current.switchScoreMargin;
    _manualCooldownMinutes = current.manualCooldownMinutes;
    _wifiOnly = current.wifiOnly;
  }

  @override
  void dispose() {
    _intervalController.dispose();
    super.dispose();
  }

  String? _validateInterval(AppLocalizations l) {
    final parsed = int.tryParse(_intervalController.text.trim());
    if (parsed == null ||
        parsed < autoSelectMinIntervalMinutes ||
        parsed > autoSelectMaxIntervalMinutes) {
      return l.autoSelectCustomIntervalInvalid;
    }
    return null;
  }

  void _handleSave() {
    final l = context.appLocalizations;
    if (_validateInterval(l) != null) {
      return;
    }
    final intervalMinutes = int.parse(_intervalController.text.trim());
    final existing = ref
        .read(proxyAutoSelectProvider)
        .configFor(widget.profileId, widget.groupName);
    ref
        .read(proxyAutoSelectProvider.notifier)
        .updateGroupConfig(
          widget.profileId,
          widget.groupName,
          existing.copyWith(
            enabled: _enabled,
            intervalMinutes: intervalMinutes,
            preference: _preference,
            topCandidates: _topCandidates,
            sizeMb: _sizeMb,
            testUpload: _testUpload,
            respectFilter: _respectFilter,
            idleThresholdKbps: _idleThresholdKbps,
            idleWindowSeconds: _idleWindowSeconds,
            switchScoreMargin: _switchScoreMargin,
            manualCooldownMinutes: _manualCooldownMinutes,
            wifiOnly: _wifiOnly,
          ),
        );
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final intervalError = _validateInterval(l);
    final history = ref.watch(
      groupAutoSelectHistoryProvider((
        profileId: widget.profileId,
        groupName: widget.groupName,
      )),
    );
    final now = ref.read(autoSelectClockProvider)();
    final isAndroid = ref.watch(autoSelectIsAndroidProvider);

    return FormPage(
      title: '${l.autoSelectSettings} · ${widget.groupName}',
      onSave: _handleSave,
      error: intervalError,
      children: [
        generateSection(
          title: l.autoSelectSectionSchedule,
          items: [
            ListItem.toggle(
              title: Text(l.autoSelectToggleOn),
              value: _enabled,
              onChanged: (value) => setState(() => _enabled = value),
            ),
            FormRow(
              title: '${l.autoSelectIntervalLabel} (${l.minutes})',
              invalid: intervalError != null,
              trailing: FormRowTextField(
                controller: _intervalController,
                hintText: l.autoSelectCustomIntervalHint,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
                onChanged: (_) => setState(() {}),
                onFieldSubmitted: (_) => _handleSave(),
              ),
            ),
            ListItem<AutoSelectPreference>.options(
              title: Text(l.autoSelectPreferenceLabel),
              subtitle: Text(autoSelectPreferenceDesc(l, _preference)),
              options: AutoSelectPreference.values,
              value: _preference,
              textBuilder: (value) => autoSelectPreferenceLabel(l, value),
              onChanged: (value) => setState(() => _preference = value),
            ),
          ],
        ),
        generateSection(
          title: l.autoSelectSectionSpeed,
          items: [
            ListItem<int>.options(
              title: Text(l.autoSelectTopCandidatesLabel),
              options: autoSelectPresetTopCandidates,
              value: _topCandidates,
              textBuilder: (value) => l.autoSelectCandidatesCount(value),
              onChanged: (value) => setState(() => _topCandidates = value),
            ),
            ListItem<int>.options(
              title: Text(l.autoSelectSizeLabel),
              options: autoSelectPresetSizeMb,
              value: _sizeMb,
              textBuilder: (value) => l.speedTestMegabytes(value),
              onChanged: (value) => setState(() => _sizeMb = value),
            ),
            ListItem.toggle(
              title: Text(l.autoSelectTestUploadLabel),
              subtitle: Text(l.autoSelectTestUploadSubtitle),
              value: _testUpload,
              onChanged: (value) => setState(() => _testUpload = value),
            ),
            ListItem.toggle(
              title: Text(l.autoSelectRespectFilterLabel),
              subtitle: Text(l.autoSelectRespectFilterSubtitle),
              value: _respectFilter,
              onChanged: (value) => setState(() => _respectFilter = value),
            ),
          ],
        ),
        generateSection(
          title: l.autoSelectSectionIdle,
          items: [
            ListItem<int>.options(
              title: Text(l.autoSelectIdleThresholdLabel),
              options: autoSelectPresetIdleThresholdKbps,
              value: _idleThresholdKbps,
              textBuilder: (value) => l.autoSelectKbps(value),
              onChanged: (value) => setState(() => _idleThresholdKbps = value),
            ),
            ListItem<int>.options(
              title: Text(l.autoSelectIdleWindowLabel),
              options: autoSelectPresetIdleWindowSeconds,
              value: _idleWindowSeconds,
              textBuilder: (value) => l.speedTestSeconds(value),
              onChanged: (value) => setState(() => _idleWindowSeconds = value),
            ),
            ListItem<int>.options(
              title: Text(l.autoSelectSwitchMarginLabel),
              options: autoSelectPresetSwitchMargins,
              value: _switchScoreMargin,
              textBuilder: (value) => l.autoSelectPoints(value),
              onChanged: (value) => setState(() => _switchScoreMargin = value),
            ),
            ListItem<int>.options(
              title: Text(l.autoSelectManualCooldownLabel),
              options: autoSelectPresetManualCooldownMinutes,
              value: _manualCooldownMinutes,
              textBuilder: (value) => value == 0
                  ? l.autoSelectManualCooldownOff
                  : l.autoSelectManualCooldownMinutes(value),
              onChanged: (value) =>
                  setState(() => _manualCooldownMinutes = value),
            ),
            if (isAndroid)
              ListItem.toggle(
                title: Text(l.autoSelectWifiOnlyLabel),
                subtitle: Text(l.autoSelectWifiOnlySubtitle),
                value: _wifiOnly,
                onChanged: (value) => setState(() => _wifiOnly = value),
              ),
          ],
        ),
        generateSection(
          title: l.autoSelectSectionHistory,
          items: [
            if (history.isEmpty)
              ListItem(title: Text(l.autoSelectHistoryEmpty))
            else ...[
              for (final entry in history)
                ListItem(
                  title: Text(_historyOutcomeTitle(l, entry)),
                  subtitle: Text(_historyOutcomeSubtitle(l, entry, now)),
                ),
              ListItem(
                leading: const GlyphIcon(AppGlyphs.clearAll, size: 18),
                title: Text(l.autoSelectClearHistory),
                onTap: () {
                  ref
                      .read(proxyAutoSelectProvider.notifier)
                      .clearHistory(widget.profileId, widget.groupName);
                },
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class GroupAutoSelectStatusChip extends ConsumerWidget {
  const GroupAutoSelectStatusChip({
    super.key,
    required this.profileId,
    required this.groupName,
  });

  final int? profileId;
  final String groupName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (profileId == null) {
      return const SizedBox.shrink();
    }
    final config = ref.watch(
      groupAutoSelectConfigProvider((
        profileId: profileId,
        groupName: groupName,
      )),
    );
    final runtime = ref.watch(
      groupAutoSelectRuntimeProvider((
        profileId: profileId,
        groupName: groupName,
      )),
    );
    if (!config.enabled && runtime.phase == AutoSelectPhase.idle) {
      return const SizedBox.shrink();
    }

    final l = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final history = ref.watch(
      groupAutoSelectHistoryProvider((
        profileId: profileId,
        groupName: groupName,
      )),
    );
    final now = ref.read(autoSelectClockProvider)();

    final String label;
    final Color bgColor;
    final Color fgColor;
    final bool showSpinner;

    switch (runtime.phase) {
      case AutoSelectPhase.delayScreening:
        label = l.autoSelectScreeningProgress(runtime.completed, runtime.total);
        bgColor = colorScheme.primary.withValues(alpha: 0.12);
        fgColor = colorScheme.primary;
        showSpinner = true;
      case AutoSelectPhase.speedTesting:
        label = l.autoSelectSpeedProgress(runtime.completed, runtime.total);
        bgColor = colorScheme.primary.withValues(alpha: 0.12);
        fgColor = colorScheme.primary;
        showSpinner = true;
      case AutoSelectPhase.waitingIdle:
        label = l.autoSelectWaitingIdle;
        bgColor = colorScheme.warningContainer;
        fgColor = colorScheme.onWarningContainer;
        showSpinner = false;
      case AutoSelectPhase.yielded:
        label = l.autoSelectYielded;
        bgColor = colorScheme.warningContainer;
        fgColor = colorScheme.onWarningContainer;
        showSpinner = false;
      case AutoSelectPhase.idle:
        label = l.autoSelectChipEnabled(
          l.autoSelectIntervalShort(config.intervalMinutes),
        );
        bgColor = colorScheme.primary.withValues(alpha: 0.10);
        fgColor = colorScheme.primary;
        showSpinner = false;
    }

    final tooltipLines = <String>[
      '${l.autoSelectTitle} · ${l.autoSelectEveryMinutes(config.intervalMinutes)} · ${autoSelectPreferenceLabel(l, config.preference)}',
      if (history.isNotEmpty)
        '${_historyOutcomeTitle(l, history.first)}（${_historyOutcomeSubtitle(l, history.first, now)}）',
    ];

    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: HoverTooltip(
        message: tooltipLines.join('\n'),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => unawaited(
            showAutoSelectConfigSheet(
              context,
              profileId: profileId,
              groupName: groupName,
            ),
          ),
          child: DecoratedBox(
            decoration: ShapeDecoration(color: bgColor, shape: AppShape.full),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  if (showSpinner)
                    RepaintBoundary(
                      child: ActivityIndicator(size: 10, color: fgColor),
                    )
                  else
                    GlyphIcon(AppGlyphs.sparkle, size: 11, color: fgColor),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.caption2
                          .of(context, emphasized: true)
                          .copyWith(color: fgColor),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
