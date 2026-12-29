// @dart=3.8

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_lyric/flutter_lyric.dart';

/// A record and its lyrics share a playback clock and a vertical center.
class VinylStage extends StatelessWidget {
  const VinylStage({
    super.key,
    required this.controller,
    required this.preset,
    this.coverAsset,
    this.onLineTap,
    this.wrapLyrics,
  });

  final LyricController controller;
  final LyricPreset preset;
  final String? coverAsset;
  final ValueChanged<LyricLineDetails>? onLineTap;
  final Widget Function(Widget lyrics)? wrapLyrics;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, bounds) {
      final diameter = math.min(bounds.maxHeight * .96, bounds.maxWidth * .6);
      // offsetX grows with (2y / height)². At the preset's -54 px, this
      // gives a displacement of -2y² / (3 × diameter), a shallow arc
      // leaving room for wrapped lines. Reduce the shift on shorter stages.
      final idealHeight = (18 * math.sqrt(diameter)).roundToDouble();
      final height = math.min(bounds.maxHeight, idealHeight);
      final factor = idealHeight == 0 ? 0.0 : height / idealHeight;
      final edge = preset.effects.edgeTransform;
      // Inset the paragraph, keeping the full viewport for curved rows,
      // tap targets and selection overlays.
      final lyrics = LyricView(
        controller: controller,
        onLineTap: onLineTap,
        preset: preset.copyWith(
          layout: preset.layout.copyWith(
            padding: preset.layout.padding.add(
              EdgeInsets.only(left: diameter * 2 / 3),
            ),
          ),
          effects: preset.effects.copyWith(
            edgeTransform: edge.copyWith(
              offsetX: edge.offsetX * factor * factor,
            ),
          ),
        ),
      );
      return ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            VinylRecord(
              diameter: diameter,
              controller: controller,
              coverAsset: coverAsset,
            ),
            Center(
              child: SizedBox(
                height: height,
                child: wrapLyrics?.call(lyrics) ?? lyrics,
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// The sleeve is the left edge of the viewport. The gallery uses the same
/// record without a playback clock.
class VinylRecord extends StatelessWidget {
  const VinylRecord({
    super.key,
    required this.diameter,
    this.controller,
    this.coverAsset,
  });

  final double diameter;
  final LyricController? controller;
  final String? coverAsset;
  static const _turn = Duration(seconds: 24);

  @override
  Widget build(BuildContext context) {
    final clock = MediaQuery.disableAnimationsOf(context) ? null : controller;
    final record = RepaintBoundary(
      child: CustomPaint(
        painter: const _Vinyl(),
        child: Center(
          child: SizedBox.square(
            dimension: diameter * .52,
            child: ClipOval(
              child: coverAsset == null
                  ? const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFFFFDB9B), Color(0xFFC14B33)],
                        ),
                      ),
                    )
                  : Transform.scale(
                      scale: 1.08,
                      child: Image.asset(
                        coverAsset!,
                        fit: BoxFit.cover,
                        excludeFromSemantics: true,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
    final rotating = clock == null
        ? record
        : RepaintBoundary(
            child: ListenableBuilder(
              listenable: clock,
              child: record,
              builder: (_, child) {
                final turns =
                    clock.position.inMicroseconds / _turn.inMicroseconds;
                return Transform.rotate(
                  key: const ValueKey('vinyl-rotation'),
                  angle: turns * 2 * math.pi,
                  child: child,
                );
              },
            ),
          );
    return Align(
      alignment: Alignment.centerLeft,
      child: FractionalTranslation(
        translation: const Offset(-1 / 3, 0),
        child: IgnorePointer(
          child: Container(
            key: controller == null ? null : const ValueKey('vinyl-record'),
            width: diameter,
            height: diameter,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Color(0x750A040C),
                  blurRadius: 16,
                  offset: Offset(3, 7),
                ),
              ],
            ),
            child: CustomPaint(
              foregroundPainter: const _Reflection(),
              child: rotating,
            ),
          ),
        ),
      ),
    );
  }
}

class _Vinyl extends CustomPainter {
  const _Vinyl();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final paint = Paint()..color = const Color(0xFF09090D);
    canvas.drawCircle(center, r, paint);
    paint.style = PaintingStyle.stroke;
    void ring(double radius, double width, Color color) {
      paint
        ..strokeWidth = width
        ..color = color;
      canvas.drawCircle(center, r * radius, paint);
    }

    ring(.992, 1, const Color(0x88F3D4BF));
    ring(.978, 1, const Color(0xFF37353A));
    // Fine grooves interrupted by the smooth bands between tracks.
    final grooves = (r * .21).round();
    for (var i = 0; i < grooves; i++) {
      if (i % 9 == 8) continue;
      ring(.62 + .33 * i / grooves, .65, const Color(0xFF38363B));
    }
    ring(.60, 1, const Color(0xFF302E34));
    ring(.55, .8, const Color(0x99D69260));
    ring(.52, 1.5, const Color(0xFFF6CC97));
    // A small etched cue mark keeps rotation visible even without artwork.
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: r * .575),
      -.62,
      .16,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(_Vinyl oldDelegate) => false;
}

/// Reflections and the spindle stay in place as the grooves turn under them.
class _Reflection extends CustomPainter {
  const _Reflection();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    const sheen = SweepGradient(
      colors: [
        Color(0x00FFFFFF),
        Color(0x23FCF0E0),
        Color(0x00FFFFFF),
        Color(0x00FFFFFF),
        Color(0x45B4C5DE),
        Color(0x00FFFFFF),
        Color(0x00FFFFFF),
        Color(0x23FCF0E0),
        Color(0x00FFFFFF),
        Color(0x00FFFFFF),
        Color(0x55FFF2DB),
        Color(0x00FFFFFF),
      ],
      stops: [0, .08, .13, .26, .34, .41, .5, .58, .63, .76, .84, 1],
    );
    canvas.drawCircle(
      center,
      r * .77,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * .46
        ..shader = sheen.createShader(Offset.zero & size),
    );
    canvas.drawCircle(
      center,
      r * .048,
      Paint()..color = const Color(0xEE111115),
    );
    canvas.drawCircle(
      center,
      r * .025,
      Paint()..color = const Color(0xFFFFE3BF),
    );
  }

  @override
  bool shouldRepaint(_Reflection oldDelegate) => false;
}
