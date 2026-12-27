// @dart=3.8

import 'dart:math' as math;
import 'package:flutter/material.dart';

// Keep the scenery off the playback clock, including in gallery previews.
const reelBackdrop = RepaintBoundary(child: CustomPaint(painter: _Reel()));
const vanishingPointBackdrop = RepaintBoundary(
  child: CustomPaint(painter: _PerspectiveGrid()),
);
const silkFanBackdrop = DecoratedBox(
  decoration: BoxDecoration(
    gradient: SweepGradient(
      center: Alignment(1.6, 0),
      endAngle: math.pi / 24,
      tileMode: TileMode.mirror,
      colors: [Color(0x190C0118), Color(0x00FFCCBA), Color(0x0DFFCCBA)],
      stops: [0, .65, 1],
    ),
  ),
);
const afterglowBackdrop = RepaintBoundary(
  child: CustomPaint(painter: _Afterglow()),
);
const prismBackdrop = RepaintBoundary(child: CustomPaint(painter: _Prism()));

class _Reel extends CustomPainter {
  const _Reel();

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    const drum = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color(0xFF08171D),
        Color(0xFF0F3135),
        Color(0xFF154341),
        Color(0xFF0C292C),
        Color(0xFF051219),
      ],
      stops: [0, .34, .48, .61, 1],
    );
    final paint = Paint()..shader = drum.createShader(bounds);
    canvas.drawRect(bounds, paint);
    if (size.height < 160) return;
    paint
      ..shader = null
      ..strokeWidth = 1;
    // Compress the dial marks towards the ends of the roll.
    final half = size.height / 2;
    for (var i = -16; i <= 16; i++) {
      final angle = i * math.pi / 36;
      final y = half + .74 * half * math.sin(angle);
      final length = i % 4 == 0 ? 10.0 : 5.0;
      final alpha = (i == 0 ? .85 : .28) * math.cos(angle);
      paint.color = const Color(0xFF88FFDC).withValues(alpha: alpha);
      canvas.drawLine(Offset(0, y), Offset(length, y), paint);
      canvas.drawLine(
        Offset(size.width - length, y),
        Offset(size.width, y),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Reel oldDelegate) => false;
}

class _PerspectiveGrid extends CustomPainter {
  const _PerspectiveGrid();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final horizon = Offset(.72 * w, .65 * h);
    final grid = Path();
    for (var i = -10; i <= 10; i++) {
      grid.moveTo(horizon.dx, horizon.dy);
      grid.lineTo(horizon.dx + i * w * .16, h);
    }
    for (var i = 1; i < 12; i++) {
      final y = horizon.dy + .35 * h / (1 + .26 * i);
      grid.moveTo(0, y);
      grid.lineTo(w, y);
    }
    const fade = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0x00F6FA83), Color(0x24F6FA83), Color(0x04F6FA83)],
      stops: [.71, .92, 1],
    );
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawPath(
      grid,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8
        ..shader = fade.createShader(Offset.zero & size),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PerspectiveGrid oldDelegate) => false;
}

