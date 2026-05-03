import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_providers.dart';
import '../../../core/widgets/replio_app_bar.dart';
import '../../../core/widgets/replio_ui_kit.dart';
import '../../profile/presentation/profile_screen.dart';
import 'distributor_analytics_page.dart';
import 'distributor_orders_page.dart';
import 'distributor_pricing_page.dart';
import 'distributor_replio_score_info_page.dart';
import 'distributor_stock_page.dart';

class DistributorShell extends ConsumerStatefulWidget {
  const DistributorShell({super.key});

  @override
  ConsumerState<DistributorShell> createState() => _DistributorShellState();
}

class _DistributorShellState extends ConsumerState<DistributorShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Let body sit above the floating nav so tab content (buttons, FABs) is not clipped.
      extendBody: false,
      appBar: ReplioRoleAppBar(
        subtitle: 'Distributor',
        actions: [
          IconButton(
            tooltip: 'Auto-pricing',
            icon: const Icon(Icons.auto_graph_rounded),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const DistributorPricingPage(),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Replio Score',
            icon: const Icon(Icons.workspace_premium_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const DistributorReplioScoreInfoPage(),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () =>
                ref.read(authNotifierProvider.notifier).signOut(),
          ),
        ],
      ),
      body: IndexedStack(
        index: _index,
        children: const [
          DistributorStockPage(),
          ProfileScreen(embedded: true),
          DistributorOrdersPage(),
          DistributorAnalyticsPage(),
        ],
      ),
      bottomNavigationBar: ReplioFloatingBottomNav(
        currentIndex: _index,
        onSelect: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2_rounded),
            label: 'Stock',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Profile',
          ),
          NavigationDestination(
            icon: Icon(Icons.inbox_outlined),
            selectedIcon: Icon(Icons.inbox_rounded),
            label: 'Orders',
          ),
          NavigationDestination(
            icon: Icon(Icons.insights_outlined),
            selectedIcon: Icon(Icons.insights_rounded),
            label: 'Analytics',
          ),
        ],
      ),
    );
  }
}
