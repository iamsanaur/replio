import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_providers.dart';
import '../../../core/config/app_config.dart';
import '../../../core/location/location_service.dart';
import '../../../core/models/cart_model.dart';
import '../../../core/models/discovery_model.dart';
import '../../../core/models/inventory_model.dart';
import '../../../core/models/order_units.dart';
import '../../../core/models/pricing_model.dart';
import '../../../core/models/product_model.dart';
import '../application/retailer_cart_notifier.dart';
import 'retailer_cart_page.dart';
import '../../../core/theme/replio_theme.dart';
import '../../../core/widgets/replio_shimmer.dart';
import '../../../core/widgets/replio_ui_kit.dart';
import '../../profile/presentation/public_profile_sheet.dart';

String _stockLabel(StockStatus s) {
  switch (s) {
    case StockStatus.inStock:
      return 'In stock';
    case StockStatus.limited:
      return 'Limited';
    case StockStatus.outOfStock:
      return 'Out of stock';
  }
}

class ProductDetailPage extends ConsumerStatefulWidget {
  const ProductDetailPage({super.key, required this.product});

  final Product product;

  @override
  ConsumerState<ProductDetailPage> createState() => _ProductDetailPageState();
}

class _ProductDetailPageState extends ConsumerState<ProductDetailPage> {
  List<RankedDistributor>? _ranked;
  bool _loading = true;
  bool _bestDealLoading = false;
  String? _error;
  final _qty = TextEditingController(text: '1');
  late String _orderUnit;

  @override
  void initState() {
    super.initState();
    _orderUnit = OrderUnits.defaultCodeForProduct(widget.product);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _qty.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final loc = await resolveLocation();
      final api = ref.read(replioApiProvider);
      final list = await api.productAvailability(
        productId: widget.product.id,
        lat: loc.lat,
        lng: loc.lng,
      );
      if (mounted) {
        setState(() {
          _ranked = list;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  void _addToCart(RankedDistributor d) {
    final q = int.tryParse(_qty.text.trim()) ?? 1;
    if (q < 1) return;
    ref.read(retailerCartProvider.notifier).addOrMerge(
          CartLine(
            productId: widget.product.id,
            productName: widget.product.name,
            distributorId: d.distributorId,
            distributorName: d.businessName,
            quantity: q,
            orderUnit: _orderUnit,
          ),
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Added to cart'),
        action: SnackBarAction(
          label: 'View cart',
          onPressed: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const RetailerCartPage()),
            );
          },
        ),
      ),
    );
  }

