import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/layout.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'card.dart';
import 'speed_trend_chart.dart';

const _minSpeedScale = 8 * 1024.0;

enum TrafficDirection {
  upload,
  download;

  num of(Traffic traffic) => this == upload ? traffic.up : traffic.down;

  Glyph get glyph => this == upload ? AppGlyphs.arrowUp : AppGlyphs.arrowDown;

  Color colorOf(BuildContext context) => this == upload
      ? DashboardColors.of(context).series2
      : context.colorScheme.primary;

  Color glyphColorOf(BuildContext context) => this == upload
      ? context.colorScheme.onSurfaceVariant
      : context.colorScheme.primary;

  String labelOf(BuildContext context) => this == upload
      ? context.appLocalizations.upload
      : context.appLocalizations.download;
}

class _Figure extends StatelessWidget {
  const _Figure({
    required this.value,
    required this.unit,
    required this.style,
    required this.unitStyle,
  });

  final String value;
  final String unit;
  final AppTextStyle style;
  final AppTextStyle unitStyle;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: value, style: DashboardText.figure(context, style)),
          TextSpan(
            text: ' $unit',
            style: DashboardText.unit(context, unitStyle),
          ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.clip,
    );
  }
}

/// The zero line is the chart's bottom: a mobile tile lets the chart bleed past
/// its edge so idle traffic, or none sampled yet, leaves no line.
class _MobileSpeedChart extends StatelessWidget {
  const _MobileSpeedChart({required this.direction, required this.traffics});

  final TrafficDirection direction;
  final FixedList<Traffic> traffics;

  @override
  Widget build(BuildContext context) {
    return LineChart(
      values: [
        for (final traffic in traffics.list) direction.of(traffic).toDouble(),
      ],
      revision: traffics.revision,
      capacity: traffics.maxLength,
      minScale: _minSpeedScale,
      baselineRatio: 1,
      color: direction.colorOf(context),
    );
  }
}

/// Wide desktop upload/download card with live integer KB/s figure, synced
/// granularity switcher (realtime / 30s / 1m / 5m), and interactive trend chart.
class SpeedCard extends ConsumerWidget {
  const SpeedCard({super.key, required this.direction});

  final TrafficDirection direction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final density = DashboardDensityScope.of(context);
    final compact = density.isCompact;
    final scale = DashboardDensityScope.scaleOf(context);
    final appLocalizations = context.appLocalizations;
    final traffics = ref.watch(trafficsProvider);
    final total = ref.watch(
      totalTrafficProvider.select((state) => direction.of(state)),
    );
    ref.watch(speedHistoryProvider);
    final granularity = ref.watch(speedChartGranularityProvider);
    final panOffset = ref.watch(speedChartPanOffsetProvider);
    final historyNotifier = ref.read(speedHistoryProvider.notifier);

    final current = direction.of(traffics.list.safeLast(const Traffic()));
    final now = DateTime.now();
    final points = granularity.isRealtime
        ? _buildRealtimePoints(traffics, direction, now)
        : historyNotifier.querySeries(
            granularity: granularity,
            isUpload: direction == TrafficDirection.upload,
            offsetSlots: panOffset,
            at: now,
          );
    final maxPanOffset = granularity.isRealtime
        ? 0
        : historyNotifier.maxPanOffsetSlots(granularity, at: now);
    final peak = _windowPeakOf(points);

    final padding = compact
        ? const EdgeInsets.fromLTRB(16, 12, 16, 8)
        : const EdgeInsets.fromLTRB(18, 14, 18, 10);

