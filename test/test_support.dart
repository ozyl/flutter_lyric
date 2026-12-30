import 'dart:typed_data';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric/src/view/lyric_viewport.dart';
import 'package:flutter_lyric/src/view/lyric_view_session.dart';

// Keep the pixel oracle independent of the renderer's color helpers.
// SDKs with floating-point channels use the native Color members instead.
extension TestColorCompatibility on Color {
  // ignore: deprecated_member_use
  double get a => alpha / 255;
  // ignore: deprecated_member_use
  double get r => red / 255;
  // ignore: deprecated_member_use
  double get g => green / 255;
  // ignore: deprecated_member_use
  double get b => blue / 255;

  Color withValues({required double alpha}) => withAlpha((alpha * 255).round());
}

double channel(Color color, String name) => switch (name) {
      'a' => color.a,
      'r' => color.r,
      'g' => color.g,
      'b' => color.b,
      _ => throw ArgumentError.value(name, 'name'),
    };

Color withAlphaValue(Color color, double alpha) =>
    color.withValues(alpha: alpha);

// Paint stores colors at engine precision; allow one channel step when
// comparing a recorded Canvas color with a framework Color.
Matcher colorCloseTo(Color expected) => predicate<Color>(
    (actual) => ['a', 'r', 'g', 'b'].every((name) =>
        (channel(actual, name) - channel(expected, name)).abs() <= 1 / 255),
    'color close to $expected');

LyricViewSession session(WidgetTester tester, {int at = 0}) => tester
    .renderObject<RenderLyricViewport>(find.byType(LyricViewport).at(at))
    .session;

class PaintedDot {
  final Offset center;
  final double radius;
  final Color color;
  const PaintedDot(this.center, this.radius, this.color);
}

class _DotRecordingCanvas implements Canvas {
  final List<PaintedDot> dots = [];
  final _transforms = [Matrix4.identity()];

  @override
  void save() => _transforms.add(Matrix4.copy(_transforms.last));
  @override
  void saveLayer(Rect? bounds, Paint paint) => save();
  @override
  void restore() => _transforms.removeLast();
  @override
  void transform(Float64List matrix4) =>
      _transforms.last.multiply(Matrix4.fromFloat64List(matrix4));
  @override
  void drawCircle(Offset center, double radius, Paint paint) {
    if (_transforms.last.isIdentity()) {
      dots.add(PaintedDot(center, radius, paint.color));
      return;
    }
    final bounds = MatrixUtils.transformRect(
        _transforms.last, Rect.fromCircle(center: center, radius: radius));
    dots.add(PaintedDot(bounds.center, bounds.height / 2, paint.color));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _DotPaintingContext implements PaintingContext {
  _DotPaintingContext(this.canvas);
  @override
  final Canvas canvas;
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

/// Inspect the actual viewport display list, including active-line intros
/// where there is no lyric paragraph to paint.
List<PaintedDot> countdownDots(WidgetTester tester, {int at = 0}) {
  final canvas = _DotRecordingCanvas();
  tester
      .renderObject<RenderLyricViewport>(find.byType(LyricViewport).at(at))
      .paint(_DotPaintingContext(canvas), Offset.zero);
  return canvas.dots;
}

Widget host(LyricController controller,
        {LyricPreset? preset,
        ValueChanged<LyricLineDetails>? onLineTap,
        ValueChanged<LyricLineDetails?>? onSelectionChanged,
        ValueChanged<bool>? onFollowChanged,
        Object? viewId,
        TextDirection direction = TextDirection.ltr,
        Size size = const Size(400, 240)}) =>
    Directionality(
      textDirection: direction,
      child: Center(
          child: SizedBox.fromSize(
              size: size,
              child: LyricView(
                  controller: controller,
                  preset: preset,
                  viewId: viewId,
                  onLineTap: onLineTap,
                  onSelectionChanged: onSelectionChanged,
                  onFollowChanged: onFollowChanged))),
    );

LyricDocument lines({int count = 30, Duration offset = Duration.zero}) =>
    LyricDocument(
        offset: offset,
        lines: List.generate(
            count,
            (i) => LyricLine(
                    start: Duration(seconds: i),
                    text: 'Line $i',
                    translation: 'Translation $i',
                    words: [
                      LyricWord(
                          text: 'Line $i',
                          start: Duration(seconds: i),
                          end: Duration(seconds: i + 1))
                    ])));

const quietPreset = LyricPreset(
  countdown: LyricCountdown.none(),
  text: LyricTextConfig(
    textStyle:
        TextStyle(fontFamily: 'Ahem', fontSize: 14, color: Color(0xFF808080)),
    activeTextStyle: TextStyle(fontSize: 18, color: Color(0xFFFFFFFF)),
  ),
  motion: LyricMotionConfig(
    lineTransition: LyricLineTransition.none(),
    scrollAnimation: LyricScrollAnimation.none(),
  ),
  effects: LyricEffectsConfig(edgeFade: LyricEdgeFade.none()),
  interaction: LyricInteractionConfig(
    resumeDelay: null,
    selectionSnapMode: LyricSelectionSnapMode.none,
  ),
);
