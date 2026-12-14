import 'package:flutter/material.dart';

import '../../../../app/state/shelf_state.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/platform/haptics.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../core/widgets/shelf_grouped_list.dart';

/// Offered to everyone; a reader's own genres join the list once used.
const _commonGenres = [
  'Fiction',
  'Non-fiction',
  'Biography',
  'Business',
  'Fantasy',
  'History',
  'Mystery',
  'Philosophy',
  'Poetry',
  'Psychology',
  'Romance',
  'Science',
  'Science fiction',
  'Self-help',
  'Thriller',
];

/// Lets the reader tick genres or create one. Resolves to the new selection, or
/// `null` when dismissed without tapping Done.
Future<List<String>?> showGenrePicker(
  BuildContext context, {
  required List<String> selected,
}) {
  final inUse = ShelfScope.read(context).genreCounts().keys;
  final seen = <String>{};
  final options = [
    for (final genre in [...selected, ...inUse, ..._commonGenres])
      if (seen.add(genre.toLowerCase())) genre,
  ]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return showModalBottomSheet<List<String>>(
    useRootNavigator: true,
    context: context,
    isScrollControlled: true,
    builder: (_) => _GenreSheet(options: options, selected: selected),
  );
}

class _GenreSheet extends StatefulWidget {
  const _GenreSheet({required this.options, required this.selected});

  final List<String> options;
  final List<String> selected;

  @override
  State<_GenreSheet> createState() => _GenreSheetState();
}

class _GenreSheetState extends State<_GenreSheet> {
  final _new = TextEditingController();
  late final List<String> _options = [...widget.options];
  late final List<String> _selected = [...widget.selected];

  @override
  void dispose() {
    _new.dispose();
    super.dispose();
  }

  void _toggle(String genre) {
    Haptics.selection();
    setState(
      () => _selected.contains(genre)
          ? _selected.remove(genre)
          : _selected.add(genre),
    );
  }

  /// A name that already exists, in any casing, is ticked rather than doubled.
  void _create() {
    final name = _new.text.trim();
    if (name.isEmpty) return;
    setState(() {
      final match = _options.where(
        (g) => g.toLowerCase() == name.toLowerCase(),
      );
      final genre = match.isEmpty ? name : match.first;
      if (match.isEmpty) _options.insert(0, genre);
      if (!_selected.contains(genre)) _selected.add(genre);
      _new.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.8,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screenPadding,
                  AppSpacing.md,
                  AppSpacing.sm,
                  0,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Genre',
                        style: AppTextStyles.headlineSmall.copyWith(
                          color: c.ink,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        _create();
                        Navigator.pop(context, _selected);
                      },
                      child: const Text('Done'),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.screenPadding,
                  vertical: AppSpacing.sm,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _new,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _create(),
                        decoration: const InputDecoration(
                          labelText: 'New genre',
                        ),
                      ),
                    ),
                    TextButton(onPressed: _create, child: const Text('Add')),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  child: ShelfGroupedSection(
                    children: [
                      for (final genre in _options)
                        ShelfGroupedRow(
                          title: genre,
                          checked: _selected.contains(genre),
                          onTap: () => _toggle(genre),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
