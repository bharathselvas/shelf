import 'package:flutter/material.dart';

import '../../../../app/state/shelf_state.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../core/widgets/shelf_grouped_list.dart';
import '../../../../domain/models/book.dart';
import '../../../book/presentation/widgets/genre_picker.dart';

/// A deliberately small offline path into the library. Catalogue discovery is
/// useful, but never a requirement for owning a book on Shelf.
class ManualBookSheet extends StatefulWidget {
  const ManualBookSheet({super.key});

  @override
  State<ManualBookSheet> createState() => _ManualBookSheetState();
}

class _ManualBookSheetState extends State<ManualBookSheet> {
  final _title = TextEditingController();
  final _author = TextEditingController();
  final _pages = TextEditingController();
  bool _saving = false;
  List<String> _genres = const [];
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _author.dispose();
    _pages.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    final author = _author.text.trim();
    final pagesText = _pages.text.trim();
    final pages = pagesText.isEmpty ? null : int.tryParse(pagesText);
    if (title.isEmpty || author.isEmpty) {
      setState(() => _error = 'Add a title and author to save this book.');
      return;
    }
    if (pagesText.isNotEmpty && (pages == null || pages < 1)) {
      setState(() => _error = 'Page count must be a positive whole number.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final shelf = ShelfScope.read(context);
    final added = await shelf.addBook(
      Book(
        id: shelf.newLocalBookId(),
        title: title,
        author: author,
        coverUrl: '',
        genres: _genres,
        totalPages: pages,
        source: 'Manual',
      ),
    );
    if (!mounted) return;
    if (added) {
      Navigator.pop(context, title);
      return;
    }
    setState(() {
      _saving = false;
      _error = shelf.lastFailureMessage ?? 'That book could not be saved.';
    });
  }

  Future<void> _pickGenres() async {
    final picked = await showGenrePicker(context, selected: _genres);
    if (picked != null && mounted) setState(() => _genres = picked);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screenPadding,
            AppSpacing.xl,
            AppSpacing.screenPadding,
            AppSpacing.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Add a book',
                style: AppTextStyles.headlineMedium.copyWith(color: c.ink),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Save a book privately, even when you are offline.',
                style: AppTextStyles.bodyMedium.copyWith(color: c.inkSecondary),
              ),
              const SizedBox(height: AppSpacing.xl),
              TextField(
                controller: _title,
                autofocus: true,
                enabled: !_saving,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Title'),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _author,
                enabled: !_saving,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Author'),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _pages,
                enabled: !_saving,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _save(),
                decoration: const InputDecoration(
                  labelText: 'Page count (optional)',
                  helperText: 'Leave empty when you do not know it.',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              ShelfGroupedSection(
                margin: EdgeInsets.zero,
                children: [
                  ShelfGroupedRow(
                    title: 'Genre',
                    value: _genres.isEmpty ? 'None' : _genres.join(', '),
                    chevron: true,
                    onTap: _saving ? null : _pickGenres,
                  ),
                ],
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
              const SizedBox(height: AppSpacing.xl),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator.adaptive(
                            strokeWidth: 2,
                          ),
                        )
                      : const Text('Add to shelf'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
