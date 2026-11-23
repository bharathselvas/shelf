import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../../app/state/shelf_state.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../domain/models/book_extras.dart';
import '../../../../domain/models/reading_session.dart';
import '../../../../domain/models/reading_streak.dart';
import '../../../../domain/models/shelf_book.dart';
import '../../../../domain/services/reading_heatmap.dart';
import '../../../book/presentation/screens/book_detail_screen.dart';
import '../../../book/presentation/widgets/book_cover_widget.dart';
import '../../../profile/presentation/screens/profile_screen.dart';
import '../../../session/presentation/screens/reading_session_screen.dart';
import '../../../shared/presentation/widgets/shelf_content_frame.dart';
import '../../../shelf/presentation/screens/shelf_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<_HomeData> _data;
  int _seenRevision = -1;
  Timer? _midnightTimer;
  bool _scheduledMidnightRefresh = false;

  @override
  void initState() {
    super.initState();
    _seenRevision = -1;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_scheduledMidnightRefresh) {
      _scheduledMidnightRefresh = true;
      _scheduleMidnightRefresh(ShelfScope.read(context));
    }
  }

  @override
  void dispose() {
    _midnightTimer?.cancel();
    super.dispose();
  }

  Future<_HomeData> _load(ShelfState shelf) async {
    final now = shelf.nowLocal;
    final allSessions = await shelf.allSessions();
    final minutesByDay = bucketMinutesByDay(allSessions);
    final todayMinutes = minutesByDay[heatmapDayKey(now)] ?? 0;
    final streak = ReadingStreakCalculator.calculate(
      minutesByDay.entries
          .where((entry) => entry.value > 0)
          .map((entry) => DateTime.parse(entry.key)),
      nowLocal: now,
    );
    return _HomeData(
      minutesToday: todayMinutes,
      streak: streak,
      allSessions: allSessions,
    );
  }

  void _scheduleMidnightRefresh(ShelfState shelf) {
    _midnightTimer?.cancel();
    final now = shelf.nowLocal;
    final nextDay = DateTime(now.year, now.month, now.day + 1);
    final delay = nextDay.difference(now);
    _midnightTimer = Timer(delay.isNegative ? Duration.zero : delay, () {
      if (!mounted) return;
      final currentShelf = ShelfScope.read(context);
      setState(() {
        _seenRevision = currentShelf.revision;
        _data = _load(currentShelf);
      });
      _scheduleMidnightRefresh(currentShelf);
    });
  }

  @override
  Widget build(BuildContext context) {
    final shelf = ShelfScope.of(context);
    if (_seenRevision != shelf.revision) {
      _seenRevision = shelf.revision;
      _data = _load(shelf);
    }
    final now = shelf.nowLocal;
    final greeting = now.hour < 12
        ? 'Good morning'
        : now.hour < 17
        ? 'Good afternoon'
        : 'Good evening';
    final currentlyReading = shelf.readingBooks;
    final wantToRead = shelf.wantToReadBooks;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: FutureBuilder<_HomeData>(
          future: _data,
          builder: (context, snapshot) {
            final data = snapshot.data;
            final minutes = data?.minutesToday ?? 0;
            final streak = data?.streak ?? ReadingStreak.empty;
            return ShelfContentFrame(
              maxWidth: 760,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screenPadding,
                  AppSpacing.lg,
                  AppSpacing.screenPadding,
                  AppSpacing.xxxl,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _GreetingHeader(
                      greeting: greeting,
                      name: shelf.profile.name,
                      date: now,
                      avatarUrl: shelf.profile.avatarUrl,
                      onAvatar: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => const ProfileScreen(),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    _TodayStrip(minutes: minutes, goal: 20, streak: streak),
                    const SizedBox(height: AppSpacing.xl),
                    if (shelf.bookCount == 0)
                      _OnboardingChecklist(onAdd: () => _openShelf(context))
                    else if (currentlyReading.isEmpty)
                      _NoReadingHero(
                        onSearch: () => _openShelf(context),
                        hasWantToRead: wantToRead.isNotEmpty,
                        onWantToRead: () => _openShelf(context),
                      )
                    else
                      _CurrentReadingCarousel(
                        books: currentlyReading,
                        allSessions: data?.allSessions ?? const [],
                        onStart: (book) => _startReading(shelf, book),
                        onQuickLog: (book) =>
                            _openQuickLog(context, shelf, book),
                      ),
                    const SizedBox(height: AppSpacing.xxl),
                    _UpNextShelf(
                      books: wantToRead,
                      onSeeAll: () => _openShelf(context),
                      onAdd: () => _openShelf(context),
                      onStart: (book) => _startReading(shelf, book),
                    ),
                    const SizedBox(height: AppSpacing.xxl),
                    _QuoteOfTheDay(shelf: shelf, now: now),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void _openShelf(BuildContext context) {
    Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (_) => const ShelfScreen()));
  }

  Future<void> _startReading(ShelfState shelf, ShelfBook book) async {
    final navigator = Navigator.of(context);
    unawaited(HapticFeedback.mediumImpact());
    final active = shelf.activeSession;
    if (active == null) {
      final started = await shelf.startReadingSession(book.id);
      if (!started) return;
    }
    if (!navigator.mounted) return;
    await navigator.push<void>(
      MaterialPageRoute(builder: (_) => ReadingSessionScreen(bookId: book.id)),
    );
  }

  Future<void> _openQuickLog(
    BuildContext context,
    ShelfState shelf,
    ShelfBook book,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _QuickLogSheet(book: book),
    );
  }
}

class _HomeData {
  const _HomeData({
    required this.minutesToday,
    required this.streak,
    required this.allSessions,
  });

  final int minutesToday;
  final ReadingStreak streak;
  final List<ReadingSession> allSessions;
}

class _GreetingHeader extends StatelessWidget {
  const _GreetingHeader({
    required this.greeting,
    required this.name,
    required this.date,
    required this.avatarUrl,
    required this.onAvatar,
  });

  final String greeting;
  final String name;
  final DateTime date;
  final String avatarUrl;
  final VoidCallback onAvatar;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$greeting, $name',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.editorialTitle.copyWith(
                  color: c.ink,
                  fontSize: 26,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                DateFormat.yMMMMd().format(date),
                style: AppTextStyles.bodySmall.copyWith(color: c.inkSecondary),
              ),
            ],
          ),
        ),
        InkWell(
          onTap: onAvatar,
          customBorder: const CircleBorder(),
          child: Semantics(
            button: true,
            label: 'Open profile',
            child: CircleAvatar(
              radius: 22,
              backgroundColor: c.primaryContainer,
              backgroundImage: avatarUrl.isEmpty
                  ? null
                  : NetworkImage(avatarUrl),
              onBackgroundImageError: avatarUrl.isEmpty ? null : (_, _) {},
              child: avatarUrl.isEmpty
                  ? Text(
                      name.isEmpty ? '?' : name.characters.first.toUpperCase(),
                      style: AppTextStyles.titleMedium.copyWith(
                        color: c.onPrimaryContainer,
                      ),
                    )
                  : null,
            ),
          ),
        ),
      ],
    );
  }
}

