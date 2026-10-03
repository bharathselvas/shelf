import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../mock/mock_analytics.dart';
import '../../../../mock/models/analytics.dart';
import '../widgets/reading_activity_grid.dart';
import '../widgets/books_per_month_chart.dart';
import '../widgets/genre_donut_chart.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  int _selectedPeriod = 1; // 0=Week, 1=Month, 2=Year, 3=All-Time
  final List<String> _periods = ['Week', 'Month', 'Year', 'All-Time'];

  AnalyticsData get _data => MockAnalytics.monthData;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundLight,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.screenPadding, 20, AppSpacing.screenPadding, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Analytics', style: AppTextStyles.displayMedium),
              const SizedBox(height: AppSpacing.lg),

              // Period tabs
              _PeriodTabBar(
                tabs: _periods,
                selected: _selectedPeriod,
                onSelected: (i) => setState(() => _selectedPeriod = i),
              ),
              const SizedBox(height: AppSpacing.xxl),

              // Reading Pace
              _SectionLabel(label: 'READING PACE'),
              const SizedBox(height: 8),
              Text(
                '${_data.pace.average} pages/day avg',
                style: AppTextStyles.headlineLarge.copyWith(
                    fontSize: 26, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              _ReadingPaceChart(data: _data.pace),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: _data.pace.labels
                    .map((l) => Text(l, style: AppTextStyles.caption))
                    .toList(),
              ),
              const SizedBox(height: AppSpacing.xxl),
              const Divider(color: AppColors.divider),
              const SizedBox(height: AppSpacing.xxl),

              // Reading Activity
              _SectionLabel(label: 'READING ACTIVITY'),
              const SizedBox(height: AppSpacing.lg),
              ReadingActivityGrid(cells: _data.activity),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${_data.weeksActive} Weeks Active',
                    style: AppTextStyles.caption,
                  ),
                  Row(
                    children: [
                      Text('Less ', style: AppTextStyles.caption),
                      _ActivityLegend(),
                      Text(' More', style: AppTextStyles.caption),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xxl),
              const Divider(color: AppColors.divider),
              const SizedBox(height: AppSpacing.xxl),

              // Books per Month
              _SectionLabel(label: 'BOOKS PER MONTH'),
              const SizedBox(height: AppSpacing.lg),
              BooksPerMonthChart(data: _data.booksPerMonth),
              const SizedBox(height: AppSpacing.xxl),
              const Divider(color: AppColors.divider),
              const SizedBox(height: AppSpacing.xxl),

              // Avg stats row
              Row(
                children: [
                  Expanded(
                    child: _StatCard(
                      label: 'AVG / MONTH',
                      value: _data.avgPagesPerMonth.toLocale(),
                      growth: _data.avgMonthGrowth,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _StatCard(
                      label: 'AVG / ACTIVE DAY',
                      value: '${_data.avgPagesPerActiveDay}',
                      growth: _data.avgActiveDayGrowth,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xxl),
              const Divider(color: AppColors.divider),
              const SizedBox(height: AppSpacing.xxl),

              // Top Genres + Book Lengths row
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _SectionLabel(label: 'TOP GENRES'),
                        const SizedBox(height: 12),
                        GenreDonutChart(genres: _data.topGenres),
                      ],
                    ),
                  ),
                  const SizedBox(width: 24),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _SectionLabel(label: 'BOOK LENGTHS'),
                        const SizedBox(height: 12),
                        ..._data.bookLengths.map(
                          (b) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    b.label,
                                    style: AppTextStyles.bodySmall,
                                  ),
                                ),
                                Text(
                                  '${b.count} books',
                                  style: AppTextStyles.labelMedium.copyWith(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xxl),
              const Divider(color: AppColors.divider),
              const SizedBox(height: AppSpacing.xxl),

              // Personal Records
              _SectionLabel(label: 'PERSONAL RECORDS'),
              const SizedBox(height: AppSpacing.lg),
              _PersonalRecordsTable(records: _data.personalRecords),
              const SizedBox(height: AppSpacing.xl),
            ],
          ),
        ),
      ),
    );
  }
}

