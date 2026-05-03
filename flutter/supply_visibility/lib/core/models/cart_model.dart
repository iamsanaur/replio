/// One cart line: a product from a specific distributor (B2B: one order = one distributor).
class CartLine {
  CartLine({
    required this.productId,
    required this.productName,
    required this.distributorId,
    required this.distributorName,
    required this.quantity,
    required this.orderUnit,
  }) : assert(quantity > 0);

  final String productId;
  final String productName;
  final String distributorId;
  final String distributorName;
  final int quantity;
  final String orderUnit;

  /// Merge lines when adding the same SKU from the same distributor with the same unit.
  String get mergeKey => '$productId|$distributorId|${orderUnit.toLowerCase()}';

  CartLine copyWith({
    String? productId,
    String? productName,
    String? distributorId,
    String? distributorName,
    int? quantity,
    String? orderUnit,
  }) {
    return CartLine(
      productId: productId ?? this.productId,
      productName: productName ?? this.productName,
      distributorId: distributorId ?? this.distributorId,
      distributorName: distributorName ?? this.distributorName,
      quantity: quantity ?? this.quantity,
      orderUnit: orderUnit ?? this.orderUnit,
    );
  }

  /// Groups lines by distributor for checkout (one `POST /orders` per entry).
  static Map<String, List<CartLine>> groupByDistributor(List<CartLine> lines) {
    final map = <String, List<CartLine>>{};
    for (final line in lines) {
      map.putIfAbsent(line.distributorId, () => []).add(line);
    }
    return map;
  }
}
