import 'package:flutter/material.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../domain/models/reading_goal.dart';
import '../../../../core/theme/app_icons.dart';

/// Editor for one reading goal.
///
/// One goal per (type, period), so this sheet edits whatever occupies that slot
/// rather than creating a second competing target. Monthly types expose the
/// month; the yearly type does not, because a year is the whole period.
///
/// A target below 1 is refused before anything is stored — a goal of zero books
/// is not a goal, and accepting it would render a progress bar that can never
/// move.
class GoalEditorSheet extends StatefulWidget {
  final ReadingGoal? existing;

  /// The reader's current local time, used to seed a new period.
  final DateTime nowLocal;

  /// Called with the chosen type and target. The period comes from the sheet's
  /// own period selection.
  ///
  /// Returns `null` on success or a reader-facing reason on refusal, so the
  /// sheet can show what went wrong instead of silently doing nothing.
  final Future<String?> Function(
    ReadingGoalType type,
    int target,
    int year,
    int? month,
  )
  onSubmit;

  const GoalEditorSheet({
    super.key,
    this.existing,
    required this.nowLocal,
    required this.onSubmit,
  });

  @override
  State<GoalEditorSheet> createState() => _GoalEditorSheetState();
}

class _GoalEditorSheetState extends State<GoalEditorSheet> {
  late ReadingGoalType _type =
      widget.existing?.type ?? ReadingGoalType.booksPerYear;
  late int _year = widget.existing?.year ?? widget.nowLocal.year;
  late int? _month = widget.existing?.month ?? widget.nowLocal.month;

  // A new goal opens blank rather than prefilled with "12": a target the reader
  // did not choose sitting in the field invites a reflexive Save that commits
  // somebody else's idea of an ambition. Editing an existing goal still shows
  // its real target.
  late final TextEditingController _target = TextEditingController(
    text: widget.existing == null ? '' : '${widget.existing!.target}',
  );

  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _target.dispose();
    super.dispose();
  }

  /// Month names for the picker, limited to years the reader could plausibly
  /// set a goal for.
  List<int> get _years {
    final now = widget.nowLocal.year;
    return [for (var y = now - 2; y <= now + 1; y++) y];
  }

  int? get _targetValue {
    final text = _target.text.trim();
    if (text.isEmpty) return null;
    return int.tryParse(text);
  }

  String? get _problem {
    final value = _targetValue;
    if (value == null) return 'Enter a whole number.';
    if (value < 1) return 'Choose a target of at least 1.';
    return null;
  }

  Future<void> _submit() async {
    final problem = _problem;
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    // As with the session editor, the caller hands back the reason for a
    // refusal. Swallowing it made Save look broken: the sheet stopped
    // spinning and nothing explained why the goal was not stored.
    String? refusal;
    try {
      refusal = await widget.onSubmit(
        _type,
        _targetValue!,
        _year,
        _type.isMonthly ? _month : null,
      );
    } catch (_) {
      refusal = 'That goal could not be saved. Please try again.';
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (refusal != null) _error = refusal;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Reading goal',
                    style: AppTextStyles.headlineSmall.copyWith(color: c.ink),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(AppIcons.xmark),
                  tooltip: 'Cancel',
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),

            Text(
              'TYPE',
              style: AppTextStyles.sectionHeader.copyWith(
                color: c.inkSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            for (final type in ReadingGoalType.values)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                onTap: () => setState(() => _type = type),
                leading: Icon(
                  type == _type
                      ? AppIcons.checkmarkCircleFill
                      : AppIcons.circle,
                  size: 20,
                  color: type == _type ? c.primary : c.inkTertiary,
                ),
                title: Text(
                  type.label,
                  style: AppTextStyles.bodyLarge.copyWith(color: c.ink),
                ),
              ),

            const SizedBox(height: AppSpacing.md),
            Text(
              'TARGET',
              style: AppTextStyles.sectionHeader.copyWith(
                color: c.inkSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            TextField(
              controller: _target,
              autofocus: widget.existing == null,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() => _error = null),
              decoration: InputDecoration(
                suffixText: _type.countsBooks ? 'books' : 'pages',
              ),
            ),

            const SizedBox(height: AppSpacing.lg),
            Text(
              _type.isMonthly ? 'MONTH' : 'YEAR',
              style: AppTextStyles.sectionHeader.copyWith(
                color: c.inkSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            DropdownButtonFormField<int>(
              initialValue: _year,
              isExpanded: true,
              items: [
                for (final year in _years)
                  DropdownMenuItem(
                    value: year,
                    child: Text(
                      '$year',
                      style: AppTextStyles.bodyLarge.copyWith(color: c.ink),
                    ),
                  ),
              ],
              onChanged: (value) => setState(() => _year = value ?? _year),
            ),
            if (_type.isMonthly) ...[
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<int>(
                initialValue: _month,
                isExpanded: true,
                items: [
                  for (var m = 1; m <= 12; m++)
                    DropdownMenuItem(
                      value: m,
                      child: Text(
                        _monthName(m),
                        style: AppTextStyles.bodyLarge.copyWith(color: c.ink),
                      ),
                    ),
                ],
                onChanged: (value) => setState(() => _month = value),
              ),
            ],

            if (_error != null) ...[
              const SizedBox(height: AppSpacing.md),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    AppIcons.exclamationmarkCircle,
                    size: 16,
                    color: c.danger,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      _error!,
                      style: AppTextStyles.bodySmall.copyWith(color: c.danger),
                    ),
                  ),
                ],
              ),
            ],

            const SizedBox(height: AppSpacing.xl),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _saving ? null : _submit,
                child: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator.adaptive(
                          strokeWidth: 2,
                        ),
                      )
                    : Text(
                        widget.existing == null ? 'Set goal' : 'Update goal',
                      ),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
          ],
        ),
      ),
    );
  }

  static String _monthName(int month) => const [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ][month - 1];
}

