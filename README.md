# 掌上徐工 · XzitPocket

非官方校园助手。`main` 分支使用 Flutter 和 [Forui](https://forui.dev)，需要 Flutter 3.50.0+ 和 Dart `^3.14.0`。

## Android ARM64

```sh
flutter pub get
flutter devices
flutter run -d "替换为设备 ID" --target-platform android-arm64
flutter build apk --release --target-platform android-arm64
```

如需混淆，在构建命令后追加 `--obfuscate --split-debug-info=./symbols`，保留对应版本的符号文件用于还原崩溃堆栈。

项目采用 [GPLv3](LICENSE)。小组件、通知和个性化功能参考了 [shiguangschedule](https://github.com/xingheyuzhuan/shiguangschedule)。
