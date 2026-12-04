import 'package:flutter_test/flutter_test.dart';
import 'package:opengps_nmea/domain/models/app_settings.dart';
import 'package:opengps_nmea/domain/models/gps_position.dart';
import 'package:opengps_nmea/domain/protocols/nmea/nmea_builder.dart';
import 'package:opengps_nmea/domain/protocols/taip/taip_builder.dart';

/// Pins the exact frames published in `docs/PROTOCOLS.md`.
///
/// If an encoder changes, this test fails and the document must be updated in
/// the same change. Keep the two in sync rather than adjusting the expectation
/// on its own.
///
/// Reference observation: 48.43262°N, 017.00450°E, 159.4 m, 6.7056 m/s,
/// course 84.4°, 2024-06-15T11:59:22Z, valid fix, vertical speed 1.0 m/s.
GpsPosition _reference() => GpsPosition(
  latitude: 48.43262,
  longitude: 17.0045,
  altitude: 159.4,
  speed: 6.7056,
  heading: 84.4,
  verticalSpeed: 1.0,
  timestamp: DateTime.utc(2024, 6, 15, 11, 59, 22),
  hasFix: true,
);

AppSettings _settings() => AppSettings.defaults().copyWith(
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
  customGptxt: 'OpenGPS-NMEA',
  taipPvEnabled: true,
  taipAlEnabled: true,
);

void main() {
  const nmea = NmeaBuilder();
  const taip = TaipBuilder();

  group('NMEA examples', () {
    test('every sentence matches the documented frame', () {
      expect(nmea.buildAllEnabled(_reference(), _settings()), [
        '\$GPGGA,115922.000,4825.9572,N,01700.2700,E,1,8,0.9,159.4,M,46.9,M,0,2*60\r\n',
        '\$GPGLL,4825.9572,N,01700.2700,E,115922.000,A,A*54\r\n',
        '\$GPGSA,A,3,03,04,05,06,07,08,09,10,11,12,13,14,1.23,4.56,7.89,1*19\r\n',
        '\$HCHDG,84.4,,,,*7A\r\n',
        '\$GPHDM,84.4,M*0D\r\n',
        '\$GPHDT,84.4,T*0D\r\n',
        '\$GPRMC,115922.000,A,4825.9572,N,01700.2700,E,13.03,84.4,150624,,,A*5E\r\n',
        '\$GPVTG,84.4,T,,M,13.03,N,24.14,K,A*37\r\n',
        '\$GPZDA,115922,15,06,2024,00,00*42\r\n',
        '\$PASHR,115922.000,84.4,M,-0.0,-0.0,0.0,3.14159,3.14159,0.0,0*21\r\n',
        '\$GPTXT,01,01,02,OpenGPS-NMEA*17\r\n',
      ]);
    });

    test('unknown scalars are documented as empty fields', () {
      final unknown = _reference().copyWith(
        speed: null,
        heading: null,
        altitude: null,
      );
      expect(
        nmea.buildRmc(unknown, _settings()),
        '\$GPRMC,115922.000,A,4825.9572,N,01700.2700,E,,,150624,,,A*67\r\n',
      );
      expect(
        nmea.buildVtg(unknown, _settings()),
        '\$GPVTG,,T,,M,,N,,K,A*23\r\n',
      );
    });
  });

  group('TAIP examples', () {
    test('the published reference frame keeps its checksum', () {
      expect(
        taip.taipChecksum('>RPV15714+3739438-1220384601512612;ID=1234;*'),
        0x7F,
      );
    });

    test('PV and AL match the documented frames', () {
      expect(taip.buildAllEnabled(_reference(), _settings()), [
        '>RPV43162+4843262+0170045001508410;ID=D001;*04<',
        '>RAL43162+0159+0210;ID=D001;*32<',
      ]);
    });

    test('a no-fix PV reports source 9 and age 9', () {
      expect(
        taip.buildPv(_reference().copyWith(hasFix: false), _settings()),
        '>RPV43162+4843262+0170045001508499;ID=D001;*05<',
      );
    });
  });
}
