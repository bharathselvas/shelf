import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../app/state/auth_state.dart';
import '../../../../app/state/shelf_state.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../domain/models/shelf_import.dart';
import '../../../goals/presentation/screens/goals_screen.dart';

/// Settings.
///
/// Every control here does something real and persists where that makes sense:
/// * **Appearance** writes to durable settings and rebuilds the app theme.
/// * **Reading goals** opens the real goal editor — progress is derived, never
///   a stored number.
/// * **Data** exports and imports the whole library, including everything this
///   app persists.
///
/// Rows for features the current backend does not have are hidden rather than
/// shown as dead controls.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final shelf = ShelfScope.of(context);
    final c = context.c;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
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
                    tooltip: 'Back',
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
                    const _SectionHeader(label: 'READING'),

                    if (shelf.libraryContentSupported)
                      _SettingsRow(
                        label: 'Reading goals',
                        subtitle: 'Books per year, books per month, pages '
                            'per month',
                        trailing: Icon(
                          Icons.chevron_right,
                          size: 20,
                          color: c.inkTertiary,
                        ),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const GoalsScreen()),
                        ),
                      ),

                    const SizedBox(height: AppSpacing.xxxl),

                    // ACCOUNT — only meaningful when a real session exists.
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
                      const SizedBox(height: AppSpacing.xxxl),
                    ],

                    // DATA — portable backup of the local library. Only
                    // meaningful when the backend actually persists data.
                    if (shelf.canTransferData) ...[
                      const _SectionHeader(label: 'DATA'),
                      _SettingsRow(
                        label: 'Export library',
                        subtitle: 'Books, sessions, goals, notes, bookmarks, '
                            'quotes and reviews',
                        trailing: Icon(
                          Icons.upload_outlined,
                          size: 20,
                          color: c.inkTertiary,
                        ),
                        onTap: () => _exportData(context, shelf),
                      ),
                      _SettingsRow(
                        label: 'Import library',
                        subtitle: 'Replaces everything currently stored',
                        trailing: Icon(
                          Icons.download_outlined,
                          size: 20,
                          color: c.inkTertiary,
                        ),
                        onTap: () => _importData(context, shelf),
                      ),
                      const SizedBox(height: AppSpacing.xxxl),
                    ],

                    const _SectionHeader(label: 'ABOUT'),
                    const _AboutRows(),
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
            path == null ? 'Export cancelled' : 'Library exported to $path',
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Export failed. Please try again.')),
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
      builder: (dialogContext) => AlertDialog(
        title: const Text('Replace everything stored?'),
        content: Text(
          'This replaces your current library with:\n\n'
          '${preview.bookCount} books, '
          '${preview.shelfEntryCount} shelf entries, '
          '${preview.sessionCount} reading sessions, '
          '${preview.goalCount} goals, '
          '${preview.noteCount} notes, '
          '${preview.bookmarkCount} bookmarks, '
          '${preview.quoteCount} quotes, '
          '${preview.reviewCount} reviews.\n\n'
          'Everything currently on this device will be lost. '
          'Exported ${preview.exportedAt.toIso8601String()}',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: context.c.danger),
            child: const Text('Replace'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      // `context` is not touched after this point: the messenger was captured
      // above precisely so a failed import cannot use a disposed context.
      await shelf.applyImport(preview);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Imported ${preview.bookCount} books, '
            '${preview.sessionCount} sessions and '
            '${preview.goalCount} goals.',
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Import failed. Your library was left unchanged.'),
        ),
      );
    }
  }
}

/// The About block: what this build is, and a plain statement of where the
/// reader's data lives.
class _AboutRows extends StatefulWidget {
  const _AboutRows();

  @override
  State<_AboutRows> createState() => _AboutRowsState();
}

class _AboutRowsState extends State<_AboutRows> {
  int? _sessionCount;

  @override
  void initState() {
    super.initState();
    _loadSessionCount();
  }

  Future<void> _loadSessionCount() async {
    if (!ShelfScope.read(context).sessionsSupported) return;
    final count = (await ShelfScope.read(context).recentHistory(limit: 1000))
        .length;
    if (mounted) setState(() => _sessionCount = count);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final shelf = ShelfScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Shelf ${_appVersion()}',
          style: AppTextStyles.bodyLarge.copyWith(color: c.ink),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'A local-first reading tracker. Your library, reading history and '
          'notes are stored only on this device. There is no account, and '
          'nothing you add is uploaded anywhere.',
          style: AppTextStyles.bodyMedium.copyWith(color: c.inkSecondary),
        ),
        const SizedBox(height: AppSpacing.lg),
        _AboutStat(
          label: 'Books on your shelf',
          value: '${shelf.bookCount}',
        ),
        _AboutStat(
          label: 'Reading sessions recorded',
          value: !shelf.sessionsSupported
              ? 'Not available'
              : _sessionCount == null
              ? '…'
              : '$_sessionCount',
        ),
        const _AboutStat(label: 'Storage', value: 'On this device'),
      ],
    );
  }

  static String _appVersion() => const String.fromEnvironment(
    'FLUTTER_BUILD_NAME',
    defaultValue: '1.0.0',
  );
}

class _AboutStat extends StatelessWidget {
  final String label;
  final String value;

  const _AboutStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: AppTextStyles.bodySmall.copyWith(color: c.inkSecondary),
          ),
          Text(
            value,
            style: AppTextStyles.bodySmall.copyWith(
              color: c.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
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
        style: AppTextStyles.sectionHeader.copyWith(
          color: context.c.inkSecondary,
        ),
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
    final c = context.c;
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
            ?trailing,
          ],
        ),
      ),
    );
  }
}
