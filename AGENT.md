# AGENT.md — 工程实现与协作约定

面向开发者与 AI 代理：模块划分、构建方式、编码红线、已知坑。功能说明见 [README.md](README.md)。

## 1. 工程结构

主构建包含 Android 宿主、两个共享模块和两个 UI 库模块。iOS 宿主由 Xcode 构建，鸿蒙使用独立 Gradle 构建。

| 目录 | 职责 |
|---|---|
| `androidApp/` | Android 宿主：Single Activity、小部件、课程提醒、Shizuku、穿戴同步 |
| `ui-shared/` | Android、iOS 和鸿蒙共享的页面、组件、主题、动效、天气、i18n |
| `core/` | 共享数据层：SQLDelight 表、仓库、备份编解码、节假日、平台接口 |
| `native/` | Rust 算子 `libnexio_native`：像素金字塔、模糊、行拷贝、原始像素缓存、顶栏主色；Android 走 JNI，其余走 C ABI |
| `iosApp/` | iOS 宿主（Xcode 工程）+ CourseWidget |
| `ohos/` | 鸿蒙宿主（独立 Gradle 构建，见 §3.4） |
| `scripts/` | Windows 上的 Android 和鸿蒙 CLI 开发脚本 |
| `third_party/` | 主构建与鸿蒙共用的 NexioUI、SoftGlass 源码与许可证 |

依赖单向：`androidApp / iosApp / ohos → ui-shared → core`，没有任何反向边。**宿主只做装配**，页面在 `ui-shared`，数据在 `core`。共享模块的 JVM 目标用于本机自动化测试。

包结构：`core` 按 `data/{model,repo,storage,backup,holiday,platform,util,appearance}` 分；`ui-shared` 按 `ui/{activities,screens,components,theme,navigation,glass,effects}` + `viewmodel/` + `i18n/` + `weather/` 分。

## 2. 依赖与版本

### 2.1 版本只有一处来源

所有版本写在 `gradle/libs.versions.toml`，构建脚本只引用 `libs.*`。不要在 `build.gradle.kts` 里写死版本号，也不要为了绕过冲突去 `force` 单个模块。

### 2.2 两个独立库：SoftGlass 与 NexioUI

柔光玻璃和控件库在 `third_party/` 中通过 Gradle 本地项目引用，与应用共用版本目录。上游版本与许可证见 [UI 库说明](third_party/README.md)。

### 2.3 关键版本

以 `libs.versions.toml` 为准，下表只用于快速对照：

| 层 | 版本 |
|---|---|
| Kotlin / AGP / Gradle | `2.4.21` / `9.4.0` / `9.9.2` |
| Compose Multiplatform | `1.12.0` |
| Android Compose BOM / Material3 | `2026.05.01` / `1.5.0-alpha19` |
| NexioUI / SoftGlass | `0.1.2` / `0.1.4` |
| SQLDelight | `2.4.1` |
| kotlinx-serialization / datetime / Gson | `1.13.0` / `0.8.0` / `2.15.0` |
| OkHttp（仅 androidMain） | `5.5.1` |
| Shizuku | `13.1.5` |
| Android SDK compile / target / min | `37` / `37` / `26` |

### 2.4 两条硬约束

- **kotlinx-datetime 全应用只能有一个版本**：不同版本的 `LocalDate` 是不同类，链接期必炸。根 `build.gradle.kts` 用 `resolutionStrategy.force` 锁死；鸿蒙独立构建用定制版，不走这里。
- **不要引 Ktor**：会带进自己的 coroutines / datetime 版本，直接破坏上一条。网络统一走 `HttpService` 门面（Android = OkHttp，JVM = `HttpURLConnection`，iOS = `NSURLSession`）。

## 3. 构建

### 3.1 前置条件

| 依赖 | 缺失后果 |
|---|---|
| JDK 25 | foojay 会尝试自动下载；下不到就在配置阶段失败 |
| Android SDK 37 | 配置阶段失败 |
| Rust + `cargo-ndk` + Android NDK | **`preBuild` 抛异常，Android 完全编不了** |

Rust 是硬门槛：`androidApp/build.gradle.kts` 在缺工具链时把 `buildRustJniLibs` 置为 disabled 并在 `preBuild` 抛异常。源码在 `native/nexio-native/`，产物只写构建目录，不落源码树。

Android 需要安装 Rust 目标 `aarch64-linux-android`。Gradle 从 `CARGO_HOME/bin` 或 `PATH` 查找 Cargo，Windows 使用 `cargo.exe`。

