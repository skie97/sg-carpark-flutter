import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/domain/recent_searches.dart';

void main() {
  test('should_put_newest_search_first', () {
    expect(addRecentSearch(['a', 'b'], 'c'), ['c', 'a', 'b']);
  });

  test('should_move_repeated_search_to_front_ignoring_case', () {
    expect(addRecentSearch(['bedok', 'BE1'], 'Bedok'), ['Bedok', 'BE1']);
  });

  test('should_trim_and_ignore_blank_search', () {
    expect(addRecentSearch(['a'], '   '), ['a']);
    expect(addRecentSearch(['a'], ' b '), ['b', 'a']);
  });

  test('should_keep_at_most_eight_searches', () {
    final full = [for (var i = 0; i < 8; i++) 's$i'];

    final updated = addRecentSearch(full, 'new');

    expect(updated, hasLength(8));
    expect(updated.first, 'new');
    expect(updated, isNot(contains('s7')));
  });
}
