import 'dart:async';
import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/features/features.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void showTrafficStatisticsSheet(
  BuildContext context, {
  bool initialDaily = false,
}) {
  showNestedSheet<void>(
    context,
    builder: (_) => TrafficStatisticsSheet(initialDaily: initialDaily),
  );
}

enum _TrafficStatsTab { session, daily }

const _dailyRangeOptions = [7, 30, 90];
const _refreshThrottle = Duration(seconds: 1);

class TrafficStatisticsSheet extends ConsumerStatefulWidget {
  const TrafficStatisticsSheet({super.key, this.initialDaily = false});

  final bool initialDaily;

  @override
  ConsumerState<TrafficStatisticsSheet> createState() =>
      _TrafficStatisticsSheetState();
}

class _TrafficStatisticsSheetState extends ConsumerState<TrafficStatisticsSheet>
    with RouteMotionHoldMixin<TrafficStatisticsSheet> {
  late var _tab = widget.initialDaily
      ? _TrafficStatsTab.daily
      : _TrafficStatsTab.session;
  var _dimension = TrafficStatsDimension.host;
  var _search = '';
  var _days = 7;

  List<DailyTrafficPoint>? _dailySeries;
  int _selectedDayIndex = 0;
  List<TrafficAggregateEntry>? _selectedDayHosts;
  var _dailyLoadGeneration = 0;
  var _hostsLoadGeneration = 0;

  Timer? _refreshTimer;
  var _refreshQueued = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadDailySeries());
    ref.listenManual(
      trafficStatisticsProvider.select((state) => state.revision),
      (_, _) => _scheduleRefresh(),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  void _scheduleRefresh() {
    if (_refreshTimer != null) {
      _refreshQueued = true;
      return;
    }
    _refreshTimer = Timer(_refreshThrottle, () {
      _refreshTimer = null;
      if (!mounted) {
        return;
      }
      if (_refreshQueued) {
        _refreshQueued = false;
        updateWhenRouteSettled(() {
          if (!mounted) {
            return;
          }
          setState(() {});
          if (_tab == _TrafficStatsTab.daily) {
            unawaited(_loadDailySeries(preserveSelection: true));
          }
        });
      }
    });
    updateWhenRouteSettled(() {
      if (!mounted) {
        return;
      }
      setState(() {});
    });
  }

  Future<void> _loadDailySeries({bool preserveSelection = false}) async {
    final generation = ++_dailyLoadGeneration;
    final previousDay =
        preserveSelection &&
            _dailySeries != null &&
            _selectedDayIndex >= 0 &&
            _selectedDayIndex < _dailySeries!.length
        ? _dailySeries![_selectedDayIndex].day
        : null;
    try {
      final series = await ref
          .read(trafficStatisticsProvider.notifier)
          .loadDailySeries(_days);
      if (!mounted || generation != _dailyLoadGeneration) {
        return;
      }
      var nextIndex = series.isEmpty ? 0 : series.length - 1;
      if (previousDay != null) {
        final found = series.indexWhere((point) => point.day == previousDay);
        if (found != -1) {
          nextIndex = found;
        }
      }
      setState(() {
        _dailySeries = series;
        _selectedDayIndex = nextIndex;
      });
      if (series.isNotEmpty) {
        unawaited(_loadDayTopHosts(series[nextIndex].day));
      } else {
        setState(() => _selectedDayHosts = const []);
      }
    } catch (error) {
      commonPrint.log('loadDailySeries error: ${compactError(error)}');
      if (mounted && generation == _dailyLoadGeneration) {
        setState(() {
          _dailySeries ??= const [];
          _selectedDayHosts ??= const [];
        });
      }
    }
  }

  Future<void> _loadDayTopHosts(String day) async {
    final generation = ++_hostsLoadGeneration;
    try {
      final hosts = await ref
          .read(trafficStatisticsProvider.notifier)
          .loadTopHostsForDay(day);
      if (!mounted || generation != _hostsLoadGeneration) {
        return;
      }
      setState(() => _selectedDayHosts = hosts);
    } catch (error) {
      commonPrint.log('loadTopHostsForDay error: ${compactError(error)}');
      if (mounted && generation == _hostsLoadGeneration) {
        setState(() => _selectedDayHosts ??= const []);
      }
    }
  }

  void _selectDay(int index) {
    final series = _dailySeries;
    if (series == null || index < 0 || index >= series.length) {
      return;
    }
    if (index == _selectedDayIndex) {
      return;
    }
    setState(() => _selectedDayIndex = index);
    unawaited(_loadDayTopHosts(series[index].day));
  }

  void _selectDays(int days) {
    if (days == _days) {
      return;
    }
    setState(() => _days = days);
    unawaited(_loadDailySeries(preserveSelection: true));
  }

  void _selectTab(_TrafficStatsTab tab) {
    if (tab == _tab) {
      return;
    }
    setState(() => _tab = tab);
    if (tab == _TrafficStatsTab.daily) {
      unawaited(_loadDailySeries(preserveSelection: true));
    }
  }

  void _resetSession() {
    ref.read(trafficStatisticsProvider.notifier).resetSession();
    setState(() {});
  }

  Future<void> _clearDailyHistory() async {
    final confirmed = await dialogs.showMessage(
      message: TextSpan(
        text: context.appLocalizations.clearDailyTrafficHistoryTip,
      ),
      destructive: true,
    );
    if (confirmed != true || !mounted) {
      return;
    }
    await ref.read(trafficStatisticsProvider.notifier).clearDailyHistory();
    if (!mounted) {
      return;
    }
    await _loadDailySeries();
  }

  Future<void> _copyText(String text) async {
    if (text.isEmpty) {
      return;
    }
    await Clipboard.setData(ClipboardData(text: text));
    dialogs.showBanner(currentAppLocalizations.copySuccess);
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final state = ref.read(trafficStatisticsProvider);
    final query = _search.trim().toLowerCase();
    return Scaffold(
      title: appLocalizations.trafficStatistics,
      searchState: _tab == _TrafficStatsTab.session
          ? AppBarSearchState(
              onSearch: (value) => setState(() => _search = value),
            )
          : null,
      iconActions: [
        if (_tab == _TrafficStatsTab.session)
          IconButtonData(
            glyph: AppGlyphs.reset,
            tooltip: appLocalizations.resetSessionTraffic,
            onPressed: _resetSession,
          ),
      ],
      menuItems: [
        if (_tab == _TrafficStatsTab.daily)
          PopupMenuItem(
            glyph: AppGlyphs.delete,
            label: appLocalizations.clearDailyTrafficHistory,
            danger: true,
            onPressed: () => unawaited(_clearDailyHistory()),
          ),
      ],
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16).copyWith(
              top: context.contentTopPadding + 8,
              bottom: 20 + context.bottomInset,
            ),
            sliver: SliverMainAxisGroup(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: SegmentedControl<_TrafficStatsTab>(
                      segments: [
                        (
                          _TrafficStatsTab.session,
                          appLocalizations.currentSession,
                        ),
                        (_TrafficStatsTab.daily, appLocalizations.dailyTrend),
                      ],
                      value: _tab,
                      onChanged: _selectTab,
                    ),
                  ),
                ),
                if (_tab == _TrafficStatsTab.session)
                  ..._buildSessionSlivers(context, state, query)
                else
                  ..._buildDailySlivers(context),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildSessionSlivers(
    BuildContext context,
    TrafficStatisticsState state,
    String query,
  ) {
    final appLocalizations = context.appLocalizations;
    final notifier = ref.read(trafficStatisticsProvider.notifier);
    final isConnection = _dimension == TrafficStatsDimension.connection;
    final aggregates = isConnection
        ? const <TrafficAggregateEntry>[]
        : notifier.rankedBy(_dimension).where((entry) {
            if (query.isEmpty) {
              return true;
            }
            final display = entry.key.isEmpty
                ? appLocalizations.unknown
                : entry.key;
            return display.toLowerCase().contains(query);
          }).toList();
    final connections = isConnection
        ? notifier.topConnections().where((info) {
            if (query.isEmpty) {
              return true;
            }
            return info.searchFields.any(
              (field) => field.toLowerCase().contains(query),
            );
          }).toList()
        : const <TrackerInfo>[];

    final maxAggregateTotal = aggregates.isEmpty
        ? 0
        : math.max(1, aggregates.first.total);
    final maxConnectionTotal = connections.isEmpty
        ? 0
        : math.max(1, connections.first.upload + connections.first.download);

    return [
      SliverToBoxAdapter(
        child: _SessionSummaryStrip(
          total: state.sessionTotal,
          download: state.sessionDownload,
          upload: state.sessionUpload,
          connections: state.sessionConnections,
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 12),
          child: _DimensionChips(
            selected: _dimension,
            onChanged: (dimension) => setState(() => _dimension = dimension),
          ),
        ),
      ),
      if (!isConnection && aggregates.isEmpty ||
          isConnection && connections.isEmpty)
        SliverToBoxAdapter(child: _EmptyBlock(label: appLocalizations.noData))
      else if (!isConnection)
        SliverList.separated(
          itemCount: aggregates.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final entry = aggregates[index];
            final title = entry.key.isEmpty
                ? appLocalizations.unknown
                : entry.key;
            final ratio = state.sessionTotal > 0
                ? entry.total / state.sessionTotal
                : 0.0;
            return _AggregateRow(
              rank: index + 1,
              title: title,
              upload: entry.upload,
              download: entry.download,
              connections: entry.connections,
              barFraction: entry.total / maxAggregateTotal,
              sharePercent: ratio,
              onCopy: entry.key.isEmpty ? null : () => _copyText(entry.key),
            );
          },
        )
      else
        SliverList.separated(
          itemCount: connections.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final info = connections[index];
            final total = info.upload + info.download;
            final ratio = state.sessionTotal > 0
                ? total / state.sessionTotal
                : 0.0;
            return _ConnectionTrafficRow(
              rank: index + 1,
              info: info,
              barFraction: total / maxConnectionTotal,
              sharePercent: ratio,
              onTap: () => showTrackerInfoDetail(context, info, info.title),
            );
          },
        ),
    ];
  }

  List<Widget> _buildDailySlivers(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final series = _dailySeries;
    if (series == null) {
      return const [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: Center(child: ActivityIndicator(size: 24)),
          ),
        ),
      ];
    }
    final selected =
        series.isNotEmpty &&
            _selectedDayIndex >= 0 &&
            _selectedDayIndex < series.length
        ? series[_selectedDayIndex]
        : null;
    final rangeTotal = series.fold<int>(0, (sum, item) => sum + item.total);
    final hosts = _selectedDayHosts;
    final maxHostTotal = (hosts == null || hosts.isEmpty)
        ? 1
        : math.max(1, hosts.first.total);

    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: SegmentedControl<int>(
            segments: [
              for (final days in _dailyRangeOptions)
                (days, appLocalizations.trafficDaysRange(days)),
            ],
            value: _days,
            onChanged: _selectDays,
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: _DailyChartCard(
          series: series,
          selectedIndex: _selectedDayIndex,
          rangeTotal: rangeTotal,
          onSelect: _selectDay,
        ),
      ),
      if (selected != null) ...[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    appLocalizations.dailyTopHosts(selected.day),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.footnote
                        .of(context, emphasized: true)
                        .copyWith(color: context.colorScheme.onSurfaceVariant),
                  ),
                ),
                Text(
                  dashboardTraffic(selected.total),
                  maxLines: 1,
                  style: AppTextStyle.footnote
                      .of(context, emphasized: true)
                      .toTabular
                      .copyWith(color: context.colorScheme.onSurface),
                ),
              ],
            ),
          ),
        ),
        if (hosts == null)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(child: ActivityIndicator(size: 20)),
            ),
          )
        else if (hosts.isEmpty)
          SliverToBoxAdapter(child: _EmptyBlock(label: appLocalizations.noData))
        else
          SliverList.separated(
            itemCount: hosts.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final entry = hosts[index];
              final ratio = selected.total > 0
                  ? entry.total / selected.total
                  : 0.0;
              return _AggregateRow(
                rank: index + 1,
                title: entry.key,
                upload: entry.upload,
                download: entry.download,
                connections: entry.connections,
                barFraction: entry.total / maxHostTotal,
                sharePercent: ratio,
                onCopy: () => _copyText(entry.key),
              );
            },
          ),
      ],
    ];
  }
}

