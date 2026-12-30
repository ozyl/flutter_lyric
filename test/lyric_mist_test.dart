import 'dart:ui' as ui;
import 'package:flutter/widgets.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric/src/view/lyric_viewport.dart';
import 'package:flutter_test/flutter_test.dart';
import 'test_support.dart';

class _Canvas implements Canvas {
  final slopes = <double>[];
  int layers = 0;
  @override
  void skew(double sx, double sy) => slopes.add(sy);
  @override
  void saveLayer(Rect? bounds, Paint paint) => layers++;
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  // Six 56px Ahem glyphs fit each row for the pixel measurements below.
  const mist = LyricPreset(
    displayMode: LyricDisplayMode.activeLine,
    holdLastLine: true,
    text: LyricTextConfig(
      activeTextStyle: TextStyle(
          fontFamily: 'Ahem',
          fontSize: 56,
          height: 1.4,
          color: Color(0xFFFFFFFF)),
      showTranslation: false,
    ),
    effects: LyricEffectsConfig(edgeFade: LyricEdgeFade.none()),
    motion: LyricMotionConfig(
      lineTransition: LyricLineTransitions.mist,
      wordEffects: LyricWordEffects(
        floatMode: LyricFloatMode.all,
        floatAmplitude: 1.6,
        floatPeriod: Duration(milliseconds: 1570),
        floatStagger: Duration(milliseconds: 105),
      ),
    ),
  );
  const lyrics = '[00:00]Start\n[00:02]Letters in the morning fog\n[00:05]Last';
  testWidgets('Mist still tilts and focuses with character float turned off',
      (tester) async {
    final controller = LyricController()..load(lyrics);
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller,
        preset: mist.copyWith(
            motion:
                mist.motion.copyWith(wordEffects: const LyricWordEffects()))));
    final s = session(tester);
    Future<void> seek(int ms) async {
      controller.setPosition(Duration(milliseconds: ms));
      await tester.pump();
    }

    _Canvas record() {
      final canvas = _Canvas();
      s.painter!.paint(canvas, s.size);
      return canvas;
    }

    expect(s.paintRows.single.visual.opacity, 1);
    await seek(1875);
    expect(s.paintRows.single.visual.opacity, closeTo(.5, .01));
    expect(s.blurFor(0), closeTo(4, .01));
    await seek(2000);
    expect(s.paintRows, isEmpty);
    expect(s.visibleIndices, [1]);
    expect(s.layoutFor(0), isNull);
    await seek(2200);
    final entrance = s.paintRows.single;
    expect(entrance.visual.opacity, inExclusiveRange(0, 1));
    expect(entrance.sigma, inExclusiveRange(0, 8));
    expect(entrance.ripple, greaterThan(.5));
    expect(record().layers, 1);
    await tester.pump(const Duration(seconds: 5));
    expect(s.paintRows.single.visual, entrance.visual);
    expect(s.paintRows.single.ripple, entrance.ripple);
    expect(tester.binding.transientCallbackCount, 0);

