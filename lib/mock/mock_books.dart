import 'models/book.dart';

/// Mock books — covers use network URLs (open-access book cover images).
/// OpenCode will replace these with real Google Books API data from Supabase.
class MockBooks {
  MockBooks._();

  static const Book interiorArchitecture = Book(
    id: 'book-001',
    title: 'Interior Architecture',
    author: 'Annette de Keyser',
    coverUrl: 'https://covers.openlibrary.org/b/id/8739161-L.jpg',
    synopsis:
        'An exploration of spaces, physical layouts, and architectural interior expressions across modern European design studios. Annette de Keyser details the structural transitions, minimalist interventions, and light curation protocols that shape contemporary structures.',
    genres: ['Fantasy', 'Adventure'],
    totalPages: 480,
    currentPage: 212,
    status: ReadingStatus.reading,
    dateAdded: '2024-01-15',
  );

  static const Book designSystems = Book(
    id: 'book-002',
    title: 'Design Systems',
    author: 'Annette K.',
    coverUrl: 'https://covers.openlibrary.org/b/id/8739095-L.jpg',
    synopsis:
        'A comprehensive guide to building scalable design systems for modern digital products.',
    genres: ['Design', 'Technology'],
    totalPages: 320,
    currentPage: 320,
    status: ReadingStatus.finished,
    dateAdded: '2023-11-01',
    dateFinished: '2023-12-15',
  );

  static const Book silentWoods = Book(
    id: 'book-003',
    title: 'Silent Woods',
    author: 'Marcus Vance',
    coverUrl: 'https://covers.openlibrary.org/b/id/8739196-L.jpg',
    synopsis:
        'A haunting tale set in the dark forests of Northern Europe, where silence holds ancient secrets.',
    genres: ['Fiction', 'Mystery'],
    totalPages: 356,
    currentPage: 356,
    status: ReadingStatus.finished,
    dateAdded: '2023-09-01',
    dateFinished: '2023-10-20',
  );

  static const Book theLoom = Book(
    id: 'book-004',
    title: 'The Loom',
    author: 'H. J. Cole',
    coverUrl: 'https://covers.openlibrary.org/b/id/8739222-L.jpg',
    synopsis:
        'The grand tapestry of civilisation, woven from a million individual threads of human story.',
    genres: ['Historical', 'Fiction'],
    totalPages: 412,
    currentPage: 0,
    status: ReadingStatus.wantToRead,
    dateAdded: '2024-02-01',
  );

  static const Book blueOcean = Book(
    id: 'book-005',
    title: 'Blue Ocean',
    author: 'Sarah Lin',
    coverUrl: 'https://covers.openlibrary.org/b/id/8225261-L.jpg',
    synopsis:
        'Making the competition irrelevant by creating uncontested market space.',
    genres: ['Non-fiction', 'Business'],
    totalPages: 296,
    currentPage: 0,
    status: ReadingStatus.wantToRead,
    dateAdded: '2024-01-20',
  );

  static const Book sandsOfTime = Book(
    id: 'book-006',
    title: 'Sands of Time',
    author: 'P. K. Roy',
    coverUrl: 'https://covers.openlibrary.org/b/id/8739161-L.jpg',
    synopsis:
        'An epic journey across the deserts of antiquity, following an archaeologist who uncovers a lost civilisation.',
    genres: ['Adventure', 'Historical'],
    totalPages: 510,
    currentPage: 0,
    status: ReadingStatus.wantToRead,
    dateAdded: '2024-01-25',
  );

  static const Book constellate = Book(
    id: 'book-007',
    title: 'Constellate',
    author: 'R. G. Black',
    coverUrl: 'https://covers.openlibrary.org/b/id/8739161-L.jpg',
    synopsis:
        'A science-fiction odyssey through the furthest reaches of the known universe.',
    genres: ['Sci-fi', 'Adventure'],
    totalPages: 438,
    currentPage: 120,
    status: ReadingStatus.reading,
    dateAdded: '2024-02-10',
  );

  static const Book starlessSea = Book(
    id: 'book-008',
    title: 'The Starless Sea',
    author: 'Erin Morgenstern',
    coverUrl: 'https://covers.openlibrary.org/b/id/8739161-L.jpg',
    synopsis:
        'A young man finds a book with a story that contains his own portrait, launching him into a world of mystery.',
    genres: ['Fantasy', 'Fiction'],
    totalPages: 512,
    currentPage: 0,
    status: ReadingStatus.wantToRead,
    dateAdded: '2024-02-20',
  );

  static const List<Book> allBooks = [
    interiorArchitecture,
    designSystems,
    silentWoods,
    theLoom,
    blueOcean,
    sandsOfTime,
    constellate,
    starlessSea,
  ];

  static List<Book> get readingBooks =>
      allBooks.where((b) => b.status == ReadingStatus.reading).toList();

  static List<Book> get finishedBooks =>
      allBooks.where((b) => b.status == ReadingStatus.finished).toList();

  static List<Book> get wantToReadBooks =>
      allBooks.where((b) => b.status == ReadingStatus.wantToRead).toList();

  /// The book currently being actively read (for home screen).
  static Book get currentlyReading => interiorArchitecture;

  /// Books visible in the shelf spine row at the top of the library screen.
  static List<Book> get shelfSpineBooks => allBooks.take(7).toList();
}
