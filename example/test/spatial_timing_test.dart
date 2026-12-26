// @dart=3.8

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric/src/view/lyric_viewport.dart';
import 'package:flutter_lyric_example/demo_presets.dart';
import 'package:flutter_lyric_example/demo_songs.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final (song, firstMs) in const [
    (beWhatYouWannaBe, 126),
    (stay, 11438),
  ]) {
    testWidgets(
      '${song.title} times its first appearance and exit to the vocals',
      (tester) async {
        addTearDown(rootBundle.clear);
        final document = (await tester.runAsync(song.loadLyrics))!;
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

        final start = Duration(milliseconds: firstMs);
        Rect? preview;
        if (document.vocalStart != null) {
          controller.setPosition(start - const Duration(milliseconds: 1));
          await tester.pump();
          expect(session.hasCountdown, isTrue);
          final next = session.countdownNextIndex!;
          expect(document.lines[next].start, start);
          expect(session.visibleIndices, [next]);
          preview = session.cameraTextBounds(next);
          expect(viewport.overlaps(preview), isTrue);
        }
        final entering = await seek(start);
        expect(controller.activeLine!.start, start);
        expect(session.hasCountdown, isFalse);
        if (preview == null) {
          expect(entering.left, greaterThanOrEqualTo(viewport.right));
        } else {
          expect(entering, rectMoreOrLessEquals(preview, epsilon: 1));
        }
        final settled = await seek(start + const Duration(milliseconds: 500));
        expect(settled.intersect(viewport), settled);

        // The first song's final word continues past the line's stated end.
        final last = document.lines.last;
        final end = last.words!.fold<Duration>(
          last.end!,
          (latest, word) => word.end! > latest ? word.end! : latest,
        );
        final held = await seek(end);
        expect(held.intersect(viewport), held);
        final gone = await seek(end + const Duration(milliseconds: 800));
        expect(gone.right, lessThanOrEqualTo(viewport.left));
        expect(await seek(end), held);
        expect(await seek(start), entering);
      },
    );
  }
}
