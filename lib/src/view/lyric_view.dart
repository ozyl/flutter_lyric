import 'dart:ui' as ui;
import 'package:flutter/widgets.dart';
import '../controller/lyric_controller.dart';
import '../preset/lyric_effects.dart';
import '../preset/lyric_preset.dart';
import '../preset/lyric_preset_scope.dart';
import '../rendering/edge_fade.dart';
import '../rendering/resolved_preset.dart';
import 'lyric_details.dart';
import 'lyric_view_session.dart';
import 'lyric_viewport.dart';

/// A lyric viewport. Size it with normal Flutter layout widgets. A preset
/// switches appearance, interaction and presentation builders together.
class LyricView extends StatefulWidget {
  final LyricController controller;
  final LyricPreset? preset;
  final Object? viewId;
  final Widget Function(BuildContext context, Widget lyrics)? _sceneBuilder;
  final ValueChanged<LyricLineDetails>? onLineTap;
  final ValueChanged<LyricLineDetails?>? onSelectionChanged;
  final ValueChanged<bool>? onFollowChanged;

  /// Use [sceneBuilder] to place the lyric viewport between a player header
  /// and controls. Include the supplied child once with bounded width and
  /// height. Spatial lines fill the scene while gestures stay local to it.
  const LyricView(
      {Key? key,
      required this.controller,
      this.preset,
      this.viewId,
      Widget Function(BuildContext context, Widget lyrics)? sceneBuilder,
      this.onLineTap,
      this.onSelectionChanged,
      this.onFollowChanged})
      : _sceneBuilder = sceneBuilder,
        super(key: key);
  @override
  State<LyricView> createState() => _LyricViewState(runtimeType);
}

class _LyricViewState extends State<LyricView> with TickerProviderStateMixin {
  _LyricViewState(this._ownerType);

  // An external 'implements LyricView' may delegate createState to us.
  // That widget implements the public interface only, with no private fields.
  final Type _ownerType;
  final EdgeFade _fade = EdgeFade();
  final Object _automaticId = Object();
  // Keep the Scrollable and its position when a scene reparents the viewport.
  final _viewportKey = GlobalKey();
  late LyricViewSession _session;
  @override
  void initState() {
    super.initState();
    _connect();
  }

  void _connect() {
    _session = LyricViewSession(
        controller: widget.controller,
        viewId: widget.viewId ?? _automaticId,
        vsync: this);
  }

  @override
  void didUpdateWidget(LyricView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller ||
        widget.viewId != oldWidget.viewId) {
      _session.dispose();
      _connect();
    }
  }

  @override
  Widget build(BuildContext context) {
    final preset = widget.preset ?? LyricPresetScope.of(context);
    _session.onLineTap = widget.onLineTap;
    _session.onSelectionChanged = widget.onSelectionChanged;
    _session.onFollowChanged = widget.onFollowChanged;
    final media = context.dependOnInheritedWidgetOfExactType<MediaQuery>();
    // Keep bare Flutter 2 hosts (without MediaQuery) at their native resolution.
    // ignore: deprecated_member_use
    final fallbackPixelRatio = ui.window.devicePixelRatio;
    _session.configure(
        ResolvedPreset(preset,
            ambient: DefaultTextStyle.of(context).style,
            direction: Directionality.of(context),
            // ignore: deprecated_member_use
            textScaleFactor: media?.data.textScaleFactor ?? 1,
            devicePixelRatio:
                media?.data.devicePixelRatio ?? fallbackPixelRatio,
            locale: Localizations.maybeLocaleOf(context)),
        // ignore: deprecated_member_use
        enabled: TickerMode.of(context),
        disableAnimations: media?.data.disableAnimations ?? false);
    final canScroll =
        preset.interactive && preset.displayMode == LyricDisplayMode.scrollable;
    Widget presentation(bool foreground) => ValueListenableBuilder<int>(
          valueListenable: _session.presentation,
          builder: (context, _, __) {
            if (_session.isEmpty) {
              return foreground
                  ? (preset.emptyBuilder?.call(context) ??
                      const SizedBox.shrink())
                  : const SizedBox.shrink();
            }
            final builder = foreground
                ? preset.selectionForegroundBuilder
                : preset.selectionBackgroundBuilder;
            if (builder == null) return const SizedBox.shrink();
            final details = _session.selectionDetails;
            return details == null
                ? const SizedBox.shrink()
                : builder(context, details);
          },
        );
    final viewport = Stack(key: _viewportKey, fit: StackFit.expand, children: [
      Positioned.fill(child: IgnorePointer(child: presentation(false))),
      Positioned.fill(
          child: Listener(
        onPointerSignal: _session.pointerSignal,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: preset.interactive
              ? (details) => _session.tapAt(details.localPosition)
              : null,
          child: NotificationListener<ScrollNotification>(
            onNotification: _session.scrollNotification,
            child: LyricEdgeMask(
                fade: EdgeFade.perRow(preset, _session.reduceMotion)
                    ? const LyricEdgeFade.none()
                    : preset.edgeFade,
                cache: _fade,
                child: Scrollable(
                    // A reused Scrollable carries its drag or fling into a
                    // replacement controller, even after correcting pixels.
                    key: ObjectKey(_session),
                    controller: _session.scrollController,
                    physics: canScroll
                        ? const ClampingScrollPhysics()
                        : const NeverScrollableScrollPhysics(),
                    viewportBuilder: (context, offset) =>
                        LyricViewport(session: _session, offset: offset))),
          ),
        ),
      )),
      Positioned.fill(child: presentation(true)),
    ]);
    final scene =
        widget.runtimeType == _ownerType ? widget._sceneBuilder : null;
    _session.paintLinesInScene = scene != null;
    if (scene == null) return viewport;
    final spatial = _session.spatialScene;
    return Stack(fit: StackFit.expand, children: [
      if (spatial != null)
        Positioned.fill(
          child: AnimatedBuilder(
            // Only remove the full-screen painter once the last stroke has
            // retracted. Keep the lyric viewport and player controls intact.
            animation: spatial,
            builder: (_, child) =>
                spatial.hasLineLayer ? child! : const SizedBox.shrink(),
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(painter: _SpatialLines(_session)),
              ),
            ),
          ),
        ),
      scene(context, viewport),
    ]);
  }

  @override
  void dispose() {
    _session.dispose();
    super.dispose();
  }
}

/// Shares the sampled camera without rebuilding the player's controls.
class _SpatialLines extends CustomPainter {
  final LyricViewSession session;
  _SpatialLines(this.session) : super(repaint: session);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    session.paintCameraLines(canvas, size);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SpatialLines oldDelegate) => true;
}
