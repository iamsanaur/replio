import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_providers.dart';
import '../../../core/models/suggestion_model.dart';
import '../../../core/theme/replio_theme.dart';
import '../../../core/widgets/replio_shimmer.dart';
import '../../../core/widgets/replio_ui_kit.dart';
import 'product_detail_page.dart';

class RetailerSuggestionsPage extends ConsumerStatefulWidget {
  const RetailerSuggestionsPage({super.key});

  @override
  ConsumerState<RetailerSuggestionsPage> createState() =>
      _RetailerSuggestionsPageState();
}

class _RetailerSuggestionsPageState
    extends ConsumerState<RetailerSuggestionsPage> {
  List<RunOutSuggestion>? _items;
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
      final list = await api.runOutSuggestions();
      if (mounted) setState(() => _items = list);
    } catch (_) {
      if (mounted) setState(() => _items = []);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Color _urgencyColor(SuggestionUrgency u) {
    switch (u) {
      case SuggestionUrgency.high:
        return const Color(0xFFE53935);
      case SuggestionUrgency.medium:
        return ReplioColors.orange;
      case SuggestionUrgency.low:
        return ReplioColors.azure;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: ReplioShimmerLoading());
    }
    final items = _items ?? [];
    if (items.isEmpty) {
      return const ReplioEmptyState(
        title: 'No reorder hints yet',
        subtitle: 'Keep ordering — we will surface SKUs that may run out soon.',
        icon: Icons.lightbulb_outline_rounded,
      );
    }
    return RefreshIndicator(
      color: ReplioColors.navy,
      onRefresh: _load,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          const SliverPadding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 12),
            sliver: SliverToBoxAdapter(
              child: ReplioSectionHeader(
                title: 'Smart reorder hints',
                subtitle:
                    'Based on your order history — tap a card to find stock.',
              ),
            ),
          ),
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
                  final s = items[i];
                  final c = _urgencyColor(s.urgency);
                  return ReplioProductCard(
                    product: s.product,
                    pastel: replioPastelFor(s.product.id),
                    onTap: () {
                      Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) => ProductDetailPage(product: s.product),
                        ),
                      );
                    },
                    badge: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: c.withValues(alpha: 0.95),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        s.urgency.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  );
                },
                childCount: items.length,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