class _Afterglow extends CustomPainter {
  const _Afterglow();

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    // Leave the sun above the song title on short portrait stages. Keep
    // the original framing in thumbnails and wide, single-row players.
    final w = size.width;
    final portrait = w < 528 && size.height >= 300;
    final water = size.height < 445 ? 150.0 : 200.0;
    final horizon = portrait
        ? math.min(size.height * .7, size.height - water)
        : size.height * .7;
    final h = horizon / .7;
    final sun = Offset(w * .72, horizon - size.shortestSide * .032);
    final radius = size.shortestSide * .042;
    const dusk = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color(0xFF151730),
        Color(0xFF412941),
        Color(0xFF844452),
        Color(0xFFF99667),
        Color(0xFF823F50),
        Color(0xFF211B33),
        Color(0xFF141326),
      ],
      stops: [0, .43, .62, .7, .701, .83, 1],
    );
    final paint = Paint()
      ..shader = dusk.createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawRect(bounds, paint);
    const glow = RadialGradient(
      colors: [Color(0xD9FFD790), Color(0x66FF8852), Color(0x00FF7853)],
      stops: [0, .27, 1],
    );
    final sky = Rect.fromLTWH(0, 0, w, horizon);
    canvas.save();
    canvas.clipRect(sky);
    canvas.drawRect(
      sky,
      paint
        ..shader = glow.createShader(
          Rect.fromCircle(center: sun, radius: radius * 5),
        ),
    );
    paint
      ..shader = null
      ..color = const Color(0xFFFFEDBA);
    canvas.drawCircle(sun, radius, paint);
    // Two headlands at different depths break up the line of the horizon.
    canvas.drawPath(
      Path()
        ..moveTo(0, .62 * h)
        ..cubicTo(.24 * w, .65 * h, .22 * w, .69 * h, .59 * w, horizon)
        ..lineTo(0, horizon),
      paint..color = const Color(0xAA733D51),
    );
    canvas.drawPath(
      Path()
        ..moveTo(0, .66 * h)
        ..quadraticBezierTo(.1 * w, .69 * h, .31 * w, horizon)
        ..lineTo(0, horizon)
        ..moveTo(w, .65 * h)
        ..quadraticBezierTo(.94 * w, .68 * h, .8 * w, horizon)
        ..lineTo(w, horizon),
      paint..color = const Color(0xFF563248),
    );
    canvas.restore();

    // Reflections widen and separate towards the viewer.
    final random = math.Random(72);
    for (var i = 0; i < 110; i++) {
      final t = i / 110;
      final y = horizon + .26 * h * t * t;
      final x = sun.dx + (random.nextDouble() - .5) * radius * (2 + 7 * t);
      final length = (.1 + random.nextDouble()) * radius * (.6 + t);
      paint
        ..color = const Color(0xFFFFCE88).withValues(alpha: .65 * (1 - t))
        ..strokeWidth = math.min(1.5, radius * .09) * (.45 + t);
      canvas.drawLine(Offset(x - length, y), Offset(x + length, y), paint);
    }
  }

  @override
  bool shouldRepaint(_Afterglow oldDelegate) => false;
}

class _Prism extends CustomPainter {
  const _Prism();

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final paint = Paint();
    // Each face has one sharp refracting edge. Leave the centre dark for
    // the active line and let the camera strokes cross the stationary faces.
    for (final face in const [
      LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF1D2860), Color(0xFF090D23), Color(0xFF381D72)],
        stops: [0, .54, 1],
      ),
      LinearGradient(
        begin: Alignment(-1, -.4),
        end: Alignment(1, .35),
        colors: [
          Color(0x004833F9),
          Color(0x713635EC),
          Color(0x8065F6FF),
          Color(0x406896FF),
          Color(0x002549AB),
        ],
        stops: [0, .12, .16, .162, .33],
      ),
      LinearGradient(
        begin: Alignment(-1, -.65),
        end: Alignment(1, .8),
        colors: [
          Color(0x00434CFF),
          Color(0x672F65FF),
          Color(0xBC88DEFF),
          Color(0x6D7556FF),
          Color(0x003E10EF),
        ],
        stops: [.63, .789, .79, .805, 1],
      ),
      LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [
          Color(0x002CB4FF),
          Color(0x552CB4FF),
          Color(0x007753FF),
          Color(0x004458FF),
          Color(0x668352FF),
          Color(0xA4EDBBFF),
          Color(0x00644DFB),
        ],
        stops: [0, .185, .186, .68, .84, .849, .85],
      ),
    ]) {
      canvas.drawRect(bounds, paint..shader = face.createShader(bounds));
    }
  }

  @override
  bool shouldRepaint(_Prism oldDelegate) => false;
}
