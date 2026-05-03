import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/replio_api.dart';
import '../../../core/app_providers.dart';
import '../../../core/models/credit_model.dart';
import '../../../core/theme/replio_theme.dart';
import '../../../core/widgets/replio_shimmer.dart';

class RetailerCreditPage extends ConsumerStatefulWidget {
  const RetailerCreditPage({super.key});

  @override
  ConsumerState<RetailerCreditPage> createState() => _RetailerCreditPageState();
}

class _RetailerCreditPageState extends ConsumerState<RetailerCreditPage> {
  CreditProfile? _profile;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = ref.read(replioApiProvider);
      final p = await api.getCreditMe();
      if (mounted) {
        setState(() {
          _profile = p;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e is ReplioApiException ? e.message : e.toString();
          _loading = false;
        });
      }
    }
  }

  Color _bandColor(CreditBand b) {
    switch (b) {
      case CreditBand.green:
        return ReplioColors.green;
      case CreditBand.yellow:
        return ReplioColors.orange;
      case CreditBand.red:
        return const Color(0xFFC62828);
    }
  }

  String _bandLabel(CreditBand b) {
    switch (b) {
      case CreditBand.green:
        return 'Low risk';
      case CreditBand.yellow:
        return 'Medium risk';
      case CreditBand.red:
        return 'Higher risk';
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Replio Score'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: ReplioShimmerLoading())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: _load,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              : _profile == null
                  ? const SizedBox.shrink()
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: const EdgeInsets.all(20),
                        children: [
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: ReplioColors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: ReplioColors.outlineSoft),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${_profile!.score}',
                                  style: t.displaySmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: ReplioColors.navy,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _bandColor(_profile!.band)
                                            .withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Text(
                                        _bandLabel(_profile!.band),
                                        style: t.labelLarge?.copyWith(
                                          color: _bandColor(_profile!.band),
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  'Credit limit (₹)',
                                  style: t.labelMedium?.copyWith(
                                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                Text(
                                  _fmtInr(_profile!.creditLimitInr),
                                  style: t.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (_profile!.utilizationInr > 0) ...[
                                  const SizedBox(height: 12),
                                  Text(
                                    'Outstanding (₹)',
                                    style: t.labelMedium?.copyWith(
                                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  Text(
                                    _fmtInr(_profile!.utilizationInr),
                                    style: t.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 8),
                                Text(
                                  'Model: ${_profile!.modelVersion}',
                                  style: t.labelSmall?.copyWith(
                                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                          Text(
                            'Score components (v0)',
                            style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 8),
                          _ComponentBar(
                            label: 'Payment timeliness',
                            value: _profile!.components.paymentTimeliness,
                          ),
                          _ComponentBar(
                            label: 'Order consistency',
                            value: _profile!.components.orderConsistency,
                          ),
                          _ComponentBar(
                            label: 'Order growth',
                            value: _profile!.components.orderGrowth,
                          ),
                          _ComponentBar(
                            label: 'Distributor trust',
                            value: _profile!.components.distributorTrust,
                          ),
                          _ComponentBar(
                            label: 'Engagement',
                            value: _profile!.components.engagement,
                          ),
                          const SizedBox(height: 20),
                          Text(
                            'Suggestions',
                            style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 8),
                          ..._profile!.suggestions.map(
                            (s) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(Icons.tips_and_updates_outlined, size: 20),
                                  const SizedBox(width: 8),
                                  Expanded(child: Text(s)),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
    );
  }

  String _fmtInr(int n) {
    final s = n.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return '₹$buf';
  }
}

class _ComponentBar extends StatelessWidget {
  const _ComponentBar({required this.label, required this.value});

  final String label;
  final double value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: t.bodySmall),
              Text('${(value * 100).toStringAsFixed(0)}%', style: t.labelSmall),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: value.clamp(0, 1),
              minHeight: 6,
              backgroundColor: ReplioColors.outlineSoft,
            ),
          ),
        ],
      ),
    );
  }
}
