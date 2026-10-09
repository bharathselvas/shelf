import 'package:flutter/material.dart';

import '../../../../app/state/shelf_state.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../domain/models/reading_streak.dart';
import '../../../../domain/models/reading_activity.dart';

/// The at-a-glance strip at the top of Home: today's reading, the live session,
/// and the current streak.
///
/// Every figure is derived from recorded sessions and reading days. With no
/// reading recorded the tiles read zero rather than showing a placeholder, and
/// they stay visible so the shape of the screen does not jump when the reader
/// starts.
class TodaySummary extends StatefulWidget {
  const TodaySummary({super.key});

  @override
  State<TodaySummary> createState() => _TodaySummaryState();
}

class _TodaySummaryState extends State<TodaySummary> {
  int _revision = 0;
  int _seen = -1;
  late Future<_TodayData> _data;

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

  Future<_TodayData> _load() async {
    final shelf = ShelfScope.read(context);
    final streak = await shelf.streak();
    final sessions = await shelf.historyInRange(
      localDayFloor(shelf.nowLocal).toUtc(),
      localDayFloor(shelf.nowLocal).add(const Duration(days: 1)).toUtc(),
    );
    return _TodayData(
      streak: streak,
      sessionCount: sessions.length,
      pagesRead: sessions.fold(0, (sum, s) => sum + s.pagesRead),
      minutesRead: sessions.fold(0, (sum, s) => sum + s.duration.inMinutes),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shelf = ShelfScope.of(context);
    final hasActive = shelf.activeSession != null;
    if (_seen != shelf.revision) {
      _seen = shelf.revision;
      _revision++;
      _data = _load();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasActive) ...[
          _ActiveBanner(bookTitle: shelf.bookById(shelf.activeSession!.bookId)?.title),
          const SizedBox(height: AppSpacing.md),
        ],
        FutureBuilder<_TodayData>(
          key: ValueKey(_revision),
          future: _data,
          builder: (context, snapshot) {
            final data = snapshot.data;
            final streak = data?.streak ?? ReadingStreak.empty;
            return Row(
              children: [
                Expanded(
                  child: _Tile(
                    label: 'TODAY',
                    value: data == null ? '…' : '${data.pagesRead}',
                    unit: 'pages',
                    caption: data == null
                        ? null
                        : '${data.sessionCount} '
                              '${data.sessionCount == 1 ? 'session' : 'sessions'}'
                              '${data.minutesRead > 0 ? ' · ${_minutes(data.minutesRead)}' : ''}',
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: _Tile(
                    label: 'STREAK',
                    value: '${streak.current}',
                    unit: streak.current == 1 ? 'day' : 'days',
                    highlight: streak.hasStreak,
                    caption: streak.isAtRisk
                        ? 'Read today to keep it'
                        : streak.longest > 0
                        ? 'Best: ${streak.longest}'
                        : null,
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  static String _minutes(int minutes) {
    if (minutes < 60) return '${minutes}m';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}m';
  }
}

class _TodayData {
  final ReadingStreak streak;
  final int sessionCount;
  final int pagesRead;
  final int minutesRead;

  const _TodayData({
    required this.streak,
    required this.sessionCount,
    required this.pagesRead,
    required this.minutesRead,
  });
}

/// A short, prominent notice that a session is running.
///
/// Its job is to make an in-progress session unmissable from the home screen,
/// so a reader who forgot they started one still knows.
class _ActiveBanner extends StatelessWidget {
  final String? bookTitle;

  const _ActiveBanner({required this.bookTitle});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: c.primaryContainer,
        borderRadius: BorderRadius.circular(AppRadii.md),
      ),
      child: Row(
        children: [
          Icon(Icons.menu_book_rounded, size: 16, color: c.onPrimaryContainer),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              bookTitle == null
                  ? 'A reading session is running'
                  : 'Reading ${bookTitle!} now',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodyMedium.copyWith(
                color: c.onPrimaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  final String label;
  final String value;
  final String unit;
  final String? caption;
  final bool highlight;

  const _Tile({
    required this.label,
    required this.value,
    required this.unit,
    this.caption,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: c.card,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppRadii.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTextStyles.labelSmall.copyWith(
              color: c.inkTertiary,
              fontSize: 10,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: AppTextStyles.headlineMedium.copyWith(
                    color: highlight ? c.success : c.ink,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                unit,
                style: AppTextStyles.caption.copyWith(color: c.inkSecondary),
              ),
            ],
          ),
          if (caption != null) ...[
            const SizedBox(height: 2),
            Text(
              caption!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
            ),
          ],
        ],
      ),
    );
  }
}