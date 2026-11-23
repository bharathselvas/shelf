import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import 'core/theme/app_theme.dart';
import 'core/theme/app_text_styles.dart';
import 'core/theme/shelf_colors.dart';
import 'core/constants/app_spacing.dart';
import 'features/home/presentation/screens/home_screen.dart';
import 'features/shelf/presentation/screens/shelf_screen.dart';
import 'features/analytics/presentation/screens/analytics_screen.dart';
import 'features/profile/presentation/screens/profile_screen.dart';
import 'features/quotes/presentation/screens/quotes_screen.dart';
import 'app/state/shelf_state.dart';
import 'data/local/local_book_content_repositories.dart';
import 'data/local/local_database.dart';
import 'data/local/local_profile_repository.dart';
import 'data/local/local_reading_goal_repository.dart';
import 'data/local/local_reading_session_repository.dart';
import 'data/local/local_settings_repository.dart';
import 'data/local/local_shelf_repository.dart';
import 'data/transfer/shelf_transfer_service.dart';
import 'data/google_books/google_books_book_repository.dart';

/// Composition root: builds the local application state once and hands it to
/// the widget tree. Reader data never leaves the device.

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await _startLocalApp();
  } on Object catch (error) {
    runApp(ShelfStartupFailureApp(error: error, onRetry: _startLocalApp));
  }
}

Future<void> _startLocalApp() async {
  final state = await _buildLocalState();
  await state.init();
  runApp(ShelfApp(state: state));
}

/// Local-first Shelf: SQLite repositories, no auth, durable across restarts.
///
/// Google Books provides catalogue discovery (search). Added books are
/// persisted fully in SQLite, so saved shelves work offline forever.
/// [LocalShelfRepository]/[LocalProfileRepository]/[LocalSettingsRepository]
/// own all durable state; [ShelfTransferService] provides portable
/// export/import.
Future<ShelfState> _buildLocalState() async {
  final db = await openShelfDatabase();
  final profileRepository = LocalProfileRepository(db);
  return ShelfState(
    shelfRepository: LocalShelfRepository(db),
    bookRepository: GoogleBooksBookRepository(),
    profile: await profileRepository.getProfile(),
    // Passed through so the reader can rename themselves: without it the
    // Profile screen would be stuck on the placeholder the build ships with.
    profileRepository: profileRepository,
    settingsRepository: LocalSettingsRepository(db),
    transfer: ShelfTransferService(db),
    // Reading sessions live in the same SQLite file as everything else, so
    // history is durable and works with the radio off.
    sessionRepository: LocalReadingSessionRepository(db),
    // Goals and the reader's own per-book content — notes, bookmarks, quotes
    // and ratings — are stored locally too. ShelfState validates that these are
    // supplied together, so a backend gets the whole set or none of it.
    goalRepository: LocalReadingGoalRepository(db),
    noteRepository: LocalBookNoteRepository(db),
    bookmarkRepository: LocalBookmarkRepository(db),
    quoteRepository: LocalBookQuoteRepository(db),
    reviewRepository: LocalBookReviewRepository(db),
  );
}

class ShelfApp extends StatefulWidget {
  const ShelfApp({super.key, required this.state});

  /// Application state built by the composition root in `main()`.
  final ShelfState state;

  @override
  State<ShelfApp> createState() => _ShelfAppState();
}

class _ShelfAppState extends State<ShelfApp> {
  /// Held once so the library survives rebuilds.
  late final ShelfState _state = widget.state;

  @override
  Widget build(BuildContext context) {
    return ShelfScope(state: _state, child: const _ShelfMaterialApp());
  }
}

/// Rebuilds when appearance changes so the chosen theme takes effect.
/// Shows a retryable error screen when startup initialization failed.
class _ShelfMaterialApp extends StatelessWidget {
  const _ShelfMaterialApp();

  @override
  Widget build(BuildContext context) {
    final state = ShelfScope.of(context);
    return MaterialApp(
      title: 'Shelf',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: state.appearance.themeMode,
      home: state.initError != null
          ? _InitErrorScreen(
              error: state.initError!,
              onRetry: () => state.init(),
            )
          : const ShelfRootScreen(),
    );
  }
}

/// Startup failure screen: shelf data never loaded, so tabs would lie.
class _InitErrorScreen extends StatelessWidget {
  final Object error;
  final VoidCallback onRetry;

