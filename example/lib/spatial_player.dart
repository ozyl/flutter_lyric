// @dart=3.8

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'studio_localizations.dart';

/// The player owns the screen. LyricView supplies one synchronized scene
/// with a small, independently clipped lyric viewport inside it.
class SpatialPlayer extends StatelessWidget {
  const SpatialPlayer({
    super.key,
    required this.controller,
    required this.preset,
    required this.playback,
    required this.onExit,
    required this.onToggleLines,
    this.onLineTap,
  });

  final LyricController controller;
  final LyricPreset preset;
  final Widget playback;
  final VoidCallback onExit;
  final VoidCallback onToggleLines;
  final ValueChanged<LyricLineDetails>? onLineTap;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).height < 480;
    final lines = preset.camera.showLines;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) onExit();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light.copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.transparent,
        ),
        child: Theme(
          data: ThemeData.dark(useMaterial3: true),
          child: Stack(
            fit: StackFit.expand,
            children: [
              const SpatialSky(),
              LyricView(
                controller: controller,
                preset: preset,
                onLineTap: onLineTap,
                sceneBuilder: (context, lyrics) => DecoratedBox(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x75061122),
                        Colors.transparent,
                        Colors.transparent,
                        Color(0xD9061122),
                      ],
                      stops: [0, .2, .62, 1],
                    ),
                  ),
                  child: SafeArea(
                    minimum: EdgeInsets.symmetric(vertical: compact ? 4 : 16),
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              IconButton(
                                key: const ValueKey('exit-spatial-player'),
                                tooltip: context.tr('Back to Studio', '返回工作室'),
                                onPressed: onExit,
                                icon: const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 30,
                                ),
                              ),
                              Text(
                                context.tr('SPATIAL LYRICS', '空间歌词'),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 2.2,
                                  color: Colors.white70,
                                ),
                              ),
                              IconButton(
                                key: const ValueKey('player-spatial-lines'),
                                tooltip: lines
                                    ? context.tr('Hide spatial lines', '隐藏空间线条')
                                    : context.tr(
                                        'Show spatial lines',
                                        '显示空间线条',
                                      ),
                                isSelected: lines,
                                color: lines
                                    ? const Color(0xFFB3F5EF)
                                    : Colors.white54,
                                onPressed: onToggleLines,
                                icon: const Icon(Icons.auto_awesome_outlined),
                                selectedIcon: const Icon(
                                  Icons.auto_awesome_rounded,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 840),
                            child: lyrics,
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            24,
                            0,
                            24,
                            compact ? 4 : 20,
                          ),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 720),
                            child: playback,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Paint the stationary sky once, independently of the camera and transport.
class SpatialSky extends StatelessWidget {
  const SpatialSky({super.key});

  @override
  Widget build(BuildContext context) =>
      const RepaintBoundary(child: CustomPaint(painter: _SkyPainter()));
}

class _SkyPainter extends CustomPainter {
  const _SkyPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final paint = Paint();
    canvas.drawRect(bounds, paint..color = const Color(0xFF081325));
    for (final light in const [
      RadialGradient(
        center: Alignment(-.95, -.55),
        radius: 1.05,
        colors: [Color(0xFF176276), Color(0x00176276)],
      ),
      RadialGradient(
        center: Alignment(.95, .3),
        radius: 1.05,
        colors: [Color(0xD549428A), Color(0x0049428A)],
      ),
    ]) {
      canvas.drawRect(bounds, paint..shader = light.createShader(bounds));
    }
    final random = math.Random(43);
    paint.shader = null;
    for (var i = 0; i < size.width * size.height / 3400; i++) {
      final point = Offset(
        random.nextDouble() * size.width,
        random.nextDouble() * size.height,
      );
      final light = random.nextDouble();
      paint.color = Colors.white.withValues(alpha: .09 + light * .38);
      canvas.drawCircle(point, .35 + light * .65, paint);
    }
  }

  @override
  bool shouldRepaint(_SkyPainter oldDelegate) => false;
}
