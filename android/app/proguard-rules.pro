# Flutter wrapper & native plugin keep rules for R8/ProGuard release builds.
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Keep MainActivity MethodChannel entry point.
-keep class com.example.opengps_nmea.MainActivity { *; }
