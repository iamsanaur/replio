class Product {
  Product({
    required this.id,
    required this.sku,
    required this.name,
    this.description,
    this.unit,
    this.category,
    this.brand,
    this.imageUrl,
    this.barcode,
    this.dataSource,
  });

  factory Product.fromJson(Map<String, dynamic> json) {
    return Product(
      id: json['id'] as String? ?? '',
      sku: json['sku'] as String? ?? '',
      name: json['name'] as String? ?? 'Product',
      description: json['description'] as String?,
      unit: json['unit'] as String?,
      category: json['category'] as String?,
      brand: json['brand'] as String?,
      imageUrl: json['imageUrl'] as String?,
      barcode: json['barcode'] as String?,
      dataSource: json['dataSource'] as String?,
    );
  }

  final String id;
  final String sku;
  final String name;
  final String? description;
  final String? unit;
  final String? category;
  final String? brand;
  final String? imageUrl;
  final String? barcode;
  final String? dataSource;

  /// For quantity UI (falls back when unset; normalizes DB default `unit`).
  String get unitLabel {
    final raw = unit?.trim();
    if (raw == null || raw.isEmpty) return 'units';
    if (raw.toLowerCase() == 'unit') return 'units';
    return raw;
  }
}
