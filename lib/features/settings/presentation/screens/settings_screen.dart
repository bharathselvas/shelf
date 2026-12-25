import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:flutter/material.dart';

import '../../../../app/state/shelf_state.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../core/update/update_controller.dart';
import '../../../../domain/models/reading_activity.dart';
import '../../../../domain/models/shelf_import.dart';
import '../../../goals/presentation/screens/goals_screen.dart';
import '../../../shared/presentation/widgets/shelf_content_frame.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/widgets/shelf_dialogs.dart';
import '../../../../core/widgets/shelf_large_title_page.dart';
import '../../../../core/widgets/shelf_grouped_list.dart';
import '../../../../core/platform/haptics.dart';
import '../widgets/api_key_sheet.dart';

/// Settings.
///
/// Every control here does something real and persists where that makes sense:
/// * **Appearance** writes to durable settings and rebuilds the app theme.
/// * **Reading goals** opens the real goal editor — progress is derived, never
///   a stored number.
/// * **Data** exports and imports the whole library, including everything this
///   app persists.
///
/// Rows for capabilities absent from a state configuration are hidden rather
/// than shown as dead controls.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final shelf = ShelfScope.of(context);
    final c = context.c;

    return ShelfLargeTitlePage(
      title: 'Settings',
      previousPageTitle: 'Profile',
      child: ShelfContentFrame(
        maxWidth: 680,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: AppSpacing.md),
            ShelfGroupedSection(
              header: 'Appearance',
              children: [
                for (final option in AppAppearance.values)
                  ShelfGroupedRow(
                    title: option.label,
                    subtitle: option == AppAppearance.system
                        ? "Follows your device's theme"
                        : null,
                    checked: option == shelf.appearance,
                    onTap: () {
                      Haptics.selection();
                      shelf.appearance = option;
                    },
                  ),
              ],
            ),
            if (shelf.libraryContentSupported)
              ShelfGroupedSection(
                header: 'Reading',
                children: [
                  ShelfGroupedRow(
                    title: 'Daily reading goal',
                    subtitle: '${shelf.dailyGoalMinutes} minutes a day',
                    icon: AppIcons.clock,
                    chevron: true,
                    onTap: () => _editDailyGoal(context, shelf),
                  ),
                  ShelfGroupedRow(
                    title: 'Reading goals',
                    subtitle:
                        'Books per year, books per month, pages per month',
                    icon: AppIcons.flag,
                    iconColor: c.success,
                    chevron: true,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const GoalsScreen()),
                    ),
                  ),
                ],
              ),
            if (shelf.apiKeySupported)
              ShelfGroupedSection(
                header: 'Book search',
                footer:
                    'Search works without a key, using Open Library. Add your '
                    'own free key to search Google Books instead. It stays on '
                    'this device.',
                children: [
                  ShelfGroupedRow(
                    title: 'Google Books API key',
                    value: _keySummary(shelf),
                    chevron: true,
                    onTap: () => showApiKeySheet(context, shelf),
                  ),
                ],
              ),
            // DATA — portable backup of the local library.
            if (shelf.canTransferData)
              ShelfGroupedSection(
                header: 'Data',
                footer:
                    'A backup is a plain JSON file with your notes, quotes and '
                    'reviews in it. Keep it somewhere private.',
                children: [
                  ShelfGroupedRow(
                    title: 'Export library',
                    subtitle:
                        'Books, sessions, goals, notes, bookmarks, quotes and '
                        'reviews',
                    icon: AppIcons.squareArrowUp,
                    chevron: true,
                    onTap: () => _exportData(context, shelf),
                  ),
                  ShelfGroupedRow(
                    title: 'Import library',
                    subtitle: 'Replaces everything currently stored',
                    icon: AppIcons.squareArrowDown,
                    iconColor: c.wantTag,
                    chevron: true,
                    onTap: () => _importData(context, shelf),
                  ),
                ],
              ),
            const _AboutRows(),
          ],
        ),
      ),
    );
  }

  /// Never shows the key itself, only enough to tell two apart.
  static String _keySummary(ShelfState shelf) {
    final key = shelf.googleBooksApiKey;
    if (key.isEmpty) return 'Not set';
    return key.length > 4 ? '••••${key.substring(key.length - 4)}' : '••••';
  }

  static const _goalChoices = [5, 10, 15, 20, 30, 45, 60, 90, 120];

  Future<void> _editDailyGoal(BuildContext context, ShelfState shelf) async {
    final current = shelf.dailyGoalMinutes;
    final chosen = await showShelfActions<int>(
      context,
      title: 'Daily reading goal',
      actions: [
        for (final minutes in _goalChoices)
          ShelfAction(
            minutes,
            minutes == current
                ? '$minutes minutes (current)'
                : '$minutes minutes',
          ),
      ],
    );
    if (chosen == null) return;
    Haptics.selection();
    final ok = await shelf.setDailyGoalMinutes(chosen);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save your goal.')),
      );
    }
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
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }

    if (!context.mounted) return;
    final confirmed = await showShelfConfirm(
      context,
      title: 'Replace everything stored?',
      message:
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
          'This backup was made '
          '${DateFormat.yMMMd().add_jm().format(preview.exportedAt.toLocal())}.',
      confirmLabel: 'Replace',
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
  /// Real totals from storage, not the length of a truncated result page.
  /// `null` means "not loaded yet"; [bool] tracks a load that finished but
  /// could not be read, which must not render as a confident zero.
  SessionTotals? _totals;
  bool _totalsFailed = false;
  int _loadedRevision = -1;

  Future<void> _loadTotals(int revision) async {
    if (!ShelfScope.read(context).sessionsSupported) return;
    if (_loadedRevision == revision) return;
    _loadedRevision = revision;
    final totals = await ShelfScope.read(context).readingTotals();
    if (!mounted || _loadedRevision != revision) return;
    setState(() {
      _totals = totals;
      _totalsFailed = totals == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final shelf = ShelfScope.of(context);
    // Re-read whenever the library changes: adding a session must move this
    // number without the reader having to leave and come back.
    unawaited(_loadTotals(shelf.revision));
    final updates = UpdateScope.maybeOf(context);
    return ShelfGroupedSection(
      header: 'About',
      footer:
          'Shelf is a local-first reading tracker. Your library, reading '
          'history and notes are stored only on this device. There is no '
          'account, and nothing you add is uploaded anywhere.'
          '${updates == null ? '' : ' Shelf checks GitHub for new versions; no personal data is sent.'}',
      children: [
        ShelfGroupedRow(
          title: 'Version',
          value: updates?.versionName ?? _appVersion(),
        ),
        if (updates != null) _updateRow(updates),
        ShelfGroupedRow(
          title: 'Books on your shelf',
          value: '${shelf.bookCount}',
        ),
        ShelfGroupedRow(
          title: 'Reading sessions recorded',
          value: !shelf.sessionsSupported
              ? 'Not available'
              // A failed read says so. Showing "0" here would be a confident
              // and completely wrong claim about the reader's own history.
              : _totalsFailed
              ? 'Could not read'
              : _totals == null
              ? '…'
              : '${_totals!.sessionCount}',
        ),
        const ShelfGroupedRow(title: 'Storage', value: 'On this device'),
      ],
    );
  }

  Widget _updateRow(UpdateController updates) {
    final offered = updates.manifest;
    final status = switch (updates.phase) {
      UpdatePhase.idle => offered == null ? null : 'Install',
      UpdatePhase.checking => 'Checking…',
      UpdatePhase.upToDate => 'Up to date',
      UpdatePhase.available => 'Install ${offered!.versionName}',
      UpdatePhase.downloading => '${(updates.progress * 100).floor()}%',
      UpdatePhase.needsPermission => 'Allow installs',
      UpdatePhase.failed => 'Try again',
    };
    return ShelfGroupedRow(
      title: 'Check for updates',
      subtitle: updates.phase == UpdatePhase.failed ? updates.message : null,
      value: status,
      onTap: () =>
          unawaited(offered == null ? updates.checkNow() : updates.update()),
    );
  }

  static String _appVersion() =>
      const String.fromEnvironment('FLUTTER_BUILD_NAME', defaultValue: '1.2.3');
}
