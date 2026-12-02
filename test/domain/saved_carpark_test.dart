import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/domain/saved_carpark.dart';

void main() {
  test('should_default_alert_off_with_threshold_twenty', () {
    const saved = SavedCarpark(number: 'BE12');

    expect(saved.alertEnabled, isFalse);
    expect(saved.alertThreshold, 20);
    expect(saved.nickname, isNull);
  });

  test('should_round_trip_through_json', () {
    const saved = SavedCarpark(
      number: 'BE12',
      nickname: 'Home',
      alertEnabled: true,
      alertThreshold: 5,
    );

    expect(SavedCarpark.fromJson(saved.toJson()), saved);
  });

  test('should_fall_back_to_defaults_for_missing_json_fields', () {
    expect(
      SavedCarpark.fromJson({'number': 'BE12'}),
      const SavedCarpark(number: 'BE12'),
    );
  });

  test('should_decode_list_skipping_malformed_entries', () {
    final decoded = SavedCarpark.decodeList(
      '[{"number":"A1"},{"nickname":"no number"},42]',
    );

    expect(decoded, [const SavedCarpark(number: 'A1')]);
  });

  test('should_decode_corrupt_text_as_empty_list', () {
    expect(SavedCarpark.decodeList('not json'), isEmpty);
    expect(SavedCarpark.decodeList(null), isEmpty);
  });
}
