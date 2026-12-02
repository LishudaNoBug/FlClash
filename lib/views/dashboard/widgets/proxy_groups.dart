import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/features.dart';
import 'package:fl_clash/features/ip_quality/labels.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/layout.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/views/proxies/proxies.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/shapes/shapes.dart';

import 'card.dart';
import 'profile_detail.dart';

const _stackedIcons = 4;
const _desktopProxiesDetents = [0.88];
const _ipMask = '*****';

/// The proxies page stays mounted under the dashboard and filters by the same
/// query, so the sheet searches on its own and hands the page's query back.
Future<void> showProxiesSheet(BuildContext context, {String? groupName}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  if (groupName != null) {
    final proxiesAction = container.read(proxiesActionProvider.notifier);
    proxiesAction.updateCurrentGroupName(groupName);
    final unfoldSet = container.read(unfoldSetProvider);
    if (!unfoldSet.contains(groupName)) {
      proxiesAction.updateCurrentUnfoldSet({...unfoldSet, groupName});
    }
  }
  final query = queryProvider(QueryTag.proxies);
  final pageQuery = container.read(query);
  container.read(query.notifier).value = '';
  final detents = context.isMobileView
      ? snapSheetDetents
      : _desktopProxiesDetents;
  await showNestedBottomSheet<void>(
    context,
    detents: detents,
    builder: (_) => ProxiesView(picker: true, onlyGroupName: groupName),
  );
  container.read(query.notifier).value = pageQuery;
}

/// Drawn in the proportions of the proxies page's group header, always
/// filled: the icon style chosen there is that page's own, and the dashboard
/// would look bare without icons.
class _GroupIcon extends StatelessWidget {
  const _GroupIcon({
    required this.group,
    required this.size,
    required this.radius,
    this.ring,
  });

  final Group group;
  final double size;
  final double radius;
  final Color? ring;

  static const _inset = 0.15;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final ring = this.ring;
    final inset = size * _inset;
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(inset),
      clipBehavior: Clip.antiAlias,
      decoration: ShapeDecoration(
        color: DashboardColors.of(context).tone2,
        shape: AppShape.all(radius).copyWith(
          side: ring == null
              ? BorderSide.none
              : BorderSide(
                  color: ring,
                  width: 3,
                  strokeAlign: BorderSide.strokeAlignOutside,
                ),
        ),
      ),
      child: Center(
        child: IconTheme.merge(
          data: IconThemeData(
            size: size - inset * 2,
            color: colorScheme.onSurfaceVariant,
          ),
          child: CommonTargetIcon(
            src: group.icon,
            fallback: GroupMonogram(group.name),
          ),
        ),
      ),
    );
  }
}

int _timedOutCount(WidgetRef ref, List<Group> groups) {
  var timedOut = 0;
  for (final group in groups) {
    final delay = ref.watch(
      delayProvider(proxyName: group.name, testUrl: group.testUrl),
    );
    if (delay != null && delay < 0) {
      timedOut++;
    }
  }
  return timedOut;
}

class _TimeoutChip extends ConsumerWidget {
  const _TimeoutChip({required this.groups});

  final List<Group> groups;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timedOut = _timedOutCount(ref, groups);
    if (timedOut == 0) {
      return const SizedBox.shrink();
    }
    return DashboardChip(
      label: context.appLocalizations.groupTimeoutCount(timedOut),
      tone: DashboardChipTone.warn,
    );
  }
}

(String, String?) _emptyTextsOf(
  BuildContext context, {
  required bool connected,
}) {
  final appLocalizations = context.appLocalizations;
  return connected
      ? (appLocalizations.nullTip(appLocalizations.proxyGroup), null)
      : (
          appLocalizations.memoryCoreNotRunning,
          appLocalizations.proxyGroupsAfterStart,
        );
}

class _GroupsEmpty extends ConsumerWidget {
  const _GroupsEmpty();

  static const _maxWidth = 260.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = context.colorScheme;
    final (title, subtitle) = _emptyTextsOf(
      context,
      connected: ref.watch(coreStatusProvider) == CoreStatus.connected,
    );
    final content = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _maxWidth),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          ShapeBadge(
            shape: MaterialShapes.cookie9Sided,
            color: DashboardColors.of(context).tone,
            size: 64,
            child: GlyphIcon(
              AppGlyphs.nodeGroup,
              size: 26,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTextStyle.subheadline.of(context, emphasized: true),
          ),
          if (subtitle != null)
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: AppTextStyle.footnote
                  .of(context)
                  .copyWith(color: colorScheme.onSurfaceVariant),
            ),
        ],
      ),
    );
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: content,
      ),
    );
  }
}