### 3.2 常用命令

```bash
./gradlew :androidApp:assembleDebug          # 调试包
./gradlew :androidApp:minifyReleaseWithR8    # Release（含 R8 压缩与混淆）
./gradlew :ui-shared:compileKotlinJvm        # 改过 ui-shared / core 后先过这条

cd native/nexio-native && cargo test         # 算子单测（host 目标，不碰 NDK）
cd native/nexio-native && cargo bench --bench ops   # 算子基线，改算法前后各跑一次
```

### 3.3 门禁清单

```bash
./gradlew checkKmpPurity checkMirroredDrawables \
  :core:jvmTest :ui-shared:check :androidApp:assembleDebug
```

| 任务 | 检查什么 |
|---|---|
| `checkKmpPurity` | `commonMain` / `skikoMain` 里有没有 JVM 专有 API（见 §4.1） |
| `checkMirroredDrawables` | `composeResources/drawable` 与 `androidApp/res/drawable` 的手绘 vector 有没有漂移 |
| `:core:jvmTest` | 数据层回归：真 Gson 对拍编解码、真 SQLite 验行表 |
| `:ui-shared:check` | Compose 编译 + shader 冒烟（需 Skia 运行时编译器） |

前两条已挂到子项目的 `check`，`./gradlew check` 会自动带上。

### 3.4 iOS 与鸿蒙

**iOS 默认不参与构建**，要显式打开：`./gradlew -Pnexio.ios=true :ui-shared:linkDebugFrameworkIosSimulatorArm64`。打开后会给 `core` 编 `applesysctl` 与 `nexio` 两个 cinterop，给 `ui-shared` 编 `libnexio_native.a`（link 任务自动依赖）。`nexio.def` 放在 crate 目录，core / ui-shared / 鸿蒙三处引用同一份。

**鸿蒙是另一套 Gradle 构建**（`ohos/gradlew`），不参与主构建。它用 `srcDir` 直接编 `ui-shared/src/portable/kotlin`，因此能访问 `internal` 成员 —— 那段代码放 `portable` 而非 `commonMain` 就是这个原因。

Windows 模拟器选择 DevEco 的 `emulator` 产品。设置 `NEXIO_JAVA_HOME`（JDK 21）、`DEVECO_SDK_HOME`、`OHOS_NDK_HOME`（SDK 下的 `default/openharmony/native`），安装 Rust 的 `x86_64-unknown-linux-ohos` 目标，再用 Git Bash 运行 `ohos/third_party/compose_arkui_utils/build.sh x86_64`。
模拟器的数据库由本地源码编译。将 CPF-KMP-CMP 的 `sqldelight`（`0f9961b4247bd`）、`SQLiter`（`6272a955fa03`）、`Stately`（`4a5d5af304b5`）分别放到 `XZITPOCKET_OHOS_DB_SOURCES` 下的 `sqldelight`、`sqliter`、`stately` 目录。
Android x86_64 模拟器可以用 `-PxzitpocketAndroidEmulator=true` 给调试包增加原生库，需要 Rust 的 `x86_64-linux-android` 目标。

### 3.5 Windows 模拟器与自动更新

在仓库根目录用 PowerShell 运行。脚本从自身位置找到仓库，通过 Android SDK 和 DevEco CLI 启动模拟器与构建。工具链、镜像和模拟器数据默认放在 `D:\sdk`。如果使用其他 SDK 目录，运行前设置 `XZITPOCKET_SDK_ROOT`，并让 `local.properties` 中的 `sdk.dir` 指向该目录下的 `android-sdk`。

| 脚本 | 用途 |
|---|---|
| [`Start-Xzitpocket-Emulators.ps1`](scripts/Start-Xzitpocket-Emulators.ps1) | 启动 Android `xzitpocket-v3-review` 和鸿蒙 `XZITPocket_Review`。模拟器已在线时直接复用。 |
| [`Watch-Xzitpocket.ps1`](scripts/Watch-Xzitpocket.ps1) | 监听源码变更，重新构建并覆盖安装到对应模拟器。加 `-Once` 立即执行一次。 |
| [`Build-Xzitpocket-Harmony.ps1`](scripts/Build-Xzitpocket-Harmony.ps1) | 构建鸿蒙 x86_64 调试包。加 `-BuildOnly` 仅构建，或传 `-Target` 指定安装和启动的 HDC 目标。 |
| [`Set-Xzitpocket-HarmonyEnv.ps1`](scripts/Set-Xzitpocket-HarmonyEnv.ps1) | 为当前 PowerShell 会话设置 DevEco CLI、JDK 21、Rust 与数据库源码路径。其余鸿蒙脚本会自动载入。 |
| [`Restart-Xzitpocket-Emulators.bat`](scripts/Restart-Xzitpocket-Emulators.bat) | 关闭正在运行的 Android AVD 和鸿蒙模拟器并重新启动，保留模拟器数据，等系统启动后打开已安装的掌上徐工。某端没有运行实例时，启动该端的项目默认模拟器。 |
| [`Reset-Xzitpocket-EmulatorApps.bat`](scripts/Reset-Xzitpocket-EmulatorApps.bat) | 清除当前在线的 Android 和鸿蒙模拟器中掌上徐工的本地数据，然后重新打开应用。加 `-WhatIf` 可预览目标。 |

