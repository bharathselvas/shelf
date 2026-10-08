import 'package:flutter/material.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../app/state/shelf_state.dart';
import '../../../../domain/models/shelf_book.dart';
import '../../../../domain/models/user_profile.dart';
import '../../../book/presentation/screens/book_detail_screen.dart';
import '../../../session/presentation/screens/reading_history_screen.dart';
import '../../../settings/presentation/screens/settings_screen.dart';

/// Profile shows the reader plus statistics derived from the real library.
///
/// Every number here is computed from the shelf, so nothing is invented.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final shelf = ShelfScope.of(context);
    final user = shelf.profile;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Avatar + name section
              _ProfileHeader(user: user),

              // Stats row — all derived from the library
              _StatsRow(shelf: shelf),
              const SizedBox(height: AppSpacing.xxl),
              const Divider(color: AppColors.divider),

              // Currently Reading
              _CurrentlyReadingSection(shelf: shelf),

              const Divider(color: AppColors.divider),
              const SizedBox(height: AppSpacing.xl),

              // Reading Goal
              _ReadingGoalSection(shelf: shelf),

              const SizedBox(height: AppSpacing.xxl),
              const Divider(color: AppColors.divider),

              // Preferences — every row does something real
              _PreferencesSection(),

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
              backgroundColor: AppColors.primaryLight,
              backgroundImage: NetworkImage(user.avatarUrl),
              onBackgroundImageError: (_, _) {},
              child: null,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(user.name, style: AppTextStyles.headlineLarge),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Reading since ${user.memberSince}',
              style: AppTextStyles.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  final ShelfState shelf;

  const _StatsRow({required this.shelf});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.screenPadding,
      ),
      child: Row(
        children: [
          _StatItem(
            value: '${shelf.finishedBooks.length}',
            label: 'FINISHED',
          ),
          const _VDivider(),
          _StatItem(
            value: '${shelf.readingBooks.length}',
            label: 'READING',
          ),
          const _VDivider(),
          _StatItem(
            value: _formatPages(shelf.totalPagesRead),
            label: 'PAGES READ',
          ),
        ],
      ),
    );
  }

  static String _formatPages(int pages) {
    if (pages >= 1000) return '${(pages / 1000).toStringAsFixed(1)}K';
    return '$pages';
  }
}

class _StatItem extends StatelessWidget {
  final String value;
  final String label;

  const _StatItem({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: AppTextStyles.headlineLarge),
          ),
          const SizedBox(height: AppSpacing.xs),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: AppTextStyles.sectionHeader.copyWith(fontSize: 10),
            ),
          ),
        ],
      ),
    );
  }
}

class _VDivider extends StatelessWidget {
  const _VDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 36,
      color: AppColors.divider,
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
    );
  }
}

class _CurrentlyReadingSection extends StatelessWidget {
  final ShelfState shelf;

  const _CurrentlyReadingSection({required this.shelf});

  @override
  Widget build(BuildContext context) {
    final book = shelf.currentlyReading;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenPadding,
        AppSpacing.xl,
        AppSpacing.screenPadding,
        AppSpacing.xl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('CURRENTLY READING', style: AppTextStyles.sectionHeader),
          const SizedBox(height: AppSpacing.md),
          if (book == null)
            Text(
              'Nothing in progress right now.',
              style: AppTextStyles.bodyMedium,
            )
          else
            _CurrentBookCard(book: book),
        ],
      ),
    );
  }
}

class _CurrentBookCard extends StatelessWidget {
  final ShelfBook book;

  const _CurrentBookCard({required this.book});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => BookDetailScreen(book: book)),
      ),
      borderRadius: BorderRadius.circular(AppRadii.lg),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(AppRadii.lg),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.sm),
              child: Image.network(
                book.coverUrl,
                width: 44,
                height: 60,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  width: 44,
                  height: 60,
                  color: AppColors.primaryLight,
                  child: const Icon(
                    Icons.book,
                    size: 20,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    book.title,
                    style: AppTextStyles.titleMedium.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(book.author, style: AppTextStyles.bodySmall),
                  const SizedBox(height: AppSpacing.sm),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(100),
                    child: LinearProgressIndicator(
                      value: book.progressPercent,
                      minHeight: 3,
                      backgroundColor: AppColors.progressTrack,
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        AppColors.progressBar,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    '${book.progressPercentInt}% read',
                    style: AppTextStyles.caption,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReadingGoalSection extends StatelessWidget {
  final ShelfState shelf;

  const _ReadingGoalSection({required this.shelf});

  @override
  Widget build(BuildContext context) {
    final goal = shelf.readingGoal;
    final done = shelf.finishedBooks.length;
    final progress = goal > 0 ? (done / goal).clamp(0.0, 1.0) : 0.0;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.screenPadding,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('READING GOAL', style: AppTextStyles.sectionHeader),
          const SizedBox(height: AppSpacing.lg),
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.border),
              borderRadius: BorderRadius.circular(AppRadii.lg),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 56,
                  height: 56,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CircularProgressIndicator(
                        value: progress,
                        strokeWidth: 5,
                        backgroundColor: AppColors.progressTrack,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          AppColors.primary,
                        ),
                      ),
                      Text(
                        '${(progress * 100).round()}%',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$done of $goal books',
                        style: AppTextStyles.headlineSmall,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        _remainingLabel(done, goal),
                        style: AppTextStyles.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Derived from the real numbers rather than a hardcoded promise.
  static String _remainingLabel(int done, int goal) {
    final left = goal - done;
    if (left <= 0) return 'Goal reached';
    return '$left to go';
  }
}

class _PreferencesSection extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final shelf = ShelfScope.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.screenPadding,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: AppSpacing.xl),
          Text('PREFERENCES', style: AppTextStyles.sectionHeader),
          const SizedBox(height: AppSpacing.md),
          _PrefRow(
            label: 'Appearance',
            icon: Icons.palette_outlined,
            onTap: () => _openSettings(context),
          ),
          _PrefRow(
            label: 'Reading goal',
            icon: Icons.flag_outlined,
            onTap: () => _openSettings(context),
          ),
          // Reading history lives behind a row rather than a fifth tab, so the
          // existing navigation is untouched. Hidden entirely on a backend with
          // no session storage, since it would always be empty.
          if (shelf.sessionsSupported)
            _PrefRow(
              label: 'Reading history',
              icon: Icons.history_rounded,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ReadingHistoryScreen()),
              ),
            ),
        ],
      ),
    );
  }

  static void _openSettings(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );
  }
}

class _PrefRow extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const _PrefRow({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // Phase 0 found `icon` was accepted but never rendered.
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.divider)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: AppColors.textSecondary),
            const SizedBox(width: AppSpacing.md),
            Text(label, style: AppTextStyles.bodyLarge),
            const Spacer(),
            const Icon(
              Icons.chevron_right,
              size: 20,
              color: AppColors.textTertiary,
            ),
          ],
        ),
      ),
    );
  }
}