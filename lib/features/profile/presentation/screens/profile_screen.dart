import 'package:flutter/material.dart';

import '../../../../app/state/shelf_state.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../book/presentation/screens/book_detail_screen.dart';
import '../../../../domain/models/user_profile.dart';
import '../../../goals/presentation/screens/goals_screen.dart';
import '../../../session/presentation/screens/reading_history_screen.dart';
import '../../../settings/presentation/screens/settings_screen.dart';
import '../widgets/profile_dashboard.dart';

/// Profile: the reader, their real reading statistics, and where to go next.
///
/// Every number on this screen is derived from the shelf and from recorded
/// sessions. Nothing is sampled, and there is no account — Shelf is local-first,
/// so "profile" means the reader's own identity and history, not a login.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final shelf = ShelfScope.of(context);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ProfileHeader(user: shelf.profile),

              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.screenPadding,
                ),
                child: const ProfileDashboard(),
              ),

              const SizedBox(height: AppSpacing.xxl),
              Divider(height: 1, color: c.divider),
              const SizedBox(height: AppSpacing.xl),

              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.screenPadding,
                ),
                child: _PreferencesSection(),
              ),

              const SizedBox(height: AppSpacing.xxxl),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  final UserProfile user;

  const _ProfileHeader({required this.user});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(
        top: AppSpacing.xxxl,
        bottom: AppSpacing.xxl,
      ),
      child: Center(
        child: Column(
          children: [
            CircleAvatar(
              radius: 44,
              backgroundColor: c.primaryContainer,
              backgroundImage: NetworkImage(user.avatarUrl),
              onBackgroundImageError: (_, _) {},
              child: null,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              user.name,
              style: AppTextStyles.headlineLarge.copyWith(color: c.ink),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Reading since ${user.memberSince}',
              style: AppTextStyles.bodySmall.copyWith(color: c.inkSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

/// Navigation to the reader's data and preferences. Every row opens something
/// real, and rows for features a backend does not have are hidden rather than
/// shown as dead controls.
class _PreferencesSection extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final shelf = ShelfScope.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'LIBRARY',
          style: AppTextStyles.sectionHeader.copyWith(color: c.inkSecondary),
        ),
        const SizedBox(height: AppSpacing.md),
        if (shelf.currentlyReading case final book?)
          _PrefRow(
            label: 'Currently reading: ${book.title}',
            icon: Icons.menu_book_outlined,
            subtitle: book.progressLabel,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => BookDetailScreen(book: book)),
            ),
          ),
        if (shelf.sessionsSupported)
          _PrefRow(
            label: 'Reading history',
            icon: Icons.history_rounded,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ReadingHistoryScreen()),
            ),
          ),
        if (shelf.libraryContentSupported)
          _PrefRow(
            label: 'Reading goals',
            icon: Icons.flag_outlined,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const GoalsScreen()),
            ),
          ),
        _PrefRow(
          label: 'Settings',
          icon: Icons.palette_outlined,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const SettingsScreen()),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          'Shelf keeps everything on this device. There is no account and '
          'nothing is uploaded.',
          style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
        ),
      ],
    );
  }
}

class _PrefRow extends StatelessWidget {
  final String label;
  final IconData icon;
  final String? subtitle;
  final VoidCallback onTap;

  const _PrefRow({
    required this.label,
    required this.icon,
    this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.border)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: c.inkSecondary),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodyLarge.copyWith(color: c.ink),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: AppTextStyles.caption.copyWith(
                        color: c.inkTertiary,
                      ),
                    ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 20, color: c.inkTertiary),
          ],
        ),
      ),
    );
  }
}