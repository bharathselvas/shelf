import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/cupertino.dart' show CupertinoTabView;
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'app/shell/shelf_tab_bar.dart';
import 'core/platform/haptics.dart';
import 'core/theme/app_icons.dart';
import 'core/update/update_banner.dart';
import 'core/update/update_controller.dart';
import 'core/update/update_platform.dart';
import 'core/update/update_service.dart';

import 'core/theme/app_theme.dart';
import 'core/theme/shelf_scroll_behavior.dart';
import 'core/theme/shelf_colors.dart';
import 'core/constants/app_spacing.dart';
import 'features/home/presentation/screens/home_screen.dart';
import 'features/shelf/presentation/screens/shelf_screen.dart';
import 'features/analytics/presentation/screens/analytics_screen.dart';
import 'features/profile/presentation/screens/profile_screen.dart';
import 'app/state/home_widget_sync.dart';
import 'app/state/shelf_state.dart';
import 'data/local/local_book_content_repositories.dart';
import 'data/local/local_database.dart';
import 'data/local/local_profile_repository.dart';
import 'data/local/local_reading_goal_repository.dart';
import 'data/local/local_reading_session_repository.dart';
import 'data/local/local_settings_repository.dart';
import 'data/local/local_shelf_repository.dart';
import 'data/transfer/shelf_transfer_service.dart';
import 'data/book_search_repository.dart';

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
  // The Android home-screen widget follows the library for the app's life.
  HomeWidgetSync(state).start();
  runApp(ShelfApp(state: state, updates: _buildUpdates()));
}

/// Off in store builds (`--dart-define=SHELF_UPDATES=false`, used for F-Droid),
/// where the store, not the app, delivers updates.
const bool _updatesEnabled = bool.fromEnvironment(
  'SHELF_UPDATES',
  defaultValue: true,
);

/// Android release builds only. Debug and profile builds have their own package
/// name, so installing a release from them would add a second app.
UpdateController? _buildUpdates() {
  if (!_updatesEnabled || !kReleaseMode || !Platform.isAndroid) return null;
  const platform = AndroidUpdatePlatform();
  return UpdateController(
    UpdateService(client: http.Client(), platform: platform),
    platform,
  );
}

