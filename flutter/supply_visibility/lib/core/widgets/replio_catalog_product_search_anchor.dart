import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_providers.dart';
import '../config/app_config.dart';
import '../models/inventory_model.dart';
import '../models/product_model.dart';
import 'replio_ui_kit.dart';

/// Pill search bar that opens a suggestion list backed by [ReplioApi.catalogSuggest].
///
/// When [inventoryOnly] is set, suggestions are limited to those stocked products
/// (for auto-pricing and similar flows).
class ReplioCatalogProductSearchAnchor extends ConsumerStatefulWidget {
  const ReplioCatalogProductSearchAnchor({
    super.key,
    required this.searchController,
    required this.hint,
    this.inventoryOnly,
    this.trailing,
    this.onChanged,
    this.onProductSelected,
  });

  final SearchController searchController;
  final String hint;
  final List<InventoryRow>? inventoryOnly;
  final Widget? trailing;
  final ValueChanged<String>? onChanged;
  final void Function(Product product)? onProductSelected;

  @override
  ConsumerState<ReplioCatalogProductSearchAnchor> createState() =>
      _ReplioCatalogProductSearchAnchorState();
}

class _ReplioCatalogProductSearchAnchorState
    extends ConsumerState<ReplioCatalogProductSearchAnchor> {
  @override
  void initState() {
    super.initState();
    widget.searchController.addListener(_onQueryChanged);
  }

  @override
  void didUpdateWidget(covariant ReplioCatalogProductSearchAnchor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.searchController != widget.searchController) {
      oldWidget.searchController.removeListener(_onQueryChanged);
      widget.searchController.addListener(_onQueryChanged);
    }
  }

  @override
  void dispose() {
    widget.searchController.removeListener(_onQueryChanged);
    super.dispose();
  }

  void _onQueryChanged() => setState(() {});

  @override
  Widget build(BuildContext context) {
    return SearchAnchor(
      searchController: widget.searchController,
      viewBackgroundColor: Theme.of(context).colorScheme.surface,
      viewConstraints: const BoxConstraints(maxHeight: 400),
      builder: (context, controller) {
        return ReplioSearchBar(
          controller: controller,
          hint: widget.hint,
          onTap: () => controller.openView(),
          onChanged: (v) {
            widget.onChanged?.call(v);
            setState(() {});
          },
          onSubmitted: (_) {},
          trailing: widget.trailing,
        );
      },
      suggestionsBuilder: (context, controller) {
        return [
          _DebouncedProductSuggestions(
            query: controller.text,
            inventoryOnly: widget.inventoryOnly,
            onSelect: (p) {
              widget.onProductSelected?.call(p);
              controller
                ..text = p.name
                ..selection = TextSelection.collapsed(offset: p.name.length);
              controller.closeView(p.name);
            },
          ),
        ];
      },
    );
  }
}

class _DebouncedProductSuggestions extends ConsumerStatefulWidget {
  const _DebouncedProductSuggestions({
    required this.query,
    required this.inventoryOnly,
    required this.onSelect,
  });

  final String query;
  final List<InventoryRow>? inventoryOnly;
  final void Function(Product p) onSelect;

  @override
  ConsumerState<_DebouncedProductSuggestions> createState() =>
      _DebouncedProductSuggestionsState();
}

class _DebouncedProductSuggestionsState extends ConsumerState<_DebouncedProductSuggestions> {
  Timer? _debounce;
  Future<List<Product>>? _future;
  String _scheduledQuery = '';

  @override
  void initState() {
    super.initState();
    _kick(widget.query);
  }

  @override
  void didUpdateWidget(covariant _DebouncedProductSuggestions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query != widget.query) {
      _kick(widget.query);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _kick(String q) {
    _debounce?.cancel();
    final inv = widget.inventoryOnly;
    final trimmed = q.trim();
    if (inv != null && trimmed.length < 2) {
      setState(() {
        _future = Future.value(inv.map((e) => e.product).take(28).toList());
        return;
      });
      return;
    }
    if (inv == null && trimmed.length < 2) {
      setState(() {
        _future = Future<List<Product>>.value([]);
        return;
      });
      return;
    }
    _scheduledQuery = q;
    _debounce = Timer(const Duration(milliseconds: 320), () {
      if (!mounted) return;
      final scheduled = _scheduledQuery;
      final fut = _load(scheduled);
      setState(() {
        _future = fut;
        return;
      });
    });
  }

  Future<List<Product>> _load(String raw) async {
    final q = raw.trim();
    final inv = widget.inventoryOnly;
    if (inv != null) {
      if (q.length < 2) {
        return inv.map((e) => e.product).take(28).toList();
      }
      final api = ref.read(replioApiProvider);
      final items = await api.catalogSuggest(q, limit: 30);
      final allowed = inv.map((e) => e.productId).toSet();
      final out = <Product>[];
      for (final it in items) {
        if (it.kind == 'local' && it.product != null && allowed.contains(it.product!.id)) {
          out.add(it.product!);
        }
      }
      final low = q.toLowerCase();
      for (final r in inv) {
        final p = r.product;
        if ((p.name.toLowerCase().contains(low) || p.sku.toLowerCase().contains(low)) &&
            !out.any((x) => x.id == p.id)) {
          out.add(p);
        }
      }
      return out;
    }
    if (q.length < 2) {
      return [];
    }
    final api = ref.read(replioApiProvider);
    final items = await api.catalogSuggest(q, limit: 30);
    return items
        .where((it) => it.kind == 'local' && it.product != null)
        .map((it) => it.product!)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final inv = widget.inventoryOnly;
    final q = widget.query.trim();
    final t = Theme.of(context).textTheme;
    final low = Theme.of(context).colorScheme.onSurfaceVariant;

    if (inv != null && inv.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          'Add products to your catalogue first.',
          style: t.bodyMedium?.copyWith(color: low),
        ),
      );
    }

    if (inv == null && q.length < 2) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          'Type at least 2 characters to search.',
          style: t.bodyMedium?.copyWith(color: low),
        ),
      );
    }

    return FutureBuilder<List<Product>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }
        final list = snap.data ?? [];
        if (list.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'No matches',
              style: t.bodyMedium?.copyWith(color: low),
            ),
          );
        }
        return ListView.separated(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: list.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (context, i) {
            final p = list[i];
            final u = AppConfig.resolveMediaUrl(p.imageUrl);
            return ListTile(
              dense: true,
              leading: u != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: CachedNetworkImage(
                        imageUrl: u,
                        width: 44,
                        height: 44,
                        fit: BoxFit.cover,
                        errorWidget: (_, __, ___) => const Icon(Icons.inventory_2_outlined),
                      ),
                    )
                  : const Icon(Icons.inventory_2_outlined),
              title: Text(
                p.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: t.titleSmall?.copyWith(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                p.sku,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.labelSmall?.copyWith(color: low),
              ),
              onTap: () => widget.onSelect(p),
            );
          },
        );
      },
    );
  }
}
