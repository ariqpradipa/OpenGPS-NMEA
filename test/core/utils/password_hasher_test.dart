import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opengps_nmea/core/utils/password_hasher.dart';

/// PBKDF2-HMAC-SHA-256 test vectors (P="password", S="salt", dkLen=32).
const _vectorIterations1 =
    '120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b';
const _vectorIterations2 =
    'ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43';
const _vectorIterations4096 =
    'c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a';

String _keyOf(String encoded) => encoded.split(r'$').last;

void main() {
  group('PBKDF2', () {
    test('matches the published vectors', () {
      for (final entry in {
        1: _vectorIterations1,
        2: _vectorIterations2,
        4096: _vectorIterations4096,
      }.entries) {
        final hash = hashPassword(
          'password',
          iterations: entry.key,
          salt: utf8.encode('salt'),
        );
        final key = base64Decode(_keyOf(hash));
        expect(
          key.map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
          entry.value,
          reason: 'PBKDF2-HMAC-SHA256 must match the reference vector',
        );
      }
    });
  });

  group('hashPassword', () {
    test('uses the versioned format', () {
      final hash = hashPassword('secret', iterations: 1);
      expect(hash, startsWith(r'pbkdf2$sha256$1$'));
      expect(hash.split(r'$'), hasLength(5));
    });

    test('salts each hash so identical passwords differ', () {
      final first = hashPassword('secret', iterations: 1);
      final second = hashPassword('secret', iterations: 1);
      expect(first, isNot(second));
      expect(verifyPassword('secret', first), isTrue);
      expect(verifyPassword('secret', second), isTrue);
    });

    test('defaults to the documented iteration count', () {
      final hash = hashPassword('secret');
      expect(hash.split(r'$')[2], passwordHashIterations.toString());
    });

    test('handles an empty password', () {
      final hash = hashPassword('', iterations: 1);
      expect(verifyPassword('', hash), isTrue);
      expect(verifyPassword('x', hash), isFalse);
    });

    test('handles unicode passwords', () {
      final hash = hashPassword('pässwörd🔐', iterations: 1);
      expect(verifyPassword('pässwörd🔐', hash), isTrue);
      expect(verifyPassword('passwörd🔐', hash), isFalse);
    });

    test('rejects non-positive iterations and empty salt', () {
      expect(() => hashPassword('secret', iterations: 0), throwsArgumentError);
      expect(() => hashPassword('secret', iterations: -5), throwsArgumentError);
      expect(() => hashPassword('secret', salt: const []), throwsArgumentError);
    });

    test('async helpers hash and verify on a worker isolate', () async {
      final hash = await hashPasswordAsync('secret', iterations: 100);
      expect(await verifyPasswordAsync('secret', hash), isTrue);
      expect(await verifyPasswordAsync('wrong', hash), isFalse);
    });
  });

  group('verifyPassword', () {
    test('accepts the correct password and rejects others', () {
      final hash = hashPassword('correct horse', iterations: 1);
      expect(verifyPassword('correct horse', hash), isTrue);
      expect(verifyPassword('correct horse ', hash), isFalse);
      expect(verifyPassword('', hash), isFalse);
    });

    test('accepts legacy unsalted SHA-256 hashes', () {
      final legacy = sha256.convert(utf8.encode('hello')).toString();
      expect(verifyPassword('hello', legacy), isTrue);
      expect(verifyPassword('world', legacy), isFalse);
    });

    test('rejects malformed stored values without throwing', () {
      for (final stored in [
        '',
        'not-a-hash',
        r'pbkdf2$sha256$zero$c2FsdA==$a2V5',
        r'pbkdf2$sha256$1$$',
      ]) {
        expect(verifyPassword('secret', stored), isFalse, reason: stored);
      }
    });
  });

  group('needsRehash', () {
    test('is false for a current hash', () {
      expect(needsRehash(hashPassword('secret')), isFalse);
    });

    test('is true for a lower iteration count', () {
      expect(needsRehash(hashPassword('secret', iterations: 1)), isTrue);
    });

    test('is true for legacy and malformed values', () {
      final legacy = sha256.convert(utf8.encode('hello')).toString();
      expect(needsRehash(legacy), isTrue);
      expect(needsRehash('garbage'), isTrue);
    });
  });
}
