# flutter_lyric

[English](README.md) · **简体中文**

[![pub.dev](https://img.shields.io/pub/v/flutter_lyric.svg)](https://pub.dev/packages/flutter_lyric)
[![MIT 许可证](https://img.shields.io/github/license/ozyl/flutter_lyric)](LICENSE)

为 Flutter 播放器添加随音乐滚动的歌词。支持逐字高亮、双语对照、前奏与间奏倒计时，以及滑动选句和点击跳转。

[**在线体验 Lyric Studio**](https://ozyl.github.io/flutter_lyric/) · [快速上手](#快速上手) · [接入播放器](#接入播放器) · [API 文档](doc/api.md) · [迁移指南](doc/migration.md)

[![同一段双语歌词在三个预设下的效果。Apple Music 突出当前句，极光居中显示渐变高亮，银幕只显示当前句和译文。](doc/images/lyric-presets.webp)](https://ozyl.github.io/flutter_lyric/)

Lyric Studio 默认跟随系统语言，可在右上角切换简体中文或英文。切换「原始逐字时间」和「普通 LRC」可以对比同一句歌词的高亮效果。调好样式后，点击「复制配置」即可将 Dart 代码粘贴到项目中。

## 快速上手

在 `pubspec.yaml` 中添加依赖，运行 `flutter pub get`。组件库最低支持 Flutter 2.0 和 Dart 2.12。

```yaml
dependencies:
  flutter_lyric: ^4.2.0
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

组件库内置 8 个预设，默认使用 `LyricPresets.aurora`。它们都采用浅色文字，请为 `LyricView` 提供深色背景和有限的宽高。在 `Column` 中可以用 `Expanded` 包裹它。

| 预设 | 显示效果 |
| --- | --- |
| `LyricPresets.aurora` · 极光 | 居中排版，逐字高亮从薄荷绿过渡到淡紫色 |
| `LyricPresets.appleMusic` · Apple Music | 歌词逐行错开滚动，唱到的字轻轻上浮，滑动浏览时解除模糊 |
| `LyricPresets.cinema` · 银幕 | 只显示当前句和译文，切句时交叉淡入淡出，默认关闭交互 |
| `LyricPresets.mist` · 雾光 | 大字居中，旧句虚化消失后新句逐渐清晰。各行缓缓回正后，文字继续逐字上下浮动 |
| `LyricPresets.moss` · 苔原 | 中文歌词左对齐，当前句向上浮入，配浅绿色高亮 |
| `LyricPresets.cascade` · 瀑布 | 相邻行依次移动，分三步停稳 |
| `LyricPresets.pulse` · 跃动 | 切句带回弹，唱到的字快速弹起 |
| `LyricPresets.drift` · 浮游 | 行距宽，切句时沿斜线缓慢移动，文字轻微起伏 |

[Lyric Studio](https://ozyl.github.io/flutter_lyric/) 另提供 [12 种示例样式](example/lib/demo_presets.dart)，共可预览 20 个预设。点击「复制配置」即可导出歌词设置，生成的 Dart 代码只使用 Flutter 和 `flutter_lyric` 的公开 API。舞台背景由应用自行提供。

预设列表默认显示「全部」，前两项是 Apple Music 和「棱镜」。可以按「沉浸」「3D」「单句」「滚动」筛选，同一预设可出现在多个分组中。筛选只改变列表，保留当前预览和草稿。点击卡片即可切换预设。

「黑胶」让唱片从左侧露出直径的 2/3，专辑封面随播放旋转，歌词沿右侧盘缘排列。要在自己的应用里复用，复制 [VinylStage](example/lib/vinyl_record.dart)，传入导出的预设、歌词控制器和封面资源路径即可。

### 沉浸播放

在 Lyric Studio 选择「棱镜」「空间」「雾光」或「暮海」，点击预览区上方的「沉浸播放」即可体验[全屏播放器](example/lib/spatial_player.dart)。

「雾光」在[流动的薄雾](example/lib/mist_backdrop.dart)中一次显示一句歌词。点击调色盘从紫色切换到青绿色，进度条上的光点会向上投出光束。普通 LRC 的逐行时间戳就能驱动[切句动画](doc/api.md#雾光切句)。暂停时画面定格，拖动进度条松手后，歌词会切换到对应时刻。

「雾光」默认隐藏译文。用 `LyricPresets.mist.copyWith(showTranslation: true)` 即可显示双语。共用同一控制器的多个视图可以分别设置是否显示译文。

另外三种预设带有运镜效果。「空间」用当前封面为星空着色。「暮海」用衬线字搭配海上落日，默认隐藏线条。「棱镜」用粗体字搭配折射光，默认显示线条、隐藏光点。

预览时线条铺满卡片，歌词留在标题和底栏之间。全屏时歌词与线条可移到屏幕边缘，阅读时避开顶栏和播放控件。启用线条后，首句从右侧移入时，线条向两端展开。暂停或切换预览和沉浸播放会保留动画进度。歌曲播完后线条收起。

「雾光」默认保留末句，歌曲播完后再淡出。空间运镜预设默认在末句唱完后向左移出歌词。单句模式下可在「布局 → 保留末句」切换，或设置 [`holdLastLine: true`](doc/api.md#保留末句)。逐字高亮仍按原时间结束。

给银幕预设设置 `camera: const LyricCamera.spatial()` 即可启用运镜。将 `LyricView` 放在 `Scaffold.body`，在 `sceneBuilder` 中用 `Stack` 把控件叠在歌词上。用预设的上下内边距给控件留出空间。若只想让线条铺满屏幕，可以单独约束传入的 `lyrics`。

```dart
LyricView(
  controller: controller,
  preset: LyricPresets.cinema.copyWith(
    camera: const LyricCamera.spatial(),
    padding: const EdgeInsets.fromLTRB(28, 56, 28, 144),
  ),
  sceneBuilder: (context, lyrics) => Stack(
    fit: StackFit.expand,
    children: [
      lyrics,
      SafeArea(child: Align(alignment: Alignment.bottomCenter, child: controls)),
    ],
  ),
)
```

在「动效」→「空间线条」中可以调整[颜色、粗细、透明度和光点](doc/api.md#lyriccamera)。点击播放器右上角的星形按钮可以隐藏线条，保留运镜和已选样式。应用中将 `showLines` 设为 `false` 即可隐藏线条。

```dart
final textOnly = LyricPresets.cinema.copyWith(
  camera: const LyricCamera.spatial(showLines: false),
);
```

### 让歌词逐句翻转

Studio 的「滚筒」默认选择「仅当前句」。当前句静止时保持平整。切句时，原文、折行和译文一起翻转。在「动效 → 滚筒切句 → 滚筒曲率」中，默认的 100% 对应 `LyricEdgeTransform(cylinderCurvature: 1)`。曲率越高，翻转时字高压缩越明显。调到 0% 可关闭翻转。

调节「进入时长」和「退出时长」可改变翻转速度，滚筒预设两项均为 440 毫秒。想让新旧两句在交接时离得更远，可调大「布局 → 行间留白」。详见 [Dart 示例](doc/api.md#3d-变换)。

### 调整滚动预设

任意滚动预设都能用 [`edgeTransform`](doc/api.md#3d-变换) 调节整块歌词的左右透视。所有歌词行、译文和倒计时都绕视图中央的竖直轴旋转相同的角度（`rotateY`）。X、Z 轴旋转、横移和缩放随每行到锚点的距离变化。

将「滚筒」切到「布局 → 多行列表」，整列歌词会绕同一个圆筒滚动。字高和行距在上下两端一起压缩。「动效 → 3D 变换」中的滚筒曲率为 100% 时，筒的直径等于歌词区高度。

还可以对比「消失点」和「折扇」。前者让整面歌词侧倾，各行错开滚动。后者让歌词从右侧呈扇形展开。

下面的示例将 Studio「3D 曲面」的变换应用到苔原预设。锚点上下两侧的歌词逐渐倾斜、缩小并向左收拢。第二种写法让歌词整体倾斜 35°，左近右远，同时关闭逐行的平面旋转。

```dart
final curve = LyricPresets.moss.copyWith(
  edgeTransform: const LyricEdgeTransform(rotateZ: 13, offsetX: -28, scale: .68),
);
final tilted = curve.copyWith(
  edgeTransform: curve.edgeTransform.copyWith(rotateY: 35, rotateZ: 0),
);
```

传入 `const LyricEdgeTransform()` 即可清除所有 3D 变换。单句模式只使用其中的 `cylinderCurvature`。系统开启「减少动态效果」时，视图会跳过 3D 变换和镜头运动。

横屏预览时，「黑胶」仍沿唱片排列歌词。其他滚动预设启用 `edgeTransform` 后，若预览空间足够，默认左侧显示封面、歌名和歌手，右侧显示歌词。交换左右只在双栏预览中反转 `rotateY`、`rotateZ` 和 `offsetX` 的符号，草稿和导出代码保持原样。歌曲没有封面时不分栏。接入项目时，封面和背景由应用提供。

还可以用 `copyWith` 给极光加上切句回弹效果，让当前句停在距顶部 40% 的位置，并在用户停止浏览 5 秒后恢复跟随。

```dart
final myPreset = LyricPresets.aurora.copyWith(
  lineTransition: LyricLineTransitions.spring,
  activeAnchor: const LyricAnchor.fraction(
    .4,
    target: LyricAnchorTarget.mainText,
  ),
  resumeDelay: const Duration(seconds: 5),
);
```

把快速上手示例中的 `preset: LyricPresets.appleMusic` 换成 `preset: myPreset` 即可预览。更多选项见[预设参数](doc/api.md#lyricpreset)、[切句动画](doc/api.md#播放切句与效果组合)和[自定义选句按钮](doc/api.md#builder-上下文)。

## 歌词格式与时间

**flutter_lyric 4.2.0** 默认识别 9 种格式，包括 LRC、Enhanced LRC、ESLRC、SPL、QRC、YRC、明文 KRC、LYS 和 LYL。还可以按需启用 TTML。

已有歌词文本时，直接调用 `controller.load(text, translation: translationLrc)`。只需要解析结果时，用 `LyricDocument.parse` 就能读取原文、译文和逐字时间。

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

普通 LRC 中时间戳相同的两行默认分别保留。如果第二行是译文，请指定 `SplParser()`。更多示例见[格式识别规则](doc/api.md#文档与解析)。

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

[MIT](LICENSE)
