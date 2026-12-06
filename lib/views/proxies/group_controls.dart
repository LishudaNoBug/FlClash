import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:fl_clash/views/proxies/speed_test_sheet.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const groupCompactActionBarHeight = 44.0;
const groupInlineSearchBarHeight = 44.0;
const groupEmptyFilteredHeight = 112.0;

Glyph sortGlyphOf(ProxiesSortType sortType) {
  return switch (sortType) {
    ProxiesSortType.antigravityDelay => AppGlyphs.sparkle,
    ProxiesSortType.geminiDelay => AppGlyphs.star,
    ProxiesSortType.codexDelay => AppGlyphs.code,
    ProxiesSortType.delay => AppGlyphs.clock,
    ProxiesSortType.downloadSpeed => AppGlyphs.arrowDown,
    ProxiesSortType.uploadSpeed => AppGlyphs.arrowUp,
    ProxiesSortType.purity => AppGlyphs.radar,
    ProxiesSortType.name || ProxiesSortType.none => AppGlyphs.sort,
  };
}

String sortLabelOf(AppLocalizations l, ProxiesSortType sortType) {
  return switch (sortType) {
    ProxiesSortType.none => l.defaultText,
    ProxiesSortType.antigravityDelay => l.sortByAntigravityDelay,
    ProxiesSortType.geminiDelay => l.sortByGeminiDelay,
    ProxiesSortType.codexDelay => l.sortByCodexDelay,
    ProxiesSortType.delay => l.sortByDelay,
    ProxiesSortType.downloadSpeed => l.sortByDownloadSpeed,
    ProxiesSortType.uploadSpeed => l.sortByUploadSpeed,
    ProxiesSortType.purity => l.sortByPurity,
    ProxiesSortType.name => l.name,
  };
}

String _filterSummary(
  AppLocalizations l,
  ProxyFilter filter,
  List<ProxyCountryCount> countries,
) {
  final parts = <String>[
    if (filter.antigravityOnly) l.filterAntigravity,
    if (filter.geminiOnly) l.filterGemini,
    if (filter.codexOnly) l.filterCodex,
    if (filter.hideTimeout) l.hideTimeoutProxies,
    if (filter.countries.isNotEmpty)
      _countrySelectionLabel(l, countries, filter.countries),
  ];
  return parts.join(' · ');
}

String _countrySelectionLabel(
  AppLocalizations l,
  List<ProxyCountryCount> countries,
  Set<String> selectedCountries,
) {
  if (selectedCountries.isEmpty) {
    return l.country;
  }
  final ordered = [
    for (final item in countries)
      if (selectedCountries.contains(item.code)) item.code,
    for (final code in selectedCountries)
      if (!countries.any((item) => item.code == code)) code,
  ];
  final first = proxyCountryLabel(ordered.first);
  if (ordered.length == 1) {
    return first;
  }
  return '$first +${ordered.length - 1}';
}

List<PopupMenuItem> _buildGroupCountryMenuItems(
  BuildContext context,
  WidgetRef ref, {
  required int? profileId,
  required String groupName,
  required Set<String> selectedCountries,
  required List<ProxyCountryCount> countries,
}) {
  final l = context.appLocalizations;
  final notifier = ref.read(proxyGroupPrefsProvider.notifier);
  final extraCountryCodes = [
    for (final code in selectedCountries)
      if (!countries.any((item) => item.code == code)) code,
  ]..sort();
  return [
    PopupMenuItem(
      label: l.allCountries,
      checked: selectedCountries.isEmpty,
      keepsOpen: selectedCountries.isNotEmpty,
      onPressed: () => notifier.clearCountries(profileId, groupName),
    ),
    for (final item in countries)
      PopupMenuItem(
        label: '${proxyCountryLabel(item.code)} (${item.count})',
        checked: selectedCountries.contains(item.code),
        keepsOpen: true,
        onPressed: () =>
            notifier.toggleCountry(profileId, groupName, item.code),
      ),
    for (final code in extraCountryCodes)
      PopupMenuItem(
        label: '${proxyCountryLabel(code)} (0)',
        checked: true,
        keepsOpen: true,
        onPressed: () => notifier.toggleCountry(profileId, groupName, code),
      ),
  ];
}

