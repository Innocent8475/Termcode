plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.termcode"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    // The bundled proot binaries (jniLibs) must be extracted to the native
    // library folder at install time — the app executes them from there, and
    // Android 10+ only allows exec of APK-shipped native libs. They are also
    // pre-stripped ELF files, so stripping must be skipped.
    packaging {
        jniLibs {
            useLegacyPackaging = true
            keepDebugSymbols += "**/libproot.so"
            keepDebugSymbols += "**/libproot_loader.so"
            keepDebugSymbols += "**/libproot_loader32.so"
            keepDebugSymbols += "**/libtalloc.so"
            keepDebugSymbols += "**/libandroid-shmem.so"
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.termcode"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        // Exec-from-app-data: since Android 10, SELinux blocks execve() of
        // files in the app's data directory for apps targeting API 29+ (W^X).
        // The downloaded Ubuntu rootfs must run from /data/data, so the app
        // targets API 28 — the same proven approach Termux uses. This only
        // affects install-time platform rules; compileSdk stays current.
        targetSdk = 28
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }

    lint {
        // targetSdk = 28 is deliberate (see the comment in defaultConfig):
        // the Ubuntu rootfs binaries must be exec'ed from /data/data, which
        // Android 10+ SELinux blocks for apps targeting API 29+. The app is
        // distributed as a direct APK / F-Droid build, not through Google
        // Play, so the Play Store targetSdk rule does not apply — Termux
        // ships the exact same way on F-Droid with targetSdk 28. Without
        // this, `lintVitalRelease` fails the release build with
        // ExpiredTargetSdkVersion.
        disable += "ExpiredTargetSdkVersion"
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
