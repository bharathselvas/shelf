import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// 12-week activity heatmap, per the Figma analytics design.
///
/// 11px day boxes with 4px gaps in the five-step violet scale, M/W/F/S gutter
/// labels, and the "12 Weeks Active" + Less/More legend row. Levels are a
/// fixed illustrative pattern (no session history is tracked yet).
class ActivityHeatmap extends StatelessWidget {
  const ActivityHeatmap({super.key});

  static const List<Color> _scale = [
    AppColors.heatEmpty,
    AppColors.heatLow,
    AppColors.heatMid,
    AppColors.heatHigh,
    AppColors.heatMax,
  ];

  static int _level(int week, int day) =>
      (week * 7 + day * 3 + week ~/ 3 + day) % _scale.length;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Day gutter: M / W / F / S.
            const Padding(
              padding: EdgeInsets.only(right: 4),
              child: Column(
                children: [
                  _DayLabel('M'),
                  SizedBox(height: 4),
                  _DayLabel('W'),
                  SizedBox(height: 4),
                  _DayLabel('F'),
                  SizedBox(height: 4),
                  _DayLabel('S'),
                ],
              ),
            ),
            // 12 week columns of 7 day boxes.
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: List.generate(12, (week) {
                  return Column(
                    children: List.generate(7, (day) {
                      return Padding(
                        padding: EdgeInsets.only(bottom: day == 6 ? 0 : 4),
                        child: Container(
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(
                            color: _scale[_level(week, day)],
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      );
                    }),
                  );
                }),
              ),
            ),
          ],
        ),
        // Legend row.
        const Padding(
          padding: EdgeInsets.only(top: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '12 Weeks Active',
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.analyticsSecondary,
                ),
              ),
              Row(
                children: [
                  Text(
                    'Less',
                    style: TextStyle(
                      fontSize: 10,
                      color: AppColors.analyticsTertiary,
                    ),
                  ),
                  SizedBox(width: 4),
                  _Swatch(AppColors.heatEmpty),
                  _Swatch(AppColors.heatLow),
                  _Swatch(AppColors.heatMid),
                  _Swatch(AppColors.heatHigh),
                  _Swatch(AppColors.heatMax),
                  Text(
                    'More',
                    style: TextStyle(
                      fontSize: 10,
                      color: AppColors.analyticsTertiary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DayLabel extends StatelessWidget {
  final String label;

  const _DayLabel(this.label);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 11,
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w600,
          color: AppColors.analyticsTertiary,
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  final Color color;

  const _Swatch(this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      margin: const EdgeInsets.only(right: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(1.5),
      ),
    );
  }
}
