import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric/src/compat/painting.dart';
import 'package:flutter_lyric/src/rendering/lyric_word_layout.dart';
import 'package:flutter_lyric/src/rendering/lyric_word_painter.dart';
import 'apple_music_test_support.dart';
import 'test_support.dart' as support;

// Some mobile fonts report overlapping selection boxes even when the ink
// has a gap. Reproduce those metrics without requiring a device font.
class _TallFontPainter extends TextPainter {
  _TallFontPainter(TextPainter original)
      : super(
            text: original.text,
            textDirection: original.textDirection,
            textAlign: original.textAlign);

  @override
  List<ui.TextBox> getBoxesForSelection(TextSelection selection,
      {ui.BoxHeightStyle boxHeightStyle = ui.BoxHeightStyle.tight,
      ui.BoxWidthStyle boxWidthStyle = ui.BoxWidthStyle.tight}) {
    final boxes = super.getBoxesForSelection(selection,
        boxHeightStyle: boxHeightStyle, boxWidthStyle: boxWidthStyle);
    return [
      for (final box in boxes)
        ui.TextBox.fromLTRBD(
            box.left, box.top - 15, box.right, box.bottom + 4, box.direction)
    ];
  }
}

// Independent grouped-color reference. A neutral mask receives the complete
// base/highlight color field, then a separate layer resamples the float. This
// deliberately retains the expensive composition to check the fused path.
void reference(
    Canvas canvas,
    LyricWordLine line,
    LyricHighlight highlight,
    Color base,
    double uniformProgress,
    double activity,
    double Function(int) lift,
    {bool floating = true,
    Duration? position}) {
  final slices = floating
      ? line.characters
      : [
          for (var i = 0; i < line.segments.length; i++)
            LyricWordCharacter(
                i,
                line.segments[i].startOffset,
                line.segments[i].endOffset,
                line.segments[i].clips,
                line.segments[i])
        ];
  final bounds =
      (Offset.zero & line.text.size).inflate(line.text.preferredLineHeight);
  final cutouts = Path()..fillType = PathFillType.evenOdd;
  cutouts.addRect(bounds);
  for (final character in slices) {
    for (final clip in character.clips) {
      cutouts.addRect(clip);
    }
  }
  canvas.save();
  canvas.clipPath(cutouts, doAntiAlias: false);
  line.text.paint(canvas, Offset.zero);
  canvas.restore();
  for (final character in slices) {
    if (character.clips.isEmpty) continue;
    final segment = character.segment!;
    final progress =
        position == null ? uniformProgress : segment.progress(position);
    final path = Path();
    for (final clip in character.clips) {
      path.addRect(clip);
    }
    final slice = character.clips.reduce((a, b) => a.expandToInclude(b));
    final dy = lift(character.ordinal);
    if (floating) {
      canvas.saveLayer(
          slice.expandToInclude(slice.translate(0, -dy)).inflate(1),
          Paint()
            ..imageFilter = ui.ImageFilter.matrix(
                Matrix4.translationValues(0, -dy, 0).storage,
                filterQuality: FilterQuality.low));
    } else {
      canvas.save();
      canvas.translate(0, -dy);
    }
    canvas.clipPath(path, doAntiAlias: false);
    canvas.saveLayer(bounds, Paint());
    line.mask.paint(canvas, Offset.zero);
    canvas.saveLayer(bounds, Paint()..blendMode = BlendMode.srcIn);
    canvas.drawRect(
        bounds,
        Paint()
          ..isAntiAlias = false
          ..color = base);
    final gradient = highlight.gradient ??
        LinearGradient(colors: [highlight.color!, highlight.color!]);
    final shader = LinearGradient(
      colors: gradient.colors
          .map((c) => colorWithOpacity(c, colorOpacity(c) * activity))
          .toList(),
      stops: gradient.stops,
      begin: gradient.begin,
      end: gradient.end,
      tileMode: gradient.tileMode,
      transform: gradient.transform,
    ).createShader(Offset.zero & line.text.size,
        textDirection: line.style.direction);
    final paint = Paint()
      ..isAntiAlias = false
      ..shader = shader;
    if (progress >= 1) {
      canvas.drawRect(bounds, paint);
    } else if (progress > 0) {
      var remaining = progress *
          (segment.boxes.fold<double>(0, (v, b) => v + b.right - b.left) +
              highlight.tailFadeWidth);
      for (var i = 0; i < segment.boxes.length; i++) {
        final box = segment.boxes[i];
        final clip = segment.clips[i];
        final rtl = box.direction == TextDirection.rtl;
        if (highlight.tailFadeWidth == 0) {
          final width = box.right - box.left;
          final cutoff = remaining.clamp(0.0, width);
          if (cutoff > 0) {
            canvas.drawRect(
                Rect.fromLTRB(
                    rtl && cutoff < width ? box.right - cutoff : clip.left,
                    clip.top,
                    !rtl && cutoff < width ? box.left + cutoff : clip.right,
                    clip.bottom),
                paint);
          }
          remaining -= width;
          continue;
        }
        canvas.saveLayer(clip, Paint());
        canvas.clipRect(clip, doAntiAlias: false);
        canvas.drawRect(clip, paint);
        if (highlight.tailFadeWidth > 0) {
          final begin = remaining - highlight.tailFadeWidth;
          final fade = Rect.fromLTRB(
              rtl ? box.right - remaining : box.left + begin,
              clip.top,
              rtl ? box.right - begin : box.left + remaining,
              clip.bottom);
          canvas.drawRect(
              clip,
              Paint()
                ..isAntiAlias = false
                ..blendMode = BlendMode.dstIn
                ..shader = LinearGradient(
                  begin: rtl ? Alignment.centerRight : Alignment.centerLeft,
                  end: rtl ? Alignment.centerLeft : Alignment.centerRight,
                  colors: const [Color(0xFFFFFFFF), Color(0x00FFFFFF)],
                ).createShader(fade));
        }
        canvas.restore();
        remaining -= box.right - box.left;
      }
    }
    canvas.restore();
    canvas.restore();
    canvas.restore();
  }
}

