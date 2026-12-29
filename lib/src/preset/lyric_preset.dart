import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';
import '../view/lyric_details.dart';
import 'lyric_effects.dart';
import 'lyric_countdown.dart';
import 'value.dart';

/// An immutable, reusable lyric experience: appearance, motion, interaction
/// and presentation builders. Constructing a preset starts from library
/// defaults; use [copyWith] to customize an existing or inherited preset.
class LyricPreset extends PresetValue {
  // Display
  final LyricDisplayMode displayMode;

  // Text
  final TextStyle textStyle;
  final TextStyle activeTextStyle;
  final TextStyle translationTextStyle;
  final bool translationInheritsTextStyle;
  final TextStyle activeTranslationTextStyle;
  final Color? selectedTextColor;
  final Color? selectedTranslationTextColor;

  // Layout
  final TextAlign textAlign;
  final LyricContentAlignment contentAlignment;
  final EdgeInsetsGeometry padding;
  final double lineSpacing;
  final double translationSpacing;

  // Anchors
  final LyricAnchor activeAnchor;
  final LyricAnchor selectionAnchor;

  // Effects
  final LyricHighlight highlight;
  final LyricEdgeFade edgeFade;
  final LyricCountdown countdown;

  // Animation
  final LyricScrollAnimation scrollAnimation;
  final LyricLineTransition lineTransition;

  final LyricLayoutMode layoutMode;
  final LyricLineMotion lineMotion;
  final LyricWordEffects wordEffects;
  final LyricDistanceBlur distanceBlur;

  /// Null animates any distance. Otherwise jump beyond this many view heights.
  final double? jumpScrollThreshold;

  // Interaction
  final bool interactive;
  final LyricSelectionSnapMode selectionSnapMode;
  final Duration selectionSnapDelay;
  final Duration? resumeDelay;
  final bool resumeOnTap;

  // Reusable presentation
  final WidgetBuilder? emptyBuilder;
  final LyricSelectionBuilder? selectionBackgroundBuilder;
  final LyricSelectionBuilder? selectionForegroundBuilder;

  const LyricPreset({
    this.displayMode = LyricDisplayMode.scrollable,
    this.textStyle = const TextStyle(fontSize: 14),
    this.activeTextStyle = const TextStyle(fontSize: 18),
    this.translationInheritsTextStyle = true,
    this.translationTextStyle = const TextStyle(fontSize: 12),
    this.activeTranslationTextStyle = const TextStyle(),
    this.selectedTextColor,
    this.selectedTranslationTextColor,
    this.textAlign = TextAlign.center,
    this.contentAlignment = LyricContentAlignment.center,
    this.padding = const EdgeInsets.symmetric(horizontal: 20),
    this.lineSpacing = 20,
    this.translationSpacing = 5,
    this.activeAnchor = const LyricAnchor.fraction(0.5),
    this.selectionAnchor = const LyricAnchor.fraction(0.5),
    this.highlight = const LyricHighlight.none(),
    this.edgeFade = const LyricEdgeFade.pixels(top: 32, bottom: 32),
    this.countdown = const LyricCountdown(),
    this.scrollAnimation = const LyricScrollAnimation.fixed(),
    this.lineTransition = const LyricLineTransition(),
    this.layoutMode = LyricLayoutMode.dualStyle,
    this.lineMotion = const LyricLineMotion(),
    this.wordEffects = const LyricWordEffects(),
    this.distanceBlur = const LyricDistanceBlur(),
    this.jumpScrollThreshold,
    this.interactive = true,
    this.selectionSnapMode = LyricSelectionSnapMode.afterScroll,
    this.selectionSnapDelay = const Duration(milliseconds: 320),
    this.resumeDelay = const Duration(seconds: 3),
    this.resumeOnTap = true,
    this.emptyBuilder,
    this.selectionBackgroundBuilder,
    this.selectionForegroundBuilder,
  })  : assert(lineSpacing >= 0 && lineSpacing < double.infinity),
        assert(translationSpacing >= 0 && translationSpacing < double.infinity);

  /// Adds optional presentation settings to [base], including in const
  /// expressions. Omitted options inherit the base preset's settings.
  /// Use [LyricPresetOptions.withOptions] for incremental edits at runtime.
  const factory LyricPreset.configured(
    LyricPreset base, {
    bool? holdLastLine,
    bool? showTranslation,
    LyricEdgeTransform? edgeTransform,
    LyricCamera? camera,
  }) = _ConfiguredPreset;

