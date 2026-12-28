# 歌词格式识别基准

本次比较以分支内的 `0de11ed` 为基线。该版本已经支持九种默认格式，遇到特定格式的标记就可以提前返回。新版按命中的源文件行数选择格式，减少单行杂散标记造成的误判。LYL 的有效声明和时间范围、XML QRC 的音轨选择仍然优先。TTML 需要显式启用，未计入本次测试。

## 结果

这组样本中，明文 QRC 和 LRC 的自动解析耗时下降。YRC、KRC 和 LYS 需要扫描更多行来判断格式，自动解析耗时上升。已知格式时，可以显式指定解析器，跳过识别。

单位为微秒，每格按基线 → 新版排列。自动解析包含识别和构造 `LyricDocument` 的时间。三项独立计时。

| 样本 | 歌词行数 | 仅识别 | 自动解析 | 指定解析器 |
| --- | ---: | ---: | ---: | ---: |
| Example LRC | 40 | 75.0 → 30.8 | 151.0 → 109.1 | 75.6 → 77.0 |
| Example XML QRC | 40 | 30.8 → 24.5 | 485.1 → 306.3 | 458.3 → 277.8 |
| Example raw QRC | 40 | 244.2 → 39.1 | 502.2 → 263.1 | 253.8 → 222.4 |
| QRC | 100 | 518.4 → 108.1 | 1065.2 → 598.5 | 536.5 → 491.6 |
| QRC + YRC marker | 100 | 509.7 → 109.3 | 1061.0 → 597.6 | 532.6 → 490.4 |
| LRC | 100 | 159.2 → 93.4 | 252.7 → 188.6 | 91.7 → 89.7 |
| A2 | 100 | 737.3 → 512.2 | 1301.8 → 1081.0 | 565.5 → 562.4 |
| YRC | 100 | 180.9 → 326.8 | 545.3 → 677.7 | 359.8 → 359.0 |
| KRC | 100 | 36.7 → 99.5 | 380.0 → 445.3 | 344.8 → 342.2 |
| LYS | 100 | 1.8 → 110.1 | 318.0 → 425.3 | 320.1 → 316.2 |
| LYL | 100 | 1.0 → 0.7 | 73.8 → 73.5 | 72.5 → 70.7 |
| ESLRC | 100 | 702.8 → 482.9 | 1248.1 → 1026.4 | 541.9 → 539.5 |
| SPL | 100 | 103.1 → 106.5 | 246.9 → 245.6 | 143.0 → 140.0 |
| QRC | 1000 | 5581.3 → 1095.3 | 11263.7 → 6130.0 | 5577.3 → 5054.3 |
| QRC + YRC marker | 1000 | 5562.0 → 1105.0 | 11183.0 → 6114.3 | 5619.7 → 4992.0 |
| LRC | 1000 | 1570.7 → 933.7 | 2542.3 → 1872.3 | 927.0 → 917.3 |
| A2 | 1000 | 7333.0 → 5107.3 | 13155.3 → 10981.7 | 5733.7 → 5766.3 |
| YRC | 1000 | 1934.7 → 3455.0 | 5674.0 → 7019.3 | 3630.0 → 3749.7 |
| KRC | 1000 | 363.7 → 1018.0 | 3746.7 → 4468.7 | 3407.7 → 3401.0 |
| QRC | 5000 | 29487.0 → 5484.0 | 58502.0 → 30942.0 | 28472.0 → 25760.0 |

## 方法和复测

- 在 macOS ARM64 上使用 Flutter 3.44.9 附带的 Dart 3.12.2 编译 AOT 快照，依次运行新、旧、旧、新、新、旧。每个版本取三次结果的中位数。
- 每次运行对每个样本预热 3 轮、计时 9 轮，每轮轮换三项的执行顺序。每批调用次数为 3000 除以解析后的行数并向下取整，限制在 1 到 50 次。每项取 9 个批次平均耗时的中位数。每批检查识别类型或解析行数。
- 表中前三项使用《Beyond the Mirror》的 40 行明文 QRC 和译文，计时前从同一份 QRC 生成 LRC 和 XML QRC。
- 合成逐字样本每行含 6 个多语言片段，QRC 冲突样本的首句正文以 `(1,2,3)` 开头。SPL 每句附一行无时间戳译文，行数按解析后主歌词计。
- 测量只覆盖内存中的字符串处理，排除读文件、布局和绘制。结果仅对应这台机器，移动设备和浏览器需单独测量。

从已经执行过 `flutter pub get` 的项目根目录运行以下命令。使用其他 SDK 路径时调整 `sdk` 变量。旧版副本只添加一行转发函数，以便直接测量内部识别入口。两个快照用同一个[基准程序](../test/benchmarks/lyric_detection_benchmark.dart)和同一份依赖配置。

```sh
sdk=.fvm/flutter_sdk/bin/cache/dart-sdk/bin
work=$(mktemp -d)
file=test/benchmarks/lyric_detection_benchmark.dart
mkdir -p "$work/base/test/benchmarks" "$work/base/.dart_tool"
git archive 0de11ed lib/src/model lib/src/parser | tar -x -C "$work/base"
cp .dart_tool/package_config.json "$work/base/.dart_tool/"
cp "$file" "$work/base/$file"
printf '\nLyricParser detectLyricParser(String s) => LyricParser._detect(s);\n' >> "$work/base/lib/src/parser/lyric_parser.dart"
"$sdk/dart" compile aot-snapshot --packages="$work/base/.dart_tool/package_config.json" "$work/base/$file" -o "$work/base.aot"
"$sdk/dart" compile aot-snapshot --packages=.dart_tool/package_config.json "$file" -o "$work/new.aot"
for rev in new base base new new base; do
  echo "$rev"
  "$sdk/dartaotruntime" "$work/$rev.aot"
done
```