Future<Uint8List> render(
    WidgetTester tester, void Function(Canvas) paint, double scale) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..scale(scale)
    ..translate(32.35, 36.65);
  paint(canvas);
  final picture = recorder.endRecording();
  final pixels = await tester.runAsync(() async {
    final image =
        await picture.toImage((400 * scale).ceil(), (300 * scale).ceil());
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    return data!.buffer.asUint8List();
  });
  picture.dispose();
  return pixels!;
}

void expectCoverage(Uint8List actual, Uint8List expected, String context,
    {bool resampledSolidFade = false}) {
  expect(actual.length, expected.length, reason: context);
  var differences = 0;
  var maximum = 0;
  for (var i = 0; i < actual.length; i++) {
    // rawRgba already premultiplies RGB by alpha. Weighting it again can
    // amplify rounding differences between the two compositing paths.
    final difference = (actual[i] - expected[i]).abs();
    if (difference > 2) differences++;
    if (difference > maximum) maximum = difference;
  }
  // The reference rounds the solid fade on a separate 8-bit layer before
  // resampling the floating glyph. Allow one extra step in one channel.
  if (resampledSolidFade && differences == 1 && maximum == 3) return;
  expect(differences, 0,
      reason: '$context: $differences channels differ, max=$maximum');
}

void main() {
  test('only one channel of a resampled solid fade may round by three', () {
    void check(List<int> deltas, {bool fade = true}) {
      expectCoverage(Uint8List.fromList(deltas), Uint8List(deltas.length),
          'synthetic RGBA',
          resampledSolidFade: fade);
    }

    check([2, 3, 1, 0]);
    final fails = throwsA(isA<TestFailure>());
    expect(() => check([0, 3, 0, 0], fade: false), fails);
    expect(() => check([0, 3, 3, 0]), fails);
    expect(() => check([0, 4, 0, 0]), fails);
  });

  test('overlapping font boxes keep one shared edge below the first descent',
      () {
    // Compress Ahem to make the natural selection boxes overlap, as they do
    // for fonts with a taller natural line height than the configured line height.
    final layout = appleLayout(
        LyricDocument.parse('[0,3000]yjg (0,1000)be(2000,1000)'),
        quiet.copyWith(
            text: quiet.text.copyWith(
                textStyle: const TextStyle(
                    fontFamily: 'Ahem', fontSize: 42, height: .95))),
        210);
    addTearDown(layout.dispose);
    final line = layout.wordLine(0, true);
    final upper = line.segments.first;
    final lower = line.segments.last;
    final edge = upper.clips.first.bottom;
    expect(edge, greaterThanOrEqualTo(upper.boxes.first.bottom));
    expect(edge, lower.clips.first.top);
    expect(edge, line.characters.first.clips.first.bottom);
    expect(edge, line.characters.last.clips.first.top);
  });

  testWidgets(
      'a lifted word keeps its descenders and leaves the next row intact',
      (tester) async {
    const white = Color(0xFFFFFFFF);
    // Ahem has square glyphs. Extend their ink slightly below the font box
    // to reproduce the overhang of a bold y, j or g on a tight baseline.
    const style = TextStyle(
        fontFamily: 'Ahem',
        fontSize: 42,
        height: 1.1,
        color: white,
        shadows: [Shadow(color: white, offset: Offset(0, 1))]);
    final controller = LyricController(
        initialPosition: const Duration(seconds: 1),
        document: LyricDocument(lines: [
          LyricLine(start: Duration.zero, text: 'yjg fi', words: const [
            LyricWord(
                text: 'yjg ', start: Duration.zero, end: Duration(seconds: 1)),
            LyricWord(
                text: 'fi',
                start: Duration(seconds: 2),
                end: Duration(seconds: 3)),
          ]),
        ]));
    addTearDown(controller.dispose);
    await tester.pumpWidget(support.host(controller,
        size: const Size(200, 240),
        preset: const LyricPreset(
          displayMode: LyricDisplayMode.activeLine,
          text: LyricTextConfig(activeTextStyle: style),
          layout: LyricLayoutConfig(textAlign: TextAlign.start),
          effects: LyricEffectsConfig(highlight: LyricHighlight.solid(white)),
          motion: LyricMotionConfig(wordEffects: LyricWordEffects(lift: 3)),
        )));
    final s = support.session(tester);
    final line = s.layout!.wordLine(0, true);
    final rows = line.text.computeLineMetrics();
    expect(rows, hasLength(2));
    expect(s.wordPopLift(0, line.segments.first), 3);
    expect(s.wordPopLift(0, line.segments.last), 0);
    final first = line.segments.first.clips.first;
    final second = line.segments.last.clips.first;
    expect(first.bottom, second.top);

    // Compare to two unrestricted paragraphs, independent of the clip math.
    TextPainter row(String text) {
      final painter = TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: TextDirection.ltr)
        ..layout();
      addTearDown(painter.dispose);
      return painter;
    }

    final top = row('yjg');
    final bottom = row('fi');
    final tall = _TallFontPainter(line.text)..layout(maxWidth: line.width);
    addTearDown(tall.dispose);
    final overlapping = LyricWordLine(
        line.source, line.style, line.width, line.nextLineStart,
        paragraph: tall);
    addTearDown(overlapping.dispose);
    expect(overlapping.segments.first.boxes.first.bottom,
        greaterThan(overlapping.segments.last.boxes.first.top));
    for (final scale in [1.0, 2.0, 2.75, 3.0]) {
      final expected = await render(tester, (c) {
        top.paint(c, const Offset(0, -3));
        bottom.paint(c, Offset(0, rows.last.baseline - rows.first.baseline));
      }, scale);
      for (final sample in [line, overlapping]) {
        final actual = await render(
            tester, (c) => LyricWordPainter(s).paint(c, sample, 0, 1), scale);
        expectCoverage(actual, expected,
            'scale=$scale, overlapping=${sample == overlapping}');
      }
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('splitting a lyric into timed words preserves its gradient',
      (tester) async {
    const text = 'you just go';
    const end = Duration(seconds: 1);
    const highlight = LyricHighlight.gradient(
        LinearGradient(colors: [Color(0xFF88FCFF), Color(0xFFE7C2FF)]),
        tailFadeWidth: 14);
    final controller = LyricController(initialPosition: end);
    addTearDown(controller.dispose);
    Future<Uint8List> frame(List<String> parts, bool floating) async {
      controller.loadDocument(LyricDocument(lines: [
        LyricLine(start: Duration.zero, text: text, words: [
          for (final part in parts)
            LyricWord(text: part, start: Duration.zero, end: end),
        ]),
      ]));
      controller.setPosition(end);
      await tester.pumpWidget(host(controller,
          preset: quiet.copyWith(
              effects: quiet.effects.copyWith(highlight: highlight),
              motion: quiet.motion.copyWith(
                  wordEffects: quiet.motion.wordEffects
                      .copyWith(lift: 3, floatAmplitude: floating ? 1 : 0)))));
      final s = session(tester);
      final line = s.layout!.wordLine(0, true);
      expect(line.segments, hasLength(parts.length));
      return render(tester, (c) => LyricWordPainter(s).paint(c, line, 0, 1), 2);
    }

    for (final floating in [false, true]) {
      final whole = await frame([text], floating);
      final split = await frame(['you ', 'just ', 'go'], floating);
      expectCoverage(split, whole, 'floating=$floating');
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final text in ['AAAA AAAA AAAA AAAA', 'אבגד אבגד אבגד אבגד']) {
    for (final gradient in [false, true]) {
      for (final floating in [false, true]) {
        for (final tail in [0.0, 17.3]) {
          testWidgets(
              'fused highlight: $text, gradient=$gradient, floating=$floating, tail=$tail',
              (tester) async {
            final controller = LyricController(
                document: LyricDocument(lines: [
              LyricLine(start: Duration.zero, text: text, words: [
                LyricWord(
                    text: text,
                    start: Duration.zero,
                    end: const Duration(seconds: 1)),
              ]),
            ]));
            addTearDown(controller.dispose);
            final highlight = gradient
                ? LyricHighlight.gradient(
                    const LinearGradient(
                        colors: [Color(0x3099DD22), Color(0xD03311EE)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        transform: GradientRotation(.3)),
                    tailFadeWidth: tail)
                : LyricHighlight.solid(const Color(0x9933DDEE),
                    tailFadeWidth: tail);
            for (final base in [
              const Color(0x00408020),
              const Color(0x70408020),
              const Color(0xFF408020)
            ]) {
              await tester.pumpWidget(host(controller,
                  preset: unscaled.copyWith(
                      text: unscaled.text.copyWith(
                          textStyle: TextStyle(
                              fontFamily: 'Ahem',
                              fontSize: 27.5,
                              height: 1.25,
                              color: base)),
                      effects: unscaled.effects.copyWith(highlight: highlight),
                      motion: unscaled.motion.copyWith(
                          wordEffects: unscaled.motion.wordEffects.copyWith(
                              lift: 2.5,
                              floatAmplitude: floating ? 2.7 : 0)))));
              await tester.pump(const Duration(milliseconds: 1370));
              final s = session(tester);
              final line = s.layout!.wordLine(0, true);
              expect(line.text.computeLineMetrics().length, greaterThan(1));
              if (text.startsWith('א')) {
                expect(
                    line.segments.single.boxes
                        .any((box) => box.direction == TextDirection.rtl),
                    isTrue);
              }
              for (final position in [0, 77, 351, 690, 1000]) {
                controller.setPosition(Duration(milliseconds: position));
                await tester.pump();
                for (final scale in [1.0, 2.75]) {
                  const activity = .65;
                  final actual = await render(
                      tester,
                      (c) => LyricWordPainter(s, baseColor: base)
                          .paint(c, line, 0, activity),
                      scale);
                  final expected = await render(
                      tester,
                      (c) => reference(
                          c,
                          line,
                          highlight,
                          base,
                          position / 1000,
                          activity,
                          (i) =>
                              s.wordPopLift(0, line.segments.single) +
                              s.characterFloatLift(0, i),
                          floating: floating),
                      scale);
                  expectCoverage(actual, expected,
                      'base=$base, position=$position, scale=$scale',
                      resampledSolidFade: !gradient &&
                          floating &&
                          tail > 0 &&
                          position > 0 &&
                          position < 1000);
                }
              }
            }
            await tester.pumpWidget(const SizedBox.shrink());
          });
        }
      }
    }
  }

  const lifted = LyricPreset(
    layout: LyricLayoutConfig(layoutMode: LyricLayoutMode.fixed),
    text: LyricTextConfig(
      textStyle: TextStyle(fontSize: 30, color: Color(0x80FFFFFF)),
      activeTextStyle: TextStyle(),
    ),
    effects: LyricEffectsConfig(
      highlight: LyricHighlight.solid(Color(0xFFFFBE98), tailFadeWidth: 16),
    ),
    motion: LyricMotionConfig(
      wordEffects: LyricWordEffects(
        lift: 5,
        liftDuration: Duration(milliseconds: 180),
        simulateTiming: true,
      ),
    ),
  );

  testWidgets(
      'simulated words share only adjacent masks with equal color and lift',
      (tester) async {
    final controller = LyricController(
        document: LyricDocument(lines: [
      LyricLine(
          text: 'ABCDEFGH',
          start: Duration.zero,
          end: const Duration(seconds: 2)),
    ]));
    addTearDown(controller.dispose);
    await tester.pumpWidget(support.host(controller, preset: lifted));
    final s = support.session(tester);
    final line = s.layout!.wordLine(0, true);
    expect(line.segments, hasLength(8));
    for (final time in [0, 750, 825, 2000]) {
      controller.setPosition(Duration(milliseconds: time));
      final canvas = LayerCountingCanvas();
      LyricWordPainter(s).paint(canvas, line, 0, 1);
      // At 750ms the fourth letter starts at rest. At 825ms its tail and
      // lift are independent of both the completed and untouched runs.
      expect(canvas.layers, const {0: 1, 750: 2, 825: 3, 2000: 1}[time]);
    }
    // If a syllable ends before the lift does, its solid color alone
    // cannot make it part of the preceding run.
    controller.setPosition(const Duration(milliseconds: 750));
    await tester.pumpWidget(support.host(controller,
        preset: lifted.copyWith(
            motion: lifted.motion.copyWith(
                wordEffects: const LyricWordEffects(
                    lift: 5,
                    simulateTiming: true,
                    liftDuration: Duration(milliseconds: 400))))));
    final canvas = LayerCountingCanvas();
    LyricWordPainter(s).paint(canvas, s.layout!.wordLine(0, true), 0, 1);
    expect(canvas.layers, 3);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('wrapped simulated words match per-segment composition',
      (tester) async {
    const base = Color(0x70408020);
    final preset = lifted.copyWith(
        text: lifted.text.copyWith(
            textStyle: const TextStyle(
                fontFamily: 'Ahem', fontSize: 27.5, color: base)));
    final controller = LyricController()
      ..load('[00:00]AAAA AAAA AAAA\n[00:02]Next');
    addTearDown(controller.dispose);
    await tester.pumpWidget(
        support.host(controller, preset: preset, size: const Size(224, 300)));
    final s = support.session(tester);
    final line = s.layout!.wordLine(0, true);
    expect(line.text.computeLineMetrics().length, greaterThan(1));
    for (final ms in [0, 651, 1050, 1975]) {
      final time = Duration(milliseconds: ms);
      controller.setPosition(time);
      for (final scale in [1.0, 2.75]) {
        final actual = await render(
            tester,
            (c) => LyricWordPainter(s, baseColor: base).paint(c, line, 0, .65),
            scale);
        final expected = await render(
            tester,
            (c) => reference(c, line, preset.effects.highlight, base, 0, .65,
                (i) => s.wordPopLift(0, line.segments[i]),
                floating: false, position: time),
            scale);
        expectCoverage(actual, expected, 'time=$ms, scale=$scale');
      }
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('solid float uses one offscreen surface per grapheme',
      (tester) async {
    const text = 'AAAA AAAA AAAA AAAA';
    final controller = LyricController(
        document: LyricDocument(lines: [
      LyricLine(start: Duration.zero, text: text, words: const [
        LyricWord(text: text, start: Duration.zero, end: Duration(seconds: 1)),
      ]),
    ]));
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller,
        preset: quiet.copyWith(
            effects: quiet.effects.copyWith(
                highlight: const LyricHighlight.solid(Color(0xFFFFFFFF),
                    tailFadeWidth: 16)),
            motion: quiet.motion.copyWith(
                wordEffects:
                    quiet.motion.wordEffects.copyWith(floatAmplitude: 1.4)))));
    final s = session(tester);
    final line = s.layout!.wordLine(0, true);
    for (final position in [0, 170, 750, 1000]) {
      controller.setPosition(Duration(milliseconds: position));
      final canvas = LayerCountingCanvas();
      LyricWordPainter(s).paint(canvas, line, 0, 1);
      expect(canvas.layers,
          line.characters.where((c) => c.clips.isNotEmpty).length);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
