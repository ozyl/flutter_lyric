// @dart=3.8

import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_lyric/flutter_lyric.dart';

/// A still gallery thumbnail when [controller] is omitted. The live version
/// samples player time so pausing or seeking also freezes or rewinds the mist.
class MistBackdrop extends StatefulWidget {
  const MistBackdrop({super.key, this.controller, required this.jade});

  final LyricController? controller;
  final bool jade;

  @override
  State<MistBackdrop> createState() => _MistBackdropState();
}

class _MistBackdropState extends State<MistBackdrop> {
  late ui.Image _clouds = _cloudTexture(widget.jade);

  @override
  void didUpdateWidget(MistBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.jade != oldWidget.jade) {
      _clouds.dispose();
      _clouds = _cloudTexture(widget.jade);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final clock = reduce ? null : widget.controller;
    return RepaintBoundary(
      child: IgnorePointer(
        child: CustomPaint(
          size: Size.infinite,
          willChange: clock != null,
          painter: _Haze(_clouds, widget.jade, clock),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _clouds.dispose();
    super.dispose();
  }
}

// Rasterize once at low resolution. Motion only needs two filtered samples
// of this texture, without hundreds of gradients or a full-screen blur.
ui.Image _cloudTexture(bool jade) {
  const side = 384;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  // Smooth the tiny variations between neighboring texels before the
  // player magnifies them. Only filter the texture once per palette.
  canvas.saveLayer(
    Rect.fromLTWH(0, 0, side.toDouble(), side.toDouble()),
    Paint()
      ..imageFilter = ui.ImageFilter.blur(
        sigmaX: 1.8,
        sigmaY: 1.8,
        tileMode: TileMode.clamp,
      ),
  );
  canvas.drawColor(
    jade ? const Color(0xFF57BFAE) : const Color(0xFF7073AC),
    BlendMode.src,
  );
  Paint puff(Color color) => Paint()
    ..shader = ui.Gradient.radial(
      Offset.zero,
      1,
      [
        color,
        color.withValues(alpha: color.a * .36),
        color.withValues(alpha: 0),
      ],
      const [0, .52, 1],
    );
  final light = puff(jade ? const Color(0x82ADFFF5) : const Color(0x4BBDC0FF));
  final dark = puff(jade ? const Color(0x5C19574F) : const Color(0x45383A65));
  final random = math.Random(37);
  for (var i = 0; i < 450; i++) {
    final radius = 8 + 50 * math.pow(1 - i / 450, 3).toDouble();
    canvas.save();
    canvas.translate(random.nextDouble() * side, random.nextDouble() * side);
    canvas.rotate(i * 2.4);
    canvas.scale(radius * 1.3, radius * .81);
    canvas.drawCircle(Offset.zero, 1, random.nextBool() ? light : dark);
    canvas.restore();
  }
  canvas.restore();
  final picture = recorder.endRecording();
  final texture = picture.toImageSync(side, side);
  picture.dispose();
  return texture;
}

class _Haze extends CustomPainter {
  _Haze(this.clouds, this.jade, this.clock) : super(repaint: clock);

  final ui.Image clouds;
  final bool jade;
  final LyricController? clock;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final t = (clock?.position.inMicroseconds ?? 0) / 1e6;
    final w = size.width, h = size.height;
    final bounds = Offset.zero & size;
    final paint = Paint()..filterQuality = FilterQuality.low;
    final side = clouds.width.toDouble();
    final crop = size * (side * .72 / size.longestSide);

    // Two billows drift through each other at different depths.
    void layer(double x, double y, double scale) {
      final source = Rect.fromCenter(
        center: Offset(side * (.5 + .13 * x), side * (.5 + .13 * y)),
        width: crop.width * scale,
        height: crop.height * scale,
      );
      canvas.drawImageRect(clouds, source, bounds, paint);
    }

    layer(math.sin(.34 * t), math.cos(.29 * t), .95 + .05 * math.cos(.35 * t));
    paint.color = const Color(0x73FFFFFF);
    layer(math.cos(.46 * t), math.sin(.37 * t), .72 - .08 * math.sin(.3 * t));
    final base = jade ? const Color(0xFF173D35) : const Color(0xFF222335);
    canvas.save();
    canvas.scale(w, h);
    final shade = Paint()
      ..shader = ui.Gradient.radial(
        const Offset(.50, .41),
        .65,
        [
          base.withValues(alpha: .05),
          base.withValues(alpha: .22),
          base.withValues(alpha: .8),
        ],
        const [0, .57, 1],
      );
    const rect = Rect.fromLTWH(0, 0, 1, 1);
    canvas.drawRect(rect, shade);
    final clear = base.withValues(alpha: 0);
    shade.shader = ui.Gradient.linear(
      Offset.zero,
      const Offset(0, 1),
      [base.withValues(alpha: .82), clear, clear, base],
      const [0, .34, .57, .85],
    );
    canvas.drawRect(rect, shade);
    canvas.restore();

    final random = math.Random(72);
    final mote = Paint();
    for (var i = 0; i < 42; i++) {
      final x = random.nextDouble() * w;
      final y =
          (random.nextDouble() - t * (.004 + random.nextDouble() * .01)) % 1;
      final alpha = .19 * (1 + math.sin(t * 1.3 + i)) * math.sin(math.pi * y);
      mote.color = Colors.white.withValues(alpha: alpha);
      canvas.drawCircle(Offset(x, y * h), .25 + random.nextDouble() * .6, mote);
    }
  }

  @override
  bool shouldRepaint(_Haze old) => old.clouds != clouds || old.clock != clock;
}

/// Align the bottom edge with the slider's centerline. [fraction] overrides
/// the audio clock while scrubbing. The slider itself owns the track and thumb.
class MistBeam extends StatelessWidget {
  const MistBeam({
    super.key,
    required this.controller,
    required this.duration,
    required this.jade,
    required this.trackInset,
    this.fraction,
  });
  final LyricController controller;
  final Duration duration;
  final bool jade;
  final double trackInset;
  final double? fraction;

  @override
  Widget build(BuildContext context) {
    if (duration <= Duration.zero || MediaQuery.disableAnimationsOf(context)) {
      return const SizedBox.shrink();
    }
    return RepaintBoundary(
      child: IgnorePointer(
        child: CustomPaint(
          size: Size.infinite,
          willChange: true,
          painter: _Beam(controller, duration, jade, trackInset, fraction),
        ),
      ),
    );
  }
}

class _Beam extends CustomPainter {
  _Beam(this.clock, this.duration, this.jade, this.inset, this.fraction)
    : super(repaint: fraction == null ? clock : null);

  final LyricController clock;
  final Duration duration;
  final bool jade;
  final double inset;
  final double? fraction;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final value =
        fraction ?? clock.position.inMicroseconds / duration.inMicroseconds;
    final w = size.width, h = size.height;
    final margin = inset.clamp(0.0, w * .5);
    final x = margin + (w - 2 * margin) * value.clamp(0.0, 1.0);
    final reach = h * .8;
    final color = jade ? const Color(0xFFD0FFF7) : const Color(0xFFE5E6FF);

    // Aim toward the lyrics even at the ends of the track. A strip of
    // fading vertex colors masks the angular gradient without a saveLayer.
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(x, h);
    canvas.skew((x - w / 2) / reach, 0);
    final glow = math.min(22.0, w * .07);
    final center = Offset(0, -glow);
    canvas.drawCircle(
      center,
      glow,
      Paint()
        ..shader = ui.Gradient.radial(center, glow, [
          color.withValues(alpha: .24),
          color.withValues(alpha: 0),
        ]),
    );
    canvas.scale(math.min(reach * 1.15, w * 1.03), reach);
    final beam = Paint()
      ..shader = ui.Gradient.sweep(
        Offset.zero,
        [
          color.withValues(alpha: 0),
          color.withValues(alpha: .34),
          color.withValues(alpha: .82),
          color.withValues(alpha: .33),
          color.withValues(alpha: 0),
        ],
        const [0, .27, .49, .76, 1],
        TileMode.clamp,
        1.5 * math.pi - .75,
        1.5 * math.pi + .75,
      );
    final strip = ui.Vertices(
      ui.VertexMode.triangleStrip,
      const [
        Offset(-.01, 0),
        Offset(.01, 0),
        Offset(-.12, -.12),
        Offset(.12, -.12),
        Offset(-.4, -.4),
        Offset(.4, -.4),
        Offset(-1, -1),
        Offset(1, -1),
      ],
      colors: const [
        Colors.white,
        Colors.white,
        Color(0xA8FFFFFF),
        Color(0xA8FFFFFF),
        Color(0x36FFFFFF),
        Color(0x36FFFFFF),
        Color(0x00FFFFFF),
        Color(0x00FFFFFF),
      ],
    );
    canvas.drawVertices(strip, BlendMode.modulate, beam);
    strip.dispose();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Beam old) =>
      old.clock != clock ||
      old.duration != duration ||
      old.jade != jade ||
      old.inset != inset ||
      old.fraction != fraction;
}
