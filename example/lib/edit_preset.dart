// @dart=3.8

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'demo_line_transitions.dart';
import 'demo_presets.dart';
import 'preset_export.dart';
import 'preset_help.dart';
import 'scroll_tuning.dart';
import 'studio_localizations.dart';
import 'studio_state.dart';
import 'studio_theme.dart';

const _curves = <Curve, StudioText>{
  Curves.easeOutCubic: StudioText('Ease out', '平滑减速'),
  Curves.easeOut: StudioText('Gentle ease out', '缓慢减速'),
  Curves.linear: StudioText('Linear', '匀速'),
  Curves.easeInCubic: StudioText('Ease in', '渐入'),
  Curves.easeInOut: StudioText('Gentle ease in and out', '平滑渐入渐出'),
  Curves.easeInOutCubic: StudioText('Ease in and out', '渐入渐出'),
  Curves.easeOutBack: StudioText('Overshoot', '回弹'),
  Curves.bounceOut: StudioText('Bounce', '弹跳'),
  Curves.elasticOut: StudioText('Elastic', '弹簧'),
};

class EditPreset extends StatefulWidget {
  const EditPreset({super.key, required this.state, this.scrollController});
  final StudioState state;
  final ScrollController? scrollController;
  @override
  State<EditPreset> createState() => _EditPresetState();
}

// Sheet resizing and conditional controls can remove a single slider before
// onChangeEnd, even while the inspector itself stays mounted.
class _SliderGesture extends StatefulWidget {
  const _SliderGesture({
    required super.key,
    required this.begin,
    required this.change,
    required this.builder,
  });
  final StudioGesture Function() begin;
  final ValueChanged<double> change;
  final Widget Function(_SliderGestureState) builder;

  @override
  State<_SliderGesture> createState() => _SliderGestureState();
}

class _SliderGestureState extends State<_SliderGesture> {
  StudioGesture? _gesture;

  void start(double _) => _gesture = widget.begin();

  void change(double value) {
    if (mounted && (_gesture?.active ?? true)) widget.change(value);
  }

  void end(double _) {
    _gesture?.end();
    _gesture = null;
  }

  @override
  Widget build(BuildContext context) => widget.builder(this);

  @override
  void dispose() {
    final gesture = _gesture;
    if (gesture != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => gesture.end());
    }
    super.dispose();
  }
}

class _EditPresetState extends State<EditPreset> {
  int _tab = 0;
  PresetControl? get _dragging => widget.state.dragControl;
  LyricPreset? _copiedPreset;
  LyricPreset get p => widget.state.preset;
  TextStyle get _activeText => p.text.textStyle.merge(p.text.activeTextStyle);
  TextStyle get _activeTranslation =>
      (p.text.translationInheritsTextStyle
              ? p.text.textStyle
              : const TextStyle())
          .merge(p.text.translationTextStyle)
          .merge(p.text.activeTranslationTextStyle);
  void update(LyricPreset value) => widget.state.update(value);

  // A second pointer can change another control while a slider is held.
  void _discreteEdit(VoidCallback edit) {
    widget.state.endGesture();
    edit();
  }

  void _updateText(LyricTextConfig value) => update(p.copyWith(text: value));
  void _updateLayout(LyricLayoutConfig value) =>
      update(p.copyWith(layout: value));
  void _updateMotion(LyricMotionConfig value) =>
      update(p.copyWith(motion: value));
  void _updateEffects(LyricEffectsConfig value) =>
      update(p.copyWith(effects: value));
  void _updateInteraction(LyricInteractionConfig value) =>
      update(p.copyWith(interaction: value));
  void _updateCountdown(LyricCountdown value) =>
      update(p.copyWith(countdown: value));

  Future<bool> _copyCode(
    BuildContext context,
    String code,
    DemoPreset demo,
    LyricPreset source,
  ) async {
    // The clipboard request and snackbar action can outlive the editor sheet.
    final host = Overlay.of(context).context;
    try {
      await Clipboard.setData(ClipboardData(text: code));
    } catch (_) {
      if (!host.mounted) return false;
      ScaffoldMessenger.of(host).showSnackBar(
        SnackBar(
          content: Text(
            host.tr(
              'Clipboard unavailable. Select and copy the code manually.',
              '剪贴板不可用，请在代码预览中手动复制。',
            ),
          ),
          action: SnackBarAction(
            label: host.tr('View code', '查看代码'),
            onPressed: () {
              if (host.mounted) _showCode(host, demo, source);
            },
          ),
        ),
      );
      return false;
    }
    if (mounted) setState(() => _copiedPreset = source);
    return true;
  }