class _TodayStrip extends StatelessWidget {
  const _TodayStrip({
    required this.minutes,
    required this.goal,
    required this.streak,
  });

  final int minutes;
  final int goal;
  final ReadingStreak streak;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final reached = minutes >= goal;
    final firstSession = minutes == 0 && streak.totalReadingDays == 0;
    final progress = (minutes / goal).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(AppRadii.xl),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 76,
            height: 76,
            child: Stack(
              alignment: Alignment.center,
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: progress),
                  duration: const Duration(milliseconds: 500),
                  builder: (_, value, _) => CircularProgressIndicator(
                    value: value,
                    strokeWidth: 7,
                    backgroundColor: c.track,
                    color: reached ? c.success : c.primary,
                  ),
                ),
                reached
                    ? Icon(Icons.check_rounded, color: c.success)
                    : firstSession
                    ? Icon(Icons.menu_book_outlined, color: c.primary)
                    : Text(
                        '$minutes',
                        style: AppTextStyles.titleLarge.copyWith(color: c.ink),
                      ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  reached
                      ? 'Goal reached'
                      : firstSession
                      ? 'Your first session starts your streak'
                      : '$minutes / $goal min',
                  style: AppTextStyles.titleMedium.copyWith(
                    color: c.ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                if (streak.isAtRisk)
                  Row(
                    children: [
                      Icon(
                        Icons.local_fire_department_rounded,
                        size: 18,
                        color: c.wantTag,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          'Read 10 min to keep your ${streak.current}-day streak',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: c.wantTag,
                          ),
                        ),
                      ),
                    ],
                  )
                else if (streak.current > 0)
                  Row(
                    children: [
                      Icon(
                        Icons.local_fire_department_rounded,
                        size: 18,
                        color: c.success,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          '${streak.current}-day streak',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.bodySmall.copyWith(
                            color: c.inkSecondary,
                          ),
                        ),
                      ),
                    ],
                  )
                else if (!firstSession)
                  Text(
                    'Read today to start a streak',
                    style: AppTextStyles.bodySmall.copyWith(
                      color: c.inkSecondary,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CurrentReadingCarousel extends StatefulWidget {
  const _CurrentReadingCarousel({
    required this.books,
    required this.allSessions,
    required this.onStart,
    required this.onQuickLog,
  });

  final List<ShelfBook> books;
  final List<ReadingSession> allSessions;
  final Future<void> Function(ShelfBook book) onStart;
  final ValueChanged<ShelfBook> onQuickLog;

  @override
  State<_CurrentReadingCarousel> createState() =>
      _CurrentReadingCarouselState();
}

class _CurrentReadingCarouselState extends State<_CurrentReadingCarousel> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final scale = MediaQuery.textScalerOf(context).scale(1);
            final verticalLayout = scale > 1.1;
            final heroHeight = verticalLayout
                ? 480.0 + (scale - 1.5).clamp(0.0, 0.5) * 360
                : 340.0;
            return SizedBox(
              height: heroHeight,
              child: PageView.builder(
                itemCount: widget.books.length,
                onPageChanged: (index) => setState(() => _index = index),
                itemBuilder: (_, index) {
                  final book = widget.books[index];
                  final total = book.totalPages ?? 0;
                  final current = book.currentPage;
                  final progress = total <= 0
                      ? 0.0
                      : (current / total).clamp(0.0, 1.0);
                  final remaining = total <= 0 ? null : max(0, total - current);
                  final pagesPerHour = _pagesPerHour(widget.allSessions);
                  final estimate =
                      remaining != null && pagesPerHour != null && remaining > 0
                      ? '${(remaining / pagesPerHour).ceil()}h to finish'
                      : null;
                  Widget cover({
                    required double width,
                    required double height,
                  }) => SizedBox(
                    width: width,
                    height: height,
                    child: BookCoverWidget(
                      book: book.book,
                      width: width,
                      height: height,
                      borderRadius: AppRadii.lg,
                    ),
                  );
                  Widget heading() => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'CURRENTLY READING',
                        style: AppTextStyles.labelSmall.copyWith(
                          color: c.onPrimaryContainer.withValues(alpha: 0.7),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        book.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.editorialHeading.copyWith(
                          color: c.onPrimaryContainer,
                          fontSize: 20,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        book.author,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.bodySmall.copyWith(
                          color: c.onPrimaryContainer.withValues(alpha: 0.78),
                        ),
                      ),
                    ],
                  );
                  Widget progressDetails() => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: progress),
                          duration: const Duration(milliseconds: 500),
                          builder: (_, value, _) => LinearProgressIndicator(
                            value: value,
                            minHeight: 8,
                            backgroundColor: c.track,
                            color: c.primary,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        total == 0
                            ? 'Page $current'
                            : 'Page $current of $total · '
                                  '${(progress * 100).round()}%',
                        style: AppTextStyles.caption.copyWith(
                          color: c.onPrimaryContainer,
                        ),
                      ),
                      if (remaining != null && remaining > 0)
                        Text(
                          '$remaining pages left'
                          '${estimate == null ? '' : ' · ~$estimate'}',
                          style: AppTextStyles.caption.copyWith(
                            color: c.onPrimaryContainer.withValues(alpha: 0.78),
                          ),
                        ),
                    ],
                  );
                  Widget startButton() => SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () async => widget.onStart(book),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Start Reading Session'),
                    ),
                  );
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Container(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      decoration: BoxDecoration(
                        color: c.primaryContainer,
                        borderRadius: BorderRadius.circular(AppRadii.xl),
                        boxShadow: [
                          BoxShadow(
                            color: c.ink.withValues(alpha: 0.08),
                            blurRadius: 18,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () => Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                  builder: (_) => BookDetailScreen(book: book),
                                ),
                              ),
                              borderRadius: BorderRadius.circular(AppRadii.lg),
                              child: verticalLayout
                                  ? Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            cover(width: 84, height: 126),
                                            const SizedBox(
                                              width: AppSpacing.md,
                                            ),
                                            Expanded(child: heading()),
                                          ],
                                        ),
                                        const SizedBox(height: AppSpacing.lg),
                                        progressDetails(),
                                      ],
                                    )
                                  : Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        cover(width: 112, height: 168),
                                        const SizedBox(width: AppSpacing.lg),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              heading(),
                                              const SizedBox(
                                                height: AppSpacing.lg,
                                              ),
                                              progressDetails(),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          startButton(),
                        ],
                      ),
                    ),
                  );
                },
              ),
            );
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        if (widget.books.length > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < widget.books.length; i++)
                Container(
                  width: i == _index ? 18 : 6,
                  height: 6,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: i == _index ? c.primary : c.track,
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                  ),
                ),
            ],
          ),
        const SizedBox(height: AppSpacing.sm),
        TextButton(
          onPressed: () => widget.onQuickLog(widget.books[_index]),
          child: const Text('Log pages manually'),
        ),
      ],
    );
  }

  double? _pagesPerHour(List<ReadingSession> sessions) {
    if (sessions.isEmpty) return null;
    final pages = sessions.fold(0, (sum, session) => sum + session.pagesRead);
    final minutes = sessions.fold(
      0,
      (sum, session) => sum + session.duration.inMinutes,
    );
    if (minutes == 0) return null;
    return pages * 60 / minutes;
  }
}

