import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import '../controller/lyric_controller.dart';
import '../model/lyric_gap.dart';
import '../preset/lyric_effects.dart';
import '../rendering/lyric_camera.dart';
import '../rendering/lyric_layout.dart';
import '../rendering/lyric_countdown_painter.dart';
import '../rendering/lyric_painter.dart';
import '../rendering/lyric_word_layout.dart';
import '../rendering/lyric_word_motion.dart';
import '../rendering/lyric_word_raster.dart';
import '../rendering/resolved_preset.dart';
import '../preset/lyric_preset.dart';
import '../view/lyric_details.dart';

/// All browsing state belongs to a single attachment, never to the controller.
class LyricViewSession extends ChangeNotifier {
  final wordRasterCache = LyricWordRasterCache();
  final LyricController controller;
  final Object viewId;
  final ScrollController scrollController = ScrollController();
  final ValueNotifier<int> presentation = _PresentationNotifier();
  late final LyricViewConnection connection;
  late final AnimationController _transition;
  late final AnimationController _focusAnimation;
  late final AnimationController _travel;
  late final AnimationController _wave;
  late final AnimationController _settle;
  late final AnimationController _lineReveal;
  bool _hasPlayed = false;
  late final Ticker _floatTicker;
  int? _checkedNext;
  Duration _floatElapsed = Duration.zero;
  Duration _floatBaseElapsed = Duration.zero;
  final Map<int, LyricLineVisualState> _stateFrom = {};
  final Map<int, LyricLineVisualState> _frameStates = {};
  final Map<int, _OutgoingLine> _outgoing = {};
  int _previousActive = -1;
  bool _animateFollow = false;
  final Map<int, Duration> _exitPositions = {};
  final Map<int, double> _residual = {};
  double _focusFrom = 0;
  double _focusTo = 0;
  double _travelFrom = 0;
  double _travelTo = 0;
  LyricAnimation _travelSpec = const LyricAnimation(duration: Duration.zero);
  int _travelOrigin = 0;
  int _waveOrigin = 0;
  Completer<void>? _travelDone;
  bool reduceMotion = false;
  bool _enabled = true;
  ResolvedPreset? _style;
  LyricLayout? layout;
  LyricCameraShot? _shot;
  LyricCameraFrame? _cameraFrame;
  LyricCameraFrame? get cameraFrame => _cameraFrame;
  bool paintLinesInScene = false;
  LyricLayout? _cameraPeer;
  ViewportOffset? _offset;
  Size size = Size.zero;
  Matrix4? _listProjection;
  Matrix4? _inverseListProjection;
  Matrix4? get listProjection => _listProjection;
  bool _hasLineTransform = false;
  Rect _flatViewport = Rect.zero;
  Rect get flatViewport => _flatViewport;
  bool needsLayout = true;
  bool following = true;
  bool dragging = false;
  bool scrolling = false;
  int? selectedIndex;
  int _selectionRevision = 0;
  int _active = -1;
  int _documentRevision = 0;
  bool _disposed = false;
  bool _replaceLayout = true;
  bool _awaitingDocumentLayout = true;
  bool _pendingFollow = true;
  bool _presentationScheduled = false;
  bool _programmatic = false;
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
    _transition = AnimationController(vsync: vsync, value: 1)
      ..addListener(_frame);
    _focusAnimation = AnimationController(vsync: vsync, value: 1)
      ..addListener(_repaint);
    _travel = AnimationController(vsync: vsync, value: 1)
      ..addListener(_travelTick);
    _wave = AnimationController(vsync: vsync, value: 1)..addListener(_frame);
    _settle = AnimationController(vsync: vsync, value: 1)..addListener(_frame);
    _lineReveal = AnimationController(
        vsync: vsync,
        duration: const Duration(milliseconds: 700),
        reverseDuration: const Duration(milliseconds: 500))
      ..addListener(_repaint);
    _floatTicker = vsync.createTicker((elapsed) {
      _floatElapsed = _floatBaseElapsed + elapsed;
      if (elapsed > Duration.zero) _prepareNextLine();
      // Float changes pixels only, never playback, layout or selection UI.
      _repaint();
    });
    _travel.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _programmatic = false;
        final done = _travelDone;
        _travelDone = null;
        if (done != null && !done.isCompleted) done.complete();
      }
    });
    connection = LyricViewConnection(
        controller: controller,
        id: viewId,
        resume: resumeFollow,
        scroll: scrollToLine);
    _documentRevision = connection.documentRevision;
    _active = controller.activeLineIndex ?? -1;
    _focusFrom = _focusTo = math.max(0, _active).toDouble();
    _timeOffset = controller.timeOffset;
    _lastPosition = controller.effectivePosition;
    controller.addListener(_playbackChanged);
  }

  LyricPreset get preset => _style!.preset;
  double get devicePixelRatio => _style!.devicePixelRatio;
  int get activeIndex => _active;
  Duration positionFor(int index) => index == _active
      ? controller.effectivePosition
      : _exitPositions[index] ?? controller.effectivePosition;
  double get scrollY => _offset?.hasPixels == true ? _offset!.pixels : 0;
  bool get isEmpty =>
      !hasCountdown &&
      (controller.document?.lines.isNotEmpty != true ||
          (preset.displayMode == LyricDisplayMode.activeLine &&
              _active < 0 &&
              _outgoing.isEmpty));
  bool get hasCountdown => _countdownGap != null;

  // Vertical padding reserves reading space for overlaid player controls.
  // Keep the actual viewport intact so a travelling lyric can cross it.
  EdgeInsets get _cameraInsets {
    final padding = _style!.padding;
    return preset.hasCamera &&
            padding.isNonNegative &&
            padding.vertical < size.height
        ? padding
        : EdgeInsets.zero;
  }

  double get _activeAnchorY {
    final insets = _cameraInsets;
    return insets.top +
        preset.activeAnchor.resolve(size.height - insets.vertical);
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
        ? _activeAnchorY - config.height / 2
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

  bool get retainsOutgoing =>
      preset.lineTransition.resolver != null ||
      preset.lineTransition.state(false).opacity < 1;
  bool get activeOnly => preset.displayMode == LyricDisplayMode.activeLine;
  LyricLayout? layoutFor(int index) {
    if (layout?.contains(index) == true) return layout;
    if (_cameraPeer?.contains(index) == true) return _cameraPeer;
    return _outgoing[index]?.layout;
  }

  void _clearCamera() {
    _shot = null;
    _cameraFrame = null;
    _cameraPeer?.dispose();
    _cameraPeer = null;
  }

  // A paused player and a buffering player both stop advancing. Hold the
  // current frame in either case. Only an explicit hide retracts the lines.
  void _syncLineReveal({bool newDocument = false, bool reenabled = false}) {
    final available = _enabled &&
        !reduceMotion &&
        _active >= 0 &&
        _style?.preset.hasCamera == true &&
        controller.progressSource != null;
    if (newDocument || !available) {
      if (!_lineReveal.isDismissed) _lineReveal.reset();
      _hasPlayed = false;
      if (!available) return;
    }
    if (controller.isAdvancing) _hasPlayed = true;
    if (!preset.camera.showLines) {
      if (!_lineReveal.isDismissed &&
          _lineReveal.status != AnimationStatus.reverse) {
        _lineReveal.reverse();
      }
    } else if (!controller.isAdvancing) {
      if (_lineReveal.isAnimating) _lineReveal.stop();
      // An explicit toggle can restore a paused scene but must not draw
      // strokes before the first play, even after a seek.
      if (reenabled && _hasPlayed) _lineReveal.value = 1;
    } else if (!_lineReveal.isCompleted &&
        (!_lineReveal.isAnimating ||
            _lineReveal.status == AnimationStatus.reverse)) {
      _lineReveal.forward();
    }
  }

  bool get hasLineLayer =>
      preset.hasCamera && (preset.camera.showLines || !_lineReveal.isDismissed);

  void paintCameraLines(Canvas canvas, Size bounds) {
    final frame = _cameraFrame;
    final camera = preset.camera;
    if (frame == null || camera.lineOpacity == 0 || bounds.isEmpty) return;
    // setPosition has no play/pause events. Sample its entrance directly
    // from the shot so identical positions always produce identical strokes.
    final reveal = controller.progressSource == null
        ? (camera.showLines && controller.position > Duration.zero
            ? frame.entrance
            : 0.0)
        : _lineReveal.value;
    if (reveal == 0) return;
    final text = _style!.activeTextStyle;
    frame.paintLines(
        canvas,
        bounds,
        camera,
        text.color ?? text.foreground?.color ?? const Color(0xFFFFFFFF),
        reveal);
  }

  // Keep the ordinary single-line layout. Only a turn needs a second
  // paragraph, even when seeking directly into the middle of that turn.
  void _sampleCamera() {
    if (!preset.hasCamera ||
        !_enabled ||
        reduceMotion ||
        _active < 0 ||
        size.isEmpty ||
        layout == null) {
      return;
    }
    final document = controller.document!;
    _shot ??= LyricCameraShot(document, _active, _gaps, preset.countdown);
    final frame = _shot!.sample(controller.effectivePosition);
    _cameraFrame = frame;
    _frameStates.clear();
    final peer = frame.first == _active ? frame.second : frame.first;
    if (peer == _cameraPeer?.firstIndex) return;
    _cameraPeer?.dispose();
    _cameraPeer = peer == null
        ? null
        : LyricLayout.compute(document, _style!, size, onlyIndex: peer);
  }

  static void _checkRange(double value, String name, double min, double max) {
    if (!value.isFinite || value < min || value > max) {
      throw ArgumentError.value(value, 'edgeTransform.$name',
          'Expected a finite value in [$min, $max].');
    }
  }

  void configure(ResolvedPreset style,
      {bool enabled = true, bool disableAnimations = false}) {
    final old = _style;
    _style = style;
    if (old != null &&
        (style.devicePixelRatio != old.devicePixelRatio ||
            style.needsTextLayout(old) ||
            !style.sameTextPaint(old))) {
      _checkedNext = null;
      wordRasterCache.clear();
    }
    _frameStates.clear();
    final value = style.preset;
    // A scrolling layout cannot retarget a second, independently measured
    // paragraph if switching modes also enables a countdown.
    if (old?.preset.hasCamera == true && !value.hasCamera) _clearCamera();
    if ([
      value.selectionSnapDelay,
      value.lineTransition.enterDuration,
      value.lineTransition.exitDuration,
      value.lineMotion.delay,
      value.lineMotion.maxDelay,
      value.lineMotion.waveDuration,
      value.wordEffects.liftDuration,
      value.wordEffects.floatPeriod,
      value.wordEffects.floatStagger,
      value.countdown.breathDuration,
      if (value.resumeDelay != null) value.resumeDelay!
    ].any((d) => d.isNegative)) {
      throw ArgumentError('Lyric delays and durations must be non-negative.');
    }
    if (value.countdown.dotDuration <= Duration.zero) {
      throw ArgumentError('Countdown dotDuration must be positive.');
    }
    final edge = value.edgeTransform;
    _checkRange(edge.rotateX, 'rotateX', -75, 75);
    _checkRange(edge.rotateY, 'rotateY', -60, 60);
    _checkRange(edge.rotateZ, 'rotateZ', -30, 30);
    _checkRange(edge.offsetX, 'offsetX', -double.maxFinite, double.maxFinite);
    _checkRange(edge.scale, 'scale', .5, 1);
    final camera = value.camera;
    if (!camera.lineWidthFactor.isFinite || camera.lineWidthFactor <= 0) {
      throw ArgumentError(
          'camera.lineWidthFactor must be finite and positive.');
    }
    if (!camera.lineOpacity.isFinite ||
        camera.lineOpacity < 0 ||
        camera.lineOpacity > 1) {
      throw ArgumentError('camera.lineOpacity must be between 0 and 1.');
    }
    final gap = _countdownAtPosition();
    if (!identical(gap, _countdownGap)) {
      _countdownGap = gap;
      needsLayout = true;
      _pendingFollow = following;
    }
    final nextActive = hasCountdown ? -1 : controller.activeLineIndex ?? -1;
    if (_active != nextActive) {
      if (old == null) {
        _active = nextActive;
      } else {
        _retarget(active: nextActive);
      }
      needsLayout = true;
      _replaceLayout = _replaceLayout || activeOnly;
      _pendingFollow = following;
    }
    if (old == null) _focusFrom = _focusTo = _playbackFocus;
    final inactive = value.lineTransition.state(false);
    if (!inactive.offset.dx.isFinite ||
        !inactive.offset.dy.isFinite ||
        !inactive.scale.isFinite ||
        inactive.scale <= 0 ||
        !inactive.blurSigma.isFinite) {
      throw ArgumentError(
          'Composed line effects must have finite bounds and positive scale.');
    }
    final jump = value.jumpScrollThreshold;
    if (jump != null && (!jump.isFinite || jump < 0)) {
      throw ArgumentError(
          'jumpScrollThreshold must be finite and non-negative.');
    }
    final motionChanged =
        reduceMotion != disableAnimations || _enabled != enabled;
    reduceMotion = disableAnimations;
    _enabled = enabled;
    connection.enabled = enabled;
    _syncLineReveal(
        reenabled:
            old?.preset.camera.showLines == false && value.camera.showLines);
    if (motionChanged ||
        old?.preset.edgeTransform != value.edgeTransform ||
        old?.preset.displayMode != value.displayMode) {
      _updateProjection();
    }
    if (motionChanged) {
      if (value.hasCamera) needsLayout = true;
      if (!enabled || reduceMotion) {
        _finishAnimations();
        if (following) _pendingFollow = needsLayout = true;
      }
      if (!enabled) {
        _cancelTimers();
      } else if (!following) {
        _scheduleIdle();
      }
    }
    if (old != null &&
        style.preset == old.preset &&
        (!style.needsTextLayout(old) &&
            style.sameTextPaint(old) &&
            style.padding == old.padding)) {
      _syncFloatTicker();
      return;
    }
    _replaceLayout = _replaceLayout ||
        old == null ||
        style.needsTextLayout(old) ||
        style.preset.displayMode != old.preset.displayMode;
    needsLayout = true;
    _cancelTimers();
    _finishAnimations();
    if (!value.interactive || activeOnly) {
      _setFollowing(true);
      _select(null);
    } else if (!following) {
      _scheduleIdle();
    }
    _pendingFollow = following;
    _syncFloatTicker();
    _repaint();
    _present();
  }

  void _frame() {
    _frameStates.clear();
    final complete = _transition.value == 1;
    if (complete) {
      _stateFrom.clear();
      _exitPositions.clear();
    }
    if (_outgoing.isNotEmpty) {
      // Restarting the entrance must not restart older exits. Use the frame
      // clock, not song time, so seeks in either direction age them equally.
      final SchedulerBinding? binding = SchedulerBinding.instance;
      // Like Ticker.start, defer a post-frame seek to the next frame.
      final phase = binding!.schedulerPhase;
      final now = phase == SchedulerPhase.idle ||
              phase == SchedulerPhase.postFrameCallbacks
          ? null
          : binding.currentFrameTimeStamp;
      _outgoing.removeWhere((index, line) {
        if (!complete) {
          if (now == null || index == _active) return false;
          line.startedAt ??= now;
          line.elapsed = now - line.startedAt!;
          if (line.elapsed < preset.lineTransition.exitDuration) return false;
        }
        line.layout.dispose();
        _stateFrom.remove(index);
        _exitPositions.remove(index);
        return true;
      });
      if (_outgoing.isEmpty) _present();
    }
    _syncFloatTicker();
    _repaint();
    // Selection builders consume the same animated geometry as hit testing.
    if (!following) _present();
  }

  bool get characterFloatEnabled =>
      !reduceMotion &&
      _enabled &&
      preset.wordEffects.floatAmplitude > 0 &&
      preset.wordEffects.floatPeriod > Duration.zero &&
      (preset.wordEffects.floatMode == LyricFloatMode.all ||
          preset.highlight.enabled);

  // Use already scheduled float frames only. Wait for the scroll and crossfade
  // to settle so a scrub doesn't build an atlas for every skipped line.
  void _prepareNextLine() {
    final next = _active + 1;
    final current = layout;
    if (_checkedNext == next ||
        _active < 0 ||
        needsLayout ||
        !following ||
        _transition.isAnimating ||
        _travel.isAnimating ||
        current == null) {
      return;
    }
    _checkedNext = next;
    if (!current.fixed ||
        !current.contains(next) ||
        !preset.highlight.enabled ||
        preset.highlight.gradient != null ||
        !wordRasterCache.supported) {
      return;
    }
    final source = current.metric(next).line;
    // Keep short lines and unbounded input lazy. UTF-16 length is a cheap
    // work estimate, not a grapheme boundary.
    const limit = 256;
    if (source.text.length < 24 ||
        source.text.length > limit ||
        (source.translation?.length ?? 0) > limit ||
        (source.words?.length ?? 0) > limit ||
        (current.contains(next + 1) &&
            current.metric(next + 1).line.start == source.start)) {
      return;
    }
    final line = current.wordLine(next, true);
    // Put shaping and atlas recording on separate frames. A change of target
    // or layout between them automatically picks up the new line.
    if (!line.charactersReady) {
      line.characters;
      _checkedNext = null;
      return;
    }
    wordRasterCache.get(line, devicePixelRatio,
        transition: preset.lineTransition);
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
    final running = !_disposed &&
        _style != null &&
        _offset != null &&
        characterFloatEnabled &&
        !isEmpty &&
        visibleIndices.any(_hasFloatingCharacters);
    if (running && !_floatTicker.isActive) {
      _floatBaseElapsed = _floatElapsed;
      _floatTicker.start();
    } else if (!running && _floatTicker.isActive) {
      _floatTicker.stop();
    }
  }

  double characterFloatLift(int line, int character,
      {LyricWordLine? wordLine}) {
    if (!characterFloatEnabled || activity(line) <= 0) return 0;
    var amount = 1.0;
    if (preset.wordEffects.floatMode == LyricFloatMode.highlighted) {
      final words = wordLine ?? layoutFor(line)?.wordLine(line, true);
      if (words == null || character >= words.characters.length) return 0;
      amount = words.segments.isEmpty
          ? 1
          : words.characters[character].highlightProgress(
              positionFor(line), preset.highlight.tailFadeWidth);
      if (amount == 0) return 0;
    }
    return preset.wordEffects.floatAmplitude *
        activity(line) *
        amount *
        lyricCharacterFloat(_floatElapsed, preset.wordEffects.floatPeriod,
            preset.wordEffects.floatStagger, character, line);
  }

  double wordPopLift(int line, LyricWordSegment segment) => reduceMotion
      ? 0
      : preset.wordEffects.lift *
          activity(line) *
          lyricWordPop(positionFor(line), segment.start,
              preset.wordEffects.liftDuration);

  double get transitionValue =>
      preset.lineTransition.enterCurve.transform(_transition.value);
  double activity(int index) => visualState(index).activity;
  double get focus =>
      _focusFrom +
      (_focusTo - _focusFrom) *
          preset.lineTransition.enterCurve.transform(_focusAnimation.value);

  LyricLineVisualState visualState(int index) =>
      _frameStates.putIfAbsent(index, () {
        final state = _resolveVisualState(index);
        if (!hasCountdown) return state;
        // Dots take focus immediately; preserve offsets for continuous reflow.
        final inactive = preset.lineTransition.state(false);
        return LyricLineVisualState(
          offset: state.offset,
          scale: inactive.scale,
          opacity: inactive.opacity,
          blurSigma: inactive.blurSigma,
          activity: 0,
        );
      });

  LyricLineVisualState _resolveVisualState(int index) {
    // The camera moves both paragraphs through the viewport. Their glyphs
    // stay opaque until the viewport itself clips them.
    if (_cameraFrame != null) return const LyricLineVisualState(activity: 1);
    final transition = preset.lineTransition;
    final entering = index == _active;
    final exit = entering ? null : _outgoing[index];
    final target = transition.state(entering);
    final from = exit?.from ?? _stateFrom[index];
    if (from == null || from == target || _transition.value == 1) {
      return target;
    }
    final duration =
        entering ? transition.enterDuration : transition.exitDuration;
    final elapsed = exit?.elapsed.inMicroseconds ??
        _transition.value * (_transition.duration?.inMicroseconds ?? 0);
    final raw = duration == Duration.zero
        ? 1.0
        : (elapsed / duration.inMicroseconds).clamp(0.0, 1.0).toDouble();
    final progress = (entering ? transition.enterCurve : transition.exitCurve)
        .transform(raw);
    // Resolve exact endpoints ourselves, so custom output cannot break retargeting.
    if (raw == 0) return from;
    if (raw == 1) return target;
    // Other rows may need to settle a layout offset, but only rows whose
    // playback activity changes should run a custom entrance/exit path.
    final resolver =
        from.activity == target.activity ? null : transition.resolver;
    var result = resolver?.call(LyricLineTransitionContext(
            progress: progress,
            from: from,
            to: target,
            index: index,
            activeIndex: exit?.destination ?? _active,
            previousActiveIndex: exit == null ? _previousActive : index,
            entering: entering,
            lineRect: baseRect(index),
            viewportSize: size)) ??
        LyricLineVisualState.lerp(from, target, progress);
    if (!result.offset.dx.isFinite ||
        !result.offset.dy.isFinite ||
        !result.scale.isFinite ||
        result.scale <= 0 ||
        !result.opacity.isFinite ||
        !result.blurSigma.isFinite ||
        !result.activity.isFinite) {
      throw ArgumentError(
          'A lyric transition must return a finite visual state with positive scale.');
    }
    final bound = math.max(transition.displacementBound, from.offset.distance);
    final distance = result.offset.distance;
    result = LyricLineVisualState(
        offset: distance > bound && distance > 0
            ? result.offset * (bound / distance)
            : result.offset,
        scale: result.scale
            .clamp(.0001, math.max(transition.scaleBound, from.scale))
            .toDouble(),
        opacity: result.opacity.clamp(0.0, 1.0).toDouble(),
        blurSigma: result.blurSigma
            .clamp(0.0, math.max(transition.blurBound, from.blurSigma))
            .toDouble(),
        activity: result.activity.clamp(0.0, 1.0).toDouble());
    return result;
  }

  void _retarget({int? active}) {
    final indices = <int>{
      if (!activeOnly) ...visibleIndices,
      if (!activeOnly && _countdownGap != null) _countdownGap!.nextIndex,
      _active,
      if (active != null) active
    };
    final values = <int, LyricLineVisualState>{
      for (final i in indices)
        if (i >= 0 && layoutFor(i) != null) i: visualState(i)
    };
    final oldActive = _active;
    if (active != null) {
      _previousActive = _active;
      _active = active;
      if (!activeOnly && layout != null) {
        for (final i in values.keys.toList()) {
          final state = values[i]!;
          final current = layout!;
          var scale = state.scale;
          // Effect-based transitions carry their own scale. Measuring active
          // paragraphs here would eagerly shape every nearby inactive row.
          if (preset.lineTransition.legacyScale) {
            final oldHeight = current.metric(i).height;
            final activeHeight = current.metric(i).activeHeight;
            final before = i == oldActive ? activeHeight : oldHeight;
            final after = i == _active ? activeHeight : oldHeight;
            if (after > 0) scale *= before / after;
          }
          final dy =
              current.lineTop(i, oldActive) - current.lineTop(i, _active);
          values[i] = LyricLineVisualState(
              offset: state.offset + Offset(0, dy),
              scale: scale,
              opacity: state.opacity,
              blurSigma: state.blurSigma,
              activity: state.activity);
        }
      }
      // A newly allocated active-only entry begins at its inactive endpoint.
      if (_active >= 0 && !values.containsKey(_active)) {
        values[_active] = preset.lineTransition.state(false);
      }
    }
    _stateFrom
      ..clear()
      ..addAll(values);
    _frameStates.clear();
    _exitPositions.removeWhere((index, _) =>
        !values.containsKey(index) && !_outgoing.containsKey(index));
    final duration = _transitionDuration;
    if (preset.hasCamera ||
        reduceMotion ||
        !_enabled ||
        !preset.lineTransition.enabled ||
        duration == Duration.zero) {
      _transition.value = 1;
      _frame();
    } else {
      _transition.duration = duration;
      _transition.forward(from: 0);
    }
    _retargetFocus();
  }

  Duration get _transitionDuration => _active >= 0 &&
          preset.lineTransition.enterDuration >
              preset.lineTransition.exitDuration
      ? preset.lineTransition.enterDuration
      : preset.lineTransition.exitDuration;

  double get _playbackFocus => _countdownGap != null
      ? _countdownGap!.nextIndex - .5
      : math.max(0, _active).toDouble();

  void _retargetFocus() {
    final target = following
        ? _playbackFocus
        : selectedIndex?.toDouble() ?? _playbackFocus;
    if (_focusTo == target) return;
    _focusFrom = focus;
    _focusTo = target;
    // Browsing moves the blur focus without restarting playback transitions.
    final duration = _transitionDuration;
    if (preset.hasCamera ||
        reduceMotion ||
        !_enabled ||
        !preset.lineTransition.enabled ||
        duration == Duration.zero ||
        (preset.distanceBlur.maxSigma == 0 &&
            preset.lineTransition.blurBound == 0)) {
      _focusAnimation.value = 1;
    } else {
      _focusAnimation.duration = duration;
      _focusAnimation.forward(from: 0);
    }
  }

  void _finishAnimations() {
    _stopTravel();
    _transition.value = 1;
    _focusAnimation.value = 1;
    _wave.value = 1;
    _settle.value = 1;
    _stateFrom.clear();
    _frameStates.clear();
    _exitPositions.clear();
    _residual.clear();
  }

  void _stopTravel() {
    _travel.stop();
    _programmatic = false;
    final done = _travelDone;
    _travelDone = null;
    if (done != null && !done.isCompleted) done.complete();
  }

  double get _paintScaleBound => _stateFrom.values.fold<double>(
      preset.lineTransition.scaleBound,
      (extent, state) => math.max(extent, state.scale));

  double get paintMargin =>
      3 * preset.lineMotion.maxLag +
      3 * preset.lineMotion.waveAmplitude +
      preset.wordEffects.extent * _paintScaleBound +
      3 * preset.distanceBlur.maxSigma * _paintScaleBound +
      preset.lineTransition.displacementBound +
      3 * preset.lineTransition.blurBound * _paintScaleBound +
      (_paintScaleBound > 1
          ? math.max(size.height, layout?.maxNormalHeight ?? 0) *
              (_paintScaleBound - 1)
          : 0) +
      _stateFrom.values.fold<double>(
          0, (extent, state) => math.max(extent, state.offset.distance)) +
      4;

  Iterable<int> get visibleIndices sync* {
    if (activeOnly) {
      if (hasCountdown) return;
      final camera = _cameraFrame;
      if (camera != null) {
        if (camera.second != null) yield camera.second!;
        yield camera.first;
        return;
      }
      yield* _outgoing.keys;
      if (layout?.contains(_active) == true) yield _active;
      return;
    }
    final current = layout;
    if (current == null || current.metrics.isEmpty) return;
    final margin = paintMargin;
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

  double _delay(int index, int origin) => math
      .min((index - origin).abs() * preset.lineMotion.delay.inMicroseconds,
          preset.lineMotion.maxDelay.inMicroseconds)
      .toDouble();

  double _travelPosition(double delay) {
    final duration = _travelSpec.duration.inMicroseconds;
    if (duration <= 0) return _travelTo;
    final elapsed = _travel.value * (_travel.duration?.inMicroseconds ?? 0);
    final t = ((elapsed - delay) / duration).clamp(0.0, 1.0);
    return _travelFrom +
        (_travelTo - _travelFrom) * _travelSpec.curve.transform(t);
  }

  double displacement(int index) {
    var result = 0.0;
    if (_travelDone != null) {
      result += (scrollY - _travelPosition(_delay(index, _travelOrigin)))
          .clamp(-preset.lineMotion.maxLag, preset.lineMotion.maxLag);
    }
    result += (_residual[index] ?? 0) *
        (1 - Curves.easeOutCubic.transform(_settle.value));
    if (_wave.value < 1 && preset.lineMotion.waveDuration > Duration.zero) {
      final elapsed = _wave.value * (_wave.duration?.inMicroseconds ?? 0);
      final t = ((elapsed - _delay(index, _waveOrigin)) /
              preset.lineMotion.waveDuration.inMicroseconds)
          .clamp(0.0, 1.0);
      result += math.sin(t * math.pi * 2) *
          math.pow(1 - t, 2) *
          preset.lineMotion.waveAmplitude /
          (1 + (index - _waveOrigin).abs() * .12);
    }
    // Retargeted residuals must stay inside the finite culling margin even
    // when callers repeatedly seek with unusually long settling durations.
    final limit =
        2 * (preset.lineMotion.maxLag + preset.lineMotion.waveAmplitude);
    return result.clamp(-limit, limit);
  }

  void _captureMotion() {
    final positions = <int, double>{
      for (final i in {
        ...visibleIndices,
        if (!activeOnly && _countdownGap != null) _countdownGap!.nextIndex,
      })
        if (displacement(i).abs() > .0001) i: displacement(i)
    };
    _stopTravel();
    _wave.value = 1;
    _residual
      ..clear()
      ..addAll(positions);
    if (positions.isNotEmpty &&
        !reduceMotion &&
        _enabled &&
        preset.lineTransition.enterDuration > Duration.zero) {
      _settle.duration = preset.lineTransition.enterDuration;
      _settle.forward(from: 0);
    } else {
      _settle.value = 1;
    }
  }

  void _startWave(int index) {
    if (reduceMotion ||
        !_enabled ||
        preset.lineMotion.waveDuration == Duration.zero ||
        preset.lineMotion.waveAmplitude == 0) {
      return;
    }
    _waveOrigin = index;
    _wave.duration =
        preset.lineMotion.waveDuration + preset.lineMotion.maxDelay;
    _wave.forward(from: 0);
  }

  void _travelTick() {
    if (_disposed || _travelDone == null || !scrollController.hasClients) {
      return;
    }
    final position = scrollController.position;
    _frameStates.clear();
    final target = _travelPosition(0)
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    // jumpTo cancels native ballistic motion. The programmatic flag prevents
    // the resulting scroll notifications from being interpreted as browsing.
    _programmatic = true;
    if (position.pixels != target) position.jumpTo(target);
    _frame();
  }

  void attachOffset(ViewportOffset offset) {
    if (identical(offset, _offset)) return;
    _offset?.removeListener(_scrolled);
    _offset = offset..addListener(_scrolled);
    needsLayout = true;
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
    wordRasterCache.clear();
    _replaceLayout = true;
    needsLayout = true;
    _pendingFollow = following;
    _repaint();
  }

  void layoutViewport(Size viewportSize) {
    if (!needsLayout && size == viewportSize) return;
    final style = _style!;
    final document = controller.document;
    // At a timestamp the two visible paragraphs trade roles. Keep both
    // layouts (including their word metrics) until the camera ends the turn.
    if (!_replaceLayout &&
        viewportSize == size &&
        _cameraPeer?.firstIndex == _active &&
        identical(_cameraPeer!.style, style)) {
      final incoming = _cameraPeer;
      _cameraPeer = layout;
      layout = incoming;
      _shot = null;
    } else {
      _clearCamera();
    }
    final old = layout;
    final changedSize = size != viewportSize;
    // A vertical resize changes the scroll range, not the wrapped glyphs.
    final changedWidth = size.width != viewportSize.width;
    if (needsLayout || changedWidth) _checkedNext = null;
    if (changedWidth) wordRasterCache.clear();
    if (changedSize) _finishAnimations();
    final firstLayout = old == null;
    final rebuild = _replaceLayout ||
        old == null ||
        (activeOnly && !old.contains(_active)) ||
        old.contentWidth !=
            math.max(0, viewportSize.width - style.padding.horizontal);
    final reflowTops =
        !activeOnly && !rebuild && !changedSize && _transition.value < 1
            ? <int, double>{
                for (final index in _stateFrom.keys)
                  if (old!.contains(index)) index: old.lineTop(index, _active),
              }
            : const <int, double>{};
    size = viewportSize;
    if (changedSize) _updateProjection();
    if (document == null ||
        document.lines.isEmpty ||
        (activeOnly && _active < 0)) {
      old?.dispose();
      layout = null;
    } else if (rebuild) {
      old?.dispose();
      layout = _outgoing.remove(_active)?.layout ??
          LyricLayout.compute(document, style, size,
              onlyIndex: preset.displayMode == LyricDisplayMode.activeLine
                  ? _active
                  : null);
    } else {
      layout = old!.restyle(style, size);
    }
    if (layout != null) {
      final rows = activeOnly || _countdownGap == null
          ? const <int>[]
          : [_countdownGap!.nextIndex];
      layout!.countdownIndices = rows;
      layout!.countdownExtent =
          rows.isEmpty ? 0 : preset.countdown.height + preset.countdown.spacing;
      // Insert/remove only the visible countdown's space. Let captured lyric
      // rows settle from their previous positions through the normal reflow.
      _stateFrom.updateAll((index, state) => LyricLineVisualState(
          offset: state.offset +
              Offset(
                  0,
                  reflowTops.containsKey(index)
                      ? reflowTops[index]! - layout!.lineTop(index, _active)
                      : 0),
          scale: state.scale,
          opacity: state.opacity,
          blurSigma: state.blurSigma,
          activity: state.activity));
    }
    _replaceLayout = false;
    _awaitingDocumentLayout = false;
    needsLayout = false;
    _sampleCamera();
    final offset = _offset!;
    offset.applyViewportDimension(size.height);
    var min = 0.0;
    var max = 0.0;
    final current = layout;
    if (current != null && current.metrics.isNotEmpty) {
      final first = current.firstIndex;
      final last = first + current.metrics.length - 1;
      min = math.min(
          -style.padding.top,
          math.min(current.lineOffsetY(first, _active, preset.activeAnchor),
              current.lineOffsetY(first, _active, preset.selectionAnchor)));
      max = math.max(
          current.contentHeight(_active) - size.height + style.padding.bottom,
          math.max(current.lineOffsetY(last, _active, preset.activeAnchor),
              current.lineOffsetY(last, _active, preset.selectionAnchor)));
      max = math.max(min, max);
      if (current.countdownIndices.isNotEmpty) {
        min = math.min(
            min, _countdownOffset(current, current.countdownIndices.first));
      }
    }
    // Dimensions can change on a line switch. Correct only out-of-range pixels;
    // a regular following transition retains its old position for animation.
    var pixels = scrollY.clamp(min, max).toDouble();
    if (following &&
        (firstLayout || changedSize || !_animateFollow) &&
        (_pendingFollow || changedSize || firstLayout)) {
      pixels = current != null ? _followOffset(current, min) : min;
    }
    if (pixels != scrollY) {
      final correction = pixels - scrollY;
      if (hasCountdown &&
          following &&
          _animateFollow &&
          _transition.value < 1) {
        // A shorter active credit can shrink the native scroll range before
        // reflow finishes. Preserve every captured row's screen position when
        // Scrollable clamps the offset, then let its normal transition settle.
        _stateFrom.updateAll((index, state) => LyricLineVisualState(
            offset: state.offset + Offset(0, correction),
            scale: state.scale,
            opacity: state.opacity,
            blurSigma: state.blurSigma,
            activity: state.activity));
      }
      offset.correctBy(correction);
      // correctBy adds a delta. Even a rounding error past the new boundary
      // can start a native scroll that the view interprets as browsing.
      if (offset.pixels < min || offset.pixels > max) {
        offset.correctBy(pixels - offset.pixels);
      }
    }
    offset.applyContentDimensions(min, max);
    _updateSelection();
    final animateFollow = _pendingFollow &&
        following &&
        current != null &&
        _animateFollow &&
        !firstLayout &&
        !changedSize;
    _pendingFollow = false;
    if (animateFollow) {
      _afterFrame(() {
        if (following) _follow(true);
      });
    }
    _frameStates.clear();
    _syncFloatTicker();
    _present();
    final ready = _layoutReady;
    if (ready != null) {
      _afterFrame(() {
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
    if (countdownChanged) needsLayout = true;
    if (_timeOffset != controller.timeOffset) {
      _timeOffset = controller.timeOffset;
      _present();
    }
    if (documentChanged) {
      _clearCamera();
      wordRasterCache.clear();
      _documentRevision = connection.documentRevision;
      _cancelTimers();
      // The old paragraphs must not participate in hit testing or be captured
      // as outgoing rows if the player seeks before the next layout pass.
      layout?.dispose();
      layout = null;
      _awaitingDocumentLayout = true;
      needsLayout = true;
      _pendingFollow = true;
      _animateFollow = false;
      if (_style != null) _finishAnimations();
    }
    if (_awaitingDocumentLayout) {
      // Coalesce progress updates into the first frame of the new song.
      _active = next;
      if (documentChanged) {
        _select(null);
        _setFollowing(true);
        // Correcting the new layout's offset does not cancel a native fling
        // or drag. Stop it before it can move the new song off its anchor.
        if (scrollController.hasClients) {
          final position = scrollController.position;
          if (position.hasPixels && position.isScrollingNotifier.value) {
            position.jumpTo(position.pixels);
          }
        }
      }
      _focusFrom = _focusTo = _playbackFocus;
    } else if (countdownChanged && hasCountdown && activeOnly) {
      // Dots replace the entire single-line view. Finish all older exits
      // through _frame and let layout release the current row without a fade.
      _active = -1;
      _transition.value = 1;
      _retargetFocus();
    } else if (activeChanged) {
      _checkedNext = null;
      // Keep the outgoing word fill/lift at its last rendered time during a
      // seek; filling the old line completely would create a white flash.
      if (_active >= 0 && !_outgoing.containsKey(_active)) {
        _exitPositions[_active] = previousPosition;
      }
      if (activeOnly &&
          !preset.hasCamera &&
          layout?.contains(_active) == true &&
          retainsOutgoing &&
          preset.lineTransition.enabled &&
          preset.lineTransition.exitDuration > Duration.zero &&
          !reduceMotion &&
          _enabled) {
        // Move ownership until the exit ends or layout reclaims this row.
        _outgoing[_active] = _OutgoingLine(layout!, visualState(_active), next);
        layout = null;
      }
      _retarget(active: next);
      if (activeOnly || preset.layoutMode == LyricLayoutMode.dualStyle) {
        needsLayout = true;
        _pendingFollow = following;
        _animateFollow = !activeOnly;
      }
      if (following && !needsLayout) _follow(true);
    }
    if (countdownChanged && !_awaitingDocumentLayout) {
      if (!activeChanged && !activeOnly) _retarget();
      _pendingFollow = following;
      _animateFollow = !activeOnly;
    }
    _syncLineReveal(newDocument: documentChanged);
    if (documentChanged || activeChanged || countdownChanged) {
      _present();
    } else if (!needsLayout &&
        !hasCountdown &&
        _cameraFrame == null &&
        !preset.wordEffects.enabled &&
        controller.activeLine?.words?.isNotEmpty != true) {
      // Position alone cannot change a plain line. Scroll and transition
      // animations still schedule their own frames.
      return;
    }
    if (!needsLayout) _sampleCamera();
    _syncFloatTicker();
    _repaint();
  }

  double get highlightWidth => highlightWidthFor(_active, true);

  double highlightWidthFor(int index, bool active) {
    final current = layoutFor(index);
    if (current == null ||
        !preset.highlight.enabled ||
        current.fixed ||
        preset.wordEffects.enabled) {
      return 0;
    }
    final words = current.metric(index).words ?? [];
    var width = 0.0;
    final time = positionFor(index);
    for (var i = 0; i < words.length; i++) {
      final word = words[i];
      if (time < word.word.start) continue;
      // Match the word-effects renderer without changing the source timings.
      final end = word.word.end ??
          (i + 1 < words.length
              ? words[i + 1].word.start
              : current.inferredEnd(index)) ??
          word.word.start;
      width += active ? word.highlightGapWidth : word.gapWidth;
      var segment = active ? word.highlightWidth : word.width;
      if (i == words.length - 1 && end > word.word.start) {
        segment += preset.highlight.tailFadeWidth;
      }
      final duration = (end - word.word.start).inMicroseconds;
      width += segment *
          (duration <= 0
              ? 1
              : ((time - word.word.start).inMicroseconds / duration)
                  .clamp(0.0, 1.0));
    }
    return width;
  }

  LyricPainter? get painter => layout == null && _outgoing.isEmpty
      ? null
      : LyricPainter(
          layout: layout ?? _outgoing.values.first.layout,
          playIndex: _active,
          scrollY: scrollY,
          activeHighlightWidth: highlightWidth,
          isSelecting: !following,
          selectedIndex: selectedIndex,
          session: this);

  void _scrolled() {
    if (_disposed) return;
    _frameStates.clear();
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
    if (_style != null) _retargetFocus();
    final details = index == null ? null : lineDetails(index);
    _emit(() => onSelectionChanged?.call(details));
    _present();
  }

  void _setFollowing(bool value) {
    if (following == value) return;
    following = value;
    if (_style != null) _retargetFocus();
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
    _captureMotion();
    _pendingFollow = false;
    _cancelTimers();
    _setFollowing(false);
    _updateSelection();
    _repaint();
  }

  bool scrollNotification(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification is ScrollStartNotification) {
      if (notification.dragDetails != null || !_programmatic) beginBrowsing();
      dragging = notification.dragDetails != null;
      scrolling = true;
    } else if (notification is ScrollUpdateNotification) {
      if (notification.dragDetails != null) dragging = true;
    } else if (notification is ScrollEndNotification) {
      dragging = false;
      scrolling = false;
      if (!_programmatic && !following) _scheduleIdle();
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
    _captureMotion();
    final position = scrollController.position;
    target = target
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    final distance = (target - position.pixels).abs();
    final animation = preset.scrollAnimation.resolve(distance);
    if (animation.duration.isNegative) {
      throw ArgumentError('Scroll duration must be non-negative.');
    }
    _travelOrigin = origin ?? math.max(0, _active);
    // Traversing more than a viewport compresses distant rows into the same
    // short stagger. Jump instead, discarding the interrupted motion's lag.
    if (!animate ||
        reduceMotion ||
        !_enabled ||
        (preset.jumpScrollThreshold != null &&
            distance > size.height * preset.jumpScrollThreshold!) ||
        animation.duration == Duration.zero) {
      _residual.clear();
      _settle.value = 1;
      _programmatic = true;
      position.jumpTo(target);
      _programmatic = false;
      _frame();
      return;
    }
    _startWave(_travelOrigin);
    _travelFrom = position.pixels;
    _travelTo = target;
    _travelSpec = animation;
    _travel.duration = animation.duration + preset.lineMotion.maxDelay;
    final done = Completer<void>();
    _travelDone = done;
    _programmatic = true;
    // Completion is shared with cancellation through _travelDone.
    // ignore: unawaited_futures
    _travel.forward(from: 0);
    await done.future;
  }

  Future<void> _follow(bool animate, {int? origin}) async {
    final current = layout;
    if (current == null || !scrollController.hasClients) return;
    final target =
        _followOffset(current, scrollController.position.minScrollExtent);
    await _moveTo(target, animate, origin: origin ?? _countdownGap?.nextIndex);
  }

  double _countdownOffset(LyricLayout current, int nextIndex) =>
      current.countdownTop(nextIndex, _active) +
      preset.lineTransition.state(false).offset.dy +
      preset.countdown.height / 2 -
      preset.activeAnchor.resolve(size.height);

  // Before the first line, a short intro has no active row or countdown.
  double _followOffset(LyricLayout current, double minScrollExtent) =>
      _countdownGap != null && !activeOnly
          ? _countdownOffset(current, _countdownGap!.nextIndex)
          : current.contains(_active)
              ? current.lineOffsetY(_active, _active, preset.activeAnchor)
              : minScrollExtent;

  Future<void> resumeFollow(bool animate, {int? origin}) async {
    if (_disposed) return;
    _cancelTimers();
    _setFollowing(true);
    _select(null);
    dragging = false;
    if (needsLayout) {
      _pendingFollow = true;
      _animateFollow = false;
      await _waitForLayout();
    } else {
      await _follow(animate, origin: origin);
    }
    _repaint();
  }

  Future<void> scrollToLine(int index, bool animate) async {
    if (_disposed) return;
    final revision = _documentRevision;
    if (_style == null || needsLayout) await _waitForLayout();
    if (_disposed || revision != _documentRevision || activeOnly) {
      return;
    }
    beginBrowsing(programmatic: true);
    final current = layout;
    if (current == null || index < 0 || index >= current.metrics.length) return;
    await _moveTo(
        current.lineOffsetY(index, _active, preset.selectionAnchor), animate,
        origin: index);
    if (!_disposed &&
        !following &&
        !dragging &&
        revision == _documentRevision) {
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

  double scaleFor(int index) => visualState(index).scale;
  double contentX(double width) {
    final current = layout ?? _outgoing.values.first.layout;
    switch (preset.contentAlignment) {
      case LyricContentAlignment.center:
        return (current.contentWidth - width) / 2;
      case LyricContentAlignment.start:
        return _style!.direction == TextDirection.ltr
            ? 0
            : current.contentWidth - width;
      case LyricContentAlignment.end:
        return _style!.direction == TextDirection.ltr
            ? current.contentWidth - width
            : 0;
    }
  }

  double get pivotX => contentX(0);
  bool paintsActive(int index) =>
      !hasCountdown && (index == _active || activeOnly);
  double lineTop(int index) {
    final current = layoutFor(index)!;
    return activeOnly
        ? _activeAnchorY -
            current.anchorOffsetY(index, true, preset.activeAnchor.target)
        : current.lineTop(index, _active) - scrollY + displacement(index);
  }

  Rect baseRect(int index) {
    final current = layoutFor(index);
    if (current == null) return Rect.zero;
    return Rect.fromLTWH(
        _style!.padding.left,
        lineTop(index),
        current.contentWidth,
        current.getLineHeight(paintsActive(index), index));
  }

  Rect contentRect(int index) => _cameraFrame != null
      ? cameraTextBounds(index)
      : _projectRect(index, _transformRect(index, baseRect(index)));

  Rect lineRect(int index) => _projectRect(index, flatLineRect(index));

  Rect flatLineRect(int index) {
    final rect = baseRect(index);
    // During a turn the text can leave the viewport before the full-width
    // row. Use the same paragraph for projection, culling and hit testing.
    if (_cameraFrame != null) return _cameraParagraph(index, rect);
    return _transformRect(
        index,
        preset.layoutMode == LyricLayoutMode.dualStyle
            ? Rect.fromLTWH(0, rect.top, size.width, rect.height)
            : rect);
  }

  Rect _transformRect(int index, Rect rect) {
    final state = visualState(index);
    return Rect.fromLTWH(
        (_style!.padding.left + pivotX) * (1 - state.scale) +
            rect.left * state.scale +
            state.offset.dx,
        rect.top + state.offset.dy,
        rect.width * state.scale,
        rect.height * state.scale);
  }

  Rect _projectRect(int index, Rect rect) {
    final projection = lineProjection(index, rect);
    return projection == null
        ? rect
        : MatrixUtils.transformRect(projection, rect);
  }

  void _updateProjection() {
    _listProjection = _inverseListProjection = null;
    _hasLineTransform = false;
    final viewport = Offset.zero & size;
    _flatViewport = viewport;
    if (!preset.hasPerspective || reduceMotion || size.isEmpty) return;
    final edge = preset.edgeTransform;
    if (edge.rotateY != 0) {
      // A single camera and vertical axis for the entire scrolling surface.
      // Restrict the rotation to z = 0 so we can invert it for taps. The
      // focal length keeps the vanishing point outside the view up to 60°.
      final yaw = edge.rotateY * math.pi / 180;
      final focal = math.max(2 * size.width, size.height);
      final center = viewport.center;
      final projection = Matrix4.translationValues(center.dx, center.dy, 0)
        ..multiply(Matrix4.identity()
          ..setEntry(0, 0, math.cos(yaw))
          ..setEntry(3, 0, math.sin(yaw) / focal))
        ..multiply(Matrix4.translationValues(-center.dx, -center.dy, 0));
      _listProjection = projection;
      final inverse = Matrix4.inverted(projection);
      _inverseListProjection = inverse;
      // Rows beyond the flat viewport can be visible on the far side.
      _flatViewport = MatrixUtils.transformRect(inverse, viewport);
    }
    _hasLineTransform = edge.rotateX != 0 ||
        edge.rotateZ != 0 ||
        edge.offsetX != 0 ||
        edge.scale != 1;
    if (!_hasLineTransform) return;
    final reach = size.width * (edge.rotateX == 0 ? 1 : 2);
    final dy = reach * math.sin(edge.rotateZ.abs() * math.pi / 180);
    _flatViewport = _flatViewport.inflate(dy);
    final dx = edge.offsetX.abs();
    _flatViewport = Rect.fromLTRB(_flatViewport.left - dx, _flatViewport.top,
        _flatViewport.right + dx, _flatViewport.bottom);
  }

  /// Match the canvas order for selection and content bounds. Compose
  /// before bounding the corners to keep perspective geometry exact.
  Matrix4? lineProjection(int index, Rect rect) {
    final line = localLineProjection(index, rect);
    final list = _listProjection;
    if (line == null) return list;
    if (list == null) return line;
    return Matrix4.copy(list)..multiply(line);
  }

  /// The camera and scrolling row transforms are mutually exclusive.
  Matrix4? localLineProjection(int index, Rect rect) {
    final camera = _cameraFrame;
    if (camera != null && !rect.isEmpty) {
      return camera.projection(index, size,
          Offset(size.width / 2, _activeAnchorY), rect, _cameraInsets);
    }
    if (!_hasLineTransform || rect.isEmpty) return null;
    final anchor = following ? preset.activeAnchor : preset.selectionAnchor;
    final state = visualState(index);
    final targetY = rect.top +
        layout!.anchorOffsetY(index, paintsActive(index), anchor.target) *
            state.scale;
    final distance = targetY - anchor.resolve(size.height);
    if (distance.abs() < .001) return null;
    final edge = preset.edgeTransform;
    final t = (2 * distance / size.height).clamp(-1.0, 1.0);
    final radians = t * math.pi / 180;
    final scale = 1 + (edge.scale - 1) * t.abs();
    final x = _style!.padding.left + pivotX + state.offset.dx;
    final y = rect.center.dy;
    final plane = Matrix4.diagonal3Values(scale, scale, 1);
    if (edge.rotateX != 0) {
      // Keep W >= 1/2 and W >= cos(pitch) so pitch alone never expands
      // the original vertical hit area, even for tall wrapped entries.
      final pitch = edge.rotateX * radians;
      final cosine = math.cos(pitch);
      final slope = math.sin(pitch) / math.max(size.height, rect.height);
      final limit = 2 * (1 - cosine) / rect.height;
      plane
        ..setEntry(1, 1, scale * cosine)
        ..setEntry(3, 1, slope.clamp(-limit, limit));
    }
    return Matrix4.translationValues(x + edge.offsetX * t * t, y, 0)
      ..rotateZ(edge.rotateZ * radians)
      ..multiply(plane)
      ..multiply(Matrix4.translationValues(-x, -y, 0));
  }

  Rect _cameraParagraph(int index, Rect rect) {
    if (rect.isEmpty) return rect;
    final metric = layoutFor(index)!.metric(index);
    final width = math.max(
        metric.activeWidth,
        metric.line.translation?.isNotEmpty == true
            ? metric.activeTranslationTextPainter.width
            : 0.0);
    return Rect.fromLTWH(
        rect.left + contentX(width), rect.top, width, rect.height);
  }

  Rect cameraTextBounds(int index) =>
      _projectRect(index, _cameraParagraph(index, baseRect(index)));

  double blurFor(int index) {
    final blur = preset.distanceBlur;
    final distance = !following && !blur.whenBrowsing
        ? 0.0
        : math.min(blur.maxSigma, (index - focus).abs() * blur.sigmaPerLine);
    // Keep the browsed row readable without moving playback highlighting or
    // replaying its line transition as selection crosses each row.
    final own = visualState(index).blurSigma *
        (following ? 1 : (index - focus).abs().clamp(0.0, 1.0));
    return math.sqrt(distance * distance + own * own);
  }

  LyricSelectionDetails? get selectionDetails {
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
        revision == _documentRevision &&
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
    if (!preset.interactive || (layout == null && _outgoing.isEmpty)) return;
    if (_cameraFrame != null && !(Offset.zero & size).contains(position)) {
      return;
    }
    final inverse = _inverseListProjection;
    if (inverse != null) {
      position = MatrixUtils.transformPoint(inverse, position);
    }
    // Reverse painting order makes overlapping animated lines deterministic.
    for (final index in visibleIndices.toList().reversed) {
      if (visualState(index).opacity <= 0) continue;
      final rect = flatLineRect(index);
      if (_cameraFrame == null &&
          preset.edgeTransform.rotateZ == 0 &&
          (position.dy < rect.top || position.dy >= rect.bottom)) {
        continue;
      }
      final projection = localLineProjection(index, rect);
      final point = projection == null
          ? position
          : MatrixUtils.transformPoint(Matrix4.inverted(projection), position);
      if (rect.contains(point)) {
        _tap(index);
        return;
      }
    }
  }

  void _tap(int index) {
    final callback = onLineTap;
    if (callback == null) return;
    final revision = _documentRevision;
    _captureMotion();
    _startWave(index);
    callback(lineDetails(index));
    if (!_disposed &&
        revision == connection.documentRevision &&
        preset.resumeOnTap) {
      resumeFollow(true, origin: index);
    }
  }

  void _repaint() {
    if (!_disposed) notifyListeners();
  }

  void _afterFrame(VoidCallback callback) {
    final SchedulerBinding? binding = SchedulerBinding.instance;
    binding!.addPostFrameCallback((_) {
      if (!_disposed) callback();
    });
  }

  void _emit(VoidCallback callback) {
    final SchedulerBinding? binding = SchedulerBinding.instance;
    if (binding!.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      _afterFrame(callback);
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
    wordRasterCache.clear();
    _cancelTimers();
    final ready = _layoutReady;
    _layoutReady = null;
    if (ready != null && !ready.isCompleted) ready.complete();
    _offset?.removeListener(_scrolled);
    controller.removeListener(_playbackChanged);
    connection.dispose();
    _stopTravel();
    _transition.dispose();
    _focusAnimation.dispose();
    _travel.dispose();
    _wave.dispose();
    _settle.dispose();
    _lineReveal.dispose();
    _floatTicker.dispose();
    scrollController.dispose();
    for (final line in _outgoing.values) {
      line.layout.dispose();
    }
    _outgoing.clear();
    _clearCamera();
    layout?.dispose();
    layout = null;
    presentation.dispose();
    super.dispose();
  }
}

class _OutgoingLine {
  final LyricLayout layout;
  final LyricLineVisualState from;
  final int destination;
  Duration? startedAt;
  Duration elapsed = Duration.zero;

  _OutgoingLine(this.layout, this.from, this.destination);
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
