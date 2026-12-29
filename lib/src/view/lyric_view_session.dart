import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import '../controller/lyric_controller.dart';
import '../model/lyric_document.dart';
import '../model/lyric_gap.dart';
import '../preset/lyric_effects.dart';
import '../preset/lyric_preset.dart';
import '../rendering/lyric_camera.dart';
import '../rendering/lyric_countdown_painter.dart';
import '../rendering/lyric_geometry.dart';
import '../rendering/lyric_layout.dart';
import '../rendering/lyric_paint_source.dart';
import '../rendering/lyric_painter.dart';
import '../rendering/lyric_scroll_motion.dart';
import '../rendering/lyric_transitions.dart';
import '../rendering/lyric_viewport_layout.dart';
import '../rendering/lyric_word_animation.dart';
import '../rendering/lyric_word_layout.dart';
import '../rendering/lyric_word_motion.dart';
import '../rendering/lyric_word_raster.dart';
import '../rendering/resolved_preset.dart';
import '../rendering/spatial_scene.dart';
import 'lyric_details.dart';

/// Coordinates a single attached view. Playback and gestures invalidate the
/// layout or the frame. Only the layout pass changes the primary paragraphs.
/// Painters consume [LyricPaintSource] without access to these mutations.
class LyricViewSession extends ChangeNotifier
    implements LyricPaintSource, LyricTransitionHost {
  final LyricController controller;
  final Object viewId;
  final TickerProvider _vsync;
  final _viewport = LyricViewportLayout();
  late final LyricTransitions _transitions;
  late final LyricScrollMotion _scroll;
  late final LyricWordAnimation _words;
  late LyricGeometry _geometry;
  List<LyricPaintRow>? _settledRows;
  SpatialScene? _scene;
  MistFrame? _mist;
  SpatialScene? get spatialScene => _scene;
  LyricCameraFrame? get cameraFrame => _scene?.frame;
  bool paintLinesInScene = false;
  final presentation = ValueNotifier<int>(0);
  late final LyricViewConnection connection;
  ScrollController get scrollController => _scroll.controller;
  LyricWordRasterCache get wordRasterCache => _words.cache;
  LyricLayout? get layout => _viewport.current;
  Size get size => _viewport.size;
  bool get needsLayout => _viewport.dirty;
  Matrix4? get listProjection => _geometry.listProjection;
  Rect get flatViewport => _geometry.flatViewport(following);
  ViewportOffset? _offset;
  bool reduceMotion = false;
  bool _enabled = true;
  ResolvedPreset? _style;
  bool following = true;
  bool dragging = false;
  int? selectedIndex;
  int? _browseTarget;
  int _selectionRevision = 0;
  int _scrollRevision = 0;
  int _documentRevision = 0;
  bool _disposed = false;
  bool _pendingFollow = true;
  bool _presentationScheduled = false;
  bool _animateFollow = false;
  Timer? _snapTimer;
  Timer? _resumeTimer;
  Completer<void>? _layoutReady;
  Duration _timeOffset = Duration.zero;
  Duration _lastPosition = Duration.zero;
  LyricGapTimeline? _gaps;
  LyricGap? _countdownGap;
  int? _previewIndex;
  int? _lastLyric;
  Duration? _lastLineEnd;
  Duration? _cameraEnd;
  ValueChanged<LyricLineDetails>? onLineTap;
  ValueChanged<LyricLineDetails?>? onSelectionChanged;
  ValueChanged<bool>? onFollowChanged;

  LyricViewSession(
      {required this.controller,
      required this.viewId,
      required TickerProvider vsync})
      : _vsync = vsync {
    _transitions = LyricTransitions(this,
        vsync: vsync,
        initialActive: controller.activeLineIndex ?? -1,
        onFrame: _onTransitionFrame,
        repaint: _repaint,
        present: _present);
    _scroll = LyricScrollMotion(vsync, _transitions.advanceFrame);
    _words = LyricWordAnimation(vsync, _prepareNextLine, _paintProgress);
    connection = LyricViewConnection(
        controller: controller,
        id: viewId,
        resume: resumeFollow,
        scroll: scrollToLine,
        onSourceModeChanged: () {
          if (_scene != null) _playbackChanged();
        });
    _documentRevision = connection.documentRevision;
    _timeOffset = controller.timeOffset;
    _lastPosition = controller.effectivePosition;
    controller.addListener(_playbackChanged);
  }

  LyricPreset get preset => _style!.preset;
  double get devicePixelRatio => _style!.devicePixelRatio;
  int get _active => _transitions.activeIndex;
  int get activeIndex => _active;
  Duration positionFor(int index) =>
      _transitions.positionFor(index, controller.effectivePosition);
  double get scrollY => _offset?.hasPixels == true ? _offset!.pixels : 0;
  bool get isEmpty =>
      !hasCountdown &&
      (controller.document?.lines.isNotEmpty != true ||
          (preset.displayMode == LyricDisplayMode.activeLine &&
              _active < 0 &&
              !_transitions.hasOutgoing));
  bool get hasCountdown => _countdownGap != null;
  int? get countdownNextIndex => _previewIndex ?? _countdownGap?.nextIndex;
  // A preview has a paragraph and a camera, but no playback activity.
  int get displayIndex => _previewIndex ?? _active;

  // A paragraph can disappear without the controller changing lines. A
  // trailing blank can also become active while the last lyric is leaving.
  int get semanticIndex {
    if (!activeOnly) return controller.activeLineIndex ?? -1;
    if (_mist?.visual.opacity == 0 || _staticCameraExited(_lastPosition)) {
      return -1;
    }
    final camera = cameraFrame;
    if (camera == null) return displayIndex;
    if (camera.textOffscreen) return -1;
    return camera.contains(displayIndex) ? displayIndex : camera.first;
  }

  LyricLine? get displayLine {
    // Never pair the previous document's animation state with new lyrics.
    if (_documentRevision != connection.documentRevision ||
        _viewport.awaitingDocument) {
      return null;
    }
    final index = semanticIndex;
    return index < 0 ? null : controller.document!.lines[index];
  }

  bool get activeOnly => preset.displayMode == LyricDisplayMode.activeLine;
  bool get _motionEnabled => _enabled && !reduceMotion;
  bool get animateTransitions =>
      _motionEnabled && _scene == null && _style!.mist == null;
  bool get uniformActivity => cameraFrame != null;

  // Share the same outro boundary with the camera. Only the last entry
  // at each timestamp can become active, even when that entry is blank.
  int get _lastLyricIndex => _lastLyric ??= _findLastLyric();

  int _findLastLyric() {
    final lines = controller.document!.lines;
    // A camera exit follows the source timestamps. A hold instead looks
    // back for the last entry that this particular view could display.
    final includeTranslation =
        !preset.holdLastLine || preset.text.showTranslation;
    for (var i = lines.length - 1; i >= 0; i--) {
      final line = lines[i];
      if (!hasLyricText(line, showTranslation: includeTranslation)) continue;
      if (i + 1 == lines.length || line.start != lines[i + 1].start) return i;
      if (!preset.holdLastLine) break;
    }
    return lines.length - 1;
  }

  bool get _holdLastLine => _style != null && activeOnly && preset.holdLastLine;
  bool get _staticCamera => _scene != null && !_motionEnabled;
  Duration get _cameraExit => _cameraEnd ??=
      LyricCameraShot.lastLineEnd(controller.document!.lines, _lastLyricIndex);

  int get _playbackIndex {
    if (hasCountdown) return -1;
    final index = controller.activeLineIndex ?? -1;
    if (index < 0 || (!_holdLastLine && !_staticCamera)) return index;
    // A trailing blank can begin before the final word ends. Without a
    // camera frame the primary layout must keep that word until the cut.
    if (index > _lastLyricIndex &&
        (_holdLastLine || controller.effectivePosition < _cameraExit)) {
      return _lastLyricIndex;
    }
    return index;
  }

  LyricLayout? layoutFor(int index) {
    final current = layout;
    if (current != null && current.contains(index)) return current;
    final peer = _scene?.peer;
    if (peer != null && peer.contains(index)) return peer;
    return _transitions.outgoingLayout(index);
  }

  bool _updateCountdown() {
    var gap = _style == null || !preset.countdown.enabled
        ? null
        : (_gaps ??= LyricGapTimeline(controller.document,
                showTranslation: preset.text.showTranslation))
            .at(controller.effectivePosition, preset.countdown);
    // A held line cannot be followed by a countdown into the outro.
    if (gap != null && _holdLastLine && gap.nextIndex > _lastLyricIndex) {
      gap = null;
    }
    final preview = gap != null && _scene != null;
    if (identical(gap, _countdownGap) && preview == (_previewIndex != null)) {
      return false;
    }
    _countdownGap = gap;
    _previewIndex = null;
    if (gap != null && _scene != null) {
      // Match the controller's last entry at a shared timestamp.
      final lines = controller.document!.lines;
      var index = gap.nextIndex;
      while (index + 1 < lines.length && lines[index + 1].start == gap.end) {
        index++;
      }
      _previewIndex = index;
    }
    return true;
  }

  LyricCountdownFrame? get countdownFrame {
    final gap = _countdownGap;
    if (gap == null || size.isEmpty) return null;
    final config = preset.countdown;
    final current = layout;
    final next = countdownNextIndex!;
    var height = config.height;
    final double y;
    if (_previewIndex != null) {
      if (current == null || !current.contains(next)) return null;
      y = _lineTop(next, current) - config.spacing - height;
    } else if (_style!.mist != null) {
      // Mist has no preview paragraph to carry the dots into the reading area.
      final bounds = _geometry.readingBounds;
      height = math.min(height, bounds.height);
      y = (_geometry.activeAnchorY - height / 2)
          .clamp(bounds.top, math.max(bounds.top, bounds.bottom - height))
          .toDouble();
    } else if (activeOnly) {
      y = _geometry.activeAnchorY - height / 2;
    } else {
      if (current == null) return null;
      // Share the next row's travel, wave and reflow while browsing.
      y = lineTop(next) + visualState(next).offset.dy - current.countdownExtent;
    }
    return LyricCountdownFrame(
      nextIndex: next,
      gapStart: gap.start,
      gapEnd: gap.end,
      displayStart: gap.displayStart(config),
      dotProgress: gap.dotProgress(controller.effectivePosition, config),
      position: controller.effectivePosition,
      isIntro: gap.isIntro,
      rect: Rect.fromLTWH(_style!.padding.left, y,
          math.max(0, size.width - _style!.padding.horizontal), height),
    );
  }

  LyricCountdownPainter? get countdownPainter {
    final frame = countdownFrame;
    if (frame == null) return null;
    final cylinder = _geometry.cylinder(following);
    final edges = _geometry.rowFade;
    Paint? fade;
    if (edges != null) {
      // Dots share the cylinder and list perspective, but never the tilt
      // of the lyric that follows them.
      final rect = frame.rect;
      final projection = cylinder?.projection(cylinder.front(rect));
      final mask =
          edges.resolve(rect, _geometry.combine(projection), rect.height);
      if (mask == null) return null;
      fade = mask.paint;
    }
    return LyricCountdownPainter(_style!, frame,
        cylinder: cylinder,
        fade: fade,
        spatialBounds: _scene == null ? null : _geometry.readingBounds,
        animate: _motionEnabled);
  }

  void _syncScene({bool newDocument = false}) {
    _scene?.sync(
        camera: preset.effects.camera,
        enabled: _motionEnabled,
        hasActive: displayIndex >= 0,
        manual: controller.progressSource == null,
        advancing: controller.isAdvancing,
        newDocument: newDocument);
  }

  // Without motion there is no camera frame. Cut at the same timestamp
  // that would start the exit, without creating a shot or a second layout.
  bool _staticCameraExited(Duration position) =>
      _staticCamera &&
      !_holdLastLine &&
      _active >= 0 &&
      _active >= _lastLyricIndex &&
      position >= _cameraExit;

  void _sampleCamera() {
    final scene = _scene;
    if (scene == null ||
        !_motionEnabled ||
        displayIndex < 0 ||
        size.isEmpty ||
        layout == null) {
      return;
    }
    scene.sample(controller.document!, displayIndex, _lastLyricIndex, _gaps,
        _style!, size, controller.effectivePosition);
    _transitions.clearFrame();
  }

  MistFrame? _sampleMist() {
    final mist = _style?.mist;
    if (mist == null || _active < 0) return null;
    final lines = controller.document!.lines;
    final line = lines[_active];
    // Silence markers advance playback but must not leave a tappable row.
    if (!hasLyricText(line, showTranslation: preset.text.showTranslation)) {
      return MistFrame.hidden;
    }
    Duration? end;
    if (preset.holdLastLine && _active == _lastLyricIndex) {
      end = null;
    } else if (_active + 1 < lines.length) {
      end = lines[_active + 1].start;
      // An interlude replaces the current paragraph before the next lyric.
      final gap =
          _gaps?.at(end - const Duration(microseconds: 1), preset.countdown);
      if (gap != null) end = gap.displayStart(preset.countdown);
    } else {
      // Scan the final line's words once, including for an untimed ending.
      final last = _lastLineEnd ??= lyricEnding(line).end ?? line.start;
      if (last > line.start) end = last;
    }
    final position = controller.effectivePosition;
    if (!_motionEnabled) {
      return end != null && position >= end
          ? MistFrame.hidden
          : MistFrame.still;
    }
    return mist.sample(position, line.start, end);
  }

  void configure(ResolvedPreset style,
      {bool enabled = true, bool disableAnimations = false}) {
    final old = _style;
    final value = style.preset;
    if (old == null || value != old.preset) style.validate();
    final changed = old == null || !style.samePresentation(old);
    final remeasure = old == null || (changed && style.needsTextLayout(old));
    final motionChanged =
        reduceMotion != disableAnimations || _enabled != enabled;
    if (old == null ||
        remeasure ||
        (changed && !style.sameTextPaint(old)) ||
        style.devicePixelRatio != old.devicePixelRatio) {
      _words.invalidate(clearCache: true);
    }
    final translationChanged =
        value.text.showTranslation != old?.preset.text.showTranslation;
    if (translationChanged) _gaps = null;
    if (translationChanged || value.holdLastLine != old?.preset.holdLastLine) {
      _lastLyric = null;
    }
    _style = style;
    _transitions.clearFrame();
    reduceMotion = disableAnimations;
    _enabled = enabled;
    connection.enabled = enabled;
    _scroll.configure(value, animate: _motionEnabled);
    _words.configure(style, animate: _motionEnabled);
    if (value.hasCamera) {
      _scene ??= SpatialScene(vsync: _vsync, repaint: _repaint);
    } else {
      _scene?.dispose();
      _scene = null;
    }
    if (changed || motionChanged) {
      _settledRows = null;
      _geometry = LyricGeometry(style, size, reduceMotion);
    }
    if (_updateCountdown()) {
      _viewport.invalidate();
      _pendingFollow = following;
    }
    final next = _playbackIndex;
    if (old == null) {
      _transitions.resetActive(next);
    } else if (_active != next) {
      _transitions.retarget(active: next);
      _viewport.invalidate(replace: activeOnly);
      _pendingFollow = following;
    } else if (changed && hasCountdown) {
      _transitions.retargetFocus();
    }
    _syncScene();
    _mist = _sampleMist();
    if (motionChanged && value.hasCamera) _viewport.invalidate();
    if (changed || (motionChanged && !_motionEnabled)) {
      _finishAnimations();
      if (following) {
        _viewport.invalidate();
        _pendingFollow = true;
      }
    }
    if (changed) {
      _viewport.invalidate(
          replace: remeasure || value.displayMode != old.preset.displayMode);
      if (!value.interaction.interactive || activeOnly) {
        _setFollowing(true);
        _select(null);
      }
      _pendingFollow = following;
    }
    if (changed || motionChanged) {
      _cancelTimers();
      if (enabled && !following) _scheduleIdle();
    }
    _syncFloatTicker();
    if (changed) {
      _repaint();
      _present();
    }
  }

  void _finishAnimations() {
    _transitions.finish();
    _scroll.finish();
  }

  void _onTransitionFrame() {
    _syncFloatTicker();
    _repaint();
    if (!following) _present();
  }

  bool get characterFloatEnabled => _words.enabled;

  void _prepareNextLine() {
    final current = layout;
    if (current == null ||
        _active < 0 ||
        needsLayout ||
        !following ||
        _transitions.isAnimating ||
        _scroll.isMoving) {
      return;
    }
    _words.prepareNext(current, _active + 1);
  }

  bool _hasFloatingCharacters(int index) {
    if (activity(index) <= 0) return false;
    if (preset.motion.wordEffects.floatMode == LyricFloatMode.all) return true;
    final line = layoutFor(index)?.wordLine(index, true);
    if (line == null) return false;
    return line.segments.isEmpty ||
        line.segments
            .any((segment) => segment.progress(positionFor(index)) > 0);
  }

  void _syncFloatTicker() {
    if (_disposed) return;
    _words.sync(_offset != null &&
        characterFloatEnabled &&
        _style!.mist == null &&
        !isEmpty &&
        cameraFrame?.textOffscreen != true &&
        visibleIndices.any(_hasFloatingCharacters));
  }

  double characterFloatLift(int line, int character,
      {LyricWordLine? wordLine}) {
    if (!characterFloatEnabled || activity(line) <= 0) return 0;
    if (preset.motion.wordEffects.floatMode == LyricFloatMode.highlighted) {
      wordLine ??= layoutFor(line)?.wordLine(line, true);
    }
    return _words.lift(
        line, character, wordLine, activity(line), positionFor(line));
  }

  double wordPopLift(int line, LyricWordSegment segment) {
    final effects = preset.motion.wordEffects;
    if (reduceMotion || effects.lift == 0) return 0;
    return effects.lift *
        activity(line) *
        lyricWordPop(positionFor(line), segment.start, effects.liftDuration);
  }

  double activity(int index) => visualState(index).activity;
  double get focus => _transitions.focus;
  LyricLineVisualState visualState(int index) =>
      index == _active && _mist != null
          ? _mist!.visual
          : _transitions.visualState(index);
  double blurFor(int index) => index == _active && _mist != null
      ? _mist!.visual.blurSigma
      : _transitions.blurFor(index);

  Iterable<int> get visibleIndices sync* {
    if (activeOnly) {
      if (hasCountdown) {
        if (layout?.contains(displayIndex) == true) yield displayIndex;
        return;
      }
      if (_staticCameraExited(_lastPosition)) return;
      final camera = cameraFrame;
      if (camera != null) {
        if (camera.second != null) yield camera.second!;
        yield camera.first;
        return;
      }
      yield* _transitions.outgoingIndices;
      if (layout?.contains(_active) == true) yield _active;
      return;
    }
    final current = layout;
    if (current == null || current.metrics.isEmpty) return;
    final margin = _transitions.paintMargin;
    for (var i =
            current.lineAtOffset(scrollY + flatViewport.top - margin, _active);
        i < current.firstIndex + current.metrics.length;
        i++) {
      if (current.lineTop(i, _active) - scrollY >
          flatViewport.bottom + margin) {
        break;
      }
      yield i;
    }
  }

  double displacement(int index) => _scroll.displacement(index, scrollY);

  Iterable<int> get _motionCandidates {
    final countdown = countdownNextIndex;
    return !activeOnly && countdown != null
        ? visibleIndices.followedBy([countdown])
        : visibleIndices;
  }

  void attachOffset(ViewportOffset offset) {
    if (identical(offset, _offset)) return;
    _offset?.removeListener(_scrolled);
    _offset = offset..addListener(_scrolled);
    _viewport.invalidate();
  }

  void detachOffset(ViewportOffset offset) {
    if (!identical(offset, _offset)) return;
    _offset?.removeListener(_scrolled);
    _offset = null;
    _syncFloatTicker();
  }

  void fontsChanged() {
    _words.invalidate(clearCache: true);
    _viewport.invalidate(replace: true);
    _pendingFollow = following;
    _repaint();
  }

  void layoutViewport(Size viewportSize) {
    final changedSize = size != viewportSize;
    if (!needsLayout && !changedSize) return;
    _settledRows = null;
    final firstLayout = layout == null;
    final changedWidth = size.width != viewportSize.width;
    if (needsLayout || changedWidth) {
      _words.invalidate(clearCache: changedWidth);
    }
    if (changedSize) {
      _finishAnimations();
      _geometry = LyricGeometry(_style!, viewportSize, reduceMotion);
    }
    _viewport.layout(controller.document, _style!, viewportSize, _transitions,
        _scene, countdownNextIndex,
        lastLyricIndex:
            _scene != null && displayIndex >= 0 ? _lastLyricIndex : null);
    _sampleCamera();
    // A countdown row can appear or disappear while the host seeks from
    // a selection callback. Recompute the requested row's offset after layout.
    final target = _browseTarget;
    double? selectionOffset;
    if (target != null && layout?.contains(target) == true) {
      final y =
          layout!.lineOffsetY(target, _active, preset.layout.selectionAnchor);
      if (_scroll.programmatic) {
        _scroll.retarget(y);
      } else {
        selectionOffset = y;
      }
    }
    _viewport.applyDimensions(_offset!, _transitions,
        selectionOffset: selectionOffset,
        alignToAnchor: following &&
            (firstLayout || changedSize || (_pendingFollow && !_animateFollow)),
        preserveReflow: hasCountdown && following && _animateFollow);
    _updateSelection();
    final animateFollow = _pendingFollow &&
        following &&
        layout != null &&
        _animateFollow &&
        !firstLayout &&
        !changedSize;
    _pendingFollow = false;
    if (animateFollow) {
      final revision = _scrollRevision;
      _afterFrame(() {
        if (_currentScroll(revision) && following && !needsLayout) {
          _follow(true);
        }
      });
    }
    _transitions.clearFrame();
    _syncFloatTicker();
    _present();
    final ready = _layoutReady;
    if (ready != null) {
      _afterFrame(() {
        // An earlier post-frame callback can replace the song. Wait for the
        // new layout instead of releasing its requests with stale geometry.
        if (needsLayout) return;
        if (!ready.isCompleted) ready.complete();
        if (identical(_layoutReady, ready)) _layoutReady = null;
      });
    }
  }

  void _playbackChanged() {
    if (_disposed) return;
    final previousPosition = _lastPosition;
    _lastPosition = controller.effectivePosition;
    final documentChanged = _documentRevision != connection.documentRevision;
    if (documentChanged) {
      _gaps = null;
      _lastLyric = null;
      _lastLineEnd = null;
      _cameraEnd = null;
    }
    final countdownChanged = _updateCountdown();
    final next = _playbackIndex;
    final activeChanged = next != _active;
    if (countdownChanged) _viewport.invalidate();
    if (_timeOffset != controller.timeOffset) {
      _timeOffset = controller.timeOffset;
      _present();
    }
    if (documentChanged) {
      _scene?.clear();
      _words.invalidate(clearCache: true);
      _documentRevision = connection.documentRevision;
      _scrollRevision++;
      _cancelTimers();
      _viewport.resetDocument();
      _pendingFollow = true;
      _animateFollow = false;
      if (_style != null) _finishAnimations();
    }
    if (_viewport.awaitingDocument) {
      _transitions.resetActive(next);
      if (documentChanged) {
        _select(null);
        _setFollowing(true);
      }
    } else if (countdownChanged && hasCountdown && activeOnly) {
      _transitions.enterCountdown();
    } else if (activeChanged) {
      _words.invalidate();
      _viewport.captureExit(_transitions, next, previousPosition);
      _transitions.retarget(active: next);
      if (activeOnly || preset.layout.layoutMode == LyricLayoutMode.dualStyle) {
        _viewport.invalidate();
        _pendingFollow = following;
        _animateFollow = !activeOnly;
      }
      if (following && !needsLayout) _follow(true);
    }
    if (countdownChanged && !_viewport.awaitingDocument) {
      if (!activeChanged && !activeOnly) _transitions.retarget();
      _pendingFollow = following;
      _animateFollow = !activeOnly;
    }
    _syncScene(newDocument: documentChanged);
    final previousMist = _mist;
    _mist = _sampleMist();
    if (documentChanged || activeChanged || countdownChanged) {
      _settledRows = null;
      _present();
    } else if (!needsLayout &&
        !hasCountdown &&
        cameraFrame == null &&
        _staticCameraExited(previousPosition) ==
            _staticCameraExited(_lastPosition) &&
        identical(previousMist, _mist) &&
        !preset.motion.wordEffects.enabled &&
        (!preset.effects.highlight.enabled ||
            displayLine?.words?.isNotEmpty != true)) {
      // Timed words only need progress paints when this view uses them.
      // Scroll and transition animations still schedule their own frames.
      return;
    }
    if (!needsLayout) _sampleCamera();
    _syncFloatTicker();
    _paintProgress();
  }

  double get highlightWidth => highlightWidthFor(_active, true);
  double highlightWidthFor(int index, bool active) =>
      layoutFor(index)?.highlightWidth(index, active, positionFor(index)) ?? 0;

  LyricPainter? get painter {
    final current = layout ?? _transitions.firstOutgoingLayout;
    if (current == null) return null;
    return LyricPainter(
        layout: current,
        playIndex: _active,
        scrollY: scrollY,
        isSelecting: !following,
        selectedIndex: selectedIndex,
        source: this);
  }

  void paintCameraLines(Canvas canvas, Size bounds) =>
      _scene?.paintLines(canvas, bounds, _style!, controller.position);

  void paintBackground(Canvas canvas, Size size) {
    if (!paintLinesInScene) paintCameraLines(canvas, size);
  }

  double scaleFor(int index) => visualState(index).scale;
  bool paintsActive(int index) =>
      hasCountdown ? index == _previewIndex : index == _active || activeOnly;
  double lineTop(int index) => _lineTop(index, layoutFor(index)!);

  double _lineTop(int index, LyricLayout current) {
    return activeOnly
        ? _geometry.activeAnchorY -
            current.anchorOffsetY(
                index, true, preset.layout.activeAnchor.target)
        : current.lineTop(index, _active) - scrollY + displacement(index);
  }

  Rect baseRect(int index) {
    final current = layoutFor(index);
    return current == null
        ? Rect.zero
        : _geometry.baseRect(
            current, index, paintsActive(index), _lineTop(index, current));
  }

  Matrix4? _lineRoll(int index) {
    final peer = _transitions.rollPeer(index);
    if (peer == null) return null;
    final value = activity(index);
    final rect = baseRect(index);
    // From silence, turn in from below. With no next lyric, turn out above.
    if (peer < 0) {
      return _geometry.lineRoll(rect, value, index == _active, rect, 1 - value);
    }
    final other = baseRect(peer);
    return _geometry.lineRoll(
        rect, value, index > peer, other, other.isEmpty ? 0 : activity(peer));
  }

  LyricPaintRow? _row(int index, {bool cull = false, bool content = false}) {
    final current = layoutFor(index);
    if (current == null) return null;
    final visual = visualState(index);
    if (cull && visual.opacity <= 0) return null;
    return _geometry.row(index, current,
        active: paintsActive(index),
        top: _lineTop(index, current),
        state: visual,
        following: following,
        lineRoll: _lineRoll(index),
        countdown:
            index == _previewIndex ? countdownPainter?.spatialExtent : null,
        camera: cameraFrame,
        // The float follows the tilting row. Timed highlights and pop keep
        // level baselines, even before the first word.
        ripple: _mist != null &&
                !preset.effects.highlight.enabled &&
                preset.motion.wordEffects.lift == 0
            ? _mist!.ripple
            : 0,
        sigma: cull ? blurFor(index) : 0,
        cull: cull,
        content: content);
  }

  Iterable<LyricPaintRow> get paintRows {
    // Once list motion settles, only the word clock changes. Retain the
    // visible geometry until the next layout, scroll, or visual state change.
    // A camera or a fading active-only layout owns short-lived paragraphs.
    if (activeOnly ||
        !following ||
        needsLayout ||
        _transitions.isAnimating ||
        _scroll.isMoving) {
      return _prepareRows();
    }
    return _settledRows ??= _prepareRows().toList(growable: false);
  }

  Iterable<LyricPaintRow> _prepareRows() sync* {
    for (final index in visibleIndices) {
      final row = _row(index, cull: true);
      if (row != null) yield row;
    }
  }

  Rect contentRect(int index) =>
      _geometry.projected(_row(index, content: true));
  Rect lineRect(int index) => _geometry.projected(_row(index));
  Rect flatLineRect(int index) => _row(index)?.bounds ?? Rect.zero;
  Rect cameraTextBounds(int index) => contentRect(index);

  Matrix4? lineProjection(int index, Rect rect) =>
      _geometry.combine(localLineProjection(index, rect));

  Matrix4? localLineProjection(int index, Rect rect) {
    final current = layoutFor(index);
    if (current == null) return null;
    return _geometry.localProjection(index, rect, current,
        active: paintsActive(index),
        state: visualState(index),
        following: following,
        lineRoll: _lineRoll(index),
        countdown:
            index == _previewIndex ? countdownPainter?.spatialExtent : null,
        camera: cameraFrame);
  }

  void _scrolled() {
    if (_disposed) return;
    _transitions.clearFrame();
    _updateSelection();
    _syncFloatTicker();
    _repaint();
    if (!following) _present();
    if (dragging &&
        preset.interaction.selectionSnapMode ==
            LyricSelectionSnapMode.onDragPause) {
      _scheduleSnap();
    }
  }

  void _updateSelection() {
    final current = layout;
    if (following || current == null || current.metrics.isEmpty) {
      _select(null);
      return;
    }
    _select(current.closestToAnchor(
        scrollY, _active, preset.layout.selectionAnchor));
  }

  void _select(int? index) {
    if (selectedIndex == index) return;
    selectedIndex = index;
    _selectionRevision++;
    if (_style != null) _transitions.retargetFocus();
    final details = index == null ? null : lineDetails(index);
    final document = _documentRevision;
    _emit(() {
      if (details == null || document == connection.documentRevision) {
        onSelectionChanged?.call(details);
      }
    }, selection: _selectionRevision);
    _present();
  }

  void _setFollowing(bool value) {
    if (value) _browseTarget = null;
    if (following == value) return;
    following = value;
    // Layout can realign the anchor without a scroll command. Cancel the
    // native drag or fling now so it cannot move the aligned row next frame.
    if (value && scrollController.hasClients) {
      final position = scrollController.position;
      if (position.hasPixels && position.isScrollingNotifier.value) {
        position.jumpTo(position.pixels);
      }
    }
    if (_style != null) _transitions.retargetFocus();
    _emit(() => onFollowChanged?.call(value));
    _present();
  }

  void beginBrowsing({bool programmatic = false}) {
    if (_disposed ||
        (!preset.interaction.interactive && !programmatic) ||
        activeOnly ||
        isEmpty) {
      return;
    }
    if (!programmatic) _scrollRevision++;
    _browseTarget = null;
    _scroll.capture(_motionCandidates, scrollY);
    _pendingFollow = false;
    _cancelTimers();
    _setFollowing(false);
    _updateSelection();
    _repaint();
  }

  bool scrollNotification(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification is ScrollStartNotification) {
      if (notification.dragDetails != null || !_scroll.programmatic) {
        beginBrowsing();
      }
      dragging = notification.dragDetails != null;
    } else if (notification is ScrollUpdateNotification) {
      if (notification.dragDetails != null) dragging = true;
    } else if (notification is ScrollEndNotification) {
      dragging = false;
      if (!_scroll.programmatic && !following) _scheduleIdle();
    } else if (notification is UserScrollNotification &&
        notification.direction == ScrollDirection.idle) {
      dragging = false;
    }
    if (!following) _present();
    return false;
  }

  void pointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent) {
      beginBrowsing();
      if (!following) _scheduleIdle();
    }
  }

  void _cancelTimers() {
    _snapTimer?.cancel();
    _resumeTimer?.cancel();
  }

  void _scheduleSnap() {
    _snapTimer?.cancel();
    if (!_enabled ||
        following ||
        preset.interaction.selectionSnapMode == LyricSelectionSnapMode.none) {
      return;
    }
    _snapTimer = Timer(preset.interaction.selectionSnapDelay, () {
      if (!_disposed && !following && selectedIndex != null) {
        final target = layout!.lineOffsetY(
            selectedIndex!, _active, preset.layout.selectionAnchor);
        if (dragging && scrollController.hasClients) {
          // animateTo/jumpTo cancels Flutter's drag activity. Preserve the
          // current gesture so a paused finger can continue after snapping.
          final position = scrollController.position;
          final clamped = target
              .clamp(position.minScrollExtent, position.maxScrollExtent)
              .toDouble();
          position.correctBy(clamped - position.pixels);
          _updateSelection();
          _repaint();
          _present();
        } else {
          _moveTo(target, true);
        }
      }
    });
  }

  void _scheduleIdle() {
    _cancelTimers();
    if (following || !_enabled) return;
    _scheduleSnap();
    final delay = preset.interaction.resumeDelay;
    if (delay != null) {
      _resumeTimer = Timer(delay, () {
        resumeFollow(true);
      });
    }
  }

  Future<void> _moveTo(double target, bool animate, {int? origin}) async {
    if (_disposed || !scrollController.hasClients) return;
    await _scroll.moveTo(target,
        candidates: _motionCandidates,
        animate: animate,
        origin: origin ?? math.max(0, _active),
        viewportHeight: size.height);
  }

  Future<void> _follow(bool animate, {int? origin}) async {
    if (layout == null || !scrollController.hasClients) return;
    final target = _viewport.followOffset(
        _active, scrollController.position.minScrollExtent);
    await _moveTo(target, animate, origin: origin ?? countdownNextIndex);
  }

  // Requests can share a layout future. Only the latest request may move
  // the view or schedule idle work after a wait or a user callback.
  bool _currentScroll(int revision) =>
      !_disposed && revision == _scrollRevision;

  Future<void> resumeFollow(bool animate, {int? origin}) async {
    if (_disposed) return;
    final revision = ++_scrollRevision;
    _cancelTimers();
    _setFollowing(true);
    if (!_currentScroll(revision)) return;
    _select(null);
    if (!_currentScroll(revision)) return;
    dragging = false;
    if (needsLayout) {
      // Realignment during layout bypasses moveTo's cancellation of a
      // programmatic scroll already in flight.
      if (_scroll.programmatic) _scroll.finish();
      _pendingFollow = true;
      _animateFollow = false;
      await _waitForLayout();
    } else {
      await _follow(animate, origin: origin);
    }
    if (_currentScroll(revision)) _repaint();
  }

  Future<void> scrollToLine(int index, bool animate) async {
    if (_disposed) return;
    final revision = ++_scrollRevision;
    _cancelTimers();
    if (_style == null || needsLayout) {
      // Do not jump to a superseded follow target before browsing starts.
      if (_style != null && !activeOnly) _pendingFollow = false;
      await _waitForLayout();
    }
    if (!_currentScroll(revision) || activeOnly) return;
    beginBrowsing(programmatic: true);
    if (!_currentScroll(revision)) return;
    final current = layout;
    if (current == null || index < 0 || index >= current.metrics.length) return;
    _browseTarget = index;
    await _moveTo(
        current.lineOffsetY(index, _active, preset.layout.selectionAnchor),
        animate,
        origin: index);
    if (_currentScroll(revision) && !following && !dragging) {
      _scheduleIdle();
    }
  }

  Future<void> _waitForLayout() {
    if (_disposed || !needsLayout) return Future<void>.value();
    _layoutReady ??= Completer<void>();
    return _layoutReady!.future;
  }

  LyricLineDetails lineDetails(int index) {
    final doc = controller.document!;
    final line = doc.lines[index];
    final position = line.start - doc.offset - controller.timeOffset;
    return LyricLineDetails(
        viewId: viewId,
        index: index,
        line: line,
        seekPosition: position < Duration.zero ? Duration.zero : position);
  }

  LyricSelectionDetails? get selectionDetails {
    // Earlier controller listeners can run before this view sees the song
    // change. Never combine the old layout with the new document.
    if (_disposed || _documentRevision != connection.documentRevision) {
      return null;
    }
    final index = selectedIndex;
    final current = layout;
    if (following ||
        index == null ||
        current == null ||
        index < 0 ||
        !current.contains(index)) {
      return null;
    }
    final rect = lineRect(index);
    final revision = _documentRevision;
    // Returning to this row creates a new selection, even in the same song.
    final selection = _selectionRevision;
    bool valid() =>
        !_disposed &&
        revision == connection.documentRevision &&
        selection == _selectionRevision &&
        !following;
    return LyricSelectionDetails(
        line: lineDetails(index),
        viewportSize: size,
        lineRect: rect,
        contentRect: contentRect(index),
        anchorY: preset.layout.selectionAnchor.resolve(size.height),
        isActive: index == _active,
        isDragging: dragging,
        isSnapped: (current.lineOffsetY(
                        index, _active, preset.layout.selectionAnchor) -
                    scrollY)
                .abs() <
            .5,
        onTap: onLineTap == null || !preset.interaction.interactive
            ? null
            : () {
                if (valid()) _tap(index);
              },
        resumeFollow: () {
          if (valid()) resumeFollow(true);
        });
  }

  void tapAt(Offset position) {
    if (!preset.interaction.interactive) return;
    final index = _geometry.hitTest(position, paintRows);
    if (index != null) _tap(index);
  }

  void _tap(int index) {
    final callback = onLineTap;
    if (callback == null) return;
    final revision = _documentRevision;
    _scroll.capture(_motionCandidates, scrollY);
    _scroll.startWave(index);
    callback(lineDetails(index));
    if (!_disposed &&
        revision == connection.documentRevision &&
        preset.interaction.resumeOnTap) {
      resumeFollow(true, origin: index);
    }
  }

  void _repaint() {
    _settledRows = null;
    _paintProgress();
  }

  void _paintProgress() {
    if (!_disposed) notifyListeners();
  }

  void _afterFrame(VoidCallback callback) {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!_disposed) callback();
    });
  }

  void _emit(VoidCallback callback, {int? selection}) {
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      _afterFrame(() {
        // An earlier post-frame callback can replace the lyrics or selection.
        if (selection == null || selection == _selectionRevision) {
          callback();
        }
      });
    } else if (!_scroll.programmatic &&
        scrollController.hasClients &&
        scrollController.position.isScrollingNotifier.value) {
      // ScrollStart arrives before Flutter installs the drag controller.
      // Let it finish before a listener can cancel the gesture with jumpTo.
      final revision = _scrollRevision;
      scheduleMicrotask(() {
        // A follow listener can replace the scroll but keep the exact same
        // selection. No second _select call will announce that row.
        if (_disposed || _documentRevision != connection.documentRevision) {
          return;
        }
        if (selection == null
            ? revision == _scrollRevision
            : selection == _selectionRevision) {
          callback();
        }
      });
    } else if (!_disposed) {
      callback();
    }
  }

  void _present() {
    if (_disposed || _presentationScheduled) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      _presentationScheduled = true;
      _afterFrame(() {
        _presentationScheduled = false;
        presentation.value++;
      });
    } else {
      presentation.value++;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _settledRows = null;
    _cancelTimers();
    final ready = _layoutReady;
    _layoutReady = null;
    if (ready != null && !ready.isCompleted) ready.complete();
    _offset?.removeListener(_scrolled);
    controller.removeListener(_playbackChanged);
    connection.dispose();
    _scroll.dispose();
    _words.dispose();
    _scene?.dispose();
    _transitions.dispose();
    _viewport.dispose();
    presentation.dispose();
    super.dispose();
  }
}
