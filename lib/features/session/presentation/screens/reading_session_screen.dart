import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../app/state/shelf_state.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../session_display.dart';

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
                          _SessionValue(
                            label: 'Current page',
                            value: '${book.currentPage}',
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
                      onPressed: _ending ? null : () => _endSession(shelf),
                      icon: const Icon(Icons.stop_rounded),
                      label: Text(_ending ? 'Saving…' : 'End Session'),
                    ),
                  ],
                ),
              ),
            ),
    );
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
