import 'package:flutter/material.dart';

import '../../../../core/theme/replio_theme.dart';

class AuthFormCard extends StatelessWidget {
  const AuthFormCard({
    super.key,
    required this.child,
    this.accentBorder = false,
  });

  final Widget child;
  /// Sign-up variant: subtle green top accent.
  final bool accentBorder;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: ReplioColors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: ReplioColors.outlineSoft),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (accentBorder)
              Container(
                height: 4,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      ReplioColors.green,
                      ReplioColors.greenBright,
                    ],
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(22),
              child: child,
            ),
          ],
        ),
      ),
    );
  }
}