class _BarEmpty extends ConsumerWidget {
  const _BarEmpty();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (title, _) = _emptyTextsOf(
      context,
      connected: ref.watch(coreStatusProvider) == CoreStatus.connected,
    );
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: DashboardText.label(context),
      ),
    );
  }
}

class ProxyGroupsCard extends ConsumerWidget {
  const ProxyGroupsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final density = DashboardDensityScope.of(context);
    if (!density.isDesktop) {
      return const ProxyGroupsSummaryCard();
    }
    final compact = density.isCompact;
    final scale = DashboardDensityScope.scaleOf(context);
    final appLocalizations = context.appLocalizations;
    final allGroups = ref.watch(visibleGroupsStateProvider).value;
    final profileLabel = ref.watch(
      currentProfileProvider.select((profile) => profile?.realLabel),
    );
    final switchableProfile = ref.watch(
      profilesProvider.select((profiles) => profiles.length > 1),
    );
    final profileKey = ref.watch(currentProfileIdProvider)?.toString() ?? '';
    final selectedNames = ref.watch(
      appSettingProvider.select(
        (state) => state.dashboardProxyGroups[profileKey],
      ),
    );
    final groups = filterDashboardProxyGroups(allGroups, selectedNames);
    final hasGroups = allGroups.isNotEmpty;
    final hasProfile = profileLabel != null && profileLabel.isNotEmpty;
    final timedOut = _timedOutCount(ref, groups);
    final isRetesting = ref.watch(dashboardTopBarRetestingProvider);
    final inset = compact ? 4.0 : 6.0;
    final tileRadius = compact ? AppCorner.md : DashboardCorner.block;
    final tileGap = compact ? 6.0 : 8.0;
    return DashboardCard(
      semanticLabel: appLocalizations.proxyGroup,
      padding: EdgeInsetsDirectional.fromSTEB(
        dashboardCardPadding(density).left,
        inset,
        12,
        inset,
      ),
      child: Row(
        spacing: 12,
        children: [
          if (hasProfile || timedOut > 0)
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: compact ? 4 : 6,
              children: [
                if (hasProfile)
                  _ProfileSubscriptionBadge(
                    label: profileLabel,
                    compact: compact,
                    scale: scale,
                    switchable: switchableProfile,
                  ),
                if (timedOut > 0)
                  DashboardChip(
                    label: appLocalizations.groupTimeoutCount(timedOut),
                    tone: DashboardChipTone.warn,
                  ),
              ],
            ),
          Expanded(
            child: switch ((hasGroups, groups.isEmpty)) {
              (false, _) => const _BarEmpty(),
              (true, true) => Row(
                spacing: 12,
                children: [
                  Flexible(
                    child: Text(
                      appLocalizations.noSelectedProxyGroups,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DashboardText.label(context),
                    ),
                  ),
                  TonalButton(
                    size: TonalButtonSize.compact,
                    label: appLocalizations.goToProxies,
                    onPressed: () {
                      ref
                          .read(currentPageLabelProvider.notifier)
                          .toPage(PageLabel.proxies);
                    },
                  ),
                ],
              ),
              (true, false) => _HorizontalGroupTiles(
                groups: groups,
                compact: compact,
                gap: tileGap,
                scale: scale,
                radius: tileRadius,
              ),
            },
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              DashboardIconButton(
                glyph: AppGlyphs.refresh,
                tooltip: appLocalizations.retestDisplayedNodes,
                isLoading: isRetesting,
                onPressed: groups.isNotEmpty
                    ? () => ref
                          .read(proxiesActionProvider.notifier)
                          .retestDisplayedGroupNodes(groups)
                    : null,
              ),
              DashboardIconButton(
                glyph: AppGlyphs.chevronForward,
                tooltip: appLocalizations.proxyGroup,
                onPressed: hasGroups ? () => showProxiesSheet(context) : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

typedef _FigureMetrics = ({AppTextStyle style, double icon});

class _ProfileSubscriptionBadge extends StatelessWidget {
  const _ProfileSubscriptionBadge({
    required this.label,
    required this.compact,
    required this.scale,
    required this.switchable,
  });

  final String label;
  final bool compact;
  final double scale;
  final bool switchable;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final fill = DashboardColors.of(context).tone;
    final maxWidth = (compact ? 118.0 : 140.0) * scale;
    final tooltip = switchable
        ? '${context.appLocalizations.switchProfile} · $label'
        : label;
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          GlyphIcon(
            AppGlyphs.profiles,
            size: 12,
            color: colorScheme.onSurfaceVariant,
          ),
          Flexible(
            child: EmojiText(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.caption1
                  .of(context, emphasized: true)
                  .copyWith(color: colorScheme.onSurface),
            ),
          ),
          if (switchable)
            GlyphIcon(
              AppGlyphs.swap,
              size: 11,
              color: colorScheme.onSurfaceVariant,
            ),
        ],
      ),
    );
    return HoverTooltip(
      message: tooltip,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: switchable
            ? PressSurface(
                fill: fill,
                shape: AppShape.sm,
                onPressed: () => showProfilesSheet(context),
                child: content,
              )
            : DecoratedBox(
                decoration: ShapeDecoration(color: fill, shape: AppShape.sm),
                child: content,
              ),
      ),
    );
  }
}

