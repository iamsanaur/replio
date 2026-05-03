import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

import '../theme/replio_theme.dart';

/// Shimmer overlay using Replio neutrals (light backgrounds).
class ReplioShimmer extends StatelessWidget {
  const ReplioShimmer({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: ReplioColors.outlineSoft,
      highlightColor: ReplioColors.white,
      period: const Duration(milliseconds: 1200),
      child: child,
    );
  }
}

/// Shimmer for [FilledButton] / primary surfaces (light-on-dark pulse).
class ReplioShimmerOnPrimary extends StatelessWidget {
  const ReplioShimmerOnPrimary({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: Colors.white.withValues(alpha: 0.22),
      highlightColor: Colors.white.withValues(alpha: 0.65),
      period: const Duration(milliseconds: 1200),
      child: child,
    );
  }
}

/// Centered skeleton for full-page / section loading.
class ReplioShimmerLoading extends StatelessWidget {
  const ReplioShimmerLoading({super.key, this.compact = false});

  /// Narrower blocks (e.g. inside a sheet).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final maxW = compact ? 220.0 : 280.0;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: ReplioShimmer(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxW),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: compact ? 72 : 100,
                  decoration: BoxDecoration(
                    color: ReplioColors.white,
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  height: 12,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: ReplioColors.white,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    height: 12,
                    width: compact ? 120 : 160,
                    decoration: BoxDecoration(
                      color: ReplioColors.white,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Small placeholder for buttons, list tiles, and inline loading.
class ReplioShimmerInline extends StatelessWidget {
  const ReplioShimmerInline({
    super.key,
    this.size = 22,
    this.onPrimary = false,
    this.circular = true,
  });

  final double size;
  final bool onPrimary;
  final bool circular;

  @override
  Widget build(BuildContext context) {
    final child = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: onPrimary ? Colors.white : ReplioColors.white,
        borderRadius: BorderRadius.circular(circular ? size / 2 : 6),
      ),
    );
    return SizedBox(
      width: size,
      height: size,
      child: onPrimary
          ? ReplioShimmerOnPrimary(child: child)
          : ReplioShimmer(child: child),
    );
  }
}
