import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:travelapp/theme/app_motion.dart';
import 'package:travelapp/theme/app_theme.dart';

/// Atmospheric Aurora Mist / Night Obsidian gradient backdrop with isolated repaints.
class AuroraBackdrop extends StatelessWidget {
  const AuroraBackdrop({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final glass = AppTheme.glassOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: glass.auroraGradientColors,
                stops: const [0.0, 0.52, 1.0],
              ),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned(
                  top: -90,
                  left: -70,
                  child: _AuroraOrb(color: glass.orbPrimary, size: 260),
                ),
                Positioned(
                  bottom: -80,
                  right: -60,
                  child: _AuroraOrb(color: glass.orbAccent, size: 240),
                ),
              ],
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _AuroraOrb extends StatelessWidget {
  const _AuroraOrb({
    required this.color,
    required this.size,
  });

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              color,
              color.withValues(alpha: 0),
            ],
          ),
        ),
      ),
    );
  }
}

class _BlurredGlassBox extends StatelessWidget {
  const _BlurredGlassBox({
    required this.borderRadius,
    required this.blurSigma,
    required this.shadowBlur,
    required this.shadowOffsetY,
    required this.child,
  });

  final double borderRadius;
  final double blurSigma;
  final double shadowBlur;
  final double shadowOffsetY;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final glass = AppTheme.glassOf(context);
    final radius = BorderRadius.circular(borderRadius);
    return RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            BoxShadow(
              color: glass.glassShadowColor,
              blurRadius: shadowBlur,
              offset: Offset(0, shadowOffsetY),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Frosted Glassmorphism surface for content cards with >= 4.5:1 legibility.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = 18,
    this.blurSigma = 12,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final double blurSigma;

  @override
  Widget build(BuildContext context) {
    final glass = AppTheme.glassOf(context);
    final radius = BorderRadius.circular(borderRadius);

    return _BlurredGlassBox(
      borderRadius: borderRadius,
      blurSigma: blurSigma,
      shadowBlur: 16,
      shadowOffsetY: 6,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: glass.glassSurfaceFill,
          borderRadius: radius,
          border: Border.all(
            color: glass.glassSurfaceBorder,
            width: 1,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Padding(
            padding: padding,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Tinted Glassmorphism banner surface for status/scope/error callouts.
class TintedGlassBanner extends StatelessWidget {
  const TintedGlassBanner({
    super.key,
    required this.backgroundColor,
    required this.child,
    this.outerPadding = EdgeInsets.zero,
  });

  final Color backgroundColor;
  final Widget child;
  final EdgeInsetsGeometry outerPadding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: outerPadding,
      child: GlassSurface(
        padding: const EdgeInsets.all(12),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(12),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Hybrid Liquid Glass capsule with multi-stop specular rim highlight, directional sheen,
/// RepaintBoundary isolation, and reduced-motion-safe press scale response.
class LiquidGlassCapsule extends StatefulWidget {
  const LiquidGlassCapsule({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    this.borderRadius = 999,
    this.blurSigma = 18,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final double blurSigma;

  @override
  State<LiquidGlassCapsule> createState() => _LiquidGlassCapsuleState();
}

class _LiquidGlassCapsuleState extends State<LiquidGlassCapsule> {
  bool _isPressed = false;

  void _setPressed(bool pressed) {
    if (_isPressed == pressed || widget.onTap == null) return;
    setState(() => _isPressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    final glass = AppTheme.glassOf(context);
    final radius = BorderRadius.circular(widget.borderRadius);
    final scaleDuration =
        AppMotion.resolveDuration(context, AppMotion.microDuration);

    Widget content = _BlurredGlassBox(
      borderRadius: widget.borderRadius,
      blurSigma: widget.blurSigma,
      shadowBlur: 20,
      shadowOffsetY: 8,
      child: CustomPaint(
        painter: _SpecularRimPainter(
          borderRadius: widget.borderRadius,
          rimColors: glass.specularRimColors,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: glass.liquidCapsuleFill,
            borderRadius: radius,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                glass.sheenColor,
                glass.liquidCapsuleFill,
              ],
              stops: const [0.0, 0.45],
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: widget.onTap == null
                ? Padding(padding: widget.padding, child: widget.child)
                : InkWell(
                    borderRadius: radius,
                    onTap: widget.onTap,
                    onTapDown: (_) => _setPressed(true),
                    onTapCancel: () => _setPressed(false),
                    onTapUp: (_) => _setPressed(false),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      child: Padding(
                        padding: widget.padding,
                        child: widget.child,
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );

    if (widget.onTap != null) {
      content = AnimatedScale(
        scale: _isPressed ? 0.97 : 1.0,
        duration: scaleDuration,
        curve: AppMotion.decelerateCurve,
        child: content,
      );
    }

    return content;
  }
}

class _SpecularRimPainter extends CustomPainter {
  const _SpecularRimPainter({
    required this.borderRadius,
    required this.rimColors,
  });

  final double borderRadius;
  final List<Color> rimColors;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(0.75),
      Radius.circular(borderRadius),
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: rimColors,
      ).createShader(rect);
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _SpecularRimPainter oldDelegate) {
    return oldDelegate.borderRadius != borderRadius ||
        oldDelegate.rimColors != rimColors;
  }
}
