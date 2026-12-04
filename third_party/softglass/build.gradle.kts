plugins {
    alias(libs.plugins.kotlin.multiplatform)
    alias(libs.plugins.android.kmp.library)
    alias(libs.plugins.compose.multiplatform)
    alias(libs.plugins.kotlin.compose)
}

group = "com.haooz.softglass"
version = libs.versions.softglass.get()

kotlin {
    android {
        namespace = "com.haooz.softglass"
        compileSdk = 37
        minSdk = 26
    }
    jvm()

    val enableIos = providers.gradleProperty("softglass.ios").map(String::toBoolean).getOrElse(true)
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
            implementation(compose.foundation)
            implementation(compose.ui)
        }
    }
}
