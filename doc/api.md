# 5.0.0 API

只从 `package:flutter_lyric/flutter_lyric.dart` 导入公开 API。`src/` 下的渲染器、排版缓存和视图会话属于[内部实现](rendering.md)。

## 参数划分

| 所属 | 内容 | 生命周期 |
| --- | --- | --- |
| `LyricController` | 歌词文档、播放位置、校准偏移、播放器 source | 应用创建并 dispose，可连接多个视图 |
| `LyricView` | controller、viewId、业务事件、preset 入口 | 每个视图独立滚动、选择、吸附、恢复 |
| `LyricPreset` | 模式、文字、布局、高亮、动画、交互规则、展示 builder | 不可变，可复用、整体替换、copyWith 微调 |
| `LyricPresetScope` | 子树默认预设 | 完整值继承，不逐字段隐式合并 |

## LyricView

```dart
const LyricView({
  Key? key,
  required LyricController controller,
  LyricPreset? preset,
  Object? viewId,
  Widget Function(BuildContext context, Widget lyrics)? sceneBuilder,
  ValueChanged<LyricLineDetails>? onLineTap,
  ValueChanged<LyricLineDetails?>? onSelectionChanged,
  ValueChanged<bool>? onFollowChanged,
});
```

- 使用 `SizedBox` / `Expanded` 提供有界宽高；View 本身不接收 width / height。
- `sceneBuilder` 可将歌词放在局部区域，让[空间线条](#lyriccamera)铺满整个 `LyricView`。默认线条和歌词共用一个视口。
- 预设优先级：显式 preset → 最近的 Scope → `LyricPresets.aurora`。
- 自动 viewId 在 State 生命周期内稳定；显式 ID 在同一个 Controller 内必须唯一，重复抛出 `StateError`。
- `onSelectionChanged(null)` 表示清空选择；同一行的滚动、动画、几何更新不会重复触发此回调。拖动或布局期间如果选中行在回调派发前再次变化，回调只报告最新选中行。
- `onFollowChanged` 仅在跟随状态改变时通知，不发送初始状态。
- 处于跟随状态的滚动视图回到首句之前时，若没有倒计时，视图会回到初始滚动位置。在这段前奏中浏览歌词后调用 `resumeFollow` 也会回到该位置。
- 点击只有在 `interactive` 为 true 且绑定 `onLineTap` 时才派发。可在回调中调用播放器的 seek 方法。`resumeOnTap` 决定派发后该视图是否恢复跟随。
- 单句模式下，空白行和隐藏译文后没有可见文字的行不会响应点击，仍在退场的可见歌词可以点击。
- 切换预设保留播放位置。切换为 activeLine 或关闭 interactive 时清空选择并恢复跟随。
- 替换 Controller 或 viewId 时重新建立独立视图会话。`clear` / `loadDocument` 清空各视图选择并恢复跟随。

## LyricPreset

`LyricPreset` 和各组配置都是 `final class`，可用 `const` 构造。所有参数均可选。自定义样式可以组合已有预设，也可以用 `copyWith` 修改其中一组。直接传新配置会替换整组，想保留同组的其他字段时使用该组的 `copyWith`。

| 分组 | 类型 | 用途 |
| --- | --- | --- |
| `text` | `LyricTextConfig` | 字体、选中色、译文显隐 |
| `layout` | `LyricLayoutConfig` | 对齐、间距、锚点、换行 |
| `motion` | `LyricMotionConfig` | 滚动、切句、行间和逐字动效 |
| `effects` | `LyricEffectsConfig` | 高亮、渐隐、模糊、[滚筒](#3d-变换)和[相机](#lyriccamera) |
| `interaction` | `LyricInteractionConfig` | 手势、吸附和恢复跟随 |

| 参数 | 类型 | 默认值 / 语义 |
| --- | --- | --- |
| `displayMode` | LyricDisplayMode | scrollable；activeLine 仅显示当前歌词条目，可换行并包含翻译 |
| `holdLastLine` | bool | false，单句模式可在尾奏中[保留末句](#保留末句) |
| `countdown` | LyricCountdown | 默认预览前奏和间奏后的歌词，滚动列表显示圆点 |
| `emptyBuilder` | WidgetBuilder? | null；无文档、空列表、activeLine 尚未开始时显示 |
| `selectionBackgroundBuilder` | LyricSelectionBuilder? | null；在歌词后方，IgnorePointer |
| `selectionForegroundBuilder` | LyricSelectionBuilder? | null；在歌词前方，可交互 |
| `text.textStyle` | TextStyle | fontSize: 14，合并 DefaultTextStyle |
| `text.activeTextStyle` | TextStyle | fontSize: 18，合并已解析 textStyle |
| `text.translationTextStyle` | TextStyle | fontSize: 12，合并已解析 textStyle，支持用 `color` 或 `foreground` 设置译文颜色 |
| `text.translationInheritsTextStyle` | bool | true；false 时翻译直接继承环境样式，Apple Music 为 false |
| `text.activeTranslationTextStyle` | TextStyle | 空样式，合并已解析 translationTextStyle；允许完整字体微调 |
| `text.selectedTextColor` | Color? | null，回退到当前行颜色 |
| `text.selectedTranslationTextColor` | Color? | null，回退到当前翻译颜色 |
| `text.showTranslation` | bool | true，关闭后仅当前视图隐藏译文及其间距 |
| `layout.textAlign` | TextAlign | center，控制段落内换行的对齐 |
| `layout.contentAlignment` | LyricContentAlignment | center；start / end 按 Directionality 解析 |
| `layout.padding` | EdgeInsetsGeometry | horizontal: 20；首尾锚点空间自动计算 |
| `layout.lineSpacing` | double | 20，控制列表行间距或单句滚筒交接时的留白 |
| `layout.translationSpacing` | double | 5 |
| `layout.activeAnchor` | LyricAnchor | fraction(.5)，lineCenter |
| `layout.selectionAnchor` | LyricAnchor | fraction(.5)，lineCenter |
| `layout.layoutMode` | LyricLayoutMode | dualStyle；fixed 用当前样式统一测量，切句不改变折行 |
| `motion.scrollAnimation` | LyricScrollAnimation | fixed(240ms, easeOutCubic) |
| `motion.lineTransition` | LyricLineTransition | 进入 / 退出各 200ms，easeIn / easeOut |
| `motion.lineMotion` | LyricLineMotion | 同步；delay/maxDelay/maxLag 控制错位，waveAmplitude/waveDuration 控制波浪 |
| `motion.wordEffects` | LyricWordEffects | 默认关闭上弹、悬浮和时间模拟，可独立复用 |
| `motion.jumpScrollThreshold` | double? | null；大于此视口高度倍数时直接定位，Apple Music 为 1 |
| `effects.highlight` | LyricHighlight | none |
| `effects.edgeFade` | LyricEdgeFade | pixels(top: 32, bottom: 32) |
| `effects.distanceBlur` | LyricDistanceBlur | maxSigma: 0；按焦点距离增加 blur，whenBrowsing 决定浏览时是否保留 |
| `effects.camera` | LyricCamera | none，单句模式可开启空间运镜 |
| `effects.edgeTransform` | LyricEdgeTransform | 默认无变换，适用于列表透视和单句滚筒 |
| `interaction.interactive` | bool | true；关闭用户拖动和行点击 |
| `interaction.selectionSnapMode` | LyricSelectionSnapMode | afterScroll；也可 none / onDragPause |
| `interaction.selectionSnapDelay` | Duration | 320ms |
| `interaction.resumeDelay` | Duration? | 3s；null 永不自动恢复 |
| `interaction.resumeOnTap` | bool | true |

`copyWith` 中 null 表示保留。以下示例用 clear 标记清除可空属性。

```dart
preset.copyWith(
  text: preset.text.copyWith(
    clearSelectedTextColor: true,
    clearSelectedTranslationTextColor: true,
  ),
  motion: preset.motion.copyWith(clearJumpScrollThreshold: true),
  interaction: preset.interaction.copyWith(clearResumeDelay: true),
  clearEmptyBuilder: true,
  clearSelectionBackgroundBuilder: true,
  clearSelectionForegroundBuilder: true,
);
```

同一个属性同时传值与 clear 标记会抛 `ArgumentError`。预设按值比较；builder / 自定义动画回调按函数相等性比较。时间与距离不能为负；fraction 范围为 0…1。构造器的数值断言与使用时的时长校验会拒绝无效参数。

吸附和恢复计时独立：afterScroll 等滚动停止后开始吸附倒计时；onDragPause 也允许拖动停顿时吸附；手指仍在拖动中时直接校正位置，以保留当前手势，松手后的吸附使用 scrollAnimation。resumeDelay 从本次浏览停止后计时。若恢复先发生，会取消尚未执行的吸附。新的手动交互重新开始计时。

### 按组修改

在银幕预设上隐藏译文，保留末句。以下设置保留了原有的字体和切句效果。

```dart
const base = LyricPresets.cinema;
final lyricsOnly = base.copyWith(
  text: base.text.copyWith(showTranslation: false),
  holdLastLine: true,
);
```

### 内置预设

组件库内置以下三种预设。每种都是 `const LyricPreset`，可用 `copyWith` 调节。

| 预设 | 文字与布局 | 高亮与动效 |
| --- | --- | --- |
| `LyricPresets.aurora`（极光，默认） | 居中，正文 23 / 当前句 28，主句锚点 50% | 薄荷绿至淡紫渐变，切句时平滑调整字号，550ms 滚动 |
| [`LyricPresets.appleMusic`](#apple-music-预设) | 起始侧对齐、固定折行、32px 主句、38% 锚点 | 错位、波浪、距离模糊、2px 上弹、±0.5px 悬浮 |
| `LyricPresets.cinema`（银幕） | 仅当前条目，当前句 32 / 译文 14，译文间距 18 | 暖色逐字高亮，雾化对焦与交叉淡出；无滚动、无边缘淡出，默认不可交互 |

所有预设面向深色背景，背景由应用提供，不包含 demo 的舞台装饰或播放器。旧的 `leading` / `centered` / `singleLine` 名称已移除。想跟随应用文字主题可以从 `const LyricPreset()` 开始，其构造器默认值保持不变。

### 示例样式与导出

[Lyric Studio](../example/README.md) 包含上述 3 个内置预设和 [17 种示例样式](../example/lib/demo_presets.dart)。点击「复制配置」，内置预设会导出 `LyricPresets` 引用，并用 `copyWith` 应用修改。示例样式会导出独立的 `LyricPreset` 构造代码，满足常量条件时使用 `const`。两种导出都只依赖 Flutter 和组件库的公开 API。

如需复用苔原、瀑布、跃动、浮游和[雾光](#雾光切句)，也可以把 [`example_presets.dart`](../example/lib/example_presets.dart) 复制到自己的项目中，导入该文件后使用 `ExamplePresets.moss` 等常量。

可用「滚筒」「消失点」「折扇」分别观察 [3D 变换](#3d-变换)的单句翻转、整体侧倾和逐行旋转，也可用「空间」「暮海」「棱镜」体验单句[空间运镜](#lyriccamera)。舞台背景由应用提供。

「黑胶」用 [VinylStage](../example/lib/vinyl_record.dart) 在左侧露出唱片直径的 2/3。唱片按 `controller.position` 每 24 秒转一圈，暂停时停转，跳转后同步角度。歌词通过左内边距留出唱片位置，`edgeTransform.offsetX` 让上下各行沿盘缘向左收拢。复用时把导出的配置传给 `VinylStage`，它会根据可用宽高调整内边距和弧度。

「黑胶」使用 `edgeTransform.rotateFade` 让渐隐方向跟随歌词。滚动时，渐隐边界与各行歌词平行，行首和行尾一起淡出。正文和译文共用同一渐隐，以较宽的一行为准。`edgeFade` 的像素和比例设置都生效。单句模式、`rotateZ` 为零或系统开启「减少动态效果」时，渐隐边界保持水平。

## LyricCountdown

满足时长条件的前奏和间奏共用一套预览规则。**播放前只预览歌词，圆点不占位。** 开始播放后，滚动列表默认显示圆点和下一句，单句模式默认只预览下一句。

- 接入 `LyricProgressSource` 时，播放器首次报告 `isAdvancing == true` 后才会显示圆点。此前拖动进度条或等待缓冲都不会触发圆点。播放后暂停保留当前画面，切换预设或视图也会保留播放状态。重新加载歌词或更换进度源后重新判断。
- 手动设置时间时，原始 `controller.position` 大于 0 才会显示圆点。回到 0 时隐藏。歌词时间偏移只影响预览内容和倒计时进度。

`preset.showsCountdownDots` 表示当前显示模式是否允许绘制圆点。要给单句模式加上圆点，可以保留原预设的样式。

```dart
const base = LyricPresets.cinema;
final withDots = base.copyWith(
  countdown: base.countdown.copyWith(showDotsInActiveLine: true),
);
```

`LyricPreset.countdown` 默认是 `const LyricCountdown()`。配置参与预设的值比较和 `copyWith`。

| 参数 | 默认值与作用 |
| --- | --- |
| enabled | 默认 true。设为 false 或使用 `const LyricCountdown.none()` 会同时关闭预览和圆点 |
| showDotsInActiveLine | 默认 false。设为 true 会在单句模式的预览歌词上方显示圆点，仍受 `enabled` 控制 |
| dotCount | 默认 3 个。正整数，各点均分消退总时长 |
| dotDuration | 默认 3 秒。整组圆点消退总时长，必须为正，也是开启预览所需的最短空白时长 |
| breathDuration | 默认 0，关闭呼吸。正值指定逐点消退前加强呼吸的时长，更早的等待阶段使用轻呼吸 |
| direction | 默认 `startToEnd`，跟随文字方向。`leftToRight` 和 `rightToLeft` 指定消退方向，不改变内容对齐。内置和 Studio 预设均使用 `rightToLeft` |
| dotSize / dotSpacing | 默认 8 / 8，分别为直径与水平间距，单位为逻辑像素 |
| color | 默认 null，沿用解析后的当前句文字颜色。内置预设提供主题色 |
| inactiveColor | 默认 null，取圆点亮色不透明度的 20% |
| height / spacing | 默认 24 / 16，分别为圆点行高和距下一句的留白。放不下时等比缩小 |

空白区间 `[gapStart, gapEnd)` 至少要有 `dotDuration`。刚好够时直接进入逐点消退。

- 无可见署名的前奏从歌词时间 0 开始预览首句。间奏从上一句唱完开始预览下一句。有可见署名时先展示署名，直到 `max(gapStart, gapEnd - dotDuration - breathDuration)` 才开始预览首句。
- 开启呼吸时，圆点先一起轻微呼吸，周期为 2.4 秒。消退前的 `breathDuration` 内加强呼吸，周期为 1.6 秒。空白时长不足时优先保留完整的消退时间。
- 从 `gapEnd - dotDuration` 开始逐点消退，下一句开始时圆点消失。暂停时保持当前画面，跳转时按目标时间更新。减少动画或关闭 `TickerMode` 时跳过呼吸。

预览期间视图的 `activeIndex` 为 -1，焦点和读屏文本指向下一句。Controller 的激活行和播放时间保持原样。单句模式复用预览段落，到开唱时原位高亮，跳过重复入场。预览期间不显示 `emptyBuilder`。

滚动模式仅在显示区间内为圆点留出行高，隐藏后不占位。跟随播放时，预览的下一句保留普通文字颜色，跳过行过渡的淡化和模糊。圆点沿用歌词滚动与排版过渡，跟随到 `activeAnchor`，并与下一句共用行位移与波浪动画。水平位置沿用 `contentAlignment` 和方向性边距。手动浏览时圆点随歌词滚动，恢复跟随后回到锚点。

空白检测使用歌词时间轴。从 0 到第一条非空歌词可形成前奏。间奏从有效的 `LyricLine.end` 与已知词尾中较晚的时间开始，原始行时间保持不变。倒计时与高亮按同一顺序推算缺失的词尾，依次尝试紧邻的下一个词起点、当前行尾和跳过同起点行后的下一行起点。仅采用晚于这个词起点的时间，均无效时该词在起点即结束。普通 LRC 需用空白条目标记间奏。重叠或同时间戳的歌词要等所有已知演唱时段结束。纯空白文档和最后一句之后不倒计时。

当 `text.showTranslation` 为 `false` 时，当前视图把仅有译文的行当作空白时间戳，倒计时指向下一句可见歌词。切换译文立即生效，不改变 Controller 的激活行或其他视图的倒计时。

多行共用一个时间戳时，单句模式与 Controller 一样只选最后一行。若该行没有可见文字，倒计时会跳过这个时间戳。滚动列表仍可显示同一时间戳的其他歌词，倒计时指向其中第一条非空行。两种模式都会保留已知的演唱时段，避免在演唱结束前开始倒计时。

通过 `LyricDocument.vocalStart` 指定首句正文起点后，前奏从 0 算到正文开始，包含署名占用的时间。倒计时开始前正常跟随署名。只有当前视图能显示的署名才会推迟预览，空时间戳和隐藏的译文不会占用首屏。

以 Studio 的《Beyond the Mirror》和「极光」预设为例，首句在 0 秒开始预览，10.615 秒开始高亮。间奏从 70.310 秒开始预览下一句。三个圆点先轻微呼吸，79.980 秒加强呼吸，81.580 秒开始从右往左逐个变暗，84.580 秒消失，歌词开始高亮。

定位首句时允许开始时间比提示早至多 9 毫秒，以兼容 LRC 导出的厘秒截断；倒计时结束对齐该句实际时间戳。没有后续非空正文行时不生成倒计时，开唱点为 0 时没有前奏。后续间奏按正文结束时间检测；省略 `vocalStart` 时从第一条非空歌词检测。文档 offset 与 Controller.timeOffset 同时生效。

清除 nullable 样式字段使用 `clearColor` / `clearInactiveColor`，同一属性不能同时传值与清除标记。Studio 可导出全部圆点配置。倒计时不提供 Widget builder 或独立圆点 Widget。

旧的 `LyricCountdownMode`、`minimumGap`、`leadIn`、`showIntro` / `showInterludes`、`extraDuration` 已移除。原每点一秒配置可改为 `dotDuration: Duration(seconds: dotCount)`，原额外等待改为 `breathDuration`。

## 小型值对象

```dart
const LyricAnchor.fraction(double position,
    {LyricAnchorTarget target = LyricAnchorTarget.lineCenter});
const LyricAnchor.pixels(double position,
    {LyricAnchorTarget target = LyricAnchorTarget.lineCenter});
// target: mainText / translationText / lineCenter，均对齐对应区域中心。
// 没有翻译时 translationText 回退到主文本中心。

const LyricHighlight.none();
const LyricHighlight.solid(Color color, {double tailFadeWidth = 0});
const LyricHighlight.gradient(LinearGradient gradient, {double tailFadeWidth = 0});

const LyricEdgeFade.none();
const LyricEdgeFade.pixels({double top = 0, double bottom = 0});
const LyricEdgeFade.fraction({double top = 0, double bottom = 0});
// 上下渐隐范围重叠时按比例缩小；none 不创建遮罩层。

const LyricScrollAnimation.none();
const LyricScrollAnimation.fixed({
  Duration duration = const Duration(milliseconds: 240),
  Curve curve = Curves.easeOutCubic,
});
LyricScrollAnimation.byDistance({
  required Map<double, Duration> durations,
  Duration duration = const Duration(milliseconds: 240),
  Curve curve = Curves.easeOutCubic,
});
const LyricScrollAnimation.custom(LyricScrollAnimationResolver resolver);
// resolver 接收绝对像素距离，返回 LyricAnimation(duration: ..., curve: ...)。
// byDistance 防御性复制并排序，使用不大于距离的最大阈值；无匹配时用 duration。

const LyricLineTransition.none();
const LyricLineTransition({
  Duration enterDuration = const Duration(milliseconds: 200),
  Duration exitDuration = const Duration(milliseconds: 200),
  Curve enterCurve = Curves.easeIn,
  Curve exitCurve = Curves.easeOut,
});
```

## 播放切句与效果组合

`scrollAnimation` 决定列表的滚动方式，`lineMotion` 在滚动位置上叠加每行延迟和波浪，`lineTransition` 控制切句时的行状态过渡。

`wordEffects` 控制段落内的字词运动，`highlight` 控制点亮。`wordEffects.floatMode` 默认为 `LyricFloatMode.highlighted`，只让高亮已到达的字素簇悬浮，随该字符的高亮进度柔和启用；尚未高亮及未匹配逐字时间的字符不悬浮。设为 `LyricFloatMode.all` 可让当前句全部文字悬浮，关闭高亮后也保留此效果。没有逐字时间且未模拟时，当前句整句高亮并悬浮。两种模式均不改变逐字上弹。

两种布局都按视图的文字方向解析 `LyricHighlight.gradient` 中的 `AlignmentDirectional`。在固定布局或启用逐字效果时，渐变覆盖整个歌词段落，包括折行。高亮按词时间推进，渐变在词与词之间保持连续。

```dart
const base = LyricPresets.appleMusic;
final preset = base.copyWith(
  motion: base.motion.copyWith(
    lineTransition: const LyricLineTransition.effects([
      LyricLineEffect.slide(Offset(24, 8)),
      LyricLineEffect.scale(.9),
      LyricLineEffect.fade(.3),
      LyricLineEffect.blur(2),
    ], enterDuration: Duration(milliseconds: 300),
       exitDuration: Duration(milliseconds: 200)),
  ),
);
```

### 3D 变换

单句模式下，`cylinderCurvature` 让主句、折行和译文一起翻转。静止时文字保持平整。`lineSpacing` 控制交接时的留白，`lineTransition` 控制速度。选择 `none`、雾光或空间运镜时跳过滚筒切句。

```dart
const reel = LyricPreset(
  displayMode: LyricDisplayMode.activeLine,
  layout: LyricLayoutConfig(layoutMode: LyricLayoutMode.fixed, lineSpacing: 32),
  motion: LyricMotionConfig(
    lineTransition: LyricLineTransition(
      enterDuration: Duration(milliseconds: 440),
      exitDuration: Duration(milliseconds: 440),
      enterCurve: Curves.easeInOut,
      exitCurve: Curves.easeInOut,
    ),
  ),
  effects: LyricEffectsConfig(edgeTransform: LyricEdgeTransform(cylinderCurvature: 1)),
);
```

滚动模式下，歌词、译文和倒计时共用一个筒面。自动跟随时 `activeAnchor` 正对读者，手动浏览时改用 `selectionAnchor`。曲率为 1 时筒的直径等于视图高度。上下边缘的字高和行距随曲面压缩，文字宽度保持不变。列表还可叠加逐行变换和整体侧倾。

| 参数 | 默认值 | 范围 | 方向和效果 |
| --- | --- | --- | --- |
| `cylinderCurvature` | 0 | 0 到 2 | 0 关闭滚筒。正值控制单句翻转时的纵向压缩，在列表中表示视图高度与筒直径之比 |
| `rotateX` | 0° | −75° 到 75° | 绕水平轴翻转。正值让远离锚点的一边向后翻，负值让它向前翻 |
| `rotateY` | 0° | −60° 到 60° | 整体左右倾斜。正值左近右远，负值右近左远 |
| `rotateZ` | 0° | −30° 到 30° | 逐行在平面内旋转。正值让锚点下方的行顺时针转，上方逆时针转，负值相反 |
| `rotateFade` | `false` | `true` 或 `false` | 让顶部和底部渐隐随每行的 `rotateZ` 旋转 |
| `offsetX` | 0 | 任意有限的逻辑像素值 | 上下各行同向横移，负值向左，正值向右。偏移过大可能让文字超出视图 |
| `scale` | 1 | 0.5 到 1 | 等比缩放，0.8 表示缩至原尺寸的 80% |

以向下为正，令 `t = clamp(2 × 行到锚点的垂直距离 / 视图高度, -1, 1)`。`rotateX` 和 `rotateZ` 乘以 `t`，横移乘以 `t²`，缩放按 `|t|` 从 1 线性变化到 `scale`。Studio 的「3D 曲面」使用 `const LyricEdgeTransform(rotateZ: 13, offsetX: -28, scale: .68)`。锚点下方四分之一视图高度处的行顺时针转 6.5°、左移 7 个逻辑像素、缩至 84%。

```dart
// 只让外侧边缘向后翻。
const base = LyricPresets.aurora;
final tilt = base.copyWith(
  effects: base.effects.copyWith(edgeTransform: const LyricEdgeTransform(rotateX: 30)),
);
// 叠加横移，保持原来的翻转角度。
final arc = tilt.copyWith(
  effects: tilt.effects.copyWith(
    edgeTransform: tilt.effects.edgeTransform.copyWith(offsetX: -16),
  ),
);
```

`edgeTransform.mirrored()` 返回左右镜像的配置，只反转 `rotateY`、`rotateZ` 和 `offsetX` 的符号。传入 `const LyricEdgeTransform()` 可恢复默认值，此时 `isIdentity` 为 true。

只有滚动模式且 `edgeTransform.isIdentity` 为 false 时，`preset.hasPerspective` 才为 true。单句滚筒的 `hasPerspective` 仍为 false。`MediaQueryData.disableAnimations` 为 true 时，两种模式都跳过 3D 变换，保留预设值。

### LyricCamera

单句模式下启用 `LyricCamera.spatial()` 后，歌词、译文和线条共用镜头。`preset.hasCamera` 为 true 时，镜头接管切句。设置 `showLines: false` 仅隐藏线条，设置 `camera: const LyricCamera.none()` 则恢复原来的切句动画。

```dart
const base = LyricPresets.cinema;
final spatial = base.copyWith(
  effects: base.effects.copyWith(camera: const LyricCamera.spatial()),
);
final effects = spatial.effects;
final textOnly = spatial.copyWith(
  effects: effects.copyWith(camera: effects.camera.copyWith(showLines: false)),
);
final styled = spatial.copyWith(
  effects: effects.copyWith(
    camera: effects.camera.copyWith(
      lineColor: const Color(0xFF90E9EE),
      lineWidthFactor: 1.5,
      lineOpacity: .7,
      showLineLights: false,
    ),
  ),
);
```

| 线条参数 | 默认值 | 效果 |
| --- | --- | --- |
| `lineColor` | `null` | 跟随当前句的文字颜色和透明度。指定颜色后可用 `copyWith(clearLineColor: true)` 恢复跟随 |
| `lineWidthFactor` | `1` | 在远近透视计算后按倍率调整线宽，取有限正数 |
| `lineOpacity` | `1` | 线条和光点的不透明度倍率，范围 0 到 1，与颜色的透明度相乘 |
| `showLineLights` | `true` | 显示近处线条上的发光点 |

镜头根据 `controller.effectivePosition` 和歌词时间戳连续推近、拉远、横移或升降。下一句从歌词区边缘进入，到达时间戳时两句同时可见，随后上一句从另一侧移出。视图只在边缘裁剪，保留整句的不透明度以及逐字高亮。当前句和译文保持完整，背景线条仍可铺满屏幕。

没有倒计时时，首句或空行后的歌词从右侧移入。多行共用时间戳时，镜头只看上一个时间戳的最后一行来判断前一句是否为空。入场最多用 500 毫秒，且不超过这一句显示时长的三分之一。若后面有间奏预览，当前句的显示时长只算到预览开始。

短句切换时，两句会靠得更近。前后任一句的显示时间不足 300 毫秒，或中间有空行、倒计时时，视图会跳过双句切换。

开头 300 毫秒内至少有三句可见歌词开始时，连续结束的极短署名共用开场画面。同一时间戳只看最后一行，空行和隐藏的译文不计入句数。末句仍会正常显示。

空间镜头按当前视图的译文显隐设置判断每一行是否可见。仅有译文的行在显示译文时参与切句，隐藏译文时按空行处理。退场起点取最后一句可见歌词的行尾和所有有效词尾中的最晚时间。这个时间必须晚于行首，也要晚于所有缺少结束时间的词的起点。

无法确定退场起点时，视图会多保留末句 4 秒。普通 LRC 从行首计时。若有词只标了起点，则从行首和这些起点中最晚的时刻计时。例如末词在第 5 秒开始且没有结束时间，视图会在第 9 秒开始退场。若更早遇到尾部空行，则在第一个空行处开始退场。若紧随末句的时间戳同时包含歌词和排在最后的空行，则保留原来的行间隔，不受 4 秒上限影响。

开启 `simulateTiming` 时，若普通 LRC 用尾部空行标记结束，末句的模拟高亮会在退场开始时完成。例如末句在第 6 秒开始，空行在第 26 秒开始，高亮会在第 10 秒完成。开启 `holdLastLine` 后，高亮会持续到第 26 秒。没有行尾和后续时间戳的末句仍整句高亮。

歌词和译文用 750 毫秒向左移出，尾奏期间线条继续跟随播放进度。若尾部空行早于末句的退场起点，控制器可先进入空行，视图仍保留末句，正在进行的入场或双句切换也会继续。点击始终指向画面上可见的歌词。

使用 `spatial.copyWith(holdLastLine: true)` 可以跳过末句退场。镜头和线条继续运动，文字和译文留在画面中。

接入 `LyricProgressSource` 时，线条与光点在首次播放前隐藏，拖动进度条也不会触发进场。开始播放后，线条用 700 毫秒依次向两端展开。暂停或缓冲时，歌词、线条和光点停在当前帧。暂停时临时隐藏页面或拖入倒计时，返回后会保留线条的展开进度。恢复播放会从暂停时的进度继续展开。

`isAdvancing` 为 false 时，视图无法区分暂停和自然播完。收到播放器的结束事件后，可像[示例播放器](../example/lib/spatial_player.dart)一样临时将 `camera.showLines` 设为 false，让线条用 500 毫秒收起。切换布局时，给两种布局中交替出现的 `LyricView` 使用同一个 `GlobalKey` 和控制器，即可保留动画进度。并排展示的视图需要各自独立的键。

仅用 `setPosition` 手动更新时间时，视图没有播放状态信号。零进度隐藏线条，之后跟随歌词的入场进度绘制，同一时刻的画面保持一致。

前奏和间奏[预览](#lyriccountdown)期间，下一句和译文随镜头移动，背景线条继续运动。开启 `showDotsInActiveLine` 后，圆点随歌词一起移动。圆点的光晕按设定的方向逐个变暗，整组圆点在开唱前最多用 240 毫秒淡出。到达歌词时间戳时，下一句在原位开始高亮。关闭 `showLines` 或 `showLineLights` 不影响倒计时。

系统开启「减少动态效果」或关闭 `TickerMode` 时，视图跳过运镜。若开启圆点，圆点在下一句上方按原节奏变暗。如果圆点、歌词和译文超过上下内边距之间的可用高度，视图会等比缩小整组内容，点击区域同步调整。未开启 `holdLastLine` 时，末句在退场起点直接隐藏，读屏和点击区域同步移除。

要让线条铺满屏幕，把背景放在 `LyricView` 下方，再用 `sceneBuilder` 布局播放器。线条绘制在 builder 返回的内容下方，所以请让需要透出线条的区域保持透明。

```dart
Widget spatialPlayer(LyricController controller, Widget controls) => Scaffold(
  backgroundColor: const Color(0xFF081325),
  body: LyricView(
    controller: controller,
    preset: LyricPresets.cinema.copyWith(
      effects: LyricPresets.cinema.effects.copyWith(camera: const LyricCamera.spatial()),
    ),
    sceneBuilder: (context, lyrics) => SafeArea(
      child: Column(
        children: [
          Expanded(child: lyrics),
          controls,
        ],
      ),
    ),
  ),
);
```

在 builder 中只放一次传入的 `lyrics`，并给它有限的宽高。上例用 `Column` 将歌词、译文、倒计时和手势都限制在控件上方。

要让歌词与线条一起移到屏幕边缘，可像[沉浸播放器](../example/lib/spatial_player.dart)一样用 `StackFit.expand` 将控件叠在歌词之上。空间模式下，`preset.layout.padding` 的上下内边距为控件预留阅读空间，`activeAnchor` 相对于剩余高度计算。切句时，相邻歌词仍可穿过内边距，直到视口边缘才被裁剪。

### 独立切句预设

`LyricLineTransitions` 提供可直接复用的 `const LyricLineTransition`。
`copyWith` 调整时长和曲线会保留原轨迹；切句不会修改列表滚动或逐字效果。

| 配置 | Studio 名称 | 运动方式 |
| --- | --- | --- |
| `rise` | 轻盈浮升 | 从下方轻升并放大到位 |
| `paper` | 纸页滑入 | 横向移动先行，透明度稍后跟上 |
| `spring` | 弹簧回落 | 放大超过目标，二次回弹后收稳 |
| `orbit` | 弧光掠入 | 新旧句沿相反方向的二维弧线交接 |
| `pendulum` | 钟摆回落 | 三次逐渐减弱的横向摆动，相邻句反相 |
| `zoom` | 镜头推进 | 略大、虚焦的文字收进清晰平面 |
| `step` | 分段跃迁 | 水平方向三次短移动与停顿，保持上下行距，段间位置连续 |
| `drift` | 余韵漂移 | 缓慢斜向运动，退出方向反转 |
| `focus` | 雾化交叠（列表） | 略大的邻行缩小至正常尺寸并对焦，其他行保持可读 |
| `cinematic` | 雾化交叠（单行） | 新句由远及近，旧句缩小淡出。焦点先于淡入淡出完成交接，默认入场 440 毫秒、退场 400 毫秒 |
| `mist` | [雾光](#雾光切句) | 单句随播放时间对焦、回正并淡出，列表只淡化和模糊邻行 |

基础选项为 `none`、`classic`、`fade`、`scale`、`slide`、`blur`、`slideFade` 和
`appleMusic`。Studio 共展示 18 个选项。选择雾化交叠后，切换到多行列表会使用
`focus`，切回单行会使用 `cinematic`。预览和导出都保留与切换前默认值不同的时长和曲线。
直接使用库时，`cinematic` 适合 `activeLine`，其失活透明度为 0。

极光默认使用 `classic`，切句时平滑调整字号，保留居中排版和渐变高亮。要恢复 4.2 的弧线交接，可在 Studio 选择「弧光掠入」，或按[迁移指南](migration.md#built-in-presets) 设置 `orbit`。Apple Music 默认使用 `appleMusic`，银幕使用 `cinematic`。

示例样式「苔原」「瀑布」「跃动」「浮游」「雾光」分别使用 `rise`、`step`、`spring`、`drift`、`mist`。
Studio 中的「字刊」「霓虹」「来信」「频率」分别使用 `paper`、`zoom`、`pendulum`、`step`。

效果值定义失活状态；激活目标是 offset=0、scale=1、opacity=1、blurSigma=0。组合位移相加、缩放及透明度相乘、模糊按 `sqrt(sum(sigma²))` 合并。`effects` 列表应使用 const 或不可变列表。坐标先围绕内容对齐点缩放，再位移；透明度和局部模糊作用于主句、翻译组成的整行离屏层，sigma 使用行局部像素并随行缩放。距离模糊也按方差与行过渡模糊合并。颜色和高亮权重由 `activity`（0…1）插值。默认 `LyricLineTransition()` 保留双样式的尺寸过渡；`none()` 立即切换。用 `lineTransition.copyWith(...)` 调整时长/曲线可保留已有组合和回调。

滚动列表中的淡出值应大于 0，以保留其他行的可读性；`fade(0)` 会完全隐藏失活行，适合单行交叉淡出。浏览时模糊焦点平滑移向选中行，并消除焦点行的切句模糊；播放高亮仍跟随播放位置。选择变化和恢复跟随不会重启播放切句动画，自定义回调只作用于激活状态正在变化的行，其他行的排版位移单独插值。

自定义示例（`dart:math` 以 `math` 导入）：

```dart
final custom = LyricLineTransition.custom((context) {
  final state = LyricLineVisualState.lerp(
      context.from, context.to, context.progress);
  return LyricLineVisualState(
    offset: state.offset + Offset(16 * math.sin(math.pi * context.progress), 0),
    scale: state.scale,
    opacity: state.opacity,
    blurSigma: state.blurSigma,
    activity: state.activity,
  );
}, maxDisplacement: 16, maxBlurSigma: 0, maxScale: 1);
```

`LyricLineTransitionContext` 包含经过曲线变换的 progress、捕获的 from、目标 to、index、activeIndex、previousActiveIndex、entering、未应用行状态变换的 lineRect 和 viewportSize。回调必须纯净，不得写入播放器或 widget 状态。库负责时钟、裁剪、绘制、点击与选择，缓存同一帧的返回状态。进度端点直接采用 from/to；中途自定义输出必须有限，scale 必须为正。库将位移、缩放和模糊限制在声明范围及已捕获的起始范围内，将透明度/activity 限制在 0…1；越界效果不会无限扩大离屏层。

连续切句从当前视觉状态重新定向，退场逐字进度冻结在上次采样的位置。没有 seek 原因字段，因此所有播放索引变化使用同一策略，不猜测是否为自然播放或播放器 seek。点击调用业务回调，可触发行波浪；恢复跟随和主动定位复用同一滚动策略。超过 jumpScrollThreshold 时清除残留行间位移，直接定位。双样式模式保留两套字体的折行/行高变化；要求长句切换时完全保持段落几何时使用 fixed。

除空间运镜和雾光切句外，`activeLine` 使用带淡出的效果（失活 opacity < 1）或自定义回调时，每行从自身开始退场时计时，经过 `exitDuration` 后释放段落。连续切句不会延长其他行的退场时间。例如从第 0 行快速切到第 1 行再切到第 2 行，第 0 行的退场回调仍保留 `previousActiveIndex == 0` 和 `activeIndex == 1`，进度继续推进。要获取最新播放行，请读取 `controller.activeLineIndex`。

退场中切回旧句，会复用段落并从当前视觉状态重新入场。预览开始时会结束所有旧句的退场动画，开唱时直接高亮预览的歌词。Cinema 默认使用交叉淡出，退场完成后只保留当前条目。

单句模式的读屏文本跟随画面。预览期间读出下一句，末句完全退场后停止读出旧句。

开启 `MediaQueryData.disableAnimations` 或关闭 `TickerMode` 会收敛动画，悬浮时钟停止；上弹和雾光单句模式的悬浮使用播放时间，暂停时定格。其他悬浮使用视图时钟，暂停播放后仍可继续。

未启用逐字效果时不建立字素缓存；字词/字素分片按需复用已排版段落。普通帧不重新测量文字。CPU picture recording benchmark 不能验证 GPU 模糊、离屏层或悬浮合成的开销，实际设备仍需 profile。

### 保留末句

单句模式下，开启 `holdLastLine` 后，即使末句已唱完或播放器经过了末尾的空时间戳，视图仍显示最后一句可见歌词。中间的空行和间奏倒计时照常生效。逐字高亮使用原始时间，`controller.activeLineIndex` 仍可进入空行。共用控制器的多个视图可以各自设置此选项。

播放器负责通知歌曲播完。暂停、缓冲和自然播完都可能使 `isAdvancing` 变成 false。接入时请根据播放器的完成事件隐藏歌词，或像 [Studio](../example/lib/spatial_player.dart) 一样在播完后用 900 毫秒淡出。仅调用 `setPosition` 时，末句会一直保留到回拖、切歌或清空歌词。

### 雾光切句

在单句模式下，将 `motion.lineTransition` 设为 `LyricLineTransitions.mist` 即可启用雾光切句。要复用 Studio 中雾光的完整样式，可[导出或复制示例配置](#示例样式与导出)。普通 LRC 只需逐行时间戳。暂停时动画定格，跳转时直接显示目标时间对应的画面。

默认情况下，旧句在下一句开始前的 250 毫秒内虚化淡出。新句从自己的时间戳开始显现，约 420 毫秒后清晰，折行后的文字在入场的 780 毫秒内逐渐回正。短句会自动缩短过渡时间。播放开始时已经生效的首句直接清晰显示。

Studio 的雾光样式还配置了逐字悬浮。各行回正后，主句中的字仍会依次上下浮动，换行处也保持连续。它使用 `LyricFloatMode.all`，振幅为 1.6 逻辑像素，周期为 1570 毫秒，相邻字错开 105 毫秒。可在 Studio 的「动效」里调整「逐字悬浮」「悬浮周期」和「相邻字符延迟」。将 `motion.wordEffects.floatAmplitude` 设为 0 可以关闭悬浮。

遇到间奏预览，旧句会在下一句出现前淡出。Studio 的雾光样式开启了 `holdLastLine`，默认[保留末句](#保留末句)，尾奏期间文字继续悬浮。调成滚动列表后，歌曲播完仍可看到列表，开启交互后可继续浏览。

关闭 `holdLastLine` 后，如果末句之后没有其他条目，单句雾光会在行尾和所有有效词尾中最晚的时刻完成退场。这个时刻必须晚于行首和所有缺少结束时间的词的起点，否则末句继续显示。例如 `[00:00.00]A<00:02.00>B` 中，A 的结束时间与 B 的起点相同，整句在第 2 秒仍可见。普通 LRC 可在末尾补一个空时间戳指定退场时机。

下面的示例沿用银幕的字体和译文设置，改用雾光切句并缩短入场和退场时间。主句和译文过高时会一起缩小，保留上下 `padding`。窗口变矮使像素锚点超出可视区域时，歌词和倒计时圆点都会移回阅读区域，歌词的点击位置随画面更新。

```dart
const base = LyricPresets.cinema;
final mist = base.copyWith(
  motion: base.motion.copyWith(
    lineTransition: LyricLineTransitions.mist.copyWith(
      enterDuration: const Duration(milliseconds: 600),
      exitDuration: const Duration(milliseconds: 180),
    ),
  ),
);
```

开启逐字高亮或上弹后，入场时跳过分行倾斜，保留淡化、对焦和已配置的悬浮。在 `scrollable` 模式下，`LyricLineTransitions.mist` 只改变透明度和模糊程度。单句模式下启用[空间运镜](#lyriccamera)时由镜头接管切句。

正文和可见译文均为空白时，单句雾光会隐藏该行，不响应点击。系统开启「减少动态效果」时会跳过雾光切句。Studio 的[云雾背景和进度条光束](../example/lib/mist_backdrop.dart)由示例应用绘制，此时背景静止，光束隐藏。

## Builder 上下文

```dart
typedef LyricSelectionBuilder = Widget Function(
  BuildContext context, LyricSelectionDetails details);
```

`LyricLineDetails` 的只读字段：`viewId`、`index`、`line`、`seekPosition`。

`LyricSelectionDetails` 的只读字段：

| 字段 | 含义 |
| --- | --- |
| line | LyricLineDetails |
| viewportSize | 整个歌词视口尺寸 |
| lineRect | 动画后的行区域，包含主文本和翻译，不含行距；双样式模式含水平 padding，固定模式为内容区域 |
| contentRect | 使用相同动画变换的内容区域 |
| anchorY | selectionAnchor 在视口内的 y 坐标 |
| isActive | 所选条目是否也是当前播放条目 |
| isDragging | 是否在拖动 |
| isSnapped | 对齐误差小于 0.5 逻辑像素 |
| onTap | VoidCallback?；未绑定业务行点击或禁用交互时为 null |
| resumeFollow | VoidCallback；只恢复本视图 |

builder 只在手动浏览且存在选中行时构建，必要时随着几何变化更新。使用 `Stack` / `Positioned` 等布置内容。背景不参与命中测试。替换歌词或视图、清空选择或选中另一行后，旧的 `onTap` 和 `resumeFollow` 都会失效。再次选中原行时，请使用本次选择提供的回调。

## LyricController

```dart
LyricController({
  LyricDocument? document,
  LyricProgressSource? progressSource,
  Duration initialPosition = Duration.zero,
  Duration timeOffset = Duration.zero,
});
```

Controller 实现只读 `ValueListenable<LyricPlaybackState>`：`value`、`addListener`、`removeListener`。`activeLineIndexListenable` 仅在索引改变时通知。没有第二个公开 Controller，也没有可写的内部 ValueNotifier。

| API | 行为 |
| --- | --- |
| load(String lyric, {String? translation, LyricParser? parser, Duration? vocalStart}) | 自动检测或用指定解析器载入，可指定人声起点 |
| loadDocument(LyricDocument document) | 替换不可变文档，保留播放位置和 timeOffset |
| clear() | 清空文档，保留播放位置和 timeOffset |
| setPosition(Duration position) | 手动驱动；已绑定 source 时抛 StateError |
| progressSource getter/setter | 替换时取消旧订阅；null 解绑；不 dispose source 或 player |
| timeOffset getter/setter | 用户校准偏移，Duration |
| document / position / effectivePosition | 只读播放状态 |
| activeLineIndex / activeLine | nullable；空文档或尚未到首行时为 null |
| isAdvancing | source 提供的状态；手动模式为 false |
| resumeFollow({Object? viewId, bool animate = true}) → Future<void> | 恢复目标视图跟随 |
| scrollToLine(int index, {Object? viewId, bool animate = true}) → Future<void> | 主动浏览指定条目；遵循目标预设恢复规则；activeLine 模式忽略 |
| hasClients / attachedViewIds | 只读连接信息；ID 列表不可修改 |
| dispose() | 取消订阅、停止采样，之后写入抛 StateError |

换歌时可以在同一帧调用 `load` 或 `loadDocument` 后立即更新播放位置。换歌会结束上一首歌的拖动或惯性滚动。新歌词的首帧采用最后一次手动定位或进度源更新，旧歌词不再参与过渡和点击命中。

有目标视图时，越界 index 抛 `RangeError`。显式未知 viewId 抛 `StateError`。不传 viewId 广播到全部视图，无视图时 no-op。异步滚动在结束或被中断时完成。同一视图的多个 `scrollToLine` 和 `resumeFollow` 请求等待同一次布局时，只有最后一次请求生效。广播期间在回调里发出的新指令只覆盖目标视图的旧指令。切歌时可以在监听器里直接滚动到新歌词的有效行。应用主动调用 `scrollToLine` 可以浏览不可交互视图，`interactive` 控制用户输入。

播放快照包含 document、position、timeOffset、effectivePosition、activeLineIndex、isAdvancing，作为一次更新原子发布。重复时间戳选择最后一条；超过最后一条仍保持该条目。

```
effectivePosition = player position + document.offset + controller.timeOffset
seekPosition = max(Duration.zero, line.start - document.offset - controller.timeOffset)
```

Controller 只保留一条 source 订阅和一个帧采样器。所有视图都关闭 TickerMode、卸载或应用进入后台时停止帧采样；source 的事件更新仍然有效。不根据本地时间外推播放器进度。

普通 LRC 在同一句内推进且没有逐字效果、倒计时或待处理的布局时，进度更新本身不会触发歌词重绘。Controller 仍然通知监听器，滚动和切句动画继续按帧绘制。

## 文档与解析

使用底层解析方法时，`QrcParser.extractTime` 返回命名记录 `({Duration start, Duration duration})`，`LrcParser.extractLine` 返回 `({List<Duration> durations, String text})?`。可按字段名读取或使用[记录解构](migration.md#parser-records)。

`LyricDocument(lines: ..., tags: ..., offset: ..., vocalStart: ...)` 防御性复制集合并按开始时间稳定排序。省略 offset 时从 LRC `[offset:毫秒]` 标签读取；显式 offset 优先。可选的 `vocalStart` 是非负 `Duration`，用于前奏倒计时识别，默认 null；它不会裁剪或重写歌词。`copyWith` 使用具名参数，null 保留原值，`clearVocalStart: true` 清除正文起点，同时设置与清除会抛出 `ArgumentError`。`LyricLine` 的 words 也不可修改。

`LyricDocument.parse` 和 `LyricController.load` 默认根据文本识别下表中除 TTML 外的 9 种格式。两者都支持外部 LRC 译文和调用方提供的 `vocalStart`，歌词文件不包含 QQ 接口的正文起点字段。解析结果中的词时间都是整首歌的绝对时间。

### 按需启用 TTML

```dart
controller.load(text); // 默认 9 种
final allFormats = LyricParser.withTtml();
controller.load(text, parser: allFormats); // 自动识别全部 10 种
final doc = LyricDocument.parse(text, parser: allFormats);
controller.load(ttmlText, parser: TtmlParser()); // 已知是 TTML
```

`withTtml()` 返回可复用的解析器。它先检查 TTML 根元素，其他输入沿用默认识别规则。只对传入它的调用生效。默认识别遇到 `tt` 根元素或带 `begin` 的独立 `p` 元素时返回空文档，即使正文中有看似 LRC 的时间戳。无需安装子包。`xml` 仍由 Pub 解析，应用没有引用 TTML 或其他 XML 功能时，Release 编译可以裁剪未使用的 XML 代码。

只要应用有可达的 TTML 调用，即使实际播放的都是 LRC 或 QRC，编译器也会保留相关代码。开发期间的 Android ARM64 APK 和 Web 主脚本大小见[构建对照与复测方法](ttml_size.md)。

### 格式与时间标记

| 格式 | 解析器 | 识别依据与时间含义 |
| --- | --- | --- |
| LRC | `LrcParser` | `[00:01][00:04]你好` 在两处重复整句。行首和连续时间戳之间可有空白。空时间戳保留为间奏标记。 |
| Enhanced LRC / A2 | `EnhancedLrcParser` | `[00:01]<00:01.2>你<00:01.5>好<00:02>`，首字可晚于行起点。 |
| ESLRC | `EslrcParser` | `[00:01]你[00:01.5]好[00:02]`，正文之间的方括号分词，末尾时间戳结束该行。 |
| [SPL](https://moriafly.com/standards/spl.html) | `SplParser` | 混用两种行内标记或使用个位秒数时识别为 SPL。歌词后紧跟无时间戳文本且后面还有带时间戳的正文时，也可识别为 SPL。若有同起点的正文，仅凭一处无时间戳文本不会合并，需要两行歌词各自跟有无时间戳文本。 |
| QRC | `QrcParser` | `[1000,500]你(1000,500)`，词后标记为绝对起点、时长。XML 按顺序解码 `LyricContent` 中的预定义实体及数字字符引用（如 `&#10;`），跳过注释、空轨道和时间全部越界的轨道。首个在同一行中含有效行头和至少一个有效词标的轨道会被选中。明文 QRC 保留原文。 |
| YRC | `YrcParser` | `[1000,500](1000,500,0)你`，词前标记为绝对起点、时长、标志。首个词标前的空白或 `男：` 等歌手标记会被跳过。支持 JSON 署名行。 |
| KRC 明文 | `KrcParser` | `[1000,500]<100,400,0>你`，词起点相对行首，示例在 1100 毫秒开唱。可读取 `language` 的翻译轨。 |
| [TTML](https://help.apple.com/itc/videoaudioassetguide/en.lproj/itcd7579a252.html)（按需） | `TtmlParser` | XML 根元素为 `tt` 或带 `begin` 的单个 `p`。读取 `p` 行和 `span` 词的 `begin`、`end` 或 `dur`。 |
| [Lyricify Syllable](https://github.com/Lyricify/Lyricify-Docs/blob/main/src/content/docs/lyrics/guide.md) | `LysParser` | `[4]你(1000,500)`，行首是 0 到 8 的属性值，词后标记为绝对起点、时长。文档不区分对唱方向。 |
| Lyricify Lines | `LylParser` | `[type:LyricifyLines]` 声明后的 `[1000,1500]你` 表示绝对起止时间，时长为 500 毫秒。 |

### 自动识别与歧义

每次加载只为整份文本选择一个解析器。明文识别时逐行统计匹配次数，选定格式后再解析全文。播放、拖动和绘制复用已解析的文档。性能数据与复测步骤见[歌词格式识别基准](lyric_detection_performance.md)。

1. 启用 TTML 时先检查根元素。QRC XML 只按 QRC 规则选轨，其他轨道的标记不会改变解析器。
2. 明文中同时有 `[type:LyricifyLines]` 声明和有效时间范围时，优先选择 LYL。
3. 其余明文按有效匹配行数选择格式，行数最多的格式优先。每行对每个候选格式最多计一次。行数相同时，优先顺序为 LYS、KRC、YRC、QRC、LRC 系列。LRC 系列统一计数，再根据行内标记和译文区分具体格式。

无法识别时 `FallbackParser` 返回空文档。已知格式时，传入具体解析器即可跳过识别。

```dart
final lyl = LyricDocument.parse('[1000,1500]你好', parser: LylParser());
final spl = LyricDocument.parse('[00:01]Hello\n[00:01]你好', parser: SplParser());
```

自定义解析器继承 `LyricParser`，实现 `canParse` 和 `parse(String mainLyric, {String? translationLyric})`。传给 `LyricParser.autoDetect` 的 `parsers` 会替换默认列表，按调用方指定的顺序取首个匹配项。需要兜底时在末尾加入 `FallbackParser()`。`LrcToQrcUtil` 继续用于普通 LRC 转换。

### 时间戳与译文

- LRC 主歌词、外部译文及 `LrcToQrcUtil.convert` 都要求时间戳位于行首，允许缩进。注释中的时间戳会被忽略。
- 普通 LRC 的尾注后面即使有带时间戳的 `//`，也不会因此识别成 SPL。同时间戳的各行、空时间戳与 `//` 原文都会保留。普通 LRC 和外部译文保留毫秒精度，带行内标记的格式最多保留六位小数。
- 如果只有末句附带无时间戳译文，或同时间戳的后续行是译文，请指定 `SplParser()`。SPL 将多行译文以换行分隔。匹配相邻译文时只跳过符合 LX Music 格式的独立 `awlrc` 容器。带时间戳的 `//` 即使出现在正文之前也会被忽略，不会提前结束前一句。单独的空时间戳按文件顺序结束前一句。若它紧跟在更早歌词的带时间戳译文之后，则保留最近一句主歌词的原有时间。只有逐字标记而无结束时间时，采用下一条更晚且有效的起点。末句无依据时保留未知结束时间。
- SPL 的行内结束标记和单独一行的结束标记对词时间有相同的约束。只有行起止时间、没有逐字标记时，`words` 为 `null`。重复行沿用绝对词时间，超出该行范围或未递增的词标会被忽略，正文保留。Enhanced LRC 和 ESLRC 的重复行仍按行起点差值平移词时间。与显式行尾时间相同的词标不会开启新词。
- 无声明的 LYL 与缺词标的 QRC 可能完全相同。已知是 LYL 时指定 `LylParser()`。明文和 XML 中的 QRC 歌词行都需要 `[起点,时长]` 行头和词时间。解析器跳过不符合条件的行及最后一个词标之后的文本。QRC 和 KRC 输入均需为可读文本。
- 支持文件开头的 BOM 及 LF、CRLF、CR 换行。外部 LRC 译文优先于内嵌译文。外部 LRC 译文、KRC 内嵌译文和 SPL 同时间戳译文都会忽略纯空白和 `//` 占位符（包括两侧有空白的情况），保留有效译文的原始空格。LRC 系列精确匹配起始毫秒，其余格式允许 10 毫秒误差。

### TTML 与逐字时间

- TTML 支持 Apple Music 和 AMLL 常用时间写法，默认将词时间视为绝对时间。若首词早于行首，按相对行首的偏移处理。优先取行内 `x-translation`，其次取头部按 `itunes:key` 关联的译文，两处均跳过空白和 `//` 占位符。
- TTML 保留主唱和一份译文，跳过注音。段落或任一上层容器的 `role` 含 `x-bg`、`x-roman` 或 `x-translation` 时，背景声、罗马音或译文不会作为主歌词。多个角色用空白分隔。过滤后只剩空白的段落会被跳过，正文中的空格原样保留。需要保留缩进和换行时使用 `xml:space="preserve"`。
- TTML 优先使用段落的 `begin`、`end` 或 `dur`。TTML 和 LYS 缺少行首时取最早的词起点，按此时间匹配外部译文，词序保持不变。缺少行尾时取最晚的词结束时间。若某个词没有结束时间，且紧邻的下一个词缺失或起点不晚于它，行尾保持未知。倒计时仍会考虑重叠词的结束时间。
- TTML 按带时间戳的 `span` 在原文中的位置匹配词，即使前面有相同的未计时文字，也能定位到正确的词。嵌套的计时 `span` 各自保留时间，内层文字不会在外层重复计时，内层前后的正文沿用外层的时间。部分文字带词时间时，两种布局的高亮和渐隐都只作用于计时词。双样式布局按每种字号实际显示的宽度推进高亮。无论空格在 `span` 内还是两个 `span` 之间，自动换行处的行尾空白都不计入下一行。
- 只提供 `begin` 时，两种布局都优先用紧邻的下一个词更晚的起点推算高亮时长。否则采用晚于该词起点的行尾。若行尾缺失或过早，尝试使用下一行的起点，跳过与当前行同时开始的行。仍无结束时间时，该词在起点立即完成高亮，渐隐区域移到文字之外。推算保留原始 `LyricWord.end`。从右向左的文字按阅读方向高亮，包括混排段落中的从右向左片段。

## Apple Music 预设

将 `LyricPresets.appleMusic` 传给 `LyricView` 即可启用。它与其他预设共用 `LyricController`、视图回调和选择控件。旧项目的自定义参数可按 [4.x 迁移表](migration.md#apple-music)调整。

```dart
Widget appleLyrics(LyricController controller) => LyricView(
  controller: controller,
  preset: LyricPresets.appleMusic,
);
```

调整单个参数时，逐层调用 `copyWith` 可以保留其余设置。例如，下面的预设关闭悬浮和行间波浪，减弱距离模糊，同时保留逐字上弹、错位滚动和浏览时的清晰文字。

```dart
const apple = LyricPresets.appleMusic;
final subtle = apple.copyWith(
  motion: apple.motion.copyWith(
    wordEffects: apple.motion.wordEffects.copyWith(floatAmplitude: 0),
    lineMotion: apple.motion.lineMotion.copyWith(waveAmplitude: 0),
  ),
  effects: apple.effects.copyWith(
    distanceBlur: apple.effects.distanceBlur.copyWith(maxSigma: 2),
  ),
);
```

### 默认配置

| 预设字段 | 默认值和作用 |
| --- | --- |
| `text.textStyle` / `text.translationTextStyle` | 正文 32、w700，译文 16、w500。浅色文字适合深色背景，分别与环境 `DefaultTextStyle` 合并 |
| `layout.textAlign` / `layout.contentAlignment` | `start`，随文字方向解析，正文与译文分别对齐 |
| `layout.padding` / `layout.lineSpacing` / `layout.translationSpacing` | 水平内边距 24，行间距 24，译文间距 8 逻辑像素 |
| `layout.activeAnchor` / `layout.selectionAnchor` | 正文中心对准视口高度的 38% |
| `effects.highlight` / `effects.edgeFade` | 白色逐字高亮，尾部渐隐宽度 16，视口顶部渐隐 10%、底部 15% |
| `effects.distanceBlur` | 相隔一行增加 `sigmaPerLine: 1`，上限 `maxSigma: 4`，上限设为 0 可关闭。`whenBrowsing: false` 在浏览时解除模糊 |
| `motion.lineTransition` | `LyricLineTransitions.appleMusic` 将非当前行缩至 92%，不透明度降至 45%。入场和退场均为 250 毫秒，曲线为 `easeOutCubic` |
| `motion.scrollAnimation` / `motion.jumpScrollThreshold` | 500 毫秒，`easeOutCubic`。滚动距离超过一屏时直接定位，清除旧的行间错位 |
| `motion.lineMotion` | 每行延迟 `delay` 35 毫秒，`maxDelay` 140 毫秒，最大错位 `maxLag` 64 逻辑像素。整行波浪持续 `waveDuration` 600 毫秒，`waveAmplitude` 为 12 |
| `motion.wordEffects.lift` / `liftDuration` | 每个字词在 900 毫秒内上弹 2 逻辑像素并保持。高度或时长设为 0 可关闭上弹 |
| `motion.wordEffects.floatAmplitude` / `floatPeriod` / `floatStagger` | 围绕上弹位置上下浮动 ±0.5 逻辑像素，周期约 6000 毫秒，相邻字素簇错开 40 毫秒。振幅或周期设为 0 可关闭悬浮 |
| `motion.wordEffects.floatMode` / `simulateTiming` | `LyricFloatMode.highlighted` 只让高亮已到达的字符悬浮。`simulateTiming: true` 为缺少逐字时间的行模拟时间 |
| `interaction.interactive` / `interaction.resumeOnTap` | 均为 `true` |
| `interaction.selectionSnapMode` / `interaction.selectionSnapDelay` | `none`，默认关闭吸附。延迟为 320 毫秒，可选 `afterScroll` 或 `onDragPause` 开启吸附 |
| `interaction.resumeDelay` | 浏览停止 3 秒后恢复跟随。用 `apple.interaction.copyWith(clearResumeDelay: true)` 关闭自动恢复 |

### 时间与绘制行为

- 逐字上弹由播放时间驱动，从 `LyricWord.start` 开始，持续时间与词长无关。暂停时保持进度，跳转后直接采样目标位置。对于普通 LRC，视图按 Unicode 字素簇均分时间，保留 emoji 和组合字符。结束时间优先取有效行尾，其次取下一条严格更晚的行起点。用尾部空行推算末句时，高亮最迟在[空间运镜退场](#lyriccamera)开始时完成。未知结束时间的行整行高亮。模拟时间不会写入 `controller.document`。
- 悬浮由视图时钟驱动，暂停播放时仍可继续。相邻字符沿同一波形起伏，跨词时保持连续。关闭高亮会停止默认模式的悬浮。设为 `LyricFloatMode.all` 可让全句悬浮。上弹完成后，两种位移相加，默认抬升量为 1.5 至 2.5 逻辑像素。行失活时两种位移都回到原位。
- 固定布局按正文和译文的完整尺寸测量，预留上弹与悬浮空间。缩放不改变折行和行占位。译文跟随整行过渡，逐字效果只作用于正文。模糊图层局限于对应行，字词坐标和文字遮罩按需缓存。开启 `effects.distanceBlur.whenBrowsing` 后，浏览时以选中行为模糊焦点。
- 点击按动画中的行位置命中，回调中的 `seekPosition` 已扣除文档与控制器偏移，并限制为非负。应用负责播放器跳转。手动拖动会接管当前滚动，连续跳转时从当前视觉位置重新定向。
- 关闭 `TickerMode`、开启系统「减少动态效果」、没有可悬浮字符或当前行移出绘制范围时，悬浮时钟停止。Widget 测试可用限定时长的 `pump`，或先关闭悬浮再调用 `pumpAndSettle`。

背景、封面和播放控制由应用提供。Studio 的时间模式菜单可在原始逐字时间和普通 LRC 间切换。普通 LRC 预览复用播放器时间，移除逐字和行结束时间，用下一行推断时长，保留原始文档。