  /// Null arguments keep their current value. Clear nullable fields with the
  /// corresponding clear flag. Supplying both a value and its clear flag fails.
  LyricPreset copyWith({
    LyricDisplayMode? displayMode,
    TextStyle? textStyle,
    TextStyle? activeTextStyle,
    TextStyle? translationTextStyle,
    bool? translationInheritsTextStyle,
    TextStyle? activeTranslationTextStyle,
    Color? selectedTextColor,
    Color? selectedTranslationTextColor,
    TextAlign? textAlign,
    LyricContentAlignment? contentAlignment,
    EdgeInsetsGeometry? padding,
    double? lineSpacing,
    double? translationSpacing,
    LyricAnchor? activeAnchor,
    LyricAnchor? selectionAnchor,
    LyricHighlight? highlight,
    LyricEdgeFade? edgeFade,
    LyricCountdown? countdown,
    LyricScrollAnimation? scrollAnimation,
    LyricLineTransition? lineTransition,
    LyricLayoutMode? layoutMode,
    LyricLineMotion? lineMotion,
    LyricWordEffects? wordEffects,
    LyricDistanceBlur? distanceBlur,
    double? jumpScrollThreshold,
    bool clearJumpScrollThreshold = false,
    bool? interactive,
    LyricSelectionSnapMode? selectionSnapMode,
    Duration? selectionSnapDelay,
    Duration? resumeDelay,
    bool? resumeOnTap,
    WidgetBuilder? emptyBuilder,
    LyricSelectionBuilder? selectionBackgroundBuilder,
    LyricSelectionBuilder? selectionForegroundBuilder,
    bool clearSelectedTextColor = false,
    bool clearSelectedTranslationTextColor = false,
    bool clearResumeDelay = false,
    bool clearEmptyBuilder = false,
    bool clearSelectionBackgroundBuilder = false,
    bool clearSelectionForegroundBuilder = false,
  }) {
    if (clearJumpScrollThreshold && jumpScrollThreshold != null) {
      throw ArgumentError('Cannot set and clear jumpScrollThreshold together.');
    }
    if (clearSelectedTextColor && selectedTextColor != null) {
      throw ArgumentError('Cannot set and clear selectedTextColor together.');
    }
    if (clearSelectedTranslationTextColor &&
        selectedTranslationTextColor != null) {
      throw ArgumentError(
          'Cannot set and clear selectedTranslationTextColor together.');
    }
    if (clearResumeDelay && resumeDelay != null) {
      throw ArgumentError('Cannot set and clear resumeDelay together.');
    }
    if (clearEmptyBuilder && emptyBuilder != null) {
      throw ArgumentError('Cannot set and clear emptyBuilder together.');
    }
    if (clearSelectionBackgroundBuilder && selectionBackgroundBuilder != null) {
      throw ArgumentError(
          'Cannot set and clear selectionBackgroundBuilder together.');
    }
    if (clearSelectionForegroundBuilder && selectionForegroundBuilder != null) {
      throw ArgumentError(
          'Cannot set and clear selectionForegroundBuilder together.');
    }
    final copy = LyricPreset(
      displayMode: displayMode ?? this.displayMode,
      textStyle: textStyle ?? this.textStyle,
      activeTextStyle: activeTextStyle ?? this.activeTextStyle,
      translationTextStyle: translationTextStyle ?? this.translationTextStyle,
      translationInheritsTextStyle:
          translationInheritsTextStyle ?? this.translationInheritsTextStyle,
      activeTranslationTextStyle:
          activeTranslationTextStyle ?? this.activeTranslationTextStyle,
      selectedTextColor: clearSelectedTextColor
          ? null
          : (selectedTextColor ?? this.selectedTextColor),
      selectedTranslationTextColor: clearSelectedTranslationTextColor
          ? null
          : (selectedTranslationTextColor ?? this.selectedTranslationTextColor),
      textAlign: textAlign ?? this.textAlign,
      contentAlignment: contentAlignment ?? this.contentAlignment,
      padding: padding ?? this.padding,
      lineSpacing: lineSpacing ?? this.lineSpacing,
      translationSpacing: translationSpacing ?? this.translationSpacing,
      activeAnchor: activeAnchor ?? this.activeAnchor,
      selectionAnchor: selectionAnchor ?? this.selectionAnchor,
      highlight: highlight ?? this.highlight,
      edgeFade: edgeFade ?? this.edgeFade,
      countdown: countdown ?? this.countdown,
      scrollAnimation: scrollAnimation ?? this.scrollAnimation,
      lineTransition: lineTransition ?? this.lineTransition,
      layoutMode: layoutMode ?? this.layoutMode,
      lineMotion: lineMotion ?? this.lineMotion,
      wordEffects: wordEffects ?? this.wordEffects,
      distanceBlur: distanceBlur ?? this.distanceBlur,
      jumpScrollThreshold: clearJumpScrollThreshold
          ? null
          : (jumpScrollThreshold ?? this.jumpScrollThreshold),
      interactive: interactive ?? this.interactive,
      selectionSnapMode: selectionSnapMode ?? this.selectionSnapMode,
      selectionSnapDelay: selectionSnapDelay ?? this.selectionSnapDelay,
      resumeDelay: clearResumeDelay ? null : (resumeDelay ?? this.resumeDelay),
      resumeOnTap: resumeOnTap ?? this.resumeOnTap,
      emptyBuilder:
          clearEmptyBuilder ? null : (emptyBuilder ?? this.emptyBuilder),
      selectionBackgroundBuilder: clearSelectionBackgroundBuilder
          ? null
          : (selectionBackgroundBuilder ?? this.selectionBackgroundBuilder),
      selectionForegroundBuilder: clearSelectionForegroundBuilder
          ? null
          : (selectionForegroundBuilder ?? this.selectionForegroundBuilder),
    );
    final current = this;
    return current is _ConfiguredPreset ? current._rebase(copy) : copy;
  }

