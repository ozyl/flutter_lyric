# Lyric Studio

Preview `flutter_lyric` presets, adjust their parameters and copy the Dart code into your app.

The language menu at the top right offers **Follow system** (default),
**简体中文** and **English**. Studio uses the first supported system language
and falls back to English. It remembers manual choices on the device.
Choose **Follow system** to clear the override. Changing languages keeps
playback, the timing preview, drafts and undo history intact. Lyrics and
translations come from the song files and stay in their original languages.

## Preview and edit

- Studio opens with Apple Music selected. The gallery includes three built-in
  presets and 17 example styles. Filter by **Immersive**, **3D**, **Single line**
  or **Scrolling**, or choose **All** to see all 20. Filtering keeps your edits.
- Try **Spatial**, **Prism** or **Afterglow** for a playback-driven camera.
  Choose **Immersive** to expand the player and toggle the light trails.
  **Mist** uses the same player with a violet or jade backdrop. Pause or
  seek to see the lyric motion follow playback. Mist fades out at the end of
  the track in single-line mode. In scrolling mode the list stays visible
  and you can still browse it with interaction enabled.
- Try **Reel** in single-line and scrolling modes. On wide landscape screens,
  **Curved 3D**, **Vanishing Point** and **Silk Fan** let you drag the divider
  and swap the artwork and lyric sides. **Vinyl** curves the rows around a
  record that rotates with the track.
- Drag the seek bar or use the 10-second buttons in the preview. Comparisons
  share one set of playback controls. If loading fails, use **Retry**.
- Switch between **Original word timing** and **Plain LRC** without losing
  your place. The LRC preview keeps the vocal start but drops word timings
  and explicit line ends. Simulated timing runs until the next timestamp.
  If a trailing blank comes after the spatial camera starts its exit,
  the highlight finishes when the exit begins. With no later timestamp,
  the last line lights up all at once.
- In the Motion inspector, try the 18 line transitions or tune word lift and
  float. Single-line camera presets show spatial line settings in place of
  the transition picker.
- During a long intro without credits or an interlude, Studio previews the
  next lyric until it starts to highlight. Lists add three dots once playback
  starts. Seeking before the first play keeps the preview free of dots.
  For single-line presets, turn on **Show dots in single-line mode** in
  **Motion** to add them above the preview. Dots pulse gently while waiting,
  then more strongly before fading from right to left. Set **Stronger pulse
  duration** to zero to stop all pulsing. Gaps shorter than the fade duration
  skip the countdown. Plain LRC needs a blank timestamp to mark an interlude.
- The inspector shows each control's effect and corresponding API field.
  Each style has its own draft, undo history and reset action. Dragging a
  slider counts as one edit, even if you switch tabs or resize the window
  during the drag. Drafts last only for the current session.
- On wide screens, Studio displays the gallery, preview and inspector side
  by side. Smaller screens use a bottom sheet for the inspector. Focus mode
  expands the preview. With at least 720 logical pixels of stage width,
  compare the original and edited styles side by side. Otherwise toggle
  between them.
- Studio scales lyrics and translations together when the preview exceeds
  520 × 360 logical pixels, up to 1.6×. Each preview uses its own available
  space. Single-line Mist scales between 0.5× and 2× to fit the stage.
  The inspector and exported code keep the original font sizes.
- Use **Copy config** on any inspector tab to export the current draft as
  Dart code. The preview shows how to pass the preset to `LyricView`.
  For Aurora, Apple Music and Cinema, Studio exports the `LyricPresets`
  reference and applies edits with `copyWith`. Each of the other 17 styles
  exports a standalone `LyricPreset` constructor, using `const` where possible.
  You can paste it into your app without importing Studio. Your app supplies
  the background, player, lyrics and selection controls. To include the
  spinning record, reuse [VinylStage](lib/vinyl_record.dart).

Press Space to toggle playback, Cmd/Ctrl+Z to undo, Shift+Cmd/Ctrl+Z to redo
and Escape to leave focus mode.

## Demo track

Studio includes one track, *Beyond the Mirror*, with 40 lines of word-timed
English lyrics and Chinese translations. The first word starts at 00:10.615.
The original timing also marks an interlude from 01:10.310 to 01:24.580.

*Beyond the Mirror* was generated with Google Gemini. The example plays the
original mix. The English lyrics were aligned to a locally isolated vocal track
and paired with the supplied Chinese translation. The repository's MIT license
covers the software. Check the rights to the audio, lyrics and translation
separately before reusing them.

## Structure

