import 'dart:convert';

/// Maximum length of an NMEA 0183 sentence, including `$`, the checksum and
/// the trailing CRLF.
///
/// The standard caps sentences at 82 characters; receivers are not required to
/// accept anything longer.
const int nmeaMaxSentenceLength = 82;

/// Maximum number of user-supplied characters that fit in a `$--GPTXT`
/// sentence once the framing (`$GPTXT,01,01,02,` … `*hh\r\n`) is accounted for.
const int nmeaMaxGptxtTextLength =
    nmeaMaxSentenceLength - 16 /* $GPTXT,01,01,02, */ - 5 /* *hh\r\n */ - 1;

/// XOR checksum of the NMEA sentence body (everything between `$` and `*`).
///
/// The checksum is defined over the transmitted bytes, so the body is UTF-8
/// encoded first and the result is masked to one byte. Non-ASCII characters
/// make a sentence invalid before this point; [sanitizeNmeaText] enforces that
/// at the input boundary.
int nmeaChecksum(String sentenceWithoutDollar) {
  var checksum = 0;
  for (final byte in utf8.encode(sentenceWithoutDollar)) {
    checksum ^= byte;
  }
  return checksum & 0xFF;
}

/// Formats a checksum as exactly two upper-case hex digits.
String formatNmeaChecksum(int checksum) {
  return (checksum & 0xFF).toRadixString(16).toUpperCase().padLeft(2, '0');
}

/// Builds a framed NMEA sentence from a talker, sentence type and fields.
///
/// Throws [ArgumentError] when the resulting sentence is not plain printable
/// ASCII or exceeds [nmeaMaxSentenceLength]; both would produce a frame that a
/// receiver cannot parse reliably.
String buildNmeaSentence(String talker, String sentenceType, String fields) {
  final body = '$talker$sentenceType,$fields';
  _ensureValidBody(body);
  final checksum = formatNmeaChecksum(nmeaChecksum(body));
  return '\$$body*$checksum\r\n';
}

/// Converts arbitrary user text into a value that is safe inside a NMEA
/// field: printable ASCII only, no field/sentence delimiters, and no longer
/// than [maxLength] characters.
///
/// Unrepresentable characters become `?` and delimiters become spaces, which
/// keeps the payload readable instead of silently corrupting the frame.
String sanitizeNmeaText(
  String input, {
  int maxLength = nmeaMaxGptxtTextLength,
}) {
  final buffer = StringBuffer();
  var written = 0;
  for (final rune in input.runes) {
    if (written >= maxLength) break;
    final isPrintableAscii = rune >= 0x20 && rune <= 0x7E;
    final isDelimiter =
        rune == 0x2C || // ,
        rune == 0x2A || // *
        rune == 0x24 || // $
        rune == 0x21 || // !
        rune == 0x5C || // \
        rune == 0x5E; // ^
    if (isDelimiter) {
      buffer.write(' ');
    } else if (isPrintableAscii) {
      buffer.writeCharCode(rune);
    } else {
      buffer.write('?');
    }
    written++;
  }
  return buffer.toString().trim();
}

/// Whether every byte of [body] is printable ASCII and the framed sentence
/// fits within [nmeaMaxSentenceLength].
///
/// The frame adds `$`, `*`, two checksum digits and CRLF, so the body may be at
/// most [nmeaMaxSentenceLength] - 6 characters long.
bool isValidNmeaBody(String body) {
  if (body.length + 6 > nmeaMaxSentenceLength) return false;
  for (final unit in body.codeUnits) {
    if (unit < 0x20 || unit > 0x7E) return false;
  }
  return true;
}

void _ensureValidBody(String body) {
  if (!isValidNmeaBody(body)) {
    throw ArgumentError.value(
      body,
      'sentence',
      'must be printable ASCII no longer than '
          '${nmeaMaxSentenceLength - 6} characters',
    );
  }
}
