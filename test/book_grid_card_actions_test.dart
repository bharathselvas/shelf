import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/features/book/presentation/widgets/book_cover_widget.dart';

/// A grid card's actions are a long-press away, as on iOS, and are reachable
/// without the gesture through accessibility custom actions.
void main() {
  final book = ShelfBook(
    book: Book(
      id: 'b1',
      title: 'Piranesi',
      author: 'Susanna Clarke',
      coverUrl: '',
      genres: const [],
      totalPages: 272,
    ),
  );

  Future<List<String>> pump(WidgetTester tester) async {
    final performed = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 120,
              height: 260,
              child: BookGridCard(
                book: book,
                onTap: () {},
                onAction: (action, _) => performed.add(action),
              ),
            ),
          ),
        ),
      ),
    );
    return performed;
  }

  testWidgets('long-press offers the actions and runs the choice', (
    tester,
  ) async {
    final performed = await pump(tester);
    await tester.longPress(find.byType(BookGridCard));
    await tester.pumpAndSettle();

    expect(find.text('Start Reading'), findsOneWidget);
    expect(find.text('Mark Finished'), findsOneWidget);
    expect(find.text('Remove from Shelf'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);

    await tester.tap(find.text('Start Reading'));
    await tester.pumpAndSettle();
    expect(performed, ['startReading']);
  });

  testWidgets('cancel performs nothing', (tester) async {
    final performed = await pump(tester);
    await tester.longPress(find.byType(BookGridCard));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(performed, isEmpty);
  });

  testWidgets('screen readers get every action without the gesture', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pump(tester);
    final node = tester.getSemantics(
      find
          .descendant(
            of: find.byType(BookGridCard),
            matching: find.byType(Semantics),
          )
          .first,
    );
    final labels = <String>[];
    void collect(SemanticsNode n) {
      for (final id in n.getSemanticsData().customSemanticsActionIds ?? []) {
        labels.add(CustomSemanticsAction.getAction(id)!.label!);
      }
      n.visitChildren((c) {
        collect(c);
        return true;
      });
    }

    collect(node);
    expect(labels, containsAll(['Start Reading', 'Remove from Shelf']));
    handle.dispose();
  });
}
