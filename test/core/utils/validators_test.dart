import 'package:flutter_test/flutter_test.dart';
import 'package:opengps_nmea/core/utils/validators.dart';

void main() {
  group('validateIpAddress', () {
    test('returns null for valid IPv4', () {
      expect(validateIpAddress('192.168.1.100'), isNull);
    });

    test('returns null for valid IPv4 broadcast', () {
      expect(validateIpAddress('255.255.255.255'), isNull);
    });

    test('returns null for valid IPv6', () {
      expect(validateIpAddress('::1'), isNull);
    });

    test('returns error for empty string', () {
      expect(validateIpAddress(''), isNotNull);
    });

    test('returns error for null', () {
      expect(validateIpAddress(null), isNotNull);
    });

    test('returns error for invalid address', () {
      expect(validateIpAddress('999.999.999.999'), isNotNull);
      expect(validateIpAddress('not-an-ip'), isNotNull);
    });
  });

  group('validateIpv4Address', () {
    test('accepts IPv4 addresses', () {
      expect(validateIpv4Address('192.168.1.255'), isNull);
      expect(validateIpv4Address('255.255.255.255'), isNull);
    });

    test('rejects IPv6 and invalid addresses', () {
      expect(validateIpv4Address('::1'), isNotNull);
      expect(validateIpv4Address('ff02::1'), isNotNull);
      expect(validateIpv4Address(''), isNotNull);
    });
  });

  group('validateHostOrIp', () {
    test('accepts IPv4, IPv6, and DNS hostnames', () {
      expect(validateHostOrIp('192.168.1.10'), isNull);
      expect(validateHostOrIp('::1'), isNull);
      expect(validateHostOrIp('gps.local'), isNull);
      expect(validateHostOrIp('relay-1.example.com'), isNull);
    });

    test('supports optional empty host when allowEmpty is true', () {
      expect(validateHostOrIp('', allowEmpty: true), isNull);
      expect(validateHostOrIp('', allowEmpty: false), isNotNull);
    });

    test('rejects invalid hostnames', () {
      expect(validateHostOrIp('bad host'), isNotNull);
      expect(validateHostOrIp('-invalid.example'), isNotNull);
    });
  });

  group('validatePort', () {
    test('returns null for valid ports', () {
      expect(validatePort('1'), isNull);
      expect(validatePort('80'), isNull);
      expect(validatePort('11123'), isNull);
      expect(validatePort('65535'), isNull);
    });

    test('returns error for 0', () {
      expect(validatePort('0'), isNotNull);
    });

    test('returns error for > 65535', () {
      expect(validatePort('65536'), isNotNull);
    });

    test('returns error for non-numeric', () {
      expect(validatePort('abc'), isNotNull);
      expect(validatePort(''), isNotNull);
      expect(validatePort(null), isNotNull);
    });
  });

  group('validateMulticastAddress', () {
    test('returns null for valid multicast address', () {
      expect(validateMulticastAddress('239.255.255.250'), isNull);
      expect(validateMulticastAddress('224.0.0.1'), isNull);
    });

    test('returns error for unicast address', () {
      expect(validateMulticastAddress('192.168.1.1'), isNotNull);
    });

    test('returns error for IPv6 multicast address', () {
      expect(validateMulticastAddress('ff02::1'), isNotNull);
    });

    test('returns error for invalid address', () {
      expect(validateMulticastAddress('not-an-ip'), isNotNull);
      expect(validateMulticastAddress(''), isNotNull);
    });
  });

  group('validateWebSocketUrl', () {
    test('returns null for valid ws:// URL', () {
      expect(validateWebSocketUrl('ws://192.168.1.100:8080'), isNull);
      expect(validateWebSocketUrl('WS://192.168.1.100:8080'), isNull);
    });

    test('returns null for valid wss:// URL', () {
      expect(validateWebSocketUrl('wss://example.com/ws'), isNull);
    });

    test('returns null for empty (optional field)', () {
      expect(validateWebSocketUrl(''), isNull);
      expect(validateWebSocketUrl(null), isNull);
    });

    test('returns error for http:// URL', () {
      expect(validateWebSocketUrl('http://example.com'), isNotNull);
    });

    test('returns error for bare URL without scheme', () {
      expect(validateWebSocketUrl('192.168.1.100:8080'), isNotNull);
    });

    test('returns error for URL without host or with whitespace', () {
      expect(validateWebSocketUrl('ws://'), isNotNull);
      expect(validateWebSocketUrl('ws:///path'), isNotNull);
      expect(validateWebSocketUrl('ws://:8080'), isNotNull);
      expect(validateWebSocketUrl('ws://host name:8080'), isNotNull);
    });
  });

  group('validateTaipDeviceId', () {
    test('returns null for valid IDs', () {
      expect(validateTaipDeviceId('D001'), isNull);
      expect(validateTaipDeviceId('AB'), isNull);
      expect(validateTaipDeviceId('1234'), isNull);
    });

    test('rejects IDs longer than the four character frame field', () {
      expect(validateTaipDeviceId('UNIT01'), isNotNull);
    });

    test('rejects characters the frame cannot carry', () {
      expect(validateTaipDeviceId('D-01'), isNotNull);
    });

    test('returns error for empty', () {
      expect(validateTaipDeviceId(''), isNotNull);
      expect(validateTaipDeviceId(null), isNotNull);
    });

    test('returns error for an over-long ID', () {
      expect(validateTaipDeviceId('TOOLONGID'), isNotNull);
    });
  });

  group('validateStaticThreshold', () {
    test('accepts zero and positive finite values', () {
      expect(validateStaticThreshold('0'), isNull);
      expect(validateStaticThreshold('1.5'), isNull);
    });

    test('rejects negative, NaN, Infinity, and empty values', () {
      expect(validateStaticThreshold('-1'), isNotNull);
      expect(validateStaticThreshold('NaN'), isNotNull);
      expect(validateStaticThreshold('Infinity'), isNotNull);
      expect(validateStaticThreshold('-Infinity'), isNotNull);
      expect(validateStaticThreshold(''), isNotNull);
    });
  });
}
