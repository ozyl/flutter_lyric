import 'package:flutter/widgets.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric/src/rendering/lyric_layout.dart';
import 'package:flutter_lyric/src/rendering/resolved_preset.dart';
import 'package:flutter_test/flutter_test.dart';
import 'test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('fractional offsets keep following the last line after a resize',
      (tester) async {
    final controller = LyricController()
      ..load('[00:00]A\n[00:01]B\n[00:02]C\n[00:03]D')
      ..setPosition(const Duration(seconds: 3));
    addTearDown(controller.dispose);
    const anchor = LyricAnchor.fraction(.38);
    final preset = quietPreset.copyWith(
        layout: quietPreset.layout.copyWith(
      activeAnchor: anchor,
      selectionAnchor: anchor,
    ));
    // Adding the resize delta to 50.2 can land just beyond the new max of -79.
    for (final height in [160.0, 500.0]) {
      await tester.pumpWidget(
          host(controller, preset: preset, size: Size(400, height)));
      final state = session(tester);
      expect(state.scrollY, state.scrollController.position.maxScrollExtent);
      expect(state.following, isTrue);
    }
  });

  for (final activeSize in [10.0, 24.0]) {
    test('indexed layout equals linear geometry, active size $activeSize', () {
      final preset = quietPreset.copyWith(
          text: quietPreset.text.copyWith(
        activeTextStyle: TextStyle(fontFamily: 'Ahem', fontSize: activeSize),
        activeTranslationTextStyle: TextStyle(fontSize: activeSize + 2),
      ));
      final layout = LyricLayout.compute(
          LyricDocument(
              lines: List.generate(
                  24,
                  (i) => LyricLine(
                      start: Duration(seconds: i),
                      text: i.isEven
                          ? 'Short'
                          : 'A long lyric that wraps onto multiple rows',
                      translation:
                          i % 3 == 0 ? 'Translation\nSecond row' : null))),
          ResolvedPreset(preset),
          const Size(160, 240));
      addTearDown(layout.dispose);
      // Both active sizes must still use the normal row positions after resize.
      final contentHeight = layout.contentHeight(11);
      expect(layout.restyle(ResolvedPreset(preset), const Size(160, 180)),
          same(layout));
      expect(layout.contentHeight(11), contentHeight);
      for (final active in [-1, 0, 11, 23, 24]) {
        var top = 0.0;
        final bottoms = <double>[];
        for (var i = 0; i < layout.metrics.length; i++) {
          final metric = layout.metrics[i];
          final main = i == active ? metric.activeHeight : metric.height;
          final translation = i == active
              ? metric.activeTranslationHeight
              : metric.translationHeight;
          final height = main +
              (translation == 0
                  ? 0
                  : translation + preset.layout.translationSpacing);
          expect(layout.lineTop(i, active), closeTo(top, .00001));
          expect(layout.getLineHeight(i == active, i), height);
          for (final target in LyricAnchorTarget.values) {
            final anchor = translation == 0 ||
                    target == LyricAnchorTarget.mainText
                ? main / 2
                : target == LyricAnchorTarget.translationText
                    ? main + preset.layout.translationSpacing + translation / 2
                    : height / 2;
            expect(
                layout.lineOffsetY(
                    i, active, LyricAnchor.pixels(120, target: target)),
                closeTo(top + anchor - 120, .00001));
          }
          bottoms.add(top + height);
          top += height + preset.layout.lineSpacing;
        }
        expect(layout.contentHeight(active),
            closeTo(top - preset.layout.lineSpacing, .00001));
        for (final extension in [0.0, preset.layout.lineSpacing / 2]) {
          for (final offset in [
            -100.0,
            ...bottoms.expand((b) =>
                [b + extension - .01, b + extension, b + extension + .01]),
            top + 100
          ]) {
            final expected = bottoms.indexWhere((b) => b + extension >= offset);
            expect(
                layout.lineAtOffset(offset, active, bottomExtension: extension),
                expected < 0 ? bottoms.length : expected);
          }
        }
      }
    });
  }
  test('spacing-only updates reuse paragraphs and rebuild prefixes', () {
    final layout = LyricLayout.compute(
        lines(), ResolvedPreset(quietPreset), const Size(200, 200));
    addTearDown(layout.dispose);
    final top = layout.lineTop(20, 0);
    final changed = layout.restyle(
        ResolvedPreset(quietPreset.copyWith(
            layout: quietPreset.layout.copyWith(lineSpacing: 30))),
        layout.viewSize);
    expect(changed.metrics, same(layout.metrics));
    expect(changed.lineTop(20, 0), closeTo(top + 200, .0001));
    final empty = LyricLayout.compute(LyricDocument(lines: []),
        ResolvedPreset(quietPreset), const Size(200, 200));
    expect(empty.contentHeight(-1), 0);
    expect(empty.lineAtOffset(100, -1), 0);
    empty.dispose();
  });
}
