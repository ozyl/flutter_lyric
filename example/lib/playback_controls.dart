// @dart=3.8

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'demo_presets.dart';
import 'demo_songs.dart';
import 'mist_backdrop.dart';
import 'player_track.dart';
import 'studio_localizations.dart';

/// Style the host's existing transport without subscribing the lyric stage
/// to the audio position stream. Only immersive Mist needs the beam clock.
class PlayerPanel extends InheritedWidget {
  const PlayerPanel({
    super.key,
    required this.demo,
    required this.jade,
    required this.compact,
    this.underCover = false,
    this.immersiveController,
    required super.child,
  });

  final DemoPreset demo;
  final bool jade;
  final bool compact;
  final bool underCover;
  final LyricController? immersiveController;

  EdgeInsets get padding {
    if (immersiveController != null || underCover) return EdgeInsets.zero;
    return compact
        ? const EdgeInsets.fromLTRB(16, 6, 16, 10)
        : const EdgeInsets.fromLTRB(24, 14, 24, 20);
  }

  @override
  bool updateShouldNotify(PlayerPanel oldWidget) =>
      oldWidget.demo != demo ||
      oldWidget.jade != jade ||
      oldWidget.compact != compact ||
      oldWidget.underCover != underCover ||
      oldWidget.immersiveController != immersiveController;
}

