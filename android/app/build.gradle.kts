import java.util.Properties
import java.io.File

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Keep local development usable before Firebase has been configured.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

// Production uses android/key.properties; an explicit override supports CI/QA.
// The properties file and keystore are local files, never committed.
val releasePropertiesFile = rootProject.file(
    providers.gradleProperty("ecospotSigningProperties")
        .orElse(providers.environmentVariable("ECOSPOT_SIGNING_PROPERTIES"))
        .getOrElse("key.properties")
)
val releaseProperties = Properties().apply {
    if (releasePropertiesFile.isFile) {
        releasePropertiesFile.inputStream().use { load(it) }
    }
}
val releaseKeys = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
val releaseStore = releaseProperties.getProperty("storeFile")?.takeIf { it.isNotBlank() }?.let {
    val candidate = File(it)
    if (candidate.isAbsolute) candidate else releasePropertiesFile.parentFile.resolve(it)
}
val releaseConfigured = releaseKeys.all { !releaseProperties.getProperty(it).isNullOrBlank() }
    && releaseStore?.isFile == true
    && releaseProperties.getProperty("keyAlias") != "androiddebugkey"
val releaseRequested = gradle.startParameter.taskNames.any { it.contains("release", ignoreCase = true) }
if (releaseRequested && !releaseConfigured) {
    throw GradleException(
        "Signing release EcoSpot belum siap. Buat keystore dan android/key.properties " +
        "sesuai docs/PHASE12_RELEASE.md. Release tidak memakai debug signing."
    )
}

android {
    namespace = "com.ecospot.ecospot"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Keep the ID registered with Firebase and Google OAuth.
        applicationId = "com.ecospot.ecospot"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (releaseConfigured) {
                storeFile = releaseStore
                storePassword = releaseProperties.getProperty("storePassword")
                keyAlias = releaseProperties.getProperty("keyAlias")
                keyPassword = releaseProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
