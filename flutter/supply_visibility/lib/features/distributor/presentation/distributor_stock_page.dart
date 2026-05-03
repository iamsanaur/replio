import 'dart:async';
import 'dart:io' show File;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/app_providers.dart';
import '../../../core/models/inventory_model.dart';
import '../../../core/models/product_model.dart';
import '../../../core/theme/replio_theme.dart';
import '../../../core/widgets/replio_catalog_product_search_anchor.dart';
import '../../../core/widgets/replio_catalog_suggest_search_anchor.dart';
import '../../../core/widgets/replio_shimmer.dart';
import '../../../core/widgets/replio_ui_kit.dart';

class DistributorStockPage extends ConsumerStatefulWidget {
  const DistributorStockPage({super.key});

  @override
  ConsumerState<DistributorStockPage> createState() =>
      _DistributorStockPageState();
}

class _DistributorStockPageState extends ConsumerState<DistributorStockPage> {
  static const _pageSize = 40;

  final _search = SearchController();
  final _scrollController = ScrollController();
  Timer? _searchDebounce;

  List<Product> _catalog = [];
  List<InventoryRow> _inventory = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  int _nextSkip = 0;

  String? _myId;
  String? _inventorySyncedFor;
  /// Prevents double-submit while a stock PATCH is in flight.
  String? _updatingProductId;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _search.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_loading || _loadingMore || !_hasMore) return;
    final pos = _scrollController.position;
    if (!pos.hasPixels) return;
    if (pos.pixels >= pos.maxScrollExtent - 520) {
      _loadMore();
    }
  }

  Future<void> _bootstrap() async {
    final session = ref.read(authNotifierProvider).valueOrNull;
    _myId = session?.user.id;
    await _loadCatalog(reset: true);
    await _loadInventory();
  }

  Future<void> _loadCatalog({bool reset = true}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _nextSkip = 0;
        _hasMore = true;
      });
    }
    try {
      final api = ref.read(replioApiProvider);
      final q = _search.text.trim();
      final batch = await api.listProducts(
        skip: 0,
        take: _pageSize,
        q: q.isEmpty ? null : q,
      );
      if (!mounted) return;
      setState(() {
        _catalog = batch;
        _nextSkip = batch.length;
        _hasMore = batch.length >= _pageSize;
        _loading = false;
        _loadingMore = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _catalog = [];
          _loading = false;
          _loadingMore = false;
          _hasMore = false;
        });
      }
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || _loading) return;
    setState(() => _loadingMore = true);
    try {
      final api = ref.read(replioApiProvider);
      final q = _search.text.trim();
      final batch = await api.listProducts(
        skip: _nextSkip,
        take: _pageSize,
        q: q.isEmpty ? null : q,
      );
      if (!mounted) return;
      setState(() {
        _catalog = [..._catalog, ...batch];
        _nextSkip += batch.length;
        _hasMore = batch.length >= _pageSize;
        _loadingMore = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _onSearchChanged(String _) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted) _loadCatalog(reset: true);
    });
  }

  Future<void> _loadInventory() async {
    final id = _myId;
    if (id == null) return;
    try {
      final api = ref.read(replioApiProvider);
      final rows = await api.getDistributorInventory(id);
      if (mounted) setState(() => _inventory = rows);
    } catch (_) {}
  }

  StockStatus? _statusForProduct(String productId) {
    try {
      return _inventory.firstWhere((e) => e.productId == productId).status;
    } catch (_) {
      return null;
    }
  }

  Future<void> _setStatus(Product p, StockStatus s) async {
    if (_updatingProductId != null) return;
    setState(() => _updatingProductId = p.id);
    try {
      final api = ref.read(replioApiProvider);
      final row = await api.updateInventory(
        productId: p.id,
        status: stockStatusToApi(s),
        quantityHint: s == StockStatus.limited ? 10 : null,
      );
      setState(() {
        final idx = _inventory.indexWhere((e) => e.productId == p.id);
        if (idx >= 0) {
          _inventory[idx] = row;
        } else {
          _inventory = [..._inventory, row];
        }
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              switch (s) {
                StockStatus.inStock => 'Marked in stock',
                StockStatus.limited => 'Marked limited',
                StockStatus.outOfStock => 'Marked out of stock',
              },
            ),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    } finally {
      if (mounted) setState(() => _updatingProductId = null);
    }
  }

  Future<void> _openAddFromCatalog() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        final h = MediaQuery.of(ctx).size.height * 0.85;
        return SizedBox(
          height: h,
          child: _AddProductSheet(
            onDone: () {
              Navigator.of(ctx).pop();
              _loadCatalog(reset: true);
            },
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(authNotifierProvider).valueOrNull?.user.id;
    if (uid != null && uid != _inventorySyncedFor) {
      _inventorySyncedFor = uid;
      _myId = uid;
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadInventory());
    }

    return Stack(
      children: [
        CustomScrollView(
          controller: _scrollController,
          cacheExtent: 600,
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              sliver: SliverToBoxAdapter(
                child: ReplioSectionHeader(
                  title: 'Your catalogue',
                  subtitle:
                      'Search or scroll to load more. Add products from the catalog or enter details manually, then tap availability.',
                  action: TextButton.icon(
                    onPressed: _openAddFromCatalog,
                    icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
                    label: const Text('Add product'),
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverToBoxAdapter(
                child: ReplioCatalogProductSearchAnchor(
                  searchController: _search,
                  hint: 'Search name, SKU, brand, barcode…',
                  onChanged: _onSearchChanged,
                  onProductSelected: (p) {
                    _search.text = p.name;
                    _loadCatalog(reset: true);
                  },
                  trailing: IconButton(
                    icon: const Icon(Icons.tune_rounded),
                    onPressed: () => _loadCatalog(reset: true),
                  ),
                ),
              ),
            ),
            const SliverPadding(
              padding: EdgeInsets.only(top: 8),
            ),
            if (_loading)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: ReplioShimmerLoading()),
              )
            else if (_catalog.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: ReplioEmptyState(
                  title: 'No products',
                  subtitle: 'Try another search, add from the catalog, or create a product manually.',
                  icon: Icons.inventory_2_outlined,
                ),
              )
            else ...[
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, i) {
                      final p = _catalog[i];
                      final current = _statusForProduct(p.id);
                      final busy = _updatingProductId == p.id;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: _StockListRow(
                          product: p,
                          pastel: replioPastelFor(p.id),
                          status: current,
                          busy: busy,
                          onPick: (s) => _setStatus(p, s),
                        ),
                      );
                    },
                    childCount: _catalog.length,
                  ),
                ),
              ),
              if (_loadingMore)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: 24),
                    child: Center(child: ReplioShimmerLoading()),
                  ),
                ),
              if (!_loadingMore && !_hasMore && _catalog.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 100),
                    child: Center(
                      child: Text(
                        'End of list',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                      ),
                    ),
                  ),
                ),
              if (_hasMore && !_loadingMore)
                const SliverToBoxAdapter(child: SizedBox(height: 88)),
            ],
          ],
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton.extended(
            onPressed: _openAddFromCatalog,
            icon: const Icon(Icons.add_shopping_cart_rounded),
            label: const Text('Add product'),
          ),
        ),
      ],
    );
  }
}