_FigureMetrics _figureMetricsOf(DashboardDensity density) => density.isCompact
    ? (style: AppTextStyle.largeTitle, icon: 34)
    : (style: AppTextStyle.display, icon: 40);

class _GroupsHeader extends StatelessWidget {
  const _GroupsHeader({required this.groups});

  final List<Group> groups;

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final mobile = !DashboardDensityScope.of(context).isDesktop;
    return DashboardCardHeader(
      glyph: AppGlyphs.nodeGroup,
      title: appLocalizations.proxyGroup,
      chevron: mobile && groups.isNotEmpty,
      leading: [_TimeoutChip(groups: groups)],
      trailing: [
        if (!mobile)
          Transform.translate(
            offset: const Offset(8, 0),
            child: DashboardIconButton(
              glyph: AppGlyphs.chevronForward,
              tooltip: appLocalizations.proxyGroup,
              onPressed: groups.isEmpty
                  ? null
                  : () => showProxiesSheet(context),
            ),
          ),
      ],
    );
  }
}

class _GroupsFigure extends StatelessWidget {
  const _GroupsFigure({required this.groups, required this.metrics});

  final List<Group> groups;
  final _FigureMetrics metrics;

  @override
  Widget build(BuildContext context) {
    final count = Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '${groups.length}',
            style: DashboardText.figure(context, metrics.style),
          ),
          TextSpan(
            text: ' ${context.appLocalizations.groupCountUnit}',
            style: DashboardText.unit(context),
          ),
        ],
      ),
      maxLines: 1,
    );
    return DashboardCappedRow(
      start: count,
      end: _IconStack(
        groups: groups,
        size: metrics.icon,
        ring: DashboardColors.of(context).card,
      ),
    );
  }
}

class _IconStack extends StatelessWidget {
  const _IconStack({
    required this.groups,
    required this.size,
    required this.ring,
  });

  final List<Group> groups;
  final double size;
  final Color ring;

  static const _overlap = 8.0;

