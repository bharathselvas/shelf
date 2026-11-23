import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import '../../domain/models/book.dart';

/// Shared row→domain mapping for the `books` table, including the V2
/// (Google Books) metadata columns.
Book bookFromRow(Row row) => Book(
  id: row['id'] as String,
  title: row['title'] as String,
  author: row['author'] as String,
  coverUrl: row['cover_url'] as String,
  synopsis: row['synopsis'] as String?,
  genres: (jsonDecode(row['genres'] as String) as List).cast<String>().toList(),
  totalPages: row['total_pages'] as int?,
  publisher: row['publisher'] as String?,
  publishedDate: row['published_date'] as String?,
  language: row['language'] as String?,
  isbn10: row['isbn10'] as String?,
  isbn13: row['isbn13'] as String?,
  previewLink: row['preview_link'] as String?,
  infoLink: row['info_link'] as String?,
  saleability: row['saleability'] as String?,
  listPrice: (row['list_price'] as num?)?.toDouble(),
  listPriceCurrency: row['list_price_currency'] as String?,
  retailPrice: (row['retail_price'] as num?)?.toDouble(),
  retailPriceCurrency: row['retail_price_currency'] as String?,
  buyLink: row['buy_link'] as String?,
  source: row['source'] as String,
  price: (row['price'] as num?)?.toDouble(),
  currency: row['currency'] as String,
  acquiredDate: DateTime.tryParse(row['acquired_date'] as String? ?? ''),
);

/// The column list for `INSERT INTO books`, kept next to the mapping.
const bookInsertColumns =
    'id, title, author, cover_url, synopsis, genres, total_pages, '
    'publisher, published_date, language, isbn10, isbn13, preview_link, '
    'info_link, saleability, list_price, list_price_currency, retail_price, '
    'retail_price_currency, buy_link, source, price, currency, acquired_date';

List<Object?> bookInsertValues(Book book) => [
  book.id,
  book.title,
  book.author,
  book.coverUrl,
  book.synopsis,
  jsonEncode(book.genres),
  book.totalPages,
  book.publisher,
  book.publishedDate,
  book.language,
  book.isbn10,
  book.isbn13,
  book.previewLink,
  book.infoLink,
  book.saleability,
  book.listPrice,
  book.listPriceCurrency,
  book.retailPrice,
  book.retailPriceCurrency,
  book.buyLink,
  book.source,
  book.price,
  book.currency,
  book.acquiredDate?.toIso8601String(),
];