    return DashboardCard(
      padding: EdgeInsets.zero,
      semanticLabel: direction.labelOf(context),
      clipBehavior: Clip.antiAlias,
      child: ExcludeSemantics(
        excluding: system.isWindows,
        child: Padding(
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: (compact ? 24 : 26) * scale,
                child: DashboardCappedRow(
                  share: 0.56,
                  spacing: 8,
                  start: Row(
                    spacing: 8,
                    children: [
                      GlyphIcon(
                        direction.glyph,
                        size: 16,
                        color: direction.glyphColorOf(context),
                      ),
                      Text(
                        direction.labelOf(context),
                        maxLines: 1,
                        style: DashboardText.cardTitle(context),
                      ),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: _Figure(
                            value: formatSpeedKbValue(current),
                            unit: speedUnitKb,
                            style: compact
                                ? AppTextStyle.headline
                                : AppTextStyle.title3,
                            unitStyle: AppTextStyle.caption1,
                          ),
                        ),
                      ),
                    ],
                  ),
                  end: _GranularitySwitcher(
                    selected: granularity,
                    onSelected: (next) => ref
                        .read(speedChartGranularityProvider.notifier)
                        .select(next),
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: Text(
                      '${appLocalizations.trafficPeak(formatSpeedKb(peak))} · ${appLocalizations.trafficTotal(dashboardTraffic(total))}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DashboardText.label(context),
                    ),
                  ),
                  Text(
                    granularity.rangeLabel,
                    maxLines: 1,
                    style: DashboardText.label(context),
                  ),
                ],
              ),
              SizedBox(height: compact ? 4 : 6),
              Expanded(
                child: SpeedTrendChart(
                  points: points,
                  granularity: granularity,
                  color: direction.colorOf(context),
                  panOffset: panOffset,
                  maxPanOffset: maxPanOffset,
                  onPanBy: (delta) => ref
                      .read(speedChartPanOffsetProvider.notifier)
                      .panBy(delta, maxOffset: maxPanOffset),
                  onResetPan: () =>
                      ref.read(speedChartPanOffsetProvider.notifier).reset(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GranularitySwitcher extends StatelessWidget {
  const _GranularitySwitcher({
    required this.selected,
    required this.onSelected,
  });

  final SpeedGranularity selected;
  final ValueChanged<SpeedGranularity> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = DashboardColors.of(context);
    final colorScheme = context.colorScheme;
    return DecoratedBox(
      decoration: ShapeDecoration(color: colors.tone, shape: AppShape.full),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 2,
          children: [
            for (final item in SpeedGranularity.values)
              _GranularityTab(
                label: item.label,
                selected: item == selected,
                selectedFill: colors.card,
                selectedColor: colorScheme.onSurface,
                unselectedColor: colorScheme.onSurfaceVariant,
                onTap: () => onSelected(item),
              ),
          ],
        ),
      ),
    );
  }
}

class _GranularityTab extends StatelessWidget {
  const _GranularityTab({
    required this.label,
    required this.selected,
    required this.selectedFill,
    required this.selectedColor,
    required this.unselectedColor,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color selectedFill;
  final Color selectedColor;
  final Color unselectedColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FocusRing(
      shape: AppShape.full,
      standsOff: true,
      child: PressRegion(
        shape: AppShape.full,
        overlay: PressRegion.hoverOverlay,
        onTap: onTap,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: selected ? selectedFill : Colors.transparent,
            shape: AppShape.full,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: AppTextStyle.caption2
                  .of(context, emphasized: selected)
                  .copyWith(color: selected ? selectedColor : unselectedColor),
            ),
          ),
        ),
      ),
    );
  }
}

List<SpeedTrendPoint> _buildRealtimePoints(
  FixedList<Traffic> traffics,
  TrafficDirection direction,
  DateTime now,
) {
  final capacity = math.max(1, traffics.maxLength);
  final list = traffics.list;
  final nowSec = now.millisecondsSinceEpoch ~/ 1000;
  final leadingBlanks = math.max(0, capacity - list.length);
  final points = <SpeedTrendPoint>[];
  for (var i = 0; i < capacity; i++) {
    final slotStart = nowSec - (capacity - 1 - i);
    if (i < leadingBlanks) {
      points.add(
        SpeedTrendPoint(
          startEpochSec: slotStart,
          stepSeconds: 1,
          avgBytesPerSec: null,
          peakBytesPerSec: 0,
          volumeBytes: 0,
          activeSeconds: 0,
          isInProgress: false,
        ),
      );
    } else {
      final value = math.max(0, direction.of(list[i - leadingBlanks]).round());
      points.add(
        SpeedTrendPoint(
          startEpochSec: slotStart,
          stepSeconds: 1,
          avgBytesPerSec: value.toDouble(),
          peakBytesPerSec: value,
          volumeBytes: value,
          activeSeconds: 1,
          isInProgress: false,
        ),
      );
    }
  }
  return points;
}

