/// Per-book reader-generated content: notes, page bookmarks, saved quotes and
/// a single personal rating/review.
///
/// All four are **local and private**: they exist only in the reader's own
/// database and in their own export file. There is no public review, no
/// sharing and no review aggregation. Nothing here is fetched from, or written
/// to, any external service.
///
/// Every one of these is a plain domain value with validation in the
/// constructor, so an invalid record cannot be constructed — and therefore
/// cannot be persisted, imported or shown.
library;

/// A reader's note about a book, optionally pinned to a page.
///
/// Invariants: [id] and [bookId] are non-empty, [text] is non-blank, and
/// [page] is `null` or non-negative.
class Note {
  final String id;
  final String bookId;

  /// The note body. Never blank.
  final String text;

  /// Page the note refers to, or `null` for a book-level note.
  final int? page;

  final DateTime createdAt;
  final DateTime updatedAt;

  Note({
    required this.id,
    required this.bookId,
    required String text,
    this.page,
    required this.createdAt,
    DateTime? updatedAt,
  }) : text = text.trim(),
       updatedAt = updatedAt ?? createdAt {
    if (id.trim().isEmpty) {
      throw ArgumentError.value(id, 'id', 'Note id must be non-empty.');
    }
    if (bookId.trim().isEmpty) {
      throw ArgumentError.value(
        bookId,
        'bookId',
        'Note bookId must be non-empty.',
      );
    }
    if (this.text.isEmpty) {
      throw ArgumentError.value(text, 'text', 'Note text must be non-empty.');
    }
    final page = this.page;
    if (page != null && page < 0) {
      throw ArgumentError.value(page, 'page', 'Note page must be >= 0.');
    }
  }

  bool get isPinnedToPage => page != null;

  Note copyWith({
    String? text,
    int? page,
    bool clearPage = false,
    DateTime? updatedAt,
  }) => Note(
    id: id,
    bookId: bookId,
    text: text ?? this.text,
    page: clearPage ? null : (page ?? this.page),
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  @override
  bool operator ==(Object other) =>
      other is Note &&
      other.id == id &&
      other.bookId == bookId &&
      other.text == text &&
      other.page == page;

  @override
  int get hashCode => Object.hash(id, bookId, text, page);

  @override
  String toString() => 'Note($id, book: $bookId, page: $page)';
}

/// A bookmark at a specific page of a book.
class Bookmark {
  final String id;
  final String bookId;

  /// The bookmarked page. Always >= 0.
  final int page;

  /// Optional reader-supplied label.
  final String? label;

  final DateTime createdAt;

  Bookmark({
    required this.id,
    required this.bookId,
    required this.page,
    String? label,
    required this.createdAt,
  }) : label = (label == null || label.trim().isEmpty) ? null : label.trim() {
    if (id.trim().isEmpty) {
      throw ArgumentError.value(id, 'id', 'Bookmark id must be non-empty.');
    }
    if (bookId.trim().isEmpty) {
      throw ArgumentError.value(
        bookId,
        'bookId',
        'Bookmark bookId must be non-empty.',
      );
    }
    if (page < 0) {
      throw ArgumentError.value(page, 'page', 'Bookmark page must be >= 0.');
    }
  }

  /// The unique key for a bookmark's slot: one per book page.
  String get slotKey => '$bookId#$page';

  Bookmark copyWith({int? page, String? label}) => Bookmark(
    id: id,
    bookId: bookId,
    page: page ?? this.page,
    label: label ?? this.label,
    createdAt: createdAt,
  );

  @override
  bool operator ==(Object other) =>
      other is Bookmark &&
      other.id == id &&
      other.bookId == bookId &&
      other.page == page &&
      other.label == label;

  @override
  int get hashCode => Object.hash(id, bookId, page, label);

  @override
  String toString() => 'Bookmark($id, book: $bookId, page: $page)';
}

/// A quote the reader saved from a book, with an optional page reference.
///
/// Quotes are entered **by hand**. Shelf never extracts text from a book or a
/// preview: that would be copying someone else's copyrighted text at scale, and
/// the product has no such feature.
class Quote {
  final String id;
  final String bookId;

  /// The quoted text. Never blank.
  final String text;

