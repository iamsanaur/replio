import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/api/replio_api.dart';
import '../../../core/app_providers.dart';
import '../../../core/models/order_model.dart';
import '../../../core/theme/replio_theme.dart';
import '../../../core/widgets/replio_shimmer.dart';
import '../../../core/widgets/replio_ui_kit.dart';
import '../../profile/presentation/public_profile_sheet.dart';

class RetailerOrdersPage extends ConsumerStatefulWidget {
  const RetailerOrdersPage({super.key});

  @override
  ConsumerState<RetailerOrdersPage> createState() => _RetailerOrdersPageState();
}

class _RetailerOrdersPageState extends ConsumerState<RetailerOrdersPage> {
  List<Order>? _orders;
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
      final list = await api.listOrders();
      if (mounted) setState(() => _orders = list);
    } catch (_) {
      if (mounted) setState(() => _orders = []);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _cancel(Order o) async {
    if (o.status != OrderStatus.pending) return;
    try {
      final api = ref.read(replioApiProvider);
      await api.updateOrderStatus(o.id, status: 'CANCELLED');
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    }
  }

  Future<void> _openRateDialog(Order o) async {
    final api = ref.read(replioApiProvider);
    RatingOrderStatus status;
    try {
      status = await api.getRatingOrderStatus(o.id);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
      return;
    }
    if (status.existing != null) {
      final r = status.existing!['rating'] as int? ?? 0;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Already rated: $r / 5')),
        );
      }
      return;
    }
    if (!status.canRate) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Only fulfilled orders can be rated')),
        );
      }
      return;
    }

    if (!mounted) return;

    var stars = 5;
    final comment = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Rate distributor'),
        content: StatefulBuilder(
          builder: (context, setLocal) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Order ${o.orderNumber}'),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(5, (i) {
                    final n = i + 1;
                    return IconButton(
                      icon: Icon(
                        n <= stars ? Icons.star_rounded : Icons.star_outline_rounded,
                        color: ReplioColors.orange,
                        size: 32,
                      ),
                      onPressed: () => setLocal(() => stars = n),
                    );
                  }),
                ),
                TextField(
                  controller: comment,
                  decoration: const InputDecoration(
                    labelText: 'Comment (optional)',
                  ),
                  maxLines: 2,
                ),
              ],
            );
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Submit'),
          ),
        ],
      ),
    );

    if (ok != true || !mounted) return;

    try {
      await api.submitRating(
        orderId: o.id,
        rating: stars,
        comment: comment.text.trim().isEmpty ? null : comment.text.trim(),
      );
      comment.dispose();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Thanks — your rating was saved')),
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

  Color _statusColor(OrderStatus s) {
    switch (s) {
      case OrderStatus.pending:
        return ReplioColors.orange;
      case OrderStatus.accepted:
        return ReplioColors.azure;
      case OrderStatus.rejected:
        return const Color(0xFFE53935);
      case OrderStatus.fulfilled:
        return ReplioColors.green;
      case OrderStatus.cancelled:
        return ReplioColors.navy;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: ReplioShimmerLoading());
    }
    final orders = _orders ?? [];
    if (orders.isEmpty) {
      return const ReplioEmptyState(
        title: 'No orders yet',
        subtitle: 'When you place orders from Search, they will show up here.',
        icon: Icons.receipt_long_rounded,
      );
    }
    final fmt = DateFormat.MMMd().add_jm();
    return RefreshIndicator(
      color: ReplioColors.navy,
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
        itemCount: orders.length,
        itemBuilder: (context, i) {
          final o = orders[i];
          return Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Container(
              decoration: BoxDecoration(
                color: ReplioColors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: ReplioColors.outlineSoft),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Theme(
                    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      childrenPadding: const EdgeInsets.only(bottom: 12),
                      shape: const RoundedRectangleBorder(),
                      collapsedShape: const RoundedRectangleBorder(),
                      title: Text(
                        o.orderNumber,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _statusColor(o.status).withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    o.status.name,
                                    style: TextStyle(
                                      color: _statusColor(o.status),
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  fmt.format(o.createdAt),
                                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                                      ),
                                ),
                              ],
                            ),
                            if (o.distributorName != null &&
                                o.distributorName!.trim().isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                o.distributorName!,
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                                    ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      children: [
                        const Divider(height: 1),
                        for (final line in o.items)
                          ListTile(
                            dense: true,
                            leading: const Icon(Icons.inventory_2_outlined, size: 20),
                            title: Text(line.product?.name ?? line.productId),
                            trailing: Text(
                              line.quantityWithUnit,
                              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ),
                        if (o.notes != null && o.notes!.trim().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                            child: Text(
                              'Notes: ${o.notes}',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    fontStyle: FontStyle.italic,
                                    height: 1.35,
                                  ),
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: () => showPublicProfileSheet(
                                context,
                                ref,
                                userId: o.distributorId,
                              ),
                              icon: const Icon(Icons.storefront_outlined, size: 18),
                              label: const Text('Distributor profile'),
                            ),
                          ),
                        ),
                        if (o.status == OrderStatus.pending)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton(
                                onPressed: () => _cancel(o),
                                child: const Text('Cancel order'),
                              ),
                            ),
                          ),
                        if (o.status == OrderStatus.fulfilled)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: FilledButton.tonalIcon(
                                style: FilledButton.styleFrom(
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                ),
                                onPressed: () => _openRateDialog(o),
                                icon: const Icon(Icons.star_rounded),
                                label: const Text('Rate distributor'),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
          );
        },
      ),
    );
  }
}
