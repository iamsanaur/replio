import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_providers.dart';
import '../../../core/models/inventory_model.dart';
import '../../../core/models/pricing_model.dart';
import '../../../core/models/product_model.dart';
import '../../../core/widgets/replio_catalog_product_search_anchor.dart';
import '../../../core/widgets/replio_shimmer.dart';

/// Auto-pricing rules: base price, max discount, simple quantity tiers.
class DistributorPricingPage extends ConsumerStatefulWidget {
  const DistributorPricingPage({super.key});

  @override
  ConsumerState<DistributorPricingPage> createState() => _DistributorPricingPageState();
}

class _DistributorPricingPageState extends ConsumerState<DistributorPricingPage> {
  List<PricingRuleRow>? _rules;
  List<InventoryRow>? _inv;
  bool _loading = true;
  String? _err;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      final api = ref.read(replioApiProvider);
      final rules = await api.listPricingRules();
      final session = ref.read(authNotifierProvider).valueOrNull;
      final uid = session?.user.id;
      List<InventoryRow> inv = [];
      if (uid != null) {
        inv = await api.getDistributorInventory(uid);
      }
      if (mounted) {
        setState(() {
          _rules = rules;
          _inv = inv;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _err = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _editRule({PricingRuleRow? existing, Product? productHint}) async {
    final inv = _inv ?? [];
    Product? chosen = productHint;
    if (existing == null && inv.isNotEmpty) {
      chosen ??= inv.first.product;
    }
    var base = existing?.basePriceInr ?? 500.0;
    var maxD = existing?.maxDiscountPercent ?? 15.0;
    var t2on = (existing?.maxDiscountPercent ?? 0) > 5;
    var t2disc = 5.0;

    final productSearch = SearchController();
    final initial = chosen;
    if (initial != null) {
      productSearch.text = initial.name;
    }

    bool? ok;
    try {
      ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'New pricing rule' : 'Edit pricing'),
        content: SingleChildScrollView(
          child: StatefulBuilder(
            builder: (context, setLocal) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (existing == null && inv.isEmpty)
                    Text(
                      'Add products to your catalogue first (Stock tab), then set pricing here.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    )
                  else if (existing == null && inv.isNotEmpty) ...[
                    Text(
                      'Product',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 6),
                    ReplioCatalogProductSearchAnchor(
                      searchController: productSearch,
                      hint: 'Search stocked products…',
                      inventoryOnly: inv,
                      onProductSelected: (p) {
                        setLocal(() => chosen = p);
                      },
                    ),
                    if (chosen != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          'Selected: ${chosen!.name} · ${chosen!.sku}',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                              ),
                        ),
                      ),
                  ],
                  if (existing != null)
                    Text(
                      existing.productName ?? 'Product',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                  const SizedBox(height: 12),
                  Text('Base price (₹)', style: Theme.of(context).textTheme.labelLarge),
                  Slider(
                    value: base.clamp(10, 50000),
                    min: 10,
                    max: 50000,
                    divisions: 100,
                    label: '₹${base.round()}',
                    onChanged: (v) => setLocal(() => base = v),
                  ),
                  Text('Max discount %', style: Theme.of(context).textTheme.labelLarge),
                  Slider(
                    value: maxD.clamp(0, 60),
                    min: 0,
                    max: 60,
                    divisions: 60,
                    label: '${maxD.round()}%',
                    onChanged: (v) => setLocal(() => maxD = v),
                  ),
                  SwitchListTile(
                    title: const Text('Volume tier (10+ units)'),
                    value: t2on,
                    onChanged: (v) => setLocal(() => t2on = v),
                  ),
                  if (t2on)
                    Slider(
                      value: t2disc.clamp(0, maxD),
                      min: 0,
                      max: maxD,
                      divisions: 20,
                      label: '${t2disc.round()}%',
                      onChanged: (v) => setLocal(() => t2disc = v),
                    ),
                ],
              );
            },
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    } finally {
      productSearch.dispose();
    }
    if (ok != true || !mounted) return;
    final pid = existing?.productId ?? chosen?.id;
    if (pid == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select a product')),
      );
      return;
    }
    final tiers = <Map<String, dynamic>>[
      {'minQty': 1, 'discountPercent': 0},
      if (t2on) {'minQty': 10, 'discountPercent': t2disc},
    ];
    try {
      final api = ref.read(replioApiProvider);
      await api.upsertPricingRule(
        productId: pid,
        basePriceInr: base,
        maxDiscountPercent: maxD,
        tiers: tiers,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Pricing saved')),
        );
        await _load();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Auto-pricing'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _loading ? null : () => _editRule(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add rule'),
      ),
      body: _loading
          ? const Center(child: ReplioShimmerLoading())
          : _err != null
              ? Center(child: Text(_err!))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      Text(
                        'Set base price and discount limits. Replio applies tiers instantly — no manual quotes.',
                        style: t.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 16),
                      if ((_rules ?? []).isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 48),
                          child: Text(
                            'No rules yet. Add one for a product you stock.',
                            textAlign: TextAlign.center,
                            style: t.bodyLarge?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        )
                      else
                        ...(_rules!).map(
                          (r) => Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: ListTile(
                              title: Text(
                                r.productName ?? r.productId,
                                style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                              ),
                              subtitle: Text(
                                'Base ₹${r.basePriceInr.toStringAsFixed(0)} · max ${r.maxDiscountPercent.toStringAsFixed(0)}% off',
                              ),
                              trailing: IconButton(
                                icon: const Icon(Icons.edit_rounded),
                                onPressed: () => _editRule(existing: r),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
    );
  }
}