class _SessionSummaryStrip extends StatelessWidget {
  const _SessionSummaryStrip({
    required this.total,
    required this.download,
    required this.upload,
    required this.connections,
  });

  final int total;
  final int download;
  final int upload;
  final int connections;

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    return Row(
      spacing: 8,
      children: [
        Expanded(
          child: _SummaryTile(
            label: appLocalizations.total,
            value: dashboardTraffic(total),
          ),
        ),
        Expanded(
          child: _SummaryTile(
            label: appLocalizations.download,
            value: dashboardTraffic(download),
            accent: context.colorScheme.primary,
          ),
        ),
        Expanded(
          child: _SummaryTile(
            label: appLocalizations.upload,
            value: dashboardTraffic(upload),
            subtitle: appLocalizations.trafficConnectionsCount(
              dashboardCount(connections),
            ),
          ),
        ),
      ],
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({
    required this.label,
    required this.value,
    this.subtitle,
    this.accent,
  });

  final String label;
  final String value;
  final String? subtitle;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: ShapeDecoration(
        color: context.raisedSurfaceLevel.colorOf(colorScheme),
        shape: AppShape.all(AppCorner.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 2,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.caption1
                .of(context)
                .copyWith(color: colorScheme.onSurfaceVariant),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              value,
              maxLines: 1,
              style: AppTextStyle.headline
                  .of(context, emphasized: true)
                  .toTabular
                  .copyWith(color: accent ?? colorScheme.onSurface),
            ),
          ),
          if (subtitle case final text?)
            Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.caption2
                  .of(context)
                  .toTabular
                  .copyWith(color: colorScheme.onSurfaceVariant),
            ),
        ],
      ),
    );
  }
}

