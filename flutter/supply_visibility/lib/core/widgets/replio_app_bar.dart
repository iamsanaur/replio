import 'package:flutter/material.dart';

import '../theme/replio_theme.dart';
import 'replio_logo.dart';

/// Branded app bar with small logo on white (matches logo PNG background).
class ReplioRoleAppBar extends StatelessWidget implements PreferredSizeWidget {
  const ReplioRoleAppBar({
    super.key,
    required this.subtitle,
    this.actions,
  });

  final String subtitle;
  final List<Widget>? actions;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      titleSpacing: 0,
      title: Row(
        children: [
          const SizedBox(width: 4),
          ReplioLogo.compact(context),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Replio',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: ReplioColors.navy,
                        fontWeight: FontWeight.w800,
                        height: 1.1,
                        letterSpacing: -0.2,
                      ),
                ),
                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                        height: 1.1,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: actions,
    );
  }
}
