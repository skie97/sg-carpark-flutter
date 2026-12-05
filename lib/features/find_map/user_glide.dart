/// Moves the user's dot (and, while following, the map) smoothly from one
/// location fix to the next, instead of jumping each time a fix arrives.
library;

import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

class UserGlide {
  UserGlide({required TickerProvider vsync})
    : _motion = AnimationController(vsync: vsync, duration: duration) {
    _motion.addListener(_step);
  }

  /// About the time between fixes on Android, so the dot keeps moving.
  static const duration = Duration(seconds: 1);

  /// A fix farther than this from the shown point (first fix after a resume,
  /// a GPS correction) is jumped to: gliding across town would mislead.
  static const jumpBeyondMetres = 300.0;

  final AnimationController _motion;
  var _from = const LatLng(0, 0);
  var _to = const LatLng(0, 0);

  /// The point to draw the user at: null until the first fix. Changes every
  /// frame during a glide, so listen to it rather than rebuilding on it.
  final shown = ValueNotifier<LatLng?>(null);

  /// Glides to [target] from where the dot is now (or from [from] when it
  /// isn't shown yet), or jumps there when the distance is large.
  void moveTo(LatLng target, {LatLng? from}) {
    final start = shown.value ?? from;
    if (start == null || const Distance()(start, target) > jumpBeyondMetres) {
      _motion.stop();
      shown.value = target;
      return;
    }
    _from = start;
    _to = target;
    _motion.forward(from: 0);
  }

  void _step() {
    // Linear: steady movement reads as walking or driving; easing would
    // make the dot pulse once per fix.
    final t = _motion.value;
    shown.value = t >= 1
        ? _to
        : LatLng(
            _from.latitude + (_to.latitude - _from.latitude) * t,
            _from.longitude + (_to.longitude - _from.longitude) * t,
          );
  }

  void dispose() {
    _motion.dispose();
    shown.dispose();
  }
}
