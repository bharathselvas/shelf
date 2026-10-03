import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../mock/models/analytics.dart';

/// Donut chart for top genres — matches Figma analytics.
class GenreDonutChart extends StatelessWidget {
  final List<GenreData> genres;

  const GenreDonutChart({super.key, required this.genres});

  static const List<Color> _colors = [
    AppColors.genreFic,
    AppColors.genreNon,
    AppColors.genreSci,
    AppColors.chartSecondary,
  ];

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 80,
          height: 80,
          child: PieChart(
            PieChartData(
              sectionsSpace: 2,
              centerSpaceRadius: 24,
              sections: genres.asMap().entries.map((e) {
                return PieChartSectionData(
                  value: e.value.percentage,
                  color: _colors[e.key % _colors.length],
                  radius: 16,
                  showTitle: false,
                );
              }).toList(),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: genres.asMap().entries.map((e) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: _colors[e.key % _colors.length],
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${e.value.name} (${e.value.percentage.toInt()}%)',
                    style: AppTextStyles.bodySmall.copyWith(fontSize: 11),
                  ),
                ],
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}
