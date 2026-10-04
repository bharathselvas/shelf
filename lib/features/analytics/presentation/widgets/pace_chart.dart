import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Reading-pace sparkline, per the Figma analytics design.
///
/// Violet 2.5px smooth line over a dashed average with an `avg N` label and
/// axis labels underneath. The series is illustrative sample content (the app
/// does not track reading sessions yet); each period maps to a fixed shape so
/// the selector visibly changes the chart.
class PaceChart extends StatelessWidget {
  final List<double> points;
  final List<String> axisLabels;
  final String averageLabel;

  const PaceChart({
    super.key,
    required this.points,
    required this.axisLabels,
    required this.averageLabel,
  });

  @override
  Widget build(BuildContext context) {
    final avg = points.reduce((a, b) => a + b) / points.length;
    return Column(
      children: [
        SizedBox(
          height: 120,
          width: double.infinity,
          child: Stack(
            children: [
              CustomPaint(
                size: Size.infinite,
                painter: _SparklinePainter(points: points, average: avg),
              ),
              Positioned(
                right: 0,
                top: (1 - avg.clamp(0.0, 1.0)) * 120 - 22,
                child: Text(
                  averageLabel,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: AppColors.analyticsTertiary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: axisLabels
              .map(
                (l) => Text(
                  l,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.analyticsTertiary,
                  ),
                ),
              )
              .toList(),
        ),
      ],
    );
  }
}

class _SparklinePainter extends CustomPainter {
  final List<double> points;
  final double average;

  _SparklinePainter({required this.points, required this.average});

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
      ..color = AppColors.analyticsTertiary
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
        path.quadraticBezierTo(pts[i - 1].dx, pts[i - 1].dy, pts[i].dx, pts[i].dy);
      } else {
        path.quadraticBezierTo(pts[i - 1].dx, pts[i - 1].dy, mid.dx, mid.dy);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = AppColors.analyticsLine
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter old) =>
      old.points != points || old.average != average;
}
