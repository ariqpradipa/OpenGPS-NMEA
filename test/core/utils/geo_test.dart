import 'package:flutter_test/flutter_test.dart';
import 'package:opengps_nmea/core/utils/geo.dart';

void main() {
  group('haversineMeters', () {
    test('returns zero for the same point', () {
      expect(haversineMeters(48.43262, 17.0045, 48.43262, 17.0045), 0);
    });

    test('one degree of latitude is about 111.2 km', () {
      final distance = haversineMeters(0, 0, 1, 0);
      expect(distance, closeTo(111195, 200));
    });

    test('matches a known short distance', () {
      // ~1.11 km north of the reference point.
      final distance = haversineMeters(48.43262, 17.0045, 48.44262, 17.0045);
      expect(distance, closeTo(1112, 10));
    });

    test('is symmetric', () {
      final forward = haversineMeters(48.43262, 17.0045, 51.5074, -0.1278);
      final backward = haversineMeters(51.5074, -0.1278, 48.43262, 17.0045);
      expect(forward, closeTo(backward, 0.001));
    });

    test('handles antipodal points without a domain error', () {
      final distance = haversineMeters(0, 0, 0, 180);
      expect(distance, closeTo(20015086, 1000));
      expect(distance.isFinite, isTrue);
    });

    test('crossing the anti-meridian uses the short path', () {
      final distance = haversineMeters(0, 179.9, 0, -179.9);
      expect(distance, closeTo(22239, 200));
    });
  });
}
