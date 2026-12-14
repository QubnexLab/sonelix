import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing comes from android/key.properties, which is gitignored and
// points at a keystore outside the repository. Without it, release builds fall
// back to the debug key so CI/local verification still works.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseKey = keystorePropertiesFile.exists()
if (hasReleaseKey) {
    keystorePropertiesFile.inputStream().use { stream -> keystoreProperties.load(stream) }
}

android {
    namespace = "dev.ytmrs.ytm_mobile"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "dev.ytmrs.ytm_mobile"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = (keystoreProperties["storeFile"] as String).let { file(it) }
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        debug {
            // Device tests must not replace the signed app or its document grants.
            applicationIdSuffix = ".debug"
        }
        release {
            signingConfig = if (hasReleaseKey) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

// Copy native libraries from Rust build output to jniLibs
tasks.register("copyNativeLibs", Copy::class) {
    // Paths are relative to the project root (mobile/app/android/app)
    val arm64Src = file("${projectDir}/../../../ffi/target/aarch64-linux-android/release/libytm_mobile_ffi.so")
    val x8664Src = file("${projectDir}/../../../ffi/target/x86_64-linux-android/release/libytm_mobile_ffi.so")
    
    duplicatesStrategy = DuplicatesStrategy.INCLUDE
    
    from(arm64Src.parentFile).include("libytm_mobile_ffi.so").into("src/main/jniLibs/arm64-v8a")
    from(x8664Src.parentFile).include("libytm_mobile_ffi.so").into("src/main/jniLibs/x86_64")
}

// Hook the copy task into the build process
tasks.named("preBuild") {
    dependsOn("copyNativeLibs")
}

androidComponents.finalizeDsl { configuration ->
    // Flutter's default universal filter includes ARMv7; transitive JNI libraries
    // alone would advertise support for an ABI without a playback engine.
    if (!configuration.splits.abi.isEnable) {
        configuration.defaultConfig.ndk.abiFilters.apply {
            clear()
            addAll(setOf("arm64-v8a", "x86_64"))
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
