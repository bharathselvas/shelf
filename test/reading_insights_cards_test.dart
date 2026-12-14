import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/core/theme/app_theme.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_session.dart';
import 'package:shelf/domain/models/reading_status.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/domain/services/analytics_selector.dart';
import 'package:shelf/features/analytics/presentation/widgets/reading_insights_cards.dart';

// Thursday 8 October 2026.
final _now = DateTime(2026, 10, 8, 22);

ReadingSession _session(int day, {int minutes = 30, int pages = 15}) =>
    ReadingSession(
      id: 's$day-$minutes',
      bookId: 'b1',
      startedAt: DateTime(2026, 10, day, 20),
      endedAt: DateTime(2026, 10, day, 20, minutes),
      startPage: 0,
      endPage: pages,
    );

final _book = ShelfBook(
  book: Book(
    id: 'b1',
    title: 'Piranesi',
    author: 'Susanna Clarke',
    coverUrl: '',
    genres: const [],
    totalPages: 272,
  ),
  status: ReadingStatus.reading,
  currentPage: 100,
);

void main() {
  // Sat 3 and Sun 4 are long sessions; the weekdays are short.
  final sessions = [
    _session(3, minutes: 60, pages: 40),
    _session(4, minutes: 60, pages: 30),
    _session(5),
    _session(6),
    _session(7),
  ];

  AnalyticsSnapshot snapshotOf(List<ReadingSession> all) =>
      AnalyticsSelector.compute(
        sessions: all,
        library: [_book],
        period: AnalyticsPeriodView.month,
        now: _now,
        offset: 0,
      );

  Future<void> pump(
    WidgetTester tester,
    List<ReadingSession> all, {
    double scale = 1,
    Size size = const Size(400, 2000),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final snapshot = snapshotOf(all);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: ListView(
              children: [
                InsightsSection(
                  snapshot: snapshot,
                  allSessions: all,
                  library: [_book],
                  now: _now,
                ),
                HabitsSection(snapshot: snapshot, now: _now),
              ],
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('forecasts when the current book will be finished', (
    tester,
  ) async {
    await pump(tester, sessions);
    expect(find.textContaining('Finish around'), findsOneWidget);
    expect(find.text('Piranesi'), findsOneWidget);
    expect(find.textContaining('172 pages left'), findsOneWidget);
  });

  testWidgets('says findings as sentences', (tester) async {
    await pump(tester, sessions);
    expect(find.text('You read most on weekends'), findsOneWidget);
    expect(find.textContaining('is your reading hour'), findsOneWidget);
  });

  testWidgets('counts only days that have happened', (tester) async {
    await pump(tester, sessions);
    expect(find.text('5 of 8 days'), findsOneWidget);
    expect(find.text('PERSONAL RECORDS'), findsOneWidget);
    expect(find.text('Busiest day'), findsOneWidget);
    expect(find.textContaining('Oct 3'), findsOneWidget);
  });

  testWidgets('claims nothing from a single session', (tester) async {
    await pump(tester, [_session(7, minutes: 5, pages: 2)]);
    expect(
      find.text('Insights unlock after a few more sessions.'),
      findsOneWidget,
    );
  });

  testWidgets('fits a narrow screen at 200% text', (tester) async {
    await pump(tester, sessions, scale: 2, size: const Size(320, 4000));
    expect(tester.takeException(), isNull);
  });
}
