import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/replio_api.dart';
import '../../../core/app_providers.dart';
import '../../../core/models/cart_model.dart';
import '../../../core/models/order_units.dart';
import '../../../core/theme/replio_theme.dart';
import '../application/retailer_cart_notifier.dart';

class RetailerCartPage extends ConsumerStatefulWidget {
  const RetailerCartPage({super.key});

  @override
  ConsumerState<RetailerCartPage> createState() => _RetailerCartPageState();
}

class _RetailerCartPageState extends ConsumerState<RetailerCartPage> {
  bool _submitting = false;

  Future<void> _checkout() async {
    final lines = ref.read(retailerCartProvider);
    if (lines.isEmpty || _submitting) return;

    final groups = CartLine.groupByDistributor(lines);
    final distributorNames = <String, String>{};
    for (final line in lines) {
      distributorNames[line.distributorId] = line.distributorName;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Place orders?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'You will place ${groups.length} separate order${groups.length == 1 ? '' : 's'} '
              '(one per distributor).',
              style: Theme.of(ctx).textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            ...groups.entries.map((e) {
              final name = distributorNames[e.key] ?? e.key;
              final n = e.value.length;
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '• $name — $n line${n == 1 ? '' : 's'}',
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                      ),
                ),
              );
            }),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _submitting = true);
    final api = ref.read(replioApiProvider);
    final placed = <String>[];
    final errors = <String>[];
    final succeededIds = <String>{};

    for (final entry in groups.entries) {
      try {
        final order = await api.createOrder(
          distributorId: entry.key,
          items: entry.value
              .map(
                (l) => {
                  'productId': l.productId,
                  'quantity': l.quantity,
                  'orderUnit': l.orderUnit,
                },
              )
              .toList(),
        );
        placed.add(order.orderNumber);
        succeededIds.add(entry.key);
      } catch (e) {
        final name = distributorNames[entry.key] ?? entry.key;
        errors.add(
          '$name: ${e is ReplioApiException ? e.message : e.toString()}',
        );
      }
    }

    if (!mounted) return;
    setState(() => _submitting = false);

    if (errors.isEmpty) {
      ref.read(retailerCartProvider.notifier).clear();
      final msg = placed.length == 1
          ? 'Order ${placed.first} placed'
          : '${placed.length} orders placed: ${placed.join(', ')}';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      Navigator.of(context).pop();
    } else {
      if (succeededIds.isNotEmpty) {
        ref.read(retailerCartProvider.notifier).removeDistributors(succeededIds);
      }
      final buf = StringBuffer('Some orders failed.\n');
      for (final err in errors) {
        buf.writeln(err);
      }
      if (placed.isNotEmpty) {
        buf.writeln('\nPlaced: ${placed.join(', ')}');
      }
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Partial success'),
          content: SingleChildScrollView(child: Text(buf.toString())),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final lines = ref.watch(retailerCartProvider);
    final groups = CartLine.groupByDistributor(lines);
    final sortedIds = groups.keys.toList()..sort();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cart'),
        actions: [
          if (lines.isNotEmpty)
            TextButton(
              onPressed: () {
                ref.read(retailerCartProvider.notifier).clear();
              },
              child: const Text('Clear'),
            ),
        ],
      ),
      body: lines.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Add products from search — pick a distributor and add to cart.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ),
            )
          : _submitting
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
                  children: [
                    for (final did in sortedIds) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 12, bottom: 8),
                        child: Text(
                          groups[did]!.first.distributorName,
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: ReplioColors.navy,
                              ),
                        ),
                      ),
                      ...groups[did]!.map((line) => _LineTile(line: line)),
                    ],
                  ],
                ),
      bottomNavigationBar: lines.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton(
                  onPressed: _submitting ? null : _checkout,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: Text(
                    _submitting
                        ? 'Placing…'
                        : 'Checkout · ${groups.length} order${groups.length == 1 ? '' : 's'}',
                  ),
                ),
              ),
            ),
    );
  }
}

class _LineTile extends ConsumerWidget {
  const _LineTile({required this.line});

  final CartLine line;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    line.productName,
                    style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    OrderUnits.labelForCode(line.orderUnit),
                    style: t.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Remove',
              onPressed: () {
                ref.read(retailerCartProvider.notifier).remove(line.mergeKey);
              },
              icon: const Icon(Icons.delete_outline_rounded),
            ),
            const SizedBox(width: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  onPressed: line.quantity <= 1
                      ? null
                      : () {
                          ref
                              .read(retailerCartProvider.notifier)
                              .setQuantity(line.mergeKey, line.quantity - 1);
                        },
                  icon: const Icon(Icons.remove_circle_outline_rounded),
                ),
                Text('${line.quantity}', style: t.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    )),
                IconButton(
                  onPressed: () {
                    ref
                        .read(retailerCartProvider.notifier)
                        .setQuantity(line.mergeKey, line.quantity + 1);
                  },
                  icon: const Icon(Icons.add_circle_outline_rounded),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
