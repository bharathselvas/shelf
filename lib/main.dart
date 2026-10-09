import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
// The composition root is the only application-level place allowed to know
// Supabase exists: it receives the client and injects it into repositories.
// `AuthState` is hidden because gotrue exports a type of the same name, and
// this file's `AuthState` is the application's own.
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/shelf_colors.dart';
import 'core/constants/app_spacing.dart';
import 'features/home/presentation/screens/home_screen.dart';
import 'features/shelf/presentation/screens/shelf_screen.dart';
import 'features/analytics/presentation/screens/analytics_screen.dart';
import 'features/profile/presentation/screens/profile_screen.dart';
import 'features/auth/presentation/screens/sign_in_screen.dart';
import 'app/state/auth_state.dart';
import 'app/state/shelf_state.dart';
import 'core/config/supabase_backend.dart';
import 'core/config/supabase_config.dart';
import 'data/local/local_book_content_repositories.dart';
import 'data/local/local_database.dart';
import 'data/local/local_profile_repository.dart';
import 'data/local/local_reading_goal_repository.dart';
import 'data/local/local_reading_session_repository.dart';
import 'data/local/local_settings_repository.dart';
import 'data/local/local_shelf_repository.dart';
import 'data/transfer/shelf_transfer_service.dart';
import 'data/google_books/google_books_book_repository.dart';
import 'data/supabase/supabase_auth_repository.dart';
import 'data/supabase/supabase_book_repository.dart';
import 'data/supabase/supabase_profile_repository.dart';
import 'data/supabase/supabase_shelf_repository.dart';
import 'domain/repositories/profile_repository.dart';

/// Composition root: chooses the backend, builds the application state once
/// and hands it to the widget tree. Widgets never construct repositories
/// themselves, and no screen ever asks whether Supabase is configured — that
/// decision lives here and only here.
///
/// The UI never knows which backend is active; only this file does.

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  try {
    final backend = _resolveBackend();

    switch (backend) {
      case _Backend.local:
        // DEFAULT. Local-first: no account, no internet, no Supabase config.
        final state = await _buildLocalState();
        await state.init();
        runApp(ShelfApp(state: state));
      case _Backend.mock:
        // Mock mode was removed: production runs local or Supabase only.
        // Use the local backend (default) for development instead.
        throw const SupabaseConfigException(
          'SHELF_BACKEND=mock was removed. Use "local" (default) or "supabase".',
        );
      case _Backend.supabase:
        // Explicit opt-in only. Never entered merely because Supabase
        // configuration values happen to be present.
        final config = SupabaseConfig.tryLoad();
        if (config == null) {
          throw StateError(
            'SHELF_BACKEND=supabase but Supabase is not configured.',
          );
        }
        final client = await SupabaseBackend.initialize(config);
        final auth = AuthState(SupabaseAuthRepository(client));
        unawaited(auth.start());
        runApp(ShelfAuthApp(auth: auth, client: client));
    }
  } on Object catch (error) {
    runApp(ShelfStartupFailureApp(error: error));
  }
}

/// Which backend the composition root should wire.
enum _Backend { local, mock, supabase }

/// `--dart-define=SHELF_BACKEND=supabase` opts in to the cloud backend; the
/// default — with no define at all — is [_Backend.local].
_Backend _resolveBackend() {
  const raw = String.fromEnvironment('SHELF_BACKEND', defaultValue: 'local');
  switch (raw.trim().toLowerCase()) {
    case 'mock':
      return _Backend.mock;
    case 'supabase':
      return _Backend.supabase;
    case 'local':
    default:
      return _Backend.local;
  }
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

/// Builds the application state for an authenticated Supabase reader.
///
/// Ownership still comes from the Supabase session: the repositories derive it
/// from `auth.uid()`, which is the same `auth.users.id` the Phase 3.2 trigger
/// wrote into `profiles`. Nothing here passes a user id, and a failure to read
/// the profile surfaces through [ShelfState.initError] rather than inventing a
/// reader.
Future<ShelfState> _buildAuthenticatedState(SupabaseClient client) async {
  final ProfileRepository profileRepository = SupabaseProfileRepository(client);
  return ShelfState(
    shelfRepository: SupabaseShelfRepository(client),
    bookRepository: SupabaseBookRepository(client),
    profile: await profileRepository.getProfile(),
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
                  Icons.cloud_off_outlined,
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

/// Authenticated/unauthenticated router for a Supabase-configured build.
///
/// One place decides which app the reader sees, from the Supabase session:
/// loading shows nothing decisive, signed out shows Google sign-in, and signed
/// in builds the real Shelf. No screen below ever checks whether anyone is
/// signed in.
///
/// The authenticated subtree is rebuilt per reader, and [ShelfState] is
/// disposed with it, so one reader's library can never linger on screen or in
/// memory after they sign out.
class ShelfAuthApp extends StatefulWidget {
  const ShelfAuthApp({super.key, required this.auth, required this.client});

  final AuthState auth;
  final SupabaseClient client;

  @override
  State<ShelfAuthApp> createState() => _ShelfAuthAppState();
}

class _ShelfAuthAppState extends State<ShelfAuthApp> {
  @override
  Widget build(BuildContext context) {
    return AuthScope(
      state: widget.auth,
      child: AnimatedBuilder(
        animation: widget.auth,
        builder: (context, _) {
          final home = switch (widget.auth.status) {
            AuthStatus.loading => const _AuthLoadingScreen(),
            AuthStatus.unauthenticated => const SignInScreen(),
            AuthStatus.authenticated => _AuthenticatedHome(
              // Keying by user id guarantees a different reader never sees the
              // previous reader's already-built state.
              key: ValueKey(widget.auth.userId),
              client: widget.client,
            ),
          };

          return MaterialApp(
            title: 'Shelf',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            home: home,
          );
        },
      ),
    );
  }
}

/// Signed-in entry point: resolves the reader's profile, then hands off to the
/// ordinary Shelf app.
///
/// Building the profile is asynchronous, so this is where a signed-in reader
/// waits. A failure here is a genuine problem (the Phase 3.2 trigger should
/// have created the profile) and is reported rather than papered over.
class _AuthenticatedHome extends StatefulWidget {
  const _AuthenticatedHome({super.key, required this.client});

  final SupabaseClient client;

  @override
  State<_AuthenticatedHome> createState() => _AuthenticatedHomeState();
}

class _AuthenticatedHomeState extends State<_AuthenticatedHome> {
  late Future<ShelfState> _state;

  @override
  void initState() {
    super.initState();
    _state = _build();
  }

  Future<ShelfState> _build() async {
    final state = await _buildAuthenticatedState(widget.client);
    await state.init();
    return state;
  }

  void _retry() => setState(() => _state = _build());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ShelfState>(
      future: _state,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _ProfileLoadFailureScreen(error: snapshot.error!, onRetry: _retry);
        }
        final state = snapshot.data;
        if (state == null) return const _AuthLoadingScreen();
        // Disposed with this subtree, so signing out drops the reader's
        // cached library along with it.
        return ShelfApp(state: state);
      },
    );
  }
}

