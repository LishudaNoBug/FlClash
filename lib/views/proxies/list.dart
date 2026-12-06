import 'dart:async';
import 'dart:math';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ai_dual_track_bar.dart';
import 'auto_select_sheet.dart';
import 'card.dart';
import 'common.dart';
import 'group_controls.dart';
import 'profiles_strip.dart';
import 'speed_test_sheet.dart';

const _headerInset = 10.0;
const _headerButtonInset = 4.0;
const _groupInset = 16.0;
const _liftDistance = 16.0;
const _fullActionsMinWidth = 540.0;
const _lastRowGrowth = _headerInset - proxyGridSpacing;

class ProxiesListView extends ConsumerStatefulWidget {
  const ProxiesListView({
    super.key,
    this.onlyGroupName,
    this.activeOnly = false,
  });

  final String? onlyGroupName;
  final bool activeOnly;

  @override
  ConsumerState<ProxiesListView> createState() => _ProxiesListViewState();
}

class _ProxiesListViewState extends ConsumerState<ProxiesListView> {
  late final ScrollController _controller;
  int _columns = 1;
  double _gap = 0;
  bool _showFullActions = true;
  double _profilesStripHeight = 0;
  double _topBarHeight = 0;

  @override
  void initState() {
    super.initState();
    _controller = sheetScrollController(context);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleChange(String groupName) {
    _autoScrollToGroup(groupName);
    final tempUnfoldSet = Set<String>.from(
      ref.read(scopedUnfoldSetProvider(widget.activeOnly)),
    );
    if (!tempUnfoldSet.remove(groupName)) {
      tempUnfoldSet.add(groupName);
    }
    final profileId = ref.read(scopedProfileIdProvider(widget.activeOnly));
    ref
        .read(proxiesActionProvider.notifier)
        .updateCurrentUnfoldSet(tempUnfoldSet, profileId: profileId);
  }

  void _ensureExpanded(String groupName) {
    final unfoldSet = ref.read(scopedUnfoldSetProvider(widget.activeOnly));
    if (unfoldSet.contains(groupName)) {
      return;
    }
    final profileId = ref.read(scopedProfileIdProvider(widget.activeOnly));
    ref.read(proxiesActionProvider.notifier).updateCurrentUnfoldSet({
      ...unfoldSet,
      groupName,
    }, profileId: profileId);
  }

  List<Group> _visibleGroupsOf(List<Group> groups) {
    final onlyGroupName = widget.onlyGroupName;
    if (onlyGroupName == null) {
      return groups;
    }
    return [
      for (final group in groups)
        if (group.name == onlyGroupName) group,
    ];
  }

  double _groupExtrasHeight(int? profileId, String groupName) {
    final searchOpen = ref
        .read(groupSearchProvider)
        .isOpen(profileId, groupName);
    return (!_showFullActions ? groupCompactActionBarHeight : 0.0) +
        (searchOpen ? groupInlineSearchBarHeight : 0.0);
  }

  GroupOffsets _getGroupOffsets() {
    final state = ref.read(scopedProxiesListStateProvider(widget.activeOnly));
    final profileId = ref.read(scopedProfileIdProvider(widget.activeOnly));
    final groups = _visibleGroupsOf(state.groups);
    final showPurity =
        ref.read(proxiesStyleSettingProvider).layout == ProxiesLayout.loose;
    final offsets = <double>[];
    final rowExtent = getRowExtent(state.proxyCardType, showPurity: showPurity);
    var offset = _profilesStripHeight + _topBarHeight;
    for (final group in groups) {
      offsets.add(offset);
      offset += listHeaderHeight + _gap;
      if (widget.onlyGroupName != null ||
          state.currentUnfoldSet.contains(group.name)) {
        final extrasHeight = _groupExtrasHeight(profileId, group.name);
        if (group.all.isEmpty) {
          final totalCount = ref.read(
            scopedGroupTotalCountProvider((
              groupName: group.name,
              activeOnly: widget.activeOnly,
            )),
          );
          if (totalCount > 0 || extrasHeight > 0) {
            offset +=
                extrasHeight +
                (totalCount > 0 ? groupEmptyFilteredHeight : 0.0) +
                _lastRowGrowth;
          }
        } else {
          final rowCount = (group.all.length + _columns - 1) ~/ _columns;
          offset += extrasHeight + _rowsExtent(rowCount, rowExtent);
        }
      }
    }
    return GroupOffsets(groups, offsets);
  }

  double _getGroupOffset(String groupName) {
    if (!_controller.hasClients || _controller.position.maxScrollExtent == 0) {
      return 0;
    }
    return _getGroupOffsets().offsetOf(groupName);
  }

  void _scrollToMakeVisibleWithPadding({
    required double containerHeight,
    required double pixels,
    required double start,
    required double end,
    double padding = 24,
  }) {
    final visibleStart = pixels;
    final visibleEnd = pixels + containerHeight;

    final isElementVisible = start >= visibleStart && end <= visibleEnd;
    if (isElementVisible) {
      return;
    }

    double targetScrollOffset;

    if (end <= visibleStart) {
      targetScrollOffset = start;
    } else if (start >= visibleEnd) {
      targetScrollOffset = end - containerHeight + padding;
    } else {
      final visibleTopPart = end - visibleStart;
      final visibleBottomPart = visibleEnd - start;
      if (visibleTopPart.abs() >= visibleBottomPart.abs()) {
        targetScrollOffset = end - containerHeight + padding;
      } else {
        targetScrollOffset = start;
      }
    }

    targetScrollOffset = targetScrollOffset.clamp(
      _controller.position.minScrollExtent,
      _controller.position.maxScrollExtent,
    );

    _controller.jumpTo(targetScrollOffset);
  }

  void _autoScrollToGroup(String groupName) {
    final pixels = _controller.position.pixels;
    final offset = _getGroupOffset(groupName);
    _scrollToMakeVisibleWithPadding(
      containerHeight: max(
        _controller.position.viewportDimension - context.contentTopPadding,
        0,
      ),
      pixels: pixels,
      start: offset,
      end: offset + listHeaderHeight,
    );
  }

  void _scrollToGroupSelected(String groupName) {
    final unfoldSet = ref.read(scopedUnfoldSetProvider(widget.activeOnly));
    if (!unfoldSet.contains(groupName)) {
      final profileId = ref.read(scopedProfileIdProvider(widget.activeOnly));
      ref.read(proxiesActionProvider.notifier).updateCurrentUnfoldSet({
        ...unfoldSet,
        groupName,
      }, profileId: profileId);
    }
    final listState = ref.read(
      scopedProxiesListStateProvider(widget.activeOnly),
    );
    final cardType = listState.proxyCardType;
    final showPurity =
        ref.read(proxiesStyleSettingProvider).layout == ProxiesLayout.loose;
    final proxies = listState.groups.getGroup(groupName)?.all;
    if (proxies == null) {
      return;
    }
    final rowOffset = selectedRowOffset(
      proxies: proxies,
      selectedProxyName: ref.read(
        scopedSelectedProxyNameProvider((
          groupName: groupName,
          activeOnly: widget.activeOnly,
        )),
      ),
      columns: _columns,
      rowExtent: getRowExtent(cardType, showPurity: showPurity),
    );
    if (rowOffset == null) {
      return;
    }
    final profileId = ref.read(scopedProfileIdProvider(widget.activeOnly));
    final extrasHeight = _groupExtrasHeight(profileId, groupName);
    animateScrollTo(
      _controller,
      _getGroupOffset(groupName) + extrasHeight + rowOffset,
    );
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final activeOnly = widget.activeOnly;
    return Consumer(
      builder: (_, ref, _) {
        final isPreview = ref.watch(scopedIsPreviewProvider(activeOnly));
        final previewState = isPreview
            ? ref.watch(profilePreviewProvider)
            : null;
        final onlyGroupName = widget.onlyGroupName;
        final groups = _visibleGroupsOf(
          ref.watch(
            scopedProxiesListStateProvider(
              activeOnly,
            ).select((state) => state.groups),
          ),
        );
        final hasAnyGroups = ref.watch(
          scopedCurrentGroupsProvider(activeOnly).select(
            (state) => onlyGroupName == null
                ? state.value.isNotEmpty
                : state.value.any((group) => group.name == onlyGroupName),
          ),
        );
        final cardType = ref.watch(
          scopedProxiesListStateProvider(
            activeOnly,
          ).select((state) => state.proxyCardType),
        );
        final hasProfiles =
            !activeOnly &&
            ref.watch(profilesProvider.select((p) => p.isNotEmpty));
        ref.watch(themeSettingProvider.select((state) => state.textScale));
        final viewMode = ref.watch(viewModeProvider);
        final proxiesLayout = ref.watch(
          proxiesStyleSettingProvider.select((state) => state.layout),
        );
        if (!hasProfiles && (!hasAnyGroups || groups.isEmpty)) {
          return NullStatusSwitcher(
            isEmpty: true,
            isSearching: false,
            nullStatus: NullStatus(
              illustration: NullStatusIllustration.proxies,
              label: appLocalizations.nullTip(appLocalizations.proxies),
            ),
            child: const SizedBox.shrink(),
          );
        }
        return WidthBuilder(
          builder: (_, maxWidth) {
            final gap = cardSpacingOf(context, viewMode);
            final width = max(maxWidth - _groupInset * 2, 0.0);
            final showFullActions = width >= _fullActionsMinWidth;
            final columns = getProxiesColumns(
              max(width - _headerInset * 2, 0),
              proxiesLayout,
            );
            _columns = columns;
            _gap = gap;
            _showFullActions = showFullActions;
            final showPurity = proxiesLayout == ProxiesLayout.loose;
            final profileScopeKey = previewState?.profileId ?? 'active';
            Widget buildGroup(Group group) => _GroupSliver(
              key: _GroupSliverKey('${profileScopeKey}_${group.name}'),
              group: group,
              columns: columns,
              cardType: cardType,
              showPurity: showPurity,
              showFullActions: showFullActions,
              gap: gap,
              activeOnly: activeOnly,
              alwaysExpanded: onlyGroupName != null,
              onChange: _handleChange,
              onEnsureExpanded: _ensureExpanded,
              onScrollToSelected: _scrollToGroupSelected,
            );
            final isPreviewLoading =
                previewState != null && previewState.isLoading;
            final previewError = previewState?.error;
            final showEmptyGroups =
                !isPreviewLoading &&
                previewError == null &&
                (!hasAnyGroups || groups.isEmpty);
            return Scrollbar(
              controller: _controller,
              thumbVisibility: true,
              child: CustomScrollView(
                key: proxiesListStoreKey,
                controller: _controller,
                slivers: [
                  PinnedHeaderSliver(
                    child: SizedBox(height: context.contentTopPadding),
                  ),
                  if (hasProfiles)
                    SliverToBoxAdapter(
                      child: _MeasureHeight(
                        onHeight: (height) => _profilesStripHeight = height,
                        child: const ProfilesStrip(),
                      ),
                    ),
                  if (isPreviewLoading)
                    const SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(child: ActivityIndicator(size: 28)),
                    )
                  else if (previewError != null)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: NullStatus(
                        illustration: NullStatusIllustration.proxies,
                        label: appLocalizations.previewLoadFailed,
                        description: previewError,
                        action: previewState?.profileId == null
                            ? null
                            : TonalButton(
                                size: TonalButtonSize.bar,
                                glyph: AppGlyphs.refresh,
                                label: appLocalizations.ipQualityRetry,
                                onPressed: () {
                                  ref
                                      .read(profilePreviewProvider.notifier)
                                      .loadPreview(previewState!.profileId!);
                                },
                              ),
                      ),
                    )
                  else if (showEmptyGroups)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: NullStatus(
                        illustration: NullStatusIllustration.proxies,
                        label: appLocalizations.nullTip(
                          appLocalizations.proxies,
                        ),
                      ),
                    )
                  else ...[
                    SliverToBoxAdapter(
                      child: _MeasureHeight(
                        onHeight: (height) => _topBarHeight = height,
                        child: AiDualTrackTopSection(
                          onlyGroupName: onlyGroupName,
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: _groupInset,
                      ),
                      sliver: SliverMainAxisGroup(
                        slivers: groups.map(buildGroup).toList(),
                      ),
                    ),
                  ],
                  SliverToBoxAdapter(
                    child: SizedBox(height: 16 + context.bottomInset),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _MeasureHeight extends SingleChildRenderObjectWidget {
  const _MeasureHeight({required this.onHeight, required super.child});

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderMeasureHeight(onHeight);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderMeasureHeight renderObject,
  ) {
    renderObject.onHeight = onHeight;
  }
}

class _RenderMeasureHeight extends RenderProxyBox {
  _RenderMeasureHeight(this.onHeight);

  ValueChanged<double> onHeight;

  @override
  void performLayout() {
    super.performLayout();
    onHeight(size.height);
  }
}

double _rowsExtent(int rowCount, double rowExtent) =>
    rowCount == 0 ? 0 : rowCount * rowExtent + _lastRowGrowth;

class _GroupSliverKey extends ValueKey<String> {
  const _GroupSliverKey(super.value);
}

class _GroupSliver extends ConsumerStatefulWidget {
  const _GroupSliver({
    super.key,
    required this.group,
    required this.columns,
    required this.cardType,
    required this.showPurity,
    required this.showFullActions,
    required this.gap,
    required this.activeOnly,
    this.alwaysExpanded = false,
    required this.onChange,
    required this.onEnsureExpanded,
    required this.onScrollToSelected,
  });

  final Group group;
  final int columns;
  final ProxyCardType cardType;
  final bool showPurity;
  final bool showFullActions;
  final double gap;
  final bool activeOnly;
  final bool alwaysExpanded;
  final void Function(String groupName) onChange;
  final void Function(String groupName) onEnsureExpanded;
  final void Function(String groupName) onScrollToSelected;

  @override
  ConsumerState<_GroupSliver> createState() => _GroupSliverState();
}

class _GroupSliverState extends ConsumerState<_GroupSliver>
    with SingleTickerProviderStateMixin {
  Widget? _rows;
  double _rowExtent = 0;
  late final _controller = AnimationController(
    vsync: this,
    value:
        widget.alwaysExpanded ||
            ref
                .read(scopedUnfoldSetProvider(widget.activeOnly))
                .contains(widget.group.name)
        ? 1
        : 0,
  );
  late final _unfold = UnfoldEntryTransition.curveOf(_controller);

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener((_) => setState(() {}));
    if (!widget.alwaysExpanded) {
      ref.listenManual(
        scopedUnfoldSetProvider(
          widget.activeOnly,
        ).select((state) => state.contains(widget.group.name)),
        (_, isExpand) => _handleUnfold(isExpand),
      );
    }
  }

  @override
  void dispose() {
    _unfold.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleUnfold(bool isExpand) {
    _controller.duration = context.motionDuration(
      UnfoldEntryTransition.duration,
    );
    isExpand ? _controller.forward() : _controller.reverse();
  }

  @override
  void didUpdateWidget(_GroupSliver oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.group != oldWidget.group ||
        widget.columns != oldWidget.columns ||
        widget.cardType != oldWidget.cardType ||
        widget.showPurity != oldWidget.showPurity) {
      _rows = null;
    }
  }

  Widget _buildRow(BuildContext context, List<Proxy> proxies) {
    final group = widget.group;
    final cardType = widget.cardType;
    final showPurity = widget.showPurity;
    final groupName = group.name;
    final children = proxies
        .map<Widget>(
          (proxy) => Flexible(
            child: SizedBox(
              height: getItemHeight(cardType, showPurity: showPurity),
              child: ProxyCard(
                testUrl: group.testUrl,
                type: cardType,
                showPurity: showPurity,
                groupType: group.type,
                key: ValueKey('$groupName.${proxy.name}'),
                proxy: proxy,
                groupName: groupName,
              ),
            ),
          ),
        )
        .fill(widget.columns, filler: (_) => const Flexible(child: SizedBox()))
        .separated(const SizedBox(width: 8));
    return SurfaceScope(
      level: context.raisedSurfaceLevel,
      child: Padding(
        padding: const EdgeInsets.only(
          left: _headerInset,
          right: _headerInset,
          bottom: proxyGridSpacing,
        ),
        child: Row(children: children.toList()),
      ),
    );
  }

  Widget _buildRows(double extent) {
    final rows = widget.group.all.chunks(widget.columns).toList();
    return SliverFixedExtentList(
      itemExtent: extent,
      delegate: SliverChildBuilderDelegate(
        (context, index) => _buildRow(context, rows[index]),
        childCount: rows.length,
        addAutomaticKeepAlives: false,
      ),
    );
  }

  Widget _buildUnfoldingRows(double extent, ShapeDecoration decoration) {
    final rows = widget.group.all.chunks(widget.columns).toList();
    final visible = min(
      rows.length.toDouble(),
      MediaQuery.sizeOf(context).height / extent,
    );
    final count = min(rows.length, visible.floor() + 1);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          top: -AppCorner.xl.ap(context),
          left: 0,
          right: 0,
          bottom: 0,
          child: DecoratedBox(decoration: decoration),
        ),
        ExcludeSemantics(
          excluding: system.isWindows,
          child: SizeTransition(
            sizeFactor: _unfold,
            alignment: Alignment.topCenter,
            child: Column(
              children: [
                for (var index = 0; index < count; index++)
                  UnfoldEntryTransition(
                    animation: _unfold,
                    index: index,
                    visibleCount: visible,
                    child: SizedBox(
                      height: extent,
                      child: _buildRow(context, rows[index]),
                    ),
                  ),
                if (count == rows.length)
                  const SizedBox(height: _lastRowGrowth),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final groupName = widget.group.name;
    final profileId = ref.watch(scopedProfileIdProvider(widget.activeOnly));
    final isExpand =
        widget.alwaysExpanded ||
        ref.watch(
          scopedUnfoldSetProvider(
            widget.activeOnly,
          ).select((state) => state.contains(groupName)),
        );
    final isSearchOpen = ref.watch(
      groupSearchProvider.select((state) => state.isOpen(profileId, groupName)),
    );
    final totalCount = ref.watch(
      scopedGroupTotalCountProvider((
        groupName: groupName,
        activeOnly: widget.activeOnly,
      )),
    );
    final showCompactActions = !widget.showFullActions;
    final showEmptyFiltered = widget.group.all.isEmpty && totalCount > 0;
    final extrasHeight =
        (showCompactActions ? groupCompactActionBarHeight : 0.0) +
        (isSearchOpen ? groupInlineSearchBarHeight : 0.0);
    final hasExpandedBody =
        widget.group.all.isNotEmpty || showEmptyFiltered || extrasHeight > 0;
    final unfolded = _controller.isCompleted;
    Widget? rows;
    if (!_controller.isDismissed && hasExpandedBody) {
      final extent = getRowExtent(
        widget.cardType,
        showPurity: widget.showPurity,
      );
      final decoration = ShapeDecoration(
        color: context.raisedSurfaceLevel.colorOf(context.colorScheme),
        shape: AppShape.vertical(
          top: AppCorner.none,
          bottom: AppCorner.xl.ap(context),
        ),
      );
      Widget? buildExtras() {
        if (!showCompactActions && !isSearchOpen) {
          return null;
        }
        return SurfaceScope(
          level: context.raisedSurfaceLevel,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showCompactActions)
                GroupCompactActionBar(
                  profileId: profileId,
                  groupName: groupName,
                  activeOnly: widget.activeOnly,
                ),
              if (isSearchOpen)
                GroupInlineSearchBar(
                  profileId: profileId,
                  groupName: groupName,
                ),
            ],
          ),
        );
      }

      if (!unfolded && widget.group.all.isNotEmpty && extrasHeight == 0) {
        _rows = null;
        rows = SliverToBoxAdapter(
          child: _buildUnfoldingRows(extent, decoration),
        );
      } else {
        final extras = buildExtras();
        if (widget.group.all.isNotEmpty) {
          if (_rows == null || _rowExtent != extent) {
            _rows = _buildRows(extent);
            _rowExtent = extent;
          }
        } else {
          _rows = null;
        }
        rows = DecoratedSliver(
          decoration: decoration,
          sliver: SliverMainAxisGroup(
            slivers: [
              if (extras != null) SliverToBoxAdapter(child: extras),
              if (widget.group.all.isNotEmpty)
                _rows!
              else if (showEmptyFiltered)
                SliverToBoxAdapter(
                  child: SurfaceScope(
                    level: context.raisedSurfaceLevel,
                    child: GroupEmptyFilteredState(
                      profileId: profileId,
                      groupName: groupName,
                    ),
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: _lastRowGrowth)),
            ],
          ),
        );
      }
    } else {
      _rows = null;
    }
    Widget buildHeader({double floating = 0, double lift = 0}) => SizedBox(
      height: listHeaderHeight,
      child: ListHeader(
        enterAnimated: false,
        floating: floating,
        lift: lift,
        showFullActions: widget.showFullActions,
        onScrollToSelected: widget.onScrollToSelected,
        onEnsureExpanded: () => widget.onEnsureExpanded(groupName),
        key: ValueKey(groupName),
        isExpand: isExpand,
        unfolded: unfolded && hasExpandedBody,
        group: widget.group,
        onChange: widget.alwaysExpanded ? null : widget.onChange,
      ),
    );
    return SliverPadding(
      padding: EdgeInsets.only(bottom: widget.gap),
      sliver: SliverMainAxisGroup(
        slivers: [
          _buildPinnedHeader(
            isExpand,
            buildHeader,
            extrasHeight: extrasHeight,
            showEmptyFiltered: showEmptyFiltered,
          ),
          ?rows,
        ],
      ),
    );
  }

  Widget _buildPinnedHeader(
    bool isExpand,
    Widget Function({double floating, double lift}) buildHeader, {
    required double extrasHeight,
    required bool showEmptyFiltered,
  }) {
    final columns = widget.columns;
    final rowCount = (widget.group.all.length + columns - 1) ~/ columns;
    final bodyExtent = widget.group.all.isNotEmpty
        ? extrasHeight +
              _rowsExtent(
                rowCount,
                _rowExtent > 0
                    ? _rowExtent
                    : getRowExtent(
                        widget.cardType,
                        showPurity: widget.showPurity,
                      ),
              )
        : (showEmptyFiltered || extrasHeight > 0
              ? extrasHeight +
                    (showEmptyFiltered ? groupEmptyFilteredHeight : 0.0) +
                    _lastRowGrowth
              : 0.0);
    final rowsExtent = isExpand ? bodyExtent : 0.0;
    final groupExtent =
        listHeaderHeight + (_controller.isDismissed ? 0.0 : bodyExtent);
    (double, double, double, Color)? headerState;
    Widget? header;
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final beyondCache =
            constraints.remainingCacheExtent <= 0 ||
            constraints.scrollOffset + constraints.cacheOrigin >= groupExtent;
        final under = isExpand
            ? constraints.scrollOffset + constraints.overlap
            : 0.0;
        final state = beyondCache
            ? null
            : (
                (under / _liftDistance).clamp(0.0, 1.0),
                (min(under, rowsExtent - under) / _liftDistance).clamp(
                  0.0,
                  1.0,
                ),
                isExpand ? constraints.overlap : 0.0,
                context.surfaceLevel.colorOf(context.colorScheme),
              );
        if (header != null && state == headerState) {
          return header!;
        }
        headerState = state;
        if (state == null) {
          return header = PinnedHeaderSliver(
            child: SizedBox(height: listHeaderHeight),
          );
        }
        final (floating, lift, cover, pageColor) = state;
        return header = PinnedHeaderSliver(
          child: RepaintBoundary(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  top: -cover,
                  left: 0,
                  right: 0,
                  height: cover + listHeaderHeight / 2,
                  child: ColoredBox(color: pageColor),
                ),
                buildHeader(floating: floating, lift: lift),
              ],
            ),
          ),
        );
      },
    );
  }
}

class ListHeader extends ConsumerWidget {
  final Group group;

  final Function(String groupName)? onChange;
  final Function(String groupName) onScrollToSelected;
  final VoidCallback? onEnsureExpanded;
  final bool isExpand;
  final bool unfolded;
  final bool enterAnimated;
  final bool showFullActions;
  final double floating;
  final double lift;

  const ListHeader({
    super.key,
    this.enterAnimated = true,
    this.showFullActions = true,
    this.floating = 0,
    this.lift = 0,
    this.onEnsureExpanded,
    required this.group,
    this.onChange,
    required this.onScrollToSelected,
    required this.isExpand,
    required this.unfolded,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groupName = group.name;
    final activeOnly = ProxiesScope.isActiveOnly(context);
    final isPreview = ref.watch(scopedIsPreviewProvider(activeOnly));
    final profileId = ref.watch(scopedProfileIdProvider(activeOnly));
    final previewId = isPreview ? profileId : null;
    final isDelayTesting = ref.watch(
      scopedGroupDelayTestingProvider((
        groupName: groupName,
        activeOnly: activeOnly,
      )),
    );
    final isPurityTesting = ref.watch(
      scopedGroupPurityTestingProvider((
        groupName: groupName,
        activeOnly: activeOnly,
      )),
    );
    final totalCount = ref.watch(
      scopedGroupTotalCountProvider((
        groupName: groupName,
        activeOnly: activeOnly,
      )),
    );
    final colorScheme = context.colorScheme;
    final level = floating > 0
        ? SurfaceLevel.floatingOf(colorScheme)
        : context.raisedSurfaceLevel;
    final radius = AppCorner.xl.ap(context);
    final card = Card(
      enterActionsOnRight: true,
      enterAnimated: enterAnimated,
      key: key,
      radius: radius - _headerButtonInset,
      onPressed: onChange == null ? null : () => onChange!(groupName),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: _headerInset - _headerButtonInset,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  if (group.icon.isNotEmpty)
                    _GroupIcon(src: group.icon, name: groupName),
                  Expanded(
                    child: _GroupSummary(
                      groupName: groupName,
                      groupType: group.type.name,
                      autoSelectProfileId: !activeOnly && !isPreview
                          ? profileId
                          : null,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            _GroupActions(
              profileId: profileId,
              group: group,
              activeOnly: activeOnly,
              isExpand: isExpand,
              showFullActions: showFullActions,
              isDelayTesting: isDelayTesting,
              isPurityTesting: isPurityTesting,
              count: group.all.length,
              totalCount: totalCount,
              onScrollToSelected: () => onScrollToSelected(groupName),
              onDelayTest: () {
                ref
                    .read(proxiesActionProvider.notifier)
                    .delayTestPageGroup(groupName, previewProfileId: previewId);
              },
              onPurityTest: () {
                ref
                    .read(proxiesActionProvider.notifier)
                    .purityTestPageGroup(
                      groupName,
                      previewProfileId: previewId,
                    );
              },
              onEnsureExpanded: onEnsureExpanded,
              onToggle: onChange == null ? null : () => onChange!(groupName),
            ),
          ],
        ),
      ),
    );
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: level.colorOf(colorScheme),
        shape: AppShape.vertical(
          top: radius,
          bottom: unfolded ? radius * floating : radius,
        ),
        shadows: lift == 0 ? null : _floatingShadows(colorScheme, lift),
      ),
      child: Padding(
        padding: const EdgeInsets.all(_headerButtonInset),
        child: SurfaceScope(
          level: SurfaceLevel.values[level.index - 1],
          child: card,
        ),
      ),
    );
  }
}

