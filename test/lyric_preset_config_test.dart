import 'package:flutter/widgets.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_support.dart';

void main() {
  test('constant and edited presets have the same value and hash', () {
    const preset = LyricPreset(
      displayMode: LyricDisplayMode.activeLine,
      holdLastLine: true,
      text: LyricTextConfig(showTranslation: false),
      layout: LyricLayoutConfig(lineSpacing: 12),
      motion: LyricMotionConfig(jumpScrollThreshold: 1),
      effects: LyricEffectsConfig(camera: LyricCamera.spatial()),
      interaction: LyricInteractionConfig(interactive: false),
    );
    const base = LyricPreset();
    final edited = base.copyWith(
      displayMode: LyricDisplayMode.activeLine,
      holdLastLine: true,
      text: base.text.copyWith(showTranslation: false),
      layout: base.layout.copyWith(lineSpacing: 12),
      motion: base.motion.copyWith(jumpScrollThreshold: 1),
      effects: base.effects.copyWith(camera: const LyricCamera.spatial()),
      interaction: base.interaction.copyWith(interactive: false),
    );
    expect(edited, preset);
    expect(edited.hashCode, preset.hashCode);
    expect({preset, edited, edited.copyWith()}, hasLength(1));
    expect(edited.hasCamera, isTrue);
    expect(edited.hasPerspective, isFalse);
    final variants = {
      edited,
      edited.copyWith(displayMode: base.displayMode),
      edited.copyWith(holdLastLine: false),
      edited.copyWith(text: base.text),
      edited.copyWith(layout: base.layout),
      edited.copyWith(motion: base.motion),
      edited.copyWith(effects: base.effects),
      edited.copyWith(interaction: base.interaction),
    };
    expect(variants, hasLength(8));
  });

  test('group edits keep unrelated settings of a built-in preset', () {
    const original = LyricPresets.cinema;
    final custom = original.copyWith(
      text: original.text.copyWith(showTranslation: false),
      effects: original.effects.copyWith(camera: const LyricCamera.spatial()),
    );
    expect(custom.text.activeTextStyle, original.text.activeTextStyle);
    expect(custom.effects.edgeFade, original.effects.edgeFade);
    expect(custom.layout, same(original.layout));
    expect(custom.motion, same(original.motion));
    expect(custom.interaction, same(original.interaction));
    expect(custom.holdLastLine, original.holdLastLine);
    expect(custom.text.showTranslation, isFalse);
    expect(custom.hasCamera, isTrue);
    expect(custom.copyWith(text: original.text, effects: original.effects),
        original);
    expect(original.text.showTranslation, isTrue);
  });

  test('nullable fields distinguish keep, clear and conflicting edits', () {
    const color = Color(0xFF107080);
    const text = LyricTextConfig(
      selectedTextColor: color,
      selectedTranslationTextColor: color,
    );
    expect(text.copyWith(selectedTextColor: null), text);
    expect(
        text.copyWith(clearSelectedTextColor: true).selectedTextColor, isNull);
    expect(
        text
            .copyWith(clearSelectedTranslationTextColor: true)
            .selectedTranslationTextColor,
        isNull);
    expect(
        () => text.copyWith(
            selectedTextColor: color, clearSelectedTextColor: true),
        throwsArgumentError);
    expect(
        () => text.copyWith(
            selectedTranslationTextColor: color,
            clearSelectedTranslationTextColor: true),
        throwsArgumentError);
    const motion = LyricMotionConfig(jumpScrollThreshold: 2);
    expect(motion.copyWith(clearJumpScrollThreshold: true),
        const LyricMotionConfig());
    expect(
        () => motion.copyWith(
            jumpScrollThreshold: 2, clearJumpScrollThreshold: true),
        throwsArgumentError);
    const policy = LyricInteractionConfig(resumeDelay: Duration.zero);
    expect(policy.copyWith(clearResumeDelay: true).resumeDelay, isNull);
    expect(
        const LyricInteractionConfig().resumeDelay, const Duration(seconds: 3));
    expect(
        () =>
            policy.copyWith(resumeDelay: Duration.zero, clearResumeDelay: true),
        throwsArgumentError);
  });

  testWidgets('a scope change reflows translation without replacing the view',
      (tester) async {
    final controller = LyricController(document: lines(count: 3));
    addTearDown(controller.dispose);
    // Reuse the child so only a scope notification can update its LyricView.
    final child = LyricView(controller: controller);
    Future<void> show(LyricPreset preset) async {
      await tester.pumpWidget(Directionality(
          textDirection: TextDirection.ltr,
          child: LyricPresetScope(preset: preset, child: child)));
      await tester.pumpAndSettle();
    }

    await show(quietPreset);
    final state = session(tester);
    final height = state.layout!.metrics.first.translationHeight;
    expect(height, greaterThan(0));
    final hidden = quietPreset.copyWith(
        text: quietPreset.text.copyWith(showTranslation: false));
    await show(hidden);
    expect(session(tester), same(state));
    expect(state.layout!.metrics.first.translationHeight, 0);
    expect(controller.document!.lines.first.translation, 'Translation 0');
    await show(
        hidden.copyWith(text: hidden.text.copyWith(showTranslation: true)));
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

final class _ViewSubclass extends LyricView {
  const _ViewSubclass(LyricController controller,
      Widget Function(BuildContext context, Widget lyrics) sceneBuilder)
      : super(
            controller: controller,
            preset: quietPreset,
            sceneBuilder: sceneBuilder);
}