    await seek(2450);
    expect(s.blurFor(1), 0);
    final straightening = record();
    expect(straightening.layers, 0);
    expect(straightening.slopes.first, greaterThan(0));
    expect(straightening.slopes.last, lessThan(0));
    await seek(2800);
    expect(record().slopes, isEmpty);
    expect(s.layout, same(entrance.layout));
    final viewport =
        tester.renderObject<RenderLyricViewport>(find.byType(LyricViewport));
    controller.setPosition(const Duration(seconds: 4));
    expect(viewport.debugNeedsPaint, isFalse);
    await seek(9000);
    expect(s.paintRows.single.index, 2);
    await seek(2200);
    expect(s.paintRows.single.visual, entrance.visual);
    expect(s.paintRows.single.ripple, entrance.ripple);
    expect(s.visibleIndices, [1]);
  });

  testWidgets('Mist floats across wraps after focus and freezes on pause',
      (tester) async {
    final controller = LyricController()
      ..load('[00:00]Start\n[00:02]AAAAAAAAAAAA\n[00:09]End')
      ..setPosition(const Duration(milliseconds: 2450));
    addTearDown(controller.dispose);
    await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(devicePixelRatio: 1),
        child: host(controller, preset: mist)));
    final s = session(tester);
    final viewport =
        tester.renderObject<RenderLyricViewport>(find.byType(LyricViewport));
    final canvas = _Canvas();
    s.painter!.paint(canvas, s.size);
    expect(canvas.slopes.first, greaterThan(0));
    expect(canvas.slopes.last, lessThan(0));
    if (s.wordRasterCache.supported) {
      expect(s.wordRasterCache.debugEntryCount, 1);
      expect(canvas.layers, 0);
    }

    // Measure the actual alpha centers of the two rows of six Ahem glyphs.
    // This catches a float sampled by the controller but skipped by paint.
    Future<List<double>> centers() async {
      final recorder = ui.PictureRecorder();
      s.painter!.paint(Canvas(recorder), s.size);
      final picture = recorder.endRecording();
      final values = await tester.runAsync(() async {
        final image = await picture.toImage(400, 240);
        picture.dispose();
        final data = (await image.toByteData())!.buffer.asUint8List();
        image.dispose();
        return List.generate(12, (i) {
          final x = 60 + (i % 6) * 56;
          final top = (i ~/ 6) * 120;
          var weight = 0.0, sum = 0.0;
          for (var y = top; y < top + 120; y++) {
            final alpha = data[(400 * y + x) * 4 + 3];
            weight += alpha;
            sum += alpha * y;
          }
          return sum / weight;
        });
      });
      return values!;
    }

    final layout = s.layout;
    const start = Duration(milliseconds: 3140);
    final period = mist.motion.wordEffects.floatPeriod;
    controller.setPosition(start);
    await tester.pump();
    expect(s.paintRows.single.ripple, 0);
    expect(s.characterFloatLift(1, 0), closeTo(0, .001));
    expect(s.characterFloatLift(1, 4), closeTo(1.6, .02));
    final before = await centers();
    await tester.pump(const Duration(seconds: 2));
    expect(await centers(), before);
    expect(tester.binding.transientCallbackCount, 0);

    controller.setPosition(start + period ~/ 2);
    expect(viewport.debugNeedsPaint, isTrue);
    await tester.pump();
    final after = await centers();
    for (var i = 0; i < before.length; i++) {
      expect(
          after[i] - before[i], closeTo(-2 * s.characterFloatLift(1, i), .1));
    }
    expect(after[4] - before[4], greaterThan(3));
    expect(after[11] - before[11], lessThan(-3));
    expect(s.layout, same(layout));
    controller.setPosition(start + period);
    await tester.pump();
    expect(await centers(), before);
    controller.setPosition(const Duration(seconds: 10));
    await tester.pump();
    controller.setPosition(start);
    await tester.pump();
    expect(await centers(), before);
  });

  testWidgets('Short cues, duplicate timestamps, retiming and reduced motion',
      (tester) async {
    final controller = LyricController()
      ..load('[00:00]A\n[00:02]B\n[00:02]C\n[00:02.30]D')
      ..setPosition(const Duration(milliseconds: 2200));
    addTearDown(controller.dispose);
    Future<void> show(LyricPreset preset, {bool reduce = false}) =>
        tester.pumpWidget(MediaQuery(
            data: MediaQueryData(disableAnimations: reduce),
            child: host(controller, preset: preset)));
    await show(mist);
    final s = session(tester);
    expect(s.visibleIndices, [2]);
    expect(s.characterFloatLift(2, 0), isNot(0));
    expect(s.paintRows.single.ripple, 0);
    expect(s.paintRows.single.visual.opacity, 1);
    controller.setPosition(const Duration(milliseconds: 2270));
    await tester.pump();
    expect(s.paintRows.single.visual.opacity, inExclusiveRange(0, 1));
    await show(mist, reduce: true);
    expect(s.characterFloatLift(2, 0), 0);
    expect(s.paintRows.single.visual.opacity, 1);
    expect(s.blurFor(2), 0);

    final instant = mist.copyWith(
        motion: mist.motion.copyWith(
            lineTransition: LyricLineTransitions.mist.copyWith(
                enterDuration: Duration.zero, exitDuration: Duration.zero)));
    await show(instant);
    controller.setPosition(const Duration(milliseconds: 2300));
    await tester.pump();
    expect(s.paintRows.single.visual.opacity, 1);
    expect(s.paintRows.single.ripple, 0);
    controller.setPosition(const Duration(milliseconds: 2450));
    await show(mist.copyWith(
        motion: mist.motion.copyWith(
            lineTransition: LyricLineTransitions.mist
                .copyWith(enterDuration: const Duration(milliseconds: 300)))));
    expect(s.paintRows.single.ripple, closeTo(.5, .001));
    await show(mist.copyWith(
        effects: mist.effects.copyWith(camera: const LyricCamera.spatial())));
    expect(s.cameraFrame, isNotNull);
    expect(s.paintRows.every((row) => row.ripple == 0), isTrue);
    await show(mist.copyWith(displayMode: LyricDisplayMode.scrollable));
    expect(s.cameraFrame, isNull);
    expect(s.visualState(2).opacity, greaterThan(.4));
    expect(s.blurFor(2), lessThan(2));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'Mist previews at the interlude and honors holdLastLine at a timed ending',
      (tester) async {
    final controller = LyricController(
        document: LyricDocument(lines: [
      LyricLine(
          start: Duration.zero, end: const Duration(seconds: 2), text: 'Here'),
      LyricLine(
          start: const Duration(seconds: 6),
          end: const Duration(seconds: 9),
          text: 'There'),
    ]));
    addTearDown(controller.dispose);
    final semantics = tester.ensureSemantics();
    String label() => tester.semantics.find(find.byType(LyricViewport)).label;
    await tester.pumpWidget(host(controller, preset: mist));
    final s = session(tester);
    controller.setPosition(const Duration(milliseconds: 1875));
    await tester.pump();
    expect(s.hasCountdown, isFalse);
    expect(s.paintRows.single.visual.opacity, closeTo(.5, .01));
    controller.setPosition(const Duration(seconds: 2));
    await tester.pump();
    expect(s.hasCountdown, isTrue);
    expect(s.countdownFrame, isNull);
    expect(s.paintRows.single.index, 1);
    expect(s.activity(1), 0);
    expect(label(), 'There');
    final preview = s.layout;
    controller.setPosition(const Duration(seconds: 6));
    await tester.pump();
    expect(s.layout, same(preview));
    expect(s.hasCountdown, isFalse);
    expect(s.activity(1), 1);
    expect(s.paintRows.single.visual.opacity, 1);
    expect(s.paintRows.single.ripple, 0);
    controller.setPosition(const Duration(milliseconds: 8875));
    await tester.pump();
    expect(s.paintRows.single.visual.opacity, 1);
    controller.setPosition(const Duration(seconds: 30));
    await tester.pump();
    expect(s.paintRows.single.index, 1);
    expect(s.paintRows.single.sigma, 0);
    expect(s.characterFloatLift(1, 0), isNot(0));
    expect(label(), 'There');

    controller.setPosition(const Duration(milliseconds: 8875));
    await tester.pumpWidget(
        host(controller, preset: mist.copyWith(holdLastLine: false)));
    expect(s.paintRows.single.visual.opacity, closeTo(.5, .01));
    expect(label(), 'There');
    controller.setPosition(const Duration(seconds: 9));
    await tester.pump();
    expect(s.paintRows, isEmpty);
    expect(label(), isEmpty);
    controller.setPosition(const Duration(seconds: 8));
    await tester.pump();
    expect(label(), 'There');
    // Seeking straight to the cue must also skip a second entrance.
    controller.setPosition(const Duration(seconds: 6));
    await tester.pump();
    expect(s.paintRows.single.visual.opacity, 1);
    expect(s.paintRows.single.sigma, 0);
    expect(label(), 'There');
    semantics.dispose();
  });

  testWidgets('Mist uses the latest known end of the final lyric on each song',
      (tester) async {
    final controller = LyricController()
      ..load('[0,1000]One(0,3000) two(500,500)')
      ..setPosition(const Duration(milliseconds: 1500));
    addTearDown(controller.dispose);
    final preset = mist.copyWith(
      holdLastLine: false,
      effects: mist.effects
          .copyWith(highlight: const LyricHighlight.solid(Color(0xFFFFFFFF))),
    );
    await tester.pumpWidget(host(controller, preset: preset));
    final s = session(tester);
    final word = s.layout!.wordLine(0, true).segments.first;
    expect(word.progress(s.positionFor(0)), .5);
    expect(s.paintRows.single.visual.opacity, 1);
    controller.setPosition(const Duration(milliseconds: 2875));
    await tester.pump();
    expect(s.paintRows.single.visual.opacity, closeTo(.5, .01));
    controller.setPosition(const Duration(seconds: 3));
    await tester.pump();
    expect(s.paintRows, isEmpty);

    controller.load('[0,4000]Long(0,1000)');
    await tester.pump();
    expect(s.paintRows.single.visual.opacity, 1);
    controller.loadDocument(LyricDocument(lines: [
      LyricLine(start: Duration.zero, text: 'Short', words: const [
        LyricWord(
            start: Duration.zero, end: Duration(seconds: 2), text: 'Short')
      ]),
    ]));
    await tester.pump();
    expect(s.paintRows, isEmpty);
    await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: host(controller, preset: preset)));
    expect(session(tester).paintRows, isEmpty);
    controller.load('[00:00]Untimed');
    await tester.pump();
    expect(session(tester).paintRows.single.visual.opacity, 1);
  });

  testWidgets('Mist waits for an open final word after earlier timed words',
      (tester) async {
    final controller = LyricController()
      ..load('[00:00.00]A<00:02.00>B')
      ..setPosition(const Duration(seconds: 2));
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller,
        preset: mist.copyWith(
          holdLastLine: false,
          effects: mist.effects.copyWith(
              highlight: const LyricHighlight.solid(Color(0xFFFFFFFF))),
        )));
    final s = session(tester);
    final last = s.layout!.wordLine(0, true).segments.last;
    expect(last.progress(s.positionFor(0)), 1);
    expect(s.paintRows.single.visual.opacity, 1);
    controller.setPosition(const Duration(seconds: 10));
    await tester.pump();
    expect(s.paintRows.single.visual.opacity, 1);

    // Text order can differ from playback order. A later header or
    // overlapping word can still end the line.
    for (final (header, wordEnd, timed) in [
      (2, 1, false),
      (6, 1, true),
      (2, 6, true),
    ]) {
      controller.load(
          '<p begin="0s" end="${header}s"><span begin="3s">A</span>'
          '<span begin="0s" end="${wordEnd}s">B</span></p>',
          parser: TtmlParser());
      controller.setPosition(const Duration(seconds: 5));
      await tester.pump();
      expect(s.paintRows.single.visual.opacity, 1);
      controller.setPosition(const Duration(seconds: 6));
      await tester.pump();
      expect(s.paintRows.isEmpty, timed);
    }
  });

  for (final reduced in [false, true]) {
    testWidgets('Mist ignores taps on silence with reduced motion $reduced',
        (tester) async {
      final controller = LyricController(
          document: LyricDocument(lines: [
        LyricLine(start: Duration.zero, text: 'A'),
        LyricLine(
            start: const Duration(seconds: 2), text: '', translation: 'B'),
        LyricLine(
            start: const Duration(seconds: 4), text: ' ', translation: ' '),
        LyricLine(start: const Duration(seconds: 6), text: ''),
      ]));
      addTearDown(controller.dispose);
      final taps = <int>[];
      Future<void> show(bool translate) => tester.pumpWidget(MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: host(controller,
              preset: mist.copyWith(
                  holdLastLine: false,
                  text: mist.text.copyWith(showTranslation: translate)),
              onLineTap: (details) => taps.add(details.index))));

      Future<void> seekAndTap(int seconds, int? expected) async {
        controller.setPosition(Duration(seconds: seconds));
        await tester.pump();
        taps.clear();
        await tester.tapAt(tester.getCenter(find.byType(LyricViewport)));
        expect(taps, [if (expected != null) expected]);
        expect(session(tester).displayLine != null, expected != null);
      }

      await show(true);
      await seekAndTap(1, 0);
      await seekAndTap(3, 1);
      await seekAndTap(8, null);
      await seekAndTap(5, null);
      await show(false);
      await seekAndTap(3, null);
      await seekAndTap(1, 0);
    });
  }

  testWidgets('Holding across blanks is local to the view and keeps word time',
      (tester) async {
    final controller = LyricController(
        document: LyricDocument(lines: [
      LyricLine(start: Duration.zero, text: 'First'),
      LyricLine(
          start: const Duration(seconds: 2),
          end: const Duration(seconds: 3),
          text: 'Last',
          words: const [
            LyricWord(
                text: 'Last',
                start: Duration(seconds: 2),
                end: Duration(seconds: 4))
          ]),
      LyricLine(start: const Duration(seconds: 3), text: ''),
      LyricLine(start: const Duration(seconds: 6), text: ' '),
    ]));
    addTearDown(controller.dispose);
    final semantics = tester.ensureSemantics();
    final preset = mist.copyWith(
      effects: mist.effects
          .copyWith(highlight: const LyricHighlight.solid(Color(0xFFFFFFFF))),
      motion: mist.motion.copyWith(wordEffects: const LyricWordEffects()),
    );
    await tester.pumpWidget(Column(children: [
      host(controller, preset: preset),
      host(controller, preset: preset.copyWith(holdLastLine: false)),
    ]));
    final held = session(tester);
    final normal = session(tester, at: 1);
    controller.setPosition(const Duration(seconds: 3));
    await tester.pump();
    expect(held.activeIndex, 1);
    expect(normal.activeIndex, 2);
    final paragraph = held.layout!;
    final word = paragraph.wordLine(1, true).segments.single;
    expect(word.progress(held.positionFor(1)), .5);
    controller.setPosition(const Duration(milliseconds: 3500));
    expect(
        tester
            .renderObject<RenderLyricViewport>(find.byType(LyricViewport).first)
            .debugNeedsPaint,
        isTrue);
    await tester.pump();
    expect(word.progress(held.positionFor(1)), .75);
    controller.setPosition(const Duration(seconds: 20));
    await tester.pump();
    expect(word.progress(held.positionFor(1)), 1);
    expect(held.layout, same(paragraph));
    expect(held.paintRows.single.visual.opacity, 1);
    expect(normal.activeIndex, 3);
    expect(controller.activeLineIndex, 3);
    expect(
        tester.semantics.find(find.byType(LyricViewport).first).label, 'Last');
    semantics.dispose();
    controller.setPosition(const Duration(seconds: 1));
    await tester.pump();
    expect(held.paintRows.single.index, 0);
  });

  testWidgets('Mist holds the last visible entry on seeks and song changes',
      (tester) async {
    final controller = LyricController()
      ..load('[00:00]First\n[00:02]Last\n[00:04]\n[00:07]')
      ..setPosition(const Duration(seconds: 12));
    addTearDown(controller.dispose);
    Future<void> show(LyricPreset preset) => tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: host(controller, preset: preset)));
    await show(mist);
    final s = session(tester);
    expect(s.paintRows.single.index, 1);
    await show(mist.copyWith(displayMode: LyricDisplayMode.scrollable));
    expect(s.activeIndex, controller.activeLineIndex);
    await show(mist);
    expect(s.paintRows.single.index, 1);
    controller.load('[00:00]New\n[00:01]Skipped\n[00:01]\n[00:03]');
    await tester.pump();
    expect(s.paintRows.single.index, 0);
    controller.loadDocument(LyricDocument(lines: [
      LyricLine(
          start: Duration.zero, end: const Duration(seconds: 2), text: 'Solo'),
      LyricLine(
          start: const Duration(seconds: 10),
          text: '',
          translation: 'Translation'),
    ]));
    controller.setPosition(const Duration(seconds: 9));
    await tester.pump();
    expect(s.hasCountdown, isFalse);
    expect(s.paintRows.single.index, 0);
    controller.setPosition(const Duration(seconds: 12));
    await tester.pump();
    expect(s.paintRows.single.index, 0);
    await show(mist.copyWith(text: mist.text.copyWith(showTranslation: true)));
    expect(s.paintRows.single.index, 1);
    controller.clear();
    await tester.pump();
    expect(s.isEmpty, isTrue);
  });

  testWidgets(
      'Translations are per view, including layout, words and semantics',
      (tester) async {
    final controller = LyricController()
      ..load('[00:00]A\n[00:02]B', translation: '[00:00]Hello\n[00:02]World');
    addTearDown(controller.dispose);
    final semantics = tester.ensureSemantics();
    final original = controller.document;
    final bilingual =
        mist.copyWith(text: mist.text.copyWith(showTranslation: true));
    expect(bilingual, isNot(mist));
    expect(
        bilingual.copyWith(
            text: bilingual.text.copyWith(showTranslation: false)),
        mist);
    expect(const LyricPreset().text.showTranslation, isTrue);
    for (final preset in [
      mist,
      bilingual,
      LyricPresets.appleMusic.copyWith(
          text: LyricPresets.appleMusic.text.copyWith(showTranslation: false)),
      mist
    ]) {
      await tester.pumpWidget(host(controller, preset: preset));
      final s = session(tester);
      final layout = s.layout!;
      final line = layout.metric(0);
      final label = tester.semantics.find(find.byType(LyricViewport)).label;
      expect(label, preset.text.showTranslation ? 'A\nHello' : 'A');
      expect(line.hasTranslation, preset.text.showTranslation);
      expect(layout.wordLine(0, true).translation != null,
          preset.text.showTranslation);
      if (preset.text.showTranslation) {
        expect(layout.getLineHeight(true, 0), greaterThan(line.activeHeight));
      } else {
        expect(line.activeTranslationHeight, 0);
        expect(line.translationHeight, 0);
      }
      expect(controller.document, same(original));
      expect(controller.activeLine!.translation, 'Hello');
    }
    semantics.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Timed masks stay level before and after the first word',
      (tester) async {
    final controller = LyricController()
      ..load('[1000,3000]Sunrise(1300,1200) over the bay(2500,1500)')
      ..setPosition(const Duration(milliseconds: 1200));
    addTearDown(controller.dispose);
    final preset = mist.copyWith(
        effects: mist.effects.copyWith(
            highlight: const LyricHighlight.solid(Color(0xFFFFFFFF))));
    await tester.pumpWidget(host(controller, preset: preset));
    final s = session(tester);
    final word = s.layout!.wordLine(0, true).segments.first;
    expect(s.paintRows.single.sigma, greaterThan(0));
    expect(s.paintRows.single.ripple, 0);
    expect(word.progress(s.positionFor(0)), 0);
    expect(s.characterFloatLift(0, 0), isNot(0));
    controller.setPosition(const Duration(milliseconds: 1500));
    await tester.pump();
    expect(word.progress(s.positionFor(0)), greaterThan(0));
    expect(s.paintRows.single.ripple, 0);
    await tester.pumpWidget(host(controller,
        preset: preset.copyWith(
            motion: preset.motion
                .copyWith(wordEffects: const LyricWordEffects()))));
    expect(s.highlightWidth, greaterThan(0));
    expect(s.paintRows.single.ripple, 0);
    await tester.pumpWidget(host(controller, preset: mist));
    expect(s.paintRows.single.ripple, greaterThan(0));
  });

  testWidgets('Wrapped paragraphs fit between reserved controls on resize',
      (tester) async {
    final controller = LyricController()
      ..load(lyrics)
      ..setPosition(const Duration(seconds: 3));
    addTearDown(controller.dispose);
    final inset = mist.copyWith(
        layout: mist.layout
            .copyWith(padding: const EdgeInsets.fromLTRB(18, 45, 18, 90)));
    for (final size in const [Size(360, 510), Size(220, 215), Size(670, 400)]) {
      await tester.pumpWidget(host(controller, preset: inset, size: size));
      final s = session(tester);
      final bounds = s.contentRect(1);
      expect(bounds.top, greaterThanOrEqualTo(44.99));
      expect(bounds.bottom, lessThanOrEqualTo(size.height - 89.99));
      expect(bounds.center.dy, closeTo((size.height - 45) / 2, .01));
      expect(bounds.width, greaterThan(0));
    }
  });

  testWidgets('Mist fits a pixel anchor before culling and hit testing',
      (tester) async {
    final controller = LyricController()..load('[00:00]Hi');
    addTearDown(controller.dispose);
    final preset = mist.copyWith(
        layout:
            mist.layout.copyWith(activeAnchor: const LyricAnchor.pixels(200)));
    int? tapped;
    for (final height in [320.0, 100.0]) {
      await tester.pumpWidget(host(controller,
          preset: preset,
          size: Size(320, height),
          onLineTap: (details) => tapped = details.index));
      final s = session(tester);
      expect(s.lineRect(0).bottom, lessThanOrEqualTo(height));
      expect(s.paintRows.single.index, 0);
      tapped = null;
      s.tapAt(s.lineRect(0).center);
      expect(tapped, 0);
    }
  });
}