List<PopupMenuItem> _buildGroupFilterMenuItems(
  BuildContext context,
  WidgetRef ref, {
  required int? profileId,
  required String groupName,
  required ProxyFilter filter,
  required List<ProxyCountryCount> countries,
}) {
  final l = context.appLocalizations;
  final notifier = ref.read(proxyGroupPrefsProvider.notifier);
  final selectedCountries = filter.countries;
  return [
    PopupMenuItem(
      glyph: AppGlyphs.sparkle,
      label: l.filterAntigravity,
      checked: filter.antigravityOnly,
      keepsOpen: true,
      onPressed: () => notifier.toggleAntigravity(profileId, groupName),
    ),
    PopupMenuItem(
      glyph: AppGlyphs.star,
      label: l.filterGemini,
      checked: filter.geminiOnly,
      keepsOpen: true,
      onPressed: () => notifier.toggleGemini(profileId, groupName),
    ),
    PopupMenuItem(
      glyph: AppGlyphs.code,
      label: l.filterCodex,
      checked: filter.codexOnly,
      keepsOpen: true,
      onPressed: () => notifier.toggleCodex(profileId, groupName),
    ),
    PopupMenuItem(
      glyph: AppGlyphs.eyeOff,
      label: l.hideTimeoutProxies,
      checked: filter.hideTimeout,
      keepsOpen: true,
      section: const PopupMenuSection(),
      onPressed: () => notifier.toggleHideTimeout(profileId, groupName),
    ),
    if (countries.isNotEmpty || selectedCountries.isNotEmpty)
      PopupMenuItem(
        glyph: AppGlyphs.proxies,
        label: _countrySelectionLabel(l, countries, selectedCountries),
        checked: selectedCountries.isNotEmpty,
        subItems: _buildGroupCountryMenuItems(
          context,
          ref,
          profileId: profileId,
          groupName: groupName,
          selectedCountries: selectedCountries,
          countries: countries,
        ),
      ),
    if (filter.isActive)
      PopupMenuItem(
        glyph: AppGlyphs.close,
        label: l.clearFilters,
        section: const PopupMenuSection(),
        onPressed: () => notifier.clearFilter(profileId, groupName),
      ),
  ];
}

class _GroupCountryPopupMenu extends ConsumerWidget {
  const _GroupCountryPopupMenu({
    required this.profileId,
    required this.groupName,
    required this.activeOnly,
  });

  final int? profileId;
  final String groupName;
  final bool activeOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedCountries = ref.watch(
      proxyGroupPrefsProvider.select(
        (state) => state.filterFor(profileId, groupName).countries,
      ),
    );
    final countries = ref.watch(
      scopedGroupCountryCountsProvider((
        activeOnly: activeOnly,
        groupName: groupName,
      )),
    );
    return PopupMenu(
      maxVisibleItems: 10,
      items: _buildGroupCountryMenuItems(
        context,
        ref,
        profileId: profileId,
        groupName: groupName,
        selectedCountries: selectedCountries,
        countries: countries,
      ),
    );
  }
}

class _GroupFilterPopupMenu extends ConsumerWidget {
  const _GroupFilterPopupMenu({
    required this.profileId,
    required this.groupName,
    required this.activeOnly,
  });

  final int? profileId;
  final String groupName;
  final bool activeOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(
      proxyGroupPrefsProvider.select(
        (state) => state.filterFor(profileId, groupName),
      ),
    );
    final countries = ref.watch(
      scopedGroupCountryCountsProvider((
        activeOnly: activeOnly,
        groupName: groupName,
      )),
    );
    return PopupMenu(
      maxVisibleItems: 10,
      items: _buildGroupFilterMenuItems(
        context,
        ref,
        profileId: profileId,
        groupName: groupName,
        filter: filter,
        countries: countries,
      ),
    );
  }
}

