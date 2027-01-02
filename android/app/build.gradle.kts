import java.util.Properties

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing material is intentionally local-only (see /signing/README.md).
// CI and contributors without it still get the unsigned release build.
val releaseSigningProperties = rootProject.file("../signing/android/keystore.properties")
val releaseSigning = if (releaseSigningProperties.isFile) {
    Properties().apply {
        releaseSigningProperties.inputStream().use(::load)
    }
} else {
    null
}

android {
    namespace = "live.xuda.xzitpocket"
    compileSdk { version = release(37) { minorApiLevel = 1 } }
    ndkVersion = "30.0.16248370"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    signingConfigs {
        if (releaseSigning != null) {
            create("release") {
                storeFile = rootProject.file(releaseSigning.getProperty("storeFile"))
                storePassword = releaseSigning.getProperty("storePassword")
                keyAlias = releaseSigning.getProperty("keyAlias")
                keyPassword = releaseSigning.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        debug { applicationIdSuffix = ".flutter" }
        if (releaseSigning != null) {
            getByName("release") {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }

    // Sideload builds can trade a smaller download for extracted native
    // libraries. Keep the default directly mappable on the device.
    if (providers.gradleProperty("xzCompactApk").orNull == "true") {
        packaging.jniLibs.useLegacyPackaging = true
    }

    defaultConfig {
        applicationId = "live.xuda.xzitpocket"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        minSdk = 26
        targetSdk = 37
        versionCode = flutter.versionCode
        versionName = flutter.versionName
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
dependencies {
    implementation(files("libs/xms-wearable-lib_1.4_release.aar"))
    implementation("androidx.core:core:1.20.0")
    implementation("androidx.activity:activity:1.13.1")
    testImplementation("junit:junit:4.13.2")
    // Flutter's integration_test exposes an older runner on debugRuntimeClasspath.
    // AGP requires both APKs to agree on the runner at instrumentation time.
    val runner = "androidx.test:runner:1.7.0"
    constraints { add("debugImplementation", runner) }
    androidTestImplementation(runner)
}