enum _AddTab { search, manual }

class _AddProductSheet extends ConsumerStatefulWidget {
  const _AddProductSheet({required this.onDone});

  final VoidCallback onDone;

  @override
  ConsumerState<_AddProductSheet> createState() => _AddProductSheetState();
}

class _AddProductSheetState extends ConsumerState<_AddProductSheet> {
  _AddTab _tab = _AddTab.search;

  final _catalogSearch = SearchController();
  String? _importingCode;

  final _formKey = GlobalKey<FormState>();
  final _skuCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _brandCtrl = TextEditingController();
  final _unitCtrl = TextEditingController();
  final _categoryCtrl = TextEditingController();
  final _barcodeCtrl = TextEditingController();
  final _imageUrlCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  bool _savingManual = false;
  String? _pickedImagePath;

  @override
  void dispose() {
    _catalogSearch.dispose();
    _skuCtrl.dispose();
    _nameCtrl.dispose();
    _brandCtrl.dispose();
    _unitCtrl.dispose();
    _categoryCtrl.dispose();
    _barcodeCtrl.dispose();
    _imageUrlCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _importExternal(String code) async {
    setState(() => _importingCode = code);
    try {
      final api = ref.read(replioApiProvider);
      await api.importCatalogByCode(code);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Added to your catalogue — set stock on the list')),
        );
        widget.onDone();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    } finally {
      if (mounted) setState(() => _importingCode = null);
    }
  }

