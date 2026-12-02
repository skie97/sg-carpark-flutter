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

  testWidgets('should_keep_about_one_fetch_a_minute_when_timer_runs_early', (
    tester,
  ) async {
    // Seen on a device: timer ticks land a hair before the feed's one-minute
    // window reopens, so a 60 s timer fetched only every other minute. Model
    // that by letting the clock run 1% slower than the timer.
    var now = testNow;
    final app = await pumpCarparkApp(
      tester,
      location: Routes.saved,
      clock: () => now,
    );

    for (var second = 0; second < 6 * 60; second += 5) {
      await tester.pump(const Duration(seconds: 5));
      now = now.add(const Duration(milliseconds: 4950));
    }

    // About 75 s apart at worst over 6 minutes: start + 4 more.
    expect(app.source.liveCalls, greaterThanOrEqualTo(5));
  });
}