List<BoxShadow> _floatingShadows(ColorScheme colorScheme, double lift) {
  final strength = colorScheme.brightness == Brightness.dark ? 3.0 : 1.0;
  return [
    BoxShadow(
      color: colorScheme.shadow.withValues(alpha: 0.08 * strength * lift),
      blurRadius: 16,
      offset: const Offset(0, 4),
    ),
    BoxShadow(
      color: colorScheme.shadow.withValues(alpha: 0.04 * strength * lift),
      blurRadius: 3,
      offset: const Offset(0, 1),
    ),
  ];
}

class _GroupIcon extends ConsumerWidget {
  const _GroupIcon({required this.src, required this.name});

  final String src;
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final iconStyle = ref.watch(
      proxiesStyleSettingProvider.select((state) => state.iconStyle),
    );
    return switch (iconStyle) {
      ProxiesIconStyle.filled => LayoutBuilder(
        builder: (_, constraints) {
          return Container(
            margin: const EdgeInsets.only(right: 12),
            child: AspectRatio(
              aspectRatio: 1,
              child: Container(
                height: constraints.maxHeight,
                width: constraints.maxWidth,
                alignment: Alignment.center,
                padding: EdgeInsets.all(6.ap(context)),
                decoration: ShapeDecoration(
                  color: context.raisedSurfaceLevel.colorOf(
                    context.colorScheme,
                  ),
                  shape: AppShape.all(AppCorner.xl.ap(context) - _headerInset),
                ),
                clipBehavior: Clip.antiAlias,
                child: IconTheme.merge(
                  data: IconThemeData(
                    size: constraints.maxHeight - 12.ap(context),
                    color: context.colorScheme.onSurfaceVariant,
                  ),
                  child: CommonTargetIcon(
                    src: src,
                    fallback: GroupMonogram(name),
                  ),
                ),
              ),
            ),
          );
        },
      ),
      ProxiesIconStyle.plain => Container(
        margin: const EdgeInsets.only(left: 2, right: 10),
        child: LayoutBuilder(
          builder: (_, constraints) {
            return IconTheme.merge(
              data: IconThemeData(
                size: constraints.maxHeight,
                color: context.colorScheme.primary,
              ),
              child: CommonTargetIcon(src: src, fallback: GroupMonogram(name)),
            );
          },
        ),
      ),
      ProxiesIconStyle.hidden => const SizedBox.shrink(),
    };
  }
}

