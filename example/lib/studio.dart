// @dart=3.8

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'demo_presets.dart';
import 'demo_songs.dart';
import 'edit_preset.dart';
import 'playback_controls.dart';
import 'preset_gallery.dart';
import 'show_lyric.dart';
import 'spatial_player.dart';
import 'studio_localizations.dart';
import 'studio_state.dart';
import 'studio_theme.dart';
import 'studio_preview.dart';

/// Responsive shell, kept independent of audio plugins for layout testing.
class LyricStudio extends StatefulWidget {
  const LyricStudio({
    super.key,
    required this.controller,
    required this.playback,
    this.song,
    this.completed = false,
    this.language = StudioLanguage.system,
    this.onLanguageChanged,
    this.onLineTap,
    this.onTogglePlayback,
    this.state,
  });
  final LyricController controller;
  final Widget playback;
  final DemoSong? song;
  final bool completed;
  final StudioLanguage language;
  final ValueChanged<StudioLanguage>? onLanguageChanged;
  final ValueChanged<LyricLineDetails>? onLineTap;
  final VoidCallback? onTogglePlayback;
  final StudioState? state;
  @override
  State<LyricStudio> createState() => _LyricStudioState();
}

class _LyricStudioState extends State<LyricStudio> {
  late final StudioState _state = widget.state ?? StudioState();
  bool _compare = false;
  bool _guide = false;
  bool _focus = false;
  bool _sheetOpen = false;
  final _sheetExtent = ValueNotifier<double>(.52);
  // Move the live stage between the gallery and the editor without dropping
  // the lyric session, its paragraphs or its prepared glyphs.
  final _draftKey = GlobalKey();
  // Keep the transport mounted across comparison and immersive layouts.
  final _playbackKey = GlobalKey();
  Widget get _playback =>
      KeyedSubtree(key: _playbackKey, child: widget.playback);
  // Move the same camera and its in-flight strokes into the full-screen player.
  final _spatialViewKey = GlobalKey();
  // Immersive playback unmounts both preview rows. Keep their layout separate
  // from preset edits so moving the divider never changes undo or export.
  final _draftSplit = PreviewSplit();
  final _originalSplit = PreviewSplit();
  bool _plainLrc = false;
  late StudioPreview _preview;

  LyricController get _controller =>
      _plainLrc ? _preview.controller : widget.controller;

  @override
  void initState() {
    super.initState();
    // Both timing modes need to see the first play, even if the user only
    // switches to plain LRC after pausing.
    _preview = StudioPreview(widget.controller);
  }

  bool get _immersive => _state.selected.supportsImmersive(_state.preset);

  void _toggleMist() {
    _state.endGesture();
    final preset = _state.preset;
    final current = preset.text.activeTextStyle;
    final color = _state.selected.usesJade(preset)
        ? _state.selected.accent
        : mistJade;
    _state.update(
      preset.copyWith(
        text: preset.text.copyWith(
          activeTextStyle: current.copyWith(
            color: color.withValues(alpha: current.color?.a ?? 1),
          ),
        ),
      ),
    );
  }