/// Neutral waiting state for session restoration. Shows no sign-in UI, so a
/// returning reader never sees a flash of the signed-out screen.
class _AuthLoadingScreen extends StatelessWidget {
  const _AuthLoadingScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: CircularProgressIndicator()),
    );
  }
}

/// Signed in, but the reader's profile could not be read.
///
/// The Phase 3.2 signup trigger creates the `profiles` row, so this should not
/// happen for a normal Google sign-in. When it does the reader is stuck rather
/// than signed out, so the screen offers a retry instead of silently sending
/// them back to sign in.
class _ProfileLoadFailureScreen extends StatelessWidget {
  final Object error;
  final VoidCallback onRetry;

  const _ProfileLoadFailureScreen({required this.error, required this.onRetry});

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
                  Icons.person_off_outlined,
                  size: 56,
                  color: context.c.navInactive,
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'Could not load your profile',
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
                  onPressed: onRetry,
                  child: const Text('Retry'),
                ),
                const SizedBox(height: AppSpacing.md),
                TextButton(
                  // Signing out is the escape hatch: it clears the session, so
                  // a stuck profile cannot trap the reader in this state.
                  onPressed: () => AuthScope.read(context).signOut(),
                  child: const Text('Sign out'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Startup failure app, shown when Supabase itself could not be used.
///
/// Reached for malformed configuration or a failed client initialization. Being
/// merely signed out is *not* an error and is handled by [SignInScreen] instead.
class ShelfStartupFailureApp extends StatelessWidget {
  final Object error;

  const ShelfStartupFailureApp({super.key, required this.error});

  @override
  Widget build(BuildContext context) {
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
                  const Icon(
                    Icons.person_off_outlined,
                    size: 56,
                    color: AppColors.navInactive,
                  ),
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

  final List<Widget> _screens = const [
    HomeScreen(),
    ShelfScreen(),
    AnalyticsScreen(),
    ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: _screens,
      ),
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

  const _ShelfBottomNav({
    required this.selectedIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          top: BorderSide(
            color: theme.dividerColor,
            width: 1,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: AppSpacing.bottomNavHeight,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _NavItem(
                icon: Icons.home_outlined,
                activeIcon: Icons.home,
                label: 'Home',
                isSelected: selectedIndex == 0,
                onTap: () => onTap(0),
              ),
              _NavItem(
                icon: Icons.book_outlined,
                activeIcon: Icons.book,
                label: 'Shelf',
                isSelected: selectedIndex == 1,
                onTap: () => onTap(1),
              ),
              _NavItem(
                icon: Icons.bar_chart_outlined,
                activeIcon: Icons.bar_chart,
                label: 'Analytics',
                isSelected: selectedIndex == 2,
                onTap: () => onTap(2),
              ),
              _NavItem(
                icon: Icons.person_outline,
                activeIcon: Icons.person,
                label: 'Profile',
                isSelected: selectedIndex == 3,
                onTap: () => onTap(3),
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
    final activeColor = AppColors.navActive;
    final inactiveColor = colors.navInactive;

    // The nav bar has no visible text labels by design, so the label is exposed
    // to screen readers via the semantic label instead.
    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 60,
          height: AppSpacing.bottomNavHeight,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                isSelected ? activeIcon : icon,
                color: isSelected ? activeColor : inactiveColor,
                size: 24,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
