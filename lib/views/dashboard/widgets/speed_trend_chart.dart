import 'dart:math' as math;

import 'package:fl_clash/providers/speed_history.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

const speedUnitKb = 'KB/s';

int roundSpeedKb(num bytesPerSec) =>
    bytesPerSec <= 0 ? 0 : (bytesPerSec / 1024).round();

String formatSpeedKbValue(num bytesPerSec) =>
    roundSpeedKb(bytesPerSec).toString();

String formatSpeedKb(num bytesPerSec) =>
    '${formatSpeedKbValue(bytesPerSec)} $speedUnitKb';

/// Interactive speed trend chart aligned to natural clock boundaries.
///
/// Renders solid segments for completed slots, breaks across blank/offline
/// gaps, uses a dashed tail for the in-progress current slot, and supports
/// hover/touch inspection plus horizontal panning across the 24-hour history.
class SpeedTrendChart extends StatefulWidget {
  const SpeedTrendChart({
    super.key,
    required this.points,
    required this.granularity,
    required this.color,
    required this.panOffset,
    required this.maxPanOffset,
    required this.onPanBy,
    required this.onResetPan,
  });

  final List<SpeedTrendPoint> points;
  final SpeedGranularity granularity;
  final Color color;
  final int panOffset;
  final int maxPanOffset;
  final void Function(int deltaSlots) onPanBy;
  final VoidCallback onResetPan;

  @override
  State<SpeedTrendChart> createState() => _SpeedTrendChartState();
}

class _SpeedTrendChartState extends State<SpeedTrendChart> {
  int? _hoverIndex;
  double _dragCarryPx = 0;

  bool get _canPan => !widget.granularity.isRealtime && widget.maxPanOffset > 0;

  void _updateHover(double dx, double width) {
    final count = widget.points.length;
    if (count == 0 || width <= 0) {
      return;
    }
    final index = _xToIndex(dx, width, count);
    if (_hoverIndex != index) {
      setState(() => _hoverIndex = index);
    }
  }

  void _clearHover() {
    if (_hoverIndex != null) {
      setState(() => _hoverIndex = null);
    }
  }

