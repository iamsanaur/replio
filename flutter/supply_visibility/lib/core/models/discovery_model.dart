import 'inventory_model.dart';

double? _asDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

class NearbyDistributor {
  NearbyDistributor({
    required this.distributorId,
    required this.businessName,
    required this.city,
    required this.distanceKm,
    this.profileImageUrl,
    this.averageRating,
    this.ratingCount = 0,
  });

  factory NearbyDistributor.fromJson(Map<String, dynamic> json) {
    return NearbyDistributor(
      distributorId: json['distributorId'] as String,
      businessName: json['businessName'] as String,
      city: json['city'] as String,
      distanceKm: _asDouble(json['distanceKm']) ?? 0,
      profileImageUrl: json['profileImageUrl'] as String?,
      averageRating: _asDouble(json['averageRating']),
      ratingCount: json['ratingCount'] as int? ?? 0,
    );
  }

  final String distributorId;
  final String businessName;
  final String city;
  final double distanceKm;
  final String? profileImageUrl;
  final double? averageRating;
  final int ratingCount;
}

class RankedDistributor {
  RankedDistributor({
    required this.distributorId,
    required this.businessName,
    required this.city,
    required this.distanceKm,
    required this.productId,
    required this.availability,
    required this.score,
    this.profileImageUrl,
    this.averageRating,
    this.ratingCount = 0,
  });

  factory RankedDistributor.fromJson(Map<String, dynamic> json) {
    return RankedDistributor(
      distributorId: json['distributorId'] as String,
      businessName: json['businessName'] as String,
      city: json['city'] as String,
      distanceKm: _asDouble(json['distanceKm']) ?? 0,
      productId: json['productId'] as String,
      availability: stockStatusFromApi(json['availability'] as String),
      score: _asDouble(json['score']) ?? 0,
      profileImageUrl: json['profileImageUrl'] as String?,
      averageRating: _asDouble(json['averageRating']),
      ratingCount: json['ratingCount'] as int? ?? 0,
    );
  }

  final String distributorId;
  final String businessName;
  final String city;
  final double distanceKm;
  final String productId;
  final StockStatus availability;
  final double score;
  final String? profileImageUrl;
  final double? averageRating;
  final int ratingCount;
}
