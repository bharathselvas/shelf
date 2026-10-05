import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
// The composition root is the only application-level place allowed to know
// Supabase exists: it receives the client and injects it into repositories.
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'core/constants/app_spacing.dart';
import 'features/home/presentation/screens/home_screen.dart';
import 'features/shelf/presentation/screens/shelf_screen.dart';
import 'features/analytics/presentation/screens/analytics_screen.dart';
import 'features/profile/presentation/screens/profile_screen.dart';
import 'app/state/shelf_state.dart';
import 'core/config/supabase_backend.dart';
import 'core/config/supabase_config.dart';
import 'data/mock/mock_book_repository.dart';
import 'data/mock/mock_profile_repository.dart';
import 'data/mock/mock_shelf_repository.dart';
import 'data/supabase/supabase_book_repository.dart';
import 'data/supabase/supabase_profile_repository.dart';
import 'data/supabase/supabase_shelf_repository.dart';
import 'domain/repositories/profile_repository.dart';

/// Composition root: chooses the backend, builds the application state once
/// and hands it to the widget tree. Widgets never construct repositories
/// themselves, and no screen ever asks whether Supabase is configured — that
/// decision lives here and only here.
///
/// Selection:
/// ```text
/// Supabase configured  -> Supabase repositories
/// Supabase absent      -> in-memory mock repositories
/// ```
///
/// The mocks are never deleted and remain the default for unconfigured builds,
/// local UI development and tests.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  try {
    final state = await _buildApplicationState();
    await state.init();
    runApp(ShelfApp(state: state));
  } on Object catch (error) {
    // Startup could not produce a usable state: malformed configuration, or a
    // configured backend the app has no identity for yet. Reported explicitly
    // rather than by inventing a reader, and never by quietly falling back to
    // mock data — a configured backend serving fake books would be worse than
    // an honest error.
    runApp(ShelfStartupFailureApp(error: error));
  }
}

/// Builds the application state for whichever backend is configured.
///
/// The profile is read here because [ShelfState] takes its identity at
/// construction. A configured backend needs an authenticated session, which
/// Phase 3.4 provides; until then the Supabase profile repository refuses
/// unauthenticated access rather than substituting a placeholder identity.
Future<ShelfState> _buildApplicationState() async {
  final client = await _initSupabaseIfConfigured();

  if (client == null) {
    const profileRepository = MockProfileRepository();
    return ShelfState(
      shelfRepository: MockShelfRepository(),
      bookRepository: MockBookRepository(),
      profile: await profileRepository.getProfile(),
    );
  }

  final ProfileRepository profileRepository = SupabaseProfileRepository(client);
  return ShelfState(
    shelfRepository: SupabaseShelfRepository(client),
    bookRepository: SupabaseBookRepository(client),
    profile: await profileRepository.getProfile(),
  );
}

/// Initializes the Supabase infrastructure boundary when local configuration
/// is present and returns the client to build repositories from.
///
/// Returns `null` when unconfigured, which is normal: the app then keeps
/// running on the in-memory backend. Malformed configuration fails fast with
/// a developer-facing error (values never logged).
Future<SupabaseClient?> _initSupabaseIfConfigured() async {
  final config = SupabaseConfig.tryLoad();
  if (config == null) {
    debugPrint(
      'Supabase is not configured — running with the in-memory backend. '
      'See README "Supabase setup" to configure it.',
    );
    return null;
  }
  final client = await SupabaseBackend.initialize(config);
  debugPrint('Supabase backend initialized; using Supabase repositories.');
  return client;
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
                const Icon(
                  Icons.cloud_off_outlined,
                  size: 56,
                  color: AppColors.navInactive,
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

/// Startup failure app, shown when no application state could be built at all.
///
/// Reached when Supabase is configured but the app has no usable identity yet —
/// the repositories refuse unauthenticated access by design, so there is no
/// reader to render. It deliberately does not offer a way to continue with
/// mock data: silently swapping backends under a configured app would show
/// invented books as if they were real ones. Sign-in arrives with Phase 3.4.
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
    final activeColor = AppColors.navActive;
    final inactiveColor = AppColors.navInactive;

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
