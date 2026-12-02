import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/core/router.dart';
import 'package:hdb_carpark/data/saved_carparks_store.dart';
import 'package:hdb_carpark/domain/saved_carpark.dart';
import 'package:material_ui/material_ui.dart';

import 'app_harness.dart';

void main() {
  final storedHome = {
    savedCarparksKey: SavedCarpark.encodeList([
      const SavedCarpark(number: 'BE12', nickname: 'Home'),
    ]),
  };

  testWidgets('should_explain_empty_state', (tester) async {
    await pumpCarparkApp(tester, location: Routes.saved);

    expect(find.text('No saved carparks yet'), findsOneWidget);
  });

  testWidgets('should_show_nickname_live_lots_and_trend', (tester) async {
    await pumpCarparkApp(
      tester,
      location: Routes.saved,
      storedPreferences: storedHome,
    );

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('BLK 110 BEDOK NORTH STREET 2'), findsOneWidget);
    expect(find.text('30'), findsOneWidget);
    expect(find.text('−20 in 30 min · Filling fast'), findsOneWidget);
  });

  testWidgets('should_persist_alert_toggle_and_schedule_check', (tester) async {
    final app = await pumpCarparkApp(
      tester,
      location: Routes.saved,
      storedPreferences: storedHome,
    );

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(await app.container.read(savedCarparksProvider.future), [
      const SavedCarpark(number: 'BE12', nickname: 'Home', alertEnabled: true),
    ]);
    expect(app.scheduler.calls.last, isTrue);
  });

  testWidgets('should_open_detail_when_tapped', (tester) async {
    await pumpCarparkApp(
      tester,
      location: Routes.saved,
      storedPreferences: storedHome,
    );

    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();

    expect(find.text('of 105 car lots free'), findsOneWidget);
  });

  testWidgets('should_meet_tap_target_guidelines', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpCarparkApp(
      tester,
      location: Routes.saved,
      storedPreferences: storedHome,
    );

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    semantics.dispose();
  });
}
