import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/domain/lots.dart';
import 'package:hdb_carpark/domain/trend.dart';

LotCount _free(int available) => LotCount(available: available, total: 200);

void main() {
  test('should_be_filling_fast_when_free_lots_drop_by_ten_percent_of_total', () {
    final trend = Trend.between(before: _free(100), now: _free(80));

    expect(trend!.change, -20);
    expect(trend.tag, TrendTag.fillingFast);
  });

  test('should_be_emptying_when_free_lots_rise_by_ten_percent_of_total', () {
    final trend = Trend.between(before: _free(50), now: _free(70));

    expect(trend!.change, 20);
    expect(trend.tag, TrendTag.emptying);
  });

  test('should_be_steady_when_change_within_ten_percent_of_total', () {
    expect(
      Trend.between(before: _free(100), now: _free(81))!.tag,
      TrendTag.steady,
    );
    expect(
      Trend.between(before: _free(100), now: _free(119))!.tag,
      TrendTag.steady,
    );
  });

  test('should_have_no_trend_without_earlier_reading', () {
    expect(Trend.between(before: null, now: _free(10)), isNull);
  });

  test('should_be_steady_when_total_is_zero', () {
    final trend = Trend.between(
      before: const LotCount(available: 0, total: 0),
      now: const LotCount(available: 0, total: 0),
    );

    expect(trend!.tag, TrendTag.steady);
  });

  test('should_have_no_trend_without_a_total', () {
    // DataMall counts: no total to judge a change against.
    expect(
      Trend.between(before: const LotCount.freeOnly(100), now: const LotCount.freeOnly(60)),
      isNull,
    );
  });
}
