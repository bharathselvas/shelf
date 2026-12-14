/// Validation failures a reader can hit when creating or editing a record.
///
/// A typed enum rather than a bare [ArgumentError] so the UI can map a failure
/// to a specific, actionable message ("End time must be after the start time")
/// instead of surfacing a raw exception string. The domain constructors still
/// throw [ArgumentError] as the last line of defence; this is the layer that
/// catches that and names the problem in product terms.
enum ShelfValidationError {
  endBeforeStart('The end time must be after the start time.'),
  endPageBeforeStartPage('The end page must be at or after the start page.'),
  negativePage('Page numbers cannot be negative.'),
  pageBeyondBookLength('That page is past the end of this book.'),
  unknownBook('That book is not on your shelf.'),
  bookFinished('This book is already finished.'),
  sessionNotFound('That reading session no longer exists.'),
  emptyText('This cannot be empty.'),
  duplicateBookmark('That page is already bookmarked.'),
  invalidGoalTarget('Choose a target of at least 1.'),
  alreadyOnShelf('That book is already on your shelf.'),
  invalidStatusTransition('That change is not allowed from this status.'),
  invalidRating('Choose a rating between 1 and 5 stars.'),
  invalidAvatarUrl('That photo could not be used. Try choosing it again.'),
  emptyProfileName('Enter a name for your profile.'),
  invalidAcquisitionDetails('Check the source, price, and currency.'),
  invalidBookLength('Enter a page count greater than zero.'),
  profileNotEditable('Your profile cannot be edited on this device.'),
  totalsUnavailable('Your reading totals could not be read.'),
  noteNotFound('That note no longer exists.'),
  quoteNotFound('That quote no longer exists.'),
  bookmarkNotFound('That bookmark no longer exists.'),
  goalNotFound('That goal no longer exists.'),
  reviewNotFound('That rating no longer exists.'),
  unsupported('This action is not available on this device.');

  const ShelfValidationError(this.message);

  /// Reader-facing text. Never contains SQL, file paths or identifiers.
  final String message;
}