  @override
  Widget build(BuildContext context) {
    final shown = groups.take(_stackedIcons).toList();
    final rest = groups.length - shown.length;
    final count = shown.length + (rest > 0 ? 1 : 0);
    return SizedBox(
      width: count * size - (count - 1) * _overlap,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final (index, group) in shown.indexed)
            PositionedDirectional(
              start: index * (size - _overlap),
              child: _GroupIcon(
                group: group,
                size: size,
                radius: DashboardCorner.badge,
                ring: ring,
              ),
            ),
          if (rest > 0)
            PositionedDirectional(
              start: shown.length * (size - _overlap),
              child: Container(
                width: size,
                height: size,
                decoration: ShapeDecoration(
                  color: DashboardColors.of(context).tone,
                  shape: AppShape.all(DashboardCorner.badge).copyWith(
                    side: BorderSide(
                      color: ring,
                      width: 3,
                      strokeAlign: BorderSide.strokeAlignOutside,
                    ),
                  ),
                ),
                child: Center(
                  child: Text(
                    '+$rest',
                    style: AppTextStyle.caption1
                        .of(context, emphasized: true)
                        .toTabular
                        .copyWith(color: context.colorScheme.onSurfaceVariant),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _HorizontalGroupTiles extends StatelessWidget {
  const _HorizontalGroupTiles({
    required this.groups,
    required this.compact,
    required this.gap,
    required this.scale,
    required this.radius,
  });

  final List<Group> groups;
  final bool compact;
  final double gap;
  final double scale;
  final double radius;

  static const _compactMinTileWidth = 192.0;
  static const _standardMinTileWidth = 220.0;
  static const _maxTileWidth = 360.0;

  Widget _tileFor(BuildContext context, Group group, double width) {
    return SizedBox(
      width: width,
      child: _GroupTile(
        group: group,
        compact: compact,
        scale: scale,
        radius: radius,
        onTap: () => showProxiesSheet(context, groupName: group.name),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = math.max(0.0, constraints.maxWidth);
        if (available == 0 || groups.isEmpty) {
          return const SizedBox.shrink();
        }
        final baseMinWidth = compact
            ? _compactMinTileWidth
            : _standardMinTileWidth;
        final minWidth = math.min(baseMinWidth * scale, available);
        final maxWidth = math.max(minWidth, _maxTileWidth * scale);
        final fitted = (available - gap * (groups.length - 1)) / groups.length;
        final scrolls = groups.length > 1 && fitted < minWidth;
        final tileWidth = scrolls
            ? minWidth
            : fitted.clamp(minWidth, maxWidth).toDouble();
        if (!scrolls) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: gap,
            children: [
              for (final group in groups) _tileFor(context, group, tileWidth),
            ],
          );
        }
        return _HorizontalFadeOut(
          child: PrismListView(
            scrollDirection: Axis.horizontal,
            gap: gap,
            estimatedItemExtent: tileWidth,
            itemCount: groups.length,
            itemBuilder: (context, index) =>
                _tileFor(context, groups[index], tileWidth),
          ),
        );
      },
    );
  }
}

class _HorizontalFadeOut extends StatelessWidget {
  const _HorizontalFadeOut({required this.child});

  static const _width = 36.0;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) {
        final stop = bounds.width <= 0
            ? 1.0
            : ((bounds.width - _width) / bounds.width).clamp(0.0, 1.0);
        return LinearGradient(
          begin: rtl ? Alignment.centerRight : Alignment.centerLeft,
          end: rtl ? Alignment.centerLeft : Alignment.centerRight,
          colors: const [Colors.black, Colors.black, Colors.transparent],
          stops: [0, stop, 1],
        ).createShader(bounds);
      },
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: child,
      ),
    );
  }
}

class _GroupTile extends StatelessWidget {
  const _GroupTile({
    required this.group,
    required this.compact,
    required this.scale,
    required this.radius,
    required this.onTap,
  });

  final Group group;
  final bool compact;
  final double scale;
  final double radius;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final verticalPadding = compact ? 4.0 : 6.0;
    return DashboardBlock(
      radius: radius,
      padding: EdgeInsetsDirectional.fromSTEB(
        12,
        verticalPadding,
        12,
        verticalPadding,
      ),
      onTap: onTap,
      semanticLabel: group.name,
      child: SurfaceScope(
        level: SurfaceLevel.block,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: compact ? 1 : 2,
          children: [
            _TileHeaderRow(group: group, scale: scale),
            _TileDetailsRow(group: group, compact: compact),
            _GroupPurityStrip(group: group, scale: scale),
          ],
        ),
      ),
    );
  }
}

class _TileHeaderRow extends ConsumerWidget {
  const _TileHeaderRow({required this.group, required this.scale});

