import 'package:flutter/widgets.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_support.dart';

void main() {
  test('default options and resetting all effects restore the base value', () {
    const empty = LyricPreset.configured(quietPreset);
    const reset = LyricPreset.configured(
      LyricPreset.configured(quietPreset, showTranslation: false),
      showTranslation: true,
    );
    for (final preset in [
      empty,
      reset,
      reset.copyWith(),
      empty.withOptions()
    ]) {
      expect(preset, quietPreset);
      expect(quietPreset, preset);
      expect(preset.hashCode, quietPreset.hashCode);
    }
    expect({empty, reset, quietPreset}, hasLength(1));
  });

  test('an external base keeps its own equality contract', () {
    const external = _LegacyPreset(quietPreset);
    const wrapped = LyricPreset.configured(external);
    expect(wrapped == external, isFalse);
    expect(external == wrapped, isFalse);
    expect(wrapped.copyWith(), wrapped);
    expect(wrapped.withOptions(), wrapped);
    expect(external.withOptions(), same(external));
    expect(
        external
            .withOptions(showTranslation: false)
            .withOptions(showTranslation: true),
        same(external));
    expect({external, wrapped, quietPreset}, hasLength(2));
    expect({wrapped, external, quietPreset}, hasLength(2));
  });

  test('4.2 implementations and overrides can opt in without changing copyWith',
      () {
    for (final preset in const <LyricPreset>[
      _LegacyPreset(quietPreset),
      _LegacySubclass(),
    ]) {
      expect(preset.showTranslation, isTrue);
      expect(preset.holdLastLine, isFalse);
      expect(preset.camera, const LyricCamera.none());
      expect(preset.edgeTransform, const LyricEdgeTransform());
      expect(preset.hasCamera, isFalse);
      expect(preset.hasPerspective, isFalse);
      final configured = preset.withOptions(
          holdLastLine: true,
          showTranslation: false,
          camera: const LyricCamera.spatial(),
          edgeTransform: const LyricEdgeTransform(rotateY: 15));
      expect(configured.textStyle, preset.textStyle);
      expect(configured.hasPerspective, isTrue);
      expect(configured.hasCamera, isFalse);
      final copy = configured.copyWith(
          displayMode: LyricDisplayMode.activeLine, lineSpacing: 12);
      expect(copy.lineSpacing, 12);
      expect(copy.hasCamera, isTrue);
      expect(copy.hasPerspective, isFalse);
      expect(copy.edgeTransform, configured.edgeTransform);
      expect(copy.showTranslation, isFalse);
      expect(copy.holdLastLine, isTrue);
      expect(preset.showTranslation, isTrue);
    }
  });

  test('const configuration, partial edits and 4.2 copies have value semantics',
      () {
    const configured = LyricPreset.configured(
      quietPreset,
      holdLastLine: true,
      showTranslation: false,
      camera: LyricCamera.spatial(),
      edgeTransform: LyricEdgeTransform(rotateY: 15),
    );
    const nested = LyricPreset.configured(
      LyricPreset.configured(quietPreset,
          holdLastLine: true, camera: LyricCamera.spatial()),
      showTranslation: false,
      edgeTransform: LyricEdgeTransform(rotateY: 15),
    );
    final edited = quietPreset
        .withOptions(holdLastLine: true, camera: const LyricCamera.spatial())
        .withOptions(
            showTranslation: false,
            edgeTransform: const LyricEdgeTransform(rotateY: 15));
    for (final copy in [
      edited,
      nested,
      nested.copyWith(),
      configured.copyWith(),
      configured.withOptions(),
      configured
          .copyWith(lineSpacing: 12)
          .copyWith(lineSpacing: quietPreset.lineSpacing),
    ]) {
      expect(copy, configured);
      expect(copy.hashCode, configured.hashCode);
    }
    expect(configured.withOptions(showTranslation: true), isNot(configured));
    expect(configured.withOptions(holdLastLine: false), isNot(configured));
    expect(configured.withOptions(camera: const LyricCamera.none()),
        isNot(configured));
    expect(configured.withOptions(edgeTransform: const LyricEdgeTransform()),
        isNot(configured));
    expect(
        nested.withOptions(
            holdLastLine: false,
            showTranslation: true,
            edgeTransform: const LyricEdgeTransform(),
            camera: const LyricCamera.none()),
        quietPreset);

    Widget empty(BuildContext context) => const SizedBox.shrink();
    final custom = quietPreset
        .copyWith(emptyBuilder: empty)
        .withOptions(showTranslation: false);
    expect(custom.emptyBuilder, same(empty));
    expect(custom.copyWith(clearEmptyBuilder: true),
        quietPreset.withOptions(showTranslation: false));
    expect(() => custom.copyWith(emptyBuilder: empty, clearEmptyBuilder: true),
        throwsArgumentError);
  });

  testWidgets('a 4.2 view forwarding createState observes preset scope changes',
      (tester) async {
    final controller = LyricController(document: lines(count: 3));
    addTearDown(controller.dispose);
    // Reuse the child so only a scope notification can update its LyricView.
    final child = _LegacyView(controller);
    Future<void> show(LyricPreset preset) async {
      await tester.pumpWidget(Directionality(
          textDirection: TextDirection.ltr,
          child: LyricPresetScope(preset: preset, child: child)));
      await tester.pumpAndSettle();
    }

    const legacy = _LegacyPreset(quietPreset);
    await show(legacy);
    final state = session(tester);
    final height = state.layout!.metrics.first.translationHeight;
    expect(height, greaterThan(0));
    final hidden = legacy.withOptions(showTranslation: false);
    await show(hidden);
    expect(session(tester), same(state));
    expect(state.layout!.metrics.first.translationHeight, 0);
    expect(controller.document!.lines.first.translation, 'Translation 0');
    await show(hidden.withOptions(showTranslation: true));
    expect(state.layout!.metrics.first.translationHeight, height);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('LyricView subclasses inherit the current scene builder',
      (tester) async {
    final controller = LyricController(document: lines(count: 3));
    addTearDown(controller.dispose);
    for (final width in [320.0, 400.0]) {
      await tester.pumpWidget(Directionality(
          textDirection: TextDirection.ltr,
          child: _ViewSubclass(
              controller,
              (_, lyrics) =>
                  Center(child: SizedBox(width: width, child: lyrics)))));
      await tester.pumpAndSettle();
      expect(session(tester).layout!.viewSize.width, width);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _ViewSubclass extends LyricView {
  const _ViewSubclass(LyricController controller,
      Widget Function(BuildContext context, Widget lyrics) sceneBuilder)
      : super(
            controller: controller,
            preset: quietPreset,
            sceneBuilder: sceneBuilder);
}

// Freeze the public 4.2 surface. Do not add forwarding stubs for new options.
// A new required getter or copyWith parameter must fail compilation here.
class _LegacyView extends StatefulWidget implements LyricView {
  const _LegacyView(this.controller);

  @override
  final LyricController controller;
  @override
  LyricPreset? get preset => null;
  @override
  Object? get viewId => null;
  @override
  ValueChanged<LyricLineDetails>? get onLineTap => null;
  @override
  ValueChanged<LyricLineDetails?>? get onSelectionChanged => null;
  @override
  ValueChanged<bool>? get onFollowChanged => null;
  // A forwarded State receives this old implementation as its widget.
  // It cannot assume private fields of the concrete LyricView exist here.
  @override
  State<LyricView> createState() =>
      LyricView(controller: controller).createState();
}

class _LegacyPreset with _CopyWith42 implements LyricPreset {
  const _LegacyPreset(this._base);

  @override
  final LyricPreset _base;
  @override
  List<Object?> get values => [_base];
  @override
  LyricDisplayMode get displayMode => _base.displayMode;
  @override
  TextStyle get textStyle => _base.textStyle;
  @override
  TextStyle get activeTextStyle => _base.activeTextStyle;
  @override
  TextStyle get translationTextStyle => _base.translationTextStyle;
  @override
  bool get translationInheritsTextStyle => _base.translationInheritsTextStyle;
  @override
  TextStyle get activeTranslationTextStyle => _base.activeTranslationTextStyle;
  @override
  Color? get selectedTextColor => _base.selectedTextColor;
  @override
  Color? get selectedTranslationTextColor => _base.selectedTranslationTextColor;
  @override
  TextAlign get textAlign => _base.textAlign;
  @override
  LyricContentAlignment get contentAlignment => _base.contentAlignment;
  @override
  EdgeInsetsGeometry get padding => _base.padding;
  @override
  double get lineSpacing => _base.lineSpacing;
  @override
  double get translationSpacing => _base.translationSpacing;
  @override
  LyricAnchor get activeAnchor => _base.activeAnchor;
  @override
  LyricAnchor get selectionAnchor => _base.selectionAnchor;
  @override
  LyricHighlight get highlight => _base.highlight;
  @override
  LyricEdgeFade get edgeFade => _base.edgeFade;
  @override
  LyricCountdown get countdown => _base.countdown;
  @override
  LyricScrollAnimation get scrollAnimation => _base.scrollAnimation;
  @override
  LyricLineTransition get lineTransition => _base.lineTransition;
  @override
  LyricLayoutMode get layoutMode => _base.layoutMode;
  @override
  LyricLineMotion get lineMotion => _base.lineMotion;
  @override
  LyricWordEffects get wordEffects => _base.wordEffects;
  @override
  LyricDistanceBlur get distanceBlur => _base.distanceBlur;
  @override
  double? get jumpScrollThreshold => _base.jumpScrollThreshold;
  @override
  bool get interactive => _base.interactive;
  @override
  LyricSelectionSnapMode get selectionSnapMode => _base.selectionSnapMode;
  @override
  Duration get selectionSnapDelay => _base.selectionSnapDelay;
  @override
  Duration? get resumeDelay => _base.resumeDelay;
  @override
  bool get resumeOnTap => _base.resumeOnTap;
  @override
  WidgetBuilder? get emptyBuilder => _base.emptyBuilder;
  @override
  LyricSelectionBuilder? get selectionBackgroundBuilder =>
      _base.selectionBackgroundBuilder;
  @override
  LyricSelectionBuilder? get selectionForegroundBuilder =>
      _base.selectionForegroundBuilder;
}

class _LegacySubclass extends LyricPreset with _CopyWith42 {
  const _LegacySubclass();

  @override
  LyricPreset get _base => const LyricPreset();
}

// Both kinds of client use the original named parameters, including clear flags.
mixin _CopyWith42 {
  LyricPreset get _base;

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
  }) =>
      _base.copyWith(
        displayMode: displayMode,
        textStyle: textStyle,
        activeTextStyle: activeTextStyle,
        translationTextStyle: translationTextStyle,
        translationInheritsTextStyle: translationInheritsTextStyle,
        activeTranslationTextStyle: activeTranslationTextStyle,
        selectedTextColor: selectedTextColor,
        selectedTranslationTextColor: selectedTranslationTextColor,
        textAlign: textAlign,
        contentAlignment: contentAlignment,
        padding: padding,
        lineSpacing: lineSpacing,
        translationSpacing: translationSpacing,
        activeAnchor: activeAnchor,
        selectionAnchor: selectionAnchor,
        highlight: highlight,
        edgeFade: edgeFade,
        countdown: countdown,
        scrollAnimation: scrollAnimation,
        lineTransition: lineTransition,
        layoutMode: layoutMode,
        lineMotion: lineMotion,
        wordEffects: wordEffects,
        distanceBlur: distanceBlur,
        jumpScrollThreshold: jumpScrollThreshold,
        clearJumpScrollThreshold: clearJumpScrollThreshold,
        interactive: interactive,
        selectionSnapMode: selectionSnapMode,
        selectionSnapDelay: selectionSnapDelay,
        resumeDelay: resumeDelay,
        resumeOnTap: resumeOnTap,
        emptyBuilder: emptyBuilder,
        selectionBackgroundBuilder: selectionBackgroundBuilder,
        selectionForegroundBuilder: selectionForegroundBuilder,
        clearSelectedTextColor: clearSelectedTextColor,
        clearSelectedTranslationTextColor: clearSelectedTranslationTextColor,
        clearResumeDelay: clearResumeDelay,
        clearEmptyBuilder: clearEmptyBuilder,
        clearSelectionBackgroundBuilder: clearSelectionBackgroundBuilder,
        clearSelectionForegroundBuilder: clearSelectionForegroundBuilder,
      );
}
