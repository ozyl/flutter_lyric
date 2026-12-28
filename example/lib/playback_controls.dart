// @dart=3.8

import 'package:flutter/material.dart';
import 'demo_presets.dart';
import 'demo_songs.dart';
import 'player_track.dart';
import 'studio_localizations.dart';

/// Style the host's transport without rebuilding the lyric stage on each tick.
class PlayerPanel extends InheritedWidget {
  const PlayerPanel({
    super.key,
    required this.demo,
    required this.compact,
    required super.child,
  });

  final DemoPreset demo;
  final bool compact;

  EdgeInsets get padding {
    return compact
        ? const EdgeInsets.fromLTRB(16, 6, 16, 10)
        : const EdgeInsets.fromLTRB(24, 14, 24, 20);
  }

  @override
  bool updateShouldNotify(PlayerPanel oldWidget) =>
      oldWidget.demo != demo || oldWidget.compact != compact;
}

class PlaybackControls extends StatefulWidget {
  const PlaybackControls({
    super.key,
    required this.position,
    required this.duration,
    required this.playing,
    required this.onPlay,
    required this.onSeek,
    this.song = beyondTheMirror,
    this.loading = false,
    this.error,
    this.onRetry,
  });
  final Duration position;
  final Duration duration;
  final bool playing;
  final bool loading;
  final String? error;
  final VoidCallback onPlay;
  final ValueChanged<Duration> onSeek;
  final VoidCallback? onRetry;
  final DemoSong song;

  @override
  State<PlaybackControls> createState() => _PlaybackControlsState();
}

class _PlaybackControlsState extends State<PlaybackControls> {
  double? _drag;
  double get _max => widget.duration.inMilliseconds.toDouble();
  bool get _ready => !widget.loading && widget.error == null && _max > 0;
  double get _position => (_drag ?? widget.position.inMilliseconds.toDouble())
      .clamp(0.0, _max > 0 ? _max : 1.0);

  @override
  void didUpdateWidget(PlaybackControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    // An error can remove the slider before it delivers onChangeEnd.
    if (!_ready) _drag = null;
  }

