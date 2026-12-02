import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/core/router.dart';
import 'package:hdb_carpark/data/live_feed.dart';

import 'app_harness.dart';

void main() {
  testWidgets('should_fetch_once_on_start_and_not_again_within_a_minute', (
    tester,
  ) async {
    final app = await pumpCarparkApp(tester, location: Routes.saved);

    // The clock is frozen, so later ticks fall inside the one-minute window.
    await tester.pump(LiveFeedNotifier.minimumInterval * 3);

    expect(app.source.liveCalls, 1);
  });
}
