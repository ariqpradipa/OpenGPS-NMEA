import 'package:flutter_test/flutter_test.dart';
import 'package:opengps_nmea/core/utils/coordinate_formatter.dart';

void main() {
  group('decimalToDmsLatitude', () {
    test('converts positive latitude correctly', () {
      // 48.4326° = 48°25'57.36"N
      final result = decimalToDmsLatitude(48.4326, 2);
      expect(result, "48° 25' 57.36\" N");
    });

    test('converts negative latitude correctly', () {
      final result = decimalToDmsLatitude(-33.8688, 2);
      expect(result, "33° 52' 07.68\" S");
    });

    test('handles zero latitude', () {
      final result = decimalToDmsLatitude(0.0, 2);
      expect(result, "0° 00' 00.00\" N");
    });

    test('treats negative zero as North', () {
      expect(decimalToDmsLatitude(-0.0, 2), "0° 00' 00.00\" N");
    });

    test('carries rounding from seconds into minutes and degrees', () {
      expect(decimalToDmsLatitude(12.999999999, 2), "13° 00' 00.00\" N");
      expect(decimalToDmsLatitude(-12.999999999, 2), "13° 00' 00.00\" S");
      expect(decimalToDmsLatitude(48.0166666, 2), "48° 01' 00.00\" N");
    });

    test('formats zero decimal places without a leading extra zero', () {
      expect(decimalToDmsLatitude(48.4326, 0), "48° 25' 57\" N");
      expect(decimalToDmsLatitude(0.0005, 0), "0° 00' 02\" N");
    });

    test('rejects non-finite coordinates', () {
      expect(() => decimalToDmsLatitude(double.nan, 2), throwsArgumentError);
      expect(
        () => decimalToDmsLatitude(double.infinity, 2),
        throwsArgumentError,
      );
    });
  });

  group('decimalToDmsLongitude', () {
    test('converts positive longitude correctly', () {
      final result = decimalToDmsLongitude(151.2093, 2);
      expect(result, "151° 12' 33.48\" E");
    });

    test('converts negative longitude correctly', () {
      final result = decimalToDmsLongitude(-73.935242, 2);
      expect(result, "73° 56' 06.87\" W");
    });
  });

  group('decimalToDecimalMinutesLatitude', () {
    test('formats with decimal minutes', () {
      final result = decimalToDecimalMinutesLatitude(48.4326, 4);
      expect(result, "48° 25.9560' N");
    });

    test(
      'carries rounding into degrees and zero-pads single-digit minutes',
      () {
        expect(
          decimalToDecimalMinutesLatitude(12.9999999, 4),
          "13° 00.0000' N",
        );
        expect(decimalToDecimalMinutesLatitude(12.01, 4), "12° 00.6000' N");
      },
    );
  });

  group('decimalToDecimalMinutesLongitude', () {
    test('formats with decimal minutes', () {
      final result = decimalToDecimalMinutesLongitude(151.2093, 4);
      expect(result, "151° 12.5580' E");
    });
  });
}
