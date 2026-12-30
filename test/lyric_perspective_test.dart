import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show ClipOp;
import 'package:flutter/widgets.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_test/flutter_test.dart';
import 'test_support.dart';

// Capture the matrices sent to Canvas, independently of selection geometry.
class _ProjectionCanvas implements Canvas {
  final projections = <Matrix4>[];
  final dots = <Offset>[];
  final strips = <Rect>[];
  @override
  void clipRect(Rect rect,
      {ClipOp clipOp = ClipOp.intersect, bool doAntiAlias = true}) {
    if (!doAntiAlias) strips.add(rect);
  }

  @override
  void transform(Float64List matrix4) =>
      projections.add(Matrix4.fromFloat64List(matrix4));
  @override
  void drawCircle(Offset center, double radius, Paint paint) =>
      dots.add(MatrixUtils.transformPoint(projections.single, center));
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

List<Matrix4> _paint(WidgetTester tester) {
  final canvas = _ProjectionCanvas();
  final view = session(tester);
  view.painter!.paint(canvas, view.size);
  return canvas.projections;
}

void main() {
  const preset = LyricPreset(
    layout: LyricLayoutConfig(layoutMode: LyricLayoutMode.fixed),
    motion: LyricMotionConfig(lineTransition: LyricLineTransitions.fade),
    effects: LyricEffectsConfig(edgeTransform: LyricEdgeTransform(rotateX: 60)),
  );
  const curve = LyricEdgeTransform(rotateZ: 13, offsetX: -28, scale: .68);
  final curved = preset.copyWith(
    layout:
        preset.layout.copyWith(contentAlignment: LyricContentAlignment.start),
    effects: preset.effects.copyWith(edgeTransform: curve),
  );
  const size = Size(400, 500);
  const reel = LyricPreset(
    layout: LyricLayoutConfig(layoutMode: LyricLayoutMode.fixed),
    motion: LyricMotionConfig(
        scrollAnimation: LyricScrollAnimation.fixed(
            duration: Duration(milliseconds: 400), curve: Curves.linear)),
    interaction: LyricInteractionConfig(resumeOnTap: false),
    effects: LyricEffectsConfig(
        edgeTransform: LyricEdgeTransform(cylinderCurvature: 1)),
  );
  final singleReel = reel.copyWith(
    displayMode: LyricDisplayMode.activeLine,
    motion: reel.motion.copyWith(
      scrollAnimation: const LyricScrollAnimation.none(),
      lineTransition: const LyricLineTransition(
          enterDuration: Duration(milliseconds: 400),
          exitDuration: Duration(milliseconds: 400),
          enterCurve: Curves.linear,
          exitCurve: Curves.linear),
    ),
  );

  test('edge transforms compose, mirror and default to flat rows', () {
    const defaults = LyricPreset();
    const flat = LyricEdgeTransform();
    expect(defaults.effects.edgeTransform, flat);
    expect(defaults.hasPerspective, isFalse);
    expect(defaults.copyWith(), defaults);
    for (final edge in [
      flat.copyWith(cylinderCurvature: 2),
      flat.copyWith(rotateX: -75),
      flat.copyWith(rotateY: 60),
      flat.copyWith(rotateZ: 30),
      flat.copyWith(offsetX: -5),
      flat.copyWith(scale: .5),
    ]) {
      final style = defaults.copyWith(
          effects: defaults.effects.copyWith(edgeTransform: edge));
      expect(style, isNot(defaults));
      expect(style.hasPerspective, isTrue);
      expect(edge.mirrored().mirrored(), edge);
      expect(edge.copyWith(), edge);
    }
    expect(
        curve.copyWith(rotateX: 42, rotateY: 25).mirrored(),
        const LyricEdgeTransform(
            rotateX: 42, rotateY: -25, rotateZ: -13, offsetX: 28, scale: .68));
  });

  test('edge transforms reject invalid values', () {
    const edge = LyricEdgeTransform();
    for (final value in [-.01, 2.01, double.nan, double.infinity]) {
      expect(
          () => edge.copyWith(cylinderCurvature: value), throwsAssertionError);
    }
    for (final value in [-76.0, 76.0, double.nan, double.infinity]) {
      expect(() => edge.copyWith(rotateX: value), throwsAssertionError);
    }
    for (final value in [-61.0, 61.0, double.nan, double.infinity]) {
      expect(() => edge.copyWith(rotateY: value), throwsAssertionError);
    }
    for (final value in [-31.0, 31.0, double.nan, double.infinity]) {
      expect(() => edge.copyWith(rotateZ: value), throwsAssertionError);
    }
    for (final value in [
      double.negativeInfinity,
      double.nan,
      double.infinity
    ]) {
      expect(() => edge.copyWith(offsetX: value), throwsAssertionError);
    }
    for (final value in [.49, 1.01, double.nan, double.infinity]) {
      expect(() => edge.copyWith(scale: value), throwsAssertionError);
    }
  });

  testWidgets('scrolling turns all lyrics and gaps through the same angle',
      (tester) async {
    final controller = LyricController(
        document: lines(), initialPosition: const Duration(seconds: 12));
    addTearDown(controller.dispose);
    final taps = <int>[];
    await tester.pumpWidget(host(controller,
        preset: reel, size: size, onLineTap: (line) => taps.add(line.index)));
    final view = session(tester);
    final layout = view.layout;
    const radius = 250.0;
    double project(double y) =>
        radius + radius * math.sin((y - radius) / radius);
    void checkRoll() {
      final matrices = _paint(tester);
      final rows = view.paintRows.toList();
      expect(matrices, hasLength(rows.length));
      for (var i = 0; i < rows.length; i++) {
        final row = rows[i];
        final painted = MatrixUtils.transformRect(matrices[i], row.bounds);
        expect(view.lineRect(row.index), painted);
        expect(painted.width, row.bounds.width);
        expect(painted.top, closeTo(project(row.bounds.top), .001));
        expect(painted.bottom, closeTo(project(row.bounds.bottom), .001));
      }
    }

    checkRoll();
    expect(view.lineRect(12).center.dy, closeTo(radius, .001));
    // A row fully above the flat viewport can still be visible and tappable.
    final outer = view.paintRows.firstWhere((row) =>
        view.baseRect(row.index).bottom < 0 &&
        view.lineRect(row.index).height > 4);
    view.tapAt(view.lineRect(outer.index).center);
    expect(taps, [outer.index]);
    expect(view.lineRect(0), Rect.zero);
    expect(view.lineRect(29), Rect.zero);
    double gap(int i) => view.lineRect(i + 1).top - view.lineRect(i).bottom;
    expect(gap(16), lessThan(gap(12)));

    final before = [
      for (final i in [9, 12, 15]) view.lineRect(i).top
    ];
    final start = view.scrollY;
    controller.setPosition(const Duration(seconds: 13));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    checkRoll();
    final travel = view.scrollY - start;
    expect(travel, greaterThan(0));
    double angle(double y) => math.asin((y - radius) / radius);
    for (var i = 0; i < before.length; i++) {
      final now = view.lineRect(9 + 3 * i).top;
      expect(angle(before[i]) - angle(now), closeTo(travel / radius, .0001));
    }
    await tester.pumpAndSettle();
    expect(view.lineRect(13).center.dy, closeTo(radius, .001));
    expect(view.layout, same(layout));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('curvature follows the browsing anchor and composes with yaw',
      (tester) async {
    final controller = LyricController(
        document: lines(), initialPosition: const Duration(seconds: 12));
    addTearDown(controller.dispose);
    final taps = <int>[];
    final style = reel.copyWith(
        layout: reel.layout
            .copyWith(selectionAnchor: const LyricAnchor.fraction(.4)));
    Future<void> show(double curvature, double yaw) =>
        tester.pumpWidget(host(controller,
            size: size,
            preset: style.copyWith(
                effects: style.effects.copyWith(
                    edgeTransform: LyricEdgeTransform(
                        cylinderCurvature: curvature, rotateY: yaw))),
            onLineTap: (line) => taps.add(line.index)));
    await show(.001, 0);
    final view = session(tester);
    final metrics = view.layout!.metrics;
    expect(view.visibleIndices.length, lessThan(16));
    await show(2, 0);
    expect(view.lineRect(12).center.dy, closeTo(250, .001));
    await controller.scrollToLine(14, animate: false);
    expect(view.selectionDetails!.lineRect.center.dy, closeTo(200, .001));
    expect(view.flatViewport.top, closeTo(200 - 125 * math.pi / 2, .001));
    view.scrollController.jumpTo(view.scrollY + 12);
    await tester.pump();
    expect(view.selectionDetails!.contentRect, view.lineRect(14));
    final flat = view.baseRect(14);
    expect(view.lineRect(14).top,
        closeTo(200 + 125 * math.sin((flat.top - 200) / 125), .001));
    view.tapAt(const Offset(200, 330));
    expect(taps, isEmpty);
    await show(2, 35);
    final row = view.paintRows.firstWhere((row) => row.index == 16);
    final point = MatrixUtils.transformPoint(view.listProjection!,
        MatrixUtils.transformPoint(row.projection!, row.bounds.center));
    view.tapAt(point);
    expect(taps, [16]);
    await show(0, 0);
    expect(view.lineRect(14), view.baseRect(14));
    expect(view.layout!.metrics, same(metrics));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'a tall paragraph wraps across the front without exposing the back',
      (tester) async {
    final controller = LyricController(
        document: LyricDocument(lines: [
      LyricLine(
          start: Duration.zero, text: List.filled(100, 'Line').join('\n')),
    ]));
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, size: size, preset: reel));
    final view = session(tester);
    final canvas = _ProjectionCanvas();
    view.painter!.paint(canvas, size);
    final row = view.paintRows.single;
    expect(view.baseRect(0).height, greaterThan(1000));
    expect(row.bounds.height, closeTo(250 * math.pi, .001));
    expect(view.lineRect(0).height, closeTo(size.height, .001));
    expect(canvas.strips.length, inInclusiveRange(2, 16));
    expect(canvas.strips.first.top, closeTo(row.bounds.top, .001));
    expect(canvas.strips.last.bottom, closeTo(row.bounds.bottom, .001));
    for (var i = 1; i < canvas.strips.length; i++) {
      expect(canvas.strips[i].top, canvas.strips[i - 1].bottom);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a single-line roll turns whole paragraphs only during a change',
      (tester) async {
    final controller = LyricController(
        document: LyricDocument(lines: [
      LyricLine(start: Duration.zero, text: 'A'),
      LyricLine(
          start: const Duration(seconds: 1), text: 'B\nC', translation: 'D'),
    ]));
    addTearDown(controller.dispose);
    final taps = <int>[];
    await tester.pumpWidget(host(controller,
        preset: singleReel,
        size: size,
        onLineTap: (line) => taps.add(line.index)));
    final view = session(tester);
    final first = view.layout;
    expect(view.paintRows.single.projection, isNull);
    controller.setPosition(const Duration(seconds: 1));
    await tester.pump();
    expect(view.paintRows.single.index, 0);
    await tester.pump(const Duration(milliseconds: 200));
    final canvas = _ProjectionCanvas();
    view.painter!.paint(canvas, size);
    expect(canvas.strips, isEmpty);
    expect(canvas.projections, hasLength(2));
    final top = view.lineRect(0);
    final bottom = view.lineRect(1);
    expect(top.bottom, lessThan(bottom.top));
    for (final i in [0, 1]) {
      final base = view.baseRect(i);
      final projection = canvas.projections[i];
      expect(MatrixUtils.transformRect(projection, base), view.lineRect(i));
      expect(view.lineRect(i).height, inExclusiveRange(0, base.height));
      expect(projection.entry(3, 1).sign, i == 0 ? -1 : 1);
      view.tapAt(view.lineRect(i).center);
    }
    view.tapAt(Offset(size.width / 2, (top.bottom + bottom.top) / 2));
    expect(taps, [0, 1]);

    // Reversing while both faces are visible should retrace the same turn.
    controller.setPosition(Duration.zero);
    await tester.pump();
    expect(view.layout, same(first));
    expect(view.lineRect(0), top);
    expect(view.lineRect(1), bottom);
    await tester.pump(const Duration(milliseconds: 100));
    expect(view.lineRect(0).center.dy, greaterThan(top.center.dy));
    expect(view.lineRect(1).center.dy, greaterThan(bottom.center.dy));
    await tester.pumpAndSettle();
    expect(view.paintRows.single.projection, isNull);
    expect(view.lineRect(0), view.baseRect(0));
    expect(view.layoutFor(1), isNull);
  });

  testWidgets('single-line curvature and spacing tune the turn independently',
      (tester) async {
    final controller = LyricController(document: lines());
    addTearDown(controller.dispose);
    final heights = <double>[];
    final gaps = <double>[];
    for (final curvature in [.5, 1.0, 2.0, 2.0]) {
      final spacing = heights.length == 3 ? 48.0 : 16.0;
      await tester.pumpWidget(host(controller,
          preset: singleReel.copyWith(
            layout: singleReel.layout.copyWith(lineSpacing: spacing),
            effects: singleReel.effects.copyWith(
                edgeTransform:
                    LyricEdgeTransform(cylinderCurvature: curvature)),
          )));
      final i = heights.length;
      controller.setPosition(Duration(seconds: i + 1));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      final view = session(tester);
      heights.add(view.lineRect(i).height);
      gaps.add(view.lineRect(i + 1).top - view.lineRect(i).bottom);
      await tester.pumpAndSettle();
      expect(view.lineRect(i + 1), view.baseRect(i + 1));
    }
    expect(heights[0], greaterThan(heights[1]));
    expect(heights[1], greaterThan(heights[2]));
    expect(heights[3], closeTo(heights[2], .001));
    expect(gaps[3], greaterThan(gaps[2]));
  });

  testWidgets('rapid seeks never pile up faces or lose the visible lyric',
      (tester) async {
    final controller = LyricController(document: lines());
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: singleReel));
    final view = session(tester);
    for (var i = 1; i <= 8; i++) {
      final previous = view.lineRect(0);
      controller.setPosition(Duration(seconds: i));
      await tester.pump();
      expect(view.lineRect(0).top, closeTo(previous.top, .001));
      await tester.pump(const Duration(milliseconds: 32));
      expect(view.paintRows.first.index, 0);
      expect(view.visibleIndices, [0, i]);
    }
    await tester.pump(const Duration(milliseconds: 240));
    controller.setPosition(const Duration(seconds: 9));
    await tester.pump();
    expect(view.visibleIndices, [8, 9]);
    await tester.pumpAndSettle();
    expect(view.paintRows.single.index, 9);
  });

  testWidgets('a shorter roll exit releases its layout during the entrance',
      (tester) async {
    final controller = LyricController(document: lines());
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller,
        preset: singleReel.copyWith(
          layout: singleReel.layout.copyWith(
              activeAnchor: const LyricAnchor.fraction(.4,
                  target: LyricAnchorTarget.mainText)),
          motion: singleReel.motion.copyWith(
              lineTransition: singleReel.motion.lineTransition
                  .copyWith(exitDuration: const Duration(milliseconds: 160))),
        )));
    final view = session(tester);
    controller.setPosition(const Duration(seconds: 1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(view.lineRect(0).bottom, lessThan(view.lineRect(1).top));
    await tester.pump(const Duration(milliseconds: 100));
    expect(view.layoutFor(0), isNull);
    expect(view.paintRows.single.projection, isNotNull);
    expect(view.lineRect(1).top, greaterThan(view.baseRect(1).top));
    await tester.pumpAndSettle();
    expect(view.lineRect(1), view.baseRect(1));
  });

  testWidgets('countdown and reduced motion bypass a single-line roll',
      (tester) async {
    final controller = LyricController()..load('[00:03]A\n[00:05]B');
    addTearDown(controller.dispose);
    Future<void> show(LyricPreset preset, {bool reduced = false}) =>
        tester.pumpWidget(MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: host(controller, preset: preset)));
    await show(singleReel);
    final view = session(tester);
    final preview = view.lineRect(0);
    expect(view.paintRows.single.visual.activity, 0);
    expect(countdownDots(tester), isEmpty);
    final withDots = singleReel.copyWith(
        countdown: singleReel.countdown.copyWith(showDotsInActiveLine: true));
    await show(withDots);
    expect(view.lineRect(0), preview);
    expect(countdownDots(tester), isEmpty);
    controller.setPosition(const Duration(milliseconds: 1));
    await tester.pump();
    expect(view.lineRect(0), preview);
    expect(countdownDots(tester), hasLength(3));
    controller.setPosition(const Duration(seconds: 3));
    await tester.pump();
    expect(view.activity(0), 1);
    expect(view.lineRect(0), preview);
    await tester.pump(const Duration(milliseconds: 200));
    expect(view.lineRect(0), preview);
    controller.setPosition(Duration.zero);
    await tester.pump();
    expect(view.paintRows.single.visual.activity, 0);
    expect(view.lineRect(0), preview);
    expect(countdownDots(tester), isEmpty);
    controller.setPosition(const Duration(milliseconds: 1));
    await tester.pump();
    expect(countdownDots(tester), hasLength(3));
    await show(withDots, reduced: true);
    controller.setPosition(const Duration(seconds: 3));
    await tester.pump();
    expect(view.paintRows.single.projection, isNull);
    await show(singleReel.copyWith(
        effects: singleReel.effects
            .copyWith(edgeTransform: const LyricEdgeTransform())));
    controller.setPosition(const Duration(seconds: 5));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(view.paintRows.single.projection, isNull);
  });

  testWidgets('countdown dots roll out of sight with the lyrics',
      (tester) async {
    final controller = LyricController(
        initialPosition: const Duration(milliseconds: 1),
        document: LyricDocument(lines: [
          for (var i = 0; i < 24; i++)
            LyricLine(start: Duration(seconds: i + 3), text: 'Line $i'),
        ]));
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, size: size, preset: reel));
    final view = session(tester);
    await controller.scrollToLine(4, animate: false);
    final canvas = _ProjectionCanvas();
    view.painter!.paint(canvas, size);
    final rect = view.countdownFrame!.rect;
    double project(double y) => 250 + 250 * math.sin((y - 250) / 250);
    expect(canvas.dots, hasLength(3));
    for (final dot in canvas.dots) {
      expect(dot.dy,
          closeTo((project(rect.top) + project(rect.bottom)) / 2, .001));
      expect(dot.dy, greaterThan(rect.center.dy));
    }
    await controller.scrollToLine(18, animate: false);
    expect(countdownDots(tester), isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'above and below the anchor the far edges recede in opposite directions',
      (tester) async {
    final controller = LyricController(
        document: lines(count: 5), initialPosition: const Duration(seconds: 2));
    addTearDown(controller.dispose);
    final taps = <int>[];
    await tester.pumpWidget(host(controller,
        preset: preset, size: size, onLineTap: (line) => taps.add(line.index)));
    final view = session(tester);
    final matrices = _paint(tester);
    expect(matrices, hasLength(4));
    expect(view.lineRect(2), view.baseRect(2));
    expect(view.lineRect(2).center.dy, size.height / 2);
    expect(view.lineRect(0).height, lessThan(view.lineRect(1).height));
    expect(view.lineRect(1).height, lessThan(view.lineRect(2).height));

    for (final i in [1, 3]) {
      final projection = matrices[i == 1 ? 1 : 2];
      final row = view.baseRect(i);
      final projected = MatrixUtils.transformRect(projection, row);
      expect(view.lineRect(i), projected);
      final top = MatrixUtils.transformPoint(projection, row.topLeft);
      final bottom = MatrixUtils.transformPoint(projection, row.bottomLeft);
      expect(top.dx, i == 1 ? greaterThan(bottom.dx) : lessThan(bottom.dx));
      // The far corners of the bounding rectangle are outside the trapezoid.
      final origin = tester.getTopLeft(find.byType(LyricView));
      await tester.tapAt(origin +
          Offset(projected.left + 1,
              i == 1 ? projected.top + 1 : projected.bottom - 1));
      expect(taps, isEmpty);
      await tester.tapAt(origin + projected.center);
      expect(taps, [i]);
      taps.clear();
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('all rows share one yaw around the center of the view',
      (tester) async {
    final controller = LyricController(
        document: lines(), initialPosition: const Duration(seconds: 5));
    addTearDown(controller.dispose);
    final taps = <int>[];
    for (final yaw in [60.0, -60.0]) {
      await tester.pumpWidget(host(controller,
          size: size,
          preset: preset.copyWith(
              effects: preset.effects
                  .copyWith(edgeTransform: LyricEdgeTransform(rotateY: yaw))),
          onLineTap: (line) => taps.add(line.index)));
      final view = session(tester);
      final projection = _paint(tester).single;
      Offset project(Offset point) =>
          MatrixUtils.transformPoint(projection, point);
      final center = size.center(Offset.zero);
      expect((project(center) - center).distance, lessThan(.001));
      final active = view.baseRect(5);
      final near = yaw > 0 ? active.left + 4 : active.right - 4;
      final far = yaw > 0 ? active.right - 4 : active.left + 4;
      double height(Rect row, double x) =>
          project(Offset(x, row.bottom)).dy - project(Offset(x, row.top)).dy;
      final ratio = height(active, near) / height(active, far);
      expect(ratio, greaterThan(1));
      for (final index in [2, 4, 5, 6, 8]) {
        final row = view.baseRect(index);
        expect(view.lineProjection(index, row), projection);
        expect(
            view.lineRect(index), MatrixUtils.transformRect(projection, row));
        expect(height(row, near) / height(row, far), closeTo(ratio, .001));
      }

      // The near side of the active row protrudes beyond its flat hit area.
      final hit = project(Offset(near, active.top + 1));
      expect(hit.dy, lessThan(active.top));
      final origin = tester.getTopLeft(find.byType(LyricView));
      await tester
          .tapAt(origin + Offset(project(Offset(far, active.top)).dx, hit.dy));
      expect(taps, isEmpty);
      await tester.tapAt(origin + hit);
      expect(taps, [5]);
      taps.clear();

      // Move the same row through the selection anchor in both directions.
      for (final index in [7, 5, 3]) {
        await controller.scrollToLine(index, animate: false);
        await tester.pump();
        expect(_paint(tester).single, projection);
        final row = view.baseRect(5);
        expect(height(row, near) / height(row, far), closeTo(ratio, .001));
        final selection = view.selectionDetails!;
        expect(selection.lineRect,
            MatrixUtils.transformRect(projection, view.baseRect(index)));
      }
      await controller.resumeFollow(animate: false);
      await tester.pumpAndSettle();
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('yaw can reveal a row outside the flat viewport', (tester) async {
    final controller = LyricController(document: lines());
    addTearDown(controller.dispose);
    final taps = <int>[];
    await tester.pumpWidget(host(controller,
        size: size,
        preset: preset.copyWith(
            effects: preset.effects.copyWith(
                edgeTransform: const LyricEdgeTransform(rotateY: 60))),
        onLineTap: (line) => taps.add(line.index)));
    final view = session(tester);
    await controller.scrollToLine(3, animate: false);
    view.scrollController.jumpTo(view.scrollY + view.baseRect(3).bottom + 2);
    await tester.pump();
    final row = view.baseRect(3);
    expect(row.bottom, closeTo(-2, .001));
    expect(view.visibleIndices, contains(3));
    final projection = _paint(tester).single;
    final hit = MatrixUtils.transformPoint(
        projection, row.bottomRight + const Offset(-4, -1));
    expect(hit.dy, greaterThan(0));
    view.tapAt(hit);
    expect(taps, [3]);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('countdown and lyrics share the same yaw across resizes',
      (tester) async {
    final controller = LyricController()
      ..load('[00:03]First line')
      ..setPosition(const Duration(milliseconds: 1));
    addTearDown(controller.dispose);
    for (final height in [500.0, 320.0]) {
      await tester.pumpWidget(host(controller,
          size: Size(400, height),
          preset: preset.copyWith(
              effects: preset.effects.copyWith(
                  edgeTransform: const LyricEdgeTransform(rotateY: -35)))));
      final view = session(tester);
      final canvas = _ProjectionCanvas();
      view.painter!.paint(canvas, view.size);
      expect(canvas.dots, hasLength(3));
      for (final dot in canvas.dots) {
        expect(dot.dy, closeTo(height / 2, .001));
      }
      expect(
          view.lineRect(0),
          MatrixUtils.transformRect(
              canvas.projections.single, view.baseRect(0)));
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('pitched rows turn through the anchor without rewrapping',
      (tester) async {
    final controller = LyricController(
        document: lines(), initialPosition: const Duration(seconds: 2));
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: preset, size: size));
    final view = session(tester);
    final layout = view.layout;
    final initial = view.lineRect(3).height;
    controller.setPosition(const Duration(seconds: 3));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    final moving = view.lineRect(3);
    expect(moving.height, greaterThan(initial));
    expect(moving.height, lessThan(view.baseRect(3).height));
    controller.setPosition(const Duration(seconds: 4));
    expect(view.lineRect(3), moving);
    await tester.pumpAndSettle();
    expect(view.lineRect(4), view.baseRect(4));
    expect(view.layout, same(layout));
    await controller.scrollToLine(8, animate: false);
    expect(view.selectionDetails!.lineRect, view.baseRect(8));
    view.scrollController.jumpTo(view.scrollY + 24);
    final selection = view.selectionDetails!;
    expect(selection.contentRect, view.lineRect(8));
    expect(selection.lineRect.height, lessThan(view.baseRect(8).height));
    expect(view.activeIndex, 4);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('each edge value works in isolation without rewrapping',
      (tester) async {
    final controller = LyricController(
        document: lines(), initialPosition: const Duration(seconds: 5));
    addTearDown(controller.dispose);
    const index = 8;
    Future<Matrix4> project(LyricEdgeTransform edge) async {
      final style = curved.copyWith(
          effects: curved.effects.copyWith(edgeTransform: edge));
      await tester.pumpWidget(host(controller, size: size, preset: style));
      await tester.pumpAndSettle();
      final view = session(tester);
      final anchor = view.baseRect(5);
      expect(
          view.lineRect(5),
          edge.rotateY == 0
              ? anchor
              : MatrixUtils.transformRect(view.listProjection!, anchor));
      expect(view.flatViewport.top < 0, edge.rotateY != 0 || edge.rotateZ != 0);
      return view.lineProjection(index, view.baseRect(index))!;
    }

    final shift = await project(const LyricEdgeTransform(offsetX: -32));
    final view = session(tester);
    final metrics = view.layout!.metrics;
    final row = view.baseRect(index);
    Offset pivot(Matrix4 m) => MatrixUtils.transformPoint(m, row.centerLeft);
    Offset axis(Matrix4 m) =>
        MatrixUtils.transformPoint(m, row.centerRight) - pivot(m);
    expect(pivot(shift).dx, lessThan(row.left));
    expect(axis(shift).direction, 0);
    expect(axis(shift).distance, closeTo(row.width, .001));

    final shrink = await project(const LyricEdgeTransform(scale: .6));
    expect((pivot(shrink) - row.centerLeft).distance, lessThan(.001));
    expect(axis(shrink).direction, 0);
    expect(axis(shrink).distance, lessThan(row.width));

    final rotation = await project(const LyricEdgeTransform(rotateZ: -15));
    expect((pivot(rotation) - row.centerLeft).distance, lessThan(.001));
    expect(axis(rotation).direction, lessThan(0));
    expect(axis(rotation).distance, closeTo(row.width, .001));

    final pitch = await project(const LyricEdgeTransform(rotateX: -60));
    expect((pivot(pitch) - row.centerLeft).distance, lessThan(.001));
    expect(axis(pitch).distance, closeTo(row.width, .001));
    expect(pitch.entry(3, 1), lessThan(0));

    final combined = await project(const LyricEdgeTransform(
        rotateX: -60, rotateZ: -15, offsetX: -32, scale: .6));
    expect((pivot(combined) - pivot(shift)).distance, lessThan(.001));
    expect(axis(combined).distance, closeTo(axis(shrink).distance, .001));
    expect(axis(combined).direction, closeTo(axis(rotation).direction, .001));
    expect(combined.entry(3, 1), pitch.entry(3, 1));
    final yaw = await project(const LyricEdgeTransform(rotateY: 35));
    final all = await project(const LyricEdgeTransform(
        rotateX: -60, rotateY: 35, rotateZ: -15, offsetX: -32, scale: .6));
    expect(all, Matrix4.copy(yaw)..multiply(combined));
    expect(view.localLineProjection(index, row), combined);
    expect(view.layout!.metrics, same(metrics));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('edge values have predictable units at any viewport width',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = LyricController(document: lines());
    addTearDown(controller.dispose);
    const edge = LyricEdgeTransform(
        rotateX: 60, rotateY: 40, rotateZ: 20, offsetX: -60, scale: .6);
    for (final width in [260.0, 1200.0]) {
      await tester.pumpWidget(host(controller,
          size: Size(width, 400),
          preset: preset.copyWith(
              effects: preset.effects.copyWith(edgeTransform: edge))));
      final view = session(tester);
      expect(view.size, Size(width, 400));
      final anchor = view.baseRect(0);
      expect(view.localLineProjection(0, anchor), isNull);
      final list = view.listProjection!;
      expect(view.lineProjection(0, anchor), same(list));
      final right = MatrixUtils.transformPoint(list, anchor.centerRight);
      final wRight = 1 + list.entry(3, 0) * anchor.width / 2;
      expect(wRight, greaterThan(1));
      expect((right.dx - anchor.center.dx) * wRight * 2 / anchor.width,
          closeTo(math.cos(40 * math.pi / 180), .001));
      for (final dy in [-300.0, -100.0, 100.0, 200.0]) {
        final row = anchor.shift(Offset(0, dy));
        final m = view.localLineProjection(0, row)!;
        expect(view.lineProjection(0, row), Matrix4.copy(list)..multiply(m));
        final center = MatrixUtils.transformPoint(m, row.center);
        final axis = MatrixUtils.transformPoint(m, row.centerRight) - center;
        final t = (dy / 200).clamp(-1.0, 1.0);
        expect(center.dx - row.center.dx, closeTo(-60 * t * t, .001));
        expect(center.dy, closeTo(row.center.dy, .001));
        expect(axis.direction * 180 / math.pi, closeTo(20 * t, .001));
        final scale = 1 - .4 * t.abs();
        final pitch = 60 * t * math.pi / 180;
        expect(axis.distance * 2 / row.width, closeTo(scale, .001));
        final vertical =
            MatrixUtils.transformPoint(m, row.bottomCenter) - center;
        final w = 1 + m.entry(3, 1) * row.height / 2;
        expect(vertical.distance * w * 2 / row.height,
            closeTo(scale * math.cos(pitch), .001));
      }
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('wrapped rows taller than the viewport stay invertible',
      (tester) async {
    final controller = LyricController(
        document: LyricDocument(lines: [
      LyricLine(start: Duration.zero, text: 'Anchor'),
      LyricLine(
          start: const Duration(seconds: 1),
          text: 'Line',
          translation: List.filled(40, 'Translation').join('\n')),
    ]));
    addTearDown(controller.dispose);
    for (final pitch in [-75.0, 5.0, 75.0]) {
      await tester.pumpWidget(host(controller,
          size: const Size(220, 140),
          preset: preset.copyWith(
              effects: preset.effects.copyWith(
                  edgeTransform: LyricEdgeTransform(rotateX: pitch)))));
      final view = session(tester);
      final rect = view.flatLineRect(1);
      expect(rect.height, greaterThan(view.size.height));
      final projection = view.lineProjection(1, rect)!;
      final inverse = Matrix4.inverted(projection);
      for (final point in [rect.topLeft, rect.center, rect.bottomRight]) {
        final projected = MatrixUtils.transformPoint(projection, point);
        expect(projected.dy,
            inInclusiveRange(rect.top - .001, rect.bottom + .001));
        final restored = MatrixUtils.transformPoint(inverse, projected);
        expect((restored - point).distance, lessThan(.001));
      }
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('combined transforms share paint, bounds and tap geometry',
      (tester) async {
    final controller = LyricController(
        document: lines(), initialPosition: const Duration(seconds: 5));
    addTearDown(controller.dispose);
    final taps = <int>[];
    final edge = curve.copyWith(rotateX: 50, rotateY: 22);
    for (final right in [true, false]) {
      await tester.pumpWidget(host(controller,
          size: const Size(480, 620),
          preset: curved.copyWith(
              effects: curved.effects
                  .copyWith(edgeTransform: right ? edge : edge.mirrored())),
          onLineTap: (line) => taps.add(line.index)));
      await tester.pumpAndSettle();
      final view = session(tester);
      final matrices = _paint(tester);
      final list = matrices.first;
      expect(
          view.lineRect(5), MatrixUtils.transformRect(list, view.baseRect(5)));
      for (final index in [3, 7]) {
        final row = view.baseRect(index);
        final matrix = view.localLineProjection(index, row)!;
        expect(matrices, contains(matrix));
        final total = Matrix4.copy(list)..multiply(matrix);
        expect(view.lineRect(index), MatrixUtils.transformRect(total, row));
        Offset project(Offset p) => MatrixUtils.transformPoint(matrix, p);
        final start = project(row.centerLeft);
        final end = project(row.centerRight);
        expect(start.dx, right ? lessThan(row.left) : greaterThan(row.left));
        expect(end.dy,
            (index < 5) == right ? lessThan(start.dy) : greaterThan(start.dy));
        expect((end - start).distance, lessThan(row.width));
      }
      // A visible corner can be outside the flat row's vertical span.
      final row = view.baseRect(7);
      final point = MatrixUtils.transformPoint(
          view.lineProjection(7, row)!,
          (right ? row.bottomRight : row.topRight) +
              Offset(-6, right ? -2 : 2));
      expect(row.contains(point), isFalse);
      await tester.tapAt(tester.getTopLeft(find.byType(LyricView)) + point);
      expect(taps, [7]);
      taps.clear();
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the arc moves with the scroll offset and selection',
      (tester) async {
    final controller = LyricController(
        document: lines(), initialPosition: const Duration(seconds: 4));
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, size: size, preset: curved));
    final view = session(tester);
    final layout = view.layout;
    final before = view.lineRect(5).left;
    controller.setPosition(const Duration(seconds: 5));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 140));
    expect(view.lineRect(5).left, greaterThan(before));
    expect(view.lineRect(5).left, lessThan(view.baseRect(5).left));
    await tester.pumpAndSettle();
    expect(view.lineRect(5), view.baseRect(5));
    await controller.scrollToLine(9, animate: false);
    view.scrollController.jumpTo(view.scrollY + 25);
    final selection = view.selectionDetails!;
    expect(selection.lineRect, view.lineRect(9));
    expect(selection.contentRect, view.lineRect(9));
    expect(view.layout, same(layout));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final style in [
    preset,
    reel,
    curved,
    preset.copyWith(
        effects: preset.effects
            .copyWith(edgeTransform: const LyricEdgeTransform(rotateY: 45)))
  ]) {
    testWidgets(
        'reduced motion, settled single lines and identity stay flat for curvature=${style.effects.edgeTransform.cylinderCurvature}, X=${style.effects.edgeTransform.rotateX}, Y=${style.effects.edgeTransform.rotateY}',
        (tester) async {
      final controller = LyricController(document: lines());
      addTearDown(controller.dispose);
      Future<void> show(LyricPreset value, {bool reduced = false}) async {
        await tester.pumpWidget(MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: host(controller, preset: value, size: size)));
        await tester.pumpAndSettle();
      }

      expect(style.hasPerspective, isTrue);
      await show(style);
      expect(_paint(tester), isNotEmpty);
      await show(style, reduced: true);
      expect(_paint(tester), isEmpty);
      final zero = style.copyWith(
          effects: style.effects
              .copyWith(edgeTransform: const LyricEdgeTransform()));
      expect(zero.hasPerspective, isFalse);
      await show(zero);
      expect(_paint(tester), isEmpty);
      final single = style.copyWith(displayMode: LyricDisplayMode.activeLine);
      expect(single.hasPerspective, isFalse);
      await show(single);
      expect(_paint(tester), isEmpty);
    });
  }
}
