plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "live.xuda.xzitpocket"
    compileSdk { version = release(37) { minorApiLevel = 1 } }
    ndkVersion = "30.0.16248370"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildTypes { debug { applicationIdSuffix = ".flutter" } }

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
    implementation("androidx.core:core:1.19.0")
    implementation("androidx.activity:activity:1.13.1")
    testImplementation("junit:junit:4.13.2")
    // Flutter's integration_test exposes an older runner on debugRuntimeClasspath.
    // AGP requires both APKs to agree on the runner at instrumentation time.
    val runner = "androidx.test:runner:1.7.0"
    constraints { add("debugImplementation", runner) }
    androidTestImplementation(runner)
}
