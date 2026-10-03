import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../mock/models/analytics.dart';

/// GitHub-style activity grid matching Figma reading activity heatmap.
class ReadingActivityGrid extends StatelessWidget {
  final List<ReadingActivityCell> cells;

  const ReadingActivityGrid({super.key, required this.cells});

  static const List<String> _dayLabels = ['M', 'W', 'F', 'S'];
  static const _dayLabelIndices = [0, 2, 4, 6]; // M, W, F, S

  Color _cellColor(int intensity) {
    switch (intensity) {
      case 1:
        return AppColors.activityLight;
      case 2:
        return AppColors.activityMedium;
      case 3:
        return AppColors.activityActive;
      default:
        return const Color(0xFFEEEEEE);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Organize by week then day
    final int numWeeks =
        cells.isEmpty ? 0 : (cells.map((c) => c.week).reduce((a, b) => a > b ? a : b) + 1);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Day labels column
        Column(
          mainAxisAlignment: MainAxisAlignment.start,
          children: List.generate(7, (day) {
            final showLabel = _dayLabelIndices.contains(day);
            return Container(
              width: 14,
              height: 14,
              margin: const EdgeInsets.only(bottom: 3),
              alignment: Alignment.centerRight,
              child: showLabel
                  ? Text(
                      _dayLabels[_dayLabelIndices.indexOf(day)],
                      style: const TextStyle(
                        fontSize: 8,
                        color: AppColors.textTertiary,
                      ),
                    )
                  : null,
            );
          }),
        ),
        const SizedBox(width: 4),
        // Grid
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: List.generate(numWeeks, (week) {
                final weekCells =
                    cells.where((c) => c.week == week).toList();
                weekCells.sort((a, b) => a.dayOfWeek.compareTo(b.dayOfWeek));

                return Padding(
                  padding: const EdgeInsets.only(right: 3),
                  child: Column(
                    children: List.generate(7, (day) {
                      final cell = weekCells.firstWhere(
                        (c) => c.dayOfWeek == day,
                        orElse: () => ReadingActivityCell(
                            week: week, dayOfWeek: day, intensity: 0),
                      );
                      return Container(
                        width: 14,
                        height: 14,
                        margin: const EdgeInsets.only(bottom: 3),
                        decoration: BoxDecoration(
                          color: _cellColor(cell.intensity),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      );
                    }),
                  ),
                );
              }),
            ),
          ),
        ),
      ],
    );
  }
}
