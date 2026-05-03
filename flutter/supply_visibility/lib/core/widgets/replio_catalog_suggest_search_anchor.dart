import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/replio_api.dart';
import '../app_providers.dart';
import '../config/app_config.dart';
import 'replio_shimmer.dart';
import 'replio_ui_kit.dart';

/// Search-as-you-type for [catalogSuggest] (local + external listings) — add-to-catalogue flow.
class ReplioCatalogSuggestSearchAnchor extends ConsumerStatefulWidget {
  const ReplioCatalogSuggestSearchAnchor({
    super.key,
    required this.searchController,
    this.hint = 'Name, brand, or barcode…',
    required this.importingCode,
    required this.onImportExternal,
  });

  final SearchController searchController;
  final String hint;
  final String? importingCode;
  final Future<void> Function(String code) onImportExternal;

  @override
  ConsumerState<ReplioCatalogSuggestSearchAnchor> createState() =>
      _ReplioCatalogSuggestSearchAnchorState();
}

class _ReplioCatalogSuggestSearchAnchorState
    extends ConsumerState<ReplioCatalogSuggestSearchAnchor> {
  @override
  void initState() {
    super.initState();
    widget.searchController.addListener(_onQuery);
  }

  @override
  void didUpdateWidget(covariant ReplioCatalogSuggestSearchAnchor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.searchController != widget.searchController) {
      oldWidget.searchController.removeListener(_onQuery);
      widget.searchController.addListener(_onQuery);
    }
  }

  @override
  void dispose() {
    widget.searchController.removeListener(_onQuery);
    super.dispose();
  }

  void _onQuery() => setState(() {});

  @override
  Widget build(BuildContext context) {
    return SearchAnchor(
      searchController: widget.searchController,
      viewBackgroundColor: Theme.of(context).colorScheme.surface,
      viewConstraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.55,
      ),
      builder: (context, controller) {
        return ReplioSearchBar(
          controller: controller,
          hint: widget.hint,
          onTap: () => controller.openView(),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) {},
        );
      },
      suggestionsBuilder: (context, controller) {
        return [
          _DebouncedCatalogSuggestList(
            query: controller.text,
            importingCode: widget.importingCode,
            onImportExternal: widget.onImportExternal,
          ),
        ];
      },
    );
  }
}

class _DebouncedCatalogSuggestList extends ConsumerStatefulWidget {
  const _DebouncedCatalogSuggestList({
    required this.query,
    required this.importingCode,
    required this.onImportExternal,
  });

  final String query;
  final String? importingCode;
  final Future<void> Function(String code) onImportExternal;

  @override
  ConsumerState<_DebouncedCatalogSuggestList> createState() =>
      _DebouncedCatalogSuggestListState();
}

class _DebouncedCatalogSuggestListState extends ConsumerState<_DebouncedCatalogSuggestList> {
  Timer? _debounce;
  Future<List<CatalogSuggestItem>>? _future;

  @override
  void initState() {
    super.initState();
    _kick(widget.query);
  }

  @override
  void didUpdateWidget(covariant _DebouncedCatalogSuggestList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query != widget.query) _kick(widget.query);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _kick(String q) {
    _debounce?.cancel();
    final t = q.trim();
    if (t.length < 2) {
      setState(() {
        _future = Future<List<CatalogSuggestItem>>.value([]);
        return;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      final query = t;
      final fut = _load(query);
      setState(() {
        _future = fut;
        return;
      });
    });
  }

  Future<List<CatalogSuggestItem>> _load(String q) async {
    final api = ref.read(replioApiProvider);
    return api.catalogSuggest(q, limit: 30);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final q = widget.query.trim();
    final low = Theme.of(context).colorScheme.onSurfaceVariant;

    if (q.length < 2) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          'Type at least 2 characters',
          style: t.bodyMedium?.copyWith(color: low),
        ),
      );
    }

    return FutureBuilder<List<CatalogSuggestItem>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const Padding(
            padding: EdgeInsets.all(20),
            child: Center(child: LinearProgressIndicator()),
          );
        }
        final items = snap.data ?? [];
        if (items.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Text('No matches', style: t.bodyMedium?.copyWith(color: low)),
          );
        }
        return ListView.separated(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(height: 6),
          itemBuilder: (context, i) {
            final it = items[i];
            if (it.kind == 'local' && it.product != null) {
              final p = it.product!;
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                minLeadingWidth: 56,
                leading: _SuggestThumb(url: p.imageUrl),
                title: Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text('Already in your catalogue · ${p.sku}'),
                trailing: const Icon(Icons.inventory_2_outlined),
              );
            }
            if (it.kind == 'external') {
              final busy = widget.importingCode == it.code;
              return Card(
                margin: EdgeInsets.zero,
                elevation: 0,
                color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SuggestThumb(url: it.imageUrl),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              it.name ?? '',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: t.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              it.brand ?? 'Online listing',
                              style: t.bodySmall?.copyWith(color: low),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton(
                                onPressed: busy || it.code == null
                                    ? null
                                    : () => widget.onImportExternal(it.code!),
                                child: busy
                                    ? const ReplioShimmerInline(size: 20, onPrimary: true)
                                    : const Text('Add to catalogue'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }
            return const SizedBox.shrink();
          },
        );
      },
    );
  }
}

class _SuggestThumb extends StatelessWidget {
  const _SuggestThumb({this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    if (url == null || url!.isEmpty) {
      return const SizedBox(
        width: 52,
        height: 52,
        child: Icon(Icons.image_not_supported_outlined, size: 28),
      );
    }
    final resolved = AppConfig.resolveMediaUrl(url) ?? url!;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: CachedNetworkImage(
        imageUrl: resolved,
        width: 52,
        height: 52,
        fit: BoxFit.cover,
        placeholder: (_, __) => const SizedBox(
          width: 52,
          height: 52,
          child: Center(child: ReplioShimmerInline(size: 20)),
        ),
        errorWidget: (_, __, ___) => const Icon(Icons.broken_image_outlined),
      ),
    );
  }
}
