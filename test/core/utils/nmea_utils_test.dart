import 'package:flutter_test/flutter_test.dart';
import 'package:opengps_nmea/core/utils/nmea_utils.dart';

void main() {
  group('nmeaChecksum', () {
    test('matches the canonical gpsd GGA example', () {
      const body =
          'GPGGA,123519,4807.038,N,01131.000,E,1,08,0.9,545.4,M,46.9,M,,';
      expect(formatNmeaChecksum(nmeaChecksum(body)), '47');
    });

    test('matches the canonical gpsd RMC example', () {
      const body =
          'GPRMC,123519,A,4807.038,N,01131.000,E,022.4,084.4,230394,003.1,W';
      expect(formatNmeaChecksum(nmeaChecksum(body)), '6A');
    });

    test('empty string returns 0', () {
      expect(nmeaChecksum(''), 0);
    });

    test('hashes the transmitted UTF-8 bytes, not UTF-16 code units', () {
      // 'é' is one UTF-16 code unit (0xE9) but two UTF-8 bytes (0xC3 0xA9).
      expect(nmeaChecksum('é'), 0xC3 ^ 0xA9);
      expect(nmeaChecksum('é'), isNot(0xE9));
    });
  });

  group('formatNmeaChecksum', () {
    test('formats single digit hex with leading zero', () {
      expect(formatNmeaChecksum(0x0A), '0A');
    });

    test('formats double digit hex', () {
      expect(formatNmeaChecksum(0xFF), 'FF');
    });

    test('masks values that would otherwise produce three digits', () {
      expect(formatNmeaChecksum(0x1FF), 'FF');
    });
  });

  group('buildNmeaSentence', () {
    test('builds the canonical gpsd sentence byte for byte', () {
      final sentence = buildNmeaSentence(
        'GP',
        'GGA',
        '123519,4807.038,N,01131.000,E,1,08,0.9,545.4,M,46.9,M,,',
      );
      expect(
        sentence,
        '\$GPGGA,123519,4807.038,N,01131.000,E,1,08,0.9,545.4,M,46.9,M,,*47\r\n',
      );
    });

    test('rejects non-ASCII payloads', () {
      expect(() => buildNmeaSentence('GP', 'TXT', 'café'), throwsArgumentError);
    });

    test('accepts a sentence that is exactly 82 characters', () {
      final sentence = buildNmeaSentence('GP', 'TXT', 'x' * 70);
      expect(sentence.length, nmeaMaxSentenceLength);
    });

    test('rejects a sentence one character over the limit', () {
      expect(
        () => buildNmeaSentence('GP', 'TXT', 'x' * 71),
        throwsArgumentError,
      );
    });
  });

  group('sanitizeNmeaText', () {
    test('keeps ordinary text unchanged', () {
      expect(sanitizeNmeaText('OpenGPS-NMEA'), 'OpenGPS-NMEA');
    });

    test('removes field and sentence delimiters', () {
      expect(sanitizeNmeaText(r'a,b*c$d!e\f^g'), 'a b c d e f g');
    });

    test('replaces non-ASCII characters so the frame stays valid', () {
      expect(sanitizeNmeaText('München'), 'M?nchen');
    });

    test('truncates to the maximum GPTXT payload', () {
      final sanitized = sanitizeNmeaText('a' * 200);
      expect(sanitized.length, nmeaMaxGptxtTextLength);
      expect(nmeaMaxGptxtTextLength, lessThanOrEqualTo(nmeaMaxSentenceLength));
    });

    test('trims surrounding whitespace', () {
      expect(sanitizeNmeaText('  hello  '), 'hello');
    });
  });
}
