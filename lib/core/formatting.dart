/// Display formatting shared by every screen.
library;

/// `HH:mm` in Singapore time (UTC+8, no DST), whatever the device zone: the
/// app is about Singapore carparks, so their times read as local.
String formatSingaporeClock(DateTime time) {
  final sgt = time.toUtc().add(const Duration(hours: 8));
  return '${sgt.hour.toString().padLeft(2, '0')}:'
      '${sgt.minute.toString().padLeft(2, '0')}';
}

/// `350 m` under a kilometre (to the nearest 10 m), `1.3 km` under ten, `13 km`.
String formatDistance(double metres) {
  if (metres < 995) {
    final rounded = ((metres / 10).round() * 10).clamp(10, 990);
    return '$rounded m';
  }
  final kilometres = metres / 1000;
  return kilometres < 10
      ? '${kilometres.toStringAsFixed(1)} km'
      : '${kilometres.round()} km';
}

/// A change in free lots with an explicit sign; uses a true minus sign.
String formatLotChange(int change) => switch (change) {
  > 0 => '+$change',
  < 0 => '−${-change}',
  _ => '0',
};
