import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/core/widgets/shelf_dialogs.dart';

void main() {
  /// Opens the picker; the record holds its pending result. (Returning the
  /// Future directly from an async function would wait for it to complete.)
  Future<({Future<DateTime?> result})> open(
    WidgetTester tester, {
    required DateTime initial,
    DateTime? minimum,
    DateTime? maximum,
  }) async {
    late BuildContext ctx;
    {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              ctx = context;
              return const SizedBox();
            },
          ),
        ),
      );
      final result = showShelfDatePicker(
        ctx,
        initial: initial,
        minimum: minimum,
        maximum: maximum,
      );
      await tester.pumpAndSettle();
      return (result: result);
    }
  }

  testWidgets('Done returns the date, clamped into range', (tester) async {
    final max = DateTime(2026, 10, 8);
    final pending = await open(
      tester,
      // A start after the maximum would assert inside the wheel.
      initial: DateTime(2027, 1, 1),
      minimum: DateTime(2000),
      maximum: max,
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(CupertinoDatePicker), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(await pending.result, max);
  });

  testWidgets('Cancel returns nothing', (tester) async {
    final pending = await open(tester, initial: DateTime(2026, 5, 1));
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await pending.result, isNull);
  });
}
