import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/core/router.dart';
import 'package:hdb_carpark/data/saved_carparks_store.dart';
import 'package:hdb_carpark/domain/saved_carpark.dart';
import 'package:hdb_carpark/features/search/search_screen.dart';

import 'app_harness.dart';

/// Mall and URA carparks from LTA DataMall, served by the proxy: free lots
/// only, with no trend.
void main() {
  group('detail', () {
    testWidgets('should_show_free_lots_without_a_total_or_fill_bar', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpCarparkApp(
        tester,
        location: Routes.carpark(suntec.id),
        dataMall: dataMallSnapshot(freeLots: 120),
      );

      expect(find.text('Suntec City'), findsWidgets);
      expect(find.text('Mall'), findsOneWidget); // the badge
      expect(find.text('120'), findsOneWidget);
      expect(find.text('car lots free'), findsOneWidget);
      expect(find.textContaining(' of '), findsNothing);
      expect(find.bySemanticsLabel(RegExp(r'% full$')), findsNothing);
      expect(find.text('Updated 22:11'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('should_show_no_trend', (tester) async {
      await pumpCarparkApp(
        tester,
        location: Routes.carpark(suntec.id),
        dataMall: dataMallSnapshot(),
      );

      expect(find.textContaining('Trend'), findsNothing);
      expect(find.textContaining(' min'), findsNothing);
      expect(find.text('Past 3 hours'), findsNothing);
    });

    testWidgets('should_say_not_found_when_no_proxy_is_configured', (tester) async {
      await pumpCarparkApp(tester, location: Routes.carpark(suntec.id));

      expect(find.text('Carpark not found'), findsOneWidget);
    });
  });

  testWidgets('should_mark_the_carpark_on_the_map', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpCarparkApp(
      tester,
      location: Routes.findCarpark(suntec.id),
      dataMall: dataMallSnapshot(freeLots: 120),
    );

    expect(
      find.bySemanticsLabel('Suntec City, selected, 120 free car lots'),
      findsOneWidget,
    );
    expect(find.text('Near Suntec City'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('should_find_the_carpark_by_name', (tester) async {
    await pumpCarparkApp(
      tester,
      location: Routes.search,
      dataMall: dataMallSnapshot(freeLots: 120),
    );

    await tester.enterText(find.byType(EditableText), 'suntec');
    await tester.pumpAndSettle();

    final row = find.byKey(SearchScreen.resultKey(suntec.id));
    expect(row, findsOneWidget);
    expect(find.descendant(of: row, matching: find.text('120')), findsOneWidget);
  });

  testWidgets('should_show_a_saved_carpark_with_its_live_lots', (tester) async {
    await pumpCarparkApp(
      tester,
      location: Routes.saved,
      dataMall: dataMallSnapshot(freeLots: 120),
      storedPreferences: {
        savedCarparksKey: SavedCarpark.encodeList([SavedCarpark(number: suntec.id)]),
      },
    );

    expect(find.text('Suntec City'), findsOneWidget);
    expect(find.text('Mall'), findsOneWidget);
    expect(find.text('120'), findsOneWidget);
  });

  testWidgets('should_poll_the_proxy_with_the_live_feed', (tester) async {
    final app = await pumpCarparkApp(
      tester,
      location: Routes.saved,
      dataMall: dataMallSnapshot(),
    );

    expect(app.dataMallSource!.calls, 1);
  });
}
