// Shelf smoke test: the composed app builds without error.

import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/main.dart';

import 'test_state.dart';

void main() {
  testWidgets('ShelfApp smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(ShelfApp(state: testMocks()));

    // Verify that app builds without error.
    expect(find.byType(ShelfApp), findsOneWidget);
  });
}
