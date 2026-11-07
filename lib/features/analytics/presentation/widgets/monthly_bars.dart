import 'dart:math' as math;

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

  const MonthlyBars({super.key, required this.values, required this.labels});

  /// Total chart frame height at the reader's current text scale.
  ///
  /// At 100% this equals `_baseFrameHeight` exactly, so the approved chart is
  /// unchanged; it grows only when a larger text scale needs more room for the
  /// month label. The frame used to be a flat 104 with an 18px label allowance
  /// measured against a 10px label, so at 200% text scale the label outgrew its
  /// allowance and the bar column overflowed by a couple of pixels.
  static const _baseFrameHeight = 104.0;

  /// Space between the tallest bar and its month label.
  static const _barGap = 6.0;

  /// Room reserved for the label at the default text scale.
  ///
  /// This is a *floor*, not the reservation itself. The bar height is derived
  /// from the base frame so the chart keeps its proportions at 100%, and the
  /// reservation then takes whichever is larger: this floor, or the label as it
  /// actually measures at the current text scale. A fixed allowance — the
  /// reason this overflowed at large text — is what this avoids.
  static const _labelFloor = 18.0;

  static const _maxBar = _baseFrameHeight - _barGap - _labelFloor;

  /// A month with no reading shows as a baseline tick rather than nothing, so a
  /// gap in the record stays visible as a gap.
  static const _zeroBar = 3.0;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    if (values.isEmpty) return const SizedBox.shrink();
    final max = values.fold<int>(0, (m, v) => v > m ? v : m);

    final labelStyle = AppTextStyles.labelSmall.copyWith(
      color: c.inkTertiary,
      fontSize: 10,
      height: 1,
    );
    final frameHeight =
        _barGap +
        _maxBar +
        math.max(_labelFloor, _measuredLabelHeight(context, labelStyle));

    return SizedBox(
      height: frameHeight,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: List.generate(values.length, (i) {
          final fraction = max == 0 ? 0.0 : values[i] / max;
          final height = values[i] == 0 ? _zeroBar : _maxBar * fraction;
          return Column(
            mainAxisAlignment: MainAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: height,
                decoration: BoxDecoration(
                  color: values[i] == 0 ? c.track : c.chartLine,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: _barGap),
              Text(
                i < labels.length ? labels[i] : '',
                maxLines: 1,
                overflow: TextOverflow.clip,
                style: labelStyle,
              ),
            ],
          );
        }),
      ),
    );
  }

  /// The height [labels] actually occupy at the current text scale.
  ///
  /// Measuring rather than assuming is what keeps the bar and its label inside
  /// the frame at any text size.
  double _measuredLabelHeight(BuildContext context, TextStyle style) {
    if (labels.isEmpty) return 0;
    final painter = TextPainter(
      text: TextSpan(text: labels.first, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    return painter.height;
  }
}
