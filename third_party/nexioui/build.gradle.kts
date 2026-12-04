plugins {
    alias(libs.plugins.kotlin.multiplatform)
    alias(libs.plugins.android.kmp.library)
    alias(libs.plugins.compose.multiplatform)
    alias(libs.plugins.kotlin.compose)
}

group = "com.haooz.nexioui"
version = libs.versions.nexioui.get()

kotlin {
    android {
        namespace = "com.haooz.nexioui"
        compileSdk = 37
        minSdk = 26
    }
    jvm()

    val enableIos = providers.gradleProperty("nexioui.ios").map(String::toBoolean).getOrElse(true)
    if (enableIos) {
        iosArm64()
        iosSimulatorArm64()
    }

    sourceSets {
        val skikoMain by creating {
            dependsOn(commonMain.get())
        }
        jvmMain.get().dependsOn(skikoMain)
        if (enableIos) {
            val iosMain = maybeCreate("iosMain").apply { dependsOn(commonMain.get()) }
            iosMain.dependsOn(skikoMain)
            getByName("iosArm64Main").dependsOn(iosMain)
            getByName("iosSimulatorArm64Main").dependsOn(iosMain)
        }

        commonMain.dependencies {
            api(compose.foundation)
            api(compose.ui)
            api(compose.material3)
            api(project(":softglass"))
            implementation(libs.navigationevent.compose)
            implementation(libs.kotlinx.coroutines.core)
            implementation(libs.kotlinx.datetime)
        }
        commonTest.dependencies {
            implementation(kotlin("test"))
        }
        jvmTest.dependencies {
            implementation(compose.desktop.currentOs)
        }
    }
}