  Future<void> _placeOrder(RankedDistributor d) async {
    final q = int.tryParse(_qty.text.trim()) ?? 1;
    if (q < 1) return;
    final ratingLine = d.ratingCount > 0
        ? '${d.averageRating?.toStringAsFixed(1)}★ from ${d.ratingCount} orders'
        : 'No ratings yet — be the first to rate after delivery.';
    final unitLabel = OrderUnits.labelForCode(_orderUnit);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Place order?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              d.businessName,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              '$q × $unitLabel · ${widget.product.name}',
              style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 8),
            Text(ratingLine),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () {
                showPublicProfileSheet(context, ref, userId: d.distributorId);
              },
              child: const Text('View full profile'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Place order'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final api = ref.read(replioApiProvider);
      final order = await api.createOrder(
        distributorId: d.distributorId,
        items: [
          {
            'productId': widget.product.id,
            'quantity': q,
            'orderUnit': _orderUnit,
          },
        ],
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Order ${order.orderNumber} placed')),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    }
  }

  Future<void> _showBestDeal() async {
    final q = int.tryParse(_qty.text.trim()) ?? 1;
    if (q < 1) return;
    setState(() => _bestDealLoading = true);
    try {
      final loc = await resolveLocation();
      final api = ref.read(replioApiProvider);
      final result = await api.getBestPrice(
        productId: widget.product.id,
        quantity: q,
        lat: loc.lat,
        lng: loc.lng,
      );
      if (!mounted) return;
      final sorted = [...result.offers]
        ..sort((a, b) => a.bargainedUnitPriceInr.compareTo(b.bargainedUnitPriceInr));
      final sessionShort = result.sessionId.isEmpty
          ? ''
          : (result.sessionId.length <= 10
              ? result.sessionId
              : '${result.sessionId.substring(0, 8)}…');
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (ctx) {
          final bottom = MediaQuery.paddingOf(ctx).bottom;
          return Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Best deals',
                  style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                if (result.auctionMs > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Micro-auction ran in ${result.auctionMs} ms · prices locked briefly',
                      style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                            color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ),
                if (result.sessionId.isNotEmpty && result.lockExpiresInSec > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Ref $sessionShort · hold ${result.lockExpiresInSec}s',
                      style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                            color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ),
                const SizedBox(height: 12),
                if (sorted.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      'No priced offers in range. Ask distributors to set auto-pricing rules.',
                      style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                            color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(ctx).height * 0.5,
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: sorted.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final o = sorted[i];
                        final unit = o.bargainedUnitPriceInr;
                        final line = o.lineTotalInr;
                        return Material(
                          color: ReplioColors.white,
                          borderRadius: BorderRadius.circular(16),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(14),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            o.businessName,
                                            style: Theme.of(ctx)
                                                .textTheme
                                                .titleSmall
                                                ?.copyWith(fontWeight: FontWeight.w800),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            '${o.distanceKm.toStringAsFixed(1)} km · '
                                            '${o.bargainApplied ? 'Smart bargain applied' : 'List price'}',
                                            style: Theme.of(ctx)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(
                                                  color: Theme.of(ctx)
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          '₹${unit.toStringAsFixed(2)}/unit',
                                          style: Theme.of(ctx)
                                              .textTheme
                                              .titleSmall
                                              ?.copyWith(fontWeight: FontWeight.w800),
                                        ),
                                        Text(
                                          'Line ₹${line.toStringAsFixed(0)}',
                                          style: Theme.of(ctx).textTheme.labelSmall,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    TextButton(
                                      onPressed: () {
                                        Navigator.pop(ctx);
                                        _addToCartFromBestOffer(o);
                                      },
                                      child: const Text('Add to cart'),
                                    ),
                                    TextButton(
                                      onPressed: () {
                                        Navigator.pop(ctx);
                                        _placeOrderFromBestOffer(o, result.sessionId);
                                      },
                                      child: const Text('Order'),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: sorted.isEmpty
                      ? null
                      : () {
                          Navigator.pop(ctx);
                          _placeOrderFromBestOffer(sorted.first, result.sessionId);
                        },
                  child: Text(sorted.isEmpty ? 'No deal' : '1-tap order · best price'),
                ),
              ],
            ),
          );
        },
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _bestDealLoading = false);
      }
    }
  }

  void _addToCartFromBestOffer(BestPriceOffer o) {
    final q = int.tryParse(_qty.text.trim()) ?? 1;
    if (q < 1) return;
    ref.read(retailerCartProvider.notifier).addOrMerge(
          CartLine(
            productId: widget.product.id,
            productName: widget.product.name,
            distributorId: o.distributorId,
            distributorName: o.businessName,
            quantity: q,
            orderUnit: _orderUnit,
          ),
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Added to cart'),
        action: SnackBarAction(
          label: 'View cart',
          onPressed: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const RetailerCartPage()),
            );
          },
        ),
      ),
    );
  }

  Future<void> _placeOrderFromBestOffer(BestPriceOffer o, String dealSessionId) async {
    final q = int.tryParse(_qty.text.trim()) ?? 1;
    if (q < 1) return;
    final ratingLine = o.ratingCount > 0
        ? '${o.averageRating?.toStringAsFixed(1)}★ from ${o.ratingCount} orders'
        : 'No ratings yet — be the first to rate after delivery.';
    final unitLabel = OrderUnits.labelForCode(_orderUnit);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Place order at best price?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              o.businessName,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              '$q × $unitLabel · ${widget.product.name}',
              style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              'Instant quote: ₹${o.bargainedUnitPriceInr.toStringAsFixed(2)}/unit · line ₹${o.lineTotalInr.toStringAsFixed(0)}',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Text(ratingLine),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () {
                showPublicProfileSheet(context, ref, userId: o.distributorId);
              },
              child: const Text('View full profile'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Place order'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final api = ref.read(replioApiProvider);
      final order = await api.createOrder(
        distributorId: o.distributorId,
        items: [
          {
            'productId': widget.product.id,
            'quantity': q,
            'orderUnit': _orderUnit,
          },
        ],
        pricingDealSessionId:
            dealSessionId.isNotEmpty ? dealSessionId : null,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Order ${order.orderNumber} placed')),
      );
      Navigator.of(context).pop();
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
    final pastel = replioPastelFor(widget.product.id);
    return Scaffold(
      backgroundColor: ReplioColors.canvas,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 220,
            pinned: true,
            backgroundColor: ReplioColors.canvas,
            surfaceTintColor: Colors.transparent,
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          pastel,
                          pastel.withValues(alpha: 0.6),
                          ReplioColors.white,
                        ],
                      ),
                    ),
                  ),
                  if (widget.product.imageUrl != null &&
                      widget.product.imageUrl!.isNotEmpty)
                    Image.network(
                      widget.product.imageUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      height: 48,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            ReplioColors.canvas.withValues(alpha: 0),
                            ReplioColors.canvas,
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
            sliver: SliverToBoxAdapter(
              child: _loading
                  ? const Padding(
                      padding: EdgeInsets.all(48),
                      child: ReplioShimmerLoading(),
                    )
                  : _error != null
                      ? ReplioEmptyState(
                          title: 'Could not load availability',
                          subtitle: _error,
                          icon: Icons.error_outline_rounded,
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              widget.product.name,
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineSmall
                                  ?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.5,
                                  ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'SKU ${widget.product.sku}',
                              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                            if (widget.product.brand != null) ...[
                              const SizedBox(height: 4),
                              Text('Brand ${widget.product.brand}'),
                            ],
                            if (widget.product.description != null &&
                                widget.product.description!.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              Text(
                                widget.product.description!,
                                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                      height: 1.45,
                                    ),
                              ),
                            ],
                            const SizedBox(height: 20),
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: ReplioColors.white,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: ReplioColors.outlineSoft),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    'Quantity',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  if (widget.product.unit != null &&
                                      widget.product.unit!.trim().isNotEmpty &&
                                      widget.product.unit!.toLowerCase() != 'unit') ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      'Catalog listing: ${widget.product.unit}',
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                  const SizedBox(height: 8),
                                  TextField(
                                    controller: _qty,
                                    textAlign: TextAlign.center,
                                    keyboardType: TextInputType.number,
                                    inputFormatters: [
                                      FilteringTextInputFormatter.digitsOnly,
                                    ],
                                    decoration: const InputDecoration(
                                      isDense: true,
                                      hintText: 'How many',
                                      contentPadding: EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 12,
                                      ),
                                      border: OutlineInputBorder(),
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  Text(
                                    'Order unit',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 6),
                                  InputDecorator(
                                    decoration: const InputDecoration(
                                      isDense: true,
                                      border: OutlineInputBorder(),
                                      contentPadding: EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 4,
                                      ),
                                    ),
                                    child: DropdownButtonHideUnderline(
                                      child: DropdownButton<String>(
                                        value: _orderUnit,
                                        isExpanded: true,
                                        isDense: true,
                                        items: [
                                          for (final o in OrderUnits.options)
                                            DropdownMenuItem<String>(
                                              value: o.$1,
                                              child: Text(o.$2),
                                            ),
                                        ],
                                        onChanged: (v) {
                                          if (v != null) {
                                            setState(() => _orderUnit = v);
                                          }
                                        },
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'How you want this quantity counted (e.g. packs vs pieces).',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            FilledButton.tonalIcon(
                              onPressed: _bestDealLoading ? null : _showBestDeal,
                              icon: _bestDealLoading
                                  ? SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Theme.of(context).colorScheme.primary,
                                      ),
                                    )
                                  : const Icon(Icons.flash_on_rounded),
                              label: Text(
                                _bestDealLoading ? 'Finding best deal…' : 'Get best deal',
                              ),
                            ),
                            const SizedBox(height: 24),
                            const ReplioSectionHeader(
                              title: 'Nearby distributors',
                              subtitle:
                                  'Ranked by availability, distance, and trust.',
                            ),
                            if (_ranked == null || _ranked!.isEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 24),
                                child: Text(
                                  'No distributors with stock in range.',
                                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                                      ),
                                ),
                              )
                            else
                              ..._ranked!.map(
                                (d) => Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: Material(
                                    color: ReplioColors.white,
                                    borderRadius: BorderRadius.circular(20),
                                    child: Ink(
                                      padding: const EdgeInsets.all(16),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(
                                          color: ReplioColors.outlineSoft,
                                        ),
                                      ),
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                _DistributorAvatar(
                                                  imageUrl: d.profileImageUrl,
                                                ),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment.start,
                                                    children: [
                                                      Text(
                                                        d.businessName,
                                                        style: Theme.of(context)
                                                            .textTheme
                                                            .titleSmall
                                                            ?.copyWith(
                                                              fontWeight:
                                                                  FontWeight.w800,
                                                            ),
                                                      ),
                                                      const SizedBox(height: 6),
                                                      Text(
                                                        '${d.city} · ${d.distanceKm.toStringAsFixed(1)} km · '
                                                        '${_stockLabel(d.availability)} · '
                                                        '${d.ratingCount > 0 ? '${d.averageRating?.toStringAsFixed(1)}★ (${d.ratingCount})' : 'No ratings'}',
                                                        style: Theme.of(context)
                                                            .textTheme
                                                            .bodySmall
                                                            ?.copyWith(
                                                              color: Theme.of(
                                                                      context)
                                                                  .colorScheme
                                                                  .onSurfaceVariant,
                                                              height: 1.35,
                                                            ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 12),
                                            Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.end,
                                              children: [
                                                TextButton(
                                                  onPressed: () =>
                                                      showPublicProfileSheet(
                                                    context,
                                                    ref,
                                                    userId: d.distributorId,
                                                  ),
                                                  child: const Text('Profile'),
                                                ),
                                                const SizedBox(width: 4),
                                                OutlinedButton(
                                                  onPressed: () =>
                                                      _addToCart(d),
                                                  child: const Text('Cart'),
                                                ),
                                                const SizedBox(width: 8),
                                                FilledButton(
                                                  onPressed: () =>
                                                      _placeOrder(d),
                                                  child: const Text('Order'),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DistributorAvatar extends StatelessWidget {
  const _DistributorAvatar({this.imageUrl});

  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final u = AppConfig.resolveMediaUrl(imageUrl);
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: u != null
          ? CachedNetworkImage(
              imageUrl: u,
              width: 52,
              height: 52,
              fit: BoxFit.cover,
              errorWidget: (_, __, ___) => _fallback(),
            )
          : _fallback(),
    );
  }

  Widget _fallback() {
    return Container(
      width: 52,
      height: 52,
      color: ReplioColors.outlineSoft.withValues(alpha: 0.5),
      child: const Icon(Icons.storefront_rounded, size: 28),
    );
  }
}
