import 'package:flutter_test/flutter_test.dart';
import 'package:opengps_nmea/core/utils/nmea_utils.dart';
import 'package:opengps_nmea/domain/models/app_settings.dart';
import 'package:opengps_nmea/domain/models/gps_position.dart';
import 'package:opengps_nmea/domain/protocols/nmea/nmea_builder.dart';

// ── Helpers ────────────────────────────────────────────────────────────

/// 48°25.9572′N, 017°00.2700′E, alt 159.4 m, speed 5.14444 m/s, course 84.4°.
GpsPosition _referencePosition() => GpsPosition(
  latitude: 48.43262,
  longitude: 17.00450,
  altitude: 159.4,
  speed: 5.14444,
  heading: 84.4,
  timestamp: DateTime.utc(2024, 6, 15, 11, 59, 22),
  hasFix: true,
);

AppSettings _allEnabled() => AppSettings.defaults().copyWith(
  ggaEnabled: true,
  gllEnabled: true,
  gsaEnabled: true,
  hdgEnabled: true,
  hdmEnabled: true,
  hdtEnabled: true,
  rmcEnabled: true,
  vtgEnabled: true,
  zdaEnabled: true,
  pashrEnabled: true,
  gptxtEnabled: true,
  customGptxt: 'Hello',
);

/// Strip the framing so the body can be asserted independently.
String _body(String sentence) {
  expect(sentence, startsWith(r'$'));
  expect(sentence, endsWith('\r\n'));
  final star = sentence.lastIndexOf('*');
  expect(star, greaterThan(0));
  return sentence.substring(1, star);
}

/// Recompute the checksum from the body and compare with the framed value.
void _expectValidChecksum(String sentence) {
  final star = sentence.lastIndexOf('*');
  final body = sentence.substring(1, star);
  final checksum = sentence.substring(star + 1, star + 3);
  expect(checksum, formatNmeaChecksum(nmeaChecksum(body)));
}

