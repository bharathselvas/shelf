import 'package:flutter/material.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../domain/models/reading_session.dart';
import '../../../session/presentation/session_display.dart';
import '../../../../core/theme/app_icons.dart';

/// The reading recorded on the selected day.
///
/// Shows the exact same figures the day cell summarised, so tapping a day can
/// never reveal something different from what the cell claimed. An inactive
/// day says so honestly rather than showing zeroes that read as a claim.
///
/// The date and the figures share one line, and the sessions below it are
/// plain lines rather than rows with an icon each: this panel sits directly
/// under the grid, and it should read as a caption on the heatmap rather than
/// as a section of its own.
class SelectedDayDetail extends StatelessWidget {
  /// The selected day, or `null` when nothing is selected.
  final DateTime? day;

  /// The sessions recorded on that day.
  final List<ReadingSession> sessions;

  /// Book titles keyed by id, for the per-session lines.
  final Map<String, String> bookTitles;

  /// The reader's current local time, used to label the day.
  ///
  /// Without it the label would depend on the wall clock, so a day would
  /// silently gain or lose a year in its caption.
  final DateTime? nowLocal;

  const SelectedDayDetail({
    super.key,
    required this.day,
    required this.sessions,
    this.bookTitles = const {},
    this.nowLocal,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    if (day == null) {
      return Text(
        'Tap a day to see what you read.',
        style: AppTextStyles.bodySmall.copyWith(color: c.inkTertiary),
      );
    }
    if (sessions.isEmpty) {
      return Row(
        children: [
          Icon(AppIcons.calendarBadgeMinus, size: 16, color: c.inkTertiary),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              'No reading recorded on ${formatSessionDay(day!, localNow: nowLocal)}.',
              style: AppTextStyles.bodySmall.copyWith(color: c.inkSecondary),
            ),
          ),
        ],
      );
    }

    final pages = sessions.fold(0, (sum, s) => sum + s.pagesRead);
    final minutes = sessions.fold(0, (sum, s) => sum + s.duration.inMinutes);
    final bookIds = sessions.map((s) => s.bookId).toSet().length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: formatSessionDay(day!, localNow: nowLocal),
                style: AppTextStyles.labelMedium.copyWith(
                  color: c.ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
              TextSpan(
                text:
                    '  ·  ${sessions.length} '
                    '${sessions.length == 1 ? 'session' : 'sessions'}'
                    '  ·  ${_formatMinutes(minutes)}'
                    '  ·  $pages pages',
                style: AppTextStyles.caption.copyWith(color: c.inkSecondary),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        for (final session in sessions)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: bookTitles[session.bookId] ?? 'Removed book',
                    style: AppTextStyles.bodySmall.copyWith(color: c.ink),
                  ),
                  TextSpan(
                    text:
                        '  ·  ${formatSessionDuration(session.duration)}'
                        '  ·  ${formatSessionPages(session.pagesRead)}',
                    style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
                  ),
                ],
              ),
            ),
          ),
        if (bookIds > 1)
          Text(
            '$bookIds books read',
            style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
          ),
      ],
    );
  }

  static String _formatMinutes(int minutes) {
    if (minutes < 60) return '$minutes min';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}m';
  }
}
