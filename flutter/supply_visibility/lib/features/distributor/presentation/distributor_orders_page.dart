import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/api/replio_api.dart';
import '../../../core/app_providers.dart';
import '../../../core/models/credit_model.dart';
import '../../../core/models/order_model.dart';
import '../../../core/theme/replio_theme.dart';
import '../../../core/widgets/replio_credit_compact.dart';
import '../../../core/widgets/replio_shimmer.dart';
import '../../profile/presentation/public_profile_sheet.dart';

class DistributorOrdersPage extends ConsumerStatefulWidget {
  const DistributorOrdersPage({super.key});

  @override
  ConsumerState<DistributorOrdersPage> createState() =>
      _DistributorOrdersPageState();
}

class _DistributorOrdersPageState extends ConsumerState<DistributorOrdersPage> {
  List<Order>? _orders;
  bool _loading = true;
  final Map<String, Future<CreditProfile?>> _creditFutures = {};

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

  Future<CreditProfile?> _creditFutureFor(String retailerId) {
    return _creditFutures.putIfAbsent(retailerId, () async {
      try {
        return await ref.read(replioApiProvider).getCreditForRetailer(retailerId);
      } catch (_) {
        return null;
      }
    });
  }

  Future<void> _openRateRetailer(Order o) async {
    final api = ref.read(replioApiProvider);
    RatingOrderStatus status;
    try {
      status = await api.getRetailerRatingOrderStatus(o.id);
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
          SnackBar(content: Text('Already rated retailer: $r / 5')),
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
        title: const Text('Rate retailer'),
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

    try {
      if (ok != true || !mounted) return;

      await api.submitRetailerRating(
        orderId: o.id,
        rating: stars,
        comment: comment.text.trim().isEmpty ? null : comment.text.trim(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Thanks — rating saved')),
        );
        await _load();
      }
    } finally {
      comment.dispose();
    }
  }

  Future<void> _promptAcceptReject(Order o, {required bool accept}) async {
    final api = ref.read(replioApiProvider);
    CreditProfile? credit;
    try {
      credit = await api.getCreditForRetailer(o.retailerId);
    } catch (_) {}
    if (!mounted) return;

    final notes = TextEditingController();
    final retailerLabel = o.retailerName ?? 'Retailer';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(accept ? 'Accept order' : 'Decline order'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                retailerLabel,
                style: Theme.of(ctx).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                '${o.orderNumber} · ${DateFormat.MMMd().add_jm().format(o.createdAt)}',
                style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 12),
              for (final line in o.items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '• ${line.product?.name ?? line.productId} ${line.quantityWithUnit}',
                    style: Theme.of(ctx).textTheme.bodyMedium,
                  ),
                ),
              const SizedBox(height: 12),
              if (credit != null) ReplioCreditCompactCard(profile: credit) else
                Text(
                  'Replio Score will appear after you have order history with this retailer.',
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                        height: 1.35,
                      ),
                ),
              const SizedBox(height: 12),
              TextField(
                controller: notes,
                decoration: InputDecoration(
                  labelText: accept
                      ? 'Internal note (optional)'
                      : 'Reason (optional, recommended)',
                  alignLabelWithHint: true,
                ),
                maxLines: 3,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: accept
                ? null
                : FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFC62828),
                  ),
            child: Text(accept ? 'Accept' : 'Decline'),
          ),
        ],
      ),
    );

    final noteStr = notes.text.trim();
    notes.dispose();
    if (ok != true || !mounted) return;

    try {
      await api.updateOrderStatus(
        o.id,
        status: accept ? 'ACCEPTED' : 'REJECTED',
        notes: noteStr.isEmpty ? null : noteStr,
      );
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    }
  }

  Future<void> _promptFulfil(Order o) async {
    final api = ref.read(replioApiProvider);
    final notes = TextEditingController(text: o.notes);

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Mark fulfilled'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                o.retailerName ?? 'Retailer',
                style: Theme.of(ctx).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              Text(o.orderNumber),
              const SizedBox(height: 12),
              for (final line in o.items)
                Text('• ${line.product?.name ?? line.productId} ${line.quantityWithUnit}'),
              const SizedBox(height: 12),
              TextField(
                controller: notes,
                decoration: const InputDecoration(
                  labelText: 'Order notes (optional)',
                ),
                maxLines: 2,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Mark fulfilled'),
          ),
        ],
      ),
    );

    final fulfilNotes = notes.text.trim();
    notes.dispose();
    if (ok != true || !mounted) return;

    try {
      await api.updateOrderStatus(
        o.id,
        status: 'FULFILLED',
        notes: fulfilNotes.isEmpty ? null : fulfilNotes,
      );
      await _load();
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
    if (_loading) {
      return const Center(child: ReplioShimmerLoading());
    }
    final orders = _orders ?? [];
    final pending = orders.where((o) => o.status == OrderStatus.pending).toList();
    final rest = orders.where((o) => o.status != OrderStatus.pending).toList();
    final fmt = DateFormat.MMMd().add_jm();

    Widget section(String title, List<Order> list) {
      if (list.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
          ...list.map(
            (o) => Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: ExpansionTile(
                title: Text(o.orderNumber),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(fmt.format(o.createdAt)),
                    if (o.retailerName != null && o.retailerName!.trim().isNotEmpty)
                      Text(
                        o.retailerName!,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                      ),
                  ],
                ),
                children: [
                  for (final line in o.items)
                    ListTile(
                      dense: true,
                      title: Text(line.product?.name ?? line.productId),
                      trailing: Text(line.quantityWithUnit),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: FutureBuilder<CreditProfile?>(
                      future: _creditFutureFor(o.retailerId),
                      builder: (context, snap) {
                        if (snap.connectionState == ConnectionState.waiting) {
                          return const LinearProgressIndicator(minHeight: 2);
                        }
                        final c = snap.data;
                        if (c == null) {
                          return Text(
                            'Replio Score: not loaded yet or no shared order history',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                                ),
                          );
                        }
                        return ReplioCreditCompactCard(profile: c);
                      },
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
                  if (o.status == OrderStatus.pending)
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: () =>
                                _promptAcceptReject(o, accept: false),
                            child: const Text('Reject'),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: () =>
                                _promptAcceptReject(o, accept: true),
                            child: const Text('Accept'),
                          ),
                        ],
                      ),
                    ),
                  if (o.status == OrderStatus.accepted)
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton(
                          onPressed: () => _promptFulfil(o),
                          child: const Text('Mark fulfilled'),
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => showPublicProfileSheet(
                          context,
                          ref,
                          userId: o.retailerId,
                        ),
                        icon: const Icon(Icons.person_outline_rounded, size: 18),
                        label: const Text('Retailer profile'),
                      ),
                    ),
                  ),
                  if (o.status == OrderStatus.fulfilled)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FilledButton.tonalIcon(
                          onPressed: () => _openRateRetailer(o),
                          icon: const Icon(Icons.star_rounded),
                          label: const Text('Rate retailer'),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    if (orders.isEmpty) {
      return const Center(child: Text('No orders'));
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        children: [
          section('Pending', pending),
          section('History', rest),
        ],
      ),
    );
  }
}
