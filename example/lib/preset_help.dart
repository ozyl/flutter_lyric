// @dart=3.8

import 'studio_localizations.dart';

const _anchorUnitHelp = StudioText(
  'Switching units resets the anchor to 50% of the view height or 160 logical pixels from the top.',
  '切换单位会将位置重设为歌词区域高度的 50% 或距顶部 160 逻辑像素。',
);
const _anchorTargetHelp = StudioText(
  'Align the center of the lyrics, the translation or both to the anchor.',
  '将正文、译文或两者整体的中心对齐到锚点。',
);

/// Each control keeps the same identity and LyricPreset field in both locales.
enum PresetControl {
  fontSize(
    'text.textStyle.fontSize',
    StudioText('Font size', '正文大小'),
    StudioText(
      'Base font size in Flutter logical pixels. The active line inherits it unless overridden.',
      '正文的基础字号，单位为 Flutter 逻辑像素。当前句未单独设置字号时也沿用此值。',
    ),
  ),
  activeFontSize(
    'text.activeTextStyle.fontSize',
    StudioText('Active font size', '当前句大小'),
    StudioText(
      'Font size of the line currently playing. Defaults to the base size.',
      '正在播放的歌词字号，未设置时沿用正文大小。',
    ),
  ),
  activeFontWeight(
    'text.activeTextStyle.fontWeight',
    StudioText('Active font weight', '当前句字重'),
    StudioText('Higher weights make the active line bolder.', '数值越大，当前句的笔画越粗。'),
  ),
  opacity(
    'text.textStyle.color',
    StudioText('Text opacity', '正文透明度'),
    StudioText(
      'Inactive lines range from transparent at 0% to opaque at 100%.',
      '非当前句的可见程度，0% 透明，100% 不透明。',
    ),
  ),
  activeOpacity(
    'text.activeTextStyle.color',
    StudioText('Active text opacity', '当前句文字透明度'),
    StudioText(
      'Applies to the part of the active line the highlight has yet to reach.',
      '控制当前句尚未高亮部分的文字透明度。',
    ),
  ),
  activeColor(
    'text.activeTextStyle.color',
    StudioText('Active text color', '当前句文字颜色'),
    StudioText(
      'The highlight covers this base color as each word plays.',
      '逐字高亮会覆盖已唱部分的基础颜色。',
    ),
  ),
  showTranslation(
    'text.showTranslation',
    StudioText('Show translation', '显示译文'),
    StudioText(
      'Show translations when available. Hiding them leaves the lyrics document intact.',
      '有译文时显示在歌词下方。关闭后仍保留歌词文档中的译文。',
    ),
  ),
  translationFontSize(
    'text.translationTextStyle.fontSize',
    StudioText('Translation size', '译文大小'),
    StudioText(
      'Font size of the translation below each line, when available.',
      '每句歌词下方的译文字号，无译文时不显示。',
    ),
  ),
  activeTranslationFontSize(
    'text.activeTranslationTextStyle.fontSize',
    StudioText('Active translation size', '当前译文大小'),
    StudioText(
      'Defaults to the regular translation size.',
      '正在播放句的译文字号，未设置时沿用普通译文大小。',
    ),
  ),
  translationSpacing(
    'layout.translationSpacing',
    StudioText('Translation spacing', '译文间距'),
    StudioText(
      'Vertical gap between each line and its translation.',
      '正文与下方译文之间的垂直距离。',
    ),
  ),

