import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/state/shelf_state.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../session_display.dart';
import '../../../home/presentation/widgets/page_stepper_widget.dart';
import '../../../../core/platform/haptics.dart';
import '../../../../core/theme/app_icons.dart';

class ReadingSessionScreen extends StatefulWidget {
  const ReadingSessionScreen({super.key, required this.bookId});

  final String bookId;

  @override
  State<ReadingSessionScreen> createState() => _ReadingSessionScreenState();
}

class _ReadingSessionScreenState extends State<ReadingSessionScreen> {
  Timer? _ticker;
  bool _ending = false;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shelf = ShelfScope.of(context);
    final c = context.c;
    final active = shelf.activeSession;
    final book = shelf.bookById(widget.bookId);

    return Scaffold(
      appBar: AppBar(title: const Text('Reading session')),
      body: active == null || active.bookId != widget.bookId || book == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.screenPadding),
                child: Text(
                  'This reading session is no longer active.',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.bodyLarge.copyWith(color: c.ink),
                ),
              ),
            )
          : SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.screenPadding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: AppSpacing.xxl),
                    Text(
                      'STARTED AT',
                      textAlign: TextAlign.center,
                      style: AppTextStyles.sectionHeader.copyWith(
                        color: c.inkSecondary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      formatSessionClockTime(active.startedAt.toLocal()),
                      textAlign: TextAlign.center,
                      style: AppTextStyles.titleLarge.copyWith(color: c.ink),
                    ),
                    const SizedBox(height: AppSpacing.xxxl),
                    Text(
                      'TIME ELAPSED',
                      textAlign: TextAlign.center,
                      style: AppTextStyles.sectionHeader.copyWith(
                        color: c.inkSecondary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      formatSessionStopwatch(active.elapsed(shelf.nowUtc())),
                      textAlign: TextAlign.center,
                      style: AppTextStyles.displayLarge.copyWith(
                        color: c.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxxl),
                    Text(
                      book.title,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.headlineMedium.copyWith(
                        color: c.ink,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      book.author,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: c.inkSecondary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxl),
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.cardPadding),
                      decoration: BoxDecoration(
                        color: c.card,
                        borderRadius: BorderRadius.circular(AppRadii.lg),
                      ),
                      child: Column(
                        children: [
                          // Log pages here, while reading: no trip back to
                          // the book to update progress.
                          PageStepperWidget(
                            label: 'Current page',
                            currentPage: book.currentPage,
                            onDecrement: () =>
                                _setPage(shelf, book.currentPage - 1),
                            onIncrement: () =>
                                _setPage(shelf, book.currentPage + 1),
                            onTapValue: () => _typePage(shelf),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          _SessionValue(
                            label: 'Pages this session',
                            value: formatSessionPages(
                              active.pagesReadSoFar(book.currentPage),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxl),
                    ElevatedButton.icon(
                      onPressed: _ending ? null : () => _confirmEnd(shelf),
                      icon: const Icon(AppIcons.stopFill),
                      label: Text(_ending ? 'Saving…' : 'End Session'),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  /// Clamps [page] to the book and saves it as the reader's current page.
  Future<bool> _setPage(ShelfState shelf, int page) async {
    final book = shelf.bookById(widget.bookId);
    if (book == null) return false;
    final total = book.totalPages ?? 0;
    final bounded = math.max(0, total > 0 ? math.min(page, total) : page);
    if (bounded == book.currentPage) return true;
    Haptics.selection();
    final ok = await shelf.updatePage(widget.bookId, bounded);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            shelf.lastFailureMessage ?? 'The page could not be saved.',
          ),
        ),
      );
    }
    return ok;
  }

  Future<void> _typePage(ShelfState shelf) async {
    final book = shelf.bookById(widget.bookId);
    if (book == null) return;
    final page = await showDialog<int>(
      context: context,
      builder: (_) => _PageEntryDialog(
        title: 'Current page',
        initial: book.currentPage,
        totalPages: book.totalPages,
      ),
    );
    if (page != null && mounted) await _setPage(shelf, page);
  }

  /// "Ended on page" before the session is saved, prefilled with the page
  /// already logged.
  Future<void> _confirmEnd(ShelfState shelf) async {
    final book = shelf.bookById(widget.bookId);
    final active = shelf.activeSession;
    if (book == null || active == null) return;
    final page = await showModalBottomSheet<int>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (_) => _EndedOnPageSheet(
        initial: book.currentPage,
        startPage: active.startPage,
        totalPages: book.totalPages,
      ),
    );
    if (page == null || !mounted) return;
    if (!await _setPage(shelf, page) || !mounted) return;
    await _endSession(shelf);
  }

  Future<void> _endSession(ShelfState shelf) async {
    setState(() => _ending = true);
    final messenger = ScaffoldMessenger.of(context);
    final ended = await shelf.endReadingSession();
    if (!mounted) return;
    if (!ended) {
      setState(() => _ending = false);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            shelf.lastFailureMessage ??
                'The reading session could not be saved.',
          ),
        ),
      );
      return;
    }

    Navigator.of(context).pop();
    messenger.showSnackBar(
      const SnackBar(content: Text('Reading session saved to history')),
    );
  }
}

