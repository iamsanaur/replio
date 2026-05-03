import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_providers.dart';
import '../../../core/api/replio_api.dart';
import '../../../core/widgets/replio_shimmer.dart';

class DistributorAnalyticsPage extends ConsumerStatefulWidget {
  const DistributorAnalyticsPage({super.key});

  @override
  ConsumerState<DistributorAnalyticsPage> createState() =>
      _DistributorAnalyticsPageState();
}

class _DistributorAnalyticsPageState
    extends ConsumerState<DistributorAnalyticsPage> {
  List<TrendingItem>? _trending;
  List<DailyDemandRow>? _daily;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final api = ref.read(replioApiProvider);
      final t = await api.trending(days: 14, limit: 15);
      final d = await api.dailyDemand(days: 14);
      if (mounted) {
        setState(() {
          _trending = t;
          _daily = d;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _trending = [];
          _daily = [];
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: ReplioShimmerLoading());
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Trending', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          if (_trending == null || _trending!.isEmpty)
            const Text('No trending data yet.'),
          ...(_trending ?? []).map(
            (t) => ListTile(
              title: Text(t.product.name),
              subtitle: Text('${t.events} demand events'),
            ),
          ),
          const Divider(height: 32),
          Text('Daily demand (your SKUs)', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          if (_daily == null || _daily!.isEmpty)
            const Text('No daily demand rows yet.'),
          ...(_daily ?? []).map(
            (r) => ListTile(
              title: Text(r.product.name),
              subtitle: Text(
                '${r.demandDate} · ${r.orderCount} orders · ${r.unitsOrdered} units',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
