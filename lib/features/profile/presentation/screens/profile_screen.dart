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
import '../../../shared/presentation/widgets/shelf_content_frame.dart';
import '../widgets/profile_dashboard.dart';

/// Profile: the reader, their real reading statistics, and where to go next.
///
/// Every number on this screen is derived from the shelf and from recorded
/// sessions. Nothing is sampled, and there is no account — Shelf is local-first,
/// so "profile" means the reader's own identity and history, not a login.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, this.onOpenShelf, this.onSourceSelected});

  final VoidCallback? onOpenShelf;
  final ValueChanged<String>? onSourceSelected;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final shelf = ShelfScope.of(context);

    return Scaffold(
      backgroundColor: context.c.profileCanvas,
      body: SafeArea(
        child: ShelfContentFrame(
          maxWidth: 720,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ProfileHeader(
                  user: shelf.profile,
                  editable: shelf.profileEditable,
                ),

                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.screenPadding,
                  ),
                  child: ProfileDashboard(
                    onOpenShelf: onOpenShelf,
                    onSourceSelected: onSourceSelected,
                  ),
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
      ),
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  final UserProfile user;

  /// Whether the backend can actually store an edit. When it cannot the edit
  /// affordance is hidden rather than shown as a control that silently fails.
  final bool editable;

  const _ProfileHeader({required this.user, required this.editable});

  Future<void> _edit(BuildContext context) async {
    final shelf = ShelfScope.read(context);
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ProfileEditorSheet(initial: shelf.profile),
    );
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Profile updated')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final year = user.memberSinceYear;
    return Padding(
      padding: const EdgeInsets.only(
        top: AppSpacing.xxxl,
        bottom: AppSpacing.xxl,
        left: AppSpacing.screenPadding,
        right: AppSpacing.screenPadding,
      ),
      child: Stack(
        children: [
          Center(
            child: Column(
              children: [
                Semantics(
                  label: 'Profile picture for ${user.name}',
                  excludeSemantics: true,
                  child: CircleAvatar(
                    radius: 44,
                    backgroundColor: c.primaryContainer,
                    backgroundImage: user.avatarUrl.isEmpty
                        ? null
                        : NetworkImage(user.avatarUrl),
                    // A dead URL must not take the header down; the placeholder
                    // circle is a perfectly good fallback.
                    onBackgroundImageError: user.avatarUrl.isEmpty
                        ? null
                        : (_, _) {},
                    child: user.avatarUrl.isEmpty
                        ? Text(
                            _initials(user.name),
                            style: AppTextStyles.headlineMedium.copyWith(
                              color: c.onPrimaryContainer,
                              fontWeight: FontWeight.w700,
                            ),
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  user.name,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.editorialTitle.copyWith(
                    color: c.ink,
                    fontSize: 30,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  year == null ? 'Local reader' : 'Using Shelf since $year',
                  style: AppTextStyles.bodySmall.copyWith(
                    color: c.inkSecondary,
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            top: 0,
            right: 0,
            child: PopupMenuButton<String>(
              tooltip: 'Profile options',
              icon: const Icon(Icons.more_horiz),
              itemBuilder: (_) => [
                if (editable)
                  const PopupMenuItem(
                    value: 'edit',
                    child: Text('Edit profile'),
                  ),
                const PopupMenuItem(value: 'settings', child: Text('Settings')),
              ],
              onSelected: (value) {
                if (value == 'edit') {
                  _edit(context);
                } else {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  );
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  /// Up to two initials, so an unnamed-but-titled profile still reads as a
  /// person rather than a blank circle.
  static String _initials(String name) {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    if (words.isEmpty) return '?';
    if (words.length == 1) {
      return words.first.characters.first.toUpperCase();
    }
    return (words.first.characters.first + words.last.characters.first)
        .toUpperCase();
  }
}

/// Renames the reader and optionally sets an avatar.
///
/// Persisted through [ShelfState.saveProfile]; a rejected value (blank name,
/// non-http avatar address) is reported inline rather than silently dropped.
class _ProfileEditorSheet extends StatefulWidget {
  final UserProfile initial;

  const _ProfileEditorSheet({required this.initial});

  @override
  State<_ProfileEditorSheet> createState() => _ProfileEditorSheetState();
}

class _ProfileEditorSheetState extends State<_ProfileEditorSheet> {
  late final TextEditingController _name = TextEditingController(
    text: widget.initial.name,
  );
  late final TextEditingController _avatar = TextEditingController(
    text: widget.initial.avatarUrl,
  );

  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _avatar.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final shelf = ShelfScope.read(context);
    final ok = await shelf.saveProfile(
      name: _name.text,
      avatarUrl: _avatar.text,
    );
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _busy = false;
      _error = shelf.lastFailureMessage ?? 'Could not save your profile.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final theme = Theme.of(context);
    // Keyboard inset plus a scroll view plus SafeArea. A bare Column in a
    // bottom sheet overflows by ~40px on a 320x568 device the moment the
    // keyboard opens, which is exactly the device size most likely to be
    // entering a name.
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screenPadding,
              AppSpacing.lg,
              AppSpacing.screenPadding,
              AppSpacing.xl,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Edit profile',
                  style: AppTextStyles.headlineSmall.copyWith(color: c.ink),
                ),
                const SizedBox(height: AppSpacing.lg),
                TextField(
                  controller: _name,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  maxLength: 40,
                  enabled: !_busy,
                  decoration: const InputDecoration(
                    labelText: 'Display name',
                    helperText:
                        'Shown on your Profile screen. Stays on this device.',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: _avatar,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.done,
                  enabled: !_busy,
                  decoration: const InputDecoration(
                    labelText: 'Avatar image address (optional)',
                    helperText:
                        'An http or https link. Leave blank to use initials.',
                  ),
                  onSubmitted: (_) => _save(),
                ),
                if (_error != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _error!,
                      style: AppTextStyles.caption.copyWith(color: c.danger),
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _busy
                            ? null
                            : () => Navigator.pop(context, false),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _busy ? null : _save,
                        child: _busy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Save'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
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
