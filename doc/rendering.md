# 歌词渲染架构

`LyricView` 的公开用法见 [API](api.md)。这里记录 `lib/src/` 内部的职责与约束。一个控制器可以驱动多个视图。它们共享歌词、时间和播放状态，各自拥有排版、动画、选中行和绘制缓存。

## 从播放器到画布

1. `LyricController` 发布播放快照。`LyricViewSession` 比较文档版本、倒计时和当前行，决定是否需要布局、重绘或更新选择组件。在相同位置切换手动模式和暂停的进度源时，内部连接单独通知视图，避免给播放监听器发布重复快照。
2. `RenderLyricViewport` 连接 Flutter 的 `Scrollable`、字体通知和渲染管线。布局时，`LyricViewportLayout` 更新主段落、倒计时占位和滚动边界。先校正超出新范围的偏移，再把范围交给 Flutter，避免将尺寸调整识别为用户浏览。
3. `LyricTransitions` 提供切句状态、焦点和模糊值。`LyricScrollMotion` 提供滚动、错峰、波动和中断后的剩余位移。空间模式通过 `SpatialScene` 采样同一时刻的镜头和背景。
4. `LyricGeometry` 从行的位置和视觉状态得到平面范围、局部投影和裁剪结果。视图按绘制顺序惰性生成 `LyricPaintRow`。`LyricPainter` 和 `LyricWordPainter` 通过只读接口获取帧数据。绘制器不订阅控制器，也不持有跨帧段落的所有权。

## 段落和动画的生命周期

| 场景 | 持有者与释放时机 |
| --- | --- |
| 滚动列表 | `LyricViewportLayout` 持有整首歌的普通排版。切句时按需测量活动行。高度变化复用已有文字测量，字体或可用宽度变化时重新排版。 |
| 单句淡出 | 主段落交给 `LyricTransitions`，它保存离场时的逐字进度。每一行独立计时，淡出结束后释放。跳回尚未消失的行时可取回原段落。 |
| 空间镜头 | 仅摄像机启用时创建 `SpatialScene`。它至多持有一个相邻段落，切句时可与主段落交换。切换预设、文档或可用尺寸时需检查旧段落能否继续使用。 |
| 背景线条 | 手动进度直接采样。进度源首次播放后才需要展开动画。暂停、临时隐藏或倒计时保留展开进度。收起完成后移除全屏绘制层，保留播放器和歌词视图。 |
| 字符悬浮 | `LyricWordAnimation` 持有独立时钟和字形缓存。视图脱离、减少动态效果或末句完全离屏时停止悬浮。恢复可见后按需继续。 |
| 换歌或销毁 | 会话结束旧的跟随、过渡和待处理的异步请求。每个模块释放自己持有的动画、段落或缓存。播放器和进度源归应用管理。 |

## 坐标与失效规则

- 滚动模式先用列表投影的逆矩阵估算可见区，再按位移、缩放、模糊和逐字效果扩展候选范围。空间模式的段落可能从屏幕外飞入，必须先投影再裁剪。
- 选择框和内容框使用同一套行几何。命中测试逆序遍历绘制行，先撤销整表投影，再撤销行投影。自定义切句回调只读取变换前的 `baseRect`，避免在计算视觉状态时递归查询自身。
- 位置变化时，静态普通歌词可跳过重绘。逐字、倒计时、镜头和在途动画按各自时钟更新。滚动列表跟随播放且动画结束后，可复用可见行的几何数据，继续逐帧读取逐字进度。滚动、换行、重排或动效配置改变时清除缓存。
- 修改文字颜色可复用排版，修改文字尺寸或方向需要重新测量。像素密度变化会清理字形缓存。
- 空间镜头下，两句都使用活动样式。关闭距离模糊时，每句只排版一套正文和译文，逐词宽度和词间空白也只测一次。距离模糊的离屏层需要普通字号的行高，开关模糊或切换相机时需检查能否复用排版。
- 增加新的绘制效果时，同时检查它的位移上界、命中范围、失效条件和停止时机。把控件和手势接入放在 `view/`，让 `rendering/` 可以独立于视图会话测试。

## 回归验证

在仓库根目录和 `example/` 分别运行 `flutter analyze` 和 `flutter test`。针对空间和切句可单独运行以下检查。

```sh
flutter test test/lyric_camera_test.dart test/lyric_transition_lifecycle_test.dart test/lyric_perspective_test.dart test/lyric_painter_test.dart
flutter test --concurrency=1 --reporter expanded test/benchmarks/apple_music_benchmark.dart test/benchmarks/apple_music_switch_benchmark.dart test/benchmarks/lyric_scroll_benchmark.dart
```

主机基准可检查候选行数量、绘制指令和 CPU 录制开销。发布前还应在目标设备上用 profile 模式检查切句和长行的栅格耗时，切换横竖屏、大字号、前后台与减少动态效果，并验证播放、暂停、反向跳转和拖动选择。已有的真机测试方法见 [Apple Music 性能记录](apple_music_performance.md)。

空间模式可单独切回 `LyricCamera.none()`。若回归来自共享布局或绘制路径，应回退整次渲染改动并重新跑上述验证。没有需要回滚的数据格式或持久化状态。