  void _handleDragUpdate(DragUpdateDetails details, double width) {
    if (!_canPan) {
      _updateHover(details.localPosition.dx, width);
      return;
    }
    final count = widget.points.length;
    if (count < 2 || width <= 0) {
      return;
    }
    final slotPitch = width / (count - 1);
    _dragCarryPx += details.delta.dx;
    final slotDelta = (_dragCarryPx / slotPitch).truncate();
    if (slotDelta != 0) {
      _dragCarryPx -= slotDelta * slotPitch;
      widget.onPanBy(slotDelta);
    }
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (!_canPan || event is! PointerScrollEvent) {
      return;
    }
    final primary = event.scrollDelta.dx.abs() > event.scrollDelta.dy.abs()
        ? event.scrollDelta.dx
        : event.scrollDelta.dy;
    if (primary == 0) {
      return;
    }
    final step = math.max(1, widget.points.length ~/ 12);
    // Scrolling up / left moves backward in time; down / right moves toward now.
    widget.onPanBy(primary < 0 ? step : -step);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final cardColor = DashboardColors.of(context).card;
    final points = widget.points;
    final axisStyle = AppTextStyle.caption2
        .of(context)
        .toTabular
        .copyWith(color: colorScheme.onSurfaceVariant.withValues(alpha: 0.72));
    final textScaler = MediaQuery.textScalerOf(context);
    final axisHeight = math.max(
      14.0,
      AppTextStyle.caption2.leading * textScaler.scale(1),
    );
    final niceMaxKb = _computeNiceCeilingKb(points);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        final hoverIndex = _hoverIndex != null && _hoverIndex! < points.length
            ? _hoverIndex
            : null;
        final hoveredPoint = hoverIndex == null ? null : points[hoverIndex];
        final hoveredX = hoverIndex == null
            ? 0.0
            : _indexToX(hoverIndex, width, points.length);

        return Listener(
          onPointerSignal: _handlePointerSignal,
          child: MouseRegion(
            cursor: _canPan
                ? SystemMouseCursors.grab
                : SystemMouseCursors.precise,
            onHover: (event) => _updateHover(event.localPosition.dx, width),
            onExit: (_) => _clearHover(),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (details) =>
                  _updateHover(details.localPosition.dx, width),
              onHorizontalDragStart: (_) => _dragCarryPx = 0,
              onHorizontalDragUpdate: (details) =>
                  _handleDragUpdate(details, width),
              onHorizontalDragEnd: (_) => _dragCarryPx = 0,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: _SpeedTrendPainter(
                          points: points,
                          granularity: widget.granularity,
                          color: widget.color,
                          cardColor: cardColor,
                          gridColor: colorScheme.outlineVariant.withValues(
                            alpha: 0.3,
                          ),
                          axisStyle: axisStyle,
                          axisHeight: axisHeight,
                          textScaler: textScaler,
                          niceMaxKb: niceMaxKb,
                          hoverIndex: hoverIndex,
                        ),
                      ),
                    ),
                  ),
                  if (widget.panOffset > 0)
                    Positioned(
                      top: 0,
                      right: 0,
                      child: _BackToLatestPill(onTap: widget.onResetPan),
                    ),
                  if (hoveredPoint != null && height >= 48)
                    _HoverTooltip(
                      point: hoveredPoint,
                      pointIndex: hoverIndex!,
                      totalPoints: points.length,
                      granularity: widget.granularity,
                      anchorX: hoveredX,
                      chartWidth: width,
                      plotHeight: math.max(0, height - axisHeight),
                      accentColor: widget.color,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BackToLatestPill extends StatelessWidget {
  const _BackToLatestPill({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return PressRegion(
      shape: AppShape.full,
      overlay: PressRegion.hoverOverlay,
      onTap: onTap,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: colorScheme.primary.withValues(alpha: 0.12),
          shape: AppShape.full,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          child: Text(
            '回到最新',
            maxLines: 1,
            style: AppTextStyle.caption2
                .of(context, emphasized: true)
                .copyWith(color: colorScheme.primary),
          ),
        ),
      ),
    );
  }
}

class _HoverTooltip extends StatelessWidget {
  const _HoverTooltip({
    required this.point,
    required this.pointIndex,
    required this.totalPoints,
    required this.granularity,
    required this.anchorX,
    required this.chartWidth,
    required this.plotHeight,
    required this.accentColor,
  });

  final SpeedTrendPoint point;
  final int pointIndex;
  final int totalPoints;
  final SpeedGranularity granularity;
  final double anchorX;
  final double chartWidth;
  final double plotHeight;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final showOnLeft = anchorX > chartWidth * 0.55;
    final headerText = _formatSlotRange(
      point,
      granularity: granularity,
      secondsAgo: totalPoints - 1 - pointIndex,
    );
    final metricsText = !point.hasData
        ? '无记录'
        : granularity.isRealtime
        ? formatSpeedKb(point.avgBytesPerSec!)
        : '均值 ${formatSpeedKb(point.avgBytesPerSec!)} · 峰值 ${formatSpeedKb(point.peakBytesPerSec)} · ${dashboardTraffic(point.volumeBytes)}';

