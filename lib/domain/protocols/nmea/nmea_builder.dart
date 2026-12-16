import 'package:opengps_nmea/core/utils/nmea_formatter.dart';
import 'package:opengps_nmea/core/utils/nmea_utils.dart';
import 'package:opengps_nmea/domain/models/app_settings.dart';
import 'package:opengps_nmea/domain/models/gps_position.dart';

/// Builds NMEA 0183 sentences from a [GpsPosition] and [AppSettings].
///
/// Some fields that phone location APIs cannot provide (satellite IDs, HDOP,
/// geoid separation) are synthesised so that downstream navigation software
/// receives structurally valid sentences. Those values are isolated in
/// [buildGga] / [buildGsa] and are documented as simulated; they are never
/// derived from the observation.
///
/// Fields that are genuinely unknown (speed, course, altitude) are emitted as
/// empty NMEA fields rather than as `0`, because zero is a meaningful value
/// for all three.
///
/// Ownership of the "send in one transmission" bundling lives entirely here —
/// [TransmissionCoordinator] must not re-bundle the result.
class NmeaBuilder {
  const NmeaBuilder();

  // ── Position sentences ──────────────────────────────────────────────────

  /// `$GPGGA` — Global Positioning System Fix Data.
  ///
  /// Simulated: fix quality=1, satellites=8, HDOP=0.9, geoid separation=46.9 M,
  /// DGPS age=0, DGPS station=2.
  String buildGga(GpsPosition pos, AppSettings settings) {
    if (!pos.hasFix) return '';
    final time = nmeaTimeField(pos.timestamp, withMilliseconds: true);
    final lat = nmeaLatToField(pos.latitude);
    final lon = nmeaLonToField(pos.longitude);
    final alt = pos.altitude != null && pos.altitude!.isFinite
        ? pos.altitude!.toStringAsFixed(1)
        : '';
    return buildNmeaSentence(
      'GP',
      'GGA',
      '$time,$lat,$lon,1,8,0.9,$alt,M,46.9,M,0,2',
    );
  }

  /// `$GPGLL` — Geographic Position – Latitude/Longitude.
  String buildGll(GpsPosition pos, AppSettings settings) {
    if (!pos.hasFix) return '';
    final time = nmeaTimeField(pos.timestamp, withMilliseconds: true);
    final lat = nmeaLatToField(pos.latitude);
    final lon = nmeaLonToField(pos.longitude);
    return buildNmeaSentence('GP', 'GLL', '$lat,$lon,$time,A,A');
  }

  /// `$GPGSA` — DOP and Active Satellites.
  ///
  /// Simulated: satellite IDs 03–14 and the PDOP/HDOP/VDOP values are fixed
  /// constants. The sentence is only emitted for a valid fix, because a
  /// solution description without a solution is meaningless.
  String buildGsa(GpsPosition pos, AppSettings settings) {
    if (!pos.hasFix) return '';
    const sats = '03,04,05,06,07,08,09,10,11,12,13,14';
    return buildNmeaSentence('GP', 'GSA', 'A,3,$sats,1.23,4.56,7.89,1');
  }

  // ── Heading sentences ───────────────────────────────────────────────────

  /// `$HCHDG` — Heading, deviation and variation.
  ///
  /// The value is the GNSS course over ground. Deviation and variation are
  /// unknown on a phone, so their fields stay empty instead of being invented.
  String buildHdg(GpsPosition pos, AppSettings settings) {
    final heading = pos.heading;
    if (heading == null || !heading.isFinite) return '';
    final headingStr = _formatCourse(heading);
    return buildNmeaSentence('HC', 'HDG', '$headingStr,,,,');
  }

  /// `$GPHDM` — Heading, magnetic.
  ///
  /// Reports the GNSS course over ground; see the class documentation.
  String buildHdm(GpsPosition pos, AppSettings settings) {
    final heading = pos.heading;
    if (heading == null || !heading.isFinite) return '';
    return buildNmeaSentence('GP', 'HDM', '${_formatCourse(heading)},M');
  }

  /// `$GPHDT` — Heading, true.
  ///
  /// Reports the GNSS course over ground; see the class documentation.
  String buildHdt(GpsPosition pos, AppSettings settings) {
    final heading = pos.heading;
    if (heading == null || !heading.isFinite) return '';
    return buildNmeaSentence('GP', 'HDT', '${_formatCourse(heading)},T');
  }

  // ── Recommended Minimum & Track ─────────────────────────────────────────

  /// `$GPRMC` — Recommended Minimum Specific GNSS Data.
  ///
  /// Speed, course and magnetic variation are omitted when unknown.
  String buildRmc(GpsPosition pos, AppSettings settings) {
    if (!pos.hasFix) return '';
    final time = nmeaTimeField(pos.timestamp, withMilliseconds: true);
    final lat = nmeaLatToField(pos.latitude);
    final lon = nmeaLonToField(pos.longitude);
    final speed = _validSpeed(pos.speed) == null
        ? ''
        : knotsToNmeaSpeed(pos.speed!);
    final track = pos.heading != null && pos.heading!.isFinite
        ? _formatCourse(pos.heading!)
        : '';
    final date = nmeaDateField(pos.timestamp);
    return buildNmeaSentence(
      'GP',
      'RMC',
      '$time,A,$lat,$lon,$speed,$track,$date,,,A',
    );
  }

