# Migration guide

## Upgrading to 5.0.0

The library requires Flutter 3.10 and Dart 3.0 or later. Keep the 4.x
dependency constraint on older SDKs. [Lyric Studio](../example/README.md#run-and-test)
uses a newer toolchain for its example dependencies.

Updating the installed SDK alone leaves your app's Dart language version
unchanged. To use record patterns, class modifiers such as `base` or `final`,
or the copied `example_presets.dart`, check `environment.sdk` in your app's
`pubspec.yaml`. Raise the lower bound to at least 3.0.0 if it is lower.
Keep any higher minimum you already require.

```yaml
environment:
  sdk: '>=3.0.0 <4.0.0'
```

Set `flutter_lyric: ^5.0.0` under `dependencies` and run `flutter pub get`
in the app directory.

### Parser records

If you use the low-level parser methods directly, replace QRC timing
`.first` and `.second` with `.start` and `.duration`. Overrides of
`QrcParser.extractTime` must now return `({Duration start, Duration duration})`.
`LrcParser.extractLine` returns a nullable record with the same `durations`
and `text` fields as before. Remove imports of the internal `Pair` and
`LrcLine` classes. Loading lyrics via the controller works as before.

```dart
final (:start, :duration) = QrcParser().extractTime('[1000,500]');
final end = start + duration;
if (LrcParser.extractLine('[00:01]Hello') case (:final durations, :final text)) {
  debugPrint('${durations.first} $text');
}
```

### Built-in presets

`LyricPresets.aurora`, `LyricPresets.appleMusic` and `LyricPresets.cinema`
keep their names. Aurora remains the default. It keeps its centered layout,
gradient highlight and scrolling speed. The active line now changes size
with `LyricLineTransitions.classic`. To restore the curved motion from 4.2,
use the existing Orbit transition.

```dart
const aurora = LyricPresets.aurora;
final curvedAurora = aurora.copyWith(
  motion: aurora.motion.copyWith(lineTransition: LyricLineTransitions.orbit),
);
```

Moss, Cascade, Pulse and Drift moved from the 4.x library to the example.
The example also includes Mist. You can reuse any of these styles in two ways.

- For one style, choose it in [Lyric Studio](../example/README.md), click
  **Copy config** and paste the Dart code into your app. Pass the exported
  `lyricPreset` to `LyricView`. The configuration uses only public APIs.
- To reuse the named constants, copy
  [`example_presets.dart`](../example/lib/example_presets.dart) into your
  app’s `lib/` directory and import your local file. Replace `LyricPresets`
  with `ExamplePresets` for `moss`, `cascade`, `pulse` and `drift`. For example,
  `preset: ExamplePresets.moss` preserves the original Moss appearance.
  The file also includes `ExamplePresets.mist`.

All `LyricLineTransitions` remain available through the package import.

### Apple Music

Replace `AppleMusicLyricView(controller: controller)` with
`LyricView(controller: controller, preset: LyricPresets.appleMusic)`.
Keep `key`, `viewId`, `onLineTap`, `onSelectionChanged` and `onFollowChanged`
unchanged. Explicitly passing the preset preserves the 4.x widget's defaults
even inside a `LyricPresetScope`.

For a custom `AppleMusicLyricStyle`, start from `LyricPresets.appleMusic`.
Pass the edited preset directly to `preset:` and remove `style:` and
`toPreset()`. For example, this increases word lift to 3, halves the maximum
blur and disables automatic follow after browsing. All other settings,
including simulated word timing, stay intact.

```dart
const apple = LyricPresets.appleMusic;
final customApple = apple.copyWith(
  motion: apple.motion.copyWith(
    wordEffects: apple.motion.wordEffects.copyWith(lift: 3),
  ),
  effects: apple.effects.copyWith(
    distanceBlur: apple.effects.distanceBlur.copyWith(maxSigma: 2),
  ),
  interaction: apple.interaction.copyWith(clearResumeDelay: true),
);

Widget appleLyrics(LyricController controller) =>
    LyricView(controller: controller, preset: customApple);
```

| 4.x style field | 5.0 location on `LyricPreset` |
| --- | --- |
| `textStyle`, `translationTextStyle` | Same names in `text` |
| `textAlign`, `contentAlignment`, `padding`, `lineSpacing`, `translationSpacing`, `activeAnchor`, `selectionAnchor` | Same names in `layout` |
| `highlight`, `edgeFade` | Same names in `effects` |
| `maxBlurSigma`, `blurSigmaPerLine`, `blurWhenBrowsing` | `effects.distanceBlur` fields `maxSigma`, `sigmaPerLine`, `whenBrowsing` |
| `inactiveScale`, `inactiveOpacity` | `LyricLineEffect.scale` and `LyricLineEffect.fade` in `motion.lineTransition` |
| `lineAnimation.duration`, `lineAnimation.curve` | Set both `enterDuration` and `exitDuration`, and both `enterCurve` and `exitCurve` on `motion.lineTransition` |
| `scrollAnimation` | `motion.scrollAnimation` |
| `waveDelay`, `maxWaveDelay`, `waveDuration`, `waveAmplitude`, `maxLineLag` | `motion.lineMotion` fields `delay`, `maxDelay`, `waveDuration`, `waveAmplitude`, `maxLag` |
| `wordLift`, `wordPopDuration`, `simulateWordTiming` | `motion.wordEffects` fields `lift`, `liftDuration`, `simulateTiming` |
| `characterFloatAmplitude`, `characterFloatPeriod`, `characterFloatStagger`, `characterFloatMode` | `motion.wordEffects` fields `floatAmplitude`, `floatPeriod`, `floatStagger`, `floatMode` |
| `textMotionExtent` | `motion.wordEffects.extent` |
| `interactive`, `selectionSnapMode`, `selectionSnapDelay`, `resumeDelay`, `resumeOnTap` | Same names in `interaction`. To migrate `resumeDelay: null`, use `copyWith(clearResumeDelay: true)` |
| `emptyBuilder`, `selectionBackgroundBuilder`, `selectionForegroundBuilder` | Same names at the top level |

For custom scale and opacity, set `motion.lineTransition` to
`const LyricLineTransition.effects([LyricLineEffect.scale(.9), LyricLineEffect.fade(.4)])`.
To change only the timing, use `apple.motion.lineTransition.copyWith(...)`.

The old style derived countdown spacing and color from its other fields.
If you customized those fields, also set `countdown` to
`apple.countdown.copyWith(spacing: lineSpacing, color: highlight.color ?? textStyle.color)`
to keep the dots aligned and tinted as before.

### Preset fields in 5.0

For a custom preset, keep `displayMode`, `countdown`,
`emptyBuilder`, `selectionBackgroundBuilder` and `selectionForegroundBuilder`
at the top level. The new `holdLastLine` option also belongs there.
Move each remaining field and its `clear...` flag to the corresponding group.

| Field | Group on `LyricPreset` | Type |
| --- | --- | --- |
| `textStyle`, `activeTextStyle`, `translationTextStyle`, `translationInheritsTextStyle`, `activeTranslationTextStyle`, `selectedTextColor`, `selectedTranslationTextColor`, `showTranslation` | `text` | `LyricTextConfig` |
| `textAlign`, `contentAlignment`, `padding`, `lineSpacing`, `translationSpacing`, `activeAnchor`, `selectionAnchor`, `layoutMode` | `layout` | `LyricLayoutConfig` |
| `scrollAnimation`, `lineTransition`, `lineMotion`, `wordEffects`, `jumpScrollThreshold` | `motion` | `LyricMotionConfig` |
| `highlight`, `edgeFade`, `distanceBlur`, `camera`, `edgeTransform` | `effects` | `LyricEffectsConfig` |
| `interactive`, `selectionSnapMode`, `selectionSnapDelay`, `resumeDelay`, `resumeOnTap` | `interaction` | `LyricInteractionConfig` |

For example, replace `base.copyWith(lineSpacing: 12)` with
`base.copyWith(layout: base.layout.copyWith(lineSpacing: 12))`.
The inner copy preserves the other settings in that group. Passing a new
`LyricLayoutConfig` replaces the whole group, including any custom anchors.

```dart
const compact = LyricPreset(
  layout: LyricLayoutConfig(lineSpacing: 12),
  text: LyricTextConfig(showTranslation: false),
);

const base = LyricPresets.cinema;
final spatial = base.copyWith(
  holdLastLine: true,
  effects: base.effects.copyWith(camera: const LyricCamera.spatial()),
  interaction: base.interaction.copyWith(clearResumeDelay: true),
);
```

With countdowns enabled, gaps of at least `dotDuration` preview the next lyric
as soon as the previous vocal ends. Intros without visible credits preview the
first lyric from time zero. Single-line views show this preview in place of
`emptyBuilder` and hide the dots by default. To restore dots in single-line
mode, use `base.copyWith(countdown: base.countdown.copyWith(showDotsInActiveLine: true))`.
Use `countdown: const LyricCountdown.none()` to disable both dots and previews.

Dots take no space until the progress source first reports `isAdvancing`
for the current song. Pausing keeps the dots visible. With manual positioning,
dots appear only when `controller.position` is positive, regardless of offsets.

The built-in presets now dim dots from right to left. Set
`direction: LyricCountdownDirection.startToEnd` to follow text direction.
A positive `breathDuration` adds a gentle pulse throughout the wait and
reserves the configured time for a stronger pulse just before fading.
Set it to `Duration.zero` to disable both pulses.

If you tried the development branch, replace `LyricPreset.configured`
and `withOptions` with the same constructors and `copyWith` calls above.
Regenerate old Studio snippets or move their fields using the table.

### Custom presets and views

`LyricPreset`, the five groups and their preset value types (including
`LyricCountdown` and `LyricLineTransition`) are now `final`. Store a preset
in your own class instead of extending or implementing it. This lets new
optional fields ship without requiring third-party implementations to add
getters or match a new `copyWith` signature. Use `LyricLineTransition.custom`
for a transition resolver and retain application data in your own object.

```dart
class PlayerTheme {
  final Color accent;
  final LyricPreset preset;

  const PlayerTheme(this.accent, {this.preset = LyricPresets.aurora});

  LyricPreset get highlighted => preset.copyWith(
    effects: preset.effects.copyWith(highlight: LyricHighlight.solid(accent)),
  );
}
```

`LyricView` now exposes `sceneBuilder` and is a `base class`. Replace
`implements LyricView` with a widget that builds a `LyricView`. If you
extend the widget, mark your subclass `base`, `final` or `sealed`.

The sections below document previous releases. Their code samples use
the API of the release described in each section.

## Upgrading to 4.2.0

All seven built-in presets remain available. `LyricPreset` and `LyricView`
keep their 4.1 interfaces, including the `LyricPreset.copyWith` signature.
Check the [format detection rules](#format-detection) if your files mix
timestamp styles. See [motion and highlighting](#motion-and-highlighting)
for changes to Apple Music, Cinema and custom transitions.

### Format detection

`LyricController.load` and `LyricDocument.parse` now detect nine formats by
default. Existing LRC, QRC and YRC calls need no changes. If your input may
also include TTML, pass `parser: LyricParser.withTtml()` on each call. For
TTML alone, use `parser: TtmlParser()`. Both options apply only to that call.
Without either option, a TTML `tt` root or a standalone `p` with a `begin`
attribute yields an empty document, even if its text looks like timed LRC.

Pub resolves the new `xml` dependency (`>=5.0.0 <8.0.0`) even if your app
never enables TTML. If your app uses neither TTML nor XML elsewhere, release
builds can [discard the unused parser code](ttml_size.md).

The default detector chooses one parser for the whole file. In QRC XML,
it uses the first valid `LyricContent` track. In plain text, a
`[type:LyricifyLines]` declaration with a valid time range selects LYL.
Otherwise the format matching the most source lines wins. Ties favor LYS,
KRC, YRC, QRC and the LRC family, in that order. A custom
`LyricParser.autoDetect(parsers: ...)` list still replaces the defaults and
uses the first match.

- **LRC** timestamps must start the line after optional indentation. This
  also applies to external translations and `LrcToQrcUtil.convert`, so
  timestamps inside comments are ignored. Leading timestamps separated by
  whitespace repeat the line. Inline time markers now produce timed words.
  Pass `parser: LrcParser()` to keep the previous behavior.
- **SPL** can pair a lyric with an untimed translation. Plain LRC lines
  sharing a start time stay separate, even with one untimed note. Pass
  `parser: SplParser()` if same-time lines are translations or only the
  last lyric has an untimed translation.
- **QRC** requires a `[start,duration]` header and timed words. **YRC**
  accepts singer labels before the first word marker. For ambiguous input,
  pass the known parser directly. Use `parser: LylParser()` for **LYL**
  without a declaration.
- **TTML** supports Apple Music and AMLL lyrics. Word times are absolute
  unless the first word starts before its paragraph. In that case, the
  parser treats the paragraph's word times as relative to its start.

Supply external translations as LRC using `translation`. Matching translations
take priority over embedded ones. See [supported formats](api.md#文档与解析)
for examples and timing rules.

### Motion and highlighting

**Apple Music** now lifts words by 2 logical pixels and floats characters
by ±0.5 logical pixels with a 40 ms stagger. To keep the 4.1 motion, set the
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
`previousActiveIndex == 0` and `activeIndex == 1`. The switch to line 2 preserves
line 0's `from` state and lets `progress` continue without restarting. Use
`controller.activeLineIndex` for the current playback index.

**Word highlighting** in `dualStyle` layouts with word effects off now
uses the next word's start when you omit `LyricWord.end` and that start
is later. Otherwise the word uses the line end or the next later line's
start if available. Right-to-left runs follow their reading direction
even within a left-to-right paragraph.
When word times overlap or run out of text order, both layouts highlight
each word independently. A later word can finish while the first word
is still partly highlighted. When only part of a line has word timings,
the highlight and its fade skip untimed text before, between and after
the timed words.
For an instant highlight, set the word's `end` equal to its `start`.
For a line without word timings, equal start and end times mark the
start of silence. Simulated highlighting stops there too.
To delay the interlude countdown beyond the last word, set a later
`LyricLine.end`.

**Gradient highlights** in fixed layouts and presets with word effects now
span the whole lyric paragraph, including wrapped rows. Word timing still
controls how much of the gradient is visible and where the tail fades.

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

## SDK compatibility in 4.x

The 4.x library kept the Dart 2.12 minimum and used Flutter 2-compatible syntax.
TTML uses `xml` in the same package. Pub resolves this dependency for all
applications. Release builds can discard unused XML code when neither TTML
entry point nor another XML consumer is reachable.
Modern native paragraph disposal and
floating-point color alpha are selected through a capability adapter. Flutter
2's paint-only invalidation behavior is handled separately. The 4.x example required
Dart 3.8.1 or later for its audio-player dependencies. See the
[current Studio requirements](../example/README.md#run-and-test) for 5.0.
