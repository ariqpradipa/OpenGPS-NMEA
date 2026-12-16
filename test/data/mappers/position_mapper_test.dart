import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:opengps_nmea/data/mappers/position_mapper.dart';

Position _position({
  double latitude = 48.43262,
  double longitude = 17.0045,
  double accuracy = 5,
  double altitude = 159.4,
  double speed = 5.14444,
  double heading = 84.4,
  double verticalSpeed = 0.5,
  bool hasAccuracy = true,
  bool hasAltitude = true,
  bool hasSpeed = true,
  bool hasHeading = true,
  bool hasVerticalSpeed = true,
  bool isMocked = false,
  DateTime? timestamp,
}) {
  return Position(
    latitude: latitude,
    longitude: longitude,
    timestamp: timestamp ?? DateTime.now(),
    accuracy: accuracy,
    altitude: altitude,
    altitudeAccuracy: 3,
    heading: heading,
    headingAccuracy: 5,
    speed: speed,
    speedAccuracy: 1,
    verticalSpeed: verticalSpeed,
    verticalSpeedAccuracy: 0.5,
    isMocked: isMocked,
    hasAccuracy: hasAccuracy,
    hasAltitude: hasAltitude,
    hasHeading: hasHeading,
    hasSpeed: hasSpeed,
    hasVerticalSpeed: hasVerticalSpeed,
  );
}

void main() {
  group('mapPlatformPosition', () {
    test('maps a fully populated sample', () {
      final timestamp = DateTime.utc(2024, 6, 15, 12);
      final mapped = mapPlatformPosition(_position(timestamp: timestamp));

      expect(mapped, isNotNull);
      expect(mapped!.latitude, 48.43262);
      expect(mapped.longitude, 17.0045);
      expect(mapped.altitude, 159.4);
      expect(mapped.speed, 5.14444);
      expect(mapped.heading, 84.4);
      expect(mapped.accuracy, 5);
      expect(mapped.timestamp, timestamp);
      expect(mapped.hasFix, isTrue);
      expect(mapped.verticalSpeed, 0.5);
      expect(mapped.isMocked, isFalse);
    });

    test('preserves the simulated-location marker', () {
      expect(mapPlatformPosition(_position(isMocked: true))!.isMocked, isTrue);
    });

    test('rejects out-of-range coordinates', () {
      expect(mapPlatformPosition(_position(latitude: 91)), isNull);
      expect(mapPlatformPosition(_position(longitude: 181)), isNull);
    });

    test('rejects non-finite coordinates', () {
      expect(mapPlatformPosition(_position(latitude: double.nan)), isNull);
      expect(
        mapPlatformPosition(_position(longitude: double.infinity)),
        isNull,
      );
    });

    group('fix validity', () {
      test('keeps a fix when the accuracy is usable', () {
        expect(mapPlatformPosition(_position(accuracy: 20))!.hasFix, isTrue);
      });

      test('rejects a fix that is worse than the policy threshold', () {
        expect(mapPlatformPosition(_position(accuracy: 501))!.hasFix, isFalse);
      });

      test('accepts the sample when accuracy is not reported', () {
        final mapped = mapPlatformPosition(_position(hasAccuracy: false));
        expect(mapped!.accuracy, isNull);
        expect(mapped.hasFix, isTrue);
      });

      test(
        'marks a fix invalid when platform reports negative accuracy sentinel',
        () {
          final mapped = mapPlatformPosition(
            _position(accuracy: -1, hasAccuracy: true),
          );
          expect(mapped!.accuracy, isNull);
          expect(mapped.hasFix, isFalse);
        },
      );

      test('honours a custom threshold', () {
        final mapped = mapPlatformPosition(
          _position(accuracy: 40),
          maxAccuracyMeters: 30,
        );
        expect(mapped!.hasFix, isFalse);
      });
    });

    group('optional fields', () {
      test('turns an unavailable speed into null rather than a sentinel', () {
        final mapped = mapPlatformPosition(
          _position(speed: -1, hasSpeed: false),
        );
        expect(mapped!.speed, isNull);
      });

      test('keeps a genuine zero speed', () {
        expect(mapPlatformPosition(_position(speed: 0))!.speed, 0);
      });

      test('drops a negative speed sentinel', () {
        expect(mapPlatformPosition(_position(speed: -1))!.speed, isNull);
      });

      test('turns an unavailable heading into null', () {
        final mapped = mapPlatformPosition(
          _position(heading: -1, hasHeading: false),
        );
        expect(mapped!.heading, isNull);
      });

      test(
        'drops iOS negative course sentinel even when hasHeading is true',
        () {
          final mapped = mapPlatformPosition(
            _position(heading: -1, hasHeading: true),
          );
          expect(mapped!.heading, isNull);
        },
      );

      test(
        'drops negative headingAccuracy and non-positive verticalAccuracy',
        () {
          final iosSample = Position.fromMap({
            'latitude': 48.0,
            'longitude': 17.0,
            'timestamp': DateTime.utc(2024, 6, 15).millisecondsSinceEpoch,
            'accuracy': 5.0,
            'altitude': 100.0,
            'altitude_accuracy': 0.0,
            'heading': 90.0,
            'heading_accuracy': -1.0,
          });
          final mapped = mapPlatformPosition(iosSample)!;
          expect(mapped.verticalAccuracy, isNull);
          expect(mapped.headingAccuracy, isNull);
        },
      );

      test('normalises a heading of 360 to zero', () {
        expect(mapPlatformPosition(_position(heading: 360))!.heading, 0);
      });

      test('drops an unavailable altitude', () {
        final mapped = mapPlatformPosition(
          _position(altitude: 0, hasAltitude: false),
        );
        expect(mapped!.altitude, isNull);
      });

      test('drops an unavailable vertical speed', () {
        final mapped = mapPlatformPosition(
          _position(verticalSpeed: 0, hasVerticalSpeed: false),
        );
        expect(mapped!.verticalSpeed, isNull);
      });
    });
  });

  group('normaliseHeading', () {
    test('leaves values inside the range untouched', () {
      expect(normaliseHeading(0), 0);
      expect(normaliseHeading(84.4), 84.4);
      expect(normaliseHeading(359.9), 359.9);
    });

    test('wraps values above the range', () {
      expect(normaliseHeading(360), 0);
      expect(normaliseHeading(725), 5);
    });

    test('wraps negative values into the range', () {
      expect(normaliseHeading(-10), 350);
    });

    test('maps negative zero to positive zero', () {
      expect(normaliseHeading(-0.0).isNegative, isFalse);
    });
  });
}
