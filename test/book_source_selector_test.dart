import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_status.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/domain/services/book_source_selector.dart';

ShelfBook _book(
  String id, {
  String source = 'Bought',
  double? price,
  String currency = 'USD',
  DateTime? acquiredDate,
}) => ShelfBook(
  book: Book(
    id: id,
    title: id,
    author: 'Author',
    coverUrl: '',
    genres: const [],
    source: source,
    price: price,
    currency: currency,
    acquiredDate: acquiredDate,
  ),
  status: ReadingStatus.wantToRead,
);

void main() {
  final now = DateTime(2026, 10, 15);

  test('keeps lifetime totals grouped by currency and counts paid books', () {
    final summary = BookSourceSelector.summarize(
      books: [
        _book('usd', price: 12.5, acquiredDate: DateTime(2026, 10, 8)),
        _book(
          'eur',
          source: 'Bookshop',
          price: 8,
          currency: 'EUR',
          acquiredDate: DateTime(2026, 9, 8),
        ),
        _book('gift', source: 'Gift'),
      ],
      period: BookSpendingPeriod.month,
      nowLocal: now,
    );

    expect(summary.totalSpentByCurrency, {'USD': 12.5, 'EUR': 8});
    expect(summary.totalPaidBooks, 2);
    expect(summary.sourceCounts['Gift'], 1);
    expect(summary.periodSpentByCurrency, {'USD': 12.5});
    expect(summary.periodSpentBySource['Bought'], {'USD': 12.5});
  });

  test('year view includes dated purchases from other months, not undated', () {
    final summary = BookSourceSelector.summarize(
      books: [
        _book('bought', price: 10, acquiredDate: DateTime(2026, 1, 2)),
        _book(
          'custom',
          source: 'Bookshop',
          price: 5,
          currency: 'EUR',
          acquiredDate: DateTime(2026, 7, 2),
        ),
        _book('undated', price: 3),
      ],
      period: BookSpendingPeriod.year,
      nowLocal: now,
    );

    expect(summary.totalSpentByCurrency, {'USD': 13, 'EUR': 5});
    expect(summary.periodSpentByCurrency, {'USD': 10, 'EUR': 5});
    expect(summary.periodPaidBooksByCurrency, {'USD': 1, 'EUR': 1});
  });
}
