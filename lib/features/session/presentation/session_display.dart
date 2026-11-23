/// Presentation formatting for reading sessions.
///
/// Sessions are persisted in UTC (see `ReadingSession`). Every function here
/// takes a timestamp that the **caller has already converted to the reader's
/// local zone** — these helpers do no timezone maths of their own. That keeps
/// them pure and their tests deterministic regardless of the host's timezone.
library;

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// A wall-clock time like `10:32 PM`, from a local timestamp.
String formatSessionClockTime(DateTime local) {
  final hour24 = local.hour;
  final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  final suffix = hour24 < 12 ? 'AM' : 'PM';
  return '$hour12:$minute $suffix';
}

/// A calendar day like `Oct 7`, widened to `Oct 7, 2025` when [local] is not
/// in [localNow]'s year — so an older history entry is never ambiguous.
///
/// [localNow] defaults to the current local time; pass it explicitly in tests.
String formatSessionDay(DateTime local, {DateTime? localNow}) {
  final reference = localNow ?? DateTime.now();
  final label = '${_months[local.month - 1]} ${local.day}';
  return local.year == reference.year ? label : '$label, ${local.year}';
}

/// A session's page count: `0 pages`, `1 page`, `25 pages`.
String formatSessionPages(int pages) => pages == 1 ? '1 page' : '$pages pages';

/// A session's elapsed time, rounded to whole minutes.
///
/// A session shorter than a minute still happened, so it reports `<1 min`
/// rather than claiming `0 min`. Hour-and-minute beyond an hour; anything past
/// 24 hours keeps counting hours, since a long reading session is legitimate
/// and should not be truncated to a day.
String formatSessionDuration(Duration duration) {
  if (duration.inMinutes < 1) return '<1 min';
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60);
  if (hours == 0) return '$minutes min';
  if (minutes == 0) return _plural(hours, 'hour');
  return '${_plural(hours, 'hour')} $minutes min';
}

/// A live stopwatch display: `04:32`, or `01:04:32` once an hour has passed.
String formatSessionStopwatch(Duration duration) {
  final elapsed = duration.isNegative ? Duration.zero : duration;
  final seconds = elapsed.inSeconds;
  final minutes = seconds ~/ 60;
  final remainderSeconds = seconds % 60;
  final formattedMinutes = (minutes % 60).toString().padLeft(2, '0');
  final formattedSeconds = remainderSeconds.toString().padLeft(2, '0');
  if (elapsed.inHours > 0) {
    return '${elapsed.inHours.toString().padLeft(2, '0')}:'
        '$formattedMinutes:$formattedSeconds';
  }
  return '$formattedMinutes:$formattedSeconds';
}

String _plural(int count, String noun) =>
    count == 1 ? '$count $noun' : '$count ${noun}s';

/// The page range a session covered, as `182 → 207`.
String formatSessionPageRange(int startPage, int endPage) =>
    '$startPage → $endPage';