```powershell
./scripts/Start-Xzitpocket-Emulators.ps1
./scripts/Watch-Xzitpocket.ps1
./scripts/Build-Xzitpocket-Harmony.ps1 -BuildOnly
```

启动和监听默认选中两端，可通过 `-Platform Android` 或 `-Platform HarmonyOS` 只操作一端。鸿蒙监听目标默认为 `127.0.0.1:5555`，可通过 `-HarmonyTarget` 调整。在前台运行监听时用 `Ctrl+C` 停止。

## 4. 编码约定

### 4.1 commonMain 不许出现 JVM 专有 API

`commonMain` 能编过不等于 iOS 能编过，`checkKmpPurity` 会拦下这些：

| 禁用 | 改用 |
|---|---|
| `@Volatile`（无限定） | `import kotlin.concurrent.Volatile` |
| `synchronized` / `Thread` / `ThreadLocal` | `synchronizedOn`（见 §4.2）/ 协程调度器 |
| `Dispatchers.IO` | `ioDispatcher` |
| `import java.*` / `kotlin.jvm.*`（`JvmInline` 除外） | 抽 `expect/actual` |
| `System.currentTimeMillis` / `nanoTime` | `Clock.System.now()` |
| `String.format` / `"…".format(…)` | `padStart`，或 `Float.formatOneDecimal()` |
| `String.toByteArray()` | `encodeToByteArray()` |
| `java.util.UUID` | `randomUuidV4()` |
| `::class.java` | 平台中立写法 |

规则在根 `build.gradle.kts` 的 `CheckKmpPurityTask`，扫描**跳过注释行**，KDoc 里提到这些词不会误报。

### 4.2 平台分叉只有一处

平台能力全部收在 `core/.../data/platform/Platform.kt` 的 `expect` 声明里（`synchronizedOn`、`ioDispatcher`、`compareByChineseCollator`、`showToast`、`currentDeviceInfo`）。加新能力先想能不能在这里表达，**不要往业务代码里塞 `if (isAndroid)`**。

各平台 `actual` 的差异是有意为之：`synchronizedOn` 在 Native 用 `NSRecursiveLock` 按对象身份分发（`edit{}` 会嵌套取锁）；`ioDispatcher` 在 Native 用 `Dispatchers.Default`（`Dispatchers.IO` 在 Native 上是 internal）；`compareByChineseCollator` 在 Native 退化为码点比较，是已知降级不是 bug。

### 4.3 五语言字符串

用户可见文案一律走 `ui-shared/.../i18n/` 的 `L(zh, en, zhTw = zh, zhHk = zh, ja = en)`，不要硬编码中英文。

- 只写 `zh` + `en` 时繁台 / 繁港跟随 `zh`、日文跟随 `en`；两岸用词有差异时显式写 `zhTw` / `zhHk`；
- 英文单复数用 `Lp(zh, enOne, enOther)`；占位符按顺序替换 `%s` / `%d`，也支持 `%1$s` 与 `%%`；
- 按功能域分文件（`HolidayStr`、`ReminderStr` 等），新文案放进对应域，不要新建散装对象。

### 4.4 注释写「为什么」

关键实现旁边写取舍与被否决的方案，不写「获取课程列表」这种复述代码的废话。**单条注释控制在两三行内**，长决策记进提交信息或本文件，不要堆在源码里。修改行为时同步改注释 —— 注释与代码不一致比没注释更糟。

### 4.5 数据只有一份真相