class _GroupSummary extends StatelessWidget {
  const _GroupSummary({
    required this.groupName,
    required this.groupType,
    this.autoSelectProfileId,
  });

  final String groupName;
  final String groupType;
  final int? autoSelectProfileId;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        EmojiText(
          groupName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.headline.of(context, emphasized: true),
        ),
        const SizedBox(height: 6),
        WidthBuilder(
          builder: (_, maxWidth) => Row(
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: max(0.0, maxWidth - 8)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _GroupTypeBadge(label: groupType),
                    if (autoSelectProfileId != null)
                      Flexible(
                        child: GroupAutoSelectStatusChip(
                          profileId: autoSelectProfileId,
                          groupName: groupName,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(child: _SelectedProxyName(groupName: groupName)),
            ],
          ),
        ),
      ],
    );
  }
}

class _GroupTypeBadge extends StatelessWidget {
  const _GroupTypeBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: colorScheme.primary.withValues(alpha: 0.08),
        shape: AppShape.sm.copyWith(
          side: BorderSide(
            color: colorScheme.primary.withValues(alpha: 0.35),
            width: 1,
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.caption2
              .of(context, emphasized: true)
              .copyWith(color: colorScheme.primary),
        ),
      ),
    );
  }
}

class _SelectedProxyName extends ConsumerWidget {
  const _SelectedProxyName({required this.groupName});

