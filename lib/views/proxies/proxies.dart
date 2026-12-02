import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/add.dart';
import 'package:fl_clash/views/profiles/profiles.dart';
import 'package:fl_clash/views/proxies/ai_auto_probe_button.dart';
import 'package:fl_clash/views/proxies/list.dart';
import 'package:fl_clash/views/proxies/profiles_strip.dart';
import 'package:fl_clash/views/proxies/speed_test_sheet.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'tab.dart';

class ProxiesView extends ConsumerStatefulWidget {
  const ProxiesView({super.key, this.picker = false, this.onlyGroupName});

  /// Leaves the bar only its search and delay test, for picking a proxy from a
  /// sheet.
  final bool picker;
  final String? onlyGroupName;

  @override
  ConsumerState<ProxiesView> createState() => _ProxiesViewState();
}

class _ProxiesViewState extends ConsumerState<ProxiesView> {
  final GlobalKey<ProxiesTabViewState> _proxiesTabKey = GlobalKey();

  // The same instance on every build, so the bar changing with the current
  // group or its delay test leaves the page alone.
  late final _tabView = ProxiesTabView(
    key: _proxiesTabKey,
    activeOnly: widget.picker,
    onlyGroupName: widget.onlyGroupName,
  );
  bool _isTab = false;
  bool _isUpdatingAll = false;

  Future<void> _updateAllProfiles(List<Profile> profiles) async {
    if (_isUpdatingAll) {
      return;
    }
    setState(() {
      _isUpdatingAll = true;
    });
    final appLocalizations = context.appLocalizations;
    final profilesAction = ref.read(profilesActionProvider.notifier);
    final messages = <UpdatingMessage>[];
    try {
      await Future.wait([
        for (final profile in profiles)
          if (profile.type == ProfileType.url)
            profilesAction.updateProfile(profile, showLoading: true).catchError(
              (Object e) {
                messages.add(
                  UpdatingMessage(
                    label: profile.realLabel,
                    message: userFacingErrorMessage(e, appLocalizations),
                  ),
                );
              },
            ),
      ]);
      dialogs.showFailures(messages);
    } finally {
      if (mounted) {
        setState(() {
          _isUpdatingAll = false;
        });
      }
    }
  }

  void _updateStyle(
    ProxiesStyleProps Function(ProxiesStyleProps state) update,
  ) {
    ref.read(proxiesStyleSettingProvider.notifier).update(update);
  }

  List<PopupMenuItem> _buildMenuItems(
    BuildContext context,
    ProxiesStyleProps style,
  ) {
    final appLocalizations = context.appLocalizations;
    return [
      _optionsMenuItem(
        glyph: AppGlyphs.appsList,
        label: appLocalizations.style,
        section: const PopupMenuSection(),
        options: ProxiesType.values,
        value: style.type,
        textOf: (type) => type.label,
        onSelected: (type) =>
            _updateStyle((state) => state.copyWith(type: type)),
      ),
      _optionsMenuItem(
        glyph: AppGlyphs.dashboard,
        label: appLocalizations.layout,
        options: ProxiesLayout.values,
        value: style.layout,
        textOf: (layout) => switch (layout) {
          ProxiesLayout.tight => appLocalizations.tight,
          ProxiesLayout.standard => appLocalizations.standard,
          ProxiesLayout.loose =>
            system.isWindows
                ? appLocalizations.layoutRecommendedLabel(
                    appLocalizations.loose,
                  )
                : appLocalizations.loose,
        },
        subtitleOf: system.isWindows
            ? (layout) => layout == ProxiesLayout.loose
                  ? appLocalizations.layoutLooseFullInfoSubtitle
                  : null
            : null,
        onSelected: (layout) =>
            _updateStyle((state) => state.copyWith(layout: layout)),
      ),
      _optionsMenuItem(
        glyph: AppGlyphs.textSize,
        label: appLocalizations.size,
        options: ProxyCardType.values,
        value: style.cardType,
        textOf: (type) => system.isWindows && type == ProxyCardType.compact
            ? appLocalizations.layoutRecommendedLabel(type.label)
            : type.label,
        subtitleOf: system.isWindows
            ? (type) => type == ProxyCardType.compact
                  ? appLocalizations.sizeCompactFullInfoSubtitle
                  : null
            : null,
        onSelected: (type) =>
            _updateStyle((state) => state.copyWith(cardType: type)),
      ),
      if (system.isWindows)
        PopupMenuItem(
          glyph: AppGlyphs.star,
          label: appLocalizations.bestFullInfoLayout,
          subtitle: appLocalizations.bestFullInfoLayoutSubtitle,
          checked:
              style.layout == ProxiesLayout.loose &&
              style.cardType == ProxyCardType.compact,
          onPressed: () => _updateStyle(
            (state) => state.copyWith(
              layout: ProxiesLayout.loose,
              cardType: ProxyCardType.compact,
            ),
          ),
        ),
      if (style.type == ProxiesType.list)
        _optionsMenuItem(
          glyph: AppGlyphs.iconTile,
          label: appLocalizations.iconStyle,
          options: ProxiesIconStyle.values,
          value: style.iconStyle,
          textOf: (iconStyle) => switch (iconStyle) {
            ProxiesIconStyle.filled => appLocalizations.iconStyleFilled,
            ProxiesIconStyle.plain => appLocalizations.iconStylePlain,
            ProxiesIconStyle.hidden => appLocalizations.iconStyleHidden,
          },
          onSelected: (iconStyle) =>
              _updateStyle((state) => state.copyWith(iconStyle: iconStyle)),
        ),
      PopupMenuItem(
        glyph: AppGlyphs.speed,
        label: appLocalizations.speedTestSettings,
        section: const PopupMenuSection(),
        onPressed: () => unawaited(showSpeedTestConfigSheet(context)),
      ),
    ];
  }

