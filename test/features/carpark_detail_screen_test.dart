import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/core/router.dart';
import 'package:hdb_carpark/data/saved_carparks_store.dart';
import 'package:hdb_carpark/domain/saved_carpark.dart';

import 'app_harness.dart';

void main() {
  testWidgets('should_show_free_and_total_car_lots_and_updated_time', (
    tester,
  ) async {
    await pumpCarparkApp(tester, location: Routes.carpark('BE12'));

    expect(find.text('BE12'), findsWidgets);
    expect(find.text('30'), findsOneWidget);
    expect(find.text('of 105 car lots free'), findsOneWidget);
    expect(find.text('Motorcycle: 10 of 66 free'), findsOneWidget);
    expect(find.text('Updated 22:10'), findsOneWidget);
    expect(find.textContaining('Not updated'), findsNothing);
  });

  testWidgets('should_show_thirty_minute_trend_without_a_heading', (
    tester,
  ) async {
    await pumpCarparkApp(tester, location: Routes.carpark('BE12'));

    expect(find.text('Last 30 minutes'), findsNothing);
    expect(find.text('−20 lots'), findsOneWidget);
    expect(find.text('in 30 min'), findsOneWidget);
    expect(find.text('Filling fast'), findsOneWidget);
  });

  testWidgets('should_show_free_lots_every_15_minutes_for_3_hours_with_now_last', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpCarparkApp(tester, location: Routes.carpark('BE12'));

    expect(find.text('Past 3 hours'), findsOneWidget);
    // The harness answers every past time with the half-hour-ago snapshot.
    expect(
      find.bySemanticsLabel(
        'Free car lots every 15 minutes over the past 3 hours: '
        '19:15 50, 19:30 50, 19:45 50, 20:00 50, 20:15 50, 20:30 50, '
        '20:45 50, 21:00 50, 21:15 50, 21:30 50, 21:45 50, 22:00 50, now 30',
      ),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('should_show_free_lots_and_time_when_a_past_bar_is_tapped', (
    tester,
  ) async {
    await pumpCarparkApp(tester, location: Routes.carpark('BE12'));
    final bar = find.byTooltip('50 free lots at 22:00');
    await tester.ensureVisible(bar);

    await tester.tap(bar);
    await tester.pumpAndSettle();

    expect(find.text('50 free lots at 22:00'), findsOneWidget);
  });

  testWidgets('should_show_free_lots_now_when_the_current_bar_is_tapped', (
    tester,
  ) async {
    await pumpCarparkApp(tester, location: Routes.carpark('BE12'));
    final bar = find.byTooltip('30 free lots now');
    await tester.ensureVisible(bar);

    await tester.tap(bar);
    await tester.pumpAndSettle();

    expect(find.text('30 free lots now'), findsOneWidget);
  });

  testWidgets('should_suggest_nearby_alternative_when_filling', (tester) async {
    await pumpCarparkApp(tester, location: Routes.carpark('BE12'));
    await tester.scrollUntilVisible(find.text('Nearby with space'), 200);

    expect(find.text('Nearby with space'), findsOneWidget);
    expect(find.text('85 free · 220 m'), findsOneWidget);
  });

  testWidgets('should_not_suggest_alternative_when_steady_and_roomy', (
    tester,
  ) async {
    await pumpCarparkApp(tester, location: Routes.carpark('BE14'));

    expect(find.text('Nearby with space'), findsNothing);
  });

  testWidgets('should_mark_stale_reading', (tester) async {
    await pumpCarparkApp(
      tester,
      location: Routes.carpark('BE12'),
      current: snapshotOf([
        liveCar('BE12', 30, 105, updatedAt: testNow.subtract(const Duration(minutes: 41))),
      ]),
    );

    expect(find.text('Updated 21:30'), findsOneWidget);
    expect(find.text('Not updated for over 30 min'), findsOneWidget);
  });

  testWidgets('should_warn_when_counts_have_not_changed_in_days', (
    tester,
  ) async {
    // Every past snapshot (30 min, a day, a week ago) equals the current one.
    await pumpCarparkApp(
      tester,
      location: Routes.carpark('BE14'),
      halfHourAgo: defaultCurrent(),
    );
    await tester.pump(const Duration(seconds: 20)); // next poll tick
    await tester.pumpAndSettle();

    expect(find.text('Count unchanged for days, may not be live'), findsOneWidget);
  });

  testWidgets('should_not_warn_when_counts_are_changing', (tester) async {
    await pumpCarparkApp(tester, location: Routes.carpark('BE14'));
    await tester.pump(const Duration(seconds: 20));
    await tester.pumpAndSettle();

    expect(find.textContaining('may not be live'), findsNothing);
  });

  testWidgets('should_show_full_label_when_no_lots_free', (tester) async {
    await pumpCarparkApp(tester, location: Routes.carpark('HE12'));

    expect(find.text('Full'), findsOneWidget);
  });

  testWidgets('should_show_static_information', (tester) async {
    await pumpCarparkApp(tester, location: Routes.carpark('BE12'));
    await tester.scrollUntilVisible(find.text('Gantry height'), 200);

    expect(find.text('Free parking'), findsOneWidget);
    expect(find.text('Night parking'), findsOneWidget);
    expect(find.text('2.1 m'), findsOneWidget);
  });

  testWidgets('should_save_and_unsave_carpark', (tester) async {
    final app = await pumpCarparkApp(tester, location: Routes.carpark('BE12'));
    await tester.scrollUntilVisible(find.text('Save'), 200);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Saved'), findsOneWidget);
    expect(
      await app.container.read(savedCarparksProvider.future),
      [const SavedCarpark(number: 'BE12')],
    );

    await tester.tap(find.text('Saved'));
    await tester.pumpAndSettle();
    expect(await app.container.read(savedCarparksProvider.future), isEmpty);
  });

  testWidgets('should_show_carpark_and_its_neighbours_on_the_map', (
    tester,
  ) async {
    await pumpCarparkApp(tester, location: Routes.carpark('BE12'));

    await tester.tap(find.byTooltip('Show on map'));
    await tester.pumpAndSettle();

    expect(find.text('Near BE12'), findsOneWidget);
    expect(find.text('220 m'), findsOneWidget);
  });

  testWidgets('should_say_not_found_for_unknown_carpark', (tester) async {
    await pumpCarparkApp(tester, location: Routes.carpark('NOPE'));

    expect(find.text('Carpark NOPE not found'), findsOneWidget);
  });

  testWidgets('should_meet_tap_target_guidelines', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpCarparkApp(tester, location: Routes.carpark('BE12'));

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    semantics.dispose();
  });
}