  String _time(Duration value) =>
      '${value.inMinutes.toString().padLeft(2, '0')}:${(value.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final panel = context.dependOnInheritedWidgetOfExactType<PlayerPanel>();
    final demo = panel?.demo ?? demoPresets.first;
    final compact = panel?.compact ?? false;
    final accent = demo.accent;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: panel == null ? demo.background.last : null,
        gradient: panel == null
            ? null
            : const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Color(0x2E090A14)],
              ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: panel?.padding ?? const EdgeInsets.all(16),
          child: Align(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= (compact ? 330 : 480);
                  final song = _songDetails(
                    demo,
                    accent,
                    wide: wide,
                    compact: compact,
                  );
                  final transport = _transport(
                    demo,
                    accent,
                    wide: wide,
                    compact: compact,
                  );
                  final progress = widget.error == null
                      ? _progress(demo, accent, wide: wide, compact: compact)
                      : _error(accent, wide: wide);
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: compact ? 0 : 6,
                    children: [
                      Row(
                        children: [
                          Expanded(child: song),
                          if (wide) ...[const SizedBox(width: 12), transport],
                        ],
                      ),
                      progress,
                      if (!wide && widget.error == null) transport,
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _songDetails(
    DemoPreset demo,
    Color accent, {
    required bool wide,
    required bool compact,
  }) {
    final art = demo.player.art;
    final align = wide || art != PlayerArt.none
        ? TextAlign.start
        : demo.preset.textAlign;
    final centered = align == TextAlign.center;
    final end = align == TextAlign.end;
    final type = demo.preset.textStyle.merge(demo.preset.activeTextStyle);
    final size = compact ? 36.0 : 48.0;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          if (art != PlayerArt.none) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(
                art == PlayerArt.disc ? size / 2 : 8,
              ),
              child: Container(
                width: size,
                height: size,
                color: Colors.white12,
                child: Icon(Icons.music_note_rounded, color: accent),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: centered
                  ? CrossAxisAlignment.center
                  : end
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                Text(
                  widget.song.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: art == PlayerArt.none ? accent : Colors.white,
                    fontSize: compact
                        ? 14
                        : type.fontFamily == 'monospace'
                        ? 15
                        : 18,
                    fontWeight: type.fontWeight ?? FontWeight.w600,
                    fontFamily: type.fontFamily,
                    fontStyle: type.fontStyle,
                    letterSpacing: type.letterSpacing,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  widget.song.artist.of(context),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: compact ? 11 : 12,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _transport(
    DemoPreset demo,
    Color accent, {
    required bool wide,
    required bool compact,
  }) {
    final button = demo.player.button;
    final plain = button == PlayButton.plain;
    final outline = button == PlayButton.outline;
    final size = compact || wide ? 48.0 : 56.0;
    final radius = BorderRadius.circular(
      button == PlayButton.tile ? 10 : size / 2,
    );
    final ink = plain
        ? Colors.white
        : outline
        ? accent
        : demo.background.last;
    Widget skip(int seconds) => IconButton(
      tooltip: seconds < 0
          ? context.tr('Back 10 seconds', '后退 10 秒')
          : context.tr('Forward 10 seconds', '前进 10 秒'),
      color: Color.lerp(accent, Colors.white, .55),
      disabledColor: Colors.white30,
      onPressed: _ready
          ? () => widget.onSeek(
              Duration(
                milliseconds: (_position + seconds * 1000)
                    .clamp(0, _max)
                    .round(),
              ),
            )
          : null,
      icon: Icon(
        seconds < 0 ? Icons.replay_10_rounded : Icons.forward_10_rounded,
        size: compact ? 22 : 26,
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: wide ? (compact ? 0 : 8) : 16,
      children: [
        skip(-10),
        Ink(
          decoration: BoxDecoration(
            color: plain || outline ? null : (_ready ? accent : Colors.white12),
            gradient: plain || outline || !_ready
                ? null
                : demo.preset.highlight.gradient,
            border: outline
                ? Border.all(
                    color: _ready ? accent : Colors.white30,
                    width: 1.5,
                  )
                : null,
            borderRadius: radius,
            boxShadow: button == PlayButton.glow && _ready
                ? [
                    BoxShadow(
                      color: accent.withValues(alpha: .36),
                      blurRadius: 20,
                    ),
                  ]
                : null,
          ),
          child: IconButton(
            tooltip: widget.loading
                ? context.tr('Loading audio', '正在加载音频')
                : widget.playing
                ? context.tr('Pause', '暂停')
                : context.tr('Play', '播放'),
            onPressed: _ready ? widget.onPlay : null,
            style: IconButton.styleFrom(
              fixedSize: Size.square(size),
              padding: EdgeInsets.zero,
              shape: RoundedRectangleBorder(borderRadius: radius),
              foregroundColor: ink,
              disabledForegroundColor: Colors.white38,
              iconSize: plain ? size * .8 : size * .58,
            ),
            icon: widget.loading
                ? SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: accent,
                    ),
                  )
                : Icon(
                    widget.playing
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                  ),
          ),
        ),
        skip(10),
      ],
    );
  }

  Widget _progress(
    DemoPreset demo,
    Color accent, {
    required bool wide,
    required bool compact,
  }) {
    final track = demo.player.track;
    final fine = track == ProgressTrack.fine;
    final gradient = demo.preset.highlight.gradient;
    const trackInset = 6.0;
    final height = compact || wide ? 32.0 : 40.0;
    final timeStyle = TextStyle(
      fontSize: compact ? 10 : 11,
      color: Colors.white70,
      fontFamily: demo.preset.textStyle.fontFamily == 'monospace'
          ? 'monospace'
          : null,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final time = Text(
      _time(Duration(milliseconds: _position.round())),
      style: timeStyle,
    );
    final total = Text(_time(widget.duration), style: timeStyle);
    final slider = SizedBox(
      height: height,
      child: SliderTheme(
        data: SliderTheme.of(context).copyWith(
          trackHeight: fine ? 1.5 : 4,
          trackShape: PlayerTrack(track, gradient),
          activeTrackColor: accent,
          inactiveTrackColor: Colors.white24,
          thumbColor: gradient?.colors.last ?? accent,
          thumbShape: RoundSliderThumbShape(
            enabledThumbRadius: fine ? 4.5 : 5,
            elevation: 0,
            pressedElevation: 0,
          ),
          overlayColor: accent.withValues(alpha: .14),
          overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
        ),
        child: Slider(
          key: const ValueKey('playback-slider'),
          padding: const EdgeInsets.symmetric(horizontal: trackInset),
          value: _position,
          max: _max > 0 ? _max : 1,
          semanticFormatterCallback: (v) =>
              _time(Duration(milliseconds: v.round())),
          onChangeStart: _ready ? (v) => setState(() => _drag = v) : null,
          onChanged: _ready ? (v) => setState(() => _drag = v) : null,
          onChangeEnd: _ready
              ? (v) {
                  widget.onSeek(Duration(milliseconds: v.round()));
                  setState(() => _drag = null);
                }
              : null,
        ),
      ),
    );
    return Row(
      // Keep the active gesture on this row when the transport moves beside
      // the song title at the wide layout breakpoint.
      key: const ValueKey('playback-progress'),
      spacing: 6,
      children: [
        time,
        Expanded(child: slider),
        total,
      ],
    );
  }

  Widget _error(Color accent, {required bool wide}) {
    final message = Tooltip(
      message: widget.error!,
      excludeFromSemantics: true,
      child: Text(
        widget.error!,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: wide ? TextAlign.start : TextAlign.center,
        style: const TextStyle(fontSize: 12, color: Color(0xFFFFC6B7)),
      ),
    );
    final retry = TextButton(
      onPressed: widget.onRetry,
      style: TextButton.styleFrom(foregroundColor: accent),
      child: Text(context.tr('Retry', '重试')),
    );
    // On phones the retry action replaces the disabled transport row.
    return wide
        ? Row(
            children: [
              Expanded(child: message),
              retry,
            ],
          )
        : Column(mainAxisSize: MainAxisSize.min, children: [message, retry]);
  }
}
