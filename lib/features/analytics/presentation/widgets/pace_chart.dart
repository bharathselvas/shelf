import 'package:flutter/material.dart';

import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';

/// Reading-pace sparkline over a real page series.
///
/// Takes the actual pages read per bucket and plots them, with a dashed line at
/// the mean. The series comes from [ReadingAnalyticsBuilder.paceSeries], so the
/// shape on screen is the reader's history rather than a fixed pattern.
///
/// Zero buckets are plotted as zero: gaps stay visible instead of being
/// compressed away, which would imply continuous reading.
/// Plot area height. One constant so the chart frame and the average label's
/// offset can never drift apart.
const double _chartHeight = 120;

class PaceChart extends StatelessWidget {
  /// Pages read per bucket, oldest first.
  final List<int> values;

  /// Axis label per bucket, same length as [values].
  final List<String> axisLabels;

  /// Label for the dashed mean line.
  final String averageLabel;

  const PaceChart({
    super.key,
    required this.values,
    required this.axisLabels,
    required this.averageLabel,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    if (values.isEmpty) return const SizedBox.shrink();

    final max = values.fold<int>(0, (m, v) => v > m ? v : m);
    // Normalise against the peak, so a modest month fills the frame and an
    // empty one does not draw a flat line at the top.
    final total = values.fold<int>(0, (sum, v) => sum + v);
    final average = total / values.length;
    final normalised = max == 0
        ? List<double>.filled(values.length, 0)
        : values.map((v) => v / max).toList();

    return Column(
      children: [
        SizedBox(
          height: _chartHeight,
          width: double.infinity,
          // Isolated so scrolling the page never repaints the chart.
          child: RepaintBoundary(
            child: Stack(
              children: [
                CustomPaint(
                  size: Size.infinite,
                  painter: _SparklinePainter(
                    points: normalised,
                    average: max == 0 ? 0.0 : average / max,
                    lineColor: c.chartLine,
                    guideColor: c.inkTertiary,
                  ),
                ),
                Positioned(
                  right: 0,
                  top:
                      ((1 - (max == 0 ? 0.0 : average / max)) * _chartHeight -
                              20)
                          .clamp(0.0, _chartHeight - 24),
                  child: Text(
                    averageLabel,
                    style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        _AxisRow(labels: axisLabels, colors: c),
      ],
    );
  }
}

/// Evenly spaced axis labels, always showing the first and last.
///
/// Long ranges have more buckets than fit, so the labels are thinned rather
/// than overlapped.
class _AxisRow extends StatelessWidget {
  final List<String> labels;
  final ShelfColors colors;

  const _AxisRow({required this.labels, required this.colors});

  static const _maxLabels = 4;

  @override
  Widget build(BuildContext context) {
    if (labels.isEmpty) return const SizedBox.shrink();
    final stride = (labels.length / _maxLabels).ceil();
    final shown = <int>[for (var i = 0; i < labels.length; i += stride) i];
    if (shown.last != labels.length - 1) shown.add(labels.length - 1);

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (final index in shown)
          Text(
            labels[index],
            style: AppTextStyles.caption.copyWith(color: colors.inkTertiary),
          ),
      ],
    );
  }
}

class _SparklinePainter extends CustomPainter {
  final List<double> points;
  final double average;
  final Color lineColor;
  final Color guideColor;

  _SparklinePainter({
    required this.points,
    required this.average,
    required this.lineColor,
    required this.guideColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    const pad = 4.0;
    final w = size.width - pad * 2;
    final h = size.height - pad * 2;

    Offset at(int i) {
      final v = points[i].clamp(0.0, 1.0);
      return Offset(
        pad + (points.length == 1 ? 0.5 : i / (points.length - 1)) * w,
        pad + (1 - v) * h,
      );
    }

    // Dashed average line across the frame.
    final avgY = pad + (1 - average.clamp(0.0, 1.0)) * h;
    final dash = Paint()
      ..color = guideColor
      ..strokeWidth = 1;
    const step = 5.0, gap = 4.0;
    var x = pad;
    while (x < pad + w) {
      final x2 = (x + step).clamp(pad, pad + w);
      canvas.drawLine(Offset(x, avgY), Offset(x2, avgY), dash);
      x += step + gap;
    }

    // Smooth path through the points via segment midpoints.
    final pts = List.generate(points.length, at);
    final path = Path()..moveTo(pts[0].dx, pts[0].dy);
    for (var i = 1; i < pts.length; i++) {
      final mid = Offset(
        (pts[i - 1].dx + pts[i].dx) / 2,
        (pts[i - 1].dy + pts[i].dy) / 2,
      );
      if (i == 1) {
        path.quadraticBezierTo(pts[0].dx, pts[0].dy, mid.dx, mid.dy);
      } else if (i == pts.length - 1) {
        path.quadraticBezierTo(
          pts[i - 1].dx,
          pts[i - 1].dy,
          pts[i].dx,
          pts[i].dy,
        );
      } else {
        path.quadraticBezierTo(pts[i - 1].dx, pts[i - 1].dy, mid.dx, mid.dy);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = lineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  /// Both colours are compared, not just the line: a light/dark switch changes
  /// [guideColor] while the data is identical, and omitting it left the dashed
  /// average line painted in the previous theme's ink.
  @override
  bool shouldRepaint(covariant _SparklinePainter old) =>
      old.points != points ||
      old.average != average ||
      old.lineColor != lineColor ||
      old.guideColor != guideColor;
}
