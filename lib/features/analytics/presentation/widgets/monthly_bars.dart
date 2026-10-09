import 'package:flutter/material.dart';

import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';

/// Bar chart of pages read per month, from real sessions.
///
/// Bars are scaled against the busiest month on screen, so the tallest is always
/// the same height and the reader can compare months at a glance. Months with
/// no reading show as a thin baseline tick rather than being dropped, so a gap
/// in the record stays visible as a gap.
class MonthlyBars extends StatelessWidget {
  final List<int> values;
  final List<String> labels;

  const MonthlyBars({
    super.key,
    required this.values,
    required this.labels,
  });

  static const _maxBar = 84.0;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    if (values.isEmpty) return const SizedBox.shrink();
    final max = values.fold<int>(0, (m, v) => v > m ? v : m);

    // 104px fits the tallest bar (84) + 6 gap + ~14 label, matching the
    // design's frame.
    return SizedBox(
      height: 104,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: List.generate(values.length, (i) {
          final fraction = max == 0 ? 0.0 : values[i] / max;
          final height = values[i] == 0 ? 3.0 : _maxBar * fraction;
          return Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Container(
                width: 8,
                height: height,
                decoration: BoxDecoration(
                  color: values[i] == 0 ? c.track : c.chartLine,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                i < labels.length ? labels[i] : '',
                style: AppTextStyles.labelSmall.copyWith(
                  color: c.inkTertiary,
                  fontSize: 10,
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}