import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_providers.dart';
import '../../../core/widgets/replio_app_bar.dart';
import '../../../core/widgets/replio_ui_kit.dart';
import '../../profile/presentation/profile_screen.dart';
import '../application/retailer_cart_notifier.dart';
import 'retailer_cart_page.dart';
import 'retailer_credit_page.dart';
import 'retailer_orders_page.dart';
import 'retailer_search_page.dart';
import 'retailer_suggestions_page.dart';

class RetailerShell extends ConsumerStatefulWidget {
  const RetailerShell({super.key});

  @override
  ConsumerState<RetailerShell> createState() => _RetailerShellState();
}

class _RetailerShellState extends ConsumerState<RetailerShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final cartCount = ref.watch(
      retailerCartProvider.select(
        (lines) => lines.fold<int>(0, (s, l) => s + l.quantity),
      ),
    );

    return Scaffold(
      extendBody: false,
      appBar: ReplioRoleAppBar(
        subtitle: 'Retailer',
        actions: [
          Badge(
            isLabelVisible: cartCount > 0,
            label: Text(
              cartCount > 99 ? '99+' : '$cartCount',
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
            ),
            child: IconButton(
              tooltip: 'Cart',
              icon: const Icon(Icons.shopping_cart_outlined),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const RetailerCartPage()),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Replio Score',
            icon: const Icon(Icons.account_balance_wallet_rounded),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const RetailerCreditPage()),
            ),
          ),
          IconButton(
            tooltip: 'Profile',
            icon: const Icon(Icons.person_rounded),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const ProfileScreen()),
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
          RetailerSearchPage(),
          RetailerOrdersPage(),
          RetailerSuggestionsPage(),
        ],
      ),
      bottomNavigationBar: ReplioFloatingBottomNav(
        currentIndex: _index,
        onSelect: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.search_outlined),
            selectedIcon: Icon(Icons.search_rounded),
            label: 'Search',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long_rounded),
            label: 'Orders',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_awesome_outlined),
            selectedIcon: Icon(Icons.auto_awesome_rounded),
            label: 'Insights',
          ),
        ],
      ),
    );
  }
}
