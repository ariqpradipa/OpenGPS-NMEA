import 'package:flutter_test/flutter_test.dart';
import 'package:opengps_nmea/domain/models/gps_position.dart';
import 'package:opengps_nmea/domain/services/position_throttle.dart';

GpsPosition _pos({
  double latitude = 48.43262,
  double longitude = 17.0045,
  DateTime? timestamp,
}) =>
    GpsPosition(
      latitude: latitude,
      longitude: longitude,
      timestamp: timestamp ?? DateTime.utc(2024, 6, 15, 12),
      hasFix: true,
    );

void main() {
  final start = DateTime.utc(2024, 6, 15, 12);

  group('interval', () {
    test('always emits the first observation', () {
      final throttle =
          PositionThrottle(interval: const Duration(seconds: 5));
      expect(throttle.shouldEmit(_pos(), now: start), isTrue);
    });

    test('suppresses observations inside the interval', () {
      final throttle =
          PositionThrottle(interval: const Duration(seconds: 5));
      expect(throttle.shouldEmit(_pos(), now: start), isTrue);
      expect(
        throttle.shouldEmit(_pos(), now: start.add(const Duration(seconds: 1))),
        isFalse,
      );
      expect(
        throttle.shouldEmit(_pos(), now: start.add(const Duration(seconds: 4))),
        isFalse,
      );
    });

    test('emits once the interval has elapsed', () {
      final throttle =
          PositionThrottle(interval: const Duration(seconds: 5));
      throttle.shouldEmit(_pos(), now: start);
      expect(
        throttle.shouldEmit(_pos(), now: start.add(const Duration(seconds: 5))),
        isTrue,
      );
    });

    test('does not rate limit when the interval is zero', () {
      final throttle = PositionThrottle(interval: Duration.zero);
      for (var i = 0; i < 5; i++) {
        expect(
          throttle.shouldEmit(_pos(), now: start.add(Duration(seconds: i))),
          isTrue,
        );
      }
    });

    test('emits when the wall clock jumps backwards', () {
      final throttle =
          PositionThrottle(interval: const Duration(seconds: 5));
      throttle.shouldEmit(_pos(), now: start);
      expect(
        throttle.shouldEmit(
          _pos(),
          now: start.subtract(const Duration(seconds: 30)),
        ),
        isTrue,
      );
    });

    test('is not affected by a frozen GPS timestamp', () {
      final throttle =
          PositionThrottle(interval: const Duration(seconds: 5));
      final frozen = DateTime.utc(2020);
      // Every observation carries the same (stale) GPS time, but wall clock
      // time advances, so output must still be produced.
      expect(throttle.shouldEmit(_pos(timestamp: frozen), now: start), isTrue);
      expect(
        throttle.shouldEmit(_pos(timestamp: frozen),
            now: start.add(const Duration(seconds: 6))),
        isTrue,
      );
    });
  });

  group('static filter', () {
    test('is inactive when disabled', () {
      final throttle = PositionThrottle(
        interval: Duration.zero,
        disableWhenStatic: false,
        staticThresholdMeters: 10,
      );
      throttle.shouldEmit(_pos(), now: start);
      expect(throttle.shouldEmit(_pos(), now: start), isTrue);
    });

    test('suppresses movement below the threshold', () {
      final throttle = PositionThrottle(
        interval: Duration.zero,
        disableWhenStatic: true,
        staticThresholdMeters: 10,
      );
      throttle.shouldEmit(_pos(), now: start);
      // ~1 metre north.
      final nudged = _pos(latitude: 48.432629);
      expect(throttle.shouldEmit(nudged, now: start), isFalse);
    });

    test('emits once the threshold is exceeded', () {
      final throttle = PositionThrottle(
        interval: Duration.zero,
        disableWhenStatic: true,
        staticThresholdMeters: 10,
      );
      throttle.shouldEmit(_pos(), now: start);
      // ~111 metres north.
      expect(
        throttle.shouldEmit(_pos(latitude: 48.43362), now: start),
        isTrue,
      );
    });

    test('measures from the last emitted position, not the last sample', () {
      final throttle = PositionThrottle(
        interval: Duration.zero,
        disableWhenStatic: true,
        staticThresholdMeters: 10,
      );
      throttle.shouldEmit(_pos(), now: start);

      // Four ~2.2-metre steps: each individual step is below the threshold,
      // and the total stays below it because the baseline does not move.
      for (var i = 1; i <= 4; i++) {
        expect(
          throttle.shouldEmit(_pos(latitude: 48.43262 + i * 0.00002),
              now: start),
          isFalse,
        );
      }
    });

    test('applies both filters together', () {
      final throttle = PositionThrottle(
        interval: const Duration(seconds: 10),
        disableWhenStatic: true,
        staticThresholdMeters: 10,
      );
      throttle.shouldEmit(_pos(), now: start);

      // Moved far enough, but too soon.
      expect(
        throttle.shouldEmit(_pos(latitude: 48.43362),
            now: start.add(const Duration(seconds: 1))),
        isFalse,
      );
      // Far enough and old enough.
      expect(
        throttle.shouldEmit(_pos(latitude: 48.43362),
            now: start.add(const Duration(seconds: 11))),
        isTrue,
      );
    });

    test('a suppressed sample does not become the new baseline', () {
      final throttle = PositionThrottle(
        interval: Duration.zero,
        disableWhenStatic: true,
        staticThresholdMeters: 100,
      );
      throttle.shouldEmit(_pos(), now: start);
      // 50 m north: suppressed.
      throttle.shouldEmit(_pos(latitude: 48.43307), now: start);
      // 60 m from the origin, still below the threshold from the baseline.
      expect(
        throttle.shouldEmit(_pos(latitude: 48.43316), now: start),
        isFalse,
      );
      // 100 m+ from the origin: emitted.
      expect(
        throttle.shouldEmit(_pos(latitude: 48.43352), now: start),
        isTrue,
      );
    });
  });

  group('reset', () {
    test('clears the interval and distance baselines', () {
      final throttle = PositionThrottle(
        interval: const Duration(seconds: 30),
        disableWhenStatic: true,
        staticThresholdMeters: 100,
      );
      throttle.shouldEmit(_pos(), now: start);
      throttle.reset();
      expect(throttle.lastEmitted, isNull);
      expect(
        throttle.shouldEmit(_pos(), now: start.add(const Duration(seconds: 1))),
        isTrue,
      );
    });
  });

  group('lastEmitted', () {
    test('exposes the last observation that passed', () {
      final throttle = PositionThrottle(interval: Duration.zero);
      final first = _pos();
      throttle.shouldEmit(first, now: start);
      expect(throttle.lastEmitted, same(first));
    });
  });
}
