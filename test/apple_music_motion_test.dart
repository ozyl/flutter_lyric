import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric/src/rendering/lyric_word_motion.dart';
import 'apple_music_test_support.dart';
import 'test_support.dart' as support;

void main() {
  testWidgets('far seeks discard interrupted scroll lag in both directions',
      (tester) async {
    final controller = LyricController(document: support.lines());
    addTearDown(controller.dispose);
    const base = LyricPresets.appleMusic;
    final preset = base.copyWith(
      motion: base.motion.copyWith(
          wordEffects: base.motion.wordEffects.copyWith(floatAmplitude: 0)),
      interaction: base.interaction.copyWith(clearResumeDelay: true),
    );
    await tester.pumpWidget(host(controller, preset: preset));
    await tester.pumpAndSettle();
    final s = session(tester);
    final layout = s.layout!;
    double target(int index) =>
        layout.offsetFor(index, preset.layout.activeAnchor, s.size.height);

    for (final indices in [
      [1, 20],
      [21, 0],
    ]) {
      final start = s.scrollY;
      final near = indices[0];
      final far = indices[1];
      expect((target(near) - start).abs(), lessThan(s.size.height));
      controller.setPosition(Duration(seconds: near));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(s.scrollY, greaterThan(start));
      expect(s.scrollY, lessThan(target(near)));
      expect(s.visibleIndices.any((i) => s.displacement(i).abs() > .01), true);

      expect((target(far) - s.scrollY).abs(), greaterThan(s.size.height));
      controller.setPosition(Duration(seconds: far));
      expect(s.scrollY, closeTo(target(far), .001));
      expect(
          List.generate(layout.lines.length, s.displacement), everyElement(0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(s.scrollY, closeTo(target(far), .001));
      expect(
          List.generate(layout.lines.length, s.displacement), everyElement(0));
      await tester.pumpAndSettle();
      expect(s.following, true);
      expect(s.layout, same(layout));
    }
  });

  testWidgets('scroll commands animate up to one screen and jump beyond it',
      (tester) async {
    final controller = LyricController(
        document: LyricDocument(
            lines: List.generate(
                20,
                (i) =>
                    LyricLine(start: Duration(seconds: i), text: 'Line $i'))));
    addTearDown(controller.dispose);
    final preset = quiet.copyWith(
      text: quiet.text.copyWith(
          textStyle:
              const TextStyle(fontFamily: 'Ahem', fontSize: 20, height: 1)),
      layout: quiet.layout.copyWith(lineSpacing: 40),
      motion: quiet.motion.copyWith(
        lineTransition: LyricLineTransitions.appleMusic,
        scrollAnimation: LyricPresets.appleMusic.motion.scrollAnimation,
        lineMotion: LyricPresets.appleMusic.motion.lineMotion,
      ),
    );
    await tester.pumpWidget(host(controller, preset: preset));
    await tester.pumpAndSettle();
    final s = session(tester);
    double target(int index) => s.layout!
        .offsetFor(index, preset.layout.selectionAnchor, s.size.height);
    final start = s.scrollY;
    expect(target(6) - start, s.size.height);

    var completed = false;
    final moving = controller.scrollToLine(6).then((_) => completed = true);
    await tester.pump();
    expect(completed, false);
    await tester.pump(const Duration(milliseconds: 100));
    expect(s.scrollY, inExclusiveRange(start, target(6)));
    await tester.pumpAndSettle();
    await moving;
    expect(s.scrollY, closeTo(target(6), .001));

    await controller.resumeFollow(animate: false);
    await tester.pumpAndSettle();
    expect(target(7) - s.scrollY, greaterThan(s.size.height));
    completed = false;
    final jumping = controller.scrollToLine(7).then((_) => completed = true);
    await tester.pump();
    expect(completed, true);
    await jumping;
    expect(s.scrollY, closeTo(target(7), .001));
    expect(s.following, false);
    expect(s.selectedIndex, 7);
    expect(s.visibleIndices.map(s.displacement), everyElement(0));

    completed = false;
    final resuming = controller.resumeFollow().then((_) => completed = true);
    await tester.pump();
    expect(completed, true);
    await resuming;
    expect(s.scrollY, closeTo(start, .001));
    expect(s.following, true);
    expect(s.selectedIndex, isNull);
    expect(s.visibleIndices.map(s.displacement), everyElement(0));
    expect(controller.position, Duration.zero);
    await tester.pumpAndSettle();
  });

  test('float travels smoothly above and below zero within its amplitude', () {
    final words = LyricPresets.appleMusic.motion.wordEffects;
    double sample(int ms, int character) =>
        words.floatAmplitude *
        lyricCharacterFloat(Duration(milliseconds: ms), words.floatPeriod,
            words.floatStagger, character, 0);
    var min = double.infinity;
    var max = 0.0;
    var maxNeighborDelta = 0.0;
    var sum = 0.0;
    var samples = 0;
    for (var ms = 0; ms < 60000; ms += 16) {
      final value = sample(ms, 0);
      if (value < min) min = value;
      if (value > max) max = value;
      expect(
          value, inInclusiveRange(-words.floatAmplitude, words.floatAmplitude));
      // No jumps at cycle seams, including when a delayed phase is negative.
      expect((sample(ms + 16, 0) - value).abs(),
          lessThan(words.floatAmplitude * .04));
      final neighborDelta = (sample(ms, 1) - value).abs();
      if (neighborDelta > maxNeighborDelta) maxNeighborDelta = neighborDelta;
      expect(neighborDelta, lessThan(.5));
      if (ms >= 1400) {
        sum += value;
        samples++;
        expect(sample(ms + words.floatStagger.inMilliseconds, 1),
            closeTo(value, 1e-9));
      }
    }
    expect(sample(0, 0), 0);
    expect(min, lessThan(-words.floatAmplitude * .9));
    expect(max, greaterThan(words.floatAmplitude * .9));
    expect(sum / samples, closeTo(0, words.floatAmplitude * .05));
    expect(maxNeighborDelta, greaterThan(.01));
    final cycles = List.generate(
        6, (i) => sample(2000 + i * words.floatPeriod.inMilliseconds, 0));
    expect(cycles.toSet().length, 6);
    expect((cycles[0] - cycles[1]).abs(), greaterThan(.002));
  });

  test('fully highlighted Apple Music phrases float together', () {
    final effects = LyricPresets.appleMusic.motion.wordEffects;
    var maxSpread = 0.0;
    // Once the word lift has settled, only float separates the baselines.
    for (var ms = 0; ms < 30000; ms += 32) {
      final elapsed = Duration(milliseconds: ms);
      final heights = List.generate(
          20,
          (i) =>
              effects.floatAmplitude *
              lyricCharacterFloat(
                  elapsed, effects.floatPeriod, effects.floatStagger, i, 0));
      final spread = heights.reduce(math.max) - heights.reduce(math.min);
      maxSpread = math.max(maxSpread, spread);
    }
    expect(maxSpread, lessThan(.6));
  });

  test('completed pop remains the center of the signed float range', () {
    final words = LyricPresets.appleMusic.motion.wordEffects;
    double combined(int ms) {
      final elapsed = Duration(milliseconds: ms);
      return words.floatAmplitude *
              lyricCharacterFloat(
                  elapsed, words.floatPeriod, words.floatStagger, 0, 0) +
          words.lift *
              lyricWordPop(
                  elapsed, const Duration(seconds: 2), words.liftDuration);
    }

    var min = double.infinity;
    var max = double.negativeInfinity;
    for (var ms = 3000; ms < 30000; ms += 16) {
      final value = combined(ms);
      if (value < min) min = value;
      if (value > max) max = value;
      expect(
          value,
          inInclusiveRange(words.lift - words.floatAmplitude,
              words.lift + words.floatAmplitude));
    }
    expect(min, lessThan(words.lift - words.floatAmplitude * .9));
    expect(max, greaterThan(words.lift + words.floatAmplitude * .9));
  });

  test('Word Pop rises monotonically then holds, independent of float', () {
    const start = Duration(seconds: 3);
    const duration = Duration(milliseconds: 500);
    expect(lyricWordPop(Duration.zero, start, duration), 0);
    expect(lyricWordPop(start, start, duration), 0);
    expect(
        lyricWordPop(
            start + const Duration(milliseconds: 250), start, duration),
        .5);
    var previous = 0.0;
    for (var ms = 0; ms <= 500; ms += 10) {
      final value =
          lyricWordPop(start + Duration(milliseconds: ms), start, duration);
      expect(value, inInclusiveRange(previous, 1));
      previous = value;
    }
    expect(lyricWordPop(start + duration, start, duration), 1);
    expect(lyricWordPop(const Duration(seconds: 10), start, duration), 1);
    expect(lyricWordPop(start + duration, start, Duration.zero), 0);
  });

  testWidgets(
      'pop height and float range remain independent and release on exit',
      (tester) async {
    final controller = LyricController(
        document: LyricDocument(lines: [
          LyricLine(start: Duration.zero, text: 'A', words: const [
            LyricWord(
                text: 'A', start: Duration.zero, end: Duration(seconds: 10)),
          ]),
          LyricLine(start: const Duration(seconds: 10), text: 'B'),
        ]),
        initialPosition: const Duration(seconds: 2));
    addTearDown(controller.dispose);
    final preset = quiet.copyWith(
        motion: quiet.motion.copyWith(
            wordEffects: quiet.motion.wordEffects.copyWith(
                lift: 6, floatAmplitude: 1, floatMode: LyricFloatMode.all)));
    await tester.pumpWidget(host(controller, preset: preset));
    await tester.pump(const Duration(seconds: 2));
    final s = session(tester);
    double pop() => s.wordPopLift(0, s.layout!.lines.first.segments.single);
    final drift = s.characterFloatLift(0, 0);
    expect(drift.abs(), greaterThan(.1));
    expect(pop(), 6);
    await tester.pumpWidget(host(controller,
        preset: preset.copyWith(
            motion: preset.motion.copyWith(
                wordEffects:
                    preset.motion.wordEffects.copyWith(floatAmplitude: 3)))));
    expect(pop(), 6);
    expect(s.characterFloatLift(0, 0), closeTo(drift * 3, 1e-9));
    await tester.pumpWidget(host(controller,
        preset: preset.copyWith(
            motion: preset.motion.copyWith(
                wordEffects: preset.motion.wordEffects.copyWith(lift: 9)))));
    expect(pop(), 9);
    expect(s.characterFloatLift(0, 0), closeTo(drift, 1e-9));
    await tester.pumpWidget(host(controller,
        preset: preset.copyWith(
            motion: preset.motion.copyWith(
                wordEffects:
                    preset.motion.wordEffects.copyWith(floatAmplitude: 0)))));
    expect(pop(), 6);
    expect(s.characterFloatLift(0, 0), 0);
    await tester.pumpWidget(host(controller, preset: preset));
    controller.setPosition(const Duration(seconds: 10));
    await tester.pump();
    expect(pop(), 0);
    expect(s.characterFloatLift(0, 0), 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('layout reserves space below the baseline for signed float', () {
    final doc = LyricDocument(lines: [
      LyricLine(start: Duration.zero, text: 'A', translation: 'Translation'),
      LyricLine(start: const Duration(seconds: 2), text: 'B'),
    ]);
    final preset = quiet.copyWith(
        layout: quiet.layout.copyWith(translationSpacing: 0),
        motion: quiet.motion.copyWith(
            wordEffects: quiet.motion.wordEffects.copyWith(floatAmplitude: 8)));
    final layout = appleLayout(doc, preset, 400);
    addTearDown(layout.dispose);
    final first = layout.lines.first;
    expect(
        first.translationY -
            (preset.motion.wordEffects.extent + first.text.height),
        8);
    final last = layout.lines.last;
    expect(
        last.height - (preset.motion.wordEffects.extent + last.text.height), 8);
  });

  test('float geometry splits timed words into whole graphemes and is lazy',
      () {
    const content = '你👨‍👩‍👧‍👦e\u0301 A';
    final layout = appleLayout(
        LyricDocument(lines: [
          LyricLine(start: Duration.zero, text: content, words: const [
            LyricWord(
                text: content, start: Duration.zero, end: Duration(seconds: 4)),
          ]),
          LyricLine(start: const Duration(seconds: 4), text: '未激活'),
        ]),
        LyricPresets.appleMusic,
        400);
    addTearDown(layout.dispose);
    final line = layout.lines.first;
    expect(line.debugCharactersComputed, false);
    expect(
        line.characters
            .map((c) => content.substring(c.startOffset, c.endOffset)),
        ['你', '👨‍👩‍👧‍👦', 'e\u0301', ' ', 'A']);
    expect(
        line.characters
            .every((c) => identical(c.segment, line.segments.single)),
        true);
    expect(line.characters, same(line.characters));
    expect(layout.lines.last.debugCharactersComputed, false);
  });

  testWidgets('float continues at fixed playback without layout or UI rebuilds',
      (tester) async {
    final controller = LyricController(document: support.lines());
    addTearDown(controller.dispose);
    final preset = quiet.copyWith(
        motion: quiet.motion.copyWith(
            wordEffects: quiet.motion.wordEffects
                .copyWith(floatAmplitude: 1.8, floatMode: LyricFloatMode.all)));
    await tester.pumpWidget(host(controller, preset: preset));
    await tester.pump(const Duration(seconds: 1));
    final s = session(tester);
    final layout = s.layout;
    final presentation = s.presentation.value;
    final lift = s.characterFloatLift(0, 0);
    final top = s.lineTop(0);
    await tester.pump(const Duration(milliseconds: 700));
    expect(s.characterFloatLift(0, 0), isNot(closeTo(lift, .01)));
    expect(s.characterFloatLift(1, 0), 0);
    expect(controller.position, Duration.zero);
    expect(s.layout, same(layout));
    expect(s.lineTop(0), top);
    expect(s.presentation.value, presentation);
    // Timing controls do not remeasure or reset the continuous float clock.
    await tester.pumpWidget(host(controller,
        preset: preset.copyWith(
            motion: preset.motion.copyWith(
                wordEffects: preset.motion.wordEffects.copyWith(
                    liftDuration: const Duration(milliseconds: 800),
                    floatPeriod: const Duration(seconds: 5))))));
    expect(s.layout, same(layout));
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('float stops for reduced motion, hidden/offscreen/empty views',
      (tester) async {
    final controller = LyricController(document: support.lines(count: 100));
    addTearDown(controller.dispose);
    final preset = quiet.copyWith(
        motion: quiet.motion.copyWith(
            wordEffects: quiet.motion.wordEffects
                .copyWith(floatAmplitude: 1.8, floatMode: LyricFloatMode.all)));
    await tester.pumpWidget(host(controller, preset: preset));
    await tester.pump(const Duration(seconds: 1));
    final s = session(tester);
    expect(s.characterFloatLift(0, 0), greaterThan(0));
    await tester.pumpWidget(host(controller, preset: preset, reduced: true));
    await tester.pumpAndSettle();
    expect(s.characterFloatLift(0, 0), 0);
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(host(controller, preset: preset, enabled: false));
    await tester.pumpAndSettle();
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(host(controller, preset: preset));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await controller.scrollToLine(90, animate: false);
    await tester.pumpAndSettle();
    expect(tester.binding.transientCallbackCount, 0);
    await controller.resumeFollow(animate: false);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    controller.clear();
    await tester.pumpAndSettle();
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'either float amplitude or period can independently stop its clock',
      (tester) async {
    final controller = LyricController(document: support.lines());
    addTearDown(controller.dispose);
    for (final preset in [
      quiet.copyWith(
          motion: quiet.motion.copyWith(
              wordEffects:
                  quiet.motion.wordEffects.copyWith(floatAmplitude: 0))),
      quiet.copyWith(
          motion: quiet.motion.copyWith(
              wordEffects: quiet.motion.wordEffects
                  .copyWith(floatAmplitude: 2, floatPeriod: Duration.zero))),
    ]) {
      await tester.pumpWidget(host(controller, preset: preset));
      await tester.pumpAndSettle();
      expect(session(tester).characterFloatLift(0, 0), 0);
      expect(tester.binding.transientCallbackCount, 0);
    }
  });
}
