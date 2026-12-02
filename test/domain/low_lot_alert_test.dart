import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/domain/low_lot_alert.dart';
import 'package:hdb_carpark/domain/saved_carpark.dart';

void main() {
  const watched = SavedCarpark(
    number: 'BE12',
    alertEnabled: true,
    alertThreshold: 20,
  );

  test('should_alert_when_free_lots_cross_below_threshold', () {
    final alerts = lowLotAlerts(
      saved: [watched],
      previousFreeLots: {'BE12': 25},
      currentFreeLots: {'BE12': 19},
    );

    expect(alerts, [const LowLotAlert(carpark: watched, freeLots: 19)]);
  });

  test('should_alert_when_no_previous_reading_and_below_threshold', () {
    final alerts = lowLotAlerts(
      saved: [watched],
      previousFreeLots: {},
      currentFreeLots: {'BE12': 3},
    );

    expect(alerts, hasLength(1));
  });

  test('should_not_alert_again_while_still_below_threshold', () {
    final alerts = lowLotAlerts(
      saved: [watched],
      previousFreeLots: {'BE12': 10},
      currentFreeLots: {'BE12': 8},
    );

    expect(alerts, isEmpty);
  });

  test('should_not_alert_when_alert_disabled', () {
    final alerts = lowLotAlerts(
      saved: [const SavedCarpark(number: 'BE12')],
      previousFreeLots: {},
      currentFreeLots: {'BE12': 0},
    );

    expect(alerts, isEmpty);
  });

  test('should_not_alert_when_no_current_reading', () {
    final alerts = lowLotAlerts(
      saved: [watched],
      previousFreeLots: {'BE12': 30},
      currentFreeLots: {},
    );

    expect(alerts, isEmpty);
  });
}
