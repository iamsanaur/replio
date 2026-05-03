import 'package:flutter/material.dart';

import '../models/credit_model.dart';
import '../theme/replio_theme.dart';

Color replioCreditBandColor(CreditBand b) {
  switch (b) {
    case CreditBand.green:
      return ReplioColors.green;
    case CreditBand.yellow:
      return ReplioColors.orange;
    case CreditBand.red:
      return const Color(0xFFC62828);
  }
}

String replioCreditBandLabel(CreditBand b) {
  switch (b) {
    case CreditBand.green:
      return 'Low risk';
    case CreditBand.yellow:
      return 'Medium risk';
    case CreditBand.red:
      return 'Higher risk';
  }
}

/// Compact Replio Score block for sheets and order dialogs.
class ReplioCreditCompactCard extends StatelessWidget {
  const ReplioCreditCompactCard({
    super.key,
    required this.profile,
    this.title = 'Replio Score',
  });

  final CreditProfile profile;
  final String title;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final bandColor = replioCreditBandColor(profile.band);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bandColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: bandColor.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: t.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '${profile.score}',
                style: t.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: ReplioColors.navy,
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: bandColor.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  replioCreditBandLabel(profile.band),
                  style: t.labelSmall?.copyWith(
                    color: bandColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Limit ₹${_fmt(profile.creditLimitInr)}'
            '${profile.utilizationInr > 0 ? ' · Outstanding ₹${_fmt(profile.utilizationInr)}' : ''}',
            style: t.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  String _fmt(int n) {
    if (n >= 100000) return '${(n / 100000).toStringAsFixed(2)}L';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}k';
    return '$n';
  }
}
