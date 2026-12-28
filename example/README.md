# Lyric Studio

Preview `flutter_lyric` presets, adjust their parameters and copy the Dart code into your app.

The language menu at the top right offers **Follow system** (default),
**简体中文** and **English**. Studio uses the first supported system language
and falls back to English. It remembers manual choices on the device.
Choose **Follow system** to clear the override. Changing languages keeps
playback, the timing preview, drafts and undo history intact. Lyrics and
translations come from the song files and stay in their original languages.

## Preview and edit

- Studio opens with Apple Music selected. The gallery includes the seven
  built-in presets and four example styles (Editorial, Neon, Letter and Terminal).
  Filter by **Single line** or **Scrolling**, or choose **All** to see all 11.
  Filtering keeps the preview and your edits.
- Drag the seek bar or use the 10-second buttons in the preview. Comparisons
  share one set of playback controls. If loading fails, use **Retry**.
- Switch between **Original word timing** and **Plain LRC** without losing
  your place. The LRC preview keeps the vocal start but drops word timings
  and explicit line ends. Presets with simulated timing use the next line
  as the end and highlight the last line all at once.
- In the Motion inspector, try the 17 line transitions, tune word lift and
  float, or adjust the countdown dots. Optional breathing uses only the
  time left after reserving the full fade. Shorter gaps show no dots.
  Plain LRC needs a blank timestamp to mark an interlude.
- The inspector shows each control's effect and corresponding API field.
  Each style has its own draft, undo history and reset action. Dragging a
  slider counts as one edit. Drafts last only for the current session.
- On wide screens, Studio displays the gallery, preview and inspector side
  by side. Smaller screens use a bottom sheet for the inspector. Focus mode
  expands the preview. With at least 720 logical pixels of stage width,
  compare the original and edited styles side by side. Otherwise toggle
  between them.
- Studio scales lyrics and translations together when the preview exceeds
  520 × 360 logical pixels, up to 1.6×. Each preview uses its own available
  space. The inspector and exported code keep the original font sizes.
- Use **Copy config** on any inspector tab to export the current draft as
  Dart code. The preview shows how to pass the preset to `LyricView`.
  Your app supplies the background, player, lyrics and selection controls.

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
- [`demo_presets.dart`](lib/demo_presets.dart) and
  [`demo_line_transitions.dart`](lib/demo_line_transitions.dart) define the
  available styles and transitions. [`studio_state.dart`](lib/studio_state.dart)
  manages drafts. [`preset_export.dart`](lib/preset_export.dart) generates Dart code.
- [`show_lyric.dart`](lib/show_lyric.dart) displays the stage and selection
  overlays. [`lyric_sizing.dart`](lib/lyric_sizing.dart) scales the preview.
  [`playback_controls.dart`](lib/playback_controls.dart) handles playback controls.

## Run and test

From the `example` directory, run `flutter pub get`, then `flutter run -d macos`
or `flutter run -d chrome`. CI uses Flutter 3.44.9. Run `flutter test` for
presets, editing history, responsive layouts and interactions.

The macOS integration tests use the real audio backend. Playback tests play
through the current output device.

- `flutter test integration_test/playback_test.dart -d macos` checks playback,
  pause, seeking and a minute of continuous lyric effect changes.
- `flutter test integration_test/playback_start_test.dart -d macos` checks
  eight starts and resumes for backwards progress, including replay from zero.
- `flutter test integration_test/bundled_song_test.dart -d macos` checks the
  decoded duration and seeks between the first line and the end of the interlude.

To run the last test on the web, start ChromeDriver on port 4444.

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
