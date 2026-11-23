import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/core/theme/app_theme.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_session.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/features/profile/presentation/widgets/reading_heatmap.dart';

void main() {
  testWidgets('canvas cells expose day labels and open the day session list', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();

    final session = ReadingSession(
      id: 'overnight',
      bookId: 'book',
      startedAt: DateTime(2026, 11, 21, 23, 30),
      endedAt: DateTime(2026, 11, 22, 0, 30),
      startPage: 10,
      endPage: 18,
    );
    final book = ShelfBook(
      book: Book(
        id: 'book',
        title: 'The Night Reader',
        author: 'A. Reader',
        coverUrl: '',
        genres: const [],
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            child: ReadingHeatmap(
              sessions: [session],
              library: [book],
              now: DateTime(2026, 11, 22, 8),
              goalMinutes: 20,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final canvas = find.byKey(const ValueKey('reading-heatmap-canvas'));
    expect(
      tester.getSemantics(canvas).toStringDeep(),
      contains('Nov 22, 2026, 30 minutes read'),
    );
    final paintBox = tester.renderObject<RenderBox>(canvas);
    await tester.tapAt(paintBox.localToGlobal(const Offset(874, 109)));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Sun, Nov 22 · 30 min · 8 pages'),
      findsOneWidget,
    );
    expect(find.text('View sessions'), findsOneWidget);
    expect(find.textContaining('The Night Reader'), findsOneWidget);
    expect(find.textContaining('30 min · 8 pages'), findsWidgets);
    semantics.dispose();
  });
}
