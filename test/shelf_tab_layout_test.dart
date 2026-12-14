import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/core/constants/app_spacing.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/domain/services/shelf_query.dart';
import 'package:shelf/features/shelf/presentation/screens/shelf_screen.dart';

import 'helpers/mock/mock_book_repository.dart';
import 'helpers/mock/mock_profile_repository.dart';
import 'helpers/mock/mock_reading_session_repository.dart';
import 'helpers/mock/mock_shelf_repository.dart';

import 'package:shelf/core/theme/app_icons.dart';

/// The shelf's status filter is an iOS segmented control when its four labels
/// fit, and a wrapping row of pill buttons when they do not (a narrow phone or
/// a large text size). Either way no label is ever cut: a clipped "Fir" once
/// read as a rendering fault. Sort and Add live in the navigation bar.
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

  const labels = ['All', 'Want to Read', 'Reading', 'Finished'];

  Finder segmented() =>
      find.byType(CupertinoSlidingSegmentedControl<ShelfFilter>);

  /// A label is cut when it is clipped or ellipsized: a one-line label laid
  /// out narrower than its text, or a wrapped one shorter than its lines.
  /// Wrapping onto a second line inside a pill is fine; losing letters is not.
  void expectUntruncated(WidgetTester tester, String label) {
    final finder = find.text(label);
    expect(finder, findsOneWidget, reason: '$label must be present');
    final paragraph = tester.renderObject<RenderParagraph>(finder);
    expect(paragraph.didExceedMaxLines, isFalse, reason: '"$label" is cut');
    expect(
      paragraph.size.height,
      greaterThanOrEqualTo(
        paragraph.getMinIntrinsicHeight(paragraph.size.width) - 0.5,
      ),
      reason: '"$label" is shorter than its lines, so it is being clipped',
    );
  }

  group('the shelf status filter', () {
    // The test font draws every glyph a full em wide, roughly twice Inter's
    // width, so "fits" needs a wider surface here than on a phone; the
    // phone-width rendering with real fonts is pinned by the shelf goldens.
    testWidgets('is a segmented control when the labels fit', (tester) async {
      await pumpAt(tester, width: 600);
      expect(segmented(), findsOneWidget);
      for (final label in labels) {
        expectUntruncated(tester, label);
      }
      expect(find.text('Sort'), findsOneWidget);
    });

    testWidgets('wraps rather than truncating at 200% text', (tester) async {
      await pumpAt(tester, width: 354, textScale: 2.0);
      expect(tester.takeException(), isNull);
      expect(segmented(), findsNothing);
      for (final label in labels) {
        expectUntruncated(tester, label);
      }
      expect(find.text('Sort'), findsOneWidget);
    });

    testWidgets('no label is truncated at 354dp', (tester) async {
      await pumpAt(tester, width: 354);
      expect(tester.takeException(), isNull);
      for (final label in labels) {
        expectUntruncated(tester, label);
      }
    });

    testWidgets('no overflow at 354dp with 150% text', (tester) async {
      await pumpAt(tester, width: 354, textScale: 1.5);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the wrapped fallback still filters', (tester) async {
      await pumpAt(tester, width: 354, textScale: 2.0);
      await tester.tap(find.text('Finished'));
      await tester.pumpAndSettle();
      // The only book is unread, so the Finished filter empties the grid.
      expect(find.text('Atomic Habits'), findsNothing);
      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();
      expect(find.text('Atomic Habits'), findsWidgets);
    });

    testWidgets('the segmented control filters', (tester) async {
      await pumpAt(tester, width: 600);
      expect(segmented(), findsOneWidget);
      await tester.tap(find.text('Finished'));
      await tester.pumpAndSettle();
      expect(find.text('Atomic Habits'), findsNothing);
    });
  });

  group('the navigation bar', () {
    testWidgets('keeps Sort reachable and announced', (tester) async {
      await pumpAt(tester, width: 354, textScale: 2.0);
      expect(
        find.bySemanticsLabel(RegExp('Sort shelf')),
        findsOneWidget,
        reason: 'the sort control must keep announcing itself',
      );
      final sort = tester.getRect(find.text('Sort'));
      expect(sort.right, lessThanOrEqualTo(354));
    });

    testWidgets('keeps the add-book target at the trailing edge', (
      tester,
    ) async {
      await pumpAt(tester, width: 354);
      final addButton = tester.getRect(find.byTooltip('Add a book'));
      expect(addButton.right, lessThanOrEqualTo(354 - AppSpacing.sm));
      expect(addButton.right, greaterThan(354 - AppSpacing.screenPadding * 2));
      expect(addButton.width, greaterThanOrEqualTo(AppSpacing.minTap));
      expect(find.byIcon(AppIcons.add), findsOneWidget);
    });
  });
}
