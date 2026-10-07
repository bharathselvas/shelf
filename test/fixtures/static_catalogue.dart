import 'package:shelf/domain/models/book.dart';

/// Static catalogue behind the [BookRepository] contract.
///
/// This is *catalogue data*, not the user's library: a book only enters the
/// shelf when added through the shelf repository. Every accessor hands out
/// fresh copies, so callers can never mutate the shared templates.
class MockCatalogue {
  MockCatalogue._();

  static final Book interiorArchitecture = Book(
    id: 'book-001',
    title: 'Interior Architecture',
    author: 'Annette de Keyser',
    coverUrl: 'https://covers.openlibrary.org/b/id/8739161-L.jpg',
    synopsis:
        'An exploration of spaces, physical layouts, and architectural interior expressions across modern European design studios. Annette de Keyser details the structural transitions, minimalist interventions, and light curation protocols that shape contemporary structures.',
    genres: ['Fantasy', 'Adventure'],
    totalPages: 480,
  );

  static final Book designSystems = Book(
    id: 'book-002',
    title: 'Design Systems',
    author: 'Annette de Keyser',
    coverUrl: 'https://covers.openlibrary.org/b/id/8739095-L.jpg',
    synopsis:
        'A comprehensive guide to building scalable design systems for modern digital products.',
    genres: ['Design', 'Technology'],
    totalPages: 320,
  );

  static final Book silentWoods = Book(
    id: 'book-003',
    title: 'Silent Woods',
    author: 'Marcus Vance',
    coverUrl: 'https://covers.openlibrary.org/b/id/8739196-L.jpg',
    synopsis:
        'A haunting tale set in the dark forests of Northern Europe, where silence holds ancient secrets.',
    genres: ['Fiction', 'Mystery'],
    totalPages: 356,
  );

  static final Book theLoom = Book(
    id: 'book-004',
    title: 'The Loom',
    author: 'H. J. Cole',
    coverUrl: 'https://covers.openlibrary.org/b/id/8739222-L.jpg',
    synopsis:
        'The grand tapestry of civilisation, woven from a million individual threads of human story.',
    genres: ['Historical', 'Fiction'],
    totalPages: 412,
  );

  static final Book blueOcean = Book(
    id: 'book-005',
    title: 'Blue Ocean',
    author: 'Sarah Lin',
    coverUrl: 'https://covers.openlibrary.org/b/id/8225261-L.jpg',
    synopsis:
        'Making the competition irrelevant by creating uncontested market space.',
    genres: ['Non-fiction', 'Business'],
    totalPages: 296,
  );

  static final Book sandsOfTime = Book(
    id: 'book-006',
    title: 'Sands of Time',
    author: 'P. K. Roy',
    coverUrl: 'https://covers.openlibrary.org/b/id/8739080-L.jpg',
    synopsis:
        'An epic journey across the deserts of antiquity, following an archaeologist who uncovers a lost civilisation.',
    genres: ['Adventure', 'Historical'],
    totalPages: 510,
  );

  static final Book constellate = Book(
    id: 'book-007',
    title: 'Constellate',
    author: 'R. G. Black',
    coverUrl: 'https://covers.openlibrary.org/b/id/8739100-L.jpg',
    synopsis:
        'A science-fiction odyssey through the furthest reaches of the known universe.',
    genres: ['Sci-fi', 'Adventure'],
    totalPages: 438,
  );

  static final Book starlessSea = Book(
    id: 'book-008',
    title: 'The Starless Sea',
    author: 'Erin Morgenstern',
    coverUrl: 'https://covers.openlibrary.org/b/id/8739110-L.jpg',
    synopsis:
        'A young man finds a book with a story that contains his own portrait, launching him into a world of mystery.',
    genres: ['Fantasy', 'Fiction'],
    totalPages: 512,
  );

  static final List<Book> _all = [
    interiorArchitecture,
    designSystems,
    silentWoods,
    theLoom,
    blueOcean,
    sandsOfTime,
    constellate,
    starlessSea,
  ];

  /// Fresh, independent copies of the catalogue.
  static List<Book> catalogue() => _all.map((b) => b.copy()).toList();
}
