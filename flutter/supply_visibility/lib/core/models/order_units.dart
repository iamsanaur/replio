import 'product_model.dart';

/// Units a retailer can choose when placing an order (count is in this unit).
abstract final class OrderUnits {
  OrderUnits._();

  static const List<(String code, String label)> options = [
    ('pcs', 'Pieces (pcs)'),
    ('pack', 'Pack'),
    ('carton', 'Carton'),
    ('box', 'Box'),
    ('case', 'Case'),
    ('kg', 'Kilogram (kg)'),
    ('l', 'Liter (l)'),
    ('dozen', 'Dozen'),
  ];

  static String labelForCode(String code) {
    final c = code.trim().toLowerCase();
    for (final o in options) {
      if (o.$1 == c) return o.$2;
    }
    return code;
  }

  /// Sensible default from catalog [Product.unit] when present.
  static String defaultCodeForProduct(Product p) {
    final u = p.unit?.trim().toLowerCase();
    if (u == null || u.isEmpty || u == 'unit') return 'pcs';
    if (u.contains('pack')) return 'pack';
    if (u.contains('carton') || u.contains('ctn')) return 'carton';
    if (u.contains('box')) return 'box';
    if (u.contains('case')) return 'case';
    if (u.contains('kg') || u.contains('kilogram')) return 'kg';
    if (u.contains('liter') || u.contains('litre') || u == 'l') return 'l';
    if (u.contains('dozen')) return 'dozen';
    if (u.contains('pcs') || u.contains('piece')) return 'pcs';
    for (final o in options) {
      if (u == o.$1) return o.$1;
    }
    return 'pcs';
  }
}