class _SessionValue extends StatelessWidget {
  const _SessionValue({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: AppTextStyles.bodyMedium.copyWith(color: c.inkSecondary),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: AppTextStyles.bodyMedium.copyWith(
              color: c.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

/// Asks for a page by number, within the book.
class _PageEntryDialog extends StatefulWidget {
  const _PageEntryDialog({
    required this.title,
    required this.initial,
    required this.totalPages,
  });

  final String title;
  final int initial;
  final int? totalPages;

  @override
  State<_PageEntryDialog> createState() => _PageEntryDialogState();
}

class _PageEntryDialogState extends State<_PageEntryDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: '${widget.initial}',
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final page = int.tryParse(_controller.text.trim());
    final total = widget.totalPages ?? 0;
    if (page == null || page < 0) {
      setState(() => _error = 'Enter a page number.');
      return;
    }
    if (total > 0 && page > total) {
      setState(() => _error = 'This book has $total pages.');
      return;
    }
    Navigator.pop(context, page);
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.totalPages ?? 0;
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
          labelText: 'Page',
          helperText: total > 0 ? 'of $total' : null,
          errorText: _error,
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Save')),
      ],
    );
  }
}

/// The last step of a session: which page the reader stopped on.
class _EndedOnPageSheet extends StatefulWidget {
  const _EndedOnPageSheet({
    required this.initial,
    required this.startPage,
    required this.totalPages,
  });

  final int initial;
  final int startPage;
  final int? totalPages;

  @override
  State<_EndedOnPageSheet> createState() => _EndedOnPageSheetState();
}

class _EndedOnPageSheetState extends State<_EndedOnPageSheet> {
  late int _page = widget.initial;

  int _clamp(int page) {
    final total = widget.totalPages ?? 0;
    return math.max(0, total > 0 ? math.min(page, total) : page);
  }

  void _set(int page) {
    final next = _clamp(page);
    if (next == _page) return;
    Haptics.selection();
    setState(() => _page = next);
  }

  Future<void> _type() async {
    final page = await showDialog<int>(
      context: context,
      builder: (_) => _PageEntryDialog(
        title: 'Ended on page',
        initial: _page,
        totalPages: widget.totalPages,
      ),
    );
    if (page != null && mounted) _set(page);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final read = _page - widget.startPage;
    final before = _page < widget.startPage;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.screenPadding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Ended on page',
              style: AppTextStyles.headlineSmall.copyWith(color: c.ink),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Started on page ${widget.startPage}.',
              style: AppTextStyles.bodySmall.copyWith(color: c.inkSecondary),
            ),
            const SizedBox(height: AppSpacing.lg),
            PageStepperWidget(
              label: 'Ended on page',
              currentPage: _page,
              onDecrement: () => _set(_page - 1),
              onIncrement: () => _set(_page + 1),
              onTapValue: _type,
            ),
            const SizedBox(height: AppSpacing.sm),
            Semantics(
              liveRegion: true,
              child: Text(
                before
                    ? 'That is before the page you started on.'
                    : read == 1
                    ? '1 page this session'
                    : '$read pages this session',
                style: AppTextStyles.bodySmall.copyWith(
                  color: before ? c.danger : c.inkSecondary,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            FilledButton(
              onPressed: before ? null : () => Navigator.pop(context, _page),
              child: const Text('Save session'),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Keep reading'),
            ),
          ],
        ),
      ),
    );
  }
}