  Future<void> _saveManual() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _savingManual = true);
    try {
      final api = ref.read(replioApiProvider);
      String? imageUrl = _imageUrlCtrl.text.trim().isEmpty ? null : _imageUrlCtrl.text.trim();
      if (_pickedImagePath != null) {
        imageUrl = await api.uploadProductPhoto(_pickedImagePath!);
      }
      await api.createManualProduct(
        sku: _skuCtrl.text.trim(),
        name: _nameCtrl.text.trim(),
        description: _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim(),
        unit: _unitCtrl.text.trim().isEmpty ? null : _unitCtrl.text.trim(),
        category: _categoryCtrl.text.trim().isEmpty ? null : _categoryCtrl.text.trim(),
        brand: _brandCtrl.text.trim().isEmpty ? null : _brandCtrl.text.trim(),
        imageUrl: imageUrl,
        barcode: _barcodeCtrl.text.trim().isEmpty ? null : _barcodeCtrl.text.trim(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Product created — set stock on the list')),
        );
        widget.onDone();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    } finally {
      if (mounted) setState(() => _savingManual = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final pad = MediaQuery.paddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 12 + pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Add product', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(
            'Search the shared catalogue or create a product yourself.',
            style: t.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          SegmentedButton<_AddTab>(
            segments: const [
              ButtonSegment(
                value: _AddTab.search,
                label: Text('Search'),
                icon: Icon(Icons.search_rounded),
              ),
              ButtonSegment(
                value: _AddTab.manual,
                label: Text('Manual'),
                icon: Icon(Icons.edit_note_rounded),
              ),
            ],
            selected: {_tab},
            onSelectionChanged: (s) {
              if (s.isEmpty) return;
              setState(() => _tab = s.first);
            },
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _tab == _AddTab.search ? _buildSearchTab(t) : _buildManualTab(t),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchTab(TextTheme t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReplioCatalogSuggestSearchAnchor(
          searchController: _catalogSearch,
          importingCode: _importingCode,
          onImportExternal: _importExternal,
        ),
        const SizedBox(height: 12),
        Text(
          'Tap the field, type at least 2 characters, then choose a match from the list. '
          'External items can be added with one tap.',
          style: t.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            height: 1.35,
          ),
        ),
      ],
    );
  }

  Widget _buildManualTab(TextTheme t) {
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 8),
        children: [
          TextFormField(
            controller: _skuCtrl,
            decoration: const InputDecoration(
              labelText: 'SKU',
              hintText: 'Unique code, e.g. MAGGI-2MIN-70',
              border: OutlineInputBorder(),
            ),
            textCapitalization: TextCapitalization.characters,
            validator: (v) =>
                v == null || v.trim().isEmpty ? 'Enter a SKU' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _nameCtrl,
            decoration: const InputDecoration(
              labelText: 'Product name',
              border: OutlineInputBorder(),
            ),
            validator: (v) =>
                v == null || v.trim().isEmpty ? 'Enter a name' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _brandCtrl,
            decoration: const InputDecoration(
              labelText: 'Brand (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _unitCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Unit (optional)',
                    hintText: 'piece, kg, carton…',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _categoryCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Category (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _barcodeCtrl,
            decoration: const InputDecoration(
              labelText: 'Barcode (optional)',
              border: OutlineInputBorder(),
            ),
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_pickedImagePath != null && !kIsWeb)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.file(
                      File(_pickedImagePath!),
                      width: 56,
                      height: 56,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const SizedBox(
                        width: 56,
                        height: 56,
                        child: Icon(Icons.image_rounded),
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _savingManual
                      ? null
                      : () async {
                          final x = await ImagePicker().pickImage(
                            source: ImageSource.gallery,
                            maxWidth: 1600,
                            imageQuality: 85,
                          );
                          if (x != null) {
                            setState(() => _pickedImagePath = x.path);
                          }
                        },
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: Text(_pickedImagePath == null ? 'Upload photo' : 'Change photo'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _imageUrlCtrl,
            decoration: const InputDecoration(
              labelText: 'Or paste image URL (optional)',
              border: OutlineInputBorder(),
            ),
            keyboardType: TextInputType.url,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _descCtrl,
            decoration: const InputDecoration(
              labelText: 'Description (optional)',
              border: OutlineInputBorder(),
            ),
            maxLines: 3,
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _savingManual ? null : _saveManual,
            child: _savingManual
                ? const ReplioShimmerInline(size: 22, onPrimary: true)
                : const Text('Create product'),
          ),
        ],
      ),
    );
  }
}

/// Compact row: thumbnail + text, then one dense row of stock actions (fast to scan and tap).
class _StockListRow extends StatelessWidget {
  const _StockListRow({
    required this.product,
    required this.pastel,
    required this.status,
    required this.busy,
    required this.onPick,
  });

  final Product product;
  final Color pastel;
  final StockStatus? status;
  final bool busy;
  final ValueChanged<StockStatus> onPick;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final onVar = Theme.of(context).colorScheme.onSurfaceVariant;

    return Material(
      color: ReplioColors.white,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: ReplioColors.outlineSoft),
        ),
        child: AbsorbPointer(
          absorbing: busy,
          child: Opacity(
            opacity: busy ? 0.65 : 1,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 7, 8, 7),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      _CatalogThumb(url: product.imageUrl, pastel: pastel),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              product.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: t.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                height: 1.2,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              product.sku,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.bodySmall?.copyWith(
                                color: onVar,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (busy) const ReplioShimmerInline(size: 20),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: _StockTapTarget(
                          shortLabel: 'In',
                          tooltip: 'In stock',
                          icon: Icons.check_circle_rounded,
                          selected: status == StockStatus.inStock,
                          color: const Color(0xFF1B5E20),
                          onTap: () => onPick(StockStatus.inStock),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _StockTapTarget(
                          shortLabel: 'Ltd',
                          tooltip: 'Limited',
                          icon: Icons.hourglass_top_rounded,
                          selected: status == StockStatus.limited,
                          color: const Color(0xFFE65100),
                          onTap: () => onPick(StockStatus.limited),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _StockTapTarget(
                          shortLabel: 'Out',
                          tooltip: 'Out of stock',
                          icon: Icons.cancel_rounded,
                          selected: status == StockStatus.outOfStock,
                          color: const Color(0xFFB71C1C),
                          onTap: () => onPick(StockStatus.outOfStock),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CatalogThumb extends StatelessWidget {
  const _CatalogThumb({this.url, required this.pastel});

  final String? url;
  final Color pastel;

  @override
  Widget build(BuildContext context) {
    const size = 48.0;
    if (url == null || url!.isEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: ColoredBox(
          color: pastel,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(
              Icons.inventory_2_rounded,
              size: 22,
              color: ReplioColors.navy.withValues(alpha: 0.45),
            ),
          ),
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: CachedNetworkImage(
        imageUrl: url!,
        width: size,
        height: size,
        fit: BoxFit.cover,
        placeholder: (_, __) => ColoredBox(
          color: pastel,
          child: const SizedBox(
            width: size,
            height: size,
            child: Center(
              child: ReplioShimmerInline(size: 18),
            ),
          ),
        ),
        errorWidget: (_, __, ___) => ColoredBox(
          color: pastel,
          child: const SizedBox(
            width: size,
            height: size,
            child: Icon(Icons.inventory_2_rounded, size: 22),
          ),
        ),
      ),
    );
  }
}

class _StockTapTarget extends StatelessWidget {
  const _StockTapTarget({
    required this.shortLabel,
    required this.tooltip,
    required this.icon,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final String shortLabel;
  final String tooltip;
  final IconData icon;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: selected ? color.withValues(alpha: 0.12) : ReplioColors.white,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected ? color : ReplioColors.outlineSoft,
                width: selected ? 2 : 1,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: selected ? color : cs.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    shortLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                          fontSize: 12,
                          color: selected ? color : cs.onSurface,
                        ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
