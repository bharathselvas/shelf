import '../models/shelf_book.dart';

enum BookSpendingPeriod { month, year }

/// One pass over the shelf produces the source counts and both spending views.
class BookSourceSummary {
  const BookSourceSummary({
    required this.sourceCounts,
    required this.totalSpentByCurrency,
    required this.paidBooksByCurrency,
    required this.totalSpentBySource,
    required this.periodSpentByCurrency,
    required this.periodPaidBooksByCurrency,
    required this.periodSpentBySource,
  });

  static const builtInSources = [
    'Bought',
    'Gift',
    'Library',
    'Borrowed',
    'Free',
  ];

  final Map<String, int> sourceCounts;
  final Map<String, double> totalSpentByCurrency;
  final Map<String, int> paidBooksByCurrency;
  final Map<String, Map<String, double>> totalSpentBySource;
  final Map<String, double> periodSpentByCurrency;
  final Map<String, int> periodPaidBooksByCurrency;
  final Map<String, Map<String, double>> periodSpentBySource;

  int get totalPaidBooks =>
      paidBooksByCurrency.values.fold(0, (sum, count) => sum + count);

  int get periodPaidBooks =>
      periodPaidBooksByCurrency.values.fold(0, (sum, count) => sum + count);

  List<String> get sources {
    final custom =
        sourceCounts.keys
            .where((source) => !builtInSources.contains(source))
            .toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return [...builtInSources, ...custom];
  }
}

/// Summarizes book sources in O(n), without repository reads or currency FX.
///
/// Lifetime totals include every priced book. The selected-period totals use
/// acquisition dates and keep currencies separate rather than implying an
/// exchange rate that Shelf does not have.
class BookSourceSelector {
  const BookSourceSelector._();

  static BookSourceSummary summarize({
    required Iterable<ShelfBook> books,
    required BookSpendingPeriod period,
    required DateTime nowLocal,
  }) {
    final sourceCounts = <String, int>{};
    final totalSpent = <String, double>{};
    final paidBooks = <String, int>{};
    final periodSpent = <String, double>{};
    final periodPaidBooks = <String, int>{};
    final periodBySource = <String, Map<String, double>>{};
    final totalBySource = <String, Map<String, double>>{};

    for (final entry in books) {
      final book = entry.book;
      final source = book.source.trim().isEmpty ? 'Bought' : book.source.trim();
      final currency = book.currency.toUpperCase();
      sourceCounts.update(source, (count) => count + 1, ifAbsent: () => 1);

      final isPaid = source == 'Bought' || book.price != null;
      if (!isPaid) continue;

      paidBooks.update(currency, (count) => count + 1, ifAbsent: () => 1);
      if (book.price != null) {
        totalSpent.update(
          currency,
          (amount) => amount + book.price!,
          ifAbsent: () => book.price!,
        );
        final sourceTotals = totalBySource.putIfAbsent(source, () => {});
        sourceTotals.update(
          currency,
          (amount) => amount + book.price!,
          ifAbsent: () => book.price!,
        );
      }

      final acquiredDate = book.acquiredDate;
      if (acquiredDate == null || !_inPeriod(acquiredDate, period, nowLocal)) {
        continue;
      }
      periodPaidBooks.update(currency, (count) => count + 1, ifAbsent: () => 1);
      if (book.price == null) continue;
      periodSpent.update(
        currency,
        (amount) => amount + book.price!,
        ifAbsent: () => book.price!,
      );
      final sourceTotals = periodBySource.putIfAbsent(source, () => {});
      sourceTotals.update(
        currency,
        (amount) => amount + book.price!,
        ifAbsent: () => book.price!,
      );
    }

    return BookSourceSummary(
      sourceCounts: Map<String, int>.unmodifiable(sourceCounts),
      totalSpentByCurrency: Map<String, double>.unmodifiable(totalSpent),
      paidBooksByCurrency: Map<String, int>.unmodifiable(paidBooks),
      totalSpentBySource: Map<String, Map<String, double>>.unmodifiable({
        for (final entry in totalBySource.entries)
          entry.key: Map<String, double>.unmodifiable(entry.value),
      }),
      periodSpentByCurrency: Map<String, double>.unmodifiable(periodSpent),
      periodPaidBooksByCurrency: Map<String, int>.unmodifiable(periodPaidBooks),
      periodSpentBySource: Map<String, Map<String, double>>.unmodifiable({
        for (final entry in periodBySource.entries)
          entry.key: Map<String, double>.unmodifiable(entry.value),
      }),
    );
  }

  static bool _inPeriod(
    DateTime date,
    BookSpendingPeriod period,
    DateTime now,
  ) {
    if (date.year != now.year) return false;
    return period == BookSpendingPeriod.year || date.month == now.month;
  }
}
