import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:intl/intl.dart';

import '../../../../app/state/shelf_state.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/images/artwork_backdrop.dart';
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
import '../../../shared/presentation/widgets/load_failure.dart';
import '../../../shared/presentation/widgets/shelf_content_frame.dart';
import '../../../shelf/presentation/screens/shelf_screen.dart';
import '../../../quotes/presentation/screens/quotes_screen.dart';
import '../../../../core/platform/haptics.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/widgets/shelf_avatar.dart';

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
      minutesByDay: minutesByDay,
    );
  }

  void _retryLoad(ShelfState shelf) {
    setState(() {
      _data = _load(shelf);
    });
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
            if (snapshot.connectionState != ConnectionState.done) {
              return const ShelfContentFrame(
                maxWidth: 760,
                child: Center(child: CircularProgressIndicator.adaptive()),
              );
            }
            if (snapshot.hasError) {
              return ShelfContentFrame(
                maxWidth: 760,
                child: LoadFailure(
                  message: 'Your reading activity could not be loaded.',
                  onRetry: () => _retryLoad(shelf),
                ),
              );
            }
            final data = snapshot.data;
            if (data == null) {
              return ShelfContentFrame(
                maxWidth: 760,
                child: LoadFailure(
                  message: 'Your reading activity could not be loaded.',
                  onRetry: () => _retryLoad(shelf),
                ),
              );
            }
            final minutes = data.minutesToday;
            final streak = data.streak;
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
                    const SizedBox(height: AppSpacing.xxl),
                    _TodayStrip(
                      minutes: minutes,
                      goal: shelf.dailyGoalMinutes,
                      streak: streak,
                      minutesByDay: data.minutesByDay,
                      today: now,
                    ),
                    const SizedBox(height: AppSpacing.xxl),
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
                        allSessions: data.allSessions,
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
    Haptics.medium();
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
      useRootNavigator: true,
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
    required this.minutesByDay,
  });

  final int minutesToday;
  final ReadingStreak streak;
  final List<ReadingSession> allSessions;
  final Map<String, int> minutesByDay;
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
    final hasName = name.trim().isNotEmpty;
    return Semantics(
      header: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  DateFormat('EEEE, d MMMM').format(date).toUpperCase(),
                  style: AppTextStyles.labelSmall.copyWith(
                    color: c.inkSecondary,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                // The greeting on its own line and the name under it, large:
                // the name is the point of the header, not a tail on it.
                Text(
                  hasName ? '$greeting,' : greeting,
                  style: AppTextStyles.headlineMedium.copyWith(
                    color: c.inkSecondary,
                  ),
                ),
                if (hasName)
                  Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.displayLarge.copyWith(color: c.ink),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Semantics(
            button: true,
            label: 'Open profile',
            excludeSemantics: true,
            child: GestureDetector(
              onTap: onAvatar,
              child: ShelfAvatar(name: name, avatarUrl: avatarUrl, radius: 24),
            ),
          ),
        ],
      ),
    );
  }
}

/// Today at a glance, in one quiet card: minutes against the daily goal on
/// the left; the streak and the week so far on the right.
class _TodayStrip extends StatelessWidget {
  const _TodayStrip({
    required this.minutes,
    required this.goal,
    required this.streak,
    required this.minutesByDay,
    required this.today,
  });

  final int minutes;
  final int goal;
  final ReadingStreak streak;
  final Map<String, int> minutesByDay;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final reached = minutes >= goal;
    final progress = (minutes / goal).clamp(0.0, 1.0);
    final firstSession = minutes == 0 && streak.totalReadingDays == 0;

    final day = DateTime(today.year, today.month, today.day);
    final monday = day.subtract(Duration(days: day.weekday - 1));
    final week = [for (var i = 0; i < 7; i++) monday.add(Duration(days: i))];
    final weekMinutes = [
      for (final d in week) minutesByDay[heatmapDayKey(d)] ?? 0,
    ];
    final weekTotal = weekMinutes.fold(0, (sum, m) => sum + m);
    final scale = heatScaleMax(minutesByDay.values);