List<PopupMenuItem> _buildGroupSortMenuItems(
  BuildContext context,
  WidgetRef ref, {
  required int? profileId,
  required String groupName,
  required ProxiesSortType sortType,
}) {
  final l = context.appLocalizations;
  final notifier = ref.read(proxyGroupPrefsProvider.notifier);
  return [
    for (final option in availableSortTypesForGroup(groupName))
      PopupMenuItem(
        label: sortLabelOf(l, option),
        checked: option == sortType,
        onPressed: () => notifier.setSortType(profileId, groupName, option),
      ),
  ];
}

ButtonStyle _iconActionStyle(BuildContext context, {bool active = false}) {
  final colorScheme = context.colorScheme;
  return ButtonStyle.from(
    foregroundColor: active
        ? colorScheme.primary
        : colorScheme.onSurfaceVariant,
    minimumSize: const Size.square(32),
    padding: EdgeInsets.zero,
  );
}

class GroupFilterMenuButton extends ConsumerWidget {
  const GroupFilterMenuButton({
    super.key,
    required this.profileId,
    required this.groupName,
    required this.activeOnly,
  });

  final int? profileId;
  final String groupName;
  final bool activeOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final filter = ref.watch(
      proxyGroupPrefsProvider.select(
        (state) => state.filterFor(profileId, groupName),
      ),
    );
    final countries = ref.watch(
      scopedGroupCountryCountsProvider((
        activeOnly: activeOnly,
        groupName: groupName,
      )),
    );
    if (aiDualTrackGroupNames.contains(groupName)) {
      final selectedCountries = filter.countries;
      final hasSelection = selectedCountries.isNotEmpty;
      final selectionLabel = _countrySelectionLabel(
        l,
        countries,
        selectedCountries,
      );
      final tooltip = hasSelection
          ? '${l.country}（$selectionLabel）'
          : l.country;
      return PopupAnchor(
        targetBuilder: (open) => IconButton(
          key: ValueKey('group_filter_$groupName'),
          tooltip: tooltip,
          style: _iconActionStyle(context, active: hasSelection),
          onPressed: open,
          iconSize: 18,
          icon: GlyphIcon(AppGlyphs.proxies, fill: hasSelection ? 1 : 0),
        ),
        popupBuilder: (_) => _GroupCountryPopupMenu(
          profileId: profileId,
          groupName: groupName,
          activeOnly: activeOnly,
        ),
      );
    }
    final summary = filter.isActive ? _filterSummary(l, filter, countries) : '';
    final tooltip = summary.isEmpty ? l.filter : '${l.filter}（$summary）';
    return PopupAnchor(
      targetBuilder: (open) => IconButton(
        key: ValueKey('group_filter_$groupName'),
        tooltip: tooltip,
        style: _iconActionStyle(context, active: filter.isActive),
        onPressed: open,
        iconSize: 18,
        icon: GlyphIcon(AppGlyphs.filter, fill: filter.isActive ? 1 : 0),
      ),
      popupBuilder: (_) => _GroupFilterPopupMenu(
        profileId: profileId,
        groupName: groupName,
        activeOnly: activeOnly,
      ),
    );
  }
}

class GroupSortMenuButton extends ConsumerWidget {
  const GroupSortMenuButton({
    super.key,
    required this.profileId,
    required this.groupName,
  });

  final int? profileId;
  final String groupName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final sortType = ref.watch(
      proxyGroupPrefsProvider.select(
        (state) => state.sortFor(profileId, groupName),
      ),
    );
    final tooltip = sortType == ProxiesSortType.none
        ? l.sort
        : '${l.sort}（${sortLabelOf(l, sortType)}）';
    return PopupAnchor(
      targetBuilder: (open) => IconButton(
        key: ValueKey('group_sort_$groupName'),
        tooltip: tooltip,
        style: _iconActionStyle(
          context,
          active: sortType != ProxiesSortType.none,
        ),
        onPressed: open,
        iconSize: 18,
        icon: GlyphIcon(sortGlyphOf(sortType)),
      ),
      popupBuilder: (_) => PopupMenu(
        items: _buildGroupSortMenuItems(
          context,
          ref,
          profileId: profileId,
          groupName: groupName,
          sortType: sortType,
        ),
      ),
    );
  }
}

