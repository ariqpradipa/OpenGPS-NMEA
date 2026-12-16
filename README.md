# OpenGPS-NMEA

Turn an iOS or Android device into a wireless GPS source. OpenGPS-NMEA reads
the platform location and broadcasts **NMEA 0183** or **TAIP** sentences to
navigation software on the local network.

[![Flutter](https://img.shields.io/badge/Flutter-3.44-blue?logo=flutter)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.12-blue?logo=dart)](https://dart.dev)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)

## What it does

| Area | Supported |
|------|-----------|
| Protocols | NMEA 0183, TAIP (Trimble ASCII Interface Protocol) |
| Transports | TCP server, TCP client, UDP unicast, UDP multicast, UDP broadcast, TAIP-over-UDP, WebSocket |
| NMEA sentences | GGA, GLL, GSA, HDG, HDM, HDT, RMC, VTG, ZDA, PASHR, GPTXT — each individually togglable |
| TAIP messages | PV, AL |
| Settings | Update rate, accuracy, static-position filter, update bundling, speed units, DMS/decimal minutes, high-contrast themes, optional settings lock |
| Background | Location updates continue while the screen is off or the app is backgrounded, using a foreground service on Android and background location on iOS |

### Deliberately not supported (yet)

- **Bluetooth LE.** There is no peripheral implementation in this build. The
  option is disabled in Settings rather than shown as available.
- **Operation after force-quit.** No app can keep running once the user force-quits
  it. The app continues in the background and after the screen locks, not after
  a force-quit or a reboot.
- **Cellular IP display.** Only the Wi-Fi/hotspot address is reported.
- **Web and desktop.** Platform folders exist from the Flutter template, but
  the transports use `dart:io` and the UI is designed for phones; treat those
  targets as unsupported.

## Protocols

### NMEA 0183

Every sentence is individually framed (`$…*hh\r\n`). When "bundle into one
transmission" is enabled the frames are concatenated into a single write, but
each sentence keeps its own terminator so receivers can still split them.

Timestamps are always UTC. Unknown values (speed, course, altitude) are emitted
as empty fields rather than as zero, because zero is a meaningful measurement.

Some fields cannot be read from phone location APIs. They are **simulated**, and
listed with the exact constants in [`docs/PROTOCOLS.md`](docs/PROTOCOLS.md):

- GGA: fix quality, satellite count, HDOP, geoid separation, DGPS age/station
- GSA: satellite IDs and DOP values
- PASHR: roll, pitch, heave and accuracy constants

Nothing is emitted that the observation cannot support: GGA/GLL/RMC/VTG and GSA
require a valid fix, PASHR requires a course, and GPTXT requires usable text.
GPS course over ground is used for the HDG/HDM/HDT heading fields; magnetic
variation and deviation are left empty rather than invented.

[`docs/PROTOCOLS.md`](docs/PROTOCOLS.md) has the full sentence matrix and
reference frames for both protocols.

### TAIP

Implemented against the Trimble reference dialect:

```
>R<payload>;ID=<4 alphanumerics>;*<checksum><
```

The checksum is the XOR of every byte from `>` through `*`. PV carries 5-digit
time-of-day seconds, signed decimal-degree coordinates, speed in mph, whole
degrees of course, and source/age digits. AL carries time, altitude, vertical
velocity, source and age. See `lib/domain/protocols/taip/taip_builder.dart` and
its tests, which include the reference frame published by Trimble.

## Connection modes

| Mode | Direction | Typical use |
|------|-----------|-------------|
| Socket | TCP server, many clients | OpenCPN, Aqua Map, iNavX, QtVlm |
| TCP Client | Push to one remote host | Relay or tracking server |
| UDP Unicast | One remote host | Low-latency single receiver |
| UDP Multicast | Group address | Several receivers on one network |
| UDP Broadcast | Subnet broadcast | Legacy receivers that listen on `.255` |
| TAIP UDP | One remote host | Fleet/telemetry receivers |
| WebSocket | Remote endpoint | Web dashboards |

UDP broadcast assumes a `/24` network unless the address already ends in `.255`
or is `255.255.255.255`. Dart does not expose the interface netmask, so a
different prefix must be entered explicitly.

Multicast and broadcast on iOS require Apple's multicast networking
entitlement; without it the operating system blocks that traffic.

## Background behaviour

When "Keep updating in background" is enabled and transmission is active:

- **Android** runs a location foreground service (`foregroundServiceType="location"`)
  with an ongoing notification and adapts the GPS interval to the configured
  update frequency. On Android 13+ the app requests notification permission so
  the foreground notification stays visible.
- **iOS** enables background location updates and shows the system location
  indicator. iOS requires the "Always" permission; the app asks for the
  upgrade when transmission runs with background updates enabled.

Battery use is significantly higher with continuous high-accuracy updates.
Lower the update rate or accuracy preset if the device must last.

## Settings lock

The optional lock protects the settings and connection-profile screens, not the
position feed. It is enforced by the router over nested routes, so it applies
to every protected route and keeps back navigation intact; unlocking opens a
session that is cleared as soon as the app is paused. Passwords are stored as
salted PBKDF2-HMAC-SHA-256 hashes (120,000 iterations), derived on a worker
isolate so unlock stays responsive, and hashes written by older versions are
upgraded on the next successful unlock.

Anyone who can modify the app's storage can remove the lock, and the lock does
nothing to authenticate the network transports. Treat it as a convenience for a
device you hand to someone else, not as protection for the position stream.

## Architecture

```
lib/
├── core/                    # presets, errors, formatting, validation
├── data/
│   ├── mappers/             # platform Position -> domain GpsPosition
│   ├── providers/           # Riverpod notifiers
│   ├── repositories/        # settings document (single JSON blob)
│   └── services/            # geolocator wrapper
├── domain/
│   ├── models/              # freezed models
│   ├── protocols/           # NMEA and TAIP encoders
│   ├── services/            # rate/static-position filter
│   └── transmission/        # transport implementations
└── ui/                      # screens, router, themes
```

Key behaviours:

- **User intent wins.** Turning transmission off cancels pending restarts,
  in-flight starts and reconnects; no frame is sent after OFF.
- **Status is reported, not assumed.** Transports return `accepted`,
  `noRecipients`, `notReady` or `failed`; nothing claims end-to-end delivery
  over UDP or WebSocket.
- **Settings are one atomic document** with tolerant decoding and clamping, so
  corrupted storage cannot select an impossible transport or port.

State management is Riverpod; navigation is go_router; models are generated
with freezed.

## Getting started

Requirements: Flutter 3.44 (Dart 3.12); iOS 13+ with Xcode 15+; Android 7.0
(API 24) or newer.

```bash
git clone https://github.com/ariqpradipa/OpenGPS-NMEA.git
cd OpenGPS-NMEA
flutter pub get
flutter run
```

Release builds:

```bash
flutter build apk --release
flutter build ios --release
```

Before publishing, configure your own application/bundle ID and signing
credentials (see [`docs/RELEASE.md`](docs/RELEASE.md) for local and GitHub
Actions release signing).

## Testing

```bash
flutter analyze
flutter test
dart format --output=none --set-exit-if-changed lib test integration_test
```

The unit suite covers the protocol encoders against reference vectors, the
observation mapper, the rate limiter, the transmission lifecycle
(including stop-vs-restart and stop-during-start), settings migration, the
router lock and the UI screens. CI runs format, analyze, the tests and both
platform builds on every pull request.

The integration tests need a device or emulator because they exercise the real
location plugin and sockets:

```bash
flutter test integration_test -d <device-id>
```

## Privacy and safety

The app broadcasts your position to anyone who can reach the configured port.
Use it on networks you trust, or put it behind a VPN. There is no
authentication in TCP/UDP legacy modes; WebSocket supports `wss://` if the
remote end does too.

This is not a certified navigation source. It reports a phone's location,
which is fused and not raw GNSS, and some NMEA quality fields are simulated as
described above. Do not rely on it as the sole position source for
safety-critical navigation.

## Project documents

- [`docs/PROTOCOLS.md`](docs/PROTOCOLS.md) — sentence matrix, TAIP field layout,
  reference frames, known protocol limitations.
- [`docs/RELEASE.md`](docs/RELEASE.md) — GitHub Actions CI/CD pipelines, signing
  secrets setup, and release process for Android (APK/AAB) and iOS (IPA).
- [`CHANGELOG.md`](CHANGELOG.md) — what changed, including breaking wire-format
  changes and how existing installations migrate.

## License

GNU General Public License v3.0 — see [LICENSE](LICENSE).
