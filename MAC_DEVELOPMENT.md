# v3 · Mac 开发

**当前工作区缺少应用源码。** 可检查[本机环境](../../ENVIRONMENT.md)、管理模拟器和打开已安装的应用。构建、安装、源码监听和 [iOS 测试](iosApp/Tests/README.md) 需要完整 v3 工程。

## 模拟器管理

```sh
cd "$HOME/Developer/projects/xzitpocket-v3"
./scripts/mac/doctor.sh              # 检查三端工具链
./scripts/mac/stats.sh               # 查看设备、CPU、内存和交换空间
./scripts/mac/start.sh android ios   # 启动两个模拟器
./scripts/mac/open.sh harmony        # 打开已安装的应用
./scripts/mac/restart.sh ios
./scripts/mac/stop.sh                # 关闭三个模拟器
```

平台参数可组合使用 `android`、`harmony` 和 `ios`。省略时依次处理三端。执行 `stop.sh ios` 或关闭三端时，若所有 Apple 模拟器都已关机，会一并退出 Device Hub。设置 `XZ_HEADLESS=1` 可保留窗口。16 GB 机器建议日常只开一到两个模拟器。

## 完整工程的开发命令

```sh
./scripts/mac/build.sh ios          # 仅构建 Debug
./scripts/mac/run.sh android        # 编译、覆盖安装并启动
./scripts/mac/watch.sh android ios  # 监听源码，Ctrl+C 停止
```

监听会合并 1.5 秒内的改动，依次增量构建受影响的平台并重启应用。手动调用工具前执行 `source scripts/mac/env.sh`。

## 排查问题

- **Android** 使用 ARM64 设备 `XzitPocket_Android`。检查 `adb devices` 和项目 `local.properties` 中的 `sdk.dir` 绝对路径。
- **鸿蒙** 缺少 `XzitPocket_Harmony` 时执行 `./scripts/mac/setup-harmony.sh`。构建前用 `hdc list targets` 和 `hdc shell uname -m` 核对设备及架构。仅用调试签名，按需在 `~/.config/xzitpocket/harmony-debug.json` 配置 `macDebug`。
- **iOS** 需要 iOS 26.1+，默认优先 iPhone 17e。用 `xcrun simctl list devices available` 查找设备，设置 `XZ_IOS_UDID` 指定。构建脚本限制 Xcode 并发数为 1。

日志在 `~/Library/Logs/xzitpocket/`。Android 和鸿蒙模拟器分别查看 `avd.log`、`hvd.log`，鸿蒙原生链接查看 `ohos-link.log`。