    final tooltip = IgnorePointer(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: math.max(120, chartWidth - 16)),
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: DashboardColors.of(context).card.withValues(alpha: 0.96),
            shape: AppShape.sm.copyWith(
              side: BorderSide(
                color: colorScheme.outlineVariant.withValues(alpha: 0.4),
              ),
            ),
            shadows: DashboardShadows.e1(context),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 5,
                  children: [
                    DecoratedBox(
                      decoration: ShapeDecoration(
                        color: point.hasData
                            ? accentColor
                            : colorScheme.outlineVariant,
                        shape: AppShape.full,
                      ),
                      child: const SizedBox.square(dimension: 6),
                    ),
                    Flexible(
                      child: Text(
                        headerText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.caption2
                            .of(context, emphasized: true)
                            .toTabular
                            .copyWith(color: colorScheme.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 1),
                Text(
                  metricsText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.caption2
                      .of(context, emphasized: true)
                      .toTabular
                      .copyWith(color: colorScheme.onSurface),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final top = math.max(0.0, (plotHeight - 36) / 2);
    return Positioned(
      top: top,
      left: showOnLeft ? null : math.min(anchorX + 10, chartWidth - 130),
      right: showOnLeft
          ? math.min(chartWidth - anchorX + 10, chartWidth - 130)
          : null,
      child: tooltip,
    );
  }
}

class _SpeedTrendPainter extends CustomPainter {
  const _SpeedTrendPainter({
    required this.points,
    required this.granularity,
    required this.color,
    required this.cardColor,
    required this.gridColor,
    required this.axisStyle,
    required this.axisHeight,
    required this.textScaler,
    required this.niceMaxKb,
    required this.hoverIndex,
  });

  final List<SpeedTrendPoint> points;
  final SpeedGranularity granularity;
  final Color color;
  final Color cardColor;
  final Color gridColor;
  final TextStyle axisStyle;
  final double axisHeight;
  final TextScaler textScaler;
  final int niceMaxKb;
  final int? hoverIndex;

  static const _topInset = 6.0;
  static const _horizontalInset = 2.0;

  @override
  void paint(Canvas canvas, Size size) {
    const plotTop = _topInset;
    final plotBottom = math.max(plotTop + 1, size.height - axisHeight - 2);
    final plotHeight = plotBottom - plotTop;
    final plotWidth = math.max(1.0, size.width - _horizontalInset * 2);
    final maxBytesPerSec = niceMaxKb * 1024.0;

    // Subtle horizontal reference gridlines (max, mid, zero).
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.75;
    final midY = plotTop + plotHeight / 2;
    canvas.drawLine(
      const Offset(_horizontalInset, plotTop),
      Offset(size.width - _horizontalInset, plotTop),
      gridPaint,
    );
    canvas.drawLine(
      Offset(_horizontalInset, midY),
      Offset(size.width - _horizontalInset, midY),
      gridPaint,
    );
    canvas.drawLine(
      Offset(_horizontalInset, plotBottom),
      Offset(size.width - _horizontalInset, plotBottom),
      gridPaint,
    );

    // Compact Y-axis scale hints tucked unobtrusively at top-left / mid-left.
    _paintAxisText(
      canvas,
      '$niceMaxKb $speedUnitKb',
      const Offset(_horizontalInset + 2, plotTop + 1),
    );
    if (plotHeight >= 46) {
      _paintAxisText(
        canvas,
        '${niceMaxKb ~/ 2}',
        Offset(_horizontalInset + 2, midY + 1),
      );
    }

    if (points.isEmpty) {
      return;
    }

    Offset pointOffset(int index) {
      final x = _horizontalInset + _indexToX(index, plotWidth, points.length);
      final value = (points[index].avgBytesPerSec ?? 0).clamp(
        0.0,
        maxBytesPerSec,
      );
      final ratio = value / maxBytesPerSec;
      final y = plotBottom - ratio * plotHeight;
      return Offset(x, y);
    }

    // Group contiguous indices that have data so blank periods leave clean gaps.
    final runs = <List<int>>[];
    List<int>? activeRun;
    for (var i = 0; i < points.length; i++) {
      if (points[i].hasData) {
        activeRun ??= <int>[];
        activeRun.add(i);
      } else if (activeRun != null) {
        runs.add(activeRun);
        activeRun = null;
      }
    }
    if (activeRun != null) {
      runs.add(activeRun);
    }

    final linePaint = Paint()
      ..color = color
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final fillShader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [color.withValues(alpha: 0.2), color.withValues(alpha: 0.0)],
    ).createShader(Rect.fromLTRB(0, plotTop, size.width, plotBottom));
    final fillPaint = Paint()
      ..shader = fillShader
      ..style = PaintingStyle.fill;

    for (final run in runs) {
      if (run.length == 1) {
        final idx = run.first;
        final pos = pointOffset(idx);
        canvas.drawCircle(
          pos,
          5.5,
          Paint()..color = color.withValues(alpha: 0.2),
        );
        canvas.drawCircle(pos, 2.8, Paint()..color = color);
        continue;
      }

      final hasInProgressTail = points[run.last].isInProgress;
      final solidEnd = hasInProgressTail ? run.length - 1 : run.length;

      if (solidEnd >= 2) {
        final linePath = Path();
        final fillPath = Path();
        final firstPos = pointOffset(run.first);
        linePath.moveTo(firstPos.dx, firstPos.dy);
        fillPath.moveTo(firstPos.dx, plotBottom);
        fillPath.lineTo(firstPos.dx, firstPos.dy);
        for (var i = 1; i < solidEnd; i++) {
          final pos = pointOffset(run[i]);
          linePath.lineTo(pos.dx, pos.dy);
          fillPath.lineTo(pos.dx, pos.dy);
        }
        final lastSolidPos = pointOffset(run[solidEnd - 1]);
        fillPath.lineTo(lastSolidPos.dx, plotBottom);
        fillPath.close();

        canvas.drawPath(fillPath, fillPaint);
        canvas.drawPath(linePath, linePaint);
      } else if (solidEnd == 1 && !hasInProgressTail) {
        final pos = pointOffset(run.first);
        canvas.drawCircle(pos, 2.6, Paint()..color = color);
      }

      if (hasInProgressTail && run.length >= 2) {
        final from = pointOffset(run[run.length - 2]);
        final to = pointOffset(run.last);
        final tailFill = Path()
          ..moveTo(from.dx, plotBottom)
          ..lineTo(from.dx, from.dy)
          ..lineTo(to.dx, to.dy)
          ..lineTo(to.dx, plotBottom)
          ..close();
        canvas.drawPath(
          tailFill,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                color.withValues(alpha: 0.1),
                color.withValues(alpha: 0.0),
              ],
            ).createShader(Rect.fromLTRB(0, plotTop, size.width, plotBottom)),
        );
        _drawDashedLine(canvas, from, to, linePaint);
        canvas.drawCircle(
          to,
          5.0,
          Paint()..color = color.withValues(alpha: 0.22),
        );
        canvas.drawCircle(to, 2.5, Paint()..color = color);
      }
    }

    // Hover cursor & active dot.
    final hIdx = hoverIndex;
    if (hIdx != null && hIdx < points.length) {
      final hx = _horizontalInset + _indexToX(hIdx, plotWidth, points.length);
      canvas.drawLine(
        Offset(hx, plotTop),
        Offset(hx, plotBottom),
        Paint()
          ..color = color.withValues(alpha: 0.45)
          ..strokeWidth = 1.0,
      );
      if (points[hIdx].hasData) {
        final pos = pointOffset(hIdx);
        canvas.drawCircle(pos, 5.0, Paint()..color = cardColor);
        canvas.drawCircle(pos, 3.2, Paint()..color = color);
      }
    }

    // Bottom X-axis natural time labels.
    _paintXAxisLabels(canvas, size, plotBottom + 2, plotWidth);
  }