  @override
  void didUpdateWidget(LyricStudio oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _preview.dispose();
      _preview = StudioPreview(widget.controller);
    }
  }

  @override
  void dispose() {
    _sheetExtent.dispose();
    _preview.dispose();
    if (widget.state == null) _state.dispose();
    super.dispose();
  }

  Future<void> _openEditor() async {
    setState(() {
      _sheetOpen = true;
      _sheetExtent.value = .52;
      _compare = false;
    });
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: studioPaper,
      barrierColor: Colors.black.withValues(alpha: .12),
      constraints: const BoxConstraints(maxWidth: 540),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) =>
          NotificationListener<DraggableScrollableNotification>(
            onNotification: (notification) {
              if (mounted) _sheetExtent.value = notification.extent;
              return false;
            },
            child: DraggableScrollableSheet(
              initialChildSize: .52,
              minChildSize: .38,
              maxChildSize: .9,
              expand: false,
              builder: (context, scrollController) => SafeArea(
                top: false,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(
                        left: 20,
                        right: 8,
                        top: 6,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              context.tr('Drag up to expand', '向上拖动展开面板'),
                              style: const TextStyle(
                                fontSize: 11,
                                color: studioMuted,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: context.tr('Close editor', '关闭调节面板'),
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.keyboard_arrow_down_rounded),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListenableBuilder(
                        listenable: _state,
                        builder: (_, _) => EditPreset(
                          state: _state,
                          scrollController: scrollController,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
    );
    if (mounted) setState(() => _sheetOpen = false);
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.space): () =>
          widget.onTogglePlayback?.call(),
      const SingleActivator(LogicalKeyboardKey.keyZ, meta: true): _state.undo,
      const SingleActivator(LogicalKeyboardKey.keyZ, control: true):
          _state.undo,
      const SingleActivator(LogicalKeyboardKey.keyZ, meta: true, shift: true):
          _state.redo,
      const SingleActivator(
        LogicalKeyboardKey.keyZ,
        control: true,
        shift: true,
      ): _state.redo,
      const SingleActivator(LogicalKeyboardKey.escape): () {
        if (_focus) setState(() => _focus = false);
      },
    },
    child: Focus(
      autofocus: true,
      child: Scaffold(
        body: ListenableBuilder(
          listenable: _state,
          builder: (context, _) {
            if (_focus && _immersive) {
              return _stageBoundary(
                child: SpatialPlayer(
                  lyricViewKey: _spatialViewKey,
                  controller: _controller,
                  preset: _state.preset,
                  demo: _state.selected,
                  coverAsset: widget.song?.coverAsset,
                  completed: widget.completed,
                  playback: _playback,
                  onLineTap: widget.onLineTap,
                  onExit: () => setState(() => _focus = false),
                  onToggleMist: _toggleMist,
                  onToggleLines: () {
                    final camera = _state.preset.effects.camera;
                    _state.update(
                      _state.preset.copyWith(
                        effects: _state.preset.effects.copyWith(
                          camera: camera.copyWith(showLines: !camera.showLines),
                        ),
                      ),
                    );
                  },
                ),
              );
            }
            return SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  if (_sheetOpen) {
                    return Align(
                      alignment: Alignment.topCenter,
                      child: ValueListenableBuilder<double>(
                        valueListenable: _sheetExtent,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          child: _stage(false),
                        ),
                        builder: (_, extent, stage) => SizedBox(
                          height: (constraints.maxHeight * (1 - extent)).clamp(
                            260.0,
                            double.infinity,
                          ),
                          child: stage,
                        ),
                      ),
                    );
                  }
                  // Preserve useful preview space on landscape phones and split windows.
                  final desktop =
                      constraints.maxWidth >= 1180 &&
                      constraints.maxHeight >= 620;
                  final rail =
                      constraints.maxWidth >= 860 &&
                      constraints.maxHeight >= 580;
                  final content = Column(
                    children: [
                      _header(constraints.maxWidth),
                      if (!_focus && !rail)
                        SizedBox(
                          height: 124,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: PresetGallery(
                              state: _state,
                              horizontal: true,
                            ),
                          ),
                        ),
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            rail ? 28 : 16,
                            12,
                            rail ? 28 : 16,
                            16,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (!_focus && rail) ...[
                                SizedBox(
                                  width: 224,
                                  child: PresetGallery(state: _state),
                                ),
                                const SizedBox(width: 22),
                              ],
                              Expanded(
                                child: Column(
                                  children: [
                                    _stageToolbar(
                                      desktop && !_focus,
                                      constraints.maxWidth,
                                    ),
                                    const SizedBox(height: 10),
                                    Expanded(child: _stages()),
                                  ],
                                ),
                              ),
                              if (!_focus && desktop) ...[
                                const SizedBox(width: 22),
                                Container(
                                  width: 318,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFAFAF6),
                                    border: Border.all(color: studioLine),
                                    borderRadius: BorderRadius.circular(22),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: EditPreset(state: _state),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                  // Keep the transport on screen on small phones. Only very short
                  // windows, such as landscape phones, need an outer scroll view.
                  const minHeight = 568.0;
                  return constraints.maxHeight < minHeight
                      ? SingleChildScrollView(
                          child: SizedBox(height: minHeight, child: content),
                        )
                      : content;
                },
              ),
            );
          },
        ),
      ),
    ),
  );

  Widget _header(double width) => Container(
    padding: EdgeInsets.symmetric(
      horizontal: width < 600 ? 16 : 28,
      vertical: 6,
    ),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: studioLine)),
    ),
    child: Row(
      children: [
        const Icon(Icons.graphic_eq_rounded, size: 24, color: studioAccent),
        const SizedBox(width: 8),
        const Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'Lyric Studio',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        if (width >= 960)
          Expanded(
            flex: 4,
            child: Text(
              context.tr(
                'Space  Play / pause    ·    ⌘ / Ctrl + Z  Undo    ·    Shift + ⌘ / Ctrl + Z  Redo',
                '空格  播放 / 暂停    ·    ⌘ / Ctrl + Z  撤销    ·    Shift + ⌘ / Ctrl + Z  重做',
              ),
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: studioMuted),
            ),
          ),
        if (widget.onLanguageChanged != null) ...[
          if (width >= 960) const SizedBox(width: 20),
          _languageMenu(width),
        ],
      ],
    ),
  );

  Widget _languageMenu(double width) => PopupMenuButton<StudioLanguage>(
    key: const ValueKey('studio-language'),
    tooltip: context.tr('Language', '界面语言'),
    initialValue: widget.language,
    position: PopupMenuPosition.under,
    onSelected: widget.onLanguageChanged,
    itemBuilder: (context) => [
      for (final language in StudioLanguage.values)
        CheckedPopupMenuItem(
          key: ValueKey('language-${language.name}'),
          value: language,
          checked: language == widget.language,
          child: Text(switch (language) {
            StudioLanguage.system => context.tr('Follow system', '跟随系统'),
            StudioLanguage.chinese => '简体中文',
            StudioLanguage.english => 'English',
          }),
        ),
    ],
    child: SizedBox(
      height: 44,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.translate_rounded, size: 18),
          const SizedBox(width: 6),
          Text(
            width < 420
                ? context.tr('EN', '中文')
                : context.tr('English', '简体中文'),
            style: const TextStyle(fontSize: 12),
          ),
          const Icon(Icons.arrow_drop_down_rounded, size: 18),
        ],
      ),
    ),
  );

  Widget _stageToolbar(bool hasEditor, double width) => SizedBox(
    height: 36,
    child: Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: PopupMenuButton<bool>(
              key: const ValueKey('timing-mode'),
              tooltip: context.tr('Lyric timing', '歌词时间模式'),
              initialValue: _plainLrc,
              onSelected: (value) => setState(() => _plainLrc = value),
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: false,
                  child: Text(context.tr('Original word timing', '原始逐字时间')),
                ),
                PopupMenuItem(
                  value: true,
                  child: Text(context.tr('Plain LRC', '普通 LRC')),
                ),
              ],
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      width < 420
                          ? (_plainLrc ? 'LRC' : context.tr('Words', '逐字'))
                          : (_plainLrc
                                ? context.tr('Plain LRC', '普通 LRC')
                                : context.tr('Word timing', '逐字时间')),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: studioInk),
                    ),
                  ),
                  const Icon(Icons.arrow_drop_down_rounded, size: 18),
                ],
              ),
            ),
          ),
        ),
        _tool(
          context.tr('Compare with original', '原版对照'),
          Icons.vertical_split_outlined,
          _compare,
          () => setState(() => _compare = !_compare),
        ),
        _tool(
          context.tr('Anchor guide', '锚点辅助线'),
          Icons.horizontal_rule_rounded,
          _guide,
          () => setState(() => _guide = !_guide),
        ),
        if (_immersive && width < 370)
          IconButton.filled(
            key: const ValueKey('open-spatial-player'),
            tooltip: context.tr('Immersive', '沉浸播放'),
            onPressed: () => setState(() => _focus = true),
            icon: const Icon(Icons.fullscreen_rounded, size: 20),
          )
        else if (_immersive)
          FilledButton.icon(
            key: const ValueKey('open-spatial-player'),
            onPressed: () => setState(() => _focus = true),
            icon: const Icon(Icons.fullscreen_rounded, size: 18),
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                context.tr('Immersive', '沉浸播放'),
                style: const TextStyle(fontSize: 12),
              ),
            ),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              minimumSize: const Size(0, 34),
              maximumSize: const Size(106, 36),
            ),
          )
        else
          _tool(
            _focus
                ? context.tr('Exit focus mode', '退出专注')
                : context.tr('Focus mode', '专注模式'),
            _focus ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
            _focus,
            () => setState(() => _focus = !_focus),
          ),
        if (!hasEditor) ...[
          const SizedBox(width: 8),
          FilledButton.tonalIcon(
            onPressed: _openEditor,
            icon: const Icon(Icons.tune_rounded, size: 16),
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                context.tr('Edit', '调节'),
                style: const TextStyle(fontSize: 12),
              ),
            ),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              minimumSize: const Size(0, 34),
              maximumSize: const Size(106, 36),
            ),
          ),
        ],
      ],
    ),
  );

  Widget _tool(
    String label,
    IconData icon,
    bool selected,
    VoidCallback action,
  ) => IconButton(
    tooltip: label,
    isSelected: selected,
    onPressed: action,
    style: IconButton.styleFrom(
      backgroundColor: selected ? const Color(0xFFE4EBD9) : Colors.transparent,
      padding: const EdgeInsets.all(7),
      minimumSize: const Size(34, 34),
    ),
    icon: Icon(icon, size: 18),
  );

  // Keep one semantics parent as the live lyrics move between the landscape
  // scroll view, the inspector and immersive playback.
  Widget _stageBoundary({required Widget child, bool original = false}) =>
      Semantics(
        key: original ? const ValueKey('original') : _draftKey,
        container: true,
        child: child,
      );

  Widget _stage(
    bool original, {
    bool showHeader = true,
    Widget? playback,
    VoidCallback? onExitComparison,
  }) => _stageBoundary(
    original: original,
    child: ShowLyric(
      // In side-by-side comparison the original has its own camera. On a
      // phone the original occupies the only stage until comparison closes.
      lyricViewKey: original && onExitComparison == null
          ? null
          : _spatialViewKey,
      song: widget.song,
      completed: widget.completed,
      showArtwork: original
          ? _state.selected.preset.hasPerspective
          : _state.showArtwork,
      splitLayout: original ? _originalSplit : _draftSplit,
      showHeader: showHeader,
      playback: playback,
      onToggleMist: original || !_state.selected.isMist ? null : _toggleMist,
      onExitComparison: onExitComparison,
      controller: _controller,
      demo: _state.selected,
      preset: original ? _state.selected.preset : _state.preset,
      onLineTap: widget.onLineTap,
      original: original,
      showGuide: _guide,
    ),
  );

  Widget _stages() => LayoutBuilder(
    builder: (context, constraints) {
      if (!_compare) {
        return _stage(
          false,
          showHeader: constraints.maxHeight >= 400 || _state.selected.isMist,
          playback: _playback,
        );
      }
      // A/B uses the full mobile stage; desktop can show both simultaneously.
      if (constraints.maxWidth < 720) {
        return _stage(
          true,
          playback: _playback,
          onExitComparison: () => setState(() => _compare = false),
        );
      }
      // Keep equal lyric viewports and one set of controls for both sides.
      final demo = _state.selected;
      return Column(
        children: [
          Expanded(
            child: Row(
              children: [
                Expanded(child: _stage(false)),
                const SizedBox(width: 12),
                Expanded(child: _stage(true)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: LinearGradient(colors: demo.background),
            ),
            child: PlayerPanel(
              demo: demo,
              jade: demo.usesJade(_state.preset),
              compact: true,
              child: _playback,
            ),
          ),
        ],
      );
    },
  );
}
