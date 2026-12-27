# flutter_lyric

**English** · [简体中文](README.zh-CN.md)

[![pub.dev](https://img.shields.io/pub/v/flutter_lyric.svg)](https://pub.dev/packages/flutter_lyric)
[![MIT license](https://img.shields.io/github/license/ozyl/flutter_lyric)](LICENSE)

Add synchronized lyrics to your Flutter music player. Highlight words as they’re sung, show translations, and count down to the next line. Listeners can scroll through the lyrics and tap a line to jump to it.

[**Try Lyric Studio**](https://ozyl.github.io/flutter_lyric/) · [Quick start](#quick-start) · [Connect a player](#connect-a-player) · [API guide (Chinese)](doc/api.md) · [Migration guide](doc/migration.md)

[![Three views of the same lyrics and translation. Apple Music brings the current line into focus, Aurora centers it with a gradient highlight, and Cinema shows just the current line and its translation.](doc/images/lyric-presets.webp)](https://ozyl.github.io/flutter_lyric/)

Lyric Studio follows your system language. The top-right menu lets you switch between English and Simplified Chinese. Compare **Original word timing** with **Plain LRC**, adjust a preset, then click **Copy config** to paste the Dart code into your app.

## Quick start

Add the dependency to `pubspec.yaml` and run `flutter pub get`. The library requires Flutter 2.0 or later and Dart 2.12 or later.

```yaml
dependencies:
  flutter_lyric: ^4.2.0
```

Paste this example into `lib/main.dart` and run `flutter run`. A `Ticker` simulates playback without an audio file. The lyrics advance every four seconds and loop after 12 seconds. Each translation matches the original line by timestamp.

```dart
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_lyric/flutter_lyric.dart';

void main() => runApp(MaterialApp(home: LyricsDemo()));

class LyricsDemo extends StatefulWidget {
  @override
  State<LyricsDemo> createState() => _LyricsDemoState();
}

class _LyricsDemoState extends State<LyricsDemo>
    with SingleTickerProviderStateMixin {
  final controller = LyricController()
    ..load(
      '[00:00]列车驶入夜色\n[00:04]我们追着月光\n[00:08]穿过一座座城\n[00:12]',
      translation: '[00:00]The train slips into the night\n'
          '[00:04]We chase the moonlight\n'
          '[00:08]Through city after city',
    );
  late final Ticker ticker;

  @override
  void initState() {
    super.initState();
    ticker = createTicker((elapsed) {
      final ms = elapsed.inMilliseconds % 12000;
      controller.setPosition(Duration(milliseconds: ms));
    })..start();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF512335),
        body: SafeArea(
          child: LyricView(
            controller: controller,
            preset: LyricPresets.appleMusic,
          ),
        ),
      );

  @override
  void dispose() {
    ticker.dispose();
    controller.dispose();
    super.dispose();
  }
}
```

The Apple Music preset divides the time between consecutive timestamps evenly across the characters in a line. Try removing the final `\n[00:12]`. With no end time, the last line lights up all at once.

## Connect a player

Remove the demo’s `Ticker` and use your player’s position to drive the lyrics. Your app handles playback, pausing and seeking. Choose one way to keep `LyricController` in sync.

| What your player provides | How to connect it |
| --- | --- |
| Position updates | Call `controller.setPosition(position)` with a `Duration` in your callback. Include seeks while paused. |
| A readable position and playback state | Implement `LyricProgressSource` and pass it to `LyricController(progressSource: source)`. The controller [samples the position each frame](doc/api.md#lyriccontroller) during playback and listens to `changes` for pauses and seeks. |

Calling `setPosition` while a `progressSource` is attached throws a `StateError`. For a working `just_audio` integration, see the example’s [progress adapter](example/lib/just_audio_progress_source.dart) and [player setup](example/lib/main.dart).

### Tap a line to seek

Call your player’s `seek` method in `onLineTap`. Use `line.seekPosition` directly. It already accounts for the lyric file’s offset and `controller.timeOffset`.

```dart
LyricView(
  controller: controller,
  preset: LyricPresets.appleMusic,
  onLineTap: (line) => player.seek(line.seekPosition),
)
```

If the lyrics consistently lag the vocals by 200 milliseconds, set `controller.timeOffset = const Duration(milliseconds: 200)` to show them earlier.

### Share playback across views

A full-screen view and a mini player can share one `LyricController`. Each `LyricView` keeps its own style, scroll position and selection. Give the full-screen view `viewId: 'full'`, then call `controller.resumeFollow(viewId: 'full')` to return just that view to the current line. Omit `viewId` to resume following in every view.

## Choose a style

The library includes eight presets. The default is `LyricPresets.aurora`. All use light text, so provide a dark background. Give `LyricView` a bounded width and height. Inside a `Column`, you can wrap it in `Expanded`.

| Preset | Appearance and motion |
| --- | --- |
| `LyricPresets.aurora` | Centered lyrics with a mint-to-lilac gradient highlight |
| `LyricPresets.appleMusic` | Staggered scrolling and a gentle lift on each word. Blur clears while browsing. |
| `LyricPresets.cinema` | Crossfades between lines, showing only the current line and its translation. Interaction is off by default. |
| `LyricPresets.mist` | Large, centered lyrics. Each line blurs away before the next comes into focus. Characters keep floating in a gentle wave after the rows straighten. |
| `LyricPresets.moss` | Text aligned to the start of the line, with a gentle rise and pale green highlights |
| `LyricPresets.cascade` | Rows move in sequence and settle in three steps |
| `LyricPresets.pulse` | Springy line changes with a quick lift on each word |
| `LyricPresets.drift` | Wide spacing, slow diagonal transitions and gently floating characters |

[Lyric Studio](https://ozyl.github.io/flutter_lyric/) offers [12 additional styles](example/lib/demo_presets.dart), bringing the gallery to 20. **Copy config** exports the lyric settings using only public Flutter and `flutter_lyric` APIs. Your app supplies the background.

The gallery opens on **All**, with Apple Music first and Prism second. Filter by **Immersive**, **3D**, **Single line** or **Scrolling**. A preset can match several filters. Filtering keeps your preview and drafts intact. Tap a card to switch presets.

**Vinyl** shows two thirds of a record on the left. The album cover spins with playback and the lyrics follow the rim. To use the same layout in your app, copy [VinylStage](example/lib/vinyl_record.dart) and pass it the exported preset, controller and cover asset.

### Immersive playback

Choose **Prism**, **Spatial**, **Mist** or **Afterglow** in Lyric Studio, then tap **Immersive** above the preview to try the [full-screen player](example/lib/spatial_player.dart).

**Mist** shows one lyric at a time over [drifting clouds](example/lib/mist_backdrop.dart). Tap the palette to switch from violet to jade and see a beam of light follow the playhead. The [transition](doc/api.md#雾光切句) follows the playback position, so pausing freezes it and seeking restores the frame at that point. Plain LRC timestamps are enough.

Mist hides translations by default. To show both languages, use `LyricPresets.mist.copyWith(showTranslation: true)`. Each view can change this setting without affecting other views that share the same controller.

The other three styles use camera motion. **Spatial** tints the star field with the current cover. **Afterglow** sets serif lyrics over a sunset at sea with lines off by default. **Prism** pairs bold lyrics with refracted light and shows lines without glowing dots.

In the preview, lines fill the card behind the labels. In full screen, lyrics and lines travel to the screen edges. The active lyric settles between the header and playback controls. When enabled, lines extend as the first lyric enters from the right. Pausing or switching views preserves the animation. The lines retract when the song ends.

Mist keeps the final lyric visible until playback finishes, then fades it out. Camera presets move it off to the left after the final word by default. In single-line mode, choose **Layout → Hold last line** or set [`holdLastLine: true`](doc/api.md#保留末句) to keep it on screen through the outro. Word highlighting follows the original timing.

To add camera motion to Cinema, set `camera` to `const LyricCamera.spatial()`. Use `LyricView` as the body of your `Scaffold`. Overlay the controls in `sceneBuilder` and reserve reading space with vertical preset padding. To extend only the lines across the screen, constrain the supplied `lyrics` widget separately.

```dart
LyricView(
  controller: controller,
  preset: LyricPresets.cinema.copyWith(
    camera: const LyricCamera.spatial(),
    padding: const EdgeInsets.fromLTRB(28, 56, 28, 144),
  ),
  sceneBuilder: (context, lyrics) => Stack(
    fit: StackFit.expand,
    children: [
      lyrics,
      SafeArea(child: Align(alignment: Alignment.bottomCenter, child: controls)),
    ],
  ),
)
```

Use **Motion → Spatial lines** to adjust [color, thickness, opacity and lights](doc/api.md#lyriccamera). Tap the sparkles in the player’s top-right corner to hide the lines while keeping the camera motion and your settings. In your app, set `showLines` to `false`.

```dart
final textOnly = LyricPresets.cinema.copyWith(
  camera: const LyricCamera.spatial(showLines: false),
);
```

### Roll one lyric at a time

Studio’s **Reel** defaults to **Active line only**. The current lyric rests flat. When the next lyric starts, each lyric rolls with its wrapped lines and translation. In **Motion → Single-line roll → Cylinder curvature**, increase the default 100% (`LyricEdgeTransform(cylinderCurvature: 1)`) for stronger vertical compression or set it to 0% to turn off the roll.

Adjust **Enter duration** and **Exit duration** to change the speed. Reel uses 440 ms for both. Increase **Layout → Line spacing** for more room between the two lyrics as they turn. See the [Dart example](doc/api.md#3d-变换).

### Customize scrolling presets

On any scrolling preset, [`edgeTransform`](doc/api.md#3d-变换) lets you tilt the entire lyric view around its vertical centerline. Every line, translation and countdown shares the same `rotateY` angle. X and Z rotation, horizontal offset and scale vary with each line’s distance from the anchor.

Switch Reel to **Layout → Multiline list** to wrap the entire list around a horizontal cylinder. Text and gaps compress near the top and bottom. In **Motion → 3D transform**, 100% curvature matches the cylinder diameter to the view height.

For two other perspectives, try **Vanishing Point**, which tilts the entire list and staggers the rows as they scroll, or **Silk Fan**, which spreads the lyrics out from the right.

This example applies Studio’s Curved 3D transform to Moss. Lines above and below the anchor tilt, shrink and shift left. The second version brings the left side closer with a 35° tilt and turns off in-plane rotation.

```dart
final curve = LyricPresets.moss.copyWith(
  edgeTransform: const LyricEdgeTransform(rotateZ: 13, offsetX: -28, scale: .68),
);
final tilted = curve.copyWith(
  edgeTransform: curve.edgeTransform.copyWith(rotateY: 35, rotateZ: 0),
);
```

Use `const LyricEdgeTransform()` to clear all 3D transforms. Single-line mode uses only `cylinderCurvature`. Reduced motion disables 3D transforms and the camera.

In a wide landscape preview, Vinyl keeps the record beside the lyrics. Other scrolling presets with `edgeTransform` enabled start with artwork, title and artist on the left and lyrics on the right. Swapping sides reverses `rotateY`, `rotateZ` and `offsetX` in the preview only. Your draft and exported code stay unchanged. Songs without artwork skip the split view. In your app, supply your own artwork and background.

You can also use `copyWith` to add a spring transition to Aurora, place the current line 40% down the view and resume following five seconds after scrolling stops.

```dart
final myPreset = LyricPresets.aurora.copyWith(
  lineTransition: LyricLineTransitions.spring,
  activeAnchor: const LyricAnchor.fraction(
    .4,
    target: LyricAnchorTarget.mainText,
  ),
  resumeDelay: const Duration(seconds: 5),
);
```

To try it, replace `preset: LyricPresets.appleMusic` in the quick start with `preset: myPreset`. The API guide covers [preset options](doc/api.md#lyricpreset), [line transitions](doc/api.md#播放切句与效果组合) and [custom selection controls](doc/api.md#builder-上下文).

## Lyric formats and timing

**flutter_lyric 4.2.0** automatically detects nine formats by default, including LRC, Enhanced LRC, ESLRC, SPL, QRC, YRC, plain-text KRC, LYS and LYL. You can also enable TTML.

Load lyrics with `controller.load(text, translation: translationLrc)`. To read the text, translations and word timings without creating a view, use `LyricDocument.parse`.

```dart
final document = LyricDocument.parse(
  '[4000,4000]我们(4000,1000)追着(5000,1000)月光(6000,2000)',
  translation: '[00:04]We chase the moonlight',
);
final words = document.lines.single.words!;
// The last word, 月光 (moonlight), starts at 6 seconds and lasts 2 seconds.
assert(words.last.start == const Duration(seconds: 6));
```

Embedded word timings take priority. For plain LRC, `appleMusic` and `pulse` simulate word timing by default. The estimates only affect the view and leave the lyric document unchanged.

### Enable TTML or select a parser

If your input may include TTML, pass `LyricParser.withTtml()` to detect all ten formats for that call.

```dart
controller.load(text, parser: LyricParser.withTtml());
```

For a known TTML source, use `TtmlParser()`. Pub resolves `xml` even if you never enable TTML. If your app uses neither TTML nor XML elsewhere, release builds can [discard the unused parser code](doc/ttml_size.md).

Plain LRC lines with identical timestamps stay separate by default. If the second line is a translation, use `SplParser()` to pair them. See the [format detection rules](doc/api.md#文档与解析) for more examples.

### Count down intros and interludes

All built-in presets show three dots that fade out one by one before the next line begins. In plain LRC, use a timestamp with no text to mark the start of an interlude. Here the vocals stop at 12 seconds and resume at 22 seconds.

```text
[00:08]Through city after city
[00:12]
[00:22]We wait for dawn by the sea
```

The dots stay hidden when the gap is shorter than `dotDuration` (three seconds by default). If the lyrics begin with credits, pass `vocalStart` when loading them to mark when the singing starts. To turn off the countdown, set `countdown: const LyricCountdown.none()` in the preset’s `copyWith`. See [countdown options](doc/api.md#lyriccountdown).

## Examples and documentation

- [Run Lyric Studio locally](example/README.md) (requires Dart 3.8.1 or later)
- [API guide (Chinese)](doc/api.md) · [Migration guide](doc/migration.md) · [Changelog](CHANGELOG.md)
- [Rendering performance and benchmarks (Chinese)](doc/apple_music_performance.md) · [Report an issue](https://github.com/ozyl/flutter_lyric/issues)

## License

[MIT](LICENSE)
