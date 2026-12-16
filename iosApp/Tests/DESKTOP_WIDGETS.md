# iOS 桌面小组件测试

需要完整 v3 源码和已启动的 iPhone 模拟器。在项目根目录运行时间线检查，无需安装应用。

```sh
xcrun simctl list devices booted
SIMULATOR_UDID="替换为上一步的 iPhone UDID" bash iosApp/Tests/run-desktop-widget-checks.sh
```

脚本编译 `DesktopCourseWidgets.swift` 和 `DesktopWidgetTimelineChecks.swift`。系统渲染和数据同步需安装应用后手动检查。

1. 主应用和扩展的签名权限须包含同一 App Group。若本地模拟器构建未签名，先为扩展临时签名，再签主应用。
2. 首次打开应用并刷新课表，确认共享容器中生成 `widget-snapshot.json`，修改课程后检查快照同步。
3. 添加小、中、大号桌面组件和锁屏“下一节课”。检查点击跳转、跨午夜换日、调休和快照过期时的显示。
4. 关闭通知后复查刷新行为，在真机检查系统着色效果。