class GroupSearchToggleButton extends ConsumerWidget {
  const GroupSearchToggleButton({
    super.key,
    required this.profileId,
    required this.groupName,
    this.onEnsureExpanded,
  });

  final int? profileId;
  final String groupName;
  final VoidCallback? onEnsureExpanded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final isOpen = ref.watch(
      groupSearchProvider.select((state) => state.isOpen(profileId, groupName)),
    );
    final hasQuery = ref.watch(
      groupSearchProvider.select(
        (state) => state.hasQuery(profileId, groupName),
      ),
    );
    final active = isOpen || hasQuery;
    return IconButton(
      key: ValueKey('group_search_toggle_$groupName'),
      tooltip: l.filterByNameHint,
      style: _iconActionStyle(context, active: active),
      onPressed: () {
        final opening = !isOpen;
        ref.read(groupSearchProvider.notifier).toggle(profileId, groupName);
        if (opening) {
          onEnsureExpanded?.call();
        }
      },
      iconSize: 18,
      icon: const GlyphIcon(AppGlyphs.search),
    );
  }
}

void _toggleDashboardProxyGroup(
  WidgetRef ref, {
  required String profileKey,
  required List<Group> allGroups,
  required String groupName,
}) {
  ref.read(appSettingProvider.notifier).update((state) {
    final current = state.dashboardProxyGroups[profileKey];
    final updated = toggleDashboardProxyGroupNames(
      allGroups,
      current,
      groupName,
    );
    final next = Map<String, List<String>>.from(state.dashboardProxyGroups);
    if (updated == null) {
      next.remove(profileKey);
    } else {
      next[profileKey] = updated;
    }
    return state.copyWith(dashboardProxyGroups: next);
  });
}

class GroupDashboardToggleButton extends ConsumerWidget {
  const GroupDashboardToggleButton({
    super.key,
    required this.profileId,
    required this.groupName,
    required this.activeOnly,
  });

  final int? profileId;
  final String groupName;
  final bool activeOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final profileKey = profileId?.toString() ?? '';
    final allGroups = ref.watch(scopedCurrentGroupsProvider(activeOnly)).value;
    final selectedNames = ref.watch(
      appSettingProvider.select(
        (state) => state.dashboardProxyGroups[profileKey],
      ),
    );
    final shown = isDashboardProxyGroupSelected(
      allGroups,
      selectedNames,
      groupName,
    );
    return IconButton(
      key: ValueKey('group_dashboard_toggle_$groupName'),
      tooltip: shown ? l.hideFromDashboardTopBar : l.showInDashboardTopBar,
      style: _iconActionStyle(context, active: shown),
      onPressed: () => _toggleDashboardProxyGroup(
        ref,
        profileKey: profileKey,
        allGroups: allGroups,
        groupName: groupName,
      ),
      iconSize: 18,
      icon: GlyphIcon(AppGlyphs.dashboard, fill: shown ? 1 : 0),
    );
  }
}

class GroupCompactActionBar extends ConsumerWidget {
  const GroupCompactActionBar({
    super.key,
    required this.profileId,
    required this.groupName,
    required this.activeOnly,
    this.showDashboardToggle = false,
    this.padding = const EdgeInsets.fromLTRB(10, 0, 10, 8),
  });

