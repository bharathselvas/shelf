import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/core/constants/app_spacing.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/features/shelf/presentation/screens/shelf_screen.dart';
import 'package:shelf/features/shelf/presentation/widgets/shelf_tab_bar.dart';

import 'helpers/mock/mock_book_repository.dart';
import 'helpers/mock/mock_profile_repository.dart';
import 'helpers/mock/mock_reading_session_repository.dart';
import 'helpers/mock/mock_shelf_repository.dart';

/// The shelf's filter tabs and its sort control have to share a line, and on
/// a narrow phone they cannot.
///
/// Measured on the 354dp device this was written for: the four filter labels
/// need 312dp and the sort control another 79dp — 403dp for the pair, against
/// 354dp of screen. Squeezing them onto one line is what cut "Finished" to
/// "Fir" and left it stranded on a second line beside the sort button.
///
/// So the arrangement follows the space: side by side when both fit, and
/// otherwise the labels take the full width with the sort control on a line of
/// its own.
void main() {
  Future<ShelfState> populated() async {
    final state = ShelfState(
      shelfRepository: MockShelfRepository(
        seed: [
          ShelfBook(
            book: Book(
              id: 'b1',
              title: 'Atomic Habits',
              author: 'James Clear',
              coverUrl: 'https://example.com/b1.jpg',
              genres: const ['Fiction'],
              totalPages: 320,
            ),
          ),
        ],
      ),
      bookRepository: MockBookRepository(),
      profile: MockProfileRepository.profile,
      sessionRepository: MockReadingSessionRepository(),
      nowFn: () => DateTime.utc(2026, 10, 8, 21),
    );
    await state.init();
    return state;
  }

  Future<void> pumpAt(
    WidgetTester tester, {
    required double width,
    double textScale = 1.0,
  }) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = Size(width, 2400);
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      ShelfScope(
        state: await populated(),
        child: const MaterialApp(home: Scaffold(body: ShelfScreen())),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The vertical position of a label, used to tell "on the same row" from
  /// "on a row of its own".
  double topOf(WidgetTester tester, String text) =>
      tester.getTopLeft(find.text(text)).dy;

  group('the shelf tabs and the sort control', () {
    testWidgets('share a row when there is room for both', (tester) async {
      await pumpAt(tester, width: 1080);

      expect(find.text('All'), findsOneWidget);
      expect(find.text('Want to Read'), findsOneWidget);
      expect(find.text('Reading'), findsOneWidget);
      expect(find.text('Finished'), findsOneWidget);
      expect(find.text('Sort'), findsOneWidget);

      // Same row: the sort control's label sits on the tabs' baseline.
      expect(
        (topOf(tester, 'Sort') - topOf(tester, 'All')).abs(),
        lessThan(12),
        reason:
            'the sort control should share the row with the tabs when '
            'there is room',
      );
    });

    testWidgets('give the sort control its own row when they do not fit', (
      tester,
    ) async {
      // 354dp: the pair needs more than that, so they cannot share a row.
      await pumpAt(tester, width: 354);

      expect(find.text('All'), findsOneWidget);
      expect(find.text('Want to Read'), findsOneWidget);
      expect(find.text('Reading'), findsOneWidget);
      expect(find.text('Finished'), findsOneWidget);
      expect(find.text('Sort'), findsOneWidget);

      expect(
        topOf(tester, 'Sort'),
        lessThan(topOf(tester, 'All')),
        reason:
            'the sort control must move onto a line of its own above the '
            'tabs, rather than being squeezed into the tabs\' row',
      );
    });

    testWidgets('the sort control stays reachable on its own row', (
      tester,
    ) async {
      await pumpAt(tester, width: 354);

      final sort = find.text('Sort');
      expect(sort, findsOneWidget);
      // Still a real, hittable control — not a leftover label.
      expect(tester.getSize(sort).width, greaterThan(0));
      expect(
        find.bySemanticsLabel(RegExp('Sort shelf')),
        findsOneWidget,
        reason: 'the sort control must keep announcing itself',
      );
    });

    testWidgets('no tab label is truncated at 354dp', (tester) async {
      await pumpAt(tester, width: 354);

      for (final label in ['All', 'Want to Read', 'Reading', 'Finished']) {
        final finder = find.text(label);
        expect(finder, findsOneWidget, reason: '$label must be present');

        // A truncated label is narrower than the text needs to be.
        final painter = TextPainter(
          text: TextSpan(
            text: label,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w400),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        expect(
          tester.getSize(finder).width,
          greaterThanOrEqualTo(painter.width - 0.5),
          reason: '"$label" is narrower than it should be, so it is being cut',
        );
      }
    });

    testWidgets('no overflow at 354dp with 200% text', (tester) async {
      await pumpAt(tester, width: 354, textScale: 2.0);
      expect(tester.takeException(), isNull);
      for (final label in [
        'All',
        'Want to Read',
        'Reading',
        'Finished',
        'Sort',
      ]) {
        expect(find.text(label), findsOneWidget, reason: '$label must survive');
      }
    });

    testWidgets('no overflow at 354dp with 150% text', (tester) async {
      await pumpAt(tester, width: 354, textScale: 1.5);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the natural width of the tabs is measured, not guessed', (
      tester,
    ) async {
      await pumpAt(tester, width: 1080);

      final measured = ShelfTabBar.naturalWidth(
        tester.element(find.byType(ShelfScreen)),
        ['All', 'Want to Read', 'Reading', 'Finished'],
        0,
      );

      expect(measured, greaterThan(0));
      // Four labels plus three gaps, and nothing beyond them.
      final painter = TextPainter(
        text: TextSpan(
          text: 'Want to Read',
          style: const TextStyle(fontSize: 14),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      expect(measured, greaterThan(painter.width));
    });
  });

  testWidgets('keeps the add-book target at the trailing edge', (tester) async {
    await pumpAt(tester, width: 354);

    final addButton = tester.getRect(find.byTooltip('Add a book'));
    expect(addButton.right, closeTo(354 - AppSpacing.screenPadding, 0.1));
    expect(addButton.width, greaterThanOrEqualTo(48));
    final addIcon = tester.widget<Icon>(
      find.descendant(
        of: find.byTooltip('Add a book'),
        matching: find.byIcon(Icons.add),
      ),
    );
    expect(addIcon.size, 20);
  });
}
