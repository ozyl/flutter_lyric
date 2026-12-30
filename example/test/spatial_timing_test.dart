// @dart=3.8

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric/src/view/lyric_viewport.dart';
import 'package:flutter_lyric_example/demo_presets.dart';
import 'package:flutter_lyric_example/demo_songs.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'the first spatial cue continues its preview and the last flies out on time',
    (tester) async {
      addTearDown(rootBundle.clear);
      final document = (await tester.runAsync(beyondTheMirror.loadLyrics))!;
      final controller = LyricController(document: document);
      addTearDown(controller.dispose);
      final countdown = spatialPreset.countdown.copyWith(
        showDotsInActiveLine: true,
      );
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: LyricView(
            controller: controller,
            preset: spatialPreset.copyWith(countdown: countdown),
          ),
        ),
      );
      final view = find.byType(LyricViewport);
      final session = tester.renderObject<RenderLyricViewport>(view).session;
      final viewport = Offset.zero & session.size;
      Future<Rect> seek(Duration time) async {
        controller.setPosition(time - document.offset);
        await tester.pump();
        return session.cameraTextBounds(session.displayIndex);
      }

      final start = document.vocalStart!;
      expect(controller.activeLineIndex, isNull);
      expect(session.countdownNextIndex, 0);
      expect(session.visibleIndices, [0]);
      expect(session.activity(0), 0);
      expect(viewport.overlaps(session.cameraTextBounds(0)), isTrue);
      expect(view, isNot(paints..circle()));
      expect(session.countdownFrame, isNull);
      final layout = session.layout;

      void paintDots(Canvas canvas) =>
          session.countdownPainter!.paint(canvas, viewport);
      await seek(const Duration(milliseconds: 1));
      expect(paintDots, paintsExactlyCountTimes(#drawCircle, 3));

      // Sample the last gentle pulse and the stronger pulse before fading.
      final fade = start - const Duration(seconds: 3);
      final lit = countdown.color!;
      await seek(fade - const Duration(milliseconds: 2800));
      expect(paintDots, paints..circle(color: lit.withValues(alpha: .86)));
      await seek(fade - const Duration(milliseconds: 800));
      expect(paintDots, paints..circle(color: lit.withValues(alpha: .65)));
      await seek(fade);
      expect(paintDots, paints..circle(color: lit));
      expect(session.countdownFrame!.dotProgress, 0);
      await seek(fade + const Duration(seconds: 1));
      final x = session.countdownFrame!.rect.center.dx;
      final step = countdown.dotSize + countdown.dotSpacing;
      expect(
        paintDots,
        paints
          ..circle(x: x + step, color: lit.withValues(alpha: .2))
          ..circle(x: x, color: lit)
          ..circle(x: x - step, color: lit),
      );
      final preview = await seek(start - const Duration(milliseconds: 1));
      expect(session.countdownFrame!.dotProgress, greaterThan(.99));
      final entering = await seek(start);
      expect(controller.activeLine!.start, start);
      expect(session.hasCountdown, isFalse);
      expect(session.layout, same(layout));
      expect(entering, rectMoreOrLessEquals(preview, epsilon: 1));
      final settled = await seek(start + const Duration(milliseconds: 500));
      expect(settled.intersect(viewport), settled);

      final end = document.lines.last.words!.last.end!;
      final held = await seek(end);
      expect(held.intersect(viewport), held);
      final gone = await seek(end + const Duration(milliseconds: 800));
      expect(gone.right, lessThanOrEqualTo(viewport.left));
      expect(await seek(end), held);
      expect(await seek(start), entering);
      await seek(Duration.zero);
      expect(session.countdownFrame, isNull);
      expect(session.visibleIndices, [0]);
    },
  );
}
