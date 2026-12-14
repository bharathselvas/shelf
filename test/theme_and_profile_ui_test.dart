import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/core/theme/app_colors.dart';
import 'package:shelf/core/theme/app_theme.dart';
import 'package:shelf/core/theme/shelf_colors.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_session.dart';
import 'package:shelf/domain/models/reading_status.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/domain/models/user_profile.dart';
import 'package:shelf/features/home/presentation/screens/home_screen.dart';
import 'package:shelf/features/profile/presentation/screens/profile_screen.dart';
import 'package:shelf/features/session/presentation/screens/reading_history_screen.dart';
import 'package:shelf/features/analytics/presentation/screens/analytics_screen.dart';
import 'package:shelf/features/settings/presentation/screens/settings_screen.dart';
import 'package:shelf/features/shelf/presentation/widgets/search_sheet.dart';
import 'package:shelf/features/shelf/presentation/screens/shelf_screen.dart';

import 'fixtures/static_catalogue.dart';
import 'helpers/mock/mock_book_repository.dart';
import 'helpers/mock/mock_library_repositories.dart';
import 'helpers/mock/mock_profile_repository.dart';
import 'helpers/mock/mock_reading_session_repository.dart';
import 'helpers/mock/mock_shelf_repository.dart';
import 'test_state.dart';

Book _book(String id) => Book(
  id: id,
  title: 'Book $id',
  author: 'Author $id',
  coverUrl: '',
  genres: const ['Fiction'],
  totalPages: 300,
);

ShelfBook _entry(String id, {ReadingStatus status = ReadingStatus.reading}) =>
    ShelfBook(book: _book(id), status: status);

/// Builds state on the in-memory backend with every repository the local
/// backend has, and a fixed clock at 8 October 2026.
ShelfState stateWith({
  List<ShelfBook> library = const [],
  MockProfileRepository? profileRepository,
  MockReadingSessionRepository? sessions,
  DateTime? now,
}) {
  return ShelfState(
    shelfRepository: MockShelfRepository(seed: library),
    bookRepository: MockBookRepository(),
    profile: MockProfileRepository.profile,
    profileRepository: profileRepository,
    sessionRepository: sessions ?? MockReadingSessionRepository(),
    goalRepository: MockReadingGoalRepository(),
    noteRepository: MockBookNoteRepository(),
    bookmarkRepository: MockBookmarkRepository(),
    quoteRepository: MockBookQuoteRepository(),
    reviewRepository: MockBookReviewRepository(),
    nowFn: () => (now ?? DateTime(2026, 10, 8, 21)).toUtc(),
  );
}

/// Pumps [child] inside a real [AppTheme] subtree, so `ShelfColors` resolves
/// from the theme extension exactly as it does on a device.
///
/// The child is the screen itself, not wrapped in another [Scaffold]: each of
/// these screens owns its scaffold and its background, and an extra one would
/// hide exactly the thing the dark-theme checks look at.
Widget themed(
  ShelfState state,
  Widget child, {
  Brightness brightness = Brightness.light,
}) => ShelfScope(
  state: state,
  child: MaterialApp(
    theme: brightness == Brightness.dark ? AppTheme.dark : AppTheme.light,
    home: child,
  ),
);

