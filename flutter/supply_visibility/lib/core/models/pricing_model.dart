double _n(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? 0;
  return 0;
}

class PricingComputed {
  PricingComputed({
    required this.unitPriceInr,
    required this.lineTotalInr,
    required this.discountPercentApplied,
    required this.floorPriceInr,
    required this.rawUnitPriceInr,
  });

  factory PricingComputed.fromJson(Map<String, dynamic> json) {
    return PricingComputed(
      unitPriceInr: _n(json['unitPriceInr']),
      lineTotalInr: _n(json['lineTotalInr']),
      discountPercentApplied: _n(json['discountPercentApplied']),
      floorPriceInr: _n(json['floorPriceInr']),
      rawUnitPriceInr: _n(json['rawUnitPriceInr']),
    );
  }

  final double unitPriceInr;
  final double lineTotalInr;
  final double discountPercentApplied;
  final double floorPriceInr;
  final double rawUnitPriceInr;
}

class PricingPreviewResult {
  PricingPreviewResult({
    required this.priced,
    this.computed,
    this.ruleId,
  });

  factory PricingPreviewResult.fromJson(Map<String, dynamic> json) {
    return PricingPreviewResult(
      priced: json['priced'] as bool? ?? false,
      computed: json['computed'] != null
          ? PricingComputed.fromJson(json['computed'] as Map<String, dynamic>)
          : null,
      ruleId: json['ruleId'] as String?,
    );
  }

  final bool priced;
  final PricingComputed? computed;
  final String? ruleId;
}

class BestPriceOffer {
  BestPriceOffer({
    required this.distributorId,
    required this.businessName,
    required this.distanceKm,
    required this.bargainedUnitPriceInr,
    required this.lineTotalInr,
    required this.bargainApplied,
    this.averageRating,
    this.ratingCount = 0,
  });

  factory BestPriceOffer.fromJson(Map<String, dynamic> json) {
    return BestPriceOffer(
      distributorId: json['distributorId'] as String,
      businessName: json['businessName'] as String? ?? '',
      distanceKm: (json['distanceKm'] as num?)?.toDouble() ?? 0,
      bargainedUnitPriceInr: (json['bargainedUnitPriceInr'] as num?)?.toDouble() ?? 0,
      lineTotalInr: (json['lineTotalInr'] as num?)?.toDouble() ?? 0,
      bargainApplied: json['bargainApplied'] as bool? ?? false,
      averageRating: (json['averageRating'] as num?)?.toDouble(),
      ratingCount: json['ratingCount'] as int? ?? 0,
    );
  }

  final String distributorId;
  final String businessName;
  final double distanceKm;
  final double bargainedUnitPriceInr;
  final double lineTotalInr;
  final bool bargainApplied;
  final double? averageRating;
  final int ratingCount;
}

class BestPriceResult {
  BestPriceResult({
    required this.sessionId,
    required this.lockExpiresInSec,
    required this.auctionMs,
    required this.offers,
  });

  factory BestPriceResult.fromJson(Map<String, dynamic> json) {
    final list = json['offers'] as List<dynamic>? ?? [];
    return BestPriceResult(
      sessionId: json['sessionId'] as String? ?? '',
      lockExpiresInSec: json['lockExpiresInSec'] as int? ?? 0,
      auctionMs: json['auctionMs'] as int? ?? 0,
      offers: list
          .map((e) => BestPriceOffer.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  final String sessionId;
  final int lockExpiresInSec;
  final int auctionMs;
  final List<BestPriceOffer> offers;
}

class PricingRuleRow {
  PricingRuleRow({
    required this.id,
    required this.productId,
    required this.basePriceInr,
    required this.maxDiscountPercent,
    required this.isActive,
    this.productName,
  });

  factory PricingRuleRow.fromJson(Map<String, dynamic> json) {
    final p = json['product'] as Map<String, dynamic>?;
    return PricingRuleRow(
      id: json['id'] as String,
      productId: json['productId'] as String,
      basePriceInr: _n(json['basePriceInr']),
      maxDiscountPercent: _n(json['maxDiscountPercent']),
      isActive: json['isActive'] as bool? ?? true,
      productName: p?['name'] as String?,
    );
  }

  final String id;
  final String productId;
  final double basePriceInr;
  final double maxDiscountPercent;
  final bool isActive;
  final String? productName;
}
