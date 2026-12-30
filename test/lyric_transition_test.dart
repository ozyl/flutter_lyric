import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'test_support.dart';

const _linear = LyricLineTransition.effects([
  LyricLineEffect.slide(Offset(30, 12)),
  LyricLineEffect.scale(.8),
  LyricLineEffect.fade(.2),
  LyricLineEffect.blur(2),
],
    enterDuration: Duration(seconds: 1),
    exitDuration: Duration(seconds: 2),
    enterCurve: Curves.linear,
    exitCurve: Curves.linear);

void main() {
  test('composition and timing preserve value semantics and explicit bounds',
      () {
    const value = LyricLineTransition.effects([
      LyricLineEffect.slide(Offset(3, 4)),
      LyricLineEffect.slide(Offset(-1, 2)),
      LyricLineEffect.scale(.8),
      LyricLineEffect.scale(.5),
      LyricLineEffect.fade(.4),
      LyricLineEffect.fade(.5),
      LyricLineEffect.blur(3),
      LyricLineEffect.blur(4),
    ]);
    final inactive = value.state(false);
    expect(inactive.offset, const Offset(2, 6));
    expect(inactive.scale, .4);
    expect(inactive.opacity, .2);
    expect(inactive.blurSigma, 5);
    expect(value.blurBound, 5);
    expect(value.displacementBound, greaterThan(inactive.offset.distance));
    expect(value.state(true), const LyricLineVisualState(activity: 1));
    expect(value.copyWith().effects, value.effects);
    expect(LyricPresets.appleMusic.motion.lineTransition,
        LyricLineTransitions.appleMusic);
    final original = quietPreset.copyWith(
      motion: quietPreset.motion.copyWith(
        lineTransition: value,
        lineMotion: const LyricLineMotion(maxLag: 12),
        wordEffects: const LyricWordEffects(lift: 2),
        jumpScrollThreshold: 1,
      ),
      layout: quietPreset.layout.copyWith(layoutMode: LyricLayoutMode.fixed),
    );
    expect(original.copyWith(), original);
    expect(
        original
            .copyWith(
                motion:
                    original.motion.copyWith(clearJumpScrollThreshold: true))
            .motion
            .jumpScrollThreshold,
        isNull);
  });

  for (final mode in LyricLayoutMode.values) {
    testWidgets('browsing does not replay custom line transitions in $mode',
        (tester) async {
      final resolved = <int>{};
      final transition = LyricLineTransition.custom((context) {
        resolved.add(context.index);
        final value = LyricLineVisualState.lerp(
            context.from, context.to, context.progress);
        return LyricLineVisualState(
            offset: value.offset +
                Offset(20 * math.sin(math.pi * context.progress), 0),
            scale: value.scale,
            opacity: value.opacity,
            activity: value.activity);
      },
          effects: const [LyricLineEffect.fade(.5)],
          maxDisplacement: 20,
          maxBlurSigma: 0,
          enterDuration: const Duration(seconds: 1),
          exitDuration: const Duration(seconds: 1),
          enterCurve: Curves.linear,
          exitCurve: Curves.linear);
      final controller = LyricController(document: lines());
      addTearDown(controller.dispose);
      await tester.pumpWidget(host(controller,
          preset: quietPreset.copyWith(
            layout: quietPreset.layout.copyWith(layoutMode: mode),
            motion: quietPreset.motion.copyWith(lineTransition: transition),
          )));
      final s = session(tester);
      s.beginBrowsing();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(s.visibleIndices.map((i) => s.visualState(i).offset.dx),
          everyElement(0));
      expect(resolved, isEmpty);

      await controller.scrollToLine(3, animate: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(s.visibleIndices.map((i) => s.visualState(i).offset.dx),
          everyElement(0));
      expect(resolved, isEmpty);
      await controller.resumeFollow(animate: false);
      await tester.pumpAndSettle();
      expect(resolved, isEmpty);

      controller.setPosition(const Duration(seconds: 1));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(s.visualState(0).offset.dx, greaterThan(0));
      expect(s.visualState(1).offset.dx, greaterThan(0));
      expect(s.visualState(2).offset.dx, 0);
      expect(resolved, unorderedEquals([0, 1]));

      // Changing selection midway must not restart the playback clock.
      await controller.scrollToLine(3, animate: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(s.activity(1), closeTo(.4, .001));
      expect(resolved, unorderedEquals([0, 1]));
      await tester.pumpAndSettle();
    });

    testWidgets('retargets interrupted state and geometry in $mode',
        (tester) async {
      final controller = LyricController(document: lines());
      addTearDown(controller.dispose);
      await tester.pumpWidget(host(controller,
          preset: quietPreset.copyWith(
            layout: quietPreset.layout.copyWith(layoutMode: mode),
            motion: quietPreset.motion.copyWith(lineTransition: _linear),
          )));
      final s = session(tester);
      // Browsing deliberately holds the list offset; only line transforms move.
      s.beginBrowsing();
      controller.setPosition(const Duration(seconds: 1));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final before = s.visualState(1);
      final rect = s.lineRect(1);
      expect(before.opacity, closeTo(.52, .001));
      expect(s.activity(0), closeTo(.8, .001));
      controller.setPosition(const Duration(seconds: 2));
      expect(s.visualState(1), before);
      // Dual-style mode deliberately changes paragraph wrapping/height.
      // Its visual transform and row origin continue; fixed mode also keeps
      // the entire paragraph geometry identical.
      expect(s.lineRect(1).topLeft, rect.topLeft);
      if (mode == LyricLayoutMode.fixed) expect(s.lineRect(1), rect);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      final exit = s.visualState(1);
      expect(exit.opacity, lessThan(before.opacity));
      controller.setPosition(const Duration(seconds: 1));
      expect(s.visualState(1), exit);
      await tester.pumpAndSettle();
      expect(s.visualState(1), const LyricLineVisualState(activity: 1));
      expect(s.visualState(0), _linear.state(false));
      expect(tester.takeException(), isNull);
    });
  }

  for (final distanceSigma in [0.0, 4.0]) {
    testWidgets(
        'browsing clears selected row with distance blur $distanceSigma',
        (tester) async {
      final controller = LyricController(document: lines());
      addTearDown(controller.dispose);
      await tester.pumpWidget(host(controller,
          preset: quietPreset.copyWith(
            motion: quietPreset.motion.copyWith(
                lineTransition: const LyricLineTransition.effects(
                    [LyricLineEffect.blur(3)])),
            effects: quietPreset.effects.copyWith(
                distanceBlur: LyricDistanceBlur(maxSigma: distanceSigma)),
          )));
      final s = session(tester);
      expect(s.blurFor(0), 0);
      expect(s.blurFor(3), greaterThanOrEqualTo(3));
      await controller.scrollToLine(8, animate: false);
      await tester.pumpAndSettle();
      expect(s.selectedIndex, 8);
      expect(s.blurFor(8), 0);
      expect(s.blurFor(9), greaterThan(0));
      expect(s.activity(8), 0);
      expect(controller.position, Duration.zero);

      await controller.scrollToLine(12, animate: false);
      await tester.pumpAndSettle();
      expect(s.blurFor(12), 0);
      expect(s.blurFor(8), greaterThan(0));
      await controller.resumeFollow(animate: false);
      await tester.pumpAndSettle();
      expect(s.blurFor(0), 0);
      expect(s.blurFor(12), greaterThanOrEqualTo(3));
    });
  }

  testWidgets(
      'custom transition shares one frame with paint, taps and selection',
      (tester) async {
    var resolutions = 0;
    final controller = LyricController(document: lines());
    addTearDown(controller.dispose);
    final taps = <int>[];
    final custom = LyricLineTransition.custom((context) {
      resolutions++;
      expect(context.viewportSize, const Size(400, 240));
      expect(context.lineRect.width, 360);
      final value =
          LyricLineVisualState.lerp(context.from, context.to, context.progress);
      return LyricLineVisualState(
          offset: value.offset +
              Offset(0, 50 * math.sin(math.pi * context.progress)),
          scale: value.scale,
          opacity: value.opacity,
          activity: value.activity);
    },
        effects: const [LyricLineEffect.fade(.5)],
        maxDisplacement: 50,
        maxBlurSigma: 0,
        enterDuration: const Duration(seconds: 1),
        exitDuration: const Duration(seconds: 1),
        enterCurve: Curves.linear,
        exitCurve: Curves.linear);
    await tester.pumpWidget(host(controller,
        preset: quietPreset.copyWith(
          layout: quietPreset.layout.copyWith(
            layoutMode: LyricLayoutMode.fixed,
            // The translated row must not overlap the stationary next row.
            lineSpacing: 80,
          ),
          motion: quietPreset.motion.copyWith(lineTransition: custom),
          interaction: quietPreset.interaction.copyWith(resumeOnTap: false),
        ),
        onLineTap: (line) => taps.add(line.index)));
    final s = session(tester);
    await controller.scrollToLine(1, animate: false);
    controller.setPosition(const Duration(seconds: 1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final rect = s.lineRect(1);
    expect(rect.top - s.baseRect(1).top, closeTo(50, .001));
    expect(s.selectionDetails!.lineRect, rect);
    final calls = resolutions;
    final recorder = ui.PictureRecorder();
    s.painter!.paint(Canvas(recorder), s.size);
    recorder.endRecording().dispose();
    s.tapAt(rect.center);
    expect(taps, [1]);
    // A tap can start a wave, but plain paint and geometry do not re-resolve.
    expect(resolutions, calls);
    await tester.pumpAndSettle();
    expect(s.visualState(1).offset, Offset.zero);
  });

  testWidgets(
      'activeLine crossfade retains, reuses and releases outgoing paragraphs',
      (tester) async {
    final controller = LyricController(document: lines());
    addTearDown(controller.dispose);
    final preset = quietPreset.copyWith(
      displayMode: LyricDisplayMode.activeLine,
      layout: quietPreset.layout.copyWith(layoutMode: LyricLayoutMode.fixed),
      motion: quietPreset.motion.copyWith(
          lineTransition: const LyricLineTransition.effects(
              [LyricLineEffect.fade(0)],
              enterDuration: Duration(seconds: 1),
              exitDuration: Duration(seconds: 1),
              enterCurve: Curves.linear,
              exitCurve: Curves.linear)),
    );
    await tester.pumpWidget(host(controller, preset: preset));
    final s = session(tester);
    final first = s.layout;
    controller.setPosition(const Duration(seconds: 1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(s.visibleIndices.toList(), [0, 1]);
    expect(s.layoutFor(0), same(first));
    expect(s.visualState(0).opacity, closeTo(.6, .001));
    expect(s.visualState(1).opacity, closeTo(.4, .001));
    final current = s.visualState(0);
    controller.setPosition(Duration.zero);
    expect(s.visualState(0), current);
    await tester.pump();
    expect(s.layout, same(first));
    expect(s.visibleIndices.toList(), [1, 0]);
    await tester.pumpAndSettle();
    expect(s.visibleIndices.toList(), [0]);
    expect(s.layoutFor(1), isNull);
    controller.clear();
    await tester.pumpAndSettle();
    expect(s.layout, isNull);
    expect(s.visibleIndices, isEmpty);
  });

  testWidgets(
      'activeLine releases exits while a longer entrance is still running',
      (tester) async {
    final controller = LyricController(document: lines());
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller,
        preset: quietPreset.copyWith(
          displayMode: LyricDisplayMode.activeLine,
          motion: quietPreset.motion.copyWith(
              lineTransition: const LyricLineTransition.effects(
                  [LyricLineEffect.fade(0)],
                  enterDuration: Duration(seconds: 1),
                  exitDuration: Duration(milliseconds: 200),
                  enterCurve: Curves.linear,
                  exitCurve: Curves.linear)),
        )));
    final s = session(tester);
    controller.setPosition(const Duration(seconds: 1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(s.layoutFor(0), isNull);
    expect(s.visibleIndices.toList(), [1]);
    expect(s.activity(1), closeTo(.3, .001));
    await tester.pumpAndSettle();
  });

  testWidgets('Cinema grows the incoming line and shrinks the outgoing line',
      (tester) async {
    final controller = LyricController(document: lines());
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: LyricPresets.cinema));
    final s = session(tester);
    final center = s.lineRect(0).center.dy;
    controller.setPosition(const Duration(seconds: 1));
    await tester.pump();
    final start = s.scaleFor(1);
    expect(start, lessThan(1));
    await tester.pump(const Duration(milliseconds: 200));
    final outgoing = s.visualState(0);
    final incoming = s.visualState(1);
    expect(outgoing.scale, inExclusiveRange(start, 1));
    expect(incoming.scale, inExclusiveRange(start, 1));
    expect(s.lineRect(0).center.dy, closeTo(center, 1));
    expect(s.lineRect(1).center.dy, closeTo(center, 1));

    controller.setPosition(Duration.zero);
    await tester.pump();
    expect(s.visualState(0), outgoing);
    expect(s.visualState(1), incoming);
    await tester.pump(const Duration(milliseconds: 200));
    expect(s.scaleFor(0), greaterThan(outgoing.scale));
    expect(s.scaleFor(1), lessThan(incoming.scale));
    await tester.pumpAndSettle();
    expect(s.scaleFor(0), 1);
  });

  testWidgets('Cinema releases each exit during uninterrupted rapid seeks',
      (tester) async {
    final controller = LyricController(document: lines(count: 45));
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: LyricPresets.cinema));
    final s = session(tester);
    const step = Duration(milliseconds: 50);
    final lifetime = s.preset.motion.lineTransition.exitDuration;
    for (var i = 1; i <= 40; i++) {
      controller.setPosition(Duration(seconds: i));
      await tester.pump();
      await tester.pump(step);
      final expected = [
        for (var j = 0; j < i; j++)
          if (step * (i - j) < lifetime) j,
        i,
      ];
      expect(s.visibleIndices, expected, reason: 'after seek $i');
      if (expected.first > 0) expect(s.layoutFor(expected.first - 1), isNull);
    }
    await tester.pumpAndSettle();
    expect(s.visibleIndices, [40]);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets(
      'Cinema drops every prior row when a preview takes over a crossfade',
      (tester) async {
    final controller = LyricController()
      ..load('[0,1000]A(0,1000)\n[1000,1000]B(1000,1000)\n'
          '[10000,1000]C(10000,1000)');
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: LyricPresets.cinema));
    final state = session(tester);
    controller.setPosition(const Duration(seconds: 1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(state.visibleIndices, [0, 1]);

    // Leave the countdown before either old row would have finished fading.
    controller.setPosition(const Duration(seconds: 2));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(state.hasCountdown, isTrue);
    expect(state.countdownFrame, isNull);
    expect(state.visibleIndices, [2]);
    expect(state.activity(2), 0);
    expect(state.paintRows.single.visual.opacity, 1);
    final preview = state.layout;
    expect(state.layoutFor(0), isNull);
    expect(state.layoutFor(1), isNull);

    controller.setPosition(const Duration(seconds: 10));
    await tester.pump();
    expect(state.layout, same(preview));
    expect(state.activity(2), 1);
    expect(state.paintRows.single.visual.opacity, 1);
    await tester.pump(const Duration(milliseconds: 50));
    expect(state.visibleIndices, [2]);
    expect(state.visualState(2).opacity, 1);
    await tester.pumpAndSettle();
    expect(state.visualState(2).opacity, 1);
  });

  testWidgets('post-frame seeks start both sides of the fade together',
      (tester) async {
    final controller = LyricController(document: lines());
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: LyricPresets.cinema));
    final s = session(tester);
    tester.binding.addPostFrameCallback((_) {
      controller.setPosition(const Duration(seconds: 1));
    });
    await tester.pump();
    // No animated frame has been rendered during this delay.
    await tester.pump(const Duration(milliseconds: 700));
    expect(s.visibleIndices, [0, 1]);
    expect(s.visualState(0).opacity, 1);
    expect(s.visualState(1).opacity, 0);
    await tester.pumpAndSettle();
    expect(s.visibleIndices, [1]);
  });

  testWidgets('interrupted exits keep their curve until a row re-enters',
      (tester) async {
    final controller = LyricController(document: lines());
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller,
        preset: LyricPresets.cinema.copyWith(
            motion: LyricPresets.cinema.motion.copyWith(
                lineTransition: const LyricLineTransition.effects(
                    [LyricLineEffect.fade(0)],
                    enterDuration: Duration(seconds: 1),
                    exitDuration: Duration(seconds: 1),
                    enterCurve: Curves.linear,
                    exitCurve: Curves.linear)))));
    final s = session(tester);
    final first = s.layout;
    for (var i = 1; i <= 3; i++) {
      controller.setPosition(Duration(seconds: i));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(s.visualState(0).opacity, closeTo(1 - .25 * i, .001));
    }
    final before = s.visualState(0);
    controller.setPosition(Duration.zero);
    await tester.pump();
    expect(s.layout, same(first));
    expect(s.visualState(0), before);
    await tester.pump(const Duration(milliseconds: 300));
    expect(s.visualState(0).opacity, greaterThan(before.opacity));
    expect(s.layout, same(first));
    controller.setPosition(const Duration(seconds: 4));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(s.visibleIndices, [0, 4]);
    await tester.pumpAndSettle();
    expect(s.visibleIndices, [4]);
  });

  testWidgets('outgoing timed highlight keeps its last sampled position',
      (tester) async {
    final controller = LyricController(
        document: lines(), initialPosition: const Duration(milliseconds: 500));
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller,
        preset: quietPreset.copyWith(
          motion: quietPreset.motion.copyWith(lineTransition: _linear),
          effects: quietPreset.effects.copyWith(
              highlight: const LyricHighlight.solid(Color(0xFFFFFFFF))),
        )));
    final s = session(tester);
    final width = s.layout!.metric(0).words!.single.width;
    controller.setPosition(const Duration(seconds: 2));
    await tester.pump();
    expect(s.highlightWidthFor(0, false), closeTo(width * .5, .001));
    await tester.pump(const Duration(milliseconds: 300));
    expect(s.highlightWidthFor(0, false), closeTo(width * .5, .001));
    await tester.pumpAndSettle();
  });

  testWidgets('fixed layout keeps active geometry and distinct inactive color',
      (tester) async {
    final controller = LyricController(document: lines());
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller,
        preset: quietPreset.copyWith(
          layout:
              quietPreset.layout.copyWith(layoutMode: LyricLayoutMode.fixed),
          motion: quietPreset.motion.copyWith(lineTransition: _linear),
        )));
    final s = session(tester);
    expect(s.layout!.style.textStyle.color, quietPreset.text.textStyle.color);
    expect(s.layout!.style.activeTextStyle.color,
        quietPreset.text.activeTextStyle.color);
    expect(s.layout!.metric(1).height, s.layout!.metric(1).activeHeight);
    expect(s.layout!.metric(1).textPainter.text!.style!.fontSize, 18);
    final metrics = s.layout!.metrics;
    controller.setPosition(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(s.layout!.metrics, same(metrics));
  });

  testWidgets('activeLine handles multiple seeks before the next frame',
      (tester) async {
    const lastPainted = Duration(milliseconds: 500);
    final controller =
        LyricController(document: lines(), initialPosition: lastPainted);
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller,
        preset: quietPreset.copyWith(
          displayMode: LyricDisplayMode.activeLine,
          layout:
              quietPreset.layout.copyWith(layoutMode: LyricLayoutMode.fixed),
          motion: quietPreset.motion.copyWith(
              lineTransition:
                  const LyricLineTransition.effects([LyricLineEffect.fade(0)])),
        )));
    final s = session(tester);
    final first = s.layout;
    controller.setPosition(const Duration(seconds: 1));
    controller.setPosition(const Duration(milliseconds: 100));
    controller.setPosition(const Duration(seconds: 2));
    controller.setPosition(const Duration(seconds: 3));
    await tester.pump();
    expect(s.visibleIndices.toList(), [0, 3]);
    expect(s.layoutFor(0), same(first));
    expect(s.positionFor(0), lastPainted);
    await tester.pumpAndSettle();
    expect(s.visibleIndices.toList(), [3]);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'custom output is bounded and translated offscreen lines stay paintable',
      (tester) async {
    final controller = LyricController(document: lines());
    addTearDown(controller.dispose);
    final transition = LyricLineTransition.custom(
        (context) => const LyricLineVisualState(
            offset: Offset(0, -10000), opacity: -2, blurSigma: 40, scale: 5),
        effects: const [LyricLineEffect.slide(Offset(0, -250))],
        maxDisplacement: 250,
        maxBlurSigma: 3,
        maxScale: 1.2);
    await tester.pumpWidget(host(controller,
        preset: quietPreset.copyWith(
          layout:
              quietPreset.layout.copyWith(layoutMode: LyricLayoutMode.fixed),
          motion: quietPreset.motion.copyWith(lineTransition: transition),
        )));
    final s = session(tester);
    final shifted = s.visibleIndices
        .where((i) =>
            s.baseRect(i).top > s.size.height &&
            s.lineRect(i).overlaps(Offset.zero & s.size))
        .toList();
    expect(shifted, isNotEmpty);
    controller.setPosition(const Duration(seconds: 1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final value = s.visualState(1);
    expect(value.offset.distance, lessThanOrEqualTo(250));
    expect(value.opacity, 0);
    expect(value.blurSigma, 3);
    expect(value.scale, 1.2);
    await tester.pumpAndSettle();
  });

  testWidgets(
      'word effects can be reused on dual-style presets without per-frame layout',
      (tester) async {
    final controller = LyricController(
        document: lines(), initialPosition: const Duration(milliseconds: 500));
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller,
        preset: quietPreset.copyWith(
          motion: quietPreset.motion.copyWith(
              wordEffects:
                  const LyricWordEffects(lift: 2.5, floatAmplitude: 1.4)),
          effects: quietPreset.effects.copyWith(
              highlight: const LyricHighlight.solid(Color(0xFFFFFFFF))),
        )));
    final s = session(tester);
    final metrics = s.layout!.metrics;
    expect(metrics.first.debugCharactersComputed, true);
    expect(metrics.last.debugWordLineComputed, false);
    await tester.pump(const Duration(milliseconds: 600));
    expect(s.layout!.metrics, same(metrics));
    expect(s.characterFloatLift(0, 0), isNot(0));
    expect(s.characterFloatLift(0, 5), 0);
    expect(controller.position, const Duration(milliseconds: 500));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('hidden and reduced motion stop generic custom transitions',
      (tester) async {
    final controller = LyricController(document: lines());
    addTearDown(controller.dispose);
    Widget view({bool enabled = true, bool reduced = false}) => MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: TickerMode(
            enabled: enabled,
            child: host(controller,
                preset: quietPreset.copyWith(
                    motion: quietPreset.motion
                        .copyWith(lineTransition: _linear)))));
    await tester.pumpWidget(view());
    controller.setPosition(const Duration(seconds: 1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(session(tester).activity(1), lessThan(1));
    await tester.pumpWidget(view(reduced: true));
    await tester.pumpAndSettle();
    expect(session(tester).activity(1), 1);
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(view(enabled: false));
    controller.setPosition(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(session(tester).activity(2), 1);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets(
      'disabled effects leave offscreen caches and animation clocks idle',
      (tester) async {
    final controller = LyricController(document: lines(count: 1000));
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: quietPreset));
    await tester.pumpAndSettle();
    expect(
        session(tester).layout!.metrics.every((m) => !m.debugWordLineComputed),
        true);
    expect(tester.binding.transientCallbackCount, 0);
  });
}
