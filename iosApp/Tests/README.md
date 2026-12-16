# iOS 原生导航栏测试

需要完整 v3 源码和 `iosApp/Tests/NativeHeaderSmoke.xcodeproj`。在项目根目录执行。先核对测试目标与当前应用的 Bundle ID（`live.xuda.xzitpocket`），旧测试可能仍指向 `com.haooz.iosschedule`。

```sh
./scripts/mac/start.sh ios
./scripts/mac/build.sh ios
xcrun simctl list devices booted
export SIMULATOR_UDID="替换为上一步的 iPhone UDID"
export APP_BUNDLE_PATH="$HOME/Library/Developer/Xcode/DerivedData/xzitpocket-v3/Build/Products/Debug-iphonesimulator/xzitpocket.app"
bash iosApp/Tests/run-native-header-smoke.sh
```

- 用宽度小于 600 pt 的 iPhone 检查更新日志、许可和隐私页面的标题及返回行为。
- `NATIVE_HEADER_EXPANDED_ROUTES=1` 扩展路由覆盖，`NATIVE_HEADER_TEST_FILTER` 指定测试方法。主题测试按系统外观设置 `TEST_RUNNER_SYSTEM_THEME_EXPECTED` 为 `light` 或 `dark`。
- 结果写入 `NATIVE_HEADER_ARTIFACTS`，默认位于 `/tmp/nexio-native-header-ui.*`。确认生成 `Smoke.xcresult/Info.plist`，失败时查看 `xcodebuild.log` 和 `Attachments`。

另见[桌面小组件测试](DESKTOP_WIDGETS.md)。
