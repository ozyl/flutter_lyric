import 'package:flutter/widgets.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_test/flutter_test.dart';
import 'test_support.dart';

void main() {
  testWidgets('an unconfigured view uses Aurora and explicit tuning wins',
      (tester) async {
    final controller = LyricController(document: lines());
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller));
    await tester.pumpAndSettle();
    expect(session(tester).preset, same(LyricPresets.aurora));

    const base = LyricPresets.aurora;
    final custom = base.copyWith(
      text: base.text.copyWith(
          activeTextStyle: base.text.activeTextStyle.copyWith(fontSize: 36)),
      layout:
          base.layout.copyWith(activeAnchor: const LyricAnchor.fraction(.25)),
    );
    await tester.pumpWidget(host(controller, preset: custom));
    controller.setPosition(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(session(tester).preset, same(custom));
    expect(session(tester).lineRect(5).center.dy, closeTo(60, .001));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Aurora changes focus without swinging either line sideways',
      (tester) async {
    final controller = LyricController(document: lines());
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller));
    await tester.pumpAndSettle();
    final state = session(tester);
    expect(state.preset.motion.lineTransition, LyricLineTransitions.classic);
    controller.setPosition(const Duration(seconds: 1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    for (final index in [0, 1]) {
      final visual = state.visualState(index);
      expect(visual.activity, inExclusiveRange(0, 1));
      expect(visual.offset.dx, 0);
    }
    await tester.pumpAndSettle();
    expect(state.activeIndex, 1);
  });

  const spatial = LyricPreset(
    displayMode: LyricDisplayMode.activeLine,
    effects: LyricEffectsConfig(camera: LyricCamera.spatial()),
  );

  test('background lines can be hidden without disabling the camera', () {
    expect(spatial.hasCamera, isTrue);
    expect(spatial.effects.camera.showLines, isTrue);
    expect(spatial.hasPerspective, isFalse);

    final plain = spatial.copyWith(
        effects: spatial.effects.copyWith(
            camera: spatial.effects.camera.copyWith(showLines: false)));
    expect(plain, isNot(spatial));
    expect(plain.hasCamera, isTrue);
    expect(plain.effects.camera, const LyricCamera.spatial(showLines: false));
    expect(plain.copyWith(), plain);
    expect(plain.copyWith().hashCode, plain.hashCode);
    expect(
        plain.copyWith(
            effects: plain.effects.copyWith(
                camera: plain.effects.camera.copyWith(showLines: true))),
        spatial);
    const color = Color(0xFF90E9EE);
    final camera = spatial.effects.camera;
    for (final styled in [
      camera.copyWith(lineColor: color),
      camera.copyWith(lineWidthFactor: .5),
      camera.copyWith(lineOpacity: .6),
      camera.copyWith(showLineLights: false),
    ]) {
      expect(styled, isNot(camera));
      expect(
          styled.copyWith(showLines: false).copyWith(showLines: true), styled);
    }
    expect(camera.copyWith(lineColor: color).copyWith(clearLineColor: true),
        camera);
    expect(() => camera.copyWith(lineColor: color, clearLineColor: true),
        throwsArgumentError);
    expect(() => camera.copyWith(lineWidthFactor: 0), throwsAssertionError);
    expect(() => camera.copyWith(lineOpacity: 1.1), throwsAssertionError);
  });

  test('Camera motion is opt-in and only applies to single-line display', () {
    const off = LyricCamera.none();
    expect(const LyricPreset().effects.camera, off);
    expect(LyricPresets.cinema.hasCamera, isFalse);
    expect(off.copyWith(showLines: true), off);
    expect(
        spatial
            .copyWith(effects: spatial.effects.copyWith(camera: off))
            .hasCamera,
        isFalse);
    final list = spatial.copyWith(displayMode: LyricDisplayMode.scrollable);
    expect(list.hasCamera, isFalse);
    expect(list.effects.camera, const LyricCamera.spatial());
  });

  for (final entry in const {
    'Aurora': LyricPresets.aurora,
    'Cinema': LyricPresets.cinema,
    'Apple Music': LyricPresets.appleMusic,
  }.entries) {
    final preset = entry.value;
    test('${entry.key} adapts countdown dots to the display mode', () {
      expect(preset.countdown.enabled, isTrue);
      expect(preset.showsCountdownDots,
          preset.displayMode == LyricDisplayMode.scrollable);
      expect(preset.countdown.direction, LyricCountdownDirection.rightToLeft);
      expect(preset.countdown.breathDuration, greaterThan(Duration.zero));
      expect(preset.countdown.color, isNotNull);
      expect(preset.countdown.spacing, preset.layout.lineSpacing);
      final single = preset.copyWith(displayMode: LyricDisplayMode.activeLine);
      expect(single.showsCountdownDots, isFalse);
      expect(
          single
              .copyWith(displayMode: LyricDisplayMode.scrollable)
              .showsCountdownDots,
          isTrue);
    });
    testWidgets('${entry.key} wraps and follows on resize', (tester) async {
      final controller = LyricController()
        ..load(
            '[00:00.00]A long opening line that wraps on a phone\n'
            '[00:04.00]The next lyric follows the same playback clock',
            translation: '[00:00.00]An opening subtitle\n'
                '[00:04.00]The next subtitle');
      addTearDown(controller.dispose);
      for (final size in const [Size(280, 320), Size(640, 480)]) {
        await tester.pumpWidget(host(controller, preset: preset, size: size));
        controller.setPosition(const Duration(seconds: 4));
        // Floating presets intentionally keep scheduling frames while paused.
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
        await tester.pump();
        expect(session(tester).activeIndex, 1);
        expect(session(tester).following, isTrue);
        expect(tester.takeException(), isNull);
        if (preset.displayMode == LyricDisplayMode.activeLine) {
          expect(session(tester).layout!.metrics, hasLength(1));
          expect(session(tester).layout!.metrics.single.line,
              same(controller.activeLine));
        }
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