/// Local-first Shelf: SQLite repositories, no auth, durable across restarts.
///
/// Open Library, or Google Books once the reader adds a key, provides catalogue
/// discovery (search). Added books are
/// persisted fully in SQLite, so saved shelves work offline forever.
/// [LocalShelfRepository]/[LocalProfileRepository]/[LocalSettingsRepository]
/// own all durable state; [ShelfTransferService] provides portable
/// export/import.
Future<ShelfState> _buildLocalState() async {
  final db = await openShelfDatabase();
  final profileRepository = LocalProfileRepository(db);
  return ShelfState(
    shelfRepository: LocalShelfRepository(db),
    bookRepository: BookSearchRepository(),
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
  const ShelfApp({super.key, required this.state, this.updates});

  /// Application state built by the composition root in `main()`.
  final ShelfState state;

  /// `null` where Shelf cannot update itself.
  final UpdateController? updates;

  @override
  State<ShelfApp> createState() => _ShelfAppState();
}

class _ShelfAppState extends State<ShelfApp> {
  /// Held once so the library survives rebuilds.
  late final ShelfState _state = widget.state;

  @override
  void initState() {
    super.initState();
    // After the first frame, so a slow network never delays the shelf.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final updates = widget.updates;
      if (updates != null) unawaited(updates.checkOnLaunch());
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = ShelfScope(state: _state, child: const _ShelfMaterialApp());
    final updates = widget.updates;
    return updates == null ? app : UpdateScope(updates: updates, child: app);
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
      scrollBehavior: const ShelfScrollBehavior(),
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

/// The technical text of a startup failure, hidden until asked for.
///
/// Readers get plain language first; a raw exception ("DatabaseException(...)")
/// as the headline message is alarming and meaningless to them, but worth
/// having one tap away for a bug report.
@visibleForTesting
class StartupErrorDetails extends StatefulWidget {
  const StartupErrorDetails({super.key, required this.error});

  final Object error;

  @override
  State<StartupErrorDetails> createState() => _StartupErrorDetailsState();
}

class _StartupErrorDetailsState extends State<StartupErrorDetails> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TextButton(
          onPressed: () => setState(() => _open = !_open),
          child: Text(_open ? 'Hide details' : 'Show details'),
        ),
        if (_open)
          SelectableText(
            '${widget.error}',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: context.c.inkSecondary),
          ),
      ],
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
                Icon(AppIcons.tray, size: 56, color: context.c.navInactive),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'Could not load your shelf',
                  style: Theme.of(context).textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Your books and notes are still on this device. '
                  'Try again; if this keeps happening, restart Shelf.',
                  style: Theme.of(context).textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
                StartupErrorDetails(error: error),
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
      scrollBehavior: const ShelfScrollBehavior(),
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
                    "Shelf couldn't open its storage on this device. "
                    'Nothing has been deleted. Try again; if this keeps '
                    'happening, restart your device.',
                    style: Theme.of(context).textTheme.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                  StartupErrorDetails(error: error),
                  const SizedBox(height: AppSpacing.lg),
                  ElevatedButton(
                    onPressed: _retrying ? null : _retry,
                    child: _retrying
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator.adaptive(
                              strokeWidth: 2,
                            ),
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

/// The iOS tab structure: one navigation stack per tab, so the tab bar stays
/// on screen as the reader drills into a book, and each tab remembers where
/// the reader left it.
///
/// - Tapping the selected tab pops its stack to the root; tapping it again at
///   the root scrolls that screen back to the top.
/// - Android's back gesture pops the current tab's stack first, then returns
///   to Home, and only then leaves the app.
class _ShelfRootScreenState extends State<ShelfRootScreen> {
  static const _home = 0;
  static const _shelf = 1;

  static const _items = [
    ShelfTabItem(
      label: 'Home',
      icon: AppIcons.house,
      activeIcon: AppIcons.houseFill,
    ),
    ShelfTabItem(
      label: 'Shelf',
      icon: AppIcons.book,
      activeIcon: AppIcons.bookFill,
    ),
    ShelfTabItem(
      label: 'Analytics',
      icon: AppIcons.chartBar,
      activeIcon: AppIcons.chartBarFill,
    ),
    ShelfTabItem(
      label: 'Profile',
      icon: AppIcons.person,
      activeIcon: AppIcons.personFill,
    ),
  ];

  int _selectedIndex = _home;
  final ValueNotifier<String?> _sourceFilter = ValueNotifier(null);
  final _navigators = List.generate(
    _items.length,
    (_) => GlobalKey<NavigatorState>(),
  );
  final _scrolls = List.generate(_items.length, (_) => ScrollController());
  late final _observers = List.generate(
    _items.length,
    (_) => _StackObserver(_onStackChanged),
  );

  @override
  void dispose() {
    _sourceFilter.dispose();
    for (final controller in _scrolls) {
      controller.dispose();
    }
    super.dispose();
  }

  NavigatorState? get _activeNavigator =>
      _navigators[_selectedIndex].currentState;

  void _onStackChanged() {
    // Observers fire during a navigator's own build/transition; rebuild after
    // it so the back handler sees the new stack depth.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  void _select(int index) {
    if (index == _selectedIndex) {
      final navigator = _activeNavigator;
      if (navigator != null && navigator.canPop()) {
        navigator.popUntil((route) => route.isFirst);
      } else {
        _scrollToTop(index);
      }
      return;
    }
    Haptics.selection();
    setState(() => _selectedIndex = index);
  }

  void _scrollToTop(int index) {
    final controller = _scrolls[index];
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    for (final position in controller.positions) {
      if (reduceMotion) {
        position.jumpTo(position.minScrollExtent);
      } else {
        // Fire-and-forget: a newer gesture may interrupt the animation.
        unawaited(
          position.animateTo(
            position.minScrollExtent,
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOutCubic,
          ),
        );
      }
    }
  }

  void _openShelf() {
    _navigators[_shelf].currentState?.popUntil((route) => route.isFirst);
    setState(() => _selectedIndex = _shelf);
  }

  void _openSource(String source) {
    _sourceFilter.value = source;
    _openShelf();
  }

  void _clearSourceFilter() => _sourceFilter.value = null;

  Widget _root(int index) => switch (index) {
    0 => const HomeScreen(),
    1 => ValueListenableBuilder<String?>(
      valueListenable: _sourceFilter,
      builder: (_, source, _) => ShelfScreen(
        sourceFilter: source,
        onClearSourceFilter: _clearSourceFilter,
      ),
    ),
    2 => const AnalyticsScreen(),
    _ => ProfileScreen(onOpenShelf: _openShelf, onSourceSelected: _openSource),
  };

  @override
  Widget build(BuildContext context) {
    final canPopTab = _activeNavigator?.canPop() ?? false;
    return PopScope(
      canPop: !canPopTab && _selectedIndex == _home,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (canPopTab) {
          unawaited(_activeNavigator!.maybePop());
        } else {
          setState(() => _selectedIndex = _home);
        }
      },
      child: Scaffold(
        extendBody: true,
        body: Stack(
          fit: StackFit.expand,
          children: [
            for (var i = 0; i < _items.length; i++)
              Offstage(
                offstage: i != _selectedIndex,
                child: TickerMode(
                  enabled: i == _selectedIndex,
                  child: FocusScope(
                    canRequestFocus: i == _selectedIndex,
                    // Nested navigators must not drive the system back
                    // gesture themselves; the PopScope above owns it.
                    child: NotificationListener<NavigationNotification>(
                      onNotification: (_) => true,
                      child: PrimaryScrollController(
                        controller: _scrolls[i],
                        child: CupertinoTabView(
                          navigatorKey: _navigators[i],
                          navigatorObservers: [_observers[i]],
                          builder: (_) => _root(i),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const UpdateBanner(),
            ShelfTabBar(
              items: _items,
              currentIndex: _selectedIndex,
              onTap: _select,
            ),
          ],
        ),
      ),
    );
  }
}

/// Reports any change to a tab's navigation stack.
class _StackObserver extends NavigatorObserver {
  _StackObserver(this.onChanged);

  final VoidCallback onChanged;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      onChanged();

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      onChanged();

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      onChanged();

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      onChanged();
}