  void _paintXAxisLabels(
    Canvas canvas,
    Size size,
    double topY,
    double plotWidth,
  ) {
    final count = points.length;
    if (count < 2) {
      return;
    }
    final tickCount = (plotWidth / 76).floor().clamp(3, 6);
    final indices = <int>{0, count - 1};
    for (var i = 1; i < tickCount - 1; i++) {
      final raw = ((count - 1) * i / (tickCount - 1)).round();
      indices.add(raw);
    }
    final sorted = indices.toList()..sort();
    var lastRight = -1000.0;
    for (var k = 0; k < sorted.length; k++) {
      final idx = sorted[k];
      final label = _formatTickLabel(
        points[idx],
        granularity: granularity,
        secondsAgo: count - 1 - idx,
      );
      final tp = _layoutText(label);
      final cx = _horizontalInset + _indexToX(idx, plotWidth, count);
      final double dx;
      if (k == 0) {
        dx = _horizontalInset;
      } else if (k == sorted.length - 1) {
        dx = math.max(
          _horizontalInset,
          size.width - _horizontalInset - tp.width,
        );
      } else {
        dx = (cx - tp.width / 2).clamp(
          _horizontalInset,
          math.max(_horizontalInset, size.width - _horizontalInset - tp.width),
        );
      }
      // Avoid overlap between adjacent labels on narrow widths.
      if (dx < lastRight + 6 && k != sorted.length - 1) {
        continue;
      }
      if (k == sorted.length - 1 && dx < lastRight + 6) {
        continue;
      }
      tp.paint(canvas, Offset(dx, topY));
      lastRight = dx + tp.width;
    }
  }

