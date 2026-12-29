// @dart=3.8

import 'package:flutter_lyric/flutter_lyric.dart';
import 'studio_localizations.dart';

/// The transition identifier stays the same when the UI language changes.
enum DemoLineTransition {
  none(
    StudioText('None', '关闭切句'),
    StudioText('Switch lines immediately.', '立即切换到下一句。'),
    LyricLineTransitions.none,
  ),
  classic(
    StudioText('Classic', '经典切句'),
    StudioText(
      'Blend the line colors. With reflow enabled, the font size changes too.',
      '平滑过渡到当前句颜色。选择「随字号重新换行」时，字号也会随之变化。',
    ),
    LyricLineTransitions.classic,
  ),
  fade(
    StudioText('Fade', '淡入淡出'),
    StudioText(
      'Change opacity while keeping nearby lines visible.',
      '只改变透明度，保留相邻歌词。',
    ),
    LyricLineTransitions.fade,
  ),
  scale(
    StudioText('Scale', '缩放切句'),
    StudioText('Scale the active line up from 88%.', '当前句从 88% 放大到原始大小。'),
    LyricLineTransitions.scale,
  ),
  slide(
    StudioText('Slide', '滑入切句'),
    StudioText('Slide in from the lower right.', '从右下方滑入。'),
    LyricLineTransitions.slide,
  ),
  blur(
    StudioText('Blur', '模糊切句'),
    StudioText('Bring the text into focus in place.', '文字在原位由模糊变清晰。'),
    LyricLineTransitions.blur,
  ),
  slideFade(
    StudioText('Slide + fade', '滑入＋淡出'),
    StudioText('Animate position and opacity together.', '同时改变位置和透明度。'),
    LyricLineTransitions.slideFade,
  ),
  appleMusic(
    StudioText('Apple Music', 'Apple 切句'),
    StudioText('Combine a small scale change with a fade.', '小幅缩放并淡入淡出。'),
    LyricLineTransitions.appleMusic,
  ),
  rise(
    StudioText('Rise', '轻盈浮升'),
    StudioText('Move up and scale to full size.', '从下方升起并放大到原始大小。'),
    LyricLineTransitions.rise,
  ),
  paper(
    StudioText('Paper', '纸页滑入'),
    StudioText('Slide horizontally before fading in.', '先横向滑动，文字随后显现。'),
    LyricLineTransitions.paper,
  ),
  spring(
    StudioText('Spring', '弹簧回落'),
    StudioText(
      'Overshoot the target size, then bounce back.',
      '放大超过目标尺寸，再回弹到位。',
    ),
    LyricLineTransitions.spring,
  ),
  orbit(
    StudioText('Orbit', '弧光掠入'),
    StudioText('Move the two lines along opposite arcs.', '新旧句沿相反的弧线移动。'),
    LyricLineTransitions.orbit,
  ),
  pendulum(
    StudioText('Pendulum', '钟摆回落'),
    StudioText(
      'Swing neighboring lines in opposite directions with decreasing amplitude.',
      '相邻句反向摆动，幅度逐次减小。',
    ),
    LyricLineTransitions.pendulum,
  ),
  zoom(
    StudioText('Zoom', '镜头推进'),
    StudioText('Shrink enlarged, blurred text into focus.', '放大的模糊文字缩小并变清晰。'),
    LyricLineTransitions.zoom,
  ),
  step(
    StudioText('Step', '分段跃迁'),
    StudioText('Move horizontally in three steps.', '沿水平方向分三段移动。'),
    LyricLineTransitions.step,
  ),
  drift(
    StudioText('Drift', '余韵漂移'),
    StudioText(
      'Drift diagonally and reverse direction on exit.',
      '沿斜向漂入，退场时反向移动。',
    ),
    LyricLineTransitions.drift,
  ),
  focus(
    StudioText('Focus dissolve', '雾化交叠'),
    StudioText(
      'Bring the new line into focus. In single-line mode the old line fades out completely.',
      '新句逐渐清晰。单行模式下旧句完全淡出。',
    ),
    LyricLineTransitions.focus,
    singleLine: LyricLineTransitions.cinematic,
  ),
  mist(
    StudioText('Mist', '雾光'),
    StudioText(
      'In single-line mode, each row comes into focus and settles. Lists use a soft fade.',
      '单句模式下，文字由朦胧变清晰，各行逐渐回正。多行列表使用轻微模糊和淡入淡出。',
    ),
    LyricLineTransitions.mist,
  );

  const DemoLineTransition(
    this.label,
    this.description,
    this.transition, {
    this.singleLine,
  });

  final StudioText label;
  final StudioText description;
  final LyricLineTransition transition;
  final LyricLineTransition? singleLine;

  LyricLineTransition forMode(LyricDisplayMode mode) =>
      mode == LyricDisplayMode.activeLine
      ? (singleLine ?? transition)
      : transition;
}

const demoLineTransitions = DemoLineTransition.values;

// Match the full transition after applying the user's timing edits. A
// custom fade may share Mist's effects without its playback-driven behavior.
bool matchesTransition(LyricLineTransition base, LyricLineTransition value) {
  if (identical(base, value)) return true;
  if (base.runtimeType != value.runtimeType ||
      base.resolver != value.resolver) {
    return false;
  }
  return base.copyWith(
        enterDuration: value.enterDuration,
        exitDuration: value.exitDuration,
        enterCurve: value.enterCurve,
        exitCurve: value.exitCurve,
      ) ==
      value;
}
