// @dart=3.8

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_lyric/flutter_lyric.dart';

import 'demo_line_transitions.dart';
import 'demo_presets.dart';

const _transitions = <String, LyricLineTransition>{
  'none': LyricLineTransitions.none,
  'classic': LyricLineTransitions.classic,
  'fade': LyricLineTransitions.fade,
  'scale': LyricLineTransitions.scale,
  'slide': LyricLineTransitions.slide,
  'blur': LyricLineTransitions.blur,
  'slideFade': LyricLineTransitions.slideFade,
  'appleMusic': LyricLineTransitions.appleMusic,
  'rise': LyricLineTransitions.rise,
  'paper': LyricLineTransitions.paper,
  'spring': LyricLineTransitions.spring,
  'orbit': LyricLineTransitions.orbit,
  'pendulum': LyricLineTransitions.pendulum,
  'zoom': LyricLineTransitions.zoom,
  'step': LyricLineTransitions.step,
  'drift': LyricLineTransitions.drift,
  'focus': LyricLineTransitions.focus,
  'cinematic': LyricLineTransitions.cinematic,
  'mist': LyricLineTransitions.mist,
};

const _curves = <String, Curve>{
  'linear': Curves.linear,
  'easeIn': Curves.easeIn,
  'easeInOut': Curves.easeInOut,
  'easeOut': Curves.easeOut,
  'easeOutCubic': Curves.easeOutCubic,
  'easeInCubic': Curves.easeInCubic,
  'easeInOutCubic': Curves.easeInOutCubic,
  'easeOutBack': Curves.easeOutBack,
  'bounceOut': Curves.bounceOut,
  'elasticOut': Curves.elasticOut,
};

/// Exports Studio's editable configuration using only public package APIs.
/// Gallery-only styles start from Moss and include their visual differences.
String exportPreset(
  DemoPreset demo,
  LyricPreset preset, {
  bool chinese = false,
}) {
  try {
    return _export(demo, preset, chinese);
  } on _ExportFailure catch (failure) {
    throw UnsupportedError(chinese ? failure.zh : failure.en);
  }
}

class _ExportFailure implements Exception {
  const _ExportFailure(this.en, this.zh);
  final String en;
  final String zh;
}

// Retain each unedited field, including defaults specific to the base style.
class _CopyWith {
  _CopyWith(this.source);

  final String source;
  final _fields = <String>[];

  void add<T>(String name, T value, T original, String Function(T) encode) {
    if (value != original) _fields.add('  $name: ${encode(value)},');
  }

  void nullable<T>(
    String name,
    T? value,
    T? original,
    String Function(T) encode,
  ) {
    if (value == original) return;
    if (value == null) {
      _fields.add('  clear${name[0].toUpperCase()}${name.substring(1)}: true,');
    } else {
      _fields.add('  $name: ${encode(value)},');
    }
  }

  void group<T>(
    String name,
    T value,
    T original,
    void Function(_CopyWith, T, T) edit,
  ) {
    if (value == original) return;
    final child = _CopyWith('$source.$name');
    edit(child, value, original);
    if (child._fields.isEmpty) {
      throw _ExportFailure(
        'This $name configuration cannot be exported.',
        '暂不支持导出当前 $name 配置。',
      );
    }
    final code = child.expression.replaceAll('\n', '\n  ');
    _fields.add('  $name: $code,');
  }

  String get expression =>
      _fields.isEmpty ? source : '$source.copyWith(\n${_fields.join('\n')}\n)';
}

