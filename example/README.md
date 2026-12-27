# Lyric Studio

Preview `flutter_lyric` presets, adjust their parameters and copy the Dart code into your app.

The language menu at the top right offers **Follow system** (default),
**简体中文** and **English**. Studio uses the first supported system language
and falls back to English. It remembers manual choices on the device.
Choose **Follow system** to clear the override. Changing languages keeps
playback, the timing preview, drafts and undo history intact. Lyrics and
translations come from the song files and stay in their original languages.

- **Two bundled songs:** Be What You Wanna Be and STAY (Explicit), both with
  word-timed lyrics and Chinese translations. Click the track information in
  the player to switch songs. Each selection starts at zero and keeps the
  current playing/paused state, timing preview and preset drafts. Loading
  temporarily disables song selection and playback; retry reloads the selected
  song if its audio or lyrics fail to load.
- STAY loads QQ Music's vocal-start hint from its bundled `.meta.json`, at
  00:11.438. All presets enable Canvas countdown dots by default. The Motion
  inspector has three controls: dot count, total fade duration and optional
  breathing duration. Breathing uses only time left over after the full fade;
  shorter gaps show no dots. A vocal-start hint lets credits between zero and
  vocals supply that time without changing their text or timestamps.
  Dots exclusively own playback focus while visible; the previous line becomes
  inactive. They share lyric scrolling and row motion, leaving no space when
  hidden. The LRC preview retains the same hint. For interludes, plain LRC
  needs a blank timestamp to mark silence. Timed words can supply their own ends.
- The gallery opens on **All** (全部) with Apple Music selected and Prism
  second. Eight of the **20 presets** come from `LyricPresets`. Studio defines
  the [other 12](lib/demo_presets.dart) using public APIs.
  **Copy config** exports their lyric settings as
  `LyricPresets.moss.copyWith(...)`. The backgrounds and playback controls
  stay in Studio.
- Filters use each preset's original effects. **Immersive** (沉浸) includes
  Prism, Spatial, Mist and Afterglow. Reel appears in both **3D** and
  **Single line** (单句), while Vinyl appears in **3D** and **Scrolling** (滚动).
  Filtering changes only the list. Your preview and drafts stay intact.
  Tap a card to switch presets.
- The player sits inside the preview. Each preset sets the cover treatment,
  typography, play button and seek bar. Reel uses a dial, Pulse has a
  decorative wave and Aurora carries the lyric gradient into the controls.
  Click the song title to switch tracks, drag the seek bar or use the
  10-second buttons. Both sides of a comparison share one set of controls.
- Choose **Vinyl** (黑胶) to see lyrics follow the right edge of a record.
  Two thirds of its diameter stay visible on the left, even in landscape.
  The current cover turns once per 24 seconds of playback. Pause to stop it
  or seek to change its angle. Reduce Motion keeps the record still.
  To reuse it, copy [vinyl_record.dart](lib/vinyl_record.dart) and use
  `VinylStage(controller: lyricController, preset: lyricPreset, coverAsset: coverAsset)`
  with the exported settings. Omit the cover for a plain label.
- Choose **Mist** (雾光) for large, centered lyrics over drifting clouds.
  Each lyric blurs away before the next comes into focus. Wrapped rows tilt
  slightly and straighten as they appear. Characters keep floating as the
  track plays. Adjust **Motion → Float amplitude** (动效 → 逐字悬浮) or
  set it to zero to turn off the wave. In **Immersive** (沉浸播放), tap the palette to
  switch from violet to jade and see a beam of light follow the playhead.
  **Text → Show translation** (文字 → 显示译文) controls the translation in
  each preset. Mist hides it by default. **Copy config** includes the text
  colors and translation preference. Your app supplies the clouds and beam.
  With Reduce Motion enabled, lyrics switch immediately, the clouds stay
  still and the beam disappears.
- In single-line mode, **Layout → Hold last line** (布局 → 保留末句)
  keeps the final lyric visible through the outro. Mist enables it by
  default. Studio fades the lyric when the player reports completion.
