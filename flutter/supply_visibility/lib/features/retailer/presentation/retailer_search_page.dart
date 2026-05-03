import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_providers.dart';
import '../../../core/models/product_model.dart';
import '../../../core/theme/replio_theme.dart';
import '../../../core/widgets/replio_shimmer.dart';
import '../../../core/widgets/replio_ui_kit.dart';
import 'product_detail_page.dart';

class RetailerSearchPage extends ConsumerStatefulWidget {
  const RetailerSearchPage({super.key});

  @override
  ConsumerState<RetailerSearchPage> createState() => _RetailerSearchPageState();
}

class _RetailerSearchPageState extends ConsumerState<RetailerSearchPage> {
  final _controller = TextEditingController();
  Timer? _debounce;
  List<Product> _suggestions = [];
  List<Product> _searchResults = [];
  List<Product> _trending = [];
  bool _loading = false;
  bool _loadingTrending = true;
  String _category = 'All';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadTrending());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadTrending() async {
    setState(() => _loadingTrending = true);
    try {
      final api = ref.read(replioApiProvider);
      final rows = await api.trending(days: 14, limit: 24);
      final list = rows.map((e) => e.product).toList();
      if (mounted) setState(() => _trending = list);
    } catch (_) {
      if (mounted) setState(() => _trending = []);
    } finally {
      if (mounted) setState(() => _loadingTrending = false);
    }
  }

  Future<void> _onChanged(String q) async {
    _debounce?.cancel();
    if (q.trim().length < 2) {
      setState(() {
        _suggestions = [];
        _searchResults = [];
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      setState(() => _loading = true);
      try {
        final api = ref.read(replioApiProvider);
        final list = await api.autocomplete(q.trim());
        if (mounted) {
          setState(() {
            _suggestions = list;
            _searchResults = [];
          });
        }
      } catch (_) {
        if (mounted) setState(() => _suggestions = []);
      } finally {
        if (mounted) setState(() => _loading = false);
      }
    });
  }

  Future<void> _searchFull() async {
    final q = _controller.text.trim();
    if (q.isEmpty) return;
    setState(() => _loading = true);
    try {
      final api = ref.read(replioApiProvider);
      final list = await api.searchProducts(q);
      if (!mounted) return;
      setState(() {
        _searchResults = list;
        _suggestions = [];
      });
      if (list.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No products found')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Set<String> get _categories {
    final s = <String>{'All'};
    for (final p in [..._trending, ..._suggestions, ..._searchResults]) {
      final c = p.category?.trim();
      if (c != null && c.isNotEmpty) s.add(c);
    }
    return s;
  }

  bool _matchesCategory(Product p) {
    if (_category == 'All') return true;
    return p.category == _category;
  }

  List<Product> get _displayProducts {
    if (_searchResults.isNotEmpty) {
      return _searchResults.where(_matchesCategory).toList();
    }
    if (_controller.text.trim().length >= 2 && _suggestions.isNotEmpty) {
      return _suggestions.where(_matchesCategory).toList();
    }
    return _trending.where(_matchesCategory).toList();
  }

  Future<void> _openProduct(Product p) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ProductDetailPage(product: p),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authNotifierProvider).valueOrNull;
    final name = replioGreetingName(auth?.user);
    final dayPart = replioDayPartGreeting();

    return RefreshIndicator(
      color: ReplioColors.navy,
      onRefresh: () async {
        await _loadTrending();
        if (_controller.text.trim().length >= 2) {
          await _searchFull();
        }
      },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            sliver: SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: ReplioColors.white,
                      child: CircleAvatar(
                        radius: 24,
                        backgroundColor: ReplioColors.navy.withValues(alpha: 0.08),
                        child: const Icon(
                          Icons.storefront_rounded,
                          color: ReplioColors.navy,
                          size: 26,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '$dayPart,',
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          ),
                          Text(
                            name == 'there' ? 'Welcome' : name,
                            style: Theme.of(context)
                                .textTheme
                                .headlineSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.5,
                                  color: ReplioColors.ink,
                                ),
                          ),
                        ],
                      ),
                    ),
                    IconButton.filledTonal(
                      style: IconButton.styleFrom(
                        backgroundColor: ReplioColors.white,
                        foregroundColor: ReplioColors.navy,
                      ),
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Cart & checkout coming soon'),
                          ),
                        );
                      },
                      icon: const Icon(Icons.shopping_bag_outlined),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            sliver: SliverToBoxAdapter(
              child: ReplioPromoBanner(
                title: 'Trusted stock, near you',
                subtitle:
                    'Search SKUs, compare distributors, and place orders in a few taps.',
                ctaLabel: 'How it works',
                onCta: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Pick a product → choose a distributor → confirm quantity.',
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
            sliver: SliverToBoxAdapter(
              child: ReplioSearchBar(
                controller: _controller,
                onChanged: (v) {
                  setState(() {});
                  _onChanged(v);
                },
                onSubmitted: (_) => _searchFull(),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: ReplioShimmerInline(size: 20),
                      )
                    else
                      IconButton(
                        tooltip: 'Search',
                        icon: const Icon(Icons.arrow_forward_rounded),
                        onPressed: _searchFull,
                      ),
                  ],
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            sliver: SliverToBoxAdapter(
              child: SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: _categories.map((c) {
                    final selected = _category == c;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(c),
                        selected: selected,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _category = c),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                        selectedColor: ReplioColors.navy.withValues(alpha: 0.12),
                        labelStyle: TextStyle(
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                          color: selected ? ReplioColors.navy : ReplioColors.ink,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            sliver: SliverToBoxAdapter(
              child: ReplioSectionHeader(
                title: _sectionTitle(),
                subtitle: _sectionSubtitle(),
              ),
            ),
          ),
          if (_loadingTrending && _displayProducts.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: ReplioShimmerLoading()),
            )
          else if (_displayProducts.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: ReplioEmptyState(
                title: _emptyTitle(),
                subtitle: _emptySubtitle(),
                icon: Icons.search_rounded,
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 14,
                  crossAxisSpacing: 14,
                  childAspectRatio: 0.72,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, i) {
                    final p = _displayProducts[i];
                    return ReplioProductCard(
                      product: p,
                      pastel: replioPastelFor(p.id),
                      onTap: () => _openProduct(p),
                    );
                  },
                  childCount: _displayProducts.length,
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _sectionTitle() {
    if (_searchResults.isNotEmpty) return 'Search results';
    if (_controller.text.trim().length >= 2 && _suggestions.isNotEmpty) {
      return 'Matches';
    }
    return 'Trending & demand';
  }

  String _sectionSubtitle() {
    if (_searchResults.isNotEmpty) {
      return 'Tap a card to pick a distributor and order.';
    }
    if (_controller.text.trim().length >= 2 && _suggestions.isNotEmpty) {
      return 'From your catalog — keep typing to refine.';
    }
    return 'Popular SKUs from recent demand signals.';
  }

  String _emptyTitle() {
    if (_category != 'All') {
      return 'Nothing in this category';
    }
    if (_controller.text.trim().length >= 2) {
      return 'No matches yet';
    }
    return 'Trending will appear here';
  }

  String _emptySubtitle() {
    if (_category != 'All') {
      return 'Try another category or clear filters.';
    }
    if (_controller.text.trim().length >= 2) {
      return 'Try a different keyword or browse trending below.';
    }
    return 'Once orders flow, we’ll surface hot SKUs for your area.';
  }
}