class _DimensionChips extends StatelessWidget {
  const _DimensionChips({required this.selected, required this.onChanged});

  final TrafficStatsDimension selected;
  final ValueChanged<TrafficStatsDimension> onChanged;

  String _labelOf(BuildContext context, TrafficStatsDimension dimension) {
    final l10n = context.appLocalizations;
    return switch (dimension) {
      TrafficStatsDimension.host => l10n.host,
      TrafficStatsDimension.process => l10n.process,
      TrafficStatsDimension.proxy => l10n.trafficOutbound,
      TrafficStatsDimension.rule => l10n.rule,
      TrafficStatsDimension.connection => l10n.connections,
    };
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final unselectedFill = context.raisedSurfaceLevel.colorOf(colorScheme);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        spacing: 8,
        children: [
          for (final dimension in TrafficStatsDimension.values)
            PressSurface(
              fill: dimension == selected
                  ? colorScheme.primary
                  : unselectedFill,
              shape: AppShape.full,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              onPressed: () => onChanged(dimension),
              child: Text(
                _labelOf(context, dimension),
                maxLines: 1,
                style: AppTextStyle.footnote
                    .of(context, emphasized: dimension == selected)
                    .copyWith(
                      color: dimension == selected
                          ? colorScheme.onPrimary
                          : colorScheme.onSurfaceVariant,
                    ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AggregateRow extends StatelessWidget {
  const _AggregateRow({
    required this.rank,
    required this.title,
    required this.upload,
    required this.download,
    required this.connections,
    required this.barFraction,
    required this.sharePercent,
    this.onCopy,
  });

  final int rank;
  final String title;
  final int upload;
  final int download;
  final int connections;
  final double barFraction;
  final double sharePercent;
  final VoidCallback? onCopy;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final appLocalizations = context.appLocalizations;
    final total = upload + download;
    final shareText = '${(sharePercent * 100).toStringAsFixed(1)}%';
    final subtitle =
        '↓ ${dashboardTraffic(download)} · ↑ ${dashboardTraffic(upload)}'
        '${connections > 0 ? ' · ${appLocalizations.trafficConnectionsCount(dashboardCount(connections))}' : ''}';
    final card = PressSurface(
      fill: context.raisedSurfaceLevel.colorOf(colorScheme),
      shape: AppShape.all(AppCorner.lg),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      onPressed: onCopy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Row(
            spacing: 8,
            children: [
              Text(
                '#$rank',
                style: AppTextStyle.caption1
                    .of(context, emphasized: true)
                    .toTabular
                    .copyWith(color: colorScheme.onSurfaceVariant),
              ),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.subheadline
                      .of(context, emphasized: true)
                      .copyWith(color: colorScheme.onSurface),
                ),
              ),
              Text(
                dashboardTraffic(total),
                maxLines: 1,
                style: AppTextStyle.subheadline
                    .of(context, emphasized: true)
                    .toTabular
                    .copyWith(color: colorScheme.onSurface),
              ),
            ],
          ),
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.caption1
                      .of(context)
                      .toTabular
                      .copyWith(color: colorScheme.onSurfaceVariant),
                ),
              ),
              Text(
                shareText,
                maxLines: 1,
                style: AppTextStyle.caption1
                    .of(context)
                    .toTabular
                    .copyWith(color: colorScheme.onSurfaceVariant),
              ),
            ],
          ),
          _ProportionBar(fraction: barFraction),
        ],
      ),
    );
    final copy = onCopy;
    if (copy == null) {
      return card;
    }
    return ContextMenuRegion(
      menuItems: [
        PopupMenuItem(
          glyph: AppGlyphs.copy,
          label: appLocalizations.copy,
          onPressed: copy,
        ),
      ],
      child: card,
    );
  }
}

