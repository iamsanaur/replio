import 'product_model.dart';

enum StockStatus {
  inStock,
  limited,
  outOfStock,
}

StockStatus stockStatusFromApi(String s) {
  switch (s) {
    case 'IN_STOCK':
      return StockStatus.inStock;
    case 'LIMITED':
      return StockStatus.limited;
    case 'OUT_OF_STOCK':
      return StockStatus.outOfStock;
    default:
      return StockStatus.outOfStock;
  }
}

String stockStatusToApi(StockStatus s) {
  switch (s) {
    case StockStatus.inStock:
      return 'IN_STOCK';
    case StockStatus.limited:
      return 'LIMITED';
    case StockStatus.outOfStock:
      return 'OUT_OF_STOCK';
  }
}

class InventoryRow {
  InventoryRow({
    required this.id,
    required this.distributorId,
    required this.productId,
    required this.status,
    this.quantityHint,
    required this.product,
  });

  factory InventoryRow.fromJson(Map<String, dynamic> json) {
    return InventoryRow(
      id: json['id'] as String,
      distributorId: json['distributorId'] as String,
      productId: json['productId'] as String,
      status: stockStatusFromApi(json['status'] as String),
      quantityHint: json['quantityHint'] as int?,
      product: Product.fromJson(json['product'] as Map<String, dynamic>),
    );
  }

  final String id;
  final String distributorId;
  final String productId;
  final StockStatus status;
  final int? quantityHint;
  final Product product;
}
