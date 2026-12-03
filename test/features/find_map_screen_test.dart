import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/core/router.dart';
import 'package:hdb_carpark/data/user_location.dart';

import 'app_harness.dart';

void main() {
  testWidgets('should_show_onemap_tiles_with_onemap_attribution', (tester) async {
    await pumpCarparkApp(tester, location: Routes.find);

    final tiles = tester.widget<TileLayer>(find.byType(TileLayer));
    expect(tiles.urlTemplate, startsWith('https://www.onemap.gov.sg/maps/tiles/Default/'));
    expect(
      find.text('OneMap © contributors | Singapore Land Authority'),
      findsOneWidget,
    );
    expect(find.textContaining('OpenStreetMap'), findsNothing);
  });

  testWidgets('should_list_nearest_carparks_with_distance_when_located', (
    tester,
  ) async {
    await pumpCarparkApp(
      tester,
      location: Routes.find,
      userLocation: () async => Located(be12.location),
    );

    expect(find.text('Nearest carparks'), findsOneWidget);
    expect(find.text('220 m'), findsOneWidget); // BE14 from BE12
  });

  testWidgets('should_say_location_not_allowed_when_permission_denied', (
    tester,
  ) async {
    await pumpCarparkApp(
      tester,
      location: Routes.find,
      userLocation: () async =>
          const LocationUnavailable(LocationProblem.notAllowed),
    );

    expect(
      find.text('Location not allowed — near central Singapore'),
      findsOneWidget,
    );
    expect(find.text('220 m'), findsNothing);
  });

  testWidgets('should_say_no_fix_yet_rather_than_location_off', (
    tester,
  ) async {
    await pumpCarparkApp(
      tester,
      location: Routes.find,
      userLocation: () async => const LocationUnavailable(LocationProblem.noFix),
    );

    expect(
      find.text('Can’t find you yet — near central Singapore'),
      findsOneWidget,
    );
  });

  testWidgets('should_show_map_while_location_is_still_coming', (
    tester,
  ) async {
    final pending = Completer<UserLocation>();
    await pumpCarparkApp(
      tester,
      location: Routes.find,
      userLocation: () => pending.future,
    );

    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.text('Finding your location…'), findsOneWidget);

    pending.complete(Located(be12.location));
    await tester.pumpAndSettle();
    expect(find.text('Nearest carparks'), findsOneWidget);
  });

  testWidgets('should_keep_map_mounted_when_relocating', (tester) async {
    await pumpCarparkApp(
      tester,
      location: Routes.find,
      userLocation: () async => Located(be12.location),
    );
    final mapBefore = tester.state(find.byType(FlutterMap));

    await tester.tap(find.byTooltip('My location'));
    await tester.pump();

    expect(tester.state(find.byType(FlutterMap)), same(mapBefore));
    await tester.pumpAndSettle();
  });

  group('opened for one carpark', () {
    testWidgets('should_centre_on_carpark_and_list_neighbours_from_it', (
      tester,
    ) async {
      await pumpCarparkApp(
        tester,
        location: Routes.findCarpark('BE12'),
        // The user is far away; the sheet still measures from BE12.
        userLocation: () async => Located(he12.location),
      );

      final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
      expect(map.options.initialCenter, be12.location);
      expect(find.text('Near BE12'), findsOneWidget);
      expect(find.text('220 m'), findsOneWidget); // BE14 from BE12
    });

    testWidgets('should_mark_the_chosen_carparks_pin_as_selected', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpCarparkApp(tester, location: Routes.findCarpark('BE12'));

      expect(
        find.bySemanticsLabel('Carpark BE12, selected, 30 free car lots'),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('should_go_back_to_nearest_carparks_when_cleared', (
      tester,
    ) async {
      await pumpCarparkApp(
        tester,
        location: Routes.findCarpark('BE12'),
        userLocation: () async => Located(be12.location),
      );

      await tester.tap(find.byTooltip('Show nearest to me'));
      await tester.pumpAndSettle();

      expect(find.text('Near BE12'), findsNothing);
      expect(find.text('Nearest carparks'), findsOneWidget);
    });

    testWidgets('should_ignore_an_unknown_carpark', (tester) async {
      await pumpCarparkApp(
        tester,
        location: Routes.findCarpark('NOPE'),
        userLocation: () async => Located(be12.location),
      );

      expect(find.text('Nearest carparks'), findsOneWidget);
    });
  });
}
