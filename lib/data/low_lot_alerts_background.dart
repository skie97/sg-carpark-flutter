/// Low-lots alerts for saved carparks: a periodic background check
/// (workmanager) that fetches live lots (data.gov.sg for HDB carparks, the
/// DataMall proxy for mall and URA ones) and posts a local notification when
/// a saved carpark with an alert on drops below its threshold.
///
/// Limits, shown in the UI: Android runs the check about every 15 minutes
/// (the OS minimum, and it may be later under Doze); on iOS the system
/// decides when background fetch runs, so alerts are best-effort.
library;

import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../core/config.dart';
import '../domain/carpark.dart';
import '../domain/live_snapshot.dart';
import '../domain/low_lot_alert.dart';
import '../domain/saved_carpark.dart';
import 'data_mall_availability_source.dart';
import 'live_availability_source.dart';
import 'saved_carparks_store.dart';

const _taskName = 'low-lot-check';

/// Free car lots seen at the previous check, so alerts fire only on crossing.
const _lastFreeLotsKey = 'alert_last_free_lots';

const _channel = AndroidNotificationDetails(
  'low_lots',
  'Low lots alerts',
  channelDescription: 'When a saved carpark drops below your alert level',
  importance: Importance.high,
  priority: Priority.high,
);

/// Schedules or cancels the background check, and asks for notification
/// permission. An interface because it is an OS boundary tests replace.
abstract interface class LowLotAlertScheduler {
  /// Runs the periodic check while at least one alert is on; cancels it otherwise.
  Future<void> sync({required bool anyAlertEnabled});

  /// Asks to post notifications (Android 13+, iOS). True when allowed.
  Future<bool> requestNotificationPermission();
}

class WorkmanagerLowLotAlertScheduler implements LowLotAlertScheduler {
  @override
  Future<void> sync({required bool anyAlertEnabled}) async {
    if (anyAlertEnabled) {
      await Workmanager().registerPeriodicTask(
        _taskName,
        _taskName,
        frequency: const Duration(minutes: 15),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
        constraints: Constraints(networkType: NetworkType.connected),
      );
    } else {
      await Workmanager().cancelByUniqueName(_taskName);
    }
  }

  @override
  Future<bool> requestNotificationPermission() async {
    final plugin = await _initialisedNotifications();
    final android = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    final ios = plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    return await android?.requestNotificationsPermission() ??
        await ios?.requestPermissions(alert: true, sound: true) ??
        false;
  }
}

final lowLotAlertSchedulerProvider = Provider<LowLotAlertScheduler>(
  (_) => WorkmanagerLowLotAlertScheduler(),
);

/// Registered with `Workmanager().initialize` in `main`; runs in a background
/// isolate, so it rebuilds everything it needs from scratch.
@pragma('vm:entry-point')
void lowLotAlertDispatcher() {
  Workmanager().executeTask((_, _) async {
    WidgetsFlutterBinding.ensureInitialized();
    try {
      await checkLowLotsAndNotify(
        source: DataGovSgLiveAvailabilitySource(),
        dataMallSource: AppConfig.mallAvailabilityUrl.isEmpty
            ? null
            : ProxyDataMallAvailabilitySource(AppConfig.mallAvailabilityUrl),
        preferences: SharedPreferencesAsync(),
      );
      return true;
    } on LiveFetchFailure {
      return false; // Let workmanager retry with its own backoff.
    }
  });
}

/// One check: fetch, compare with the previous check, notify, remember.
/// Throws [LiveFetchFailure] when the data.gov.sg snapshot can't be fetched.
Future<void> checkLowLotsAndNotify({
  required LiveAvailabilitySource source,
  required DataMallAvailabilitySource? dataMallSource,
  required SharedPreferencesAsync preferences,
}) async {
  final saved = SavedCarpark.decodeList(
    await preferences.getString(savedCarparksKey),
  );
  final watched = saved.where((s) => s.alertEnabled).toList();
  if (watched.isEmpty) return;

  final watchedIds = [for (final s in watched) s.number];
  final current = await freeCarLotsOf(
    watchedIds,
    source: source,
    dataMallSource: dataMallSource,
  );
  final previous = _decodeFreeLots(await preferences.getString(_lastFreeLotsKey));

  final alerts = lowLotAlerts(
    saved: watched,
    previousFreeLots: previous,
    currentFreeLots: current,
  );
  if (alerts.isNotEmpty) {
    final plugin = await _initialisedNotifications();
    for (final alert in alerts) {
      final name = alert.carpark.nickname ?? alert.carpark.number;
      await plugin.show(
        id: alert.carpark.number.hashCode,
        title: '$name is filling up',
        body:
            '${alert.freeLots} free car lots '
            '(alert below ${alert.carpark.alertThreshold})',
        notificationDetails: const NotificationDetails(
          android: _channel,
          iOS: DarwinNotificationDetails(),
        ),
        payload: alert.carpark.number,
      );
    }
  }
  await preferences.setString(
    _lastFreeLotsKey,
    jsonEncode(
      freeLotsToRemember(watched: watchedIds, previous: previous, current: current),
    ),
  );
}

/// Free car lots now at each of [ids] that has a reading. Each source is
/// asked only when a watched carpark comes from it.
///
/// Throws [LiveFetchFailure] when data.gov.sg fails. A DataMall failure (or
/// no proxy configured) only leaves those carparks out, so HDB alerts still
/// work while the proxy is down.
@visibleForTesting
Future<Map<String, int>> freeCarLotsOf(
  List<String> ids, {
  required LiveAvailabilitySource source,
  required DataMallAvailabilitySource? dataMallSource,
}) async {
  final dataMallIds = ids.where(DataMallCarpark.isDataMallId).toList();
  final hdbIds = ids.where((id) => !DataMallCarpark.isDataMallId(id)).toList();
  final hdb = hdbIds.isEmpty ? null : await source.fetch();
  LiveSnapshot? dataMallLive;
  if (dataMallIds.isNotEmpty && dataMallSource != null) {
    try {
      dataMallLive = (await dataMallSource.fetch()).live;
    } on LiveFetchFailure catch (failure) {
      debugPrint('low-lot check: DataMall proxy failed: $failure');
    }
  }
  return {
    for (final id in hdbIds)
      if (hdb?.availabilityOf(id)?.car case final car?) id: car.available,
    for (final id in dataMallIds)
      if (dataMallLive?.availabilityOf(id)?.car case final car?) id: car.available,
  };
}

/// What to remember for the next check: [current], plus the [previous]
/// reading of [watched] carparks that had none this time. Forgetting those
/// would make a carpark still below its level alert again once its source
/// answers. Carparks no longer watched are forgotten, so an alert turned
/// back on later starts afresh.
@visibleForTesting
Map<String, int> freeLotsToRemember({
  required List<String> watched,
  required Map<String, int> previous,
  required Map<String, int> current,
}) => {
  for (final id in watched) id: ?(current[id] ?? previous[id]),
};

Map<String, int> _decodeFreeLots(String? text) {
  if (text == null) return {};
  try {
    final decoded = jsonDecode(text);
    if (decoded is! Map) return {};
    return {
      for (final MapEntry(:key, :value) in decoded.entries)
        if (key is String && value is int) key: value,
    };
  } on FormatException {
    return {}; // Corrupt state only risks one repeated alert.
  }
}

Future<FlutterLocalNotificationsPlugin> _initialisedNotifications() async {
  final plugin = FlutterLocalNotificationsPlugin();
  await plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestSoundPermission: false,
        requestBadgePermission: false,
      ),
    ),
  );
  return plugin;
}
