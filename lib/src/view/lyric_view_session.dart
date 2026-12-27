import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import '../controller/lyric_controller.dart';
import '../model/lyric_gap.dart';
import '../preset/lyric_effects.dart';
import '../preset/lyric_preset.dart';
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
import 'lyric_details.dart';

/// Coordinates a single attached view. Playback and gestures invalidate the
/// layout or the frame. Only the layout pass changes the primary paragraphs.
/// Painters consume [LyricPaintSource] without access to these mutations.
class LyricViewSession extends ChangeNotifier
    implements LyricPaintSource, LyricTransitionHost {
  final LyricController controller;
  final Object viewId;
  final _viewport = LyricViewportLayout();
  late final LyricTransitions _transitions;
  late final LyricScrollMotion _scroll;
  late final LyricWordAnimation _words;
  late LyricGeometry _geometry;
  List<LyricPaintRow>? _settledRows;
  final ValueNotifier<int> presentation = _PresentationNotifier();
  late final LyricViewConnection connection;
  ScrollController get scrollController => _scroll.controller;
  LyricWordRasterCache get wordRasterCache => _words.cache;
  LyricLayout? get layout => _viewport.current;
  Size get size => _viewport.size;
  bool get needsLayout => _viewport.dirty;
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
  ValueChanged<LyricLineDetails>? onLineTap;
  ValueChanged<LyricLineDetails?>? onSelectionChanged;
  ValueChanged<bool>? onFollowChanged;

  LyricViewSession(
      {required this.controller,
      required this.viewId,
      required TickerProvider vsync}) {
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
        scroll: scrollToLine);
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
  int? get countdownNextIndex => _countdownGap?.nextIndex;
  bool get activeOnly => preset.displayMode == LyricDisplayMode.activeLine;
  bool get animateTransitions => _enabled && !reduceMotion;

  LyricLayout? layoutFor(int index) {
    final current = layout;
    if (current != null && current.contains(index)) return current;
    return _transitions.outgoingLayout(index);
  }

  LyricGap? _countdownAtPosition() {
    if (_style == null || !preset.countdown.enabled) return null;
    // Preserve the existing load path for views that do not opt in.
    return (_gaps ??= LyricGapTimeline(controller.document))
        .at(controller.effectivePosition, preset.countdown);
  }

  LyricCountdownFrame? get countdownFrame {
    final gap = _countdownGap;
    if (gap == null || size.isEmpty) return null;
    final config = preset.countdown;
    final current = layout;
    // A countdown is the row immediately before the next lyric. Share that
    // row's travel, wave and reflow offsets during both following and browsing.
    final y = activeOnly
        ? _geometry.activeAnchorY - config.height / 2
        : current == null
            ? null
            : lineTop(gap.nextIndex) +
                visualState(gap.nextIndex).offset.dy -
                current.countdownExtent;
    if (y == null) return null;
    return LyricCountdownFrame(
      nextIndex: gap.nextIndex,
      gapStart: gap.start,
      gapEnd: gap.end,
      displayStart: gap.displayStart(config),
      dotProgress: gap.dotProgress(controller.effectivePosition, config),
      position: controller.effectivePosition,
      isIntro: gap.isIntro,
      rect: Rect.fromLTWH(_style!.padding.left, y,
          math.max(0, size.width - _style!.padding.horizontal), config.height),
    );
  }

  LyricCountdownPainter? get countdownPainter {
    final frame = countdownFrame;
    return frame == null
        ? null
        : LyricCountdownPainter(_style!, frame,
            animate: !reduceMotion && _enabled);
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
    _style = style;
    _transitions.clearFrame();
    reduceMotion = disableAnimations;
    _enabled = enabled;
    connection.enabled = enabled;
    _scroll.configure(value, animate: enabled && !reduceMotion);
    _words.configure(style, animate: enabled && !reduceMotion);
    if (changed || motionChanged) {
      _settledRows = null;
      _geometry = LyricGeometry(style, size);
    }
    final gap = _countdownAtPosition();
    if (!identical(gap, _countdownGap)) {
      _countdownGap = gap;
      _viewport.invalidate();
      _pendingFollow = following;
    }
    final next = hasCountdown ? -1 : controller.activeLineIndex ?? -1;
    if (old == null) {
      _transitions.resetActive(next);
    } else if (_active != next) {
      _transitions.retarget(active: next);
      _viewport.invalidate(replace: activeOnly);
      _pendingFollow = following;
    }
    if (changed || (motionChanged && (!enabled || reduceMotion))) {
      _finishAnimations();
      if (following) {
        _viewport.invalidate();
        _pendingFollow = true;
      }
    }
    if (changed) {
      _viewport.invalidate(
          replace: remeasure || value.displayMode != old?.preset.displayMode);
      if (!value.interactive || activeOnly) {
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
    if (preset.wordEffects.floatMode == LyricFloatMode.all) return true;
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
        !isEmpty &&
        visibleIndices.any(_hasFloatingCharacters));
  }

  double characterFloatLift(int line, int character,
      {LyricWordLine? wordLine}) {
    if (!characterFloatEnabled || activity(line) <= 0) return 0;
    if (preset.wordEffects.floatMode == LyricFloatMode.highlighted) {
      wordLine ??= layoutFor(line)?.wordLine(line, true);
    }
    return _words.lift(
        line, character, wordLine, activity(line), positionFor(line));
  }

  double wordPopLift(int line, LyricWordSegment segment) {
    final effects = preset.wordEffects;
    if (reduceMotion || effects.lift == 0) return 0;
    return effects.lift *
        activity(line) *
        lyricWordPop(positionFor(line), segment.start, effects.liftDuration);
  }

  double activity(int index) => visualState(index).activity;
  double get focus => _transitions.focus;
  LyricLineVisualState visualState(int index) =>
      _transitions.visualState(index);
  double blurFor(int index) => _transitions.blurFor(index);

  Iterable<int> get visibleIndices sync* {
    if (activeOnly) {
      if (hasCountdown) return;
      yield* _transitions.outgoingIndices;
      if (layout?.contains(_active) == true) yield _active;
      return;
    }
    final current = layout;
    if (current == null || current.metrics.isEmpty) return;
    final margin = _transitions.paintMargin;
    for (var i = current.lineAtOffset(scrollY - margin, _active);
        i < current.firstIndex + current.metrics.length;
        i++) {
      if (current.lineTop(i, _active) - scrollY > size.height + margin) {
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

  @override
  void removeListener(VoidCallback listener) {
    if (!_disposed) super.removeListener(listener);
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
      _geometry = LyricGeometry(_style!, viewportSize);
    }
    _viewport.layout(controller.document, _style!, viewportSize, _transitions,
        countdownNextIndex);
    // A countdown row can appear or disappear while the host seeks from
    // a selection callback. Recompute the requested row's offset after layout.
    final target = _browseTarget;
    double? selectionOffset;
    if (target != null && layout?.contains(target) == true) {
      final y = layout!.lineOffsetY(target, _active, preset.selectionAnchor);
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
    if (documentChanged) _gaps = null;
    final gap = _countdownAtPosition();
    final countdownChanged = !identical(gap, _countdownGap);
    _countdownGap = gap;
    final next = hasCountdown ? -1 : controller.activeLineIndex ?? -1;
    final activeChanged = next != _active;
    if (countdownChanged) _viewport.invalidate();
    if (_timeOffset != controller.timeOffset) {
      _timeOffset = controller.timeOffset;
      _present();
    }
    if (documentChanged) {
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
      if (activeOnly || preset.layoutMode == LyricLayoutMode.dualStyle) {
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
    if (documentChanged || activeChanged || countdownChanged) {
      _settledRows = null;
      _present();
    } else if (!needsLayout &&
        !hasCountdown &&
        !preset.wordEffects.enabled &&
        (!preset.highlight.enabled ||
            controller.activeLine?.words?.isNotEmpty != true)) {
      // Timed words only need progress paints when this view uses them.
      // Scroll and transition animations still schedule their own frames.
      return;
    }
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

  double scaleFor(int index) => visualState(index).scale;
  bool paintsActive(int index) =>
      !hasCountdown && (index == _active || activeOnly);
  double lineTop(int index) => _lineTop(index, layoutFor(index)!);

  double _lineTop(int index, LyricLayout current) {
    return activeOnly
        ? _geometry.activeAnchorY -
            current.anchorOffsetY(index, true, preset.activeAnchor.target)
        : current.lineTop(index, _active) - scrollY + displacement(index);
  }

  Rect baseRect(int index) {
    final current = layoutFor(index);
    return current == null
        ? Rect.zero
        : _geometry.baseRect(
            current, index, paintsActive(index), _lineTop(index, current));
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
        sigma: cull ? blurFor(index) : 0,
        cull: cull,
        content: content);
  }

  Iterable<LyricPaintRow> get paintRows {
    // Once list motion settles, only the word clock changes. Retain the
    // visible geometry until the next layout, scroll, or visual state change.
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
      _row(index, content: true)?.bounds ?? Rect.zero;
  Rect lineRect(int index) => _row(index)?.bounds ?? Rect.zero;

  void _scrolled() {
    if (_disposed) return;
    _transitions.clearFrame();
    _updateSelection();
    _syncFloatTicker();
    _repaint();
    if (!following) _present();
    if (dragging &&
        preset.selectionSnapMode == LyricSelectionSnapMode.onDragPause) {
      _scheduleSnap();
    }
  }

  void _updateSelection() {
    final current = layout;
    if (following || current == null || current.metrics.isEmpty) {
      _select(null);
      return;
    }
    _select(current.closestToAnchor(scrollY, _active, preset.selectionAnchor));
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
        (!preset.interactive && !programmatic) ||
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
        preset.selectionSnapMode == LyricSelectionSnapMode.none) {
      return;
    }
    _snapTimer = Timer(preset.selectionSnapDelay, () {
      if (!_disposed && !following && selectedIndex != null) {
        final target = layout!
            .lineOffsetY(selectedIndex!, _active, preset.selectionAnchor);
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
    final delay = preset.resumeDelay;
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
        current.lineOffsetY(index, _active, preset.selectionAnchor), animate,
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
        anchorY: preset.selectionAnchor.resolve(size.height),
        isActive: index == _active,
        isDragging: dragging,
        isSnapped:
            (current.lineOffsetY(index, _active, preset.selectionAnchor) -
                        scrollY)
                    .abs() <
                .5,
        onTap: onLineTap == null || !preset.interactive
            ? null
            : () {
                if (valid()) _tap(index);
              },
        resumeFollow: () {
          if (valid()) resumeFollow(true);
        });
  }

  void tapAt(Offset position) {
    if (!preset.interactive) return;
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
        preset.resumeOnTap) {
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
    final SchedulerBinding? binding = SchedulerBinding.instance;
    binding!.addPostFrameCallback((_) {
      if (!_disposed) callback();
    });
  }

  void _emit(VoidCallback callback, {int? selection}) {
    final SchedulerBinding? binding = SchedulerBinding.instance;
    if (binding!.schedulerPhase == SchedulerPhase.persistentCallbacks) {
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
    final SchedulerBinding? binding = SchedulerBinding.instance;
    if (binding!.schedulerPhase == SchedulerPhase.persistentCallbacks) {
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
    _transitions.dispose();
    _viewport.dispose();
    presentation.dispose();
    super.dispose();
  }
}

// Flutter 2 does not allow removing a listener after notifier disposal. A child
// builder may detach during didUpdateWidget after its old session was closed.
class _PresentationNotifier extends ValueNotifier<int> {
  bool _closed = false;
  _PresentationNotifier() : super(0);
  @override
  void removeListener(VoidCallback listener) {
    if (!_closed) super.removeListener(listener);
  }

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }
}