String _export(DemoPreset demo, LyricPreset preset, bool chinese) {
  final name = demo.libraryName ?? 'moss';
  final base = demo.libraryName == null ? LyricPresets.moss : demo.preset;
  final changes = _CopyWith('LyricPresets.$name');
  String literal(Object? value) => '$value';

  changes.add('displayMode', preset.displayMode, base.displayMode, literal);
  changes.add('holdLastLine', preset.holdLastLine, base.holdLastLine, literal);
  changes.add('countdown', preset.countdown, base.countdown, (v) {
    return 'LyricCountdown(\n'
        '    enabled: ${v.enabled},\n'
        '    dotCount: ${v.dotCount},\n'
        '    dotDuration: ${_duration(v.dotDuration)},\n'
        '    breathDuration: ${_duration(v.breathDuration)},\n'
        '    direction: ${v.direction},\n'
        '    dotSize: ${v.dotSize},\n'
        '    dotSpacing: ${v.dotSpacing},\n'
        '    color: ${v.color == null ? 'null' : _color(v.color!)},\n'
        '    inactiveColor: ${v.inactiveColor == null ? 'null' : _color(v.inactiveColor!)},\n'
        '    height: ${v.height},\n'
        '    spacing: ${v.spacing},\n'
        '  )';
  });

  changes.group('text', preset.text, base.text, (edit, after, before) {
    edit.add(
      'showTranslation',
      after.showTranslation,
      before.showTranslation,
      literal,
    );
    edit.add('textStyle', after.textStyle, before.textStyle, _textStyle);
    edit.add(
      'activeTextStyle',
      after.activeTextStyle,
      before.activeTextStyle,
      _textStyle,
    );
    edit.add(
      'translationTextStyle',
      after.translationTextStyle,
      before.translationTextStyle,
      _textStyle,
    );
    edit.add(
      'translationInheritsTextStyle',
      after.translationInheritsTextStyle,
      before.translationInheritsTextStyle,
      literal,
    );
    edit.add(
      'activeTranslationTextStyle',
      after.activeTranslationTextStyle,
      before.activeTranslationTextStyle,
      _textStyle,
    );
    edit.nullable(
      'selectedTextColor',
      after.selectedTextColor,
      before.selectedTextColor,
      _color,
    );
    edit.nullable(
      'selectedTranslationTextColor',
      after.selectedTranslationTextColor,
      before.selectedTranslationTextColor,
      _color,
    );
  });

  changes.group('layout', preset.layout, base.layout, (edit, after, before) {
    edit.add('layoutMode', after.layoutMode, before.layoutMode, literal);
    edit.add('textAlign', after.textAlign, before.textAlign, literal);
    edit.add(
      'contentAlignment',
      after.contentAlignment,
      before.contentAlignment,
      literal,
    );
    edit.add('padding', after.padding, before.padding, (value) {
      if (value is! EdgeInsets) {
        throw const _ExportFailure(
          'Directional padding cannot be exported.',
          '暂不支持导出自定义方向边距。',
        );
      }
      return 'const EdgeInsets.fromLTRB('
          '${value.left}, ${value.top}, ${value.right}, ${value.bottom})';
    });
    edit.add('lineSpacing', after.lineSpacing, before.lineSpacing, literal);
    edit.add(
      'translationSpacing',
      after.translationSpacing,
      before.translationSpacing,
      literal,
    );
    edit.add('activeAnchor', after.activeAnchor, before.activeAnchor, _anchor);
    edit.add(
      'selectionAnchor',
      after.selectionAnchor,
      before.selectionAnchor,
      _anchor,
    );
  });

  changes.group('motion', preset.motion, base.motion, (edit, after, before) {
    edit.add(
      'scrollAnimation',
      after.scrollAnimation,
      before.scrollAnimation,
      _scroll,
    );
    edit.add(
      'lineTransition',
      after.lineTransition,
      before.lineTransition,
      _transition,
    );
    edit.add(
      'lineMotion',
      after.lineMotion,
      before.lineMotion,
      (v) =>
          'const LyricLineMotion(\n'
          '    delay: ${_duration(v.delay)},\n'
          '    maxDelay: ${_duration(v.maxDelay)},\n'
          '    maxLag: ${v.maxLag},\n'
          '    waveAmplitude: ${v.waveAmplitude},\n'
          '    waveDuration: ${_duration(v.waveDuration)},\n'
          '  )',
    );
    edit.add(
      'wordEffects',
      after.wordEffects,
      before.wordEffects,
      (v) =>
          'const LyricWordEffects(\n'
          '    lift: ${v.lift},\n'
          '    liftDuration: ${_duration(v.liftDuration)},\n'
          '    floatAmplitude: ${v.floatAmplitude},\n'
          '    floatPeriod: ${_duration(v.floatPeriod)},\n'
          '    floatStagger: ${_duration(v.floatStagger)},\n'
          '    floatMode: ${v.floatMode},\n'
          '    simulateTiming: ${v.simulateTiming},\n'
          '  )',
    );
    edit.nullable(
      'jumpScrollThreshold',
      after.jumpScrollThreshold,
      before.jumpScrollThreshold,
      literal,
    );
  });

  changes.group('effects', preset.effects, base.effects, (edit, after, before) {
    edit.add('highlight', after.highlight, before.highlight, _highlight);
    edit.add(
      'edgeFade',
      after.edgeFade,
      before.edgeFade,
      (value) => value.enabled
          ? 'const LyricEdgeFade.${value.isFraction ? 'fraction' : 'pixels'}('
                'top: ${value.top}, bottom: ${value.bottom})'
          : 'const LyricEdgeFade.none()',
    );
    edit.add(
      'distanceBlur',
      after.distanceBlur,
      before.distanceBlur,
      (v) =>
          'const LyricDistanceBlur(maxSigma: ${v.maxSigma}, '
          'sigmaPerLine: ${v.sigmaPerLine}, whenBrowsing: ${v.whenBrowsing})',
    );
    edit.add('camera', after.camera, before.camera, _camera);
    edit.add(
      'edgeTransform',
      after.edgeTransform,
      before.edgeTransform,
      _edgeTransform,
    );
  });

  changes.group('interaction', preset.interaction, base.interaction, (
    edit,
    after,
    before,
  ) {
    edit.add('interactive', after.interactive, before.interactive, literal);
    edit.add(
      'selectionSnapMode',
      after.selectionSnapMode,
      before.selectionSnapMode,
      literal,
    );
    edit.add(
      'selectionSnapDelay',
      after.selectionSnapDelay,
      before.selectionSnapDelay,
      (v) => 'const ${_duration(v)}',
    );
    edit.nullable(
      'resumeDelay',
      after.resumeDelay,
      before.resumeDelay,
      (v) => 'const ${_duration(v)}',
    );
    edit.add('resumeOnTap', after.resumeOnTap, before.resumeOnTap, literal);
  });

  // Builders are application code; never silently replace them with placeholders.
  if (preset.emptyBuilder != base.emptyBuilder ||
      preset.selectionBackgroundBuilder != base.selectionBackgroundBuilder ||
      preset.selectionForegroundBuilder != base.selectionForegroundBuilder) {
    throw const _ExportFailure(
      'Keep custom widget builders in your app.',
      '自定义 Widget builder 需要在接入项目中手动保留。',
    );
  }

  final expression = changes.expression;
  final usesFlutterTypes = RegExp(
    r'\b(TextStyle|TextAlign|EdgeInsets|LinearGradient|Color|Alignment|AlignmentDirectional|Curves|FontWeight|FontStyle|TileMode)\b',
  ).hasMatch(expression);
  final flutterImport = usesFlutterTypes
      ? "import 'package:flutter/material.dart';\n"
      : '';
  final vinyl = demo.isVinyl
      ? '\n// ${chinese ? '要显示唱片，请复制并导入' : 'For the spinning record, copy and import'} example/lib/vinyl_record.dart\n'
            '// VinylStage(controller: lyricController, preset: lyricPreset, coverAsset: coverAsset)\n'
      : '';
  return "${flutterImport}import 'package:flutter_lyric/flutter_lyric.dart';\n\n"
      '// ${chinese ? demo.name.zh : demo.name.en}\n'
      'final lyricPreset = $expression;\n\n'
      '// ${chinese ? '在播放器的 build 方法中使用' : 'Use in the player widget build method'}\n'
      '// LyricView(controller: lyricController, preset: lyricPreset)\n$vinyl';
}

