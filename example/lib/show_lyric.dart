// @dart=3.8

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'demo_presets.dart';
import 'demo_songs.dart';
import 'lyric_sizing.dart';
import 'mist_backdrop.dart';
import 'spatial_player.dart';
import 'studio_localizations.dart';
import 'studio_theme.dart';

/// The stage only presents a preset. Drafts and playback live outside the view.
class ShowLyric extends StatelessWidget {
  const ShowLyric({
    super.key,
    this.lyricViewKey,
    required this.controller,
    required this.demo,
    required this.preset,
    this.song,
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
  final bool showArtwork;
  final bool completed;
  final ValueChanged<LyricLineDetails>? onLineTap;
  final VoidCallback? onExitComparison;
  final VoidCallback? onToggleMist;
  final bool original;
  final bool showHeader;
  final bool showGuide;

  String _interactionHint(BuildContext context) {
    if (demo.isMist && !original && !preset.interactive) {
      return demo.usesJade(preset)
          ? context.tr('Jade · Beam in immersive mode', '青绿 · 沉浸播放时显示光束')
          : context.tr('Violet mist', '紫雾');
    }
    if (preset.hasCamera && !original && !preset.interactive) {
      return context.tr('Style spatial lines in Motion', '在「动效」中调整空间线条');
    }
    if (!preset.interactive) return context.tr('Gestures off', '已禁用手势');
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
            Positioned(
              right: -90,
              bottom: -130,
              child: IgnorePointer(
                child: Container(
                  width: 340,
                  height: 340,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: .05),
                      width: 1,
                    ),
                  ),
                ),
              ),
            ),
          ],
          _frame(
            context,
            labels: !preset.hasCamera,
            child: LayoutBuilder(
              builder: (context, constraints) => _PreviewRow(
                presetId: demo.id,
                song: showArtwork ? song : null,
                size: constraints.biggest,
                lyricsBuilder: _lyrics,
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _lyrics(bool mirrored, Size size) {
    final view = LyricView(
      key: preset.hasCamera || demo.isMist ? lyricViewKey : null,
      controller: controller,
      preset: fitLyricText(preset, size, mist: demo.isMist).copyWith(
        camera: playbackCamera(preset, completed),
        edgeTransform: mirrored
            ? preset.edgeTransform.mirrored()
            : preset.edgeTransform,
        selectionBackgroundBuilder: selectionBackground,
        selectionForegroundBuilder: selectionForeground,
      ),
      onLineTap: onLineTap,
      sceneBuilder: preset.hasCamera
          ? (context, lyrics) => Stack(
              fit: StackFit.expand,
              children: [
                SpatialSky.shade,
                _frame(
                  context,
                  child: _withGuide(
                    SpatialOutro(completed: completed, child: lyrics),
                  ),
                ),
              ],
            )
          : null,
    );
    if (preset.hasCamera) return view;
    final hold =
        preset.displayMode == LyricDisplayMode.activeLine &&
        preset.holdLastLine;
    return _withGuide(
      demo.isMist || hold
          ? SpatialOutro(completed: completed, child: view)
          : view,
    );
  }

  // Spatial lines fill the card behind the labels. Only the supplied lyric
  // viewport lives between them. Keep the cover split mounted in either mode.
  Widget _frame(
    BuildContext context, {
    required Widget child,
    bool labels = true,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (labels && showHeader)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 18, 0),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StudioLabel(
                      original
                          ? context.tr('Original', '原始配置')
                          : context.tr('Preview', '实时预览'),
                      color: Colors.white54,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      demo.name.of(context),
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
                  message: preset.displayMode == LyricDisplayMode.activeLine
                      ? context.tr('Single line', '单行模式')
                      : context.tr('Multiple lines', '多行模式'),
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
      if (labels)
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
              ValueListenableBuilder<int?>(
                valueListenable: controller.activeLineIndexListenable,
                builder: (_, index, _) => Text(
                  '${((index ?? -1) + 1).toString().padLeft(2, '0')} / ${controller.document?.lines.length ?? 0}',
                  style: const TextStyle(
                    color: Colors.white38,
                    fontSize: 10,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ],
          ),
        ),
    ],
  );

  Widget _withGuide(Widget child) {
    return LayoutBuilder(
      builder: (context, constraints) => Stack(
        fit: StackFit.expand,
        children: [
          child,
          if (showGuide)
            Positioned(
              left: 0,
              right: 0,
              top: preset.activeAnchor
                  .resolve(constraints.maxHeight)
                  .clamp(0, constraints.maxHeight - 1),
              child: IgnorePointer(
                child: Container(
                  height: 1,
                  color: demo.accent.withValues(alpha: .55),
                ),
              ),
            ),
          if (showGuide)
            Positioned(
              right: 10,
              top: (preset.activeAnchor.resolve(constraints.maxHeight) - 20)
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

/// Keep the lyric view mounted when switching songs, orientation or sides.
class _PreviewRow extends StatefulWidget {
  const _PreviewRow({
    required this.presetId,
    required this.song,
    required this.size,
    required this.lyricsBuilder,
  });
  final String presetId;
  final DemoSong? song;
  final Size size;
  final Widget Function(bool mirrored, Size size) lyricsBuilder;

  @override
  State<_PreviewRow> createState() => _PreviewRowState();
}

class _PreviewRowState extends State<_PreviewRow> {
  final _swapped = <String>{};
  bool get _lyricsOnLeft => _swapped.contains(widget.presetId);
  double _fraction = .48;

  @override
  Widget build(BuildContext context) {
    final song = widget.song;
    final cover = song?.coverAsset;
    const handle = 36.0;
    final wide =
        MediaQuery.orientationOf(context) == Orientation.landscape &&
        widget.size.width >= 460 &&
        widget.size.height >= 120;
    final split = wide && song != null && cover != null;
    final mirrored = split && _lyricsOnLeft;
    final available = widget.size.width - handle;
    // Keep narrower previews readable when the inspector is open.
    final max = wide ? math.min(.56, 1 - 260 / available) : .56;
    final fraction = _fraction.clamp(.3, max);
    return Row(
      textDirection: _lyricsOnLeft ? TextDirection.rtl : TextDirection.ltr,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (split) ...[
          SizedBox(width: available * fraction, child: _artwork(song, cover)),
          GestureDetector(
            key: const ValueKey('preview-divider'),
            behavior: HitTestBehavior.opaque,
            onHorizontalDragUpdate: (event) {
              final delta =
                  (_lyricsOnLeft ? -1 : 1) * event.delta.dx / available;
              setState(
                () => _fraction = (_fraction.clamp(.3, max) + delta).clamp(
                  .3,
                  max,
                ),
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
                        _swapped.remove(widget.presetId);
                      } else {
                        _swapped.add(widget.presetId);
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

  Widget _artwork(DemoSong song, String asset) {
    final compact = widget.size.height < 190;
    final side = math.min(widget.size.height * .6, widget.size.width * .245);
    final inset = widget.size.width * .06;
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
                  child: Image.asset(
                    asset,
                    key: const ValueKey('preview-cover'),
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            ),
          ),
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
            song.artist,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white60, fontSize: 12),
          ),
        ],
      ),
    );
  }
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
