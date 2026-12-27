# Migrating to 4.x

## Upgrading to 4.2.0

Existing calls to `LyricPreset(...)`, `preset.copyWith(...)` and
`LyricView(...)` need no changes. **Some custom implementations will fail
to compile.** If you override `LyricPreset.copyWith` or use
`implements LyricPreset` or `implements LyricView`, see
[Custom implementations](#custom-implementations).

### Format detection

`LyricController.load` and `LyricDocument.parse` now detect nine formats by
default. Existing LRC, QRC and YRC calls need no changes. If your input may
also include TTML, pass `parser: LyricParser.withTtml()` on each call. For
TTML alone, use `parser: TtmlParser()`. Both options apply only to that call.
Pub resolves the new `xml` dependency (`>=5.0.0 <8.0.0`) even if your app
never enables TTML.

Inline time markers now produce timed words. Leading LRC timestamps still
repeat the line, even with spaces or tabs between them. To retain the
previous handling of literal markers, pass `parser: LrcParser()`.

An untimed footer on ordinary LRC leaves same-time lyrics and blank
timestamps intact. Untimed text immediately after a lyric signals SPL
when another nonempty timed lyric follows. If only the final lyric has an
untimed translation, or same-time lines are translations, pass
`parser: SplParser()` to keep them as translations.

YRC detection accepts spaces and singer labels such as `男：` before the
first word marker. In QRC XML, the parser selects the first `LyricContent`
track with QRC word timings, skipping empty and untimed tracks. It reads
only that track. To supply translations, pass `translation` as LRC.

For LYL without the standard `[type:LyricifyLines]` header, pass
`parser: LylParser()`. A custom `LyricParser.autoDetect(parsers: ...)` list
still replaces the defaults and uses the first match. See
[supported formats](api.md#文档与解析).

### Motion and highlighting

**Apple Music** now lifts words by 2 logical pixels and floats characters
by ±0.5 pixels with a 40 ms stagger. To keep the 4.1 motion, set the
previous values explicitly.

```dart
final preset = LyricPresets.appleMusic.copyWith(
  wordEffects: const LyricWordEffects(
    lift: 2.5,
    floatAmplitude: 1.4,
    floatStagger: Duration(milliseconds: 180),
    simulateTiming: true,
  ),
);
```

For `AppleMusicLyricStyle`, use `wordLift: 2.5`, `characterFloatAmplitude: 1.4`
and `characterFloatStagger: const Duration(milliseconds: 180)`.

**Cinema** and other presets using `LyricLineTransitions.cinematic` now
start the incoming line at 96% of its full size, down from 104% in 4.1.
It grows into focus as the previous line recedes. The vertical shift drops
from 8 to 2 logical pixels and blur sigma from 4 to 3. Entry takes 440 ms
and exit takes 400 ms. To restore just the 4.1 durations while keeping the
new motion and easing, override both durations.

```dart
final cinema = LyricPresets.cinema.copyWith(
  lineTransition: LyricLineTransitions.cinematic.copyWith(
    enterDuration: const Duration(milliseconds: 800),
    exitDuration: const Duration(milliseconds: 650),
  ),
);
```

**Custom transitions** in `activeLine` mode now track each outgoing line
independently. During a rapid 0 → 1 → 2 change, line 0's resolver keeps
`previousActiveIndex == 0` and `activeIndex == 1`. The next switch preserves
its `from` state and lets `progress` continue without restarting. Use
`controller.activeLineIndex` for the current playback index.

**Word highlighting** in `dualStyle` layouts with word effects off now
uses the next word's start when you omit `LyricWord.end`. The last word
uses the line end or the next later line's start if available.
For an instant highlight, set the word's `end` equal to its `start`.
If every word then has an end time, set `LyricLine.end` explicitly to
control when the interlude countdown can begin.

**Gradient highlights** in fixed layouts and presets with word effects now
span the whole lyric paragraph, including wrapped rows. Word timing still
controls how much of the gradient is visible and where the tail fades.

### Translation visibility

Existing presets keep showing translations. Set `showTranslation: false` on
any preset to hide translations and their spacing in just that view. The
controller keeps the translations available for other views. The new
[Mist preset](api.md#雾光切句) hides translations by default. To display them,
use `LyricPresets.mist.copyWith(showTranslation: true)`.

### Last line visibility

Mist keeps the last visible lyric through the outro, including trailing blank
timestamps. Set `holdLastLine: false` to restore its timed exit. Other presets
keep their existing behavior. To keep the last lyric in a single-line camera
view, set `holdLastLine: true`. Word timings and the controller's active index
remain unchanged. Use the player's completion event to fade or hide the view.

### Custom implementations

Subclasses using `extends LyricPreset` or `extends LyricView` inherit the new
members. If you rely on the inherited implementations, no changes are needed.

#### Overriding `LyricPreset.copyWith`

Dart requires an override to accept every named parameter that callers can
pass to the base method, even optional ones. A 4.1 override will report
`invalid_override`. Keep all existing parameters and add these four to the
named parameter list.

```diff
+  bool? holdLastLine,
+  bool? showTranslation,
   LyricCountdown? countdown,
+  LyricEdgeTransform? edgeTransform,
+  LyricCamera? camera,
   LyricScrollAnimation? scrollAnimation,
```

Pass `holdLastLine: holdLastLine`, `showTranslation: showTranslation`,
`edgeTransform: edgeTransform` and `camera: camera` to `super.copyWith`.
If you construct the result yourself, preserve the current values when the
caller omits them.

```diff
+  holdLastLine: holdLastLine ?? this.holdLastLine,
+  showTranslation: showTranslation ?? this.showTranslation,
   countdown: countdown ?? this.countdown,
+  edgeTransform: edgeTransform ?? this.edgeTransform,
+  camera: camera ?? this.camera,
   scrollAnimation: scrollAnimation ?? this.scrollAnimation,
```

#### `implements LyricPreset`

Update `copyWith` as above and provide six new getters. A class using
`implements` must supply even the getters that `LyricPreset` computes.
These defaults keep translations visible and leave the other options off.

```dart
@override
bool get holdLastLine => false;

@override
bool get showTranslation => true;

@override
LyricEdgeTransform get edgeTransform => const LyricEdgeTransform();

@override
LyricCamera get camera => const LyricCamera.none();

@override
bool get hasPerspective =>
    displayMode == LyricDisplayMode.scrollable && !edgeTransform.isIdentity;

@override
bool get hasCamera =>
    displayMode == LyricDisplayMode.activeLine && camera.enabled;
```

If your class stores its own preferences or effects, return those values
from the corresponding getters so later copies retain them.

#### `implements LyricView`

`LyricView` now exposes `sceneBuilder` as a public getter. The constructor
argument is optional, but the interface requires the getter. Forward it to
your delegate or return `null` to keep the standard 4.1 viewport.

```dart
@override
Widget Function(BuildContext context, Widget lyrics)? get sceneBuilder => null;
```

### Camera and 3D effects

The seven built-in presets from 4.1 are still available. **Curved 3D** and
**Spatial** are [Studio styles](../example/lib/demo_presets.dart). If you
used either style by name in a 4.2 development build, select it in
[Lyric Studio](https://ozyl.github.io/flutter_lyric/) and choose **Copy config**
to get the equivalent Dart code for your app.

Built-in presets keep their camera off. To opt in, set
[`camera`](api.md#lyriccamera) on an `activeLine` preset. The camera takes
over from `lineTransition`.

```dart
final spatial = LyricPresets.cinema.copyWith(
  camera: const LyricCamera.spatial(),
);
```

During a spatial countdown, the next lyric appears below the dots with
the lines still visible. Highlighting starts in place at the lyric timestamp.
Without a countdown, the first lyric enters from the right. The camera
follows player time through the outro. Other display modes and the
controller's active index are unchanged.

With a `LyricProgressSource`, spatial lines extend on first play and hold
their progress during pauses and buffering. To retract them when a track
ends, set `camera.showLines` to false on the player's completion event.
Keep the same `LyricView` state when moving between layouts, for example
with a `GlobalKey`. Manual `setPosition` previews hide the lines at zero and
sample the entrance from the lyric timing.

Spatial lines stay inside the lyric viewport by default. For a full-screen
background, let `LyricView` fill the screen and move the lyric padding or
playback controls into [`sceneBuilder`](api.md#lyriccamera). Place the supplied
`lyrics` widget once in a bounded area. Keep the background behind `LyricView`
so it leaves the lines visible.

For edge-to-edge lyric motion, let `lyrics` fill the scene and overlay the
controls in a `Stack`. In camera mode, vertical `LyricPreset.padding` now
reserves space for controls when positioning the active lyric and countdown.
It does not clip entering or departing lyrics. Leave vertical padding at zero
if the viewport already excludes the controls.

**3D drafts from early 4.2 development builds only.** Apps upgrading from
4.1 have no 3D settings to migrate. In draft code, replace the mode and
strength arguments with [`edgeTransform`](api.md#3d-变换). The old strengths
have no exact conversion to degrees, logical pixels or scale factors.
Start with `const LyricEdgeTransform(rotateX: 30)` for a backward tilt.
Curvature defaults to zero, so existing `rotateX` settings keep their per-row tilt.
Vinyl enables `rotateFade` to keep the top and bottom fades parallel to
each tilted lyric. Other presets keep horizontal fades by default.
If you implement the draft `LyricEdgeTransform` interface, add the getters
`double cylinderCurvature` and `bool rotateFade` and accept both as optional
nullable parameters in `copyWith`.

Studio’s [Reel preset](api.md#3d-变换) now uses `LyricDisplayMode.activeLine`.
If an earlier single-line draft has a positive `cylinderCurvature`, each lyric
now rolls during its `lineTransition`. Set curvature to zero to keep it flat.
To keep the original scrolling cylinder, use `LyricDisplayMode.scrollable`
with `const LyricEdgeTransform(cylinderCurvature: 1)`. The `hasPerspective`
getter still describes scrolling lists only.

To apply Studio’s Curved 3D transform to a scrolling preset, use the
following settings. Pass `curve.mirrored()` to reverse the curve.

```dart
const curve = LyricEdgeTransform(rotateZ: 13, offsetX: -28, scale: .68);
final curved = LyricPresets.moss.copyWith(edgeTransform: curve);
```

## Upgrading from 4.0 to 4.1

4.1.0 adds public APIs while retaining the published 4.0 constructors, methods
and preset names. The library minimum remains Dart 2.12 / Flutter 2.0.

All presets now enable Canvas countdown dots before vocals and between known
lyric gaps. Dots own the view's playback focus while visible; controller
active-line indices and document entries remain unchanged. To keep the 4.0
presentation without countdowns:

```dart
final preset = LyricPresets.aurora.copyWith(
  countdown: const LyricCountdown.none(),
  lineTransition: LyricLineTransitions.classic,
);
```

`LyricLineTransitions.classic` also restores the 4.0 size transition for Moss
and Cinema. Otherwise these presets use distinct trajectories. Layout remains
dual-style for these three presets, and Aurora remains the library default.
Studio now starts with Apple Music as its first gallery entry.

Countdown timing uses `dotCount`, total `dotDuration` (default three seconds),
and optional `breathDuration`. Gaps shorter than `dotDuration` show no dots;
breathing uses only excess time before the complete fade. For ordinary LRC,
add a blank timestamp at the start of an interlude, or provide `LyricLine.end`
/ complete word end times. Start-only nonempty lines cannot identify silence.
An optional `vocalStart` hint lets credit time from zero to vocals supply the
intro countdown budget without changing lyric entries or word timestamps.
See [countdown configuration](api.md#lyriccountdown).

Use `LyricView(controller: controller, preset: LyricPresets.appleMusic)` for
Apple Music-style motion. `AppleMusicLyricView` and `AppleMusicLyricStyle` are
new convenience wrappers around the same renderer. Character Float defaults
to `LyricFloatMode.highlighted`: unhighlighted graphemes stay still, and float
eases in with each character's highlight. Disabling highlighting also disables
float in this mode. Use `LyricWordEffects(floatMode: LyricFloatMode.all)` or
`AppleMusicLyricStyle(characterFloatMode: LyricFloatMode.all)` to float all text.
Word Pop independently controls the held lift height. Browsing stays crisp by
default; set `distanceBlur.whenBrowsing` / `blurWhenBrowsing` to true to retain
blur during browsing.

`cascade`, `pulse` and `drift` provide additional presets. Line transitions are
independently reusable; for example, `LyricPresets.aurora.copyWith(
lineTransition: LyricLineTransitions.spring)` keeps its colors and layout while
changing line motion. Studio shares the gallery, inspector and timing menu
across all presets, and exports edits as public Dart configuration.

Long-line switching reuses bounded glyph atlases at the view's device pixel
ratio for solid-color Character Float. Unsupported engines, oversized atlases,
partial highlight tails and custom gradients use the paragraph renderer. No
application migration is required; see the [performance notes](apple_music_performance.md).

## Upgrading from 3.x to 4.x

4.0 introduced breaking API changes from 3.x. Replace old deep imports with:

```dart
import 'package:flutter_lyric/flutter_lyric.dart';
```

## Main replacements

| 3.x | 4.0 |
| --- | --- |
| LyricStyle / LyricStyles | LyricPreset / LyricPresets |
| default1 / default2 / single | aurora / moss / cinema |
| LyricView(style: ...) | LyricView(preset: ...) |
| View width / height | SizedBox, Expanded or parent constraints |
| loadLyric / loadLyricModel | load / loadDocument |
| translationLyric on controller.loadLyric | translation on controller.load |
| setProgress | setPosition |
| LyricModel / idTags / int offset | LyricDocument / tags / Duration offset |
| LyricParse.parse | LyricDocument.parse or LyricParser.autoDetect |
| parser.isMatch / parseRaw | parser.canParse / parse |
| activeIndexNotifiter | activeLineIndexListenable; nullable before the first lyric |
| progressNotifier.value | position, or listen to the controller's atomic value |
| lyricOffset | timeOffset (Duration); document.offset is applied separately |
| setOnTapLineCallback | LyricView.onLineTap(LyricLineDetails) |
| stopSelection / resumeActiveLine event | controller.resumeFollow(viewId: ...) |
| shared selected-index / rect notifiers | per-view onSelectionChanged and preset builders |
| event registration, rendering/layout mixins | internal implementation; no public event bus |

A controller can now drive several views. It no longer owns one global selection or callback. Move callbacks to the corresponding `LyricView`; use `viewId` when targeting one view.

## Built-in style names

The earlier 4.0 preview names `centered`, `leading` and `singleLine` have been
removed, without aliases. Replace them with `aurora`, `moss` and `cinema`,
respectively. The new presets use the corresponding Lyric Studio designs,
including larger typography, updated colors, spacing and animation. Views with
no explicit preset or scope now use Aurora. Each preset remains a `const` value
and supports `copyWith`; the neutral `LyricPreset()` defaults are unchanged.

## Preset fields

| Previous setting | Replacement |
| --- | --- |
| activeStyle | activeTextStyle |
| translationStyle | translationTextStyle |
| translationActiveColor | activeTranslationTextStyle: TextStyle(color: ...) |
| selectedColor / selectedTranslationColor | selectedTextColor / selectedTranslationTextColor |
| lineTextAlign | textAlign |
| CrossAxisAlignment contentAlignment | LyricContentAlignment (start / center / end) |
| contentPadding / lineGap / translationLineGap | padding / lineSpacing / translationSpacing |
| activeAnchorPosition + activeAlignment | LyricAnchor.fraction/pixels(..., target: ...) |
| selectionAnchorPosition + selectionAlignment | selectionAnchor: LyricAnchor(...) |
| activeHighlightColor / gradient / extraFadeWidth | one LyricHighlight.solid / gradient value, tailFadeWidth |
| fadeRange | LyricEdgeFade.pixels / fraction / none |
| scrollDuration / durations / curve / builder | LyricScrollAnimation.fixed / byDistance / custom / none |
| switch durations / curves / enableSwitchAnimation | LyricLineTransition / none |
| activeLineOnly | displayMode: LyricDisplayMode.activeLine |
| disableTouchEvent | interactive (inverse) |
| selectionAutoResumeDuration | selectionSnapDelay |
| activeAutoResumeDuration | resumeDelay; null disables automatic resume |
| selectionAutoResumeMode | selectionSnapMode; snap and follow-resume are now independent |

There is no 0…1-versus-pixels heuristic. Choose `.fraction()` or `.pixels()` explicitly, even for 1 pixel. Anchors align the center of main text, translation or the complete entry. Large vertical padding used to position the first line is no longer needed.

Nullable `copyWith` values keep their old setting. Use the matching `clear...` flag to clear them; use `.none()` for effects. Presets compare structurally and retain builder function identity.

## Selection controls

The old selected-background/progress widgets are replaced by `selectionBackgroundBuilder` and `selectionForegroundBuilder` on the preset. Their callbacks travel with the preset when switching. Application seeking stays in `LyricView.onLineTap`.

Use `details.line.seekPosition`, not `line.start`, to seek. It already removes both lyric offsets. `details.onTap` forwards the application's handler and applies `resumeOnTap`; `details.resumeFollow` affects just this view. See [the example builders](../example/lib/show_lyric.dart).

Do not cache builder actions across view/document replacement. Old actions are deliberately inert. Empty-state content is provided by `preset.emptyBuilder`.

## SDK compatibility

The library keeps the Dart 2.12 minimum and uses Flutter 2-compatible syntax.
TTML uses `xml` in the same package. Pub resolves this dependency for all
applications. Release builds can discard unused XML code when neither TTML
entry point nor another XML consumer is reachable.
Modern native paragraph disposal and
floating-point color alpha are selected through a capability adapter. Flutter
2's paint-only invalidation behavior is handled separately. The example needs
Dart 3.8.1 or later for its audio-player dependencies; this does not change the
library minimum.
