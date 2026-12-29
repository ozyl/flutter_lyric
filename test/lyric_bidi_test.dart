import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric/src/rendering/lyric_word_layout.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_support.dart';

// Ahem has no fi ligature. Simulate a shaper that exposes the first glyph
// only when its complete UTF-16 range is selected.
class _LigaturePainter extends TextPainter {
  _LigaturePainter()
      : super(
            textDirection: TextDirection.ltr,
            text: const TextSpan(
                style: TextStyle(fontFamily: 'Ahem', fontSize: 20),
                children: [
                  TextSpan(text: 'fi', style: TextStyle(fontSize: 13)),
                  TextSpan(text: 'א12')
                ]));

  @override
  List<ui.TextBox> getBoxesForSelection(TextSelection selection,
      {ui.BoxHeightStyle boxHeightStyle = ui.BoxHeightStyle.tight,
      ui.BoxWidthStyle boxWidthStyle = ui.BoxWidthStyle.tight}) {
    if (selection.start == 1 || selection.end == 1) return const [];
    return super.getBoxesForSelection(selection,
        boxHeightStyle: boxHeightStyle, boxWidthStyle: boxWidthStyle);
  }
}

Future<Uint8List> _pixels(WidgetTester tester) async {
  final view = session(tester);
  final recorder = ui.PictureRecorder();
  view.painter!.paint(Canvas(recorder), view.size);
  final picture = recorder.endRecording();
  final pixels = await tester.runAsync(() async {
    final image = await picture.toImage(
        view.size.width.toInt(), view.size.height.toInt());
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    return data!.buffer.asUint8List();
  });
  picture.dispose();
  return pixels!;
}

void main() {
  const duration = Duration(seconds: 1);
  LyricWordLine timedLine(String word, TextDirection direction,
          {TextPainter? paragraph}) =>
      LyricWordLine(
          LyricLine(start: Duration.zero, text: word, words: [
            LyricWord(text: word, start: Duration.zero, end: duration)
          ]),
          ResolvedWordStyle(
              text: const TextStyle(fontFamily: 'Ahem', fontSize: 20),
              translation: const TextStyle(),
              direction: direction,
              textAlign: TextAlign.center,
              textScale: 1,
              locale: null,
              effects: const LyricWordEffects(),
              translationSpacing: 0),
          200,
          duration,
          paragraph: paragraph);

  test('mixed word retains a ligature and different shaped advances', () {
    final paragraph = _LigaturePainter()..layout(maxWidth: 200);
    addTearDown(paragraph.dispose);
    final line = timedLine('fiא12', TextDirection.ltr, paragraph: paragraph);
    addTearDown(line.dispose);
    ui.TextBox box(int start, int end) => paragraph
        .getBoxesForSelection(
            TextSelection(baseOffset: start, extentOffset: end))
        .single;
    expect(line.segments.single.boxes, [box(0, 2), box(2, 3), box(3, 5)]);
  });

  for (final direction in TextDirection.values) {
    test('all four-character letter and digit orders in $direction', () {
      const alphabet = ['A', 'א', '1'];
      var samples = [''];
      for (var length = 0; length < 4; length++) {
        samples = [
          for (final prefix in samples)
            for (final letter in alphabet) prefix + letter
        ];
      }
      for (final word in samples) {
        final line = timedLine(word, direction);
        try {
          final widths = List.generate(
              word.length,
              (i) => line.text
                  .getBoxesForSelection(
                      TextSelection(baseOffset: i, extentOffset: i + 1))
                  .single
                  .toRect()
                  .width);
          final total = widths.reduce((a, b) => a + b);
          expect(line.segments.single.highlightWidth, closeTo(total, .01),
              reason: word);
          var width = 0.0;
          for (var i = 0; i < widths.length; i++) {
            width += widths[i];
            final elapsed = duration * (width / total);
            expect(
                line.characters
                    .map((c) => c.highlightProgress(elapsed, 0) > .5),
                List.generate(word.length, (j) => j <= i),
                reason: '$word after character $i');
          }
        } finally {
          line.dispose();
        }
      }
    });
  }

  const wrappedWord = 'אב12גדEFהו';
  for (final mode in LyricLayoutMode.values) {
    for (final direction in TextDirection.values) {
      for (final word in ['אב12גד', 'אבABגד', 'AאBב', 'Aא12', wrappedWord]) {
        testWidgets(
            'mixed word $word highlights in source order in $direction ($mode)',
            (tester) async {
          final wrapped = word == wrappedWord;
          final size = Size(wrapped ? 100 : 200, 100);
          const style = TextStyle(
              fontFamily: 'Ahem', fontSize: 20, color: Color(0xFF000000));
          final preset = quietPreset.copyWith(
            layout: quietPreset.layout.copyWith(
              layoutMode: mode,
              textAlign: wrapped ? TextAlign.center : TextAlign.left,
              contentAlignment: direction == TextDirection.rtl
                  ? LyricContentAlignment.end
                  : LyricContentAlignment.start,
              activeAnchor: const LyricAnchor.pixels(50),
              padding: EdgeInsets.zero,
            ),
            text: quietPreset.text.copyWith(
              textStyle: style,
              activeTextStyle: style,
            ),
            effects: quietPreset.effects.copyWith(
                highlight: const LyricHighlight.solid(Color(0xFFFFFFFF))),
          );
          final controller = LyricController()
            ..load(wrapped
                ? '[0,7000]X(0,1000)$word(1000,6000)'
                : '[0,6000]$word(0,6000)');
          addTearDown(controller.dispose);
          await tester.pumpWidget(host(controller,
              preset: preset, direction: direction, size: size));
          final view = session(tester);
          final line = view.layout!.wordLine(0, true);
          if (wrapped) {
            expect(line.text.computeLineMetrics().length, greaterThan(1));
          }
          final offset = wrapped ? 1 : 0;
          final boxes = List.generate(
              word.length,
              (i) => line.text
                  .getBoxesForSelection(TextSelection(
                      baseOffset: offset + i, extentOffset: offset + i + 1))
                  .single
                  .toRect()
                  .shift(Offset(0, view.lineTop(0))));
          // Use the engine's shaped advances rather than assuming that the
          // Hebrew fallback font has the same width as Ahem.
          double width(int count) =>
              boxes.take(count).fold<double>(0, (sum, box) => sum + box.width);
          for (final count in [1, 3, if (wrapped) 7, word.length, 2]) {
            final position = line.segments.last.start +
                Duration(
                    microseconds:
                        (6000000 * width(count) / width(word.length)).round());
            controller.setPosition(position);
            await tester.pump();
            final pixels = await _pixels(tester);
            bool lit(Rect box) {
              for (var y = box.top.ceil(); y < box.bottom.floor(); y++) {
                for (var x = box.left.ceil(); x < box.right.floor(); x++) {
                  if (pixels[4 * (y * size.width.toInt() + x)] > 128) {
                    return true;
                  }
                }
              }
              return false;
            }

            final expected = List.generate(word.length, (i) => i < count);
            expect(boxes.map(lit), expected, reason: 'after $count characters');
            expect(
                line.characters
                    .skip(offset)
                    .map((c) => c.highlightProgress(position, 0) > .5),
                expected,
                reason: 'float after $count characters');
          }
        });
      }
    }
  }
}
