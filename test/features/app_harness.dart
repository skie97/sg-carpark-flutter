import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/app.dart';
import 'package:hdb_carpark/core/clock.dart';
import 'package:hdb_carpark/core/router.dart';
import 'package:hdb_carpark/data/carpark_directory.dart';
import 'package:hdb_carpark/data/data_mall_availability_source.dart';
import 'package:hdb_carpark/data/live_availability_source.dart';
import 'package:hdb_carpark/data/recent_snapshots.dart';
import 'package:hdb_carpark/data/low_lot_alerts_background.dart';
import 'package:hdb_carpark/data/user_location.dart';
import 'package:hdb_carpark/domain/carpark.dart';
import 'package:hdb_carpark/domain/data_mall_snapshot.dart';
import 'package:hdb_carpark/domain/live_snapshot.dart';
import 'package:hdb_carpark/domain/lots.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../domain/carpark_fixtures.dart';

/// 22:11:36 SGT.
final testNow = DateTime.utc(2026, 12, 2, 14, 11, 36);

final be12 = carpark(
  'BE12',
  address: 'BLK 110 BEDOK NORTH STREET 2',
  location: const LatLng(1.3330, 103.9330),
);
final be14 = carpark(
  'BE14',
  address: 'BLK 205 BEDOK NORTH STREET 1',
  location: const LatLng(1.3350, 103.9330), // ~220 m north of BE12
);
final he12 = carpark(
  'HE12',
  address: 'BLK 78/81 REDHILL LANE',
  location: const LatLng(1.2870, 103.8170),
);

LiveAvailability liveCar(
  String number,
  int available,
  int total, {
  DateTime? updatedAt,
  LotCount? motorcycle,
}) => LiveAvailability(
  carparkNumber: number,
  lots: {
    LotType.car: LotCount(available: available, total: total),
    LotType.motorcycle: ?motorcycle,
  },
  updatedAt: updatedAt ?? testNow.subtract(const Duration(minutes: 1)),
);

LiveSnapshot snapshotOf(List<LiveAvailability> availability) => LiveSnapshot(
  takenAt: testNow,
  availability: {for (final a in availability) a.carparkNumber: a},
);

/// The default live state: BE12 filling (50 → 30 of 105), BE14 roomy, HE12 full.
LiveSnapshot defaultCurrent() => snapshotOf([
  liveCar('BE12', 30, 105, motorcycle: const LotCount(available: 10, total: 66)),
  liveCar('BE14', 85, 100),
  liveCar('HE12', 0, 50),
]);

LiveSnapshot defaultHalfHourAgo() => snapshotOf([
  liveCar('BE12', 50, 105),
  liveCar('BE14', 80, 100),
  liveCar('HE12', 3, 50),
]);

/// Suntec City, a DataMall (LTA) carpark.
final suntec = dataMallCarpark('1');

/// A DataMall snapshot taken at [at] (default [testNow]): Suntec with
/// [freeLots] car lots.
DataMallSnapshot dataMallSnapshot({int freeLots = 120, DateTime? at}) {
  final takenAt = at ?? testNow;
  return DataMallSnapshot(
    fetchedAt: takenAt,
    carparks: {suntec.id: suntec},
    live: LiveSnapshot(
      takenAt: takenAt,
      availability: {
        suntec.id: LiveAvailability(
          carparkNumber: suntec.id,
          lots: {LotType.car: LotCount.freeOnly(freeLots)},
          updatedAt: takenAt,
        ),
      },
    ),
  );
}

class FakeDataMallSource implements DataMallAvailabilitySource {
  FakeDataMallSource(this.snapshot);

  DataMallSnapshot snapshot;
  int calls = 0;

  @override
  Future<DataMallSnapshot> fetch() async {
    calls++;
    return snapshot;
  }
}

class FakeLiveSource implements LiveAvailabilitySource {
  FakeLiveSource(this.current, this.halfHourAgo);

  LiveSnapshot current;
  LiveSnapshot? halfHourAgo;
  int liveCalls = 0;

  @override
  Future<LiveSnapshot> fetch({DateTime? at}) async {
    if (at == null) {
      liveCalls++;
      return current;
    }
    return halfHourAgo ??
        (throw const LiveFetchFailure(LiveFetchFailureKind.network));
  }
}

/// The directory with fixed carparks: no cache, no refresh.
class FixedCarparkDirectory extends CarparkDirectoryNotifier {
  FixedCarparkDirectory(this.carparks);

  final List<CarparkInfo> carparks;

  @override
  Future<Map<String, CarparkInfo>> build() async => {
    for (final c in carparks) c.number: c,
  };
}

class FakeAlertScheduler implements LowLotAlertScheduler {
  final calls = <bool>[];

  @override
  Future<void> sync({required bool anyAlertEnabled}) async =>
      calls.add(anyAlertEnabled);

  @override
  Future<bool> requestNotificationPermission() async => true;
}

class AppUnderTest {
  AppUnderTest(this.container, this.source, this.scheduler, this.dataMallSource);

  final ProviderContainer container;
  final FakeLiveSource source;
  final FakeAlertScheduler scheduler;

  /// Null when the test runs without a proxy.
  final FakeDataMallSource? dataMallSource;
}

/// Pumps the real app at [location] with every I/O boundary faked.
/// [storedPreferences] seeds shared preferences as if from an earlier run.
/// [userLocation] defaults to permission denied, so distances are hidden.
/// [userLocationUpdates], when given, replaces it with a live stream.
/// [dataMall], when given, is what the proxy answers; without it no proxy is
/// configured, as when `MALL_AVAILABILITY_URL` is unset.
Future<AppUnderTest> pumpCarparkApp(
  WidgetTester tester, {
  required String location,
  LiveSnapshot? current,
  LiveSnapshot? halfHourAgo,
  List<CarparkInfo>? directory,
  Map<String, Object> storedPreferences = const {},
  FutureOr<UserLocation> Function()? userLocation,
  Stream<UserLocation>? userLocationUpdates,
  DateTime Function()? clock,
  DataMallSnapshot? dataMall,
}) async {
  SharedPreferencesAsyncPlatform.instance =
      InMemorySharedPreferencesAsync.withData(storedPreferences);
  final source = FakeLiveSource(
    current ?? defaultCurrent(),
    halfHourAgo ?? defaultHalfHourAgo(),
  );
  final scheduler = FakeAlertScheduler();
  final dataMallSource = dataMall == null ? null : FakeDataMallSource(dataMall);
  final container = ProviderContainer(
    overrides: [
      clockProvider.overrideWithValue(clock ?? () => testNow),
      liveAvailabilitySourceProvider.overrideWithValue(source),
      dataMallAvailabilitySourceProvider.overrideWithValue(dataMallSource),
      carparkDirectoryProvider.overrideWith(
        () => FixedCarparkDirectory(directory ?? [be12, be14, he12]),
      ),
      recentSnapshotSpacingProvider.overrideWithValue(Duration.zero),
      userLocationProvider.overrideWith(
        (_) =>
            userLocationUpdates ??
            Stream.fromFuture(
              Future.value(
                userLocation?.call() ??
                    const LocationUnavailable(LocationProblem.notAllowed),
              ),
            ),
      ),
      lowLotAlertSchedulerProvider.overrideWithValue(scheduler),
      initialLocationProvider.overrideWithValue(location),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const CarparkApp()),
  );
  await tester.pumpAndSettle();
  return AppUnderTest(container, source, scheduler, dataMallSource);
}
