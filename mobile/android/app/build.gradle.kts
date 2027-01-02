plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Passwords are supplied only in the build process environment, never in source.
val uploadStore = providers.environmentVariable("SMART_GICHUL_UPLOAD_STORE").orNull
val uploadPassword = providers.environmentVariable("SMART_GICHUL_UPLOAD_PASSWORD").orNull
val uploadAlias = providers.environmentVariable("SMART_GICHUL_UPLOAD_ALIAS").orElse("upload").get()
val hasUploadSigning = !uploadStore.isNullOrBlank() && !uploadPassword.isNullOrBlank()

// Debug builds remain usable without store credentials; release builds fail closed.
gradle.taskGraph.whenReady {
    if (allTasks.any { it.project == project && it.name.contains("Release") } && !hasUploadSigning) {
        throw GradleException("Release signing is missing. Use scripts/android-release.py or provide SMART_GICHUL_UPLOAD_STORE and SMART_GICHUL_UPLOAD_PASSWORD.")
    }
}

// Set by `flutter build --target-platform`.
val targetPlatforms = providers.gradleProperty("target-platform").orNull?.split(",")

android {
    namespace = "kr.smartgichul.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "app.david.smartstudy"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    if (hasUploadSigning) {
        signingConfigs {
            create("upload") {
                storeFile = file(uploadStore!!)
                storePassword = uploadPassword
                keyAlias = uploadAlias
                keyPassword = uploadPassword
            }
        }
    }

    // Flutter still packages plugin libraries for ABIs it was not asked to build.
    // An x86_64 device would then install the APK and crash without libflutter.so.
    if (targetPlatforms != null && "android-x64" !in targetPlatforms) {
        packaging {
            jniLibs {
                excludes += "**/x86_64/**"
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasUploadSigning) signingConfigs.getByName("upload") else null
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
