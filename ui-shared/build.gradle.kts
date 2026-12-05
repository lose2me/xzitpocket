// 共享 UI 模块：Android 直接依赖，iOS 使用 framework，鸿蒙独立编译。
@file:OptIn(org.jetbrains.kotlin.gradle.ExperimentalKotlinGradlePluginApi::class)

plugins {
    alias(libs.plugins.kotlin.multiplatform)
    alias(libs.plugins.android.kmp.library)
    alias(libs.plugins.compose.multiplatform)
    alias(libs.plugins.kotlin.compose)
}

compose.resources {
    // 必须显式指定：默认会用 Gradle 项目名拼，本项目名是中文。
    packageOfResClass = "com.haooz.chedule.uishared.resources"
    // :androidApp 直接引用 Res，internal 会报无法访问。
    publicResClass = true
}

// iOS 默认关闭（-Pnexio.ios=true 开启）。
val enableIos = (project.findProperty("nexio.ios") as? String)?.toBoolean() ?: false

// ── Rust 像素算子（iOS） ────────────────────────────────────────────────────

val rustCrateDir = rootProject.layout.projectDirectory.dir("native/nexio-native")
val rustCargoBinary: String? = sequenceOf(
    System.getenv("CARGO_HOME")?.let { File(it, "bin/cargo") },
    File(System.getProperty("user.home"), ".cargo/bin/cargo"),
).filterNotNull().firstOrNull { it.canExecute() }?.absolutePath

val rustIosTargets = mapOf(
    "iosArm64" to "aarch64-apple-ios",
    "iosSimulatorArm64" to "aarch64-apple-ios-sim",
)
val rustIosTasks = rustIosTargets.mapValues { (_, rustTarget) ->
    tasks.register<Exec>(
        "buildRustIos" + rustTarget.split('-').joinToString("") { it.replaceFirstChar(Char::uppercaseChar) },
    ) {
        group = "rust"
        description = "cargo 编译 libnexio_native.a（$rustTarget）"
        workingDir = rustCrateDir.asFile
        inputs.dir(rustCrateDir.dir("src"))
        inputs.file(rustCrateDir.file("Cargo.toml"))
        outputs.file(rustCrateDir.file("target/$rustTarget/release/libnexio_native.a"))
        commandLine(
            rustCargoBinary ?: error("缺少 cargo，无法编译 iOS 端 Rust 像素算子"),
            "build", "--release", "--target", rustTarget,
        )
    }
}
if (enableIos) {
    tasks.matching { it.name.startsWith("link") && it.name.contains("Ios") }.configureEach {
        dependsOn(rustIosTasks.values)
    }
}

kotlin {
    // JVM 测试与 iOS 复用 Skiko 源集。鸿蒙在独立工程中编译该源集。
    applyDefaultHierarchyTemplate {
        common {
            group("skiko") {
                withJvm()
                if (enableIos) withIos()
            }
        }
    }

    android {
        namespace = "com.haooz.chedule.uishared"
        compileSdk = 37
        minSdk = 26
        // CMP 1.8+ 的 androidLibrary 必须显式开资源。
        androidResources.enable = true
    }
    jvm() // 宿主机测试

    if (enableIos) {
        listOf(
            iosArm64() to "aarch64-apple-ios",
            iosSimulatorArm64() to "aarch64-apple-ios-sim",
        ).forEach { (target, rustTarget) ->
            target.binaries.framework {
                baseName = "NexioShared"
                isStatic = true
            }
            target.compilations.getByName("main").cinterops.create("nexio") {
                // def 与头文件一起放在 crate 目录：core / ui-shared / 鸿蒙三处 cinterop
                // 引用同一份，`staticLibraries` 里的库名不会各写各的。
                definitionFile = rustCrateDir.file("nexio.def").asFile
                includeDirs(rustCrateDir.dir("include").asFile)
                extraOpts(
                    "-libraryPath",
                    rustCrateDir.dir("target/$rustTarget/release").asFile.absolutePath,
                )
            }
        }
    }

    sourceSets {
        // 鸿蒙构建通过 srcDir 编这里，保持同一模块以维持 internal 可见性。
        commonMain {
            kotlin.srcDir("src/portable/kotlin")
            // 鸿蒙独立构建有自己的引导动画播放器。
            kotlin.srcDir("src/compottie/kotlin")
        }

        commonTest.dependencies {
            implementation(kotlin("test"))
        }

        // shader 冒烟测试使用当前主机的 Skia 运行时。
        jvmTest.dependencies {
            implementation(compose.desktop.currentOs)
        }

        commonMain.dependencies {
            implementation(compose.foundation)
            implementation(compose.ui)
            implementation(compose.material3)
            // Res / painterResource 被 :androidApp 直接引用，必须 api。
            api(compose.components.resources)
            implementation(libs.compottie)
            api(project(":softglass"))
            api(project(":nexioui"))
            api(project(":core"))
            implementation(libs.materialKolor.utilities)

            // 仅关于页的纹理模糊使用；排除整套 miuix-ui。
            // catalog 依赖不可变，需 copy() 后才能追加 exclude。
            implementation(libs.miuix.blur.get().copy()) {
                exclude(group = "top.yukonga.miuix.kmp", module = "miuix-ui")
            }
            implementation(libs.jetbrains.lifecycle.viewmodel)
            implementation(libs.jetbrains.lifecycle.viewmodel.compose)
        }
    }
}
