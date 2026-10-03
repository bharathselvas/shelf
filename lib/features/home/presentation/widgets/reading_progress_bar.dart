import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';

/// Progress bar with label — used on home screen.
/// Matches Figma: thin line bar with purple fill, small text label below.
class ReadingProgressBar extends StatelessWidget {
  final double progress; // 0.0 to 1.0
  final String label;

  const ReadingProgressBar({
    super.key,
    required this.progress,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(100),
          child: LinearProgressIndicator(
            value: progress.clamp(0.0, 1.0),
            minHeight: 4,
            backgroundColor: AppColors.progressTrack,
            valueColor:
                const AlwaysStoppedAnimation<Color>(AppColors.progressBar),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: AppTextStyles.bodySmall.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}
