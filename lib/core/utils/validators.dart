import 'dart:io';

final RegExp _hostnamePattern = RegExp(
  r'^(?=.{1,253}$)(?:[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)*'
  r'[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?$',
);

/// Returns `null` when [value] is a valid IPv4/IPv6 address, otherwise an
/// error message suitable for display in a [TextFormField].
String? validateIpAddress(String? value) {
  if (value == null || value.trim().isEmpty) {
    return 'IP address cannot be empty';
  }
  try {
    InternetAddress(value.trim());
    return null;
  } on ArgumentError {
    return '"$value" is not a valid IP address';
  }
}

/// Returns `null` when [value] is a valid IPv4 address.
///
/// Used for IPv4-only transports such as UDP broadcast.
String? validateIpv4Address(String? value) {
  if (value == null || value.trim().isEmpty) {
    return 'IPv4 address cannot be empty';
  }
  try {
    final addr = InternetAddress(value.trim());
    if (addr.type != InternetAddressType.IPv4) {
      return '"$value" must be an IPv4 address';
    }
    return null;
  } on ArgumentError {
    return '"$value" is not a valid IPv4 address';
  }
}

/// Returns `null` when [value] is a valid IPv4/IPv6 address or DNS hostname.
String? validateHostOrIp(String? value, {bool allowEmpty = false}) {
  final trimmed = value?.trim() ?? '';
  if (trimmed.isEmpty) {
    return allowEmpty ? null : 'Host cannot be empty';
  }
  if (validateIpAddress(trimmed) == null) return null;
  if (_hostnamePattern.hasMatch(trimmed)) return null;
  return '"$value" is not a valid host or IP address';
}

/// Returns `null` when [value] is a valid port number (1–65535), otherwise
/// an error message suitable for display in a [TextFormField].
String? validatePort(String? value) {
  if (value == null || value.trim().isEmpty) {
    return 'Port cannot be empty';
  }
  final n = int.tryParse(value.trim());
  if (n == null || n < 1 || n > 65535) {
    return 'Port must be a number between 1 and 65535';
  }
  return null;
}

/// Returns `null` when [value] is a valid IPv4 multicast address
/// (224.0.0.0 – 239.255.255.255), otherwise an error message.
String? validateMulticastAddress(String? value) {
  if (value == null || value.trim().isEmpty) {
    return 'Multicast address cannot be empty';
  }
  try {
    final addr = InternetAddress(value.trim());
    if (addr.type != InternetAddressType.IPv4 || !addr.isMulticast) {
      return '"$value" is not an IPv4 multicast address (224.x.x.x – 239.x.x.x)';
    }
    return null;
  } on ArgumentError {
    return '"$value" is not a valid IP address';
  }
}

/// Returns `null` when [value] is a valid WebSocket URL (`ws://` or `wss://`
/// with a non-empty host and valid port), otherwise an error message.
String? validateWebSocketUrl(String? value) {
  if (value == null || value.trim().isEmpty) return null; // optional field
  final v = value.trim();
  if (RegExp(r'\s').hasMatch(v)) {
    return '"$v" must not contain whitespace';
  }
  final Uri uri;
  try {
    uri = Uri.parse(v);
  } catch (_) {
    return '"$v" is not a valid URL';
  }
  final scheme = uri.scheme.toLowerCase();
  if (scheme != 'ws' && scheme != 'wss') {
    return 'URL must start with ws:// or wss://';
  }
  if (!uri.hasAuthority || uri.host.isEmpty) {
    return 'URL must include a host';
  }
  if (uri.hasPort && (uri.port < 1 || uri.port > 65535)) {
    return 'URL port must be between 1 and 65535';
  }
  return null;
}

/// Returns `null` when [value] is a valid TAIP device ID.
///
/// TAIP reserves four alphanumeric characters for the vehicle ID; shorter
/// values are padded by the encoder, longer ones cannot be represented.
String? validateTaipDeviceId(String? value) {
  final id = value?.trim() ?? '';
  if (id.isEmpty) {
    return 'Device ID cannot be empty';
  }
  if (id.length > 4) {
    return 'Device ID must be 4 characters or fewer';
  }
  if (!RegExp(r'^[A-Za-z0-9]+$').hasMatch(id)) {
    return 'Use letters and digits only';
  }
  return null;
}

/// Returns `null` when [value] is a valid finite static threshold (>= 0).
String? validateStaticThreshold(String? value) {
  if (value == null || value.trim().isEmpty) {
    return 'Threshold cannot be empty';
  }
  final n = double.tryParse(value.trim());
  if (n == null || !n.isFinite || n < 0) {
    return 'Threshold must be a finite non-negative number';
  }
  return null;
}
