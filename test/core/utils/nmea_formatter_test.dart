import 'package:flutter_test/flutter_test.dart';
import 'package:opengps_nmea/core/utils/nmea_formatter.dart';

void main() {
  group('nmeaLatToField', () {
    test('formats a positive latitude with the standard 4 decimals', () {
      expect(nmeaLatToField(48.43262), '4825.9572,N');
    });

    test('formats a negative latitude', () {
      expect(nmeaLatToField(-33.8688), '3352.1280,S');
    });

    test(
      'carries rounding into the next degree instead of emitting 60 min',
      () {
        // 0.999999999° = 59.99999994′, which must become 1300.0000 rather than
        // the invalid 1260.0000.
        expect(nmeaLatToField(12.999999999), '1300.0000,N');
        expect(nmeaLatToField(48.99999999), '4900.0000,N');
      },
    );

    test('handles the poles and the equator', () {
      expect(nmeaLatToField(0), '0000.0000,N');
      expect(nmeaLatToField(90), '9000.0000,N');
      expect(nmeaLatToField(-90), '9000.0000,S');
    });

    test('treats negative zero as the positive hemisphere', () {
      expect(nmeaLatToField(-0.0), '0000.0000,N');
    });

    test('rejects non-finite values', () {
      expect(() => nmeaLatToField(double.nan), throwsArgumentError);
      expect(() => nmeaLatToField(double.infinity), throwsArgumentError);
    });

    test('rejects out-of-range values', () {
      expect(() => nmeaLatToField(90.0001), throwsArgumentError);
    });
  });

  group('nmeaLonToField', () {
    test('formats a positive longitude with three degree digits', () {
      expect(nmeaLonToField(17.0045), '01700.2700,E');
      expect(nmeaLonToField(151.2093), '15112.5580,E');
    });

    test('formats a negative longitude', () {
      expect(nmeaLonToField(-73.9352), '07356.1120,W');
    });

    test('carries rounding across the anti-meridian', () {
      expect(nmeaLonToField(179.99999999), '18000.0000,E');
      expect(nmeaLonToField(-179.99999999), '18000.0000,W');
    });

    test('rejects out-of-range values', () {
      expect(() => nmeaLonToField(180.0001), throwsArgumentError);
    });
  });

  group('nmeaTimeField', () {
    test('formats UTC time without milliseconds', () {
      expect(nmeaTimeField(DateTime.utc(2024, 6, 15, 12, 34, 56)), '123456');
    });

    test('formats UTC time with milliseconds', () {
      expect(
        nmeaTimeField(
          DateTime.utc(2024, 6, 15, 19, 49, 0, 882),
          withMilliseconds: true,
        ),
        '194900.882',
      );
    });

    test('normalises non-UTC input to UTC regardless of the host timezone', () {
      final utc = DateTime.utc(2024, 6, 15, 23, 30, 5);
      final local = utc.toLocal();
      expect(nmeaTimeField(local), nmeaTimeField(utc));
      expect(nmeaTimeField(local), '233005');
    });
  });

  group('nmeaDateField', () {
    test('formats date as ddmmyy', () {
      expect(nmeaDateField(DateTime.utc(2024, 6, 15)), '150624');
    });

    test('keeps the UTC date across a local day rollover', () {
      final utc = DateTime.utc(2024, 6, 15, 23, 30);
      // In +07:00 this instant is already 16 June locally.
      expect(nmeaDateField(utc.toLocal()), '150624');
    });
  });

  group('speed conversion', () {
    test('knotsToNmeaSpeed converts m/s to knots string', () {
      expect(knotsToNmeaSpeed(5.14444), '10.00');
    });

    test('kmPerHourToNmeaSpeed converts m/s to km/h string', () {
      expect(kmPerHourToNmeaSpeed(10.0), '36.00');
    });
  });
}