单库 `nexio.db`，课程、课表、作息、设置项、键值存储全在里头。**课程行表 `CourseStorage.rows` 是唯一真相**：读失败按空表处理，界面宁可空也不能崩；写操作必须落表，不能只改内存缓存。课表行上的设置值同样以行为准，行不存在返回 `null`。schema 与迁移在 `core/src/commonMain/sqldelight/`，改表结构前先跑 `generateCommonMainNexioDatabaseSchema` 更新基线。

### 4.6 平台能力注入：Bridge 模式

`ui-shared` 不能直接碰 Android API，需要宿主能力的入口用 Bridge：**core 里放默认「不支持」的 `@Volatile var` 装配点，宿主在 `NexioApplication` 里覆盖**。这样桌面 / iOS 不用写空实现，页面也能自动降级。路由同理：`ui-shared` 定义 `AppRoute` 与 `*Route` composable，平台能力（剪贴板、系统设置等）由宿主的 `AppRouteContent` 以 lambda 注入。

### 4.7 什么该进 Rust

三条同时成立才值得：**逐像素/逐字节的大数组**、**纯函数不碰平台 API**、**每帧或每次进出页面都跑**。
不够就别搬 —— FFI 边界成本、失去断点、多一套构建，都会盖过那点算力收益。课表布局、日期解析、
备份 JSON、节假日存储都留在 Kotlin（对象小、语义绑 kotlinx-datetime）；光场在 GPU 上跑，Rust 更慢；
提醒调度依赖平台系统 API。

落地三条：算子配 `cargo test` + `cargo bench --bench ops`；JNI 与 C ABI 必须调同一个 `pub fn`；
业务侧留降级（`.so` 缺失、色彩类型不支持时退回原行为）。

## 5. 常见坑

| 坑 | 现象 | 处理 |
|---|---|---|
| Gradle 守护进程 | `./gradlew` 静默 exit 1，一行输出都没有 | 加 `--no-daemon` |
| `toolchainVersion` | 改成 21 后构建直接失败（本机只装了 JDK 25） | 别动 `gradle/gradle-daemon-jvm.properties` |
| 本机 JDK 路径 | `gradle.properties` 混进 `C:/Program Files/Java/...` | 绝对路径不进版本库，用 `JAVA_HOME` |
| 中文项目名 | `compose.resources` 拿项目名拼包名会生成非法类名 | 必须显式设 `packageOfResClass`（已设，别删） |
| R8 重复定义 | `miuix` 相关类被 NexioUI 传递引入 | 已 `exclude` `miuix-ui-android` / `miuix-squircle`，别放开 |
| 手绘 vector 双份 | 改了一侧忘了另一侧 | 跑 `checkMirroredDrawables` |

## 6. 测试

| 位置 | 内容 |
|---|---|
| `core/src/commonTest` | 平台中立逻辑：模型、编解码、节假日计算 |
| `core/src/jvmTest` | 真 Gson 对拍 `ScheduleCodec`、真 SQLite 验行表、备份往返 |
| `ui-shared/src/jvmTest` | shader 冒烟、连续曲率几何对拍 |
| `native/nexio-native`（`cargo test`） | 算子纯计算逻辑：模糊对拍朴素实现、缓存格式往返、主色取值与滞回 |

`PlatformInfoTest` 中的设备字段测试不参与 Android 单元测试。`commonTest` 里 `::class.java`、`String.format`、`java.io.File` 一律编不过，JVM 专用测试放 `jvmTest`。

## 7. 发布

- 版本号在 `androidApp/build.gradle.kts` 的 `versionCode` / `versionName`，发版前手动改；
- 签名材料按 **Gradle property → 环境变量 → `keystore.properties`** 三级回落，都没有时 `assembleRelease` 因 `storeFile` 为空失败；
- **debug 与 release 使用同一签名**，否则覆盖安装会丢 data；
- `release` 开了 `isMinifyEnabled` + `isShrinkResources`，规则在 `androidApp/proguard-rules.pro`；
- 只打 `arm64-v8a`，Rust 算子也只有这一个 ABI。

## 8. 改代码前的检查清单

1. 改动落在正确的模块？UI 进 `ui-shared`，数据进 `core`，宿主只装配。
2. 有没有碰 `commonMain` 的 JVM 专有 API？跑 `checkKmpPurity`。
3. 新增文案走 `L()` 了吗？五种语言都合理（至少确认繁中不是简体直出）。
4. 改了数据结构？同步 `ScheduleCodec` 与 sqldelight 迁移，并**验证旧备份还能导入**。
5. 改了手绘 vector？同步 `androidApp/res`。
6. 提交前跑 §3.3 的全套门禁。
