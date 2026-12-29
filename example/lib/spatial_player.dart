// @dart=3.8

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'demo_presets.dart';
import 'example_presets.dart';
import 'lyric_sizing.dart';
import 'mist_backdrop.dart';
import 'playback_controls.dart';
import 'studio_localizations.dart';

// Only the player knows when the track has ended. Retract the strokes in
// both layouts without changing the draft or the user's line toggle.
LyricCamera playbackCamera(LyricPreset preset, bool completed) =>
    completed && preset.hasCamera
    ? preset.effects.camera.copyWith(showLines: false)
    : preset.effects.camera;

class MistPaletteButton extends StatelessWidget {
  const MistPaletteButton({
    super.key,
    required this.jade,
    required this.onPressed,
  });

  final bool jade;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    key: const ValueKey('mist-palette'),
    tooltip: jade
        ? context.tr('Switch to violet mist', '切换到紫雾')
        : context.tr('Switch to jade with a light beam', '切换到青绿光束'),
    color: jade ? mistJade : ExamplePresets.mist.text.activeTextStyle.color,
    onPressed: onPressed,
    icon: const Icon(Icons.palette_outlined),
  );
}

/// An immersive stage for the spatial camera and Mist.
class SpatialPlayer extends StatelessWidget {
  const SpatialPlayer({
    super.key,
    this.lyricViewKey,
    required this.controller,
    required this.demo,
    required this.preset,
    required this.playback,
    required this.onExit,
    required this.onToggleLines,
    required this.onToggleMist,
    this.completed = false,
    this.coverAsset,
    this.onLineTap,
  });

  final Key? lyricViewKey;
  final LyricController controller;
  final DemoPreset demo;
  final LyricPreset preset;
  final Widget playback;
  final VoidCallback onExit;
  final VoidCallback onToggleLines;
  final VoidCallback onToggleMist;
  final bool completed;
  final String? coverAsset;
  final ValueChanged<LyricLineDetails>? onLineTap;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final safe = MediaQuery.paddingOf(context);
    final compact = size.height < 480;
    final margin = compact ? 4.0 : 16.0;
    final width =
        size.width - safe.horizontal - 2 * PlaybackControls.immersiveInset;
    final singleRow = PlaybackControls.singleRow(width, compact: compact);
    // Keep the Mist transport near the lower quarter of a tall phone,
    // giving the space back to lyrics on shorter and landscape screens.
    final extra = demo.isMist && !singleRow
        ? ((size.height - safe.vertical - 560) * .2).clamp(0.0, 56.0)
        : 0.0;
    final bottom = compact ? 4.0 : 20.0 + extra;
    // Reserve the header and transport with 8px breathing room. In-flight
    // lyrics still pass behind the controls to the screen edges.
    final padding = preset.layout.padding
        .resolve(Directionality.of(context))
        .copyWith(
          top: math.max(safe.top, margin) + 56,
          bottom:
              math.max(safe.bottom, margin) +
              bottom +
              PlaybackControls.cameraInset(context, width, compact: compact),
        );
    final lines = preset.effects.camera.showLines;
    final jade = demo.usesJade(preset);
    final readingSize = Size(size.width, size.height - padding.vertical);
    final controls = SafeArea(
      minimum: EdgeInsets.symmetric(vertical: margin),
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
                  icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30),
                ),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      demo.isMist
                          ? context.tr('MIST', '雾光')
                          : context.tr('SPATIAL LYRICS', '空间歌词'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 2.2,
                        color: Colors.white70,
                      ),
                    ),
                  ),
                ),
                if (demo.isMist)
                  MistPaletteButton(jade: jade, onPressed: onToggleMist)
                else
                  IconButton(
                    key: const ValueKey('player-spatial-lines'),
                    tooltip: lines
                        ? context.tr('Hide spatial lines', '隐藏空间线条')
                        : context.tr('Show spatial lines', '显示空间线条'),
                    isSelected: lines,
                    color: lines ? demo.accent : Colors.white54,
                    onPressed: onToggleLines,
                    icon: const Icon(Icons.auto_awesome_outlined),
                    selectedIcon: const Icon(Icons.auto_awesome_rounded),
                  ),
              ],
            ),
          ),
          if (demo.isMist)
            Expanded(
              child: LayoutBuilder(
                builder: (_, constraints) => SpatialOutro(
                  completed: completed,
                  child: LyricView(
                    key: lyricViewKey,
                    controller: controller,
                    preset: fitLyricText(
                      preset,
                      constraints.biggest,
                      mist: true,
                    ),
                    onLineTap: onLineTap,
                  ),
                ),
              ),
            )
          else
            const Spacer(),
          Padding(
            padding: EdgeInsets.fromLTRB(
              PlaybackControls.immersiveInset,
              0,
              PlaybackControls.immersiveInset,
              bottom,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: PlayerPanel(
                demo: demo,
                compact: compact,
                jade: jade,
                immersiveController: controller,
                child: playback,
              ),
            ),
          ),
        ],
      ),
    );
    final theme = ThemeData.dark(useMaterial3: true);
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
          data: theme.copyWith(
            colorScheme: theme.colorScheme.copyWith(
              primary: jade ? mistJade : demo.accent,
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (demo.isMist)
                MistBackdrop(controller: controller, jade: jade)
              else ...[
                demo.backdrop ??
                    SpatialSky(coverAsset: coverAsset, completed: completed),
                SpatialOutro(
                  completed: completed,
                  child: LyricView(
                    key: lyricViewKey,
                    controller: controller,
                    preset: fitLyricText(preset, readingSize).copyWith(
                      layout: preset.layout.copyWith(padding: padding),
                      effects: preset.effects.copyWith(
                        camera: playbackCamera(preset, completed),
                      ),
                    ),
                    onLineTap: onLineTap,
                  ),
                ),
                SpatialSky.shade,
              ],
              controls,
            ],
          ),
        ),
      ),
    );
  }
}

