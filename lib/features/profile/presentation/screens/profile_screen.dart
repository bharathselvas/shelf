import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../mock/mock_user.dart';
import '../../../../mock/mock_books.dart';
import '../../../../mock/models/user_profile.dart';
import '../../../settings/presentation/screens/settings_screen.dart';
import '../../../book/presentation/screens/book_detail_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = MockUser.profile;

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Avatar + name section
              _ProfileHeader(user: user),

              // Stats row
              _StatsRow(user: user),
              const SizedBox(height: AppSpacing.xxl),
              const Divider(color: AppColors.divider),

              // Currently Reading section
              _CurrentlyReadingSection(),

              const Divider(color: AppColors.divider),
              const SizedBox(height: AppSpacing.xl),

              // Reading Goal section
              _ReadingGoalSection(user: user),

              const SizedBox(height: AppSpacing.xxl),
              const Divider(color: AppColors.divider),

              // Account & Preferences section
              _AccountSection(context: context),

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
      padding: const EdgeInsets.fromLTRB(0, 32, 0, 24),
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
            const SizedBox(height: 14),
            Text(user.name, style: AppTextStyles.headlineLarge),
            const SizedBox(height: 4),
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
  final UserProfile user;
  const _StatsRow({required this.user});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenPadding),
      child: Row(
        children: [
          _StatItem(
              value: '${user.booksRead}', label: 'BOOKS READ'),
          _Divider(),
          _StatItem(
              value: _formatPages(user.totalPages), label: 'PAGES'),
          _Divider(),
          _StatItem(
              value: '${user.currentStreakDays} days', label: 'STREAK'),
        ],
      ),
    );
  }

  String _formatPages(int pages) {
    if (pages >= 1000) {
      return '${(pages / 1000).toStringAsFixed(1)}K';
    }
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
          Text(value, style: AppTextStyles.headlineLarge),
          const SizedBox(height: 4),
          Text(label, style: AppTextStyles.sectionHeader.copyWith(fontSize: 10)),
        ],
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 36,
      color: AppColors.divider,
      margin: const EdgeInsets.symmetric(horizontal: 8),
    );
  }
}

class _CurrentlyReadingSection extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final book = MockBooks.currentlyReading;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.screenPadding, 20, AppSpacing.screenPadding, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('CURRENTLY READING',
              style: AppTextStyles.sectionHeader.copyWith(fontSize: 11)),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => BookDetailScreen(book: book),
              ),
            ),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.border),
                borderRadius: BorderRadius.circular(AppRadii.lg),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.network(
                      book.coverUrl,
                      width: 44,
                      height: 60,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        width: 44,
                        height: 60,
                        color: AppColors.primaryLight,
                        child: const Icon(Icons.book,
                            size: 20, color: AppColors.primary),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(book.title,
                            style: AppTextStyles.titleMedium.copyWith(
                                fontWeight: FontWeight.w600)),
                        const SizedBox(height: 2),
                        Text(book.author,
                            style: AppTextStyles.bodySmall),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(100),
                          child: LinearProgressIndicator(
                            value: book.progressPercent,
                            minHeight: 3,
                            backgroundColor: AppColors.progressTrack,
                            valueColor: const AlwaysStoppedAnimation<Color>(
                                AppColors.progressBar),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${(book.progressPercent * 100).toStringAsFixed(0)}% read',
                          style: AppTextStyles.caption,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReadingGoalSection extends StatelessWidget {
  final UserProfile user;
  const _ReadingGoalSection({required this.user});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('2026 READING GOAL',
              style: AppTextStyles.sectionHeader.copyWith(fontSize: 11)),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.border),
              borderRadius: BorderRadius.circular(AppRadii.lg),
            ),
            child: Row(
              children: [
                // Circular progress
                SizedBox(
                  width: 56,
                  height: 56,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CircularProgressIndicator(
                        value: user.goalProgress.clamp(0.0, 1.0),
                        strokeWidth: 5,
                        backgroundColor: AppColors.progressTrack,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                            AppColors.primary),
                      ),
                      Text(
                        '${(user.goalProgress * 100).toInt()}%',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${user.booksCompletedThisYear} of ${user.readingGoal} books',
                        style: AppTextStyles.headlineSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'On track to finish 3 weeks early',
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
}

class _AccountSection extends StatelessWidget {
  final BuildContext context;
  const _AccountSection({required this.context});

  @override
  Widget build(BuildContext context) {
    final items = [
      ('Notifications', Icons.notifications_outlined),
      ('Reading reminders', Icons.alarm_outlined),
      ('Display preferences', Icons.palette_outlined),
      ('Export data', Icons.download_outlined),
      ('About', Icons.info_outlined),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: AppSpacing.xl),
          Text('ACCOUNT & PREFERENCES',
              style: AppTextStyles.sectionHeader.copyWith(fontSize: 11)),
          const SizedBox(height: 12),
          ...items.map((item) => _PrefRow(
                label: item.$1,
                icon: item.$2,
                onTap: () {
                  if (item.$1 == 'Notifications' ||
                      item.$1 == 'Reading reminders' ||
                      item.$1 == 'Display preferences' ||
                      item.$1 == 'Export data' ||
                      item.$1 == 'About') {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const SettingsScreen(),
                      ),
                    );
                  }
                },
              )),
        ],
      ),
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
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.divider)),
        ),
        child: Row(
          children: [
            Text(label, style: AppTextStyles.bodyLarge),
            const Spacer(),
            const Icon(Icons.chevron_right,
                size: 20, color: AppColors.textTertiary),
          ],
        ),
      ),
    );
  }
}
