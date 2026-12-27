## [4.2.0]

### Added

* Add `LyricPreset.camera` for single-line lyrics. The camera follows playback, including pauses and seeks. Customize line color, thickness, opacity and lights in `LyricCamera.spatial` or Studio's Motion tab. Set `showLines: false` to keep just the moving text.
* Add `LyricView.sceneBuilder` to place lyrics and controls over full-screen lines. Studio shares each style's background between preview and immersive playback. Immersive lyrics travel edge to edge and settle between the controls.
* Add `LyricPreset.edgeTransform`. Y-axis tilt applies to the entire scrolling view, including the current line, translations and countdown. X and Z rotation, horizontal offset and scale vary with each line’s distance from the anchor.
* Add `LyricEdgeTransform.cylinderCurvature` for single-line transitions and scrolling lists. Studio’s Reel defaults to one flat lyric at a time. Each lyric rolls with its translation over 440 ms. Switch to a scrolling list to wrap lyrics, translations and countdown dots around a cylinder.
* Add `LyricPresets.mist` and `LyricLineTransitions.mist`. The outgoing lyric blurs away before the next comes into focus. Characters keep floating in a gentle wave after the rows straighten. In Studio, switch between violet mist and jade mist with a beam of light that follows the playhead.
* Add `LyricPreset.holdLastLine` and Studio’s **Layout → Hold last line** for single-line views. Mist keeps the last lyric visible through the outro by default. Camera presets can opt in without changing word timing.
* Add `LyricPreset.showTranslation` to hide translations in one view while keeping them in the shared document. Existing presets show translations by default. Mist hides them. See the [migration guide](doc/migration.md#custom-implementations) for custom `copyWith` overrides and `implements LyricPreset`.
* Add Reel, four scrolling styles (Curved 3D, Vanishing Point, Silk Fan and Vinyl) and three camera styles (Spatial, Afterglow and Prism) to Lyric Studio. The gallery now has 20 presets, including the library's eight built-ins. **Copy config** exports lyric settings through the [public API](doc/migration.md#upgrading-to-420). Stage backgrounds stay in Studio.
* Filter Studio presets by **Immersive**, **3D**, **Single line** or **Scrolling** without changing the preview or drafts. The default **All** view lists Prism directly after Apple Music.
* In Vinyl, the album cover spins with playback and lyrics curve around the exposed two thirds of the record. Reuse the layout with [VinylStage](example/lib/vinyl_record.dart).
* Show the song's artwork, title and artist beside 3D lyrics in Lyric Studio's wide landscape preview. Swapping sides reverses Y and Z rotation and the horizontal offset in the preview only. Songs without artwork show lyrics only.
* Detect and parse Enhanced LRC, ESLRC, Salt Player Lyrics, plain-text KuGou KRC, Lyricify Syllable and Lyricify Lines. Read embedded translations when available and prefer matching external LRC translations.
* Opt into Apple Music / AMLL TTML with `LyricParser.withTtml()` for all ten formats or `TtmlParser()` for TTML alone. The nine-format default allows release builds to discard unused XML code.
* Distinguish repeated LRC timestamps from word timing and check word syntax for millisecond-based formats. See [parser selection](doc/migration.md#upgrading-to-420) for ambiguous files.

### Changed

* Vary camera direction and depth with playback time. The next lyric enters as the previous one moves out through the opposite edge. The active lyric and its translation stay in view, with less travel on short cues.
* Bring the first spatial lyric in from the right when there is no countdown. Move the last lyric off to the left after the final word and keep the lines moving throughout the instrumental outro.
* Preview the next spatial lyric beneath glowing countdown dots during intros and interludes. The lines keep moving and highlighting starts in place at the lyric timestamp.
* Extend spatial lines across the Studio preview card. Preserve their progress when pausing or switching between preview and immersive playback. Retract the lines when the song finishes.
* Draw spatial lines continuously behind the text, reuse adjacent paragraphs across line changes and skip per-frame blur during camera turns.
* Keep highlighted characters closer together in Apple Music with a 2px word lift, ±0.5px float and 40ms stagger. The [upgrade notes](doc/migration.md#upgrading-to-420) show how to restore the previous motion.

### Fixed

* Fade both ends of tilted lyrics together in Vinyl. Other scrolling presets can opt in with `rotateFade: true` on `LyricEdgeTransform`.
* Keep one highlight gradient across the lyric in Prism and other presets that animate words or characters. Splitting a lyric into timed words no longer restarts the gradient.
* Keep the bottoms of letters like y, j and g attached to lifted words when lyrics wrap with tight line spacing.
* Preserve the progress of paused spatial lines across hidden routes and countdowns.
* Start the final spatial lyric’s exit at the later of the line and word end times. If neither is available, use the first trailing blank timestamp or four seconds after the lyric starts, whichever comes first.
* With reduced motion enabled, shrink the static spatial lyric and its translation together only when they exceed the available height between player controls.
* Handle a switch from a fading Cinema lyric to a scrolling countdown without reading a row from the wrong layout.
* Update the spatial background without an extra controller notification when switching between manual playback and a paused `LyricProgressSource` at the same position.
* Use the new song’s lyrics and latest position when a song change and a seek occur in the same frame. Stop any drag or fling from the previous song.
* Return to the initial scroll position when seeking back to a short intro or resuming automatic scrolling there.
* Keep following the active line when rounding would otherwise put the scroll position just outside its bounds after a resize.
* Preserve the current lyric or browsing position when adding or removing a `LyricView.sceneBuilder` during playback.
* Handle leading byte order marks and CRLF or CR line endings in LRC, YRC and QRC files. Decode XML character references in QRC `LyricContent` before reading tags and timestamps.
* Preserve duplicate lines and blank timestamps when plain LRC ends with an untimed note. In SPL, ignore whitespace-only placeholders when pairing lyrics and translations at the same timestamp.
* Recognize YRC singer labels such as `<男>` before the first word. Skip commented, empty and untimed QRC XML tracks to find the first track with word timings.
* Preserve repeated LRC timestamps separated by whitespace and ignore blank or padded `//` translations when matching embedded lyrics.
* Match repeated TTML words to their timed spans. A space at a soft wrap no longer highlights the next row early, whether the space is inside or between spans.
* For words with only a start time, use the next word or line boundary to time the highlight. Clear the fade at the end of the last word even when it highlights instantly.
* Preserve translation `foreground` paint settings during selection and line transitions, and restore text layout after color changes.
* Keep old `onTap` and `resumeFollow` callbacks inactive after a selection changes, even when the same line is selected again.
* Let each outgoing line in `activeLine` mode finish its own fade during rapid seeks. Returning to a fading line resumes the transition from its current appearance. A countdown clears previous lines so they stay hidden when the dots disappear.
* Shorten the Cinema crossfade and reduce vertical drift. Incoming lines grow into focus as outgoing lines recede and fade.

### Performance

* Share masks between adjacent, equally lifted letters with the same solid highlight in flat lyrics, including Pulse's simulated word timing.
* Skip progress-only repaints for static text when highlighting and word effects are off, even if the song supplies word timing. Skip word lift calculations when the lift is zero.
* Measure spatial lyrics, translations and word gaps once in the active style when distance blur is off.
* Stop character float when the last spatial lyric leaves the screen and detach the full-screen line painter when its retraction finishes.
* Reuse glyph atlases and line positions when only the lyric view height changes, including while dragging a bottom sheet.
* Scan QRC word timestamps once to avoid repeatedly searching long lines or trailing text without timing markers.
* Skip redundant repaints when playback advances within a static LRC line. Controller listeners still receive progress updates.
* Use existing character float frames to prepare the next long line once scrolling settles in eligible fixed-layout views, including the Apple Music preset.
* Reuse cached glyph masks while long lines scale during transitions. Keep the existing cache limits and use the original highlight boundary rendering at full size. See the [device measurements](doc/apple_music_performance.md).

## [4.1.0]

This release extends the 4.0 API without removing public APIs. See the
[upgrade notes](doc/migration.md#upgrading-from-40-to-41) for the new default
countdown and preset motion.

### Added

* Add `LyricPresets.appleMusic`, `cascade`, `pulse` and `drift`, bringing the library to seven reusable presets. Apple Music combines fixed wrapping, staggered scrolling, distance blur, timed word lift and character float in the unified `LyricView` ([#38](https://github.com/ozyl/flutter_lyric/issues/38)). `AppleMusicLyricView` and `AppleMusicLyricStyle.toPreset()` provide convenience adapters.
* Add independent `LyricLayoutMode`, `LyricLineMotion`, `LyricDistanceBlur` and `LyricWordEffects` configuration. Word Pop rises and holds; Character Float adds subpixel drift, defaulting to highlighted graphemes only. Use `LyricFloatMode.all` to float the whole active line. Plain LRC timing can be simulated without modifying the shared document.
* Add reusable `LyricLineTransitions`, composed `LyricLineEffect` values and custom transition resolvers. Capture interrupted visual states, retain outgoing single-line entries for crossfades, and share transformed geometry between painting, selection and hit testing.
* Add Canvas intro/interlude countdown dots with `dotCount`, total `dotDuration` and optional `breathDuration`. Short gaps show no dots; visible dots own playback focus and occupy a row only while displayed. Pause, seek, offsets, reduced motion and `TickerMode` follow the existing controller lifecycle.
* Add optional `LyricDocument.vocalStart` / `LyricController.load(vocalStart:)` metadata so intro credits can supply countdown time without changing text or word timestamps. Ordinary LRC interludes use blank timestamps; word-timed lyrics can use explicit end times.

### Changed

* Enable countdown dots in all presets with style-specific colors and spacing. Disable them with `const LyricCountdown.none()`.
* Give Moss, Aurora and Cinema distinct line trajectories. `LyricLineTransitions.classic` restores their 4.0 size transition; the default preset remains Aurora.
* Keep Apple Music lyrics and translations crisp while browsing, restoring distance blur when following resumes. Selection snapping is disabled in this preset; both behaviors remain configurable.
* Consolidate Lyric Studio into one gallery with 11 styles and 17 transition choices. Put Apple Music first and select it on startup. Share effect tuning, original/plain-LRC previews, per-preset drafts, undo/redo, contextual help and public Dart configuration export.
* Add bundled STAY lyrics, translations and vocal-start metadata, plus song switching that preserves playback state and preset drafts. Use the audio-only media_kit backend for the macOS example.
* Retain Dart 2.12 / Flutter 2.0 compatibility and no third-party runtime dependencies. Add countdown, transition, glyph raster, playback and example regression coverage, with long-line switch benchmarks.

### Fixed

* Reduce long-line switch compositing with bounded, device-pixel-ratio glyph atlases for solid-color floating characters. Cache shaped grapheme geometry and defer inactive paragraph layout. Partial highlight tails, custom gradients, oversized atlases and unsupported engines retain the paragraph renderer.
* Jump directly on Apple Music programmatic scrolls beyond one viewport height, clearing residual row lag while preserving shorter scroll animations.
* Remove hidden countdown row space and keep countdown/lyric reflow synchronized with scrolling and row motion. Preserve balanced vertical spacing in Step transitions.
* Prevent macOS example lyrics and transport from rewinding on playback start/resume when the native player corrects predicted time. Preserve explicit backwards seeks, replay and track changes, and release player subscriptions when detached.

## [4.0.0]

This major release changes the public API from 3.x. See the [migration guide](doc/migration.md) and [API reference](doc/api.md) before upgrading.

### Breaking changes

* Replace `LyricStyle` / `LyricStyles` with immutable `LyricPreset` / `LyricPresets`, combining display mode, typography, layout, effects, animation, interaction policies and presentation builders. Configure views with `preset` instead of `style`; use explicit `.fraction()` / `.pixels()` units for anchors and edge fades.
* Rename controller methods to `load`, `loadDocument` and `setPosition`. Replace writable playback notifiers with an atomic, read-only `LyricPlaybackState` and `activeLineIndexListenable`; active lines and indices are nullable before the first lyric and when no lyrics are loaded.
* Replace `LyricModel` with immutable `LyricDocument`, `idTags` with `tags`, and integer offsets with `Duration`. Document offsets and controller `timeOffset` are applied separately. Rename the parsing API to `LyricDocument.parse` / `LyricParser.autoDetect` and custom parser methods to `canParse` / `parse`.
* Move tap and selection callbacks to each `LyricView`. Applications handle seeking through `onLineTap` and its offset-corrected `seekPosition`; the library does not change playback on tap. Replace the old selection widgets with preset builders and remove the public event bus, mutable selection notifiers and rendering/layout mixins.
* Size `LyricView` through parent constraints such as `SizedBox` or `Expanded` instead of view `width` / `height` parameters. Import public APIs from `package:flutter_lyric/flutter_lyric.dart`; the old `core/`, `widgets/`, `render/` and `utils/` paths are removed.

### Added

* `LyricProgressSource` for replaceable, player-owned progress, with one subscription and one frame sampler per controller. Advancing playback is sampled on each display frame while an attached view has `TickerMode` enabled and the app is in the foreground; pause, seek and other source events still update state without frame sampling. Binding a source disables manual `setPosition` calls.
* Multiple views per controller with independent scrolling, selection and follow state. Target `resumeFollow` / `scrollToLine` commands with `viewId`, or broadcast them to all attached views.
* Moss, Aurora and Cinema as const, customizable built-in presets, with Aurora as the default, plus `LyricPresetScope` for subtree defaults. These replace 3.x's `default1`, `default2` and `single`; earlier 4.0 preview names `leading`, `centered` and `singleLine` are also removed without aliases.
* Full active-translation typography, explicit anchor targets, and independent selection-snap and follow-resume policies. Selection builders receive viewport geometry and actions for their own view.

### Changed

* Use native Flutter scrolling around a Canvas viewport. Reuse text paragraphs, cached line metrics and edge-fade shaders, and paint only visible entries to reduce scrolling, repaint and compositing work.
* Defer active-text layout, highlight masks, row metrics and word bounds until first use, retaining exact normal and translation heights for scrolling. Active-line mode lays out only the current entry.
* Rebuild the example as responsive Lyric Studio with eight styles, seven regression/scroll experiments, live preset editing, per-preset drafts, undo/redo, original comparison and playback controls. The gallery shares the three library presets and keeps the Issue #41 fixture independent of their styling.
* Retain the Dart 2.12 / Flutter 2.0 library minimum and remove the unused `plugin_platform_interface` runtime dependency and incompatible lint dependency. Add minimum/modern Flutter CI checks, API and migration documentation, and playback, interaction, layout and pixel regression tests.

### Fixed

* Compose active text and highlight colors through a single neutral glyph mask to prevent colored fringes and thickened antialiased edges, preserving independent highlight opacity and line-switch animations ([#41](https://github.com/ozyl/flutter_lyric/issues/41)).
* Smooth trailing highlight fades at word and line endings, including wrapped lyrics and fractional positions.
* Restore highlight-mask layout after text-opacity changes, preventing missing or incorrectly rendered active and exiting text.
* Prevent lyric taps from leaving automatic scrolling stuck; resume following according to the view's interaction policy.

## [3.0.8]

### Added

* `YrcParser` for Netease Cloud Music word-by-word `.yrc` lyrics (`(start,dur,0)text`) and JSON credit headers ([#43](https://github.com/ozyl/flutter_lyric/issues/43)).

## [3.0.7]

### Fixed

* `LrcParser` now accepts colon-separated fractional timestamps (e.g. `[00:00:58]`) in addition to dot format (`[00:00.58]`), fixing Netease Cloud Music lyrics that mix both styles ([#42](https://github.com/ozyl/flutter_lyric/pull/42) by [HBWuChang](https://github.com/HBWuChang)).

### Added

* Unit tests for colon and dot timestamp parsing in `test/lyric_parse_test.dart`.

## [3.0.6]

### Fixed

* Fix regression in 3.0.5 where highlight and auto-scroll stopped working: only dispose `CurvedAnimation` on animation `completed`, not on `dismissed` ([#39](https://github.com/ozyl/flutter_lyric/issues/39)).

## [3.0.5]

### Fixed

* Fix animation lifecycle issues in scroll, highlight, and line-switch mixins: properly dispose `CurvedAnimation`, guard async callbacks with `mounted`, and correct `dispose` order to prevent exceptions when leaving and re-entering lyric pages ([#39](https://github.com/ozyl/flutter_lyric/issues/39)).

### Changed

* Enable strict inference and `type_annotate_public_apis` in `analysis_options.yaml`; add missing type annotations across public APIs for improved static analysis score.

## [3.0.4]

### Breaking changes

* **None.** Both updates are backward compatible for public API consumers.

### Behavior changes (non-breaking)

* **Active highlight vs. text opacity:** Gradients/highlights on the playing line are no longer tied to `activeStyle` text opacity. You can use a semi-transparent `activeStyle.color` for unplayed syllables while keeping full-strength highlight colors/gradients ([#41](https://github.com/ozyl/flutter_lyric/issues/41)). Existing apps that depended on highlight fading together with text opacity will see different visuals; adjust `activeStyle` / `activeHighlightGradient` (or related highlight settings) if needed.

### Added

* `LyricScrollAnimationConfig` and `LyricScrollAnimationBuilder` on `LyricStyle.scrollAnimationBuilder` — override scroll **duration** and **curve** per scroll distance (`offset` in pixels). When unset, behavior matches previous `scrollDuration` / `scrollDurations` / `scrollCurve` logic ([#41](https://github.com/ozyl/flutter_lyric/issues/41)).

### Fixed

* Decouple active highlight rendering from active text opacity: dedicated mask painters avoid per-frame text relayout while preserving fade behavior.

### Example

* Issue #41 demo presets in `example/lib/issue41_demo_style.dart` (gradient highlight + scroll animation curves).

## [3.0.3]
* fix: Skip exit animation on the first line switch to avoid unwanted transition
* feat: `enableSwitchAnimation` now also animates text color transitions for both main and translation lyrics [#40](https://github.com/ozyl/flutter_lyric/pull/40) by [HBWuChang](https://github.com/HBWuChang)
* perf: Optimize `LyricPainter` — cache style lookups, reduce redundant object creation, only rebuild TextSpan when color changes

## [3.0.2]
* feat: add FallbackParser to provide safe handling for unsupported lyric formats

## [3.0.1]
* feat: Changed style management—now pass styles via the `LyricView.style` parameter instead of using `LyricController.setStyle()`
* perf: Added `LyricStyle.compareTo()` for smarter/faster detection of when relayout or repaint is needed on style changes
* fix: In `LyricStyle.copyWith()`, renamed the parameter `crossAxisAlignment` to the correct `contentAlignment`
* breaking: Removed `LyricController.styleNotifier` and the `setStyle()` method
* fix: Fixed an issue when switching lyrics

## [3.0.0+1]
* update plugin config

## [3.0.0]
* breaking: Rebuilt `LyricView` and the scrolling/highlight mixins so everything is driven by a single `LyricController`
* feat: Added translation & word-by-word rendering, touch scrubbing, anchor selection, and tap callbacks
* feat: Extended `LyricStyle` with gradient highlights, fade ranges, and scroll-duration mapping for deeper customization
* docs: Refreshed the README with a 3.0.0 migration guide

## [2.0.4+6]
* Fix animation before first line starts
## [2.0.4+5]
* Avoid Warning messages
## [2.0.4+4]
* fix:position has error on init.
## [2.0.4+3]
* fix:position not work on init. has error,please use [2.0.4+4]
## [2.0.4+2]
* fix package not showing support for Android, iOS, Windows, Linux & macOS on pub.dev.
## [2.0.4+1]
* merged pull#18 [Remove redundant configuration. ](https://github.com/ozyl/flutter_lyric/pull/18)
## [2.0.4]
* [Support setting gradient direction](https://github.com/ozyl/flutter_lyric/issues/14)
## [2.0.3]
* add empty status builder
* fix size
## [2.0.2+4]
* fix:highlight NPE
## [2.0.2+3]
* fix:padding lead to overflow clipping
## [2.0.2+2]
* pub score
## [2.0.2+1]
* fix location always on last
## [2.0.2]
* highlight(enhanced&normal)
## [2.0.1+2~2.0.1+6]
* modify pub config
## [2.0.1+1]
* fix safari load failed
## [2.0.1]
* more smooth
## [2.0.0+1]
* docs: Update CHANGELOG.md,README.md
## [2.0.0]
* sliding inertia.custom UI,Parse
## [0.0.1~1.0.2]
* show lyric