  displayMode(
    'displayMode',
    StudioText('Display mode', '显示方式'),
    StudioText(
      'Show a scrollable list or just the active line. Both support wrapping and translations.',
      '可浏览多行歌词或仅显示当前句。两种模式都支持换行和译文。',
    ),
  ),
  holdLastLine(
    'holdLastLine',
    StudioText('Hold last line', '保留末句'),
    StudioText(
      'Keep the last lyric visible through the outro. Word highlighting keeps its original timing.',
      '尾奏期间继续显示最后一句歌词，逐字高亮仍按原时间结束。',
    ),
  ),
  layoutMode(
    'layout.layoutMode',
    StudioText('Line wrapping', '长句换行方式'),
    StudioText(
      'Choose whether line breaks change when the active font size takes effect.',
      '决定切换到当前句时，换行位置是否随字号变化。',
    ),
  ),
  textAlign(
    'layout.textAlign',
    StudioText('Text alignment', '文字对齐'),
    StudioText(
      'Align each row of wrapped text within the lyric block.',
      '控制同一句歌词换行后每行文字的对齐方式。',
    ),
  ),
  contentAlignment(
    'layout.contentAlignment',
    StudioText('Content alignment', '内容对齐'),
    StudioText(
      'Position the entire lyric block within the available width.',
      '控制整块歌词在可用宽度内的位置，短句更容易看出区别。',
    ),
  ),
  lineSpacing(
    'layout.lineSpacing',
    StudioText('Line spacing', '行间留白'),
    StudioText(
      'Space between lyric entries. Wrapped rows keep their line height.',
      '调整两句歌词之间的距离，同一句换行后的行高保持不变。',
    ),
    singleLineDescription: StudioText(
      'Sets the space between the two lyrics as they roll. Wrapped lines keep their line height.',
      '滚筒切句时，调整新旧两句之间的留白。同一句换行后的行高保持不变。',
    ),
  ),
  horizontalPadding(
    'layout.padding',
    StudioText('Horizontal padding', '水平边距'),
    StudioText(
      'Padding on both sides reduces the width available for text.',
      '左右两侧的留白越大，每行能容纳的文字越少。',
    ),
  ),
  activeAnchorUnit(
    'layout.activeAnchor',
    StudioText('Active anchor units', '当前句定位方式'),
    _anchorUnitHelp,
  ),
  activeAnchorPosition(
    'layout.activeAnchor.position',
    StudioText('Active line position', '当前句位置'),
    StudioText(
      'Vertical position of the active line while following playback.',
      '自动跟随播放时，当前句停留的垂直位置。',
    ),
  ),
  activeAnchorTarget(
    'layout.activeAnchor.target',
    StudioText('Active anchor target', '当前句对齐基准'),
    _anchorTargetHelp,
  ),
  selectionAnchorUnit(
    'layout.selectionAnchor',
    StudioText('Selection anchor units', '选择句定位方式'),
    _anchorUnitHelp,
  ),
  selectionAnchorPosition(
    'layout.selectionAnchor.position',
    StudioText('Selection position', '选择句位置'),
    StudioText(
      'Vertical position for selecting and snapping lines while browsing.',
      '手动浏览时用于选句和吸附的垂直位置。',
    ),
  ),
  selectionAnchorTarget(
    'layout.selectionAnchor.target',
    StudioText('Selection anchor target', '选择句对齐基准'),
    _anchorTargetHelp,
  ),

