import 'package:flutter/material.dart';

import '../../../../app/state/shelf_state.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../domain/models/reading_session.dart';
import '../widgets/session_history_list.dart';

/// Cross-library reading history, newest first.
///
/// Reached from the Profile screen. Every row is a persisted session read from
/// SQLite on demand; when there is no history it says so rather than showing
/// sample rows.
class ReadingHistoryScreen extends StatefulWidget {
  const ReadingHistoryScreen({super.key});

  @override
  State<ReadingHistoryScreen> createState() => _ReadingHistoryScreenState();
}

class _ReadingHistoryScreenState extends State<ReadingHistoryScreen> {
  late Future<List<ReadingSession>> _history;

  @override
  void initState() {
    super.initState();
    _history = _load();
  }

  Future<List<ReadingSession>> _load() =>
      ShelfScope.read(context).recentHistory();

  @override
  Widget build(BuildContext context) {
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
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    'Reading History',
                    style: AppTextStyles.headlineLarge.copyWith(
                      fontSize: 22,
                      color: c.ink,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: FutureBuilder<List<ReadingSession>>(
                future: _history,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final sessions = snapshot.data ?? const <ReadingSession>[];
                  if (sessions.isEmpty) {
                    return const SingleChildScrollView(
                      padding: EdgeInsets.symmetric(
                        horizontal: AppSpacing.screenPadding,
                      ),
                      child: EmptyReadingHistory(
                        message:
                            'No reading sessions yet. Start one from a book '
                            'you are reading and it will show up here.',
                      ),
                    );
                  }
                  return RefreshIndicator(
                    onRefresh: _refresh,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.screenPadding,
                        AppSpacing.xl,
                        AppSpacing.screenPadding,
                        AppSpacing.xxxl,
                      ),
                      children: [
                        SessionHistoryList(
                          sessions: sessions,
                          showBook: true,
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _refresh() async {
    final next = _load();
    setState(() => _history = next);
    await next;
  }
}