import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';

/// Compact genre donut for the analytics genre card, per the Figma design.
///
/// 60px ring with a `Fic (50%)`-style legend. Takes genre -> book counts and
/// derives percentages itself.
///
/// Colours come from [ShelfColors.chartSeries], not from literals: the trio is
/// legible against the dark card only if each hue is lightened there, and the
/// dark slice that used to be hardcoded (`#4E347A`, 1.7:1 on `#1C1C22`) was
/// invisible — a third of the chart simply missing in dark mode.
class GenreDonutChart extends StatelessWidget {
  final Map<String, int> genres;

  const GenreDonutChart({super.key, required this.genres});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final colors = c.chartSeries;
    final entries = _withOther(genres, colors.length).entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final total = entries.fold<int>(0, (s, e) => s + e.value);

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
                  color: colors[e.key % colors.length],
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
                        color: colors[e.key % colors.length],
                      ),
                    ),
                    const SizedBox(width: 4),
                    // The name gives way, the percentage never does: a legend
                    // that truncates "Psychology (14%)" to "Psychology (…"
                    // has thrown away the number the swatch stands for.
                    Flexible(
                      child: Text(
                        e.value.key,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.labelSmall.copyWith(
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                          color: c.ink,
                        ),
                      ),
                    ),
                    Text(
                      ' $pct%',
                      style: AppTextStyles.labelSmall.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                        color: c.inkTertiary,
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

  /// Top [maxSlices] genres plus an "Other" slice.
  ///
  /// Cycling a handful of hues over an arbitrary number of genres gives two
  /// legend rows the same swatch, which makes the donut unreadable rather than
  /// dense. Collapsing the tail into one labelled slice keeps every colour in
  /// the chart meaningful, and the chart still accounts for every book.
  static Map<String, int> _withOther(Map<String, int> genres, int maxSlices) {
    final sorted = genres.entries.toList()
      ..sort((a, b) {
        final byCount = b.value.compareTo(a.value);
        return byCount != 0 ? byCount : a.key.compareTo(b.key);
      });
    if (sorted.length <= maxSlices) {
      return {for (final e in sorted) e.key: e.value};
    }
    final top = sorted.take(maxSlices);
    final rest = sorted.skip(maxSlices);
    return {
      for (final e in top) e.key: e.value,
      'Other (${rest.length})': rest.fold<int>(0, (sum, e) => sum + e.value),
    };
  }
}