String _duration(Duration value) => value.inMicroseconds % 1000 == 0
    ? 'Duration(milliseconds: ${value.inMilliseconds})'
    : 'Duration(microseconds: ${value.inMicroseconds})';

String _color(Color value) {
  final argb = value.toARGB32();
  final hex = argb.toRadixString(16).padLeft(8, '0').toUpperCase();
  final exact = Color(argb);
  if (exact == value) return 'const Color(0x$hex)';
  // Studio swatches use 8-bit RGB. Keep the exact opacity on floating-point
  // engines while allowing the same snippet to compile on Flutter 3.10.
  final r = (argb >> 16) & 255;
  final g = (argb >> 8) & 255;
  final b = argb & 255;
  if (Color.fromRGBO(r, g, b, value.a) == value) {
    return 'const Color.fromRGBO($r, $g, $b, ${value.a})';
  }
  return 'const Color(0x$hex).withValues('
      'alpha: ${value.a}, red: ${value.r}, green: ${value.g}, blue: ${value.b})';
}

// Flutter can strip dart:ui diagnostic strings from release builds.
String _fontWeight(FontWeight weight) {
  final value = weight.value;
  return value >= 100 && value <= 900 && value % 100 == 0
      ? 'FontWeight.w$value'
      : 'FontWeight($value)';
}

