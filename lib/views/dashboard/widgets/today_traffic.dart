import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/layout.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'card.dart';
import 'traffic_statistics.dart';

const _refreshThrottle = Duration(seconds: 2);
const _topHostLimit = 3;
const _loadingHostWidths = [112.0, 92.0, 76.0];

class TodayTrafficOverviewBuilder extends ConsumerStatefulWidget {
  const TodayTrafficOverviewBuilder({
    super.key,
    required this.topHostLimit,
    required this.builder,
  });

  final int topHostLimit;
  final Widget Function(BuildContext, TodayTrafficOverview?) builder;

  @override
  ConsumerState<TodayTrafficOverviewBuilder> createState() =>
      _TodayTrafficOverviewBuilderState();
}

class _TodayTrafficOverviewBuilderState
    extends ConsumerState<TodayTrafficOverviewBuilder>
    with RouteMotionHoldMixin<TodayTrafficOverviewBuilder> {
  TodayTrafficOverview? _overview;
  Timer? _refreshTimer;
  var _refreshQueued = false;
  var _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_loadOverview());
    ref.listenManual(
      trafficStatisticsProvider.select((state) => state.revision),
      (_, _) => _scheduleRefresh(),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
    super.dispose();
  }

  void _scheduleRefresh() {
    if (_refreshTimer != null) {
      _refreshQueued = true;
      return;
    }
    _refreshTimer = Timer(_refreshThrottle, _onRefreshTimer);
    updateWhenRouteSettled(_triggerLoad);
  }

  void _onRefreshTimer() {
    _refreshTimer = null;
    if (!mounted || !_refreshQueued) {
      return;
    }
    _refreshQueued = false;
    _scheduleRefresh();
  }

  void _triggerLoad() {
    if (!mounted) {
      return;
    }
    unawaited(_loadOverview());
  }

  Future<void> _loadOverview() async {
    final generation = ++_loadGeneration;
    try {
      final overview = await ref
          .read(trafficStatisticsProvider.notifier)
          .loadTodayOverview(limit: widget.topHostLimit);
      if (!mounted || generation != _loadGeneration) {
        return;
      }
      setState(() => _overview = overview);
    } catch (error) {
      commonPrint.log('loadTodayOverview error: ${compactError(error)}');
      if (!mounted || generation != _loadGeneration) {
        return;
      }
      setState(() {
        _overview ??= TodayTrafficOverview(
          day: trafficDayKey(DateTime.now()),
          upload: 0,
          download: 0,
          topHosts: const [],
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _overview);
}

class TodayTrafficCard extends StatelessWidget {
  const TodayTrafficCard({super.key});

  @override
  Widget build(BuildContext context) => TodayTrafficOverviewBuilder(
    topHostLimit: _topHostLimit,
    builder: _buildOverview,
  );

  Widget _buildOverview(BuildContext context, TodayTrafficOverview? overview) {
    final density = DashboardDensityScope.of(context);
    final mobile = !density.isDesktop;
    final compact = density.isCompact;
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;

    void openSheet() => showTrafficStatisticsSheet(context, initialDaily: true);

    final totalLabel = overview == null
        ? null
        : ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 84),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerEnd,
              child: Text(
                dashboardTraffic(overview.total),
                maxLines: 1,
                style: AppTextStyle.footnote
                    .of(context, emphasized: true)
                    .toTabular
                    .copyWith(
                      color: overview.total > 0
                          ? colorScheme.primary
                          : colorScheme.onSurfaceVariant,
                    ),
              ),
            ),
          );

    final Widget body;
    if (overview == null) {
      body = _LoadingRows(compact: compact, mobile: mobile);
    } else if (overview.topHosts.isEmpty) {
      body = Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          appLocalizations.noTrafficToday,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: DashboardText.label(context),
        ),
      );
    } else {
      final topTotal = overview.topHosts.first.total;
      body = Column(
        mainAxisSize: mobile ? MainAxisSize.min : MainAxisSize.max,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: compact ? 6 : 8,
        children: [
          for (var i = 0; i < overview.topHosts.length; i++)
            _TopHostRow(
              rank: i,
              entry: overview.topHosts[i],
              topTotal: topTotal,
            ),
        ],
      );
    }

    return DashboardCard(
      semanticLabel: appLocalizations.todayTraffic,
      onTap: mobile ? openSheet : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: mobile ? MainAxisSize.min : MainAxisSize.max,
        children: [
          DashboardCardHeader(
            glyph: AppGlyphs.dataUsage,
            title: appLocalizations.todayTraffic,
            chevron: mobile,
            trailing: [
              if (mobile)
                ?totalLabel
              else
                Transform.translate(
                  offset: const Offset(8, 0),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 2,
                    children: [
                      ?totalLabel,
                      DashboardIconButton(
                        glyph: AppGlyphs.chevronForward,
                        tooltip: appLocalizations.trafficStatistics,
                        onPressed: openSheet,
                      ),
                    ],
                  ),
                ),
            ],
          ),
          SizedBox(height: compact ? 8 : 10),
          if (mobile) body else Expanded(child: body),
        ],
      ),
    );
  }
}

