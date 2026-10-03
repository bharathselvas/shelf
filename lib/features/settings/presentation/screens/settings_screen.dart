import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/constants/app_spacing.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  // Appearance selection — mock only
  int _appearanceIndex = 0; // 0=Light, 1=Dark, 2=Dynamic
  final List<String> _appearances = ['Light', 'Dark', 'Dynamic'];
  final List<String> _appearanceSubtitles = [
    '',
    '',
    'Matches your current book\'s cover',
  ];

  // Reading goal mock
  int _readingGoal = 24;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundLight,
      body: SafeArea(
        child: Column(
          children: [
            // App bar
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back_ios_new_rounded,
                        size: 20, color: AppColors.textPrimary),
                  ),
                  const SizedBox(width: 4),
                  Text('Settings',
                      style: AppTextStyles.headlineMedium.copyWith(
                          fontWeight: FontWeight.w700)),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),

            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // APPEARANCE section
                    _SectionHeader(label: 'APPEARANCE'),

                    ..._appearances.asMap().entries.map((entry) {
                      final i = entry.key;
                      final name = entry.value;
                      final subtitle = _appearanceSubtitles[i];
                      final isSelected = i == _appearanceIndex;

                      return _SettingsRow(
                        label: name,
                        subtitle: subtitle.isNotEmpty ? subtitle : null,
                        trailing: isSelected
                            ? const Icon(Icons.check,
                                size: 20, color: AppColors.primary)
                            : null,
                        onTap: () =>
                            setState(() => _appearanceIndex = i),
                      );
                    }),

                    const SizedBox(height: AppSpacing.xxl),

                    // GENERAL section
                    _SectionHeader(label: 'GENERAL'),

                    // Reading Goal
                    _SettingsRow(
                      label: 'Reading Goal',
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$_readingGoal books',
                            style: AppTextStyles.bodyMedium.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.chevron_right,
                              size: 20, color: AppColors.textTertiary),
                        ],
                      ),
                      onTap: () => _showReadingGoalPicker(context),
                    ),

                    _SettingsRow(
                      label: 'Notifications',
                      trailing: const Icon(Icons.chevron_right,
                          size: 20, color: AppColors.textTertiary),
                      onTap: () {},
                    ),

                    _SettingsRow(
                      label: 'Data & Export',
                      trailing: const Icon(Icons.chevron_right,
                          size: 20, color: AppColors.textTertiary),
                      onTap: () {},
                    ),

                    _SettingsRow(
                      label: 'About',
                      trailing: const Icon(Icons.chevron_right,
                          size: 20, color: AppColors.textTertiary),
                      onTap: () {},
                    ),

                    const SizedBox(height: AppSpacing.xxxl),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showReadingGoalPicker(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) {
        int tempGoal = _readingGoal;
        return StatefulBuilder(
          builder: (ctx, setLocal) => Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Reading Goal', style: AppTextStyles.headlineMedium),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _StepBtn(
                        icon: Icons.remove,
                        onTap: () {
                          if (tempGoal > 1) setLocal(() => tempGoal--);
                        }),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Text('$tempGoal books',
                          style: AppTextStyles.displayMedium),
                    ),
                    _StepBtn(
                        icon: Icons.add,
                        onTap: () => setLocal(() => tempGoal++)),
                  ],
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      setState(() => _readingGoal = tempGoal);
                      Navigator.pop(ctx);
                    },
                    child: const Text('Save'),
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String label;
  const _SectionHeader({required this.label});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.screenPadding, 0, AppSpacing.screenPadding, 8),
      child: Text(
        label,
        style: AppTextStyles.sectionHeader.copyWith(fontSize: 11),
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  final String label;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback onTap;

  const _SettingsRow({
    required this.label,
    this.subtitle,
    this.trailing,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        color: Colors.transparent,
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.screenPadding, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: AppTextStyles.bodyLarge),
                  if (subtitle != null)
                    Text(subtitle!,
                        style: AppTextStyles.caption),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

class _StepBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _StepBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 20, color: AppColors.textPrimary),
      ),
    );
  }
}
