import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Animasi masuk: geser ke atas + fade, opsional jeda (untuk efek berjenjang).
class SlideFadeIn extends StatelessWidget {
  final bool animate;
  final Duration delay;
  final Duration duration;
  final double offset;
  final Widget child;

  const SlideFadeIn({
    super.key,
    this.animate = true,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 380),
    this.offset = 14,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    if (!animate) return child;
    final total = duration + delay;
    final begin = total.inMilliseconds <= 0
        ? 0.0
        : delay.inMilliseconds / total.inMilliseconds;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: total,
      curve: Interval(begin, 1.0, curve: Curves.easeOutCubic),
      builder: (context, t, child) {
        final v = t.clamp(0.0, 1.0);
        return Opacity(
          opacity: v,
          child: Transform.translate(
            offset: Offset(0, (1 - v) * offset),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

/// Tekan-lepas: mengecil sedikit saat disentuh (mikro-interaksi tombol).
class PressScale extends StatefulWidget {
  final Widget child;
  final double scaleTo;
  final Duration duration;

  const PressScale({
    super.key,
    required this.child,
    this.scaleTo = 0.94,
    this.duration = const Duration(milliseconds: 110),
  });

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    // Listener (bukan GestureDetector) supaya tap tetap diteruskan ke anak.
    return Listener(
      onPointerDown: (_) => setState(() => _down = true),
      onPointerUp: (_) => setState(() => _down = false),
      onPointerCancel: (_) => setState(() => _down = false),
      child: AnimatedScale(
        scale: _down ? widget.scaleTo : 1.0,
        duration: widget.duration,
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// Denyut halus (opacity + skala) untuk menandai status "sedang berjalan".
class Pulse extends StatefulWidget {
  final Widget child;
  final Duration duration;
  final double minOpacity;

  const Pulse({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 1100),
    this.minOpacity = 0.45,
  });

  @override
  State<Pulse> createState() => _PulseState();
}

class _PulseState extends State<Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.duration,
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final t = Curves.easeInOut.transform(_c.value);
        return Opacity(
          opacity: widget.minOpacity + (1 - widget.minOpacity) * t,
          child: Transform.scale(scale: 0.94 + 0.06 * t, child: child),
        );
      },
      child: widget.child,
    );
  }
}

/// Tiga titik memantul — indikator "AI sedang berpikir".
class TypingDots extends StatefulWidget {
  final Color? color;
  final double size;

  const TypingDots({super.key, this.color, this.size = 7});

  @override
  State<TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 950),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _dot(int i, Color color) {
    const window = 0.6;
    final start = i * 0.2;
    final v0 = _c.value;
    final local = (v0 >= start && v0 <= start + window)
        ? (v0 - start) / window
        : 0.0;
    final v = math.sin(math.pi * local);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: widget.size * 0.3),
      child: Transform.translate(
        offset: Offset(0, -widget.size * 0.85 * v),
        child: Opacity(
          opacity: 0.32 + 0.68 * v,
          child: Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? Theme.of(context).colorScheme.primary;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [for (var i = 0; i < 3; i++) _dot(i, color)],
      ),
    );
  }
}