extension _IntFormat on int {
  String toLocale() {
    if (this >= 1000) {
      return '${(this / 1000).toStringAsFixed(this % 1000 == 0 ? 0 : 1)}k';
    }
    return toString();
  }
}

class _SectionLabel extends StatelessWidget {
  final String label;
  const _SectionLabel({required this.label});

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: AppTextStyles.sectionHeader.copyWith(
        color: AppColors.textSecondary,
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.8,
      ),
    );
  }
}

class _PeriodTabBar extends StatelessWidget {
  final List<String> tabs;
  final int selected;
  final ValueChanged<int> onSelected;

  const _PeriodTabBar({
    required this.tabs,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: List.generate(tabs.length, (i) {
          final isSelected = i == selected;
          return Expanded(
            child: GestureDetector(
              onTap: () => onSelected(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color:
                      isSelected ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.05),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ]
                      : null,
                ),
                child: Center(
                  child: Text(
                    tabs[i],
                    style: AppTextStyles.labelMedium.copyWith(
                      color: isSelected
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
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

class _ReadingPaceChart extends StatelessWidget {
  final ReadingPaceData data;
  const _ReadingPaceChart({required this.data});

  @override
  Widget build(BuildContext context) {
    final spots = data.values.asMap().entries.map((e) {
      return FlSpot(e.key.toDouble(), e.value);
    }).toList();

    return SizedBox(
      height: 100,
      child: LineChart(
        LineChartData(
          gridData: FlGridData(
            show: true,
            drawHorizontalLine: true,
            horizontalInterval: 20,
            getDrawingHorizontalLine: (_) => FlLine(
              color: AppColors.divider,
              strokeWidth: 1,
              dashArray: [4, 4],
            ),
            drawVerticalLine: false,
          ),
          titlesData: const FlTitlesData(show: false),
          borderData: FlBorderData(show: false),
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              isCurved: true,
              color: AppColors.primary,
              barWidth: 2,
              isStrokeCapRound: true,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AppColors.primary.withValues(alpha: 0.15),
                    AppColors.primary.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
            if (data.referenceAverage != null)
              LineChartBarData(
                spots: [
                  FlSpot(0, data.referenceAverage!),
                  FlSpot(spots.length.toDouble() - 1, data.referenceAverage!),
                ],
                isCurved: false,
                color: AppColors.textTertiary,
                barWidth: 1,
                dashArray: [6, 4],
                dotData: const FlDotData(show: false),
                belowBarData: BarAreaData(show: false),
              ),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final double growth;

  const _StatCard({
    required this.label,
    required this.value,
    required this.growth,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: AppTextStyles.sectionHeader.copyWith(fontSize: 10)),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(value, style: AppTextStyles.headlineMedium),
              const SizedBox(width: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.streakLight,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.arrow_upward,
                        size: 10, color: AppColors.streak),
                    Text(
                      '${growth.toInt()}%',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: AppColors.streak,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PersonalRecordsTable extends StatelessWidget {
  final PersonalRecords records;
  const _PersonalRecordsTable({required this.records});

  @override
  Widget build(BuildContext context) {
    final rows = [
      ('Longest streak', '${records.longestStreakDays} days'),
      ('Best month', records.bestMonth),
      ('Fastest finish', '${records.fastestFinishDays} days'),
      ('Longest book', '${records.longestBookPages} pages'),
    ];
    return Column(
      children: rows.map((row) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Text(row.$1, style: AppTextStyles.bodyMedium),
              const Spacer(),
              Text(row.$2,
                  style: AppTextStyles.labelLarge.copyWith(
                    fontWeight: FontWeight.w600,
                  )),
            ],
          ),
        );
      }).toList(),
    );
  }
}

class _ActivityLegend extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _LegendBox(color: AppColors.activityLight),
        _LegendBox(color: AppColors.activityMedium),
        _LegendBox(color: AppColors.activityActive),
      ],
    );
  }
}

class _LegendBox extends StatelessWidget {
  final Color color;
  const _LegendBox({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 12,
      height: 12,
      margin: const EdgeInsets.symmetric(horizontal: 1),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}
