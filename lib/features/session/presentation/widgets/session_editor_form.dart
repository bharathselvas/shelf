import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../domain/models/reading_session.dart';
import '../session_display.dart';
import '../../../../core/theme/app_icons.dart';

import 'package:flutter/cupertino.dart' show CupertinoDatePickerMode;

import '../../../../core/widgets/shelf_dialogs.dart';

/// Create/edit form for one historical reading session.
///
/// Collects exactly the fields a completed session has: date, start time, end
/// time, start page, end page. Everything else (pages read, duration) is derived
/// by the domain from what is entered here, and shown live as the reader types,
/// so the form cannot save numbers that disagree with its own inputs.
///
/// Validation happens in the form for immediate feedback *and* again in the
/// domain and the application layer, so an invalid record cannot be persisted
/// even if this form is bypassed.
class SessionEditorForm extends StatefulWidget {
  /// The session being edited, or `null` when creating a new one.
  final ReadingSession? session;

  /// Books the reader can attribute the session to.
  final List<({String id, String title})> books;

  /// The book pre-selected when creating.
  final String? initialBookId;

  /// The reader's current local time, used to seed a new session.
  final DateTime nowLocal;

  /// Called with the collected values. The caller performs the repository
  /// mutation and returns `null` on success, or a reader-facing reason on
  /// refusal.
  ///
  /// The reason is **returned**, not left to a snackbar or a side channel,
  /// because this sheet is the only thing on screen while it is open: a caller
  /// that swallowed the result turned "Save" into a button that appeared to do
  /// nothing, and the reader had no way to find out why. Making the caller
  /// hand back the message means a silent save is not expressible.
  final Future<String?> Function({
    required String bookId,
    required DateTime startTime,
    required DateTime endTime,
    required int startPage,
    required int endPage,
  })
  onSubmit;

  const SessionEditorForm({
    super.key,
    this.session,
    required this.books,
    this.initialBookId,
    required this.nowLocal,
    required this.onSubmit,
  });

  @override
  State<SessionEditorForm> createState() => _SessionEditorFormState();
}

class _SessionEditorFormState extends State<SessionEditorForm> {
  late String _bookId;
  late DateTime _date;
  late TimeOfDay _startTime;
  late TimeOfDay _endTime;
  late final TextEditingController _startPage;
  late final TextEditingController _endPage;

  bool _submitting = false;
  String? _formError;

  bool get _isEditing => widget.session != null;

  @override
  void initState() {
    super.initState();
    final session = widget.session;
    final start = session?.startedAt.toLocal() ?? widget.nowLocal;
    // A new session defaults to a plausible 30-minute reading block ending now,
    // rather than a zero-length span the domain would reject.
    final defaultStart = widget.nowLocal.subtract(const Duration(minutes: 30));
    _bookId =
        session?.bookId ??
        widget.initialBookId ??
        widget.books.firstOrNull?.id ??
        '';
    _date = DateTime(start.year, start.month, start.day);
    _startTime = TimeOfDay.fromDateTime(session == null ? defaultStart : start);
    _endTime = TimeOfDay.fromDateTime(
      session == null ? widget.nowLocal : session.endedAt.toLocal(),
    );
    _startPage = TextEditingController(text: '${session?.startPage ?? 0}');
    _endPage = TextEditingController(text: '${session?.endPage ?? 0}');
    _startPage.addListener(_onPagesChanged);
    _endPage.addListener(_onPagesChanged);
  }

  @override
  void dispose() {
    _startPage
      ..removeListener(_onPagesChanged)
      ..dispose();
    _endPage
      ..removeListener(_onPagesChanged)
      ..dispose();
    super.dispose();
  }

  void _onPagesChanged() => setState(() {});

  int? get _startPageValue => int.tryParse(_startPage.text.trim());
  int? get _endPageValue => int.tryParse(_endPage.text.trim());

  /// The local instant the form currently describes.
  DateTime? get _startInstant => _combine(_date, _startTime);
  DateTime? get _endInstant => _combine(_date, _endTime);

  DateTime _combine(DateTime date, TimeOfDay time) =>
      DateTime(date.year, date.month, date.day, time.hour, time.minute);

  /// Live preview of the derived values, so the reader can see the effect of
  /// their edits rather than discovering it after saving.
  int? get _derivedPages {
    final start = _startPageValue;
    final end = _endPageValue;
    if (start == null || end == null) return null;
    if (start < 0 || end < 0) return null;
    return end - start;
  }

  Duration? get _derivedDuration {
    final start = _startInstant;
    final end = _endInstant;
    if (start == null || end == null) return null;
    if (!end.isAfter(start)) return null;
    return end.difference(start);
  }

  /// The first problem with the current inputs, or `null` when they are valid.
  ///
  /// Deliberately the same checks the domain applies, in the same order, so the
  /// form can never offer to save something the model would reject.
  String? get _validationMessage {
    if (_bookId.isEmpty) return 'Choose a book for this session.';
    final start = _startPageValue;
    final end = _endPageValue;
    if (start == null) return 'Enter a starting page number.';
    if (end == null) return 'Enter an ending page number.';
    if (start < 0 || end < 0) return 'Page numbers cannot be negative.';
    if (end < start) return 'The end page must be at or after the start page.';
    final startInstant = _startInstant!;
    final endInstant = _endInstant!;
    if (!endInstant.isAfter(startInstant)) {
      // An overnight read is legitimate, so rather than rejecting it, say what
      // to do about it.
      return 'The end time must be after the start time.';
    }
    return null;
  }

