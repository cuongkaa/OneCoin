import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../utils/ai_persona_provider.dart';
import '../utils/theme_provider.dart';

/// Linh vật Robot AI Mochi vẽ bằng Vector CustomPainter sắc nét với chuyển động lơ lửng
/// và biểu cảm riêng biệt cho 3 Tính cách (Cổ Động Viên • Mẹ Hay Cằn Nhằn • Cố Vấn Thông Thái).
class AiMascotWidget extends StatefulWidget {
  final AiPersona persona;
  final double size;
  final bool animate;
  final VoidCallback? onTap;

  const AiMascotWidget({
    super.key,
    required this.persona,
    this.size = 110,
    this.animate = true,
    this.onTap,
  });

  @override
  State<AiMascotWidget> createState() => _AiMascotWidgetState();
}

class _AiMascotWidgetState extends State<AiMascotWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    );
    if (widget.animate) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant AiMascotWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.animate && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final phase = _controller.value * 2 * math.pi;
          final bobOffset = widget.animate ? math.sin(phase) * 4.5 : 0.0;
          final isBlinking =
              widget.animate && (_controller.value > 0.46 && _controller.value < 0.51);

          return SizedBox(
            width: widget.size,
            height: widget.size,
            child: Transform.translate(
              offset: Offset(0, bobOffset),
              child: CustomPaint(
                painter: _MochiRobotPainter(
                  persona: widget.persona,
                  isBlinking: isBlinking,
                  shadowScale:
                      1.0 - ((bobOffset + 4.5) / 9.0) * 0.16,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _MochiRobotPainter extends CustomPainter {
  final AiPersona persona;
  final bool isBlinking;
  final double shadowScale;

  _MochiRobotPainter({
    required this.persona,
    required this.isBlinking,
    required this.shadowScale,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;

    final Color accent;
    final Color accentLight;
    final Color eyeGlow;

    switch (persona) {
      case AiPersona.cheerleader:
        accent = const Color(0xFFF472B6);
        accentLight = const Color(0xFFFCE7F3);
        eyeGlow = const Color(0xFF7DD3FC);
        break;
      case AiPersona.strictMom:
        accent = const Color(0xFFE56B6F);
        accentLight = const Color(0xFFFFE4E6);
        eyeGlow = const Color(0xFFFCA5A5);
        break;
      case AiPersona.wiseAdvisor:
        accent = const Color(0xFF5BC0CB);
        accentLight = const Color(0xFFDDF4F6);
        eyeGlow = const Color(0xFF67E8F9);
        break;
    }

    // 1. Soft floating ground shadow
    final shadowPaint = Paint()
      ..color = const Color(0xFF3E5C6B).withValues(alpha: 0.12)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, h * 0.93),
        width: w * 0.44 * shadowScale,
        height: h * 0.08 * shadowScale,
      ),
      shadowPaint,
    );

    // 2. Antenna
    final stemPaint = Paint()
      ..color = const Color(0xFF94A3B8)
      ..strokeWidth = w * 0.035
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(cx, h * 0.18),
      Offset(cx, h * 0.09),
      stemPaint,
    );
    final bulbPaint = Paint()
      ..shader = RadialGradient(
        colors: [Colors.white, accent],
        center: const Alignment(-0.3, -0.3),
      ).createShader(
        Rect.fromCircle(center: Offset(cx, h * 0.075), radius: w * 0.055),
      );
    canvas.drawCircle(Offset(cx, h * 0.075), w * 0.055, bulbPaint);

    // 3. Cute floating side arms
    final armPaint = Paint()
      ..shader = LinearGradient(
        colors: [Colors.white, accentLight],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(Rect.fromLTWH(0, h * 0.5, w, h * 0.3));
    final armBorder = Paint()
      ..color = accent.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;

    // Left arm
    canvas.save();
    canvas.translate(w * 0.17, h * 0.63);
    canvas.rotate(persona == AiPersona.cheerleader ? -0.45 : 0.25);
    final leftArmRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: w * 0.11, height: h * 0.20),
      Radius.circular(w * 0.06),
    );
    canvas.drawRRect(leftArmRect, armPaint);
    canvas.drawRRect(leftArmRect, armBorder);
    canvas.restore();

    // Right arm (raises slipper for Strict Mom!)
    canvas.save();
    canvas.translate(w * 0.83, h * 0.61);
    canvas.rotate(persona == AiPersona.strictMom ? -0.65 : -0.25);
    final rightArmRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: w * 0.11, height: h * 0.20),
      Radius.circular(w * 0.06),
    );
    canvas.drawRRect(rightArmRect, armPaint);
    canvas.drawRRect(rightArmRect, armBorder);

    if (persona == AiPersona.strictMom) {
      // Mini coral slipper ("dép") in hand!
      final slipperPaint = Paint()..color = const Color(0xFFEF4444);
      final strapPaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;
      final slipperRect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(w * 0.03, -h * 0.13),
          width: w * 0.13,
          height: h * 0.19,
        ),
        Radius.circular(w * 0.06),
      );
      canvas.drawRRect(slipperRect, slipperPaint);
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(w * 0.03, -h * 0.12),
          width: w * 0.10,
          height: h * 0.08,
        ),
        math.pi,
        math.pi,
        false,
        strapPaint,
      );
    }
    canvas.restore();

    // 4. Lower torso pod (3D glossy capsule)
    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(cx, h * 0.68),
        width: w * 0.48,
        height: h * 0.34,
      ),
      Radius.circular(w * 0.22),
    );
    final bodyPaint = Paint()
      ..shader = LinearGradient(
        colors: [Colors.white, accentLight, accent.withValues(alpha: 0.28)],
        stops: const [0.0, 0.68, 1.0],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(bodyRect.outerRect);
    canvas.drawRRect(bodyRect, bodyPaint);
    canvas.drawRRect(
      bodyRect,
      Paint()
        ..color = accent.withValues(alpha: 0.32)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    // Chest emblem per persona
    if (persona == AiPersona.wiseAdvisor) {
      // Smart blue tie
      final tiePath = Path()
        ..moveTo(cx, h * 0.56)
        ..lineTo(cx - w * 0.04, h * 0.61)
        ..lineTo(cx, h * 0.76)
        ..lineTo(cx + w * 0.04, h * 0.61)
        ..close();
      canvas.drawPath(tiePath, Paint()..color = const Color(0xFF2563EB));
    } else if (persona == AiPersona.cheerleader) {
      // Glowing heart badge
      final badgePaint = Paint()..color = accent.withValues(alpha: 0.85);
      canvas.drawCircle(Offset(cx - w * 0.025, h * 0.65), w * 0.028, badgePaint);
      canvas.drawCircle(Offset(cx + w * 0.025, h * 0.65), w * 0.028, badgePaint);
      final tri = Path()
        ..moveTo(cx - w * 0.052, h * 0.66)
        ..lineTo(cx + w * 0.052, h * 0.66)
        ..lineTo(cx, h * 0.72)
        ..close();
      canvas.drawPath(tri, badgePaint);
    } else {
      // Strict mom apron/coin stripe
      final apronRect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx, h * 0.67),
          width: w * 0.22,
          height: h * 0.12,
        ),
        Radius.circular(w * 0.05),
      );
      canvas.drawRRect(apronRect, Paint()..color = accent.withValues(alpha: 0.25));
    }

    // 5. Ear muffs
    final earPaint = Paint()..color = accent;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(w * 0.16, h * 0.36),
          width: w * 0.08,
          height: h * 0.15,
        ),
        Radius.circular(w * 0.04),
      ),
      earPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(w * 0.84, h * 0.36),
          width: w * 0.08,
          height: h * 0.15,
        ),
        Radius.circular(w * 0.04),
      ),
      earPaint,
    );

    // 6. Rounded 3D Robot Head
    final headRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(cx, h * 0.36),
        width: w * 0.66,
        height: h * 0.39,
      ),
      Radius.circular(w * 0.20),
    );
    final headPaint = Paint()
      ..shader = LinearGradient(
        colors: [Colors.white, const Color(0xFFF8FAFC), accentLight],
        stops: const [0.0, 0.6, 1.0],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(headRect.outerRect);
    canvas.drawRRect(headRect, headPaint);
    canvas.drawRRect(
      headRect,
      Paint()
        ..color = accent.withValues(alpha: 0.38)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    //Strict mom hair curler / headband detail
    if (persona == AiPersona.strictMom) {
      final rollerRect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx, h * 0.175),
          width: w * 0.24,
          height: h * 0.065,
        ),
        Radius.circular(w * 0.035),
      );
      canvas.drawRRect(rollerRect, Paint()..color = const Color(0xFFF43F5E));
    }

    // 7. Dark Glass Visor Screen
    final visorRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(cx, h * 0.37),
        width: w * 0.50,
        height: h * 0.23,
      ),
      Radius.circular(w * 0.12),
    );
    canvas.drawRRect(visorRect, Paint()..color = const Color(0xFF1E293B));

    // 8. Expressive LED Eyes & Persona Accessories
    final leftEyeX = cx - w * 0.11;
    final rightEyeX = cx + w * 0.11;
    final eyeY = h * 0.365;

    final eyeStroke = Paint()
      ..color = eyeGlow
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.032
      ..strokeCap = StrokeCap.round;

    if (isBlinking) {
      canvas.drawLine(
        Offset(leftEyeX - w * 0.04, eyeY),
        Offset(leftEyeX + w * 0.04, eyeY),
        eyeStroke,
      );
      canvas.drawLine(
        Offset(rightEyeX - w * 0.04, eyeY),
        Offset(rightEyeX + w * 0.04, eyeY),
        eyeStroke,
      );
    } else if (persona == AiPersona.cheerleader) {
      // Happy curved ^ ^ eyes + rosy cheeks
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(leftEyeX, eyeY + h * 0.015),
          width: w * 0.09,
          height: h * 0.07,
        ),
        math.pi * 1.1,
        math.pi * 0.8,
        false,
        eyeStroke,
      );
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(rightEyeX, eyeY + h * 0.015),
          width: w * 0.09,
          height: h * 0.07,
        ),
        math.pi * 1.1,
        math.pi * 0.8,
        false,
        eyeStroke,
      );
      final blushPaint = Paint()
        ..color = const Color(0xFFF472B6).withValues(alpha: 0.55);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(leftEyeX - w * 0.04, eyeY + h * 0.045),
          width: w * 0.06,
          height: h * 0.03,
        ),
        blushPaint,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(rightEyeX + w * 0.04, eyeY + h * 0.045),
          width: w * 0.06,
          height: h * 0.03,
        ),
        blushPaint,
      );
    } else if (persona == AiPersona.strictMom) {
      // Glowing eyes + stern funny angled eyebrows
      final eyeFill = Paint()..color = eyeGlow;
      canvas.drawCircle(Offset(leftEyeX, eyeY + h * 0.01), w * 0.033, eyeFill);
      canvas.drawCircle(Offset(rightEyeX, eyeY + h * 0.01), w * 0.033, eyeFill);
      final browPaint = Paint()
        ..color = const Color(0xFFF87171)
        ..strokeWidth = w * 0.026
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(leftEyeX - w * 0.045, eyeY - h * 0.045),
        Offset(leftEyeX + w * 0.04, eyeY - h * 0.018),
        browPaint,
      );
      canvas.drawLine(
        Offset(rightEyeX + w * 0.045, eyeY - h * 0.045),
        Offset(rightEyeX - w * 0.04, eyeY - h * 0.018),
        browPaint,
      );
    } else {
      // Wise Advisor calm eyes + smart round glasses
      final eyeFill = Paint()..color = eyeGlow;
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(leftEyeX, eyeY),
          width: w * 0.055,
          height: h * 0.068,
        ),
        eyeFill,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(rightEyeX, eyeY),
          width: w * 0.055,
          height: h * 0.068,
        ),
        eyeFill,
      );
      final glassesPaint = Paint()
        ..color = const Color(0xFF93C5FD)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8;
      canvas.drawCircle(Offset(leftEyeX, eyeY), w * 0.072, glassesPaint);
      canvas.drawCircle(Offset(rightEyeX, eyeY), w * 0.072, glassesPaint);
      canvas.drawLine(
        Offset(leftEyeX + w * 0.072, eyeY),
        Offset(rightEyeX - w * 0.072, eyeY),
        glassesPaint,
      );
    }

    // Cute tiny smile (or stern pout for strictMom)
    final mouthPaint = Paint()
      ..color = eyeGlow.withValues(alpha: 0.9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    if (persona == AiPersona.strictMom) {
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(cx, eyeY + h * 0.068),
          width: w * 0.08,
          height: h * 0.035,
        ),
        math.pi * 1.15,
        math.pi * 0.7,
        false,
        mouthPaint,
      );
    } else {
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(cx, eyeY + h * 0.042),
          width: w * 0.08,
          height: h * 0.04,
        ),
        math.pi * 0.15,
        math.pi * 0.7,
        false,
        mouthPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MochiRobotPainter oldDelegate) {
    return oldDelegate.persona != persona ||
        oldDelegate.isBlinking != isBlinking ||
        oldDelegate.shadowScale != shadowScale;
  }
}

/// Bong bóng hội thoại mềm mại đi kèm Linh vật Mochi (dùng trên Trang chủ & Setup Wizard)
class MascotSpeechBubble extends StatelessWidget {
  final String greetingTitle;
  final String message;
  final VoidCallback? onTap;

  const MascotSpeechBubble({
    super.key,
    required this.greetingTitle,
    required this.message,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isDark ? AppPalette.darkCard : Colors.white,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(20),
            topRight: Radius.circular(20),
            bottomRight: Radius.circular(20),
            bottomLeft: Radius.circular(6),
          ),
          border: Border.all(
            color: isDark ? AppPalette.darkBorder : AppPalette.mintBorder,
            width: 1.2,
          ),
          boxShadow: isDark
              ? const []
              : [
                  BoxShadow(
                    color: AppPalette.primary.withValues(alpha: 0.09),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (greetingTitle.isNotEmpty) ...[
              Text(
                greetingTitle,
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
            ],
            Text(
              message,
              style: TextStyle(
                fontSize: 13,
                height: 1.38,
                color: isDark
                    ? AppPalette.textSecondaryDark
                    : AppPalette.textSecondaryLight,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
