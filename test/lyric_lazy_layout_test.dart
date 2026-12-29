import 'package:flutter/widgets.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric/src/rendering/lyric_layout.dart';
import 'package:flutter_lyric/src/rendering/resolved_preset.dart';
import 'package:flutter_test/flutter_test.dart';
import 'test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('offscreen lines defer active, translation, mask and word paragraphs',
      () {
    final layout = LyricLayout.compute(
        lines(), ResolvedPreset(quietPreset), const Size(160, 240));
    expect(layout.metrics.every((m) => m.debugPainterCount == 2), isTrue);
    final height = layout.contentHeight(-1);
    final last = layout.metrics.last;
    expect(
        layout.contentHeight(29),
        height +
            last.activeHeight -
            last.height +
            last.activeTranslationHeight -
            last.translationHeight);
    expect(last.debugPainterCount, 4);
    expect(
        layout.metrics.take(29).every((m) => m.debugPainterCount == 2), isTrue);
    final words = last.words;
    final mask = last.activeMaskPainter;
    expect(last.words, same(words));
    expect(last.activeMaskPainter, same(mask));
    expect(last.debugPainterCount, 5);
    layout.dispose();
    expect(layout.metrics.first.debugPainterCount, 2);
    expect(layout.metrics.first.debugWordMetricsComputed, isFalse);
  });
  test('lazy paragraph and word widths match independent layout', () {
    for (final fontSize in [10.0, 24.0]) {
      const text = 'word word\nA long wrapped word';
      final preset = quietPreset.copyWith(
        layout: quietPreset.layout.copyWith(
          padding: EdgeInsets.zero,
          textAlign: TextAlign.right,
        ),
        text: quietPreset.text.copyWith(
            activeTextStyle: TextStyle(fontFamily: 'Ahem', fontSize: fontSize)),
      );
      final resolved = ResolvedPreset(preset);
      final layout = LyricLayout.compute(
          LyricDocument(lines: [
            LyricLine(start: Duration.zero, text: text, words: [
              for (final token in [
                'word',
                'word',
                'missing',
                'A long wrapped word'
              ])
                LyricWord(text: token, start: Duration.zero)
            ])
          ]),
          resolved,
          const Size(120, 240));
      addTearDown(layout.dispose);
      final normal = TextPainter(
          text: TextSpan(text: text, style: resolved.textStyle),
          textDirection: TextDirection.ltr,
          textAlign: preset.layout.textAlign)
        ..layout(maxWidth: 120);
      final active = TextPainter(
          text: TextSpan(text: text, style: resolved.activeTextStyle),
          textDirection: TextDirection.ltr,
          textAlign: preset.layout.textAlign)
        ..layout(maxWidth: 120);
      addTearDown(() {
        normal.dispose();
        active.dispose();
      });
      final metric = layout.metrics.single;
      expect(metric.height, normal.height);
      expect(metric.width, normal.width);
      expect(metric.activeHeight, active.height);
      expect(metric.activeWidth, active.width);
      var offset = 0;
      for (final word in metric.words!) {
        final start = text.indexOf(word.word.text, offset);
        if (start < 0) {
          expect(word.width, 0);
          expect(word.highlightWidth, 0);
          continue;
        }
        offset = start + word.word.text.length;
        final selection =
            TextSelection(baseOffset: start, extentOffset: offset);
        double width(TextPainter painter) {
          if (start == text.indexOf('\n') + 1) {
            // The final token fills the entire second paragraph. Its visible
            // rows exclude spaces that selection boxes retain at soft wraps.
            return painter
                .computeLineMetrics()
                .skipWhile((row) => !row.hardBreak)
                .skip(1)
                .fold<double>(0, (sum, row) => sum + row.width);
          }
          return painter
              .getBoxesForSelection(selection)
              .fold(0.0, (sum, box) => sum + box.right - box.left);
        }

        expect(word.width, width(normal));
        expect(word.highlightWidth, width(active));
      }
      expect(metric.textMaskPainter.size, normal.size);
      expect(metric.activeMaskPainter.size, active.size);
    }
  });
  testWidgets(
      'color-only updates reuse metrics; typography and alignment invalidate',
      (tester) async {
    final controller = LyricController(document: lines(count: 100));
    addTearDown(controller.dispose);
    var preset = quietPreset.copyWith(
        effects: quietPreset.effects.copyWith(
            highlight: const LyricHighlight.solid(Color(0xFFFFFFFF))));
    Future<void> show() async {
      await tester.pumpWidget(host(controller, preset: preset));
      await tester.pumpAndSettle();
    }

    await show();
    final initial = session(tester).layout!.metrics;
    final words = initial.first.words;
    final mask = initial.first.activeMaskPainter;
    preset = preset.copyWith(
        text: preset.text.copyWith(
            activeTextStyle: preset.text.activeTextStyle
                .copyWith(color: const Color(0xFF00FF00))));
    await show();
    expect(session(tester).layout!.metrics, same(initial));
    expect(initial.first.words, same(words));
    expect(initial.first.activeMaskPainter, same(mask));
    expect(initial[50].debugPainterCount, 2);
    // A paint-only difference must not hide a layout difference in a later style.
    preset = preset.copyWith(
        text: preset.text.copyWith(
      textStyle: preset.text.textStyle.copyWith(color: const Color(0xFFFF0000)),
      activeTranslationTextStyle: const TextStyle(fontSize: 40),
    ));
    await show();
    expect(session(tester).layout!.metrics, isNot(same(initial)));
    final translated = session(tester).layout!.metrics;
    preset = preset.copyWith(
        layout: preset.layout.copyWith(textAlign: TextAlign.end));
    await show();
    expect(session(tester).layout!.metrics, isNot(same(translated)));
    controller.setPosition(const Duration(milliseconds: 99500));
    await tester.pumpAndSettle();
    expect(session(tester).layout!.metrics[50].debugPainterCount, 2);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  for (final active in [false, true]) {
    testWidgets(
        '${active ? 'active' : 'normal'} opacity updates keep highlighted lines paintable',
        (tester) async {
      final controller = LyricController(
          document: lines(count: 100),
          initialPosition: const Duration(milliseconds: 2500));
      addTearDown(controller.dispose);
      var preset = quietPreset.copyWith(
          effects: quietPreset.effects.copyWith(
              highlight: const LyricHighlight.solid(Color(0xFF00FF00))));
      await tester.pumpWidget(host(controller, preset: preset));
      await tester.pumpAndSettle();
      final state = session(tester);
      final metrics = state.layout!.metrics;
      final mask = metrics[2].activeMaskPainter;
      final maskSize = mask.size;
      final words = metrics[2].words;
      final scrollY = state.scrollY;

      for (final alpha in [0.35, 0.0, 1.0, 0.65]) {
        final style =
            active ? preset.text.activeTextStyle : preset.text.textStyle;
        final changed =
            style.copyWith(color: withAlphaValue(style.color!, alpha));
        preset = active
            ? preset.copyWith(
                text: preset.text.copyWith(activeTextStyle: changed))
            : preset.copyWith(text: preset.text.copyWith(textStyle: changed));
        await tester.pumpWidget(host(controller, preset: preset));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(state.layout!.metrics, same(metrics));
        expect(metrics[2].activeMaskPainter, same(mask));
        expect(mask.size, maskSize);
        expect(metrics[2].words, same(words));
        expect(state.scrollY, scrollY);
        expect(metrics[50].debugPainterCount, 2);
      }

      // Paint both the following line and a line whose highlight was deferred.
      for (final milliseconds in [3500, 50500]) {
        controller.setPosition(Duration(milliseconds: milliseconds));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(state.activeIndex, milliseconds ~/ 1000);
        expect(state.layout!.metrics, same(metrics));
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
