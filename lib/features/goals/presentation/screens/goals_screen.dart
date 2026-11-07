import 'package:flutter/material.dart';

import '../../../../app/state/shelf_state.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../domain/models/reading_goal.dart';
import '../../../shared/presentation/widgets/load_failure.dart';
import '../../../shared/presentation/widgets/shelf_content_frame.dart';
import '../widgets/goal_editor.dart';

/// Reading goals: books per year, books per month and pages per month.
///
/// Every number on this screen is derived — books finished from the shelf,
/// pages from recorded sessions — so progress moves because reading happened,
/// never because a counter was incremented.
class GoalsScreen extends StatefulWidget {
  const GoalsScreen({super.key});

  @override
  State<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends State<GoalsScreen> {
  int _revision = 0;
  late Future<List<GoalProgress>> _progress;

  @override
  void initState() {
    super.initState();
    _progress = _load();
  }

  Future<List<GoalProgress>> _load() => ShelfScope.read(context).goalProgress();

  void _reload() => setState(() {
    _revision++;
    _progress = _load();
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final shelf = ShelfScope.of(context);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.sm,
                AppSpacing.md,
                AppSpacing.screenPadding,
                0,
              ),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 20,
                    ),
                    tooltip: 'Back',
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Reading Goals',
                      style: AppTextStyles.headlineLarge.copyWith(
                        fontSize: 22,
                        color: c.ink,
                      ),
                    ),
                  ),
                  if (shelf.libraryContentSupported)
                    IconButton(
                      onPressed: _openEditor,
                      icon: const Icon(Icons.add),
                      tooltip: 'Add a reading goal',
                    ),
                ],
              ),
            ),
            Expanded(
              child: FutureBuilder<List<GoalProgress>>(
                key: ValueKey(_revision),
                future: _progress,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    // A failed read is not "no goals". Showing the empty state
                    // here would tell a reader who has a 50-book target that
                    // they have none, and offer them an "Add" button.
                    return LoadFailure(
                      message: 'Your goals could not be loaded.',
                      onRetry: _reload,
                    );
                  }
                  final goals = snapshot.data ?? const <GoalProgress>[];
                  if (goals.isEmpty) {
                    return ShelfContentFrame(
                      child: _EmptyGoals(onAdd: _openEditor),
                    );
                  }

                  return RefreshIndicator(
                    onRefresh: () async => _reload(),
                    child: ShelfContentFrame(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.screenPadding,
                          AppSpacing.xl,
                          AppSpacing.screenPadding,
                          AppSpacing.xxxl,
                        ),
                        children: [
                          Text(
                            'Progress is counted from books you have finished and '
                            'sessions you have recorded.',
                            style: AppTextStyles.bodySmall.copyWith(
                              color: c.inkSecondary,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          for (final progress in goals)
                            GoalProgressCard(
                              progress: progress,
                              onEdit: () =>
                                  _openEditor(existing: progress.goal),
                              onDelete: () => _confirmDelete(progress.goal),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openEditor({ReadingGoal? existing}) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => GoalEditorSheet(
        existing: existing,
        nowLocal: ShelfScope.read(context).nowLocal,
        onSubmit: (type, target, year, month) async {
          final shelf = ShelfScope.read(context);
          final ok = await shelf.saveGoal(
            type: type,
            target: target,
            year: year,
            month: month,
          );
          if (!ok) return shelf.lastFailureMessage;
          if (!mounted) return null;
          Navigator.pop(context, true);
          return null;
        },
      ),
    );
    if (saved == true) _reload();
  }

  Future<void> _confirmDelete(ReadingGoal goal) async {
    final c = context.c;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this goal?'),
        content: Text(
          'Your ${goal.type.label.toLowerCase()} goal for '
          '${goal.type.isMonthly ? '${goal.month}/${goal.year}' : '${goal.year}'} '
          'will be removed. Your reading history is not affected.',
          style: AppTextStyles.bodyMedium.copyWith(color: c.inkSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: c.danger),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final shelf = ShelfScope.read(context);
    final ok = await shelf.deleteGoal(goal.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok ? 'Goal deleted' : shelf.lastFailureMessage ?? 'Not deleted',
        ),
      ),
    );
    _reload();
  }
}

class _EmptyGoals extends StatelessWidget {
  final VoidCallback onAdd;

  const _EmptyGoals({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxxl),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.flag_outlined, size: 48, color: c.inkTertiary),
            const SizedBox(height: AppSpacing.md),
            Text(
              'No goals set yet',
              style: AppTextStyles.headlineSmall.copyWith(color: c.ink),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Set a target for books per year, books per month or pages per '
              'month. Progress is counted from what you actually read.',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMedium.copyWith(color: c.inkSecondary),
            ),
            const SizedBox(height: AppSpacing.xl),
            ElevatedButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Set a goal'),
            ),
          ],
        ),
      ),
    );
  }
}
