double? _asDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

class UserMe {
  UserMe({
    required this.id,
    this.phone,
    this.email,
    required this.role,
    this.displayName,
    this.profileImageUrl,
    this.profileBio,
    this.retailerProfile,
    this.distributorProfile,
  });

  factory UserMe.fromJson(Map<String, dynamic> json) {
    return UserMe(
      id: json['id'] as String,
      phone: json['phone'] as String?,
      email: json['email'] as String?,
      role: json['role'] as String,
      displayName: json['displayName'] as String?,
      profileImageUrl: json['profileImageUrl'] as String?,
      profileBio: json['profileBio'] as String?,
      retailerProfile: json['retailerProfile'] != null
          ? RetailerProfile.fromJson(
              json['retailerProfile'] as Map<String, dynamic>,
            )
          : null,
      distributorProfile: json['distributorProfile'] != null
          ? DistributorProfile.fromJson(
              json['distributorProfile'] as Map<String, dynamic>,
            )
          : null,
    );
  }

  final String id;
  final String? phone;
  final String? email;
  final String role;
  final String? displayName;
  final String? profileImageUrl;
  final String? profileBio;
  final RetailerProfile? retailerProfile;
  final DistributorProfile? distributorProfile;

  bool get isRetailer => role == 'RETAILER';
  bool get isDistributor => role == 'DISTRIBUTOR';
}

class RetailerProfile {
  RetailerProfile({
    this.businessName,
    this.gstin,
    this.addressLine,
    this.city,
    this.state,
    this.pincode,
    this.latitude,
    this.longitude,
  });

  factory RetailerProfile.fromJson(Map<String, dynamic> json) {
    return RetailerProfile(
      businessName: json['businessName'] as String?,
      gstin: json['gstin'] as String?,
      addressLine: json['addressLine'] as String?,
      city: json['city'] as String?,
      state: json['state'] as String?,
      pincode: json['pincode'] as String?,
      latitude: _asDouble(json['latitude']),
      longitude: _asDouble(json['longitude']),
    );
  }

  final String? businessName;
  final String? gstin;
  final String? addressLine;
  final String? city;
  final String? state;
  final String? pincode;
  final double? latitude;
  final double? longitude;
}

class DistributorProfile {
  DistributorProfile({
    required this.businessName,
    this.gstin,
    this.addressLine,
    required this.city,
    this.state,
    this.pincode,
    required this.latitude,
    required this.longitude,
    this.serviceRadiusKm,
    this.serviceAreaGeojson,
  });

  factory DistributorProfile.fromJson(Map<String, dynamic> json) {
    return DistributorProfile(
      businessName: json['businessName'] as String? ?? '',
      gstin: json['gstin'] as String?,
      addressLine: json['addressLine'] as String?,
      city: json['city'] as String? ?? '',
      state: json['state'] as String?,
      pincode: json['pincode'] as String?,
      latitude: _asDouble(json['latitude']) ?? 0,
      longitude: _asDouble(json['longitude']) ?? 0,
      serviceRadiusKm: _asDouble(json['serviceRadiusKm']),
      serviceAreaGeojson: json['serviceAreaGeojson'] as Map<String, dynamic>?,
    );
  }

  final String businessName;
  final String? gstin;
  final String? addressLine;
  final String city;
  final String? state;
  final String? pincode;
  final double latitude;
  final double longitude;
  final double? serviceRadiusKm;

  /// GeoJSON Polygon when set; otherwise use [serviceRadiusKm] from hub.
  final Map<String, dynamic>? serviceAreaGeojson;
}
