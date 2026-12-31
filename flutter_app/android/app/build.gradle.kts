import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The store signing key is the owner's and stays outside git: android/key.properties,
// or the file that TYREIT_KEY_PROPERTIES names. How to make it: ../../SETUP.md.
val keyFile = System.getenv("TYREIT_KEY_PROPERTIES")?.let { File(it) } ?: rootProject.file("key.properties")
val key = Properties().apply { if (keyFile.isFile) keyFile.inputStream().use { load(it) } }

android {
    namespace = "com.tyreit.partner"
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
        applicationId = "com.tyreit.partner"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (keyFile.isFile) {
            create("release") {
                // A relative storeFile is read from beside the properties file.
                storeFile = keyFile.absoluteFile.parentFile.resolve(key.getProperty("storeFile"))
                storePassword = key.getProperty("storePassword")
                keyAlias = key.getProperty("keyAlias")
                keyPassword = key.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Without the key the APK is signed for trying out only, never for a store.
            signingConfig = signingConfigs.getByName(if (keyFile.isFile) "release" else "debug")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    implementation("com.google.firebase:firebase-messaging:26.0.3")
    implementation("com.google.firebase:firebase-crashlytics:21.1.1")
    // Barcode scanner and text reading. Their models come through Play services, so the APK stays small.
    implementation("com.google.android.gms:play-services-code-scanner:16.1.0")
    implementation("com.google.android.gms:play-services-mlkit-text-recognition:19.0.1")
}

// The owner's Firebase file stays outside git. Without it the app builds and runs,
// but nothing can ring a closed app and no crash is reported: ../../SETUP.md.
if (file("google-services.json").isFile) {
    apply(plugin = "com.google.gms.google-services")
    apply(plugin = "com.google.firebase.crashlytics")
}

// A store bundle must carry the real key: without it, stop before any work is done.
if (!keyFile.isFile) {
    gradle.taskGraph.whenReady {
        if (allTasks.any { it.project == project && it.name == "bundleRelease" }) {
            throw GradleException("No signing key. Follow SETUP.md, or build an APK to try the app.")
        }
    }
}
