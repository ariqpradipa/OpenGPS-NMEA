import 'package:flutter_test/flutter_test.dart';
import 'package:opengps_nmea/domain/models/app_settings.dart';
import 'package:opengps_nmea/domain/models/gps_position.dart';
import 'package:opengps_nmea/domain/protocols/taip/taip_builder.dart';

/// 48.43262°N 017.00450°E, 159.4 m, 6.7056 m/s (15 mph), course 84.4°,
/// 11:59:22 UTC (43162 s of day).
GpsPosition _referencePosition() => GpsPosition(
  latitude: 48.43262,
  longitude: 17.00450,
  altitude: 159.4,
  speed: 6.7056,
  heading: 84.4,
  verticalSpeed: 1.0,
  timestamp: DateTime.utc(2024, 6, 15, 11, 59, 22),
  hasFix: true,
);

AppSettings _settings() => AppSettings.defaults();

void main() {
  const builder = TaipBuilder();

  group('checksum domain', () {
    test('matches the Trimble reference frame', () {
      // Published in the Copernicus II manual; the XOR covers the opening '>',
      // the 'R', every payload byte and the '*' delimiter.
      const frame = '>RPV15714+3739438-1220384601512612;ID=1234;*';
      expect(builder.taipChecksum(frame), 0x7F);
    });

    test('the old payload-only domain does not match the reference', () {
      const legacyDomain = 'PV15714+3739438-1220384601512612;ID=1234;';
      expect(builder.taipChecksum(legacyDomain), isNot(0x7F));
    });

    test('is masked to one byte', () {
      expect(builder.taipChecksum('>R${'x' * 40}'), inInclusiveRange(0, 0xFF));
    });
  });

  group('formatTaipTime', () {
    test('emits five digits of seconds since midnight', () {
      expect(builder.formatTaipTime(DateTime.utc(2024, 6, 15)), '00000');
      expect(
        builder.formatTaipTime(DateTime.utc(2024, 6, 15, 0, 0, 1)),
        '00001',
      );
      expect(
        builder.formatTaipTime(DateTime.utc(2024, 6, 15, 23, 59, 59)),
        '86399',
      );
      expect(
        builder.formatTaipTime(DateTime.utc(2024, 6, 15, 11, 59, 22)),
        '43162',
      );
    });

    test('normalises a local DateTime to UTC', () {
      final utc = DateTime.utc(2024, 6, 15, 23, 30, 5);
      expect(
        builder.formatTaipTime(utc.toLocal()),
        builder.formatTaipTime(utc),
      );
    });
  });

  group('formatTaipLatitude', () {
    test('emits sign, two degree digits and five decimals', () {
      expect(builder.formatTaipLatitude(48.43262), '+4843262');
      expect(builder.formatTaipLatitude(-33.8688), '-3386880');
      expect(builder.formatTaipLatitude(0), '+0000000');
      expect(builder.formatTaipLatitude(-0.0), '+0000000');
    });

    test('carries rounding into the degrees', () {
      expect(builder.formatTaipLatitude(37.999999), '+3800000');
      expect(builder.formatTaipLatitude(90), '+9000000');
    });

    test('rejects non-finite and out-of-range values', () {
      expect(() => builder.formatTaipLatitude(double.nan), throwsArgumentError);
      expect(() => builder.formatTaipLatitude(91), throwsArgumentError);
    });
  });

  group('formatTaipLongitude', () {
    test('emits sign, three degree digits and five decimals', () {
      expect(builder.formatTaipLongitude(17.0045), '+01700450');
      expect(builder.formatTaipLongitude(-122.03846), '-12203846');
      expect(builder.formatTaipLongitude(180), '+18000000');
    });

    test('rejects out-of-range values', () {
      expect(() => builder.formatTaipLongitude(180.5), throwsArgumentError);
    });
  });

  group('buildPv', () {
    test('produces the documented PV layout and checksum', () {
      expect(
        builder.buildPv(_referencePosition(), _settings()),
        '>RPV43162+4843262+0170045001508412;ID=D001;*06<',
      );
    });

    test('payload is 32 characters between the framing', () {
      final frame = builder.buildPv(_referencePosition(), _settings());
      final payload = frame.substring(2, frame.indexOf(';ID='));
      expect(payload, hasLength(32));
      expect(payload, startsWith('PV'));
    });

    test('treats a negative speed sentinel as stationary', () {
      final frame = builder.buildPv(
        _referencePosition().copyWith(speed: -1),
        _settings(),
      );
      expect(frame, contains('000'));
      expect(frame, isNot(contains('-1')));
    });

    test('rounds the course to whole degrees and wraps 360 to 0', () {
      expect(
        builder.buildPv(
          _referencePosition().copyWith(heading: 359.7),
          _settings(),
        ),
        contains('+0170045001500012'),
      );
      expect(
        builder.buildPv(
          _referencePosition().copyWith(heading: -10),
          _settings(),
        ),
        contains('+0170045001535012'),
      );
    });

    test('reports no-fix as source 9 with unavailable age digit 0', () {
      expect(
        builder.buildPv(
          _referencePosition().copyWith(hasFix: false),
          _settings(),
        ),
        '>RPV43162+4843262+0170045001508490;ID=D001;*0C<',
      );
    });

    test('reports age 1 when observation is 10 seconds or older', () {
      final pos = _referencePosition();
      final frame = builder.buildPv(
        pos,
        _settings(),
        now: pos.timestamp.add(const Duration(seconds: 15)),
      );
      expect(frame, contains('01508411;ID=D001;'));
    });

    test('handles non-finite speed and heading safely', () {
      final frame = builder.buildPv(
        _referencePosition().copyWith(
          speed: double.nan,
          heading: double.infinity,
        ),
        _settings(),
      );
      expect(frame, contains('+0170045000000012'));
    });

    test('uses the normalised device ID', () {
      final frame = builder.buildPv(
        _referencePosition(),
        _settings().copyWith(taipDeviceId: 'ab12'),
      );
      expect(frame, contains(';ID=AB12;'));
    });
  });

  group('buildAl', () {
    test('produces the documented 17 character payload', () {
      final frame = builder.buildAl(_referencePosition(), _settings());
      expect(frame, '>RAL43162+0159+0212;ID=D001;*30<');
      final payload = frame.substring(2, frame.indexOf(';ID='));
      expect(payload, hasLength(17));
    });

    test('encodes a negative altitude with an explicit sign', () {
      final frame = builder.buildAl(
        _referencePosition().copyWith(altitude: -12),
        _settings(),
      );
      expect(frame, contains('AL43162-0012'));
    });

    test('encodes negative vertical velocity with an explicit sign', () {
      final frame = builder.buildAl(
        _referencePosition().copyWith(verticalSpeed: -1.0),
        _settings(),
      );
      expect(frame, contains('-02'));
    });

    test('is suppressed when altitude is unknown', () {
      expect(
        builder.buildAl(
          _referencePosition().copyWith(altitude: null),
          _settings(),
        ),
        '',
      );
    });

    test('is suppressed when vertical velocity is unknown', () {
      expect(
        builder.buildAl(
          _referencePosition().copyWith(verticalSpeed: null),
          _settings(),
        ),
        '',
      );
    });
  });

  group('buildAllEnabled', () {
    test('returns PV when only the PV toggle is on', () {
      final results = builder.buildAllEnabled(
        _referencePosition(),
        _settings().copyWith(taipPvEnabled: true, taipAlEnabled: false),
      );
      expect(results, hasLength(1));
      expect(results.single, startsWith('>RPV'));
    });

    test('returns AL when only the AL toggle is on', () {
      final results = builder.buildAllEnabled(
        _referencePosition(),
        _settings().copyWith(taipPvEnabled: false, taipAlEnabled: true),
      );
      expect(results, hasLength(1));
      expect(results.single, startsWith('>RAL'));
    });

    test('returns both when both toggles are on', () {
      final results = builder.buildAllEnabled(
        _referencePosition(),
        _settings().copyWith(taipPvEnabled: true, taipAlEnabled: true),
      );
      expect(results, hasLength(2));
    });

    test('bundles frames when sendInOneTransmission is enabled', () {
      final results = builder.buildAllEnabled(
        _referencePosition(),
        _settings().copyWith(
          taipPvEnabled: true,
          taipAlEnabled: true,
          sendInOneTransmission: true,
        ),
      );
      expect(results, hasLength(1));
      expect(
        results.single,
        '>RPV43162+4843262+0170045001508412;ID=D001;*06<'
        '>RAL43162+0159+0212;ID=D001;*30<',
      );
    });

    test('returns empty when both toggles are off', () {
      final results = builder.buildAllEnabled(
        _referencePosition(),
        _settings().copyWith(taipPvEnabled: false, taipAlEnabled: false),
      );
      expect(results, isEmpty);
    });

    test('skips AL when the observation cannot support it', () {
      final results = builder.buildAllEnabled(
        _referencePosition().copyWith(verticalSpeed: null),
        _settings().copyWith(taipPvEnabled: true, taipAlEnabled: true),
      );
      expect(results, hasLength(1));
      expect(results.single, startsWith('>RPV'));
    });

    test('defaults enable PV and disable AL', () {
      final results = builder.buildAllEnabled(
        _referencePosition(),
        AppSettings.defaults(),
      );
      expect(results, hasLength(1));
      expect(results.single, startsWith('>RPV'));
    });
  });

  group('normaliseDeviceId', () {
    test('keeps a valid four character ID', () {
      expect(TaipBuilder.normaliseDeviceId('D001'), 'D001');
    });

    test('upper-cases and strips unsupported characters', () {
      expect(TaipBuilder.normaliseDeviceId('a-b_c'), 'ABC0');
    });

    test('truncates IDs that are too long', () {
      expect(TaipBuilder.normaliseDeviceId('TOOLONGID'), 'TOOL');
    });

    test('pads short IDs so the frame keeps its width', () {
      expect(TaipBuilder.normaliseDeviceId('AB'), 'AB00');
    });

    test('falls back to a valid placeholder for empty input', () {
      expect(TaipBuilder.normaliseDeviceId(''), '0000');
      expect(TaipBuilder.normaliseDeviceId(null), '0000');
    });
  });

  group('frame integrity', () {
    test('every frame is wrapped, checksummed and terminated', () {
      for (final frame in builder.buildAllEnabled(
        _referencePosition(),
        _settings().copyWith(taipPvEnabled: true, taipAlEnabled: true),
      )) {
        expect(frame, startsWith('>R'));
        expect(frame, endsWith('<'));
        final star = frame.lastIndexOf('*');
        final body = frame.substring(0, star);
        final checksum = frame.substring(star + 1, star + 3);
        // The XOR domain includes the '*' delimiter.
        expect(
          checksum,
          builder
              .taipChecksum('$body*')
              .toRadixString(16)
              .toUpperCase()
              .padLeft(2, '0'),
        );
        expect(frame.substring(star + 3), '<');
      }
    });
  });
}
