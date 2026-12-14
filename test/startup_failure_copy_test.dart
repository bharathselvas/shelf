import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/main.dart';

/// A storage failure at startup speaks plainly; the raw exception is one tap
/// away for a bug report, never the headline.
void main() {
  testWidgets('hides the raw exception until asked', (tester) async {
    await tester.pumpWidget(
      ShelfStartupFailureApp(
        error: StateError('DatabaseException(disk I/O error)'),
        onRetry: () async {},
      ),
    );
    expect(find.text('Shelf could not start'), findsOneWidget);
    expect(find.textContaining('Nothing has been deleted'), findsOneWidget);
    expect(find.textContaining('DatabaseException'), findsNothing);

    await tester.tap(find.text('Show details'));
    await tester.pump();
    expect(find.textContaining('DatabaseException'), findsOneWidget);
  });
}