  /// `$GPVTG` — Track Made Good and Ground Speed.
  String buildVtg(GpsPosition pos, AppSettings settings) {
    if (!pos.hasFix) return '';
    final track = pos.heading != null && pos.heading!.isFinite
        ? _formatCourse(pos.heading!)
        : '';
    final validSpeed = _validSpeed(pos.speed);
    final speedKnots = validSpeed == null ? '' : knotsToNmeaSpeed(validSpeed);
    final speedKm = validSpeed == null ? '' : kmPerHourToNmeaSpeed(validSpeed);
    return buildNmeaSentence(
      'GP',
      'VTG',
      '$track,T,,M,$speedKnots,N,$speedKm,K,A',
    );
  }

  // ── Time & date ─────────────────────────────────────────────────────────

  /// `$GPZDA` — Time & Date, always in UTC.
  String buildZda(GpsPosition pos, AppSettings settings) {
    final utc = pos.timestamp.toUtc();
    final time = nmeaTimeField(utc);
    final day = utc.day.toString().padLeft(2, '0');
    final month = utc.month.toString().padLeft(2, '0');
    final year = utc.year.toString().padLeft(4, '0');
    return buildNmeaSentence('GP', 'ZDA', '$time,$day,$month,$year,00,00');
  }

  // ── Proprietary / extended ──────────────────────────────────────────────

  /// `$PASHR` — Attitude Data (Ashtech-compatible).
  ///
  /// Simulated: roll (`-0.0`), pitch (`-0.0`), heave (`0.0`), roll/pitch
  /// accuracy (`3.14159`), heading accuracy (`0.0`), and status (`0`) are
  /// fixed constants because phones do not supply calibrated vessel attitude.
  /// The sentence is skipped when there is no finite course.
  String buildPashr(GpsPosition pos, AppSettings settings) {
    final rawHeading = pos.heading;
    if (rawHeading == null || !rawHeading.isFinite) return '';
    final utc = pos.timestamp.toUtc();
    final time = nmeaTimeField(utc, withMilliseconds: true);
    final heading = _formatCourse(rawHeading);
    final tOrM = settings.trueNorth ? 'T' : 'M';
    // PASHR is proprietary: the identifier is `$PASHR`, not `$GPPASHR`.
    return buildNmeaSentence(
      '',
      'PASHR',
      '$time,$heading,$tOrM,-0.0,-0.0,0.0,3.14159,3.14159,0.0,0',
    );
  }

  /// `$GPTXT` — Text Transmission.
  ///
  /// The user-supplied text is sanitised to printable ASCII without field or
  /// sentence delimiters, and truncated to the length that fits one sentence.
  /// Returns an empty string when nothing usable remains.
  String buildGptxt(AppSettings settings) {
    final text = sanitizeNmeaText(settings.customGptxt ?? '');
    if (text.isEmpty) return '';
    return buildNmeaSentence('GP', 'TXT', '01,01,02,$text');
  }

  // ── Orchestration ────────────────────────────────────────────────────────

  /// Builds all enabled NMEA sentences based on [settings] toggles.
  ///
  /// Every returned sentence is individually framed: it starts with `$` and
  /// ends with `*hh\r\n`. When [AppSettings.sendInOneTransmission] is true the
  /// sentences are concatenated into a single element so the transport can
  /// write them in one operation, but each keeps its own terminator — a
  /// receiver must still see a CRLF after every sentence.
  ///
  /// This method is the single owner of the bundling logic — callers must
  /// NOT re-bundle the result.
  List<String> buildAllEnabled(GpsPosition pos, AppSettings settings) {
    final sentences = <String>[];

    void add(String sentence) {
      if (sentence.isNotEmpty) sentences.add(sentence);
    }

    if (settings.ggaEnabled) add(buildGga(pos, settings));
    if (settings.gllEnabled) add(buildGll(pos, settings));
    if (settings.gsaEnabled) add(buildGsa(pos, settings));
    if (settings.hdgEnabled) add(buildHdg(pos, settings));
    if (settings.hdmEnabled) add(buildHdm(pos, settings));
    if (settings.hdtEnabled) add(buildHdt(pos, settings));
    if (settings.rmcEnabled) add(buildRmc(pos, settings));
    if (settings.vtgEnabled) add(buildVtg(pos, settings));
    if (settings.zdaEnabled) add(buildZda(pos, settings));
    if (settings.pashrEnabled) add(buildPashr(pos, settings));
    if (settings.gptxtEnabled) add(buildGptxt(settings));

    if (sentences.isEmpty) return [];

    if (settings.sendInOneTransmission) {
      return [sentences.join()];
    }

    return sentences;
  }

  /// Returns the number of NMEA message types currently enabled.
  int getAvailableMessageCount(AppSettings settings) {
    var count = 0;
    if (settings.ggaEnabled) count++;
    if (settings.gllEnabled) count++;
    if (settings.gsaEnabled) count++;
    if (settings.hdgEnabled) count++;
    if (settings.hdmEnabled) count++;
    if (settings.hdtEnabled) count++;
    if (settings.rmcEnabled) count++;
    if (settings.vtgEnabled) count++;
    if (settings.zdaEnabled) count++;
    if (settings.pashrEnabled) count++;
    if (settings.gptxtEnabled) count++;
    return count;
  }

  double? _validSpeed(double? speed) {
    if (speed == null || !speed.isFinite || speed < 0) return null;
    return speed;
  }

  /// Formats a course as one decimal place, normalised to `[0, 360)`.
  String _formatCourse(double course) {
    if (!course.isFinite) {
      throw ArgumentError.value(course, 'course', 'must be finite');
    }
    var normalised = course % 360;
    if (normalised < 0) normalised += 360;
    // `360.0` is not a valid heading; wrap it back to `000.0`.
    if (normalised >= 359.95) normalised = 0;
    return normalised.toStringAsFixed(1);
  }
}
