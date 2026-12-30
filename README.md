# flutter_lyric

**English** · [简体中文](README.zh-CN.md)

[![pub.dev](https://img.shields.io/pub/v/flutter_lyric.svg)](https://pub.dev/packages/flutter_lyric)
[![MIT license](https://img.shields.io/github/license/ozyl/flutter_lyric)](LICENSE)

Add synchronized lyrics to your Flutter music player. Highlight words as they’re sung, show translations, and count down to the next line. Listeners can scroll through the lyrics and tap a line to jump to it.

[**Try Lyric Studio**](https://ozyl.github.io/flutter_lyric/) · [Quick start](#quick-start) · [Connect a player](#connect-a-player) · [API guide (Chinese)](doc/api.md) · [Migration guide](doc/migration.md)

[![Three views of the same lyrics and translation. Apple Music brings the current line into focus, Aurora centers it with a gradient highlight, and Cinema shows just the current line and its translation.](doc/images/lyric-presets.webp)](https://ozyl.github.io/flutter_lyric/)

Lyric Studio follows your system language. The top-right menu lets you switch between English and Simplified Chinese. Compare **Original word timing** with **Plain LRC**, adjust a preset, then click **Copy config** to paste the Dart code into your app.

## Quick start

Add the dependency to `pubspec.yaml` and run `flutter pub get`. The library requires Flutter 3.10 or later and Dart 3.0 or later.

```yaml
dependencies:
  flutter_lyric: ^5.0.0
```

Upgrading from 4.x? To use Dart 3 syntax in your app, set the [`environment.sdk` lower bound](doc/migration.md#upgrading-to-500) to at least `3.0.0` before running `flutter pub get`.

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

The library includes three presets. The default is `LyricPresets.aurora`. All use light text, so provide a dark background. Give `LyricView` a bounded width and height. Inside a `Column`, you can wrap it in `Expanded`.

| Preset | Appearance and motion |
| --- | --- |
| `LyricPresets.aurora` | Centered lyrics with a mint-to-lilac gradient highlight and a subtle size change on each new line |
| [`LyricPresets.appleMusic`](doc/api.md#apple-music-预设) | Staggered scrolling and a gentle lift on each word. Blur clears while browsing. |
| `LyricPresets.cinema` | Crossfades between lines, showing only the current line and its translation. Interaction is off by default. |

[Lyric Studio](example/README.md) includes [17 additional styles](example/lib/demo_presets.dart) for a total of 20 styles and [18 line transitions](doc/api.md#独立切句预设). **Copy config** exports a built-in preset by name with any edits, or a standalone `LyricPreset` constructor for an example style. Your app supplies the background.

For Moss, Cascade, Pulse, Drift or Mist, you can also copy [example_presets.dart](example/lib/example_presets.dart) into your app. See [preset migration](doc/migration.md#built-in-presets) to upgrade an older style or restore Aurora’s curved transition.

If you used `AppleMusicLyricView`, switch to `LyricView(controller: controller, preset: LyricPresets.appleMusic)`. The [Apple Music migration guide](doc/migration.md#apple-music) maps custom `AppleMusicLyricStyle` options to the new groups.

In 5.0, presets group text, layout, motion, visual effects and interaction settings. Use `effects` for [spatial motion and curved lists](doc/api.md#3d-变换). See the [field mapping](doc/migration.md#preset-fields-in-50) when upgrading.

```dart
const cinema = LyricPresets.cinema;
final spatial = cinema.copyWith(
  effects: cinema.effects.copyWith(camera: const LyricCamera.spatial()),
  holdLastLine: true,
);
const curved = LyricPreset(
  effects: LyricEffectsConfig(
    edgeTransform: LyricEdgeTransform(rotateZ: 13, offsetX: -28, scale: .68),
  ),
);
```

Use `copyWith` to fine-tune a preset. This example places Aurora’s current line 40% down the view and resumes following five seconds after scrolling stops.

```dart
const base = LyricPresets.aurora;
final myPreset = base.copyWith(
  layout: base.layout.copyWith(
    activeAnchor: const LyricAnchor.fraction(
      .4,
      target: LyricAnchorTarget.mainText,
    ),
  ),
  interaction: base.interaction.copyWith(resumeDelay: const Duration(seconds: 5)),
);
```

To try it, replace `preset: LyricPresets.appleMusic` in the quick start with `preset: myPreset`. The API guide covers [preset options](doc/api.md#lyricpreset), [line transitions](doc/api.md#播放切句与效果组合) and [custom selection controls](doc/api.md#builder-上下文).

## Lyric formats and timing

By default, flutter_lyric detects nine formats. It supports LRC, Enhanced LRC, ESLRC, SPL, QRC, YRC, plain-text KRC, LYS and LYL. You can also enable TTML for Apple Music and AMLL lyrics.

Load lyrics with `controller.load(text, translation: translationLrc)`. Matching external translations take priority over embedded ones. To read the text, translations and word timings without creating a view, use `LyricDocument.parse`.

```dart
final document = LyricDocument.parse(
  '[4000,4000]我们(4000,1000)追着(5000,1000)月光(6000,2000)',
  translation: '[00:04]We chase the moonlight',
);
final words = document.lines.single.words!;
// The last word, 月光 (moonlight), starts at 6 seconds and lasts 2 seconds.
assert(words.last.start == const Duration(seconds: 6));
```

Embedded word timings take priority. For plain LRC, the Apple Music preset and Studio’s Pulse style simulate word timing by default. The estimates only affect the view and leave the lyric document unchanged.

### Enable TTML or select a parser

If your input may include TTML, pass `LyricParser.withTtml()` to detect all ten formats for that call.

```dart
controller.load(text, parser: LyricParser.withTtml());
```

For TTML alone, use `TtmlParser()`. Pub resolves `xml` even if you never enable TTML. If your app uses neither TTML nor XML elsewhere, release builds can [discard the unused parser code](doc/ttml_size.md).

Plain LRC lines with identical timestamps stay separate by default. If the second line is a translation, use `SplParser()` to pair them. See the [format detection rules](doc/migration.md#format-detection) for mixed files and TTML timing.

### Count down intros and interludes

The built-in presets preview the next lyric as soon as a long intro or interlude begins. Before playback, only the lyrics appear. Once playback starts, lists also show three dots that pulse while waiting and dim from right to left over the last three seconds. Single-line views hide the dots by default. Set `showDotsInActiveLine: true` in the countdown to show them.

In plain LRC, use a timestamp with no text to mark the start of an interlude. Here the next line appears at 12 seconds and starts highlighting at 22 seconds.

```text
[00:08]Through city after city
[00:12]
[00:22]We wait for dawn by the sea
```

Gaps shorter than `dotDuration` (three seconds by default) skip the preview. If the lyrics begin with credits, pass `vocalStart` when loading them to keep the credits on screen until the final countdown. To disable both previews and dots, set `countdown: const LyricCountdown.none()` in the preset’s `copyWith`. See [countdown options](doc/api.md#lyriccountdown).

## Examples and documentation

- [Run Lyric Studio locally](example/README.md#run-and-test) (recommended Flutter 3.44.9)
- [API guide (Chinese)](doc/api.md) · [Migration guide](doc/migration.md) · [Changelog](CHANGELOG.md)
- [Rendering performance and benchmarks (Chinese)](doc/apple_music_performance.md) · [Report an issue](https://github.com/ozyl/flutter_lyric/issues)

## License

The software is licensed under [MIT](LICENSE). See the [demo track notes](example/README.md#demo-track) for the audio and lyrics.
