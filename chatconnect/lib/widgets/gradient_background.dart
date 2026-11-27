import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Warm cream page background for the claymorphism look, with two very
/// soft pastel glows (peach top-right, mint bottom-left) so clay tiles have
/// a gently tinted base to cast shadows on — without a lavender wash.
class GradientBackground extends StatelessWidget {
  const GradientBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(color: AppColors.background),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned(
            top: -140,
            right: -120,
            child: _Glow(color: AppColors.clayPeach, size: 380),
          ),
          const Positioned(
            bottom: -160,
            left: -140,
            child: _Glow(color: AppColors.clayMint, size: 420),
          ),
          child,
        ],
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.color, required this.size});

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
          gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
        ),
      ),
    );
  }
}