String _textStyle(TextStyle v) {
  final fields = <String>[
    if (!v.inherit) 'inherit: false',
    if (v.fontSize != null) 'fontSize: ${v.fontSize}',
    if (v.fontWeight != null) 'fontWeight: ${_fontWeight(v.fontWeight!)}',
    if (v.fontStyle != null) 'fontStyle: ${v.fontStyle}',
    if (v.fontFamily != null) 'fontFamily: ${_string(v.fontFamily!)}',
    if (v.color != null) 'color: ${_color(v.color!)}',
    if (v.height != null) 'height: ${v.height}',
    if (v.letterSpacing != null) 'letterSpacing: ${v.letterSpacing}',
    if (v.wordSpacing != null) 'wordSpacing: ${v.wordSpacing}',
  ];
  // The inspector edits these fields. Reject a future richer style until its
  // serializer is added, so copied code can never silently lose its appearance.
  final supported = TextStyle(
    inherit: v.inherit,
    fontSize: v.fontSize,
    fontWeight: v.fontWeight,
    fontStyle: v.fontStyle,
    fontFamily: v.fontFamily,
    color: v.color,
    height: v.height,
    letterSpacing: v.letterSpacing,
    wordSpacing: v.wordSpacing,
  );
  if (supported != v) {
    throw const _ExportFailure(
      'This TextStyle contains unsupported properties.',
      '当前文字样式含有尚未支持导出的属性。',
    );
  }
  return 'TextStyle(${fields.join(', ')})';
}

String _string(String value) => jsonEncode(value).replaceAll(r'$', r'\$');

String _anchor(LyricAnchor v) =>
    'const LyricAnchor.${v.isFraction ? 'fraction' : 'pixels'}('
    '${v.position}, target: ${v.target})';

String _camera(LyricCamera value) {
  if (!value.enabled) return 'const LyricCamera.none()';
  final fields = <String>[
    if (!value.showLines) 'showLines: false',
    if (value.lineColor != null) 'lineColor: ${_color(value.lineColor!)}',
    if (value.lineWidthFactor != 1) 'lineWidthFactor: ${value.lineWidthFactor}',
    if (value.lineOpacity != 1) 'lineOpacity: ${value.lineOpacity}',
    if (!value.showLineLights) 'showLineLights: false',
  ];
  // Colors with fractional channels need a runtime withValues call.
  final prefix = value.lineColor == null ? 'const ' : '';
  return '${prefix}LyricCamera.spatial(${fields.join(', ')})';
}