- For single-line camera motion, choose **Spatial** (空间), **Afterglow** (暮海)
  or **Prism** (棱镜). Spatial tints a star field with the current cover.
  Afterglow sets serif lyrics over a sunset at sea and starts with lines off.
  Prism pairs bold lyrics with refracted light and shows lines without glowing dots.
- In the preview, lines extend behind the header and controls to the card edges.
  The lyrics stay between them. Select **Immersive** (沉浸播放) and press
  Play to let lyrics and lines travel behind the controls to the screen edges.
  The active lyric settles between the header and transport. Use the bottom
  controls to pause or seek. Return with the top-left down arrow, Esc or system Back.
- In Spatial, switching songs blends the sky into the new cover's colors.
  With Reduce Motion on, the colors change immediately. Tracks without
  artwork keep the blue star field.
- When enabled, lines stay hidden until playback starts, then extend in both directions.
  Switching between preview and immersive playback preserves the animation.
  Pausing holds the lyrics, lines and lights in place. By default, the first lyric
  enters from the right and the last one leaves to the left after the final
  word. Lines keep moving during the instrumental outro and retract when
  the audio finishes. In Spatial, the stars then drift. Reduce Motion skips
  the camera and star movement.
- Tap the sparkles at the top right to toggle the lines while keeping the
  camera motion. This updates **Motion → Spatial lines** (动效 → 空间线条)
  in the draft. In **Motion**, choose a line color or match the active lyric,
  adjust thickness (50–200%) and opacity, and toggle the glowing dots.
  Hiding the lines preserves these settings. **Copy config** includes them. Keep
  **Layout → Active line only** selected for camera motion.
- **Reel** (滚筒) starts in **Active line only** mode. Each lyric rolls with
  its wrapped lines and translation, then rests flat. In **Motion → Single-line
  roll → Cylinder curvature** (动效 → 滚筒切句 → 滚筒曲率), raise the default
  100% for stronger vertical compression or set 0% to turn off the roll.
  Adjust **Enter duration** and **Exit duration** (both 440 ms) to change
  the speed. **Layout → Line spacing** sets the gap during the transition.
  The roll is unavailable with None, Mist, camera motion or Reduce Motion.
- Switch Reel to **Layout → Multiline list** to drag the lyrics around a
  horizontal cylinder. At 100% curvature its diameter matches the view height.
  Higher values shrink the cylinder. Text and gaps narrow together at both ends.
- On any scrolling preset, open **Motion** → **3D transform** (动效 → 3D 变换).
  Combine **Cylinder curvature** (0–200%), **X-axis tilt** (±75°), **Y-axis tilt** (±60°),
  **In-plane rotation Z** (±30°), **Horizontal offset** (±80 logical pixels)
  and **Edge scale** (50–100%).
  **Y-axis tilt** rotates the entire view, including the current line,
  translations and countdown, by the same angle. The other four settings
  reach their slider values half a view height from the anchor.
  Reduced motion skips the transform.
- Compare **Vanishing Point** (消失点) and **Silk Fan** (折扇).
  Vanishing Point tilts the whole list around the Y axis and staggers the
  start-aligned rows. Silk Fan rotates end-aligned rows around Z and shifts
  them sideways as they drift away from the active line.
- Try **Curved 3D** and set **In-plane rotation Z** to 0° to turn off
  per-line rotation. Set **Y-axis tilt** to 35° to bring the left
  side closer or −35° to bring the right side closer. Tap a value to reset
  just that slider. **Flatten** (归零) resets curvature, all three angles and the
  horizontal offset to zero and the scale to 100%. The Curved 3D preview
  keeps its layout so you can compare both versions at the same width.
