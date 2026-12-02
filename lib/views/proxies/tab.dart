import 'dart:async';
import 'dart:math';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/common.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ai_dual_track_bar.dart';
import 'card.dart';
import 'common.dart';
import 'group_controls.dart';
import 'group_tabs.dart';
import 'profiles_strip.dart';
import 'speed_test_sheet.dart';

class ProxiesTabView extends ConsumerStatefulWidget {
  const ProxiesTabView({
    super.key,
    this.activeOnly = false,
    this.onlyGroupName,
  });

  final bool activeOnly;
  final String? onlyGroupName;

  static Map<String, PageStorageKey> pageListStoreMap = {};

  @override
  ConsumerState<ProxiesTabView> createState() => ProxiesTabViewState();
}

class ProxiesTabViewState extends ConsumerState<ProxiesTabView>
    with TickerProviderStateMixin {
  TabController? _tabController;
  final Map<String, ScrollController> _scrollControllers = {};
  int _columns = 1;

  List<String> _visibleGroupNames(List<String> groupNames) {
    final onlyGroupName = widget.onlyGroupName;
    if (onlyGroupName == null) {
      return groupNames;
    }
    return [
      for (final name in groupNames)
        if (name == onlyGroupName) name,
    ];
  }

  List<Group> _visibleGroups(List<Group> groups) {
    final onlyGroupName = widget.onlyGroupName;
    if (onlyGroupName == null) {
      return groups;
    }
    return [
      for (final group in groups)
        if (group.name == onlyGroupName) group,
    ];
  }

  @override
  void initState() {
    super.initState();
    ref.listenManual(
      scopedProxiesTabControllerStateProvider(widget.activeOnly),
      (prev, next) {
        if (prev == next) {
          return;
        }
        final prevNames = prev == null
            ? null
            : _visibleGroupNames(prev.groupNames);
        final groupNames = _visibleGroupNames(next.groupNames);
        if (prevNames == null ||
            !stringListEquality.equals(prevNames, groupNames)) {
          final currentGroupName =
              widget.onlyGroupName ?? next.currentGroupName;
          final index = groupNames.indexWhere(
            (item) => item == currentGroupName,
          );
          _updateTabController(groupNames.length, index);
        }
      },
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    _destroyTabController();
    for (final controller in _scrollControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  ScrollController _scrollControllerOf(String groupName) {
    return _scrollControllers.putIfAbsent(
      groupName,
      () => sheetScrollController(context),
    );
  }

  // The page of a dropped group still holds its controller until this frame
  // unmounts it.
  void _pruneScrollControllers(List<Group> groups) {
    final names = {for (final group in groups) group.name};
    final dropped = [
      for (final entry in _scrollControllers.entries)
        if (!names.contains(entry.key)) entry,
    ];
    for (final entry in dropped) {
      _scrollControllers.remove(entry.key);
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => entry.value.dispose(),
      );
    }
  }

  void scrollToGroupSelected() {
    final group = currentGroup;
    final controller = _scrollControllers[group?.name];
    if (group == null || controller == null) {
      return;
    }
    final cardType = ref
        .read(scopedProxiesTabStateProvider(widget.activeOnly))
        .proxyCardType;
    final showPurity =
        ref.read(proxiesStyleSettingProvider).layout == ProxiesLayout.loose;
    final rowOffset = selectedRowOffset(
      proxies: group.all,
      selectedProxyName: ref.read(
        scopedSelectedProxyNameProvider((
          groupName: group.name,
          activeOnly: widget.activeOnly,
        )),
      ),
      columns: _columns,
      rowExtent: getRowExtent(cardType, showPurity: showPurity),
    );
    if (rowOffset == null) {
      return;
    }
    animateScrollTo(controller, rowOffset);
  }

  int? get _previewProfileId {
    if (!ref.read(scopedIsPreviewProvider(widget.activeOnly))) {
      return null;
    }
    return ref.read(scopedProfileIdProvider(widget.activeOnly));
  }

  Future<void> delayTestCurrentGroup() async {
    final group = currentGroup;
    if (group == null) {
      return;
    }
    await ref
        .read(proxiesActionProvider.notifier)
        .delayTestPageGroup(group.name, previewProfileId: _previewProfileId);
  }

  Future<void> purityTestCurrentGroup() async {
    final group = currentGroup;
    if (group == null) {
      return;
    }
    await ref
        .read(proxiesActionProvider.notifier)
        .purityTestPageGroup(group.name, previewProfileId: _previewProfileId);
  }

  Future<void> speedTestCurrentGroup(BuildContext context) async {
    final group = currentGroup;
    if (group == null) {
      return;
    }
    final profileId = ref.read(scopedProfileIdProvider(widget.activeOnly));
    final progress = ref.read(
      scopedGroupSpeedTestProgressProvider((
        profileId: profileId,
        groupName: group.name,
      )),
    );
    if (progress.isRunning) {
      ref.read(proxySpeedTestProvider.notifier).stop();
      return;
    }
    final ready = await ensureSpeedTestConfigured(context, ref);
    if (!ready) {
      return;
    }
    final allGroups = ref
        .read(scopedCurrentGroupsProvider(widget.activeOnly))
        .value;
    ref
        .read(proxySpeedTestProvider.notifier)
        .testGroup(
          groupName: group.name,
          proxies: group.all,
          allGroups: allGroups,
          profileId: profileId,
          previewProfileId: _previewProfileId,
          limit: speedTestQuickBatchLimit,
        );
  }

  Group? get currentGroup {
    return _getGroup(_tabController?.index);
  }

  Group? _getGroup(int? index) {
    final groups = _visibleGroups(
      ref.read(scopedProxiesTabStateProvider(widget.activeOnly)).groups,
    );
    if (index == null || index < 0 || index >= groups.length) {
      return null;
    }
    return groups[index];
  }

  void _tabControllerListener([int? index]) {
    final group = _getGroup(index ?? _tabController?.index);
    if (group == null) {
      return;
    }
    final profileId = ref.read(scopedProfileIdProvider(widget.activeOnly));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      ref
          .read(proxiesActionProvider.notifier)
          .updateCurrentGroupName(group.name, profileId: profileId);
    });
  }

  void _destroyTabController() {
    _tabController?.removeListener(_tabControllerListener);
    _tabController?.dispose();
    _tabController = null;
  }

  // An empty group list keeps the previous controller: the outgoing tab bar
  // still drives it while the empty state animates in.
  void _updateTabController(int length, int index) {
    if (length == 0) {
      return;
    }
    _destroyTabController();
    final realIndex = index == -1 ? 0 : index;
    final controller = TabController(
      length: length,
      initialIndex: realIndex,
      vsync: this,
    );
    _tabController = controller;
    _tabControllerListener(realIndex);
    controller.addListener(_tabControllerListener);
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final activeOnly = widget.activeOnly;
    final onlyGroupName = widget.onlyGroupName;
    ref.watch(themeSettingProvider.select((state) => state.textScale));
    final isPreview = ref.watch(scopedIsPreviewProvider(activeOnly));
    final previewState = isPreview ? ref.watch(profilePreviewProvider) : null;
    final groups = _visibleGroups(
      ref.watch(
        scopedProxiesTabStateProvider(
          activeOnly,
        ).select((state) => state.groups),
      ),
    );
    final cardType = ref.watch(
      scopedProxiesTabStateProvider(
        activeOnly,
      ).select((state) => state.proxyCardType),
    );
    final proxiesLayout = ref.watch(
      proxiesStyleSettingProvider.select((state) => state.layout),
    );
    final hasAnyGroups = ref.watch(
      scopedCurrentGroupsProvider(activeOnly).select(
        (state) => onlyGroupName == null
            ? state.value.isNotEmpty
            : state.value.any((group) => group.name == onlyGroupName),
      ),
    );
    final hasProfiles =
        !activeOnly &&
        ref.watch(profilesProvider.select((profiles) => profiles.isNotEmpty));
    _pruneScrollControllers(groups);
    final controller = _tabController;
    final hasValidController =
        controller != null && controller.length == groups.length;

    Widget buildProxiesContent() {
      if (previewState != null && previewState.isLoading) {
        return const Center(child: ActivityIndicator(size: 28));
      }
      if (previewState != null && previewState.error != null) {
        final previewId = previewState.profileId;
        return NullStatus(
          illustration: NullStatusIllustration.proxies,
          label: appLocalizations.previewLoadFailed,
          description: previewState.error,
          action: previewId == null
              ? null
              : TonalButton(
                  size: TonalButtonSize.bar,
                  glyph: AppGlyphs.refresh,
                  label: appLocalizations.ipQualityRetry,
                  onPressed: () {
                    ref
                        .read(profilePreviewProvider.notifier)
                        .loadPreview(previewId);
                  },
                ),
        );
      }
      final profileId = ref.watch(scopedProfileIdProvider(activeOnly));
      Widget buildActiveGroupControls(Group group) {
        return Consumer(
          builder: (_, ref, _) {
            final searchOpen = ref.watch(
              groupSearchProvider.select(
                (state) => state.isOpen(profileId, group.name),
              ),
            );
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GroupCompactActionBar(
                  profileId: profileId,
                  groupName: group.name,
                  activeOnly: activeOnly,
                  showDashboardToggle: true,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                ),
                if (searchOpen)
                  GroupInlineSearchBar(
                    profileId: profileId,
                    groupName: group.name,
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  ),
              ],
            );
          },
        );
      }

      return NullStatusSwitcher(
        isEmpty: !hasAnyGroups || groups.isEmpty,
        isSearching: false,
        nullStatus: NullStatus(
          illustration: NullStatusIllustration.proxies,
          label: appLocalizations.nullTip(appLocalizations.proxies),
        ),
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.only(
                top: hasProfiles
                    ? 0
                    : context.contentTopPadding - context.appBarInset,
              ),
              child: AiDualTrackTopSection(
                onlyGroupName: onlyGroupName,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              ),
            ),
            if (onlyGroupName == null &&
                groups.isNotEmpty &&
                hasValidController)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: GroupTabs(controller: controller, groups: groups),
              ),
            if (groups.isNotEmpty && hasValidController)
              ListenableBuilder(
                listenable: controller,
                builder: (_, _) {
                  final activeGroup =
                      groups[controller.index.clamp(0, groups.length - 1)];
                  return buildActiveGroupControls(activeGroup);
                },
              )
            else if (groups.isNotEmpty)
              buildActiveGroupControls(groups.first),
            Expanded(
              child: NullStatusSwitcher(
                isEmpty: groups.isEmpty || !hasValidController,
                isSearching: false,
                nullStatus: NullStatus(
                  illustration: NullStatusIllustration.proxies,
                  label: appLocalizations.nullTip(appLocalizations.proxies),
                ),
                child: !hasValidController
                    ? const SizedBox.shrink()
                    : WidthBuilder(
                        builder: (_, width) {
                          final columns = getProxiesColumns(
                            max(width - 32, 0),
                            proxiesLayout,
                          );
                          final showPurity =
                              proxiesLayout == ProxiesLayout.loose;
                          _columns = columns;
                          return TabBarView(
                            controller: controller,
                            children: [
                              for (final group in groups)
                                ProxyGroupView(
                                  key: ValueKey(
                                    '${previewState?.profileId ?? 'active'}_${group.name}',
                                  ),
                                  controller: _scrollControllerOf(group.name),
                                  group: group,
                                  columns: columns,
                                  cardType: cardType,
                                  showPurity: showPurity,
                                  activeOnly: activeOnly,
                                ),
                            ],
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
      );
    }

    if (!hasProfiles) {
      return AppBarClearance(child: buildProxiesContent());
    }
    return AppBarClearance(
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.only(
              top: context.contentTopPadding - context.appBarInset,
            ),
            child: const ProfilesStrip(),
          ),
          Expanded(child: buildProxiesContent()),
        ],
      ),
    );
  }
}