String _edgeTransform(LyricEdgeTransform value) {
  final fields = <String>[
    if (value.cylinderCurvature != 0)
      'cylinderCurvature: ${value.cylinderCurvature}',
    if (value.rotateX != 0) 'rotateX: ${value.rotateX}',
    if (value.rotateY != 0) 'rotateY: ${value.rotateY}',
    if (value.rotateZ != 0) 'rotateZ: ${value.rotateZ}',
    if (value.rotateFade) 'rotateFade: true',
    if (value.offsetX != 0) 'offsetX: ${value.offsetX}',
    if (value.scale != 1) 'scale: ${value.scale}',
  ];
  return 'const LyricEdgeTransform(${fields.join(', ')})';
}

String _highlight(LyricHighlight value) {
  if (!value.enabled) return 'const LyricHighlight.none()';
  final gradient = value.gradient;
  if (gradient == null) {
    return 'LyricHighlight.solid(${_color(value.color!)}, '
        'tailFadeWidth: ${value.tailFadeWidth})';
  }
  if (gradient.transform != null) {
    throw const _ExportFailure(
      'Custom gradient transforms cannot be exported.',
      '暂不支持导出自定义渐变变换。',
    );
  }
  return 'LyricHighlight.gradient(\n'
      '    LinearGradient(\n'
      '      colors: [${gradient.colors.map(_color).join(', ')}],\n'
      '      begin: ${_alignment(gradient.begin)},\n'
      '      end: ${_alignment(gradient.end)},\n'
      '      stops: ${gradient.stops == null ? 'null' : '[${gradient.stops!.join(', ')}]'},\n'
      '      tileMode: ${gradient.tileMode},\n'
      '    ),\n'
      '    tailFadeWidth: ${value.tailFadeWidth},\n'
      '  )';
}

String _alignment(AlignmentGeometry value) => switch (value) {
  Alignment v => 'const Alignment(${v.x}, ${v.y})',
  AlignmentDirectional v => 'const AlignmentDirectional(${v.start}, ${v.y})',
  _ => throw const _ExportFailure(
    'Custom gradient alignments cannot be exported.',
    '暂不支持导出自定义渐变方向。',
  ),
};

String _curve(Curve value) {
  for (final entry in _curves.entries) {
    if (entry.value == value) return 'Curves.${entry.key}';
  }
  throw const _ExportFailure(
    'Implement custom curves in your app.',
    '自定义曲线需要在接入项目中手动实现。',
  );
}

String _scroll(LyricScrollAnimation value) {
  if (value.resolver != null) {
    throw const _ExportFailure(
      'Implement custom scroll calculations in your app.',
      '自定义滚动计算需要在接入项目中手动实现。',
    );
  }
  if (value.durations.isEmpty) {
    return 'LyricScrollAnimation.fixed('
        'duration: ${_duration(value.duration)}, curve: ${_curve(value.curve)})';
  }
  return 'LyricScrollAnimation.byDistance(\n'
      '    durations: {${value.durations.entries.map((e) => '${e.key}: ${_duration(e.value)}').join(', ')}},\n'
      '    duration: ${_duration(value.duration)},\n'
      '    curve: ${_curve(value.curve)},\n'
      '  )';
}

String _transition(LyricLineTransition value) {
  for (final entry in _transitions.entries) {
    final base = entry.value;
    if (!matchesTransition(base, value)) continue;
    final fields = <String>[
      if (value.enterDuration != base.enterDuration)
        'enterDuration: ${_duration(value.enterDuration)}',
      if (value.exitDuration != base.exitDuration)
        'exitDuration: ${_duration(value.exitDuration)}',
      if (value.enterCurve != base.enterCurve)
        'enterCurve: ${_curve(value.enterCurve)}',
      if (value.exitCurve != base.exitCurve)
        'exitCurve: ${_curve(value.exitCurve)}',
    ];
    return 'LyricLineTransitions.${entry.key}'
        '${fields.isEmpty ? '' : '.copyWith(${fields.join(', ')})'}';
  }
  throw const _ExportFailure(
    'Implement custom line transitions in your app.',
    '自定义切句动画需要在接入项目中手动实现。',
  );
}
