# flutter_lyric

[English](README.md) · **简体中文**

[![pub.dev](https://img.shields.io/pub/v/flutter_lyric.svg)](https://pub.dev/packages/flutter_lyric)
[![MIT 许可证](https://img.shields.io/github/license/ozyl/flutter_lyric)](LICENSE)

为 Flutter 播放器添加随音乐滚动的歌词。支持逐字高亮、双语对照、前奏与间奏倒计时，以及滑动选句和点击跳转。

[**在线体验 Lyric Studio**](https://ozyl.github.io/flutter_lyric/) · [快速上手](#快速上手) · [接入播放器](#接入播放器) · [API 文档](doc/api.md) · [迁移指南](doc/migration.md)

[![同一段双语歌词在三个预设下的效果。Apple Music 突出当前句，极光居中显示渐变高亮，银幕只显示当前句和译文。](doc/images/lyric-presets.webp)](https://ozyl.github.io/flutter_lyric/)

Lyric Studio 默认跟随系统语言，可在右上角切换简体中文或英文。切换「原始逐字时间」和「普通 LRC」可以对比同一句歌词的高亮效果。调好样式后，点击「复制配置」即可将 Dart 代码粘贴到项目中。

## 快速上手

在 `pubspec.yaml` 中添加依赖，运行 `flutter pub get`。组件库最低支持 Flutter 3.10 和 Dart 3.0。

```yaml
dependencies:
  flutter_lyric: ^5.0.0
```

将下面的代码放入 `lib/main.dart`，运行 `flutter run`。示例用 `Ticker` 模拟播放进度，每 4 秒切换一句，12 秒后循环，无需音频文件。原文和译文按时间戳匹配。

```dart
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_lyric/flutter_lyric.dart';

void main() => runApp(MaterialApp(home: LyricsDemo()));

class LyricsDemo extends StatefulWidget {
  @override
  State<LyricsDemo> createState() => _LyricsDemoState();
}

class _LyricsDemoState extends State<LyricsDemo>
    with SingleTickerProviderStateMixin {
  final controller = LyricController()
    ..load(
      '[00:00]列车驶入夜色\n[00:04]我们追着月光\n[00:08]穿过一座座城\n[00:12]',
      translation: '[00:00]The train slips into the night\n'
          '[00:04]We chase the moonlight\n'
          '[00:08]Through city after city',
    );
  late final Ticker ticker;

  @override
  void initState() {
    super.initState();
    ticker = createTicker((elapsed) {
      final ms = elapsed.inMilliseconds % 12000;
      controller.setPosition(Duration(milliseconds: ms));
    })..start();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF512335),
        body: SafeArea(
          child: LyricView(
            controller: controller,
            preset: LyricPresets.appleMusic,
          ),
        ),
      );

  @override
  void dispose() {
    ticker.dispose();
    controller.dispose();
    super.dispose();
  }
}
```

Apple Music 预设会把相邻时间戳之间的时长均分给每个字。试着删掉末尾的 `\n[00:12]`，最后一句就会因缺少结束时间而整句高亮。

## 接入播放器

用播放器的真实进度替换示例里的 `Ticker`。音频播放、暂停和跳转由应用负责，`LyricController` 根据播放位置更新歌词。选择一种同步方式即可。

| 播放器提供的能力 | 接入方式 |
| --- | --- |
| 已有播放进度回调 | 在回调里调用 `controller.setPosition(position)`，传入 `Duration`。暂停时拖动进度条也要同步。 |
| 可以随时读取当前位置和播放状态 | 实现 `LyricProgressSource`，传给 `LyricController(progressSource: source)`。播放时控制器[按帧读取位置](doc/api.md#lyriccontroller)，暂停或跳转时通过 `changes` 接收更新。 |

绑定 `progressSource` 后再调用 `setPosition` 会抛出 `StateError`。使用 `just_audio` 时，可参考示例里的[进度适配器](example/lib/just_audio_progress_source.dart)和[播放器接入代码](example/lib/main.dart)。

### 点击歌词跳转

在 `onLineTap` 中调用播放器的 `seek`。`line.seekPosition` 已扣除歌词文件的偏移和 `controller.timeOffset`，可以直接使用。

```dart
LyricView(
  controller: controller,
  preset: LyricPresets.appleMusic,
  onLineTap: (line) => player.seek(line.seekPosition),
)
```

如果歌词总比人声慢 200 毫秒，可以用 `controller.timeOffset = const Duration(milliseconds: 200)` 让歌词提前。

### 多个视图共用播放进度

全屏歌词和迷你播放器可以共用一个 `LyricController`。两个 `LyricView` 分别设置样式，独立处理滚动和选句。给全屏视图设置 `viewId: 'full'` 后，调用 `controller.resumeFollow(viewId: 'full')` 只让它回到当前句。省略 `viewId` 则让所有视图恢复跟随。

## 选择样式

仓库当前版本内置 8 个预设，默认使用 `LyricPresets.aurora`。它们都采用浅色文字，请为 `LyricView` 提供深色背景和有限的宽高。在 `Column` 中可以用 `Expanded` 包裹它。

| 预设 | 显示效果 |
| --- | --- |
| `LyricPresets.aurora` · 极光 | 居中排版，逐字高亮从薄荷绿过渡到淡紫色 |
| `LyricPresets.appleMusic` · Apple Music | 歌词逐行错开滚动，唱到的字轻轻上浮，滑动浏览时解除模糊 |
| `LyricPresets.cinema` · 银幕 | 只显示当前句和译文，切句时交叉淡入淡出，默认关闭交互 |
| `LyricPresets.mist` · 雾光 | 单句由模糊变清晰，文字跟随播放进度起伏，默认隐藏译文并保留末句 |
| `LyricPresets.moss` · 苔原 | 中文歌词左对齐，当前句向上浮入，配浅绿色高亮 |
| `LyricPresets.cascade` · 瀑布 | 相邻行依次移动，分三步停稳 |
| `LyricPresets.pulse` · 跃动 | 切句带回弹，唱到的字快速弹起 |
| `LyricPresets.drift` · 浮游 | 行距宽，切句时沿斜线缓慢移动，文字轻微起伏 |

[Lyric Studio](example/README.md) 另有 [12 种示例样式](example/lib/demo_presets.dart)，共可预览 20 种样式和 [18 种切句动画](doc/api.md#独立切句预设)。导出的代码包含歌词设置，背景由应用自行提供。

5.0 将预设分为文字、布局、动效、视觉效果和交互五组。用 `effects` 配置[空间运镜和曲面效果](doc/api.md#3d-变换)。升级已有项目可参考[字段迁移表](doc/migration.md#preset-fields-in-50)。

```dart
const cinema = LyricPresets.cinema;
final spatial = cinema.copyWith(
  effects: cinema.effects.copyWith(camera: const LyricCamera.spatial()),
  holdLastLine: true,
);
const curved = LyricPreset(
  effects: LyricEffectsConfig(
    edgeTransform: LyricEdgeTransform(rotateZ: 13, offsetX: -28, scale: .68),
  ),
);
```

用 `copyWith` 微调预设。下面的配置给极光加上切句回弹效果，让当前句停在距顶部 40% 的位置，并在用户停止浏览 5 秒后恢复跟随。

```dart
const base = LyricPresets.aurora;
final myPreset = base.copyWith(
  motion: base.motion.copyWith(lineTransition: LyricLineTransitions.spring),
  layout: base.layout.copyWith(
    activeAnchor: const LyricAnchor.fraction(
      .4,
      target: LyricAnchorTarget.mainText,
    ),
  ),
  interaction: base.interaction.copyWith(resumeDelay: const Duration(seconds: 5)),
);
```

把快速上手示例中的 `preset: LyricPresets.appleMusic` 换成 `preset: myPreset` 即可预览。更多选项见[预设参数](doc/api.md#lyricpreset)、[切句动画](doc/api.md#播放切句与效果组合)和[自定义选句按钮](doc/api.md#builder-上下文)。

## 歌词格式与时间

flutter_lyric 默认识别 9 种格式，包括 LRC、Enhanced LRC、ESLRC、SPL、QRC、YRC、明文 KRC、LYS 和 LYL。Apple Music 和 AMLL 的 TTML 歌词可按需启用。

已有歌词文本时，直接调用 `controller.load(text, translation: translationLrc)`。时间匹配时，外部译文优先于内嵌译文。只需要解析结果时，用 `LyricDocument.parse` 就能读取原文、译文和逐字时间。

```dart
final document = LyricDocument.parse(
  '[4000,4000]我们(4000,1000)追着(5000,1000)月光(6000,2000)',
  translation: '[00:04]We chase the moonlight',
);
final words = document.lines.single.words!;
// “月光”从第 6 秒开始，持续 2 秒。
assert(words.last.start == const Duration(seconds: 6));
```

歌词自带的逐字时间优先。只有普通 LRC 时，`appleMusic` 和 `pulse` 默认模拟逐字进度，模拟结果不会改写歌词文档。

### 启用 TTML 与指定解析器

如果歌词来源可能包含 TTML，传入 `LyricParser.withTtml()` 即可在本次加载时自动识别全部 10 种格式。

```dart
controller.load(text, parser: LyricParser.withTtml());
```

已知输入是 TTML 时可直接指定 `TtmlParser()`。即使没有启用 TTML，Pub 也会解析 `xml` 依赖。应用未使用 TTML 且其他功能也未使用 XML 时，Release 构建可以[裁剪未使用的解析代码](doc/ttml_size.md)。

普通 LRC 中时间戳相同的两行默认分别保留。如果第二行是译文，请指定 `SplParser()`。混合格式的识别规则和 TTML 时间说明见[解析文档](doc/api.md#自动识别与歧义)。

### 前奏与间奏倒计时

所有内置预设默认显示三个圆点，在下一句开始前依次淡出。普通 LRC 可以用一行空时间戳标记间奏的开始。下面这段歌词在第 12 秒唱完，第 22 秒重新开唱。

```text
[00:08]穿过一座座城
[00:12]
[00:22]在海边等天亮
```

空白时间不足 `dotDuration`（默认 3 秒）时不显示圆点。如果开头有作词、作曲等署名，加载时可用 `vocalStart` 指定人声起点。要关闭倒计时，在预设的 `copyWith` 中设置 `countdown: const LyricCountdown.none()`。详见[倒计时配置](doc/api.md#lyriccountdown)。

## 示例与文档

- [本地运行 Lyric Studio](example/README.md)（需要 Dart 3.8.1 或更高版本）
- [完整 API](doc/api.md) · [版本迁移](doc/migration.md) · [更新日志](CHANGELOG.md)
- [渲染性能与测试方法](doc/apple_music_performance.md) · [反馈问题](https://github.com/ozyl/flutter_lyric/issues)

## 许可证

代码使用 [MIT 许可证](LICENSE)。示例歌曲《Beyond the Mirror》的音频与歌词来源见[曲目说明](example/README.md#demo-track)。
