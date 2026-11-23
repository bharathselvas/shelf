import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_status.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/domain/repositories/book_repository.dart';

import 'helpers/mock/mock_shelf_repository.dart';
import 'test_state.dart';

const _oldCover =
    'https://books.google.com/books/content?id=coverid&printsec=frontcover&img=1&zoom=2&source=gbs_api';
const _newCover =
    'https://books.google.com/books/content?id=coverid&printsec=frontcover&img=1&zoom=1&imgtk=token&source=gbs_api';

Book _book(String coverUrl) => Book(
  id: 'coverid',
  title: 'A Book',
  author: 'An Author',
  coverUrl: coverUrl,
  synopsis: '',
  genres: const [],
  totalPages: 100,
);

class _RefreshingBookRepository implements BookRepository {
  _RefreshingBookRepository(this.book);

  final Book book;
  int lookups = 0;

  @override
  Future<Book?> getBook(String id) async {
    lookups++;
    return id == book.id ? book : null;
  }

  @override
  Future<List<Book>> getCatalogue() async => [book];

  @override
  Future<List<Book>> searchBooks(String query) async => [book];
}

void main() {
  test('refreshes only a stale Google cover and persists it once', () async {
    final repository = _RefreshingBookRepository(_book(_newCover));
    final shelf = MockShelfRepository(
      seed: [
        ShelfBook(
          book: _book(_oldCover),
          status: ReadingStatus.reading,
          currentPage: 37,
        ),
      ],
    );
    final state = testMocks(shelf: shelf, bookRepository: repository);
    addTearDown(state.dispose);
    await state.init();

    expect(await state.refreshStaleBookCover('coverid'), isTrue);
    expect(state.bookById('coverid')!.book.coverUrl, _newCover);
    expect(state.bookById('coverid')!.status, ReadingStatus.reading);
    expect(state.bookById('coverid')!.currentPage, 37);
    expect(await state.refreshStaleBookCover('coverid'), isFalse);
    expect(repository.lookups, 1);
  });

  test('does not query catalogue for a current cover URL', () async {
    final book = _book(_newCover);
    final repository = _RefreshingBookRepository(book);
    final state = testMocks(
      shelf: MockShelfRepository(
        seed: [ShelfBook(book: book, status: ReadingStatus.wantToRead)],
      ),
      bookRepository: repository,
    );
    addTearDown(state.dispose);
    await state.init();

    expect(await state.refreshStaleBookCover('coverid'), isFalse);
    expect(repository.lookups, 0);
  });
}
