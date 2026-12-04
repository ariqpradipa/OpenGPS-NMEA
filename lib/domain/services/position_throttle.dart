import '../../core/utils/geo.dart';
import '../models/gps_position.dart';

/// Decides which incoming observations should be transmitted.
///
/// Two independent policies are applied, both anchored on the last observation
/// that was actually emitted:
///
/// * a minimum interval between transmissions (wall-clock based, so a GPS
///   timestamp that does not advance cannot stall the stream); and
/// * an optional static filter that suppresses movement smaller than
///   [staticThresholdMeters].
///
/// Wall-clock time is injected in [shouldEmit] and the distance function is
/// injectable as well, which keeps the whole policy deterministic in tests.
class PositionThrottle {
  PositionThrottle({
    required this.interval,
    this.disableWhenStatic = false,
    this.staticThresholdMeters = 0,
    this.distance = haversineMeters,
  });

  /// Minimum time between two emitted observations. [Duration.zero] disables
  /// rate limiting.
  final Duration interval;

  /// Whether to suppress updates that do not move far enough.
  final bool disableWhenStatic;

  /// Minimum movement, in metres, required to emit while [disableWhenStatic].
  final double staticThresholdMeters;

  /// Distance function used by the static filter.
  final double Function(double lat1, double lon1, double lat2, double lon2)
      distance;

  GpsPosition? _lastEmitted;
  DateTime? _lastEmittedAt;

  /// The most recent observation that passed the filter.
  GpsPosition? get lastEmitted => _lastEmitted;

  /// Whether [position] should be transmitted at [now].
  bool shouldEmit(GpsPosition position, {DateTime? now}) {
    final current = now ?? DateTime.now();

    final previousPosition = _lastEmitted;
    final previousAt = _lastEmittedAt;

    if (disableWhenStatic && previousPosition != null) {
      final moved = distance(
        previousPosition.latitude,
        previousPosition.longitude,
        position.latitude,
        position.longitude,
      );
      if (moved < staticThresholdMeters) return false;
    }

    if (interval > Duration.zero && previousAt != null) {
      final elapsed = current.difference(previousAt);
      // A negative elapsed time means the wall clock moved backwards; treat it
      // as "long enough" instead of blocking until the clock catches up.
      if (!elapsed.isNegative && elapsed < interval) return false;
    }

    _lastEmitted = position;
    _lastEmittedAt = current;
    return true;
  }

  /// Forgets the previous emission, e.g. after the source restarts.
  void reset() {
    _lastEmitted = null;
    _lastEmittedAt = null;
  }
}