class _QuickLogSheet extends StatefulWidget {
  const _QuickLogSheet({required this.book});
  final ShelfBook book;

  @override
  State<_QuickLogSheet> createState() => _QuickLogSheetState();
}

class _QuickLogSheetState extends State<_QuickLogSheet> {
  late int _page;
  late TextEditingController _pageController;
  final TextEditingController _noteController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _page = widget.book.currentPage;
    _pageController = TextEditingController(text: '$_page');
  }

  @override
  void dispose() {
    _pageController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _setPage(int page) {
    final total = widget.book.totalPages ?? page;
    final bounded = page.clamp(0, total <= 0 ? page : total).toInt();
    HapticFeedback.selectionClick();
    setState(() {
      _page = bounded;
      _pageController.text = '$bounded';
      _pageController.selection = TextSelection.collapsed(
        offset: '$bounded'.length,
      );
    });
  }

  Future<void> _save() async {
    final shelf = ShelfScope.read(context);
    final ok = await shelf.updatePage(widget.book.id, _page);
    final note = _noteController.text.trim();
    if (ok && note.isNotEmpty) {
      await shelf.addNote(bookId: widget.book.id, text: note, page: _page);
    }
    if (!mounted) return;
    if (ok) {
      HapticFeedback.mediumImpact();
      Navigator.pop(context);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Progress saved')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final total = widget.book.totalPages ?? 0;
    return Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.lg,
        right: AppSpacing.lg,
        top: AppSpacing.lg,
        bottom: MediaQuery.viewInsetsOf(context).bottom + AppSpacing.lg,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Current page',
                style: AppTextStyles.titleLarge.copyWith(color: c.ink),
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: [
                  IconButton(
                    onPressed: () => _setPage(_page - 1),
                    icon: const Icon(Icons.remove),
                    tooltip: 'Decrease page',
                  ),
                  Expanded(
                    child: TextField(
                      controller: _pageController,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      onChanged: (value) {
                        final parsed = int.tryParse(value);
                        if (parsed != null) _setPage(parsed);
                      },
                    ),
                  ),
                  IconButton(
                    onPressed: () => _setPage(_page + 1),
                    icon: const Icon(Icons.add),
                    tooltip: 'Increase page',
                  ),
                ],
              ),
              if (total > 0) ...[
                Slider(
                  value: _page.toDouble().clamp(0.0, total.toDouble()),
                  max: total.toDouble(),
                  onChanged: (value) => _setPage(value.round()),
                ),
                Text(
                  'of $total pages',
                  style: AppTextStyles.caption.copyWith(color: c.inkSecondary),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _noteController,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Note (optional)'),
              ),
              const SizedBox(height: AppSpacing.lg),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _save,
                  child: const Text('Save'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UpNextShelf extends StatelessWidget {
  const _UpNextShelf({
    required this.books,
    required this.onSeeAll,
    required this.onAdd,
    required this.onStart,
  });

  final List<ShelfBook> books;
  final VoidCallback onSeeAll;
  final VoidCallback onAdd;
  final ValueChanged<ShelfBook> onStart;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Up next',
                style: AppTextStyles.editorialHeading.copyWith(color: c.ink),
              ),
            ),
            if (books.isNotEmpty)
              TextButton(onPressed: onSeeAll, child: const Text('See all')),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if (books.isEmpty)
          InkWell(
            onTap: onAdd,
            borderRadius: BorderRadius.circular(AppRadii.lg),
            child: Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 138),
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                border: Border.all(color: c.border, style: BorderStyle.solid),
                borderRadius: BorderRadius.circular(AppRadii.lg),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.add),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Add a book you want to read next',
                    style: AppTextStyles.bodySmall.copyWith(
                      color: c.inkSecondary,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          SizedBox(
            height: 188,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: books.length,
              separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.md),
              itemBuilder: (_, index) {
                final book = books[index];
                return GestureDetector(
                  onLongPress: () => onStart(book),
                  onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => BookDetailScreen(book: book),
                    ),
                  ),
                  child: SizedBox(
                    width: 112,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        BookCoverWidget(
                          book: book.book,
                          width: 112,
                          height: 168,
                          borderRadius: AppRadii.lg,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _QuoteOfTheDay extends StatefulWidget {
  const _QuoteOfTheDay({required this.shelf, required this.now});
  final ShelfState shelf;
  final DateTime now;

  @override
  State<_QuoteOfTheDay> createState() => _QuoteOfTheDayState();
}

class _QuoteOfTheDayState extends State<_QuoteOfTheDay> {
  late Future<List<_HomeQuote>> _quotes;
  int _offset = 0;

  @override
  void initState() {
    super.initState();
    _quotes = _load();
  }

  Future<List<_HomeQuote>> _load() async {
    final result = <_HomeQuote>[];
    for (final book in widget.shelf.allBooks) {
      final content = await widget.shelf.bookContent(book.id);
      for (final quote in content.quotes) {
        result.add(
          _HomeQuote(text: quote.text, bookTitle: book.title, page: quote.page),
        );
      }
    }
    final personal =
        await widget.shelf.quoteRepository?.allPersonalQuotes() ??
        const <PersonalQuote>[];
    for (final quote in personal) {
      result.add(_HomeQuote(text: quote.text, bookTitle: null, page: null));
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return FutureBuilder<List<_HomeQuote>>(
      future: _quotes,
      builder: (_, snapshot) {
        final quotes = snapshot.data ?? const <_HomeQuote>[];
        if (quotes.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(AppRadii.xl),
            ),
            child: Text(
              'Save a quote while reading and it will show up here.',
              style: AppTextStyles.bodySmall.copyWith(color: c.inkSecondary),
            ),
          );
        }
        final day = DateTime(widget.now.year, widget.now.month, widget.now.day);
        final seed = day.year * 10000 + day.month * 100 + day.day;
        final index = (seed + _offset) % quotes.length;
        final quote = quotes[index];
        return GestureDetector(
          onTap: () => setState(() => _offset++),
          onHorizontalDragEnd: (_) => setState(() => _offset++),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(AppRadii.xl),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '“',
                  style: AppTextStyles.editorialTitle.copyWith(
                    color: c.primary,
                    fontSize: 42,
                    height: 0.8,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  quote.text,
                  style: AppTextStyles.editorialHeading.copyWith(
                    color: c.ink,
                    fontSize: 20,
                    fontStyle: FontStyle.italic,
                  ),
                ),
                if (quote.bookTitle != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    quote.bookTitle! +
                        (quote.page == null ? '' : ' · p. ${quote.page}'),
                    style: AppTextStyles.caption.copyWith(
                      color: c.inkSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _HomeQuote {
  const _HomeQuote({
    required this.text,
    required this.bookTitle,
    required this.page,
  });

  final String text;
  final String? bookTitle;
  final int? page;
}

class _NoReadingHero extends StatelessWidget {
  const _NoReadingHero({
    required this.onSearch,
    required this.hasWantToRead,
    required this.onWantToRead,
  });

  final VoidCallback onSearch;
  final bool hasWantToRead;
  final VoidCallback onWantToRead;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(AppRadii.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'What are you reading?',
            style: AppTextStyles.editorialHeading.copyWith(color: c.ink),
          ),
          const SizedBox(height: AppSpacing.lg),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: onSearch,
              child: const Text('Search for a book'),
            ),
          ),
          if (hasWantToRead) ...[
            const SizedBox(height: AppSpacing.sm),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: onWantToRead,
                child: const Text('Pick from Want to read'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _OnboardingChecklist extends StatelessWidget {
  const _OnboardingChecklist({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(AppRadii.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Start your reading shelf',
            style: AppTextStyles.editorialHeading.copyWith(color: c.ink),
          ),
          const SizedBox(height: AppSpacing.md),
          for (final step in const [
            'Add a book',
            'Start a session',
            'Set a daily goal',
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Row(
                children: [
                  Icon(Icons.circle_outlined, size: 20, color: c.primary),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      step,
                      style: AppTextStyles.bodyMedium.copyWith(color: c.ink),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: AppSpacing.sm),
          ElevatedButton(onPressed: onAdd, child: const Text('Add a book')),
        ],
      ),
    );
  }
}
