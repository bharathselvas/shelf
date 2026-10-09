import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/shelf_colors.dart';

/// Compact genre donut for the analytics genre card, per the Figma design.
///
/// 60px ring in violet/terracotta/plum with a `Fic (50%)`-style legend.
/// Takes genre -> book counts and derives percentages itself.
class GenreDonutChart extends StatelessWidget {
  final Map<String, int> genres;

  const GenreDonutChart({super.key, required this.genres});

  static const List<Color> _colors = [
    AppColors.analyticsLine,
    AppColors.donutNonFiction,
    AppColors.donutSciFi,
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final total = genres.values.fold<int>(0, (s, v) => s + v);
    final entries = genres.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Row(
      children: [
        SizedBox(
          width: 60,
          height: 60,
          child: PieChart(
            PieChartData(
              sectionsSpace: 1,
              centerSpaceRadius: 20,
              sections: entries.asMap().entries.map((e) {
                return PieChartSectionData(
                  value: e.value.value.toDouble(),
                  color: _colors[e.key % _colors.length],
                  radius: 10,
                  showTitle: false,
                );
              }).toList(),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: entries.asMap().entries.map((e) {
              final pct = total == 0
                  ? 0
                  : (e.value.value / total * 100).round();
              final short = e.value.key.length <= 3
                  ? e.value.key
                  : e.value.key.substring(0, 3);
              return Padding(
                padding: EdgeInsets.only(
                  bottom: e.key == entries.length - 1 ? 0 : 4,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _colors[e.key % _colors.length],
                      ),
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        '$short ($pct%)',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                          color: c.ink,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}
