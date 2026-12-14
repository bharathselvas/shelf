import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../domain/models/reading_streak.dart';
import '../../domain/services/reading_heatmap.dart';
import 'shelf_state.dart';

/// Keeps the Android home-screen widget in step with the library.
///
/// After any change (debounced, so a burst of edits is one update) it sends
/// a small snapshot — the book being read, its progress, today's minutes and
/// the streak — over `app.shelf/widget`. The widget only ever draws that
/// snapshot. On platforms without the widget the channel is absent and the
/// call is a quiet no-op: the widget is a convenience, never a failure.
class HomeWidgetSync {
  HomeWidgetSync(this._state, {MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('app.shelf/widget');

  final ShelfState _state;
  final MethodChannel _channel;
  Timer? _debounce;

  void start() {
    _state.addListener(_schedule);
    _schedule();
  }

  void dispose() {
    _state.removeListener(_schedule);
    _debounce?.cancel();
  }

  void _schedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), () {
      unawaited(push());
    });
  }

  /// Builds and sends the snapshot now.
  @visibleForTesting
  Future<Map<String, Object?>?> push() async {
    final Map<String, Object?> data;
    try {
      data = await snapshot();
    } catch (_) {
      // A failed read leaves the widget showing its last good snapshot rather
      // than claiming zero minutes.
      return null;
    }
    try {
      await _channel.invokeMethod<void>('update', data);
    } on MissingPluginException {
      // Not Android, or a test: no widget to update.
    } on PlatformException {
      // The widget is best-effort; the app is unaffected.
    }
    return data;
  }

  @visibleForTesting
  Future<Map<String, Object?>> snapshot() async {
    final now = _state.nowLocal;
    final sessions = await _state.allSessions();
    final minutesByDay = bucketMinutesByDay(sessions);
    final streak = ReadingStreakCalculator.calculate(
      minutesByDay.entries
          .where((entry) => entry.value > 0)
          .map((entry) => DateTime.parse(entry.key)),
      nowLocal: now,
    );
    final book = _state.currentlyReading;
    final total = book?.totalPages ?? 0;
    return {
      'quotes': jsonEncode(await _quotes()),
      if (book != null) ...{
        'title': book.title,
        'author': book.author,
        'percent': total > 0 ? book.progressPercentInt : -1,
        'page': total > 0
            ? 'Page ${book.currentPage} of $total · ${book.progressPercentInt}%'
            : 'Page ${book.currentPage}',
      },
      'minutesToday': minutesByDay[heatmapDayKey(now)] ?? 0,
      'goal': _state.dailyGoalMinutes,
      'streak': streak.current,
    };
  }

  /// The quotes the quote widget picks from: newest first, capped so the
  /// snapshot stays small. Book quotes carry "Title · Author"; personal ones
  /// the name chosen for them.
  Future<List<Map<String, String>>> _quotes() async {
    final entries = <(DateTime, Map<String, String>)>[];
    try {
      for (final quote in await _state.allQuotes()) {
        final book = _state.bookById(quote.bookId);
        if (book == null) continue;
        entries.add((
          quote.createdAt,
          {
            'text': quote.text.trim(),
            'source': '${book.title} · ${book.author}',
          },
        ));
      }
      for (final quote in await _state.allPersonalQuotes()) {
        final name = _state.authorForPersonalQuote(quote.id);
        entries.add((
          quote.createdAt,
          {
            'text': quote.text.trim(),
            'source': name.isEmpty ? 'Personal' : name,
          },
        ));
      }
    } catch (_) {
      // Quotes are optional on the widget; the rest of the snapshot stands.
      return const [];
    }
    entries.sort((a, b) => b.$1.compareTo(a.$1));
    return [for (final entry in entries.take(maxQuotes)) entry.$2];
  }

  /// How many quotes the widget is given.
  static const int maxQuotes = 60;
}