- With 3D enabled on scrolling presets other than Vinyl, a wide preview shows the
  song's artwork above the playback controls on the left and lyrics on the right.
  Tap the arrows to swap sides or drag them to resize. Studio remembers the side
  for each preset during the session. Swapping sides reverses Y and Z rotation
  and horizontal offset in the split preview. Curvature, X rotation, scale, drafts
  and exported code stay unchanged.
  Songs without artwork keep the controls below the lyrics. The cover
  for [STAY (Explicit)](https://music.apple.com/us/album/stay-single/1574378620)
  is bundled with the song for offline previews.
- Apple Music shares the stage and inspector with every other preset. There is
  no separate demo route or laboratory group.
- The stage's timing selector switches between the original word timestamps and
  a plain LRC preview for every preset. The preview shares the player clock and
  leaves the original document intact. LRC uses the next line as its end; the
  final line highlights as a whole when no end is known.
- The inspector describes **18 line transitions**. In scrolling mode, **Mist**
  uses a gentle fade and blur to keep neighboring lyrics readable.
  When a camera handles single-line transitions,
  the inspector hides the transition picker. Focus dissolve
  preserves neighboring rows in lists and fully fades outgoing single entries.
- Complete presets use distinct combinations: Moss rises, Aurora sweeps in arcs,
  Editorial slides like a page, Neon zooms into focus, Letter sways, and Terminal
  advances in short steps. Apple Music retains its original motion.
- Each preset has an independent session draft, undo/redo history and reset.
  Dragging a slider is one undo step. Drafts are in memory, not saved to disk.
- Typography, layout/anchors, highlighting/motion and interaction are editable.
  Edits update the stage immediately. Row delays, wave motion, word lift, float
  period/stagger and clear-while-browsing are all in the shared motion inspector.
  Changing a scroll curve preserves its duration behavior.
- Studio enlarges lyrics and translations together when the lyric area exceeds
  520 × 360 logical pixels, up to 1.6×. In single-line mode, Mist scales the
  text up or down to fit about six Chinese characters per row on a phone.
  Each preview uses its own available space. The inspector and exported
  code keep the original font sizes.
- Each control explains its visible effect. Tap its code icon for the matching
  `LyricPreset` API field. Layout distinguishes rewrapping with active/inactive
  font sizes from keeping wraps measured at the active text style. The latter
  uses the active font size for all rows, inheriting the ordinary font size when
  no active font size is set.
- **Copy config** is available on every inspector tab.
  It copies the selected style's current draft as public `LyricPresets` /
  `LyricLineTransitions` code, including gallery-only styles and edits. The code
  preview is selectable and shows where to pass `lyricPreset` to `LyricView`.
  Loading lyrics, syncing the controller with audio, seeking in `onLineTap`,
  backgrounds and the example selection toolbar belong to the integrating app.
  Drafts disappear when the app closes, so copy configurations you want to keep.
- Wide desktops use a gallery, stage and inspector. Tablets use the gallery and
  stage with a bottom-sheet inspector. Phones use a horizontal gallery and a
  draggable inspector that resizes the live stage above it; short landscape
  windows scroll to retain usable controls.
- Original comparison shares one playback controller. It appears side by side
  when the stage has at least 720 logical pixels, otherwise as a full-stage A/B
  toggle. Focus mode expands the stage. The anchor guide visualizes positioning.
- Space toggles playback; Cmd/Ctrl+Z undoes; Shift+Cmd/Ctrl+Z redoes; Escape exits
  focus mode. Lyrics support seeking and returning to playback follow.

## Structure

- `main.dart`: audio lifecycle, loading/retry, seeking and application theme.
- `studio_localizations.dart`: supported locales, language preference and bilingual labels.
- `demo_songs.dart`: song metadata and bundled lyric loaders; add songs here.
  `loadBundledLyrics` reads `<prefix>.qrc`, `<prefix>.trans.lrc` and
  `<prefix>.meta.json`, passing the saved `startTs` to `LyricDocument.vocalStart`.
  The metadata uses the downloader's format: `{"startTs": 11438}` (milliseconds),
  or `{"startTs": null}` when the provider has no hint. To add another downloaded
  song, bundle these three files and its audio under a common prefix, then add
  a `DemoSong` entry and loader to the catalog.
- `studio.dart`: adaptive shell, original comparison, focus and inspector sheet.
- `demo_presets.dart`: gallery metadata and complete `LyricPreset` configurations.
- `demo_line_transitions.dart`: names/descriptions for reusable library transitions.
- `studio_state.dart`: independent drafts and bounded undo/redo histories.
- `preset_gallery.dart`: one gallery with desktop cards and a mobile strip.
- `show_lyric.dart`: live stage, anchor guide and lyric selection overlays.
- [`mist_backdrop.dart`](lib/mist_backdrop.dart) draws Mist's clouds and playhead beam.
- [`spatial_backdrops.dart`](lib/spatial_backdrops.dart) draws the five new
  3D and camera backgrounds independently of the playback clock.
- [`spatial_player.dart`](lib/spatial_player.dart) overlays the controls on a
  full-screen `LyricView` and shares the backgrounds and outro with the preview.
- `edit_preset.dart`: grouped configuration controls.
- `preset_help.dart`: effect descriptions and public API field references.
- `preset_export.dart`: standalone Dart configuration snippets for integration.
- `scroll_tuning.dart`: reversible retiming of fixed and custom animations.
- `playback_controls.dart` and `player_track.dart` render the preset's controls
  and seek bar, including loading and retry states.
- `studio_preview.dart`: plain LRC preview synchronized with the original player.
- `just_audio_progress_source.dart`: frame-readable player position adapter.

Run `flutter pub get`, then `flutter run -d macos` or `flutter run -d chrome`.
Run `flutter test` for preset/history, responsive layout and interaction tests.
Run `flutter test integration_test/spatial_test.dart -d macos` to check
immersive playback, pause, natural completion, replay and the line toggle
with the player muted.
Run `flutter test integration_test/playback_test.dart -d macos` to verify real
audio playback, pause, seeking and a minute of continuous lyric effect changes.
Run `flutter test integration_test/playback_start_test.dart -d macos` to check
eight starts/resumes for backwards lyric progress, including replay from zero.
This test plays the bundled audio through the current output device.
Run `flutter test integration_test/song_switch_test.dart -d macos` to check
both MP3s with the real decoder while switching in paused and playing states.
For web, start ChromeDriver on port 4444 and run:

```sh
flutter drive --driver=test_driver/integration_test.dart \
  --target=integration_test/song_switch_test.dart -d web-server \
  --browser-name=chrome --headless \
  --web-browser-flag=--autoplay-policy=no-user-gesture-required
```

Song changes stop and release the previous audio backend before loading the
selected asset. This avoids `just_audio_web` 0.4.16 reusing its cached first
playlist on repeated `setAsset` calls, including on GitHub Pages; see
[the upstream issue](https://github.com/ryanheise/just_audio/issues/1596).
The regression test checks decoded MP3 durations as well as the selected title
and playback state, so updating only the Dart-side source cannot make it pass.

GitHub Pages uses the same Flutter 3.44.9 SDK as CI and passes the source commit
as `--web-define=BUILD_ID=<commit>`. Both `flutter_bootstrap.js` and `main.dart.js`
include this ID in their URLs, so an updated page cannot reuse scripts cached
from an earlier deployment. Local web builds can use `--web-define=BUILD_ID=local`;
when omitted, the unresolved ID is ignored by the bootstrap. After upgrading
from a deployment without versioned URLs, force-refresh the page once
(Cmd+Shift+R on macOS) to fetch the new HTML.

The macOS example uses `just_audio_media_kit` with the audio-only libmpv bundle.
This avoids the AVPlayer `currentTime` call that blocked the main thread after
an audio output device disconnected. The `just_audio` API and lyric progress
adapter stay the same; Android, iOS and web retain their default backends.
The adapter holds the last displayed position when native clock corrections
arrive behind just_audio's predicted time, then follows the player again as soon
as it catches up. Lyrics and transport use that same position. Explicit seeks,
replays and track changes reset the held position, so backwards seeking still
works. Both player-event and discontinuity subscriptions are released when
controllers detach; the adapter does not run a separate playback clock.
Runtime audio errors and failed pause requests appear in the transport's retry
state. Restart the app after changing native audio dependencies; hot reload is
not enough.

The example needs a modern Flutter/Dart SDK for its player dependencies; the
library's own minimum remains Dart 2.12 / Flutter 2.0.
