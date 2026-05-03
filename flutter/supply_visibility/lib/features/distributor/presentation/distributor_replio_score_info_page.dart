import 'package:flutter/material.dart';

import '../../../core/theme/replio_theme.dart';

/// Explains how distributors see retailer Replio Score in the app.
class DistributorReplioScoreInfoPage extends StatelessWidget {
  const DistributorReplioScoreInfoPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Replio Score')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            'Retailers have a Replio Score',
            style: t.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              color: ReplioColors.navy,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'The score reflects payment behaviour, order patterns, ratings from distributors '
            'like you, and engagement on Replio. It helps you prioritise credit and fulfilment.',
            style: t.bodyLarge?.copyWith(height: 1.45),
          ),
          const SizedBox(height: 20),
          Text('Where to see it', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          _bullet(
            context,
            'Orders — expand an order to load this retailer’s score when you have shared history.',
          ),
          _bullet(
            context,
            'Retailer profile — open from an order for the full score, limit, and risk band.',
          ),
          const SizedBox(height: 16),
          Text(
            'If score data is missing, place or accept at least one order with that retailer first.',
            style: t.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _bullet(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('• ', style: Theme.of(context).textTheme.bodyLarge),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.4)),
          ),
        ],
      ),
    );
  }
}
