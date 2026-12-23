import 'package:flutter/widgets.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric/src/rendering/lyric_viewport.dart';
import 'package:flutter_test/flutter_test.dart';
import 'test_support.dart';

void main() {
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
