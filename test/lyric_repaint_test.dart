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
        highlight: const LyricHighlight.solid(Color(0xFF55CCEE)));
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
        closeTo(quietPreset.activeAnchor.resolve(300), .001));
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
    const preset = LyricPreset(edgeTransform: LyricEdgeTransform(rotateZ: 15));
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
    final plain = LyricPresets.moss.copyWith(
        highlight: const LyricHighlight.none(),
        lineTransition: LyricLineTransitions.paper);
    final lifted = plain.copyWith(wordEffects: const LyricWordEffects(lift: 4));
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

  testWidgets(
      'timed words, simulated timing and countdowns repaint on progress',
      (tester) async {
    final controller = LyricController();
    addTearDown(controller.dispose);

    Future<void> check(String source, {LyricPreset? preset}) async {
      controller
        ..setPosition(Duration.zero)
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
    await check('[00:00]First\n[00:08]Second', preset: LyricPresets.pulse);
    await check('[00:03]First');
  });

  for (final preset in {
    'default': null,
    'fixed': LyricPresets.cascade,
    'activeLine': LyricPresets.cinema.copyWith(interactive: true),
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

  for (final fling in [true, false]) {
    testWidgets(
        'a replacement and seek stop an old ${fling ? 'fling' : 'drag'}',
        (tester) async {
      final controller = LyricController(document: lines(count: 100));
      addTearDown(controller.dispose);
      await tester.pumpWidget(host(controller));
      await tester.pumpAndSettle();
      final state = session(tester);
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
      expect(state.scrollController.position.isScrollingNotifier.value, isTrue);
      expect(state.following, isFalse);

      controller
        ..loadDocument(lines(count: 105))
        ..setPosition(const Duration(seconds: 5));
      await tester.pump();
      final target = state.layout!.lineOffsetY(5, 5, state.preset.activeAnchor);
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

  testWidgets('a replacement discards pending hits and interrupted exits',
      (tester) async {
    final controller = LyricController()..load('[00:00]A0\n[00:01]A1');
    addTearDown(controller.dispose);
    final taps = <LyricLineDetails>[];
    await tester.pumpWidget(host(controller,
        preset: LyricPresets.cinema.copyWith(interactive: true),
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
              highlight: const LyricHighlight.solid(Color(0xFFFFFFFF)),
              lineTransition: animate
                  ? const LyricLineTransition()
                  : const LyricLineTransition.none())));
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
