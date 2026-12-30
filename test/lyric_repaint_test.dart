import 'package:flutter/widgets.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric/src/view/lyric_viewport.dart';
import 'package:flutter_test/flutter_test.dart';
import 'test_support.dart';

void main() {
  for (final browsing in [false, true]) {
    testWidgets(
        'adding and removing a scene preserves the ${browsing ? 'browsing' : 'following'} position',
        (tester) async {
      final controller = LyricController(
          document: lines(), initialPosition: const Duration(seconds: 10));
      addTearDown(controller.dispose);
      Future<void> show(bool scene) async {
        await tester.pumpWidget(Directionality(
          textDirection: TextDirection.ltr,
          child: LyricView(
            controller: controller,
            preset: quietPreset,
            sceneBuilder: scene ? (_, lyrics) => lyrics : null,
          ),
        ));
        await tester.pumpAndSettle();
      }

      await show(false);
      final state = session(tester);
      if (browsing) {
        await controller.scrollToLine(18, animate: false);
        state.scrollController.jumpTo(state.scrollY + 7);
        await tester.pumpAndSettle();
      }
      final before = state.scrollY;
      expect(before, greaterThan(0));
      for (final scene in [true, false]) {
        await show(scene);
        expect(session(tester), same(state));
        expect(state.scrollY, closeTo(before, .001));
        expect(state.following, !browsing);
        expect(state.selectedIndex, browsing ? 18 : null);
        if (!browsing) {
          expect(state.lineRect(10).center.dy,
              closeTo(state.size.height / 2, .001));
        }
      }
    });
  }

  testWidgets('settled rows reuse geometry while word progress stays live',
      (tester) async {
    final controller = LyricController(
        document: lines(), initialPosition: const Duration(seconds: 3));
    addTearDown(controller.dispose);
    final preset = quietPreset.copyWith(
        effects: quietPreset.effects.copyWith(
            highlight: const LyricHighlight.solid(Color(0xFF55CCEE))));
    Future<void> show(Size size) =>
        tester.pumpWidget(host(controller, preset: preset, size: size));
    await show(const Size(400, 240));
    final state = session(tester);
    final rows = state.paintRows;
    final width = state.highlightWidth;
    controller.setPosition(const Duration(milliseconds: 3500));
    await tester.pump();
    expect(state.paintRows, same(rows));
    expect(state.highlightWidth, greaterThan(width));
    controller.setPosition(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    final next = state.paintRows;
    expect(next, isNot(same(rows)));
    expect(next.singleWhere((row) => row.active).index, 4);
    await show(const Size(400, 300));
    final resized = state.paintRows;
    expect(resized, isNot(same(next)));
    expect(resized.singleWhere((row) => row.active).bounds.center.dy,
        closeTo(quietPreset.layout.activeAnchor.resolve(300), .001));
    state.beginBrowsing();
    expect(state.paintRows, isNot(same(resized)));
    controller.clear();
    expect(state.paintRows, isEmpty);
  });

  testWidgets('restoring motion replaces the cached flat row geometry',
      (tester) async {
    final controller = LyricController(
        document: lines(), initialPosition: const Duration(seconds: 3));
    addTearDown(controller.dispose);
    const preset = LyricPreset(
        effects:
            LyricEffectsConfig(edgeTransform: LyricEdgeTransform(rotateZ: 15)));
    Future<void> show(bool reduced) => tester.pumpWidget(MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: host(controller, preset: preset)));
    await show(true);
    final state = session(tester);
    final flat = state.paintRows;
    expect(flat.every((row) => row.projection == null), isTrue);
    await show(false);
    expect(state.paintRows, isNot(same(flat)));
    expect(state.paintRows.any((row) => row.projection != null), isTrue);
  });

  for (final preset in const [
    LyricPreset(
        displayMode: LyricDisplayMode.activeLine,
        motion: LyricMotionConfig(lineTransition: LyricLineTransitions.mist)),
    LyricPreset(
        displayMode: LyricDisplayMode.activeLine,
        effects: LyricEffectsConfig(camera: LyricCamera.spatial())),
  ]) {
    final name = preset.hasCamera ? 'Spatial' : 'Mist';
    testWidgets('$name keeps the last lyric hidden when motion is disabled',
        (tester) async {
      final controller = LyricController(
          document: LyricDocument(lines: [
            LyricLine(
                start: Duration.zero,
                end: const Duration(seconds: 2),
                text: 'Final')
          ]),
          initialPosition: const Duration(seconds: 5));
      addTearDown(controller.dispose);
      final semantics = tester.ensureSemantics();
      final viewport = find.byType(LyricViewport);
      String label() => tester.semantics.find(viewport).label;
      var taps = 0;
      Future<void> show(
              {bool reduced = false, bool enabled = true, bool hold = false}) =>
          tester.pumpWidget(TickerMode(
              enabled: enabled,
              child: MediaQuery(
                  data: MediaQueryData(disableAnimations: reduced),
                  child: host(controller,
                      preset: preset.copyWith(holdLastLine: hold),
                      onLineTap: (_) => taps++))));

      await show();
      final state = session(tester);
      expect(state.paintRows, isEmpty);
      for (final (reduced, enabled) in [(true, true), (false, false)]) {
        await show(reduced: reduced, enabled: enabled);
        expect(state.cameraFrame, isNull);
        expect(state.paintRows, isEmpty);
        expect(label(), isEmpty);

        // Seeking within a line without word timings must still invalidate
        // paint and semantics in both directions across the line end.
        controller.setPosition(const Duration(seconds: 1));
        await tester.pump();
        expect(state.paintRows.single.index, 0);
        expect(label(), 'Final');
        final center = state.lineRect(0).center;
        state.tapAt(center);
        expect(taps, 1);
        controller.setPosition(const Duration(seconds: 2));
        await tester.pump();
        expect(state.paintRows, isEmpty);
        expect(label(), isEmpty);
        state.tapAt(center);
        expect(taps, 1);
        taps = 0;
        controller.setPosition(const Duration(seconds: 5));
        expect(
            tester.renderObject<RenderLyricViewport>(viewport).debugNeedsPaint,
            isFalse);
        await show(reduced: reduced, enabled: enabled, hold: true);
        expect(state.paintRows.single.index, 0);
        expect(label(), 'Final');
        await show();
        expect(state.paintRows, isEmpty);
        expect(label(), isEmpty);
      }
      semantics.dispose();
    });
  }

  testWidgets('a static camera keeps a sung word past a trailing blank',
      (tester) async {
    final controller = LyricController()
      ..load('[0,2000]Here(0,6000)\n[3000,0](3000,0)')
      ..setPosition(const Duration(seconds: 4));
    addTearDown(controller.dispose);
    final semantics = tester.ensureSemantics();
    const preset = LyricPreset(
        displayMode: LyricDisplayMode.activeLine,
        effects: LyricEffectsConfig(camera: LyricCamera.spatial()));
    final taps = <int>[];
    String label() => tester.semantics.find(find.byType(LyricViewport)).label;
    for (final (reduced, enabled) in [
      (false, true),
      (true, true),
      (false, false)
    ]) {
      await tester.pumpWidget(TickerMode(
          enabled: enabled,
          child: MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: host(controller,
                  preset: preset, onLineTap: (line) => taps.add(line.index)))));
      final state = session(tester);
      expect(controller.activeLineIndex, 1);
      expect(label(), 'Here');
      expect(state.paintRows.single.index, 0);
      if (!reduced && enabled) continue;

      expect(state.cameraFrame, isNull);
      final center = state.lineRect(0).center;
      taps.clear();
      state.tapAt(center);
      expect(taps, [0]);
      controller.setPosition(const Duration(seconds: 6));
      await tester.pump();
      expect(state.paintRows, isEmpty);
      expect(label(), isEmpty);
      state.tapAt(center);
      expect(taps, [0]);
      controller.setPosition(const Duration(seconds: 4));
      await tester.pump();
      expect(label(), 'Here');
      expect(state.paintRows.single.index, 0);
    }
    semantics.dispose();
  });

  testWidgets(
      'a static camera refits on seek and resets its end on song change',
      (tester) async {
    final controller = LyricController()
      ..load('[00:00]First\n[00:10]')
      ..setPosition(const Duration(seconds: 5));
    addTearDown(controller.dispose);
    const preset = LyricPreset(
      displayMode: LyricDisplayMode.activeLine,
      layout: LyricLayoutConfig(activeAnchor: LyricAnchor.pixels(200)),
      effects: LyricEffectsConfig(camera: LyricCamera.spatial()),
    );
    await tester.pumpWidget(TickerMode(
        enabled: false,
        child: host(controller, preset: preset, size: const Size(320, 100))));
    final state = session(tester);
    expect(state.paintRows, isEmpty);
    controller.timeOffset = const Duration(seconds: -2);
    await tester.pump();
    expect(state.paintRows.single.index, 0);
    expect(state.lineRect(0).bottom, lessThanOrEqualTo(100));
    controller.timeOffset = Duration.zero;
    controller.load('[00:00]A<00:05>B\n[00:07]');
    await tester.pump();
    expect(state.paintRows.single.index, 0);
    controller.setPosition(const Duration(seconds: 7));
    await tester.pump();
    expect(state.paintRows, isEmpty);
    expect(state.semanticIndex, -1);
  });

  testWidgets('plain LRC skips progress paints but keeps line transitions',
      (tester) async {
    final controller = LyricController()..load('[00:00]First\n[00:08]Second');
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller));
    await tester.pumpAndSettle();
    final viewport =
        tester.renderObject<RenderLyricViewport>(find.byType(LyricViewport));
    final state = viewport.session;
    var samples = 0, updates = 0;
    controller.addListener(() => samples++);
    state.addListener(() => updates++);
    for (var i = 1; i <= 60; i++) {
      controller.setPosition(Duration(milliseconds: 16 * i));
      expect(viewport.debugNeedsPaint, isFalse);
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(samples, 60);
    expect(updates, 0);

    controller.setPosition(const Duration(seconds: 8));
    await tester.pump();
    expect(state.activeIndex, 1);
    final before = updates;
    await tester.pump(const Duration(milliseconds: 80));
    expect(updates, greaterThan(before));
    expect(state.activity(1), inExclusiveRange(0, 1));
    await tester.pumpAndSettle();
    expect(state.activity(1), 1);
  });

  testWidgets(
      'timed words skip progress paints only in views without word visuals',
      (tester) async {
    final controller = LyricController(document: lines());
    addTearDown(controller.dispose);
    const plain = LyricPreset(
      motion: LyricMotionConfig(lineTransition: LyricLineTransitions.paper),
    );
    final lifted = plain.copyWith(
        motion: plain.motion
            .copyWith(wordEffects: const LyricWordEffects(lift: 4)));
    await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Row(children: [
          Expanded(child: LyricView(controller: controller, preset: plain)),
          Expanded(child: LyricView(controller: controller, preset: lifted)),
        ])));
    await tester.pumpAndSettle();
    final first = session(tester);
    final second = session(tester, at: 1);
    var samples = 0, plainUpdates = 0, liftedUpdates = 0;
    controller.addListener(() => samples++);
    first.addListener(() => plainUpdates++);
    second.addListener(() => liftedUpdates++);
    controller.setPosition(const Duration(milliseconds: 500));
    await tester.pump();
    expect(samples, 1);
    expect(plainUpdates, 0);
    expect(liftedUpdates, greaterThan(0));
    final segment = second.layout!.wordLine(0, true).segments.single;
    expect(second.wordPopLift(0, segment), greaterThan(0));

    controller.setPosition(const Duration(seconds: 1));
    await tester.pump();
    expect(first.activeIndex, 1);
    expect(plainUpdates, greaterThan(0));
    await tester.pumpAndSettle();
  });

  testWidgets('a static single-line preview waits for the cue to repaint',
      (tester) async {
    final controller = LyricController()
      ..load('[00:00]First\n[00:02]\n[00:08]Next');
    addTearDown(controller.dispose);
    controller.setPosition(const Duration(seconds: 2));
    const cinema = LyricPresets.cinema;
    await tester.pumpWidget(host(controller, preset: cinema));
    await tester.pumpAndSettle();
    final state = session(tester);
    expect(state.countdownNextIndex, 2);
    var repaints = 0;
    state.addListener(() => repaints++);
    controller.setPosition(const Duration(seconds: 6));
    await tester.pump();
    expect(repaints, 0);
    controller.setPosition(const Duration(seconds: 8));
    await tester.pump();
    expect(repaints, greaterThan(0));
    expect(state.activeIndex, 2);
  });

  testWidgets(
      'timed words, simulated timing and countdowns repaint on progress',
      (tester) async {
    final controller = LyricController();
    addTearDown(controller.dispose);

    Future<void> check(String source,
        {LyricPreset? preset, Duration start = Duration.zero}) async {
      controller
        ..setPosition(start)
        ..load(source);
      await tester.pumpWidget(host(controller, preset: preset));
      await tester.pumpAndSettle();
      final viewport =
          tester.renderObject<RenderLyricViewport>(find.byType(LyricViewport));
      expect(viewport.debugNeedsPaint, isFalse);
      controller.setPosition(const Duration(milliseconds: 500));
      expect(viewport.debugNeedsPaint, isTrue);
      await tester.pump();
    }

    await check('[0,1000]First(0,1000)');
    await check('[00:00]First\n[00:08]Second',
        preset: const LyricPreset(
          layout: LyricLayoutConfig(layoutMode: LyricLayoutMode.fixed),
          motion: LyricMotionConfig(
            wordEffects: LyricWordEffects(lift: 5, simulateTiming: true),
          ),
        ));
    // Check progress after the dots have already taken their row.
    await check('[00:03]First', start: const Duration(milliseconds: 1));
  });

  for (final preset in {
    'default': null,
    'fixed': const LyricPreset(
      layout: LyricLayoutConfig(layoutMode: LyricLayoutMode.fixed),
      motion: LyricMotionConfig(
        lineTransition: LyricLineTransitions.step,
        lineMotion: LyricLineMotion(
          delay: Duration(milliseconds: 65),
          maxDelay: Duration(milliseconds: 260),
          maxLag: 90,
        ),
      ),
    ),
    'activeLine': LyricPresets.cinema.copyWith(
        interaction:
            LyricPresets.cinema.interaction.copyWith(interactive: true)),
  }.entries) {
    testWidgets('a same-frame seek uses only the new song in ${preset.key}',
        (tester) async {
      final controller = LyricController()..load('[00:00]A0\n[00:01]A1');
      addTearDown(controller.dispose);
      final taps = <LyricLineDetails>[];
      await tester.pumpWidget(
          host(controller, preset: preset.value, onLineTap: taps.add));
      await tester.pumpAndSettle();

      controller
        ..load('[00:00]B0\n[00:01]B1')
        ..setPosition(const Duration(seconds: 1));
      await tester.pump();
      final state = session(tester);
      expect(state.layout!.metric(1).line.text, 'B1');
      expect(state.activity(1), 1);
      if (state.activeOnly) expect(state.visibleIndices, [1]);
      await tester.pumpAndSettle();
      expect(state.layout!.metric(1).line, same(controller.activeLine));
      await tester.tapAt(
          tester.getTopLeft(find.byType(LyricView)) + state.lineRect(1).center);
      expect(taps.single.line.text, 'B1');
      expect(taps.single.seekPosition, const Duration(seconds: 1));
    });
  }

  const destination = Duration(seconds: 5);
  void checkScrollReset(String action,
      Future<void> Function(WidgetTester, LyricController) reset) {
    for (final fling in [true, false]) {
      testWidgets('$action stops an old ${fling ? 'fling' : 'drag'}',
          (tester) async {
        final controller = LyricController(document: lines(count: 100));
        addTearDown(controller.dispose);
        await tester.pumpWidget(host(controller));
        await tester.pumpAndSettle();
        final previous = session(tester);
        final view = find.byType(LyricView);
        TestGesture? drag;
        if (fling) {
          await tester.fling(view, const Offset(0, -120), 3200);
        } else {
          drag = await tester.startGesture(tester.getCenter(view));
          await drag.moveBy(const Offset(0, -70));
          await drag.moveBy(const Offset(0, -70));
        }
        await tester.pump(const Duration(milliseconds: 16));
        expect(previous.scrollController.position.isScrollingNotifier.value,
            isTrue);
        expect(previous.following, isFalse);

        await reset(tester, controller);
        final state = session(tester);
        final target =
            state.layout!.lineOffsetY(5, 5, state.preset.layout.activeAnchor);
        expect(state.scrollY, closeTo(target, .01));
        if (drag != null) {
          await drag.moveBy(const Offset(0, -190));
          await drag.up();
        }
        await tester.pumpAndSettle();
        expect(state.activeIndex, 5);
        expect(state.following, isTrue);
        expect(state.scrollY, closeTo(target, .01));
        expect(state.lineRect(5).overlaps(Offset.zero & state.size), isTrue);
      });
    }
  }

  checkScrollReset('document replacement', (tester, controller) async {
    controller
      ..loadDocument(lines(count: 105))
      ..setPosition(destination);
    await tester.pump();
  });
  checkScrollReset('controller replacement', (tester, _) async {
    final next = LyricController(
        document: lines(count: 105), initialPosition: destination);
    addTearDown(next.dispose);
    await tester.pumpWidget(host(next));
  });
  checkScrollReset('view ID change', (tester, controller) async {
    controller.setPosition(destination);
    await tester.pumpWidget(host(controller, viewId: 'new'));
  });
  checkScrollReset('disabling interaction', (tester, controller) async {
    controller.setPosition(destination);
    await tester.pumpWidget(host(controller,
        preset: quietPreset.copyWith(
            interaction:
                quietPreset.interaction.copyWith(interactive: false))));
  });
  checkScrollReset('resumeFollow', (tester, controller) async {
    controller.setPosition(destination);
    final ready = controller.resumeFollow(animate: false);
    await tester.pump();
    await ready;
  });

  testWidgets('resumeFollow interrupts a pending scroll during reflow',
      (tester) async {
    final controller = LyricController(document: lines(count: 100));
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller));
    await tester.pumpAndSettle();
    final state = session(tester);
    final moving = controller.scrollToLine(2);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(state.following, isFalse);
    controller.setPosition(destination);
    final ready = controller.resumeFollow(animate: false);
    await tester.pump();
    await ready;
    final target =
        state.layout!.lineOffsetY(5, 5, state.preset.layout.activeAnchor);
    await tester.pumpAndSettle();
    await moving;
    expect(state.following, isTrue);
    expect(state.scrollY, closeTo(target, .01));
  });

  // A null target requests following. Both operations share one layout pass.
  void checkScrollOrder(int? first, int? last, {bool animate = false}) {
    testWidgets(
        'only the latest request runs after layout ($first to $last, animate=$animate)',
        (tester) async {
      final controller = LyricController(document: lines(count: 60));
      addTearDown(controller.dispose);
      final selections = <int?>[];
      final preset = LyricPresets.aurora.copyWith(
          interaction: LyricPresets.aurora.interaction.copyWith(
        resumeDelay: null,
        selectionSnapMode: LyricSelectionSnapMode.none,
      ));
      await tester.pumpWidget(host(controller,
          preset: preset,
          onSelectionChanged: (line) => selections.add(line?.index)));
      await tester.pumpAndSettle();
      final state = session(tester);
      if (first == null) await controller.scrollToLine(10, animate: false);

      controller.setPosition(destination);
      expect(state.needsLayout, isTrue);
      Future<void> request(int? index) => index == null
          ? controller.resumeFollow(animate: false)
          : controller.scrollToLine(index, animate: animate);
      final old = request(first);
      final latest = request(last);
      await tester.pumpAndSettle();
      await Future.wait([old, latest]);
      final target = state.layout!.lineOffsetY(
          last ?? 5,
          5,
          last == null
              ? preset.layout.activeAnchor
              : preset.layout.selectionAnchor);
      expect(state.following, last == null);
      expect(state.selectedIndex, last);
      expect(state.scrollY, closeTo(target, .01));
      // A superseded resume must not first jump to the active line either.
      expect(selections, isNot(contains(first ?? 5)));
    });
  }

  checkScrollOrder(20, null);
  checkScrollOrder(20, null, animate: true);
  checkScrollOrder(null, 12);
  checkScrollOrder(20, 12);

  testWidgets('a follow callback can supersede the scroll that invoked it',
      (tester) async {
    final controller = LyricController(document: lines());
    addTearDown(controller.dispose);
    late Future<void> latest;
    await tester.pumpWidget(
        host(controller, preset: quietPreset, onFollowChanged: (following) {
      if (following) latest = controller.scrollToLine(12, animate: false);
    }));
    await controller.scrollToLine(2, animate: false);
    await controller.resumeFollow(animate: false);
    await latest;
    final state = session(tester);
    expect(state.following, isFalse);
    expect(state.selectedIndex, 12);
    expect(state.selectionDetails!.isSnapped, isTrue);
  });

  void checkSelectionAction(
      String action, Future<void> Function(LyricController) run,
      {int? selected}) {
    for (final animate in [false, true]) {
      testWidgets(
          'selection callback can $action during a ${animate ? 'scroll' : 'jump'}',
          (tester) async {
        final controller = LyricController(document: lines());
        addTearDown(controller.dispose);
        final following = <bool>[];
        final preset = LyricPresets.aurora.copyWith(
            interaction: LyricPresets.aurora.interaction.copyWith(
          clearResumeDelay: true,
          selectionSnapMode: LyricSelectionSnapMode.none,
        ));
        Future<void>? latest;
        await tester.pumpWidget(host(controller,
            preset: preset,
            onFollowChanged: following.add, onSelectionChanged: (line) {
          if (line?.index == 5) latest ??= run(controller);
        }));
        await tester.pumpAndSettle();
        final moving = controller.scrollToLine(5, animate: animate);
        await tester.pumpAndSettle();
        await moving;
        expect(latest, isNotNull);
        await latest;
        final state = session(tester);
        final active = controller.activeLineIndex!;
        final target = state.layout!.lineOffsetY(
            selected ?? active,
            active,
            selected == null
                ? preset.layout.activeAnchor
                : preset.layout.selectionAnchor);
        expect(following, selected == null ? [false, true] : [false]);
        expect(state.following, selected == null);
        expect(state.selectedIndex, selected);
        expect(state.scrollY, closeTo(target, .01));
      });
    }
  }

  checkSelectionAction('resume following',
      (controller) => controller.resumeFollow(animate: false));
  checkSelectionAction('seek and resume', (controller) {
    controller.setPosition(const Duration(seconds: 8));
    return controller.resumeFollow(animate: false);
  });
  checkSelectionAction('replace the song', (controller) async {
    controller.loadDocument(lines(count: 2));
  });
  checkSelectionAction('select another line',
      (controller) => controller.scrollToLine(8, animate: false),
      selected: 8);

  testWidgets('a replacement discards pending hits and interrupted exits',
      (tester) async {
    final controller = LyricController()..load('[00:00]A0\n[00:01]A1');
    addTearDown(controller.dispose);
    final taps = <LyricLineDetails>[];
    await tester.pumpWidget(host(controller,
        preset: LyricPresets.cinema.copyWith(
            interaction:
                LyricPresets.cinema.interaction.copyWith(interactive: true)),
        onLineTap: taps.add));
    final state = session(tester);
    final oldHit = state.lineRect(0).center;
    controller.setPosition(const Duration(seconds: 1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(state.visibleIndices, [0, 1]);

    controller.load('[00:00]B0');
    state.tapAt(oldHit);
    expect(taps, isEmpty);
    await tester.pump();
    expect(state.visibleIndices, [0]);
    expect(state.layout!.metric(0).line.text, 'B0');
    expect(state.layoutFor(1), isNull);
  });

  testWidgets('a seek from the follow callback wins during replacement',
      (tester) async {
    final controller = LyricController()..load('[00:00]A0');
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, onFollowChanged: (following) {
      if (following) controller.setPosition(const Duration(seconds: 1));
    }));
    final state = session(tester);
    state.beginBrowsing();
    controller.load('[00:00]B0\n[00:01]B1');
    await tester.pump();
    expect(controller.activeLine!.text, 'B1');
    expect(state.activeIndex, 1);
    expect(state.activity(1), 1);
  });

  testWidgets('seeks from an empty intro still animate within the same song',
      (tester) async {
    final controller = LyricController()..load('[00:01]A1\n[00:02]A2');
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: LyricPresets.cinema));
    final state = session(tester);
    expect(state.layout, isNull);
    controller
      ..setPosition(const Duration(seconds: 1))
      ..setPosition(const Duration(seconds: 2));
    await tester.pump();
    expect(state.activeIndex, 1);
    expect(state.activity(1), 0);
    await tester.pumpAndSettle();
    expect(state.activity(1), 1);
  });

  for (final animate in [false, true]) {
    testWidgets('progress and distant seeks retain viewport widget ($animate)',
        (tester) async {
      final controller = LyricController(document: lines(count: 100));
      addTearDown(controller.dispose);
      await tester.pumpWidget(host(controller,
          preset: quietPreset.copyWith(
            effects: quietPreset.effects.copyWith(
                highlight: const LyricHighlight.solid(Color(0xFFFFFFFF))),
            motion: quietPreset.motion.copyWith(
                lineTransition: animate
                    ? const LyricLineTransition()
                    : const LyricLineTransition.none()),
          )));
      await tester.pumpAndSettle();
      final viewport = tester.widget(find.byType(LyricViewport));
      final state = session(tester);
      final metrics = state.layout!.metrics;
      for (final milliseconds in [500, 85000, 6000, 99000, 8000]) {
        controller.setPosition(Duration(milliseconds: milliseconds));
        await tester.pumpAndSettle();
        expect(tester.widget(find.byType(LyricViewport)), same(viewport));
        expect(state.activeIndex, milliseconds ~/ 1000);
        expect(state.layout!.metrics, same(metrics));
      }
      final before = state.scrollY;
      await tester.drag(find.byType(LyricView), const Offset(0, -100));
      await tester.pump(const Duration(milliseconds: 16));
      expect(state.scrollY, greaterThan(before));
      expect(state.following, isFalse);
      await controller.resumeFollow(animate: false);
      await tester.pumpAndSettle();
      expect(state.following, isTrue);
      expect(tester.widget(find.byType(LyricViewport)), same(viewport));
      await tester.pumpWidget(const SizedBox.shrink());
      expect(controller.hasClients, isFalse);
      expect(tester.binding.transientCallbackCount, 0);
      controller.load('[00:00.00]New song');
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }
}
