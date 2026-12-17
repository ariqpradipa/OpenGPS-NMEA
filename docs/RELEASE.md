# Release & CI/CD Guide

OpenGPS-NMEA uses two GitHub Actions workflows backed by a shared composite
action ([`.github/actions/setup-flutter/action.yml`](../.github/actions/setup-flutter/action.yml)):

| Workflow | File | Trigger | What it does |
|---|---|---|---|
| **CI** | [`.github/workflows/ci.yml`](../.github/workflows/ci.yml) | Push to `main`, PRs | Format check, `flutter analyze --fatal-infos --fatal-warnings`, tests + coverage report, unsigned Android release APK (exercises R8/ProGuard), unsigned iOS release build |
| **Release** | [`.github/workflows/release.yml`](../.github/workflows/release.yml) | Tag `v*.*.*` or manual `workflow_dispatch` | Quality gate → Android universal APK + per-ABI APKs + Play Store AAB + iOS IPA + SHA-256 checksums + obfuscation symbols → GitHub Release (and optional TestFlight upload) |

---

## Cutting a release

### Option 1: Tag push (recommended)

1. Update `version:` in `pubspec.yaml` and add a matching `## X.Y.Z` section to `CHANGELOG.md`.
2. Commit to `main`, tag, and push:

```bash
git tag v1.1.0
git push origin v1.1.0
```

Tags containing a hyphen (e.g. `v1.1.0-rc.1`) are automatically marked as GitHub **Pre-releases**.

### Option 2: Manual workflow dispatch

Open **Actions → Release → Run workflow** in GitHub to optionally override:

- `version` (defaults to `pubspec.yaml`)
- `build_number` (defaults to GitHub `run_number`)
- `ios_export_method` (`release-testing`, `app-store-connect`, `debugging`, or `enterprise`)
- `upload_testflight` (`true`/`false`)
- `create_github_release` (`true`/`false`)

---

## Artifacts produced per release

Published to the **GitHub Release**:

- `OpenGPS-NMEA-<version>-android-universal.apk` (single APK for direct sideloading)
- `OpenGPS-NMEA-<version>-android-arm64-v8a.apk`
- `OpenGPS-NMEA-<version>-android-armeabi-v7a.apk`
- `OpenGPS-NMEA-<version>-android-x86_64.apk`
- `OpenGPS-NMEA-<version>-android.aab` (Google Play App Bundle)
- `OpenGPS-NMEA-<version>-ios.ipa` (signed IPA, or `-ios-unsigned.ipa` if Apple secrets are not configured)
- `SHA256SUMS.txt` (SHA-256 checksums for every release asset)

Stored on the **Workflow Run** (retained 90 days, kept out of public release downloads):

- `symbols-android` (`apk-universal`, `apk-split`, and `aab` Dart obfuscation symbol maps)
- `symbols-ios` (iOS Dart obfuscation symbol maps)

> [!NOTE]
> If signing secrets are not configured yet, the workflow still succeeds and clearly suffixes artifacts with `-unsigned` so you can validate the pipeline end-to-end before adding production certificates.

---

## Configuring signing secrets

Add these under **Settings → Secrets and variables → Actions**.

### Android signing (Repository Secrets & Variables)

Generate an upload keystore once (keep the `.jks` file in a password manager, **never** commit it):

```bash
keytool -genkey -v \
  -keystore release-keystore.jks \
  -keyalg RSA -keysize 2048 -validity 10000 \
  -alias upload
base64 -i release-keystore.jks | pbcopy   # macOS (Linux: base64 -w 0 release-keystore.jks)
```

| Type | Name | Description |
|---|---|---|
| Secret | `ANDROID_KEYSTORE_BASE64` | Base64-encoded `.jks` / `.keystore` file |
| Secret | `ANDROID_KEYSTORE_PASSWORD` | Keystore password (`storePassword`) |
| Secret | `ANDROID_KEY_ALIAS` | Key alias (`keyAlias`, e.g. `upload`) |
| Secret | `ANDROID_KEY_PASSWORD` | Key password (`keyPassword`) |
| Variable *(optional)* | `ANDROID_APPLICATION_ID` | Production Android application ID (defaults to `com.example.opengps_nmea`) |

For local signed builds, copy `android/key.properties.example` to `android/key.properties` (git-ignored) and fill in the same values.

### iOS signing (Repository Secrets & Variables)

Export your Apple Distribution certificate as `.p12` from Keychain Access and download the matching provisioning profile (`.mobileprovision`) from the Apple Developer portal:

```bash
base64 -i distribution.p12 | pbcopy
base64 -i OpenGPS_NMEA.mobileprovision | pbcopy
```

| Type | Name | Description |
|---|---|---|
| Secret | `IOS_DIST_CERT_BASE64` | Base64-encoded Apple Distribution `.p12` certificate |
| Secret | `IOS_DIST_CERT_PASSWORD` | Password protecting the `.p12` file |
| Secret | `IOS_PROVISION_PROFILE_BASE64` | Base64-encoded `.mobileprovision` matching your export method & bundle ID |
| Secret | `IOS_TEAM_ID` | 10-character Apple Developer Team ID |
| Variable *(optional)* | `IOS_BUNDLE_ID` | Override bundle identifier (auto-detected from the provisioning profile when non-wildcard) |
| Variable *(optional)* | `IOS_EXPORT_METHOD` | Default export method on tag pushes (`release-testing`, `app-store-connect`, `debugging`, `enterprise`) |

### Optional: TestFlight / App Store Connect upload

Create an App Store Connect API Key (`.p8`, **App Manager** role) under **App Store Connect → Users and Access → Integrations → App Store Connect API**:

| Type | Name | Description |
|---|---|---|
| Secret | `APP_STORE_CONNECT_API_KEY_ID` | Key ID (10 characters) |
| Secret | `APP_STORE_CONNECT_ISSUER_ID` | Issuer UUID |
| Secret | `APP_STORE_CONNECT_API_KEY_BASE64` | Base64-encoded `AuthKey_<ID>.p8` file |
| Variable *(optional)* | `IOS_UPLOAD_TESTFLIGHT` | Set to `true` (with `IOS_EXPORT_METHOD=app-store-connect`) to upload tag releases automatically |
