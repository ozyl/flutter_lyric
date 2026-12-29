import 'package:flutter/material.dart';
import 'test_support.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric/src/rendering/lyric_painter.dart';
import 'package:flutter_test/flutter_test.dart';

LyricPainter _painter(WidgetTester tester) => session(tester).painter!;

void main() {
  final timedPreset = quietPreset.copyWith(
    layout: quietPreset.layout.copyWith(padding: EdgeInsets.zero),
    effects: quietPreset.effects.copyWith(
        highlight: const LyricHighlight.solid(Colors.white, tailFadeWidth: 0)),
  );

  for (final mode in LyricLayoutMode.values) {
    testWidgets('an open word beyond the header uses a later line in $mode',
        (tester) async {
      final controller = LyricController()
        ..load(
            '<tt><body><p begin="0s" end="2s">'
            '<span begin="0s" end="3s">A</span><span begin="3s">B</span>'
            '</p><p begin="9s">C</p></body></tt>',
            parser: LyricParser.withTtml())
        ..setPosition(const Duration(seconds: 6));
      addTearDown(controller.dispose);
      await tester.pumpWidget(host(controller,
          preset: timedPreset.copyWith(
            layout: timedPreset.layout.copyWith(layoutMode: mode),
            countdown: const LyricCountdown(),
          )));
      final view = session(tester);
      final layout = view.layout!;
      expect(view.hasCountdown, isFalse);
      expect(controller.activeLine!.end, const Duration(seconds: 2));
      expect(controller.activeLine!.words!.last.end, isNull);
      for (final seconds in [6, 3, 5]) {
        final position = Duration(seconds: seconds);
        controller.setPosition(position);
        await tester.pump();
        final progress = (seconds - 3) / 6;
        if (mode == LyricLayoutMode.dualStyle) {
          final words = layout.metric(0).words!;
          expect(
              view.highlightWidth,
              closeTo(
                  words.first.highlightWidth +
                      words.last.highlightWidth * progress,
                  .01));
        }
        expect(layout.wordLine(0, true).segments.last.progress(position),
            closeTo(progress, .001));
      }
    });
  }

  testWidgets('simultaneous words use independent highlight boundaries',
      (tester) async {
    final controller = LyricController()
      ..load(
          '<p begin="0s" end="4s"><span begin="0s">A</span>'
          '<span begin="0s" end="1s">B</span></p>',
          parser: TtmlParser());
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: timedPreset));
    final layout = session(tester).layout!;
    expect(layout.usesWordPainter(0), isTrue);
    final segments = layout.wordLine(0, true).segments;
    expect(segments.first.progress(const Duration(seconds: 1)), .25);
    expect(segments.last.progress(const Duration(seconds: 1)), 1);
  });

  testWidgets('TTML timing targets the marked occurrence of repeated text',
      (tester) async {
    final controller = LyricController()
      ..load(
          '<tt><body>'
          '<p begin="0s" end="2s">A <span begin="1s" end="2s">A</span></p>'
          '<p begin="3s" end="5s">A <span>A <span begin="1s" dur="1s">'
          'A</span></span></p></body></tt>',
          parser: LyricParser.withTtml());
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: timedPreset));
    final layout = session(tester).layout!;
    for (var i = 0; i < 2; i++) {
      final metric = layout.metric(i);
      final text = metric.line.text;
      final offset = text.lastIndexOf('A');
      final segment = layout.wordLine(i, true).segments.single;
      expect(segment.startOffset, offset);
      expect(segment.endOffset, text.length);
      expect(segment.start, Duration(seconds: 1 + i * 3));
      final word = metric.words!.single;
      expect(
          word.highlightGapWidth, closeTo(offset * word.highlightWidth, .01));
      expect(word.gapWidth, closeTo(offset * word.width, .01));
    }
  });

  testWidgets('a space inside a timed span stops at the soft wrap',
      (tester) async {
    final controller = LyricController()
      ..load(
          '<p begin="0s" end="2s"><span begin="0s" end="1s">A </span>'
          '<span begin="1s" end="2s">B</span></p>',
          parser: TtmlParser());
    addTearDown(controller.dispose);
    await tester.pumpWidget(
        host(controller, preset: timedPreset, size: const Size(46, 240)));
    final view = session(tester);
    final line = view.layout!.metric(0);
    expect(line.activeMetrics, hasLength(2));
    expect(line.metrics, hasLength(1));
    expect(line.line.words!.first.text, 'A ');
    controller.setPosition(const Duration(seconds: 1));
    expect(view.highlightWidth, closeTo(line.activeMetrics.first.width, .01));
    expect(view.highlightWidthFor(0, false),
        closeTo(line.metrics.single.width - line.words!.last.width, .01));
    controller.setPosition(const Duration(seconds: 2));
    expect(
        view.highlightWidth,
        closeTo(line.activeMetrics.fold<double>(0, (n, row) => n + row.width),
            .01));
  });

  testWidgets('reusing TTML words with edited lyrics falls back to text search',
      (tester) async {
    final original = TtmlParser()
        .parse('<p begin="0s">prefix <span begin="0s" end="1s">A</span></p>')
        .lines
        .single;
    final controller = LyricController(
        document: LyricDocument(lines: [
      LyricLine(start: original.start, text: 'A', words: original.words)
    ]));
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: timedPreset));
    final layout = session(tester).layout!;
    expect(layout.wordLine(0, true).segments.single.startOffset, 0);
    expect(layout.metric(0).words!.single.highlightWidth, greaterThan(0));
  });

  for (final width in [200.0, 46.0]) {
    testWidgets('TTML spaces advance only within a visible row at width $width',
        (tester) async {
      final controller = LyricController()
        ..load(
            '<p begin="0s" end="2s">'
            '<span begin="0s" end="1s">A</span> '
            '<span begin="1s" end="2s">B</span></p>',
            parser: TtmlParser());
      addTearDown(controller.dispose);
      await tester.pumpWidget(
          host(controller, preset: timedPreset, size: Size(width, 240)));
      final view = session(tester);
      final line = view.layout!.metric(0);
      expect(line.line.text, 'A B');
      expect(line.line.words!.map((word) => word.text), ['A', 'B']);
      // At 46 px only the larger active paragraph wraps at the space.
      expect(line.activeMetrics, hasLength(width == 46 ? 2 : 1));
      expect(line.metrics, hasLength(1));
      final full =
          line.activeMetrics.fold<double>(0, (w, row) => w + row.width);
      final last = line.words!.last;
      controller.setPosition(const Duration(milliseconds: 1500));
      expect(view.highlightWidth, closeTo(full - last.highlightWidth / 2, .01));
      expect(view.highlightWidthFor(0, false),
          closeTo(line.metrics.single.width - last.width / 2, .01));
      controller.setPosition(const Duration(seconds: 2));
      expect(view.highlightWidth, closeTo(full, .01));
      controller.setPosition(const Duration(milliseconds: 500));
      expect(view.highlightWidth,
          closeTo(line.words!.first.highlightWidth / 2, .01));
    });
  }

  testWidgets('TTML begin-only spans use the next word or line boundary',
      (tester) async {
    final controller = LyricController()
      ..load(
          '<tt><body>'
          '<p begin="0s" end="2s"><span begin="0s">A</span>'
          '<span begin="1s">B</span></p>'
          '<p begin="3s"><span begin="3s">C</span></p>'
          '<p begin="5s">D</p></body></tt>',
          parser: TtmlParser());
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: timedPreset));
    final view = session(tester);
    final first = view.layout!.metric(0).words!;
    controller.setPosition(const Duration(milliseconds: 100));
    expect(view.highlightWidth, closeTo(first.first.highlightWidth * .1, .01));
    controller.setPosition(const Duration(milliseconds: 1500));
    expect(
        view.highlightWidth,
        closeTo(
            first.first.highlightWidth + first.last.highlightWidth / 2, .01));
    controller.setPosition(const Duration(seconds: 4));
    await tester.pump();
    expect(view.highlightWidth,
        closeTo(view.layout!.metric(1).words!.single.highlightWidth / 2, .01));
  });

  testWidgets('instant final words clear the highlight tail on their start',
      (tester) async {
    final controller = LyricController();
    addTearDown(controller.dispose);
    for (final explicitEnd in [false, true]) {
      if (explicitEnd) {
        controller.load(
            '<p begin="1s"><span begin="1s" end="2s">A</span>'
            '<span begin="2s" end="2s">B</span></p>',
            parser: TtmlParser());
      } else {
        controller.load('[00:01]A<00:02>B');
      }
      controller.setPosition(const Duration(milliseconds: 1999));
      await tester.pumpWidget(host(controller, preset: LyricPresets.aurora));
      await tester.pumpAndSettle();
      final view = session(tester);
      final line = view.layout!.metric(0);
      final full = line.activeMetrics.single.width +
          view.preset.effects.highlight.tailFadeWidth;
      expect(view.highlightWidth, lessThan(line.activeMetrics.single.width));
      controller.setPosition(const Duration(seconds: 2));
      expect(view.highlightWidth, closeTo(full, .01));
      controller.setPosition(const Duration(seconds: 10));
      expect(view.highlightWidth, closeTo(full, .01));
    }
  });

  for (final wrapped in [false, true]) {
    for (final fadeWidth in [0.0, 24.0, 200.0]) {
      testWidgets(
          'tail clears continuously at word end (fade: $fadeWidth, wrapped: $wrapped)',
          (tester) async {
        final lastText = wrapped ? 'BBBB\nB' : 'B';
        final controller = LyricController()
          ..loadDocument(LyricDocument(lines: [
            LyricLine(
              text: 'AAAA$lastText',
              start: Duration.zero,
              words: [
                LyricWord(
                  text: 'AAAA',
                  start: Duration.zero,
                  end: const Duration(milliseconds: 500),
                ),
                LyricWord(
                  text: lastText,
                  start: const Duration(seconds: 1),
                  end: const Duration(seconds: 2),
                ),
              ],
            ),
          ]));
        addTearDown(controller.dispose);
        await tester.pumpWidget(MaterialApp(
          home: LyricView(
            controller: controller,
            preset: LyricPresets.aurora.copyWith(
              text: LyricPresets.aurora.text.copyWith(
                  activeTextStyle: const TextStyle(
                      fontFamily: 'Ahem', fontSize: 16, color: Colors.white)),
              effects: LyricPresets.aurora.effects.copyWith(
                  highlight: LyricHighlight.solid(Colors.white,
                      tailFadeWidth: fadeWidth)),
              motion: LyricPresets.aurora.motion
                  .copyWith(scrollAnimation: const LyricScrollAnimation.none()),
            ),
          ),
        ));
        await tester.pumpAndSettle();

        final line = _painter(tester).layout.metrics.single;
        expect(line.activeMetrics.length, wrapped ? 2 : 1);
        final firstWidth = line.words!.first.highlightWidth;
        final textWidth = firstWidth + line.words!.last.highlightWidth;
        Future<double> widthAt(int milliseconds) async {
          controller.setPosition(Duration(milliseconds: milliseconds));
          await tester.pump();
          return _painter(tester).activeHighlightWidth;
        }

        expect(_painter(tester).activeHighlightWidth, 0);
        expect(await widthAt(250), closeTo(firstWidth / 2, 0.001));
        // The gap before the last word must not start clearing the tail.
        expect(await widthAt(750), closeTo(firstWidth, 0.001));
        expect(await widthAt(1000), closeTo(firstWidth, 0.001));
        final middle = await widthAt(1500);
        final beforeEnd = await widthAt(1998);
        final nearEnd = await widthAt(1999);
        final atEnd = await widthAt(2000);
        expect(atEnd, closeTo(textWidth + fadeWidth, 0.001));
        expect(nearEnd, greaterThan(middle));
        // Finishing the word must advance by one ordinary progress step,
        // rather than snapping the remaining fade width to fully highlighted.
        expect(atEnd - nearEnd, closeTo(nearEnd - beforeEnd, 0.001));
        expect(await widthAt(2500), closeTo(atEnd, 0.001));

        // Seeking and pausing use exactly the same progress-derived width.
        expect(await widthAt(1500), closeTo(middle, 0.001));
        await tester.pump(const Duration(milliseconds: 500));
        expect(_painter(tester).activeHighlightWidth, closeTo(middle, 0.001));
        expect(await widthAt(250), closeTo(firstWidth / 2, 0.001));
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }

  testWidgets(
      'highlight follows progress immediately and stays put between updates',
      (tester) async {
    final controller = LyricController()
      ..load('[0,1000]aaaa(0,1000)\n[1000,1000]bbbbbbbb(1000,1000)');
    addTearDown(controller.dispose);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: LyricView(
          controller: controller,
          preset: LyricPresets.aurora.copyWith(
            effects: LyricPresets.aurora.effects
                .copyWith(highlight: const LyricHighlight.solid(Colors.white)),
            motion: LyricPresets.aurora.motion
                .copyWith(scrollAnimation: const LyricScrollAnimation.none()),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    LyricPainter painter() => session(tester).painter!;

    final firstWordWidth =
        painter().layout.metrics[0].words!.single.highlightWidth;
    final secondWordWidth =
        painter().layout.metrics[1].words!.single.highlightWidth;
    expect(firstWordWidth, greaterThan(0));
    expect(secondWordWidth, greaterThan(0));

    controller.setPosition(const Duration(milliseconds: 250));
    await tester.pump();
    expect(
        painter().activeHighlightWidth, closeTo(firstWordWidth * 0.25, 0.001));

    // No new player position means no internal animation or extrapolation.
    await tester.pump(const Duration(milliseconds: 500));
    expect(
        painter().activeHighlightWidth, closeTo(firstWordWidth * 0.25, 0.001));

    controller.setPosition(const Duration(milliseconds: 750));
    await tester.pump();
    expect(
        painter().activeHighlightWidth, closeTo(firstWordWidth * 0.75, 0.001));

    // A seek across a line boundary must use the new line's word timings.
    controller.setPosition(const Duration(milliseconds: 1250));
    await tester.pump();
    expect(painter().playIndex, 1);
    expect(
        painter().activeHighlightWidth, closeTo(secondWordWidth * 0.25, 0.001));

    controller.setPosition(const Duration(milliseconds: 100));
    await tester.pump();
    expect(painter().playIndex, 0);
    expect(
        painter().activeHighlightWidth, closeTo(firstWordWidth * 0.1, 0.001));

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
