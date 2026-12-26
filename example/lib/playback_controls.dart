// @dart=3.8

import 'package:flutter/material.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'demo_songs.dart';
import 'mist_backdrop.dart';
import 'studio_localizations.dart';
import 'studio_theme.dart';

/// The transport is supplied by the audio host. Give only the immersive
/// Mist instance access to the scene's playback clock and palette.
class MistTransport extends InheritedWidget {
  const MistTransport({
    super.key,
    required this.controller,
    required this.jade,
    required super.child,
  });

  final LyricController controller;
  final bool jade;

  @override
  bool updateShouldNotify(MistTransport oldWidget) =>
      oldWidget.controller != controller || oldWidget.jade != jade;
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

  @override
  State<PlaybackControls> createState() => _PlaybackControlsState();
}

class _PlaybackControlsState extends State<PlaybackControls> {
  double? _drag;
  String _time(Duration value) =>
      '${value.inMinutes.toString().padLeft(2, '0')}:${(value.inSeconds % 60).toString().padLeft(2, '0')}';
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final mist = context.dependOnInheritedWidgetOfExactType<MistTransport>();
    final accent = Theme.of(context).colorScheme.primary;
    final muted = dark ? Colors.white70 : studioMuted;
    final timeStyle = TextStyle(
      fontSize: dark ? 11 : 10,
      color: muted,
      fontFamily: 'monospace',
    );
    final max = widget.duration.inMilliseconds.toDouble();
    final ready = !widget.loading && widget.error == null && max > 0;
    final position = (_drag ?? widget.position.inMilliseconds.toDouble()).clamp(
      0.0,
      max > 0 ? max : 1.0,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 600;
        final singleRow = PlaybackControls.singleRow(
          constraints.maxWidth,
          compact: dark && MediaQuery.sizeOf(context).height < 480,
        );
        final stacked = dark && !singleRow;
        final coverSize = stacked ? 50.0 : 42.0;
        final transport = Row(
          mainAxisSize: MainAxisSize.min,
          spacing: stacked
              ? 22
              : dark
              ? 8
              : 0,
          children: [
            IconButton(
              tooltip: context.tr('Back 10 seconds', '后退 10 秒'),
              color: dark ? Colors.white : null,
              onPressed: ready
                  ? () => widget.onSeek(
                      Duration(
                        milliseconds: (position - 10000).clamp(0, max).round(),
                      ),
                    )
                  : null,
              icon: Icon(Icons.replay_10_rounded, size: dark ? 26 : 22),
            ),
            IconButton.filled(
              tooltip: widget.loading
                  ? context.tr('Loading audio', '正在加载音频')
                  : widget.playing
                  ? context.tr('Pause', '暂停')
                  : context.tr('Play', '播放'),
              onPressed: ready ? widget.onPlay : null,
              style: IconButton.styleFrom(
                backgroundColor: mist != null
                    ? Colors.transparent
                    : dark
                    ? accent
                    : studioInk,
                foregroundColor: dark && mist == null
                    ? const Color(0xFF071B2F)
                    : Colors.white,
                minimumSize: dark ? Size.square(stacked ? 58 : 48) : null,
                iconSize: mist != null
                    ? 36
                    : dark
                    ? 30
                    : null,
              ),
              icon: widget.loading
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: dark ? Colors.white : null,
                      ),
                    )
                  : Icon(
                      widget.playing
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                    ),
            ),
            IconButton(
              tooltip: context.tr('Forward 10 seconds', '前进 10 秒'),
              color: dark ? Colors.white : null,
              onPressed: ready
                  ? () => widget.onSeek(
                      Duration(
                        milliseconds: (position + 10000).clamp(0, max).round(),
                      ),
                    )
                  : null,
              icon: Icon(Icons.forward_10_rounded, size: dark ? 26 : 22),
            ),
          ],
        );
        final track = Row(
          children: [
            if (mist == null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: widget.song.coverAsset != null
                    ? Image.asset(
                        widget.song.coverAsset!,
                        width: coverSize,
                        height: coverSize,
                        fit: BoxFit.cover,
                      )
                    : Container(
                        width: coverSize,
                        height: coverSize,
                        color: dark ? Colors.white12 : studioInk,
                        child: const Icon(
                          Icons.music_note_rounded,
                          color: Colors.white,
                        ),
                      ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: dark ? Colors.white : null,
                      fontSize: dark ? 16 : 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.song.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: dark ? 12 : 10, color: muted),
                  ),
                ],
              ),
            ),
            if (widget.onSongSelected != null)
              Icon(Icons.unfold_more_rounded, size: 18, color: muted),
          ],
        );
        final songSelector = PopupMenuButton<DemoSong>(
          key: const ValueKey('song-selector'),
          tooltip: context.tr('Switch song', '切换歌曲'),
          enabled: !widget.loading && widget.onSongSelected != null,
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
                      ? Icon(
                          Icons.check_rounded,
                          color: dark ? accent : studioAccent,
                        )
                      : null,
                ),
              ),
          ],
          child: track,
        );
        final time = Text(
          _time(Duration(milliseconds: position.round())),
          style: timeStyle,
        );
        final total = Text(_time(widget.duration), style: timeStyle);
        const trackInset = 6.0;
        final sliderHeight = stacked ? 40.0 : 28.0;
        final slider = SizedBox(
          height: sliderHeight,
          child: Slider(
            key: const ValueKey('playback-slider'),
            padding: mist == null
                ? null
                : const EdgeInsets.symmetric(horizontal: trackInset),
            value: position,
            max: max > 0 ? max : 1,
            semanticFormatterCallback: (v) =>
                _time(Duration(milliseconds: v.round())),
            onChangeStart: ready ? (v) => setState(() => _drag = v) : null,
            onChanged: ready ? (v) => setState(() => _drag = v) : null,
            onChangeEnd: ready
                ? (v) {
                    widget.onSeek(Duration(milliseconds: v.round()));
                    setState(() => _drag = null);
                  }
                : null,
          ),
        );
        final progress = mist == null
            ? Row(
                children: [
                  time,
                  Expanded(child: slider),
                  total,
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // Anchor the cone to the actual track, even while the
                      // user scrubs without committing a seek to the player.
                      if (ready && mist.jade)
                        Positioned(
                          left: -PlaybackControls.immersiveInset,
                          right: -PlaybackControls.immersiveInset,
                          bottom: sliderHeight / 2,
                          height: MediaQuery.sizeOf(context).height * .58,
                          child: MistBeam(
                            controller: mist.controller,
                            jade: true,
                            duration: widget.duration,
                            trackInset:
                                trackInset + PlaybackControls.immersiveInset,
                            fraction: _drag == null ? null : position / max,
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
        final controls = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!singleRow) ...[
              songSelector,
              if (!dark) ...[
                const SizedBox(height: 6),
                Center(child: transport),
              ],
            ] else
              Row(
                children: [
                  Expanded(child: songSelector),
                  if (wide) const SizedBox(width: 16),
                  transport,
                ],
              ),
            const SizedBox(height: 6),
            if (widget.error == null)
              progress
            else
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.error!,
                      style: TextStyle(
                        fontSize: 11,
                        color: dark
                            ? const Color(0xFFFFBCAB)
                            : Colors.deepOrange,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: widget.onRetry,
                    child: Text(context.tr('Retry', '重试')),
                  ),
                ],
              ),
            if (stacked) ...[
              const SizedBox(height: 6),
              Center(child: transport),
            ],
          ],
        );
        if (dark) {
          return SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: mist == null ? 2 : 1.5,
              trackShape: mist == null
                  ? null
                  : const RectangularSliderTrackShape(),
              activeTrackColor: mist == null
                  ? accent
                  : accent.withValues(alpha: .66),
              inactiveTrackColor: mist == null
                  ? Colors.white24
                  : Colors.white38,
              thumbColor: accent,
              thumbShape: mist == null
                  ? const RoundSliderThumbShape(enabledThumbRadius: 5)
                  : const RoundSliderThumbShape(
                      enabledThumbRadius: 4.5,
                      elevation: 0,
                      pressedElevation: 0,
                    ),
              overlayColor: accent.withValues(alpha: .14),
            ),
            child: controls,
          );
        }
        return Container(
          padding: EdgeInsets.fromLTRB(wide ? 20 : 12, 12, wide ? 20 : 12, 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .75),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: studioLine),
          ),
          child: controls,
        );
      },
    );
  }
}
