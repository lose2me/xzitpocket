import java.util.Properties

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
}

// ── 签名：Gradle property → 环境变量 → keystore.properties ───────────────────

val keystoreProperties = providers.fileContents(
    rootProject.layout.projectDirectory.file("keystore.properties"),
).asText.map { text -> Properties().apply { text.reader().use { load(it) } } }

fun keyMaterial(name: String): String? =
    (project.findProperty(name) as String?)?.takeIf { it.isNotBlank() }
        ?: System.getenv(name)?.takeIf { it.isNotBlank() }
        ?: keystoreProperties.orNull?.getProperty(name)?.takeIf { it.isNotBlank() }

val signingStoreFile = keyMaterial("RELEASE_STORE_FILE")
    ?.let { rootProject.file(it) }
    ?.takeIf { it.isFile }
val hasSigningKey = signingStoreFile != null
val buildAndroidEmulatorAbi = providers.gradleProperty("xzitpocketAndroidEmulator")
    .map(String::toBoolean).getOrElse(false)

android {
    namespace = "com.haooz.chedule"
    compileSdk = 37

    defaultConfig {
        applicationId = "live.xuda.xzitpocket"
        minSdk = 26
        targetSdk = 37
        versionCode = 3000
        versionName = "3.0.0"

        ndk {
            abiFilters += "arm64-v8a"
        }
    }

    signingConfigs {
        // 只有钥匙存在时才创建，否则 assembleRelease 会因 storeFile 为空失败。
        if (hasSigningKey) {
            create("xzitpocket") {
                storeFile = signingStoreFile
                storePassword = keyMaterial("RELEASE_STORE_PASSWORD")
                keyAlias = keyMaterial("RELEASE_KEY_ALIAS")
                keyPassword = keyMaterial("RELEASE_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            if (hasSigningKey) signingConfig = signingConfigs.getByName("xzitpocket")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
        // debug 与 release 同签名，才能覆盖安装并保留 data。
        debug {
            if (hasSigningKey) signingConfig = signingConfigs.getByName("xzitpocket")
            if (buildAndroidEmulatorAbi) ndk.abiFilters += "x86_64"
        }
    }

    packaging {
        dex.useLegacyPackaging = true
        resources {
            excludes += "/META-INF/{AL2.0,LGPL2.1}"
            excludes += "/META-INF/DEPENDENCIES"
            excludes += "/META-INF/LICENSE"
            excludes += "/META-INF/LICENSE.txt"
            excludes += "/META-INF/NOTICE"
            excludes += "/META-INF/NOTICE.txt"
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        compose = true
        aidl = true
        buildConfig = true
    }
}

composeCompiler {
    stabilityConfigurationFiles.set(listOf(project.layout.projectDirectory.file("compose-stability.conf")))
}

// miuix 已由 NexioUI 替代；排除传递依赖，避免 R8 重复定义。
configurations.all {
    exclude(group = "top.yukonga.miuix.kmp", module = "miuix-ui-android")
    exclude(group = "top.yukonga.miuix.kmp", module = "miuix-squircle")
}

dependencies {
    implementation(project(":core"))
    implementation(project(":ui-shared"))
    implementation(project(":softglass"))

    // 小米穿戴（手表 interconnect）
    implementation(fileTree(mapOf("dir" to "libs", "include" to listOf("*.jar", "*.aar"))))

    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.ui.graphics)
    implementation(libs.androidx.compose.material3)
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.lifecycle.runtime.ktx)
    implementation(libs.androidx.lifecycle.viewmodel.compose)

    // 桌面版视口必须在页面脚本前注入
    implementation(libs.androidx.webkit)
    // 返回键事件（NexioUI 的 NavigationBack 依赖）
    implementation(libs.navigationevent.compose)

    // AGSL 注解 / Monet 取色
    implementation(libs.annotations)
    implementation(libs.materialKolor.utilities)

    implementation(libs.gson)

    // 内置 baseline profile，降低首开 JIT 抖动
    implementation(libs.androidx.profileinstaller)

    implementation(libs.shizuku.api)
    implementation(libs.shizuku.provider)
    implementation(libs.okhttp)

    debugImplementation(libs.androidx.compose.ui.tooling)
}

// ── Rust JNI 本机库 ──────────────────────────────────────────────────────────

val rustCargoDir = rootProject.layout.projectDirectory.dir("native/nexio-native")

val cargoExecutable = if (System.getProperty("os.name").startsWith("Windows")) "cargo.exe" else "cargo"
val cargoHome = providers.environmentVariable("CARGO_HOME").orNull
    ?.takeIf(String::isNotBlank)?.let(::File)
    ?: File(System.getProperty("user.home"), ".cargo")
val cargoSearchPath = providers.environmentVariable("PATH").orNull.orEmpty()
val rustCargoBinary = (sequenceOf(cargoHome.resolve("bin")) +
    cargoSearchPath.splitToSequence(File.pathSeparatorChar).filter(String::isNotBlank).map(::File))
    .map { it.resolve(cargoExecutable) }
    .firstOrNull { it.isFile && it.canExecute() }

val rustNdkDir: File? = sequenceOf(
    System.getenv("ANDROID_NDK_HOME"),
    System.getenv("ANDROID_NDK_ROOT"),
).filterNotNull().map(::File).firstOrNull { it.isDirectory }
    ?: File(
        System.getenv("ANDROID_HOME")
            ?: File(System.getProperty("user.home"), "Library/Android/sdk").absolutePath,
        "ndk",
    ).listFiles()?.filter { it.isDirectory }?.maxByOrNull { it.name }

val rustJniLibsDir = layout.buildDirectory.dir("rustJniLibs")

val buildRustJniLibs = tasks.register<Exec>("buildRustJniLibs") {
    group = "rust"
    description = "用 cargo-ndk 编译 Android 的 libnexio_native.so"
    workingDir = rustCargoDir.asFile
    inputs.dir(rustCargoDir.dir("src"))
    inputs.file(rustCargoDir.file("Cargo.toml"))
    inputs.file(rustCargoDir.file("Cargo.lock"))
    outputs.dir(rustJniLibsDir)
    environment("ANDROID_NDK_HOME", rustNdkDir?.absolutePath ?: "")
    rustCargoBinary?.parentFile?.let { bin ->
        environment("PATH", bin.absolutePath + File.pathSeparator + cargoSearchPath)
    }
    val emulatorArgs = if (buildAndroidEmulatorAbi) listOf("-t", "x86_64") else emptyList()
    commandLine(listOf(
        rustCargoBinary?.absolutePath ?: cargoExecutable,
        "ndk", "-t", "arm64-v8a",
    ) + emulatorArgs + listOf(
        "--platform", "26",
        "-o", rustJniLibsDir.get().asFile.absolutePath,
        "build", "--release",
    ))
}

// Rust 本地库是运行时必需项：缺工具链时在 preBuild 直接失败。
// 只在配置阶段禁用任务，保证 `gradlew tasks` / IDE 同步不受影响。
if (rustCargoBinary == null || rustNdkDir == null) {
    buildRustJniLibs.configure { enabled = false }
    tasks.configureEach {
        if (name == "preBuild") {
            doFirst {
                throw GradleException(
                    "缺少 cargo 或 Android NDK，无法编译 libnexio_native.so。" +
                        "请安装 Rust + cargo-ndk + Android NDK 后重试。",
                )
            }
        }
    }
}

android {
    // 本机库从构建目录并入，不往源码树写 .so。
    sourceSets["main"].jniLibs.srcDir(rustJniLibsDir.get().asFile)
}

tasks.configureEach {
    when (name) {
        "preBuild" -> dependsOn(buildRustJniLibs)
    }
}