class ProxyGroupView extends ConsumerWidget {
  final Group group;
  final ScrollController controller;
  final int columns;
  final ProxyCardType cardType;
  final bool showPurity;
  final bool activeOnly;

  const ProxyGroupView({
    super.key,
    required this.group,
    required this.controller,
    required this.columns,
    required this.cardType,
    this.showPurity = false,
    this.activeOnly = false,
  });

  PageStorageKey _getPageStorageKey(WidgetRef ref) {
    final profileId = ref.read(scopedProfileIdProvider(activeOnly));
    final key =
        '${profileId}_${ScrollPositionCacheKey.proxiesTabList.name}_${group.name}';
    return ProxiesTabView.pageListStoreMap.updateCacheValue(
      key,
      () => PageStorageKey(key),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final proxies = group.all;
    final profileId = ref.watch(scopedProfileIdProvider(activeOnly));
    final totalCount = ref.watch(
      scopedGroupTotalCountProvider((
        groupName: group.name,
        activeOnly: activeOnly,
      )),
    );
    if (proxies.isEmpty && totalCount > 0) {
      return Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          child: GroupEmptyFilteredState(
            profileId: profileId,
            groupName: group.name,
          ),
        ),
      );
    }
    return Scrollbar(
      controller: controller,
      thumbVisibility: true,
      child: GridView.builder(
        key: _getPageStorageKey(ref),
        controller: controller,
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          bottom: 16 + context.bottomInset,
        ),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisSpacing: proxyGridSpacing,
          crossAxisSpacing: 8,
          mainAxisExtent: getItemHeight(cardType, showPurity: showPurity),
        ),
        itemCount: proxies.length,
        addAutomaticKeepAlives: false,
        itemBuilder: (_, index) {
          final proxy = proxies[index];
          return ProxyCard(
            testUrl: group.testUrl,
            groupType: group.type,
            type: cardType,
            showPurity: showPurity,
            proxy: proxy,
            groupName: group.name,
          );
        },
      ),
    );
  }
}