void main() {
  const builder = NmeaBuilder();

  group('buildGga', () {
    test('produces the reference body', () {
      final result = builder.buildGga(_referencePosition(), _allEnabled());
      expect(result, startsWith(r'$GPGGA,'));
      expect(
        _body(result),
        'GPGGA,115922.000,4825.9572,N,01700.2700,E,1,8,0.9,159.4,M,46.9,M,0,2',
      );
      _expectValidChecksum(result);
    });

    test('emits UTC time regardless of the DateTime timezone', () {
      final utc = DateTime.utc(2024, 6, 15, 23, 30, 5);
      final result = builder.buildGga(
        _referencePosition().copyWith(timestamp: utc.toLocal()),
        _allEnabled(),
      );
      expect(_body(result), contains(',233005.000,'));
    });

    test('leaves the altitude field empty when it is unknown', () {
      final result = builder.buildGga(
        _referencePosition().copyWith(altitude: null),
        _allEnabled(),
      );
      expect(_body(result), contains(',0.9,,M,46.9,M,'));
    });

    test('returns empty string when hasFix is false', () {
      final pos = _referencePosition().copyWith(hasFix: false);
      expect(builder.buildGga(pos, _allEnabled()), '');
    });
  });

  group('buildGll', () {
    test('produces the reference body', () {
      final result = builder.buildGll(_referencePosition(), _allEnabled());
      expect(_body(result), 'GPGLL,4825.9572,N,01700.2700,E,115922.000,A,A');
      _expectValidChecksum(result);
    });

    test('returns empty when no fix', () {
      expect(
        builder.buildGll(
          _referencePosition().copyWith(hasFix: false),
          _allEnabled(),
        ),
        '',
      );
    });
  });

  group('buildGsa', () {
    test('produces the simulated satellite/DOP body for a fix', () {
      final result = builder.buildGsa(_referencePosition(), _allEnabled());
      expect(
        _body(result),
        'GPGSA,A,3,03,04,05,06,07,08,09,10,11,12,13,14,1.23,4.56,7.89,1',
      );
      _expectValidChecksum(result);
    });

    test('is suppressed when there is no fix', () {
      expect(
        builder.buildGsa(
          _referencePosition().copyWith(hasFix: false),
          _allEnabled(),
        ),
        '',
      );
    });
  });

  group('heading sentences', () {
    test('HDG reports the course and leaves deviation/variation empty', () {
      final result = builder.buildHdg(_referencePosition(), _allEnabled());
      expect(_body(result), 'HCHDG,84.4,,,,');
      _expectValidChecksum(result);
    });

    test('HDM reports the course with one decimal', () {
      expect(
        _body(builder.buildHdm(_referencePosition(), _allEnabled())),
        'GPHDM,84.4,M',
      );
    });

    test('HDT reports the course with one decimal', () {
      expect(
        _body(builder.buildHdt(_referencePosition(), _allEnabled())),
        'GPHDT,84.4,T',
      );
    });

    test('normalises a course of 359.99 to 0.0 instead of 360.0', () {
      final result = builder.buildHdt(
        _referencePosition().copyWith(heading: 359.99),
        _allEnabled(),
      );
      expect(_body(result), 'GPHDT,0.0,T');
    });

    test('normalises a negative course into 0..360', () {
      final result = builder.buildHdt(
        _referencePosition().copyWith(heading: -10),
        _allEnabled(),
      );
      expect(_body(result), 'GPHDT,350.0,T');
    });

    test('return empty when heading is unknown or non-finite', () {
      final pos = _referencePosition().copyWith(heading: null);
      expect(builder.buildHdg(pos, _allEnabled()), '');
      expect(builder.buildHdm(pos, _allEnabled()), '');
      expect(builder.buildHdt(pos, _allEnabled()), '');

      final nanHeading = _referencePosition().copyWith(heading: double.nan);
      expect(builder.buildHdg(nanHeading, _allEnabled()), '');
      expect(builder.buildHdm(nanHeading, _allEnabled()), '');
      expect(builder.buildHdt(nanHeading, _allEnabled()), '');
      expect(builder.buildPashr(nanHeading, _allEnabled()), '');
    });
  });

  group('buildRmc', () {
    test('produces the reference body without invented variation', () {
      final result = builder.buildRmc(_referencePosition(), _allEnabled());
      expect(
        _body(result),
        'GPRMC,115922.000,A,4825.9572,N,01700.2700,E,10.00,84.4,150624,,,A',
      );
      _expectValidChecksum(result);
    });

    test('uses the UTC date, not the local date', () {
      final utc = DateTime.utc(2024, 6, 15, 23, 30);
      final result = builder.buildRmc(
        _referencePosition().copyWith(timestamp: utc.toLocal()),
        _allEnabled(),
      );
      expect(_body(result), contains(',233000.000,'));
      expect(_body(result), contains(',150624,'));
    });

    test('omits speed and course when they are unknown or non-finite', () {
      final result = builder.buildRmc(
        _referencePosition().copyWith(speed: null, heading: null),
        _allEnabled(),
      );
      expect(
        _body(result),
        'GPRMC,115922.000,A,4825.9572,N,01700.2700,E,,,150624,,,A',
      );
      final nonFinite = builder.buildRmc(
        _referencePosition().copyWith(
          speed: double.nan,
          heading: double.infinity,
        ),
        _allEnabled(),
      );
      expect(
        _body(nonFinite),
        'GPRMC,115922.000,A,4825.9572,N,01700.2700,E,,,150624,,,A',
      );
    });

    test('returns empty when no fix', () {
      expect(
        builder.buildRmc(
          _referencePosition().copyWith(hasFix: false),
          _allEnabled(),
        ),
        '',
      );
    });
  });

  group('buildVtg', () {
    test('produces the reference body', () {
      final result = builder.buildVtg(_referencePosition(), _allEnabled());
      expect(_body(result), 'GPVTG,84.4,T,,M,10.00,N,18.52,K,A');
      _expectValidChecksum(result);
    });

    test('omits speed and course when they are unknown', () {
      final result = builder.buildVtg(
        _referencePosition().copyWith(speed: null, heading: null),
        _allEnabled(),
      );
      expect(_body(result), 'GPVTG,,T,,M,,N,,K,A');
    });

    test('returns empty when no fix', () {
      expect(
        builder.buildVtg(
          _referencePosition().copyWith(hasFix: false),
          _allEnabled(),
        ),
        '',
      );
    });
  });

  group('buildZda', () {
    test('produces the UTC body', () {
      final result = builder.buildZda(_referencePosition(), _allEnabled());
      expect(_body(result), 'GPZDA,115922,15,06,2024,00,00');
      _expectValidChecksum(result);
    });

    test('keeps the UTC date when the device is in another timezone', () {
      final utc = DateTime.utc(2024, 6, 15, 23, 30);
      final result = builder.buildZda(
        _referencePosition().copyWith(timestamp: utc.toLocal()),
        _allEnabled(),
      );
      expect(_body(result), 'GPZDA,233000,15,06,2024,00,00');
    });

    test('is produced without a fix, because it only describes time', () {
      final result = builder.buildZda(
        _referencePosition().copyWith(hasFix: false),
        _allEnabled(),
      );
      expect(result, isNotEmpty);
    });
  });

  group('buildPashr', () {
    test(r'uses the proprietary $PASHR identifier', () {
      final result = builder.buildPashr(
        _referencePosition(),
        _allEnabled().copyWith(trueNorth: true),
      );
      expect(result, startsWith(r'$PASHR,'));
      expect(result, isNot(contains('GPPASHR')));
      expect(
        _body(result),
        'PASHR,115922.000,84.4,T,-0.0,-0.0,0.0,3.14159,3.14159,0.0,0',
      );
      _expectValidChecksum(result);
    });

    test('reports the magnetic marker when trueNorth is off', () {
      final result = builder.buildPashr(
        _referencePosition(),
        _allEnabled().copyWith(trueNorth: false),
      );
      expect(_body(result), startsWith('PASHR,115922.000,84.4,M,'));
    });

    test('is suppressed when heading is unknown', () {
      final result = builder.buildPashr(
        _referencePosition().copyWith(heading: null),
        _allEnabled(),
      );
      expect(result, '');
    });
  });

  group('buildGptxt', () {
    test('produces the sentence for safe text', () {
      final result = builder.buildGptxt(
        _allEnabled().copyWith(customGptxt: 'Hello'),
      );
      expect(_body(result), 'GPTXT,01,01,02,Hello');
      _expectValidChecksum(result);
    });

    test('sanitises delimiters instead of corrupting the frame', () {
      final result = builder.buildGptxt(
        _allEnabled().copyWith(customGptxt: 'a,b*c'),
      );
      expect(_body(result), 'GPTXT,01,01,02,a b c');
      // Exactly four field separators survive in the payload prefix.
      expect(_body(result).split(',').length, 5);
    });

    test('fits inside the NMEA length limit for maximum input', () {
      final result = builder.buildGptxt(
        _allEnabled().copyWith(customGptxt: 'x' * 500),
      );
      expect(result.length, lessThanOrEqualTo(nmeaMaxSentenceLength));
      _expectValidChecksum(result);
    });

    test('returns empty when there is no usable text', () {
      expect(builder.buildGptxt(_allEnabled().copyWith(customGptxt: null)), '');
      expect(builder.buildGptxt(_allEnabled().copyWith(customGptxt: '')), '');
      expect(
        builder.buildGptxt(_allEnabled().copyWith(customGptxt: '   ')),
        '',
      );
    });
  });

  group('buildAllEnabled', () {
    test('only builds enabled sentences', () {
      final settings = AppSettings.defaults().copyWith(
        ggaEnabled: true,
        rmcEnabled: true,
      );
      final results = builder.buildAllEnabled(_referencePosition(), settings);
      expect(results, hasLength(2));
      expect(results[0], startsWith(r'$GPGGA,'));
      expect(results[1], startsWith(r'$GPRMC,'));
    });

    test('every sentence is individually framed and checksum-valid', () {
      final results = builder.buildAllEnabled(
        _referencePosition(),
        _allEnabled(),
      );
      expect(results, hasLength(11));
      for (final sentence in results) {
        expect(sentence, startsWith(r'$'));
        expect(sentence, endsWith('\r\n'));
        expect(sentence.length, lessThanOrEqualTo(nmeaMaxSentenceLength));
        _expectValidChecksum(sentence);
      }
    });

    test('bundling keeps one CRLF per sentence in a single write', () {
      final settings = AppSettings.defaults().copyWith(
        ggaEnabled: true,
        rmcEnabled: true,
        sendInOneTransmission: true,
      );
      final results = builder.buildAllEnabled(_referencePosition(), settings);
      expect(results, hasLength(1));

      final bundle = results.single;
      expect(bundle, endsWith('\r\n'));
      expect(
        '\r\n'.allMatches(bundle),
        hasLength(2),
        reason: 'each logical sentence must keep its own terminator',
      );

      final frames = bundle.split('\r\n')..removeLast();
      expect(frames, hasLength(2));
      expect(frames[0], startsWith(r'$GPGGA,'));
      expect(frames[1], startsWith(r'$GPRMC,'));
      for (final frame in frames) {
        _expectValidChecksum(frame);
      }
    });

    test('skips heading sentences when heading is null', () {
      final settings = AppSettings.defaults().copyWith(
        ggaEnabled: true,
        hdgEnabled: true,
        hdmEnabled: true,
        hdtEnabled: true,
        rmcEnabled: false,
      );
      final results = builder.buildAllEnabled(
        _referencePosition().copyWith(heading: null),
        settings,
      );
      expect(results, hasLength(1));
      expect(results.single, startsWith(r'$GPGGA,'));
    });

    test('a position without a fix only produces time/date output', () {
      final settings = AppSettings.defaults().copyWith(
        ggaEnabled: true,
        gllEnabled: true,
        gsaEnabled: true,
        rmcEnabled: true,
        vtgEnabled: true,
        zdaEnabled: true,
      );
      final results = builder.buildAllEnabled(
        _referencePosition().copyWith(hasFix: false),
        settings,
      );
      expect(results, hasLength(1));
      expect(results.single, startsWith(r'$GPZDA,'));
    });

    test('empty list when all toggles are off', () {
      final settings = AppSettings.defaults().copyWith(
        ggaEnabled: false,
        rmcEnabled: false,
      );
      expect(builder.buildAllEnabled(_referencePosition(), settings), isEmpty);
    });
  });

  group('getAvailableMessageCount', () {
    test('counts enabled message types', () {
      expect(builder.getAvailableMessageCount(AppSettings.defaults()), 2);
      expect(builder.getAvailableMessageCount(_allEnabled()), 11);
    });
  });
}
