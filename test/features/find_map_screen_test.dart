import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/core/router.dart';
import 'package:hdb_carpark/data/user_location.dart';
import 'package:latlong2/latlong.dart';

import 'app_harness.dart';

LatLng _mapCentre(WidgetTester tester) =>
    MapCamera.of(tester.element(find.byType(TileLayer))).center;

/// Pans the map by hand, above the sheet and below the filter chips.
Future<void> _panMap(WidgetTester tester) async {
  await tester.dragFrom(const Offset(400, 300), const Offset(-150, 60));
  await tester.pumpAndSettle();
}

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

  group('following the user', () {
    late StreamController<UserLocation> updates;

    setUp(() => updates = StreamController<UserLocation>());
    tearDown(() => updates.close());

    Future<void> moveTo(WidgetTester tester, LatLng point) async {
      updates.add(Located(point));
      await tester.pumpAndSettle();
    }

    testWidgets('should_move_map_as_the_user_moves', (tester) async {
      await pumpCarparkApp(
        tester,
        location: Routes.find,
        userLocationUpdates: updates.stream,
      );
      await moveTo(tester, be12.location);
      expect(_mapCentre(tester), be12.location);

      await moveTo(tester, he12.location);

      expect(_mapCentre(tester), he12.location);
    });

    testWidgets('should_measure_distances_from_the_newest_position', (
      tester,
    ) async {
      await pumpCarparkApp(
        tester,
        location: Routes.find,
        userLocationUpdates: updates.stream,
      );
      await moveTo(tester, he12.location);
      expect(find.text('220 m'), findsNothing);

      await moveTo(tester, be12.location);

      expect(find.text('220 m'), findsOneWidget); // BE14 from BE12
    });

    testWidgets('should_glide_to_a_nearby_fix_over_a_second', (tester) async {
      await pumpCarparkApp(
        tester,
        location: Routes.find,
        userLocationUpdates: updates.stream,
      );
      await moveTo(tester, be12.location);
      // ~100 m north: a fix that a 1 s glide should cover.
      const next = LatLng(1.3339, 103.9330);

      updates.add(const Located(next));
      // One pump delivers the fix and starts the glide; then half its length.
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      final halfway = _mapCentre(tester).latitude;
      expect(halfway, greaterThan(be12.location.latitude + 0.0002));
      expect(halfway, lessThan(next.latitude - 0.0002));
      // The dot glides with the camera, so it stays centred while following.
      expect(
        tester.getCenter(find.bySemanticsLabel('Your location')),
        offsetMoreOrLessEquals(tester.getCenter(find.byType(FlutterMap)), epsilon: 2),
      );

      await tester.pumpAndSettle();
      expect(_mapCentre(tester), next);
    });

    testWidgets('should_jump_to_a_far_fix', (tester) async {
      await pumpCarparkApp(
        tester,
        location: Routes.find,
        userLocationUpdates: updates.stream,
      );
      await moveTo(tester, be12.location);

      updates.add(Located(he12.location)); // ~13 km away
      await tester.pump();
      await tester.pump();

      expect(_mapCentre(tester), he12.location);
    });

    testWidgets('should_stop_following_once_the_user_pans_the_map', (
      tester,
    ) async {
      await pumpCarparkApp(
        tester,
        location: Routes.find,
        userLocationUpdates: updates.stream,
      );
      await moveTo(tester, be12.location);
      await _panMap(tester);
      final panned = _mapCentre(tester);

      await moveTo(tester, be14.location);

      expect(_mapCentre(tester), panned);
    });

    testWidgets('should_follow_again_after_my_location', (tester) async {
      await pumpCarparkApp(
        tester,
        location: Routes.find,
        userLocationUpdates: updates.stream,
      );
      await moveTo(tester, be12.location);
      await _panMap(tester);

      await tester.tap(find.byTooltip('My location'));
      await tester.pumpAndSettle();
      expect(_mapCentre(tester), be12.location);

      await moveTo(tester, be14.location);
      expect(_mapCentre(tester), be14.location);
    });

    testWidgets('should_stay_on_a_chosen_carpark_while_the_user_moves', (
      tester,
    ) async {
      await pumpCarparkApp(
        tester,
        location: Routes.findCarpark('HE12'),
        userLocationUpdates: updates.stream,
      );

      await moveTo(tester, be12.location);

      expect(_mapCentre(tester), he12.location);
    });
  });

  testWidgets('should_say_a_frozen_carparks_pin_may_not_be_live', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpCarparkApp(
      tester,
      location: Routes.findCarpark('BE14'),
      halfHourAgo: defaultCurrent(),
    );
    await tester.pump(const Duration(seconds: 20));
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel(
        'Carpark BE14, selected, 85 free car lots, may not be live',
      ),
      findsOneWidget,
    );
    semantics.dispose();
  });
}