  final Group group;
  final double scale;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(selectedProxyNameProvider(group.name)) ?? '';
    final realName = ref.watch(
      realSelectedProxyStateProvider(
        group.name,
      ).select((state) => state.proxyName),
    );
    final nodeLabel = switch ((selected.isEmpty, realName.isEmpty)) {
      (true, _) => '—',
      (false, false) when realName != selected => '$selected · $realName',
      _ => selected,
    };
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxPillWidth = (constraints.maxWidth * 0.42).clamp(56.0, 128.0);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          spacing: 6,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxPillWidth),
              child: _GroupNamePill(group: group, scale: scale),
            ),
            Expanded(
              child: EmojiText(
                nodeLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.subheadline
                    .of(context)
                    .copyWith(color: context.colorScheme.onSurface),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _GroupNamePill extends StatelessWidget {
  const _GroupNamePill({required this.group, required this.scale});

  final Group group;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final fillAlpha = colorScheme.brightness == Brightness.dark ? 0.16 : 0.10;
    final iconSize = 12.0 * scale;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: colorScheme.primary.withValues(alpha: fillAlpha),
        shape: AppShape.xs,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 3,
          children: [
            if (group.icon.isNotEmpty)
              SizedBox.square(
                dimension: iconSize,
                child: IconTheme.merge(
                  data: IconThemeData(
                    size: iconSize,
                    color: colorScheme.primary,
                  ),
                  child: CommonTargetIcon(
                    src: group.icon,
                    fallback: const SizedBox.shrink(),
                  ),
                ),
              ),
            Flexible(
              child: EmojiText(
                group.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.caption2
                    .of(context, emphasized: true)
                    .copyWith(color: colorScheme.primary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TileDetailsRow extends ConsumerWidget {
  const _TileDetailsRow({required this.group, required this.compact});

  final Group group;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(selectedProxyNameProvider(group.name)) ?? '';
    final realName = ref.watch(
      realSelectedProxyStateProvider(
        group.name,
      ).select((state) => state.proxyName),
    );
    final groups = ref.watch(groupsProvider);
    final leaf =
        _findProxy(groups, realName) ?? _findDirectProxy(group, selected);
    final purityTestable = leaf != null && isPurityTestableProxy(leaf, groups);
    final purity = purityTestable
        ? ref.watch(proxyPurityProvider(leaf.name))
        : null;
    final colorScheme = context.colorScheme;
    final typeStyle = (compact ? AppTextStyle.caption1 : AppTextStyle.footnote)
        .of(context)
        .copyWith(
          overflow: TextOverflow.ellipsis,
          color: colorScheme.onSurface.opacity80,
        );
    final summaryStyle = AppTextStyle.caption2
        .of(context)
        .copyWith(color: colorScheme.onSurfaceVariant.opacity60);
    final summary = purity != null && purity.hasAiProbeData
        ? formatCachedPuritySummary(context, purity)
        : null;

    Widget left;
    if (leaf == null) {
      left = const SizedBox.shrink();
    } else if (summary != null) {
      left = HoverTooltip(
        message: context.appLocalizations.aiCachedPurityTooltip,
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(text: leaf.type, style: typeStyle),
              TextSpan(text: ' · ', style: summaryStyle),
              TextSpan(text: summary, style: summaryStyle),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      );
    } else {
      left = Text(
        leaf.type,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: typeStyle,
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      spacing: 8,
      children: [
        Expanded(child: left),
        _GroupDelayBadge(
          group: group,
          leaf: purityTestable ? leaf : null,
          purity: purity,
        ),
      ],
    );
  }
}

class _GroupDelayBadge extends ConsumerWidget {
  const _GroupDelayBadge({
    required this.group,
    required this.leaf,
    required this.purity,
  });

  final Group group;
  final Proxy? leaf;
  final ProxyPurity? purity;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final delay = ref.watch(
      delayProvider(proxyName: group.name, testUrl: group.testUrl),
    );
    final phase = ref.watch(
      delayTestPhaseProvider(proxyName: group.name, testUrl: group.testUrl),
    );
    final colorScheme = context.colorScheme;
    final localizations = context.appLocalizations;
    final compositeAiDelay = purity?.compositeAiMs?.round();

    void runDelayTest() {
      final groups = ref.read(groupsProvider);
      final resolved = ref.read(realSelectedProxyStateProvider(group.name));
      final target = _findProxy(groups, resolved.proxyName);
      if (target == null) {
        return;
      }
      final testUrl = (resolved.testUrl?.isNotEmpty ?? false)
          ? resolved.testUrl
          : group.testUrl;
      ref.read(proxiesActionProvider.notifier).proxyDelayTest(target, testUrl);
    }

    if (compositeAiDelay != null && compositeAiDelay > 0 && purity != null) {
      final Widget urlTestContent;
      if (phase == DelayTestPhase.running) {
        urlTestContent = const ActivityIndicator(size: 12);
      } else if (phase == DelayTestPhase.queued) {
        urlTestContent = GlyphIcon(
          AppGlyphs.clock,
          size: 12,
          color: colorScheme.onSurfaceVariant.opacity38,
        );
      } else if (delay == null) {
        urlTestContent = HoverTooltip(
          message: localizations.delayTest,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: runDelayTest,
            child: GlyphIcon(
              AppGlyphs.bolt,
              size: 12,
              color: colorScheme.onSurfaceVariant.opacity60,
            ),
          ),
        );
      } else {
        final urlColor = colorScheme.delayColor(delay);
        urlTestContent = HoverTooltip(
          message: delay > 0
              ? localizations.urlTestDelayTooltip(delay)
              : localizations.delayTest,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: runDelayTest,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 2,
              children: [
                GlyphIcon(AppGlyphs.bolt, size: 11, color: urlColor),
                Text(
                  delay > 0 ? '$delay' : delayFailureText(delay, localizations),
                  maxLines: 1,
                  style: AppTextStyle.caption2
                      .of(context, emphasized: true)
                      .toTabular
                      .copyWith(color: urlColor),
                ),
              ],
            ),
          ),
        );
      }

      final aiColor = colorScheme.delayColor(compositeAiDelay);
      final targetLeaf = leaf;
      final aiContent = HoverTooltip(
        message: buildCompositeAiDelayTooltip(
          context,
          compositeAiDelay,
          purity!,
        ),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: targetLeaf != null
              ? () => showProxyPuritySheet(context, proxy: targetLeaf)
              : null,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 2,
            children: [
              GlyphIcon(AppGlyphs.sparkle, size: 11, color: aiColor),
              Text(
                '${compositeAiDelay}ms',
                maxLines: 1,
                style: AppTextStyle.caption2
                    .of(context, emphasized: true)
                    .toTabular
                    .copyWith(color: aiColor),
              ),
            ],
          ),
        ),
      );

      return Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [urlTestContent, aiContent],
      );
    }

    if (phase == DelayTestPhase.running) {
      return const ActivityIndicator(size: 13);
    }
    if (phase == DelayTestPhase.queued) {
      return GlyphIcon(
        AppGlyphs.clock,
        size: 13,
        color: colorScheme.onSurfaceVariant.opacity38,
      );
    }
    if (delay == null) {
      return HoverTooltip(
        message: localizations.delayTest,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: runDelayTest,
          child: GlyphIcon(
            AppGlyphs.bolt,
            size: 13,
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }
    return HoverTooltip(
      message: localizations.delayTest,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: runDelayTest,
        child: Text(
          delay > 0 ? '$delay ms' : delayFailureText(delay, localizations),
          maxLines: 1,
          style: AppTextStyle.caption2
              .of(context, emphasized: true)
              .toTabular
              .copyWith(color: colorScheme.delayColor(delay)),
        ),
      ),
    );
  }
}

Proxy? _findProxy(List<Group> groups, String name) {
  if (name.isEmpty) {
    return null;
  }
  for (final group in groups) {
    for (final proxy in group.all) {
      if (proxy.name == name) {
        return proxy;
      }
    }
  }
  return null;
}

Proxy? _findDirectProxy(Group group, String name) {
  if (name.isEmpty) {
    return null;
  }
  for (final proxy in group.all) {
    if (proxy.name == name) {
      return proxy;
    }
  }
  return null;
}

class _GroupPurityStrip extends ConsumerWidget {
  const _GroupPurityStrip({required this.group, required this.scale});

  final Group group;
  final double scale;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final realName = ref.watch(
      realSelectedProxyStateProvider(
        group.name,
      ).select((state) => state.proxyName),
    );
    final groups = ref.watch(groupsProvider);
    final leaf = _findProxy(groups, realName);
    if (leaf == null || !isPurityTestableProxy(leaf, groups)) {
      return const SizedBox.shrink();
    }
    final purity = ref.watch(proxyPurityProvider(realName));
    final phase = ref.watch(purityTestPhaseProvider(realName));
    final hideIp = ref.watch(
      appSettingProvider.select((state) => state.hideIp),
    );
    final colorScheme = context.colorScheme;
    final localizations = context.appLocalizations;
    final stripHeight = AppTextStyle.caption2.leading * scale + 4;
    void runTest() =>
        ref.read(proxiesActionProvider.notifier).proxyPurityTest(leaf);

    if (phase != null) {
      return SizedBox(
        height: stripHeight,
        child: Row(
          spacing: 4,
          children: [
            if (phase == PurityTestPhase.running)
              const ActivityIndicator(size: 12)
            else
              GlyphIcon(
                AppGlyphs.clock,
                size: 12,
                color: colorScheme.onSurfaceVariant.opacity38,
              ),
            Expanded(
              child: Text(
                phase == PurityTestPhase.running
                    ? localizations.purityTesting
                    : localizations.purityQueued,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.caption2
                    .of(context)
                    .copyWith(color: colorScheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
      );
    }

    if (purity == null) {
      return HoverTooltip(
        message: localizations.purityTest,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: runTest,
          child: SizedBox(
            height: stripHeight,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: [
                GlyphIcon(
                  AppGlyphs.radar,
                  size: 13,
                  color: colorScheme.onSurfaceVariant.opacity60,
                ),
                Flexible(
                  child: Text(
                    localizations.purityNotTested,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.caption2
                        .of(context)
                        .copyWith(
                          color: colorScheme.onSurfaceVariant.opacity60,
                        ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (purity.hasAiProbeData) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => showProxyPuritySheet(context, proxy: leaf),
        child: SizedBox(
          height: stripHeight,
          child: AiGatewayPillsRow(
            purity: purity,
            showServiceDelays: true,
            scaleDown: true,
          ),
        ),
      );
    }

    final score = purity.score;
    if (score == null) {
      return HoverTooltip(
        message: localizations.purityTest,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: runTest,
          child: SizedBox(
            height: stripHeight,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: PurityTag(
                label: localizations.purityFailed,
                background: colorScheme.errorContainer,
                foreground: colorScheme.onErrorContainer,
              ),
            ),
          ),
        ),
      );
    }

    final (scoreBg, scoreFg) = purityScoreColors(
      colorScheme,
      purity.scoreLevel,
    );
    final ipType = purity.ipQuality?.type;
    final (typeBg, typeFg) = purityIpTypeColors(context, ipType);
    final statusTag = buildPrimaryPurityStatusTag(context, purity);
    final rawIp = purity.exitIp;
    final ipDisplay = rawIp == null || rawIp.isEmpty
        ? null
        : (hideIp ? _ipMask : rawIp);
    final countryCode = purity.effectiveCountryCode;
    final flag = countryCode?.countryFlagEmoji;
    final validFlag = flag != null && flag != countryCode ? flag : null;
    final ipLabel = switch ((validFlag, ipDisplay)) {
      (final String f, final String ip) => '$f $ip',
      (null, final String ip) => ip,
      (final String f, null) => f,
      (null, null) => null,
    };

    return HoverTooltip(
      message: localizations.purityDetails,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => showProxyPuritySheet(context, proxy: leaf),
        child: SizedBox(
          height: stripHeight,
          child: ClipRect(
            child: Wrap(
              spacing: 4,
              runSpacing: stripHeight,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                PurityTag(
                  label: localizations.purityScore(score),
                  background: scoreBg,
                  foreground: scoreFg,
                ),
                if (ipType != null)
                  PurityTag(
                    label: ipType.label(context),
                    background: typeBg,
                    foreground: typeFg,
                  ),
                statusTag,
                if (ipLabel != null)
                  EmojiText(
                    ipLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.caption2
                        .of(context)
                        .toTabular
                        .copyWith(color: colorScheme.onSurfaceVariant),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The group count, for the phone and a desktop page too short for tiles.
class ProxyGroupsSummaryCard extends ConsumerWidget {
  const ProxyGroupsSummaryCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final groups = ref.watch(visibleGroupsStateProvider).value;
    final density = DashboardDensityScope.of(context);
    final figure = _GroupsFigure(
      groups: groups,
      metrics: _figureMetricsOf(density),
    );
    if (density.isDesktop) {
      return DashboardCard(
        semanticLabel: appLocalizations.proxyGroup,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _GroupsHeader(groups: groups),
            const Spacer(),
            if (groups.isEmpty) const _GroupsEmptySummary() else figure,
            const Spacer(),
          ],
        ),
      );
    }
    return DashboardCard(
      semanticLabel: appLocalizations.proxyGroup,
      onTap: groups.isEmpty ? null : () => showProxiesSheet(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _GroupsHeader(groups: groups),
          const SizedBox(height: 12),
          if (groups.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: _GroupsEmpty(),
            )
          else
            figure,
        ],
      ),
    );
  }
}

/// The empty state of the desktop summary, whose fixed height leaves no room
/// for the illustration.
class _GroupsEmptySummary extends ConsumerWidget {
  const _GroupsEmptySummary();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (title, subtitle) = _emptyTextsOf(
      context,
      connected: ref.watch(coreStatusProvider) == CoreStatus.connected,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: DashboardText.rowTitle(context),
        ),
        if (subtitle != null)
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: DashboardText.label(context),
          ),
      ],
    );
  }
}
