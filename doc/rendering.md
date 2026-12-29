# 歌词渲染架构

`LyricView` 的公开用法见 [API](api.md)。这里记录 `lib/src/` 内部的职责与约束。一个控制器可以驱动多个视图。它们共享歌词、时间和播放状态，各自拥有排版、动画、选中行和绘制缓存。

## 扩展预设

`LyricPreset` 与五个配置组都是 `final class`。应用用组合保存自定义数据，动效通过 resolver 或 builder 注入。库外无法实现或继承这些值对象，给现有分组增加可选字段时，顶层预设的构造函数与 `copyWith` 签名保持不变。

`LyricPresets` 提供极光、Apple Music 和银幕三种完整预设。新增视觉样式可在 [Studio](../example/lib/demo_presets.dart) 中组合现有能力。示例样式导出独立构造代码，内置预设导出预设引用和修改项。两种导出都只依赖 Flutter 和组件库的公开 API。

新增属性时，在[对应分组](../lib/src/preset/lyric_preset_config.dart)定义字段、构造默认值、`copyWith` 和 `values`。默认值应保留原行为。可空字段需要同时考虑保留和清除。检查 `ResolvedPreset` 的布局失效条件，并更新 [Studio 导出](../example/lib/preset_export.dart)、字段提示与[分组回归测试](../test/lyric_preset_config_test.dart)。

## 从播放器到画布

1. `LyricController` 发布播放快照。`LyricViewSession` 比较文档版本、倒计时和当前行，决定是否需要布局、重绘或更新选择组件。
2. `RenderLyricViewport` 连接 Flutter 的 `Scrollable`、字体通知和渲染管线。布局时，`LyricViewportLayout` 更新主段落、倒计时占位和滚动边界。先校正超出新范围的偏移，再把范围交给 Flutter，避免将尺寸调整识别为用户浏览。
3. `LyricTransitions` 提供切句状态、焦点和模糊值。`LyricScrollMotion` 提供滚动、错峰、波动和中断后的剩余位移。
4. `LyricGeometry` 从行的位置和视觉状态得到缩放、位移后的行范围和裁剪结果。视图按绘制顺序惰性生成 `LyricPaintRow`。`LyricPainter` 和 `LyricWordPainter` 通过只读接口获取帧数据。绘制器不订阅控制器，也不持有跨帧段落的所有权。

## 段落和动画的生命周期

| 场景 | 持有者与释放时机 |
| --- | --- |
| 滚动列表 | `LyricViewportLayout` 持有整首歌的普通排版。切句时按需测量活动行。高度变化复用已有文字测量，字体或可用宽度变化时重新排版。 |
| 单句淡出 | 主段落交给 `LyricTransitions`，它保存离场时的逐字进度。每一行独立计时，淡出结束后释放。跳回尚未消失的行时可取回原段落。 |
| 空间运镜 | `SpatialScene` 只额外持有镜头切换所需的相邻段落，切句时与主段落交换。预览下一句时复用该段落，实际开唱时才启动高亮。场景和歌词共用一次镜头采样。 |
| 雾光 | 按播放时间采样进场、退场和悬浮，暂停时不推进。雾光与无需距离模糊的相机视图共用同一份活动样式测量。 |
| 字符悬浮 | `LyricWordAnimation` 管理字形缓存。普通悬浮使用独立时钟。视图脱离、减少动态效果或没有可见的悬浮字符时停止悬浮。恢复可见后按需继续。 |
| 换歌或销毁 | 会话结束旧的跟随、过渡和待处理的异步请求。每个模块释放自己持有的动画、段落或缓存。播放器和进度源归应用管理。 |

## 坐标与失效规则

- `LyricGeometry` 依据行的缩放中心和偏移计算选择框、内容框与命中范围。多行重叠时，最后绘制的行优先响应点击。自定义切句回调读取变换前的 `baseRect`，避免递归计算视觉状态。
- 列表先对每行应用局部变换，再对整张列表应用透视。命中测试反向映射触点。滚筒按锚点展开可见范围，长段落沿筒面分片绘制。单句滚筒只保留参与翻转的两面。
- 裁剪需要为模糊、上弹和悬浮保留空间。跟随播放的列表在动画结束后复用可见行的几何数据，逐帧读取逐字进度。滚动、切句、重排或动效配置改变时清除缓存。
- 静态歌词在句内进度变化时可以跳过重绘。有词时间但关闭高亮和逐字动效时也可跳过。切句、倒计时与滚动动画仍可触发绘制。
- `dualStyle` 关闭逐字动效时，从左向右顺序演唱且词间只有空白的完整计时行使用连续高亮。若排版结果含从右向左的文字、词时间重叠、起点与文字顺序不一致，或词前、词间、词后有未计时的可见文字，整行改用 `LyricWordPainter`。各词独立计算进度和渐隐，未计时的文字保持原色。测试需分别检查每个词的像素，两个词的高亮即使互换，总宽也可能相同。
- 同一行中边界相接、抬升高度相同、纯色高亮均未开始或均已完成的相邻分段可以共用遮罩。渐变色按整个段落计算，裁剪范围由各个分段的时间决定。
- 改变文字颜色可复用排版。文字尺寸、方向或可用宽度变化时重新测量。像素密度变化时清理字形缓存。

## 回归验证

在仓库根目录和 `example/` 分别运行 `flutter analyze` 和 `flutter test`。以下命令可单独检查切句、绘制、缓存和性能。

```sh
flutter test test/lyric_preset_config_test.dart test/lyric_presets_test.dart test/lyric_camera_test.dart test/lyric_perspective_test.dart test/lyric_mist_test.dart
flutter test test/lyric_transition_lifecycle_test.dart test/lyric_painter_test.dart test/lyric_repaint_test.dart test/lyric_word_compositing_test.dart test/lyric_overlap_test.dart
flutter test --concurrency=1 --reporter expanded test/benchmarks/apple_music_benchmark.dart test/benchmarks/apple_music_switch_benchmark.dart test/benchmarks/lyric_scroll_benchmark.dart
```

主机基准可检查候选行数量、绘制指令和 CPU 录制开销。发布前还应在目标设备上用 profile 模式检查切句和长行的栅格耗时，切换横竖屏、大字号、前后台与减少动态效果，并验证播放、暂停、反向跳转和拖动选择。真机测试方法见 [Apple Music 性能记录](apple_music_performance.md)。
