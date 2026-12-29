// @dart=3.8

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'demo_presets.dart';
import 'demo_songs.dart';
import 'lyric_sizing.dart';
import 'mist_backdrop.dart';
import 'playback_controls.dart';
import 'spatial_backdrops.dart';
import 'spatial_player.dart';
import 'studio_localizations.dart';
import 'studio_theme.dart';
import 'vinyl_record.dart';

/// A shared divider position and each preset's preferred lyric side.
class PreviewSplit {
  final _swapped = <String>{};
  double _fraction = .48;
}

/// The stage only presents a preset. Drafts and playback live outside the view.
class ShowLyric extends StatelessWidget {
  const ShowLyric({
    super.key,
    this.lyricViewKey,
    required this.controller,
    required this.demo,
    required this.preset,
    this.song,
    this.playback,
    this.splitLayout,
    this.showArtwork = false,
    this.completed = false,
    this.onLineTap,
    this.onExitComparison,
    this.onToggleMist,
    this.original = false,
    this.showHeader = true,
    this.showGuide = false,
  });
  final Key? lyricViewKey;
  final LyricController controller;
  final DemoPreset demo;
  final LyricPreset preset;
  final DemoSong? song;
  final Widget? playback;
  final PreviewSplit? splitLayout;
  final bool showArtwork;
  final bool completed;
  final ValueChanged<LyricLineDetails>? onLineTap;
  final VoidCallback? onExitComparison;
  final VoidCallback? onToggleMist;
  final bool original;
  final bool showHeader;
  final bool showGuide;

