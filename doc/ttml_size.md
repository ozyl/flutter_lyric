# 按需启用 TTML 的体积对照

## 4.2.0 开发期间的 Web Release 构建

`flutter_lyric` 默认识别 9 种格式。即使不启用 TTML，Pub 仍须在编译前为 `xml` 选择满足 `>=5.0.0 <8.0.0` 的版本。应用没有引用 TTML 或其他 XML 功能时，编译器可以裁剪未使用的解析代码。

测量时 Lyric Studio 仍使用两首旧示例曲。下表记录当时的构建结果，当前示例已改用《Beyond the Mirror》。

默认组与移除 TTML 的对照组生成了逐字节相同的 `main.dart.js`。两组都保留默认入口对 TTML 根标签的检查。显式启用 TTML 后，gzip 压缩的主脚本增加了 21,228 字节。这次只测量主脚本，结果会受应用中其他 XML 用法影响。

| Studio 解析方式 | main.dart.js（字节） | gzip -9（字节） |
| --- | ---: | ---: |
| 默认识别 9 种，保留 TTML 接口 | 3,324,081 | 958,667 |
| 默认识别 9 种，移除 TTML 和 `xml` 依赖 | 3,324,081 | 958,667 |
| 显式传入 `LyricParser.withTtml()` | 3,395,849 | 979,895 |

默认组和显式启用组的 `example/pubspec.lock` 完全相同，均含 `xml 7.0.1` 和 `petitparser 7.0.2`。移除组仅少了这两个包。删除 TTML 可以解除主包对 `xml` 的版本约束，但应用也会失去 `TtmlParser()` 和 `LyricParser.withTtml()` 两个入口。

### 复测步骤

使用 Flutter 3.44.9、Dart 3.12.2 和 Apple gzip 479。使用当前示例复测时，将同一份源码复制到三个独立目录，保持示例曲和初始 `example/pubspec.lock` 一致。离线复测前需在本机缓存依赖。

1. `default` 组保持源码不变。
2. `removed` 组从主包的 `pubspec.yaml` 删除 `xml`，删除 `lib/src/parser/ttml_parser.dart`，从 `lib/flutter_lyric.dart` 和 `lib/src/parser/lyric_parser.dart` 移除相关导入、导出、`LyricParser.withTtml()` 和 `_WithTtmlParser`。
3. `enabled` 组只在 `example/lib/demo_songs.dart` 的 `LyricDocument.parse` 调用中添加 `parser: LyricParser.withTtml()`，让 TTML 解析器参与格式识别。

在三个副本的 `example` 目录中分别执行以下命令。

```sh
flutter pub get --offline
flutter build web --release --no-pub --no-wasm-dry-run --web-define=BUILD_ID=ttml-check
wc -c build/web/main.dart.js
gzip -n -9 -c build/web/main.dart.js | wc -c
```

在三个副本的父目录中比较主脚本与锁文件。

```sh
cmp default/example/build/web/main.dart.js removed/example/build/web/main.dart.js
cmp default/example/pubspec.lock enabled/example/pubspec.lock
diff -u default/example/pubspec.lock removed/example/pubspec.lock
```

## 早期播放器示例的 Android 和 Web 对照

这组数据来自开发早期的播放器示例，比较的是 TTML 默认启用与按需启用两种策略。三组都保留了 `xml` 依赖。启用按需解析后，示例的 Android ARM64 APK 缩小了 256 KiB，Web 主脚本经 gzip 压缩后缩小了 20 KiB。示例界面和代码后来有改动，请仅在本表内比较大小。

| 解析方式 | APK（字节） | libapp.so（字节） | main.dart.js（字节） | gzip -9（字节） |
| --- | ---: | ---: | ---: | ---: |
| 原版默认 10 种 | 21,822,197 | 6,423,440 | 3,017,447 | 890,691 |
| 新版默认 9 种 | 21,560,053 | 6,161,296 | 2,948,872 | 870,211 |
| 新版显式传入 `LyricParser.withTtml()` | 21,822,197 | 6,423,440 | 3,017,664 | 890,736 |

Android 三组 APK 只有 `lib/arm64-v8a/libapp.so` 的内容不同。新版默认构建的 AOT 快照中找不到 `ttml_parser.dart`、`package:xml/` 和 `package:petitparser/`，另外两组均能找到。应用中其他地方如果也使用 XML，实际节省量可能更小。APK 大小和 Web 主脚本的压缩大小不能直接推算应用商店下载量。

### 早期测试方法

使用 Flutter 3.44.9、Dart 3.12.2。每个平台的三组构建使用相同的依赖锁文件，均含 `xml 7.0.1` 和 `petitparser 7.0.2`。原版将 `TtmlParser()` 放在默认解析器列表首位。默认组和显式启用组分别采用上文的 `default` 和 `enabled` 配置。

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