class _ConnectionTrafficRow extends StatelessWidget {
  const _ConnectionTrafficRow({
    required this.rank,
    required this.info,
    required this.barFraction,
    required this.sharePercent,
    required this.onTap,
  });

  final int rank;
  final TrackerInfo info;
  final double barFraction;
  final double sharePercent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final total = info.upload + info.download;
    final shareText = '${(sharePercent * 100).toStringAsFixed(1)}%';
    final parts = [
      if (info.metadata.process.isNotEmpty) info.metadata.process,
      if (info.chains.isNotEmpty) info.chains.first,
      if (info.ruleText.isNotEmpty) info.ruleText,
    ];
    final metaLine = parts.join(' · ');
    final trafficLine =
        '↓ ${dashboardTraffic(info.download)} · ↑ ${dashboardTraffic(info.upload)}';
    return ContextMenuRegion(
      menuItems: trackerInfoMenuItems(context, info),
      child: PressSurface(
        fill: context.raisedSurfaceLevel.colorOf(colorScheme),
        shape: AppShape.all(AppCorner.lg),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        onPressed: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 5,
          children: [
            Row(
              spacing: 8,
              children: [
                Text(
                  '#$rank',
                  style: AppTextStyle.caption1
                      .of(context, emphasized: true)
                      .toTabular
                      .copyWith(color: colorScheme.onSurfaceVariant),
                ),
                Expanded(
                  child: Text(
                    info.title.isEmpty
                        ? context.appLocalizations.unknown
                        : info.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.subheadline
                        .of(context, emphasized: true)
                        .copyWith(color: colorScheme.onSurface),
                  ),
                ),
                Text(
                  dashboardTraffic(total),
                  maxLines: 1,
                  style: AppTextStyle.subheadline
                      .of(context, emphasized: true)
                      .toTabular
                      .copyWith(color: colorScheme.onSurface),
                ),
              ],
            ),
            if (metaLine.isNotEmpty)
              Text(
                metaLine,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.caption1
                    .of(context)
                    .copyWith(color: colorScheme.onSurfaceVariant),
              ),
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Text(
                    trafficLine,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.caption1
                        .of(context)
                        .toTabular
                        .copyWith(color: colorScheme.onSurfaceVariant),
                  ),
                ),
                Text(
                  shareText,
                  maxLines: 1,
                  style: AppTextStyle.caption1
                      .of(context)
                      .toTabular
                      .copyWith(color: colorScheme.onSurfaceVariant),
                ),
              ],
            ),
            _ProportionBar(fraction: barFraction),
          ],
        ),
      ),
    );
  }
}