  TextPainter _layoutText(String text) => TextPainter(
    text: TextSpan(text: text, style: axisStyle),
    textDirection: TextDirection.ltr,
    textScaler: textScaler,
    maxLines: 1,
  )..layout();

  void _paintAxisText(Canvas canvas, String text, Offset offset) {
    _layoutText(text).paint(canvas, offset);
  }

  void _drawDashedLine(Canvas canvas, Offset a, Offset b, Paint paint) {
    final delta = b - a;
    final distance = delta.distance;
    if (distance <= 0.01) {
      return;
    }
    const dash = 4.0;
    const gap = 3.0;
    final dir = delta / distance;
    var walked = 0.0;
    while (walked < distance) {
      final next = math.min(distance, walked + dash);
      canvas.drawLine(a + dir * walked, a + dir * next, paint);
      walked += dash + gap;
    }
  }

  @override
  bool shouldRepaint(_SpeedTrendPainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.granularity != granularity ||
      oldDelegate.color != color ||
      oldDelegate.cardColor != cardColor ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.axisStyle != axisStyle ||
      oldDelegate.niceMaxKb != niceMaxKb ||
      oldDelegate.hoverIndex != hoverIndex;
}

int _computeNiceCeilingKb(List<SpeedTrendPoint> points) {
  var maxBytes = 0.0;
  for (final p in points) {
    final v = p.avgBytesPerSec;
    if (v != null && v > maxBytes) {
      maxBytes = v;
    }
  }
  final maxKb = maxBytes / 1024.0;
  if (maxKb <= 10) {
    return 10;
  }
  final exponent = (math.log(maxKb) / math.ln10).floor();
  final magnitude = math.pow(10, exponent).toDouble();
  final normalized = maxKb / magnitude;
  final step = switch (normalized) {
    <= 1.0 => 1.0,
    <= 2.0 => 2.0,
    <= 4.0 => 4.0,
    <= 5.0 => 5.0,
    _ => 10.0,
  };
  return (step * magnitude).round();
}

double _indexToX(int index, double width, int count) =>
    count <= 1 ? width : (index / (count - 1)) * width;

int _xToIndex(double dx, double width, int count) {
  if (count <= 1 || width <= 0) {
    return 0;
  }
  return ((dx / width) * (count - 1)).round().clamp(0, count - 1);
}

String _pad2(int value) => value.toString().padLeft(2, '0');

String _formatClockHm(DateTime local) =>
    '${_pad2(local.hour)}:${_pad2(local.minute)}';

String _formatClockHms(DateTime local) =>
    '${_pad2(local.hour)}:${_pad2(local.minute)}:${_pad2(local.second)}';

String _formatTickLabel(
  SpeedTrendPoint point, {
  required SpeedGranularity granularity,
  required int secondsAgo,
}) {
  if (granularity.isRealtime) {
    return secondsAgo <= 0 ? '现在' : '-${secondsAgo}s';
  }
  final local = DateTime.fromMillisecondsSinceEpoch(
    point.startEpochSec * 1000,
  ).toLocal();
  if (granularity == SpeedGranularity.sec30 && local.second != 0) {
    return _formatClockHms(local);
  }
  return _formatClockHm(local);
}

String _formatSlotRange(
  SpeedTrendPoint point, {
  required SpeedGranularity granularity,
  required int secondsAgo,
}) {
  if (granularity.isRealtime) {
    return secondsAgo <= 0 ? '当前' : '$secondsAgo 秒前';
  }
  final start = DateTime.fromMillisecondsSinceEpoch(
    point.startEpochSec * 1000,
  ).toLocal();
  final end = DateTime.fromMillisecondsSinceEpoch(
    point.endEpochSec * 1000,
  ).toLocal();
  final range = granularity == SpeedGranularity.sec30
      ? '${_formatClockHms(start)}–${_formatClockHms(end)}'
      : '${_formatClockHm(start)}–${_formatClockHm(end)}';
  return point.isInProgress ? '$range · 进行中' : range;
}
