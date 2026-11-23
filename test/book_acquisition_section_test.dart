import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/features/book/presentation/widgets/book_acquisition_section.dart';

void main() {
  Book book() => Book(
    id: 'b1',
    title: 'Book',
    author: 'Author',
    coverUrl: '',
    genres: const [],
    totalPages: 300,
  );

  testWidgets('source selection persists built-in acquisition values', (
    tester,
  ) async {
    AcquisitionDetails? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BookAcquisitionSection(
            book: book(),
            customSources: const [],
            onSave: (value) => saved = value,
          ),
        ),
      ),
    );

    expect(find.text('Bought'), findsOneWidget);
    await tester.tap(find.text('Bought'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gift'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save details'));
    await tester.pumpAndSettle();

    expect(saved?.source, 'Gift');
    expect(saved?.price, isNull);
    expect(saved?.acquiredDate, isNull);
  });

  testWidgets('custom sources can be added and reused as suggestions', (
    tester,
  ) async {
    AcquisitionDetails? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BookAcquisitionSection(
            book: book(),
            customSources: const [],
            onSave: (value) => saved = value,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Bought'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add source'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Book Club');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Paid something?'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '4.50');
    await tester.tap(find.text('Save details'));
    await tester.pumpAndSettle();

    expect(saved?.source, 'Book Club');
    expect(saved?.price, 4.5);
    expect(saved?.acquiredDate, isNotNull);
  });
}
