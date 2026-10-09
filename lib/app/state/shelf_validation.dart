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
  unknownBook('That book is not on your shelf.'),
  bookFinished('This book is already finished.'),
  sessionNotFound('That reading session no longer exists.'),
  sessionIsActive('The running session cannot be edited here. End it first.'),
  emptyText('This cannot be empty.'),
  duplicateBookmark('That page is already bookmarked.'),
  invalidGoalTarget('Choose a target of at least 1.'),
  unsupported('This action is not available on this device.');

  const ShelfValidationError(this.message);

  /// Reader-facing text. Never contains SQL, file paths or identifiers.
  final String message;
}