  IconButtonData? _buildPrimaryAction({required bool hasProfilesOrGroups}) {
    if (!_isTab || !hasProfilesOrGroups) {
      return null;
    }
    final isDelayTesting = ref.watch(
      scopedCurrentGroupDelayTestingProvider(widget.picker),
    );
    return IconButtonData(
      glyph: AppGlyphs.bolt,
      onPressed: () {
        _proxiesTabKey.currentState?.delayTestCurrentGroup();
      },
      tooltip: context.appLocalizations.delayTest,
      isLoading: isDelayTesting,
    );
  }

  @override
  void initState() {
    super.initState();
    ref.listenManual(
      proxiesStyleSettingProvider.select(
        (state) => state.type == ProxiesType.tab,
      ),
      (prev, next) {
        if (prev != next) {
          setState(() {
            _isTab = next;
          });
        }
      },
      fireImmediately: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = ref.watch(proxiesStyleSettingProvider);
    final picker = widget.picker;
    if (!picker) {
      ref.watch(profilePreviewProvider);
    }
    final isLoading =
        ref.watch(loadingProvider(LoadingTag.proxies)) ||
        (!picker && ref.watch(loadingProvider(LoadingTag.profiles)));
    final profiles = picker ? const <Profile>[] : ref.watch(profilesProvider);
    final hasProfiles = profiles.isNotEmpty;
    final hasUrlProfiles = profiles.any(
      (profile) => profile.type == ProfileType.url,
    );
    final isPreviewing =
        !picker && ref.watch(isPreviewingInactiveProfileProvider);
    final hasActiveGroups = ref.watch(
      groupsProvider.select((groups) => groups.isNotEmpty),
    );
    final showEmptyProfiles = !picker && !hasProfiles && !hasActiveGroups;
    final primaryAction = _buildPrimaryAction(
      hasProfilesOrGroups: !showEmptyProfiles,
    );
    final isPurityTesting = _isTab && !showEmptyProfiles
        ? ref.watch(scopedCurrentGroupPurityTestingProvider(picker))
        : false;
    final currentTabGroupName = _isTab && !picker && !showEmptyProfiles
        ? ref.watch(
            scopedProxiesTabStateProvider(
              picker,
            ).select((state) => state.currentGroupName),
          )
        : null;
    final currentTabProfileId = _isTab && !picker && !showEmptyProfiles
        ? ref.watch(scopedProfileIdProvider(picker))
        : null;
    final tabSpeedProgress =
        _isTab && !picker && !showEmptyProfiles && currentTabGroupName != null
        ? ref.watch(
            scopedGroupSpeedTestProgressProvider((
              profileId: currentTabProfileId,
              groupName: currentTabGroupName,
            )),
          )
        : (isRunning: false, completed: 0, total: 0);
    final appLocalizations = context.appLocalizations;
    final tabBatchProbeTooltip = switch (aiBatchProbeTargetForGroup(
      currentTabGroupName ?? '',
    )) {
      AiGatewayProbeTarget.antigravity =>
        appLocalizations.aiBatchProbeAntigravityTooltip,
      AiGatewayProbeTarget.gemini => appLocalizations.aiBatchProbeGeminiTooltip,
      AiGatewayProbeTarget.codex || AiGatewayProbeTarget.openAiExitIp =>
        appLocalizations.aiBatchProbeOpenAiTooltip,
      null => appLocalizations.aiBatchProbeTooltip,
    };
    return Scaffold(
      compactBar: !picker,
      isLoading: isLoading,
      resizeToAvoidBottomInset: false,
      primaryAction: primaryAction,
      searchActions: [?primaryAction],
      statusActions: [
        if (!picker && hasProfiles && !isPreviewing)
          const ProxyNotStartedChip(),
      ],
      actions: !picker && hasProfiles
          ? [
              const AiAutoProbeButton(),
              TonalButtonGroup(
                size: TonalButtonSize.section,
                children: [
                  if (hasUrlProfiles)
                    IconButton(
                      tooltip: appLocalizations.updateAllProfiles,
                      onPressed: _isUpdatingAll
                          ? null
                          : () => _updateAllProfiles(profiles),
                      icon: _isUpdatingAll
                          ? const ActivityIndicator(size: 18)
                          : const GlyphIcon(AppGlyphs.sync, size: 18),
                    ),
                  if (profiles.length > 1)
                    IconButton(
                      tooltip: appLocalizations.profilesSort,
                      onPressed: () {
                        showNestedSheet<void>(
                          context,
                          builder: (_) =>
                              ReorderableProfilesSheet(profiles: profiles),
                        );
                      },
                      icon: const GlyphIcon(AppGlyphs.sort, size: 18),
                    ),
                  AddProfileMenu(
                    builder: (open) => IconButton(
                      tooltip: appLocalizations.addProfile,
                      onPressed: open,
                      icon: const GlyphIcon(AppGlyphs.addCircle, size: 18),
                    ),
                  ),
                ],
              ),
            ]
          : null,
      iconActions: [
        if (_isTab && !picker && !showEmptyProfiles)
          IconButtonData(
            glyph: AppGlyphs.radar,
            onPressed: () {
              _proxiesTabKey.currentState?.purityTestCurrentGroup();
            },
            tooltip: tabBatchProbeTooltip,
            isLoading: isPurityTesting,
          ),
        if (_isTab && !picker && !showEmptyProfiles)
          IconButtonData(
            glyph: AppGlyphs.speed,
            onPressed: () {
              unawaited(
                _proxiesTabKey.currentState?.speedTestCurrentGroup(context) ??
                    Future<void>.value(),
              );
            },
            tooltip: tabSpeedProgress.isRunning
                ? appLocalizations.speedTestRunningProgress(
                    tabSpeedProgress.completed,
                    tabSpeedProgress.total,
                  )
                : appLocalizations.speedTest,
            isLoading: tabSpeedProgress.isRunning,
          ),
        if (_isTab && !picker && !showEmptyProfiles)
          IconButtonData(
            glyph: AppGlyphs.locate,
            onPressed: () {
              _proxiesTabKey.currentState?.scrollToGroupSelected();
            },
            tooltip: appLocalizations.scrollToSelected,
          ),
      ],
      menuItems: picker || showEmptyProfiles
          ? const []
          : _buildMenuItems(context, style),
      title: picker && _isTab && widget.onlyGroupName != null
          ? widget.onlyGroupName!
          : appLocalizations.proxies,
      body: showEmptyProfiles
          ? NullStatus(
              label: appLocalizations.nullTip(appLocalizations.profiles),
              description: appLocalizations.nullProfileDesc,
              illustration: NullStatusIllustration.profile,
              action: AddProfileMenu(
                builder: (open) => TonalButton(
                  size: TonalButtonSize.bar,
                  glyph: AppGlyphs.addCircle,
                  label: appLocalizations.addProfile,
                  onPressed: open,
                ),
              ),
            )
          : ProxiesScope(
              activeOnly: picker,
              child: switch (style.type) {
                ProxiesType.tab => _tabView,
                ProxiesType.list => ProxiesListView(
                  onlyGroupName: widget.onlyGroupName,
                  activeOnly: picker,
                ),
              },
            ),
    );
  }
}

PopupMenuItem _optionsMenuItem<T>({
  required Glyph glyph,
  required String label,
  required List<T> options,
  required T value,
  required String Function(T option) textOf,
  String? Function(T option)? subtitleOf,
  required ValueSetter<T> onSelected,
  PopupMenuSection? section,
}) {
  return PopupMenuItem(
    glyph: glyph,
    label: label,
    section: section,
    subItems: [
      for (final option in options)
        PopupMenuItem(
          label: textOf(option),
          subtitle: subtitleOf?.call(option),
          checked: option == value,
          onPressed: () => onSelected(option),
        ),
    ],
  );
}
