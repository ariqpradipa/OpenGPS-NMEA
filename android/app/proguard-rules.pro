# App-specific R8/ProGuard keep rules.
#
# Flutter's Gradle plugin automatically enables R8 code and resource shrinking
# for release builds and loads `proguard-android-optimize.txt`, Flutter's own
# `flutter_proguard_rules.pro`, and this file.
#
# Do NOT blanket-keep `io.flutter.**`: doing so forces R8 to retain optional
# Play Core deferred-component adapters (`FlutterPlayStoreSplitApplication`,
# `PlayStoreDeferredComponentManager`) whose `com.google.android.play.core.*`
# classes are not bundled by this app, breaking `:app:minifyReleaseWithR8`.

# Keep MainActivity and its MethodChannel entry point.
-keep class com.example.opengps_nmea.MainActivity { *; }