  final String groupName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeOnly = ProxiesScope.isActiveOnly(context);
    final proxyName = ref
        .watch(
          scopedSelectedProxyNameProvider((
            groupName: groupName,
            activeOnly: activeOnly,
          )),
        )
        .takeFirstValid([]);
    if (proxyName.isEmpty) {
      return const SizedBox.shrink();
    }
    return EmojiText(
      proxyName,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyle.caption1
          .of(context)
          .copyWith(color: context.colorScheme.onSurfaceVariant),
    );
  }
}

class _NodeCountBadge extends StatelessWidget {
  const _NodeCountBadge({required this.count, required this.totalCount});

  final int count;
  final int totalCount;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final label = totalCount > 0 && count != totalCount
        ? '$count/$totalCount'
        : '$count';
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 28),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: colorScheme.primary.withValues(alpha: 0.12),
          shape: AppShape.full,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            style: AppTextStyle.caption1
                .of(context, emphasized: true)
                .copyWith(color: colorScheme.primary),
          ),
        ),
      ),
    );
  }
}

class _GroupActions extends ConsumerWidget {
  const _GroupActions({
    required this.profileId,
    required this.group,
    required this.activeOnly,
    required this.isExpand,
    required this.showFullActions,
    required this.isDelayTesting,
    required this.isPurityTesting,
    required this.count,
    required this.totalCount,
    required this.onScrollToSelected,
    required this.onDelayTest,
    required this.onPurityTest,
    required this.onEnsureExpanded,
    required this.onToggle,
  });

