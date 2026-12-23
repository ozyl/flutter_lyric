# 按需启用 TTML 的体积对照

同一份播放器示例在默认识别 9 种格式时，Android ARM64 APK 比内置 TTML 的版本小 256 KiB，Web 主脚本经 gzip 压缩后小 20 KiB。几组构建都使用原有的两首 QRC 歌曲。

| 解析方式 | APK（字节） | libapp.so（字节） | main.dart.js（字节） | gzip -9（字节） |
| --- | ---: | ---: | ---: | ---: |
| 原版默认 10 种 | 21,822,197 | 6,423,440 | 3,017,447 | 890,691 |
| 新版默认 9 种 | 21,560,053 | 6,161,296 | 2,948,872 | 870,211 |
| 新版显式传入 `LyricParser.withTtml()` | 21,822,197 | 6,423,440 | 3,017,664 | 890,736 |

Android 三组 APK 只有 `lib/arm64-v8a/libapp.so` 的内容不同。新版默认构建的 AOT 快照中找不到 `ttml_parser.dart`、`package:xml/` 和 `package:petitparser/`，另外两组均能找到。应用中其他地方如果也使用 XML，实际节省量可能更小。APK 大小和 Web 主脚本的压缩大小不能直接推算应用商店下载量。

## 复测

使用 Flutter 3.44.9、Dart 3.12.2。每个平台的三组构建使用相同的依赖锁文件，均含 `xml 7.0.1` 和 `petitparser 7.0.2`。原版将 `TtmlParser()` 放在默认解析器列表首位。新版默认组直接使用示例，显式启用组只给 `example/lib/demo_songs.dart` 的两处 `LyricDocument.parse` 增加 `parser: LyricParser.withTtml()`。

在独立副本的 `example` 目录中运行。Android 的三个副本都移除了仅用于测试的 `integration_test` 开发依赖，避免 Release 构建注册不可用的测试插件。Web 使用原始示例依赖。

```sh
flutter pub get --offline
flutter build apk --release --no-pub --target-platform=android-arm64 --analyze-size
wc -c build/app/outputs/flutter-apk/app-release.apk
```

```sh
flutter pub get --offline
flutter build web --release --no-pub --no-wasm-dry-run
wc -c build/web/main.dart.js
gzip -n -9 -c build/web/main.dart.js | wc -c
```
