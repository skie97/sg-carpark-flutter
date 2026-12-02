import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/core/router.dart';
import 'package:hdb_carpark/data/recent_searches_store.dart';
import 'package:hdb_carpark/features/search/search_screen.dart';

import 'app_harness.dart';

void main() {
  Finder resultRow(String number) => find.byKey(SearchScreen.resultKey(number));

  testWidgets('should_find_carparks_by_street_with_live_lots', (tester) async {
    await pumpCarparkApp(tester, location: Routes.search);

    await tester.enterText(find.byType(EditableText), 'bedok north');
    await tester.pumpAndSettle();

    expect(resultRow('BE12'), findsOneWidget);
    expect(resultRow('BE14'), findsOneWidget);
    expect(resultRow('HE12'), findsNothing);
    expect(
      find.descendant(of: resultRow('BE14'), matching: find.text('85')),
      findsOneWidget,
    );
  });

  testWidgets('should_find_carparks_by_number_prefix', (tester) async {
    await pumpCarparkApp(tester, location: Routes.search);

    await tester.tap(find.text('Carpark no.'));
    await tester.enterText(find.byType(EditableText), 'BE1');
    await tester.pumpAndSettle();

    expect(resultRow('BE12'), findsOneWidget);
    expect(resultRow('BE14'), findsOneWidget);
    expect(resultRow('HE12'), findsNothing);
  });

  testWidgets('should_say_when_nothing_matches', (tester) async {
    await pumpCarparkApp(tester, location: Routes.search);

    await tester.enterText(find.byType(EditableText), 'zzz');
    await tester.pumpAndSettle();

    expect(find.text('No carparks match “zzz”'), findsOneWidget);
  });

  testWidgets('should_remember_search_when_result_opened', (tester) async {
    final app = await pumpCarparkApp(tester, location: Routes.search);

    await tester.enterText(find.byType(EditableText), 'bedok north');
    await tester.pumpAndSettle();
    await tester.tap(resultRow('BE12'));
    await tester.pumpAndSettle();

    expect(find.text('of 105 car lots free'), findsOneWidget);
    expect(await app.container.read(recentSearchesProvider.future), [
      'bedok north',
    ]);
  });

  testWidgets('should_show_recent_searches_when_query_empty', (tester) async {
    await pumpCarparkApp(
      tester,
      location: Routes.search,
      storedPreferences: {
        'recent_searches': ['BE1', 'bedok north'],
      },
    );

    expect(find.text('Recent'), findsOneWidget);
    await tester.tap(find.text('bedok north'));
    await tester.pumpAndSettle();

    expect(resultRow('BE12'), findsOneWidget);
  });
}
