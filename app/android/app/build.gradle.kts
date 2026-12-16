import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing key, kept outside the repo in ~/.gonurse (key.properties
// and gonurse-release.jks). Every published update must be signed with it.
val releaseKey = File(System.getProperty("user.home"), ".gonurse/key.properties")
val releaseProps = Properties().apply {
    if (releaseKey.exists()) releaseKey.inputStream().use { load(it) }
}

android {
    namespace = "com.gonurse.gonurse"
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
        applicationId = "com.gonurse.gonurse"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Compress the native code inside the APK: a much smaller download on
    // mobile data, unpacked once when the app is installed.
    packaging {
        jniLibs {
            useLegacyPackaging = true
            // Plugins still ship emulator (x86) code; phones never use it.
            excludes += listOf("lib/x86/**", "lib/x86_64/**")
        }
    }

    signingConfigs {
        create("release") {
            if (releaseKey.exists()) {
                storeFile = File(releaseKey.parentFile, releaseProps.getProperty("storeFile"))
                storePassword = releaseProps.getProperty("storePassword")
                keyAlias = releaseProps.getProperty("keyAlias")
                keyPassword = releaseProps.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Never publish with the debug key: without ~/.gonurse/key.properties
            // a release build stops here.
            if (!releaseKey.exists()) {
                throw GradleException("Missing ${releaseKey.path}: the release signing key")
            }
            signingConfig = signingConfigs.getByName("release")
        }
    }
}

flutter {
    source = "../.."
}
