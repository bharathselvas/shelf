/// Immutable catalogue metadata for a book.
///
/// This describes what a book IS — identity, authorship and extent — not how
/// it is rendered and not where it sits on anyone's shelf. Shelf state
/// (status, progress) lives in [ShelfBook].
///
/// [id] is the stable external identifier: for Google Books results it is the
/// Google Books volume ID; for local/mock books it is the local catalogue id.
///
/// [totalPages] is nullable: the Google Books API does not always report a
/// page count, and the domain never invents one. A null count renders as
/// "Page X" rather than "X of 0".
class Book {
  final String id;
  final String title;
  final String author;
  final String coverUrl;
  final String? synopsis;
  final List<String> genres;
  final int? totalPages;

  // Extended metadata, primarily from Google Books. All optional — never
  // invented; null/empty means "the provider did not supply this".
  final String? publisher;
  final String? publishedDate;
  final String? language;
  final String? isbn10;
  final String? isbn13;
  final String? previewLink;
  final String? infoLink;
  final String? saleability;
  final double? listPrice;
  final String? listPriceCurrency;
  final double? retailPrice;
  final String? retailPriceCurrency;
  final String? buyLink;
  final String source;
  final double? price;
  final String currency;
  final DateTime? acquiredDate;

  Book({
    required this.id,
    required this.title,
    required this.author,
    required this.coverUrl,
    this.synopsis,
    required this.genres,
    this.totalPages,
    this.publisher,
    this.publishedDate,
    this.language,
    this.isbn10,
    this.isbn13,
    this.previewLink,
    this.infoLink,
    this.saleability,
    this.listPrice,
    this.listPriceCurrency,
    this.retailPrice,
    this.retailPriceCurrency,
    this.buyLink,
    String source = 'Bought',
    this.price,
    String currency = 'USD',
    DateTime? acquiredDate,
  }) : source = source.trim().isEmpty ? 'Bought' : source.trim(),
       currency = currency.trim().isEmpty
           ? 'USD'
           : currency.trim().toUpperCase(),
       acquiredDate = acquiredDate == null
           ? null
           : DateTime(acquiredDate.year, acquiredDate.month, acquiredDate.day) {
    if (price != null && (!price!.isFinite || price! < 0)) {
      throw ArgumentError.value(
        price,
        'price',
        'Price must be finite and >= 0.',
      );
    }
  }

  /// An independent copy, so mutating one holder never affects another.
  Book copy() => Book(
    id: id,
    title: title,
    author: author,
    coverUrl: coverUrl,
    synopsis: synopsis,
    genres: List<String>.of(genres),
    totalPages: totalPages,
    publisher: publisher,
    publishedDate: publishedDate,
    language: language,
    isbn10: isbn10,
    isbn13: isbn13,
    previewLink: previewLink,
    infoLink: infoLink,
    saleability: saleability,
    listPrice: listPrice,
    listPriceCurrency: listPriceCurrency,
    retailPrice: retailPrice,
    retailPriceCurrency: retailPriceCurrency,
    buyLink: buyLink,
    source: source,
    price: price,
    currency: currency,
    acquiredDate: acquiredDate,
  );

  /// Returns the same catalogue record with a refreshed cover location.
  Book withCoverUrl(String value) => Book(
    id: id,
    title: title,
    author: author,
    coverUrl: value,
    synopsis: synopsis,
    genres: List<String>.of(genres),
    totalPages: totalPages,
    publisher: publisher,
    publishedDate: publishedDate,
    language: language,
    isbn10: isbn10,
    isbn13: isbn13,
    previewLink: previewLink,
    infoLink: infoLink,
    saleability: saleability,
    listPrice: listPrice,
    listPriceCurrency: listPriceCurrency,
    retailPrice: retailPrice,
    retailPriceCurrency: retailPriceCurrency,
    buyLink: buyLink,
    source: source,
    price: price,
    currency: currency,
    acquiredDate: acquiredDate,
  );

  /// Returns the same record filed under the reader's own choice of genres.
  Book withGenres(List<String> value) => Book(
    id: id,
    title: title,
    author: author,
    coverUrl: coverUrl,
    synopsis: synopsis,
    genres: List<String>.of(value),
    totalPages: totalPages,
    publisher: publisher,
    publishedDate: publishedDate,
    language: language,
    isbn10: isbn10,
    isbn13: isbn13,
    previewLink: previewLink,
    infoLink: infoLink,
    saleability: saleability,
    listPrice: listPrice,
    listPriceCurrency: listPriceCurrency,
    retailPrice: retailPrice,
    retailPriceCurrency: retailPriceCurrency,
    buyLink: buyLink,
    source: source,
    price: price,
    currency: currency,
    acquiredDate: acquiredDate,
  );

  Book withAcquisitionDetails({
    required String source,
    required double? price,
    required String currency,
    required DateTime? acquiredDate,
  }) => Book(
    id: id,
    title: title,
    author: author,
    coverUrl: coverUrl,
    synopsis: synopsis,
    genres: List<String>.of(genres),
    totalPages: totalPages,
    publisher: publisher,
    publishedDate: publishedDate,
    language: language,
    isbn10: isbn10,
    isbn13: isbn13,
    previewLink: previewLink,
    infoLink: infoLink,
    saleability: saleability,
    listPrice: listPrice,
    listPriceCurrency: listPriceCurrency,
    retailPrice: retailPrice,
    retailPriceCurrency: retailPriceCurrency,
    buyLink: buyLink,
    source: source,
    price: price,
    currency: currency,
    acquiredDate: acquiredDate,
  );

  Book withTotalPages(int? value) => Book(
    id: id,
    title: title,
    author: author,
    coverUrl: coverUrl,
    synopsis: synopsis,
    genres: List<String>.of(genres),
    totalPages: value,
    publisher: publisher,
    publishedDate: publishedDate,
    language: language,
    isbn10: isbn10,
    isbn13: isbn13,
    previewLink: previewLink,
    infoLink: infoLink,
    saleability: saleability,
    listPrice: listPrice,
    listPriceCurrency: listPriceCurrency,
    retailPrice: retailPrice,
    retailPriceCurrency: retailPriceCurrency,
    buyLink: buyLink,
    source: source,
    price: price,
    currency: currency,
    acquiredDate: acquiredDate,
  );
}
