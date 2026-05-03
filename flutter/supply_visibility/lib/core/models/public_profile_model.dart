import 'user_model.dart';

double? _asDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

class PublicProfile {
  PublicProfile({
    required this.id,
    required this.role,
    this.displayName,
    this.profileImageUrl,
    this.profileBio,
    this.retailerProfile,
    this.distributorProfile,
    required this.ratingSummary,
  });

  factory PublicProfile.fromJson(Map<String, dynamic> json) {
    final rs = json['ratingSummary'] as Map<String, dynamic>? ?? {};
    return PublicProfile(
      id: json['id'] as String,
      role: json['role'] as String,
      displayName: json['displayName'] as String?,
      profileImageUrl: json['profileImageUrl'] as String?,
      profileBio: json['profileBio'] as String?,
      retailerProfile: json['retailerProfile'] != null
          ? RetailerProfile.fromJson(json['retailerProfile'] as Map<String, dynamic>)
          : null,
      distributorProfile: json['distributorProfile'] != null
          ? DistributorProfile.fromJson(json['distributorProfile'] as Map<String, dynamic>)
          : null,
      ratingSummary: RatingSummaryLite(
        averageRating: _asDouble(rs['averageRating']),
        ratingCount: rs['ratingCount'] as int? ?? 0,
      ),
    );
  }

  final String id;
  final String role;
  final String? displayName;
  final String? profileImageUrl;
  final String? profileBio;
  final RetailerProfile? retailerProfile;
  final DistributorProfile? distributorProfile;
  final RatingSummaryLite ratingSummary;
}

class RatingSummaryLite {
  RatingSummaryLite({this.averageRating, required this.ratingCount});

  final double? averageRating;
  final int ratingCount;
}
