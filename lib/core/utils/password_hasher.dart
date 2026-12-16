import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// Password hashing for the optional settings lock.
///
/// Stored format:
///
/// ```
/// pbkdf2$sha256$<iterations>$<salt base64>$<derived key base64>
/// ```
///
/// The salt is random per password and the key is derived with PBKDF2-HMAC-
/// SHA-256, so identical passwords do not produce identical hashes and an
/// offline attacker cannot amortise work across accounts. The iteration count
/// is part of the stored value, which allows raising it later without
/// invalidating existing hashes (they are upgraded on the next successful
/// unlock, see [needsRehash]).
///
/// This protects a casual local lock. It does not make the transmitted
/// position stream private, and anyone who can modify the app's storage can
/// remove the lock.
const String passwordHashPrefix = 'pbkdf2\$sha256';

/// PBKDF2 iteration count used for new hashes.
///
/// Deliberately far above a single hash while keeping unlock responsive on a
/// phone. Raise it when devices get faster; [needsRehash] handles migration.
const int passwordHashIterations = 120000;

/// Upper bound on stored iteration counts accepted during verification so a
/// corrupted hash cannot hang the app.
const int _maxAcceptedIterations = 5000000;

const int _saltLength = 16;
const int _keyLength = 32;

/// Derives a salted PBKDF2 hash for [password].
///
/// Throws [ArgumentError] when [iterations] is less than 1.
String hashPassword(
  String password, {
  int iterations = passwordHashIterations,
  List<int>? salt,
}) {
  if (iterations < 1) {
    throw ArgumentError.value(iterations, 'iterations', 'must be at least 1');
  }
  final effectiveSalt = salt ?? _randomSalt();
  if (effectiveSalt.isEmpty) {
    throw ArgumentError.value(salt, 'salt', 'must not be empty');
  }
  final key = _pbkdf2(
    utf8.encode(password),
    effectiveSalt,
    iterations,
    _keyLength,
  );

  return '$passwordHashPrefix\$$iterations'
      '\$${base64Encode(effectiveSalt)}'
      '\$${base64Encode(key)}';
}

/// Offloads [hashPassword] onto a worker isolate so UI frames are not blocked
/// during 120k PBKDF2 iterations.
Future<String> hashPasswordAsync(
  String password, {
  int iterations = passwordHashIterations,
  List<int>? salt,
}) {
  return Isolate.run(
    () => hashPassword(password, iterations: iterations, salt: salt),
  );
}

/// Verifies [plain] against a stored hash.
///
/// Also accepts the legacy unsalted hex SHA-256 values written by earlier
/// versions; those should be replaced with [hashPassword] after a successful
/// verification (see [needsRehash]).
bool verifyPassword(String plain, String stored) {
  final parsed = _ParsedHash.tryParse(stored);
  if (parsed == null) return _verifyLegacy(plain, stored);

  final derived = _pbkdf2(
    utf8.encode(plain),
    parsed.salt,
    parsed.iterations,
    parsed.key.length,
  );
  return _constantTimeEquals(derived, parsed.key);
}

/// Offloads [verifyPassword] onto a worker isolate to keep the UI responsive.
Future<bool> verifyPasswordAsync(String plain, String stored) {
  return Isolate.run(() => verifyPassword(plain, stored));
}

/// Whether [stored] uses an outdated scheme or a lower iteration count.
bool needsRehash(String stored) {
  final parsed = _ParsedHash.tryParse(stored);
  return parsed == null || parsed.iterations < passwordHashIterations;
}

// ── Internals ───────────────────────────────────────────────────────────────

List<int> _randomSalt() {
  final random = Random.secure();
  return List<int>.generate(_saltLength, (_) => random.nextInt(256));
}

/// PBKDF2 with HMAC-SHA-256 (RFC 8018).
List<int> _pbkdf2(
  List<int> password,
  List<int> salt,
  int iterations,
  int keyLength,
) {
  final hmac = Hmac(sha256, password);
  final blockCount = (keyLength / 32).ceil();
  final output = <int>[];

  for (var block = 1; block <= blockCount; block++) {
    final blockIndex = <int>[
      (block >> 24) & 0xff,
      (block >> 16) & 0xff,
      (block >> 8) & 0xff,
      block & 0xff,
    ];

    var u = hmac.convert([...salt, ...blockIndex]).bytes;
    final accumulated = List<int>.from(u);

    for (var i = 1; i < iterations; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < accumulated.length; j++) {
        accumulated[j] ^= u[j];
      }
    }
    output.addAll(accumulated);
  }

  return output.sublist(0, keyLength);
}

bool _verifyLegacy(String plain, String stored) {
  final digest = sha256.convert(utf8.encode(plain)).toString();
  return _constantTimeEquals(utf8.encode(digest), utf8.encode(stored));
}

bool _constantTimeEquals(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var difference = 0;
  for (var i = 0; i < a.length; i++) {
    difference |= a[i] ^ b[i];
  }
  return difference == 0;
}

class _ParsedHash {
  const _ParsedHash({
    required this.iterations,
    required this.salt,
    required this.key,
  });

  final int iterations;
  final List<int> salt;
  final List<int> key;

  static _ParsedHash? tryParse(String stored) {
    final parts = stored.split(r'$');
    if (parts.length != 5 || parts[0] != 'pbkdf2' || parts[1] != 'sha256') {
      return null;
    }
    final iterations = int.tryParse(parts[2]);
    if (iterations == null ||
        iterations < 1 ||
        iterations > _maxAcceptedIterations) {
      return null;
    }

    try {
      final salt = base64Decode(parts[3]);
      final key = base64Decode(parts[4]);
      if (salt.isEmpty || key.isEmpty) return null;
      return _ParsedHash(iterations: iterations, salt: salt, key: key);
    } on FormatException {
      return null;
    }
  }
}