  @override
  List<Object?> get values => [
        displayMode,
        textStyle,
        activeTextStyle,
        translationTextStyle,
        translationInheritsTextStyle,
        activeTranslationTextStyle,
        selectedTextColor,
        selectedTranslationTextColor,
        textAlign,
        contentAlignment,
        padding,
        lineSpacing,
        translationSpacing,
        activeAnchor,
        selectionAnchor,
        highlight,
        edgeFade,
        countdown,
        scrollAnimation,
        lineTransition,
        layoutMode,
        lineMotion,
        wordEffects,
        distanceBlur,
        jumpScrollThreshold,
        interactive,
        selectionSnapMode,
        selectionSnapDelay,
        resumeDelay,
        resumeOnTap,
        emptyBuilder,
        selectionBackgroundBuilder,
        selectionForegroundBuilder,
      ];

  // Both library representations have the same value semantics. External
  // implementations retain their own type and equality contract.
  static Type _valueType(LyricPreset preset) =>
      preset is _ConfiguredPreset ? LyricPreset : preset.runtimeType;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LyricPreset &&
          _valueType(this) == _valueType(other) &&
          listEquals(values, other.values);

  @override
  int get hashCode => PresetValue.hashValues(_valueType(this), values);

  @override
  String toString() =>
      'LyricPreset($displayMode, $contentAlignment, interactive: $interactive)';
}

/// Optional settings stay outside the instance interface. A class implementing
/// the original [LyricPreset] contract needs no new getters or named arguments.
extension LyricPresetOptions on LyricPreset {
  _ConfiguredPreset? get _configured {
    final preset = this;
    return preset is _ConfiguredPreset ? preset : null;
  }

  /// Keep the last visible lyric through trailing blank cues in active-line mode.
  bool get holdLastLine => _configured?._holdLastLine ?? false;

  /// Include translations and their spacing in this view.
  bool get showTranslation => _configured?._showTranslation ?? true;

  /// Perspective for a list or a cylinder roll for active-line transitions.
  LyricEdgeTransform get edgeTransform =>
      _configured?._edgeTransform ?? const LyricEdgeTransform();

  /// Playback-driven camera for a single paragraph.
  LyricCamera get camera => _configured?._camera ?? const LyricCamera.none();

  /// Whether this preset requests a camera, before reduced motion is applied.
  bool get hasCamera =>
      displayMode == LyricDisplayMode.activeLine && camera.enabled;

  /// Whether this scrolling list requests a non-identity projection.
  bool get hasPerspective =>
      displayMode == LyricDisplayMode.scrollable && !edgeTransform.isIdentity;

  /// Changes only the supplied options. Ordinary [LyricPreset.copyWith]
  /// edits keep them, in either order.
  LyricPreset withOptions({
    bool? holdLastLine,
    bool? showTranslation,
    LyricEdgeTransform? edgeTransform,
    LyricCamera? camera,
  }) {
    final current = _configured;
    final base = current?._base ?? this;
    final result = _ConfiguredPreset(base,
        holdLastLine: holdLastLine ?? this.holdLastLine,
        showTranslation: showTranslation ?? this.showTranslation,
        edgeTransform: edgeTransform ?? this.edgeTransform,
        camera: camera ?? this.camera);
    if (!result._isPlain) return result;
    // A no-op on a const wrapper preserves its value. A reset restores the
    // original base, including any application-specific implementation.
    return current != null && current._isPlain ? this : base;
  }
}

