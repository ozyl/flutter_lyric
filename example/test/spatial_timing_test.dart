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
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: LyricView(controller: controller, preset: spatialPreset),
        ),
      );
      final session = tester
          .renderObject<RenderLyricViewport>(find.byType(LyricViewport))
          .session;
      final viewport = Offset.zero & session.size;
      Future<Rect> seek(Duration time) async {
        controller.setPosition(time - document.offset);
        await tester.pump();
        return session.cameraTextBounds(session.activeIndex);
      }

      final start = document.vocalStart!;
      controller.setPosition(start - const Duration(milliseconds: 1));
      await tester.pump();
      expect(session.hasCountdown, isTrue);
      final next = session.countdownNextIndex!;
      expect(document.lines[next].start, start);
      expect(session.visibleIndices, [next]);
      final preview = session.cameraTextBounds(next);
      expect(viewport.overlaps(preview), isTrue);
      final entering = await seek(start);
      expect(controller.activeLine!.start, start);
      expect(session.hasCountdown, isFalse);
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
    },
  );
}