  lineTransition(
    'motion.lineTransition',
    StudioText('Line transition', '切句动画'),
    StudioText(
      'Animate the incoming and outgoing lines as playback advances.',
      '控制切换当前句时，新旧两句的缩放、位移和明暗变化。',
    ),
  ),
  spatialLines(
    'effects.camera.showLines',
    StudioText('Spatial lines', '空间线条'),
    StudioText(
      'Hide the lines to see the same camera movement with lyrics alone.',
      '隐藏线条后，镜头仍会在歌词之间移动。',
    ),
  ),
  lineColor(
    'effects.camera.lineColor',
    StudioText('Line color', '线条颜色'),
    StudioText(
      'Match the active lyric’s color and opacity or pick a separate color.',
      '默认跟随当前句的文字颜色和透明度，也可以单独选色。',
    ),
  ),
  lineWidthFactor(
    'effects.camera.lineWidthFactor',
    StudioText('Line thickness', '线条粗细'),
    StudioText(
      'Scale all strokes together. 100% keeps their original widths.',
      '按比例调整所有线条的粗细，100% 保持原始线宽。',
    ),
  ),
  lineOpacity(
    'effects.camera.lineOpacity',
    StudioText('Line opacity', '线条透明度'),
    StudioText(
      'Dim the lines and their lights together. 100% keeps the original brightness.',
      '同时调暗线条和光点，100% 保留原始亮度。',
    ),
  ),
  showLineLights(
    'effects.camera.showLineLights',
    StudioText('Glowing dots', '线条光点'),
    StudioText(
      'Show a point of light on the nearest stroke.',
      '在靠近镜头的线条上显示发光的圆点。',
    ),
  ),
  cylinderCurvature(
    'effects.edgeTransform.cylinderCurvature',
    StudioText('Cylinder curvature', '滚筒曲率'),
    StudioText(
      'Lines and gaps compress as they roll out of sight. Set 0% to turn this off. At 100% the cylinder fills the view height. Higher values shrink it.',
      '歌词随筒面转动，字高和行距在上下两端一起压缩。0% 关闭，100% 时筒的直径等于歌词区高度。数值越大，筒越细。',
    ),
    singleLineDescription: StudioText(
      'Each lyric rolls with its translation. Higher values compress the text more during the turn. Set 0% to turn off the roll.',
      '切句时，整句歌词与译文一起翻转。曲率越高，翻转时字高压缩越明显。设为 0% 可关闭翻转。',
    ),
  ),
  rotateX(
    'effects.edgeTransform.rotateX',
    StudioText('X-axis tilt', '上下翻转 X'),
    StudioText(
      'Positive tilts the outer edge back. Negative tilts it forward.',
      '外侧边缘随正值向后翻，随负值向前翻。',
    ),
  ),
  rotateY(
    'effects.edgeTransform.rotateY',
    StudioText('Y-axis tilt', '左右倾斜 Y'),
    StudioText(
      'All lines share one Y angle. Positive brings the left side closer, negative the right.',
      '各行共用 Y 轴角度。正值左近右远，负值右近左远。',
    ),
  ),
  rotateZ(
    'effects.edgeTransform.rotateZ',
    StudioText('In-plane rotation Z', '平面旋转 Z'),
    StudioText(
      'Positive turns lower lines clockwise and upper lines counterclockwise.',
      '正值时，下方顺时针旋转，上方逆时针旋转。',
    ),
  ),
  offsetX(
    'effects.edgeTransform.offsetX',
    StudioText('Horizontal offset', '横向偏移'),
    StudioText(
      'Both ends shift left for negative values and right for positive values.',
      '上下两端一起移动，负值向左，正值向右。',
    ),
  ),
  edgeScale(
    'effects.edgeTransform.scale',
    StudioText('Edge scale', '远端缩放'),
    StudioText(
      '100% keeps the original size. 50% halves it.',
      '100% 保持原大小，50% 缩至一半。',
    ),
  ),
  lineMotion(
    'motion.lineMotion',
    StudioText('Row motion', '行间运动'),
    StudioText(
      'Move rows together, stagger their starts or add a vertical wave.',
      '同步移动整列歌词，或让相邻句延迟跟进。波浪模式会叠加上下起伏。',
    ),
  ),
  lineDelay(
    'motion.lineMotion.delay',
    StudioText('Row delay', '行间延迟'),
    StudioText(
      'Delay between adjacent rows starting to scroll.',
      '相邻两句开始跟随滚动的时间差。',
    ),
  ),
  maxDelay(
    'motion.lineMotion.maxDelay',
    StudioText('Maximum delay', '最大延迟'),
    StudioText(
      'Caps the delay for rows far from the active line.',
      '限制远离当前句的歌词最多延迟多久开始移动。',
    ),
  ),
  maxLag(
    'motion.lineMotion.maxLag',
    StudioText('Maximum lag', '行间错位'),
    StudioText(
      'Maximum distance a row can lag behind the scrolling list.',
      '单句歌词相对整体滚动轨迹的最大偏移距离。',
    ),
  ),
  waveAmplitude(
    'motion.lineMotion.waveAmplitude',
    StudioText('Wave amplitude', '波浪幅度'),
    StudioText(
      'Extra vertical movement during scrolling. Set to 0 to disable.',
      '滚动时额外上下起伏的距离，设为 0 关闭。',
    ),
  ),
  waveDuration(
    'motion.lineMotion.waveDuration',
    StudioText('Wave duration', '波浪时长'),
    StudioText(
      'Time for each row to settle after a wave.',
      '每句歌词的波浪起伏恢复平稳所需的时间。',
    ),
  ),
  jumpScrollThreshold(
    'motion.jumpScrollThreshold',
    StudioText('Jump over long gaps', '超过一屏直接定位'),
    StudioText(
      'Skip the scroll animation when the target is more than one view height away.',
      '目标距离超过一个歌词区域高度时直接跳转，跳过滚动动画。',
    ),
  ),
  distanceBlur(
    'effects.distanceBlur.maxSigma',
    StudioText('Distance blur', '远处模糊'),
    StudioText(
      'Blur increases with distance from the active line up to this limit. Set to 0 to disable.',
      '离当前句越远越模糊。此值为模糊上限，设为 0 关闭。',
    ),
  ),
  clearWhenBrowsing(
    'effects.distanceBlur.whenBrowsing',
    StudioText('Keep text sharp while browsing', '滑动选择时保持清晰'),
    StudioText(
      'Temporarily disable distance blur while browsing by setting whenBrowsing to false.',
      '开启后将 whenBrowsing 设为 false，手动浏览时暂时取消距离模糊。',
    ),
  ),
  lift(
    'motion.wordEffects.lift',
    StudioText('Word lift', '逐字上弹'),
    StudioText(
      'How far each word rises as it plays. Set to 0 to disable.',
      '唱到一个字时向上抬起的距离，设为 0 关闭。',
    ),
  ),
  liftDuration(
    'motion.wordEffects.liftDuration',
    StudioText('Lift duration', '上弹时长'),
    StudioText(
      'Time for a word to rise and return to its baseline.',
      '一个字从抬起到回落的动画时长。',
    ),
  ),
  floatAmplitude(
    'motion.wordEffects.floatAmplitude',
    StudioText('Float amplitude', '逐字悬浮'),
    StudioText(
      'How far characters float up and down. Set to 0 to disable.',
      '文字持续上下浮动的距离，设为 0 关闭。',
    ),
  ),
  floatMode(
    'motion.wordEffects.floatMode',
    StudioText('Float mode', '悬浮模式'),
    StudioText(
      'By default only highlighted characters float. Select the entire active line to keep floating with highlights off.',
      '默认仅高亮文字悬浮。关闭高亮后，只有选择当前句全部文字才会继续悬浮。',
    ),
  ),
  floatPeriod(
    'motion.wordEffects.floatPeriod',
    StudioText('Float period', '悬浮周期'),
    StudioText(
      'Time for one full cycle. Longer periods slow the motion.',
      '完成一次上下浮动所需的时间，周期越长浮动越慢。',
    ),
  ),
  floatStagger(
    'motion.wordEffects.floatStagger',
    StudioText('Character delay', '相邻字符延迟'),
    StudioText(
      'Offset the float cycle of each character relative to its neighbor.',
      '错开相邻字符的悬浮时间，避免同时起伏。',
    ),
  ),
  simulateTiming(
    'motion.wordEffects.simulateTiming',
    StudioText('Estimate word timing for LRC', 'LRC 模拟逐字时间'),
    StudioText(
      'Estimate word timing from the line duration. A final line with no end time highlights all at once.',
      '普通 LRC 按句子时长估算逐字时间。末句无结束时间时整句点亮。',
    ),
  ),
  highlight(
    'effects.highlight',
    StudioText('Highlight style', '高亮方式'),
    StudioText(
      'Overlay the played text with a color or gradient. Turn off to keep the base color.',
      '给已唱文字叠加纯色或渐变，关闭后保留基础文字颜色。',
    ),
  ),
  highlightColor(
    'effects.highlight.color',
    StudioText('Highlight color', '高亮颜色'),
    StudioText(
      'Color of the played text, independent of the active text opacity.',
      '已唱部分的文字颜色，独立于当前句文字透明度。',
    ),
  ),
  gradientStart(
    'effects.highlight.gradient.colors',
    StudioText('Gradient start', '渐变起点'),
    StudioText(
      'First highlight color. The gradient runs left to right by default.',
      '高亮渐变的起始颜色，默认从左向右过渡。',
    ),
  ),
  gradientEnd(
    'effects.highlight.gradient.colors',
    StudioText('Gradient end', '渐变终点'),
    StudioText('Last color in the highlight gradient.', '高亮渐变的结束颜色。'),
  ),
  tailFadeWidth(
    'effects.highlight.tailFadeWidth',
    StudioText('Highlight fade width', '高亮尾部柔化'),
    StudioText(
      'Width of the fade at the highlight boundary. Set to 0 for a sharp edge.',
      '已唱与未唱文字交界处的渐隐宽度，设为 0 显示清晰分界。',
    ),
  ),
  scrollDuration(
    'motion.scrollAnimation',
    StudioText('Scroll time · 100 px', '滚动时长 · 100px'),
    StudioText(
      'Time to scroll 100 logical pixels. Distance-based durations scale proportionally. Set to 0 to jump.',
      '滚动 100 逻辑像素的参考时长，按距离计时的配置会同比缩放。设为 0 立即定位。',
    ),
  ),
  scrollCurve(
    'motion.scrollAnimation.curve',
    StudioText('Scroll curve', '滚动曲线'),
    StudioText(
      'Controls how scrolling accelerates, slows down or bounces.',
      '控制滚动过程中的加速、减速或回弹。',
    ),
  ),
  enterDuration(
    'motion.lineTransition.enterDuration',
    StudioText('Enter duration', '进入时长'),
    StudioText(
      'Time for the next line to become active, independent of scrolling.',
      '下一句变为当前句的动画时长，与列表滚动时长独立。',
    ),
  ),
  exitDuration(
    'motion.lineTransition.exitDuration',
    StudioText('Exit duration', '退出时长'),
    StudioText(
      'Time for the previous line to return to its inactive style.',
      '上一句恢复普通样式的动画时长。',
    ),
    singleLineDescription: StudioText(
      'Time for the previous line to leave the view.',
      '上一句退出画面的动画时长。',
    ),
  ),
  edgeFade(
    'effects.edgeFade',
    StudioText('Edge fade', '边缘淡出'),
    StudioText(
      'Fade lyrics near the top and bottom of the view.',
      '文字靠近歌词区域顶部和底部时逐渐透明。',
    ),
  ),
  edgeFadeUnit(
    'effects.edgeFade',
    StudioText('Fade units', '淡出单位'),
    StudioText(
      'Use a fraction of the view height or a fixed distance in logical pixels.',
      '按歌词区域高度的比例计算，或使用固定的逻辑像素距离。',
    ),
  ),
  edgeFadeTop(
    'effects.edgeFade.top',
    StudioText('Top fade', '顶部淡出'),
    StudioText(
      'Distance the fade extends down from the top edge.',
      '从歌词区域顶部向下的渐隐范围。',
    ),
  ),
  edgeFadeBottom(
    'effects.edgeFade.bottom',
    StudioText('Bottom fade', '底部淡出'),
    StudioText(
      'Distance the fade extends up from the bottom edge.',
      '从歌词区域底部向上的渐隐范围。',
    ),
  ),
  countdownEnabled(
    'countdown.enabled',
    StudioText('Show countdown dots', '显示圆点倒计时'),
    StudioText(
      'Preview the next lyric during intros and breaks. Dots appear once playback starts. Turning this off disables countdowns in both modes.',
      '前奏和间奏时预览下一句，开始播放后才显示圆点。关闭后，两种显示模式都停用倒计时。',
    ),
  ),
  showDotsInActiveLine(
    'countdown.showDotsInActiveLine',
    StudioText('Show dots in single-line mode', '单句模式显示圆点'),
    StudioText(
      'Show dots above the next lyric once playback starts. Turning this on also enables list countdowns. Turn it off to keep just the lyric.',
      '开始播放后在下一句上方显示圆点。关闭后只预览歌词，开启时也会启用列表倒计时。',
    ),
  ),
  dotCount(
    'countdown.dotCount',
    StudioText('Dot count', '小圆点数量'),
    StudioText(
      'Dots fade from right to left and share the total fade time equally.',
      '圆点从右向左依次消退，均分总时长。改变数量不会改变总时长。',
    ),
  ),
  dotDuration(
    'countdown.dotDuration',
    StudioText('Total fade duration', '小圆点时长'),
    StudioText(
      'The last dot fades as the next line starts. Shorter gaps skip the countdown. A known startTs lets intro credits count toward the gap.',
      '整组圆点在下一句开始时完成消退。空白不足时不显示。已知 startTs 时可计入开唱前的署名时间。',
    ),
  ),
  breathDuration(
    'countdown.breathDuration',
    StudioText('Stronger pulse duration', '加强呼吸时长'),
    StudioText(
      'Dots pulse gently while waiting. Set how long the pulse intensifies before the fade, or set 0 to stop all pulsing.',
      '等待时圆点轻微呼吸。此时长决定消退前加强呼吸多久，设为 0 关闭全部呼吸。',
    ),
  ),