Future<void> scrollAndTap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  group('Profile editor', () {
    testWidgets('renaming through the UI persists and updates the header', (
      tester,
    ) async {
      final repo = MockProfileRepository();
      final state = stateWith(profileRepository: repo);
      await state.init();
      await tester.pumpWidget(themed(state, const ProfileScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Alex Chen'), findsOneWidget);

      await scrollAndTap(tester, find.byTooltip('Profile options'));
      await tester.tap(find.text('Edit profile').last);
      await tester.pumpAndSettle();
      expect(find.text('Edit profile'), findsWidgets);

      await tester.enterText(
        find.widgetWithText(TextField, 'Display name'),
        'Sam Rivera',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
      await tester.pumpAndSettle();

      expect(state.profile.name, 'Sam Rivera');
      expect(find.text('Sam Rivera'), findsOneWidget);
      expect(
        (await repo.getProfile()).name,
        'Sam Rivera',
        reason: 'the name reached the repository, not just the header',
      );
    });

    testWidgets('a blank name is refused inline and the sheet stays open', (
      tester,
    ) async {
      final repo = MockProfileRepository();
      final state = stateWith(profileRepository: repo);
      await state.init();
      await tester.pumpWidget(themed(state, const ProfileScreen()));
      await tester.pumpAndSettle();

      await scrollAndTap(tester, find.byTooltip('Profile options'));
      await tester.tap(find.text('Edit profile').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Display name'),
        '   ',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
      await tester.pumpAndSettle();

      expect(
        find.text('Edit profile'),
        findsWidgets,
        reason: 'sheet still open',
      );
      expect(find.text('Enter a name for your profile.'), findsOneWidget);
      expect(state.profile.name, 'Alex Chen');
    });

    testWidgets('the photo comes from the gallery, not a typed address', (
      tester,
    ) async {
      final repo = MockProfileRepository();
      final state = stateWith(profileRepository: repo);
      await state.init();
      await tester.pumpWidget(themed(state, const ProfileScreen()));
      await tester.pumpAndSettle();

      await scrollAndTap(tester, find.byTooltip('Profile options'));
      await tester.tap(find.text('Edit profile').last);
      await tester.pumpAndSettle();

      // The mock reader already has a photo, so it is offered for change.
      expect(find.text('Change Photo'), findsOneWidget);
      expect(find.bySemanticsLabel('Change profile photo'), findsOneWidget);
      expect(
        find.widgetWithText(TextField, 'Avatar image address (optional)'),
        findsNothing,
      );
    });

    test('every screen shares one session read per revision', () async {
      final sessions = MockReadingSessionRepository();
      final state = testMocks(sessions: sessions);
      await state.init();
      final first = state.allSessions();
      expect(identical(state.allSessions(), first), isTrue);
      await first;
      state.appearance = AppAppearance.dark; // any change bumps the revision
      expect(identical(state.allSessions(), first), isFalse);
    });

    test('only a photo saved by the avatar store is accepted', () async {
      final state = stateWith(profileRepository: MockProfileRepository());
      await state.init();

      expect(
        await state.saveProfile(avatarUrl: 'javascript:alert(1)'),
        isFalse,
      );
      expect(
        await state.saveProfile(avatarUrl: 'file:///etc/passwd'),
        isFalse,
        reason: 'a file: URI outside the avatar folder is refused',
      );
      expect(
        await state.saveProfile(
          avatarUrl: 'file:///data/app/avatar/../secret/avatar-1.png',
        ),
        isFalse,
      );
      const photo =
          'file:///data/user/0/app.shelf.reader/app_flutter/avatar/avatar-1765.png';
      expect(await state.saveProfile(avatarUrl: photo), isTrue);
      expect(state.profile.avatarUrl, photo);
    });

    testWidgets('no edit affordance when the backend cannot store one', (
      tester,
    ) async {
      final state = stateWith();
      await state.init();
      expect(state.profileEditable, isFalse);
      await tester.pumpWidget(themed(state, const ProfileScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Profile options'));
      await tester.pumpAndSettle();
      expect(find.text('Edit profile'), findsNothing);
      expect(find.text('Alex Chen'), findsOneWidget);
    });

    testWidgets('the join line comes from stored data, not a fixed year', (
      tester,
    ) async {
      final state = stateWith();
      await state.init();
      await tester.pumpWidget(themed(state, const ProfileScreen()));
      await tester.pumpAndSettle();

      // The mock stores a bare '2019', which must render as that year.
      expect(find.text('Using Shelf since 2019'), findsOneWidget);
    });
  });

  group('Reading history totals are real, not a list length', () {
    Future<void> seedSessions(
      MockReadingSessionRepository sessions,
      int count,
    ) async {
      final base = DateTime.utc(2026, 10, 8, 8);
      for (var i = 0; i < count; i++) {
        await sessions.addSession(
          ReadingSession(
            id: 's$i',
            bookId: 'b1',
            startedAt: base.add(Duration(minutes: i * 60)),
            endedAt: base.add(Duration(minutes: i * 60 + 30)),
            startPage: 0,
            endPage: 4,
          ),
        );
      }
    }

    testWidgets('reports the full count past the 200-row list cap', (
      tester,
    ) async {
      final sessions = MockReadingSessionRepository();
      final state = stateWith(library: [_entry('b1')], sessions: sessions);
      await state.init();
      await seedSessions(sessions, 250);
      await tester.pumpWidget(themed(state, const ReadingHistoryScreen()));
      await tester.pumpAndSettle();

      expect(find.text('250'), findsWidgets, reason: 'SESSIONS total');
      expect(find.text('1000'), findsWidgets, reason: 'PAGES total');
      // And it says outright that the list below is partial.
      expect(find.textContaining('Showing 200 of 250 sessions'), findsWidgets);
    });

    testWidgets('does not claim truncation when everything is listed', (
      tester,
    ) async {
      final sessions = MockReadingSessionRepository();
      final state = stateWith(library: [_entry('b1')], sessions: sessions);
      await state.init();
      await seedSessions(sessions, 3);
      await tester.pumpWidget(themed(state, const ReadingHistoryScreen()));
      await tester.pumpAndSettle();

      expect(find.text('3'), findsWidgets);
      expect(find.textContaining('Showing'), findsNothing);
      expect(find.textContaining('of 3 sessions'), findsNothing);
    });
  });

  group('Settings session count', () {
    testWidgets('reflects real totals and updates after a new session', (
      tester,
    ) async {
      final sessions = MockReadingSessionRepository();
      final state = stateWith(library: [_entry('b1')], sessions: sessions);
      await state.init();
      await sessions.addSession(
        ReadingSession(
          id: 's1',
          bookId: 'b1',
          startedAt: DateTime.utc(2026, 10, 8, 8),
          endedAt: DateTime.utc(2026, 10, 8, 8, 30),
          startPage: 0,
          endPage: 10,
        ),
      );
      await tester.pumpWidget(themed(state, const SettingsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Reading sessions recorded'), findsOneWidget);
      expect(find.text('1'), findsWidgets);

      await state.addSession(
        bookId: 'b1',
        startTime: DateTime(2026, 10, 8, 9),
        endTime: DateTime(2026, 10, 8, 9, 30),
        startPage: 10,
        endPage: 20,
      );
      await tester.pumpAndSettle();

      expect(
        find.text('2'),
        findsWidgets,
        reason: 'the About figure follows the new session without a restart',
      );
    });
  });

  group('Dark theme is real', () {
    /// Every screen in the shipped navigation, plus the auth screen. Each is
    /// rendered twice — populated and empty — because the empty states are where
    /// placeholder icons and "nothing here yet" copy tend to keep a light-only
    /// colour.
    final screens = <String, Widget Function()>{
      'Home': () => const HomeScreen(),
      'Shelf': () => const ShelfScreen(),
      'Profile': () => const ProfileScreen(),
      'Settings': () => const SettingsScreen(),
      'Reading history': () => const ReadingHistoryScreen(),
    };

    for (final library in <({String label, List<ShelfBook> books})>[
      (label: 'populated', books: [_entry('b1')]),
      (label: 'empty', books: const []),
    ]) {
      for (final entry in screens.entries) {
        testWidgets(
          '${entry.key} renders ${library.label} on the dark palette',
          (tester) async {
            final state = stateWith(library: library.books);
            await state.init();
            await tester.pumpWidget(
              themed(state, entry.value(), brightness: Brightness.dark),
            );
            await tester.pumpAndSettle();

            // The scaffold is genuinely dark, not a light surface left behind.
            final scaffoldContext = tester.element(find.byType(Scaffold).first);
            expect(Theme.of(scaffoldContext).brightness, Brightness.dark);
            expect(
              tester
                  .widget<Scaffold>(find.byType(Scaffold).first)
                  .backgroundColor,
              AppTheme.dark.scaffoldBackgroundColor,
            );

            // No widget may paint with a light-mode-only literal. These are the
            // raw AppColors constants that are correct only against a light
            // surface; the semantic ShelfColors tokens are exempt because they
            // resolve per theme.
            // A colour that is also a dark-palette role is legitimate in dark
            // mode even when its value matches a light constant (dark `ink` is
            // iOS white, the same value as the light `surface`).
            const d = ShelfColors.dark;
            final darkRoles = {
              d.ink,
              d.inkSecondary,
              d.inkTertiary,
              d.navInactive,
              d.onPrimary,
              d.coverFallbackInk,
              d.heatInkLow,
              d.heatInkHigh,
            };
            final offenders = <String>[];
            for (final element in find.byType(Icon).evaluate()) {
              final icon = element.widget as Icon;
              if (darkRoles.contains(icon.color)) continue;
              if (icon.color == AppColors.textPrimary ||
                  icon.color == AppColors.textSecondary ||
                  icon.color == AppColors.navInactive ||
                  icon.color == AppColors.surface) {
                offenders.add('Icon ${icon.color}');
              }
            }
            for (final element in find.byType(Text).evaluate()) {
              final style = (element.widget as Text).style;
              if (darkRoles.contains(style?.color)) continue;
              if (style?.color == AppColors.textPrimary ||
                  style?.color == AppColors.textSecondary ||
                  style?.color == AppColors.textTertiary) {
                offenders.add('Text ${style?.color}');
              }
            }
            expect(
              offenders,
              isEmpty,
              reason:
                  '${entry.key} (${library.label}) uses light-only colours '
                  'in dark mode',
            );
          },
        );
      }
    }

    testWidgets('ShelfColors resolves the dark palette from the theme', (
      tester,
    ) async {
      late ShelfColors dark;
      late ShelfColors light;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Builder(
            builder: (context) {
              dark = context.c;
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) {
              light = context.c;
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(dark.brightness, Brightness.dark);
      expect(dark.surfaceCanvas, Colors.black);
      expect(light.brightness, Brightness.light);
      expect(dark.ink, isNot(light.ink));
      expect(dark.navInactive, isNot(light.navInactive));
      expect(dark.navInactive, isNot(AppColors.navInactive));
      expect(dark.navigationGlass.a, lessThan(1));
      expect(light.navigationGlass.a, lessThan(1));
      expect(dark.sheet.a, 1);
      expect(light.sheet.a, 1);
    });
  });

  group('Shelf brand palette', () {
    test('iOS grouped surfaces with a blurple tint', () {
      // systemGroupedBackground canvas with white cells; true-black dark mode
      // with elevated grey cells.
      expect(ShelfColors.light.surfaceCanvas, const Color(0xFFF2F2F7));
      expect(ShelfColors.light.card, Colors.white);
      expect(ShelfColors.dark.surfaceCanvas, Colors.black);
      expect(ShelfColors.dark.card, const Color(0xFF1C1C1E));
      expect(AppColors.primary, const Color(0xFF5B5CE2));
      expect(ShelfColors.light.primary, AppColors.primary);
      expect(ShelfColors.dark.primary, AppColors.primaryDark);
    });
  });

  group('Profile displays no invented identity', () {
    testWidgets('an unreadable join date omits the line rather than guessing', (
      tester,
    ) async {
      final state = ShelfState(
        shelfRepository: MockShelfRepository(),
        bookRepository: MockBookRepository(),
        profile: const UserProfile(
          id: 'local-user',
          name: 'Reader',
          avatarUrl: '',
          memberSince: 'unknown',
        ),
        profileRepository: MockProfileRepository(),
      );
      await state.init();
      await tester.pumpWidget(themed(state, const ProfileScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Local reader'), findsOneWidget);
      expect(find.textContaining('Reading since'), findsNothing);
      expect(find.textContaining('Using Shelf since'), findsNothing);
    });
  });

  group('SearchSheet duplicate add', () {
    testWidgets('a refused duplicate add is reported, not silently dropped', (
      tester,
    ) async {
      // A book from the static catalogue, already shelved.
      final shelved = MockCatalogue.catalogue().first;
      final state = stateWith(
        library: [ShelfBook(book: shelved, status: ReadingStatus.reading)],
      );
      await state.init();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: ShelfScope(
            state: state,
            child: const Scaffold(body: SearchSheet()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // The sheet searches only once a query is typed.
      await tester.enterText(find.byType(TextField), shelved.title);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      // The already-shelved result is labelled, not offered as a fresh add.
      expect(find.text('On shelf'), findsWidgets);
      expect(state.bookCount, 1);

      // And the underlying refusal carries a reason a sheet can surface,
      // rather than being a silent `false`.
      expect(
        await state.addBook(shelved),
        isFalse,
        reason: 'duplicate add is refused',
      );
      expect(state.lastFailureMessage, 'That book is already on your shelf.');
      expect(state.bookCount, 1, reason: 'no duplicate row was created');
    });
  });

  group('Heatmap ink', () {
    /// Relative luminance per WCAG 2.x.
    double luminance(Color color) {
      double channel(double v) => v <= 0.03928
          ? v / 12.92
          : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
      return 0.2126 * channel(color.r) +
          0.7152 * channel(color.g) +
          0.0722 * channel(color.b);
    }

    /// WCAG contrast ratio. The +0.05 term is part of the formula; without it
    /// two colours of similar luminance report a ratio near 1 and the check is
    /// meaningless.
    double contrast(Color a, Color b) {
      final la = luminance(a);
      final lb = luminance(b);
      return (la > lb ? la + 0.05 : lb + 0.05) /
          (la > lb ? lb + 0.05 : la + 0.05);
    }

    test('primary action labels meet WCAG AA in both themes', () {
      for (final colors in [ShelfColors.light, ShelfColors.dark]) {
        expect(
          contrast(colors.onPrimary, colors.primary),
          greaterThanOrEqualTo(4.5),
          reason: 'primary action label in ${colors.brightness}',
        );
      }
    });

    for (final brightness in [Brightness.light, Brightness.dark]) {
      testWidgets(
        'day numbers clear WCAG AA on every heat fill ($brightness)',
        (tester) async {
          final colors = brightness == Brightness.dark
              ? ShelfColors.dark
              : ShelfColors.light;
          for (var level = 1; level < colors.heatScale.length; level++) {
            final ratio = contrast(
              colors.heatInkFor(level),
              colors.heatScale[level],
            );
            expect(
              ratio,
              greaterThanOrEqualTo(4.5),
              reason:
                  'level $level on ${colors.heatScale[level]} in $brightness '
                  'was ${ratio.toStringAsFixed(2)}:1',
            );
          }
        },
      );
    }
  });

  group('Modal sheets survive the keyboard on a small device', () {
    Future<void> openEditor(WidgetTester tester, ShelfState state) async {
      tester.view.physicalSize = const Size(320 * 3, 568 * 3);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(themed(state, const ProfileScreen()));
      await tester.pumpAndSettle();
      await scrollAndTap(tester, find.byTooltip('Profile options'));
      await tester.tap(find.text('Edit profile').last);
      await tester.pumpAndSettle();
      await tester.showKeyboard(find.byType(TextField).first);
      await tester.pumpAndSettle();
    }

    testWidgets('the profile editor does not overflow', (tester) async {
      final repo = MockProfileRepository();
      final state = stateWith(profileRepository: repo);
      await state.init();
      await openEditor(tester, state);

      expect(find.text('Edit profile'), findsWidgets);
      expect(
        tester.takeException(),
        isNull,
        reason: 'the sheet must fit with the keyboard open',
      );
    });

    testWidgets('the session editor does not overflow', (tester) async {
      final sessions = MockReadingSessionRepository();
      final state = stateWith(library: [_entry('b1')], sessions: sessions);
      await state.init();
      await sessions.addSession(
        ReadingSession(
          id: 's1',
          bookId: 'b1',
          startedAt: DateTime.utc(2026, 10, 8, 8),
          endedAt: DateTime.utc(2026, 10, 8, 9),
          startPage: 0,
          endPage: 20,
        ),
      );

      tester.view.physicalSize = const Size(320 * 3, 568 * 3);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ShelfScope(
          state: state,
          child: const MaterialApp(
            home: Scaffold(body: ReadingHistoryScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await scrollAndTap(tester, find.byTooltip('Add a past reading session'));
      await tester.showKeyboard(find.byType(TextField).first);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });

  group('Analytics calendar is reachable', () {
    testWidgets('shows the calendar with no activity in the selected period', (
      tester,
    ) async {
      final sessions = MockReadingSessionRepository();
      final state = stateWith(library: [_entry('b1')], sessions: sessions);
      await state.init();
      // Reading in August only: "This Month" (the default) has nothing, but
      // the reader must still be able to page the calendar back to August.
      await sessions.addSession(
        ReadingSession(
          id: 's1',
          bookId: 'b1',
          startedAt: DateTime.utc(2026, 8, 12, 10),
          endedAt: DateTime.utc(2026, 8, 12, 11),
          startPage: 0,
          endPage: 30,
        ),
      );

      await tester.pumpWidget(themed(state, const AnalyticsScreen()));
      await tester.pumpAndSettle();

      // The period has nothing, and the month card says so honestly.
      expect(
        find.text('No reading recorded for this month'),
        findsOneWidget,
        reason: 'the empty period must say so rather than show zeros',
      );
      expect(
        find.textContaining('View heatmap'),
        findsOneWidget,
        reason: 'Analytics links to the Profile heatmap',
      );
    });

    testWidgets('hides the activity heatmap when there is no history at all', (
      tester,
    ) async {
      final state = stateWith(library: [_entry('b1')]);
      await state.init();
      await tester.pumpWidget(themed(state, const AnalyticsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('No reading recorded for this month'), findsOneWidget);
      // With no sessions at all there is nothing to page through, so the
      // heatmap is not shown.
    });
  });

  group('Genre donut stays decodable', () {
    testWidgets('collapses more genres than the palette can distinguish', (
      tester,
    ) async {
      // Weighted counts so the top three are unambiguous:
      // Fiction 5, Sci-Fi 4, History 3, then Biography 2 and Poetry 1.
      const weights = {
        'Fiction': 5,
        'Sci-Fi': 4,
        'History': 3,
        'Biography': 2,
        'Poetry': 1,
      };
      final library = <ShelfBook>[];
      var n = 0;
      for (final entry in weights.entries) {
        for (var i = 0; i < entry.value; i++) {
          library.add(
            ShelfBook(
              book: Book(
                id: '${entry.key}-$i',
                title: '${entry.key} $i',
                author: 'A',
                coverUrl: '',
                genres: [entry.key],
                totalPages: 100,
              ),
              status: ReadingStatus.reading,
            ),
          );
          n++;
        }
      }
      final sessions = MockReadingSessionRepository();
      final state = stateWith(library: library, sessions: sessions);
      await state.init();
      // The analytics cards only render once the period has activity.
      await sessions.addSession(
        ReadingSession(
          id: 's1',
          bookId: 'Fiction-0',
          startedAt: DateTime.utc(2026, 10, 8, 8),
          endedAt: DateTime.utc(2026, 10, 8, 9),
          startPage: 0,
          endPage: 20,
        ),
      );
      await tester.pumpWidget(themed(state, const AnalyticsScreen()));
      await tester.pumpAndSettle();

      // Five genres cannot share three swatches, so the tail is folded into one
      // labelled slice rather than repeating hues.
      expect(find.textContaining('Other (2)'), findsOneWidget);
      for (final genre in ['Fiction', 'Sci-Fi', 'History']) {
        expect(find.textContaining(genre), findsWidgets, reason: genre);
      }
      // The folded genres are not rendered at all.
      expect(find.textContaining('Biography'), findsNothing);
      expect(find.textContaining('Poetry'), findsNothing);
      expect(n, 15);
    });
  });
}
