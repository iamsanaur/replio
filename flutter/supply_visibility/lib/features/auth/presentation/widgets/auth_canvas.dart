import 'package:flutter/material.dart';

import '../../../../core/theme/replio_theme.dart';

/// Soft gradient + blobs behind auth screens (matches app canvas theme).
class AuthCanvas extends StatelessWidget {
  const AuthCanvas({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            ReplioColors.canvas,
            Color(0xFFEDE9F5),
            ReplioColors.canvas,
          ],
          stops: [0.0, 0.45, 1.0],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            top: -80,
            right: -60,
            child: _Blob(
              diameter: 220,
              color: ReplioColors.navy.withValues(alpha: 0.06),
            ),
          ),
          Positioned(
            bottom: 120,
            left: -40,
            child: _Blob(
              diameter: 180,
              color: ReplioColors.green.withValues(alpha: 0.07),
            ),
          ),
          Positioned(
            bottom: -30,
            right: 20,
            child: _Blob(
              diameter: 140,
              color: ReplioColors.orange.withValues(alpha: 0.08),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _Blob extends StatelessWidget {
  const _Blob({required this.diameter, required this.color});

  final double diameter;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: diameter,
        height: diameter,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color,
        ),
      ),
    );
  }
}
