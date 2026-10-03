import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../mock/models/analytics.dart';

/// Bar chart for books read per month — matches Figma analytics.
class BooksPerMonthChart extends StatelessWidget {
  final List<BooksPerMonthData> data;

  const BooksPerMonthChart({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final maxY = data
            .map((d) => d.count)
            .reduce((a, b) => a > b ? a : b)
            .toDouble() +
        2;

    return SizedBox(
      height: 140,
      child: BarChart(
        BarChartData(
          maxY: maxY,
          barTouchData: BarTouchData(enabled: false),
          titlesData: FlTitlesData(
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                getTitlesWidget: (value, _) {
                  final idx = value.toInt();
                  if (idx < 0 || idx >= data.length) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      data[idx].month,
                      style: AppTextStyles.caption.copyWith(fontSize: 9),
                    ),
                  );
                },
                reservedSize: 20,
              ),
            ),
            leftTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            topTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          ),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: 3,
            getDrawingHorizontalLine: (_) => FlLine(
              color: AppColors.divider,
              strokeWidth: 1,
            ),
          ),
          borderData: FlBorderData(show: false),
          barGroups: data.asMap().entries.map((entry) {
            final idx = entry.key;
            final d = entry.value;
            // Highlight the largest bar
            final isHighest = d.count ==
                data.map((x) => x.count).reduce((a, b) => a > b ? a : b);
            return BarChartGroupData(
              x: idx,
              barRods: [
                BarChartRodData(
                  toY: d.count.toDouble(),
                  color: isHighest
                      ? AppColors.primary
                      : AppColors.activityLight,
                  width: 18,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(4)),
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }
}