  Future<void> _pickDate() async {
    final picked = await showShelfDatePicker(
      context,
      initial: _date,
      // A future session has not happened yet.
      minimum: DateTime(2000),
      maximum: widget.nowLocal,
    );
    if (picked == null || !mounted) return;
    setState(() => _date = DateTime(picked.year, picked.month, picked.day));
  }

  Future<void> _pickTime({required bool start}) async {
    final initial = start ? _startTime : _endTime;
    final pickedAt = await showShelfDatePicker(
      context,
      initial: DateTime(2000, 1, 1, initial.hour, initial.minute),
      mode: CupertinoDatePickerMode.time,
    );
    if (pickedAt == null || !mounted) return;
    final picked = TimeOfDay.fromDateTime(pickedAt);
    setState(() {
      if (start) {
        _startTime = picked;
      } else {
        _endTime = picked;
      }
      _formError = null;
    });
  }

  Future<void> _submit() async {
    final problem = _validationMessage;
    if (problem != null) {
      setState(() => _formError = problem);
      return;
    }
    setState(() {
      _submitting = true;
      _formError = null;
    });
    // The repository is the authority on whether this record is legal; the
    // form only checks what it can see. A refusal must land on screen, or the
    // reader taps Save and the sheet simply stops spinning.
    String? refusal;
    try {
      refusal = await widget.onSubmit(
        bookId: _bookId,
        startTime: _startInstant!,
        endTime: _endInstant!,
        startPage: _startPageValue!,
        endPage: _endPageValue!,
      );
    } catch (e) {
      refusal = 'That session could not be saved. Please try again.';
    }
    if (!mounted) return;
    setState(() {
      _submitting = false;
      if (refusal != null) _formError = refusal;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.books.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xl),
              child: Text(
                'Add a book to your shelf before recording a session.',
                style: AppTextStyles.bodyMedium.copyWith(color: c.inkSecondary),
              ),
            )
          else ...[
            const SizedBox(height: AppSpacing.lg),
            _FieldLabel('Book'),
            DropdownButtonFormField<String>(
              initialValue: _bookId,
              isExpanded: true,
              items: [
                for (final book in widget.books)
                  DropdownMenuItem(
                    value: book.id,
                    child: Text(
                      book.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodyLarge.copyWith(color: c.ink),
                    ),
                  ),
              ],
              onChanged: widget.session == null
                  ? (value) => setState(() => _bookId = value ?? _bookId)
                  // Changing which book a recorded session belongs to would
                  // silently rewrite history; edit is limited to the fields
                  // that describe the reading itself.
                  : null,
            ),
            const SizedBox(height: AppSpacing.lg),
            _FieldLabel('Date'),
            _PickerRow(
              label: formatSessionDay(_date, localNow: widget.nowLocal),
              icon: AppIcons.calendar,
              onTap: _pickDate,
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _FieldLabel('Start time'),
                      _PickerRow(
                        label: _startTime.format(context),
                        icon: AppIcons.playFill,
                        onTap: () => _pickTime(start: true),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _FieldLabel('End time'),
                      _PickerRow(
                        label: _endTime.format(context),
                        icon: AppIcons.stopFill,
                        onTap: () => _pickTime(start: false),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _PageField(
                    label: 'Start page',
                    controller: _startPage,
                  ),
                ),
                const SizedBox(width: AppSpacing.lg),
                Expanded(
                  child: _PageField(label: 'End page', controller: _endPage),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            _DerivedPreview(pages: _derivedPages, duration: _derivedDuration),
            if (_formError != null) ...[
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
                      _formError!,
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
                // Guarded while in flight so a double tap cannot create two
                // sessions for the same reading.
                onPressed: _submitting ? null : _submit,
                child: _submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator.adaptive(
                          strokeWidth: 2,
                        ),
                      )
                    : Text(_isEditing ? 'Save changes' : 'Add session'),
              ),
            ),
            const SizedBox(height: AppSpacing.xxl),
          ],
        ],
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String text;

  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Text(
        text,
        style: AppTextStyles.sectionHeader.copyWith(
          color: context.c.inkSecondary,
        ),
      ),
    );
  }
}

class _PickerRow extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const _PickerRow({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      label: '$label, tap to change',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.md,
          ),
          decoration: BoxDecoration(
            color: c.cardMuted,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(icon, size: 18, color: c.inkSecondary),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  label,
                  style: AppTextStyles.bodyLarge.copyWith(color: c.ink),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PageField extends StatelessWidget {
  final String label;
  final TextEditingController controller;

  const _PageField({required this.label, required this.controller});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FieldLabel(label),
        TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(hintText: '0'),
        ),
      ],
    );
  }
}

/// Live read-only preview of what the domain will derive from these inputs.
///
/// Shown so the reader never has to save and then discover that a session
/// recorded zero pages or an impossible duration.
class _DerivedPreview extends StatelessWidget {
  final int? pages;
  final Duration? duration;

  const _DerivedPreview({required this.pages, required this.duration});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final valid = pages != null && duration != null && pages! >= 0;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: c.cardMuted,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            valid ? AppIcons.checkmarkCircle : AppIcons.infoCircle,
            size: 16,
            color: valid ? c.success : c.inkTertiary,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              valid
                  ? 'Will record ${formatSessionPages(pages!)} · '
                        '${formatSessionDuration(duration!)}'
                  : 'Pages and duration are worked out from these values.',
              style: AppTextStyles.bodySmall.copyWith(
                color: valid ? c.inkSecondary : c.inkTertiary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