  final int? profileId;
  final String groupName;
  final bool activeOnly;
  final bool showDashboardToggle;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final filter = ref.watch(
      proxyGroupPrefsProvider.select(
        (state) => state.filterFor(profileId, groupName),
      ),
    );
    final sortType = ref.watch(
      proxyGroupPrefsProvider.select(
        (state) => state.sortFor(profileId, groupName),
      ),
    );
    final isSearchOpen = ref.watch(
      groupSearchProvider.select((state) => state.isOpen(profileId, groupName)),
    );
    final hasQuery = ref.watch(
      groupSearchProvider.select(
        (state) => state.hasQuery(profileId, groupName),
      ),
    );
    final countries = ref.watch(
      scopedGroupCountryCountsProvider((
        activeOnly: activeOnly,
        groupName: groupName,
      )),
    );
    final isAiTrackGroup = aiDualTrackGroupNames.contains(groupName);
    final filterLabel = isAiTrackGroup
        ? _countrySelectionLabel(l, countries, filter.countries)
        : (filter.isActive ? _filterSummary(l, filter, countries) : l.filter);
    final sortLabel = sortType == ProxiesSortType.none
        ? l.sort
        : sortLabelOf(l, sortType);
    final isAiGroup = !activeOnly && isAiTrackGroup;
    final isPreview = isAiGroup && ref.watch(scopedIsPreviewProvider(false));
    final showReoptimize =
        isAiGroup && !isPreview && ref.watch(activeAiDualTrackEnabledProvider);
    final profileKey = profileId?.toString() ?? '';
    final allGroups = showDashboardToggle
        ? ref.watch(scopedCurrentGroupsProvider(activeOnly)).value
        : const <Group>[];
    final dashboardSelectedNames = showDashboardToggle
        ? ref.watch(
            appSettingProvider.select(
              (state) => state.dashboardProxyGroups[profileKey],
            ),
          )
        : null;
    final shownInDashboard =
        showDashboardToggle &&
        isDashboardProxyGroupSelected(
          allGroups,
          dashboardSelectedNames,
          groupName,
        );

