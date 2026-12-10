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

/// Tombol mic besar ala GoPrep: membesar saat mendengar/berbicara,
/// ikon berubah volume_up pas tutor ngomong.
class MicButton extends StatelessWidget {
  final bool listening;
  final bool speaking;
  final bool busy;
  final VoidCallback onTap;

  const MicButton({
    super.key,
    required this.listening,
    required this.speaking,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final active = listening || speaking;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 1, end: active ? 1.1 : 1),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutBack,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: Pulse(
        duration: const Duration(milliseconds: 700),
        minOpacity: active ? 0.6 : 1,
        child: Material(
          color: listening
              ? scheme.error
              : (speaking ? scheme.tertiary : scheme.primary),
          shape: const CircleBorder(),
          elevation: 4,
          shadowColor: scheme.primary.withValues(alpha: 0.4),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: busy ? null : onTap,
            child: SizedBox(
              width: 96,
              height: 96,
              child: Icon(
                speaking
                    ? Icons.volume_up_rounded
                    : listening
                    ? Icons.mic_rounded
                    : Icons.mic_none_rounded,
                color: Colors.white,
                size: 44,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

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

/// Ekspresi wajah robot tutor (dipakai tab Belajar Bahasa).
enum RobotMood {
  /// Diam / idle — senyum santai.
  idle,

  /// Sedang berpikir (AI streaming).
  thinking,

  /// Sedang mendengarkan user.
  listening,

  /// Sedang ngomong — mulut bergerak mengikuti ritme bicara.
  speaking,

  /// Kaget / wow (kata seru terdeteksi).
  wow,

  /// Senang / memuji.
  happy,
}

/// Avatar robot dengan ekspresi wajah yang berubah mengikuti status.
///
/// Digambar pakai CustomPaint: kepala membulat, antena, mata & mulut
/// berubah bentuk per mood. Saat [mood] == speaking, mulut beranimasi
/// buka-tutup memakai animasi berulang.
class RobotAvatar extends StatefulWidget {
  final RobotMood mood;
  final Color? color;
  final double size;

  const RobotAvatar({
    super.key,
    this.mood = RobotMood.idle,
    this.color,
    this.size = 120,
  });

  @override
  State<RobotAvatar> createState() => _RobotAvatarState();
}

class _RobotAvatarState extends State<RobotAvatar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );

  @override
  void didUpdateWidget(RobotAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.mood == RobotMood.speaking && !_c.isAnimating) {
      _c.repeat(reverse: true);
    } else if (widget.mood != RobotMood.speaking && _c.isAnimating) {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? Theme.of(context).colorScheme.primary;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => CustomPaint(
        size: Size(widget.size, widget.size),
        painter: _RobotPainter(
          mood: widget.mood,
          color: color,
          mouthOpen: widget.mood == RobotMood.speaking ? _c.value : 0,
          blink: widget.mood == RobotMood.thinking ? _c.value : 0,
        ),
      ),
    );
  }
}

class _RobotPainter extends CustomPainter {
  final RobotMood mood;
  final Color color;
  final double mouthOpen; // 0..1 (animasi bicara)
  final double blink; // 0..1 (kedipan mata saat berpikir)

  _RobotPainter({
    required this.mood,
    required this.color,
    required this.mouthOpen,
    required this.blink,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;

    final dark = Color.lerp(color, const Color(0xFF101418), 0.35)!;
    final light = Color.lerp(color, Colors.white, 0.25)!;

    // Bayangan lantai.
    final shadowPaint = Paint()..color = Colors.black.withValues(alpha: 0.18);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, h * 0.94),
        width: w * 0.52,
        height: h * 0.07,
      ),
      shadowPaint,
    );

    // Antena.
    final stemPaint = Paint()
      ..color = dark
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.045
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(cx, h * 0.30), Offset(cx, h * 0.16), stemPaint);
    final bobbleColor = mood == RobotMood.speaking
        ? Colors.greenAccent
        : mood == RobotMood.listening
        ? Colors.orangeAccent
        : light;
    canvas.drawCircle(
      Offset(cx, h * 0.12),
      w * 0.055,
      Paint()..color = bobbleColor,
    );

    // Kepala (kotak membulat).
    final headRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.16, h * 0.28, w * 0.68, h * 0.56),
      Radius.circular(w * 0.16),
    );
    final headPaint = Paint()..color = color;
    canvas.drawRRect(headRect, headPaint);
    // Kilau atas.
    final gloss = Paint()..color = Colors.white.withValues(alpha: 0.22);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.22, h * 0.33, w * 0.56, h * 0.14),
        Radius.circular(w * 0.07),
      ),
      gloss,
    );

    // Telinga / ear-muffs.
    final earPaint = Paint()..color = dark;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.08, h * 0.48, w * 0.09, h * 0.18),
        Radius.circular(w * 0.04),
      ),
      earPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.83, h * 0.48, w * 0.09, h * 0.18),
        Radius.circular(w * 0.04),
      ),
      earPaint,
    );

    // Layar wajah.
    final faceRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.24, h * 0.37, w * 0.52, h * 0.38),
      Radius.circular(w * 0.10),
    );
    canvas.drawRRect(faceRect, Paint()..color = const Color(0xFF101418));

    final eyeY = h * 0.52;
    final eyeL = Offset(w * 0.40, eyeY);
    final eyeR = Offset(w * 0.60, eyeY);
    final eyePaint = Paint()
      ..color = mood == RobotMood.wow
          ? Colors.amberAccent
          : const Color(0xFF7CF2FF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.035
      ..strokeCap = StrokeCap.round;

    void drawEye(Offset c) {
      switch (mood) {
        case RobotMood.happy:
          // Mata bahagia: busur ke atas (∩)
          final p = Path()
            ..moveTo(c.dx - w * 0.045, c.dy + h * 0.01)
            ..quadraticBezierTo(
              c.dx,
              c.dy - h * 0.055,
              c.dx + w * 0.045,
              c.dy + h * 0.01,
            );
          canvas.drawPath(p, eyePaint);
          break;
        case RobotMood.thinking:
          // Mata menyipit bolak-balik (kedip perlahan)
          final open = 1 - (blink * 0.7);
          final ry = h * 0.028 * open + 0.002;
          canvas.drawOval(
            Rect.fromCenter(center: c, width: w * 0.07, height: ry * 2),
            Paint()..color = eyePaint.color,
          );
          break;
        case RobotMood.wow:
          canvas.drawCircle(c, w * 0.032, Paint()..color = eyePaint.color);
          break;
        case RobotMood.listening:
          // Mata fokus: titik agak besar dengan kilau
          canvas.drawCircle(c, w * 0.034, Paint()..color = eyePaint.color);
          canvas.drawCircle(
            Offset(c.dx - w * 0.01, c.dy - h * 0.012),
            w * 0.01,
            Paint()..color = Colors.white,
          );
          break;
        default:
          // Idle / speaking: mata bulat lembut
          canvas.drawCircle(c, w * 0.028, Paint()..color = eyePaint.color);
          canvas.drawCircle(
            Offset(c.dx - w * 0.008, c.dy - h * 0.01),
            w * 0.008,
            Paint()..color = Colors.white,
          );
          break;
      }
    }

    drawEye(eyeL);
    drawEye(eyeR);

    // Alis untuk mood wow / thinking.
    if (mood == RobotMood.wow || mood == RobotMood.thinking) {
      final browPaint = Paint()
        ..color = eyePaint.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.022
        ..strokeCap = StrokeCap.round;
      final dy = mood == RobotMood.wow ? eyeY - h * 0.075 : eyeY - h * 0.06;
      for (final ex in [eyeL.dx, eyeR.dx]) {
        final p = Path()
          ..moveTo(ex - w * 0.04, dy)
          ..lineTo(ex + w * 0.04, dy - h * 0.008);
        canvas.drawPath(p, browPaint);
      }
    }

    // Mulut.
    final mouthY = h * 0.66;
    final mouthPaint = Paint()
      ..color = const Color(0xFF7CF2FF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.032
      ..strokeCap = StrokeCap.round;
    switch (mood) {
      case RobotMood.speaking:
        // Buka-tutup mengikuti animasi bicara.
        final openH = (0.012 + mouthOpen * 0.035) * h;
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(cx, mouthY),
            width: w * 0.16,
            height: openH * 2,
          ),
          Paint()..color = mouthPaint.color,
        );
        break;
      case RobotMood.wow:
        canvas.drawCircle(
          Offset(cx, mouthY),
          w * 0.038,
          Paint()..color = Colors.amberAccent,
        );
        break;
      case RobotMood.happy:
        final p = Path()
          ..moveTo(cx - w * 0.09, mouthY - h * 0.015)
          ..quadraticBezierTo(
            cx,
            mouthY + h * 0.05,
            cx + w * 0.09,
            mouthY - h * 0.015,
          );
        canvas.drawPath(p, mouthPaint);
        break;
      case RobotMood.listening:
        canvas.drawCircle(
          Offset(cx, mouthY),
          w * 0.02,
          Paint()..color = mouthPaint.color,
        );
        break;
      case RobotMood.thinking:
        // Mulut miring: lagi mikir.
        final p = Path()
          ..moveTo(cx - w * 0.07, mouthY + h * 0.012)
          ..lineTo(cx + w * 0.07, mouthY - h * 0.012);
        canvas.drawPath(p, mouthPaint);
        break;
      case RobotMood.idle:
        final p = Path()
          ..moveTo(cx - w * 0.075, mouthY)
          ..quadraticBezierTo(cx, mouthY + h * 0.035, cx + w * 0.075, mouthY);
        canvas.drawPath(p, mouthPaint);
        break;
    }

    // Pipi merona untuk mood senang.
    if (mood == RobotMood.happy || mood == RobotMood.speaking) {
      final blush = Paint()..color = Colors.pinkAccent.withValues(alpha: 0.35);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(w * 0.30, h * 0.62),
          width: w * 0.09,
          height: h * 0.045,
        ),
        blush,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(w * 0.70, h * 0.62),
          width: w * 0.09,
          height: h * 0.045,
        ),
        blush,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RobotPainter oldDelegate) =>
      oldDelegate.mood != mood ||
      oldDelegate.color != color ||
      oldDelegate.mouthOpen != mouthOpen ||
      oldDelegate.blink != blink;
}