// Only this private type owns the extra state. Reading a private field directly
// on LyricPreset would fail for an external 'implements LyricPreset' object.
// Forward the frozen fields once, so const presets and custom bases work too.
class _ConfiguredPreset extends LyricPreset {
  final LyricPreset _source;
  final bool? _hold, _translate;
  final LyricEdgeTransform? _edge;
  final LyricCamera? _view;

  const _ConfiguredPreset(this._source,
      {bool? holdLastLine,
      bool? showTranslation,
      LyricEdgeTransform? edgeTransform,
      LyricCamera? camera})
      : _hold = holdLastLine,
        _translate = showTranslation,
        _edge = edgeTransform,
        _view = camera;

  // Only explicit const nesting can form a chain. Runtime edits flatten it.
  LyricPreset get _base => _source._configured?._base ?? _source;
  bool get _holdLastLine => _hold ?? _source.holdLastLine;
  bool get _showTranslation => _translate ?? _source.showTranslation;
  LyricEdgeTransform get _edgeTransform => _edge ?? _source.edgeTransform;
  LyricCamera get _camera => _view ?? _source.camera;
  bool get _isPlain =>
      !_holdLastLine &&
      _showTranslation &&
      _edgeTransform == const LyricEdgeTransform() &&
      _camera == const LyricCamera.none();

  LyricPreset _rebase(LyricPreset copy) => _ConfiguredPreset(copy,
      holdLastLine: _holdLastLine,
      showTranslation: _showTranslation,
      edgeTransform: _edgeTransform,
      camera: _camera);

  @override
  List<Object?> get values {
    final fields = super.values;
    if (!_isPlain) {
      fields.addAll([_holdLastLine, _showTranslation, _edgeTransform, _camera]);
    }
    return fields;
  }

  @override
  LyricDisplayMode get displayMode => _source.displayMode;
  @override
  TextStyle get textStyle => _source.textStyle;
  @override
  TextStyle get activeTextStyle => _source.activeTextStyle;
  @override
  TextStyle get translationTextStyle => _source.translationTextStyle;
  @override
  bool get translationInheritsTextStyle => _source.translationInheritsTextStyle;
  @override
  TextStyle get activeTranslationTextStyle =>
      _source.activeTranslationTextStyle;
  @override
  Color? get selectedTextColor => _source.selectedTextColor;
  @override
  Color? get selectedTranslationTextColor =>
      _source.selectedTranslationTextColor;
  @override
  TextAlign get textAlign => _source.textAlign;
  @override
  LyricContentAlignment get contentAlignment => _source.contentAlignment;
  @override
  EdgeInsetsGeometry get padding => _source.padding;
  @override
  double get lineSpacing => _source.lineSpacing;
  @override
  double get translationSpacing => _source.translationSpacing;
  @override
  LyricAnchor get activeAnchor => _source.activeAnchor;
  @override
  LyricAnchor get selectionAnchor => _source.selectionAnchor;
  @override
  LyricHighlight get highlight => _source.highlight;
  @override
  LyricEdgeFade get edgeFade => _source.edgeFade;
  @override
  LyricCountdown get countdown => _source.countdown;
  @override
  LyricScrollAnimation get scrollAnimation => _source.scrollAnimation;
  @override
  LyricLineTransition get lineTransition => _source.lineTransition;
  @override
  LyricLayoutMode get layoutMode => _source.layoutMode;
  @override
  LyricLineMotion get lineMotion => _source.lineMotion;
  @override
  LyricWordEffects get wordEffects => _source.wordEffects;
  @override
  LyricDistanceBlur get distanceBlur => _source.distanceBlur;
  @override
  double? get jumpScrollThreshold => _source.jumpScrollThreshold;
  @override
  bool get interactive => _source.interactive;
  @override
  LyricSelectionSnapMode get selectionSnapMode => _source.selectionSnapMode;
  @override
  Duration get selectionSnapDelay => _source.selectionSnapDelay;
  @override
  Duration? get resumeDelay => _source.resumeDelay;
  @override
  bool get resumeOnTap => _source.resumeOnTap;
  @override
  WidgetBuilder? get emptyBuilder => _source.emptyBuilder;
  @override
  LyricSelectionBuilder? get selectionBackgroundBuilder =>
      _source.selectionBackgroundBuilder;
  @override
  LyricSelectionBuilder? get selectionForegroundBuilder =>
      _source.selectionForegroundBuilder;
}