  /// Page the quote was found on, or `null`.
  final int? page;
  final bool isFavorite;

  final DateTime createdAt;
  final DateTime updatedAt;

  Quote({
    required this.id,
    required this.bookId,
    required String text,
    this.page,
    this.isFavorite = false,
    required this.createdAt,
    DateTime? updatedAt,
  }) : text = text.trim(),
       updatedAt = updatedAt ?? createdAt {
    if (id.trim().isEmpty) {
      throw ArgumentError.value(id, 'id', 'Quote id must be non-empty.');
    }
    if (bookId.trim().isEmpty) {
      throw ArgumentError.value(
        bookId,
        'bookId',
        'Quote bookId must be non-empty.',
      );
    }
    if (this.text.isEmpty) {
      throw ArgumentError.value(text, 'text', 'Quote text must be non-empty.');
    }
    final page = this.page;
    if (page != null && page < 0) {
      throw ArgumentError.value(page, 'page', 'Quote page must be >= 0.');
    }
  }

  Quote copyWith({
    String? text,
    int? page,
    bool clearPage = false,
    bool? isFavorite,
    DateTime? updatedAt,
  }) => Quote(
    id: id,
    bookId: bookId,
    text: text ?? this.text,
    page: clearPage ? null : (page ?? this.page),
    isFavorite: isFavorite ?? this.isFavorite,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  @override
  bool operator ==(Object other) =>
      other is Quote &&
      other.id == id &&
      other.bookId == bookId &&
      other.text == text &&
      other.page == page &&
      other.isFavorite == isFavorite;

  @override
  int get hashCode => Object.hash(id, bookId, text, page, isFavorite);

  @override
  String toString() => 'Quote($id, book: $bookId, page: $page)';
}

/// A reader-created quote that is not attributed to a book.
class PersonalQuote {
  final String id;
  final String text;
  final bool isFavorite;
  final DateTime createdAt;
  final DateTime updatedAt;

  PersonalQuote({
    required this.id,
    required String text,
    this.isFavorite = false,
    required this.createdAt,
    DateTime? updatedAt,
  }) : text = text.trim(),
       updatedAt = updatedAt ?? createdAt {
    if (id.trim().isEmpty) {
      throw ArgumentError.value(id, 'id', 'Quote id must be non-empty.');
    }
    if (this.text.isEmpty) {
      throw ArgumentError.value(text, 'text', 'Quote text must be non-empty.');
    }
  }

  PersonalQuote copyWith({
    String? text,
    bool? isFavorite,
    DateTime? updatedAt,
  }) => PersonalQuote(
    id: id,
    text: text ?? this.text,
    isFavorite: isFavorite ?? this.isFavorite,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
}

/// A reader's private 1–5 star rating and optional written review for a book.
///
/// One per book, enforced by the primary key. `review` may be absent: a rating
/// alone is a complete review.
class Review {
  final String bookId;

  /// 1–5 stars.
  final int rating;

  /// Optional free text. Blank is normalised to `null`.
  final String? review;

  final DateTime createdAt;
  final DateTime updatedAt;

  Review({
    required this.bookId,
    required this.rating,
    String? review,
    required this.createdAt,
    DateTime? updatedAt,
  }) : review = (review == null || review.trim().isEmpty)
           ? null
           : review.trim(),
       updatedAt = updatedAt ?? createdAt {
    if (bookId.trim().isEmpty) {
      throw ArgumentError.value(
        bookId,
        'bookId',
        'Review bookId must be non-empty.',
      );
    }
    if (rating < 1 || rating > 5) {
      throw ArgumentError.value(
        rating,
        'rating',
        'Rating must be between 1 and 5.',
      );
    }
  }

  bool get hasText => review != null;

  Review copyWith({int? rating, String? review, DateTime? updatedAt}) => Review(
    bookId: bookId,
    rating: rating ?? this.rating,
    review: review ?? this.review,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  @override
  bool operator ==(Object other) =>
      other is Review &&
      other.bookId == bookId &&
      other.rating == rating &&
      other.review == review;

  @override
  int get hashCode => Object.hash(bookId, rating, review);

  @override
  String toString() => 'Review($bookId, $rating★)';
}
