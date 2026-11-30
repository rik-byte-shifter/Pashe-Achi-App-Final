import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

/// Opening animation similar to Block Your Dopamine: dark full-screen,
/// morphing gradient blobs, bold title reveal, then fade out.
class IntroAnimationScreen extends StatefulWidget {
  final VoidCallback onComplete;

  const IntroAnimationScreen({
    super.key,
    required this.onComplete,
  });

  @override
  State<IntroAnimationScreen> createState() => _IntroAnimationScreenState();
}

class _IntroAnimationScreenState extends State<IntroAnimationScreen>
    with TickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _titleOpacity;
  late Animation<double> _titleScale;
  late Animation<double> _subtitleOpacity;
  late Animation<double> _createdByOpacity;
  late Animation<double> _createdByScale;
  late Animation<double> _screenFadeOut;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4000),
    );

    // Title: little -> big, stay visible 60%, then vanish (smoother curves)
    _titleOpacity = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0, end: 1), weight: 8),
      TweenSequenceItem(tween: ConstantTween(1), weight: 60),
      TweenSequenceItem(tween: Tween(begin: 1, end: 0), weight: 7),
      TweenSequenceItem(tween: ConstantTween(0), weight: 25),
    ]).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));

    _titleScale = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.88, end: 1.0), weight: 8),
      TweenSequenceItem(tween: ConstantTween(1.0), weight: 92),
    ]).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutQuart));

    // Subtitle: appears with title, stays visible 60%, vanishes with title
    _subtitleOpacity = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0, end: 1), weight: 8),
      TweenSequenceItem(tween: ConstantTween(1), weight: 60),
      TweenSequenceItem(tween: Tween(begin: 1, end: 0), weight: 7),
      TweenSequenceItem(tween: ConstantTween(0), weight: 25),
    ]).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));

    // "Created by" – gentle pop-in with scale + opacity
    _createdByOpacity = TweenSequence<double>([
      TweenSequenceItem(tween: ConstantTween(0), weight: 75),
      TweenSequenceItem(tween: Tween(begin: 0, end: 1), weight: 10),
      TweenSequenceItem(tween: ConstantTween(1), weight: 15),
    ]).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));

    _createdByScale = TweenSequence<double>([
      TweenSequenceItem(tween: ConstantTween(0.94), weight: 75),
      TweenSequenceItem(tween: Tween(begin: 0.94, end: 1.0), weight: 10),
      TweenSequenceItem(tween: ConstantTween(1.0), weight: 15),
    ]).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));

    // End: smooth fade out
    _screenFadeOut = TweenSequence<double>([
      TweenSequenceItem(tween: ConstantTween(1), weight: 85),
      TweenSequenceItem(tween: Tween(begin: 1, end: 0), weight: 15),
    ]).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOutCubic));

    _controller.forward().then((_) {
      widget.onComplete();
    });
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
      builder: (context, child) {
        return Opacity(
          opacity: _screenFadeOut.value,
          child: Scaffold(
            backgroundColor: const Color(0xFF0A0A0C),
            body: Stack(
              fit: StackFit.expand,
              children: [
                // Morphing gradient blobs (background)
                _MorphingBlobs(animation: _controller),
                // Subtle vignette – darker edges, softer focus
                IgnorePointer(
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: Alignment.center,
                        radius: 1.2,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.15),
                        ],
                      ),
                    ),
                  ),
                ),
                // Phase 1: PASHE ACHI + Stay safe, stay alert (then vanish)
                SafeArea(
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Opacity(
                          opacity: _titleOpacity.value,
                          child: Transform.scale(
                            scale: _titleScale.value,
                            child: ShaderMask(
                              blendMode: BlendMode.srcATop,
                              shaderCallback: (bounds) => LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  Colors.white,
                                  Colors.white.withValues(alpha: 0.92),
                                ],
                              ).createShader(bounds),
                              child: Text(context.tr('PASHE ACHI'),
                                style: TextStyle(
                                  fontSize: 36,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 6,
                                  color: Colors.white,
                                  shadows: [
                                    Shadow(
                                      color: Color(0x408A2BFF),
                                      blurRadius: 24,
                                      offset: Offset(0, 0),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Opacity(
                          opacity: _subtitleOpacity.value,
                          child: Text(context.tr('Stay safe, stay alert'),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 2,
                              color: Colors.white.withValues(alpha: 0.78),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Phase 2: Created by – centered, gentle scale-in
                Center(
                  child: Opacity(
                    opacity: _createdByOpacity.value,
                    child: Transform.scale(
                      scale: _createdByScale.value,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(context.tr('CREATED BY'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 3,
                              color: Colors.white.withValues(alpha: 0.55),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(context.tr('Ranesh Das Rik'),
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 1.2,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                // Loading bar – refined, subtle glow
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(56, 0, 56, 36),
                      child: Center(
                        child: SizedBox(
                          width: 160,
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final w = constraints.maxWidth * _controller.value.clamp(0.0, 1.0);
                              return Stack(
                                alignment: Alignment.centerLeft,
                                children: [
                                  // Track
                                  Container(
                                    height: 3,
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                                  // Fill with subtle glow
                                  SizedBox(
                                    width: w,
                                    child: Container(
                                      height: 3,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(2),
                                        boxShadow: [
                                          BoxShadow(
                                            color: const Color(0xFF00D1C1).withValues(alpha: 0.5),
                                            blurRadius: 6,
                                            spreadRadius: 0,
                                          ),
                                        ],
                                        gradient: const LinearGradient(
                                          colors: [
                                            Color(0xFF00E5CC),
                                            Color(0xFF00D1C1),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Draws soft morphing blobs with smoother motion and richer gradients.
class _MorphingBlobs extends StatelessWidget {
  final Animation<double> animation;

  const _MorphingBlobs({required this.animation});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final t = animation.value * 2 * math.pi;
        final size = MediaQuery.sizeOf(context);
        // Slower, smoother motion
        final smooth = 0.5 + 0.5 * math.sin(t * 0.4);
        return Stack(
          fit: StackFit.expand,
          children: [
            // Blob 1 – purple, top-left
            Positioned(
              left: size.width * (0.12 + 0.06 * math.sin(t * 0.6)),
              top: size.height * (0.15 + 0.05 * math.cos(t * 0.5)),
              child: Container(
                width: 200 + 20 * smooth,
                height: 200 + 20 * smooth,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    radius: 0.75,
                    colors: [
                      const Color(0xFF8A2BFF).withValues(alpha: 0.4),
                      const Color(0xFF8A2BFF).withValues(alpha: 0.18),
                      const Color(0xFF8A2BFF).withValues(alpha: 0.05),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            // Blob 2 – blue-purple, right
            Positioned(
              right: size.width * (0.02 + 0.05 * math.cos(t * 0.5 + 1)),
              top: size.height * (0.42 + 0.04 * math.sin(t * 0.6)),
              child: Container(
                width: 220 + 18 * (1 - smooth * 0.5),
                height: 220 + 18 * (1 - smooth * 0.5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    radius: 0.7,
                    colors: [
                      const Color(0xFF6B4EAA).withValues(alpha: 0.32),
                      const Color(0xFF6B4EAA).withValues(alpha: 0.12),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            // Blob 3 – soft purple, bottom
            Positioned(
              left: size.width * (0.3 + 0.05 * math.sin(t * 0.5 + 2)),
              bottom: size.height * (0.12 + 0.06 * math.cos(t * 0.6)),
              child: Container(
                width: 240 + 22 * math.cos(t * 0.35),
                height: 240 + 22 * math.cos(t * 0.35),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    radius: 0.72,
                    colors: [
                      const Color(0xFF5E3A9E).withValues(alpha: 0.28),
                      const Color(0xFF5E3A9E).withValues(alpha: 0.08),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
