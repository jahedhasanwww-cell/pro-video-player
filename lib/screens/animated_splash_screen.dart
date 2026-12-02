import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

class AnimatedSplashScreen extends StatefulWidget {
  final String versionName;
  final VoidCallback onFinished;

  const AnimatedSplashScreen({
    super.key,
    required this.versionName,
    required this.onFinished,
  });

  @override
  State<AnimatedSplashScreen> createState() => _AnimatedSplashScreenState();
}

class _AnimatedSplashScreenState extends State<AnimatedSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _cyanProgress;
  late final Animation<double> _purpleProgress;
  late final Animation<double> _magentaProgress;
  late final Animation<double> _logoOpacity;
  late final Animation<double> _logoScale;
  late final Animation<double> _titleOpacity;
  late final Animation<double> _screenFadeOut;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2250),
    );

    _cyanProgress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.05, 0.24, curve: Curves.easeInOutCubic),
    );
    _purpleProgress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.22, 0.38, curve: Curves.easeInOutCubic),
    );
    _magentaProgress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.36, 0.54, curve: Curves.easeInOutCubic),
    );

    _logoOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.46, 0.68, curve: Curves.easeOut),
    );
    _logoScale = Tween<double>(begin: 0.84, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.46, 0.74, curve: Curves.elasticOut),
      ),
    );

    _titleOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.52, 0.76, curve: Curves.easeIn),
    );

    _screenFadeOut = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.84, 1.0, curve: Curves.easeInOut),
      ),
    );

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && !_completed) {
        _completed = true;
        widget.onFinished();
      }
    });

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final canvasFade = (1.0 - (_logoOpacity.value * 0.88)).clamp(0.0, 1.0);
        return Opacity(
          opacity: _screenFadeOut.value.clamp(0.0, 1.0),
          child: Container(
            color: const Color(0xFF1B1F22),
            width: double.infinity,
            height: double.infinity,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 310,
                  height: 310,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        const Color(0xFF00F0FF).withValues(alpha: 0.16),
                        const Color(0xFF9C27B0).withValues(alpha: 0.14),
                        const Color(0xFFFF00E5).withValues(alpha: 0.08),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 184,
                      height: 184,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Opacity(
                            opacity: canvasFade,
                            child: CustomPaint(
                              size: const Size(164, 164),
                              painter: _NeonRibbonPathPainter(
                                cyanProgress: _cyanProgress.value,
                                purpleProgress: _purpleProgress.value,
                                magentaProgress: _magentaProgress.value,
                              ),
                            ),
                          ),
                          Opacity(
                            opacity: _logoOpacity.value.clamp(0.0, 1.0),
                            child: Transform.scale(
                              scale: math.max(0.1, _logoScale.value),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(36),
                                child: Image.asset(
                                  'assets/images/logo_neon_ribbon.png',
                                  width: 168,
                                  height: 168,
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    Opacity(
                      opacity: _titleOpacity.value.clamp(0.0, 1.0),
                      child: ShaderMask(
                        shaderCallback: (bounds) => const LinearGradient(
                          colors: [
                            Color(0xFF00F0FF),
                            Color(0xFFA855F7),
                            Color(0xFFFF00E5),
                          ],
                        ).createShader(bounds),
                        child: const Text(
                          'PRO VIDEO PLAYER',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 2.0,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Opacity(
                      opacity: (_titleOpacity.value * 0.78).clamp(0.0, 1.0),
                      child: Text(
                        'Flutter • HLS • DASH • PiP • v${widget.versionName}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFFB0B8C4),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _NeonRibbonPathPainter extends CustomPainter {
  final double cyanProgress;
  final double purpleProgress;
  final double magentaProgress;

  _NeonRibbonPathPainter({
    required this.cyanProgress,
    required this.purpleProgress,
    required this.magentaProgress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final strokeW = w * 0.085;

    final topLeft = Offset(w * 0.24, h * 0.16);
    final bottomLeft = Offset(w * 0.24, h * 0.84);
    final midRight = Offset(w * 0.84, h * 0.50);

    final innerTop = Offset(w * 0.36, h * 0.30);
    final innerBottom = Offset(w * 0.36, h * 0.70);
    final innerRight = Offset(w * 0.67, h * 0.50);

    void drawAnimatedPath(Path path, double progress, List<Color> colors, Offset start, Offset end) {
      if (progress <= 0) return;
      final metrics = path.computeMetrics().toList();
      if (metrics.isEmpty) return;

      final totalLength = metrics.fold<double>(0, (sum, m) => sum + m.length);
      double targetLength = totalLength * progress;

      final paint = Paint()
        ..shader = ui.Gradient.linear(start, end, colors)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeW
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      for (final metric in metrics) {
        if (targetLength <= 0) break;
        final extractLen = math.min(targetLength, metric.length);
        final segment = metric.extractPath(0, extractLen, startWithMoveTo: true);
        canvas.drawPath(segment, paint);
        targetLength -= extractLen;
      }
    }

    final path1 = Path()
      ..moveTo(bottomLeft.dx, bottomLeft.dy)
      ..lineTo(topLeft.dx, topLeft.dy)
      ..lineTo(midRight.dx, midRight.dy);
    drawAnimatedPath(
      path1,
      cyanProgress,
      const [Color(0xFF00F0FF), Color(0xFF3A7BFF), Color(0xFF7B2FFF)],
      topLeft,
      midRight,
    );

    final path2 = Path()
      ..moveTo(innerTop.dx, innerTop.dy)
      ..lineTo(innerBottom.dx, innerBottom.dy)
      ..lineTo(innerRight.dx, innerRight.dy)
      ..close();
    drawAnimatedPath(
      path2,
      purpleProgress,
      const [Color(0xFF6A1BFF), Color(0xFFB624FF)],
      innerTop,
      innerBottom,
    );

    final path3 = Path()
      ..moveTo(midRight.dx, midRight.dy)
      ..lineTo(bottomLeft.dx, bottomLeft.dy)
      ..lineTo(innerTop.dx, innerTop.dy);
    drawAnimatedPath(
      path3,
      magentaProgress,
      const [Color(0xFFFF00E5), Color(0xFFB026FF), Color(0xFF00E5FF)],
      midRight,
      bottomLeft,
    );
  }

  @override
  bool shouldRepaint(covariant _NeonRibbonPathPainter oldDelegate) {
    return oldDelegate.cyanProgress != cyanProgress ||
        oldDelegate.purpleProgress != purpleProgress ||
        oldDelegate.magentaProgress != magentaProgress;
  }
}
