import 'product_model.dart';

enum OrderStatus {
  pending,
  accepted,
  rejected,
  fulfilled,
  cancelled,
}

OrderStatus orderStatusFromApi(String s) {
  switch (s) {
    case 'PENDING':
      return OrderStatus.pending;
    case 'ACCEPTED':
      return OrderStatus.accepted;
    case 'REJECTED':
      return OrderStatus.rejected;
    case 'FULFILLED':
      return OrderStatus.fulfilled;
    case 'CANCELLED':
      return OrderStatus.cancelled;
    default:
      return OrderStatus.pending;
  }
}

String orderStatusToApi(OrderStatus s) {
  switch (s) {
    case OrderStatus.pending:
      return 'PENDING';
    case OrderStatus.accepted:
      return 'ACCEPTED';
    case OrderStatus.rejected:
      return 'REJECTED';
    case OrderStatus.fulfilled:
      return 'FULFILLED';
    case OrderStatus.cancelled:
      return 'CANCELLED';
  }
}

class OrderItem {
  OrderItem({
    required this.id,
    required this.productId,
    required this.quantity,
    this.orderUnit,
    this.product,
  });

  factory OrderItem.fromJson(Map<String, dynamic> json) {
    return OrderItem(
      id: json['id'] as String,
      productId: json['productId'] as String,
      quantity: json['quantity'] as int,
      orderUnit: json['orderUnit'] as String?,
      product: json['product'] != null
          ? Product.fromJson(json['product'] as Map<String, dynamic>)
          : null,
    );
  }

  final String id;
  final String productId;
  final int quantity;
  /// How the retailer ordered (pcs, pack, …); API may omit on old rows.
  final String? orderUnit;
  final Product? product;

  /// e.g. `× 3 pack`
  String get quantityWithUnit {
    final o = orderUnit?.trim();
    if (o != null && o.isNotEmpty) {
      return '× $quantity $o';
    }
    final suffix = product?.unitLabel ?? 'units';
    return '× $quantity $suffix';
  }
}

class Order {
  Order({
    required this.id,
    required this.orderNumber,
    required this.retailerId,
    required this.distributorId,
    required this.status,
    this.notes,
    required this.items,
    required this.createdAt,
    this.retailerName,
    this.distributorName,
  });

  factory Order.fromJson(Map<String, dynamic> json) {
    final itemsRaw = json['items'] as List<dynamic>? ?? [];
    return Order(
      id: json['id'] as String,
      orderNumber: json['orderNumber'] as String,
      retailerId: json['retailerId'] as String,
      distributorId: json['distributorId'] as String,
      status: orderStatusFromApi(json['status'] as String),
      notes: json['notes'] as String?,
      items: itemsRaw
          .map((e) => OrderItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      createdAt: DateTime.parse(json['createdAt'] as String),
      retailerName: _partyDisplayName(json['retailer']),
      distributorName: _partyDisplayName(json['distributor']),
    );
  }

  final String id;
  final String orderNumber;
  final String retailerId;
  final String distributorId;
  final OrderStatus status;
  final String? notes;
  final List<OrderItem> items;
  final DateTime createdAt;

  /// When API joins retailer/distributor (list/detail).
  final String? retailerName;
  final String? distributorName;
}

String? _partyDisplayName(dynamic raw) {
  if (raw is! Map<String, dynamic>) return null;
  final dn = raw['displayName'] as String?;
  if (dn != null && dn.trim().isNotEmpty) return dn.trim();
  final rp = raw['retailerProfile'] as Map<String, dynamic>?;
  final rb = rp?['businessName'] as String?;
  if (rb != null && rb.trim().isNotEmpty) return rb.trim();
  final dp = raw['distributorProfile'] as Map<String, dynamic>?;
  final db = dp?['businessName'] as String?;
  if (db != null && db.trim().isNotEmpty) return db.trim();
  return null;
}
