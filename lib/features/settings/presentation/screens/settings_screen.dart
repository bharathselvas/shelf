import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../app/state/auth_state.dart';
import '../../../../app/state/shelf_state.dart';
import '../../../../domain/models/shelf_import.dart';

/// Settings for the few preferences that genuinely exist in this prototype.
///
/// Appearance and reading goal write to the shared [ShelfState], so their
/// effects are visible across the app. Rows for features that do not exist yet
/// were removed rather than left as dead buttons.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final shelf = ShelfScope.of(context);
    final theme = Theme.of(context);
    final c = context.c;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            // App bar
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.sm,
                AppSpacing.md,
                AppSpacing.sm,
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
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    'Settings',
                    style: AppTextStyles.headlineMedium.copyWith(
                      fontWeight: FontWeight.w700,
                      color: c.ink,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),

            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // APPEARANCE — actually changes the app theme
                    const _SectionHeader(label: 'APPEARANCE'),
                    ...AppAppearance.values.map(
                      (option) => _SettingsRow(
                        label: option.label,
                        subtitle: option == AppAppearance.system
                            ? "Follows your device's theme"
                            : null,
                        trailing: option == shelf.appearance
                            ? Icon(Icons.check, size: 20, color: c.primary)
                            : null,
                        onTap: () => shelf.appearance = option,
                      ),
                    ),

                    const SizedBox(height: AppSpacing.xxl),

                    // GENERAL
                    const _SectionHeader(label: 'GENERAL'),

                    _SettingsRow(
                      label: 'Reading Goal',
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${shelf.readingGoal} books',
                            style: AppTextStyles.bodyMedium.copyWith(
                              color: c.inkSecondary,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Icon(
                            Icons.chevron_right,
                            size: 20,
                            color: c.inkTertiary,
                          ),
                        ],
                      ),
                      onTap: () => _showReadingGoalPicker(context, shelf),
                    ),

                    const SizedBox(height: AppSpacing.xxxl),

                    // ACCOUNT — only meaningful when a real session exists.
                    // Mock mode has no identity, so a sign-out row there would
                    // be a control that does nothing.
                    if (AuthScope.maybeOf(context) case final auth?) ...[
                      const _SectionHeader(label: 'ACCOUNT'),
                      _SettingsRow(
                        label: 'Sign out',
                        subtitle: auth.busy ? 'Signing out…' : null,
                        trailing: Icon(
                          Icons.logout,
                          size: 20,
                          color: c.inkTertiary,
                        ),
                        // Wrapped because the row takes a VoidCallback while
                        // signOut is async; the busy flag in the row already
                        // prevents overlapping attempts.
                        onTap: auth.busy ? null : () => unawaited(auth.signOut()),
                      ),
                    ],

                    // DATA — portable backup of the local library. Only
                    // meaningful when the backend actually persists data
                    // (local mode); mock and Supabase builds hide it.
                    if (shelf.canTransferData) ...[
                      const SizedBox(height: AppSpacing.xxxl),
                      const _SectionHeader(label: 'DATA'),
                      _SettingsRow(
                        label: 'Export Shelf Data',
                        subtitle: 'A portable, versioned JSON backup',
                        trailing: Icon(
                          Icons.upload_outlined,
                          size: 20,
                          color: c.inkTertiary,
                        ),
                        onTap: () => _exportData(context, shelf),
                      ),
                      _SettingsRow(
                        label: 'Import Shelf Data',
                        subtitle: 'Replaces the current library',
                        trailing: const Icon(
                          Icons.download_outlined,
                          size: 20,
                        ),
                        onTap: () => _importData(context, shelf),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _exportData(BuildContext context, ShelfState shelf) async {
    try {
      final json = await shelf.exportJson();
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'Export Shelf data',
        fileName: 'shelf-backup.json',
        type: FileType.custom,
        allowedExtensions: const ['json'],
        bytes: Uint8List.fromList(utf8.encode(json)),
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            path == null
                ? 'Export cancelled'
                : 'Shelf data exported to $path',
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Export failed: $e')),
      );
    }
  }

  Future<void> _importData(BuildContext context, ShelfState shelf) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (result == null || result.files.isEmpty) return;
    final picked = result.files.single;
    String json;
    try {
      if (picked.bytes != null) {
        json = utf8.decode(picked.bytes!);
      } else if (picked.path != null) {
        json = await File(picked.path!).readAsString();
      } else {
        throw StateError('no file data');
      }
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not read the selected file.')),
      );
      return;
    }

    ShelfImportData preview;
    try {
      preview = await shelf.prepareImport(json);
    } on ShelfImportException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
      return;
    }

    if (!context.mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Import Shelf data?'),
        content: Text(
          'This replaces the current library with:\n\n'
          '${preview.bookCount} books, ${preview.shelfEntryCount} shelf entries, '
          'profile "${preview.profile.name}".\n\n'
          'Exported: ${preview.exportedAt.toIso8601String()}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Replace'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    try {
      await shelf.applyImport(preview);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Imported ${preview.bookCount} books and '
            '${preview.shelfEntryCount} shelf entries.',
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Import failed: $e')),
      );
    }
  }

  Future<void> _showReadingGoalPicker(
    BuildContext context,
    ShelfState shelf,
  ) async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadii.xl),
        ),
      ),
      builder: (_) => _ReadingGoalSheet(initial: shelf.readingGoal),
    );
    // Committed only when the sheet returns a value; cancelling changes nothing.
    if (picked != null) shelf.setReadingGoal(picked);
  }
}

class _ReadingGoalSheet extends StatefulWidget {
  final int initial;

  const _ReadingGoalSheet({required this.initial});

  @override
  State<_ReadingGoalSheet> createState() => _ReadingGoalSheetState();
}

class _ReadingGoalSheetState extends State<_ReadingGoalSheet> {
  late int _goal = widget.initial;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Reading Goal', style: AppTextStyles.headlineMedium),
          const SizedBox(height: AppSpacing.xxl),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _StepBtn(
                icon: Icons.remove,
                onTap: _goal > 1 ? () => setState(() => _goal--) : null,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xxxl,
                ),
                child: Text(
                  '$_goal books',
                  style: AppTextStyles.displayMedium.copyWith(
                    color: context.c.ink,
                  ),
                ),
              ),
              _StepBtn(icon: Icons.add, onTap: () => setState(() => _goal++)),
            ],
          ),
          const SizedBox(height: AppSpacing.xxl),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(context, _goal),
              child: const Text('Save'),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ),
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
        AppSpacing.screenPadding,
        0,
        AppSpacing.screenPadding,
        AppSpacing.sm,
      ),
      child: Text(
        label,
        style: AppTextStyles.sectionHeader.copyWith(color: context.c.inkSecondary),
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  final String label;
  final String? subtitle;
  final Widget? trailing;

  /// Nullable so a row can be shown in a temporarily unusable state — a sign-out
  /// that is already in flight, for instance — rather than swallowing the tap
  /// silently.
  final VoidCallback? onTap;

  const _SettingsRow({
    required this.label,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.screenPadding,
          vertical: 14,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: AppTextStyles.bodyLarge.copyWith(
                      color: context.c.ink,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: AppTextStyles.caption.copyWith(
                        color: context.c.inkTertiary,
                      ),
                    ),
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
  final VoidCallback? onTap;

  const _StepBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.sm),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            border: Border.all(color: context.c.border),
            borderRadius: BorderRadius.circular(AppRadii.sm),
          ),
          child: Icon(
            icon,
            size: 20,
            color: enabled ? context.c.ink : context.c.inkTertiary,
          ),
        ),
      ),
    );
  }
}