- [`main.dart`](lib/main.dart) manages playback, loading, retry and seeking.
  [`just_audio_progress_source.dart`](lib/just_audio_progress_source.dart)
  connects the player clock to the lyrics.
- [`demo_songs.dart`](lib/demo_songs.dart) defines the track. Its MP3, QRC,
  translated LRC and metadata share the `assets/beyond_the_mirror` prefix.
  `loadBundledLyrics` reads `.qrc`, `.trans.lrc` and `.meta.json`.
  The metadata field `startTs` supplies `LyricDocument.vocalStart` in
  milliseconds (10615 here). Set it to `null` to use normal gap detection.
- [`studio.dart`](lib/studio.dart) manages the layout and comparisons.
  [`studio_localizations.dart`](lib/studio_localizations.dart) handles language
  preferences. [`studio_preview.dart`](lib/studio_preview.dart) builds the
  synchronized LRC preview.
- [`example_presets.dart`](lib/example_presets.dart) contains Moss, Cascade,
  Pulse, Drift and Mist. Copy the file into your app to reuse those five
  styles without the gallery or player.
- [`demo_presets.dart`](lib/demo_presets.dart) and
  [`demo_line_transitions.dart`](lib/demo_line_transitions.dart) define the
  available styles and transitions. [`studio_state.dart`](lib/studio_state.dart)
  manages drafts. [`preset_export.dart`](lib/preset_export.dart) generates Dart code.
- [`show_lyric.dart`](lib/show_lyric.dart) displays the stage and selection
  overlays. [`lyric_sizing.dart`](lib/lyric_sizing.dart) scales the preview.
  [`playback_controls.dart`](lib/playback_controls.dart) handles playback controls.
- [`spatial_player.dart`](lib/spatial_player.dart) hosts the immersive view.
  [`mist_backdrop.dart`](lib/mist_backdrop.dart) and
  [`spatial_backdrops.dart`](lib/spatial_backdrops.dart) paint the backgrounds.

## Run and test

Use Flutter 3.44.9 to match CI. The dependencies in the current
[`pubspec.lock`](pubspec.lock) require Flutter 3.44 or later and Dart 3.12
or later. The `flutter_lyric` library itself supports Flutter 3.10 and Dart 3.0.

From the `example` directory, run `flutter pub get`, then `flutter run -d macos`
or `flutter run -d chrome`. Run `flutter test` for
presets, editing history, responsive layouts and interactions.

The macOS integration tests use the real audio backend. Playback tests play
through the current output device.

- `flutter test integration_test/playback_test.dart -d macos` checks playback,
  pause, seeking and a minute of continuous lyric effect changes.
- `flutter test integration_test/playback_start_test.dart -d macos` checks
  eight starts and resumes for backwards progress, including replay from zero.
- `flutter test integration_test/spatial_test.dart -d macos` checks camera
  lines, immersive playback, pause, completion, replay and editing.
- `flutter test integration_test/bundled_song_test.dart -d macos` checks the
  decoded duration and seeks between the first line and the end of the interlude.

Use `flutter run --profile -t benchmark/spatial.dart` on a target device to
measure frame times for timed and untimed paragraphs.

To run the bundled song test on the web, start ChromeDriver on port 4444.

```sh
flutter drive --driver=test_driver/integration_test.dart \
  --target=integration_test/bundled_song_test.dart -d web-server \
  --browser-name=chrome --headless \
  --web-browser-flag=--autoplay-policy=no-user-gesture-required
```

## Deployment and audio

GitHub Pages uses the same Flutter 3.44.9 SDK as CI and passes the source commit
as `--web-define=BUILD_ID=<commit>`. Both `flutter_bootstrap.js` and `main.dart.js`
include this ID in their URLs, so an updated page cannot reuse scripts cached
from an earlier deployment. Local web builds can use `--web-define=BUILD_ID=local`.
The bootstrap ignores an unresolved ID. After upgrading from a deployment
without versioned URLs, force-refresh the page once (Cmd+Shift+R on macOS).

The macOS example uses `just_audio_media_kit` with the audio-only libmpv bundle.
This avoids the AVPlayer `currentTime` call that blocked the main thread after
an audio output device disconnected. The `just_audio` API and lyric progress
adapter stay the same. Android, iOS and web retain their default backends.
The adapter holds the last displayed position when native clock corrections
fall behind the predicted time. Lyrics and playback controls resume following
the player as soon as it catches up. Explicit seeks and replays reset that
position. The adapter releases its subscriptions when controllers detach.

Runtime audio errors and failed pause requests appear in the player's retry
state. Restart the app after changing native audio dependencies.
