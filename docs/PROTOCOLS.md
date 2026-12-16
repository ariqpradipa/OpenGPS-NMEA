# Protocol reference

What OpenGPS-NMEA puts on the wire, and which parts of it are measured versus
simulated.

Every example below is pinned by
[`test/domain/protocols/documentation_vectors_test.dart`](../test/domain/protocols/documentation_vectors_test.dart).
If you change an encoder, that test fails: update the test, this document and
the reference vector together rather than adjusting one of them alone.

- [NMEA 0183](#nmea-0183)
- [TAIP](#taip)
- [Known limitations](#known-limitations)

## NMEA 0183

### Framing and formatting

- Every sentence is `$<body>*<hh>\r\n`, where `<hh>` is the XOR of the UTF-8
  bytes of `<body>`.
- Sentences are at most 82 characters including `$`, the checksum and CRLF.
- When "Bundle into 1 Transmission" is enabled, frames are concatenated into one
  write **with a terminator after every sentence**, so a receiver can still
  split them. The transport does not re-bundle.
- Coordinates use the standard `ddmm.mmmm` / `dddmm.mmmm` form (four decimal
  minutes) and carry rounding into the next degree. Out-of-range or non-finite
  coordinates are rejected before they reach an encoder.
- Time and date are UTC, regardless of the device timezone. RMC's date and ZDA
  are derived from the same instant as the time field.
- A heading of `360.0` is normalised to `000.0`.
- Unknown scalars are **empty fields**, never `0`: while a phone is stationary,
  a missing speed is unknown, not zero.

### Sentence matrix

Reference observation: 48.43262°N, 017.00450°E, 159.4 m, 6.7056 m/s,
course 84.4°, 2024-06-15T11:59:22Z, valid fix.

| Sentence | Emitted when | Fields that are simulated |
|---|---|---|
| `$GPGGA` | fix | fix quality `1`, satellites `8`, HDOP `0.9`, geoid separation `46.9 M`, DGPS age `0`, station `2` |
| `$GPGLL` | fix | — |
| `$GPGSA` | fix | satellite IDs `03…14`, PDOP/HDOP/VDOP `1.23/4.56/7.89`, fix type `3` |
| `$HCHDG` | course known | deviation/variation left empty (phone has no compass or declination) |
| `$GPHDM` | course known | — (course over ground, see note) |
| `$GPHDT` | course known | — (course over ground, see note) |
| `$GPRMC` | fix | — (magnetic variation left empty) |
| `$GPVTG` | fix | — (magnetic track left empty) |
| `$GPZDA` | always | — |
| `$PASHR` | course known | roll, pitch, heave and accuracy constants |
| `$GPTXT` | text configured | — (text is sanitised) |

"Fix" means `GpsPosition.hasFix`, i.e. a usable observation: finite, in-range
coordinates with horizontal accuracy at or below 500 m, or when the platform
does not report an accuracy. GSA is never sent without a fix because it
describes a solution.

**Heading note.** `HDG`/`HDM`/`HDT` report GNSS course over ground, not compass
or vehicle orientation. They are emitted because many receivers expect a
heading message, but they are not a substitute for a magnetometer.

### Examples

```
$GPGGA,115922.000,4825.9572,N,01700.2700,E,1,8,0.9,159.4,M,46.9,M,0,2*60
$GPGLL,4825.9572,N,01700.2700,E,115922.000,A,A*54
$GPGSA,A,3,03,04,05,06,07,08,09,10,11,12,13,14,1.23,4.56,7.89,1*19
$HCHDG,84.4,,,,*7A
$GPHDM,84.4,M*0D
$GPHDT,84.4,T*0D
$GPRMC,115922.000,A,4825.9572,N,01700.2700,E,13.03,84.4,150624,,,A*5E
$GPVTG,84.4,T,,M,13.03,N,24.14,K,A*37
$GPZDA,115922,15,06,2024,00,00*42
$PASHR,115922.000,84.4,M,-0.0,-0.0,0.0,3.14159,3.14159,0.0,0*21
$GPTXT,01,01,02,OpenGPS-NMEA*17
```

Unknown speed, course and altitude:

```
$GPRMC,115922.000,A,4825.9572,N,01700.2700,E,,,150624,,,A*67
$GPVTG,,T,,M,,N,,K,A*23
```

GPTXT text is reduced to printable ASCII, with `,` `*` `$` `!` `\` `^` replaced
by spaces, truncated to 60 characters, and then framed. Input that is empty
after sanitising produces no sentence.

## TAIP

Implemented against the Trimble ASCII Interface Protocol as documented in the
Copernicus II and Placer manuals. Frame:

```
>R<payload>;ID=<id>;*<checksum><
```

- **Checksum:** XOR of every character from the opening `>` through the `*`
  delimiter, both inclusive, masked to one byte and written as two upper-case
  hex digits. This differs from NMEA, where the framing characters are not part
  of the XOR.
- **Device ID:** four upper-case alphanumerics. Longer values are truncated,
  shorter ones are right-padded with `0`, and an empty value becomes `0000`, so
  a frame can never carry an invalid identifier.

### PV — position and velocity

Payload: `PV` (2) + time (5) + latitude (8) + longitude (9) + speed (3) +
course (3) + source (1) + age (1) = **32 characters**.

| Field | Encoding |
|---|---|
| Time | seconds since midnight UTC, 5 digits (`00000`–`86399`) |
| Latitude | `±DD.DDDDD` — sign, 2 degree digits, 5 decimals |
| Longitude | `±DDD.DDDDD` — sign, 3 degree digits, 5 decimals |
| Speed | miles per hour, rounded, 3 digits, clamped to `000`–`999` |
| Course | whole degrees from true north, 3 digits, `360` wraps to `000` |
| Source | `1` = 3D fix, `9` = no usable fix |
| Age | `2` = fresh (< 10 s old), `1` = old (>= 10 s old), `0` = not available / no fix |

The operating system does not expose the fix dimension, so any usable fix is
reported as `1` (3D). The age digit follows the Trimble TAIP specification: `2`
for observations newer than 10 seconds, `1` for older fixes, and `0` when there
is no fix.

`>RPV43162+4843262+0170045001508412;ID=D001;*06<`

Without a fix the payload keeps the last coordinates but reports
`source=9, age=0`:

```
>RPV43162+4843262+0170045001508490;ID=D001;*0C<
```

### AL — altitude

Payload: `AL` (2) + time (5) + altitude (5) + vertical velocity (3) +
source (1) + age (1) = **17 characters**.

| Field | Encoding |
|---|---|
| Time | seconds since midnight UTC |
| Altitude | metres, rounded, sign plus 4 digits (`+0159`), clamped to ±9999 |
| Vertical velocity | miles per hour, rounded, sign plus 2 digits (`+02`), clamped to ±99 |
| Source / age | as for PV |

```
>RAL43162+0159+0212;ID=D001;*30<
```

AL is suppressed when altitude or vertical velocity is genuinely unknown: the
message has no way to express "unknown" without inventing a measurement.
Standard iOS (`CLLocation`) and most Android location providers do not report
vertical velocity, so AL is only emitted when a provider supplies it.

**Protocol limitation.** TAIP has no empty field, so a missing horizontal speed
or course is encoded as `000`. The `source` and `age` digits are what tell a
receiver whether the frame is usable.

### Reference vectors used by the tests

| Frame | Purpose |
|---|---|
| `>RPV15714+3739438-1220384601512612;ID=1234;*7F<` | published Trimble example; anchors the checksum domain and fresh fix/age (`12`) |
| `>RPV43162+4843262+0170045001508412;ID=D001;*06<` | PV layout, device ID normalisation |
| `>RAL43162+0159+0212;ID=D001;*30<` | AL layout |
| `>RPV43162+4843262+0170045001508490;ID=D001;*0C<` | no-fix source/age digits (`90`) |

## Known limitations

- **UDP broadcast** assumes a `/24` subnet unless the configured address already
  ends in `.255` or is `255.255.255.255`. Dart does not expose the interface
  netmask, so other prefixes must be entered explicitly.
- **Multicast and broadcast on iOS** require Apple's multicast networking
  entitlement in the signed app; without it the operating system blocks the
  traffic.
- **Delivery is local.** `accepted` means the transport wrote or queued the
  frame. UDP and WebSocket have no acknowledgement, so the app never claims a
  receiver parsed it.
- **The position is fused.** The operating system combines GNSS with network
  and sensor data. There is no satellite-level data, which is why the GGA/GSA
  fields above are simulated.
- **No replay or heartbeat.** Transmission is event driven: if the platform
  stops producing fixes, nothing is sent. A receiver keeps the last position it
  received, so watch the fix age in the app.