/// Some tracks end before the last timed word has had time to leave.
/// Fade the remaining scene on completion, keeping the controls available.
class SpatialOutro extends StatelessWidget {
  const SpatialOutro({super.key, required this.completed, required this.child});
  final bool completed;
  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: completed,
    child: AnimatedOpacity(
      opacity: completed ? 0 : 1,
      duration: completed && !MediaQuery.disableAnimationsOf(context)
          ? const Duration(milliseconds: 900)
          : Duration.zero,
      curve: Curves.easeInOut,
      child: child,
    ),
  );
}

/// Keep the sky and artwork independent of camera and transport repaints.
class SpatialSky extends StatelessWidget {
  const SpatialSky({super.key, this.coverAsset, this.completed = false});
  final String? coverAsset;
  final bool completed;

  // Apply the same contrast gradient in Studio and behind the player controls.
  static const shade = IgnorePointer(
    child: DecoratedBox(
      decoration: BoxDecoration(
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
    ),
  );

  // Boost the cover's chroma, compress whites and tint the shadows indigo.
  // dart format off
  static const _tint = ColorFilter.matrix([
     2.3, -1.5,  -.3, 0,  0,
    -.72, 1.25, -.17, 0,  0,
     -.1, -.85, 1.46, 0, 20,
       0,    0,    0, 1,  0,
  ]);
  // dart format on

  @override
  Widget build(BuildContext context) {
    final asset = coverAsset;
    final light = asset == null
        ? null
        : DecoratedBox(
            key: ValueKey(asset),
            decoration: BoxDecoration(
              image: DecorationImage(
                // Interpolate a few broad patches of cover color directly
                // on the canvas, without a full-screen blur or pixel readback.
                image: ResizeImage(AssetImage(asset), width: 4, height: 4),
                fit: BoxFit.fill,
                filterQuality: FilterQuality.high,
                colorFilter: _tint,
                opacity: .7,
                onError: (_, _) {}, // Leave the default sky visible.
              ),
            ),
            child: const SizedBox.expand(),
          );
    final reduced = MediaQuery.disableAnimationsOf(context);
    const stars = RepaintBoundary(child: CustomPaint(painter: _StarsPainter()));
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(
            painter: const _SkyPainter(),
            child: reduced
                ? light
                : AnimatedSwitcher(
                    duration: const Duration(milliseconds: 650),
                    switchInCurve: Curves.easeInOut,
                    switchOutCurve: Curves.easeInOut,
                    child: light,
                  ),
          ),
          Positioned.fill(
            left: -20,
            right: -20,
            top: -20,
            bottom: -20,
            child: completed && !reduced
                ? const _StarDrift(child: stars)
                : stars,
          ),
        ],
      ),
    );
  }
}

/// Move a cached star layer without repainting the sky or sampling the player.
class _StarDrift extends StatefulWidget {
  const _StarDrift({required this.child});
  final Widget child;

  @override
  State<_StarDrift> createState() => _StarDriftState();
}

class _StarDriftState extends State<_StarDrift>
    with SingleTickerProviderStateMixin {
  late final _orbit = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 22),
  )..repeat();

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _orbit,
    child: widget.child,
    builder: (_, child) {
      final angle = _orbit.value * 2 * math.pi;
      return Transform.translate(
        offset: Offset(16 * math.sin(angle), 9 * (math.cos(angle) - 1)),
        child: child,
      );
    },
  );

  @override
  void dispose() {
    _orbit.dispose();
    super.dispose();
  }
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
  }

  @override
  bool shouldRepaint(_SkyPainter oldDelegate) => false;
}

class _StarsPainter extends CustomPainter {
  const _StarsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(43);
    final paint = Paint();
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
  bool shouldRepaint(_StarsPainter oldDelegate) => false;
}