/// One goal's card: type, period, real progress and the actions.
class GoalProgressCard extends StatelessWidget {
  final GoalProgress progress;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const GoalProgressCard({
    super.key,
    required this.progress,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final goal = progress.goal;

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      padding: const EdgeInsets.all(AppSpacing.cardPadding),
      decoration: BoxDecoration(
        color: c.card,
        // Cells are separated by fill, iOS-style; an outline is kept only as
        // the "achieved" highlight.
        border: progress.achieved
            ? Border.all(color: c.success, width: 1.5)
            : null,
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  goal.type.label,
                  style: AppTextStyles.titleMedium.copyWith(color: c.ink),
                ),
              ),
              IconButton(
                onPressed: onEdit,
                iconSize: 18,
                tooltip: 'Edit ${goal.type.label.toLowerCase()} goal',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: const Icon(AppIcons.pencil),
              ),
              IconButton(
                onPressed: onDelete,
                iconSize: 18,
                tooltip: 'Delete ${goal.type.label.toLowerCase()} goal',
                color: c.danger,
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: const Icon(AppIcons.trash),
              ),
            ],
          ),
          Text(
            goal.type.isMonthly ? _monthName(goal.month!) : '${goal.year}',
            style: AppTextStyles.bodySmall.copyWith(color: c.inkSecondary),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              SizedBox(
                width: 56,
                height: 56,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CircularProgressIndicator(
                      value: progress.fraction,
                      strokeWidth: 5,
                      backgroundColor: c.track,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        progress.achieved ? c.success : c.primary,
                      ),
                    ),
                    Text(
                      '${progress.percent}%',
                      style: AppTextStyles.labelSmall.copyWith(
                        color: c.ink,
                        fontWeight: FontWeight.w700,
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
                      '${progress.current} / ${progress.target} ${progress.unit}',
                      style: AppTextStyles.headlineSmall.copyWith(color: c.ink),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      progress.achieved
                          ? 'Goal reached'
                          : '${progress.remaining} to go',
                      style: AppTextStyles.bodySmall.copyWith(
                        color: progress.achieved ? c.success : c.inkSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _monthName(int month) => const [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ][month - 1];
}