num _windowPeakOf(List<SpeedTrendPoint> points) {
  var peak = 0;
  for (final point in points) {
    if (point.peakBytesPerSec > peak) {
      peak = point.peakBytesPerSec;
    }
  }
  return peak;
}

/// The phone's single card: both directions side by side.
class NetworkSpeedCard extends ConsumerWidget {
  const NetworkSpeedCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final traffics = ref.watch(trafficsProvider);
    final total = ref.watch(totalTrafficProvider);
    final latest = traffics.list.safeLast(const Traffic());
    return DashboardCard(
      semanticLabel: context.appLocalizations.networkSpeed,
      child: Column(
        children: [
          DashboardCardHeader(
            glyph: AppGlyphs.speed,
            title: context.appLocalizations.networkSpeed,
          ),
          const SizedBox(height: 12),
          Row(
            spacing: 10,
            children: [
              for (final direction in TrafficDirection.values)
                Expanded(
                  child: _SpeedTile(
                    direction: direction,
                    speed: direction.of(latest),
                    total: direction.of(total),
                    traffics: traffics,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Keeps one shape at every width, growing only when the text needs more. The
/// chart fills the tile under the title row, behind the figure and the total.
class _SpeedTile extends StatelessWidget {
  const _SpeedTile({
    required this.direction,
    required this.speed,
    required this.total,
    required this.traffics,
  });

  final TrafficDirection direction;
  final num speed;
  final num total;
  final FixedList<Traffic> traffics;

  static const _aspectRatio = 1.45;
  static const _padding = EdgeInsets.fromLTRB(16, 14, 16, 12);
  static const _titleGap = 4.0;
  static const _bleed = 2.0;

  @override
  Widget build(BuildContext context) {
    final color = direction.glyphColorOf(context);
    final scale = DashboardDensityScope.scaleOf(context);
    final chartTop =
        _padding.top + _titleGap + AppTextStyle.footnote.leading * scale;
    return LayoutBuilder(
      builder: (context, constraints) {
        return Container(
          constraints: BoxConstraints(
            minHeight: constraints.maxWidth / _aspectRatio,
          ),
          clipBehavior: Clip.antiAlias,
          decoration: ShapeDecoration(
            color: DashboardColors.of(context).tone,
            shape: AppShape.all(DashboardCorner.mobileBlock),
          ),
          child: Stack(
            children: [
              Positioned(
                left: -_bleed,
                right: -_bleed,
                top: chartTop,
                bottom: -_bleed,
                child: RepaintBoundary(
                  child: _MobileSpeedChart(
                    direction: direction,
                    traffics: traffics,
                  ),
                ),
              ),
              Padding(
                padding: _padding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      spacing: 4,
                      children: [
                        GlyphIcon(direction.glyph, size: 16, color: color),
                        Flexible(
                          child: Text(
                            direction.labelOf(context),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyle.footnote
                                .of(context, emphasized: true)
                                .copyWith(
                                  color: context.colorScheme.onSurfaceVariant,
                                ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: _titleGap),
                    _Figure(
                      value: formatSpeedKbValue(speed),
                      unit: speedUnitKb,
                      style: AppTextStyle.title1,
                      unitStyle: AppTextStyle.footnote,
                    ),
                    Text(
                      context.appLocalizations.trafficTotal(
                        dashboardTraffic(total),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DashboardText.label(context),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