class _ProportionBar extends StatelessWidget {
  const _ProportionBar({required this.fraction});

  final double fraction;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final clamped = fraction.clamp(0.0, 1.0);
    return Container(
      height: 5,
      clipBehavior: Clip.antiAlias,
      decoration: ShapeDecoration(
        color: colorScheme.surfaceContainerHighest,
        shape: AppShape.full,
      ),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: FractionallySizedBox(
          widthFactor: clamped > 0 ? math.max(0.02, clamped) : 0,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: colorScheme.primary,
              shape: AppShape.full,
            ),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}

class _DailyChartCard extends StatelessWidget {
  const _DailyChartCard({
    required this.series,
    required this.selectedIndex,
    required this.rangeTotal,
    required this.onSelect,
  });

  final List<DailyTrafficPoint> series;
  final int selectedIndex;
  final int rangeTotal;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final dashboardColors = DashboardColors.of(context);
    final appLocalizations = context.appLocalizations;
    final selected =
        series.isNotEmpty && selectedIndex >= 0 && selectedIndex < series.length
        ? series[selectedIndex]
        : null;
    final downloadColor = colorScheme.primary;
    final uploadColor = dashboardColors.ok;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: ShapeDecoration(
        color: context.raisedSurfaceLevel.colorOf(colorScheme),
        shape: AppShape.all(AppCorner.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(
                      selected?.day ?? '',
                      style: AppTextStyle.caption1
                          .of(context, emphasized: true)
                          .toTabular
                          .copyWith(color: colorScheme.onSurfaceVariant),
                    ),
                    Text(
                      dashboardTraffic(selected?.total ?? 0),
                      style: AppTextStyle.title2
                          .of(context, emphasized: true)
                          .toTabular
                          .copyWith(color: colorScheme.onSurface),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: 2,
                children: [
                  Text(
                    appLocalizations.trafficTotal(dashboardTraffic(rangeTotal)),
                    style: AppTextStyle.caption1
                        .of(context)
                        .toTabular
                        .copyWith(color: colorScheme.onSurfaceVariant),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 10,
                    children: [
                      _LegendItem(
                        color: downloadColor,
                        text: '↓ ${dashboardTraffic(selected?.download ?? 0)}',
                      ),
                      _LegendItem(
                        color: uploadColor,
                        text: '↑ ${dashboardTraffic(selected?.upload ?? 0)}',
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          SizedBox(
            height: 180,
            child: RepaintBoundary(
              child: _DailyLineChart(
                key: const ValueKey('daily_traffic_chart'),
                series: series,
                selectedIndex: selectedIndex,
                downloadColor: downloadColor,
                uploadColor: uploadColor,
                onSelect: onSelect,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.color, required this.text});

  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        DecoratedBox(
          decoration: ShapeDecoration(color: color, shape: AppShape.circle),
          child: const SizedBox.square(dimension: 7),
        ),
        Text(
          text,
          style: AppTextStyle.caption1
              .of(context)
              .toTabular
              .copyWith(color: context.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _DailyLineChart extends StatelessWidget {
  const _DailyLineChart({
    super.key,
    required this.series,
    required this.selectedIndex,
    required this.downloadColor,
    required this.uploadColor,
    required this.onSelect,
  });

  final List<DailyTrafficPoint> series;
  final int selectedIndex;
  final Color downloadColor;
  final Color uploadColor;
  final ValueChanged<int> onSelect;

  static const _leftInset = 48.0;
  static const _rightInset = 10.0;
  static const _topInset = 10.0;
  static const _bottomInset = 24.0;

  void _handlePointer(Offset localPosition, double width) {
    if (series.isEmpty) {
      return;
    }
    final plotWidth = math.max(1.0, width - _leftInset - _rightInset);
    final t = ((localPosition.dx - _leftInset) / plotWidth).clamp(0.0, 1.0);
    final index = series.length == 1 ? 0 : (t * (series.length - 1)).round();
    onSelect(index);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final labelStyle = AppTextStyle.caption2
        .of(context)
        .toTabular
        .copyWith(color: colorScheme.onSurfaceVariant);
    return LayoutBuilder(
      builder: (context, constraints) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (details) =>
            _handlePointer(details.localPosition, constraints.maxWidth),
        onHorizontalDragUpdate: (details) =>
            _handlePointer(details.localPosition, constraints.maxWidth),
        child: CustomPaint(
          size: Size(constraints.maxWidth, constraints.maxHeight),
          painter: _DailyLineChartPainter(
            series: series,
            selectedIndex: selectedIndex,
            downloadColor: downloadColor,
            uploadColor: uploadColor,
            gridColor: colorScheme.outlineVariant.withValues(alpha: 0.4),
            guideColor: colorScheme.outline.withValues(alpha: 0.55),
            dotSurfaceColor: context.raisedSurfaceLevel.colorOf(colorScheme),
            labelStyle: labelStyle,
            leftInset: _leftInset,
            rightInset: _rightInset,
            topInset: _topInset,
            bottomInset: _bottomInset,
          ),
        ),
      ),
    );
  }
}

class _DailyLineChartPainter extends CustomPainter {
  const _DailyLineChartPainter({
    required this.series,
    required this.selectedIndex,
    required this.downloadColor,
    required this.uploadColor,
    required this.gridColor,
    required this.guideColor,
    required this.dotSurfaceColor,
    required this.labelStyle,
    required this.leftInset,
    required this.rightInset,
    required this.topInset,
    required this.bottomInset,
  });

  final List<DailyTrafficPoint> series;
  final int selectedIndex;
  final Color downloadColor;
  final Color uploadColor;
  final Color gridColor;
  final Color guideColor;
  final Color dotSurfaceColor;
  final TextStyle labelStyle;
  final double leftInset;
  final double rightInset;
  final double topInset;
  final double bottomInset;

  @override
  void paint(Canvas canvas, Size size) {
    final plotLeft = leftInset;
    final plotRight = math.max(plotLeft + 1, size.width - rightInset);
    final plotTop = topInset;
    final plotBottom = math.max(plotTop + 1, size.height - bottomInset);
    final plotWidth = plotRight - plotLeft;
    final plotHeight = plotBottom - plotTop;

    var maxValue = 1024.0;
    for (final point in series) {
      final peak = math.max(point.download, point.upload).toDouble();
      if (peak > maxValue) {
        maxValue = peak;
      }
    }

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (final ratio in const [0.0, 0.5, 1.0]) {
      final y = plotBottom - plotHeight * ratio;
      canvas.drawLine(Offset(plotLeft, y), Offset(plotRight, y), gridPaint);
      final value = (maxValue * ratio).round();
      final text = ratio == 0 ? '0' : dashboardTraffic(value);
      _paintText(
        canvas,
        text,
        Offset(plotLeft - 6, y),
        alignRight: true,
        centerVertically: true,
      );
    }

    if (series.isEmpty) {
      return;
    }

    double xOf(int index) => series.length == 1
        ? plotLeft + plotWidth / 2
        : plotLeft + plotWidth * index / (series.length - 1);

    double yOf(int bytes) =>
        plotBottom - (bytes / maxValue).clamp(0.0, 1.0) * plotHeight;

    final downloadOffsets = [
      for (final (i, point) in series.indexed)
        Offset(xOf(i), yOf(point.download)),
    ];
    final uploadOffsets = [
      for (final (i, point) in series.indexed)
        Offset(xOf(i), yOf(point.upload)),
    ];

    final downloadPath = _buildPath(downloadOffsets);
    final fillPath = Path.from(downloadPath)
      ..lineTo(downloadOffsets.last.dx, plotBottom)
      ..lineTo(downloadOffsets.first.dx, plotBottom)
      ..close();
    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            downloadColor.withValues(alpha: 0.22),
            downloadColor.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromLTRB(plotLeft, plotTop, plotRight, plotBottom)),
    );

    final linePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      _buildPath(uploadOffsets),
      linePaint
        ..color = uploadColor
        ..strokeWidth = 1.8,
    );
    canvas.drawPath(
      downloadPath,
      linePaint
        ..color = downloadColor
        ..strokeWidth = 2.2,
    );

    if (selectedIndex >= 0 && selectedIndex < series.length) {
      final sx = xOf(selectedIndex);
      canvas.drawLine(
        Offset(sx, plotTop),
        Offset(sx, plotBottom),
        Paint()
          ..color = guideColor
          ..strokeWidth = 1,
      );
      _paintDot(canvas, uploadOffsets[selectedIndex], uploadColor);
      _paintDot(canvas, downloadOffsets[selectedIndex], downloadColor);
    }

    final labelIndices = _xLabelIndices(series.length);
    for (final index in labelIndices) {
      final date = series[index].date;
      final label = '${date.month}/${date.day}';
      _paintText(
        canvas,
        label,
        Offset(xOf(index), plotBottom + 6),
        centerHorizontally: index > 0 && index < series.length - 1,
        alignRight: index == series.length - 1 && series.length > 1,
      );
    }
  }

  Path _buildPath(List<Offset> points) {
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    if (points.length == 1) {
      return path;
    }
    for (var i = 0; i < points.length - 1; i++) {
      final p0 = points[i];
      final p1 = points[i + 1];
      final midX = (p0.dx + p1.dx) / 2;
      path.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }
    return path;
  }

  void _paintDot(Canvas canvas, Offset center, Color color) {
    canvas.drawCircle(center, 5, Paint()..color = dotSurfaceColor);
    canvas.drawCircle(center, 3.5, Paint()..color = color);
  }

  List<int> _xLabelIndices(int count) {
    if (count <= 1) {
      return const [0];
    }
    if (count <= 7) {
      return [for (var i = 0; i < count; i++) i];
    }
    const ticks = 5;
    return [
      for (var i = 0; i < ticks; i++) ((count - 1) * i / (ticks - 1)).round(),
    ];
  }

  void _paintText(
    Canvas canvas,
    String text,
    Offset anchor, {
    bool alignRight = false,
    bool centerHorizontally = false,
    bool centerVertically = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: labelStyle),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    var dx = anchor.dx;
    if (alignRight) {
      dx -= painter.width;
    } else if (centerHorizontally) {
      dx -= painter.width / 2;
    }
    var dy = anchor.dy;
    if (centerVertically) {
      dy -= painter.height / 2;
    }
    painter.paint(canvas, Offset(dx, dy));
  }

  @override
  bool shouldRepaint(_DailyLineChartPainter oldDelegate) =>
      oldDelegate.series != series ||
      oldDelegate.selectedIndex != selectedIndex ||
      oldDelegate.downloadColor != downloadColor ||
      oldDelegate.uploadColor != uploadColor ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.labelStyle != labelStyle;
}

class _EmptyBlock extends StatelessWidget {
  const _EmptyBlock({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
      decoration: ShapeDecoration(
        color: context.raisedSurfaceLevel.colorOf(colorScheme),
        shape: AppShape.all(AppCorner.lg),
      ),
      child: Center(
        child: Text(
          label,
          style: AppTextStyle.subheadline
              .of(context)
              .copyWith(color: colorScheme.onSurfaceVariant),
        ),
      ),
    );
  }
}