  void _export() {
    final demo = widget.state.selected;
    try {
      final code = exportPreset(demo, p, chinese: context.isChinese);
      _copyCode(context, code, demo, p);
    } on UnsupportedError catch (error) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_exportError(context, error))));
    }
  }

  String _exportError(BuildContext context, UnsupportedError error) =>
      context.tr('Export failed. ${error.message}', '导出失败。${error.message}');

  void _showCode(
    BuildContext context,
    DemoPreset demo,
    LyricPreset source,
  ) => showDialog<void>(
    context: context,
    builder: (context) {
      // Keep the selected draft, but refresh comments if the system locale changes.
      final String code;
      try {
        code = exportPreset(demo, source, chinese: context.isChinese);
      } on UnsupportedError catch (error) {
        return AlertDialog(
          content: Text(_exportError(context, error)),
          actions: [_closeButton(context)],
        );
      }
      return AlertDialog(
        title: Text(context.tr('Use in your app', '应用到你的项目')),
        content: SizedBox(
          width: 640,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr(
                    'Pass lyricPreset to LyricView and sync your LyricController with playback. '
                        'Your app supplies the player, background and line selection toolbar.',
                    '将 lyricPreset 传给 LyricView，用 LyricController 同步播放进度。播放器、背景和选句浮条由应用提供。',
                  ),
                  style: const TextStyle(fontSize: 12, height: 1.6),
                ),
                const SizedBox(height: 16),
                SelectableText(
                  code,
                  key: const ValueKey('preset-code'),
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    height: 1.6,
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          _closeButton(context),
          FilledButton.icon(
            onPressed: () async {
              final copied = await _copyCode(context, code, demo, source);
              if (copied && context.mounted) Navigator.pop(context);
            },
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: Text(context.tr('Copy code', '复制代码')),
          ),
        ],
      );
    },
  );

  Widget _closeButton(BuildContext context) => TextButton(
    onPressed: () => Navigator.pop(context),
    child: Text(context.tr('Close', '关闭')),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxHeight < 420;
      // A collapsed landscape sheet may not fit both the tabs and the footer.
      final scrollActions = constraints.maxHeight < 170;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!compact) _header(compact: false),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xFFECEEE6),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  for (final (i, label) in [
                    context.tr('Text', '文字'),
                    context.tr('Layout', '布局'),
                    context.tr('Motion', '动效'),
                    context.tr('Input', '交互'),
                  ].indexed)
                    Expanded(
                      child: Semantics(
                        selected: _tab == i,
                        child: InkWell(
                          key: ValueKey('inspector-tab-$i'),
                          borderRadius: BorderRadius.circular(9),
                          onTap: () {
                            if (_tab == i) return;
                            widget.state.endGesture();
                            setState(() => _tab = i);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            decoration: BoxDecoration(
                              color: _tab == i
                                  ? Colors.white
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            alignment: Alignment.center,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                label,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: _tab == i
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                  color: _tab == i ? studioInk : studioMuted,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: ListView(
              // Each display mode has its own motion controls.
              key: PageStorageKey(
                _tab == 2
                    ? 'motion-${widget.state.selected.id}-${p.displayMode.name}'
                    : 'inspector-$_tab',
              ),
              controller: widget.scrollController,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              children: [
                if (compact) _header(compact: true),
                if (scrollActions) _actions(),
                ...switch (_tab) {
                  0 => _typography(),
                  1 => _layout(),
                  2 => _motion(),
                  _ => _interaction(),
                },
              ],
            ),
          ),
          if (!scrollActions) _actions(),
        ],
      );
    },
  );

  Widget _actions() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: studioLine)),
    ),
    child: Column(
      children: [
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                key: const ValueKey('copy-preset'),
                onPressed: _export,
                icon: Icon(
                  _copiedPreset == p ? Icons.check_rounded : Icons.copy_rounded,
                  size: 16,
                ),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(context.tr('Copy config', '复制配置')),
                ),
              ),
            ),
            const SizedBox(width: 4),
            TextButton(
              onPressed: widget.state.isModified(widget.state.selected)
                  ? () => _discreteEdit(widget.state.reset)
                  : null,
              child: Text(
                context.tr('Reset', '重置'),
                style: const TextStyle(fontSize: 12),
              ),
            ),
            IconButton(
              tooltip: context.tr('View code', '查看接入代码'),
              onPressed: () => _showCode(context, widget.state.selected, p),
              icon: const Icon(Icons.code_rounded, size: 20),
            ),
          ],
        ),
        if (_copiedPreset == p ||
            widget.state.isModified(widget.state.selected))
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              _copiedPreset == p
                  ? context.tr('Dart config copied', '已复制 Dart 配置')
                  : context.tr('Copy to save your changes.', '关闭应用前请复制保存修改。'),
              style: const TextStyle(fontSize: 10, color: studioMuted),
            ),
          ),
      ],
    ),
  );

  Widget _header({required bool compact}) => Padding(
    padding: EdgeInsets.fromLTRB(
      compact ? 0 : 20,
      compact ? 0 : 18,
      compact ? 0 : 12,
      compact ? 4 : 12,
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            widget.state.selected.name.of(context),
            style: TextStyle(
              fontSize: compact ? 16 : 18,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        IconButton(
          tooltip: context.tr('Undo', '撤销修改'),
          onPressed: widget.state.canUndo ? widget.state.undo : null,
          icon: const Icon(Icons.undo_rounded, size: 18),
        ),
        IconButton(
          tooltip: context.tr('Redo', '重做修改'),
          onPressed: widget.state.canRedo ? widget.state.redo : null,
          icon: const Icon(Icons.redo_rounded, size: 18),
        ),
      ],
    ),
  );

  List<Widget> _typography() => [
    _section(
      context.tr('Lyrics', '歌词文字'),
      context.tr(
        'Tap the code icon to see the LyricPreset field.',
        '点按代码图标查看对应的 LyricPreset 字段。',
      ),
    ),
    if (p.layout.layoutMode == LyricLayoutMode.fixed)
      _note(
        context.tr(
          'Fixed wrapping uses the active style for all lines. Select reflow under Layout to use both font sizes.',
          '「保持换行位置」按当前句样式统一排版。要使用两种字号，请在布局中选择「随字号重新换行」。',
        ),
      ),
    _slider(
      PresetControl.fontSize,
      p.text.textStyle.fontSize ?? 14,
      10,
      48,
      (v) => _updateText(
        p.text.copyWith(textStyle: p.text.textStyle.copyWith(fontSize: v)),
      ),
      unit: 'px',
    ),
    _slider(
      PresetControl.activeFontSize,
      _activeText.fontSize ?? 18,
      10,
      60,
      (v) => _updateText(
        p.text.copyWith(
          activeTextStyle: p.text.activeTextStyle.copyWith(fontSize: v),
        ),
      ),
      unit: 'px',
    ),
    _choice(
      PresetControl.activeFontWeight,
      _activeText.fontWeight ?? FontWeight.normal,
      {
        FontWeight.w400: context.tr('Regular 400', '常规 400'),
        FontWeight.w500: context.tr('Medium 500', '中等 500'),
        FontWeight.w600: context.tr('Semibold 600', '半粗 600'),
        FontWeight.w700: context.tr('Bold 700', '加粗 700'),
        FontWeight.w800: context.tr('Extra bold 800', '特粗 800'),
      },
      (v) => _updateText(
        p.text.copyWith(
          activeTextStyle: p.text.activeTextStyle.copyWith(fontWeight: v),
        ),
      ),
    ),
    _slider(
      PresetControl.opacity,
      (p.text.textStyle.color ?? Colors.white).a,
      0,
      1,
      (v) => _updateText(
        p.text.copyWith(
          textStyle: p.text.textStyle.copyWith(
            color: (p.text.textStyle.color ?? Colors.white).withValues(
              alpha: v,
            ),
          ),
        ),
      ),
      percent: true,
    ),
    _slider(
      PresetControl.activeOpacity,
      (_activeText.color ?? Colors.white).a,
      0,
      1,
      (v) => _updateText(
        p.text.copyWith(
          activeTextStyle: p.text.activeTextStyle.copyWith(
            color: (_activeText.color ?? Colors.white).withValues(alpha: v),
          ),
        ),
      ),
      percent: true,
    ),
    _palette(
      PresetControl.activeColor,
      _activeText.color ?? Colors.white,
      (v) => _updateText(
        p.text.copyWith(
          activeTextStyle: p.text.activeTextStyle.copyWith(
            color: v.withValues(alpha: (_activeText.color ?? Colors.white).a),
          ),
        ),
      ),
    ),
    _section(context.tr('Translation', '歌词译文')),
    _toggle(
      PresetControl.showTranslation,
      p.text.showTranslation,
      (v) => _updateText(p.text.copyWith(showTranslation: v)),
    ),
    if (p.text.showTranslation) ...[
      _slider(
        PresetControl.translationFontSize,
        p.text.translationTextStyle.fontSize ?? 12,
        8,
        32,
        (v) => _updateText(
          p.text.copyWith(
            translationTextStyle: p.text.translationTextStyle.copyWith(
              fontSize: v,
            ),
          ),
        ),
        unit: 'px',
      ),
      _slider(
        PresetControl.activeTranslationFontSize,
        _activeTranslation.fontSize ?? 12,
        8,
        36,
        (v) => _updateText(
          p.text.copyWith(
            activeTranslationTextStyle: p.text.activeTranslationTextStyle
                .copyWith(fontSize: v),
          ),
        ),
        unit: 'px',
      ),
      _slider(
        PresetControl.translationSpacing,
        p.layout.translationSpacing,
        0,
        32,
        (v) => _updateLayout(p.layout.copyWith(translationSpacing: v)),
        unit: 'px',
      ),
    ],
  ];

  List<Widget> _layout() => [
    _section(context.tr('Display and wrapping', '显示与换行')),
    _choice(PresetControl.displayMode, p.displayMode, {
      LyricDisplayMode.scrollable: context.tr('Multiline list', '多行列表'),
      LyricDisplayMode.activeLine: context.tr('Active line only', '仅当前句'),
    }, widget.state.setDisplayMode),
    if (p.displayMode == LyricDisplayMode.activeLine)
      _toggle(
        PresetControl.holdLastLine,
        p.holdLastLine,
        (v) => update(p.copyWith(holdLastLine: v)),
      ),
    _choice(
      PresetControl.layoutMode,
      p.layout.layoutMode,
      {
        LyricLayoutMode.dualStyle: context.tr('Reflow on resize', '随字号重新换行'),
        LyricLayoutMode.fixed: context.tr('Fixed wrapping', '保持换行位置'),
      },
      (value) => _updateLayout(p.layout.copyWith(layoutMode: value)),
    ),
    _note(
      p.layout.layoutMode == LyricLayoutMode.dualStyle
          ? context.tr(
              'Each style wraps separately. At 30 px, a line that fits on two rows at 23 px may need three.',
              '普通句和当前句分别排版。字号从 23 变为 30 时，同一句可能从两行变成三行。',
            )
          : context.tr(
              'All lines wrap using the active style. Line breaks stay fixed during transitions.',
              '统一按当前句样式计算换行，切句时保持断行位置。',
            ),
    ),
    _section(context.tr('Alignment and spacing', '对齐与间距')),
    _choice(
      PresetControl.textAlign,
      p.layout.textAlign,
      {
        TextAlign.start: context.tr('Left', '靠左'),
        TextAlign.center: context.tr('Center', '居中'),
        TextAlign.end: context.tr('Right', '靠右'),
      },
      (v) => _updateLayout(p.layout.copyWith(textAlign: v)),
    ),
    _choice(
      PresetControl.contentAlignment,
      p.layout.contentAlignment,
      {
        LyricContentAlignment.start: context.tr('Left', '靠左'),
        LyricContentAlignment.center: context.tr('Center', '居中'),
        LyricContentAlignment.end: context.tr('Right', '靠右'),
      },
      (v) => _updateLayout(p.layout.copyWith(contentAlignment: v)),
    ),
    _slider(
      PresetControl.lineSpacing,
      p.layout.lineSpacing,
      0,
      80,
      (v) => _updateLayout(p.layout.copyWith(lineSpacing: v)),
      unit: 'px',
    ),
    _slider(
      PresetControl.horizontalPadding,
      p.layout.padding.resolve(TextDirection.ltr).left,
      0,
      80,
      (v) => _updateLayout(
        p.layout.copyWith(
          padding: EdgeInsets.symmetric(
            horizontal: v,
            vertical: p.layout.padding.resolve(TextDirection.ltr).top,
          ),
        ),
      ),
      unit: 'px',
    ),
    _section(
      context.tr('Line anchors', '歌词停留位置'),
      context.tr(
        'Enable the anchor guide to check the active line position.',
        '打开锚点辅助线可查看当前句的停留位置。',
      ),
    ),
    ..._anchor(
      p.layout.activeAnchor,
      (v) => _updateLayout(p.layout.copyWith(activeAnchor: v)),
      active: true,
    ),
    ..._anchor(
      p.layout.selectionAnchor,
      (v) => _updateLayout(p.layout.copyWith(selectionAnchor: v)),
      active: false,
    ),
  ];

  List<Widget> _anchor(
    LyricAnchor anchor,
    ValueChanged<LyricAnchor> change, {
    required bool active,
  }) => [
    _choice(
      active
          ? PresetControl.activeAnchorUnit
          : PresetControl.selectionAnchorUnit,
      anchor.isFraction,
      {
        true: context.tr('Relative to height', '按区域高度'),
        false: context.tr('Pixels from top', '距顶部像素'),
      },
      (fraction) => change(
        fraction
            ? LyricAnchor.fraction(.5, target: anchor.target)
            : LyricAnchor.pixels(160, target: anchor.target),
      ),
    ),
    _slider(
      active
          ? PresetControl.activeAnchorPosition
          : PresetControl.selectionAnchorPosition,
      anchor.position,
      0,
      anchor.isFraction ? 1 : 600,
      (v) => change(
        anchor.isFraction
            ? LyricAnchor.fraction(v, target: anchor.target)
            : LyricAnchor.pixels(v, target: anchor.target),
      ),
      percent: anchor.isFraction,
      unit: anchor.isFraction ? '' : 'px',
    ),
    _choice(
      active
          ? PresetControl.activeAnchorTarget
          : PresetControl.selectionAnchorTarget,
      anchor.target,
      {
        LyricAnchorTarget.mainText: context.tr('Lyrics', '正文中心'),
        LyricAnchorTarget.translationText: context.tr('Translation', '译文中心'),
        LyricAnchorTarget.lineCenter: context.tr(
          'Lyrics and translation',
          '含译文的整体中心',
        ),
      },
      (v) => change(
        anchor.isFraction
            ? LyricAnchor.fraction(anchor.position, target: v)
            : LyricAnchor.pixels(anchor.position, target: v),
      ),
    ),
  ];

  List<Widget> _edgeTransform() {
    final transform = p.effects.edgeTransform;
    void apply(LyricEdgeTransform value) =>
        _updateEffects(p.effects.copyWith(edgeTransform: value));

    final roll = [
      if (MediaQuery.disableAnimationsOf(context))
        _note(
          context.tr(
            'Reduce Motion is on. The preview skips 3D transforms.',
            '系统已开启「减少动态效果」，预览中不会显示 3D 变换。',
          ),
        ),
      _slider(
        PresetControl.cylinderCurvature,
        transform.cylinderCurvature,
        0,
        2,
        (v) => apply(
          p.effects.edgeTransform.copyWith(
            cylinderCurvature: (v * 100).round() / 100,
          ),
        ),
        divisions: 200,
        resetValue: 0,
        percent: true,
      ),
    ];
    if (p.displayMode == LyricDisplayMode.activeLine) {
      return [_section(context.tr('Single-line roll', '滚筒切句')), ...roll];
    }
    return [
      Row(
        key: const ValueKey('edge-transform-header'),
        children: [
          Expanded(
            child: Text(
              context.tr('3D transform', '3D 变换'),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
          TextButton(
            key: const ValueKey('reset-edge-transform'),
            onPressed: transform.isIdentity
                ? null
                : () => _discreteEdit(
                    () => apply(
                      LyricEdgeTransform(rotateFade: transform.rotateFade),
                    ),
                  ),
            child: Text(
              context.tr('Flatten', '归零'),
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Text(
          context.tr(
            'Curvature and Y tilt affect the entire list. Other values apply half a view height from the anchor. Tap a value to reset it.',
            '滚筒曲率和 Y 轴倾斜作用于整列歌词，其余四项在距锚点半屏处达到设定值。点按数值可单独复原。',
          ),
          style: const TextStyle(fontSize: 11, height: 1.6, color: studioMuted),
        ),
      ),
      ...roll,
      _slider(
        PresetControl.rotateX,
        transform.rotateX,
        -75,
        75,
        (v) => apply(
          p.effects.edgeTransform.copyWith(rotateX: v.round().toDouble()),
        ),
        divisions: 150,
        resetValue: 0,
        unit: '°',
      ),
      _slider(
        PresetControl.rotateY,
        transform.rotateY,
        -60,
        60,
        (v) => apply(
          p.effects.edgeTransform.copyWith(rotateY: v.round().toDouble()),
        ),
        divisions: 120,
        resetValue: 0,
        unit: '°',
      ),
      _slider(
        PresetControl.rotateZ,
        transform.rotateZ,
        -30,
        30,
        (v) => apply(
          p.effects.edgeTransform.copyWith(rotateZ: v.round().toDouble()),
        ),
        divisions: 60,
        resetValue: 0,
        unit: '°',
      ),
      _slider(
        PresetControl.offsetX,
        transform.offsetX,
        -80,
        80,
        (v) => apply(
          p.effects.edgeTransform.copyWith(offsetX: v.round().toDouble()),
        ),
        divisions: 160,
        resetValue: 0,
        unit: 'px',
      ),
      _slider(
        PresetControl.edgeScale,
        transform.scale,
        .5,
        1,
        (v) => apply(
          p.effects.edgeTransform.copyWith(scale: (v * 100).round() / 100),
        ),
        divisions: 50,
        resetValue: 1,
        percent: true,
      ),
    ];
  }

  List<Widget> _motion() => [
    if (p.hasCamera) ...[
      _section(
        context.tr('Camera movement', '空间运镜'),
        context.tr(
          'The camera pans, rises and falls as it moves in and out. It travels less between short lines.',
          '镜头随播放进度缓慢推近、拉远、横移或升降。遇到短句时，移动幅度会减小。',
        ),
      ),
      _toggle(
        PresetControl.spatialLines,
        p.effects.camera.showLines,
        (v) => _updateEffects(
          p.effects.copyWith(camera: p.effects.camera.copyWith(showLines: v)),
        ),
      ),
      if (p.effects.camera.showLines) ..._spatialLineStyle(),
      if (MediaQuery.disableAnimationsOf(context))
        _note(
          context.tr(
            'Reduce Motion is on. The preview skips camera movement.',
            '系统已开启「减少动态效果」，预览中镜头保持静止。',
          ),
        ),
      _section(context.tr('Word motion', '逐字运动')),
    ] else
      ..._rowMotion(),
    ..._wordsAndHighlight(),
    if (p.displayMode == LyricDisplayMode.scrollable) ..._scrollTiming(),
    if (!p.hasCamera) ..._edgeFade(),
    ..._countdown(),
  ];

  List<Widget> _spatialLineStyle() {
    void apply(LyricCamera camera) =>
        _updateEffects(p.effects.copyWith(camera: camera));

    return [
      _palette(
        PresetControl.lineColor,
        p.effects.camera.lineColor,
        (v) => apply(p.effects.camera.copyWith(lineColor: v)),
        onInherit: () => apply(p.effects.camera.copyWith(clearLineColor: true)),
      ),
      _slider(
        PresetControl.lineWidthFactor,
        p.effects.camera.lineWidthFactor,
        .5,
        2,
        (v) => apply(
          p.effects.camera.copyWith(lineWidthFactor: (v * 100).round() / 100),
        ),
        divisions: 30,
        resetValue: 1,
        percent: true,
      ),
      _slider(
        PresetControl.lineOpacity,
        p.effects.camera.lineOpacity,
        0,
        1,
        (v) => apply(
          p.effects.camera.copyWith(lineOpacity: (v * 100).round() / 100),
        ),
        divisions: 100,
        resetValue: 1,
        percent: true,
      ),
      _toggle(
        PresetControl.showLineLights,
        p.effects.camera.showLineLights,
        (v) => apply(p.effects.camera.copyWith(showLineLights: v)),
      ),
    ];
  }

  List<Widget> _rowMotion() {
    final scrollable = p.displayMode == LyricDisplayMode.scrollable;
    final transition = widget.state.selectedTransition;
    // Keep the slider in place even when its value reaches zero.
    final transformFirst = scrollable
        ? !widget.state.selected.preset.effects.edgeTransform.isIdentity
        : p.motion.lineTransition.enabled &&
              transition != DemoLineTransition.mist;
    return [
      if (transformFirst) ..._edgeTransform(),
      _choice<DemoLineTransition?>(
        PresetControl.lineTransition,
        transition,
        {
          for (final item in demoLineTransitions) item: item.label.of(context),
          if (transition == null) null: context.tr('Custom', '当前自定义'),
        },
        (item) {
          if (item != null) {
            _updateMotion(
              p.motion.copyWith(lineTransition: item.forMode(p.displayMode)),
            );
          }
        },
      ),
      _note(
        transition?.description.of(context) ??
            context.tr(
              'Adjust the duration without changing the custom effect.',
              '可单独调整时长，保留自定义效果。',
            ),
      ),
      if (scrollable && !transformFirst) ..._edgeTransform(),
      if (scrollable) ..._scrollMotion() else ..._transitionTiming(),
      ..._distanceBlur(),
      if (!scrollable) _section(context.tr('Word motion', '逐字运动')),
    ];
  }

  List<Widget> _scrollMotion() {
    final lines = p.motion.lineMotion;
    void apply(LyricLineMotion value) =>
        _updateMotion(p.motion.copyWith(lineMotion: value));

    // Keep a slider mounted until onChangeEnd records the edit, even when
    // dragging to zero disables the motion that normally shows it.
    final showWave =
        lines.waveAmplitude > 0 || _dragging == PresetControl.waveAmplitude;
    return [
      _section(context.tr('Line and word motion', '行间与逐字运动')),
      _choice(
        PresetControl.lineMotion,
        lines.waveAmplitude > 0
            ? 2
            : lines.maxLag > 0
            ? 1
            : 0,
        {
          0: context.tr('In sync', '同步移动'),
          1: context.tr('Staggered', '错位移动'),
          2: context.tr('Wave', '波浪移动'),
        },
        (value) => _updateMotion(
          p.motion.copyWith(
            lineMotion: value == 0
                ? const LyricLineMotion()
                : LyricLineMotion(
                    delay: const Duration(milliseconds: 35),
                    maxDelay: const Duration(milliseconds: 140),
                    maxLag: 64,
                    waveAmplitude: value == 2 ? 12 : 0,
                    waveDuration: const Duration(milliseconds: 600),
                  ),
          ),
        ),
      ),
      if (lines.maxLag > 0 ||
          showWave ||
          _dragging == PresetControl.maxLag) ...[
        _slider(
          PresetControl.lineDelay,
          lines.delay.inMilliseconds.toDouble(),
          0,
          100,
          (v) =>
              apply(lines.copyWith(delay: Duration(milliseconds: v.round()))),
          unit: 'ms',
        ),
        _slider(
          PresetControl.maxDelay,
          lines.maxDelay.inMilliseconds.toDouble(),
          0,
          500,
          (v) => apply(
            lines.copyWith(maxDelay: Duration(milliseconds: v.round())),
          ),
          unit: 'ms',
        ),
        _slider(
          PresetControl.maxLag,
          lines.maxLag,
          0,
          120,
          (v) => apply(lines.copyWith(maxLag: v)),
          unit: 'px',
        ),
      ],
      if (showWave) ...[
        _slider(
          PresetControl.waveAmplitude,
          lines.waveAmplitude,
          0,
          24,
          (v) => apply(lines.copyWith(waveAmplitude: v)),
          unit: 'px',
        ),
        _slider(
          PresetControl.waveDuration,
          lines.waveDuration.inMilliseconds.toDouble(),
          0,
          1500,
          (v) => apply(
            lines.copyWith(waveDuration: Duration(milliseconds: v.round())),
          ),
          unit: 'ms',
        ),
      ],
      _toggle(
        PresetControl.jumpScrollThreshold,
        p.motion.jumpScrollThreshold != null,
        (value) => _updateMotion(
          p.motion.copyWith(
            jumpScrollThreshold: value ? 1 : null,
            clearJumpScrollThreshold: !value,
          ),
        ),
      ),
    ];
  }

  List<Widget> _distanceBlur() {
    final blur = p.effects.distanceBlur;
    void apply(LyricDistanceBlur value) =>
        _updateEffects(p.effects.copyWith(distanceBlur: value));

    return [
      _slider(
        PresetControl.distanceBlur,
        blur.maxSigma,
        0,
        8,
        (value) => apply(blur.copyWith(maxSigma: value)),
        unit: 'σ',
      ),
      if (p.displayMode == LyricDisplayMode.scrollable && blur.maxSigma > 0)
        _toggle(
          PresetControl.clearWhenBrowsing,
          !blur.whenBrowsing,
          (value) => apply(blur.copyWith(whenBrowsing: !value)),
        ),
    ];
  }

  List<Widget> _wordsAndHighlight() {
    final words = p.motion.wordEffects;
    void apply(LyricWordEffects value) =>
        _updateMotion(p.motion.copyWith(wordEffects: value));

    return [
      _slider(
        PresetControl.lift,
        words.lift,
        0,
        12,
        (value) => apply(words.copyWith(lift: value)),
        unit: 'px',
      ),
      if (words.lift > 0)
        _slider(
          PresetControl.liftDuration,
          words.liftDuration.inMilliseconds.toDouble(),
          0,
          1500,
          (v) => apply(
            words.copyWith(liftDuration: Duration(milliseconds: v.round())),
          ),
          unit: 'ms',
        ),
      _slider(
        PresetControl.floatAmplitude,
        words.floatAmplitude,
        0,
        6,
        (value) => apply(words.copyWith(floatAmplitude: value)),
        unit: 'px',
      ),
      if (words.floatAmplitude > 0) ...[
        _choice(
          PresetControl.floatMode,
          words.floatMode,
          {
            LyricFloatMode.highlighted: context.tr('Highlighted text', '仅高亮文字'),
            LyricFloatMode.all: context.tr('Entire active line', '当前句全部文字'),
          },
          (value) => apply(words.copyWith(floatMode: value)),
        ),
        _slider(
          PresetControl.floatPeriod,
          words.floatPeriod.inMilliseconds.toDouble(),
          1000,
          10000,
          (v) => apply(
            words.copyWith(floatPeriod: Duration(milliseconds: v.round())),
          ),
          unit: 'ms',
        ),
        _slider(
          PresetControl.floatStagger,
          words.floatStagger.inMilliseconds.toDouble(),
          0,
          500,
          (v) => apply(
            words.copyWith(floatStagger: Duration(milliseconds: v.round())),
          ),
          unit: 'ms',
        ),
      ],
      _toggle(
        PresetControl.simulateTiming,
        words.simulateTiming,
        (value) => apply(words.copyWith(simulateTiming: value)),
      ),
      _section(
        context.tr('Highlighting', '已唱文字高亮'),
        context.tr(
          'Turn on “Estimate word timing for LRC” to highlight plain LRC one character at a time when the line duration is known.',
          '开启「LRC 模拟逐字时间」后，时长已知的普通 LRC 歌词会逐字高亮。',
        ),
      ),
      _choice(
        PresetControl.highlight,
        !p.effects.highlight.enabled
            ? 0
            : p.effects.highlight.gradient == null
            ? 1
            : 2,
        {
          0: context.tr('Off', '关闭'),
          1: context.tr('Solid', '纯色'),
          2: context.tr('Gradient', '渐变'),
        },
        (v) => _updateEffects(
          p.effects.copyWith(
            highlight: switch (v) {
              0 => const LyricHighlight.none(),
              1 => LyricHighlight.solid(
                widget.state.selected.accent,
                tailFadeWidth: 28,
              ),
              _ => LyricHighlight.gradient(
                LinearGradient(
                  colors: [
                    widget.state.selected.accent,
                    const Color(0xFF90E9EE),
                  ],
                ),
                tailFadeWidth: 28,
              ),
            },
          ),
        ),
      ),
      if (p.effects.highlight.enabled) ...[
        _palette(
          p.effects.highlight.gradient == null
              ? PresetControl.highlightColor
              : PresetControl.gradientStart,
          p.effects.highlight.color ??
              p.effects.highlight.gradient!.colors.first,
          (v) => _highlightColor(v, false),
        ),
        if (p.effects.highlight.gradient != null)
          _palette(
            PresetControl.gradientEnd,
            p.effects.highlight.gradient!.colors.last,
            (v) => _highlightColor(v, true),
          ),
        _slider(
          PresetControl.tailFadeWidth,
          p.effects.highlight.tailFadeWidth,
          0,
          100,
          (v) => _updateEffects(
            p.effects.copyWith(
              highlight: p.effects.highlight.gradient != null
                  ? LyricHighlight.gradient(
                      p.effects.highlight.gradient!,
                      tailFadeWidth: v,
                    )
                  : LyricHighlight.solid(
                      p.effects.highlight.color!,
                      tailFadeWidth: v,
                    ),
            ),
          ),
          unit: 'px',
        ),
      ],
    ];
  }

  List<Widget> _scrollTiming() {
    final scroll = p.motion.scrollAnimation.resolve(100);
    return [
      _section(
        context.tr('Scroll and transition timing', '滚动与切句时间'),
        p.motion.scrollAnimation.resolver != null
            ? context.tr(
                'Duration scales with scroll distance. Adjusting it preserves the preset’s timing function.',
                '保留预设的距离时长计算，调整时按比例缩放。',
              )
            : null,
      ),
      _slider(
        PresetControl.scrollDuration,
        scroll.duration.inMilliseconds.toDouble(),
        0,
        3000,
        (v) => _updateMotion(
          p.motion.copyWith(
            scrollAnimation: tuneScroll(
              (widget.state.gestureStart ?? p).motion.scrollAnimation,
              milliseconds: v.round(),
            ),
          ),
        ),
        unit: 'ms',
      ),
      _choice(
        PresetControl.scrollCurve,
        scroll.curve,
        {
          if (!_curves.containsKey(scroll.curve))
            scroll.curve: context.tr('Custom', '自定义'),
          for (final entry in _curves.entries)
            entry.key: entry.value.of(context),
        },
        (curve) {
          if (_curves.containsKey(curve)) {
            _updateMotion(
              p.motion.copyWith(
                scrollAnimation: tuneScroll(
                  p.motion.scrollAnimation,
                  curve: curve,
                ),
              ),
            );
          }
        },
      ),
      ..._transitionTiming(),
    ];
  }

  List<Widget> _transitionTiming() {
    return [
      if (p.motion.lineTransition.enabled) ...[
        _slider(
          PresetControl.enterDuration,
          p.motion.lineTransition.enterDuration.inMilliseconds.toDouble(),
          0,
          1500,
          (v) => _updateMotion(
            p.motion.copyWith(
              lineTransition: p.motion.lineTransition.copyWith(
                enterDuration: Duration(milliseconds: v.round()),
                exitDuration: p.motion.lineTransition.exitDuration,
                enterCurve: p.motion.lineTransition.enterCurve,
                exitCurve: p.motion.lineTransition.exitCurve,
              ),
            ),
          ),
          unit: 'ms',
        ),
        _slider(
          PresetControl.exitDuration,
          p.motion.lineTransition.exitDuration.inMilliseconds.toDouble(),
          0,
          1500,
          (v) => _updateMotion(
            p.motion.copyWith(
              lineTransition: p.motion.lineTransition.copyWith(
                enterDuration: p.motion.lineTransition.enterDuration,
                exitDuration: Duration(milliseconds: v.round()),
                enterCurve: p.motion.lineTransition.enterCurve,
                exitCurve: p.motion.lineTransition.exitCurve,
              ),
            ),
          ),
          unit: 'ms',
        ),
      ],
    ];
  }

  List<Widget> _edgeFade() {
    return [
      _section(context.tr('Edge fading', '顶部与底部渐隐')),
      _toggle(
        PresetControl.edgeFade,
        p.effects.edgeFade.enabled,
        (v) => _updateEffects(
          p.effects.copyWith(
            edgeFade: v
                ? const LyricEdgeFade.fraction(top: .12, bottom: .2)
                : const LyricEdgeFade.none(),
          ),
        ),
      ),
      if (p.effects.edgeFade.enabled) ...[
        _choice(
          PresetControl.edgeFadeUnit,
          p.effects.edgeFade.isFraction,
          {
            true: context.tr('Fraction', '比例'),
            false: context.tr('Pixels', '像素'),
          },
          (v) => _updateEffects(
            p.effects.copyWith(
              edgeFade: v
                  ? const LyricEdgeFade.fraction(top: .12, bottom: .2)
                  : const LyricEdgeFade.pixels(top: 32, bottom: 48),
            ),
          ),
        ),
        _slider(
          PresetControl.edgeFadeTop,
          p.effects.edgeFade.top,
          0,
          p.effects.edgeFade.isFraction ? .5 : 160,
          (v) => _updateEffects(
            p.effects.copyWith(
              edgeFade: p.effects.edgeFade.isFraction
                  ? LyricEdgeFade.fraction(
                      top: v,
                      bottom: p.effects.edgeFade.bottom,
                    )
                  : LyricEdgeFade.pixels(
                      top: v,
                      bottom: p.effects.edgeFade.bottom,
                    ),
            ),
          ),
          percent: p.effects.edgeFade.isFraction,
          unit: p.effects.edgeFade.isFraction ? '' : 'px',
        ),
        _slider(
          PresetControl.edgeFadeBottom,
          p.effects.edgeFade.bottom,
          0,
          p.effects.edgeFade.isFraction ? .5 : 160,
          (v) => _updateEffects(
            p.effects.copyWith(
              edgeFade: p.effects.edgeFade.isFraction
                  ? LyricEdgeFade.fraction(
                      top: p.effects.edgeFade.top,
                      bottom: v,
                    )
                  : LyricEdgeFade.pixels(
                      top: p.effects.edgeFade.top,
                      bottom: v,
                    ),
            ),
          ),
          percent: p.effects.edgeFade.isFraction,
          unit: p.effects.edgeFade.isFraction ? '' : 'px',
        ),
      ],
    ];
  }

  List<Widget> _countdown() => [
    _section(context.tr('Countdown dots', '前奏与间奏小圆点')),
    if (p.displayMode == LyricDisplayMode.activeLine)
      _toggle(
        PresetControl.showDotsInActiveLine,
        p.showsCountdownDots,
        (v) => _updateCountdown(
          p.countdown.copyWith(
            enabled: v || p.countdown.enabled,
            showDotsInActiveLine: v,
          ),
        ),
      )
    else
      _toggle(
        PresetControl.countdownEnabled,
        p.countdown.enabled,
        (v) => _updateCountdown(p.countdown.copyWith(enabled: v)),
      ),
    if (p.showsCountdownDots) ...[
      _slider(
        PresetControl.dotCount,
        p.countdown.dotCount.toDouble(),
        1,
        8,
        (v) => _updateCountdown(p.countdown.copyWith(dotCount: v.round())),
      ),
      _slider(
        PresetControl.dotDuration,
        p.countdown.dotDuration.inMilliseconds / 1000,
        .5,
        15,
        (v) => _updateCountdown(
          p.countdown.copyWith(
            dotDuration: Duration(milliseconds: (v * 1000).round()),
          ),
        ),
        unit: 's',
      ),
      _slider(
        PresetControl.breathDuration,
        p.countdown.breathDuration.inMilliseconds / 1000,
        0,
        30,
        (v) => _updateCountdown(
          p.countdown.copyWith(
            breathDuration: Duration(milliseconds: (v * 1000).round()),
          ),
        ),
        unit: 's',
      ),
    ],
  ];

  List<Widget> _interaction() => [
    _section(context.tr('Line selection', '浏览与选句')),
    _toggle(
      PresetControl.interactive,
      p.interaction.interactive,
      (v) => _updateInteraction(p.interaction.copyWith(interactive: v)),
    ),
    if (p.displayMode == LyricDisplayMode.activeLine)
      _note(
        context.tr(
          'Switch to the multiline list to scroll and select lines.',
          '切换到多行列表可滚动选句。',
        ),
      ),
    _choice(
      PresetControl.selectionSnapMode,
      p.interaction.selectionSnapMode,
      {
        LyricSelectionSnapMode.none: context.tr('Off', '关闭'),
        LyricSelectionSnapMode.afterScroll: context.tr(
          'After scrolling',
          '滚动后',
        ),
        LyricSelectionSnapMode.onDragPause: context.tr('On drag pause', '拖动停顿'),
      },
      (v) => _updateInteraction(p.interaction.copyWith(selectionSnapMode: v)),
    ),
    if (p.interaction.selectionSnapMode != LyricSelectionSnapMode.none)
      _slider(
        PresetControl.selectionSnapDelay,
        p.interaction.selectionSnapDelay.inMilliseconds.toDouble(),
        0,
        2000,
        (v) => _updateInteraction(
          p.interaction.copyWith(
            selectionSnapDelay: Duration(milliseconds: v.round()),
          ),
        ),
        unit: 'ms',
      ),
    _section(
      context.tr('Follow playback', '恢复播放跟随'),
      context.tr(
        'Following scrolls back to the active line without seeking the player.',
        '恢复跟随会移回当前播放句，保持播放进度不变。',
      ),
    ),
    _toggle(
      PresetControl.autoResume,
      p.interaction.resumeDelay != null,
      (v) => _updateInteraction(
        p.interaction.copyWith(
          resumeDelay: v ? const Duration(seconds: 3) : null,
          clearResumeDelay: !v,
        ),
      ),
    ),
    if (p.interaction.resumeDelay != null)
      _slider(
        PresetControl.resumeDelay,
        p.interaction.resumeDelay!.inMilliseconds.toDouble(),
        0,
        10000,
        (v) => _updateInteraction(
          p.interaction.copyWith(
            resumeDelay: Duration(milliseconds: v.round()),
          ),
        ),
        unit: 'ms',
      ),
    _toggle(
      PresetControl.resumeOnTap,
      p.interaction.resumeOnTap,
      (v) => _updateInteraction(p.interaction.copyWith(resumeOnTap: v)),
    ),
    _note(
      context.tr(
        'In LyricView.onLineTap, seek to details.seekPosition. Supply your own selection toolbar.',
        '在 LyricView.onLineTap 中使用 details.seekPosition 跳转播放器。选句浮条由应用提供。',
      ),
    ),
  ];

  void _highlightColor(Color color, bool end) {
    final gradient = p.effects.highlight.gradient;
    _updateEffects(
      p.effects.copyWith(
        highlight: gradient == null
            ? LyricHighlight.solid(
                color,
                tailFadeWidth: p.effects.highlight.tailFadeWidth,
              )
            : LyricHighlight.gradient(
                LinearGradient(
                  colors: [
                    end ? gradient.colors.first : color,
                    end ? color : gradient.colors.last,
                  ],
                ),
                tailFadeWidth: p.effects.highlight.tailFadeWidth,
              ),
      ),
    );
  }

  Widget _section(String title, [String? caption]) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        if (caption != null) ...[
          const SizedBox(height: 6),
          Text(
            caption,
            style: const TextStyle(
              fontSize: 11,
              height: 1.6,
              color: studioMuted,
            ),
          ),
        ],
      ],
    ),
  );

  Widget _slider(
    PresetControl control,
    double value,
    double min,
    double max,
    ValueChanged<double> change, {
    String unit = '',
    bool percent = false,
    int? divisions,
    double? resetValue,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                control.label.of(context),
                style: const TextStyle(fontSize: 12),
              ),
            ),
            _valueBadge(
              control,
              _sliderValue(value, unit, percent),
              resetValue == null ? null : () => change(resetValue),
            ),
          ],
        ),
        SizedBox(
          height: 32,
          child: Semantics(
            label: control.label.of(context),
            child: _SliderGesture(
              key: ValueKey((widget.state.selected.id, control)),
              begin: () => widget.state.beginGesture(control),
              change: change,
              builder: (gesture) => Slider(
                key: ValueKey('slider-${control.name}'),
                value: value.clamp(min, max),
                min: min,
                max: max,
                divisions: divisions,
                label: _sliderValue(value, unit, percent),
                semanticFormatterCallback: (v) =>
                    _sliderValue(v, unit, percent),
                onChangeStart: gesture.start,
                onChanged: gesture.change,
                onChangeEnd: gesture.end,
              ),
            ),
          ),
        ),
        ..._help(control),
      ],
    ),
  );

  Widget _valueBadge(PresetControl control, String value, VoidCallback? reset) {
    final radius = BorderRadius.circular(5);
    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFECEEE6),
        borderRadius: radius,
      ),
      child: Text(
        value,
        style: const TextStyle(
          fontSize: 10,
          color: studioAccent,
          fontFamily: 'monospace',
        ),
      ),
    );
    if (reset == null) return badge;
    final label = control.label.of(context);
    return Tooltip(
      message: context.tr('Reset $label', '复原「$label」'),
      child: InkWell(
        key: ValueKey('reset-${control.name}'),
        onTap: () => _discreteEdit(reset),
        borderRadius: radius,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 32),
          child: Center(widthFactor: 1, heightFactor: 1, child: badge),
        ),
      ),
    );
  }

  String _sliderValue(double value, String unit, bool percent) {
    if (percent) return '${(value * 100).round()}%';
    if (unit == '°') return '${value.round()}°';
    return '${value.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '')} $unit'
        .trim();
  }

  String _choiceKey(Object? value) => value is Enum ? value.name : '$value';

  Widget _choice<T>(
    PresetControl control,
    T value,
    Map<T, String> choices,
    ValueChanged<T> change,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(control.label.of(context), style: const TextStyle(fontSize: 12)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 5,
          runSpacing: 6,
          children: [
            for (final entry in choices.entries)
              Semantics(
                selected: entry.key == value,
                child: InkWell(
                  key: ValueKey(
                    'choice-${control.name}-${_choiceKey(entry.key)}',
                  ),
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => _discreteEdit(() => change(entry.key)),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: entry.key == value
                          ? const Color(0xFFE4EBD9)
                          : Colors.white,
                      border: Border.all(
                        color: entry.key == value
                            ? const Color(0xFFA5B893)
                            : studioLine,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      entry.value,
                      style: TextStyle(
                        fontSize: 11,
                        color: entry.key == value ? studioAccent : studioMuted,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        ..._help(control),
      ],
    ),
  );

  Widget _toggle(
    PresetControl control,
    bool value,
    ValueChanged<bool> change,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                control.label.of(context),
                style: const TextStyle(fontSize: 12),
              ),
            ),
            Switch.adaptive(
              key: ValueKey('toggle-${control.name}'),
              value: value,
              onChanged: (next) => _discreteEdit(() => change(next)),
            ),
          ],
        ),
        ..._help(control),
      ],
    ),
  );

  Widget _palette(
    PresetControl control,
    Color? color,
    ValueChanged<Color> change, {
    VoidCallback? onInherit,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(control.label.of(context), style: const TextStyle(fontSize: 12)),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (onInherit != null)
              ChoiceChip(
                key: ValueKey('inherit-${control.name}'),
                label: Text(context.tr('Match lyrics', '跟随当前句')),
                labelStyle: const TextStyle(fontSize: 11),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                showCheckmark: false,
                selected: color == null,
                onSelected: (_) => _discreteEdit(onInherit),
              ),
            for (final (name, swatch) in [
              (context.tr('White', '白色'), const Color(0xFFFFFFFF)),
              (context.tr('Moss green', '苔绿'), const Color(0xFFD5EDAD)),
              (context.tr('Ice blue', '冰蓝'), const Color(0xFF90E9EE)),
              (context.tr('Lavender', '浅紫'), const Color(0xFFB3A1FF)),
              (context.tr('Pink', '樱粉'), const Color(0xFFF49AFF)),
              (context.tr('Yellow', '日光黄'), const Color(0xFFFFEB3B)),
              (context.tr('Orange', '橙色'), const Color(0xFFFF9800)),
              (context.tr('Red', '红色'), const Color(0xFFF44336)),
            ])
              Tooltip(
                message: name,
                child: Semantics(
                  label: '${control.label.of(context)} · $name',
                  button: true,
                  child: InkWell(
                    onTap: () => _discreteEdit(() => change(swatch)),
                    customBorder: const CircleBorder(),
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: swatch,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: color?.withValues(alpha: 1) == swatch
                              ? studioInk
                              : studioLine,
                          width: color?.withValues(alpha: 1) == swatch ? 2 : 1,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        ..._help(control),
      ],
    ),
  );

  List<Widget> _help(PresetControl control) {
    final description = p.displayMode == LyricDisplayMode.activeLine
        ? control.singleLineDescription ?? control.description
        : control.description;
    return [
      const SizedBox(height: 6),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              description.of(context),
              style: const TextStyle(
                fontSize: 11,
                height: 1.5,
                color: studioMuted,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Tooltip(
            message: 'LyricPreset.${control.api}',
            triggerMode: TooltipTriggerMode.tap,
            child: const Padding(
              padding: EdgeInsets.all(2),
              child: Icon(Icons.code_rounded, size: 16, color: studioMuted),
            ),
          ),
        ],
      ),
    ];
  }

  Widget _note(String text) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFECEEE6),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      text,
      style: const TextStyle(fontSize: 11, color: studioMuted, height: 1.7),
    ),
  );
}
