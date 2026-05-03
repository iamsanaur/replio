import 'package:dio/dio.dart';

import '../config/app_config.dart';
import '../models/models.dart';

class CatalogSuggestItem {
  CatalogSuggestItem({
    required this.kind,
    this.product,
    this.code,
    this.name,
    this.brand,
    this.imageUrl,
  });

  factory CatalogSuggestItem.fromJson(Map<String, dynamic> json) {
    final kind = json['kind'] as String? ?? 'local';
    return CatalogSuggestItem(
      kind: kind,
      product: json['product'] != null
          ? Product.fromJson(json['product'] as Map<String, dynamic>)
          : null,
      code: json['code'] as String?,
      name: json['name'] as String?,
      brand: json['brand'] as String?,
      imageUrl: json['imageUrl'] as String?,
    );
  }

  final String kind;
  final Product? product;
  final String? code;
  final String? name;
  final String? brand;
  final String? imageUrl;
}

class ReplioApiException implements Exception {
  ReplioApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}

double? _asDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

class ReplioApi {
  ReplioApi(this._dio);

  final Dio _dio;

  static Dio createDio({String? Function()? getToken}) {
    final dio = Dio(
      BaseOptions(
        baseUrl: AppConfig.apiBaseUrl,
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 45),
        headers: {'Content-Type': 'application/json'},
      ),
    );
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final t = getToken?.call();
          if (t != null && t.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $t';
          }
          if (options.data is FormData) {
            options.headers.remove('Content-Type');
          } else {
            options.headers['Content-Type'] = 'application/json';
          }
          return handler.next(options);
        },
      ),
    );
    return dio;
  }

  Future<({String accessToken, UserMe user})> verifyOtp({
    required String idToken,
    String? role,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/auth/verify-otp',
      data: {
        'idToken': idToken,
        if (role != null) 'role': role,
      },
    );
    final data = res.data!;
    final user = UserMe.fromJson(data['user'] as Map<String, dynamic>);
    return (accessToken: data['accessToken'] as String, user: user);
  }

  Future<UserMe> getMe() async {
    final res = await _dio.get<Map<String, dynamic>>('/users/me');
    return UserMe.fromJson(res.data!);
  }

  Future<UserMe> patchMe(Map<String, dynamic> body) async {
    final res = await _dio.patch<Map<String, dynamic>>('/users/me', data: body);
    return UserMe.fromJson(res.data!);
  }

  Future<PublicProfile> getPublicProfile(String userId) async {
    final res = await _dio.get<Map<String, dynamic>>('/users/$userId/public');
    return PublicProfile.fromJson(res.data!);
  }

  Future<String> uploadProfilePhoto(String filePath, {String? filename}) async {
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(
        filePath,
        filename: filename ?? filePath.split(RegExp(r'[/\\]')).last,
      ),
    });
    final res = await _dio.post<Map<String, dynamic>>('/uploads/profile', data: formData);
    return res.data!['url'] as String;
  }

  Future<String> uploadProductPhoto(String filePath, {String? filename}) async {
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(
        filePath,
        filename: filename ?? filePath.split(RegExp(r'[/\\]')).last,
      ),
    });
    final res = await _dio.post<Map<String, dynamic>>('/uploads/product', data: formData);
    return res.data!['url'] as String;
  }

  Future<List<Product>> listProducts({
    int skip = 0,
    int take = 50,
    String? category,
    String? q,
  }) async {
    final res = await _dio.get<List<dynamic>>(
      '/products',
      queryParameters: {
        'skip': skip,
        'take': take,
        if (category != null) 'category': category,
        if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
      },
    );
    return (res.data ?? [])
        .map((e) => Product.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<Product>> autocomplete(String q, {int limit = 12}) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/products/autocomplete',
      queryParameters: {'q': q, 'limit': limit},
    );
    final items = res.data?['items'] as List<dynamic>? ?? [];
    return items.map((e) => Product.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Local DB + external catalogue suggestions (distributor add-to-stock).
  Future<List<CatalogSuggestItem>> catalogSuggest(String q, {int limit = 24}) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/products/catalog-suggest',
      queryParameters: {'q': q, 'limit': limit},
    );
    final raw = res.data?['items'] as List<dynamic>? ?? [];
    return raw.map((e) => CatalogSuggestItem.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<Product> importCatalogByCode(String code) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/products/import-openfoodfacts',
      data: {'code': code},
    );
    final p = res.data?['product'] as Map<String, dynamic>? ?? {};
    return Product.fromJson(p);
  }

  Future<Product> createManualProduct({
    required String sku,
    required String name,
    String? description,
    String? unit,
    String? category,
    String? brand,
    String? imageUrl,
    String? barcode,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/products/manual',
      data: {
        'sku': sku,
        'name': name,
        if (description != null && description.trim().isNotEmpty) 'description': description.trim(),
        if (unit != null && unit.trim().isNotEmpty) 'unit': unit.trim(),
        if (category != null && category.trim().isNotEmpty) 'category': category.trim(),
        if (brand != null && brand.trim().isNotEmpty) 'brand': brand.trim(),
        if (imageUrl != null && imageUrl.trim().isNotEmpty) 'imageUrl': imageUrl.trim(),
        if (barcode != null && barcode.trim().isNotEmpty) 'barcode': barcode.trim(),
      },
    );
    final p = res.data?['product'] as Map<String, dynamic>? ?? {};
    return Product.fromJson(p);
  }

  Future<List<Product>> searchProducts(String q, {double? lat, double? lng}) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/products/search',
      queryParameters: {
        'q': q,
        if (lat != null) 'lat': lat,
        if (lng != null) 'lng': lng,
      },
    );
    final items = res.data?['items'] as List<dynamic>? ?? [];
    return items.map((e) => Product.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<InventoryRow> updateInventory({
    required String productId,
    required String status,
    int? quantityHint,
  }) async {
    final res = await _dio.patch<Map<String, dynamic>>(
      '/inventory',
      data: {
        'productId': productId,
        'status': status,
        if (quantityHint != null) 'quantityHint': quantityHint,
      },
    );
    return InventoryRow.fromJson(res.data!);
  }

  Future<List<InventoryRow>> getDistributorInventory(
    String distributorId, {
    List<String>? productIds,
  }) async {
    final res = await _dio.get<List<dynamic>>(
      '/inventory/distributor/$distributorId',
      queryParameters: {
        if (productIds != null && productIds.isNotEmpty)
          'productIds': productIds.join(','),
      },
    );
    return (res.data ?? [])
        .map((e) => InventoryRow.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<Order> createOrder({
    required String distributorId,
    required List<Map<String, dynamic>> items,
    String? notes,
    String? pricingDealSessionId,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/orders',
      data: {
        'distributorId': distributorId,
        'items': items,
        if (notes != null) 'notes': notes,
        if (pricingDealSessionId != null) 'pricingDealSessionId': pricingDealSessionId,
      },
    );
    return Order.fromJson(res.data!);
  }

  Future<List<Order>> listOrders() async {
    final res = await _dio.get<List<dynamic>>('/orders');
    return (res.data ?? [])
        .map((e) => Order.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<CreditProfile> getCreditMe() async {
    final res = await _dio.get<Map<String, dynamic>>('/credit/me');
    return CreditProfile.fromJson(res.data!);
  }

  /// Distributor (or admin): retailer Replio Score when you share order history.
  Future<CreditProfile> getCreditForRetailer(String retailerId) async {
    final res = await _dio.get<Map<String, dynamic>>('/credit/retailers/$retailerId');
    return CreditProfile.fromJson(res.data!);
  }

  Future<Order> updateOrderStatus(
    String orderId, {
    required String status,
    String? notes,
  }) async {
    final res = await _dio.patch<Map<String, dynamic>>(
      '/orders/$orderId/status',
      data: {
        'status': status,
        if (notes != null) 'notes': notes,
      },
    );
    return Order.fromJson(res.data!);
  }

  Future<List<NearbyDistributor>> nearby({
    required double lat,
    required double lng,
    double maxKm = 80,
    int limit = 40,
  }) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/discovery/nearby',
      queryParameters: {
        'lat': lat,
        'lng': lng,
        'maxKm': maxKm,
        'limit': limit,
      },
    );
    final items = res.data?['items'] as List<dynamic>? ?? [];
    return items
        .map((e) => NearbyDistributor.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<RankedDistributor>> productAvailability({
    required String productId,
    required double lat,
    required double lng,
    double maxKm = 120,
  }) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/discovery/product-availability',
      queryParameters: {
        'productId': productId,
        'lat': lat,
        'lng': lng,
        'maxKm': maxKm,
      },
    );
    final items = res.data?['items'] as List<dynamic>? ?? [];
    return items
        .map((e) => RankedDistributor.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<TrendingItem>> trending({int days = 7, int limit = 20}) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/demand/trending',
      queryParameters: {'days': days, 'limit': limit},
    );
    final items = res.data?['items'] as List<dynamic>? ?? [];
    return items.map((e) => TrendingItem.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<List<DailyDemandRow>> dailyDemand({int days = 14}) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/demand/daily',
      queryParameters: {'days': days},
    );
    final items = res.data?['items'] as List<dynamic>? ?? [];
    return items.map((e) => DailyDemandRow.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<List<RunOutSuggestion>> runOutSuggestions() async {
    final res = await _dio.get<Map<String, dynamic>>('/demand/suggestions/run-out');
    final items = res.data?['items'] as List<dynamic>? ?? [];
    return items
        .map((e) => RunOutSuggestion.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<RatingOrderStatus> getRatingOrderStatus(String orderId) async {
    final res = await _dio.get<Map<String, dynamic>>('/ratings/order/$orderId');
    final d = res.data!;
    return RatingOrderStatus(
      canRate: d['canRate'] as bool? ?? false,
      existing: d['existing'] as Map<String, dynamic>?,
    );
  }

  Future<void> submitRating({
    required String orderId,
    required int rating,
    String? comment,
  }) async {
    await _dio.post<void>(
      '/ratings',
      data: {
        'orderId': orderId,
        'rating': rating,
        if (comment != null && comment.isNotEmpty) 'comment': comment,
      },
    );
  }

  Future<RatingSummary> getDistributorRatingSummary(String distributorId) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/ratings/distributor/$distributorId/summary',
    );
    return RatingSummary.fromJson(res.data!);
  }

  Future<RatingOrderStatus> getRetailerRatingOrderStatus(String orderId) async {
    final res = await _dio.get<Map<String, dynamic>>('/ratings/retailer/order/$orderId');
    final d = res.data!;
    return RatingOrderStatus(
      canRate: d['canRate'] as bool? ?? false,
      existing: d['existing'] as Map<String, dynamic>?,
    );
  }

  Future<void> submitRetailerRating({
    required String orderId,
    required int rating,
    String? comment,
  }) async {
    await _dio.post<void>(
      '/ratings/retailer',
      data: {
        'orderId': orderId,
        'rating': rating,
        if (comment != null && comment.isNotEmpty) 'comment': comment,
      },
    );
  }

  Future<RatingSummary> getRetailerRatingSummary(String retailerId) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/ratings/retailer/$retailerId/summary',
    );
    return RatingSummary.fromJson(res.data!);
  }

  Future<PricingPreviewResult> getPricingPreview({
    required String productId,
    required String distributorId,
    required int quantity,
    String? retailerId,
  }) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/pricing/preview',
      queryParameters: {
        'productId': productId,
        'distributorId': distributorId,
        'quantity': quantity,
        if (retailerId != null) 'retailerId': retailerId,
      },
    );
    return PricingPreviewResult.fromJson(res.data!);
  }

  Future<BestPriceResult> getBestPrice({
    required String productId,
    required int quantity,
    required double lat,
    required double lng,
    double maxKm = 80,
    int limit = 25,
    String? retailerId,
  }) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/best-price',
      queryParameters: {
        'productId': productId,
        'quantity': quantity,
        'lat': lat,
        'lng': lng,
        'maxKm': maxKm,
        'limit': limit,
        if (retailerId != null) 'retailerId': retailerId,
      },
    );
    return BestPriceResult.fromJson(res.data!);
  }

  Future<List<PricingRuleRow>> listPricingRules() async {
    final res = await _dio.get<List<dynamic>>('/pricing/rules');
    return (res.data ?? [])
        .map((e) => PricingRuleRow.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<PricingRuleRow> upsertPricingRule({
    required String productId,
    required double basePriceInr,
    double maxDiscountPercent = 25,
    List<Map<String, dynamic>>? tiers,
    String? retailerId,
    bool isActive = true,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/pricing/rules',
      data: {
        'productId': productId,
        'basePriceInr': basePriceInr,
        'maxDiscountPercent': maxDiscountPercent,
        if (tiers != null) 'tiers': tiers,
        if (retailerId != null) 'retailerId': retailerId,
        'isActive': isActive,
      },
    );
    return PricingRuleRow.fromJson(res.data!);
  }
}

class RatingOrderStatus {
  RatingOrderStatus({required this.canRate, this.existing});

  final bool canRate;
  final Map<String, dynamic>? existing;
}

class RatingSummary {
  RatingSummary({this.averageRating, required this.ratingCount});

  factory RatingSummary.fromJson(Map<String, dynamic> json) {
    return RatingSummary(
      averageRating: _asDouble(json['averageRating']),
      ratingCount: json['ratingCount'] as int? ?? 0,
    );
  }

  final double? averageRating;
  final int ratingCount;
}

class TrendingItem {
  TrendingItem({required this.product, required this.events});

  factory TrendingItem.fromJson(Map<String, dynamic> json) {
    final p = json['product'] as Map<String, dynamic>?;
    return TrendingItem(
      product: Product.fromJson(p ?? {}),
      events: json['events'] as int? ?? 0,
    );
  }

  final Product product;
  final int events;
}

class DailyDemandRow {
  DailyDemandRow({
    required this.product,
    required this.demandDate,
    required this.orderCount,
    required this.unitsOrdered,
  });

  factory DailyDemandRow.fromJson(Map<String, dynamic> json) {
    return DailyDemandRow(
      product: Product.fromJson(json['product'] as Map<String, dynamic>),
      demandDate: json['demandDate'] as String? ?? '',
      orderCount: json['orderCount'] as int? ?? 0,
      unitsOrdered: json['unitsOrdered'] as int? ?? 0,
    );
  }

  final Product product;
  final String demandDate;
  final int orderCount;
  final int unitsOrdered;
}