  interactive(
    'interaction.interactive',
    StudioText('Enable gestures', '允许手势交互'),
    StudioText(
      'Allow dragging to browse and tapping to select lyrics.',
      '允许拖动浏览和点按歌词，关闭后只展示播放效果。',
    ),
  ),
  selectionSnapMode(
    'interaction.selectionSnapMode',
    StudioText('Selection snapping', '选句吸附'),
    StudioText(
      'Align the selected line to its anchor without seeking the player.',
      '将选中句对齐到选句锚点，播放进度保持不变。',
    ),
  ),
  selectionSnapDelay(
    'interaction.selectionSnapDelay',
    StudioText('Snap delay', '吸附等待'),
    StudioText(
      'Wait this long after scrolling stops or dragging pauses before snapping.',
      '停止滚动或拖动停顿后，等待多久再将选中句对齐。',
    ),
  ),
  autoResume(
    'interaction.resumeDelay',
    StudioText('Resume following automatically', '自动恢复跟随'),
    StudioText(
      'Return to the active line after browsing. Set resumeDelay to null for manual return.',
      '手动浏览后自动回到当前播放句。将 resumeDelay 设为 null 时需手动返回。',
    ),
  ),
  resumeDelay(
    'interaction.resumeDelay',
    StudioText('Resume delay', '恢复等待'),
    StudioText(
      'Time to wait after browsing before following playback again.',
      '停止浏览后等待多久，再让歌词自动跟随播放。',
    ),
  ),
  resumeOnTap(
    'interaction.resumeOnTap',
    StudioText('Resume following on tap', '点按后恢复跟随'),
    StudioText(
      'Resume following playback after a tap. Handle seeking in onLineTap.',
      '点按歌词后恢复跟随。播放跳转需在 onLineTap 中实现。',
    ),
  );

  const PresetControl(
    this.api,
    this.label,
    this.description, {
    this.singleLineDescription,
  });

  final String api;
  final StudioText label;
  final StudioText description;
  final StudioText? singleLineDescription;
}
