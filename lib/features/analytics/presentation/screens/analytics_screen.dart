import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../app/state/shelf_state.dart';
import '../widgets/activity_heatmap.dart';
import '../widgets/genre_donut_chart.dart';
import '../widgets/monthly_bars.dart';
import '../widgets/pace_chart.dart';

/// Analytics screen, recreated from the Figma design.
///
/// Layout, spacing, type and colours follow the design exactly (402px frame:
/// 24px gutters, 16/24/24 scroll padding, 24px section gaps, 20px cards on
/// #FAFAFA, 32px title, segmented time selector).
///
/// Data honesty: genre distribution, book-length buckets and the longest book
/// are computed from the real library (Figma's sample values are the fallback
/// when the shelf is empty). Pace, heatmap, monthly bars, averages and streak
/// records are illustrative sample content — the app does not track reading
/// sessions yet — so every period tab renders its own fixed shape rather than
/// pretending to be history.
class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

enum _Period { week, month, year, all }

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  _Period _period = _Period.month;

  static const _labels = ['Week', 'Month', 'Year', 'All-Time'];

  static const _points = {
    _Period.week: [0.30, 0.55, 0.40, 0.70, 0.50, 0.80, 0.60],
    _Period.month: [0.15, 0.85, 0.45, 0.70, 0.20, 0.90, 0.50, 0.75, 0.40],
    _Period.year: [
      0.30, 0.50, 0.40, 0.65, 0.55, 0.75, 0.60, 0.80, 0.65, 0.85, 0.70, 0.90,
    ],
    _Period.all: [0.20, 0.35, 0.30, 0.50, 0.45, 0.60, 0.55, 0.75],
  };

  static const _axis = {
    _Period.week: ['Mon', 'Wed', 'Fri', 'Sun'],
    _Period.month: ['Jan 1', 'Jan 10', 'Jan 20', 'Jan 31'],
    _Period.year: ['Jan', 'Apr', 'Jul', 'Oct'],
    _Period.all: ['2021', '2022', '2023', '2024'],
  };

  static const _paceValue = {
    _Period.week: '28 pages/day avg',
    _Period.month: '32 pages/day avg',
    _Period.year: '29 pages/day avg',
    _Period.all: '26 pages/day avg',
  };

  static const _paceAvg = {
    _Period.week: 'avg 28',
    _Period.month: 'avg 32',
    _Period.year: 'avg 29',
    _Period.all: 'avg 26',
  };

  @override
  Widget build(BuildContext context) {
    final shelf = ShelfScope.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;

    final ink = dark ? AppColors.textPrimaryDark : AppColors.analyticsInk;
    final secondary =
        dark ? AppColors.textSecondaryDark : AppColors.analyticsSecondary;
    final card = dark ? AppColors.surfaceDark : AppColors.analyticsCard;
    final cardBorder = dark
        ? AppColors.borderDark
        : const Color(0x0D3C3C43); // rgba(60,60,67,0.05)
    const divider = Color(0x1A3C3C43); // rgba(60,60,67,0.10)

    final genres = shelf.genreCounts();
    final genreData = genres.isEmpty
        ? {'Fiction': 9, 'Non-Fiction': 5, 'Sci-Fi': 4}
        : genres;

    final books = shelf.allBooks;
    final short = books.where((b) => (b.totalPages ?? 0) < 250 && b.totalPages != null).length;
    final medium = books
        .where((b) => b.totalPages != null && b.totalPages! >= 250 && b.totalPages! <= 500)
        .length;
    final long = books.where((b) => (b.totalPages ?? 0) > 500).length;
    final lengths = books.isEmpty
        ? const [5, 11, 2]
        : [short, medium, long];

    final longest = shelf.longestBook;

    return Scaffold(
      backgroundColor: dark
          ? AppColors.backgroundDark
          : AppColors.backgroundCard,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header: title + time selector.
              Text(
                'Analytics',
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w700,
                  height: 39 / 32,
                  color: ink,
                ),
              ),
              const SizedBox(height: 14),
              _Segmented(
                labels: _labels,
                selected: _period.index,
                onSelect: (i) => setState(
                  () => _period = _Period.values[i],
                ),
                dark: dark,
              ),

              const SizedBox(height: 24),
              _Card(
                card: card,
                border: cardBorder,
                padding: 18,
                gap: 16,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Overline('READING PACE', color: secondary),
                      const SizedBox(height: 4),
                      Text(
                        _paceValue[_period]!,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: ink,
                        ),
                      ),
                    ],
                  ),
                  PaceChart(
                    points: _points[_period]!,
                    axisLabels: _axis[_period]!,
                    averageLabel: _paceAvg[_period]!,
                  ),
                ],
              ),

              const SizedBox(height: 24),
              _Card(
                card: card,
                border: cardBorder,
                padding: 18,
                gap: 12,
                children: [
                  _Overline('READING ACTIVITY', color: secondary),
                  const ActivityHeatmap(),
                ],
              ),

              const SizedBox(height: 24),
              _Card(
                card: card,
                border: cardBorder,
                padding: 18,
                gap: 16,
                children: [
                  _Overline('BOOKS PER MONTH', color: secondary),
                  const MonthlyBars(),
                ],
              ),

              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: _MiniStat(
                      card: card,
                      border: cardBorder,
                      secondary: secondary,
                      ink: ink,
                      label: 'AVG / MONTH',
                      value: '1,247',
                      delta: '▲ 12%',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _MiniStat(
                      card: card,
                      border: cardBorder,
                      secondary: secondary,
                      ink: ink,
                      label: 'AVG / ACTIVE DAY',
                      value: '38',
                      delta: '▲ 5%',
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 24),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _Card(
                      card: card,
                      border: cardBorder,
                      padding: 16,
                      gap: 12,
                      children: [
                        _Overline('TOP GENRES', color: secondary),
                        GenreDonutChart(genres: genreData),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _Card(
                      card: card,
                      border: cardBorder,
                      padding: 16,
                      gap: 12,
                      children: [
                        _Overline('BOOK LENGTHS', color: secondary),
                        _LengthBars(
                          counts: lengths,
                          secondary: secondary,
                          ink: ink,
                          dark: dark,
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 24),
              _Card(
                card: card,
                border: cardBorder,
                padding: 18,
                gap: 16,
                children: [
                  _Overline('PERSONAL RECORDS', color: secondary),
                  Column(
                    children: [
                      _Record(
                        label: 'Longest streak',
                        value: '23 days',
                        secondary: secondary,
                        ink: ink,
                        divider: divider,
                        last: false,
                      ),
                      _Record(
                        label: 'Best month',
                        value: 'March 2024',
                        secondary: secondary,
                        ink: ink,
                        divider: divider,
                        last: false,
                      ),
                      _Record(
                        label: 'Fastest finish',
                        value: '2 days',
                        secondary: secondary,
                        ink: ink,
                        divider: divider,
                        last: false,
                      ),
                      _Record(
                        label: 'Longest book',
                        value: longest == null
                            ? '847 pages'
                            : (longest.totalPages == null ? 'Unknown length' : '${longest.totalPages} pages'),
                        secondary: secondary,
                        ink: ink,
                        divider: divider,
                        last: true,
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Segmented Week/Month/Year/All-Time selector from the design.
class _Segmented extends StatelessWidget {
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;
  final bool dark;

  const _Segmented({
    required this.labels,
    required this.selected,
    required this.onSelect,
    required this.dark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: dark
            ? AppColors.surfaceVariantDark
            : AppColors.analyticsSegment,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: List.generate(labels.length, (i) {
          final active = i == selected;
          return Expanded(
            child: InkWell(
              onTap: () => onSelect(i),
              borderRadius: BorderRadius.circular(9),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: active
                      ? (dark ? AppColors.surfaceDark : Colors.white)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                  boxShadow: active
                      ? const [
                          BoxShadow(
                            color: Color(0x0A000000),
                            blurRadius: 12,
                            offset: Offset(0, 4),
                          ),
                        ]
                      : null,
                ),
                alignment: Alignment.center,
                child: Text(
                  labels[i],
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                    color: active
                        ? (dark
                              ? AppColors.textPrimaryDark
                              : AppColors.analyticsInk)
                        : (dark
                              ? AppColors.textSecondaryDark
                              : AppColors.analyticsSecondary),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

/// Shared Figma card: tinted fill, hairline border, 20px radius.
class _Card extends StatelessWidget {
  final Color card;
  final Color border;
  final double padding;
  final double gap;
  final List<Widget> children;

  const _Card({
    required this.card,
    required this.border,
    required this.padding,
    required this.gap,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: card,
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) SizedBox(height: gap),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _Overline extends StatelessWidget {
  final String text;
  final Color color;

  const _Overline(this.text, {required this.color});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: color,
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final Color card;
  final Color border;
  final Color secondary;
  final Color ink;
  final String label;
  final String value;
  final String delta;

  const _MiniStat({
    required this.card,
    required this.border,
    required this.secondary,
    required this.ink,
    required this.label,
    required this.value,
    required this.delta,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: card,
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: secondary,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: ink,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: AppColors.deltaGreenBg,
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Text(
                  delta,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: AppColors.deltaGreen,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LengthBars extends StatelessWidget {
  final List<int> counts;
  final Color secondary;
  final Color ink;
  final bool dark;

  const _LengthBars({
    required this.counts,
    required this.secondary,
    required this.ink,
    required this.dark,
  });

  @override
  Widget build(BuildContext context) {
    const labels = ['Short (<250p)', 'Medium', 'Long (>500p)'];
    final max = counts.fold<int>(1, (m, c) => c > m ? c : m);
    final track = dark ? AppColors.dividerDark : AppColors.analyticsSegment;
    return Column(
      children: List.generate(3, (i) {
        return Padding(
          padding: EdgeInsets.only(bottom: i == 2 ? 0 : 8),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    labels[i],
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: ink,
                    ),
                  ),
                  Text(
                    '${counts[i]} books',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: secondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Container(
                height: 6,
                decoration: BoxDecoration(
                  color: track,
                  borderRadius: BorderRadius.circular(100),
                ),
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: counts[i] / max,
                  child: Container(
                    height: 6,
                    decoration: BoxDecoration(
                      color: AppColors.analyticsLine,
                      borderRadius: BorderRadius.circular(100),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

class _Record extends StatelessWidget {
  final String label;
  final String value;
  final Color secondary;
  final Color ink;
  final Color divider;
  final bool last;

  const _Record({
    required this.label,
    required this.value,
    required this.secondary,
    required this.ink,
    required this.divider,
    required this.last,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: divider)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: secondary,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: ink,
            ),
          ),
        ],
      ),
    );
  }
}
