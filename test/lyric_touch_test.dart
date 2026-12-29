import 'package:flutter/widgets.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_test/flutter_test.dart';
import 'test_support.dart';

void main() {
  testWidgets('onDragPause snaps without cancelling the held gesture',
      (tester) async {
    final controller = LyricController(document: lines());
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller,
        preset: quietPreset.copyWith(
            interaction: quietPreset.interaction.copyWith(
          selectionSnapMode: LyricSelectionSnapMode.onDragPause,
          selectionSnapDelay: const Duration(milliseconds: 100),
        ))));
    await tester.pumpAndSettle();
    final gesture =
        await tester.startGesture(tester.getCenter(find.byType(LyricView)));
    await gesture.moveBy(const Offset(0, -73));
    await tester.pump(const Duration(milliseconds: 150));
    final state = session(tester);
    expect(state.selectionDetails!.isSnapped, isTrue);
    expect(state.dragging, isTrue);
    final snapped = state.scrollY;
    await gesture.moveBy(const Offset(0, -60));
    await tester.pump(const Duration(milliseconds: 16));
    expect(state.scrollY, greaterThan(snapped));
    await gesture.up();
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('tap uses player timeline and does not change playback',
      (tester) async {
    final controller = LyricController(
        document: lines(offset: const Duration(milliseconds: 200)),
        initialPosition: const Duration(seconds: 2),
        timeOffset: const Duration(milliseconds: 100));
    addTearDown(controller.dispose);
    final taps = <LyricLineDetails>[];
    await tester
        .pumpWidget(host(controller, preset: quietPreset, onLineTap: taps.add));
    await tester.pumpAndSettle();
    final state = session(tester);
    await tester.tapAt(
        tester.getTopLeft(find.byType(LyricView)) + state.lineRect(3).center);
    expect(taps.single.index, 3);
    expect(taps.single.seekPosition, const Duration(milliseconds: 2700));
    expect(controller.position, const Duration(seconds: 2));
    expect(state.following, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final roll in [false, true]) {
    testWidgets('single-line taps skip blank rows with roll $roll',
        (tester) async {
      final controller = LyricController()
        ..load('[00:00]First\n[00:02]\n[00:04]   \n[00:06]Last',
            translation: '[00:02]Subtitle')
        ..setPosition(const Duration(seconds: 3));
      addTearDown(controller.dispose);
      const base = LyricPresets.cinema;
      final preset = base.copyWith(
          countdown: const LyricCountdown.none(),
          interaction: base.interaction.copyWith(interactive: true),
          effects: base.effects.copyWith(
              edgeTransform:
                  LyricEdgeTransform(cylinderCurvature: roll ? 1 : 0)));
      final taps = <int>[];
      final view = find.byType(LyricView);
      Future<void> show(bool translate) => tester.pumpWidget(host(controller,
          preset: preset.copyWith(
              text: preset.text.copyWith(showTranslation: translate)),
          onLineTap: (line) => taps.add(line.index)));

      await show(true);
      await tester.tap(view);
      expect(taps, [1]);
      await show(false);
      await tester.tap(view);
      expect(taps, [1]);
      controller.setPosition(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.tap(view);
      expect(taps, [1]);

      // A blank incoming row must not intercept the fading lyric behind it.
      controller.setPosition(Duration.zero);
      await tester.pumpAndSettle();
      controller.setPosition(const Duration(seconds: 3));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester
          .tapAt(tester.getTopLeft(view) + session(tester).lineRect(0).center);
      expect(taps, [1, 0]);
    });
  }

  testWidgets('drag browses, emits semantic selections, then resumes',
      (tester) async {
    final controller = LyricController(
        document: lines(), initialPosition: const Duration(seconds: 2));
    addTearDown(controller.dispose);
    final selections = <int?>[];
    final follows = <bool>[];
    await tester.pumpWidget(host(controller,
        preset: quietPreset.copyWith(
            interaction: quietPreset.interaction
                .copyWith(resumeDelay: const Duration(seconds: 1))),
        onSelectionChanged: (line) => selections.add(line?.index),
        onFollowChanged: follows.add));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(LyricView), const Offset(0, -80));
    await tester.pump(const Duration(milliseconds: 100));
    expect(session(tester).following, isFalse);
    expect(selections.where((i) => i != null), isNotEmpty);
    for (var i = 1; i < selections.length; i++) {
      expect(selections[i], isNot(selections[i - 1]));
    }
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(follows, [false, true]);
    expect(selections.last, isNull);
    expect(session(tester).following, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  void checkGesture(String action, Future<void> Function(LyricController) run,
      {int? selected}) {
    for (final fling in [false, true]) {
      testWidgets('${fling ? 'fling selection' : 'drag start'} can $action',
          (tester) async {
        final controller = LyricController(document: lines());
        addTearDown(controller.dispose);
        final preset = LyricPresets.aurora.copyWith(
            interaction: LyricPresets.aurora.interaction.copyWith(
          clearResumeDelay: true,
          selectionSnapMode: LyricSelectionSnapMode.none,
        ));
        late Future<void> latest;
        var fired = false;
        void interrupt() {
          if (fired) return;
          fired = true;
          latest = run(controller);
        }

        await tester.pumpWidget(
            host(controller, preset: preset, onFollowChanged: (following) {
          if (!fling && !following) interrupt();
        }, onSelectionChanged: (line) {
          // The initial 120 px drag cannot reach this row.
          if (fling && (line?.index ?? 0) >= 4) interrupt();
        }));
        await tester.pumpAndSettle();
        final view = find.byType(LyricView);
        if (fling) {
          await tester.fling(view, const Offset(0, -120), 3200);
        } else {
          await tester.drag(view, const Offset(0, -180));
        }
        await tester.pumpAndSettle();
        expect(fired, isTrue);
        await latest;
        final state = session(tester);
        expect(state.dragging, isFalse);
        expect(state.following, selected == null);
        expect(state.selectedIndex, selected);
        expect(
            state.scrollY,
            closeTo(
                state.layout!.lineOffsetY(
                    selected ?? 0,
                    0,
                    selected == null
                        ? preset.layout.activeAnchor
                        : preset.layout.selectionAnchor),
                .01));
      });
    }
  }

  checkGesture('resume following', (controller) => controller.resumeFollow());
  checkGesture('select another row',
      (controller) => controller.scrollToLine(8, animate: false),
      selected: 8);
  checkGesture('replace the song', (controller) async {
    controller.loadDocument(lines(count: 2));
  });

  for (final target in [0, 8]) {
    testWidgets(
        'drag start reports the row requested by the follow callback ($target)',
        (tester) async {
      final controller = LyricController(document: lines());
      addTearDown(controller.dispose);
      final events = <int?>[];
      await tester.pumpWidget(host(controller,
          preset: quietPreset,
          onFollowChanged: (following) {
            if (!following) controller.scrollToLine(target, animate: false);
          },
          onSelectionChanged: (line) => events.add(line?.index)));
      final gesture =
          await tester.startGesture(tester.getCenter(find.byType(LyricView)));
      await gesture.moveBy(const Offset(0, -50));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      expect(session(tester).selectedIndex, target);
      expect(events, [target]);
    });
  }

  testWidgets('a batch of drag updates reports only the latest selection',
      (tester) async {
    final controller = LyricController(document: lines());
    addTearDown(controller.dispose);
    final events = <int?>[];
    await tester.pumpWidget(host(controller,
        preset: quietPreset,
        onSelectionChanged: (line) => events.add(line?.index)));
    await tester.pumpAndSettle();

    const pointer = 77;
    var position = tester.getCenter(find.byType(LyricView));
    tester.binding.handlePointerEvent(
        PointerDownEvent(pointer: pointer, position: position));
    for (var i = 0; i < 3; i++) {
      const delta = Offset(0, -52);
      position += delta;
      tester.binding.handlePointerEvent(
          PointerMoveEvent(pointer: pointer, position: position, delta: delta));
    }
    await tester.pump();

    final selected = session(tester).selectedIndex;
    expect(selected, greaterThan(1));
    expect(events, [selected]);

    tester.binding.handlePointerEvent(
        PointerUpEvent(pointer: pointer, position: position));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final action in [
    'replace the song',
    'resume following',
    'keep browsing'
  ]) {
    testWidgets('resize selection respects a post-frame request to $action',
        (tester) async {
      final controller = LyricController(document: lines());
      addTearDown(controller.dispose);
      final events = <int?>[];
      Widget frame(double height) => host(controller,
          preset: quietPreset,
          size: Size(400, height),
          onSelectionChanged: (details) => events.add(details?.index));

      await tester.pumpWidget(frame(160));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(LyricView), const Offset(0, -190));
      await tester.pumpAndSettle();
      final view = session(tester);
      final original = view.selectedIndex;
      expect(original, isNotNull);
      events.clear();

      // Register before layout schedules its selection notification.
      tester.binding.addPostFrameCallback((_) {
        if (action == 'replace the song') {
          controller.loadDocument(lines(count: 1));
        } else if (action == 'resume following') {
          controller.resumeFollow(animate: false);
        }
      });
      await tester.pumpWidget(frame(500));
      await tester.pumpAndSettle();

      if (action == 'keep browsing') {
        expect(view.selectedIndex, isNot(original));
      } else {
        expect(view.selectedIndex, isNull);
      }
      expect(events, [view.selectedIndex]);
    });
  }

  testWidgets('consecutive song replacements deliver one selection clear',
      (tester) async {
    final controller = LyricController(document: lines());
    addTearDown(controller.dispose);
    final selections = <int?>[];
    final following = <bool>[];
    final lyricView = host(controller,
        preset: quietPreset,
        onSelectionChanged: (line) => selections.add(line?.index),
        onFollowChanged: following.add);
    Widget frame({bool replace = false}) => Builder(builder: (_) {
          if (replace) {
            controller
              ..loadDocument(lines(count: 2))
              ..loadDocument(lines(count: 1));
          }
          return lyricView;
        });

    await tester.pumpWidget(frame());
    await controller.scrollToLine(7, animate: false);
    expect(selections.last, 7);
    expect(following, [false]);
    selections.clear();
    following.clear();

    await tester.pumpWidget(frame(replace: true));
    await tester.pumpAndSettle();
    expect(selections, [null]);
    expect(following, [true]);
  });

  for (final count in [0, 2, 30]) {
    testWidgets('old selection expires before listeners see $count new lines',
        (tester) async {
      final controller = LyricController(document: lines());
      addTearDown(controller.dispose);
      final taps = <LyricLineDetails>[];
      LyricSelectionDetails? selected;
      bool? followingInListener;
      LyricSelectionDetails? during;
      controller.addListener(() {
        selected!.onTap!();
        selected!.resumeFollow();
        final view = session(tester);
        followingInListener = view.following;
        during = view.selectionDetails;
      });
      await tester.pumpWidget(host(controller, preset:
          quietPreset.copyWith(selectionForegroundBuilder: (context, details) {
        selected = details;
        return const SizedBox.shrink();
      }), onLineTap: taps.add));
      await tester.pumpAndSettle();
      await controller.scrollToLine(10, animate: false);
      await tester.pumpAndSettle();
      expect(selected!.line.index, 10);
      if (count == 0) {
        controller.clear();
      } else {
        controller.loadDocument(lines(count: count));
      }
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(taps, isEmpty);
      expect(followingInListener, isFalse);
      expect(during, isNull);
      expect(session(tester).following, isTrue);
    });
  }

  testWidgets('reselecting a line does not revive its old actions',
      (tester) async {
    final controller = LyricController(document: lines());
    addTearDown(controller.dispose);
    final taps = <LyricLineDetails>[];
    await tester.pumpWidget(host(controller,
        preset: quietPreset.copyWith(
            interaction: quietPreset.interaction.copyWith(resumeOnTap: false)),
        onLineTap: taps.add));
    await tester.pumpAndSettle();
    final state = session(tester);
    await controller.scrollToLine(20, animate: false);
    for (final clear in [true, false]) {
      final stale = state.selectionDetails!;
      if (clear) {
        await controller.resumeFollow(animate: false);
      } else {
        await controller.scrollToLine(21, animate: false);
      }
      await controller.scrollToLine(20, animate: false);
      stale.onTap!();
      stale.resumeFollow();
      expect(taps, isEmpty);
      expect(state.following, isFalse);
    }
    final current = state.selectionDetails!;
    // Moving within the selected row only changes its geometry.
    state.scrollController.jumpTo(state.scrollY + 1);
    current.onTap!();
    expect(taps.single.index, 20);
    current.resumeFollow();
    expect(state.following, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('resume earlier than snap cancels pending snap', (tester) async {
    final controller = LyricController(document: lines());
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller,
        preset: quietPreset.copyWith(
            interaction: quietPreset.interaction.copyWith(
          selectionSnapMode: LyricSelectionSnapMode.afterScroll,
          selectionSnapDelay: const Duration(seconds: 2),
          resumeDelay: const Duration(milliseconds: 100),
        ))));
    await tester.pumpAndSettle();
    await controller.scrollToLine(10, animate: false);
    await tester.pump(const Duration(milliseconds: 110));
    expect(session(tester).following, isTrue);
    final offset = session(tester).scrollY;
    await tester.pump(const Duration(seconds: 3));
    expect(session(tester).scrollY, offset);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('snap and no-auto-resume are independent', (tester) async {
    final controller = LyricController(document: lines());
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller,
        preset: quietPreset.copyWith(
            interaction: quietPreset.interaction.copyWith(
          selectionSnapMode: LyricSelectionSnapMode.afterScroll,
          selectionSnapDelay: const Duration(milliseconds: 100),
        ))));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(LyricView), const Offset(0, -73));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 150));
    expect(session(tester).selectionDetails!.isSnapped, isTrue);
    await tester.pump(const Duration(seconds: 10));
    expect(session(tester).following, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