  final int? profileId;
  final Group group;
  final bool activeOnly;
  final bool isExpand;
  final bool showFullActions;
  final bool isDelayTesting;
  final bool isPurityTesting;
  final int count;
  final int totalCount;
  final VoidCallback onScrollToSelected;
  final VoidCallback onDelayTest;
  final VoidCallback onPurityTest;
  final VoidCallback? onEnsureExpanded;
  final VoidCallback? onToggle;

  String get groupName => group.name;

  ButtonStyle _actionStyle(BuildContext context, {bool active = false}) {
    final colorScheme = context.colorScheme;
    return ButtonStyle.from(
      foregroundColor: active
          ? colorScheme.primary
          : colorScheme.onSurfaceVariant,
      minimumSize: const Size.square(32),
      padding: EdgeInsets.zero,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final isAiGroup = !activeOnly && aiDualTrackGroupNames.contains(groupName);
    final isPreview = isAiGroup && ref.watch(scopedIsPreviewProvider(false));
    final showReoptimize =
        isAiGroup && !isPreview && ref.watch(activeAiDualTrackEnabledProvider);
    final isReoptimizing =
        showReoptimize &&
        (ref.watch(aiRoutingProvider.select((s) => s.isEvaluating)) ||
            ref.watch(
              purityTestingGroupsProvider.select((s) => s.isNotEmpty),
            ) ||
            ref.watch(pendingPurityTestsProvider.select((s) => s.isNotEmpty)));

    final batchProbeTooltip = switch (aiBatchProbeTargetForGroup(groupName)) {
      AiGatewayProbeTarget.antigravity =>
        appLocalizations.aiBatchProbeAntigravityTooltip,
      AiGatewayProbeTarget.gemini => appLocalizations.aiBatchProbeGeminiTooltip,
      AiGatewayProbeTarget.codex || AiGatewayProbeTarget.openAiExitIp =>
        appLocalizations.aiBatchProbeOpenAiTooltip,
      null => appLocalizations.aiBatchProbeTooltip,
    };

    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 2,
      children: [
        if (showFullActions || isExpand) ...[
          if (showReoptimize)
            IconButton(
              key: ValueKey('ai_reoptimize_$groupName'),
              tooltip: appLocalizations.aiReoptimizeTooltip,
              style: _actionStyle(context),
              onPressed: isReoptimizing
                  ? null
                  : () {
                      unawaited(
                        ref
                            .read(aiRoutingProvider.notifier)
                            .reoptimize(preferredGroupName: groupName),
                      );
                    },
              iconSize: 18,
              icon: isReoptimizing
                  ? const ActivityIndicator(size: 18)
                  : const GlyphIcon(AppGlyphs.refresh),
            ),
          IconButton(
            tooltip: appLocalizations.scrollToSelected,
            style: _actionStyle(context),
            onPressed: onScrollToSelected,
            iconSize: 18,
            icon: const GlyphIcon(AppGlyphs.locate),
          ),
          IconButton(
            tooltip: appLocalizations.delayTest,
            style: _actionStyle(context),
            onPressed: isDelayTesting ? null : onDelayTest,
            iconSize: 18,
            icon: isDelayTesting
                ? const ActivityIndicator(size: 18)
                : const GlyphIcon(AppGlyphs.bolt),
          ),
          IconButton(
            tooltip: batchProbeTooltip,
            style: _actionStyle(context),
            onPressed: isPurityTesting ? null : onPurityTest,
            iconSize: 18,
            icon: isPurityTesting
                ? const ActivityIndicator(size: 18)
                : const GlyphIcon(AppGlyphs.radar),
          ),
          if (!activeOnly)
            GroupSpeedTestMenuButton(
              profileId: profileId,
              group: group,
              activeOnly: activeOnly,
            ),
        ],
        if (showFullActions) ...[
          GroupFilterMenuButton(
            profileId: profileId,
            groupName: groupName,
            activeOnly: activeOnly,
          ),
          GroupSortMenuButton(profileId: profileId, groupName: groupName),
          GroupSearchToggleButton(
            profileId: profileId,
            groupName: groupName,
            onEnsureExpanded: onEnsureExpanded,
          ),
        ],
        GroupDashboardToggleButton(
          profileId: profileId,
          groupName: groupName,
          activeOnly: activeOnly,
        ),
        const SizedBox(width: 4),
        _NodeCountBadge(count: count, totalCount: totalCount),
        if (onToggle case final onToggle?) ...[
          const SizedBox(width: 2),
          ElasticPress(
            child: IconButton(
              tooltip: isExpand
                  ? appLocalizations.showLess
                  : appLocalizations.showMore,
              style: _actionStyle(context),
              onPressed: onToggle,
              iconSize: 18,
              icon: ExpandIcon(expand: isExpand),
            ),
          ),
        ],
      ],
    );
  }
}