class _LoadingRows extends StatelessWidget {
  const _LoadingRows({required this.compact, required this.mobile});

  final bool compact;
  final bool mobile;

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyle.caption1.of(context);
    final trackColor = DashboardColors.of(context).tone2;
    return Column(
      mainAxisSize: mobile ? MainAxisSize.min : MainAxisSize.max,
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: compact ? 6 : 8,
      children: [
        for (final width in _loadingHostWidths)
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 3,
            children: [
              Row(
                spacing: 6,
                children: [
                  DecoratedBox(
                    decoration: ShapeDecoration(
                      color: trackColor,
                      shape: AppShape.circle,
                    ),
                    child: const SizedBox.square(dimension: 6),
                  ),
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: SkeletonText(width: width, style: style),
                    ),
                  ),
                  SkeletonText(width: 36, style: style),
                ],
              ),
              ClipRSuperellipse(
                borderRadius: AppRadius.full,
                child: SizedBox(
                  height: 3,
                  child: ColoredBox(color: trackColor),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _TopHostRow extends StatelessWidget {
  const _TopHostRow({
    required this.rank,
    required this.entry,
    required this.topTotal,
  });

  final int rank;
  final TrafficAggregateEntry entry;
  final int topTotal;

  Color _rankColor(BuildContext context) {
    final colorScheme = context.colorScheme;
    return switch (rank) {
      0 => colorScheme.primary,
      1 => DashboardColors.of(context).series2,
      _ => colorScheme.onSurfaceVariant.withValues(alpha: 0.45),
    };
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final rankColor = _rankColor(context);
    final host = entry.key.isEmpty ? appLocalizations.unknown : entry.key;
    final ratio = topTotal > 0 ? entry.total / topTotal : 0.0;
    final tooltip =
        '$host\n'
        '${appLocalizations.upload} ${dashboardTraffic(entry.upload)} · '
        '${appLocalizations.download} ${dashboardTraffic(entry.download)}';
    return Tooltip(
      message: tooltip,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 3,
        children: [
          Row(
            spacing: 6,
            children: [
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: rankColor,
                  shape: AppShape.circle,
                ),
                child: const SizedBox.square(dimension: 6),
              ),
              Expanded(
                child: DashboardCappedRow(
                  share: 0.45,
                  spacing: 6,
                  start: Text(
                    host,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: colorScheme.onSurface),
                  ),
                  end: Text(
                    dashboardTraffic(entry.total),
                    maxLines: 1,
                    style: AppTextStyle.caption1
                        .of(context, emphasized: true)
                        .toTabular
                        .copyWith(color: colorScheme.onSurfaceVariant),
                  ),
                ),
              ),
            ],
          ),
          ClipRSuperellipse(
            borderRadius: AppRadius.full,
            child: SizedBox(
              height: 3,
              child: ColoredBox(
                color: DashboardColors.of(context).tone2,
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FractionallySizedBox(
                    widthFactor: ratio.clamp(0.06, 1.0),
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: ShapeDecoration(
                        color: rankColor,
                        shape: AppShape.full,
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
