import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Outer clay shadows (soft warm drop + white top-left lift) for
/// containers that build their own [BoxDecoration] instead of using [Clay].
List<BoxShadow> clayShadows([double depth = 1, Color? tint]) => [
  BoxShadow(
    color: (tint ?? AppColors.clayShadow).withValues(alpha: 0.26 * depth),
    blurRadius: 26 * depth,
    offset: Offset(6 * depth, 12 * depth),
  ),
  BoxShadow(
    color: Colors.white.withValues(alpha: 0.95 * depth),
    blurRadius: 14 * depth,
    offset: Offset(-6 * depth, -6 * depth),
  ),
];

/// Claymorphism surface: a puffy, rounded shape with a soft drop shadow
/// outside plus a light highlight (top-left) and shade (bottom-right)
/// inside, so it looks like a soft pressed-clay tile.
///
/// With [inset] it flips into a pressed-in well (no drop shadow, shade on
/// the top-left inner edge) — used for text fields and selected toggles.
///
/// Flutter's BoxShadow has no "inset" mode, so the inner shadows are
/// painted by [_InnerShadowPainter] behind the child.
class Clay extends StatelessWidget {
  const Clay({
    super.key,
    required this.child,
    this.color = AppColors.claySurface,
    this.borderRadius = 28,
    this.padding = EdgeInsets.zero,
    this.margin,
    this.depth = 1,
    this.shape = BoxShape.rectangle,
    this.borderColor,
    this.inset = false,
    this.shadowTint,
  });

  final Widget child;
  final Color color;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;

  /// Scales shadow strength. 0 = flat, 1 = normal card, ~0.6 for small chips.
  final double depth;
  final BoxShape shape;
  final Color? borderColor;

  /// Pressed-in well instead of a raised tile.
  final bool inset;

  /// Colour for the drop shadow; defaults to the warm clay shadow. Pass the
  /// fill's own hue for coloured buttons so their shadow glows that colour.
  final Color? shadowTint;

  @override
  Widget build(BuildContext context) {
    final isCircle = shape == BoxShape.circle;
    final radius = isCircle ? null : BorderRadius.circular(borderRadius);
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: color,
        shape: shape,
        borderRadius: radius,
        border: borderColor != null
            ? Border.all(color: borderColor!, width: 1.5)
            : null,
        boxShadow: depth == 0 || inset ? null : clayShadows(depth, shadowTint),
      ),
      child: CustomPaint(
        painter: depth == 0
            ? null
            : _InnerShadowPainter(
                radius: isCircle ? null : borderRadius,
                depth: depth,
                baseColor: color,
                inset: inset,
              ),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// A pastel clay circle holding an icon in the pastel's matching ink —
/// the standard way to colour-code a feature without using purple.
class ClayIconBadge extends StatelessWidget {
  const ClayIconBadge({
    super.key,
    required this.icon,
    required this.color,
    required this.iconColor,
    this.size = 44,
    this.depth = 0.5,
  });

  final IconData icon;
  final Color color;
  final Color iconColor;
  final double size;
  final double depth;

  @override
  Widget build(BuildContext context) {
    return Clay(
      shape: BoxShape.circle,
      depth: depth,
      color: color,
      child: SizedBox(
        width: size,
        height: size,
        child: Icon(icon, color: iconColor, size: size * 0.5),
      ),
    );
  }
}

class _InnerShadowPainter extends CustomPainter {
  _InnerShadowPainter({
    required this.radius,
    required this.depth,
    required this.baseColor,
    required this.inset,
  });

  /// null means a circle.
  final double? radius;
  final double depth;
  final Color baseColor;
  final bool inset;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = radius == null
        ? RRect.fromRectAndRadius(rect, Radius.circular(size.shortestSide / 2))
        : RRect.fromRectAndRadius(rect, Radius.circular(radius!));

    final shade = Color.lerp(baseColor, AppColors.clayShadow, 0.55)!;
    final highlight = Colors.white.withValues(alpha: 0.9);

    canvas.save();
    canvas.clipRRect(rrect);
    if (inset) {
      // Pressed in: shade along the top-left, light along the bottom-right.
      _inner(
        canvas,
        rect,
        rrect,
        shade.withValues(alpha: 0.45),
        Offset(5 * depth, 5 * depth),
        9 * depth,
      );
      _inner(
        canvas,
        rect,
        rrect,
        highlight,
        Offset(-4 * depth, -4 * depth),
        8 * depth,
      );
    } else {
      // Raised: highlight top-left, shade bottom-right — the puffy look.
      _inner(
        canvas,
        rect,
        rrect,
        highlight,
        Offset(6 * depth, 6 * depth),
        9 * depth,
      );
      _inner(
        canvas,
        rect,
        rrect,
        shade.withValues(alpha: 0.32),
        Offset(-7 * depth, -7 * depth),
        13 * depth,
      );
    }
    canvas.restore();
  }

  void _inner(
    Canvas canvas,
    Rect rect,
    RRect rrect,
    Color color,
    Offset offset,
    double blur,
  ) {
    final paint = Paint()
      ..color = color
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur);
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(rect.inflate(blur * 3))
      ..addRRect(rrect.shift(offset));
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_InnerShadowPainter old) =>
      old.radius != radius ||
      old.depth != depth ||
      old.baseColor != baseColor ||
      old.inset != inset;
}
