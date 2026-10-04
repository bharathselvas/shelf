import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Monthly bar chart, per the Figma analytics design.
///
/// Twelve 8px violet bars (radius 4) with month-initial labels. Heights are
/// the design's sample proportions — illustrative until history is tracked.
class MonthlyBars extends StatelessWidget {
  const MonthlyBars({super.key});

  static const List<double> _heights = [
    38, 50, 73, 27, 61, 50, 38, 50, 61, 84, 50, 61,
  ];
  static const List<String> _labels = [
    'J', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D',
  ];

  @override
  Widget build(BuildContext context) {
    // 104px fits the tallest Figma column (84 bar + 6 gap + ~14 label);
    // the design's 100px frame clips it by 2px on each side.
    return SizedBox(
      height: 104,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: List.generate(12, (i) {
          return Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Container(
                width: 8,
                height: _heights[i],
                decoration: BoxDecoration(
                  color: AppColors.analyticsLine,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _labels[i],
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: AppColors.analyticsTertiary,
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}
