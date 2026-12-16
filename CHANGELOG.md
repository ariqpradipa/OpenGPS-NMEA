# Changelog

All notable changes to this project are documented here.

## Unreleased

This release corrects the wire formats, the transmission lifecycle and the
settings model. It is not drop-in compatible with `1.0.0` output; see
[Breaking changes](#breaking-changes) and [Upgrading](#upgrading).

### Breaking changes

- **NMEA framing.** "Bundle into 1 Transmission" no longer strips sentence
  terminators. Each sentence keeps its own CRLF, so receivers can split a
  bundled write into frames. Previous output was one line containing several
  `$…` bodies.
- **NMEA formatting.** Coordinates use four decimal minutes and carry rounding
  into the next degree; times and dates are UTC; unknown speed/course/altitude
  are empty fields instead of `0`; `$PASHR` replaces `$GPPASHR`; GSA and PASHR
  are no longer emitted without the data they describe.
- **TAIP.** Frames now follow the Trimble dialect: checksum over `>`…`*`,
  5-digit seconds of day, signed decimal-degree coordinates, speed in mph,
  whole-degree course, Trimble source/age digits (`2` = fresh, `1` = old,
  `0` = unavailable), and a 17-character AL payload. Device IDs are normalised
  to four alphanumerics, and "Bundle into 1 Transmission" now applies to TAIP
  as well as NMEA.
- **Bluetooth LE removed.** There was no peripheral implementation; the
  settings, permissions and "advertising" indicator are gone, and Settings now
  shows a disabled note instead of offering a switch that cannot work.
- **"Operate when terminated" removed.** No app can keep running after a
  force-quit.

### Added

- Background updates are actually configured: an Android location foreground
  service with an ongoing notification, and iOS background location with the
  system indicator and an "Always" permission upgrade.
- Fix age and a stale indicator on the main screen, plus a simulated-location
  label.
- `NSLocalNetworkUsageDescription`, so iOS explains why it needs the local
  network.
- A router-level settings lock, with `PBKDF2-HMAC-SHA-256` password hashing
  (salted, 120,000 iterations) and transparent upgrade of old hashes on
  successful unlock.
- Settings are stored as one versioned JSON document with tolerant decoding and
  range clamping; earlier per-key storage is migrated automatically.
- CI/CD workflows (format, analyze, tests, Android APK/AAB and iOS IPA release
  builds), a GNU GPL v3.0 `LICENSE`, this changelog, `docs/PROTOCOLS.md`, and
  `docs/RELEASE.md`.

### Fixed

- Manual stop now cancels pending restarts, in-flight starts and reconnects.
- Status reflects the transport (`accepted`, `noRecipients`, `notReady`,
  `failed`) instead of assuming success, and frames are counted and logged only
  when a transport accepted them.
- `ConcurrentModificationError` when a peer connected or disconnected during a
  TCP broadcast; double client-count decrements; idle-clients evicted during
  5–30 minute update intervals.
- TCP client and WebSocket races: late connects after stop, stale disconnect
  callbacks, and a handshake that was never awaited.
- UDP transmitters no longer report a fabricated client and unicast no longer
  enables broadcast; multicast validates the group and prefers a real interface.
- An unknown connection preset fails closed instead of opening a TCP server.
- Connection profiles save the port the selected transport actually reads, and
  the settings screen exposes the fields each transport uses.
- Text fields commit on blur, so a half-typed address is no longer persisted and
  the transport no longer reconnects for each character.
- A settings-load failure shows an error with a retry action instead of an
  endless spinner; a denied location permission is retried when the app resumes.
- Dependencies updated to their current stable majors (Riverpod 3, go_router 18,
  geolocator 14, freezed 3, share_plus 13, network_info_plus 8).
- UDP multicast now binds and assigns its resolved target address so datagrams
  are actually transmitted; UDP unicast and TAIP UDP bind an IPv6 socket when
  targeting IPv6 endpoints.
- iOS CoreLocation negative sentinels (`course == -1.0`, `horizontalAccuracy < 0`,
  `courseAccuracy < 0`) are no longer promoted into `359.0°` headings or valid
  fixes.
- Nested declarative routing keeps back navigation intact after unlocking,
  prevents `Cancel` crashes on redirected lock screens, keeps the session
  unlocked when setting a password, and reliably relocks both Settings and
  Connection Profiles on app pause.
- PBKDF2 hashing and verification run off the main UI isolate, password
  whitespace is preserved consistently, and removing a lock requires
  confirmation.
- `SocketTransmitter` fans out writes concurrently with per-client flush
  timeouts and a client cap without evicting healthy receive-only navigation
  clients; `TcpClientTransmitter` and `WebSocketTransmitter` close sockets and
  channels on disconnect and fail fast on malformed WebSocket URLs.
- `TransmissionCoordinator` guards `stop()`/`start()`, `_restart()` during
  in-flight startup, `verifyHealth()` during active connects, and `_drain()`
  across generation changes; bundled frames count and log logical sentences.
- `AppSettingsNotifier` merges pre-load edits onto persisted settings instead
  of overwriting storage, serialises writes, repairs corrupted addresses, and
  skips individual malformed connection profiles without discarding valid ones.
- Android foreground service / WakeLock activate only while transmission is
  running, Android 13+ notification permission is requested via a lightweight
  platform channel, `android:allowBackup` is disabled, and unused permissions
  (`CHANGE_WIFI_STATE`, `ACCESS_BACKGROUND_LOCATION`) are removed.
- DMS/DDM coordinate display carries rounding cleanly into minutes/degrees,
  validators reject `NaN`/`Infinity`, hostless `ws://` URLs, and IPv6
  multicast/broadcast addresses, and profile editing no longer crashes when
  switching methods with empty hidden port fields.

### Upgrading

- Settings written by `1.0.0` are migrated on first launch; the old per-key
  entries are removed after the new document is written.
- Password hashes stored by `1.0.0` (unsalted SHA-256) still verify and are
  rehashed with a salt on the next successful unlock.
- If you built tooling against the previous TAIP output, treat it as a new
  protocol version: the frames are not byte-compatible. `docs/PROTOCOLS.md`
  documents the exact layout and includes reference vectors.
- The Bluetooth options disappear from Settings. Any receiver relying on the
  advertised BLE peripheral was never functional in this app.

### Known limitations

- UDP broadcast assumes a `/24` unless a broadcast address is entered
  explicitly.
- Multicast and broadcast on iOS need Apple's multicast entitlement in the
  signed app.
- Simulated NMEA quality fields (satellite count, DOP, geoid separation, DGPS
  age/station, PASHR attitude) are still synthesised; they are documented in
  `docs/PROTOCOLS.md`. Making them explicit opt-in is a pending product
  decision.
- The Android application id is still the template placeholder and release
  builds use the debug signing key; both must be replaced before distribution.
