import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/theme/replio_theme.dart';

/// Branded splash using [assets/logo.png] (full wordmark + icon).
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).shortestSide;
    final logoWidth = (w * 0.52).clamp(200.0, 320.0);

    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                'assets/logo.png',
                width: logoWidth,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.high,
              )
                  .animate()
                  .fadeIn(duration: 450.ms, curve: Curves.easeOut)
                  .scale(
                    begin: const Offset(0.92, 0.92),
                    duration: 550.ms,
                    curve: Curves.easeOutCubic,
                  ),
              const SizedBox(height: 28),
              SizedBox(
                width: 36,
                height: 36,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: ReplioColors.navy.withValues(alpha: 0.35),
                ),
              )
                  .animate()
                  .fadeIn(delay: 350.ms, duration: 400.ms),
            ],
          ),
        ),
      ),
    );
  }
}