    final ring = Semantics(
      label: reached
          ? '$minutes minutes read today, goal met'
          : '$minutes of $goal minutes read today',
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: 84,
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox.expand(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: progress),
                duration: const Duration(milliseconds: 500),
                builder: (_, value, _) => CircularProgressIndicator(
                  value: value,
                  strokeWidth: 7,
                  strokeCap: StrokeCap.round,
                  backgroundColor: c.track,
                  color: reached ? c.success : c.primary,
                ),
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$minutes',
                  textScaler: TextScaler.noScaling,
                  style: AppTextStyles.headlineLarge.copyWith(color: c.ink),
                ),
                Text(
                  reached ? 'min' : 'of $goal min',
                  textScaler: TextScaler.noScaling,
                  style: AppTextStyles.caption.copyWith(
                    color: c.inkSecondary,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    final streakLine = streak.isAtRisk
        ? 'Read 10 min to keep your ${streak.current}-day streak'
        : streak.current > 0
        ? '${streak.current}-day streak'
        : firstSession
        ? 'Your first session starts your streak'
        : 'Read today to start a streak';

    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              AppIcons.flameFill,
              size: 18,
              color: streak.isAtRisk
                  ? c.wantTag
                  : streak.current > 0
                  ? c.success
                  : c.inkTertiary,
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Text(
                streakLine,
                style: AppTextStyles.titleMedium.copyWith(
                  color: c.ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Semantics(
          label: '$weekTotal minutes read this week',
          excludeSemantics: true,
          child: Row(
            children: [
              for (var i = 0; i < 7; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Column(
                  children: [
                    Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: week[i].isAfter(day)
                            ? c.heatEmpty.withValues(alpha: 0.4)
                            : c.heatScale[relativeHeatLevel(
                                weekMinutes[i],
                                scale,
                              )],
                        borderRadius: BorderRadius.circular(AppRadii.xs),
                        border: week[i] == day
                            ? Border.all(color: c.primary, width: 1.5)
                            : null,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      const ['M', 'T', 'W', 'T', 'F', 'S', 'S'][i],
                      textScaler: TextScaler.noScaling,
                      style: AppTextStyles.caption.copyWith(
                        color: c.inkTertiary,
                        fontSize: 9,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          '$weekTotal min this week',
          style: AppTextStyles.bodySmall.copyWith(color: c.inkSecondary),
        ),
      ],
    );

    final stacked = MediaQuery.textScalerOf(context).scale(10) > 13;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(AppRadii.xl),
      ),
      child: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ring,
                const SizedBox(height: AppSpacing.lg),
                details,
              ],
            )
          : Row(
              children: [
                ring,
                const SizedBox(width: AppSpacing.xl),
                Expanded(child: details),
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
                // Sized to the content so there is no dead band above the
                // button; narrow phones get room for a title on three lines.
                : (constraints.maxWidth >= 380 ? 290.0 : 316.0);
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
                      borderRadius: AppRadii.cover,
                    ),
                  );
                  Widget heading() => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'CURRENTLY READING',
                        style: AppTextStyles.labelSmall.copyWith(
                          color: c.onArtworkSecondary,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.6,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        book.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.editorialHeading.copyWith(
                          color: c.onArtwork,
                          fontSize: 20,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        book.author,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.bodySmall.copyWith(
                          color: c.onArtworkSecondary,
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
                            minHeight: 6,
                            backgroundColor: c.artworkPanel,
                            color: c.onArtwork,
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
                          color: c.onArtwork,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (remaining != null && remaining > 0)
                        Text(
                          '$remaining pages left'
                          '${estimate == null ? '' : ' · ~$estimate'}',
                          style: AppTextStyles.caption.copyWith(
                            color: c.onArtworkSecondary,
                          ),
                        ),
                    ],
                  );
                  Widget startButton() => SizedBox(
                    width: double.infinity,
                    // Solid white on the artwork: the one thing this card is
                    // for, and the thing the eye should land on.
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: c.onArtwork,
                        foregroundColor: c.artworkFallback,
                        minimumSize: const Size.fromHeight(
                          AppSpacing.buttonHeight,
                        ),
                      ),
                      onPressed: () async => widget.onStart(book),
                      icon: const Icon(AppIcons.playFill),
                      label: const Text('Start Reading Session'),
                    ),
                  );
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: ArtworkBackdrop(
                      coverUrl: book.book.coverUrl,
                      seed: book.id,
                      borderRadius: AppRadii.xl,
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Column(
                          children: [
                            Expanded(
                              child: InkWell(
                                onTap: () => Navigator.of(context).push<void>(
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        BookDetailScreen(book: book),
                                  ),
                                ),
                                borderRadius: BorderRadius.circular(
                                  AppRadii.lg,
                                ),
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
          child: Text(
            'Log pages manually',
            style: AppTextStyles.bodySmall.copyWith(color: c.primary),
          ),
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
    Haptics.selection();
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
      Haptics.medium();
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
                    icon: const Icon(AppIcons.minus),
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
                    icon: const Icon(AppIcons.add),
                    tooltip: 'Increase page',
                  ),
                ],
              ),
              if (total > 0) ...[
                Slider.adaptive(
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
                  const Icon(AppIcons.add),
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
          LayoutBuilder(
            builder: (context, _) {
              // Room for the cover plus two lines of title and one of author
              // at the reader's text size, so nothing under a cover clips.
              final scaler = MediaQuery.textScalerOf(context);
              final textHeight =
                  scaler.scale(AppTextStyles.labelMedium.fontSize!) * 1.4 * 2 +
                  scaler.scale(AppTextStyles.caption.fontSize!) * 1.4;
              return SizedBox(
                height: 168 + AppSpacing.sm + textHeight + AppSpacing.xs,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: books.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(width: AppSpacing.md),
                  itemBuilder: (_, index) {
                    final book = books[index];
                    void open() => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => BookDetailScreen(book: book),
                      ),
                    );
                    return Semantics(
                      button: true,
                      label: '${book.title} by ${book.author}',
                      excludeSemantics: true,
                      customSemanticsActions: {
                        const CustomSemanticsAction(
                          label: 'Start reading',
                        ): () =>
                            onStart(book),
                      },
                      child: GestureDetector(
                        onLongPress: () => onStart(book),
                        onTap: open,
                        child: SizedBox(
                          width: 112,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              BookCoverWidget(
                                book: book.book,
                                width: 112,
                                height: 168,
                                borderRadius: AppRadii.cover,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                book.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.labelMedium.copyWith(
                                  color: c.ink,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                book.author,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.caption.copyWith(
                                  color: c.inkSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              );
            },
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

  /// Two reads for every quote in the library — not four per book, which is
  /// what loading each book's whole content used to cost on every launch.
  Future<List<_HomeQuote>> _load() async {
    final shelf = widget.shelf;
    final quotes = await shelf.allQuotes();
    final personal = await shelf.allPersonalQuotes();
    return [
      for (final quote in quotes)
        if (shelf.bookById(quote.bookId) case final book?)
          _HomeQuote(quote: quote, book: book),
      for (final quote in personal)
        _HomeQuote(
          quote: Quote(
            id: quote.id,
            bookId: 'personal',
            text: quote.text,
            isFavorite: quote.isFavorite,
            createdAt: quote.createdAt,
            updatedAt: quote.updatedAt,
          ),
          book: null,
        ),
    ];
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
        final item = quotes[index];
        final book = item.book;
        void next() => setState(() => _offset++);
        return Semantics(
          button: true,
          label:
              'Quote of the day: ${item.quote.text}'
              '${book == null ? '' : ', from ${book.title}'}. Opens sharing.',
          excludeSemantics: true,
          customSemanticsActions: {
            const CustomSemanticsAction(label: 'Next quote'): next,
          },
          child: GestureDetector(
            onTap: () =>
                showQuoteShareSheet(context, quote: item.quote, book: book),
            onHorizontalDragEnd: (_) => next(),
            child: ArtworkBackdrop(
              coverUrl: book?.book.coverUrl ?? '',
              seed: book?.id ?? 'personal',
              borderRadius: AppRadii.xl,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'QUOTE OF THE DAY',
                            style: AppTextStyles.labelSmall.copyWith(
                              color: c.onArtworkSecondary,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                        Icon(
                          AppIcons.share,
                          size: 18,
                          color: c.onArtworkSecondary,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      item.quote.text.trim(),
                      style: AppTextStyles.headlineLarge.copyWith(
                        color: c.onArtwork,
                        height: 1.3,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    if (book != null)
                      Row(
                        children: [
                          SizedBox(
                            width: 30,
                            height: 45,
                            child: BookCoverWidget(
                              book: book.book,
                              width: 30,
                              height: 45,
                              borderRadius: AppRadii.xs,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  book.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.labelLarge.copyWith(
                                    color: c.onArtwork,
                                  ),
                                ),
                                Text(
                                  item.quote.page == null
                                      ? book.author
                                      : '${book.author} · p. ${item.quote.page}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.caption.copyWith(
                                    color: c.onArtworkSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                    else
                      Text(
                        widget.shelf
                                .authorForPersonalQuote(item.quote.id)
                                .isEmpty
                            ? 'Personal'
                            : widget.shelf.authorForPersonalQuote(
                                item.quote.id,
                              ),
                        style: AppTextStyles.labelLarge.copyWith(
                          color: c.onArtworkSecondary,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _HomeQuote {
  const _HomeQuote({required this.quote, required this.book});

  final Quote quote;
  final ShelfBook? book;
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
                  Icon(AppIcons.circle, size: 20, color: c.primary),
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