    return SizedBox(
      height: groupCompactActionBarHeight,
      child: Padding(
        padding: padding,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            spacing: 6,
            children: [
              if (showReoptimize)
                _GroupCompactChip(
                  key: ValueKey('ai_reoptimize_compact_$groupName'),
                  glyph: AppGlyphs.refresh,
                  label: l.aiReoptimize,
                  selected: false,
                  onPressed: () {
                    unawaited(
                      ref
                          .read(aiRoutingProvider.notifier)
                          .reoptimize(preferredGroupName: groupName),
                    );
                  },
                ),
              if (showDashboardToggle)
                _GroupCompactChip(
                  key: ValueKey('group_compact_dashboard_toggle_$groupName'),
                  glyph: AppGlyphs.dashboard,
                  label: l.dashboardTopBarChip,
                  selected: shownInDashboard,
                  onPressed: () => _toggleDashboardProxyGroup(
                    ref,
                    profileKey: profileKey,
                    allGroups: allGroups,
                    groupName: groupName,
                  ),
                ),
              PopupAnchor(
                targetBuilder: (open) => _GroupCompactChip(
                  key: ValueKey('group_compact_filter_$groupName'),
                  glyph: isAiTrackGroup ? AppGlyphs.proxies : AppGlyphs.filter,
                  label: filterLabel,
                  selected: isAiTrackGroup
                      ? filter.countries.isNotEmpty
                      : filter.isActive,
                  showCaret: true,
                  onPressed: open,
                ),
                popupBuilder: (_) => isAiTrackGroup
                    ? _GroupCountryPopupMenu(
                        profileId: profileId,
                        groupName: groupName,
                        activeOnly: activeOnly,
                      )
                    : _GroupFilterPopupMenu(
                        profileId: profileId,
                        groupName: groupName,
                        activeOnly: activeOnly,
                      ),
              ),
              PopupAnchor(
                targetBuilder: (open) => _GroupCompactChip(
                  key: ValueKey('group_compact_sort_$groupName'),
                  glyph: sortGlyphOf(sortType),
                  label: sortLabel,
                  selected: sortType != ProxiesSortType.none,
                  showCaret: true,
                  onPressed: open,
                ),
                popupBuilder: (_) => PopupMenu(
                  items: _buildGroupSortMenuItems(
                    context,
                    ref,
                    profileId: profileId,
                    groupName: groupName,
                    sortType: sortType,
                  ),
                ),
              ),
              _GroupCompactChip(
                key: ValueKey('group_compact_search_$groupName'),
                glyph: AppGlyphs.search,
                label: l.search,
                selected: isSearchOpen || hasQuery,
                onPressed: () {
                  ref
                      .read(groupSearchProvider.notifier)
                      .toggle(profileId, groupName);
                },
              ),
              _GroupCompactSpeedChip(
                profileId: profileId,
                groupName: groupName,
                activeOnly: activeOnly,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GroupCompactSpeedChip extends ConsumerWidget {
  const _GroupCompactSpeedChip({
    required this.profileId,
    required this.groupName,
    required this.activeOnly,
  });

  final int? profileId;
  final String groupName;
  final bool activeOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final config = ref.watch(speedTestConfigProvider);
    final progress = ref.watch(
      scopedGroupSpeedTestProgressProvider((
        profileId: profileId,
        groupName: groupName,
      )),
    );
    if (progress.isRunning) {
      return _GroupCompactChip(
        key: ValueKey('group_compact_speed_stop_$groupName'),
        glyph: AppGlyphs.close,
        label: '${l.speedTestStop} (${progress.completed}/${progress.total})',
        selected: true,
        onPressed: () => ref.read(proxySpeedTestProvider.notifier).stop(),
      );
    }
    final isPreview = ref.watch(scopedIsPreviewProvider(activeOnly));
    final previewId = isPreview ? profileId : null;
    final autoSelectProfileId = isPreview ? null : profileId;
    final autoSelectConfig = autoSelectProfileId != null
        ? ref.watch(
            groupAutoSelectConfigProvider((
              profileId: autoSelectProfileId,
              groupName: groupName,
            )),
          )
        : const AutoSelectGroupConfig();
    final autoSelectRuntime = autoSelectProfileId != null
        ? ref.watch(
            groupAutoSelectRuntimeProvider((
              profileId: autoSelectProfileId,
              groupName: groupName,
            )),
          )
        : const AutoSelectGroupRuntime();
    if (autoSelectRuntime.isRunning) {
      final stage = autoSelectRuntime.phase == AutoSelectPhase.delayScreening
          ? l.autoSelectScreeningProgress(
              autoSelectRuntime.completed,
              autoSelectRuntime.total,
            )
          : l.autoSelectSpeedProgress(
              autoSelectRuntime.completed,
              autoSelectRuntime.total,
            );
      return _GroupCompactChip(
        key: ValueKey('group_compact_auto_select_stop_$groupName'),
        glyph: AppGlyphs.close,
        label: stage,
        selected: true,
        onPressed: () => ref
            .read(proxyAutoSelectProvider.notifier)
            .stop(profileId: autoSelectProfileId, groupName: groupName),
      );
    }
    final allGroups = ref.watch(scopedCurrentGroupsProvider(activeOnly)).value;
    final visibleGroups = ref
        .watch(scopedProxiesListStateProvider(activeOnly))
        .groups;
    final group =
        visibleGroups.getGroup(groupName) ?? allGroups.getGroup(groupName);
    if (group == null) {
      return const SizedBox.shrink();
    }
    final hasResults = ref.watch(
      proxySpeedTestProvider.select(
        (state) => state.hasAnyResultsForProfile(profileId),
      ),
    );
    final chipLabel = autoSelectConfig.enabled
        ? l.autoSelectChipEnabled(
            l.autoSelectIntervalShort(autoSelectConfig.intervalMinutes),
          )
        : l.speedTest;
    return PopupAnchor(
      targetBuilder: (open) => _GroupCompactChip(
        key: ValueKey('group_compact_speed_$groupName'),
        glyph: AppGlyphs.speed,
        label: chipLabel,
        selected: autoSelectConfig.enabled || autoSelectRuntime.isWaiting,
        showCaret: true,
        onPressed: open,
      ),
      popupBuilder: (_) => PopupMenu(
        items: buildGroupSpeedTestMenuItems(
          context,
          ref,
          config: config,
          group: group,
          profileId: profileId,
          allGroups: allGroups,
          previewId: previewId,
          hasResults: hasResults,
          configureBeforeStarting: false,
        ),
      ),
    );
  }
}

class _GroupCompactChip extends StatelessWidget {
  const _GroupCompactChip({
    super.key,
    required this.glyph,
    required this.label,
    required this.selected,
    required this.onPressed,
    this.showCaret = false,
  });

  final Glyph glyph;
  final String label;
  final bool selected;
  final VoidCallback onPressed;
  final bool showCaret;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final foreground = selected ? colorScheme.onPrimary : colorScheme.onSurface;
    final iconColor = selected
        ? colorScheme.onPrimary
        : colorScheme.onSurfaceVariant;
    return SizedBox(
      height: 32,
      child: Card(
        shape: AppShape.full,
        isSelected: selected,
        fillsSelection: true,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        onPressed: onPressed,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 5,
          children: [
            GlyphIcon(
              glyph,
              size: 14,
              fill: selected ? 1 : 0,
              color: iconColor,
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: EmojiText(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.caption1
                    .of(context, emphasized: true)
                    .copyWith(color: foreground),
              ),
            ),
            if (showCaret)
              GlyphIcon(AppGlyphs.caretDown, size: 12, color: iconColor),
          ],
        ),
      ),
    );
  }
}

class GroupInlineSearchBar extends ConsumerStatefulWidget {
  const GroupInlineSearchBar({
    super.key,
    required this.profileId,
    required this.groupName,
    this.padding = const EdgeInsets.fromLTRB(10, 0, 10, 8),
  });

  final int? profileId;
  final String groupName;
  final EdgeInsetsGeometry padding;

  @override
  ConsumerState<GroupInlineSearchBar> createState() =>
      _GroupInlineSearchBarState();
}

class _GroupInlineSearchBarState extends ConsumerState<GroupInlineSearchBar> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: ref
          .read(groupSearchProvider)
          .queryFor(widget.profileId, widget.groupName),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusNode.requestFocus();
      }
    });
  }

  @override
  void didUpdateWidget(GroupInlineSearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profileId != widget.profileId ||
        oldWidget.groupName != widget.groupName) {
      final next = ref
          .read(groupSearchProvider)
          .queryFor(widget.profileId, widget.groupName);
      if (_controller.text != next) {
        _controller.value = TextEditingValue(
          text: next,
          selection: TextSelection.collapsed(offset: next.length),
        );
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final query = ref.watch(
      groupSearchProvider.select(
        (state) => state.queryFor(widget.profileId, widget.groupName),
      ),
    );
    if (_controller.text != query) {
      _controller.value = TextEditingValue(
        text: query,
        selection: TextSelection.collapsed(offset: query.length),
      );
    }
    final fill = context.raisedSurfaceLevel.colorOf(colorScheme);
    return SizedBox(
      height: groupInlineSearchBarHeight,
      child: Padding(
        padding: widget.padding,
        child: Row(
          spacing: 6,
          children: [
            Expanded(
              child: SearchField(
                key: ValueKey('group_search_field_${widget.groupName}'),
                controller: _controller,
                focusNode: _focusNode,
                height: 36,
                fill: fill,
                hintText: l.filterByNameHint,
                onChanged: (value) {
                  ref
                      .read(groupSearchProvider.notifier)
                      .setQuery(widget.profileId, widget.groupName, value);
                },
              ),
            ),
            IconButton(
              key: ValueKey('group_search_close_${widget.groupName}'),
              tooltip: l.close,
              style: _iconActionStyle(context),
              iconSize: 18,
              onPressed: () {
                ref
                    .read(groupSearchProvider.notifier)
                    .close(widget.profileId, widget.groupName);
              },
              icon: const GlyphIcon(AppGlyphs.close),
            ),
          ],
        ),
      ),
    );
  }
}

class GroupEmptyFilteredState extends ConsumerWidget {
  const GroupEmptyFilteredState({
    super.key,
    required this.profileId,
    required this.groupName,
  });

  final int? profileId;
  final String groupName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final colorScheme = context.colorScheme;
    return SizedBox(
      height: groupEmptyFilteredHeight,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 10,
          children: [
            Text(
              l.groupFilteredEmpty,
              style: AppTextStyle.footnote
                  .of(context)
                  .copyWith(color: colorScheme.onSurfaceVariant),
            ),
            TonalButton(
              key: ValueKey('group_clear_filters_$groupName'),
              size: TonalButtonSize.bar,
              glyph: AppGlyphs.close,
              label: l.clearGroupFilters,
              onPressed: () {
                ref
                    .read(proxyGroupPrefsProvider.notifier)
                    .clearFilter(profileId, groupName);
                ref
                    .read(groupSearchProvider.notifier)
                    .close(profileId, groupName);
              },
            ),
          ],
        ),
      ),
    );
  }
}