  String _interactionHint(BuildContext context) {
    if (demo.isMist && !original && !preset.interaction.interactive) {
      return demo.usesJade(preset)
          ? context.tr('Jade · Beam in immersive mode', '青绿 · 沉浸播放时显示光束')
          : context.tr('Violet mist', '紫雾');
    }
    if (preset.hasCamera && !original && !preset.interaction.interactive) {
      return context.tr('Style spatial lines in Motion', '在「动效」中调整空间线条');
    }
    if (!preset.interaction.interactive) {
      return context.tr('Gestures off', '已禁用手势');
    }
    return [
      if (preset.displayMode == LyricDisplayMode.scrollable)
        context.tr('Scroll to browse', '滑动浏览'),
      if (onLineTap != null) context.tr('Tap to seek', '点按歌词跳转'),
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 450),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: demo.background,
        ),
      ),
      child: Stack(
        children: [
          if (demo.isMist)
            Positioned.fill(
              child: MistBackdrop(
                controller: controller,
                jade: demo.usesJade(preset),
              ),
            )
          else if (demo.backdrop case final backdrop?)
            Positioned.fill(child: backdrop)
          else if (preset.hasCamera) ...[
            Positioned.fill(
              child: SpatialSky(
                coverAsset: song?.coverAsset,
                completed: completed,
              ),
            ),
          ] else ...[
            Positioned(
              right: -120,
              top: -120,
              child: IgnorePointer(
                child: Container(
                  width: 420,
                  height: 420,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        demo.accent.withValues(alpha: .13),
                        demo.accent.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment.bottomRight,
                      radius: 1.15,
                      colors: [
                        demo.accent.withValues(alpha: .09),
                        demo.accent.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
          LayoutBuilder(builder: _stage),
        ],
      ),
    ),
  );

  Widget _stage(BuildContext context, BoxConstraints constraints) {
    final size = constraints.biggest;
    final split =
        showArtwork &&
        !demo.isVinyl &&
        !preset.hasCamera &&
        song != null &&
        MediaQuery.orientationOf(context) == Orientation.landscape &&
        size.width >= (playback == null ? 460 : 540) &&
        size.height >= (playback == null ? 240 : 420);
    final panel = playback == null
        ? null
        : PlayerPanel(
            demo: demo,
            jade: demo.usesJade(preset),
            compact: size.height < 445,
            underCover: split,
            child: playback!,
          );
    return _frame(
      context,
      compactHeader: _compactHeader(context, size),
      labels: !preset.hasCamera,
      player: split ? null : panel,
      child: LayoutBuilder(
        builder: (context, bounds) => _PreviewRow(
          presetId: demo.id,
          split: splitLayout,
          song: split ? song : null,
          player: split ? panel : null,
          size: bounds.biggest,
          lyricsBuilder: (mirrored, size) =>
              _lyrics(context, mirrored, size, panel),
        ),
      ),
    );
  }

  Widget _lyrics(
    BuildContext context,
    bool mirrored,
    Size size,
    PlayerPanel? panel,
  ) {
    // The camera paints edge to edge, but its text scales to reading space.
    if (preset.hasCamera && panel != null) {
      final available = panel.padding.deflateSize(size);
      size = Size(
        size.width,
        available.height -
            PlaybackControls.cameraInset(
              context,
              available.width,
              compact: panel.compact,
            ),
      );
    }
    final fitted = fitLyricText(preset, size, mist: demo.isMist).copyWith(
      effects: preset.effects.copyWith(
        camera: playbackCamera(preset, completed),
        edgeTransform: mirrored
            ? preset.effects.edgeTransform.mirrored()
            : null,
      ),
      selectionBackgroundBuilder: selectionBackground,
      selectionForegroundBuilder: selectionForeground,
    );
    Widget wrapLyrics(Widget view) {
      final fadeOnCompletion =
          preset.displayMode == LyricDisplayMode.activeLine &&
          (demo.isMist || preset.holdLastLine);
      return _withGuide(
        fadeOnCompletion
            ? SpatialOutro(completed: completed, child: view)
            : view,
      );
    }

    if (demo.isVinyl) {
      return VinylStage(
        controller: controller,
        preset: fitted,
        coverAsset: song?.coverAsset,
        onLineTap: onLineTap,
        wrapLyrics: wrapLyrics,
      );
    }
    final view = LyricView(
      key: preset.hasCamera || demo.isMist ? lyricViewKey : null,
      controller: controller,
      preset: fitted,
      onLineTap: onLineTap,
      sceneBuilder: preset.hasCamera
          ? (context, lyrics) => Stack(
              fit: StackFit.expand,
              children: [
                SpatialSky.shade,
                _frame(
                  context,
                  compactHeader: _compactHeader(context, size),
                  player: panel,
                  child: _withGuide(
                    SpatialOutro(completed: completed, child: lyrics),
                  ),
                ),
              ],
            )
          : null,
    );
    return preset.hasCamera ? view : wrapLyrics(view);
  }

  // On short stages a large label can wrap beside the line count and leave
  // no room between the header and transport. Keep the action and one title.
  bool _compactHeader(BuildContext context, Size size) =>
      size.height < 400 && MediaQuery.textScalerOf(context).scale(12) > 18;

  // Spatial lines fill the card behind the labels. Only the supplied lyric
  // viewport lives between them. Keep the cover split mounted in either mode.
  Widget _frame(
    BuildContext context, {
    required Widget child,
    required bool compactHeader,
    bool labels = true,
    Widget? player,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (labels && showHeader)
        Padding(
          padding: EdgeInsets.fromLTRB(20, compactHeader ? 4 : 16, 18, 0),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!compactHeader) ...[
                      StudioLabel(
                        original
                            ? context.tr('Original', '原始配置')
                            : context.tr('Preview', '实时预览'),
                        color: Colors.white54,
                      ),
                      const SizedBox(height: 4),
                    ],
                    Text(
                      compactHeader && original
                          ? context.tr('Original', '原始配置')
                          : demo.name.of(context),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              if (!compactHeader &&
                  playback != null &&
                  onExitComparison == null) ...[
                _lineCount(),
                const SizedBox(width: 12),
              ],
              if (onExitComparison != null)
                Tooltip(
                  message: context.tr('Back to preview', '返回预览'),
                  child: TextButton.icon(
                    onPressed: onExitComparison,
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      backgroundColor: Colors.black26,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    icon: const Icon(Icons.arrow_back_rounded, size: 16),
                    label: Text(context.tr('Back', '返回')),
                  ),
                )
              else if (onToggleMist != null)
                MistPaletteButton(
                  jade: demo.usesJade(preset),
                  onPressed: onToggleMist!,
                )
              else
                Tooltip(
                  message: [
                    if (preset.displayMode == LyricDisplayMode.activeLine)
                      context.tr('Single line', '单行模式')
                    else
                      context.tr('Multiple lines', '多行模式'),
                    if (playback != null) _interactionHint(context),
                  ].join('\n'),
                  child: Icon(
                    preset.displayMode == LyricDisplayMode.activeLine
                        ? Icons.short_text_rounded
                        : Icons.notes_rounded,
                    color: demo.accent,
                    size: 24,
                  ),
                ),
            ],
          ),
        ),
      if (labels) const SizedBox(height: 12),
      Expanded(key: const ValueKey('preview-content'), child: child),
      if (labels && player != null) player,
      if (labels && playback == null)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _interactionHint(context),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white54, fontSize: 10),
                ),
              ),
              if (!showHeader && onToggleMist != null)
                MistPaletteButton(
                  jade: demo.usesJade(preset),
                  onPressed: onToggleMist!,
                ),
              const SizedBox(width: 8),
              _lineCount(),
            ],
          ),
        ),
    ],
  );

  Widget _lineCount() => ValueListenableBuilder<int?>(
    valueListenable: controller.activeLineIndexListenable,
    builder: (_, index, _) => Text(
      '${((index ?? -1) + 1).toString().padLeft(2, '0')} / ${controller.document?.lines.length ?? 0}',
      style: const TextStyle(
        color: Colors.white38,
        fontSize: 10,
        fontFamily: 'monospace',
      ),
    ),
  );

  Widget _withGuide(Widget child) {
    return LayoutBuilder(
      builder: (context, constraints) => Stack(
        fit: StackFit.expand,
        children: [
          child,
          if (showGuide && constraints.maxHeight >= 1)
            Positioned(
              left: 0,
              right: 0,
              top: preset.layout.activeAnchor
                  .resolve(constraints.maxHeight)
                  .clamp(0, constraints.maxHeight - 1),
              child: IgnorePointer(
                child: Container(
                  height: 1,
                  color: demo.accent.withValues(alpha: .55),
                ),
              ),
            ),
          if (showGuide && constraints.maxHeight >= 20)
            Positioned(
              right: 10,
              top:
                  (preset.layout.activeAnchor.resolve(constraints.maxHeight) -
                          20)
                      .clamp(0, constraints.maxHeight - 20),
              child: IgnorePointer(
                child: Text(
                  context.tr('Anchor', '锚点'),
                  style: TextStyle(
                    fontSize: 8,
                    letterSpacing: 1.5,
                    color: demo.accent,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Keep the lyric view mounted when changing orientation or swapping sides.
class _PreviewRow extends StatefulWidget {
  const _PreviewRow({
    required this.presetId,
    required this.split,
    required this.player,
    required this.song,
    required this.size,
    required this.lyricsBuilder,
  });
  final String presetId;
  final PreviewSplit? split;
  final Widget? player;
  final DemoSong? song;
  final Size size;
  final Widget Function(bool mirrored, Size size) lyricsBuilder;

  @override
  State<_PreviewRow> createState() => _PreviewRowState();
}

class _PreviewRowState extends State<_PreviewRow> {
  late final _localSplit = PreviewSplit();
  PreviewSplit get _split => widget.split ?? _localSplit;
  bool get _lyricsOnLeft => _split._swapped.contains(widget.presetId);

  @override
  Widget build(BuildContext context) {
    final song = widget.song;
    const handle = 36.0;
    final split = song != null;
    final mirrored = split && _lyricsOnLeft;
    final available = widget.size.width - handle;
    // Reserve enough space for both the transport and the lyrics.
    final min = split && widget.player != null
        ? math.max(.3, 224 / available)
        : .3;
    final max = split ? math.min(.56, 1 - 260 / available) : .56;
    return Row(
      textDirection: _lyricsOnLeft ? TextDirection.rtl : TextDirection.ltr,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (split) ...[
          SizedBox(
            width: available * _split._fraction.clamp(min, max),
            child: _artwork(song),
          ),
          GestureDetector(
            key: const ValueKey('preview-divider'),
            behavior: HitTestBehavior.opaque,
            onHorizontalDragUpdate: (event) {
              final delta =
                  (_lyricsOnLeft ? -1 : 1) * event.delta.dx / available;
              setState(
                () => _split._fraction =
                    (_split._fraction.clamp(min, max) + delta).clamp(min, max),
              );
            },
            child: MouseRegion(
              cursor: SystemMouseCursors.resizeColumn,
              child: SizedBox(
                width: handle,
                child: Center(
                  child: IconButton(
                    key: const ValueKey('swap-preview-sides'),
                    tooltip: context.tr(
                      'Swap sides · Drag to resize',
                      '交换左右 · 拖动调整宽度',
                    ),
                    icon: const Icon(Icons.swap_horiz_rounded, size: 20),
                    color: Colors.white60,
                    onPressed: () => setState(() {
                      if (_lyricsOnLeft) {
                        _split._swapped.remove(widget.presetId);
                      } else {
                        _split._swapped.add(widget.presetId);
                      }
                    }),
                  ),
                ),
              ),
            ),
          ),
        ],
        Expanded(
          key: const ValueKey('preview-lyrics'),
          child: LayoutBuilder(
            builder: (_, constraints) =>
                widget.lyricsBuilder(mirrored, constraints.biggest),
          ),
        ),
      ],
    );
  }

  Widget _artwork(DemoSong song) {
    final asset = song.coverAsset;
    final compact = widget.size.height < 190;
    final side = math.min(widget.size.height * .6, widget.size.width * .30);
    final inset = widget.player == null ? widget.size.width * .06 : 16.0;
    return Padding(
      padding: EdgeInsets.only(
        left: _lyricsOnLeft ? 12 : inset,
        right: _lyricsOnLeft ? inset : 12,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: math.min(320, side)),
              child: AspectRatio(
                aspectRatio: 1,
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: const [
                      BoxShadow(color: Color(0x36E5D9FF), blurRadius: 26),
                    ],
                  ),
                  key: const ValueKey('preview-cover'),
                  child: asset == null
                      ? const _MirrorCover()
                      : Image.asset(asset, fit: BoxFit.cover),
                ),
              ),
            ),
          ),
          if (widget.player case final player?) ...[
            const SizedBox(height: 20),
            player,
          ] else ...[
            SizedBox(height: compact ? 6 : 16),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                song.title,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: compact ? 15 : 24,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              song.artist.of(context),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white60, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

// Beyond the Mirror has no bundled art. A circular reflection in the
// existing sea scene keeps the split preview usable without an image asset.
class _MirrorCover extends StatelessWidget {
  const _MirrorCover();

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      afterglowBackdrop,
      Center(
        child: FractionallySizedBox(
          widthFactor: .62,
          heightFactor: .62,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white70),
            ),
            child: const ClipOval(
              child: RotatedBox(quarterTurns: 2, child: afterglowBackdrop),
            ),
          ),
        ),
      ),
    ],
  );
}

Widget selectionBackground(
  BuildContext context,
  LyricSelectionDetails details,
) => Stack(
  children: [
    Positioned.fromRect(
      rect: details.lineRect,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .07),
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    ),
  ],
);

Widget selectionForeground(
  BuildContext context,
  LyricSelectionDetails details,
) => Stack(
  children: [
    Positioned(
      right: 8,
      top: details.anchorY - 20,
      height: 40,
      child: Material(
        color: const Color(0xE6333D35),
        borderRadius: BorderRadius.circular(20),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(width: 12),
            Text(
              '${details.line.seekPosition.inMinutes}:${(details.line.seekPosition.inSeconds % 60).toString().padLeft(2, '0')}',
              style: const TextStyle(color: Colors.white70, fontSize: 10),
            ),
            IconButton(
              tooltip: context.tr('Play this line', '播放这一句'),
              onPressed: details.onTap,
              icon: const Icon(
                Icons.play_arrow_rounded,
                color: Colors.white,
                size: 20,
              ),
            ),
            IconButton(
              tooltip: context.tr('Follow playback', '跟随播放'),
              onPressed: details.resumeFollow,
              icon: const Icon(
                Icons.my_location_rounded,
                color: Colors.white70,
                size: 18,
              ),
            ),
          ],
        ),
      ),
    ),
  ],
);
