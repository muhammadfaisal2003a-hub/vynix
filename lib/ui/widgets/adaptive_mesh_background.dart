import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/app_providers.dart';

class AdaptiveMeshBackground extends ConsumerWidget {
  final Widget child;

  const AdaptiveMeshBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final adaptive =
        ref.watch(adaptiveColorProvider).value ?? AppColors.midnightTeal;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: AppColors.obsidianBlack,
        gradient: RadialGradient(
          center: const Alignment(-0.7, -0.8),
          radius: 1.35,
          colors: [
            adaptive.withValues(alpha: 0.72),
            AppColors.deepSlate.withValues(alpha: 0.45),
            AppColors.obsidianBlack,
          ],
          stops: const [0.0, 0.48, 1.0],
        ),
      ),
      child: Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0.85, 0.85),
            radius: 1.1,
            colors: [
              AppColors.midnightTeal.withValues(alpha: 0.38),
              Colors.transparent,
            ],
          ),
        ),
        child: child,
      ),
    );
  }
}
