plugins {
    alias(libs.plugins.kotlin.multiplatform)
}

// 鸿蒙 SQLDelight、SQLiter、Stately 的发布版只有 ARM64。模拟器沿用它们的 POSIX 实现。
val sources = providers.environmentVariable("XZITPOCKET_OHOS_DB_SOURCES")
    .map(::File)
    .getOrElse(rootProject.file("third_party/database-sources"))
val sqliteSource = rootProject.file("third_party/sqlite")
val executableSuffix = if (System.getProperty("os.name").startsWith("Windows")) ".exe" else ""
val nativeSdk = providers.environmentVariable("OHOS_NDK_HOME").map(::File)
val sqliteObject = layout.buildDirectory.file("sqlite/sqlite3.o")
val sqliteArchive = layout.buildDirectory.file("sqlite/libsqlite3.a")
val compileSqlite = tasks.register<Exec>("compileSqlite") {
    inputs.files(sqliteSource.resolve("sqlite3.c"), sqliteSource.resolve("sqlite3.h"))
    outputs.file(sqliteObject)
    doFirst {
        val sdk = nativeSdk.get()
        val objectFile = sqliteObject.get().asFile
        objectFile.parentFile.mkdirs()
        commandLine(
            sdk.resolve("llvm/bin/clang$executableSuffix"),
            "--target=x86_64-linux-ohos", "--sysroot=${sdk.resolve("sysroot")}",
            "-O2", "-fPIC", "-c", sqliteSource.resolve("sqlite3.c"), "-o", objectFile,
            "-DSQLITE_THREADSAFE=1", "-DSQLITE_ENABLE_FTS5", "-DSQLITE_ENABLE_RTREE",
            "-DSQLITE_ENABLE_JSON1", "-DSQLITE_ENABLE_COLUMN_METADATA", "-DSQLITE_ENABLE_MATH_FUNCTIONS",
            "-DSQLITE_OMIT_LOAD_EXTENSION", "-DSQLITE_DEFAULT_MEMSTATUS=0", "-DSQLITE_TEMP_STORE=2",
            "-DHAVE_USLEEP=1",
        )
    }
}
val archiveSqlite = tasks.register<Exec>("archiveSqlite") {
    dependsOn(compileSqlite)
    inputs.file(sqliteObject)
    outputs.file(sqliteArchive)
    doFirst {
        commandLine(
            nativeSdk.get().resolve("llvm/bin/llvm-ar$executableSuffix"),
            "rcs", sqliteArchive.get().asFile, sqliteObject.get().asFile,
        )
    }
}

val statelyNativeSources = layout.buildDirectory.dir("statelyNative")
val prepareStatelyNative = tasks.register<Sync>("prepareStatelyNative") {
    from(sources.resolve("stately/stately-concurrency/src/nativeMain/kotlin"))
    from(sources.resolve("stately/stately-strict/src/nativeMain/kotlin"))
    into(statelyNativeSources)
    // 上游旧版仍调用兼容的 Native 内存管理 API。保留原实现及其注解和许可证。
    filter { line: String ->
        when (line.trim()) {
            "@ThreadLocal", "@SharedImmutable", "this.freeze()" -> "@Suppress(\"DEPRECATION_ERROR\")\n$line"
            else -> line
        }
    }
}

kotlin {
    ohosX64 {
        compilations.getByName("main").cinterops.create("sqlite3") {
            definitionFile.set(sources.resolve("sqliter/sqliter-driver/src/nativeInterop/cinterop/sqlite3.def"))
            includeDirs(sqliteSource)
            extraOpts("-staticLibrary", "libsqlite3.a", "-libraryPath", sqliteArchive.get().asFile.parent)
        }
    }

    sourceSets {
        configureEach {
            languageSettings.optIn("kotlinx.cinterop.ExperimentalForeignApi")
            languageSettings.optIn("kotlinx.cinterop.BetaInteropApi")
            languageSettings.optIn("kotlin.experimental.ExperimentalNativeApi")
        }
        commonMain {
            kotlin.srcDirs(
                sources.resolve("sqldelight/runtime/src/commonMain/kotlin"),
                sources.resolve("stately/stately-concurrency/src/commonMain/kotlin"),
                sources.resolve("stately/stately-strict/src/commonMain/kotlin"),
            )
        }

        val databaseNativeMain by creating {
            dependsOn(commonMain.get())
            kotlin.srcDirs(
                sources.resolve("sqldelight/runtime/src/nonJvmMain/kotlin"),
                sources.resolve("sqldelight/runtime/src/nativeMain/kotlin"),
                sources.resolve("sqldelight/drivers/native-driver/src/nativeMain/kotlin"),
                sources.resolve("sqliter/sqliter-driver/src/nativeCommonMain/kotlin"),
                statelyNativeSources,
            )
        }
        val databasePosixMain by creating {
            dependsOn(databaseNativeMain)
            kotlin.srcDir(sources.resolve("sqldelight/drivers/native-driver/src/nativeLinuxLikeMain/kotlin"))
        }
        ohosX64Main {
            dependsOn(databasePosixMain)
            kotlin.srcDirs(
                sources.resolve("sqldelight/drivers/native-driver/src/linuxMain/kotlin"),
                sources.resolve("sqliter/sqliter-driver/src/linuxMain/kotlin"),
                sources.resolve("stately/stately-concurrency/src/linuxMain/kotlin"),
            )
        }
    }
}

tasks.named("cinteropSqlite3OhosX64") {
    dependsOn(archiveSqlite)
    inputs.file(sqliteArchive)
}
tasks.named("compileKotlinOhosX64") {
    dependsOn(prepareStatelyNative)
}
