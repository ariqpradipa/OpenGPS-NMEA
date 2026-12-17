import java.io.File
import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing is loaded from `android/key.properties` (local) or
// environment variables (CI). Neither is committed to git.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

fun signingProp(propKey: String, envKey: String): String? =
    keystoreProperties.getProperty(propKey)?.takeIf { it.isNotBlank() }
        ?: System.getenv(envKey)?.takeIf { it.isNotBlank() }

val releaseStoreFilePath = signingProp("storeFile", "ANDROID_KEYSTORE_PATH")
val releaseStorePassword = signingProp("storePassword", "ANDROID_KEYSTORE_PASSWORD")
val releaseKeyAlias = signingProp("keyAlias", "ANDROID_KEY_ALIAS")
val releaseKeyPassword = signingProp("keyPassword", "ANDROID_KEY_PASSWORD")

val hasReleaseSigning =
    releaseStoreFilePath != null &&
        releaseStorePassword != null &&
        releaseKeyAlias != null &&
        releaseKeyPassword != null

val requireReleaseSigning =
    (project.findProperty("requireReleaseSigning") as String?)?.toBoolean() == true

val releaseStoreFile: File? = releaseStoreFilePath?.let { path ->
    val raw = File(path)
    if (raw.isAbsolute) raw else rootProject.file(path)
}

if (requireReleaseSigning && (!hasReleaseSigning || releaseStoreFile?.exists() != true)) {
    throw GradleException(
        "Release signing is required (-PrequireReleaseSigning=true) but " +
            "android/key.properties or ANDROID_KEYSTORE_* environment variables are missing " +
            "or the keystore file does not exist.",
    )
}

val configuredApplicationId =
    (project.findProperty("applicationId") as String?)?.takeIf { it.isNotBlank() }
        ?: System.getenv("ANDROID_APPLICATION_ID")?.takeIf { it.isNotBlank() }
        ?: "com.example.opengps_nmea"

android {
    namespace = "com.example.opengps_nmea"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = configuredApplicationId
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = releaseStoreFile
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            // R8 code/resource shrinking and ProGuard files
            // (`proguard-android-optimize.txt`, Flutter's `flutter_proguard_rules.pro`,
            // and `android/app/proguard-rules.pro`) are configured automatically by
            // `dev.flutter.flutter-gradle-plugin` (and respect `--no-shrink`).
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                logger.warn(
                    "OpenGPS-NMEA: No release keystore configured; signing release " +
                        "build with the debug keystore. Configure android/key.properties " +
                        "or CI secrets before distributing.",
                )
                signingConfigs.getByName("debug")
            }
        }
    }
}

flutter {
    source = "../.."
}