class PlaybackControls extends StatefulWidget {
  const PlaybackControls({
    super.key,
    required this.position,
    required this.duration,
    required this.playing,
    required this.onPlay,
    required this.onSeek,
    this.song = beWhatYouWannaBe,
    this.songs = demoSongs,
    this.onSongSelected,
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
  final List<DemoSong> songs;
  final ValueChanged<DemoSong>? onSongSelected;

  static const immersiveInset = 24.0;

  static bool singleRow(double width, {required bool compact}) =>
      width >= (compact ? 330 : 480);

  // The camera fills the stage. Reserve the scaled song title and artist,
  // a progress (or retry) row and, on phones, a separate row of buttons.
  static double cameraInset(
    BuildContext context,
    double width, {
    required bool compact,
  }) {
    final scale = MediaQuery.textScalerOf(context);
    final title = scale.scale(compact ? 14 : 18);
    final artist = scale.scale(compact ? 11 : 12);
    final song = math.max(kMinInteractiveDimension, (title + artist) * 1.2 + 3);
    final gap = compact ? 0.0 : 6.0;
    final buttons = singleRow(width, compact: compact)
        ? 0.0
        : (compact ? 48.0 : 56.0) + gap;
    return song + gap + kMinInteractiveDimension + buttons + 8;
  }

  @override
  State<PlaybackControls> createState() => _PlaybackControlsState();
}

class _PlaybackControlsState extends State<PlaybackControls> {
  double? _drag;
  double get _max => widget.duration.inMilliseconds.toDouble();
  bool get _ready => !widget.loading && widget.error == null && _max > 0;
  double get _position => (_drag ?? widget.position.inMilliseconds.toDouble())
      .clamp(0.0, _max > 0 ? _max : 1.0);

  String _time(Duration value) =>
      '${value.inMinutes.toString().padLeft(2, '0')}:${(value.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final panel = context.dependOnInheritedWidgetOfExactType<PlayerPanel>();
    final demo = panel?.demo ?? demoPresets.first;
    final underCover = panel?.underCover ?? false;
    final immersive = panel?.immersiveController != null;
    final compact = panel?.compact ?? false;
    final accent = panel?.jade == true ? mistJade : demo.accent;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: panel == null ? demo.background.last : null,
        gradient: panel == null || immersive || underCover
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
              constraints: BoxConstraints(maxWidth: underCover ? 320 : 820),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final wide =
                      !underCover &&
                      PlaybackControls.singleRow(
                        constraints.maxWidth,
                        compact: compact,
                      );
                  final song = _songSelector(
                    demo,
                    accent,
                    wide: wide,
                    compact: compact,
                    underCover: underCover,
                  );
                  final transport = _transport(
                    demo,
                    accent,
                    wide: wide,
                    compact: compact,
                  );
                  final progress = widget.error == null
                      ? _progress(
                          demo,
                          accent,
                          panel,
                          wide: wide,
                          compact: compact,
                        )
                      : _error(accent);
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: compact ? 0 : 6,
                    children: [
                      if (wide)
                        Row(
                          children: [
                            Expanded(child: song),
                            const SizedBox(width: 12),
                            transport,
                          ],
                        )
                      else
                        song,
                      progress,
                      if (!wide) transport,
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

  Widget _songSelector(
    DemoPreset demo,
    Color accent, {
    required bool wide,
    required bool compact,
    required bool underCover,
  }) {
    final art = underCover ? PlayerArt.none : demo.player.art;
    final align = underCover
        ? TextAlign.center
        : wide || art != PlayerArt.none
        ? TextAlign.start
        : demo.preset.textAlign;
    final centered = align == TextAlign.center;
    final end = align == TextAlign.end;
    final type = demo.preset.textStyle.merge(demo.preset.activeTextStyle);
    final size = compact ? 36.0 : 48.0;
    final showMenu = widget.onSongSelected != null;
    return PopupMenuButton<DemoSong>(
      key: const ValueKey('song-selector'),
      tooltip: context.tr('Switch song', '切换歌曲'),
      enabled: !widget.loading && showMenu,
      initialValue: widget.song,
      onSelected: widget.onSongSelected,
      itemBuilder: (_) => [
        for (final song in widget.songs)
          PopupMenuItem(
            key: ValueKey('song-${song.id}'),
            value: song,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(song.title),
              subtitle: Text(song.artist),
              trailing: song == widget.song
                  ? const Icon(Icons.check_rounded)
                  : null,
            ),
          ),
      ],
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            if (art != PlayerArt.none) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(
                  art == PlayerArt.disc ? size / 2 : 8,
                ),
                child: widget.song.coverAsset != null
                    ? Image.asset(
                        widget.song.coverAsset!,
                        width: size,
                        height: size,
                        fit: BoxFit.cover,
                      )
                    : Container(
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
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (centered && showMenu) const SizedBox(width: 22),
                      Flexible(
                        child: Text(
                          widget.song.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: art == PlayerArt.none
                                ? accent
                                : Colors.white,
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
                      ),
                      if (showMenu) ...[
                        const SizedBox(width: 4),
                        Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color: accent,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    widget.song.artist,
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
    Color accent,
    PlayerPanel? panel, {
    required bool wide,
    required bool compact,
  }) {
    final track = demo.player.track;
    final fine = track == ProgressTrack.fine;
    final beamController = panel?.jade == true
        ? panel?.immersiveController
        : null;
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
          activeTrackColor: demo.isMist
              ? accent.withValues(alpha: .66)
              : accent,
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
    if (!demo.isMist) {
      return Row(
        spacing: 6,
        children: [
          time,
          Expanded(child: slider),
          total,
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            if (_ready && beamController != null)
              Positioned(
                left: -PlaybackControls.immersiveInset,
                right: -PlaybackControls.immersiveInset,
                bottom: height / 2,
                height: MediaQuery.sizeOf(context).height * .58,
                child: MistBeam(
                  controller: beamController,
                  jade: true,
                  duration: widget.duration,
                  trackInset: trackInset + PlaybackControls.immersiveInset,
                  fraction: _drag == null ? null : _position / _max,
                ),
              ),
            slider,
          ],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [time, total],
        ),
      ],
    );
  }

  Widget _error(Color accent) => Row(
    children: [
      Expanded(
        child: Text(
          widget.error!,
          style: const TextStyle(fontSize: 12, color: Color(0xFFFFC6B7)),
        ),
      ),
      TextButton(
        onPressed: widget.onRetry,
        style: TextButton.styleFrom(foregroundColor: accent),
        child: Text(context.tr('Retry', '重试')),
      ),
    ],
  );
}