  const _InitErrorScreen({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xxl),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.storage_outlined,
                  size: 56,
                  color: context.c.navInactive,
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'Could not load your shelf',
                  style: Theme.of(context).textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  '$error',
                  style: Theme.of(context).textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.lg),
                ElevatedButton(onPressed: onRetry, child: const Text('Retry')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Startup failure app, shown when local storage could not be opened.
class ShelfStartupFailureApp extends StatefulWidget {
  final Object error;
  final Future<void> Function() onRetry;

  const ShelfStartupFailureApp({
    super.key,
    required this.error,
    required this.onRetry,
  });

  @override
  State<ShelfStartupFailureApp> createState() => _ShelfStartupFailureAppState();
}

class _ShelfStartupFailureAppState extends State<ShelfStartupFailureApp> {
  bool _retrying = false;
  Object? _retryError;

  Future<void> _retry() async {
    setState(() {
      _retrying = true;
      _retryError = null;
    });
    try {
      await widget.onRetry();
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _retryError = error;
        _retrying = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _retryError ?? widget.error;
    return MaterialApp(
      title: 'Shelf',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xxl),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    'Shelf could not start',
                    style: Theme.of(context).textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    '$error',
                    style: Theme.of(context).textTheme.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  ElevatedButton(
                    onPressed: _retrying ? null : _retry,
                    child: _retrying
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Retry'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ShelfRootScreen extends StatefulWidget {
  const ShelfRootScreen({super.key});

  @override
  State<ShelfRootScreen> createState() => _ShelfRootScreenState();
}

class _ShelfRootScreenState extends State<ShelfRootScreen> {
  int _selectedIndex = 0;
  String? _sourceFilter;

  List<Widget> get _screens => [
    const HomeScreen(),
    ShelfScreen(
      sourceFilter: _sourceFilter,
      onClearSourceFilter: _clearSourceFilter,
    ),
    const QuotesScreen(),
    const AnalyticsScreen(),
    ProfileScreen(onOpenShelf: _openShelf, onSourceSelected: _openSource),
  ];

  void _openShelf() => setState(() => _selectedIndex = 1);

  void _openSource(String source) {
    setState(() {
      _selectedIndex = 1;
      _sourceFilter = source;
    });
  }

  void _clearSourceFilter() => setState(() => _sourceFilter = null);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: IndexedStack(index: _selectedIndex, children: _screens),
      bottomNavigationBar: _ShelfBottomNav(
        selectedIndex: _selectedIndex,
        onTap: (index) => setState(() => _selectedIndex = index),
      ),
    );
  }
}

class _ShelfBottomNav extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onTap;

  const _ShelfBottomNav({required this.selectedIndex, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final highContrast = MediaQuery.highContrastOf(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.xs,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadii.xl),
          child: Stack(
            children: [
              Positioned.fill(
                child: highContrast
                    ? ColoredBox(color: c.sheet)
                    : BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                        child: ColoredBox(color: c.navigationGlass),
                      ),
              ),
              SizedBox(
                height: AppSpacing.bottomNavHeight,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final slotWidth = constraints.maxWidth / 5;
                    return Stack(
                      children: [
                        AnimatedPositioned(
                          duration: const Duration(milliseconds: 240),
                          curve: Curves.easeInOutCubic,
                          left: selectedIndex * slotWidth + AppSpacing.xs,
                          top: AppSpacing.sm,
                          bottom: AppSpacing.sm,
                          width: slotWidth - AppSpacing.sm,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(AppRadii.pill),
                            child: highContrast
                                ? ColoredBox(color: c.primaryContainer)
                                : BackdropFilter(
                                    filter: ImageFilter.blur(
                                      sigmaX: 10,
                                      sigmaY: 10,
                                    ),
                                    child: ColoredBox(
                                      color: c.navigationIndicatorGlass,
                                    ),
                                  ),
                          ),
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: _NavItem(
                                icon: Icons.home_outlined,
                                activeIcon: Icons.home,
                                label: 'Home',
                                isSelected: selectedIndex == 0,
                                onTap: () => onTap(0),
                              ),
                            ),
                            Expanded(
                              child: _NavItem(
                                icon: Icons.book_outlined,
                                activeIcon: Icons.book,
                                label: 'Shelf',
                                isSelected: selectedIndex == 1,
                                onTap: () => onTap(1),
                              ),
                            ),
                            Expanded(
                              child: _NavItem(
                                icon: Icons.format_quote_outlined,
                                activeIcon: Icons.format_quote_rounded,
                                label: 'Quotes',
                                isSelected: selectedIndex == 2,
                                onTap: () => onTap(2),
                              ),
                            ),
                            Expanded(
                              child: _NavItem(
                                icon: Icons.bar_chart_outlined,
                                activeIcon: Icons.bar_chart,
                                label: 'Analytics',
                                isSelected: selectedIndex == 3,
                                onTap: () => onTap(3),
                              ),
                            ),
                            Expanded(
                              child: _NavItem(
                                icon: Icons.person_outline,
                                activeIcon: Icons.person,
                                label: 'Profile',
                                isSelected: selectedIndex == 4,
                                onTap: () => onTap(4),
                              ),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadii.xl),
                      border: Border.all(color: c.border),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.c;
    // Semantic, so the selected tab follows the theme. The dark palette
    // lightens its primary for contrast; a fixed light-mode constant here left
    // the active icon the wrong shade in dark mode.
    final activeColor = colors.primary;
    final inactiveColor = colors.navInactive;

    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // A full label belongs beside the selected icon only when it fits.
          // On narrow phones the icon remains discoverable through its semantic
          // label instead of shrinking the reader's text to make chrome fit.
          final labelPainter = TextPainter(
            text: TextSpan(text: label, style: AppTextStyles.labelSmall),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 1,
          )..layout();
          final labelWidth =
              22 + AppSpacing.xs + labelPainter.width + AppSpacing.sm * 2;
          final showLabel = isSelected && constraints.maxWidth >= labelWidth;
          return InkWell(
            onTap: onTap,
            child: SizedBox(
              height: AppSpacing.bottomNavHeight,
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOutCubic,
                  padding: EdgeInsets.symmetric(
                    horizontal: isSelected ? AppSpacing.sm : 0,
                    vertical: AppSpacing.sm,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isSelected ? activeIcon : icon,
                        color: isSelected ? activeColor : inactiveColor,
                        size: 22,
                      ),
                      if (showLabel) ...[
                        const SizedBox(width: AppSpacing.xs),
                        Text(
                          label,
                          maxLines: 1,
                          style: AppTextStyles.labelSmall.copyWith(
                            color: activeColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
