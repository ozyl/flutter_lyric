// @dart=3.8

import 'package:flutter/material.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric_example/demo_songs.dart';
import 'package:flutter_lyric_example/playback_controls.dart';
import 'package:flutter_lyric_example/player_track.dart';
import 'package:flutter_lyric_example/show_lyric.dart';
import 'package:flutter_lyric_example/studio.dart';
import 'package:flutter_lyric_example/studio_state.dart';
import 'package:flutter_lyric_example/studio_theme.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final size in const [Size(320, 568), Size(1440, 900)]) {
    testWidgets('every preset keeps one usable player at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final state = StudioState();
      final controller = LyricController()
        ..load('[00:00.00]First line\n[00:50.00]Second line')
        ..setPosition(const Duration(seconds: 30));
      addTearDown(state.dispose);
      addTearDown(controller.dispose);
      var playing = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: studioTheme(),
          home: LyricStudio(
            controller: controller,
            state: state,
            song: beWhatYouWannaBe,
            playback: StatefulBuilder(
              builder: (_, update) => PlaybackControls(
                position: controller.position,
                duration: const Duration(minutes: 2),
                playing: playing,
                onPlay: () => update(() => playing = !playing),
                onSeek: (value) => update(() => controller.setPosition(value)),
                onSongSelected: (_) {},
              ),
            ),
          ),
        ),
      );

      final controls = find.byType(PlaybackControls);
      final selector = find.byKey(const ValueKey('song-selector'));
      final slider = find.byKey(const ValueKey('playback-slider'));
      for (final demo in state.catalog) {
        state.select(demo);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(controls, findsOneWidget, reason: demo.id);
        expect(
          find.descendant(of: find.byType(ShowLyric), matching: controls),
          findsOneWidget,
          reason: demo.id,
        );
        final track =
            SliderTheme.of(tester.element(slider)).trackShape! as PlayerTrack;
        expect(track.style, demo.player.track, reason: demo.id);
        expect(track.gradient, demo.preset.highlight.gradient, reason: demo.id);
        expect(
          find.text(beWhatYouWannaBe.title),
          findsOneWidget,
          reason: demo.id,
        );
        final cover = find.byKey(const ValueKey('preview-cover'));
        if (cover.evaluate().isNotEmpty) {
          expect(
            tester.getRect(cover).bottom,
            lessThanOrEqualTo(tester.getRect(controls).top),
          );
          expect(
            tester.getCenter(cover).dx,
            closeTo(tester.getCenter(controls).dx, .1),
          );
          if (demo.id == 'curved-3d') {
            final divider = find.byKey(const ValueKey('preview-divider'));
            await tester.drag(divider, const Offset(-260, 0));
            await tester.pump();
            expect(
              tester.getCenter(controls).dx,
              closeTo(tester.getCenter(cover).dx, .1),
            );
            expect(
              tester.getRect(controls).right,
              lessThan(tester.getRect(divider).left),
            );
          }
        } else if (!demo.preset.hasCamera) {
          expect(
            tester.getRect(find.byType(LyricView)).bottom,
            lessThanOrEqualTo(tester.getRect(controls).top),
            reason: demo.id,
          );
        }
        expect(selector.hitTestable(), findsOneWidget, reason: demo.id);
        expect(slider.hitTestable(), findsOneWidget, reason: demo.id);
        final wasPlaying = playing;
        await tester.tap(find.byTooltip(playing ? 'Pause' : 'Play'));
        await tester.pump();
        expect(playing, !wasPlaying, reason: demo.id);
        expect(tester.takeException(), isNull, reason: demo.id);
      }

      await tester.tap(find.byTooltip('Compare with original'));
      await tester.pump();
      expect(find.byType(ShowLyric), findsNWidgets(size.width < 720 ? 1 : 2));
      expect(controls, findsOneWidget);
      expect(selector.hitTestable(), findsOneWidget);
      await tester.tap(find.byTooltip('Forward 10 seconds'));
      await tester.pump();
      expect(controller.position, const Duration(seconds: 40));
      await tester.tap(find.byTooltip('Back 10 seconds'));
      await tester.pump();
      expect(controller.position, const Duration(seconds: 30));
      await tester.drag(slider, Offset(tester.getSize(slider).width * .3, 0));
      await tester.pump();
      expect(controller.position, greaterThan(const Duration(seconds: 60)));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
